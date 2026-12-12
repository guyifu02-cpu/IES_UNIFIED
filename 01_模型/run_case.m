function [R, A] = run_case(scenario)
%RUN_CASE  模型公共入口：一个完整算例 = 参数 → 数据 → 日前 → 日内 → 自检
%
%   用法：
%     R = run_case()            基准场景
%     R = run_case(scenario)    指定场景（开关/碳价/配额/GES 等）
%     [R, A] = run_case(...)    同时返回自检结果 A
%
%   说明：结果保存由 02_算例 的实验脚本负责，本函数只做计算与自检。

if nargin < 1 || isempty(scenario), scenario = struct(); end

t0 = tic;
p = set_params(scenario);
fprintf('\n===== run_case: %s =====\n', p.scenario_name);

%% 1. 参数与数据
data = prepare_data(p);

%% 2. 不确定性：场景生成 + 上调备用机会约束
SC = [];
R_unc = struct();
if isfield(p,'unc') && p.unc.enable == 1
    try
        SC = scene_builder(p, data, p.unc.N, p.unc.seed);
        data.reserve_up = SC.reserve_up;
        data.reserve_dn = SC.reserve_dn;
        if isfield(data,'ID15')
            q = linspace(1, p.T, p.ID15.T);
            data.ID15.reserve_up = interp1(1:p.T, SC.reserve_up, q, 'pchip');
            data.ID15.reserve_dn = interp1(1:p.T, SC.reserve_dn, q, 'pchip');
        end
        fprintf('[run_case] 场景生成完成：%d 场景，上调备用需求合计 %.1f kW。\n', ...
                SC.N, sum(SC.reserve_up));
    catch ME
        fprintf('[run_case] 场景生成跳过：%s\n', ME.message);
        SC = [];
    end
end

%% 3. 日前调度
[DA, sDA] = solve_day_ahead(data, p);
if ~sDA.success
    fprintf('[run_case] 带备用的日前求解失败（%s），回退到无备用方案。\n', sDA.message);
    data.reserve_up = []; data.reserve_dn = [];
    if isfield(data,'ID15'), data.ID15.reserve_up = []; data.ID15.reserve_dn = []; end
    [DA, sDA] = solve_day_ahead(data, p);
    if ~sDA.success, error('日前求解失败：%s', sDA.message); end
end

%% 3. 日内滚动
[ID, sID] = solve_intraday(DA, struct('E_q', DA.E_q), data, p);
if ~sID.success, error('日内求解失败：%s', sID.message); end

%% 3.1 样本路径评价：确定性方案 vs 加备用方案
if ~isempty(SC) && isfield(p,'unc') && p.unc.eval_enable == 1
    try
        data0 = data; data0.reserve_up = []; data0.reserve_dn = [];
        if isfield(data0,'ID15'), data0.ID15.reserve_up = []; data0.ID15.reserve_dn = []; end
        [DA0, s0] = solve_day_ahead(data0, p);
        if s0.success
            R_unc.eval_with    = scenario_eval(DA,  SC, p, data);
            R_unc.eval_without = scenario_eval(DA0, SC, p, data);
            R_unc.DA_no_reserve = DA0;
        end
    catch ME
        fprintf('[run_case] 样本路径评价失败：%s\n', ME.message);
    end
end

%% 4. 结果打包
R = struct();
R.DA = DA;
R.ID15 = ID;
R.ID = ID;
R.params = p;
R.data = data;
R.status = struct('DA', sDA, 'ID', sID);
R.scenario = p.scenario_name;
if ~isempty(SC)
    R.uncertainty = R_unc;
    R.uncertainty.scenes = SC;
end
R.runtime = toc(t0);

% 4.1 广义储能等效刻画（参照刘效辰方法，纯后处理）
try
    R.ges = ges_metrics(R);
catch ME
    fprintf('ges_metrics 失败：%s\n', ME.message);
end

%% 5. 结果自检
A = audit_result(R);
if ~A.pass && isfield(p,'audit') && isfield(p.audit,'strict') && p.audit.strict
    error('run_case: 结果自检未通过（详见上方 audit 输出），算例终止。');
end

fprintf('[run_case] %s 完成：DA %.2f 元 / ID %.2f 元，净排放 %.2f 吨，捕获 %.2f 吨，用时 %.1fs\n', ...
    p.scenario_name, DA.obj, ID.obj_total, ID.E_em_total/1000, sum(ID.E_CCS)/1000, R.runtime);
end
