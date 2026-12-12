function A = audit_result(R)
%AUDIT_RESULT  结果自检：能量平衡、排放/成本恒等式、配额、CCS、爬坡、SOC、开关生效性
%
%  返回结构体 A，每个字段为最大偏差；A.pass 为逻辑值。
%  任何物理恒等式偏差超过 1e-6 视为失败。

vec = @(x) double(x(:))';
A = struct();
A.tag = R.scenario;
DA = R.DA; ID = R.ID; p = R.params; d = R.data;

%% ---------- 日前 ----------
le = vec(d.P_load_e_fix_DA); lh = vec(d.P_load_h_DA); lg = vec(d.P_load_g_DA);
% 需求响应削减后的实际负荷
if isfield(DA,'dr_e'), le = le - vec(DA.dr_e); end
if isfield(DA,'dr_h'), lh = lh - vec(DA.dr_h); end
bal = vec(DA.P_WT)+vec(DA.P_PV)+vec(DA.P_CHP_e)+vec(DA.P_buy)+vec(DA.P_BES_dis)+vec(DA.P_EV_dis) ...
    - (le + vec(DA.P_HVAC_actual)+vec(DA.P_EV_ch)+vec(DA.P_BES_ch)+vec(DA.P_P2G_in)+vec(DA.P_CCS)+vec(DA.P_sell));
A.da_electric = max(abs(bal));
A.da_heat = max(abs(vec(DA.P_CHP_h)+vec(DA.P_GB_h)-lh));
A.da_gas  = max(abs(vec(DA.G_buy)+vec(DA.P_P2G_out)-vec(DA.G_CHP)-vec(DA.G_GB)-lg));
A.da_emission_raw = max(abs(vec(DA.E_CO2_raw)-(vec(DA.E_grid_em)+vec(DA.E_gas_em))));
A.da_emission_net = max(abs(vec(DA.E_CO2_net)-(vec(DA.E_CO2_raw)-vec(DA.E_CCS))));
try
    c = DA.cost;
    cdr = 0; if isfield(c,'C_dr'), cdr = c.C_dr; end
    A.da_cost = abs(c.C_total - (c.C_buy+c.C_om+c.C_su+c.C_cur+c.C_CCS+c.C_ct+c.C_GES+c.C_coord+cdr-c.C_sell));
catch
    A.da_cost = NaN;
end
A.da_quota_formula = max(abs(vec(DA.E_tilde_t) - ...
    (p.carbon.gamma_grid_q*vec(DA.P_buy)+p.carbon.gamma_gas_q*(vec(DA.G_CHP)+vec(DA.G_GB)))*p.dt));

%% ---------- 日内 ----------
leI = vec(d.ID15.P_load_e_fix); lhI = vec(d.ID15.P_load_h); lgI = vec(d.ID15.P_load_g);
if isfield(ID,'dr_e'), leI = leI - vec(ID.dr_e); end
if isfield(ID,'dr_h'), lhI = lhI - vec(ID.dr_h); end
balI = vec(ID.P_WT)+vec(ID.P_PV)+vec(ID.P_CHP_e)+vec(ID.P_buy)+vec(ID.P_BES_dis)+vec(ID.P_EV_dis) ...
    - (leI + vec(ID.P_HVAC_actual)+vec(ID.P_EV_ch)+vec(ID.P_BES_ch)+vec(ID.P_P2G_in)+vec(ID.P_CCS)+vec(ID.P_sell));
A.id_electric = max(abs(balI));
A.id_heat = max(abs(vec(ID.P_CHP_h)+vec(ID.P_GB_h)-lhI));
A.id_gas  = max(abs(vec(ID.G_buy)+vec(ID.P_P2G_out)-vec(ID.G_CHP)-vec(ID.G_GB)-lgI));
A.id_emission_raw = max(abs(vec(ID.E_CO2_raw)-(vec(ID.E_grid_em)+vec(ID.E_gas_em))));
A.id_emission_net = max(abs(vec(ID.E_CO2_net)-(vec(ID.E_CO2_raw)-vec(ID.E_CCS))));
try
    c = ID.cost;
    tot = c.C_buy+c.C_om+c.C_CCS+c.C_ct+c.C_GES+c.C_coord-c.C_sell;
    if isfield(c,'C_su'), tot = tot + c.C_su; end
    if isfield(c,'C_cur'), tot = tot + c.C_cur; end
    if isfield(c,'C_dev'), tot = tot + c.C_dev; end
    if isfield(c,'C_su'), tot = tot + c.C_su; end
    if isfield(c,'C_dr'), tot = tot + c.C_dr; end
    A.id_cost = abs(c.C_total - tot);
catch
    A.id_cost = NaN;
end

%% ---------- 约束边界 ----------
A.ccs_cap = max(vec(DA.E_CCS) - p.CCS.capture_rate*vec(DA.E_gas_em));
if strcmpi(p.CCS.capture_scope,'total')
    A.ccs_cap = max(vec(DA.E_CCS) - p.CCS.capture_rate*vec(DA.E_CO2_raw));
end
A.soc_bes = max([p.BES.E_min - vec(ID.E_BES), vec(ID.E_BES) - p.BES.E_max]);
A.soc_hvac = max([p.HVAC.E_min - vec(ID.E_HVAC), vec(ID.E_HVAC) - p.HVAC.E_max]);
A.soc_ev = max([p.EV.E_min - vec(ID.E_EV), vec(ID.E_EV) - p.EV.E_max]);
dchp = diff(vec(DA.P_CHP_e));
A.ramp_chp = max([max(dchp)-p.CHP.R_e_up, -min(dchp)-p.CHP.R_e_down]);
dp2g = diff(vec(DA.P_P2G_in));
A.ramp_p2g = max([max(dp2g)-p.P2G.R_up, -min(dp2g)-p.P2G.R_down]);

%% ---------- 开关生效性 ----------
if ~p.switch.ccs_p2g_enable
    A.ccs_off = max(abs(vec(DA.E_CCS))) + max(abs(vec(ID.E_CCS)));
else
    A.ccs_off = 0;
end
if ~p.switch.carbon_trading_enable
    v = abs(DA.C_ct);
    try, v = v + abs(ID.cost.C_ct); catch, end
    A.ct_off = v;
else
    A.ct_off = 0;
end

%% ---------- 判定 ----------
names = fieldnames(A);
nums = [];
for i = 1:numel(names)
    v = A.(names{i});
    if isnumeric(v) && ~isnan(v) && ~strcmp(names{i},'tag')
        nums(end+1) = v; %#ok<AGROW>
    end
end
A.pass = all(nums < 1e-6);

fprintf('[audit] %-18s 平衡 %.1e/%.1e 恒等 %.1e 成本 %.1e CCS %.1e 开关 ccs=%.1e ct=%.1e -> %s\n', ...
    A.tag, A.da_electric, A.id_electric, A.da_emission_net, A.da_cost, A.ccs_cap, ...
    A.ccs_off, A.ct_off, ternary(A.pass,'通过','** 不通过 **'));
end

function s = ternary(c,a,b)
if c, s=a; else, s=b; end
end
