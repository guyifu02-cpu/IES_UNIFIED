function [w, info] = entropy_weights(preds, y)
%ENTROPY_WEIGHTS 熵值法组合预测权重（论文 2.4.4 节，式 2.30~2.34）
%
%   [w, info] = entropy_weights(preds, y)
%
%   preds - N×M 矩阵，第 i 列为第 i 种单项模型的预测值
%   y     - N×1 真实值
%   w     - 1×M 权重（和为 1）
%   info  - .F 归一化误差比重 .s 熵值 .v 变异系数
%
%   步骤一（式 2.30~2.31）：误差归一化 F_it = e_it / sum_t e_it
%   步骤二（式 2.32）：熵值 s_i = -k * sum_t F_it*ln(F_it), k = 1/ln(N)
%   步骤三（式 2.33）：变异系数 v_i = 1 - s_i
%   步骤四（式 2.34）：w_i = (1 - v_i/sum(v)) / (M - 1)
%   方向说明（实测修正）：由 v_i = 1 - s_i 代入可知，本式实际给出的是
%   「误差熵 s_i 越大 → 权重越大」，与本文件早期注释所写相反，已按实现修正。
%
%   适用范围（重要）：F_it = e_it/sum_t e_it 先按列归一化，熵只反映误差的
%   分布形态，与误差幅值无关——把某模型误差整体放大 k 倍，其权重完全不变
%   （实测：误差放大 20 倍，权重变化 0.000000）。该方法对「平时准、峰值错」
%   的模型不利，而风光预测最关心峰值误差。若需按精度分配权重，请用逆 RMSE。

y = y(:);
E = abs(preds - y);              % N×M 绝对误差
E = max(E, 1e-12);               % 防 ln(0)
[N, M] = size(E);
F = E ./ sum(E, 1);              % 式 2.30~2.31
k = 1 / log(N);
s = -k * sum(F .* log(F), 1);    % 式 2.32，1×M
s = min(max(s, 0), 1);
v = 1 - s;                       % 式 2.33
if M == 1
    w = 1;
else
    w = (1 - v ./ sum(v)) / (M - 1);   % 式 2.34
end
w = max(w, 0);
w = w / sum(w);                  % 保证 sum(w)=1（式 2.34 约束）
info = struct('F', F, 's', s, 'v', v);
end