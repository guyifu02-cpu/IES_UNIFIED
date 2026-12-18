function R = run_intraday_rolling()
%RUN_INTRADAY_ROLLING  日前—日内滚动修正算例
%
%   用法：run_intraday_rolling
%   结果：04_结果\rolling\latest.mat
%   流程：读取日前结果 → 96 个 15 min 窗口滚动优化 → 保存

if exist('yalmip', 'file') == 2, yalmip('clear'); end

%% 1. 按当前参数重新求解日前（避免读取上次保存的过期结果）
[DA, p, data] = compute_day_ahead_fresh();

%% 2. 日内滚动求解
t0 = tic;
[ID, st] = solve_intraday(DA, struct('E_q', DA.E_q), data, p);
if ~st.success
    error('日内求解失败：%s', st.message);
end

%% 3. 结果打包
R = struct();
R.DA = DA;
R.ID15 = ID;
R.ID = ID;
R.params = p;
R.data = data;
R.status = struct('DA', struct('success', true, 'message', 'loaded'), 'ID', st);
R.scenario = 'rolling';
R.runtime = toc(t0);

%% 4. 保存
results_store.save('rolling', R);

%% 5. 打印摘要
fprintf('\n[日内] 完成：日前 %.2f 元 -> 日内 %.2f 元，净排放 %.2f 吨，用时 %.1f s\n', ...
    DA.obj, ID.obj_total, ID.E_em_total/1000, R.runtime);
fprintf('[日内] 已保存到 04_结果\\rolling\\latest.mat\n');
end

% =========================================================================
function [DA, p, data] = compute_day_ahead_fresh()
% 用当前参数与当前数据重新求解日前
% （原实现读取 results_store 中上次保存的 DA，改参数后会拿旧数据算，且无任何提示）
fprintf('[日内] 按当前参数重新求解日前调度...\n');
p = set_params(struct());
data = prepare_data(p);
[DA, st] = solve_day_ahead(data, p);
if ~st.success
    error('日前求解失败：%s', st.message);
end
end
