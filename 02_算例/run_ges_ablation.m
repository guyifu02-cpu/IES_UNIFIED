function T = run_ges_ablation()
%RUN_GES_ABLATION  广义储能消融算例（G0~G3）
%
%   用法：run_ges_ablation
%   流程：定义 4 个场景 → 逐场景求解 → 汇总成表 → 保存
%
%   结果：04_结果\ges_ablation\latest_table.mat（由 results_store 统一保存）

%% 1. 场景表：{场景键, 显示名, 结果编号}
cases = {
    'G0', 'No GES',       'G0_no_GES'
    'G1', 'BES only',     'G1_BES_only'
    'G2', 'BES+HVAC',     'G2_BES_HVAC'
    'G3', 'BES+HVAC+EV',  'G3_BES_HVAC_EV'
};

%% 2. 逐场景求解并整理结果
rows = cell(size(cases, 1), 1);
for k = 1:size(cases, 1)
    if exist('yalmip', 'file') == 2, yalmip('clear'); end
    fprintf('\n===== GES 消融 %s（%s）=====\n', cases{k,1}, cases{k,2});
    t0 = tic;
    r = run_case(struct('ges_case', cases{k,1}));
    rows{k} = summary_row(cases{k,3}, cases{k,2}, r);
    fprintf('  %s：ID = %.2f 元，排放 = %.2f 吨，用时 %.1f s\n', ...
        rows{k}.case_id, rows{k}.ID_total_cost, rows{k}.ID_total_emission/1000, toc(t0));
end
T = struct2table([rows{:}]);

%% 3. 保存汇总
results_store.save_table('ges_ablation', T);
fprintf('\n[GES 消融] 汇总已保存到 04_结果\\ges_ablation\\latest_table.mat\n');
end

% =========================================================================
function m = summary_row(case_id, case_name, r)
% 把一次 run_case 的结果整理成汇总表的一行
ID = r.ID15;
m = struct();
m.case_id = string(case_id);
m.case_name = string(case_name);
m.run_success = 1;
m.error_message = "";
m.DA_total_cost = r.DA.obj;
m.ID_total_cost = ID.obj_total;
m.ID_total_emission = ID.E_em_total;
m.ID_carbon_cost = get_or_nan(ID.cost, 'C_ct');
m.ID_peak_grid_buy = max_or_nan(ID, 'P_buy');
m.BES_throughput  = throughput(ID, 'P_BES_ch',  'P_BES_dis');
m.HVAC_throughput = throughput(ID, 'P_HVAC_ch', 'P_HVAC_dis');
m.EV_throughput   = throughput(ID, 'P_EV_ch',   'P_EV_dis');
end

function v = get_or_nan(s, name)
if isfield(s, name), v = s.(name); else, v = NaN; end
end

function v = max_or_nan(s, name)
if isfield(s, name), v = max(s.(name)); else, v = NaN; end
end

function v = throughput(ID, ch_field, dis_field)
v = 0;
if isfield(ID, ch_field),  v = v + sum(abs(ID.(ch_field)));  end
if isfield(ID, dis_field), v = v + sum(abs(ID.(dis_field))); end
end
