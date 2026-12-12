function main(task)
%MAIN  第三章总入口：按论文算例顺序执行全部实验。
%
%   用法（参数用算例名，不用章节号）：
%     main                  % 全部：day_ahead → ges → lowcarbon → rolling → sensitivity → 绘图
%     main('day_ahead')     % 日前调度算例
%     main('ges')           % 广义储能消融算例（G0~G3）
%     main('lowcarbon')     % 低碳机制消融算例（S0~S3）
%     main('rolling')       % 日前—日内滚动修正算例
%     main('sensitivity')   % 碳因子敏感性算例（碳价/奖励折减/配额）
%     main('ch2')          % 第二章风光功率预测算例（真实数据，耗时较长）
%     main('plot')          % 只重画最近一次算例对应的图
%     main('plotall')       % 只重画全部图 3-4 ~ 图 3-27
%
%   调用链：main → 02_算例 的 run_* → 01_模型 的 run_case / solve_* → 04_结果
%           main('plot') → 03_绘图\plot_ch3 → 05_图\第三章

if nargin < 1 || isempty(task), task = 'all'; end
task = lower(char(task));

% 路径只在这里设置一次
root = fileparts(mfilename('fullpath'));
addpath(root, '-begin');
addpath(fullfile(root, '01_模型'), '-begin');
addpath(fullfile(root, '02_算例'), '-begin');
addpath(fullfile(root, '03_绘图'), '-begin');
addpath(fullfile(root, '06_预测算法'), '-begin');
if exist('D:\yalmip', 'dir')
    addpath(genpath('D:\yalmip'), '-begin');
end
rehash path; cd(root);

switch task
    case 'all'
        run_day_ahead();        mark_task(root, 'day_ahead');
        run_ges_ablation();     mark_task(root, 'ges');
        run_lowcarbon_ablation(); mark_task(root, 'lowcarbon');
        run_intraday_rolling(); mark_task(root, 'rolling');
        run_carbon_sensitivity('price');
        run_carbon_sensitivity('discount');
        run_carbon_sensitivity('quota');
        mark_task(root, 'all');
        plot_ch3();
    case 'day_ahead'
        run_day_ahead();
        mark_task(root, 'day_ahead');
    case 'ges'
        run_ges_ablation();
        mark_task(root, 'ges');
    case 'lowcarbon'
        run_lowcarbon_ablation();
        mark_task(root, 'lowcarbon');
    case 'rolling'
        run_intraday_rolling();
        mark_task(root, 'rolling');
    case 'sensitivity'
        run_carbon_sensitivity('price');
        run_carbon_sensitivity('discount');
        run_carbon_sensitivity('quota');
        mark_task(root, 'sensitivity');
    case 'ch2'
        run_ch2_prediction();   % 第二章风光功率预测（真实数据 + NGBoost-ELM-GRU）
        mark_task(root, 'ch2');
    case 'plot'
        plot_ch3();
    case 'plotall'
        mark_task(root, 'all');
        plot_ch3();
    otherwise
        error('main: 未知任务 "%s"（可用 all / day_ahead / ges / lowcarbon / rolling / sensitivity / ch2 / plot / plotall）', task);
end
end

function mark_task(root, task)
% 记录最近一次完成的算例，plot_ch3 据此只画对应图
fid = fopen(fullfile(root, '04_结果', 'last_task.txt'), 'w');
if fid > 0
    fprintf(fid, '%s', task);
    fclose(fid);
end
end
