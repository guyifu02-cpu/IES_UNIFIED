function p = set_params(scenario)
%CH3_PARAMS 第三章唯一参数入口（合并原 params_base / apply_scenario / apply_ges_ablation / make_carbon_ladder）
%
%   p = set_params()            基准参数
%   p = set_params(s)           应用场景 s（开关/碳价/配额/价格等）
%
%   单位：功率 kW、能量 kWh、碳 kg、成本 元、时间 h、天然气 kWh（热值）

if nargin < 1 || isempty(scenario), scenario = struct(); end
if ischar(scenario), scenario = struct('name', scenario); end
if ~isstruct(scenario), scenario = struct(); end

%PARAMS_BASE  第三章模型唯一参数源（v2 单链）
%
%  单位约定（全文统一）
%    功率          kW
%    电量/能量     kWh
%    碳排放        kg
%    成本          元
%    时间          h
%    天然气        kWh（热值口径）
%
%  规则：所有数字只允许出现在本文件；求解器与其他函数一律读取 parameters。
%        场景差异只能通过 apply_scenario 修改开关与少量参数。

%% 0 单位制（全工程唯一约定，任何函数不得再做隐式换算）
%   功率 kW | 能量 kWh | 碳排放 kg | 成本 元 | 时间 h | 天然气 kWh（热值）
%   结果结构体一律保存基础单位；kg→t、元→万元 只允许在显示层（plotkit）转换。

%% 1 时间尺度
p.T = 24;
p.dt = 1;
p.time = 1:p.T;

%% 2 日内滚动（15 min）
p.ID15.T = 96;
p.ID15.dt = 0.25;
p.ID15.H = 16;            % 4 h 滚动窗口
p.ID15.xi_scale = 0.45;

%% 3 求解器
p.solver.name = 'intlinprog';
p.solver.verbose = 1;
p.solver.time_limit = 300;
p.solver.mipgap = 1e-4;
p.audit.strict = 1;         % 自检不通过时终止算例（此前仅打印，结果照常产出）

%% 4 开关（由 apply_scenario 覆盖）
p.switch = struct( ...
    'carbon_trading_enable', 1, ...
    'dynamic_factor_enable', 1, ...
    'ccs_p2g_enable',        1, ...
    'ges_enable',            1, ...
    'prediction_enable',     1);

%% 5 价格 [元/kWh]
p.price.rho_e = [0.42*ones(1,7), 0.72*ones(1,4), 1.40*ones(1,3), 0.72*ones(1,3), 1.40*ones(1,4), 0.42*ones(1,3)];  % 谷 0.42/平 0.72/峰 1.40，峰谷比 3.33
%   分段结构（湛国华表 3-1）：谷 23:00-07:00（h24,h1-7）、平 07:00-11:00（h8-11）与 14:00-18:00（h15-17）、
%   峰 11:00-14:00（h12-14）与 18:00-22:00（h18-21）；晚高峰与负荷峰值 h19 对齐，CHP 联产才有替代对象。
p.price.rho_s = 0.35*ones(1,p.T);
p.price.rho_g = 0.30;     % 天然气 [元/kWh]（低位热值 9.97 kWh/m³：3.0 元/m³≈0.30；张亮 2.20→0.22、姜成伟 3.30→0.33）

%% 6 预测偏差幅值
p.xi.WT = 0.15;
p.xi.PV = 0.10;

%% 7 碳排放与碳交易
p.carbon.gamma_grid    = 0.58;    % 购电排放因子 [kg/kWh]
p.carbon.gamma_gas     = 0.202;   % 燃气排放因子 [kg/kWh]
p.carbon.gamma_grid_q  = 0.55;    % 购电配额系数（实际排放因子 0.58 的 95%，配额具约束力）
p.carbon.gamma_gas_q   = 0.19;    % 燃气配额系数（实际排放因子 0.202 的 94%）
p.carbon.gamma_P2G_CO2 = 0.198;  % P2G 产气所需的 CO2 [kg/kWh 燃气]（CH4 + 2H2O 计量：1 kWh = 3.6MJ = 4.49mol -> 4.49*44g = 197.5 g）
p.carbon.base_price    = 0.2;    % 基准碳价 [元/kg]
p.carbon.reward_ratio  = 0.48;    % 奖励比例
p.carbon.reward_discount = 0.45;  % 奖励折减系数
p.carbon.step_length   = 5000;    % 阶梯宽度 [kg]
p.carbon.penalty_growth = 0.25;   % 阶梯碳价递增比例 25%（张志凡）
p.carbon.roll_gain     = 0.03;    % 滚动反馈增益
p.carbon.quota_floor_ratio = 0.93;
p.carbon.window_budget_weight = 0.02; % 窗口整碳预算偏差惩罚 [元/kg]
p.carbon.reward_cap    = 1200;    % 奖励上限 [元]（阶梯理论最大奖励 3480 元，取 1200 使其可生效）
p.carbon.reward_cap_enable = 1;

%% 8 运维成本 [元/kWh]
p.om.WT   = 0.020;
p.om.PV   = 0.020;
p.om.CHP  = 0.052;
p.om.GB   = 0.020;
p.om.P2G  = 0.075;
p.om.BES  = 0.010;
p.om.HVAC = 0.006;
p.om.EV   = 0.008;

%% 9 弃电惩罚 [元/kWh]
p.cur.WT = 0.20;      % 元/kWh（湛国华 0.2）
p.cur.PV = 0.20;      % 元/kWh（湛国华 0.2）

%% 10 电网与气网
p.grid.P_buy_max  = 6400;   % kW（接入容量；本算例峰值购电 3325 kW，上限不再全程卡死，同时保留应对预测误差的余量）
p.grid.P_sell_max = 4400;   % kW
p.gas.G_buy_max   = 12000;  % kWh（管道供气能力，约 1.18 倍满载需求 ≈10210 kWh/h，避免冗余数倍与虚假瓶颈）

%% 11 CHP
p.CHP.Pe_min = 780;        % kW（最小出力率 30%，SAA）
p.CHP.min_up = 2;            % 最小开机时间 [h]
p.CHP.min_down = 2;          % 最小停机时间 [h]
p.CHP.Pe_max = 2600;        % kW（额定点电出力）
p.CHP.Ph_min = 520;        % kW（与固定热电比一致的最小出力）
p.CHP.Ph_max = 1734.2;      % kW（= hp_ratio * Pe_max = 0.667*2600，必须与固定热电比一致，否则会隐含压低 Pe 上限）

p.CHP.g0  = 0;
p.CHP.ae  = 2.22;           % 电出力耗气系数 [kWh 气/kWh 电]（= 1/发电效率 0.45，张亮表 3.x）
p.CHP.hp_ratio = 0.667;      % 固定热电比 Ph/Pe = (气-热转换效率 0.30)/(发电效率 0.45)（张亮表 3.x）
p.CHP.R_e_up   = 1600;
p.CHP.R_e_down = 1600;
p.CHP.R_h_up   = 1800;
p.CHP.R_h_down = 1800;
p.CHP.on_cost  = 400;        % 元/次（与 2.6 MW 机组规模匹配）
p.CHP.off_cost = 150;        % 元/次

%% 12 燃气锅炉
p.GB.Ph_min = 900;        % kW（最小出力率 30%）
p.GB.min_up = 1;
p.GB.min_down = 1;
p.GB.Ph_max = 3000;         % kW（燃气锅炉常规供热设备）
p.GB.eta    = 0.95;      % 气-热转换效率（张亮表 3.x）
p.GB.R_up   = 2000;
p.GB.R_down = 2000;
p.GB.on_cost  = 8;
p.GB.off_cost = 4;

%% 13 P2G
p.P2G.P_min = 300;        % kW（最小出力率 20%）
p.P2G.min_up = 1;
p.P2G.min_down = 1;
p.P2G.P_max = 1500;         % kW
p.P2G.eta   = 0.70;      % 电-气转化效率（碱性电解槽 70%~80%，湛国华）
p.P2G.R_up   = 900;
p.P2G.R_down = 900;
p.P2G.on_cost  = 120;
p.P2G.off_cost = 60;

%% 14 CCS
p.CCS.capture_rate  = 0.90;
p.CCS.P_max         = 1600;    % kW
p.CCS.energy_per_kg = 0.18;    % kWh/kg 捕集能耗（= 180 kWh/tCO2，胺法常规区间）
p.CCS.capture_cost  = 0.01;    % 元/kg（不含能耗的运行成本；含能耗的边际成本 0.0906 < 奖励价 0.096，避免碳交易成本恒为 0）
p.CCS.storage_cost  = 0.01;    % 元/kg
p.CCS.storage_max   = 2000;    % 储碳罐容量 [kg/日]（CCS 捕集的 CO2 必须经 P2G 消纳或入库，储罐有限则 CCS 出力受限）
p.CCS.use_cost      = 0.005;   % 元/kg
p.CCS.capture_scope = 'gas';   % 'gas'：只捕燃气侧；'total'：捕总排放

%% 15 蓄电池储能
p.BES.E_min   = 400;
p.BES.E_max   = 2400;       % kWh（≈日用电量的 2.3%，2 h 满功率）
p.BES.E_init  = 1200;
p.BES.E_final = 840;
p.BES.P_ch_max  = 800;      % kW（≈电负荷峰值的 13.6%）
p.BES.P_dis_max = 800;      % kW
p.BES.eta_ch  = 0.95;
p.BES.eta_dis = 0.95;
p.BES.eps_track = 120;   % 终端恢复容差 [kWh]（原 520 过大，末端恒卡在下边界）

%% 16 HVAC 虚拟储能
p.HVAC.alpha_base = 0.30;
p.HVAC.P_ch_max  = 450;
p.HVAC.P_dis_max = 450;
p.HVAC.E_min  = -900;
p.HVAC.E_max  =  900;       % kWh
p.HVAC.E_init = 0;
p.HVAC.E_final = -450;
p.HVAC.eta_ch  = 0.92;
p.HVAC.eta_dis = 0.92;
p.HVAC.P_actual_min_ratio = 0.85;
p.HVAC.P_actual_max_ratio = 1.15;
p.HVAC.eps_track = 60;   % 终端恢复容差 [kWh]

%% 17 EV 移动储能
p.EV.E_min  = 480;
p.EV.E_max  = 2400;         % kWh
p.EV.E_init = 1200;
p.EV.E_target = 1872;
p.EV.P_ch_max  = 560;       % kW
p.EV.P_dis_max = 680;       % kW
p.EV.eta_ch  = 0.92;
p.EV.eta_dis = 0.92;
p.EV.gap_penalty = 1.2;
p.EV.v2g_degradation = 0.01;
p.EV.base_energy_share = 0.022;   % EV 车队日基准充电量 ≈ 电池容量 2400 kWh（原 0.06 对应 6352 kWh，是电池容量的 2.6 倍，口径不自洽）

%% 18 协同调节项
p.coord.weight = 0.01;
p.coord.w_p2g  = 0.55;
p.coord.w_bch  = 0.65;
p.coord.w_bdis = 0.65;
p.coord.w_hch  = 0.40;
p.coord.w_hdis = 0.40;
p.coord.w_ech  = 0.42;
p.coord.w_edis = 0.62;

%% 19 综合需求响应（可削减负荷）
p.DR.enable = 1;
p.DR.frac_e = 0.05;        % 电负荷可削减比例（湛国华：可替换负荷取各负荷量的 5%）
p.DR.frac_h = 0.05;        % 热负荷可削减比例
p.DR.comp_e = 0.10;        % 电负荷削减补偿 [元/kWh]（湛国华 0.1 元/kW）
p.DR.comp_h = 0.10;        % 热负荷削减补偿 [元/kWh]

%% 20 日内偏差惩罚系数
p.dev.P_buy     = 0.10;
p.dev.P_CHP_e   = 0.075;
p.dev.P_CHP_h   = 0.055;
p.dev.P_P2G     = 0.09;
p.dev.G_buy     = 0.03;
p.dev.BES       = 0.045;
p.dev.HVAC      = 0.05;
p.dev.EV        = 0.016;
p.dev.BES_terminal = 1.35;
p.dev.HVAC_terminal = 1.55;
p.dev.EV_terminal   = 0.9;
p.dev.window_decay = 0.5;      % 滚动窗口内后续步偏差惩罚的递减系数

%% 20 预测模块（NGBoost-ELM-GRU）
p.prediction.enable = 1;
p.prediction.use_improved_for_DA = 1;
p.prediction.source = 'external';   % 'external' 用第二章真实模型输出；'synthetic' 用内置形状函数
p.prediction.file   = '';            % 留空则读 04_结果\ch2_prediction\ch2_results_all.mat
p.prediction.actual_shape_scale_wt = 1.2;
p.prediction.actual_shape_scale_pv = 1.35;

%% 21 论文口径
%   算例数据已按工程规模直接给出（01_模型\data\ch3_case_input.xlsx），
%   不再使用任何数据放大倍数；需要改规模请直接修改数据表。
%   HVAC 基准占比由 HVAC.alpha_base 唯一决定（原 paper_alignment 强制 >=0.30 会使
%   该参数失效，并使 GES 消融的「折入固定负荷」注释与实际不符，已移除）。

%% 22 不确定性（场景法 + 机会约束）
p.unc.enable = 1;
p.unc.N = 30;              % 场景数（等概率）
p.unc.seed = 20261212;      % 随机种子（保证可复现）
p.unc.eps = 0.05;          % 机会约束：置信水平 1-eps = 95%
p.unc.reserve_enable = 1;  % 上调备用机会约束
p.unc.eval_enable = 1;     % 样本路径评价（确定性方案 vs 加备用方案）

%% 23 日前-日内压力衔接
p.bridge_pressure.enable = 1;
p.bridge_pressure.BES_terminal_ref = p.BES.E_final;   % 必须与日前终端一致（原为旧参数 1400，与 840 冲突）
p.bridge_pressure.HVAC_terminal_ref = -450;
p.bridge_pressure.EV_gap_max = 672;    % = E_target-E_init，保证缺口是软约束而非硬下限
p.bridge_pressure.EV_terminal_ref = 1872; % 与 EV.E_target 一致

%% 23 碳阶梯曲线
p = make_carbon_ladder(p);

p = apply_scenario(p, scenario);
validate_params(p);
end

function p = apply_scenario(p, s)
%APPLY_SCENARIO  场景配置：只允许修改开关与少量参数，不改模型结构
%
%  s 支持字段：
%    switch.ct / .dyn / .ccs / .ges / .pred   逻辑开关
%    carbon_price_factor 基准碳价倍数
%    step_length         阶梯宽度 [kg]
%    reward_cap          奖励上限 [元]，Inf 表示不封顶
%    reward_discount     奖励折减系数
%    quota_factor        配额系数倍数
%    name                场景名

if nargin < 2 || isempty(s)
    s = struct();
end

% ---------- 开关 ----------
if isfield(s,'switch')
    sw = s.switch;
    map = {'ct','carbon_trading_enable'; 'dyn','dynamic_factor_enable'; ...
           'ccs','ccs_p2g_enable'; 'ges','ges_enable'; 'pred','prediction_enable'};
    for i = 1:size(map,1)
        if isfield(sw, map{i,1})
            p.switch.(map{i,2}) = double(logical(sw.(map{i,1})));
        end
    end
end

% ---------- GES 消融（G0~G3） ----------
if isfield(s,'ges_case') && ~isempty(s.ges_case)
    p = apply_ges_ablation(p, s.ges_case);
end

% ---------- 碳价倍数 ----------
if isfield(s,'carbon_price_factor') && ~isempty(s.carbon_price_factor) ...
        && s.carbon_price_factor ~= 1
    p.carbon.base_price = p.carbon.base_price * s.carbon_price_factor;
end

% ---------- 阶梯宽度 ----------
if isfield(s,'step_length') && ~isempty(s.step_length)
    p.carbon.step_length = s.step_length;
end

% ---------- 奖励上限 ----------
if isfield(s,'reward_cap')
    if isinf(s.reward_cap)
        p.carbon.reward_cap_enable = 0;
    else
        p.carbon.reward_cap = s.reward_cap;
        p.carbon.reward_cap_enable = 1;
    end
end

% ---------- 奖励折减（直接由阶梯生成函数使用） ----------
if isfield(s,'reward_discount') && ~isempty(s.reward_discount)
    p.carbon.reward_discount = s.reward_discount;
end

% ---------- 配额系数 ----------
if isfield(s,'quota_factor') && ~isempty(s.quota_factor)
    p.carbon.gamma_grid_q = p.carbon.gamma_grid_q * s.quota_factor;
    p.carbon.gamma_gas_q  = p.carbon.gamma_gas_q  * s.quota_factor;
end

% ---------- 重建阶梯 ----------
p = make_carbon_ladder(p);



if isfield(s,'name') && ~isempty(s.name)
    p.scenario_name = s.name;
else
    p.scenario_name = 'base';
end
end


function params = apply_ges_ablation(params, case_key)
%APPLY_CH3_GES_ABLATION_CASE  Configure GES resource ablation cases.
%
% Cases:
%   'G0_no_GES' or 'none'          : no BES/HVAC/EV flexibility;
%   'G1_BES_only' or 'bes'         : BES only;
%   'G2_BES_HVAC' or 'bes_hvac'    : BES + HVAC;
%   'G3_full_GES' or 'full'        : BES + HVAC + EV.
%
% Important modelling convention:
%   Disabled HVAC/EV flexible baselines are folded into fixed electric load
%   by setting alpha_base/base_energy_share to zero before load split. This
%   preserves total electric demand and avoids falsely removing load.
%
% MATLAB R2018b compatible.

if nargin < 1 || isempty(params)
    return;
end
if nargin < 2 || isempty(case_key)
    case_key = 'G3_full_GES';
end

key = lower(strtrim(case_key));
key = strrep(key,'-','_');
key = strrep(key,' ','_');

% Defaults: full GES.
use_BES = 1; use_HVAC = 1; use_EV = 1; global_GES = 1;
label = 'BES+HVAC+EV';

switch key
    case {'g0_no_ges','no_ges','none','g0'}
        use_BES = 0; use_HVAC = 0; use_EV = 0; global_GES = 0; label = 'No GES';
    case {'g1_bes_only','bes_only','bes','g1'}
        use_BES = 1; use_HVAC = 0; use_EV = 0; global_GES = 1; label = 'BES only';
    case {'g2_bes_hvac','bes_hvac','g2'}
        use_BES = 1; use_HVAC = 1; use_EV = 0; global_GES = 1; label = 'BES+HVAC';
    case {'g3_full_ges','full_ges','bes_hvac_ev','full','g3'}
        use_BES = 1; use_HVAC = 1; use_EV = 1; global_GES = 1; label = 'BES+HVAC+EV';
    otherwise
        warning('Unknown GES ablation case "%s". Use full GES.', case_key);
        key = 'g3_full_ges';
end

fprintf('[CH3-GES-ABL] Applying GES ablation case: %s (%s).\n', key, label);

params.ges_ablation = struct();
params.ges_ablation.enable = 1;
params.ges_ablation.case_key = key;
params.ges_ablation.case_label = label;
params.ges_ablation.use_BES = use_BES;
params.ges_ablation.use_HVAC = use_HVAC;
params.ges_ablation.use_EV = use_EV;


%% BES switch
if isfield(params,'BES') && ~use_BES
    params.BES.P_ch_max = 0;
    params.BES.P_dis_max = 0;
    params.BES.E_final = params.BES.E_init;
    params.BES.eps_track = 0;
end

%% HVAC switch: if disabled, its baseline is not separated; it is folded into fixed load.
if isfield(params,'HVAC') && ~use_HVAC
    params.HVAC.alpha_base = 0;
    params.HVAC.P_ch_max = 0;
    params.HVAC.P_dis_max = 0;
    params.HVAC.E_min = 0;
    params.HVAC.E_max = 0;
    params.HVAC.E_init = 0;
    params.HVAC.E_final = 0;
    params.HVAC.eps_track = 0;
    params.HVAC.P_actual_min_ratio = 1;
    params.HVAC.P_actual_max_ratio = 1;
end

%% EV switch: if disabled, its managed charging baseline is folded into fixed load.
if isfield(params,'EV') && ~use_EV
    params.EV.base_energy_share = 0;
    params.EV.P_ch_max = 0;
    params.EV.P_dis_max = 0;
    params.EV.E_target = params.EV.E_init;
    params.EV.gap_penalty = 0;
    params.EV.v2g_degradation = 0;
end

%% Coordination terms for disabled resources
if isfield(params,'coord')
    if ~use_BES
        params.coord.w_bch = 0; params.coord.w_bdis = 0;
    end
    if ~use_HVAC
        params.coord.w_hch = 0; params.coord.w_hdis = 0;
    end
    if ~use_EV
        params.coord.w_ech = 0; params.coord.w_edis = 0;
    end
end

%% Terminal pressure references should not penalize disabled resources
if isfield(params,'bridge_pressure')
    if ~use_BES && isfield(params.bridge_pressure,'BES_terminal_ref')
        params.bridge_pressure.BES_terminal_ref = params.BES.E_init;
    end
    if ~use_HVAC && isfield(params.bridge_pressure,'HVAC_terminal_ref')
        params.bridge_pressure.HVAC_terminal_ref = 0;
    end
    if ~use_EV
        params.bridge_pressure.EV_gap_max = 0;
        params.bridge_pressure.EV_terminal_ref = params.EV.E_init;
    end
end

end


function p = make_carbon_ladder(p)
%MAKE_CARBON_LADDER  由碳价与阶梯参数重建奖惩型碳交易分段线性曲线
%
%  chi 单位 kg，phi 单位 元。
%  x>=0（超额）按基准价逐级增长（penalty_growth）；
%  x<0（盈余）按奖励比例给奖励并按 reward_discount 逐级折减，最低 0.15 倍；
%  奖励上限由 carbon.reward_cap 控制。

c = p.carbon;
L  = c.step_length;
p0 = c.base_price;
g  = c.penalty_growth;
r  = c.reward_ratio;
d  = c.reward_discount;

chi_max = 200000;
chi = -chi_max:L:chi_max;
if ~any(abs(chi) < 1e-9)
    chi = sort([chi, 0]);
end

phi = zeros(size(chi));
for i = 1:numel(chi)
    x = chi(i);
    if x >= 0
        n = floor(x / L);
        rem = x - n*L;
        cost = 0;
        for k = 0:n-1
            cost = cost + L*p0*(1 + g*k);
        end
        cost = cost + rem*p0*(1 + g*n);
        phi(i) = cost;
    else
        y = -x;
        n = floor(y / L);
        rem = y - n*L;
        credit = 0;
        for k = 0:n-1
            credit = credit + L*p0*r*max(0.15, 1 - d*k);
        end
        credit = credit + rem*p0*r*max(0.15, 1 - d*n);
        phi(i) = -credit;
    end
end

if isfield(c,'reward_cap_enable') && c.reward_cap_enable
    phi = max(phi, -c.reward_cap);
end

p.carbon.chi = chi;
p.carbon.phi = phi;
end


function validate_params(p)
%VALIDATE_PARAMS  参数一致性与单位体检（只报告，不改参数）
%
%   检查三类问题：
%     1) 单位/量纲：效率必须在 (0,1]；气价须能与元/m3 换算对齐；CO2 消耗系数须在化学计量窗内
%     2) 内部一致：终端参考值、热电比与容量上限、阶梯凸性、最小出力与额定出力
%     3) 容量匹配：气/电网容量不得成为虚假瓶颈，也不得冗余数倍
%
%   输出到命令窗口。硬性冲突（单位/终端）用 WARN，设计取舍类用 NOTE。

issues = {};

%% 1 单位与效率
eff = {1/p.CHP.ae, p.GB.eta, p.P2G.eta, p.BES.eta_ch, p.BES.eta_dis, ...
       p.HVAC.eta_ch, p.HVAC.eta_dis, p.EV.eta_ch, p.EV.eta_dis, p.CCS.capture_rate};
nm  = {'1/CHP.ae','GB.eta','P2G.eta','BES.eta_ch','BES.eta_dis', ...
       'HVAC.eta_ch','HVAC.eta_dis','EV.eta_ch','EV.eta_dis','CCS.capture_rate'};
for i = 1:numel(eff)
    if ~(eff{i} > 0 && eff{i} <= 1)
        issues{end+1} = sprintf('效率越界：%s = %.4f（应在 (0,1]）', nm{i}, eff{i}); %#ok<AGROW>
    end
end

% 气价：元/kWh 与元/m3 的换算（NG 低位热值 9.97 kWh/m3）
g_m3 = p.price.rho_g * 9.97;
if p.price.rho_g > 0.5
    issues{end+1} = sprintf(['气价 %.2f 元/kWh 相当于 %.1f 元/m3，' ...
        '高于国内工业气价 2.2~3.5 元/m3；若沿用文献元/m3 值请按 9.97 kWh/m3 换算'], ...
        p.price.rho_g, g_m3);
end

% CO2 化学计量：1 kWh CH4 = 4.49 mol -> 0.198 kg CO2
if p.carbon.gamma_P2G_CO2 < 0.15 || p.carbon.gamma_P2G_CO2 > 0.22
    issues{end+1} = sprintf('gamma_P2G_CO2 = %.3f kg/kWh 偏离化学计量 0.198', ...
        p.carbon.gamma_P2G_CO2);
end

%% 2 内部一致
if isfield(p,'bridge_pressure') && p.bridge_pressure.enable
    if abs(p.bridge_pressure.BES_terminal_ref - p.BES.E_final) > 1e-9
        issues{end+1} = sprintf('BES 终端不一致：bridge=%.1f vs E_final=%.1f', ...
            p.bridge_pressure.BES_terminal_ref, p.BES.E_final);
    end
    if abs(p.bridge_pressure.HVAC_terminal_ref - p.HVAC.E_final) > 1e-9
        issues{end+1} = sprintf('HVAC 终端不一致：bridge=%.1f vs E_final=%.1f', ...
            p.bridge_pressure.HVAC_terminal_ref, p.HVAC.E_final);
    end
    if abs(p.bridge_pressure.EV_terminal_ref - p.EV.E_target) > 1e-9
        issues{end+1} = sprintf('EV 终端不一致：bridge=%.1f vs E_target=%.1f', ...
            p.bridge_pressure.EV_terminal_ref, p.EV.E_target);
    end
end

if isfield(p.CHP,'hp_ratio')
    ph = p.CHP.hp_ratio * p.CHP.Pe_max;
    if abs(p.CHP.Ph_max - ph) > 1e-6
        issues{end+1} = sprintf('CHP 热上限 %.1f 与 hp_ratio*Pe_max = %.1f 不一致（会隐含压低 Pe 上限）', ...
            p.CHP.Ph_max, ph);
    end
    if p.CHP.hp_ratio * p.CHP.Pe_min > p.CHP.Ph_max + 1e-9
        issues{end+1} = 'CHP 最小电出力的对应热出力超过热上限，存在不可行区间';
    end
end

if p.CHP.Pe_min > p.CHP.Pe_max, issues{end+1} = 'CHP.Pe_min > Pe_max'; end
if p.GB.Ph_min  > p.GB.Ph_max,  issues{end+1} = 'GB.Ph_min > Ph_max'; end
if p.P2G.P_min  > p.P2G.P_max,  issues{end+1} = 'P2G.P_min > P_max'; end

% 碳阶梯凸性（SOS2 合法前提）
sl = diff(p.carbon.phi) ./ diff(p.carbon.chi);
if any(diff(sl) < -1e-9)
    issues{end+1} = '碳阶梯斜率非单调（非凸），SOS2 表示不合法';
end

%% 3 容量匹配
gas_full = p.CHP.ae*p.CHP.Pe_max + p.GB.Ph_max/p.GB.eta + 1280;
if p.gas.G_buy_max < gas_full
    issues{end+1} = sprintf('气网容量 %.0f < 满载需求 %.0f，会形成虚假瓶颈', p.gas.G_buy_max, gas_full);
elseif p.gas.G_buy_max > 1.5*gas_full
    issues{end+1} = sprintf('气网容量 %.0f 是满载需求的 %.1f 倍，偏冗余（满载约 %.0f）', ...
        p.gas.G_buy_max, p.gas.G_buy_max/gas_full, gas_full);
end

%% 4 机制是否空转（NOTE 级）
marg_ccs = p.CCS.capture_cost + p.CCS.use_cost + p.CCS.energy_per_kg*min(p.price.rho_e);
s_rew = p.carbon.base_price * p.carbon.reward_ratio;
s_pen = p.carbon.base_price;
if marg_ccs > s_rew && marg_ccs < s_pen
    issues{end+1} = sprintf(['CCS 边际成本 %.4f 落在碳价折点两侧（奖励 %.4f / 惩罚 %.4f）之间：' ...
        '基准解会停在 DeltaE=0，碳交易成本恒为 0'], marg_ccs, s_rew, s_pen);
end

%% 输出
if ~isempty(issues)
    fprintf('\n[set_params] 参数体检：%d 项待确认\n', numel(issues));
    for i = 1:numel(issues)
        fprintf('  %d) %s\n', i, issues{i});
    end
    fprintf('\n');
end
end




