function R = run_day_ahead()
%RUN_DAY_AHEAD  日前调度算例（只跑日前，不跑日内滚动）
%
%   用法：run_day_ahead
%   结果：04_结果\day_ahead\latest.mat（由 results_store 统一保存）
%   流程：参数 → 数据 → 日前优化 → 保存结果

if exist('yalmip', 'file') == 2, yalmip('clear'); end

%% 1. 参数与数据
p = set_params(struct());
data = prepare_data(p);

%% 2. 日前求解
t0 = tic;
[DA, st] = solve_day_ahead(data, p);
if ~st.success
    error('日前求解失败：%s', st.message);
end

%% 3. 结果打包
R = struct();
R.DA = DA;
R.params = p;
R.data = data;
R.status = st;
R.scenario = 'day_ahead';
R.runtime = toc(t0);

%% 4. 保存
results_store.save('day_ahead', R);

%% 5. 打印摘要
fprintf('\n[日前] 完成：总成本 %.2f 元，净排放 %.2f 吨，用时 %.1f s\n', ...
    DA.obj, DA.E_em_total/1000, R.runtime);
fprintf('[日前] 已保存到 04_结果\\day_ahead\\latest.mat\n');
end
