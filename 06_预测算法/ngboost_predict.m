function pred = ngboost_predict(model, X)
%NGBOOST_PREDICT NGBoost 概率预测：返回均值与标准差
%
%   pred = ngboost_predict(model, X)
%
%   pred.mu     - 预测均值（点预测）
%   pred.sigma  - 预测标准差（不确定性）
%   pred.lower / pred.upper - 95% 概率区间（mu ± 1.96*sigma）
%
%   式 2.20 的累加形式：theta = theta0 - eta * sum_k rho_k * f_k(X)

N = size(X, 1);
mu = repmat(model.mu0, N, 1);
log_sigma = repmat(model.log_sigma0, N, 1);
K = numel(model.trees_mu);
for k = 1:K
    f_mu = cart_predict(model.trees_mu{k}, X);
    f_ls = cart_predict(model.trees_log_sigma{k}, X);
    mu = mu - model.learning_rate * model.scale_mu(k) * f_mu;
    log_sigma = log_sigma - model.learning_rate * model.scale_log_sigma(k) * f_ls;
end
sigma = exp(log_sigma);
pred = struct('mu', mu, 'sigma', sigma, ...
    'lower', mu - 1.96*sigma, 'upper', mu + 1.96*sigma);
end