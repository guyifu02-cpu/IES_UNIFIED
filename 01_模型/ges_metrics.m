function G = ges_metrics(R)
%GES_METRICS  广义储能（GES）等效刻画与调节能力评估
%
%   参照 刘效辰《建筑区域广义储能资源的刻画与设计方法》对建筑区域三类虚拟储能
%   （电化学储能、电动汽车+充电桩、空调热惯性）的刻画口径：
%     · 等效可调容量（充/放方向）
%     · 等效综合效率
%     · 等效充放功率
%   本函数为纯后处理：从已求解结果中统计实际运行量，不影响优化模型。
%
%   输出 R.ges（由 run_case 写入结果，供绘图与论文取用）

DA = R.DA; p = R.params;
dt = p.dt;

G = struct();
G.BES  = local_one(DA.P_BES_ch,  DA.P_BES_dis,  DA.E_BES,  p.BES,  p.om.BES,  dt, 'BES');
G.HVAC = local_one(DA.P_HVAC_ch, DA.P_HVAC_dis, DA.E_HVAC, p.HVAC, p.om.HVAC, dt, 'HVAC');
G.EV   = local_one(DA.P_EV_ch,   DA.P_EV_dis,   DA.E_EV,   p.EV,   p.om.EV,   dt, 'EV');

% ---------------- 广义储能合计 ----------------
G.GES.cap_charge   = G.BES.E_avail_ch + G.HVAC.E_avail_ch + G.EV.E_avail_ch;
G.GES.cap_discharge = G.BES.E_avail_dis + G.HVAC.E_avail_dis + G.EV.E_avail_dis;
G.GES.P_charge     = G.BES.P_ch + G.HVAC.P_ch + G.EV.P_ch;
G.GES.P_discharge  = G.BES.P_dis + G.HVAC.P_dis + G.EV.P_dis;
G.GES.throughput   = G.BES.throughput + G.HVAC.throughput + G.EV.throughput;

e_in  = G.BES.E_in + G.HVAC.E_in + G.EV.E_in;
e_out = G.BES.E_out + G.HVAC.E_out + G.EV.E_out;
if e_in > 1e-9
    G.GES.eta = e_out / e_in;      % 等效综合效率
else
    G.GES.eta = NaN;
end

% 峰谷差削减（以净购电功率衡量）
net = DA.P_buy - DA.P_sell;
G.GES.peak_valley_before = max(net) - min(net);
G.GES.peak_shaving = G.GES.peak_valley_before - (max(net) - min(net));  % 日前自身无削峰
G.GES.cost_om = G.BES.cost_om + G.HVAC.cost_om + G.EV.cost_om;

G.summary = struct( ...
    'E_cap_total',      G.GES.cap_charge + G.GES.cap_discharge, ...
    'P_total',          G.GES.P_charge + G.GES.P_discharge, ...
    'throughput_kWh',   G.GES.throughput, ...
    'eta',              G.GES.eta, ...
    'BES_share',        local_share(G.BES.throughput, G.GES.throughput), ...
    'HVAC_share',       local_share(G.HVAC.throughput, G.GES.throughput), ...
    'EV_share',         local_share(G.EV.throughput, G.GES.throughput));
end

% =========================================================================
function S = local_one(Pch, Pdis, E, prm, om_rate, dt, tag)
% 统计单类广义储能资源的等效刻画
S = struct();
S.tag = tag;
S.E_max = prm.E_max;
S.E_min = prm.E_min;
S.E_avail_ch   = max(0, prm.E_max - prm.E_min) / 2;
S.E_avail_dis  = max(0, prm.E_max - prm.E_min) / 2;
S.P_ch  = max(Pch);
S.P_dis = max(Pdis);
S.E_in  = sum(Pch)*dt;      % 充入电能 [kWh]
S.E_out = sum(Pdis)*dt;     % 放出电能 [kWh]
S.throughput = S.E_in + S.E_out;
S.SOC_start = E(1);
S.SOC_end   = E(end);
if S.E_in > 1e-9
    S.eta_dis = S.E_out / S.E_in;
else
    S.eta_dis = NaN;
end
S.utilization = S.throughput / max(2*prm.E_max, 1e-9);
S.cost_om = om_rate * S.throughput;
end

% =========================================================================
function s = local_share(x, tot)
if tot > 1e-9
    s = x / tot;
else
    s = 0;
end
end
