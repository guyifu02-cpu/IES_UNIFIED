function model = ngboost_train(X, y, opts)
%NGBOOST_TRAIN 自然梯度提升概率回归（论文 2.4.1 节，式 2.14~2.20）
%
%   model = ngboost_train(X, y, opts)
%
%   按张亮论文第 2 章复现 NGBoost（Natural Gradient Boosting）：
%   以正态分布为概率分布模块、MLE（负对数似然）为评分规则（式 2.15），
%   用费希尔信息矩阵修正梯度得到自然梯度（式 2.17~2.18），
%   以回归树为基学习机逐轮拟合自然梯度（式 2.19），
%   线搜索比例系数后按学习率更新参数（式 2.20）。
%
%   输入：
%     X    - N×d 特征矩阵（建议先 min-max 归一化，式 2.39）
%     y    - N×1 目标值
%     opts - 可选参数结构体：
%       .n_estimators  提升轮数 K，默认 300
%       .learning_rate 学习率 eta，默认 0.05
%       .max_depth     回归树最大深度，默认 3
%       .min_leaf      叶节点最少样本数，默认 20
%       .subsample     每轮行采样比例（1 表示不采样），默认 1
%       .colsample     每轮列采样比例，默认 1
%       .verbose       打印训练进度，默认 false
%       .seed          随机种子，默认 42
%
%   输出 model 结构体：
%     .mu0, .log_sigma0  初始参数（式 2.20 前的边缘分布 MLE 初始化）
%     .trees_mu, .trees_log_sigma  各轮基学习机（含缩放系数 rho）
%     .learning_rate, .opts
%
%   预测：pred = ngboost_predict(model, Xnew)
%   依赖：仅 MATLAB 基础功能 + 本目录 cart_train.m（不依赖任何工具箱）

if nargin < 3, opts = struct(); end
opts = local_defaults(opts);
rng(opts.seed);

y = y(:);
[N, d] = size(X);
assert(numel(y) == N, 'ngboost_train: X 与 y 样本数不一致');

% ---- 初始化（论文步骤一）：边缘分布的 MLE ----
mu0 = mean(y);
sigma0 = std(y);
if sigma0 <= 0, sigma0 = 1; end
log_sigma0 = log(sigma0);

mu = repmat(mu0, N, 1);
log_sigma = repmat(log_sigma0, N, 1);

trees_mu = cell(opts.n_estimators, 1);
trees_ls = cell(opts.n_estimators, 1);
scale_mu = zeros(opts.n_estimators, 1);
scale_ls = zeros(opts.n_estimators, 1);

for k = 1:opts.n_estimators
    sigma = exp(log_sigma);
    % ---- 自然梯度（式 2.17~2.18）----
    % 正态分布 N(mu, sigma^2)，参数 (mu, log_sigma)，评分 S = -logP（式 2.15）：
    %   MLE 梯度:  dS/dmu = (mu - y)/sigma^2,  dS/dlog_sigma = 1 - ((y-mu)/sigma)^2
    %   费希尔信息: I = diag(1/sigma^2, 2)
    %   自然梯度 = I^{-1} * grad = [mu - y; (1 - ((y-mu)/sigma)^2)/2]
    % 基学习机拟合该自然梯度，更新为 theta <- theta - eta*rho*f（式 2.20）
    resid = y - mu;
    g_mu = -resid;
    g_ls = 0.5 * (1 - (resid ./ sigma).^2);

    % 行/列采样（增强泛化，论文未指定，取不采样为默认）
    if opts.subsample < 1
        ridx = randperm(N, max(2, round(opts.subsample * N)));
    else
        ridx = (1:N)';
    end
    if opts.colsample < 1
        cidx = sort(randperm(d, max(1, round(opts.colsample * d))));
    else
        cidx = 1:d;
    end

    % ---- 基学习机拟合自然梯度（式 2.19 前半）----
    t_mu = cart_train(X(ridx, cidx), g_mu(ridx), opts.max_depth, opts.min_leaf, cidx);
    t_ls = cart_train(X(ridx, cidx), g_ls(ridx), opts.max_depth, opts.min_leaf, cidx);
    f_mu = cart_predict(t_mu, X);
    f_ls = cart_predict(t_ls, X);

    % ---- 比例系数 rho：一维线搜索（式 2.19）----
    rho_mu = local_line_search(mu, log_sigma, f_mu, y, 'mu');
    rho_ls = local_line_search(mu, log_sigma, f_ls, y, 'ls');

    % ---- 参数更新（式 2.20）----
    mu = mu - opts.learning_rate * rho_mu * f_mu;
    log_sigma = log_sigma - opts.learning_rate * rho_ls * f_ls;
    % 数值保护：限制 log_sigma 范围，避免 sigma 溢出/塌缩
    log_sigma = min(max(log_sigma, log_sigma0 - 6), log_sigma0 + 3);

    trees_mu{k} = t_mu;  trees_ls{k} = t_ls;
    scale_mu(k) = rho_mu; scale_ls(k) = rho_ls;

    if opts.verbose && (mod(k, 50) == 0 || k == 1)
        nll = mean(0.5*log(2*pi) + log_sigma + 0.5*((y - mu)./exp(log_sigma)).^2);
        fprintf('  NGBoost iter %4d/%d  train NLL = %.4f\n', k, opts.n_estimators, nll);
    end
end

model = struct('mu0', mu0, 'log_sigma0', log_sigma0, ...
    'trees_mu', {trees_mu}, 'trees_log_sigma', {trees_ls}, ...
    'scale_mu', scale_mu, 'scale_log_sigma', scale_ls, ...
    'learning_rate', opts.learning_rate, 'opts', opts);
end

function rho = local_line_search(mu, log_sigma, f, y, which)
% 式 2.19：rho = argmin sum_i S(theta_i - rho*f_i, y_i)
% 粗网格 + 黄金分割细化，评分规则为 MLE（式 2.15）
grid = linspace(0, 2, 21);
vals = zeros(size(grid));
for i = 1:numel(grid)
    vals(i) = local_nll(mu, log_sigma, f, y, grid(i), which);
end
[~, ibest] = min(vals);
lo = grid(max(1, ibest - 1)); hi = grid(min(numel(grid), ibest + 1));
gr = (sqrt(5) - 1) / 2;
a = lo; b = hi;
c = b - gr*(b - a); dd = a + gr*(b - a);
fc = local_nll(mu, log_sigma, f, y, c, which);
fd = local_nll(mu, log_sigma, f, y, dd, which);
for it = 1:25
    if fc < fd
        b = dd; dd = c; fd = fc;
        c = b - gr*(b - a); fc = local_nll(mu, log_sigma, f, y, c, which);
    else
        a = c; c = dd; fc = fd;
        dd = a + gr*(b - a); fd = local_nll(mu, log_sigma, f, y, dd, which);
    end
    if b - a < 1e-4, break; end
end
rho = (a + b) / 2;
end

function v = local_nll(mu, log_sigma, f, y, rho, which)
if strcmp(which, 'mu')
    m = mu - rho * f; ls = log_sigma;
else
    m = mu; ls = log_sigma - rho * f;
end
ls = min(max(ls, -20), 20);
r = (y - m) ./ exp(ls);
v = sum(ls + 0.5 * r.^2);
end

function opts = local_defaults(opts)
defs = struct('n_estimators', 300, 'learning_rate', 0.05, ...
    'max_depth', 3, 'min_leaf', 20, 'subsample', 1, 'colsample', 1, ...
    'verbose', false, 'seed', 42);
fn = fieldnames(defs);
for i = 1:numel(fn)
    if ~isfield(opts, fn{i}) || isempty(opts.(fn{i}))
        opts.(fn{i}) = defs.(fn{i});
    end
end
end