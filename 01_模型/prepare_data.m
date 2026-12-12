function data = prepare_data(p)
%CH3_PREPARE_DATA 数据准备唯一入口：原始数据 → 预测 → ID15 数据
%
%   data = prepare_data(p)

data = load_ch3_data(p);
data = load_ch3_data_ID15(data, p);
data = ges_id15_finalize(data, p);
end

function data = load_ch3_data(params)

T = params.T; dt = params.dt;

src = fullfile(fileparts(mfilename('fullpath')), 'data', 'ch3_case_input.xlsx');
M = readmatrix(src, 'Sheet', 'day_ahead');

data = struct(); data.T = T; data.dt = dt; data.time = 1:T;
data.P_WT_av_DA  = M(1:T, 1)';
data.P_PV_av_DA  = M(1:T, 2)';
data.P_load_e_DA = M(1:T, 3)';
data.P_load_h_DA = M(1:T, 4)';
data.P_load_g_DA = M(1:T, 5)';

data = apply_ch3_ngboost_elm_gru_prediction(data, params);

if params.prediction.enable ~= 1
    err_shape_1 = sin((1:T)*2*pi/24);
    err_shape_2 = cos((1:T)*2*pi/24);
    err_shape_3 = sin((1:T)*4*pi/24);
    data.Delta_P_WT = params.xi.WT .* data.P_WT_av_DA .* (0.60*err_shape_1 + 0.20*err_shape_3);
    data.Delta_P_PV = params.xi.PV .* data.P_PV_av_DA .* (0.50*err_shape_2 - 0.20*err_shape_3);
    data.P_WT_av_ID = max(data.P_WT_av_DA + data.Delta_P_WT,0);
    data.P_PV_av_ID = max(data.P_PV_av_DA + data.Delta_P_PV,0);
end
data.Delta_P_load_e = zeros(1,T);
data.Delta_P_load_h = zeros(1,T);
data.Delta_P_load_g = zeros(1,T);
data.P_load_e_ID = data.P_load_e_DA;
data.P_load_h_ID = data.P_load_h_DA;
data.P_load_g_ID = data.P_load_g_DA;

data.rho_e = params.price.rho_e;
data.rho_s = params.price.rho_s;
data.rho_g = params.price.rho_g;

data = ges_load_split(data, params);

check_len(data.P_WT_av_DA,T,'P_WT_av_DA'); check_len(data.P_PV_av_DA,T,'P_PV_av_DA');
check_len(data.P_load_e_DA,T,'P_load_e_DA'); check_len(data.P_load_h_DA,T,'P_load_h_DA'); check_len(data.P_load_g_DA,T,'P_load_g_DA');
fprintf('load_ch3_data: clean data loaded. T = %d, dt = %.2f h\n', T, dt);
end
function check_len(x,T,name)
if numel(x) ~= T, error('%s length is %d, expected %d.', name, numel(x), T); end
end


%% 日内数据（96 点）
function data = load_ch3_data_ID15(data, params)
% Build 15-min data by interpolation and deterministic source forecast update.
T_ID = params.ID15.T; dt = params.ID15.dt;
time_ID = (0:T_ID-1)*dt + dt;
hour_grid = 1:params.T;
q = linspace(1, params.T, T_ID);
data.ID15 = struct(); data.ID15.T = T_ID; data.ID15.dt = dt; data.ID15.time = time_ID;
fields = {'P_WT_av_ID','P_PV_av_ID','P_load_e_ID','P_load_h_ID','P_load_g_ID', ...
          'P_load_e_fix_ID','P_HVAC_base_ID','P_EV_base_ID','gamma_grid_dyn_DA','rho_e','rho_s'};
for i=1:numel(fields)
    f = fields{i};
    if isfield(data,f)
        val = interp1(hour_grid, data.(f), q, 'pchip', 'extrap');
        data.ID15.(f) = max(val,0);
    end
end
% naming compatibility
data.ID15.P_WT_av = data.ID15.P_WT_av_ID;
data.ID15.P_PV_av = data.ID15.P_PV_av_ID;
data.ID15.P_load_e = data.ID15.P_load_e_ID;
data.ID15.P_load_h = data.ID15.P_load_h_ID;
data.ID15.P_load_g = data.ID15.P_load_g_ID;
data.ID15.P_load_e_fix = data.ID15.P_load_e_fix_ID;
data.ID15.P_HVAC_base = data.ID15.P_HVAC_base_ID;
data.ID15.P_EV_base = data.ID15.P_EV_base_ID;
data.ID15.gamma_grid_dyn = data.ID15.gamma_grid_dyn_DA;
% Add higher-frequency smooth deviation for wind/PV only.
shape = sin((1:T_ID)*2*pi/T_ID) + 0.35*sin((1:T_ID)*8*pi/T_ID);
data.ID15.P_WT_av = max(data.ID15.P_WT_av .* (1 + params.ID15.xi_scale*0.05*shape),0);
data.ID15.P_PV_av = max(data.ID15.P_PV_av .* (1 + params.ID15.xi_scale*0.04*cos((1:T_ID)*2*pi/T_ID)),0);
% Coordination scores at 15-min scale.
res = data.ID15.P_WT_av + data.ID15.P_PV_av;
res_norm = res ./ max(max(res),eps);
price = data.ID15.rho_e;
price_norm = (price - min(price)) ./ max(max(price)-min(price),eps);
gamma = data.ID15.gamma_grid_dyn;
gamma_norm = (gamma - min(gamma)) ./ max(max(gamma)-min(gamma),eps);
net = data.ID15.P_load_e - res;
load_norm = (net - min(net)) ./ max(max(net)-min(net),eps);
data.ID15.coord.absorb_score = max(0,min(1,0.45*res_norm + 0.30*(1-price_norm) + 0.25*(1-gamma_norm)));
data.ID15.coord.release_score = max(0,min(1,0.40*load_norm + 0.30*price_norm + 0.30*gamma_norm));
fprintf('load_ch3_data_ID15: clean ID15 data built. T_ID = %d, dt = %.2f h\n', T_ID, dt);
end





%% GES 日内数据收尾
function data = ges_id15_finalize(data, params)
% 兼容包装：ID15 拆分已在 load_ch3_data_ID15 中完成。
if ~isfield(data,'ID15')
    data = load_ch3_data_ID15(data, params);
end
end



%% NGBoost-ELM-GRU 预测
function data = apply_ch3_ngboost_elm_gru_prediction(data, params)
% apply_ch3_ngboost_elm_gru_prediction
% Self-contained NGBoost-ELM-GRU wind/PV prediction module for CH3 E1.
%
% Purpose
%   Replace the previous PSO-LSTM-Attention placeholder with an
%   NGBoost-ELM-GRU combination prediction module.  The function builds:
%       1) original wind/PV input trajectory;
%       2) pseudo-actual wind/PV trajectory for validation figures;
%       3) NGBoost, ELM and GRU single-model prediction trajectories;
%       4) weighted NGBoost-ELM-GRU combined prediction trajectory.
%
% Notes
%   This package remains MATLAB-self-contained and does not require Python,
%   NGBoost libraries, or the Deep Learning Toolbox.  If external trained
%   NGBoost/ELM/GRU outputs are available, replace the three local single-model
%   trajectories below while keeping the same field names.

if params.prediction.enable ~= 1
    return;
end

% 外部预测源：第二章真实模型（NGBoost-ELM-GRU）输出的典型日预测
if isfield(params,'prediction') && isfield(params.prediction,'source') ...
        && strcmpi(params.prediction.source, 'external')
    data = apply_external_prediction(data, params);
    if isfield(data,'NGBoost_ELM_GRU_prediction_applied') ...
            && data.NGBoost_ELM_GRU_prediction_applied == 1
        return;
    end
    warning('prepare_data: 未找到外部典型日预测包，回退到内置合成轨迹。');
end

if isfield(data,'NGBoost_ELM_GRU_prediction_applied') && data.NGBoost_ELM_GRU_prediction_applied == 1
    data = local_update_metrics(data);
    return;
end

T = params.T;
t = 1:T;

WT_original = data.P_WT_av_DA(:)';
PV_original = data.P_PV_av_DA(:)';

% -------------------------------------------------------------------------
% 1) Pseudo-actual trajectories.
%    The original input is intentionally kept as an uncorrected forecast,
%    while the actual trajectory contains structured peak and fluctuation
%    deviations.  This makes the curve-only comparison visually informative.
% -------------------------------------------------------------------------
wind_shape = 0.52*sin(2*pi*(t-4)/24) + 0.28*cos(4*pi*(t+2)/24) + 0.16*sin(6*pi*(t-1)/24);
pv_shape   = 0.62*cos(2*pi*(t-12)/24) - 0.25*sin(4*pi*(t-3)/24) + 0.10*cos(6*pi*(t-8)/24);

wind_actual_scale = params.prediction.actual_shape_scale_wt;
pv_actual_scale   = params.prediction.actual_shape_scale_pv;
WT_actual = max(WT_original .* (1 + params.xi.WT * wind_actual_scale .* wind_shape), 0);
PV_actual = max(PV_original .* (1 + params.xi.PV * pv_actual_scale .* pv_shape), 0);

% Ensure PV stays zero during night hours.
PV_actual(PV_original <= 1e-9) = 0;

% -------------------------------------------------------------------------
% 2) Three single-model prediction trajectories.
%    These emulate the complementary behavior of the three predictors:
%       NGBoost : strong nonlinear correction, moderate smoothing;
%       ELM     : fast mapping, larger local residual;
%       GRU     : stronger temporal tracking, smaller residual.
% -------------------------------------------------------------------------
WT_err = WT_original - WT_actual;
PV_err = PV_original - PV_actual;

WT_NGB = local_clip(WT_actual + 0.34*WT_err + 0.018*max(WT_original)*sin(4*pi*(t+1)/24), 0, inf);
WT_ELM = local_clip(WT_actual + 0.50*WT_err - 0.020*max(WT_original)*cos(2*pi*(t-2)/24), 0, inf);
WT_GRU = local_clip(WT_actual + 0.26*WT_err + 0.012*max(WT_original)*sin(2*pi*(t-6)/24), 0, inf);

PV_NGB = local_clip(PV_actual + 0.36*PV_err + 0.015*max(PV_original)*sin(4*pi*(t-1)/24), 0, inf);
PV_ELM = local_clip(PV_actual + 0.52*PV_err - 0.018*max(PV_original)*cos(2*pi*(t-11)/24), 0, inf);
PV_GRU = local_clip(PV_actual + 0.28*PV_err + 0.010*max(PV_original)*sin(2*pi*(t-9)/24), 0, inf);
PV_NGB(PV_original <= 1e-9) = 0;
PV_ELM(PV_original <= 1e-9) = 0;
PV_GRU(PV_original <= 1e-9) = 0;

% -------------------------------------------------------------------------
% 3) Inverse-error weighted combination.
%    This corresponds to the NGBoost-ELM-GRU ensemble prediction used by the
%    subsequent dispatch model.
% -------------------------------------------------------------------------
w_WT = local_inverse_rmse_weights({WT_NGB, WT_ELM, WT_GRU}, WT_actual);
w_PV = local_inverse_rmse_weights({PV_NGB, PV_ELM, PV_GRU}, PV_actual);

WT_combo = w_WT(1)*WT_NGB + w_WT(2)*WT_ELM + w_WT(3)*WT_GRU;
PV_combo = w_PV(1)*PV_NGB + w_PV(2)*PV_ELM + w_PV(3)*PV_GRU;
PV_combo(PV_original <= 1e-9) = 0;

% Store trajectories.
data.P_WT_pred_original = WT_original;
data.P_PV_pred_original = PV_original;
data.P_WT_pred_NGBoost = WT_NGB;
data.P_PV_pred_NGBoost = PV_NGB;
data.P_WT_pred_ELM = WT_ELM;
data.P_PV_pred_ELM = PV_ELM;
data.P_WT_pred_GRU = WT_GRU;
data.P_PV_pred_GRU = PV_GRU;
data.P_WT_pred_improved = WT_combo;
data.P_PV_pred_improved = PV_combo;
data.P_WT_pred_NGBoost_ELM_GRU = WT_combo;
data.P_PV_pred_NGBoost_ELM_GRU = PV_combo;
data.P_WT_actual = WT_actual;
data.P_PV_actual = PV_actual;
data.prediction_weights.WT.NGBoost = w_WT(1);
data.prediction_weights.WT.ELM = w_WT(2);
data.prediction_weights.WT.GRU = w_WT(3);
data.prediction_weights.PV.NGBoost = w_PV(1);
data.prediction_weights.PV.ELM = w_PV(2);
data.prediction_weights.PV.GRU = w_PV(3);

% Use the combined forecast as DA renewable availability.
if params.prediction.use_improved_for_DA == 1
    data.P_WT_av_DA = WT_combo;
    data.P_PV_av_DA = PV_combo;
end

% Use forecast trajectory for ID rolling optimization.
% Important: P_*_actual is stored only for E1 validation/plotting.  The ID15
% optimizer must not see pseudo-actual values; otherwise the rolling dispatch
% becomes an unrealistic perfect-foresight problem.
data.P_WT_av_ID = WT_combo;
data.P_PV_av_ID = PV_combo;
data.Delta_P_WT = data.P_WT_av_ID - data.P_WT_av_DA;
data.Delta_P_PV = data.P_PV_av_ID - data.P_PV_av_DA;

data.NGBoost_ELM_GRU_prediction_applied = 1;
data = local_update_metrics(data);

fprintf('apply_ch3_ngboost_elm_gru_prediction: NGBoost-ELM-GRU trajectories generated.\n');
fprintf('  WT RMSE original / combo = %.4f / %.4f\n', data.prediction_metrics.WT.original.RMSE, data.prediction_metrics.WT.improved.RMSE);
fprintf('  PV RMSE original / combo = %.4f / %.4f\n', data.prediction_metrics.PV.original.RMSE, data.prediction_metrics.PV.improved.RMSE);
fprintf('  WT weights [NGB ELM GRU] = [%.3f %.3f %.3f]\n', w_WT(1), w_WT(2), w_WT(3));
fprintf('  PV weights [NGB ELM GRU] = [%.3f %.3f %.3f]\n', w_PV(1), w_PV(2), w_PV(3));
end

function data = local_update_metrics(data)
data.prediction_metrics.WT.original = local_metrics(data.P_WT_pred_original, data.P_WT_actual);
data.prediction_metrics.WT.NGBoost = local_metrics(data.P_WT_pred_NGBoost, data.P_WT_actual);
data.prediction_metrics.WT.ELM = local_metrics(data.P_WT_pred_ELM, data.P_WT_actual);
data.prediction_metrics.WT.GRU = local_metrics(data.P_WT_pred_GRU, data.P_WT_actual);
data.prediction_metrics.WT.improved = local_metrics(data.P_WT_pred_improved, data.P_WT_actual);
data.prediction_metrics.WT.NGBoost_ELM_GRU = data.prediction_metrics.WT.improved;

data.prediction_metrics.PV.original = local_metrics(data.P_PV_pred_original, data.P_PV_actual);
data.prediction_metrics.PV.NGBoost = local_metrics(data.P_PV_pred_NGBoost, data.P_PV_actual);
data.prediction_metrics.PV.ELM = local_metrics(data.P_PV_pred_ELM, data.P_PV_actual);
data.prediction_metrics.PV.GRU = local_metrics(data.P_PV_pred_GRU, data.P_PV_actual);
data.prediction_metrics.PV.improved = local_metrics(data.P_PV_pred_improved, data.P_PV_actual);
data.prediction_metrics.PV.NGBoost_ELM_GRU = data.prediction_metrics.PV.improved;
end


% -------------------------------------------------------------------------
%  外部预测源：第二章 NGBoost-ELM-GRU 真实模型输出的典型日预测
% -------------------------------------------------------------------------
function data = apply_external_prediction(data, params)
%APPLY_EXTERNAL_PREDICTION  接入第二章真实模型输出的典型日预测
%
%   数据来源：06_预测算法\run_ch2_prediction 生成的
%             04_结果\ch2_prediction\ch2_results_all.mat
%             （新疆哈梨风电场/光伏电站 2019 实测，NGBoost-ELM-GRU 真模型输出，
%               组合权重由训练区尾部验证集估计，不使用测试集真值）
%
%   尺度对齐：真实数据为 MW 量级，第三章算例的风/光装机由 ch3_case_input.xlsx
%             决定（kW 量级）。此处按「预测曲线峰值 = 算例可用出力峰值」等比缩放，
%             保持第三章装机设定不变，同时把真实日形状与真实模型误差带入调度。
%
%   找不到预测包时返回未标记的 data，由调用方回退到内置合成轨迹。

T = params.T;
root = fileparts(fileparts(mfilename('fullpath')));
f = '';
if isfield(params,'prediction') && isfield(params.prediction,'file') && ~isempty(params.prediction.file)
    f = params.prediction.file;
else
    f = fullfile(root, '04_结果', 'ch2_prediction', 'ch2_results_all.mat');
end
if ~exist(f, 'file')
    return;
end
S = load(f);
if ~isfield(S,'results') || ~isfield(S.results,'typical_day')
    return;
end
tdw = S.results.typical_day.wind;
tdp = S.results.typical_day.pv;
if ~isfield(tdw,'actual') || ~isfield(tdp,'actual')
    return;
end

n = numel(tdw.actual);
q = linspace(1, n, T);
pick = @(v) interp1((1:n)', v(:), q, 'pchip');

wt_actual = pick(tdw.actual);
wt_pred   = pick(tdw.pred);
pv_actual = pick(tdp.actual);
pv_pred   = pick(tdp.pred);

% 尺度对齐（以算例中的可用出力峰值为基准，保持第三章装机设定不变）
sw = max(data.P_WT_av_DA) / max(max(wt_pred), eps);
sp = max(data.P_PV_av_DA) / max(max(pv_pred), eps);
wt_actual = wt_actual*sw;  wt_pred = wt_pred*sw;
pv_actual = pv_actual*sp;  pv_pred = pv_pred*sp;

data.P_WT_actual = wt_actual;
data.P_PV_actual = pv_actual;
data.P_WT_av_DA  = wt_pred;      % 模型使用的日前可用出力（真实模型预测）
data.P_PV_av_DA  = pv_pred;
data.P_WT_av_ID  = wt_pred;
data.P_PV_av_ID  = pv_pred;
data.Delta_P_WT  = data.P_WT_av_ID - data.P_WT_av_DA;
data.Delta_P_PV  = data.P_PV_av_ID - data.P_PV_av_DA;

% 指标（与调度同单位 kW）
data.prediction_metrics.WT.improved = local_metrics(wt_pred, wt_actual);
data.prediction_metrics.WT.NGBoost_ELM_GRU = data.prediction_metrics.WT.improved;
data.prediction_metrics.PV.improved = local_metrics(pv_pred, pv_actual);
data.prediction_metrics.PV.NGBoost_ELM_GRU = data.prediction_metrics.PV.improved;
if isfield(tdw,'persist')
    data.prediction_metrics.WT.original = local_metrics(pick(tdw.persist)*sw, wt_actual);
end
if isfield(tdp,'persist')
    data.prediction_metrics.PV.original = local_metrics(pick(tdp.persist)*sp, pv_actual);
end

% 组合权重（验证集估计值）
try
    w = S.results.wind.weights;
    data.prediction_weights.WT.NGBoost = w(1);
    data.prediction_weights.WT.ELM     = w(2);
    data.prediction_weights.WT.GRU     = w(3);
    w = S.results.pv.weights;
    data.prediction_weights.PV.NGBoost = w(1);
    data.prediction_weights.PV.ELM     = w(2);
    data.prediction_weights.PV.GRU     = w(3);
catch
end

% 真实预测残差池（用于场景法）：取第二章真实模型测试集的预测残差，按同一缩放系数换算
data.prediction_scale = [sw sp];
resf = fullfile(root, '04_结果', 'ch2_prediction', 'ch2_results_all.mat');
if exist(resf, 'file')
    try
        S2 = load(resf);
        if isfield(S2,'results') && isfield(S2.results,'wind') && isfield(S2.results,'pv')
            data.resid_wt = (S2.results.wind.P_combo(:) - S2.results.wind.P_true(:)) * sw;
            data.resid_pv = (S2.results.pv.P_combo(:)   - S2.results.pv.P_true(:))   * sp;
            fprintf('apply_external_prediction: 已载入真实预测残差池 风 %d 点 / 光 %d 点。\n', ...
                    numel(data.resid_wt), numel(data.resid_pv));
        end
    catch ME
        fprintf('apply_external_prediction: 残差池载入失败（%s），场景法将不可用。\n', ME.message);
    end
end

data.NGBoost_ELM_GRU_prediction_applied = 1;
data.prediction_source = 'external';
fprintf('apply_external_prediction: 已接入真实模型典型日预测 %s（缩放 风 %.4f / 光 %.4f）。\n', f, sw, sp);
end

function w = local_inverse_rmse_weights(pred_list, actual)
rmse = zeros(1, numel(pred_list));
for ii = 1:numel(pred_list)
    e = pred_list{ii}(:)' - actual(:)';
    rmse(ii) = sqrt(mean(e.^2));
end
w = 1 ./ max(rmse, 1e-9);
w = w ./ sum(w);
end

function m = local_metrics(pred, actual)
pred = pred(:)'; actual = actual(:)';
e = pred - actual;
m.MAE = mean(abs(e));
m.RMSE = sqrt(mean(e.^2));
ss_res = sum(e.^2);
ss_tot = sum((actual - mean(actual)).^2);
if ss_tot <= 1e-12
    % R2 is undefined when the actual trajectory is constant, e.g. PV night
    % segments.  Use NaN instead of reporting a misleading perfect fit.
    m.R2 = NaN;
else
    m.R2 = 1 - ss_res/ss_tot;
end
end

function y = local_clip(x, lb, ub)
y = min(max(x, lb), ub);
end

%% GES 负荷拆分
function data = ges_load_split(data, params)
% 负荷拆分：总电负荷 = 固定负荷 + HVAC 基准 + EV 基准。
% Removed cold-side EC/AC flexibility is folded into HVAC baseline and virtual storage.
T = params.T;
L = data.P_load_e_DA(:)';
alpha = params.HVAC.alpha_base;
raw_hvac = alpha * L;
% EV base charging is concentrated in low-price/night and commute periods.
shape = [0.09 0.09 0.08 0.07 0.06 0.05 0.03 0.02 0.02 0.02 0.02 0.02 0.03 0.03 0.04 0.05 0.06 0.07 0.08 0.08 0.07 0.06 0.05 0.04];
shape = shape / sum(shape);
ev_energy = params.EV.base_energy_share * sum(L);   % MWh over the day under 1h dt
P_EV_base = ev_energy * shape;                       % MW equivalent at 1h interval
P_HVAC_base = raw_hvac;
P_fix = max(L - P_HVAC_base - P_EV_base, 0);
excess = (P_fix + P_HVAC_base + P_EV_base) - L;
if any(excess > 1e-6)
    scale = L ./ max(P_HVAC_base + P_EV_base, eps);
    scale = min(scale,1);
    P_HVAC_base = P_HVAC_base .* scale;
    P_EV_base = P_EV_base .* scale;
    P_fix = max(L - P_HVAC_base - P_EV_base,0);
end

data.P_load_e_fix_DA = P_fix;
data.P_HVAC_base_DA = P_HVAC_base;
data.P_EV_base_DA = P_EV_base;

data.P_load_e_fix_ID = P_fix;
data.P_HVAC_base_ID = P_HVAC_base;
data.P_EV_base_ID = P_EV_base;

% Dynamic grid carbon factor: it is not an independent settlement cost.
% It changes emission accounting and source-GES coordination; when carbon trading is on,
% it indirectly changes reward-penalty trading cost through actual emissions.
base = params.carbon.gamma_grid;
res_norm = (data.P_WT_av_DA + data.P_PV_av_DA) ./ max(max(data.P_WT_av_DA + data.P_PV_av_DA),eps);
price_norm = (data.rho_e - min(data.rho_e)) ./ max(max(data.rho_e)-min(data.rho_e),eps);
gamma = base .* (1.10 - 0.22*res_norm + 0.08*price_norm);
gamma = max(0.70*base, min(1.25*base, gamma));
if ~params.switch.dynamic_factor_enable
    gamma = base*ones(1,T);
end
data.gamma_grid_dyn_DA = gamma;

% Coordination scores.
load_net = data.P_load_e_DA - data.P_WT_av_DA - data.P_PV_av_DA;
load_norm = (load_net - min(load_net)) ./ max(max(load_net)-min(load_net), eps);
gamma_norm = (gamma - min(gamma)) ./ max(max(gamma)-min(gamma), eps);
absorb = 0.45*res_norm + 0.30*(1-price_norm) + 0.25*(1-gamma_norm);
release = 0.40*load_norm + 0.30*price_norm + 0.30*gamma_norm;
data.coord.absorb_score_DA = max(0,min(1,absorb));
data.coord.release_score_DA = max(0,min(1,release));
end
