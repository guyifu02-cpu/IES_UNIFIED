function K = plotkit()
%PLOTKIT  第三章绘图工具集：样式、画布、坐标轴、图例、导出、数据加载。
%
%   用法：K = plotkit(); 然后 K.style()、K.newfig(...)、K.save(...) 等。

K = struct();
K.last_task_figures = @local_last_task_figures;
K.style = @local_style;
K.load_data = @local_load_data;
K.load_344 = @local_load_344;
K.newfig = @local_newfig;
K.xlabel = @local_xlabel;
K.ylabel = @local_ylabel;
K.format = @local_format;
K.fontmix = @local_fontmix;
K.time_ticks = @local_time_ticks;
K.legend = @local_legend;
K.ruler_limits = @local_ruler_limits;
K.set_ruler_limits = @local_set_ruler_limits;
K.category_labels = @local_category_labels;
K.shrink_cats = @local_shrink_cats;
K.cat_text = @local_cat_text;
K.finalize = @local_finalize;
K.text_overflow = @local_text_overflow;
K.save = @local_save;
K.field = @local_vec;
K.vec = @local_vec;   % 兼容旧写法
K.scalar = @local_scalar;
K.cost = @local_cost;
K.hourly_avg = @local_hourly_avg;
K.id_time = @local_id_time;
K.carbon_sens = @local_carbon_sens;
K.reward_discount_sens = @local_reward_discount_sens;
K.value_labels = @local_value_labels;
K.load_carbon_sens = @local_load_carbon_sens;
K.load_grid = @local_load_grid;
K.breakpoint = @local_breakpoint;
K.seg_sse = @local_seg_sse;
K.pwfit = @local_pwfit;
K.band = @local_band;
end

function ids = local_last_task_figures(proj)
% 按最近一次完成的算例只画对应图；没有记录时画全部
ids = 4:27;
f = fullfile(proj, '04_结果', 'last_task.txt');
if ~exist(f, 'file'), return; end
task = strtrim(fileread(f));
switch task
    case 'day_ahead',   ids = 4:9;
    case 'ges',         ids = 11:12;
    case 'lowcarbon',   ids = 13:15;
    case 'rolling',     ids = [10, 16:20];
    case 'sensitivity', ids = 21:27;
    case 'all',         ids = 4:27;
end
end

function S = local_style()
S.figW  = 14.0;      % cm, multi-panel canvas
S.figW1 = 10.0;      % cm, single-panel canvas (format: 10 cm)
S.h6    = 6.0;       % cm, single / 1x2 / 1x3
S.h9    = 9.0;       % cm, 2x2 / 3-row
S.font  = 'SimSun';
S.fontEN = 'Times New Roman';   % 数字/单位用 Times
S.fs    = 9.0;       % axis labels, tick labels, numbers
S.fsLeg = 8.0;       % legend
S.lw    = 1.0;       % data lines / bar edges
S.ms    = 3.5;       % markers
S.axlw  = 0.7;       % axes frame
S.mlx   = 0.03;      % outer left/right white margin
S.mly   = 0.005;   % top margin: same as bottom (tight, symmetric)
S.mly_bottom = 0.005;   % almost no blank under the figure      % outer top/bottom white margin
S.gap   = 0.02;      % grid gap between panels
S.dpi   = 600;

C = struct();
C.WT       = [0.000 0.447 0.741];
C.PV       = [0.850 0.325 0.098];
C.CHP      = [0.466 0.674 0.188];
C.GB       = [0.635 0.078 0.184];
C.GridBuy  = [0.580 0.250 0.830];
C.GridSell = [0.950 0.550 0.150];
C.GasBuy   = [0.100 0.700 0.700];
C.P2G      = [0.870 0.360 0.660];   % 洋红（电转气，与购电紫区分）
C.BES      = [0.750 0.450 0.100];
C.HVAC     = [0.200 0.600 0.500];
C.EV       = [0.929 0.694 0.125];
C.CCS      = [0.301 0.745 0.933];
C.Raw      = [0.550 0.350 0.250];
C.Net      = [0.840 0.150 0.160];
C.Quota    = [0.120 0.470 0.710];
C.DA       = [0.200 0.450 0.700];
C.ID       = [0.850 0.450 0.100];
C.CostBuy    = [0.270 0.510 0.710];
C.CostOM     = [0.470 0.670 0.190];
C.CostStart  = [0.930 0.690 0.130];
C.CostCurt   = [0.840 0.150 0.160];
C.CostCCS    = [0.300 0.750 0.930];
C.CostCarbon = [0.600 0.310 0.640];
C.CostDev    = [0.550 0.350 0.250];
C.CostSell   = [0.550 0.550 0.550];
C.LoadE      = [0.200 0.500 0.900];
C.LoadH      = [0.900 0.300 0.300];
C.LoadG      = [0.200 0.700 0.500];
C.black      = [0.000 0.000 0.000];
% categorical sequence (scenario has no intrinsic hue: neutral qualitative order)
C.scene = [0.20 0.45 0.70; 0.85 0.45 0.10; 0.47 0.67 0.19; 0.49 0.18 0.56];
S.C = C;
end

% =========================================================================
%  Data loading (all sources, no external functions)
% =========================================================================

function D = local_load_data(dataDir)
% 统一从 results_store 读取；找不到时回退到旧的结果文件
D = struct('emScale', 1000, 'costUnit', '元');
try
    D.E2 = results_store.load('day_ahead');
catch
    S = local_load_latest(fullfile(dataDir, '主算例'), 'E2_full_model*.mat');
    D.E2 = S.results;
end
try
    D.DAID = results_store.load('rolling');
catch
    try
        S = local_load_latest(fullfile(dataDir, '主算例'), 'DA_ID_rolling_revision*.mat');
        D.DAID = S.results;
    catch
        D.DAID = [];
    end
end
try
    D.E4 = struct('summary_table', results_store.load_table('ges_ablation'));
catch
    try
        D.E4 = load(fullfile(dataDir, '主算例', 'E4_GES_ablation_all_results.mat'));
    catch
        D.E4 = [];
    end
end
end

function out = local_load_latest(folder, pattern)
d = dir(fullfile(folder, pattern));
if isempty(d), error('No file %s in %s', pattern, folder); end
[~, i] = max([d.datenum]);
out = load(fullfile(d(i).folder, d(i).name));
end

% -------------------------------------------------------------------------
%  S0~S3 最新消融结果（S3 锚定主算例）。三个绘图函数与 3.4.4 共用，
%  这里只把 CSV 翻译成与 v23 相同形状的 D.abl，供其复用。
% -------------------------------------------------------------------------

function D = local_load_344(csvf)
if ~exist(csvf, 'file')
    error('3.4.4 数据文件不存在：%s', csvf);
end
T = readtable(csvf, 'Delimiter', ',', 'Encoding', 'UTF-8', ...
    'VariableNamingRule', 'preserve');

n = height(T);
abl = repmat(struct('metrics', struct()), 1, n);
for i = 1:n
    m = struct();
    m.ID_raw_emission = double(T.raw_emission_t(i));
    m.ID_CCS_capture  = double(T.ccs_capture_t(i));
    m.ID_net_emission = double(T.net_emission_t(i));
    m.ID_P2G_CO2_use  = double(T.p2g_use_t(i));
    m.ID_buy_cost     = double(T.cost_buy_k(i));
    m.ID_om_cost      = double(T.cost_om_k(i));
    m.ID_start_cost   = double(T.cost_start_k(i));
    m.ID_curtail_cost = double(T.cost_curt_k(i));
    m.ID_CCS_cost     = double(T.cost_ccs_k(i));
    m.ID_carbon_cost  = double(T.cost_carbon_k(i));
    m.ID_deviation_cost = double(T.cost_dev_k(i));
    m.ID_sell_revenue = double(T.cost_sell_k(i));
    abl(i).metrics = m;
end
D.abl      = abl;
D.emScale  = 1;         % 已经是吨
D.costUnit = '千元';

% 自检：8 项成本之和 = 总成本（售电收益按负值入账）；原始排放 - 捕集 = 净排放
tot = double(T.total_cost_yuan) / 1000;
s   = [abl.metrics];
dCost = [s.ID_buy_cost] + [s.ID_om_cost] + [s.ID_start_cost] + [s.ID_curtail_cost] + ...
        [s.ID_CCS_cost] + [s.ID_carbon_cost] + [s.ID_deviation_cost] - [s.ID_sell_revenue] - tot';
if any(abs(dCost) > 0.02)
    error('成本分项与总成本不一致（千元）：%s', mat2str(dCost, 4));
end
dEm = [s.ID_raw_emission] - [s.ID_CCS_capture] - [s.ID_net_emission];
if any(abs(dEm) > 1e-3)
    error('排放口径不一致（吨）：%s', mat2str(dEm, 4));
end

% 减排贡献（正 = 减排，与正文“减排贡献为负表示增排”的口径一致）
net = [s.ID_net_emission];
base = net(strcmp(string(T.case_id), 'S0'));
net1 = net(strcmp(string(T.case_id), 'S1'));
net2 = net(strcmp(string(T.case_id), 'S2'));
net3 = net(strcmp(string(T.case_id), 'S3'));
d1  = base - net1;                       % 仅碳交易
d2  = base - net2;                       % 仅 CCS-P2G
tot3 = base - net3;                      % 总减排
D.contrib     = [d1, d2, tot3 - d1 - d2, tot3];   % 第三项 = 协同作用
D.contribLabs = {'仅碳交易', '仅CCS-P2G', '协同作用', '总减排'};
end

% =========================================================================
%  Figure + axes + formatting primitives (single style for all figures)
% =========================================================================

function fig = local_newfig(S, h, w)
if nargin < 3 || isempty(w), w = S.figW; end
fig = figure('Color', 'w', 'Units', 'centimeters', 'Position', [2 2 w h]);
set(fig, 'PaperUnits', 'centimeters', 'PaperPosition', [0 0 w h], ...
    'PaperSize', [w h]);
end

function local_xlabel(ax, txt, S)
h = xlabel(ax, local_fontmix(txt, S));
set(h, 'FontSize', S.fs, 'Color', S.C.black, 'Interpreter', 'tex');
end

function local_ylabel(ax, txt, S)
h = ylabel(ax, local_fontmix(txt, S));
set(h, 'FontSize', S.fs, 'Color', S.C.black, 'Interpreter', 'tex');
end

function local_format(ax, S)
fig = ancestor(ax, 'figure');
set(ax, 'FontName', S.font, 'FontSize', S.fs, 'LineWidth', S.axlw, ...
    'Box', 'on', 'TickDir', 'in', 'TickLength', [0.012 0.012], ...
    'XGrid', 'off', 'YGrid', 'off', 'GridLineStyle', 'none', ...
    'XTickLabelRotation', 0);
grid(ax, 'off');
try
    set(ax.XAxis, 'FontName', S.font, 'FontSize', S.fs, 'Color', S.C.black, ...
        'TickLabelInterpreter', 'none', 'TickLabelRotation', 0);
    set(ax.YAxis, 'FontName', S.font, 'FontSize', S.fs, 'Color', S.C.black, ...
        'TickLabelInterpreter', 'none');
    try
        yt = cellstr(get(ax, 'YTickLabel'));
        if isempty(yt) || all(cellfun(@(s) ~isnan(str2double(s)), yt))
            set(ax.YAxis, 'FontName', S.fontEN);
        end
        xt = cellstr(get(ax, 'XTickLabel'));
        if ~isempty(xt) && all(cellfun(@(s) ~isnan(str2double(s)), xt))
            set(ax.XAxis, 'FontName', S.fontEN);
        end
    catch
    end
catch
end
set(findall(fig, '-property', 'FontName'), 'FontName', S.font);
end

function str = local_fontmix(txt, S)
% 逐字符分类：中文/中文标点 -> 宋体；英文/数字/单位 -> Times New Roman
str = ''; cur = 0;
for i = 1:numel(txt)
    c = double(txt(i));
    cjk = (c >= 0x4e00 && c <= 0x9fff) || (c >= 0x3000 && c <= 0x303f) || (c >= 0xff00 && c <= 0xffef);
    nt = 2; if cjk, nt = 1; end
    if nt ~= cur
        if nt == 1, str = [str '\fontname{' S.font '}']; else, str = [str '\fontname{' S.fontEN '}']; end
        cur = nt;
    end
    str = [str txt(i)];
end
end

function local_time_ticks(ax, x0, x1, step)
set(ax, 'XLim', [x0 x1], 'XTick', x0:step:x1, 'XTickLabelRotation', 0);
end

% -------------------------------------------------------------------------
%  Legend: inside top, horizontal, auto columns, 8 pt, then raise y top
% -------------------------------------------------------------------------

function lgd = local_legend(ax, labels, S)
fig = ancestor(ax, 'figure');
ruler_lims = local_ruler_limits(ax);
n = numel(labels);

labelsT = cellfun(@(x) local_fontmix(x, S), labels, 'UniformOutput', false);
lgd = legend(ax, labelsT, 'Location', 'north', 'Orientation', 'horizontal', ...
    'Box', 'off', 'FontName', S.font, 'FontSize', S.fsLeg, ...
    'TextColor', S.C.black, 'Interpreter', 'tex');
try, set(lgd, 'ItemTokenSize', [12 7]); catch, end
drawnow;

% auto columns: try one row first, then two balanced rows, ... until the
% legend fits inside the axes; this keeps the columns balanced (e.g. 4+4)
% instead of ending with a lonely last entry
ap0 = get(ax, 'Position');
ncol = 1;
for nrow = 1:n
    c = ceil(n / nrow);
    set(lgd, 'NumColumns', c);
    drawnow;
    lp = get(lgd, 'Position');
    fitsX = lp(1) >= ap0(1) + 0.01 * ap0(3) && lp(1) + lp(3) <= ap0(1) + 0.99 * ap0(3);
    fitsY = lp(4) <= 0.55 * ap0(4);
    if fitsX && fitsY
        ncol = c;
        break;
    end
end
set(lgd, 'NumColumns', ncol);
drawnow;

% reserve headroom: at least 8% of the y span, and always enough to keep the
% plotted data below the legend box (1.06 safety factor for text padding)
ap = get(ax, 'Position');
lp = get(lgd, 'Position');
fb = (lp(2) - ap(2)) / ap(4);
fb = min(max(fb, 0.55), 0.98);
need = max(1.30, (1/fb) * 1.30);
try, isrev = strcmp(get(ax, 'YDir'), 'reverse'); catch, isrev = false; end
if ~isrev
    for k = 1:numel(ruler_lims)
        lo = ruler_lims{k}(1); hi = ruler_lims{k}(2);
        if ~isfinite(lo), lo = 0; end
        if ~isfinite(hi)
            yl = get(ax, 'YLim');
            hi = yl(2);
            if ~isfinite(hi), hi = 1; end
        end
        local_set_ruler_limits(ax, k, [lo, lo + (hi - lo) * need]);
    end
end
drawnow;
end

function lims = local_ruler_limits(ax)
lims = {};
try
    rulers = ax.YAxis;
    for k = 1:numel(rulers)
        lims{end+1} = rulers(k).Limits; %#ok<AGROW>
    end
catch
    lims = {get(ax, 'YLim')};
end
if isempty(lims), lims = {get(ax, 'YLim')}; end
end

function local_set_ruler_limits(ax, k, lim)
try
    rulers = ax.YAxis;
    if k <= numel(rulers)
        rulers(k).Limits = lim;
    else
        set(ax, 'YLim', lim);
    end
catch
    try, set(ax, 'YLim', lim); catch, end
end
end

% -------------------------------------------------------------------------
%  Category labels: horizontal single row when they fit, otherwise two
%  staggered horizontal rows (never rotated).
% -------------------------------------------------------------------------

function local_category_labels(ax, labels, S, xlab, fs)
if nargin < 4, xlab = ''; end
if nargin < 5, fs = S.fs; end
n = numel(labels);
fig = ancestor(ax, 'figure');
set(ax, 'XTick', 1:n);

figW = fig.Position(3);
ap = get(ax, 'Position');
axW_cm = ap(3) * figW;
spacing_cm = axW_cm / max(n, 1);

widths = zeros(1, n);
thnorm = 0;
for i = 1:n
    th = text(ax, 0.5, 0.5, labels{i}, 'Units', 'normalized', ...
        'FontName', S.font, 'FontSize', fs, 'Visible', 'off');
    e = get(th, 'Extent');
    widths(i) = e(3) * axW_cm;
    thnorm = max(thnorm, e(4));
    delete(th);
end

if max(widths) * 1.08 <= spacing_cm
    set(ax, 'XTick', 1:n, 'XTickLabel', labels, 'XTickLabelRotation', 0);
    try, set(ax.XAxis, 'FontSize', fs); catch, end
    if ~isempty(xlab), local_xlabel(ax, xlab, S); end
    return;
end

set(ax, 'XTick', 1:n, 'XTickLabel', []);
sep = max(0.145, 1.40 * thnorm);      % vertical row pitch (axes-normalized)

% two staggered rows: prefer splitting the list in two consecutive halves
% (reads naturally); if neighbouring labels in a half would still collide,
% fall back to odd/even rows.
half = ceil(n / 2);
tol = 0.98 * spacing_cm;
okHalf = true;
for i = 1:half - 1
    if (widths(i) + widths(i + 1)) / 2 > tol, okHalf = false; break; end
end
if okHalf
    for i = half + 1:n - 1
        if (widths(i) + widths(i + 1)) / 2 > tol, okHalf = false; break; end
    end
end
for i = 1:n
    xf = (i - 0.5) / n;
    if okHalf
        if i <= half, yf = -0.060; else, yf = -0.060 - sep; end
    else
        if mod(i, 2) == 1, yf = -0.060; else, yf = -0.060 - sep; end
    end
    local_cat_text(ax, xf, yf, labels{i}, S, fs);
end

if ~isempty(xlab)
    local_cat_text(ax, 0.5, -0.060 - 2 * sep, xlab, S, fs);
end
end

function local_shrink_cats(ax, fs)
try, set(ax.XAxis, 'FontSize', fs); catch, end
h = findall(ax, 'Tag', 'xcatlabel');
for k = 1:numel(h), set(h(k), 'FontSize', fs); end
end

function local_cat_text(ax, xf, yf, txt, S, fs)
if nargin < 6, fs = S.fs; end
text(ax, xf, yf, txt, 'Units', 'normalized', ...
    'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', ...
    'FontName', S.font, 'FontSize', fs, 'Color', S.C.black, ...
    'Clipping', 'off', 'Tag', 'xcatlabel', 'Interpreter', 'none');
end

% =========================================================================
%  The one and only finalizer: outer margins 4% left/right, 5% top/bottom,
%  uniform grid cells with 2% gaps.  The same code runs for all figures.
% =========================================================================

function local_finalize(fig, S)
drawnow;
axs = findall(fig, 'Type', 'axes');
keep = true(numel(axs), 1);
for i = 1:numel(axs)
    tag = '';
    try, tag = axs(i).Tag; catch, end
    if ischar(tag) && any(strcmpi(tag, {'legend', 'colorbar'})), keep(i) = false; end
    try
        p = axs(i).Position;
        if numel(p) ~= 4 || any(~isfinite(p)) || p(3) <= 0 || p(4) <= 0, keep(i) = false; end
    catch
        keep(i) = false;
    end
end
axs = axs(keep);
if isempty(axs), return; end

P = reshape([axs.Position], 4, [])';
key = round(P * 1000) / 1000;
[~, ~, cellIdx] = unique(key, 'rows', 'first');
nCell = max(cellIdx);
cellAxes = cell(nCell, 1);
for i = 1:numel(axs)
    cellAxes{cellIdx(i)}(end+1) = axs(i); %#ok<AGROW>
end
cellPos = zeros(nCell, 4);
for c = 1:nCell
    p = axs(find(cellIdx == c, 1)).Position;
    cellPos(c, :) = p;
end

% row / column indices of the logical grid
[~, ~, rowRaw] = unique(round(cellPos(:, 2) * 1000) / 1000, 'stable');
nR = max(rowRaw);
rowY = zeros(nR, 1);
for r = 1:nR, rowY(r) = max(cellPos(rowRaw == r, 2)); end
[~, ord] = sort(rowY, 'descend');
rankMap = zeros(nR, 1); rankMap(ord) = 1:nR; rowIdx = rankMap(rowRaw);

[~, ~, colRaw] = unique(round(cellPos(:, 1) * 1000) / 1000, 'stable');
nCol = max(colRaw);
colX = zeros(nCol, 1);
for c = 1:nCol, colX(c) = min(cellPos(colRaw == c, 1)); end
[~, ord] = sort(colX, 'ascend');
rankMap = zeros(nCol, 1); rankMap(ord) = 1:nCol; colIdx = rankMap(colRaw);

% --- iterate: TightInset depends on the current axes size.  Measuring it
%     once (on the default-size axes) over-reserves the label space and pushes
%     the plot box to the right.  Re-measure at the new size until stable. ---
for iter = 1:3
    for c = 1:nCell
        cellPos(c, :) = get(cellAxes{c}(1), 'Position');
    end
    dec = zeros(nCell, 4);
    for c = 1:nCell
        tl = 0; tr = 0; tb = 0; tt = 0;
        for a = cellAxes{c}
            try
                ti = a.TightInset;
                tl = max(tl, ti(1)); tr = max(tr, ti(3));
                tb = max(tb, ti(2)); tt = max(tt, ti(4));
            catch
            end
        end
        [ol, orr, ob, ot] = local_text_overflow(cellAxes{c}, cellPos(c, :));
        dec(c, :) = [max(tl, ol), max(tr, orr), max(tb, ob), max(tt, ot)];
    end

    colL = zeros(1, nCol); colR = zeros(1, nCol);
    for c = 1:nCol
        ids = find(colIdx == c);
        colL(c) = max(dec(ids, 1)); colR(c) = max(dec(ids, 2));
    end
    rowB = zeros(1, nR); rowT = zeros(1, nR);
    for r = 1:nR
        ids = find(rowIdx == r);
        rowB(r) = max(dec(ids, 3)); rowT(r) = max(dec(ids, 4));
    end

    % --- horizontal centring -------------------------------------------------
    % A left y-label eats ~1.3 cm on the left but nothing on the right, so a
    % symmetric outer margin leaves the black plot box ~7% right of the image
    % centre.  Compensate on the right so the box sits at ~52% (like the
    % reference theses), which makes the figure line up with its caption.
    mlxL = 0.010;
    mlxR = max(0.015, (mlxL + colL(1)) - 0.040 - colR(nCol));
    cw = 1 - mlxL - mlxR;
    ch = 1 - S.mly - S.mly_bottom;
    W = (cw - sum(colL + colR) - S.gap * (nCol - 1)) / nCol;
    H = (ch - sum(rowB + rowT) - S.gap * (nR - 1)) / nR;
    if ~isfinite(W) || ~isfinite(H) || W <= 0.02 || H <= 0.02, return; end

    yTop = 1 - S.mly;
    for r = 1:nR
        cs = find(rowIdx == r);
        [~, o] = sort(colIdx(cs));
        cs = cs(o);
        yAxTop = yTop - rowT(r);
        x = mlxL;
        for c = cs(:)'
            cc = colIdx(c);
            left = x + colL(cc);
            pos = [left, yAxTop - H, W, H];
            for a = cellAxes{c}
                set(a, 'Position', pos);
            end
            x = left + W + colR(cc) + S.gap;
        end
        yTop = yAxTop - H - rowB(r) - S.gap;
    end
    drawnow;
end
end

function [ol, orr, ob, ot] = local_text_overflow(axs, ap)
ol = 0; orr = 0; ob = 0; ot = 0;
for a = axs(:)'
    tx = findall(a, 'Type', 'text');
    for t = tx(:)'
        tag = '';
        try, tag = t.Tag; catch, end
        if ~strcmp(tag, 'xcatlabel'), continue; end
        try, e = get(t, 'Extent'); catch, continue; end
        x1 = ap(1) + e(1) * ap(3);
        y1 = ap(2) + e(2) * ap(4);
        x2 = x1 + e(3) * ap(3);
        y2 = y1 + e(4) * ap(4);
        ol  = max(ol,  ap(1) - x1);
        orr = max(orr, x2 - (ap(1) + ap(3)));
        ob  = max(ob,  ap(2) - y1);
        ot  = max(ot,  y2 - (ap(2) + ap(4)));
    end
end
end

% =========================================================================
%  Saving
% =========================================================================

function local_save(fig, S, outdir, name) %#ok<INUSD>
if ~exist(outdir, 'dir'), mkdir(outdir); end
set(fig, 'PaperPositionMode', 'auto');
try, savefig(fig, fullfile(outdir, [name, '.fig'])); catch, end
try, print(fig, fullfile(outdir, [name, '.emf']), '-dmeta'); catch, end
close(fig);
end

% =========================================================================
%  Fig 3-3  electric power balance
% =========================================================================

function x = local_vec(S0, names, n, default)
if nargin < 4 || isempty(default), default = zeros(1, n); end
if ischar(names), names = {names}; end
x = [];
for i = 1:numel(names)
    parts = strsplit(names{i}, '.');
    cur = S0; ok = true;
    for k = 1:numel(parts)
        if isstruct(cur) && isfield(cur, parts{k})
            cur = cur.(parts{k});
        else
            ok = false; break;
        end
    end
    if ok, x = cur; break; end
end
if isempty(x), x = default; end
x = x(:)';
if numel(x) < n
    if isempty(x)
        x = zeros(1, n);
    else
        x = [x, repmat(x(end), 1, n - numel(x))]; %#ok<AGROW>
    end
end
x = x(1:n);
end

function x = local_scalar(S0, name, default)
x = default;
try
    if isfield(S0, name) && ~isempty(S0.(name))
        x = S0.(name); x = x(1);
    end
catch
end
end

function v = local_cost(S0, name)
v = 0;
try
    if isfield(S0, 'cost') && isfield(S0.cost, name), v = S0.cost.(name); end
catch
end
if isempty(v) || ~isfinite(v), v = 0; end
if numel(v) > 1, v = sum(v(:)); end
end

function y = local_hourly_avg(x, T, fallback)
x = x(:)';
if isempty(x), y = fallback; return; end
if numel(x) == T, y = x; return; end
if numel(x) >= 4 * T
    y = zeros(1, T);
    for h = 1:T
        idx = (h - 1) * 4 + (1:4);
        idx = idx(idx <= numel(x));
        y(h) = mean(x(idx));
    end
else
    y = interp1(linspace(1, T, numel(x)), x, 1:T, 'linear', 'extrap');
end
end

function tid = local_id_time(R, TID, T)
tid = [];
try
    if isfield(R.data, 'ID15') && isfield(R.data.ID15, 'time') ...
            && numel(R.data.ID15.time) == TID
        tid = R.data.ID15.time(:)';
    end
catch
end
if isempty(tid), tid = linspace(T / TID, T, TID); end
end



function M = local_carbon_sens()
try
    S = results_store.load('sensitivity_carbon');
    R = S.R;
catch
    d = dir(fullfile('D:\IES_UNIFIED\04_结果\灵敏度', 'ch3_carbon_sens_uncapped_step2000_*.mat'));
    if isempty(d), error('未找到碳价灵敏度结果，请先运行 run_carbon_sensitivity(''price'')'); end
    [~, i] = max([d.datenum]);
    S = load(fullfile(d(i).folder, d(i).name)); R = S.R;
end
ok = [R.ok];
M.f    = [R(ok).f]';
M.cost = [R(ok).cost]';
M.co2  = [R(ok).co2]' / 1000;
M.ccs  = [R(ok).ccs]' / 1000;
M.cct  = [R(ok).cct]';
end

function M = local_reward_discount_sens()
try
    S = results_store.load('sensitivity_discount');
    R = S.R;
catch
    d = dir(fullfile('D:\IES_UNIFIED\04_结果\灵敏度', 'ch3_reward_discount_sens_uncapped_step2000_*.mat'));
    if isempty(d), error('未找到奖励折减结果，请先运行 run_carbon_sensitivity(''discount'')'); end
    [~, i] = max([d.datenum]);
    S = load(fullfile(d(i).folder, d(i).name)); R = S.R;
end
ok = [R.ok];
M.d    = [R(ok).d]';
M.cost = [R(ok).cost]';
M.co2  = [R(ok).co2]' / 1000;
M.ccs  = [R(ok).ccs]' / 1000;
M.cct  = [R(ok).cct]';
end


function local_value_labels(ax, vals, S, fmt)
if nargin < 4 || isempty(fmt), fmt = '%.0f'; end
yl = get(ax, 'YLim'); span = yl(2) - yl(1);
if span <= 0, span = 1; end
set(ax, 'YLim', [yl(1) - 0.10 * span, yl(2) + 0.16 * span]);
for k = 1:numel(vals)
    if ~isfinite(vals(k)), continue; end
    if vals(k) >= 0
        yy = vals(k) + 0.02 * span; va = 'bottom';
    else
        yy = vals(k) - 0.02 * span; va = 'top';
    end
    text(ax, k, yy, sprintf(fmt, vals(k)), ...
        'HorizontalAlignment', 'center', 'VerticalAlignment', va, ...
        'FontName', S.fontEN, 'FontSize', S.fs - 1, 'Color', S.C.black, ...
        'Clipping', 'off', 'Tag', 'valuelabel');
end
end

% =========================================================================
%  Contact sheet ..\_总览.png
% =========================================================================

function M = local_load_carbon_sens(root)
try
    S = results_store.load('sensitivity_carbon'); R = S.R;
catch
    d = dir(fullfile(root, '灵敏度', 'ch3_carbon_sens_uncapped_step2000_*.mat'));
    if isempty(d), error('缺少 20 点碳价扫描结果，请先运行 run_carbon_sensitivity(''price'')'); end
    [~, i] = max([d.datenum]);
    S = load(fullfile(d(i).folder, d(i).name)); R = S.R;
end
ok = [R.ok];
M.f = [R(ok).f]'; M.co2 = [R(ok).co2]' / 1000; M.ccs = [R(ok).ccs]' / 1000;
M.cost = [R(ok).cost]'; M.cct = [R(ok).cct]';
end

function [G, fs, qs] = local_load_grid(root)
try
    S = results_store.load('sensitivity_quota'); G = S.G; fs = S.fs; qs = S.qs;
catch
    d = dir(fullfile(root, '灵敏度', 'ch3_35_grid_*.mat'));
    if isempty(d), error('缺少 5x5 网格结果，请先运行 run_carbon_sensitivity(''quota'')'); end
    [~, i] = max([d.datenum]);
    S = load(fullfile(d(i).folder, d(i).name)); G = S.G; fs = S.fs; qs = S.qs;
end
for ii = 1:numel(G), G(ii).co2 = G(ii).co2 / 1000; G(ii).ccs = G(ii).ccs / 1000; end
end

function bp = local_breakpoint(x, y)
% 两段线性拟合：在候选断点中取残差平方和最小者
x = x(:); y = y(:);
n = numel(x); best = inf; bp = x(round(n / 2));
lo = max(3, round(0.2 * n)); hi = n - 2;
for k = lo:hi
    e = local_seg_sse(x(1:k), y(1:k)) + local_seg_sse(x(k:end), y(k:end));
    if e < best, best = e; bp = x(k); end
end
end

function e = local_seg_sse(x, y)
p = polyfit(x, y, 1);
e = sum((polyval(p, x) - y) .^ 2);
end

function yy = local_pwfit(x, y, bp)
x = x(:); y = y(:);
m1 = x <= bp; m2 = x >= bp;
p1 = polyfit(x(m1), y(m1), 1); p2 = polyfit(x(m2), y(m2), 1);
yy = zeros(size(x));
yy(m1) = polyval(p1, x(m1));
yy(m2) = polyval(p2, x(m2));
end

function local_band(ax, x0, x1, col)
% 只在当前 y 范围内铺一条竖向色带，不改变坐标范围
yl = ylim(ax);
if any(isnan(yl)) || diff(yl) == 0, yl = [0 1]; end
h = patch(ax, [x0 x1 x1 x0], [yl(1) yl(1) yl(2) yl(2)], col, ...
    'EdgeColor', 'none', 'FaceAlpha', 0.55);
uistack(h, 'bottom');
end
