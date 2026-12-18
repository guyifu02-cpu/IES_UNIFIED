function run_lowcarbon_ablation(mode)
%RUN_LOWCARBON_ABLATION  低碳机制消融算例（S0~S3）
%
%   用法：
%     run_lowcarbon_ablation          跑全部四个场景，保存结果
%     run_lowcarbon_ablation(k)       只跑第 k 个场景（1~4 对应 S0~S3，调试用）
%     run_lowcarbon_ablation('trace') 跑四个场景并保存逐时轨迹
%
%   场景：S0 无机制 / S1 仅碳交易 / S2 仅 CCS-P2G / S3 完整机制
%   结果：04_结果\lowcarbon_ablation\latest.mat + latest_table.mat
%         04_结果\lowcarbon_trace\latest.mat

if nargin < 1 || isempty(mode), mode = 'all'; end

%% 场景表：{场景编号, CCS-P2G 开关, 碳交易开关}
cases = {
    'S0', 0, 0, 0
    'S1', 0, 1, 0
    'S2', 1, 0, 0
    'S3', 1, 1, 1
};

%% 分派
if isnumeric(mode)
    run_single_case(mode, cases);
elseif ischar(mode) && strcmpi(mode, 'trace')
    run_trace(cases);
elseif ischar(mode) && strcmpi(mode, 'all')
    run_all_cases(cases);
else
    error('未知模式：%s（可用 all、1~4、trace）', num2str(mode));
end
end

% =========================================================================
function run_all_cases(cases)
% 跑全部场景，保存结果与绘图所需的汇总结构
Rs = cell(1, size(cases, 1));
for k = 1:size(cases, 1)
    [~, Rs{k}] = run_single_case(k, cases);
end

% 绘图数据：消融指标 + 减排贡献
plotdata = build_plot_data(Rs);
results_store.save('lowcarbon_ablation', plotdata);

% 汇总表（便于查看）
T = build_summary_table(Rs);
results_store.save_table('lowcarbon_ablation', T);
fprintf('\n[低碳消融] S0~S3 完成，结果已保存到 04_结果\\lowcarbon_ablation\n');
end

function [r, R] = run_single_case(k, cases)
% 跑单个场景
cid = cases{k,1};
ccs = cases{k,2};
ct  = cases{k,3};
fprintf('\n===== 低碳消融 %s（CCS-P2G=%d，碳交易=%d，动态因子=%d）=====\n', cid, ccs, ct, cases{k,4});

t0 = tic;
R = run_case(scenario_of(cid, ccs, ct, cases{k,4}));
ID = R.ID15;

r = struct();
r.id = cid;
r.cost = ID.obj_total;
r.net_em = ID.E_em_total;
r.raw_em = sum(ID.E_CO2_raw);
r.capture = sum(ID.E_CCS);
r.p2g_in = sum(ID.P_P2G_in);
r.quota = ID.E_q;
fprintf('[%s] 成本 = %.2f 元，净排 = %.2f 吨，捕集 = %.2f 吨，用时 %.1f s\n', ...
    cid, r.cost, r.net_em/1000, r.capture/1000, toc(t0));
end

function run_trace(cases)
% 跑四个场景并保存逐时轨迹
TR = struct([]);
for k = 1:size(cases, 1)
    cid = cases{k,1};
    ccs = cases{k,2};
    ct  = cases{k,3};
    fprintf('\n--- 轨迹 %s（CCS-P2G=%d，碳交易=%d，动态因子=%d）---\n', cid, ccs, ct, cases{k,4});
    R = run_case(scenario_of(cid, ccs, ct, cases{k,4}));
    t = struct('id', cid, 'ccs_p2g', ccs, 'ct_enable', ct, ...
        'E_CCS', double(R.ID15.E_CCS(:)), ...
        'P_P2G_in', double(R.ID15.P_P2G_in(:)), ...
        'E_CO2_raw', double(R.ID15.E_CO2_raw(:)), ...
        'E_t', double(R.ID15.E_t(:)), ...
        'P_buy', double(R.ID15.P_buy(:)));
    TR = [TR, t]; %#ok<AGROW>
end
results_store.save('lowcarbon_trace', struct('TR', TR));
fprintf('\n[低碳消融] 轨迹已保存到 04_结果\\lowcarbon_trace\n');
end

function scn = scenario_of(cid, ccs, ct, dyn)
% 动态排放因子独立于碳交易开关，不再与 ct 绑定（此前 S1/S2 标签与实际内容不符）
scn = struct('name', cid, 'switch', struct('ct', ct, 'dyn', dyn, 'ccs', ccs, 'ges', 1));
end

% =========================================================================
function P = build_plot_data(Rs)
% 转成绘图用的 abl 结构（与原来 S0_S3_ch344.csv 的口径一致）
n = numel(Rs);
abl = repmat(struct('metrics', struct()), 1, n);
for k = 1:n
    ID = Rs{k}.ID15;
    c = ID.cost;
    m = struct();
    m.ID_raw_emission   = sum(ID.E_CO2_raw);
    m.ID_CCS_capture    = sum(ID.E_CCS);
    m.ID_net_emission   = ID.E_em_total;
    m.ID_P2G_CO2_use    = sum_or_zero(ID, 'E_CO2_use_P2G');
    m.ID_buy_cost       = get_or_zero(c, 'C_buy')/1000;
    m.ID_om_cost        = (get_or_zero(c, 'C_om') + get_or_zero(c, 'C_GES'))/1000;
    m.ID_start_cost     = get_or_zero(c, 'C_su')/1000;
    m.ID_curtail_cost   = get_or_zero(c, 'C_cur')/1000;
    m.ID_CCS_cost       = get_or_zero(c, 'C_CCS')/1000;
    m.ID_carbon_cost    = get_or_zero(c, 'C_ct')/1000;
    m.ID_deviation_cost = (get_or_zero(c, 'C_dev') + get_or_zero(c, 'C_coord'))/1000;
    m.ID_sell_revenue   = get_or_zero(c, 'C_sell')/1000;
    abl(k).metrics = m;
end

net = [abl.metrics]; net = [net.ID_net_emission];
d1 = net(1) - net(2);                 % 仅碳交易
d2 = net(1) - net(3);                 % 仅 CCS-P2G
tot = net(1) - net(4);                % 总减排
P = struct('abl', abl, 'emScale', 1, 'costUnit', '千元', ...
           'contrib', [d1, d2, tot - d1 - d2, tot], ...
           'contribLabs', {{'仅碳交易', '仅CCS-P2G', '协同作用', '总减排'}});
end

function T = build_summary_table(Rs)
n = numel(Rs);
id = cell(n,1); cost = zeros(n,1); net = zeros(n,1); raw = zeros(n,1);
cap = zeros(n,1); p2g = zeros(n,1); quota = zeros(n,1);
for k = 1:n
    ID = Rs{k}.ID15;
    id{k} = Rs{k}.scenario;
    cost(k) = ID.obj_total;
    net(k)  = ID.E_em_total;
    raw(k)  = sum(ID.E_CO2_raw);
    cap(k)  = sum(ID.E_CCS);
    p2g(k)  = sum(ID.P_P2G_in);
    quota(k)= ID.E_q;
end
T = table(id, cost, net/1000, raw/1000, cap/1000, p2g, quota/1000, ...
    'VariableNames', {'case_id','cost_yuan','net_emission_t','raw_emission_t', ...
                      'ccs_capture_t','p2g_input_kWh','quota_t'});
end

function v = get_or_zero(s, name)
if isfield(s, name), v = s.(name); else, v = 0; end
end

function v = sum_or_zero(s, name)
if isfield(s, name), v = sum(s.(name)); else, v = 0; end
end
