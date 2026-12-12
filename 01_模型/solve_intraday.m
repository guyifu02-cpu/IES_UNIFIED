function [ID_result, ID_status] = solve_intraday(DA_result, quota_DA, data, params)
% 日内 15 min 滚动求解器：逐窗口建 MILP，滚动修正配额并执行
T  = params.ID15.T;
H  = params.ID15.H;
dt = params.ID15.dt;

ID_result = init_ID15_result(T);
ID_status = struct('success', false, 'fail_k', 0, 'message', '', 'problem', [], 'solvertime_total', 0);

quota = build_initial_quota(DA_result, quota_DA, params);
ID_result.E_q = DA_result.E_q;
ID_result.E_q_t = quota.E_q_t_ID15;
ID_result.E_q_t_executed = zeros(1, T);
ID_result.Delta_E_t = zeros(1, T);
ID_result.E_q_window_executed = zeros(1, T);

ops = local_intlinprog_options(params);
fprintf('solve_intraday: 求解器 intlinprog\n');

state = init_state(DA_result);
ID_result.E_BES(1)  = state.E_BES_real;
ID_result.E_HVAC(1) = state.E_HVAC_real;
ID_result.E_EV(1)   = state.E_EV_real;

cum_delta  = 0;
base_quota = quota.E_q_t_ID15;

% =========================================================================
%  滚动求解：逐 15 min 窗口
% =========================================================================
for k = 1:T
    % 滚动配额修正：已执行超额则收紧后续配额，低于配额则放松
    quota = revise_rolling_quota(quota, base_quota, k, T, cum_delta, params);

    N = min(H, T - k + 1);
    if exist('yalmip', 'file') == 2, yalmip('clear'); end

    vars = build_variables_ID15(params, N);
    C    = build_constraints_ID15(vars, data, params, k, N, DA_result, state, quota);
    Obj  = build_objective_ID15(vars, data, params);
    diagnostics = optimize(C, Obj, ops);

    ID_result.window.problem(k)    = diagnostics.problem;
    ID_result.window.solvertime(k) = diagnostics.solvertime;
    ID_status.solvertime_total     = ID_status.solvertime_total + diagnostics.solvertime;

    if diagnostics.problem ~= 0
        ID_status.success = false;
        ID_status.fail_k  = k;
        ID_status.problem = diagnostics.problem;
        ID_status.message = diagnostics.info;
        warning('ID15 求解失败 at k=%d: %s', k, diagnostics.info);
        return;
    end

    [ID_result, state, cum_delta] = store_window_result( ...
        ID_result, state, cum_delta, vars, Obj, quota, k, N, T);
end

ID_result = compute_executed_cost_ID15(ID_result, DA_result, data, params, quota);
ID_status.success = true;
ID_status.message = 'ID15 求解成功。';
print_id_summary(ID_result, ID_status);
end

% =========================================================================
%  初始化
% =========================================================================
function ID = init_ID15_result(T)
ID = struct();
fields = window_fields();
for i = 1:numel(fields), ID.(fields{i}) = zeros(1, T); end
ID.E_BES  = zeros(1, T+1);
ID.E_HVAC = zeros(1, T+1);
ID.E_EV   = zeros(1, T+1);
wf = [window_cost_fields(), {'problem','solvertime'}];
for i = 1:numel(wf), ID.window.(wf{i}) = zeros(1, T); end
ID.cost = struct();
end

function quota = build_initial_quota(DA_result, quota_DA, params)
% 日前配额分解到 15 min，得到初始滚动配额
T   = params.ID15.T;
pph = round(1/params.ID15.dt);
q1  = DA_result.E_tilde_t/pph;
quota.E_q_t_ID15 = repelem(q1, pph);
quota.E_q_t_ID15 = quota.E_q_t_ID15(1:T);

quota.E_q = DA_result.E_q;
end

function state = init_state(DA_result)
% 上一个已执行时刻的储能状态与设备出力，用于窗口 n=1 的爬坡约束
state.E_BES_real  = DA_result.E_BES(1);
state.E_HVAC_real = DA_result.E_HVAC(1);
state.E_EV_real   = DA_result.E_EV(1);
state.prev.P_CHP_e  = DA_result.P_CHP_e(1);
state.prev.P_CHP_h  = DA_result.P_CHP_h(1);
state.prev.P_GB_h   = DA_result.P_GB_h(1);
state.prev.P_P2G_in = DA_result.P_P2G_in(1);
% 机组开停状态（供日内窗口首步的启停指示衔接）
state.u_CHP  = DA_result.u_CHP(1);
state.u_GB   = DA_result.u_GB(1);
state.u_P2G = DA_result.u_P2G(1);
end

function quota = revise_rolling_quota(quota, base_quota, k, T, cum_delta, params)
% 按已执行碳偏差修正剩余时段的滚动配额
rem = T - k + 1;
if k > 1 && rem > 0
    adj = params.carbon.roll_gain*cum_delta/rem;
    revised = max(base_quota(k:T) - adj, 0);
    floor_ratio = local_carbon(params, 'quota_floor_ratio', 0.98);
    revised = max(revised, floor_ratio*base_quota(k:T));
    quota.E_q_t_ID15(k:T) = revised;
end
end

function [ID, state, cum_delta] = store_window_result(ID, state, cum_delta, vars, Obj, quota, k, N, T)
% 保存当前窗口的优化结果，并推进状态
n = 1;
fields = window_fields();
for i = 1:numel(fields)
    ID.(fields{i})(k) = value(vars.(fields{i})(n));
end
ID.EV_gap(k) = value(vars.EV_gap);
ID.E_q_t_executed(k) = quota.E_q_t_ID15(k);
ID.E_q_window_executed(k) = sum(quota.E_q_t_ID15(k:min(k+N-1, T)));
ID.Delta_E_t(k) = ID.E_t(k) - quota.E_q_t_ID15(k);
cum_delta = cum_delta + ID.Delta_E_t(k);

ID.E_BES(k+1)  = value(vars.E_BES(2));
ID.E_HVAC(k+1) = value(vars.E_HVAC(2));
ID.E_EV(k+1)   = value(vars.E_EV(2));

state.E_BES_real  = ID.E_BES(k+1);
state.E_HVAC_real = ID.E_HVAC(k+1);
state.E_EV_real   = ID.E_EV(k+1);
state.prev.P_CHP_e  = ID.P_CHP_e(k);
state.prev.P_CHP_h  = ID.P_CHP_h(k);
state.prev.P_GB_h   = ID.P_GB_h(k);
state.prev.P_P2G_in = ID.P_P2G_in(k);
state.u_CHP  = ID.u_CHP(k);
state.u_GB   = ID.u_GB(k);
state.u_P2G = ID.u_P2G(k);

wf = window_cost_fields();
wv = {Obj, vars.C_total, vars.C_buy, vars.C_om, vars.C_cur, vars.C_CCS, vars.C_ct, ...
      vars.C_dev, vars.C_GES, vars.C_coord, vars.C_sell, vars.E_window, vars.Delta_E_ct, vars.E_q_window};
for i = 1:numel(wf)
    ID.window.(wf{i})(k) = value(wv{i});
end
end

function fields = window_fields()
fields = {'P_WT','P_PV','P_WT_cur','P_PV_cur','P_CHP_e','P_CHP_h','G_CHP','u_CHP', ...
          'P_GB_h','G_GB','u_GB','P_P2G_in','P_P2G_out','u_P2G', ...
          'P_BES_ch','P_BES_dis','u_BES_ch','u_BES_dis', 'y_CHP','z_CHP','y_GB','z_GB','y_P2G','z_P2G', 'dr_e','dr_h', ...
          'P_HVAC_ch','P_HVAC_dis','P_HVAC_actual','u_HVAC_ch','u_HVAC_dis', ...
          'P_EV_ch','P_EV_dis','u_EV_ch','u_EV_dis','P_buy','P_sell','G_buy','u_buy','u_sell', ...
          'E_grid_em','E_gas_em','E_CO2_raw','E_CCS', ...
          'E_CO2_use_P2G','E_CO2_store','E_CO2_net','P_CCS','E_t'};
end

function wf = window_cost_fields()
wf = {'obj','C_total','C_buy','C_om','C_cur','C_CCS','C_ct','C_dev','C_GES','C_coord', ...
      'C_sell','E_window','Delta_E_ct','E_q_window'};
end

% =========================================================================
%  变量（单个滚动窗口，长度 N）
% =========================================================================
function vars = build_variables_ID15(params, N)
if nargin < 2 || isempty(N), N = params.ID15.H; end
R = numel(params.carbon.chi);
vars = struct();

% 新能源
vars.P_WT = sdpvar(1,N,'full'); vars.P_PV = sdpvar(1,N,'full');
vars.P_WT_cur = sdpvar(1,N,'full'); vars.P_PV_cur = sdpvar(1,N,'full');

% CHP / GB / P2G
vars.P_CHP_e = sdpvar(1,N,'full'); vars.P_CHP_h = sdpvar(1,N,'full');
vars.G_CHP = sdpvar(1,N,'full'); vars.u_CHP = binvar(1,N,'full');
vars.y_CHP = sdpvar(1,N,'full'); vars.z_CHP = sdpvar(1,N,'full');   % 连续即可：启停成本为正，最优解处 y=max(0,u(t)-u(t-1))
vars.P_GB_h = sdpvar(1,N,'full'); vars.G_GB = sdpvar(1,N,'full'); vars.u_GB = binvar(1,N,'full');
vars.y_GB = sdpvar(1,N,'full'); vars.z_GB = sdpvar(1,N,'full');
vars.P_P2G_in = sdpvar(1,N,'full'); vars.P_P2G_out = sdpvar(1,N,'full'); vars.u_P2G = binvar(1,N,'full');
vars.y_P2G = sdpvar(1,N,'full'); vars.z_P2G = sdpvar(1,N,'full');

% BES
vars.P_BES_ch = sdpvar(1,N,'full'); vars.P_BES_dis = sdpvar(1,N,'full');
vars.E_BES = sdpvar(1,N+1,'full');
vars.u_BES_ch = binvar(1,N,'full'); vars.u_BES_dis = binvar(1,N,'full');

% HVAC
vars.P_HVAC_ch = sdpvar(1,N,'full'); vars.P_HVAC_dis = sdpvar(1,N,'full');
vars.P_HVAC_actual = sdpvar(1,N,'full'); vars.E_HVAC = sdpvar(1,N+1,'full');
vars.u_HVAC_ch = binvar(1,N,'full'); vars.u_HVAC_dis = binvar(1,N,'full');

% EV
vars.P_EV_ch = sdpvar(1,N,'full'); vars.P_EV_dis = sdpvar(1,N,'full');
vars.E_EV = sdpvar(1,N+1,'full');
vars.u_EV_ch = binvar(1,N,'full'); vars.u_EV_dis = binvar(1,N,'full');
vars.EV_gap = sdpvar(1,1,'full');

% 购售电与购气
vars.P_buy = sdpvar(1,N,'full'); vars.P_sell = sdpvar(1,N,'full');
vars.u_buy = binvar(1,N,'full'); vars.u_sell = binvar(1,N,'full');
vars.G_buy = sdpvar(1,N,'full');

% 排放、CCS 与窗口碳交易
vars.E_grid_em = sdpvar(1,N,'full'); vars.E_gas_em = sdpvar(1,N,'full');
vars.E_CO2_raw = sdpvar(1,N,'full'); vars.E_CCS = sdpvar(1,N,'full');
vars.E_CO2_use_P2G = sdpvar(1,N,'full'); vars.E_CO2_store = sdpvar(1,N,'full');
vars.E_CO2_net = sdpvar(1,N,'full'); vars.P_CCS = sdpvar(1,N,'full');
vars.E_t = sdpvar(1,N,'full');
vars.E_window = sdpvar(1,1,'full'); vars.E_q_window = sdpvar(1,1,'full');
vars.Delta_E_ct = sdpvar(1,1,'full'); vars.C_ct = sdpvar(1,1,'full');
vars.theta_ct = sdpvar(R,1,'full');
vars.d_carbon_budget = sdpvar(1,1,'full');   % 窗口整碳预算偏差（软惩罚）

% 日前跟踪偏差（软约束）
vars.d_buy_pos = sdpvar(1,N,'full'); vars.d_buy_neg = sdpvar(1,N,'full');
vars.d_chp_e_pos = sdpvar(1,N,'full'); vars.d_chp_e_neg = sdpvar(1,N,'full');
vars.d_chp_h_pos = sdpvar(1,N,'full'); vars.d_chp_h_neg = sdpvar(1,N,'full');
vars.d_p2g_pos = sdpvar(1,N,'full'); vars.d_p2g_neg = sdpvar(1,N,'full');
vars.d_gbuy_pos = sdpvar(1,N,'full'); vars.d_gbuy_neg = sdpvar(1,N,'full');
vars.d_bes_pos = sdpvar(1,N,'full'); vars.d_bes_neg = sdpvar(1,N,'full');
vars.d_hvac_pos = sdpvar(1,N,'full'); vars.d_hvac_neg = sdpvar(1,N,'full');
vars.d_ev_pos = sdpvar(1,N,'full'); vars.d_ev_neg = sdpvar(1,N,'full');

% 窗口末端的储能恢复偏差（软约束）
vars.d_bes_end_pos = sdpvar(1,1,'full'); vars.d_bes_end_neg = sdpvar(1,1,'full');
vars.d_hvac_end_pos = sdpvar(1,1,'full'); vars.d_hvac_end_neg = sdpvar(1,1,'full');
vars.d_ev_end_pos = sdpvar(1,1,'full'); vars.d_ev_end_neg = sdpvar(1,1,'full');

% 成本分项
vars.C_total = sdpvar(1,1,'full'); vars.C_buy = sdpvar(1,1,'full');
vars.C_om = sdpvar(1,1,'full'); vars.C_cur = sdpvar(1,1,'full');
vars.C_CCS = sdpvar(1,1,'full'); vars.C_dev = sdpvar(1,1,'full');
vars.C_GES = sdpvar(1,1,'full'); vars.C_coord = sdpvar(1,1,'full');
vars.C_sell = sdpvar(1,1,'full'); vars.C_dr = sdpvar(1,1,'full'); vars.C_su = sdpvar(1,1,'full');
vars.dr_e = sdpvar(1,N,'full'); vars.dr_h = sdpvar(1,N,'full');
end

% =========================================================================
%  约束：按主题组织，build_constraints_ID15 只负责汇总
% =========================================================================
function C = build_constraints_ID15(vars, data, params, k0, N, DA_result, state, quota)
T_ID = params.ID15.T;
dt   = params.ID15.dt;
if nargin < 5 || isempty(N), N = params.ID15.H; end
idx  = k0:min(k0+N-1, T_ID);
N    = numel(idx);

C = [];
C = [C, con_window_initial_state(vars, state)];              % 初始状态
C = [C, con_window_res(vars, data, idx, params)];            % 新能源出力与弃电
C = [C, con_window_devices(vars, params, state)];             % CHP / GB / P2G（含启停指示）
C = [C, con_window_demand_response(vars, data, idx, params)]; % 需求响应
C = [C, con_window_ramp(vars, params, state)];               % 爬坡
C = [C, con_window_bes_hvac_ev(vars, data, idx, params)];    % BES / HVAC / EV
C = [C, con_window_grid_balance(vars, data, idx, params)];   % 购能边界与平衡
C = [C, con_window_reserve(vars, data, idx, params)];      % 上调备用机会约束（场景法）
C = [C, con_window_state_emission(vars, data, idx, params, dt)]; % 储能状态与排放
C = [C, con_window_ccs_storage(vars, params)];        % 储碳罐容量
C = [C, con_window_da_tracking(vars, DA_result, idx, params)];   % 日前跟踪偏差
C = [C, con_window_storage_terminal(vars, params, idx, DA_result, T_ID)]; % 终端恢复
C = [C, con_window_carbon(vars, quota, idx, params)];        % 窗口碳交易
C = [C, con_window_cost(vars, data, idx, params)];           % 成本分项
end

function C = con_window_initial_state(vars, state)
C = [vars.E_BES(1) == state.E_BES_real, ...
     vars.E_HVAC(1) == state.E_HVAC_real, ...
     vars.E_EV(1) == state.E_EV_real];
end

function C = con_window_res(vars, data, idx, params) %#ok<INUSD>
C = [];
N = numel(idx);
for n = 1:N
    k = idx(n);
    C = [C, 0 <= vars.P_WT(n) <= data.ID15.P_WT_av(k), ...
             vars.P_WT_cur(n) == data.ID15.P_WT_av(k) - vars.P_WT(n), ...
             vars.P_WT_cur(n) >= 0];
    C = [C, 0 <= vars.P_PV(n) <= data.ID15.P_PV_av(k), ...
             vars.P_PV_cur(n) == data.ID15.P_PV_av(k) - vars.P_PV(n), ...
             vars.P_PV_cur(n) >= 0];
end
end

function C = con_window_devices(vars, params, state)
C = [];
N = size(vars.P_WT, 2);
p2g_on = local_switch(params, 'ccs_p2g_enable', 1);
for n = 1:N
    C = [C, params.CHP.Pe_min*vars.u_CHP(n) <= vars.P_CHP_e(n) <= params.CHP.Pe_max*vars.u_CHP(n)];
    C = [C, params.CHP.Ph_min*vars.u_CHP(n) <= vars.P_CHP_h(n) <= params.CHP.Ph_max*vars.u_CHP(n)];
    % 固定热电比（与日前一致）：耗气由发电出力决定，热出力由 hp_ratio 决定
    C = [C, vars.G_CHP(n) == params.CHP.g0*vars.u_CHP(n) + params.CHP.ae*vars.P_CHP_e(n)];
    if isfield(params.CHP, 'hp_ratio')
        C = [C, vars.P_CHP_h(n) == params.CHP.hp_ratio*vars.P_CHP_e(n)];
    end

    C = [C, params.GB.Ph_min*vars.u_GB(n) <= vars.P_GB_h(n) <= params.GB.Ph_max*vars.u_GB(n)];
    C = [C, vars.G_GB(n) == vars.P_GB_h(n)/params.GB.eta];

    if p2g_on
        C = [C, params.P2G.P_min*vars.u_P2G(n) <= vars.P_P2G_in(n) <= params.P2G.P_max*vars.u_P2G(n)];
        C = [C, vars.P_P2G_out(n) == params.P2G.eta*vars.P_P2G_in(n)];
    else
        C = [C, vars.P_P2G_in(n) == 0, vars.P_P2G_out(n) == 0, vars.u_P2G(n) == 0];
    end

    % 启停指示：窗口首步与上一个窗口的运行状态衔接
    if n == 1
        C = [C, vars.y_CHP(n) >= vars.u_CHP(n) - state.u_CHP];
        C = [C, vars.z_CHP(n) >= state.u_CHP - vars.u_CHP(n)];
        C = [C, vars.y_GB(n)  >= vars.u_GB(n)  - state.u_GB];
        C = [C, vars.z_GB(n)  >= state.u_GB  - vars.u_GB(n)];
        C = [C, vars.y_P2G(n) >= vars.u_P2G(n) - state.u_P2G];
        C = [C, vars.z_P2G(n) >= state.u_P2G - vars.u_P2G(n)];
    else
        C = [C, vars.y_CHP(n) >= vars.u_CHP(n) - vars.u_CHP(n-1)];
        C = [C, vars.z_CHP(n) >= vars.u_CHP(n-1) - vars.u_CHP(n)];
        C = [C, vars.y_GB(n)  >= vars.u_GB(n)  - vars.u_GB(n-1)];
        C = [C, vars.z_GB(n)  >= vars.u_GB(n-1)  - vars.u_GB(n)];
        C = [C, vars.y_P2G(n) >= vars.u_P2G(n) - vars.u_P2G(n-1)];
        C = [C, vars.z_P2G(n) >= vars.u_P2G(n-1) - vars.u_P2G(n)];
    end
end
end

function C = con_window_ramp(vars, params, state)
C = [];
N = size(vars.P_WT, 2);
for n = 1:N
    if n == 1
        C = [C, -params.CHP.R_e_down <= vars.P_CHP_e(n) - state.prev.P_CHP_e <= params.CHP.R_e_up];
        C = [C, -params.CHP.R_h_down <= vars.P_CHP_h(n) - state.prev.P_CHP_h <= params.CHP.R_h_up];
        C = [C, -params.GB.R_down    <= vars.P_GB_h(n)  - state.prev.P_GB_h  <= params.GB.R_up];
        C = [C, -params.P2G.R_down   <= vars.P_P2G_in(n) - state.prev.P_P2G_in <= params.P2G.R_up];
    else
        C = [C, -params.CHP.R_e_down <= vars.P_CHP_e(n) - vars.P_CHP_e(n-1) <= params.CHP.R_e_up];
        C = [C, -params.CHP.R_h_down <= vars.P_CHP_h(n) - vars.P_CHP_h(n-1) <= params.CHP.R_h_up];
        C = [C, -params.GB.R_down    <= vars.P_GB_h(n)  - vars.P_GB_h(n-1)  <= params.GB.R_up];
        C = [C, -params.P2G.R_down   <= vars.P_P2G_in(n) - vars.P_P2G_in(n-1) <= params.P2G.R_up];
    end
end
end

function C = con_window_bes_hvac_ev(vars, data, idx, params)
C = [];
N = numel(idx);
ges_on = local_switch(params, 'ges_enable', 1);
for n = 1:N
    k = idx(n);
    if ges_on
        C = [C, 0 <= vars.P_BES_ch(n) <= params.BES.P_ch_max*vars.u_BES_ch(n)];
        C = [C, 0 <= vars.P_BES_dis(n) <= params.BES.P_dis_max*vars.u_BES_dis(n)];
        C = [C, vars.u_BES_ch(n) + vars.u_BES_dis(n) <= 1];

        C = [C, 0 <= vars.P_HVAC_ch(n) <= params.HVAC.P_ch_max*vars.u_HVAC_ch(n)];
        C = [C, 0 <= vars.P_HVAC_dis(n) <= params.HVAC.P_dis_max*vars.u_HVAC_dis(n)];
        C = [C, vars.u_HVAC_ch(n) + vars.u_HVAC_dis(n) <= 1];
        C = [C, vars.P_HVAC_actual(n) == data.ID15.P_HVAC_base(k) + vars.P_HVAC_ch(n) - vars.P_HVAC_dis(n)];
        C = [C, params.HVAC.P_actual_min_ratio*data.ID15.P_HVAC_base(k) <= vars.P_HVAC_actual(n)];
        C = [C, vars.P_HVAC_actual(n) <= params.HVAC.P_actual_max_ratio*data.ID15.P_HVAC_base(k)];

        C = [C, 0 <= vars.P_EV_ch(n) <= params.EV.P_ch_max*vars.u_EV_ch(n)];
        C = [C, 0 <= vars.P_EV_dis(n) <= params.EV.P_dis_max*vars.u_EV_dis(n)];
        C = [C, vars.u_EV_ch(n) + vars.u_EV_dis(n) <= 1];
    else
        C = [C, vars.P_BES_ch(n) == 0, vars.P_BES_dis(n) == 0];
        C = [C, vars.P_HVAC_ch(n) == 0, vars.P_HVAC_dis(n) == 0];
        C = [C, vars.P_HVAC_actual(n) == data.ID15.P_HVAC_base(k)];
        C = [C, vars.P_EV_ch(n) == 0, vars.P_EV_dis(n) == 0];
    end
end
end

function C = con_window_demand_response(vars, data, idx, params)
% 日内需求响应：电/热负荷的可削减部分（与日前同口径）
C = [];
N = numel(idx);
if isfield(params,'DR') && isfield(params.DR,'enable') && params.DR.enable == 1
    fe = 0; fh = 0;
    if isfield(params.DR,'frac_e'), fe = params.DR.frac_e; end
    if isfield(params.DR,'frac_h'), fh = params.DR.frac_h; end
    for n = 1:N
        k = idx(n);
        C = [C, 0 <= vars.dr_e(n) <= fe*data.ID15.P_load_e_fix(k)];
        C = [C, 0 <= vars.dr_h(n) <= fh*data.ID15.P_load_h(k)];
    end
else
    C = [C, vars.dr_e == 0, vars.dr_h == 0];
end
end

function C = con_window_grid_balance(vars, data, idx, params)
C = [];
N = numel(idx);
for n = 1:N
    k = idx(n);
    C = [C, 0 <= vars.P_buy(n) <= params.grid.P_buy_max*vars.u_buy(n)];
    C = [C, 0 <= vars.P_sell(n) <= params.grid.P_sell_max*vars.u_sell(n)];
    C = [C, vars.u_buy(n) + vars.u_sell(n) <= 1];
    C = [C, 0 <= vars.G_buy(n) <= params.gas.G_buy_max];

    C = [C, vars.P_WT(n) + vars.P_PV(n) + vars.P_CHP_e(n) + vars.P_buy(n) ...
           + vars.P_BES_dis(n) + vars.P_EV_dis(n) ...
         == (data.ID15.P_load_e_fix(k) - vars.dr_e(n)) + vars.P_HVAC_actual(n) + vars.P_EV_ch(n) ...
           + vars.P_BES_ch(n) + vars.P_P2G_in(n) + vars.P_CCS(n) + vars.P_sell(n)];
    C = [C, vars.P_CHP_h(n) + vars.P_GB_h(n) == data.ID15.P_load_h(k) - vars.dr_h(n)];
    C = [C, vars.G_buy(n) + vars.P_P2G_out(n) == vars.G_CHP(n) + vars.G_GB(n) + data.ID15.P_load_g(k)];
end
end

function C = con_window_reserve(vars, data, idx, params)
% 日内上调备用机会约束（与日前同口径，按 15min 时段）
C = [];
N = numel(idx);
if ~isfield(params,'unc') || ~isfield(params.unc,'reserve_enable') || ~params.unc.reserve_enable
    return;
end
if ~isfield(data,'ID15') || ~isfield(data.ID15,'reserve_up') || isempty(data.ID15.reserve_up)
    return;
end
R = data.ID15.reserve_up;
for n = 1:N
    k = idx(n);
    up = (params.CHP.Pe_max - vars.P_CHP_e(n)) ...
       + (params.BES.P_dis_max - vars.P_BES_dis(n)) ...
       + (params.EV.P_dis_max  - vars.P_EV_dis(n)) ...
       + (params.HVAC.P_dis_max- vars.P_HVAC_dis(n));
    C = [C, up >= R(k)];
end
end

function C = con_window_state_emission(vars, data, idx, params, dt)
C = [];
N = numel(idx);
ccs_on = local_switch(params, 'ccs_p2g_enable', 1);
dyn_on = local_switch(params, 'dynamic_factor_enable', 1);
if dyn_on
    gamma_grid = data.ID15.gamma_grid_dyn(idx);
else
    gamma_grid = params.carbon.gamma_grid*ones(1, N);
end
for n = 1:N
    C = [C, vars.E_BES(n+1) == vars.E_BES(n) + params.BES.eta_ch*vars.P_BES_ch(n)*dt ...
                                - vars.P_BES_dis(n)/params.BES.eta_dis*dt];
    C = [C, vars.E_HVAC(n+1) == vars.E_HVAC(n) + params.HVAC.eta_ch*vars.P_HVAC_ch(n)*dt ...
                                 - vars.P_HVAC_dis(n)/params.HVAC.eta_dis*dt];
    C = [C, vars.E_EV(n+1) == vars.E_EV(n) + params.EV.eta_ch*vars.P_EV_ch(n)*dt ...
                               - vars.P_EV_dis(n)/params.EV.eta_dis*dt];

    C = [C, vars.E_grid_em(n) == gamma_grid(n)*vars.P_buy(n)*dt];
    C = [C, vars.E_gas_em(n) == params.carbon.gamma_gas*(vars.G_CHP(n) + vars.G_GB(n))*dt];
    C = [C, vars.E_CO2_raw(n) == vars.E_grid_em(n) + vars.E_gas_em(n)];

    if ccs_on
        if isfield(params.CCS, 'capture_scope') && strcmpi(params.CCS.capture_scope, 'total')
            ccs_cap = params.CCS.capture_rate*vars.E_CO2_raw(n);
        else
            ccs_cap = params.CCS.capture_rate*vars.E_gas_em(n);
        end
        C = [C, 0 <= vars.E_CCS(n) <= ccs_cap];
        C = [C, 0 <= vars.P_CCS(n) <= params.CCS.P_max];
        C = [C, vars.P_CCS(n) == params.CCS.energy_per_kg*vars.E_CCS(n)/dt];
        % CCS-P2G 碳循环耦合（与日前一致）：CO2 消耗与产气量成正比，且必须由 CCS 提供
        C = [C, vars.E_CO2_use_P2G(n) == params.carbon.gamma_P2G_CO2*vars.P_P2G_out(n)*dt];
        C = [C, vars.E_CO2_use_P2G(n) <= vars.E_CCS(n)];
        C = [C, vars.E_CO2_store(n) == vars.E_CCS(n) - vars.E_CO2_use_P2G(n)];
    else
        C = [C, vars.E_CCS(n) == 0, vars.P_CCS(n) == 0];
        C = [C, vars.E_CO2_use_P2G(n) == 0, vars.E_CO2_store(n) == 0];
    end

    C = [C, vars.E_CO2_net(n) == vars.E_CO2_raw(n) - vars.E_CCS(n)];
    C = [C, vars.E_t(n) == vars.E_CO2_net(n)];
end
end

function C = con_window_da_tracking(vars, DA_result, idx, params)
C = [];
N = numel(idx);
pph = round(1/params.ID15.dt);
h_idx = min(ceil(idx/pph), params.T);
for n = 1:N
    h = h_idx(n);
    C = [C, vars.P_buy(n) - DA_result.P_buy(h) == vars.d_buy_pos(n) - vars.d_buy_neg(n)];
    C = [C, vars.d_buy_pos(n) >= 0, vars.d_buy_neg(n) >= 0];

    C = [C, vars.P_CHP_e(n) - DA_result.P_CHP_e(h) == vars.d_chp_e_pos(n) - vars.d_chp_e_neg(n)];
    C = [C, vars.d_chp_e_pos(n) >= 0, vars.d_chp_e_neg(n) >= 0];

    C = [C, vars.P_CHP_h(n) - DA_result.P_CHP_h(h) == vars.d_chp_h_pos(n) - vars.d_chp_h_neg(n)];
    C = [C, vars.d_chp_h_pos(n) >= 0, vars.d_chp_h_neg(n) >= 0];

    C = [C, vars.P_P2G_in(n) - DA_result.P_P2G_in(h) == vars.d_p2g_pos(n) - vars.d_p2g_neg(n)];
    C = [C, vars.d_p2g_pos(n) >= 0, vars.d_p2g_neg(n) >= 0];

    C = [C, vars.G_buy(n) - DA_result.G_buy(h) == vars.d_gbuy_pos(n) - vars.d_gbuy_neg(n)];
    C = [C, vars.d_gbuy_pos(n) >= 0, vars.d_gbuy_neg(n) >= 0];

    C = [C, vars.E_BES(n) - DA_result.E_BES(h) == vars.d_bes_pos(n) - vars.d_bes_neg(n)];
    C = [C, vars.d_bes_pos(n) >= 0, vars.d_bes_neg(n) >= 0];

    C = [C, vars.E_HVAC(n) - DA_result.E_HVAC(h) == vars.d_hvac_pos(n) - vars.d_hvac_neg(n)];
    C = [C, vars.d_hvac_pos(n) >= 0, vars.d_hvac_neg(n) >= 0];

    C = [C, vars.E_EV(n) - DA_result.E_EV(h) == vars.d_ev_pos(n) - vars.d_ev_neg(n)];
    C = [C, vars.d_ev_pos(n) >= 0, vars.d_ev_neg(n) >= 0];
end
end

function C = con_window_storage_terminal(vars, params, idx, DA_result, T_ID)
C = [];
N = size(vars.P_WT, 2);
dt = params.ID15.dt;

% 储能容量上下限
C = [C, params.BES.E_min <= vars.E_BES <= params.BES.E_max];
C = [C, params.HVAC.E_min <= vars.E_HVAC <= params.HVAC.E_max];
C = [C, params.EV.E_min <= vars.E_EV <= params.EV.E_max];

% 窗口末端参考状态
pph = round(1/dt);
t_end   = idx(end)*dt;
h_state = min(max(round(t_end)+1, 1), numel(DA_result.E_BES));
BES_ref  = DA_result.E_BES(h_state);
HVAC_ref = DA_result.E_HVAC(h_state);
EV_ref   = DA_result.E_EV(h_state);

if idx(end) >= T_ID - pph + 1
    BES_ref  = params.BES.E_final;
    HVAC_ref = params.HVAC.E_final;
    try
        if isfield(params, 'bridge_pressure') && isfield(params.bridge_pressure, 'enable') ...
                && params.bridge_pressure.enable
            if isfield(params.bridge_pressure, 'BES_terminal_ref')
                BES_ref = params.bridge_pressure.BES_terminal_ref;
            end
            if isfield(params.bridge_pressure, 'HVAC_terminal_ref')
                HVAC_ref = params.bridge_pressure.HVAC_terminal_ref;
            end
            if isfield(params.bridge_pressure, 'EV_terminal_ref')
                EV_ref = params.bridge_pressure.EV_terminal_ref;
            end
        end
    catch
    end
end

C = [C, vars.E_BES(N+1) - BES_ref == vars.d_bes_end_pos - vars.d_bes_end_neg];
C = [C, vars.d_bes_end_pos >= 0, vars.d_bes_end_neg >= 0];
C = [C, vars.E_HVAC(N+1) - HVAC_ref == vars.d_hvac_end_pos - vars.d_hvac_end_neg];
C = [C, vars.d_hvac_end_pos >= 0, vars.d_hvac_end_neg >= 0];
C = [C, vars.E_EV(N+1) - EV_ref == vars.d_ev_end_pos - vars.d_ev_end_neg];
C = [C, vars.d_ev_end_pos >= 0, vars.d_ev_end_neg >= 0];

% EV 服务缺口（软约束）
C = [C, vars.EV_gap >= 0];
C = [C, vars.EV_gap >= params.EV.E_target - vars.E_EV(N+1)];
try
    if idx(end) >= T_ID - pph + 1 && isfield(params, 'bridge_pressure') ...
            && isfield(params.bridge_pressure, 'EV_gap_max')
        C = [C, vars.EV_gap <= params.bridge_pressure.EV_gap_max];
    end
catch
end
end

function C = con_window_ccs_storage(vars, params)
% 日内储碳罐容量：窗口内累计入库量不超过日容量
C = [];
if ~isfield(params.CCS,'storage_max') || isempty(params.CCS.storage_max)
    return;
end
C = [C, sum(vars.E_CO2_store) <= params.CCS.storage_max];
end

function C = con_window_carbon(vars, quota, idx, params)
% 碳交易按「执行步」结算
%   原实现用整窗（16 步）排放与配额结算碳交易，但每窗只执行第 1 步，
%   导致 sum(window.C_ct) 与最终执行口径相差约 7 倍（实测 -1130 vs -159）。
%   现改为 Delta_E_ct 只结算执行步 idx(1)，窗口其余步不重复计价；
%   整窗碳预算偏差另以软惩罚 d_carbon_budget 引导后续步，碳价信号不丢失。
C = [];
ct_on = local_switch(params, 'carbon_trading_enable', 1);
C = [C, vars.E_window == sum(vars.E_t)];
C = [C, vars.E_q_window == sum(quota.E_q_t_ID15(idx))];
C = [C, vars.Delta_E_ct == vars.E_t(1) - quota.E_q_t_ID15(idx(1))];
if ct_on
    C = [C, vars.theta_ct >= 0];
    C = [C, sum(vars.theta_ct) == 1];
    C = [C, vars.Delta_E_ct == params.carbon.chi*vars.theta_ct];
    C = [C, vars.C_ct == params.carbon.phi*vars.theta_ct];
    C = [C, sos2(vars.theta_ct)];
else
    C = [C, vars.C_ct == 0];
end
% 窗口整碳预算偏差（绝对值软约束）
C = [C, vars.d_carbon_budget >= 0];
C = [C, vars.d_carbon_budget >=  (vars.E_window - vars.E_q_window) - vars.Delta_E_ct];
C = [C, vars.d_carbon_budget >= -(vars.E_window - vars.E_q_window) + vars.Delta_E_ct];
end

function C = con_window_cost(vars, data, idx, params)
C = [];
N  = numel(idx);
dt = params.ID15.dt;
rho_e  = data.ID15.rho_e(idx);
rho_s  = data.ID15.rho_s(idx);
absorb = data.ID15.coord.absorb_score(idx);
release = data.ID15.coord.release_score(idx);

% 购能与售电
C_buy_expr  = sum(rho_e.*vars.P_buy*dt + params.price.rho_g.*vars.G_buy*dt);
C_sell_expr = sum(rho_s.*vars.P_sell*dt);

% 运维与弃电
C_om_expr = sum(params.om.WT*vars.P_WT + params.om.PV*vars.P_PV ...
              + params.om.CHP*(vars.P_CHP_e + vars.P_CHP_h) ...
              + params.om.GB*vars.P_GB_h + params.om.P2G*vars.P_P2G_in ...
              + params.om.BES*(vars.P_BES_ch + vars.P_BES_dis) ...
              + params.om.HVAC*(vars.P_HVAC_ch + vars.P_HVAC_dis) ...
              + params.om.EV*(vars.P_EV_ch + vars.P_EV_dis))*dt;
C_cur_expr = sum(params.cur.WT*vars.P_WT_cur + params.cur.PV*vars.P_PV_cur)*dt;
C_CCS_expr = sum(params.CCS.capture_cost*vars.E_CCS ...
               + params.CCS.storage_cost*vars.E_CO2_store ...
               + params.CCS.use_cost*vars.E_CO2_use_P2G);

% 跟踪偏差
wBES_end  = local_dev(params, 'BES_terminal',  5*params.dev.BES);
wHVAC_end = local_dev(params, 'HVAC_terminal', 5*params.dev.HVAC);
wEV_end   = local_dev(params, 'EV_terminal',   5*params.dev.EV);
% 跟踪偏差：执行步权重 1，后续步按 dev.window_decay 递减
%   若不递减，后续步的偏差变量在目标中无代价，会退化成「必须精确跟随日前
%   计划」的硬约束而致窗口不可行；递减既保留规划引导，又让执行步主导。
wdec = 1;
if isfield(params,'dev') && isfield(params.dev,'window_decay'), wdec = params.dev.window_decay; end
wts  = wdec .^ (0:N-1);
w_carbon = 0;
if isfield(params,'carbon') && isfield(params.carbon,'window_budget_weight')
    w_carbon = params.carbon.window_budget_weight;
end
C_dev_expr = sum(wts.*(local_dev(params,'P_buy',0.10)*(vars.d_buy_pos + vars.d_buy_neg) ...
               + local_dev(params,'P_CHP_e',0.075)*(vars.d_chp_e_pos + vars.d_chp_e_neg) ...
               + local_dev(params,'P_CHP_h',0.055)*(vars.d_chp_h_pos + vars.d_chp_h_neg) ...
               + local_dev(params,'P_P2G',0.090)*(vars.d_p2g_pos + vars.d_p2g_neg) ...
               + local_dev(params,'G_buy',0.030)*(vars.d_gbuy_pos + vars.d_gbuy_neg) ...
               + params.dev.BES*(vars.d_bes_pos + vars.d_bes_neg) ...
               + params.dev.HVAC*(vars.d_hvac_pos + vars.d_hvac_neg) ...
               + params.dev.EV*(vars.d_ev_pos + vars.d_ev_neg))) ...
               + wBES_end*(vars.d_bes_end_pos + vars.d_bes_end_neg) ...
               + wHVAC_end*(vars.d_hvac_end_pos + vars.d_hvac_end_neg) ...
               + wEV_end*(vars.d_ev_end_pos + vars.d_ev_end_neg) ...
               + w_carbon*vars.d_carbon_budget;

% GES 服务缺口与 V2G 衰减
C_GES_expr = params.EV.gap_penalty*vars.EV_gap + params.EV.v2g_degradation*sum(vars.P_EV_dis)*dt;

% 协同项
C_coord_expr = -params.coord.weight*sum( ...
      absorb.*(params.coord.w_p2g*vars.P_P2G_in + params.coord.w_bch*vars.P_BES_ch ...
             + params.coord.w_hch*vars.P_HVAC_ch + params.coord.w_ech*vars.P_EV_ch) ...
    + release.*(params.coord.w_bdis*vars.P_BES_dis + params.coord.w_hdis*vars.P_HVAC_dis ...
             + params.coord.w_edis*vars.P_EV_dis))*dt;

% 启停成本（与偏差惩罚同样的递减权重：执行步权重 1，后续步递减）
C_su_expr = params.CHP.on_cost*sum(wts.*vars.y_CHP) + params.CHP.off_cost*sum(wts.*vars.z_CHP) ...
           + params.GB.on_cost*sum(wts.*vars.y_GB)   + params.GB.off_cost*sum(wts.*vars.z_GB) ...
           + params.P2G.on_cost*sum(wts.*vars.y_P2G) + params.P2G.off_cost*sum(wts.*vars.z_P2G);

% 需求响应补偿
comp_e = 0; comp_h = 0;
if isfield(params,'DR') && isfield(params.DR,'enable') && params.DR.enable == 1
    if isfield(params.DR,'comp_e'), comp_e = params.DR.comp_e; end
    if isfield(params.DR,'comp_h'), comp_h = params.DR.comp_h; end
end
C_dr_expr = comp_e*sum(vars.dr_e)*dt + comp_h*sum(vars.dr_h)*dt;

C = [C, vars.C_buy == C_buy_expr, vars.C_sell == C_sell_expr];
C = [C, vars.C_su == C_su_expr];
C = [C, vars.C_dr == C_dr_expr];
C = [C, vars.C_om == C_om_expr, vars.C_cur == C_cur_expr, vars.C_CCS == C_CCS_expr];
C = [C, vars.C_dev == C_dev_expr, vars.C_GES == C_GES_expr, vars.C_coord == C_coord_expr];
C = [C, vars.C_total == vars.C_buy + vars.C_om + vars.C_cur + vars.C_CCS ...
                      + vars.C_ct + vars.C_dev + vars.C_GES + vars.C_coord + vars.C_su + vars.C_dr - vars.C_sell];
end

% =========================================================================
%  目标函数
% =========================================================================
function Objective = build_objective_ID15(vars, data, params) %#ok<INUSD>
Objective = vars.C_total;
end

% =========================================================================
%  已执行成本汇总
% =========================================================================
function ID = compute_executed_cost_ID15(ID, DA, data, params, quota)
dt = params.ID15.dt;
T  = params.ID15.T;

% 配额、排放与日内碳偏差
ID.E_q_t = quota.E_q_t_ID15;
ID.E_q = sum(ID.E_q_t_executed);
ID.E_em_total = sum(ID.E_t);
ID.Delta_E_total = ID.E_em_total - ID.E_q;

% 全天碳交易成本
%   C_ct      : 按日总偏差结算（与日前模型同口径，用于与 DA 直接对比）
%   C_ct_step : 逐步结算之和（与滚动窗口目标函数同口径）
%   阶梯非线性使两者略有差异，二者均保留并在结果中同时给出。
ct_on = local_switch(params, 'carbon_trading_enable', 1);
if ct_on
    tmp_ct = ch3_eval_carbon_cost(ID.Delta_E_total, params);
    ID.cost.C_ct = tmp_ct.C_ct;
    ID.cost.C_ct_step = 0;
    for kk = 1:T
        ID.cost.C_ct_step = ID.cost.C_ct_step + ch3_eval_carbon_cost(ID.Delta_E_t(kk), params).C_ct;
    end
else
    ID.cost.C_ct = 0;
    ID.cost.C_ct_step = 0;
end

% 购能、运维、弃电、CCS
ID.cost.C_buy = sum(data.ID15.rho_e.*ID.P_buy*dt + params.price.rho_g.*ID.G_buy*dt);
ID.cost.C_sell = sum(data.ID15.rho_s.*ID.P_sell*dt);
ID.cost.C_om = sum(params.om.WT*ID.P_WT + params.om.PV*ID.P_PV ...
                  + params.om.CHP*(ID.P_CHP_e + ID.P_CHP_h) + params.om.GB*ID.P_GB_h ...
                  + params.om.P2G*ID.P_P2G_in ...
                  + params.om.BES*(ID.P_BES_ch + ID.P_BES_dis) ...
                  + params.om.HVAC*(ID.P_HVAC_ch + ID.P_HVAC_dis) ...
                  + params.om.EV*(ID.P_EV_ch + ID.P_EV_dis))*dt;
ID.cost.C_cur = sum(params.cur.WT*ID.P_WT_cur + params.cur.PV*ID.P_PV_cur)*dt;
ID.cost.C_CCS = sum(params.CCS.capture_cost*ID.E_CCS ...
                  + params.CCS.storage_cost*ID.E_CO2_store ...
                  + params.CCS.use_cost*ID.E_CO2_use_P2G);

% 日前跟踪偏差（只统计已执行时刻）
pph = round(1/dt);
h_idx = min(ceil((1:T)/pph), numel(DA.P_buy));
ID.cost.C_dev_window_raw = sum(ID.window.C_dev);
ID.cost.C_dev = sum( ...
      local_dev(params,'P_buy',0.10)*sum(abs(ID.P_buy - DA.P_buy(h_idx)))*dt ...
    + local_dev(params,'P_CHP_e',0.075)*sum(abs(ID.P_CHP_e - DA.P_CHP_e(h_idx)))*dt ...
    + local_dev(params,'P_CHP_h',0.055)*sum(abs(ID.P_CHP_h - DA.P_CHP_h(h_idx)))*dt ...
    + local_dev(params,'P_P2G',0.090)*sum(abs(ID.P_P2G_in - DA.P_P2G_in(h_idx)))*dt ...
    + local_dev(params,'G_buy',0.030)*sum(abs(ID.G_buy - DA.G_buy(h_idx)))*dt ...
    + local_dev(params,'BES',0.025)*sum(abs(ID.E_BES(1:T) - DA.E_BES(h_idx)))*dt ...
    + local_dev(params,'HVAC',0.025)*sum(abs(ID.E_HVAC(1:T) - DA.E_HVAC(h_idx)))*dt ...
    + local_dev(params,'EV',0.012)*sum(abs(ID.E_EV(1:T) - DA.E_EV(h_idx)))*dt);

% 终端状态偏差惩罚（与窗口目标同口径，使最终 C_dev 与窗口目标可比）
wBES_end  = local_dev(params, 'BES_terminal',  5*params.dev.BES);
wHVAC_end = local_dev(params, 'HVAC_terminal', 5*params.dev.HVAC);
wEV_end   = local_dev(params, 'EV_terminal',   5*params.dev.EV);
BES_ref_end  = params.BES.E_final;
HVAC_ref_end = params.HVAC.E_final;
EV_ref_end   = params.EV.E_target;
if isfield(params,'bridge_pressure') && isfield(params.bridge_pressure,'enable') && params.bridge_pressure.enable
    if isfield(params.bridge_pressure,'BES_terminal_ref'),  BES_ref_end  = params.bridge_pressure.BES_terminal_ref;  end
    if isfield(params.bridge_pressure,'HVAC_terminal_ref'), HVAC_ref_end = params.bridge_pressure.HVAC_terminal_ref; end
    if isfield(params.bridge_pressure,'EV_terminal_ref'),   EV_ref_end   = params.bridge_pressure.EV_terminal_ref;   end
end
ID.cost.C_dev = ID.cost.C_dev ...
    + wBES_end*abs(ID.E_BES(end)  - BES_ref_end) ...
    + wHVAC_end*abs(ID.E_HVAC(end) - HVAC_ref_end) ...
    + wEV_end*abs(ID.E_EV(end)   - EV_ref_end);

% EV 服务缺口与 GES 成本
ID.EV_gap_final = max(0, params.EV.E_target - ID.E_EV(end));
ID.EV_terminal_gap = ID.EV_gap_final;
ID.cost.C_su = params.CHP.on_cost*sum(ID.y_CHP) + params.CHP.off_cost*sum(ID.z_CHP) ...
           + params.GB.on_cost*sum(ID.y_GB)   + params.GB.off_cost*sum(ID.z_GB) ...
           + params.P2G.on_cost*sum(ID.y_P2G) + params.P2G.off_cost*sum(ID.z_P2G);
comp_e = 0; comp_h = 0;
if isfield(params,'DR') && isfield(params.DR,'enable') && params.DR.enable == 1
    if isfield(params.DR,'comp_e'), comp_e = params.DR.comp_e; end
    if isfield(params.DR,'comp_h'), comp_h = params.DR.comp_h; end
end
ID.cost.C_dr = comp_e*sum(ID.dr_e)*dt + comp_h*sum(ID.dr_h)*dt;

ID.cost.C_GES = params.EV.gap_penalty*ID.EV_gap_final ...
              + params.EV.v2g_degradation*sum(ID.P_EV_dis)*dt;
ID.cost.C_GES_window_raw = sum(ID.window.C_GES);
ID.cost.C_coord = sum(ID.window.C_coord);

% 总成本
ID.cost.C_total = ID.cost.C_buy + ID.cost.C_om + ID.cost.C_cur + ID.cost.C_CCS ...
                + ID.cost.C_ct + ID.cost.C_dev + ID.cost.C_GES + ID.cost.C_coord ...
                + ID.cost.C_su + ID.cost.C_dr - ID.cost.C_sell;
ID.obj_total = ID.cost.C_total;
ID.carbon_quota = ID.E_q;
ID.carbon_deviation = ID.Delta_E_total;
end

function print_id_summary(ID, ID_status)
fprintf('
========== ID15 结果汇总 ==========\n');
fprintf('Executed total cost      : %.4f\n', ID.obj_total);
fprintf('Executed carbon cost     : %.4f\n', ID.cost.C_ct);
fprintf('Executed total emission  : %.4f\n', ID.E_em_total);
fprintf('Executed quota           : %.4f\n', ID.E_q);
fprintf('Executed carbon deviation: %.4f\n', ID.Delta_E_total);
fprintf('Total solve time         : %.4f s\n', ID_status.solvertime_total);
fprintf('======================================
\n');
end

% =========================================================================
%  工具函数
% =========================================================================
function v = local_dev(params, name, default)
v = default;
try
    if isfield(params, 'dev') && isfield(params.dev, name) && ~isempty(params.dev.(name))
        v = params.dev.(name);
    end
catch
end
end

function v = local_carbon(params, name, default)
v = default;
try
    if isfield(params, 'carbon') && isfield(params.carbon, name) && ~isempty(params.carbon.(name))
        v = params.carbon.(name);
    end
catch
end
end

function y = local_switch(params, name, default)
y = default;
try, y = params.switch.(name); catch, end
end

function info = ch3_eval_carbon_cost(Delta_E, params)
% 阶梯碳交易成本：区间内线性插值，超出右端按最后一段斜率外延，低于左端按奖励上限
chi = params.carbon.chi(:)';
phi = params.carbon.phi(:)';
[chi, order] = sort(chi);
phi = phi(order);

info = struct();
info.DeltaE_raw = Delta_E;
info.chi_min = chi(1);
info.chi_max = chi(end);
info.reward_cap = phi(1);

if Delta_E <= chi(1)
    info.DeltaE_used = chi(1);
    info.C_ct = phi(1);
    info.mode = 'reward_capped';
    info.E_over = 0;
elseif Delta_E <= chi(end)
    info.DeltaE_used = Delta_E;
    info.C_ct = interp1(chi, phi, Delta_E, 'linear');
    info.mode = 'inside_piecewise_range';
    info.E_over = 0;
else
    slope = (phi(end) - phi(end-1)) / (chi(end) - chi(end-1));
    info.DeltaE_used = chi(end);
    info.E_over = Delta_E - chi(end);
    info.C_ct = phi(end) + slope*info.E_over;
    info.mode = 'penalty_extended';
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
