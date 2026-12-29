function [DA_result, DA_status] = solve_day_ahead(data, params)
% 日前调度求解器：变量 → 约束 → 目标 → 求解 → 结果整理
DA_result = struct();
DA_status = struct('success', false, 'problem', [], 'message', '', 'solvertime', NaN);

fprintf('solve_day_ahead: 构建日前 MILP ...\n');
vars       = build_variables_DA(params);
Constraints = build_constraints_DA(vars, data, params);
Objective  = build_objective_DA(vars, params);

ops = local_intlinprog_options(params);
fprintf('solve_day_ahead: 求解器 intlinprog...\n');
diagnostics = optimize(Constraints, Objective, ops);

DA_status.problem    = diagnostics.problem;
DA_status.message    = diagnostics.info;
DA_status.solvertime = diagnostics.solvertime;
if diagnostics.problem ~= 0
    fprintf('solve_day_ahead 求解失败: %s\n', diagnostics.info);
    return;
end
DA_status.success = true;

DA_result = pack_da_result(vars, params, diagnostics);
print_da_summary(DA_result);
end

% =========================================================================
%  变量
% =========================================================================
function vars = build_variables_DA(params)
% 日前变量：按“源 → 设备 → 储能 → 购能 → 碳 → 成本”顺序定义
T = params.T;
R = numel(params.carbon.chi);
vars = struct();

% 新能源
vars.P_WT = sdpvar(1, T, 'full'); vars.P_PV = sdpvar(1, T, 'full');
vars.P_WT_cur = sdpvar(1, T, 'full'); vars.P_PV_cur = sdpvar(1, T, 'full');

% CHP
vars.P_CHP_e = sdpvar(1, T, 'full'); vars.P_CHP_h = sdpvar(1, T, 'full'); vars.G_CHP = sdpvar(1, T, 'full');
vars.u_CHP = binvar(1, T, 'full'); vars.y_CHP = binvar(1, T, 'full'); vars.z_CHP = binvar(1, T, 'full');

% GB
vars.P_GB_h = sdpvar(1, T, 'full'); vars.G_GB = sdpvar(1, T, 'full');
vars.u_GB = binvar(1, T, 'full'); vars.y_GB = binvar(1, T, 'full'); vars.z_GB = binvar(1, T, 'full');

% P2G
vars.P_P2G_in = sdpvar(1, T, 'full'); vars.P_P2G_out = sdpvar(1, T, 'full');
vars.u_P2G = binvar(1, T, 'full'); vars.y_P2G = binvar(1, T, 'full'); vars.z_P2G = binvar(1, T, 'full');

% BES
vars.P_BES_ch = sdpvar(1, T, 'full'); vars.P_BES_dis = sdpvar(1, T, 'full'); vars.E_BES = sdpvar(1, T+1, 'full');
vars.u_BES_ch = binvar(1, T, 'full'); vars.u_BES_dis = binvar(1, T, 'full');

% HVAC
vars.P_HVAC_ch = sdpvar(1, T, 'full'); vars.P_HVAC_dis = sdpvar(1, T, 'full');
vars.P_HVAC_actual = sdpvar(1, T, 'full'); vars.E_HVAC = sdpvar(1, T+1, 'full');
vars.u_HVAC_ch = binvar(1, T, 'full'); vars.u_HVAC_dis = binvar(1, T, 'full');

% EV
vars.P_EV_ch = sdpvar(1, T, 'full'); vars.P_EV_dis = sdpvar(1, T, 'full'); vars.E_EV = sdpvar(1, T+1, 'full');
vars.u_EV_ch = binvar(1, T, 'full'); vars.u_EV_dis = binvar(1, T, 'full');
vars.EV_gap = sdpvar(1, 1, 'full');

% 购售电、购气
vars.P_buy = sdpvar(1, T, 'full'); vars.P_sell = sdpvar(1, T, 'full');
vars.u_buy = binvar(1, T, 'full'); vars.u_sell = binvar(1, T, 'full');
vars.G_buy = sdpvar(1, T, 'full');

% 排放、碳捕集与碳配额
vars.E_grid_em = sdpvar(1, T, 'full'); vars.E_gas_em = sdpvar(1, T, 'full');
vars.E_CO2_raw = sdpvar(1, T, 'full'); vars.E_CCS = sdpvar(1, T, 'full');
vars.E_CO2_use_P2G = sdpvar(1, T, 'full'); vars.E_CO2_store = sdpvar(1, T, 'full');
vars.E_CO2_net = sdpvar(1, T, 'full'); vars.P_CCS = sdpvar(1, T, 'full');
vars.E_tilde_t = sdpvar(1, T, 'full');
vars.E_em_total = sdpvar(1, 1, 'full'); vars.E_q = sdpvar(1, 1, 'full');
vars.Delta_E = sdpvar(1, 1, 'full'); vars.C_ct = sdpvar(1, 1, 'full'); vars.theta_ct = sdpvar(R, 1, 'full');

% 成本分项
vars.dr_e = sdpvar(1, T, 'full'); vars.dr_h = sdpvar(1, T, 'full');
vars.C_total = sdpvar(1, 1, 'full'); vars.C_buy = sdpvar(1, 1, 'full');
vars.C_om = sdpvar(1, 1, 'full'); vars.C_su = sdpvar(1, 1, 'full');
vars.C_cur = sdpvar(1, 1, 'full'); vars.C_CCS = sdpvar(1, 1, 'full');
vars.C_GES = sdpvar(1, 1, 'full'); vars.C_coord = sdpvar(1, 1, 'full');
vars.C_sell = sdpvar(1, 1, 'full'); vars.C_dr = sdpvar(1, 1, 'full');
end

% =========================================================================
%  约束：按主题组织，build_constraints_DA 只负责汇总
% =========================================================================
function C = build_constraints_DA(vars, data, params)
C = [];
C = [C, con_res(vars, data, params)];                 % 新能源出力与弃电
C = [C, con_device_operation(vars, params)];          % CHP / GB / P2G 运行约束
C = [C, con_commitment_ramp(vars, params)];           % 启停与爬坡
C = [C, con_min_up_down(vars, params)];              % 最小开停机时间（SAA）
C = [C, con_grid_gas(vars, params)];                  % 购售电、购气边界
C = [C, con_reserve(vars, data, params)];              % 上调备用机会约束（场景法）
C = [C, con_balance(vars, data, params)];             % 电/热/气平衡
C = [C, con_bes_hvac_ev_operation(vars, data, params)]; % BES / HVAC / EV 功率约束
C = [C, con_energy_states(vars, params)];             % 储能状态与终端条件
C = [C, con_ccs_emission(vars, data, params)];        % CCS 与排放核算
C = [C, con_ccs_storage_capacity(vars, params)];       % 储碳罐容量
C = [C, con_carbon_quota(vars, params)];              % 碳配额与碳交易
C = [C, con_demand_response(vars, data, params)];    % 需求响应（可削减负荷）
C = [C, con_cost_definition(vars, data, params)];     % 成本分项定义
end

% -------------------------------------------------------------------------
%  新能源出力与弃电
% -------------------------------------------------------------------------
function C = con_res(vars, data, params)
T = params.T;
C = [];
for t = 1:T
    C = [C, 0 <= vars.P_WT(t) <= data.P_WT_av_DA(t), ...
             vars.P_WT_cur(t) == data.P_WT_av_DA(t) - vars.P_WT(t), ...
             vars.P_WT_cur(t) >= 0];
    C = [C, 0 <= vars.P_PV(t) <= data.P_PV_av_DA(t), ...
             vars.P_PV_cur(t) == data.P_PV_av_DA(t) - vars.P_PV(t), ...
             vars.P_PV_cur(t) >= 0];
end
end

% -------------------------------------------------------------------------
%  CHP / GB / P2G 运行约束
% -------------------------------------------------------------------------
function C = con_device_operation(vars, params)
T = params.T;
C = [];
p2g_on = local_switch(params, 'ccs_p2g_enable', 1);
for t = 1:T
    % CHP 电/热出力上下限与耗气量
    C = [C, params.CHP.Pe_min*vars.u_CHP(t) <= vars.P_CHP_e(t) <= params.CHP.Pe_max*vars.u_CHP(t)];
    C = [C, params.CHP.Ph_min*vars.u_CHP(t) <= vars.P_CHP_h(t) <= params.CHP.Ph_max*vars.u_CHP(t)];
    % CHP 的电、热产出来自同一份燃气：耗气由发电出力决定，热出力由固定热电比决定。
    %   G = ae*Pe        （ae = 1/发电效率 0.45）
    %   Ph = hp_ratio*Pe （hp_ratio = 气-热转换效率/发电效率 = 0.30/0.45）
    % 若把耗气写成 ae*Pe + ah*Ph，等于把同一份燃气算了两次（能量凭空产生）；
    % 若放开热电比，优化器会让 CHP 只烧燃气供热（远贵于燃气锅炉），CHP 永不投运。
    C = [C, vars.G_CHP(t) == params.CHP.g0*vars.u_CHP(t) + params.CHP.ae*vars.P_CHP_e(t)];
    if isfield(params.CHP, 'hp_ratio')
        C = [C, vars.P_CHP_h(t) == params.CHP.hp_ratio*vars.P_CHP_e(t)];
    end

    % GB 出力上下限与耗气量
    C = [C, params.GB.Ph_min*vars.u_GB(t) <= vars.P_GB_h(t) <= params.GB.Ph_max*vars.u_GB(t)];
    C = [C, vars.G_GB(t) == vars.P_GB_h(t)/params.GB.eta];

    % P2G 运行约束（关闭时强制为 0）
    if p2g_on
        C = [C, params.P2G.P_min*vars.u_P2G(t) <= vars.P_P2G_in(t) <= params.P2G.P_max*vars.u_P2G(t)];
        C = [C, vars.P_P2G_out(t) == params.P2G.eta*vars.P_P2G_in(t)];
    else
        C = [C, vars.P_P2G_in(t) == 0, vars.P_P2G_out(t) == 0, vars.u_P2G(t) == 0];
    end
end
end

% -------------------------------------------------------------------------
%  启停与爬坡
% -------------------------------------------------------------------------
function C = con_commitment_ramp(vars, params)
T = params.T;
C = [];
for t = 1:T
    if t == 1
        C = [C, vars.y_CHP(t) >= vars.u_CHP(t), vars.z_CHP(t) >= 0];
        C = [C, vars.y_GB(t)  >= vars.u_GB(t),  vars.z_GB(t)  >= 0];
        C = [C, vars.y_P2G(t) >= vars.u_P2G(t), vars.z_P2G(t) >= 0];
    else
        C = [C, vars.y_CHP(t) >= vars.u_CHP(t) - vars.u_CHP(t-1)];
        C = [C, vars.z_CHP(t) >= vars.u_CHP(t-1) - vars.u_CHP(t)];
        C = [C, vars.y_GB(t)  >= vars.u_GB(t) - vars.u_GB(t-1)];
        C = [C, vars.z_GB(t)  >= vars.u_GB(t-1) - vars.u_GB(t)];
        C = [C, vars.y_P2G(t) >= vars.u_P2G(t) - vars.u_P2G(t-1)];
        C = [C, vars.z_P2G(t) >= vars.u_P2G(t-1) - vars.u_P2G(t)];

        C = [C, -params.CHP.R_e_down <= vars.P_CHP_e(t) - vars.P_CHP_e(t-1) <= params.CHP.R_e_up];
        C = [C, -params.CHP.R_h_down <= vars.P_CHP_h(t) - vars.P_CHP_h(t-1) <= params.CHP.R_h_up];
        C = [C, -params.GB.R_down    <= vars.P_GB_h(t)  - vars.P_GB_h(t-1)  <= params.GB.R_up];
        C = [C, -params.P2G.R_down   <= vars.P_P2G_in(t) - vars.P_P2G_in(t-1) <= params.P2G.R_up];
    end
end
end

% -------------------------------------------------------------------------
%  购售电与购气边界
% -------------------------------------------------------------------------
function C = con_min_up_down(vars, params)
% 最小开停机时间（SAA 机组组合）
%   y 为启动指示、z 为停机指示（见 con_commitment_ramp）。
%   开机后至少连续运行 min_up 小时；停机后至少连续停 min_down 小时。
%   末端时段不足时按剩余时段计（允许在调度周期边界启停）。
T = params.T;
C = [];
dev = {'CHP','GB','P2G'};
for d = 1:numel(dev)
    u = vars.(['u_' dev{d}]); y = vars.(['y_' dev{d}]); z = vars.(['z_' dev{d}]);
    pmin_up   = params.(dev{d}).min_up;
    pmin_down = params.(dev{d}).min_down;
    for t = 1:T
        ke = min(t + pmin_up - 1, T);
        C = [C, sum(u(t:ke)) >= pmin_up*y(t)];
        ke2 = min(t + pmin_down - 1, T);
        C = [C, sum(1 - u(t:ke2)) >= pmin_down*z(t)];
    end
end
end

function C = con_demand_response(vars, data, params)
% 综合需求响应：电/热负荷的可削减部分
%   削减量上限按各负荷量的可削减比例（湛国华：5%），削减需支付补偿成本。
T = params.T;
C = [];
if isfield(params,'DR') && isfield(params.DR,'enable') && params.DR.enable == 1
    fe = 0; fh = 0;
    if isfield(params.DR,'frac_e'), fe = params.DR.frac_e; end
    if isfield(params.DR,'frac_h'), fh = params.DR.frac_h; end
    for t = 1:T
        C = [C, 0 <= vars.dr_e(t) <= fe*data.P_load_e_fix_DA(t)];
        C = [C, 0 <= vars.dr_h(t) <= fh*data.P_load_h_DA(t)];
    end
else
    C = [C, vars.dr_e == 0, vars.dr_h == 0];
end
end

function C = con_grid_gas(vars, params)
T = params.T;
C = [];
for t = 1:T
    C = [C, 0 <= vars.P_buy(t) <= params.grid.P_buy_max*vars.u_buy(t)];
    C = [C, 0 <= vars.P_sell(t) <= params.grid.P_sell_max*vars.u_sell(t)];
    C = [C, vars.u_buy(t) + vars.u_sell(t) <= 1];
    C = [C, 0 <= vars.G_buy(t) <= params.gas.G_buy_max];
end
end

% -------------------------------------------------------------------------
%  电 / 热 / 气平衡
% -------------------------------------------------------------------------
function C = con_reserve(vars, data, params)
% 上调备用机会约束（场景法）
%   场景法给出的上调备用需求 R_t（净负荷上偏的 1-eps 分位）必须由可调节设备提供：
%       上调能力 = (CHP 电出力上限-实际) + (BES/EV/HVAC 放电上限-实际)
%   电网的购电余量属于物理上限而非可调度备用，不计入。
%   该约束使「持有备用」与「多发电多供热」之间产生真实的成本权衡。
T = params.T;
C = [];
if ~isfield(params,'unc') || ~isfield(params.unc,'reserve_enable') || ~params.unc.reserve_enable
    return;
end
if ~isfield(data,'reserve_up') || isempty(data.reserve_up)
    return;
end
R = data.reserve_up;
for t = 1:T
    up = (params.CHP.Pe_max - vars.P_CHP_e(t)) ...
       + (params.BES.P_dis_max - vars.P_BES_dis(t)) ...
       + (params.EV.P_dis_max  - vars.P_EV_dis(t)) ...
       + (params.HVAC.P_dis_max- vars.P_HVAC_dis(t));
    C = [C, up >= R(t)];
end
end

function C = con_balance(vars, data, params)
T = params.T;
C = [];
for t = 1:T
    C = [C, vars.P_WT(t) + vars.P_PV(t) + vars.P_CHP_e(t) + vars.P_buy(t) ...
           + vars.P_BES_dis(t) + vars.P_EV_dis(t) ...
         == (data.P_load_e_fix_DA(t) - vars.dr_e(t)) + vars.P_HVAC_actual(t) + vars.P_EV_ch(t) ...
           + vars.P_BES_ch(t) + vars.P_P2G_in(t) + vars.P_CCS(t) + vars.P_sell(t)];
    C = [C, vars.P_CHP_h(t) + vars.P_GB_h(t) == data.P_load_h_DA(t) - vars.dr_h(t)];
    C = [C, vars.G_buy(t) + vars.P_P2G_out(t) == vars.G_CHP(t) + vars.G_GB(t) + data.P_load_g_DA(t)];
end
end

% -------------------------------------------------------------------------
%  BES / HVAC / EV 功率约束
% -------------------------------------------------------------------------
function C = con_bes_hvac_ev_operation(vars, data, params)
T = params.T;
C = [];
ges_on = local_switch(params, 'ges_enable', 1);
for t = 1:T
    if ges_on
        C = [C, 0 <= vars.P_BES_ch(t) <= params.BES.P_ch_max*vars.u_BES_ch(t)];
        C = [C, 0 <= vars.P_BES_dis(t) <= params.BES.P_dis_max*vars.u_BES_dis(t)];
        C = [C, vars.u_BES_ch(t) + vars.u_BES_dis(t) <= 1];

        C = [C, 0 <= vars.P_HVAC_ch(t) <= params.HVAC.P_ch_max*vars.u_HVAC_ch(t)];
        C = [C, 0 <= vars.P_HVAC_dis(t) <= params.HVAC.P_dis_max*vars.u_HVAC_dis(t)];
        C = [C, vars.u_HVAC_ch(t) + vars.u_HVAC_dis(t) <= 1];
        C = [C, vars.P_HVAC_actual(t) == data.P_HVAC_base_DA(t) + vars.P_HVAC_ch(t) - vars.P_HVAC_dis(t)];
        C = [C, params.HVAC.P_actual_min_ratio*data.P_HVAC_base_DA(t) <= vars.P_HVAC_actual(t)];
        C = [C, vars.P_HVAC_actual(t) <= params.HVAC.P_actual_max_ratio*data.P_HVAC_base_DA(t)];

        C = [C, 0 <= vars.P_EV_ch(t) <= params.EV.P_ch_max*vars.u_EV_ch(t)];
        C = [C, 0 <= vars.P_EV_dis(t) <= params.EV.P_dis_max*vars.u_EV_dis(t)];
        C = [C, vars.u_EV_ch(t) + vars.u_EV_dis(t) <= 1];
    else
        C = [C, vars.P_BES_ch(t) == 0, vars.P_BES_dis(t) == 0];
        C = [C, vars.P_HVAC_ch(t) == 0, vars.P_HVAC_dis(t) == 0];
        C = [C, vars.P_HVAC_actual(t) == data.P_HVAC_base_DA(t)];
        C = [C, vars.P_EV_ch(t) == 0, vars.P_EV_dis(t) == 0];
    end
end
end

% -------------------------------------------------------------------------
%  储能状态与终端条件
% -------------------------------------------------------------------------
function C = con_energy_states(vars, params)
T = params.T;
dt = params.dt;
C = [];

% 初始状态
C = [C, vars.E_BES(1) == params.BES.E_init];
C = [C, vars.E_HVAC(1) == params.HVAC.E_init];
C = [C, vars.E_EV(1) == params.EV.E_init];

% 状态递推
for t = 1:T
    C = [C, vars.E_BES(t+1) == vars.E_BES(t) + params.BES.eta_ch*vars.P_BES_ch(t)*dt ...
                                  - vars.P_BES_dis(t)/params.BES.eta_dis*dt];
    C = [C, vars.E_HVAC(t+1) == vars.E_HVAC(t) + params.HVAC.eta_ch*vars.P_HVAC_ch(t)*dt ...
                                   - vars.P_HVAC_dis(t)/params.HVAC.eta_dis*dt];
    C = [C, vars.E_EV(t+1) == vars.E_EV(t) + params.EV.eta_ch*vars.P_EV_ch(t)*dt ...
                                 - vars.P_EV_dis(t)/params.EV.eta_dis*dt];
end

% 能量上下限
C = [C, params.BES.E_min <= vars.E_BES <= params.BES.E_max];
C = [C, params.HVAC.E_min <= vars.E_HVAC <= params.HVAC.E_max];
C = [C, params.EV.E_min <= vars.E_EV <= params.EV.E_max];

% 终端恢复
C = [C, -params.BES.eps_track <= vars.E_BES(T+1) - params.BES.E_final <= params.BES.eps_track];
C = [C, -params.HVAC.eps_track <= vars.E_HVAC(T+1) - params.HVAC.E_final <= params.HVAC.eps_track];

% EV 服务缺口（软约束）
C = [C, vars.EV_gap >= 0];
C = [C, vars.EV_gap >= params.EV.E_target - vars.E_EV(T+1)];
try
    if isfield(params, 'bridge_pressure') && isfield(params.bridge_pressure, 'EV_gap_max')
        C = [C, vars.EV_gap <= params.bridge_pressure.EV_gap_max];
    end
catch
end
end

% -------------------------------------------------------------------------
%  CCS 与排放核算
% -------------------------------------------------------------------------
function C = con_ccs_emission(vars, data, params)
T = params.T;
dt = params.dt;
C = [];
ccs_on = local_switch(params, 'ccs_p2g_enable', 1);
dyn_on = local_switch(params, 'dynamic_factor_enable', 1);
if dyn_on
    gamma_grid = data.gamma_grid_dyn_DA;
else
    gamma_grid = params.carbon.gamma_grid*ones(1, T);
end

for t = 1:T
    C = [C, vars.E_grid_em(t) == gamma_grid(t)*vars.P_buy(t)*dt];
    C = [C, vars.E_gas_em(t) == params.carbon.gamma_gas*(vars.G_CHP(t) + vars.G_GB(t))*dt];
    C = [C, vars.E_CO2_raw(t) == vars.E_grid_em(t) + vars.E_gas_em(t)];

    if ccs_on
        if isfield(params.CCS, 'capture_scope') && strcmpi(params.CCS.capture_scope, 'total')
            ccs_cap = params.CCS.capture_rate*vars.E_CO2_raw(t);
        else
            ccs_cap = params.CCS.capture_rate*vars.E_gas_em(t);
        end
        C = [C, 0 <= vars.E_CCS(t) <= ccs_cap];
        C = [C, 0 <= vars.P_CCS(t) <= params.CCS.P_max];
        C = [C, vars.P_CCS(t) == params.CCS.energy_per_kg*vars.E_CCS(t)/dt];
        % CCS-P2G 碳循环耦合：P2G 产气所需的 CO2 全部来自 CCS，且 CO2 消耗量与产气量
        % 成正比（等式）。原实现只有上界，P2G 可凭空产气、CCS 捕集沦为记账。
        C = [C, vars.E_CO2_use_P2G(t) == params.carbon.gamma_P2G_CO2*vars.P_P2G_out(t)*dt];
        C = [C, vars.E_CO2_use_P2G(t) <= vars.E_CCS(t)];
        C = [C, vars.E_CO2_store(t) == vars.E_CCS(t) - vars.E_CO2_use_P2G(t)];
    else
        C = [C, vars.E_CCS(t) == 0, vars.P_CCS(t) == 0];
        C = [C, vars.E_CO2_use_P2G(t) == 0, vars.E_CO2_store(t) == 0];
    end

    C = [C, vars.E_CO2_net(t) == vars.E_CO2_raw(t) - vars.E_CCS(t)];
    C = [C, vars.E_tilde_t(t) == (params.carbon.gamma_grid_q*vars.P_buy(t) ...
                                    + params.carbon.gamma_gas_q*(vars.G_CHP(t) + vars.G_GB(t)))*dt];
end
end

% -------------------------------------------------------------------------
%  碳配额与碳交易
% -------------------------------------------------------------------------
function C = con_ccs_storage_capacity(vars, params)
% 储碳罐容量约束（文献 CCS-P2G 模型的标准做法）
%   CCS 捕集的 CO2 只有两个去向：供 P2G 甲烷化消纳，或存入储碳罐；
%   储碳罐容量有限，则 CCS 的总捕集量受限，碳循环真正闭合。
T = params.T;
C = [];
if ~isfield(params.CCS,'storage_max') || isempty(params.CCS.storage_max)
    return;
end
C = [C, sum(vars.E_CO2_store) <= params.CCS.storage_max];
end

function C = con_carbon_quota(vars, params)
C = [];
ct_on = local_switch(params, 'carbon_trading_enable', 1);

C = [C, vars.E_em_total == sum(vars.E_CO2_net)];
C = [C, vars.Delta_E == vars.E_em_total - vars.E_q];
C = [C, vars.E_q == sum(vars.E_tilde_t)];

if ct_on
    C = [C, vars.theta_ct >= 0];
    C = [C, sum(vars.theta_ct) == 1];
    C = [C, vars.Delta_E == params.carbon.chi*vars.theta_ct];
    C = [C, vars.C_ct == params.carbon.phi*vars.theta_ct];
    C = [C, sos2(vars.theta_ct)];
else
    C = [C, vars.C_ct == 0];
end
end

% -------------------------------------------------------------------------
%  成本分项定义
% -------------------------------------------------------------------------
function C = con_cost_definition(vars, data, params)
dt = params.dt;
C = [];

% 购能与售电
C_buy_expr  = sum(data.rho_e.*vars.P_buy*dt + data.rho_g.*vars.G_buy*dt);
C_sell_expr = sum(data.rho_s.*vars.P_sell*dt);

% 运维
C_om_expr = sum(params.om.WT*vars.P_WT + params.om.PV*vars.P_PV ...
              + params.om.CHP*(vars.P_CHP_e + vars.P_CHP_h) ...
              + params.om.GB*vars.P_GB_h + params.om.P2G*vars.P_P2G_in ...
              + params.om.BES*(vars.P_BES_ch + vars.P_BES_dis) ...
              + params.om.HVAC*(vars.P_HVAC_ch + vars.P_HVAC_dis) ...
              + params.om.EV*(vars.P_EV_ch + vars.P_EV_dis))*dt;

% 启停、弃电、CCS
C_su_expr = params.CHP.on_cost*sum(vars.y_CHP) + params.CHP.off_cost*sum(vars.z_CHP) ...
          + params.GB.on_cost*sum(vars.y_GB)   + params.GB.off_cost*sum(vars.z_GB) ...
          + params.P2G.on_cost*sum(vars.y_P2G) + params.P2G.off_cost*sum(vars.z_P2G);
C_cur_expr = sum(params.cur.WT*vars.P_WT_cur + params.cur.PV*vars.P_PV_cur)*dt;
C_CCS_expr = sum(params.CCS.capture_cost*vars.E_CCS ...
               + params.CCS.storage_cost*vars.E_CO2_store ...
               + params.CCS.use_cost*vars.E_CO2_use_P2G);

% GES 服务缺口与 V2G 衰减
C_GES_expr = params.EV.gap_penalty*vars.EV_gap + params.EV.v2g_degradation*sum(vars.P_EV_dis)*dt;

% 协同项
absorb  = data.coord.absorb_score_DA;
release = data.coord.release_score_DA;
C_coord_expr = -params.coord.weight*sum( ...
      absorb.*(params.coord.w_p2g*vars.P_P2G_in + params.coord.w_bch*vars.P_BES_ch ...
             + params.coord.w_hch*vars.P_HVAC_ch + params.coord.w_ech*vars.P_EV_ch) ...
    + release.*(params.coord.w_bdis*vars.P_BES_dis + params.coord.w_hdis*vars.P_HVAC_dis ...
             + params.coord.w_edis*vars.P_EV_dis))*dt;

% 需求响应补偿
comp_e = 0; comp_h = 0;
if isfield(params,'DR') && isfield(params.DR,'enable') && params.DR.enable == 1
    if isfield(params.DR,'comp_e'), comp_e = params.DR.comp_e; end
    if isfield(params.DR,'comp_h'), comp_h = params.DR.comp_h; end
end
C_dr_expr = comp_e*sum(vars.dr_e)*dt + comp_h*sum(vars.dr_h)*dt;

C = [C, vars.C_buy == C_buy_expr, vars.C_sell == C_sell_expr];
C = [C, vars.C_dr == C_dr_expr];
C = [C, vars.C_om == C_om_expr, vars.C_su == C_su_expr, vars.C_cur == C_cur_expr];
C = [C, vars.C_CCS == C_CCS_expr, vars.C_GES == C_GES_expr, vars.C_coord == C_coord_expr];
C = [C, vars.C_total == vars.C_buy + vars.C_om + vars.C_su + vars.C_cur ...
                      + vars.C_CCS + vars.C_ct + vars.C_GES + vars.C_coord + vars.C_dr - vars.C_sell];
end

% =========================================================================
%  目标函数
% =========================================================================
function Objective = build_objective_DA(vars, params) %#ok<INUSD>
Objective = vars.C_total;
end

% =========================================================================
%  结果整理
% =========================================================================
function R = pack_da_result(vars, params, diagnostics)
R = struct();
R.obj = value(vars.C_total);

% 成本分项
cost_fields = {'C_total','C_buy','C_om','C_su','C_cur','C_CCS','C_ct','C_GES','C_coord','C_sell','C_dr'};
R.cost = struct();
for k = 1:numel(cost_fields)
    R.cost.(cost_fields{k}) = value(vars.(cost_fields{k}));
end

% 时序变量
fields = {'P_WT','P_PV','P_WT_cur','P_PV_cur','P_CHP_e','P_CHP_h','G_CHP','u_CHP','y_CHP','z_CHP', ...
          'P_GB_h','G_GB','u_GB','y_GB','z_GB','P_P2G_in','P_P2G_out','u_P2G','y_P2G','z_P2G', ...
          'P_BES_ch','P_BES_dis','E_BES','u_BES_ch','u_BES_dis', ...
          'P_HVAC_ch','P_HVAC_dis','P_HVAC_actual','E_HVAC','u_HVAC_ch','u_HVAC_dis', ...
          'P_EV_ch','P_EV_dis','E_EV','u_EV_ch','u_EV_dis', ...
          'P_buy','P_sell','u_buy','u_sell','G_buy','dr_e','dr_h', ...
          'E_grid_em','E_gas_em','E_CO2_raw','E_CCS', ...
          'E_CO2_use_P2G','E_CO2_store','E_CO2_net','P_CCS','E_tilde_t'};
for k = 1:numel(fields)
    R.(fields{k}) = local_value_row(vars.(fields{k}));
end

R.EV_gap = value(vars.EV_gap);
R.E_em_total = value(vars.E_em_total);
R.E_q = value(vars.E_q);
R.Delta_E = value(vars.Delta_E);
R.C_ct = value(vars.C_ct);
R.theta_ct = value(vars.theta_ct);

% 汇总指标
R.CCS_total_capture = sum(R.E_CCS);
R.CCS_total_raw_emission = sum(R.E_CO2_raw);
R.CCS_total_net_emission = sum(R.E_CO2_net);
R.T = params.T;
R.dt = params.dt;
R.diagnostics = diagnostics;
R.E_grid_q = sum(params.carbon.gamma_grid_q*R.P_buy*params.dt);
R.E_CHP_q = sum(params.carbon.gamma_gas_q*R.G_CHP*params.dt);
R.E_GB_q = sum(params.carbon.gamma_gas_q*R.G_GB*params.dt);
end

function print_da_summary(R)
fprintf('\n========== DA 结果汇总 ==========\n');
fprintf('Total cost        : %.4f\n', R.obj);
fprintf('Buy cost          : %.4f\n', R.cost.C_buy);
fprintf('Carbon trading    : %.4f\n', R.cost.C_ct);
fprintf('Net emission      : %.4f\n', R.E_em_total);
fprintf('Carbon quota      : %.4f\n', R.E_q);
fprintf('Carbon deviation  : %.4f\n', R.Delta_E);
fprintf('BES-HVAC-EV active, no legacy storage/cooling equipment in model.\n');
fprintf('====================================\n\n');
end

% =========================================================================
%  工具函数
% =========================================================================
function x = local_value_row(y)
x = value(y);
x = x(:)';
end

function y = local_switch(params, name, default)
y = default;
if isfield(params, 'switch') && isfield(params.switch, name)
    y = params.switch.(name);
end
end

function ops = local_intlinprog_options(params)
verbose = 1; tlim = 300; gap = 1e-4;
if isfield(params, 'solver') && isstruct(params.solver)
    if isfield(params.solver, 'verbose'),    verbose = params.solver.verbose;    end
    if isfield(params.solver, 'time_limit'), tlim    = params.solver.time_limit; end
    if isfield(params.solver, 'mipgap'),     gap     = params.solver.mipgap;     end
end
ops = sdpsettings('solver', 'intlinprog', 'verbose', verbose);
try, ops.intlinprog.MaxTime = tlim; catch, end
try, ops.intlinprog.RelativeGapTolerance = gap; catch, end
try, ops.intlinprog.Display = 'off'; catch, end
end
