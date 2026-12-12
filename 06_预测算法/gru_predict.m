function yhat = gru_predict(model, Xseq)
%GRU_PREDICT GRU 前向预测（与 gru_train 相同结构，式 2.29）
%
%   yhat = gru_predict(model, Xseq)
%   Xseq: N×L×d，返回 N×1。

[N, L, ~] = size(Xseq);
m = model.n_hidden;
h = zeros(N, m);
for t = 1:L
    xt = squeeze(Xseq(:, t, :));
    if N == 1, xt = xt(:)'; end
    z = 1./(1+exp(-(xt*model.Wz + h*model.Uz + model.bz)));
    r = 1./(1+exp(-(xt*model.Wr + h*model.Ur + model.br)));
    hc = tanh(xt*model.Wh + r .* (h*model.Uh) + model.bh);
    h = (1-z).*h + z.*hc;
end
yhat = h*model.Wy + model.by;
end