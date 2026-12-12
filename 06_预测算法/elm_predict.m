function yhat = elm_predict(model, X)
%ELM_PREDICT ELM 前向预测：yhat = g(X*W + b) * beta
H = elm_activation(X * model.W + model.b, model.act);
yhat = H * model.beta;
end

function H = elm_activation(Z, act)
switch lower(act)
    case 'sig'
        H = 1 ./ (1 + exp(-Z));
    case 'tanh'
        H = tanh(Z);
    case 'relu'
        H = max(Z, 0);
    otherwise
        error('elm_predict: 未知激活函数 "%s"', act);
end
end