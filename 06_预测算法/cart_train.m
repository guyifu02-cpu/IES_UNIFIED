function tree = cart_train(X, y, max_depth, min_leaf, colidx)
%CART_TRAIN 简易 CART 回归树（NGBoost 的基学习机，不依赖统计工具箱）
%
%   tree = cart_train(X, y, max_depth, min_leaf, colidx)
%
%   平方误差最小化切分；叶值取样本均值。
%   colidx 为本树可用的原始特征列号（支持列采样）。
%   配套预测函数：cart_predict。

if nargin < 4 || isempty(min_leaf), min_leaf = 5; end
if nargin < 5 || isempty(colidx), colidx = 1:size(X, 2); end
tree = local_build(X, y, max_depth, min_leaf, colidx, 0);
end

function node = local_build(X, y, depth_left, min_leaf, colidx, depth)
N = numel(y);
node = struct('leaf', true, 'value', mean(y), ...
    'col', 0, 'thr', 0, 'left', [], 'right', []);
if depth_left <= 0 || N < 2*min_leaf || var(y) < 1e-12
    return;
end

best_gain = 0; best_col = 0; best_thr = 0;
ss_total = sum((y - mean(y)).^2);
for c = colidx
    xc = X(:, c);
    [xs, order] = sort(xc);
    ys = y(order);
    % 前缀和快速计算左右平方误差
    cs = cumsum(ys); cs2 = cumsum(ys.^2);
    n = (1:N-1)';
    valid = (xs(1:end-1) < xs(2:end)) & (n >= min_leaf) & ((N - n) >= min_leaf);
    if ~any(valid), continue; end
    ss_l = cs2(1:end-1) - cs(1:end-1).^2 ./ n;
    ss_r = (ss_total + cs(end).^2/N) - cs2(1:end-1) ...
           - (cs(end) - cs(1:end-1)).^2 ./ (N - n);
    gain = ss_total - ss_l - ss_r;
    gain(~valid) = -inf;
    [gmax, imax] = max(gain);
    if gmax > best_gain
        best_gain = gmax;
        best_col = c;
        best_thr = (xs(imax) + xs(imax+1)) / 2;
    end
end

if best_col == 0, return; end
mask = X(:, best_col) <= best_thr;
node.leaf = false;
node.col = best_col;
node.thr = best_thr;
node.left = local_build(X(mask, :), y(mask), depth_left-1, min_leaf, colidx, depth+1);
node.right = local_build(X(~mask, :), y(~mask), depth_left-1, min_leaf, colidx, depth+1);
end