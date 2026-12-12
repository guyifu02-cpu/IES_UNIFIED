function plot_ch3()


root   = fileparts(mfilename('fullpath'));   % 03_绘图
proj   = fileparts(root);                    % 项目根目录
outDir = fullfile(proj, '05_图', '第三章');
if ~exist(outDir, 'dir'), mkdir(outDir); end

K = plotkit();

S  = K.style();
D  = K.load_data(fullfile(proj, '04_结果'));
D  = local_attach_344(D, proj);


jobs = build_jobs();
ids = K.last_task_figures(proj);
jobs = jobs(ismember([jobs{:, 1}], ids), :);
fprintf('plot_ch3: %d figure(s) -> %s\n', size(jobs, 1), outDir);
for k = 1:size(jobs, 1)
    try
        fh = jobs{k, 3};
        fh(D, S, outDir, proj);
        fprintf('  [ok] 图3-%d %s\n', jobs{k, 1}, jobs{k, 2});
    catch ME
        warning('plot_ch3:figFailed', '图3-%d failed: %s', jobs{k, 1}, ME.message);
    end
end
fprintf('plot_ch3: done -> %s\n', outDir);
end



function jobs = build_jobs()
jobs = {


    4, '日前调度电功率平衡结果', @(D,S,outdir,proj) f04(D, S, outdir); ...
    5, '日前调度热功率平衡结果', @(D,S,outdir,proj) f05(D, S, outdir); ...
    6, '日前调度气功率平衡结果', @(D,S,outdir,proj) f06(D, S, outdir); ...
    7, '可再生能源消纳结果', @(D,S,outdir,proj) f07(D, S, outdir); ...
    8, '日前调度储能运行结果', @(D,S,outdir,proj) f08(D, S, outdir); ...
    9, '日前调度碳排放构成结果', @(D,S,outdir,proj) f09(D, S, outdir); ...
    10, '日前—日内调度成本构成对比', @(D,S,outdir,proj) f10(D, S, outdir); ...
    11, '广义储能消融综合指标对比结果', @(D,S,outdir,proj) f11(D, S, outdir); ...
    12, '广义储能吞吐量分解结果', @(D,S,outdir,proj) f12(D, S, outdir); ...
    13, '消融场景下碳排放与CCS捕集对比', @(D,S,outdir,proj) f13(D.abl344, S, outdir, '消融场景下碳排放与CCS捕集对比'); ...
    14, '低碳机制消融场景下执行成本构成对比', @(D,S,outdir,proj) f14(D.abl344, S, outdir, '低碳机制消融场景下执行成本构成对比'); ...
    15, 'CCS-P2G与奖惩碳交易机制的减排贡献分解', @(D,S,outdir,proj) f15(D.abl344, S, outdir, 'CCS-P2G与奖惩碳交易机制的减排贡献分解'); ...
    16, '日前—日内源侧偏差修正结果', @(D,S,outdir,proj) f16(D, S, outdir); ...
    17, '日前—日内购能修正结果', @(D,S,outdir,proj) f17(D, S, outdir); ...
    18, '日前—日内储能状态修正结果', @(D,S,outdir,proj) f18(D, S, outdir); ...
    19, '碳配额更新与累计碳偏差结果', @(D,S,outdir,proj) f19(D, S, outdir); ...
    20, '日前—日内综合指标对比结果', @(D,S,outdir,proj) f20(D, S, outdir); ...
    21, '碳价系数对系统总成本和净碳排放的影响', @(D,S,outdir,proj) f21(D, S, outdir); ...
    22, '碳价系数对CCS捕集量和碳交易成本的影响', @(D,S,outdir,proj) f22(D, S, outdir); ...
    23, '奖励折减系数对系统总成本和净碳排放的影响', @(D,S,outdir,proj) f23(D, S, outdir); ...
    24, '奖励折减系数对 CCS 捕集量和碳交易成本的影响', @(D,S,outdir,proj) f24(D, S, outdir); ...
    25, '碳价系数响应的切换阈值与推荐运行区间', @(D,S,outdir,proj) f25(S, fullfile(proj, '04_结果'), outdir); ...
    26, '碳价系数与碳配额系数对 CCS 捕集量的协同影响', @(D,S,outdir,proj) f26(S, fullfile(proj, '04_结果'), outdir); ...
    27, '碳配额收紧对系统运行成本与净碳排放的影响', @(D,S,outdir,proj) f27(S, fullfile(proj, '04_结果'), outdir);

};
end


function D = local_attach_344(D, proj)
K = plotkit();

% 3.4.4 固定图数据源：优先读取可追溯的冻结数据，
% 不让当前实验输出覆盖论文图。
frozen = fullfile(proj, '04_结果', 'ch3_sec44_frozen', 'S0_S3.csv');
if exist(frozen, 'file')
    D.abl344 = K.load_344(frozen);
    D.abl344_source = frozen;
    D.abl344_frozen = true;
    fprintf('[3.4.4] 使用固定图数据源: %s\n', frozen);
    % 同步把数据来源清单放到图目录，保证图能追溯到数据版本。
    fdir = fullfile(proj, '05_图', '第三章');
    if ~exist(fdir, 'dir'), mkdir(fdir); end
    mf = fullfile(proj, '04_结果', 'ch3_sec44_frozen', 'data_manifest.json');
    if exist(mf, 'file')
        copyfile(mf, fullfile(fdir, 'figure_data_source_3.4.4.json'));
    end
    return;
end

% 回退：当前实验结果
try
    D.abl344 = results_store.load('lowcarbon_ablation');
catch
    f = fullfile(proj, '04_结果', '消融', 'S0_S3_ch344.csv');
    if exist(f, 'file')
        D.abl344 = K.load_344(f);
    else
        D.abl344 = [];
    end
end
end


function f04(D, S, outdir)
% 图3-4：日前电功率平衡
K = plotkit();
R = D.E2; DA = R.DA; data = R.data; params = R.params;
T = params.T; t = 1:T; mk = 1:2:T;

Le    = K.field(data, 'P_load_e_DA', T, zeros(1, T));
Lfix  = K.field(data, 'P_load_e_fix_DA', T, Le);
HVb   = K.field(data, 'P_HVAC_base_DA', T, zeros(1, T));
HVACa = K.field(DA, 'P_HVAC_actual', T, HVb);
WT    = K.field(DA, 'P_WT', T, zeros(1, T));
PV    = K.field(DA, 'P_PV', T, zeros(1, T));
CHPe  = K.field(DA, 'P_CHP_e', T, zeros(1, T));
buy   = K.field(DA, 'P_buy', T, zeros(1, T));
sell  = K.field(DA, 'P_sell', T, zeros(1, T));
P2Gin = K.field(DA, 'P_P2G_in', T, zeros(1, T));
P2Gout= K.field(DA, 'P_P2G_out', T, zeros(1, T));
CCSp  = K.field(DA, 'P_CCS', T, zeros(1, T));
Bch   = K.field(DA, 'P_BES_ch', T, zeros(1, T));
Bdis  = K.field(DA, 'P_BES_dis', T, zeros(1, T));
EVch  = K.field(DA, 'P_EV_ch', T, zeros(1, T));
EVdis = K.field(DA, 'P_EV_dis', T, zeros(1, T));

demand = Lfix + HVACa + EVch + Bch + P2Gin + CCSp + sell;

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
Y = [WT(:), PV(:), CHPe(:), buy(:), Bdis(:), EVdis(:)];
b = bar(ax, t, Y, 0.82, 'stacked', 'EdgeColor', 'none');
cc = [S.C.WT; S.C.PV; S.C.CHP; S.C.GridBuy; S.C.BES; S.C.EV];
for k = 1:numel(b), b(k).FaceColor = cc(k, :); end
plot(ax, t, demand, '-', 'Color', S.C.black, 'LineWidth', S.lw, ...
    'Marker', 'o', 'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
K.xlabel(ax, '时间 (小时)', S);
K.ylabel(ax, '功率 (千瓦)', S);
K.format(ax, S);
K.time_ticks(ax, 1, T, 2);
K.legend(ax, {'风电', '光伏', 'CHP 发电', '电网购电', '电池放电', 'EV 反送电', '电负荷合计'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '日前调度电功率平衡结果');
end

% =========================================================================
%  Fig 3-4  heat balance
% =========================================================================

function f05(D, S, outdir)
% 图3-5：日前热功率平衡
K = plotkit();
R = D.E2; DA = R.DA; data = R.data; params = R.params;
T = params.T; t = 1:T; mk = 1:2:T;

Lh   = K.field(data, 'P_load_h_DA', T, zeros(1, T));
CHPh = K.field(DA, 'P_CHP_h', T, zeros(1, T));
GBh  = K.field(DA, 'P_GB_h', T, zeros(1, T));

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, t, [CHPh(:), GBh(:)], 0.82, 'stacked', 'EdgeColor', 'none');
b(1).FaceColor = [0.85 0.20 0.20];   % CHP 供热 红
b(2).FaceColor = [0.96 0.48 0.22];   % GB 供热 橙红
plot(ax, t, Lh, '-', 'Color', S.C.black, 'LineWidth', S.lw, ...
    'Marker', 'o', 'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
K.xlabel(ax, '时间 (小时)', S);
K.ylabel(ax, '热功率 (千瓦)', S);
K.format(ax, S);
K.time_ticks(ax, 1, T, 2);
yl = ylim(ax); ylim(ax, [0, yl(2)]);
K.legend(ax, {'CHP 供热', 'GB 供热', '热负荷'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '日前调度热功率平衡结果');
end

% =========================================================================
%  Fig 3-5  gas balance
% =========================================================================

function f06(D, S, outdir)
% 图3-6：日前气功率平衡
K = plotkit();
R = D.E2; DA = R.DA; data = R.data; params = R.params;
T = params.T; t = 1:T; mk = 1:2:T;

Lg     = K.field(data, 'P_load_g_DA', T, zeros(1, T));
Gbuy   = K.field(DA, 'G_buy', T, zeros(1, T));
P2Gout = K.field(DA, 'P_P2G_out', T, zeros(1, T));
P2G_used = max(0, Lg - Gbuy);   % P2G 满足气负荷的部分（其余进储气罐）

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, t, [Gbuy(:), P2G_used(:)], 0.82, 'stacked', 'EdgeColor', 'none');
b(1).FaceColor = [0.13 0.52 0.28];   % 外购气 深绿
b(2).FaceColor = [0.45 0.76 0.42];   % P2G 产气 浅绿
plot(ax, t, Lg, '-', 'Color', S.C.black, 'LineWidth', S.lw, ...
    'Marker', 's', 'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
K.xlabel(ax, '时间 (小时)', S);
K.ylabel(ax, '天然气 (千瓦)', S);
K.format(ax, S);
K.time_ticks(ax, 1, T, 2);
K.legend(ax, {'外购气', 'P2G 产气', '气负荷'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '日前调度气功率平衡结果');
end

% =========================================================================
%  Fig 3-6  renewable dispatch (two lines)
% =========================================================================

function f07(D, S, outdir)
% 图3-7：可再生能源消纳
K = plotkit();
R = D.E2; DA = R.DA; params = R.params;
T = params.T; t = 1:T; mk = 1:2:T;
WT = K.field(DA, 'P_WT', T, zeros(1, T));
PV = K.field(DA, 'P_PV', T, zeros(1, T));

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
plot(ax, t, WT, '-o', 'Color', S.C.WT, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax, t, PV, '-s', 'Color', S.C.PV, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
K.xlabel(ax, '时间 (小时)', S);
K.ylabel(ax, '功率 (千瓦)', S);
K.format(ax, S);
K.time_ticks(ax, 1, T, 2);
K.legend(ax, {'风电 WT', '光伏 PV'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '可再生能源消纳结果');
end

% =========================================================================
%  Fig 3-7  generalized storage operation (three rows, bar + state line)
% =========================================================================

function f08(D, S, outdir)
% 图3-8：日前储能运行
K = plotkit();
R = D.E2; DA = R.DA; params = R.params;
T = params.T; t = 1:T; mk = 1:2:T;
Bch = K.field(DA, 'P_BES_ch', T, 0);   Bdis = K.field(DA, 'P_BES_dis', T, 0);
Hch = K.field(DA, 'P_HVAC_ch', T, 0);  Hdis = K.field(DA, 'P_HVAC_dis', T, 0);
Ech = K.field(DA, 'P_EV_ch', T, 0);    Edis = K.field(DA, 'P_EV_dis', T, 0);
EB = K.field(DA, 'E_BES', T + 1, zeros(1, T + 1));
EH = K.field(DA, 'E_HVAC', T + 1, zeros(1, T + 1));
EE = K.field(DA, 'E_EV', T + 1, zeros(1, T + 1));

fig = K.newfig(S, S.h9, S.figW1);

ax1 = subplot(3, 1, 1, 'Parent', fig); hold(ax1, 'on');
b1 = bar(ax1, t, [Bdis(:), -Bch(:)], 0.80, 'stacked', 'EdgeColor', 'none');
b1(1).FaceColor = S.C.BES; b1(2).FaceColor = S.C.BES; b1(2).FaceAlpha = 0.40;
yyaxis(ax1, 'right');
plot(ax1, 0:T, EB, '-o', 'Color', S.C.BES, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w', 'MarkerIndices', 1:2:numel(EB));
yyaxis(ax1, 'left');
K.format(ax1, S);
K.time_ticks(ax1, 1, T, 2);
K.legend(ax1, {'电池放电', '电池充电', '电池 SOC'}, S);

ax2 = subplot(3, 1, 2, 'Parent', fig); hold(ax2, 'on');
b2 = bar(ax2, t, [Hdis(:), -Hch(:)], 0.80, 'stacked', 'EdgeColor', 'none');
b2(1).FaceColor = S.C.HVAC; b2(2).FaceColor = S.C.HVAC; b2(2).FaceAlpha = 0.40;
yyaxis(ax2, 'right');
plot(ax2, 0:T, EH, '-o', 'Color', S.C.HVAC, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w', 'MarkerIndices', 1:2:numel(EH));
K.ylabel(ax2, '储能状态 (千瓦时)', S);
yyaxis(ax2, 'left');
K.ylabel(ax2, '功率 (千瓦)', S);
K.format(ax2, S);
K.time_ticks(ax2, 1, T, 2);
K.legend(ax2, {'空调放电', '空调充电', '空调等效储能'}, S);

ax3 = subplot(3, 1, 3, 'Parent', fig); hold(ax3, 'on');
b3 = bar(ax3, t, [Edis(:), -Ech(:)], 0.80, 'stacked', 'EdgeColor', 'none');
b3(1).FaceColor = S.C.EV; b3(2).FaceColor = S.C.EV; b3(2).FaceAlpha = 0.40;
yyaxis(ax3, 'right');
plot(ax3, 0:T, EE, '-o', 'Color', S.C.EV, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w', 'MarkerIndices', 1:2:numel(EE));
yyaxis(ax3, 'left');
K.xlabel(ax3, '时间 (小时)', S);
K.format(ax3, S);
K.time_ticks(ax3, 1, T, 2);
K.legend(ax3, {'EV 放电', 'EV 充电', 'EV SOC'}, S);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前调度储能运行结果');
end

% =========================================================================
%  Fig 3-8  carbon composition + cumulative quota
% =========================================================================

function f09(D, S, outdir)
% 图3-9：日前碳排放构成
K = plotkit();
R = D.E2; DA = R.DA; params = R.params;
T = params.T; dt = params.dt; t = 1:T;
CCS  = K.field(DA, 'E_CCS', T, 0) / 1000;
Eraw = K.field(DA, 'E_CO2_raw', T, K.field(DA, 'E_tilde_t', T, 0)) / 1000;
Enet = K.field(DA, 'E_CO2_net', T, K.field(DA, 'E_t', T, 0)) / 1000;
Eq   = K.field(DA, 'E_tilde_t', T, 0) / 1000;

fig = K.newfig(S, S.h6);
ax1 = subplot(1, 2, 1, 'Parent', fig); hold(ax1, 'on');
b = bar(ax1, t, [Eraw(:), CCS(:), Enet(:)], 0.80, 'grouped', 'EdgeColor', 'none');
b(1).FaceColor = S.C.Raw; b(2).FaceColor = S.C.CCS; b(3).FaceColor = S.C.Net;
K.xlabel(ax1, '时间 (小时)', S);
K.ylabel(ax1, '碳排放 (吨)', S);
K.format(ax1, S);
K.time_ticks(ax1, 1, T, 4);
K.legend(ax1, {'原始排放', 'CCS 捕集', '净排放'}, S);

ax2 = subplot(1, 2, 2, 'Parent', fig); hold(ax2, 'on');
plot(ax2, t, cumsum(Enet) * dt, '-', 'Color', S.C.Net, 'LineWidth', S.lw);
plot(ax2, t, cumsum(Eq) * dt, '--', 'Color', S.C.Quota, 'LineWidth', S.lw);
K.xlabel(ax2, '时间 (小时)', S);
K.ylabel(ax2, '累计碳排放 (吨)', S);
K.format(ax2, S);
K.time_ticks(ax2, 1, T, 4);
K.legend(ax2, {'累计排放', '累计配额'}, S);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前调度碳排放构成结果');
end

% =========================================================================
%  Fig 3-9  DA / ID cost composition
% =========================================================================

function f10(D, S, outdir)
% 图3-10：日前—日内成本构成
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
comps = {'启动', 'CCS', '碳成本', '偏差'};
DAv = [K.cost(DA, 'C_su'), K.cost(DA, 'C_CCS'), K.cost(DA, 'C_ct'), 0];
IDv = [0, K.cost(ID, 'C_CCS'), K.cost(ID, 'C_ct'), K.cost(ID, 'C_dev')];
[~, si] = sort(DAv + IDv, 'ascend');   % left-to-right, low-to-high
comps = comps(si); DAv = DAv(si); IDv = IDv(si);
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, 1:numel(comps), [DAv(:), IDv(:)], 0.72, 'grouped', 'EdgeColor', 'none');
b(1).FaceColor = S.C.DA; b(2).FaceColor = S.C.ID;
set(ax, 'XTick', 1:numel(comps), 'XTickLabel', comps, 'XTickLabelRotation', 0);
K.ylabel(ax, '成本 (元)', S);
K.format(ax, S);
K.legend(ax, {'日前 DA', '日内 ID'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '日前—日内调度成本构成对比');
end

function f11(D, S, outdir)
% 图3-11：GES 消融综合指标
K = plotkit();
% 消融分析：四个指标统一用"相对无GES 的变化量"（零基准柱状图会把 6% 的差异
% 压成几乎等长）；购能成本与总成本几乎同型，换成高峰购电。
% 视觉参考：低饱和配色 + 点状横网格 + 仅左/下轴框 + 柱顶数值 + 面板小标题。
G = D.E4; L = G.summary_table;
cid = cellstr(string(L.case_id));
cn  = {'G0', 'G1', 'G2', 'G3'};   % 横轴统一为 G0~G3
n   = numel(cn);

obj  = L.ID_total_cost(:);
net  = L.ID_total_emission(:) / 1000;
thr  = L.BES_throughput(:) + L.HVAC_throughput(:) + L.EV_throughput(:);
peak = L.ID_peak_grid_buy(:);

vals   = {obj - obj(1), net - net(1), thr, peak - peak(1)};
ylabs  = {'总成本变化量 (元)', '净碳排放变化量 (吨)', ...
          '广义储能吞吐量 (千瓦时)', '高峰购电变化量 (千瓦)'};
ptitle = {'(a) 运行成本', '(b) 净碳排放', '(c) 储能吞吐量', '(d) 高峰购电'};

pal = S.C.scene;   % 沿用第三章的场景配色

fig = K.newfig(S, S.h9);
for k = 1:4
    ax = subplot(2, 2, k, 'Parent', fig); hold(ax, 'on');
    y = vals{k};
    for i = 1:n
        if ~isfinite(y(i)), continue; end
        bar(ax, i, y(i), 0.58, 'FaceColor', pal(min(i, 4), :), 'EdgeColor', 'none');
    end
    set(ax, 'XTick', 1:n);
    K.ylabel(ax, ylabs{k}, S);
    K.format(ax, S);


    % 基准线必须落在 0：值域全正 -> 轴下限=0；全负 -> 轴上限=0；正负混合 -> 两侧留白
    yv = y(isfinite(y));
    ylo = min(yv); yhi = max(yv);
    if ylo >= 0
        ylim(ax, [0, yhi * 1.28 + eps]);
    elseif yhi <= 0
        ylim(ax, [ylo * 1.28, 0]);
    else
        sp = yhi - ylo; ylim(ax, [ylo - 0.17 * sp, yhi + 0.18 * sp]);   % 上下都留够数值标注
    end
    plot(ax, [0.4, n + 0.6], [0 0], '-', 'Color', [0.22 0.22 0.22], 'LineWidth', 0.6);

    yl = ylim(ax);
    off = 0.035 * (yl(2) - yl(1));
    zeroAtTop = abs(yl(2)) < 1e-9 * max(1, abs(yl(1)));      % 0 在上边界
    zeroAtBot = abs(yl(1)) < 1e-9 * max(1, abs(yl(2)));      % 0 在下边界
    for i = 1:n
        if ~isfinite(y(i)), continue; end
        if y(i) > 0
            va = 'bottom'; yy = y(i) + off;
        elseif y(i) < 0
            va = 'top'; yy = y(i) - off;
        elseif zeroAtTop                       % 零值柱且 0 在顶部 -> 标在零线下方（轴内）
            va = 'top'; yy = -off;
        else                                   % 否则标在零线上方（轴内）
            va = 'bottom'; yy = +off;
        end
        text(ax, i, yy, sprintf('%+.0f', y(i)), 'HorizontalAlignment', 'center', ...
            'VerticalAlignment', va, 'FontSize', 8, 'FontName', S.fontEN, 'Color', [0.2 0.2 0.2]);
    end
    title(ax, ptitle{k}, 'FontName', S.font, 'FontSize', 8.5, 'Color', S.C.black, ...
        'Interpreter', 'none');
    K.category_labels(ax, cn, S, '', 8);
end
K.finalize(fig, S);
K.save(fig, S, outdir, '广义储能消融综合指标对比结果');
end

% =========================================================================
%  Fig 3-11  GES throughput decomposition (stacked bars)
% =========================================================================

function f12(D, S, outdir)
% 图3-12：GES 吞吐量分解
K = plotkit();
L = D.E4.summary_table;
cid = cellstr(string(L.case_id));
cn = {'G0', 'G1', 'G2', 'G3'};   % 横轴统一为 G0~G3
x = 1:numel(cn);
Y = [L.BES_throughput(:), L.HVAC_throughput(:), L.EV_throughput(:)];

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, x, Y, 0.62, 'stacked', 'EdgeColor', 'none');
b(1).FaceColor = S.C.BES; b(2).FaceColor = S.C.HVAC; b(3).FaceColor = S.C.EV;
% 段内数值标注（与旧版风格一致）
for i = 1:numel(x)
    base = 0;
    for k = 1:size(Y,2)
        v = Y(i,k);
        if v > 1
            text(ax, x(i), base + v/2, sprintf('%.0f', v), ...
                'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
                'FontName', S.fontEN, 'FontSize', 7.5, 'Color', [1 1 1]);
        end
        base = base + v;
    end
end
set(ax, 'XTick', x);
K.ylabel(ax, '吞吐量 (千瓦时)', S);
K.format(ax, S);
K.category_labels(ax, cn, S, '');
K.legend(ax, {'电池', '空调', 'EV'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '广义储能吞吐量分解结果');
end

% =========================================================================
%  Fig 3-12 ~ 3-15  low-carbon mechanism ablation
%  这三个函数同时服务两套数据，输出名由调用方给定，避免同一套图出现两个编号：
%    D.abl = v23 消融结果（8 项成本、元）  -> 图3-12/3-13/3-14（旧编号）
%    D.abl = 04_结果\消融\S0_S3_ch344.csv（4 项成本、千元）-> 图3-13/3-14/3-15
% =========================================================================

function f13(D, S, outdir, fname)
% 图3-13：消融碳排放与捕集
K = plotkit();
if nargin < 4, fname = '低碳机制消融场景下碳排放与CCS捕集对比'; end
abl = D.abl; M = [abl.metrics];
cn = {'S0', 'S1', 'S2', 'S3'};   % 横轴统一为 S0~S3
x = 1:numel(abl);
rawE = [M.ID_raw_emission] / D.emScale;
ccsE = [M.ID_CCS_capture] / D.emScale;
netE = [M.ID_net_emission] / D.emScale;

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
% 有 P2G 利用量时画四组柱（与原“碳流对比”图一致），否则三组
if isfield(M(1), 'ID_P2G_CO2_use')
    useE = [M.ID_P2G_CO2_use] / D.emScale;
    Y  = [rawE(:), ccsE(:), useE(:), netE(:)];
    cc = [S.C.Raw; S.C.CCS; S.C.P2G; S.C.Net];
    labs = {'原始排放', 'CCS 捕集', 'P2G 利用', '净排放'};
else
    Y  = [rawE(:), ccsE(:), netE(:)];
    cc = [S.C.Raw; S.C.CCS; S.C.Net];
    labs = {'原始排放', 'CCS 捕集', '净排放'};
end
b = bar(ax, x, Y, 0.72, 'grouped', 'EdgeColor', 'none');
for k = 1:size(Y, 2), b(k).FaceColor = cc(k, :); end
set(ax, 'XTick', x);
K.ylabel(ax, '碳排放 (吨)', S);
K.format(ax, S);
K.category_labels(ax, cn, S, '');
K.legend(ax, labs, S);
K.finalize(fig, S);
K.save(fig, S, outdir, fname);
end

function f14(D, S, outdir, fname, ylimVals)
% 图3-14：消融成本构成
K = plotkit();
if nargin < 4, fname = '低碳机制消融场景下执行成本构成对比'; end
abl = D.abl; M = [abl.metrics];
cn = {'S0', 'S1', 'S2', 'S3'};   % 横轴统一为 S0~S3
x = 1:numel(abl);

cnames = {'购能', '运维', '启动', '弃电', 'CCS', '碳成本', '偏差', '售电收益(-)'};
fields = {'ID_buy_cost', 'ID_om_cost', 'ID_start_cost', 'ID_curtail_cost', 'ID_CCS_cost', ...
          'ID_carbon_cost', 'ID_deviation_cost', 'ID_sell_revenue'};
ccAll = [S.C.CostBuy; S.C.CostOM; S.C.CostStart; S.C.CostCurt; S.C.CostCCS; ...
         S.C.CostCarbon; S.C.CostDev; S.C.CostSell];

% 只画数据里确实存在的成本项（v23 为 8 项，S0~S3 最新结果为 4 项）
keep = cellfun(@(f) isfield(M(1), f), fields);
fields = fields(keep); cnames = cnames(keep); cc = ccAll(keep, :);
if numel(fields) == 4
    cnames = {'购能', '运维', '启停与调节', '碳成本'};
end

Y = zeros(numel(abl), numel(fields));
for i = 1:numel(abl)
    for j = 1:numel(fields)
        Y(i, j) = M(i).(fields{j});
    end
end
if isfield(M(1), 'ID_sell_revenue')     % 售电收益以负值入栈
    Y(:, end) = -Y(:, end);
end

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, x, Y, 0.68, 'stacked', 'EdgeColor', 'none');
for k = 1:numel(b), b(k).FaceColor = cc(k, :); end
set(ax, 'XTick', x);
K.ylabel(ax, sprintf('成本 (%s)', D.costUnit), S);
K.format(ax, S);
K.category_labels(ax, cn, S, '');
K.legend(ax, cnames, S);
if nargin >= 5 && ~isempty(ylimVals), set(ax, 'YLim', ylimVals); end
K.finalize(fig, S);
K.save(fig, S, outdir, fname);
end

function f15(D, S, outdir, fname)
% 图3-15：减排贡献分解
K = plotkit();
if nargin < 4, fname = 'CCS-P2G与奖惩碳交易机制的减排贡献分解'; end
if isfield(D, 'contrib')
    vals = D.contrib(:)';
    labs = D.contribLabs;
    fmt  = '%.2f';
else
    ct = D.abl(1).contribution;
    vals = [ct.Delta_CT_alone, ct.Delta_CCSP2G_alone, ct.Delta_CT_given_CCSP2G, ...
            ct.Delta_CCSP2G_given_CT, ct.Delta_total] / 1000;
    labs = {'仅碳交易', '仅CCS-P2G', 'CCS+碳交易', '碳交易+CCS', '总减排'};
    fmt  = '%.0f';
end
x = 1:numel(vals);

fig = K.newfig(S, S.h6, S.figW1);   % 10 cm
ax = axes('Parent', fig); hold(ax, 'on');
for k = 1:numel(vals)
    if vals(k) >= 0
        fc = S.C.DA;      % 正 = 减排
    else
        fc = S.C.Net;     % 负 = 增排
    end
    bar(ax, k, vals(k), 0.55, 'FaceColor', fc, 'EdgeColor', 'none');
end
set(ax, 'XTick', x);
K.ylabel(ax, '减排量 (吨)', S);
K.format(ax, S);
K.category_labels(ax, labs, S, '', 7 + (numel(labs) <= 4));
K.value_labels(ax, vals, S, fmt);
K.finalize(fig, S);
K.save(fig, S, outdir, fname);
end

function f16(D, S, outdir)
% 图3-16：日前—日内源侧修正
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
T = R.params.T; TID = R.params.ID15.T;
t = 1:T; tid = K.id_time(R, TID, T); mk = 1:4:T;
WTd = K.field(DA, 'P_WT', T, zeros(1, T)); WTi = K.field(ID, 'P_WT', TID, zeros(1, TID));
PVd = K.field(DA, 'P_PV', T, zeros(1, T)); PVi = K.field(ID, 'P_PV', TID, zeros(1, TID));

fig = K.newfig(S, S.h6);
ax1 = subplot(1, 2, 1, 'Parent', fig); hold(ax1, 'on');
plot(ax1, t, WTd, '-o', 'Color', S.C.WT, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax1, tid, WTi, '--', 'Color', S.C.WT, 'LineWidth', S.lw);
K.xlabel(ax1, '时间 (小时)', S);
K.ylabel(ax1, '风电功率 (千瓦)', S);
K.format(ax1, S);
K.time_ticks(ax1, 1, T, 4);
K.legend(ax1, {'WT-DA', 'WT-ID'}, S);

ax2 = subplot(1, 2, 2, 'Parent', fig); hold(ax2, 'on');
plot(ax2, t, PVd, '-s', 'Color', S.C.PV, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax2, tid, PVi, '--', 'Color', S.C.PV, 'LineWidth', S.lw);
K.xlabel(ax2, '时间 (小时)', S);
K.ylabel(ax2, '光伏功率 (千瓦)', S);
K.format(ax2, S);
K.time_ticks(ax2, 1, T, 4);
K.legend(ax2, {'PV-DA', 'PV-ID'}, S);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前—日内源侧偏差修正结果');
end

% =========================================================================
%  Fig 3-17  DA / ID purchased energy correction (2x2)
% =========================================================================

function f17(D, S, outdir)
% 图3-17：日前—日内购能修正
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
T = R.params.T; TID = R.params.ID15.T;
t = 1:T; tid = K.id_time(R, TID, T); mk = 1:4:T;

buyD  = K.field(DA, 'P_buy', T, zeros(1, T));
buyI  = K.field(ID, 'P_buy', TID, zeros(1, TID));
gasD  = K.field(DA, 'G_buy', T, zeros(1, T));
gasI  = K.field(ID, 'G_buy', TID, zeros(1, TID));
buyIh = K.hourly_avg(buyI, T, buyD);
gasIh = K.hourly_avg(gasI, T, gasD);

fig = K.newfig(S, S.h9);

ax1 = subplot(2, 2, 1, 'Parent', fig); hold(ax1, 'on');
plot(ax1, t, buyD, '-o', 'Color', S.C.DA, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax1, tid, buyI, '--', 'Color', S.C.ID, 'LineWidth', S.lw);
K.ylabel(ax1, '电网购电功率 (千瓦)', S);
K.format(ax1, S);
K.time_ticks(ax1, 1, T, 4);
K.legend(ax1, {'DA', 'ID'}, S);

ax2 = subplot(2, 2, 2, 'Parent', fig); hold(ax2, 'on');
plot(ax2, t, gasD, '-s', 'Color', S.C.DA, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax2, tid, gasI, '--', 'Color', S.C.ID, 'LineWidth', S.lw);
K.ylabel(ax2, '购气功率 (千瓦)', S);
K.format(ax2, S);
K.time_ticks(ax2, 1, T, 4);
K.legend(ax2, {'DA', 'ID'}, S);

ax3 = subplot(2, 2, 3, 'Parent', fig); hold(ax3, 'on');
bar(ax3, t, buyIh - buyD, 0.72, 'FaceColor', S.C.Net, 'EdgeColor', 'none');
plot(ax3, [1 T], [0 0], '-', 'Color', S.C.black, 'LineWidth', S.axlw);
K.xlabel(ax3, '时间 (小时)', S);
K.ylabel(ax3, '购电偏差 ID-DA (千瓦)', S);
K.format(ax3, S);
K.time_ticks(ax3, 1, T, 4);

ax4 = subplot(2, 2, 4, 'Parent', fig); hold(ax4, 'on');
bar(ax4, t, gasIh - gasD, 0.72, 'FaceColor', S.C.Net, 'EdgeColor', 'none');
plot(ax4, [1 T], [0 0], '-', 'Color', S.C.black, 'LineWidth', S.axlw);
K.xlabel(ax4, '时间 (小时)', S);
K.ylabel(ax4, '购气偏差 ID-DA (千瓦)', S);
K.format(ax4, S);
K.time_ticks(ax4, 1, T, 4);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前—日内购能修正结果');
end

% =========================================================================
%  Fig 3-18  DA / ID storage states (1x3)
% =========================================================================

function f18(D, S, outdir)
% 图3-18：日前—日内储能状态修正
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
T = R.params.T; TID = R.params.ID15.T;
tstate = 0:T; tidstate = linspace(0, T, TID + 1); mk = 1:8:(T + 1);

EBd = K.field(DA, 'E_BES', T + 1, zeros(1, T + 1));
EBi = K.field(ID, 'E_BES', TID + 1, zeros(1, TID + 1));
EHd = K.field(DA, 'E_HVAC', T + 1, zeros(1, T + 1));
EHi = K.field(ID, 'E_HVAC', TID + 1, zeros(1, TID + 1));
EEd = K.field(DA, 'E_EV', T + 1, zeros(1, T + 1));
EEi = K.field(ID, 'E_EV', TID + 1, zeros(1, TID + 1));

fig = K.newfig(S, S.h6);

ax1 = subplot(1, 3, 1, 'Parent', fig); hold(ax1, 'on');
plot(ax1, tstate, EBd, '-o', 'Color', S.C.BES, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax1, tidstate, EBi, '--', 'Color', S.C.BES, 'LineWidth', S.lw);
K.xlabel(ax1, '时间 (小时)', S);
K.ylabel(ax1, 'BES 储能状态 (千瓦时)', S);
K.format(ax1, S);
K.time_ticks(ax1, 0, T, 8);
K.legend(ax1, {'DA', 'ID'}, S);

ax2 = subplot(1, 3, 2, 'Parent', fig); hold(ax2, 'on');
plot(ax2, tstate, EHd, '-s', 'Color', S.C.HVAC, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax2, tidstate, EHi, '--', 'Color', S.C.HVAC, 'LineWidth', S.lw);
K.xlabel(ax2, '时间 (小时)', S);
K.ylabel(ax2, 'HVAC 储能状态 (千瓦时)', S);
K.format(ax2, S);
K.time_ticks(ax2, 0, T, 8);
K.legend(ax2, {'DA', 'ID'}, S);

ax3 = subplot(1, 3, 3, 'Parent', fig); hold(ax3, 'on');
plot(ax3, tstate, EEd, '-^', 'Color', S.C.EV, 'LineWidth', S.lw, ...
    'MarkerIndices', mk, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax3, tidstate, EEi, '--', 'Color', S.C.EV, 'LineWidth', S.lw);
K.xlabel(ax3, '时间 (小时)', S);
K.ylabel(ax3, 'EV 储能状态 (千瓦时)', S);
K.format(ax3, S);
K.time_ticks(ax3, 0, T, 8);
K.legend(ax3, {'DA', 'ID'}, S);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前—日内储能状态修正结果');
end

% =========================================================================
%  Fig 3-19  carbon quota bars + cumulative deviation line
% =========================================================================

function f19(D, S, outdir)
% 图3-19：碳配额与累计偏差
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
T = R.params.T; dt = R.params.dt; TID = R.params.ID15.T;
t = 1:T;
DAq = K.field(DA, 'E_tilde_t', T, zeros(1, T)) / 1000;
IDq96 = K.field(ID, 'E_q_t', TID, zeros(1, TID));
IDq = K.hourly_avg(IDq96, T, DAq) * (TID / T) / 1000;   % 15-min -> hourly sum，kg->t
Enet = K.field(DA, 'E_t', T, zeros(1, T)) / 1000;
cumdev = cumsum(Enet - DAq) * dt;

fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
b = bar(ax, t, [DAq(:), IDq(:)], 0.55, 'grouped', 'EdgeColor', 'none');
b(1).FaceColor = S.C.Quota; b(2).FaceColor = S.C.CCS;
K.ylabel(ax, '碳配额 (吨)', S);
yyaxis(ax, 'right');
plot(ax, t, cumdev, '-o', 'Color', S.C.Net, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w', 'MarkerIndices', 1:2:T);
K.ylabel(ax, '累计碳偏差 (吨)', S);
K.xlabel(ax, '时间 (小时)', S);
K.format(ax, S);
K.time_ticks(ax, 1, T, 2);
K.legend(ax, {'DA 配额', 'ID 配额', '累计碳偏差'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '碳配额更新与累计碳偏差结果');
end

% =========================================================================
%  Fig 3-20  DA / ID comprehensive indicators
% =========================================================================

function f20(D, S, outdir)
% 图3-20：日前—日内综合指标
K = plotkit();
R = D.DAID; DA = R.DA; ID = R.ID15;
T = R.params.T; dt = R.params.dt; TID = R.params.ID15.T; dtID = R.params.ID15.dt;

netD = sum(K.field(DA, 'E_t', T, zeros(1, T))) * dt / 1000;
netI = sum(K.field(ID, 'E_t', TID, zeros(1, TID))) * dtID / 1000;
qD   = K.scalar(DA, 'E_q', 0) / 1000;
qI   = K.scalar(ID, 'E_q', 0) / 1000;
ccsD = sum(K.field(DA, 'E_CCS', T, zeros(1, T))) * dt / 1000;
ccsI = sum(K.field(ID, 'E_CCS', TID, zeros(1, TID))) * dtID / 1000;
gridD = sum(K.field(DA, 'P_buy', T, zeros(1, T))) * dt;
gridI = sum(K.field(ID, 'P_buy', TID, zeros(1, TID))) * dtID;
gasD  = sum(K.field(DA, 'G_buy', T, zeros(1, T))) * dt;
gasI  = sum(K.field(ID, 'G_buy', TID, zeros(1, TID))) * dtID;
p2gD  = sum(K.field(DA, 'P_P2G_in', T, zeros(1, T))) * dt;
p2gI  = sum(K.field(ID, 'P_P2G_in', TID, zeros(1, TID))) * dtID;

fig = K.newfig(S, S.h6);

ax1 = subplot(1, 2, 1, 'Parent', fig); hold(ax1, 'on');
Y1 = [netD, qD, ccsD; netI, qI, ccsI];
b1 = bar(ax1, 1:2, Y1, 0.72, 'grouped', 'EdgeColor', 'none');
cc1 = [S.C.Net; S.C.Quota; S.C.CCS];
for k = 1:numel(b1), b1(k).FaceColor = cc1(k, :); end
set(ax1, 'XTick', 1:2, 'XTickLabel', {'DA', 'ID'});
title(ax1, '(a) 碳排放指标', 'FontName', S.font, 'FontSize', 8, 'Color', S.C.black, 'Interpreter', 'none');
K.ylabel(ax1, '碳排放 (吨)', S);
K.format(ax1, S);
K.legend(ax1, {'净排放', '配额', 'CCS 捕集'}, S);

ax2 = subplot(1, 2, 2, 'Parent', fig); hold(ax2, 'on');
Y2 = [gridD, gasD, p2gD; gridI, gasI, p2gI];
b2 = bar(ax2, 1:2, Y2, 0.72, 'grouped', 'EdgeColor', 'none');
cc2 = [S.C.GridBuy; S.C.GasBuy; S.C.P2G];
for k = 1:numel(b2), b2(k).FaceColor = cc2(k, :); end
set(ax2, 'XTick', 1:2, 'XTickLabel', {'DA', 'ID'});
title(ax2, '(b) 能量指标', 'FontName', S.font, 'FontSize', 8, 'Color', S.C.black, 'Interpreter', 'none');
K.ylabel(ax2, '电量/气量 (千瓦时)', S);
K.format(ax2, S);
K.legend(ax2, {'电网购电', '购气', 'P2G 耗电'}, S);

K.finalize(fig, S);
K.save(fig, S, outdir, '日前—日内综合指标对比结果');
end

% =========================================================================
%  Fig 3-21 ~ 3-24  parameter sensitivity (dual axis lines)
% =========================================================================

function f21(D, S, outdir)
% 图3-21：碳价对成本与排放
K = plotkit();
% 碳价系数 0.1~2.0（20 点）：系统总成本 + 净碳排放（新扫描：奖励不封顶、阶梯 2000t）
M = K.carbon_sens();
x = M.f(:);
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
yyaxis(ax, 'left');
plot(ax, x, M.cost / 1e4, '-o', 'Color', S.C.DA, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(1), 'Color', 'k');
K.ylabel(ax, '系统总成本 (万元)', S);
yyaxis(ax, 'right');
plot(ax, x, M.co2, '-s', 'Color', S.C.Net, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(2), 'Color', 'k');
K.ylabel(ax, '净碳排放 (吨)', S);
yyaxis(ax, 'left');
K.xlabel(ax, '碳价系数', S);
K.format(ax, S);
set(ax, 'XLim', [min(x) - 0.04, max(x) + 0.04]);
K.legend(ax, {'系统总成本', '净碳排放'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '碳价系数对系统总成本和净碳排放的影响');
end

function f22(D, S, outdir)
% 图3-22：碳价对捕集与碳成本
K = plotkit();
% 碳价系数 0.1~2.0（20 点）：CCS 捕集量 + 碳交易成本（新扫描）
M = K.carbon_sens();
x = M.f(:);
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
yyaxis(ax, 'left');
plot(ax, x, M.ccs, '-o', 'Color', S.C.CCS, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(1), 'Color', 'k');
K.ylabel(ax, 'CCS 捕集量 (吨)', S);
yyaxis(ax, 'right');
plot(ax, x, M.cct / 1e4, '-s', 'Color', S.C.CostCarbon, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(2), 'Color', 'k');
K.ylabel(ax, '碳交易成本 (万元)', S);
yyaxis(ax, 'left');
K.xlabel(ax, '碳价系数', S);
K.format(ax, S);
set(ax, 'XLim', [min(x) - 0.04, max(x) + 0.04]);
K.legend(ax, {'CCS 捕集量', '碳交易成本'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '碳价系数对CCS捕集量和碳交易成本的影响');
end

% -------------------------------------------------------------------------
%  载入最新的 20 点碳价灵敏度结果
% -------------------------------------------------------------------------

function f23(D, S, outdir)
% 图3-23：奖励折减对成本与排放
K = plotkit();
% 奖励折减系数 0.15~0.85（8 点）：系统总成本 + 净碳排放
% （新扫描：奖励不封顶、阶梯 2000t，折减系数在运行点真正起作用）
M = K.reward_discount_sens();
x = M.d(:);
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
yyaxis(ax, 'left');
plot(ax, x, M.cost / 1e4, '-o', 'Color', S.C.DA, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(1), 'Color', 'k');
K.ylabel(ax, '系统总成本 (万元)', S);
yyaxis(ax, 'right');
plot(ax, x, M.co2, '-s', 'Color', S.C.Net, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(2), 'Color', 'k');
K.ylabel(ax, '净碳排放 (吨)', S);
yyaxis(ax, 'left');
K.xlabel(ax, '奖励折减系数', S);
K.format(ax, S);
set(ax, 'XLim', [min(x) - 0.04, max(x) + 0.04]);
K.legend(ax, {'系统总成本', '净碳排放'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '奖励折减系数对系统总成本和净碳排放的影响');
end

function f24(D, S, outdir)
% 图3-24：奖励折减对捕集与碳成本
K = plotkit();
% 奖励折减系数 0.15~0.85（8 点）：CCS 捕集量 + 碳交易成本
M = K.reward_discount_sens();
x = M.d(:);
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
yyaxis(ax, 'left');
plot(ax, x, M.ccs, '-o', 'Color', S.C.CCS, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(1), 'Color', 'k');
K.ylabel(ax, 'CCS 捕集量 (吨)', S);
yyaxis(ax, 'right');
plot(ax, x, M.cct / 1e4, '-s', 'Color', S.C.CostCarbon, 'LineWidth', S.lw, ...
    'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(2), 'Color', 'k');
K.ylabel(ax, '碳交易成本 (万元)', S);
yyaxis(ax, 'left');
K.xlabel(ax, '奖励折减系数', S);
K.format(ax, S);
set(ax, 'XLim', [min(x) - 0.04, max(x) + 0.04]);
K.legend(ax, {'CCS 捕集量', '碳交易成本'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '奖励折减系数对 CCS 捕集量和碳交易成本的影响');
end

function f25(S, root, outdir)
% 图3-25：碳价阈值与推荐区间
K = plotkit();
M = K.load_carbon_sens(root);
f = M.f(:); co2 = M.co2(:); ccs = M.ccs(:);

% 两段线性拟合，寻找断点（最小残差平方和）
bp1 = K.breakpoint(f, co2);
bp2 = K.breakpoint(f, ccs);

fig = K.newfig(S, S.h9);
ax1 = subplot(2, 1, 1, 'Parent', fig); hold(ax1, 'on');
plot(ax1, f, co2, 'o', 'Color', S.C.Net, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax1, f, K.pwfit(f, co2, bp1), '-', 'Color', S.C.Net, 'LineWidth', S.lw);
xline(ax1, bp1, '--', 'Color', S.C.Net, 'LineWidth', 0.8);
K.band(ax1, 0.8, 1.4, [0.88 0.92 0.97]);
K.ylabel(ax1, '净碳排放 (吨)', S); K.format(ax1, S);
set(ax1, 'XLim', [0.05 2.05]);
text(ax1, 0.02, 0.94, sprintf('切换阈值 f^* = %.2f', bp1), 'Units', 'normalized', ...
    'FontSize', 8, 'FontName', S.font, 'Color', S.C.Net, ...
    'VerticalAlignment', 'top', 'BackgroundColor', 'w');

ax2 = subplot(2, 1, 2, 'Parent', fig); hold(ax2, 'on');
plot(ax2, f, ccs, 'o', 'Color', S.C.CCS, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
plot(ax2, f, K.pwfit(f, ccs, bp2), '-', 'Color', S.C.CCS, 'LineWidth', S.lw);
xline(ax2, bp2, '--', 'Color', S.C.CCS, 'LineWidth', 0.8);
K.band(ax2, 0.8, 1.4, [0.88 0.92 0.97]);
K.ylabel(ax2, 'CCS 捕集量 (吨)', S); K.xlabel(ax2, '碳价系数', S); K.format(ax2, S);
set(ax2, 'XLim', [0.05 2.05]);
text(ax2, 0.02, 0.94, sprintf('切换阈值 f^* = %.2f', bp2), 'Units', 'normalized', ...
    'FontSize', 8, 'FontName', S.font, 'Color', S.C.CCS, ...
    'VerticalAlignment', 'top', 'BackgroundColor', 'w');
K.finalize(fig, S);
K.save(fig, S, outdir, '碳价系数响应的切换阈值与推荐运行区间');
end

% =========================================================================
%  Fig 3-26  碳价 x 配额 运行模式分区
% =========================================================================

function f26(S, root, outdir)
% 图3-26：碳价×配额捕集
K = plotkit();
% 碳价 x 配额：CCS 捕集量热力图（颜色越深捕集越多），格内标注总成本
[G, fs, qs] = K.load_grid(root);
nf = numel(fs); nq = numel(qs);
CCS = nan(nf, nq); COST = nan(nf, nq);
for k = 1:numel(G)
    if ~G(k).ok, continue; end
    i = find(abs(fs - G(k).f) < 1e-9); j = find(abs(qs - G(k).q) < 1e-9);
    CCS(i, j) = G(k).ccs; COST(i, j) = G(k).cost;
end

fig = K.newfig(S, S.h6);
ax = axes('Parent', fig); hold(ax, 'on');
n = 64;
cm = [linspace(0.94, 0.09, n)', linspace(0.96, 0.28, n)', linspace(0.98, 0.52, n)'];
imagesc(ax, 1:nq, 1:nf, CCS);
colormap(ax, cm);
caxis(ax, [0 max(CCS(:))]);
set(ax, 'YDir', 'normal', 'XLim', [0.5 nq + 0.5], 'YLim', [0.5 nf + 0.5], ...
    'XTick', 1:nq, 'YTick', 1:nf, ...
    'XTickLabel', arrayfun(@(v) sprintf('%.2f', v), qs, 'UniformOutput', false), ...
    'YTickLabel', arrayfun(@(v) sprintf('%.1f', v), fs, 'UniformOutput', false));
K.xlabel(ax, '碳配额系数', S); K.ylabel(ax, '碳价系数', S); K.format(ax, S);

% 单元格边框
for k = 0.5:(nq + 0.5)
    plot(ax, [k k], [0.5 nf + 0.5], '-', 'Color', [1 1 1], 'LineWidth', 1.2, 'HandleVisibility', 'off');
end
for k = 0.5:(nf + 0.5)
    plot(ax, [0.5 nq + 0.5], [k k], '-', 'Color', [1 1 1], 'LineWidth', 1.2, 'HandleVisibility', 'off');
end

% 格内总成本（万元）
for i = 1:nf
    for j = 1:nq
        if isnan(COST(i, j)), continue; end
        text(ax, j, i, sprintf('%.2f', COST(i, j) / 1e4), ...
            'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', ...
            'FontSize', 7.5, 'FontName', S.fontEN, 'Color', [0.05 0.05 0.05]);
    end
end

% 右侧竖直色条：深 -> 浅，标注 CCS 区间
cb = colorbar(ax);
cb.Label.String = sprintf('CCS 捕集量 (吨)');
cb.Label.FontSize = S.fs;
set(cb, 'FontSize', 7.5);
hold(ax, 'off');
K.finalize(fig, S);
ap = ax.Position;
set(ax, 'Position', [ap(1), ap(2), ap(3) * 0.90, ap(4)]);
cb.Position = [ap(1) + ap(3) * 0.90 + 0.025, ap(2), 0.018, ap(4)];
K.save(fig, S, outdir, '碳价系数与碳配额系数对 CCS 捕集量的协同影响');
end

function f27(S, root, outdir)
% 图3-27：配额收紧响应
K = plotkit();
[G, fs, qs] = K.load_grid(root);
i0 = find(abs(fs - 1.0) < 1e-9);
cst = nan(1, numel(qs)); co2 = cst; ccs = cst;
for k = 1:numel(G)
    if ~G(k).ok || abs(G(k).f - fs(i0)) > 1e-9, continue; end
    j = find(abs(qs - G(k).q) < 1e-9);
    cst(j) = G(k).cost; co2(j) = G(k).co2; ccs(j) = G(k).ccs;
end
fig = K.newfig(S, S.h6, S.figW1); ax = axes('Parent', fig); hold(ax, 'on');
yyaxis(ax, 'left');
plot(ax, qs, cst / 1e4, '-o', 'Color', S.C.DA, 'LineWidth', S.lw, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(1), 'Color', 'k'); K.ylabel(ax, '系统总成本 (万元)', S);
yyaxis(ax, 'right');
plot(ax, qs, co2, '-s', 'Color', S.C.Net, 'LineWidth', S.lw, 'MarkerSize', S.ms, 'MarkerFaceColor', 'w');
set(ax.YAxis(2), 'Color', 'k'); K.ylabel(ax, '净碳排放 (吨)', S);
yyaxis(ax, 'left');
K.xlabel(ax, '碳配额系数', S); K.format(ax, S);
set(ax, 'XLim', [min(qs) - 0.03, max(qs) + 0.03]);
K.legend(ax, {'系统总成本', '净碳排放'}, S);
K.finalize(fig, S);
K.save(fig, S, outdir, '碳配额收紧对系统运行成本与净碳排放的影响');
end

% =========================================================================
%  Fig 3-28  碳价波动区间行为（配额系数 = 1.0 断面）
% =========================================================================

