function run_carbon_sensitivity(mode)
%RUN_CARBON_SENSITIVITY  碳因子敏感性算例（3.4.6）
%
%   用法：
%     run_carbon_sensitivity('price')     碳价系数 0.10~2.00（20 点）
%     run_carbon_sensitivity('discount')  奖励折减系数 0.15~0.85（8 点）
%     run_carbon_sensitivity('quota')     碳价 × 配额 5×5 网格（25 点）
%
%   结果（由 results_store 统一保存）：
%     04_结果\sensitivity_carbon\latest.mat
%     04_结果\sensitivity_discount\latest.mat
%     04_结果\sensitivity_quota\latest.mat
%   说明：扫描统一关闭奖励上限、阶梯宽度取 2000 kg。

if nargin < 1 || isempty(mode), mode = 'price'; end

switch lower(mode)
    case 'price',    scan_carbon_price();
    case 'discount', scan_reward_discount();
    case 'quota',    scan_quota_grid();
    otherwise
        error('未知扫描模式：%s（可用 price / discount / quota）', mode);
end
end

% =========================================================================
%  扫描 1：碳价系数（20 点）
% =========================================================================
function scan_carbon_price()
fs = linspace(0.1, 2.0, 20);
R = init_scan_result(fs, 'f');
fprintf('\n===== 碳价系数扫描：%d 点 =====\n', numel(fs));
for k = 1:numel(fs)
    scn = struct('carbon_price_factor', fs(k), 'step_length', 2000, ...
                 'reward_cap', Inf, 'name', sprintf('pricesens_%02d', k));
    R(k) = run_point(scn, R(k));
    fprintf('[%2d/%2d] f=%.2f cost=%8.1f 元 CO2=%5.2f t CCS=%4.2f t\n', ...
        k, numel(fs), fs(k), R(k).cost, R(k).co2/1000, R(k).ccs/1000);
    results_store.save('sensitivity_carbon', struct('fs', fs, 'R', R));
end
fprintf('[碳价扫描] 完成\n');
end

% =========================================================================
%  扫描 2：奖励折减系数（8 点）
% =========================================================================
function scan_reward_discount()
ds = [0.15 0.25 0.35 0.45 0.55 0.65 0.75 0.85];
R = init_scan_result(ds, 'd');
fprintf('\n===== 奖励折减系数扫描：%d 点 =====\n', numel(ds));
for k = 1:numel(ds)
    scn = struct('reward_discount', ds(k), 'step_length', 2000, ...
                 'reward_cap', Inf, 'name', sprintf('discount_%02d', k));
    R(k) = run_point(scn, R(k));
    fprintf('[%d/%d] d=%.2f cost=%8.1f 元 CO2=%5.2f t CCS=%4.2f t\n', ...
        k, numel(ds), ds(k), R(k).cost, R(k).co2/1000, R(k).ccs/1000);
    results_store.save('sensitivity_discount', struct('ds', ds, 'R', R));
end
fprintf('[奖励折减扫描] 完成\n');
end

% =========================================================================
%  扫描 3：碳价 × 配额 5×5 网格（25 点）
% =========================================================================
function scan_quota_grid()
fs = [0.6 0.8 1.0 1.2 1.4];
qs = [0.70 0.85 1.00 1.15 1.30];
G = repmat(struct('f',0,'q',0,'cost',NaN,'co2',NaN,'ccs',NaN,'cct',NaN, ...
                  'quota',NaN,'ok',false,'err',''), 1, numel(fs)*numel(qs));
fprintf('\n===== 碳价 × 配额网格：%d × %d = %d 点 =====\n', numel(fs), numel(qs), numel(G));
idx = 0;
for i = 1:numel(fs)
    for j = 1:numel(qs)
        idx = idx + 1;
        scn = struct('carbon_price_factor', fs(i), 'quota_factor', qs(j), ...
                     'step_length', 2000, 'reward_cap', Inf, ...
                     'name', sprintf('grid_%d_%d', i, j));
        G(idx).f = fs(i);
        G(idx).q = qs(j);
        G(idx) = run_point(scn, G(idx));
        fprintf('[%2d/%2d] f=%.1f q=%.2f cost=%8.1f 元 CO2=%5.2f t CCS=%4.2f t\n', ...
            idx, numel(G), fs(i), qs(j), G(idx).cost, G(idx).co2/1000, G(idx).ccs/1000);
        results_store.save('sensitivity_quota', struct('fs', fs, 'qs', qs, 'G', G));
    end
end
fprintf('[配额网格] 完成\n');
end

% =========================================================================
%  公共函数
% =========================================================================
function R = init_scan_result(values, field)
R = repmat(struct(field, 0, 'cost', NaN, 'co2', NaN, 'ccs', NaN, ...
                  'cct', NaN, 'ok', false, 'err', ''), 1, numel(values));
for k = 1:numel(values)
    R(k).(field) = values(k);
end
end

function item = run_point(scn, item)
% 跑一个扫描点，把关键指标写回 item
try
    r = run_case(scn);
    ID = r.ID15;
    item.cost = ID.obj_total;
    item.co2  = ID.E_em_total;
    item.ccs  = sum(ID.E_CCS);
    item.cct  = ID.cost.C_ct;
    if isfield(item, 'q'), item.quota = ID.E_q; end
    item.ok = true;
catch ME
    item.ok = false;
    item.err = ME.message;
    item.cost = NaN; item.co2 = NaN; item.ccs = NaN; item.cct = NaN;
end
end
