function model = gru_train(Xseq, y, opts)
%GRU_TRAIN GRU 神经网络回归（论文 2.4.3 节，式 2.29），纯 MATLAB 实现
%
%   model = gru_train(Xseq, y, opts)
%
%   按论文式 2.29 的 GRU 结构：
%     z_t = sig(Wz*x_t + Uz*h_{t-1})          更新门
%     r_t = sig(Wr*x_t + Ur*h_{t-1})          重置门
%     h~_t = tanh(W*x_t + r_t .* (U*h_{t-1})) 候选状态
%     h_t = (1 - z_t).*h_{t-1} + z_t.*h~_t
%   输出层：yhat = Wy*h_T + by（取最后时刻隐状态做单步回归）
%   训练：BPTT + Adam，均方误差损失。不依赖 Deep Learning Toolbox。
%
%   输入：
%     Xseq - N×L×d 序列张量（N 个样本，每个长度 L，特征 d）
%     y    - N×1 目标
%     opts - .n_hidden 隐单元数(默认32) .epochs(默认80) .batch_size(默认128)
%            .lr Adam学习率(默认0.005) .seed(默认42) .verbose(默认false)
%            .val_frac 训练末期打印用(默认0) .clip 梯度裁剪(默认5)
%
%   输出 model：GRU 权重 + 输出层 + 训练信息
%   预测：yhat = gru_predict(model, Xseq)

if nargin < 3, opts = struct(); end
opts = local_defaults(opts);
rng(opts.seed);

y = y(:);
[N, L, d] = size(Xseq);
assert(numel(y) == N, 'gru_train: Xseq 与 y 样本数不一致');
m = opts.n_hidden;

% Xavier 初始化
p = struct();
p.Wz = randn(d, m)/sqrt(d); p.Uz = randn(m, m)/sqrt(m); p.bz = zeros(1, m);
p.Wr = randn(d, m)/sqrt(d); p.Ur = randn(m, m)/sqrt(m); p.br = zeros(1, m);
p.Wh = randn(d, m)/sqrt(d); p.Uh = randn(m, m)/sqrt(m); p.bh = zeros(1, m);
p.Wy = randn(m, 1)/sqrt(m); p.by = 0;

fn = fieldnames(p);
adam_m = struct(); adam_v = struct();
for i = 1:numel(fn), adam_m.(fn{i}) = zeros(size(p.(fn{i}))); adam_v.(fn{i}) = zeros(size(p.(fn{i}))); end
b1 = 0.9; b2 = 0.999; eps_a = 1e-8; step = 0;

for ep = 1:opts.epochs
    order = randperm(N);
    total_loss = 0;
    for s = 1:opts.batch_size:N
        idx = order(s:min(s+opts.batch_size-1, N));
        Xb = Xseq(idx, :, :); yb = y(idx);
        nb = numel(idx);
        [loss, grads] = local_forward_backward(p, Xb, yb, L, d, m);
        total_loss = total_loss + loss * nb;
        % 梯度裁剪
        gn = 0;
        for i = 1:numel(fn), gn = gn + sum(grads.(fn{i})(:).^2); end
        gn = sqrt(gn);
        scale = min(1, opts.clip / max(gn, 1e-12));
        step = step + 1;
        for i = 1:numel(fn)
            g = grads.(fn{i}) * scale;
            adam_m.(fn{i}) = b1*adam_m.(fn{i}) + (1-b1)*g;
            adam_v.(fn{i}) = b2*adam_v.(fn{i}) + (1-b2)*g.^2;
            mh = adam_m.(fn{i}) / (1 - b1^step);
            vh = adam_v.(fn{i}) / (1 - b2^step);
            p.(fn{i}) = p.(fn{i}) - opts.lr * mh ./ (sqrt(vh) + eps_a);
        end
    end
    if opts.verbose && (mod(ep, 10) == 0 || ep == 1)
        fprintf('  GRU epoch %3d/%d  train MSE = %.4f\n', ep, opts.epochs, total_loss/N);
    end
end

model = p;
model.n_hidden = m; model.seq_len = L; model.n_feat = d;
model.opts = opts;
end

function [loss, g] = local_forward_backward(p, Xb, yb, L, d, m) %#ok<INUSD>
nb = numel(yb);
% ---- 前向 ----
Z = zeros(nb, L, m); R = zeros(nb, L, m);
Hc = zeros(nb, L, m); H = zeros(nb, L, m);
RU = zeros(nb, L, m);           % r_t .* (U*h_{t-1}) 中间量
h_prev = zeros(nb, m);
for t = 1:L
    xt = squeeze(Xb(:, t, :));    % nb×d
    if nb == 1, xt = xt(:)'; end
    zpre = xt*p.Wz + h_prev*p.Uz + p.bz;
    rpre = xt*p.Wr + h_prev*p.Ur + p.br;
    z = 1./(1+exp(-zpre)); r = 1./(1+exp(-rpre));
    ru = r .* (h_prev*p.Uh);
    hpre = xt*p.Wh + ru + p.bh;
    hc = tanh(hpre);
    h = (1-z).*h_prev + z.*hc;
    Z(:,t,:) = z; R(:,t,:) = r; Hc(:,t,:) = hc; H(:,t,:) = h; RU(:,t,:) = ru;
    h_prev = h;
end
yhat = h_prev*p.Wy + p.by;
err = yhat - yb;                 % nb×1
loss = mean(err.^2);

% ---- 反向（BPTT）----
g = struct();
fn = {'Wz','Uz','bz','Wr','Ur','br','Wh','Uh','bh','Wy','by'};
for i = 1:numel(fn), g.(fn{i}) = zeros(size(p.(fn{i}))); end
g.Wy = h_prev' * (2*err/nb);
g.by = sum(2*err/nb);
dh_next = (2*err/nb) * p.Wy';    % nb×m
for t = L:-1:1
    xt = squeeze(Xb(:, t, :));
    if nb == 1, xt = xt(:)'; end
    if t > 1, hp = squeeze(H(:, t-1, :)); else, hp = zeros(nb, m); end
    if nb == 1 && t > 1, hp = hp(:)'; end
    z = squeeze(Z(:,t,:)); r = squeeze(R(:,t,:)); hc = squeeze(Hc(:,t,:));
    if nb == 1, z = z(:)'; r = r(:)'; hc = hc(:)'; end
    dh = dh_next;
    dz = dh .* (hc - hp);
    dhc = dh .* z;
    dh_prev = dh .* (1 - z);
    dhpre = dhc .* (1 - hc.^2);
    dru = dhpre;
    dr = dru .* (hp*p.Uh);
    g.Wh = g.Wh + xt' * dhpre;
    g.Uh = g.Uh + hp' * (dru .* r);
    g.bh = g.bh + sum(dhpre, 1);
    dzpre = dz .* z .* (1 - z);
    drpre = dr .* r .* (1 - r);
    g.Wz = g.Wz + xt' * dzpre;
    g.Uz = g.Uz + hp' * dzpre;
    g.bz = g.bz + sum(dzpre, 1);
    g.Wr = g.Wr + xt' * drpre;
    g.Ur = g.Ur + hp' * drpre;
    g.br = g.br + sum(drpre, 1);
    dh_next = dh_prev + dzpre*p.Uz' + drpre*p.Ur' + (dru .* r)*p.Uh';
end
end

function opts = local_defaults(opts)
defs = struct('n_hidden', 32, 'epochs', 80, 'batch_size', 128, ...
    'lr', 0.005, 'seed', 42, 'verbose', false, 'clip', 5);
fn = fieldnames(defs);
for i = 1:numel(fn)
    if ~isfield(opts, fn{i}) || isempty(opts.(fn{i}))
        opts.(fn{i}) = defs.(fn{i});
    end
end
end