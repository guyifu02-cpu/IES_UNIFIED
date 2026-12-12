function model = elm_train(X, y, n_hidden, act, seed, ridge)
%ELM_TRAIN 极限学习机（论文 2.4.2 节，式 2.21~2.28）
%
%   model = elm_train(X, y, n_hidden, act, seed, ridge)
%
%   单隐层前馈网络：输入层权重 W 与偏置 b 随机生成后固定，
%   隐层输出矩阵 H = g(X*W + b)（式 2.25），
%   输出权重 beta = pinv(H)*T（式 2.28，Moore-Penrose 广义逆）。
%
%   输入：
%     X        - N×d 特征矩阵（建议 min-max 归一化）
%     y        - N×1 目标
%     n_hidden - 隐层节点数 K，默认 100
%     act      - 激活函数 'sig'|'tanh'|'relu'，默认 'sig'
%     seed     - 随机种子，默认 42
%     ridge    - 广义逆正则项（H'H + ridge*I 求逆），默认 1e-6，
%                论文用纯 pinv；加微小正则仅为数值稳定，设 0 即纯 pinv
%
%   输出 model：.W .b .beta .act .n_hidden
%   预测：yhat = elm_predict(model, Xnew)
%   依赖：仅 MATLAB 基础功能

if nargin < 3 || isempty(n_hidden), n_hidden = 100; end
if nargin < 4 || isempty(act), act = 'sig'; end
if nargin < 5 || isempty(seed), seed = 42; end
if nargin < 6 || isempty(ridge), ridge = 1e-6; end
rng(seed);

y = y(:);
[N, d] = size(X);
assert(numel(y) == N, 'elm_train: X 与 y 样本数不一致');

% 输入权重与偏置随机初始化后不再调整（ELM 核心特征）
W = rand(d, n_hidden) * 2 - 1;
b = rand(1, n_hidden);

H = local_activation(X * W + b, act);   % N×K，式 2.25

if ridge > 0
    % 岭回归形式的广义逆，K < N 时等价于 (H'H)^{-1}H'T
    beta = (H' * H + ridge * eye(n_hidden)) \ (H' * y);
else
    beta = pinv(H) * y;                  % 式 2.28
end

model = struct('W', W, 'b', b, 'beta', beta, 'act', act, 'n_hidden', n_hidden);
end

function H = local_activation(Z, act)
switch lower(act)
    case 'sig'
        H = 1 ./ (1 + exp(-Z));
    case 'tanh'
        H = tanh(Z);
    case 'relu'
        H = max(Z, 0);
    otherwise
        error('elm_train: 未知激活函数 "%s"（可用 sig/tanh/relu）', act);
end
end