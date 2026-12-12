function D = make_demo_data(seed)
%MAKE_DEMO_DATA 生成与论文 2.5.1 节同规格的演示数据（合成数据，非论文原始数据）
%
%   D = make_demo_data(seed)
%
%   ⚠️ 论文原始数据（我国中部地区分布式风电场/光伏电站 2019 年实测）
%   未随论文公开。本函数按论文描述的规格合成演示数据，用于验证算法
%   流程正确性；精度指标不能与论文表 2.1/2.2 直接对标。
%   若你有真实数据，用 CSV 覆盖（见 run_ch2_prediction 的说明）。
%
%   规格（对齐论文 2.5.1~2.5.2）：
%     - 2019-01-01 ~ 2019-12-31，15 min 采样，共 35040 点
%     - 风电特征：风速、风向角、温度、气压、湿度
%     - 光伏特征：辐射强度、面板温度、温度、气压、湿度
%     - 光伏序列人为缺失 26 个点（论文：光伏丢失 26 个数据）
%
%   输出 D：
%     .wind.X N×5 特征  .wind.y N×1 功率(MW, 0~100)
%     .pv.X   N×5 特征  .pv.y   N×1 功率(MW, 0~100)
%     .meta   说明

if nargin < 1, seed = 2019; end
rng(seed);
N = 35040;                       % 365 天 × 96 点/天
t = (0:N-1)';
tod = mod(t, 96) / 96;           % 一天内时刻 [0,1)
doy = floor(t / 96);             % 一年中天序号

% ---- 公共气象 ----
season = sin(2*pi*(doy - 80)/365);            % 季节项
temp = 15 + 12*season + 5*sin(2*pi*(tod - 0.3)) + 2*randn(N,1);   % 温度 ℃
pres = 101.3 - 0.8*season + 0.3*randn(N,1);   % 气压 kPa
humi = 60 - 15*season + 10*sin(2*pi*(tod - 0.6)) + 8*randn(N,1);  % 湿度 %
humi = min(max(humi, 5), 100);

% ---- 风电 ----
% 风速：Weibull 风格 + 日变化 + AR(1) 平滑
wbase = 6.5 + 1.5*sin(2*pi*(tod - 0.55)) + 1.2*season;
wnoise = filter(1, [1 -0.97], 0.35*randn(N,1));
ws = max(wbase + wnoise, 0);                  % m/s
wdir = mod(180 + 60*season + 40*filter(1,[1 -0.99],randn(N,1)) + 20*randn(N,1), 360);
% 功率曲线：切入 3 m/s，额定 12 m/s，切出 25 m/s，装机 100 MW
Pw = zeros(N,1);
ramp = (ws >= 3) & (ws < 12);
Pw(ramp) = 100 * ((ws(ramp)-3)/9).^3;
Pw(ws >= 12 & ws < 25) = 100;
Pw = max(Pw + 1.5*randn(N,1), 0);
Pw = min(Pw, 100);

% ---- 光伏 ----
% 辐射：晴空模型 × 云量衰减
decl = 23.45 * sin(2*pi*(284 + doy)/365);     % 赤纬角（度）
lat = 30;                                     % 中部地区纬度约 30°
hour_ang = (tod - 0.5) * 180;                 % 时角（正午为 0）
sin_alt = sind(lat)*sind(decl) + cosd(lat) .* cosd(decl) .* cosd(hour_ang);
clear_sky = max(sin_alt, 0) * 1000;           % W/m^2
cloud = filter(1, [1 -0.95], 0.15*randn(N,1));
cloud_factor = min(max(0.85 + cloud, 0.1), 1.15);
G = clear_sky .* cloud_factor;                % 辐射强度
panel_T = temp + G/800*25;                    % 面板温度
% 功率：装机 100 MW，温度效率折减 0.4%/℃
Pv = 100 * (G/1000) .* (1 - 0.004*max(panel_T - 25, 0));
Pv = max(Pv + 0.8*randn(N,1) .* (G > 10), 0);
Pv = min(Pv, 100);
% 人为缺失 26 个点（论文 2.5.1）
miss_idx = randperm(N, 26);
Pv(miss_idx) = NaN;

D = struct();
D.wind.X = [ws, wdir, temp, pres, humi];
D.wind.y = Pw;
D.wind.feat_names = {'风速','风向角','温度','气压','湿度'};
D.pv.X = [G, panel_T, temp, pres, humi];
D.pv.y = Pv;
D.pv.feat_names = {'辐射强度','面板温度','温度','气压','湿度'};
D.meta = '合成演示数据（规格对齐论文2.5.1，非论文原始实测数据）';
D.missing_idx = miss_idx;
end