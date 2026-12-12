function SC = scene_builder(p, data, N, seed)
%SCENE_BUILDER  基于真实预测残差的风光出力场景生成 + 上调备用分位数
%
%   场景来源：06_预测算法 在真实实测数据（新疆哈梨 2019，15min，35040 点）上训练
%   NGBoost-ELM-GRU 模型的测试集预测残差（6240 点），即「预测值 - 实际值」。
%   采用**块自助抽样**（block bootstrap）保留误差的时段相关性。
%
%   场景构造：
%     实际出力(t) = 预测出力(t) + 残差样本(t)
%   残差按第三章的注入缩放系数换算到算例单位（kW）。
%
%   输出：
%     SC.WT(N×T) / SC.PV(N×T)  出力场景 [kW]
%     SC.p(N×1)                 场景概率（等概率）
%     SC.reserve_up(1×T)        上调备用需求 = 净负荷上偏的 (1-eps) 分位 [kW]
%     SC.reserve_dn(1×T)        下调备用需求
%     SC.stats                  残差统计（便于论文引用）

T = p.T;
if nargin < 3 || isempty(N),   N = 30;  end
if nargin < 4 || isempty(seed), seed = 20261212; end

% ---------- 1. 取真实预测残差 ----------
%   data.resid_wt / data.resid_pv：已换算到算例单位的残差池（由 prepare_data 写入）
if ~isfield(data,'resid_wt') || isempty(data.resid_wt)
    error('scene_builder: 数据中缺少真实预测残差（data.resid_wt / data.resid_pv），请先运行第二章预测算例。');
end
rw = data.resid_wt(:);
rp = data.resid_pv(:);

% ---------- 2. 块自助抽样 ----------
rng(seed, 'twister');
blocklen = max(1, round(numel(rw)/400));   % 约 400 个块，保持短时相关性
SC.WT = local_bootstrap(rw, N, T, blocklen);
SC.PV = local_bootstrap(rp, N, T, blocklen);
SC.p = ones(N,1)/N;

% ---------- 3. 出力场景 ----------
base_wt = data.P_WT_av_DA(:)';     % 日前预测（算例单位）
base_pv = data.P_PV_av_DA(:)';
SC.WT_out = max(0, repmat(base_wt, N, 1) + SC.WT);
SC.PV_out = max(0, repmat(base_pv, N, 1) + SC.PV);

% ---------- 4. 备用需求（净负荷上/下偏分位） ----------
%   净负荷 = 电负荷 - 风光出力；上偏 = 实际净负荷 - 预测净负荷
%   上调备用：实际净负荷可能比预测更大（风光偏小或负荷偏大）
%   下调备用：实际净负荷可能更小（风光偏大或负荷偏小）
eps_q = 0.05;
if isfield(p,'unc') && isfield(p.unc,'eps'), eps_q = p.unc.eps; end
% 负荷侧误差：按可削减比例的 0.5 倍估计（保守）
load_up   = 0;  load_dn = 0;
if isfield(p,'DR') && isfield(p.DR,'frac_e')
    load_up = p.DR.frac_e*0.5*data.P_load_e_fix_DA(:)';
    load_dn = -p.DR.frac_e*0.5*data.P_load_e_fix_DA(:)';
end
% 每个场景、每个时段的净负荷上/下偏（风光偏差与负荷偏差同向叠加，保守）
up_k = -(SC.WT_out - repmat(base_wt,N,1)) - (SC.PV_out - repmat(base_pv,N,1)) ...
       + repmat(load_up,N,1);
dn_k =  (SC.WT_out - repmat(base_wt,N,1)) + (SC.PV_out - repmat(base_pv,N,1)) ...
       + repmat(load_dn,N,1);
SC.reserve_up = zeros(1,T);
SC.reserve_dn = zeros(1,T);
for t = 1:T
    SC.reserve_up(t) = max(0, local_q(up_k(:,t), 1-eps_q));
    SC.reserve_dn(t) = max(0, local_q(dn_k(:,t), 1-eps_q));
end

% ---------- 5. 统计（论文引用用） ----------
SC.stats = struct( ...
    'N', N, 'seed', seed, 'eps', eps_q, ...
    'resid_wt_mean', mean(rw), 'resid_wt_std', std(rw), ...
    'resid_pv_mean', mean(rp), 'resid_pv_std', std(rp), ...
    'n_resid_wt', numel(rw), 'n_resid_pv', numel(rp), ...
    'reserve_up_sum', sum(SC.reserve_up), 'reserve_dn_sum', sum(SC.reserve_dn));
end

% =========================================================================
function M = local_bootstrap(pool, N, T, blocklen)
% 块自助抽样：每次抽取连续的 blocklen 个残差，循环填满 T 个时段
nb = ceil(numel(pool)/blocklen);
idx = randi(numel(pool), nb, 1);
seq = [];
for i = 1:nb
    b = pool(idx(i));
    b = b(:)';
    if length(b) < blocklen
        b = [b, pool(randi(numel(pool), blocklen-length(b), 1))'];
    end
    seq = [seq, b(1:blocklen)];
end
seq = seq(1:T);
M = zeros(N, T);
for k = 1:N
    s = seq;
    if k > 1
        s2 = [];
        nbb = ceil(T/blocklen);
        ii = randi(numel(pool), nbb, 1);
        for i = 1:nbb
            b = pool(ii(i)); b = b(:)';
            if length(b) < blocklen
                b = [b, pool(randi(numel(pool), blocklen-length(b), 1))'];
            end
            s2 = [s2, b(1:blocklen)];
        end
        s = s2(1:T);
    end
    M(k,:) = s;
end
end

% =========================================================================
function v = local_q(M, q)
% M 为该时段各场景的偏差，返回 q 分位
v = quantile(M(:), q);
end
