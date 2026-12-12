function EV = scenario_eval(DA, SC, p, data)
%SCENARIO_EVAL  样本路径评价法（SPE）：在场景集合下评价已求得调度方案的表现
%
%   做法：保持方案的设备出力计划不变，把每个场景的风光出力代入，
%         重新计算该场景下的电网购电（超出上限即为缺供/备用不足，
%         小于 0 则为弃电），进而得到该场景的成本与碳排放。
%
%   输出：
%     .cost_mean/.cost_max/.cost_p95/.cost_std   场景成本 [元]
%     .em_mean/.em_max                           场景净排放 [kg]
%     .shortage_scen      出现缺供的场景比例
%     .shortage_hours     平均缺供时段数
%     .shortage_energy    平均缺供电量 [kWh]
%     .curtail_mean       平均弃电量 [kWh]
%     .buy_mean/.buy_max  购电功率均值/最大值 [kW]
%     .per_scenario       逐场景成本 [元]

T = p.T; dt = p.dt;
N = numel(SC.p);

% 方案中的固定量
le = data.P_load_e_fix_DA(:)';
lh = data.P_load_h_DA(:)';
if isfield(DA,'dr_e'), le = le - DA.dr_e(:)'; end
if isfield(DA,'dr_h'), lh = lh - DA.dr_h(:)'; end
P_chp_e = DA.P_CHP_e(:)';
P_chp_h = DA.P_CHP_h(:)';
P_gb    = DA.P_GB_h(:)';
G_chp   = DA.G_CHP(:)';
G_gb    = DA.G_GB(:)';
G_buy   = DA.G_buy(:)';
P_bes_c = DA.P_BES_ch(:)';  P_bes_d = DA.P_BES_dis(:)';
P_ev_c  = DA.P_EV_ch(:)';   P_ev_d  = DA.P_EV_dis(:)';
P_hv_c  = DA.P_HVAC_ch(:)'; P_hv_d  = DA.P_HVAC_dis(:)';
P_p2g   = DA.P_P2G_in(:)';
P_ccs   = DA.P_CCS(:)';
P_sell  = DA.P_sell(:)';
E_ccs   = DA.E_CCS(:)';
hv_act  = DA.P_HVAC_actual(:)';
E_q     = DA.E_q;

% 恒定成本项（不随场景变化）
C_fixed = DA.cost.C_om + DA.cost.C_su + DA.cost.C_cur + DA.cost.C_CCS ...
        + DA.cost.C_GES + DA.cost.C_coord + DA.cost.C_dr;

cost = zeros(N,1); em = zeros(N,1);
short_hours = zeros(N,1); short_energy = zeros(N,1); curtail = zeros(N,1);
buy_max_s = zeros(N,1); buy_mean_s = zeros(N,1);

for k = 1:N
    wt = SC.WT_out(k,:); pv = SC.PV_out(k,:);
    % 电平衡：需求 - 场景源出力 - 机组出力 = 购电
    dem = le + hv_act + P_ev_c + P_bes_c + P_p2g + P_ccs + P_sell;
    sup = wt + pv + P_chp_e + P_bes_d + P_ev_d;
    need = dem - sup;
    P_buy = min(max(need, 0), p.grid.P_buy_max);
    short = max(0, need - p.grid.P_buy_max);
    cur   = max(0, -need);
    % 碳排放：购电侧随场景变化，气侧与 CCS 不变
    e_grid = sum(data.gamma_grid_dyn_DA(:)' .* P_buy) * dt;
    e_gas  = p.carbon.gamma_gas * sum(G_chp + G_gb) * dt;
    e_em   = e_grid + e_gas - sum(E_ccs);
    % 成本
    C_buy = sum(data.rho_e(:)'.*P_buy)*dt + p.price.rho_g*sum(G_buy)*dt;
    C_cur = p.cur.WT*0 + sum((p.cur.WT+p.cur.PV)/2 * 0) + p.cur.PV*sum(cur)*dt;
    C_ct  = local_carbon_cost(e_em - E_q, p);
    cost(k) = C_fixed + C_buy + C_cur + C_ct;
    em(k)  = e_em;
    short_hours(k)   = sum(short > 1e-6);
    short_energy(k)  = sum(short)*dt;
    curtail(k)       = sum(cur)*dt;
    buy_max_s(k)     = max(P_buy);
    buy_mean_s(k)    = mean(P_buy);
end

EV = struct();
EV.per_scenario = cost;
EV.cost_mean = mean(cost);
EV.cost_max  = max(cost);
EV.cost_std  = std(cost);
EV.cost_p95  = local_prctile(cost, 95);
EV.em_mean   = mean(em);
EV.em_max    = max(em);
EV.shortage_scen   = sum(short_hours > 0)/N;
EV.shortage_hours  = mean(short_hours);
EV.shortage_energy = mean(short_energy);
EV.curtail_mean    = mean(curtail);
EV.buy_mean        = mean(buy_mean_s);
EV.buy_max         = max(buy_max_s);
EV.n_scen = N;
end

% =========================================================================
function c = local_carbon_cost(Delta_E, p)
% 阶梯碳交易成本（与 solve_intraday 中的 ch3_eval_carbon_cost 同口径）
chi = p.carbon.chi(:)';
phi = p.carbon.phi(:)';
[chi, ord] = sort(chi); phi = phi(ord);
if Delta_E <= chi(1)
    c = phi(1);
elseif Delta_E <= chi(end)
    c = interp1(chi, phi, Delta_E, 'linear');
else
    slope = (phi(end)-phi(end-1))/(chi(end)-chi(end-1));
    c = phi(end) + slope*(Delta_E-chi(end));
end
end

% =========================================================================
function v = local_prctile(x, q)
x = sort(x(:));
if numel(x) == 1, v = x; return; end
pos = 1 + (numel(x)-1)*q/100;
lo = floor(pos); hi = ceil(pos);
if lo == hi
    v = x(lo);
else
    v = x(lo) + (pos-lo)*(x(hi)-x(lo));
end
end
