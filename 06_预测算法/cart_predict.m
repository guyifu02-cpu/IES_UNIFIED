function yhat = cart_predict(tree, X)
%CART_PREDICT CART 回归树批量预测（向量化按层分裂）
%
%   yhat = cart_predict(tree, X)
%   X 为 N×d 矩阵，返回 N×1 预测值。

N = size(X, 1);
yhat = zeros(N, 1);
% 用栈遍历：每个节点带样本索引集合
stack = {struct('node', tree, 'idx', (1:N)')};
while ~isempty(stack)
    item = stack{end}; stack(end) = [];
    node = item.node; idx = item.idx;
    if isempty(idx), continue; end
    if node.leaf
        yhat(idx) = node.value;
    else
        mask = X(idx, node.col) <= node.thr;
        stack{end+1} = struct('node', node.left, 'idx', idx(mask)); %#ok<AGROW>
        stack{end+1} = struct('node', node.right, 'idx', idx(~mask)); %#ok<AGROW>
    end
end
end