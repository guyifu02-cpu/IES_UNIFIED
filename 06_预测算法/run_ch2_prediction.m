function results = run_ch2_prediction(varargin)
%RUN_CH2_PREDICTION 复现张亮论文第 2 章 NGBoost-ELM-GRU 组合风光功率预测
%
%   results = run_ch2_prediction()                  % 合成演示数据，全流程
%   results = run_ch2_prediction('quick', true)     % 快速模式（降采样/减轮数）
%   results = run_ch2_prediction('wind_csv', 'xx.csv', 'pv_csv', 'yy.csv')
%   results = run_ch2_prediction('targets', 'wind') % 只跑风电（'wind'|'pv'|'both'）
%
%   复现内容（对应论文章节）：
%     2.4.1 NGBoost   —— ngboost_train / ngboost_predict（自然梯度提升）
%     2.4.2 ELM       —— elm_train / elm_predict（极限学习机）
%     2.4.3 GRU       —— gru_train / gru_predict（门控循环网络，纯 MATLAB BPTT）
%     2.4.4 熵值组合  —— entropy_weights；指标 eval_metrics（R2/MSE/MAPE）
%     2.5.1 数据规格  —— 35040 点(15min)，前 28800 训练 / 后 6240 测试
%     2.5.2 min-max 归一化（式 2.39）
%     2.5.3 结果对比  —— 表 2.1 / 2.2 格式输出 + 图 2.10~2.13 同款图
%
%   真实数据 CSV 格式（第一行为表头，UTF-8）：
%     风电: 风速,风向角,温度,气压,湿度,功率
%     光伏: 辐射强度,面板温度,温度,气压,湿度,功率
%     每行一个 15min 采样点，全年 35040 行，功率单位 MW；缺失值留空。
%
%   ⚠️ 论文原始实测数据未公开。默认使用 make_demo_data 的合成数据验证
%   算法流程；表 2.1/2.2 的论文数值在结果中一并列出供对照，但合成数据
%   的指标不构成对论文数值的复现验证。
%
%   输出：results 结构体；文件保存到 04_结果\ch2_prediction\

% ---------- 参数 ----------
args = struct('quick', false, 'wind_csv', '', 'pv_csv', '', 'targets', 'both');
for i = 1:2:numel(varargin)
    args.(varargin{i}) = varargin{i+1};
end

root = fileparts(fileparts(mfilename('fullpath')));
outdir = fullfile(root, '04_结果', 'ch2_prediction');
if ~exist(outdir, 'dir'), mkdir(outdir); end
figdir = fullfile(root, '05_图', '第二章');
if ~exist(figdir, 'dir'), mkdir(figdir); end

% ---------- 默认数据源：本工程自带的真实实测数据（新疆哈梨 2019，15min，35040 点）----------
datadir = fullfile(fileparts(mfilename('fullpath')), 'data');
def_wind = fullfile(datadir, 'wind_2019_xinjiang.csv');
def_pv   = fullfile(datadir, 'pv_2019_xinjiang.csv');
if isempty(args.wind_csv) && exist(def_wind, 'file'), args.wind_csv = def_wind; end
if isempty(args.pv_csv)   && exist(def_pv,   'file'), args.pv_csv   = def_pv;   end

% ---------- 数据 ----------
if ~isempty(args.wind_csv) || ~isempty(args.pv_csv)
    D = struct();
    if ~isempty(args.wind_csv)
        M = readmatrix(args.wind_csv);
        D.wind.X = M(:, 1:5); D.wind.y = M(:, 6);
    end
    if ~isempty(args.pv_csv)
        M = readmatrix(args.pv_csv);
        D.pv.X = M(:, 1:5); D.pv.y = M(:, 6);
    end
    D.meta = '真实实测数据 CSV';
else
    D = make_demo_data(2019);
end
fprintf('数据来源: %s\n', D.meta);

% 快速模式：降采样到 1/4（每小时一点），减少 NGBoost/GRU 训练量
% 数据划分参数（论文 2.5.1：前 300 天训练，后 65 天测试）
TRAIN_DAYS = 300;   % 训练区天数
YEAR_DAYS  = 365;   % 全年天数
VAL_FRAC   = 0.10;  % 训练区尾部比例作验证集，用于估计组合权重（避免测试集泄漏）
if args.quick
    fn = fieldnames(D);
    for i = 1:numel(fn)
        if isstruct(D.(fn{i})) && isfield(D.(fn{i}), 'X')
            N0 = numel(D.(fn{i}).y);
            keep = 1:4:N0;                 % 降采样到 1 h，长度按实际数据自适应
            D.(fn{i}).X = D.(fn{i}).X(keep, :);
            D.(fn{i}).y = D.(fn{i}).y(keep);
        end
    end
    ngb_opts = struct('n_estimators', 120, 'learning_rate', 0.08, 'verbose', true);
    gru_opts = struct('epochs', 30, 'n_hidden', 24, 'verbose', true);
    elm_hidden = 150;
else
    ngb_opts = struct('n_estimators', 300, 'learning_rate', 0.05, 'verbose', true);
    gru_opts = struct('epochs', 60, 'n_hidden', 32, 'verbose', true);
    elm_hidden = 200;
end

targets = {};
if any(strcmp(args.targets, {'wind','both'})) && isfield(D, 'wind'), targets{end+1} = 'wind'; end
if any(strcmp(args.targets, {'pv','both'})) && isfield(D, 'pv'), targets{end+1} = 'pv'; end

% 论文表 2.1 / 2.2 原文数值（供对照，非本次运行结果）
paper.wind = struct('model', {{'组合模型','ELM','NGBOOST','GRU'}}, ...
    'R2', [0.9763 0.9474 0.9471 0.9539], 'MSE', [16.86 37.31 37.54 32.71], ...
    'MAPE', [3.3915 4.44 4.88 4.891]);
paper.pv = struct('model', {{'组合模型','ELM','NGBOOST','GRU'}}, ...
    'R2', [0.9627 0.9193 0.9580 0.9377], 'MSE', [15.33 33.20 17.26 25.63], ...
    'MAPE', [2.839 3.853 3.23 2.951]);

% 典型日点数：完整规格 15min -> 96 点；quick 降采样到 1h -> 24 点
if args.quick, SPD = 24; else, SPD = 96; end

results = struct('meta', D.meta, 'quick', args.quick, ...
                  'wind_csv', args.wind_csv, 'pv_csv', args.pv_csv, ...
                  'data_dir', datadir);
for ti = 1:numel(targets)
    name = targets{ti};
    fprintf('\n========== %s 功率预测 ==========\n', name);
    X = D.(name).X; y = D.(name).y;
    N = numel(y);
    n_train = floor(N * TRAIN_DAYS / YEAR_DAYS);  % 前 300 天为训练区
    n_val   = max(50, round(VAL_FRAC * n_train)); % 训练区尾部作验证集（估组合权重）
    n_fit   = n_train - n_val;                   % 真正参与模型训练的样本

    % ---- 缺失值处理（论文 2.5.1：光伏丢 26 点）----
    bad = isnan(y) | any(isnan(X), 2);
    if any(bad)
        fprintf('  缺失样本 %d 个，线性插值补齐\n', sum(bad));
        y = fillmissing(y, 'linear');
        for c = 1:size(X,2), X(:,c) = fillmissing(X(:,c), 'linear'); end
    end

    % ---- min-max 归一化（式 2.39，用训练集统计量防泄漏）----
    xmin = min(X(1:n_train,:)); xmax = max(X(1:n_train,:));
    span = max(xmax - xmin, 1e-12);
    Xn = (X - xmin) ./ span;
    ymin = min(y(1:n_train)); ymax = max(y(1:n_train));
    yn = (y - ymin) / (ymax - ymin);

    % ---- GRU 序列样本：过去 8 个点(2h)的特征+功率 → 下一点功率 ----
    L = 8;
    seqX = zeros(N - L, L, size(Xn,2)+1);
    for t = L+1:N
        seqX(t-L, :, :) = [Xn(t-L:t-1, :), yn(t-L:t-1)];
    end
    seqY = yn(L+1:N);
    n_seq_train = n_fit - L;

    % 表格模型特征：当前气象 + 滞后功率（单步预测常用做法）
    Xt = [Xn, [yn(1); yn(1:end-1)]];
    Xt_gru_note = 'GRU 用过去8点序列；NGBoost/ELM 用当前气象+上一时刻功率';

    % ---------- 训练 ----------
    fprintf('[1/3] NGBoost 训练...\n');
    tic;
    ngb = ngboost_train(Xt(1:n_fit,:), yn(1:n_fit), ngb_opts);
    t_ngb = toc;
    fprintf('[2/3] ELM 训练...\n');
    tic;
    elm = elm_train(Xt(1:n_fit,:), yn(1:n_fit), elm_hidden, 'sig', 42);
    t_elm = toc;
    fprintf('[3/3] GRU 训练...\n');
    tic;
    gru = gru_train(seqX(1:n_seq_train,:,:), seqY(1:n_seq_train), gru_opts);
    t_gru = toc;

    % ---------- 测试集预测（反归一化到 MW）----------
    itest = n_train+1:N;
    p_ngb_n = ngboost_predict(ngb, Xt(itest,:));
    P_ngb = p_ngb_n.mu * (ymax - ymin) + ymin;
    P_elm = elm_predict(elm, Xt(itest,:)) * (ymax - ymin) + ymin;
    iseq = (n_train - L + 1):(N - L);
    P_gru = gru_predict(gru, seqX(iseq,:,:)) * (ymax - ymin) + ymin;
    P_true = y(itest);
    % 持续性基线（上一时刻实际值作为预测），作为「原始预测」参照
    y_persist = [y(1); y(1:end-1)];
    P_persist = y_persist(itest);
    % 功率物理约束
    P_ngb = max(P_ngb, 0); P_elm = max(P_elm, 0); P_gru = max(P_gru, 0);
    if strcmp(name, 'pv')
        night = X(itest, 1) <= 1e-6;            % 无辐射时段强制 0（X 已插值补齐缺失值）
        P_ngb(night) = 0; P_elm(night) = 0; P_gru(night) = 0;
    end

    % ---------- 熵值法组合（式 2.30~2.35）----------
    %   组合权重必须在「未参与训练」的数据上估计：这里用训练区尾部 n_val 个样本作
    %   验证集。原实现直接用测试集真值估计权重，构成测试集泄漏。
    preds = [P_ngb, P_elm, P_gru];
    ival = (n_fit+1):n_train;
    v_ngb = ngboost_predict(ngb, Xt(ival,:)); v_ngb = v_ngb.mu*(ymax-ymin)+ymin;
    v_elm = elm_predict(elm, Xt(ival,:))*(ymax-ymin)+ymin;
    v_gru = gru_predict(gru, seqX(ival-L,:,:))*(ymax-ymin)+ymin;
    [w, einfo] = entropy_weights([v_ngb,v_elm,v_gru], y(ival));
    P_combo = preds * w';
    fprintf('  熵值权重 [NGBoost ELM GRU] = [%.4f %.4f %.4f]（验证集估计）\n', w);

    % ---------- 指标（式 2.36~2.38）----------
    names4 = {'NGBOOST','ELM','GRU','COMBO'};    % 字段名（.mat 接口用 ASCII）
    disp4 = {'NGBOOST','ELM','GRU','组合模型'};   % 打印与论文表格用
    allP = [preds, P_combo];
    met = struct();
    fprintf('\n  %-10s %8s %10s %10s\n', '模型', 'R2', 'MSE', 'MAPE(%)');
    for mi = 1:4
        mm = eval_metrics(allP(:,mi), P_true);
        met.(matlab.lang.makeValidName(names4{mi})) = mm;
        fprintf('  %-10s %8.4f %10.2f %10.4f\n', disp4{mi}, mm.R2, mm.MSE, mm.MAPE);
    end
    fprintf('  训练耗时(s): NGBoost %.1f | ELM %.2f | GRU %.1f\n', t_ngb, t_elm, t_gru);

    % ---------- 保存 ----------
    R = struct('weights', w, 'entropy_info', einfo, 'metrics', met, ...
        'P_true', P_true, 'P_ngb', P_ngb, 'P_elm', P_elm, 'P_gru', P_gru, ...
        'P_combo', P_combo, 'sigma_ngb', p_ngb_n.sigma * (ymax - ymin), ...
        'time_s', struct('ngboost', t_ngb, 'elm', t_elm, 'gru', t_gru), ...
        'feature_note', Xt_gru_note, 'paper_table', paper.(name));
    results.(name) = R;
    % ---------- 典型日（96 点，测试集按时刻平均）----------
    slots = mod((n_train+1:N)-1, SPD)' + 1;   % 列向量，与 accumarray 的取值向量同向
    td = struct();
    td.actual  = accumarray(slots, P_true,  [SPD 1], @mean, NaN);
    td.persist = accumarray(slots, P_persist,[SPD 1], @mean, NaN);
    td.pred    = accumarray(slots, P_combo, [SPD 1], @mean, NaN);
    td.NGBoost = accumarray(slots, P_ngb,   [SPD 1], @mean, NaN);
    td.ELM     = accumarray(slots, P_elm,   [SPD 1], @mean, NaN);
    td.GRU     = accumarray(slots, P_gru,   [SPD 1], @mean, NaN);
    results.typical_day.(name) = td;
    save(fullfile(outdir, ['ch2_' name '_results.mat']), 'R');
    Tcsv = table(P_true, P_ngb, P_elm, P_gru, P_combo, ...
        'VariableNames', {'实际功率','NGBoost','ELM','GRU','组合模型'});
    writetable(Tcsv, fullfile(outdir, ['ch2_' name '_predictions.csv']));

    % ---------- 绘图（图 2.10~2.13 同款）----------
    local_plots(name, R, figdir, args.quick);
end

% ---------- 典型日预测包（供第三章模型使用）----------
if isfield(results,'typical_day') && isfield(results.typical_day,'wind') && isfield(results.typical_day,'pv')
    tw = results.typical_day.wind; tp = results.typical_day.pv;
    Ttd = table((1:SPD)', tw.actual, tw.pred, tw.NGBoost, tw.ELM, tw.GRU, tw.persist, ...
                 tp.actual, tp.pred, tp.NGBoost, tp.ELM, tp.GRU, tp.persist, ...
        'VariableNames', {'slot','WT_actual_MW','WT_pred_MW','WT_NGBoost_MW','WT_ELM_MW','WT_GRU_MW','WT_persist_MW', ...
                          'PV_actual_MW','PV_pred_MW','PV_NGBoost_MW','PV_ELM_MW','PV_GRU_MW','PV_persist_MW'});
    writetable(Ttd, fullfile(outdir,'typical_day_forecast.csv'), 'Encoding','UTF-8');
    fprintf('\n典型日预测包已保存: %s\n', fullfile(outdir,'typical_day_forecast.csv'));
end

% 指标汇总 CSV
save(fullfile(outdir, 'ch2_results_all.mat'), 'results');
fprintf('\n结果已保存: %s\n图已保存: %s\n', outdir, figdir);
end

function local_plots(name, R, figdir, quick)
if quick, xlab = '时间/(1h)'; else, xlab = '时间/(15min)'; end
if strcmp(name, 'wind'), cname = '风电'; else, cname = '光伏'; end
% 对比曲线取测试集前 5 天
if quick, nshow = 120; else, nshow = 480; end
nshow = min(nshow, numel(R.P_true));
tt = (1:nshow)';

f1 = figure('Visible', 'off', 'Position', [100 100 1100 450]);
plot(tt, R.P_true(1:nshow), 'k-', 'LineWidth', 1.2); hold on;
plot(tt, R.P_ngb(1:nshow), '-', 'Color', [0.85 0.33 0.10]);
plot(tt, R.P_elm(1:nshow), '-', 'Color', [0.47 0.67 0.19]);
plot(tt, R.P_gru(1:nshow), '-', 'Color', [0 0.45 0.74]);
plot(tt, R.P_combo(1:nshow), '-', 'Color', [0.64 0.08 0.18], 'LineWidth', 1.2);
legend({'实际值','NGBoost','ELM','GRU','组合模型'}, 'Location', 'best');
if quick, xlabel('时间/(1h)'); else, xlabel('时间/(15min)'); end
xlabel(xlab); ylabel('功率/MW');
title([cname '预测对比图（测试集前段，对应论文图2.10/2.11）']);
grid on;
exportgraphics(f1, fullfile(figdir, [cname '预测对比图.png']), 'Resolution', 150);
close(f1);

f2 = figure('Visible', 'off', 'Position', [100 100 1000 800]);
models = {'NGBOOST','ELM','GRU','COMBO'};
allP = [R.P_ngb, R.P_elm, R.P_gru, R.P_combo];
for i = 1:4
    subplot(2,2,i);
    scatter(R.P_true, allP(:,i), 4, 'filled', 'MarkerFaceAlpha', 0.25); hold on;
    lim = [0, max(R.P_true)*1.05];
    plot(lim, lim, 'r-', 'LineWidth', 1);
    axis equal; xlim(lim); ylim(lim);
    xlabel('实际功率/MW'); ylabel('预测功率/MW');
    mm = eval_metrics(allP(:,i), R.P_true);
    title(sprintf('%s  R^2=%.4f', models{i}, mm.R2));
    grid on;
end
sgtitle([cname '预测功率散点对比（对应论文图2.12/2.13）']);
exportgraphics(f2, fullfile(figdir, [cname '预测散点对比图.png']), 'Resolution', 150);
close(f2);
end