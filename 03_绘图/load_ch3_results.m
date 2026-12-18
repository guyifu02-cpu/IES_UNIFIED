function D=load_ch3_results(root,ids)
%LOAD_CH3_RESULTS 只读所选图片需要的结果，兼容旧版归档和冻结实验。
D=struct();
if any(ismember(ids,4:9)), D.day=read_result(root,'day_ahead','主算例','E2_full_model*.mat'); end
if any(ismember(ids,[10 16:20]))
    D.roll=read_result(root,'rolling','主算例','DA_ID_rolling_revision*.mat');
end
if any(ismember(ids,11:12))
    f=fullfile(root,'ges_ablation','latest_table.mat');
    if exist(f,'file')
        a=load(f,'Tvar'); D.ges=a.Tvar;
    else
        a=load(fullfile(root,'主算例','E4_GES_ablation_all_results.mat'),'summary_table');
        D.ges=a.summary_table;
    end
end
if any(ismember(ids,13:15))
    csv='ch3_sec44_frozen/S0_S3.csv'; mat='lowcarbon_ablation/latest.mat';
    if exist(fullfile(root,csv),'file')
        D.low=local_load_344(fullfile(root,csv)); D.source344=csv;
    elseif exist(fullfile(root,mat),'file')
        a=load(fullfile(root,mat),'results'); D.low=a.results; D.source344=mat;
        % run_lowcarbon_ablation.build_plot_data 写入 kg 和千元，旧 emScale=1 有误。
        D.low.emScale=1000;
    else
        D.source344='消融/S0_S3_ch344.csv'; D.low=local_load_344(fullfile(root,D.source344));
    end
    fprintf('3.4.4   %s\n',D.source344);
end
if any(ismember(ids,[21 22 25]))
    D.price=read_result(root,'sensitivity_carbon','灵敏度','ch3_carbon_sens_uncapped_step2000_*.mat');
end
if any(ismember(ids,[23 24]))
    D.discount=read_result(root,'sensitivity_discount','灵敏度','ch3_reward_discount_sens_uncapped_step2000_*.mat');
end
if any(ismember(ids,[26 27]))
    D.quota=read_result(root,'sensitivity_quota','灵敏度','ch3_35_grid_*.mat');
end
end

function r=read_result(root,task,oldDir,oldPattern)
f=fullfile(root,task,'latest.mat');
if ~exist(f,'file')
    files=dir(fullfile(root,oldDir,oldPattern));
    if isempty(files), error('ch3:missing','Missing %s. Run the corresponding case first.',f); end
    [~,i]=max([files.datenum]); f=fullfile(files(i).folder,files(i).name);
end
a=load(f);
if isfield(a,'results'), r=a.results; else, r=a; end
end

function D = local_load_344(csvf)
if ~exist(csvf, 'file')
    error('3.4.4 数据文件不存在：%s', csvf);
end
T = readtable(csvf, 'Delimiter', ',', 'Encoding', 'UTF-8', ...
    'VariableNamingRule', 'preserve');

[cid,order]=sort(string(T.case_id));
assert(isequal(cid(:),["S0";"S1";"S2";"S3"]),'Expected one row per S0-S3 case');
T=T(order,:);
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
end
