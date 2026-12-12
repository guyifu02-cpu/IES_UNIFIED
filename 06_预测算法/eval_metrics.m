function m = eval_metrics(yhat, y)
%EVAL_METRICS 预测评价指标（论文 2.4.4 节，式 2.36~2.38）
%
%   m = eval_metrics(yhat, y)
%   m.R2   - 决定系数（式 2.36）
%   m.MSE  - 均方误差（式 2.37）
%   m.MAPE - 平均绝对百分比误差，%（式 2.38；真实值接近 0 的点剔除，
%            避免夜间光伏零出力导致 MAPE 发散——论文未说明此细节，
%            阈值取量程的 1%，可在调用侧自行处理）
%   m.RMSE - 均方根误差（辅助）

yhat = yhat(:); y = y(:);
err = yhat - y;
m.MSE = mean(err.^2);
m.RMSE = sqrt(m.MSE);
m.R2 = 1 - sum(err.^2) / sum((y - mean(y)).^2);
thr = 0.01 * (max(y) - min(y));
mask = abs(y) > thr;
if any(mask)
    m.MAPE = mean(abs(err(mask) ./ y(mask))) * 100;
else
    m.MAPE = NaN;
end
m.n_mape_valid = sum(mask);
end