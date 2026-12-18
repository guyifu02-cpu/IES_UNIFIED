function S = thesis_style()
%THESIS_STYLE 物理尺寸为 cm，线宽、字级、图例留白均为最终成图的 pt。
S.font = 'Times New Roman';
S.tick = 8.5; S.label = 9.5; S.legend = 8.5; S.note = 8;
S.axis = .65; S.lw = 1.2; S.primary = 1.35; S.ms = 3.3; S.dpi = 600;
S.single = [10 6]; S.pair = [10.5 7.6]; S.triple = [10.8 9.8];
S.grid = [14 9.6]; S.wide = [14 6.2]; S.heatmap = [11 7.2];
% 风光、购能、设备和 DA/ID 沿用原稿的颜色。线型配合颜色用于灰度打印。
C.wind = [0 114 189]; C.pv = [217 83 25]; C.chp = [119 172 48];
C.buy = [148 64 212]; C.gas = [33 133 71]; C.sng = [115 194 107];
C.bes = [191 115 26]; C.hvac = [51 153 128]; C.ev = [237 177 32];
C.da = [51 115 179]; C.id = [217 115 26]; C.delta = [214 38 41];
C.raw = [140 89 64]; C.cap = [35 157 193]; C.p2g = [184 77 168];
C.ink = [28 28 28]; C.heat = [193 55 49]; C.boiler = [240 125 55];
C.cases = [51 115 179;217 115 26;120 171 48;125 46 143];
C.costs = [69 130 181;120 171 48;237 177 32;217 83 25;77 190 238;...
           161 72 160;177 112 56;134 142 148];
for key=fieldnames(C)', C.(key{1})=C.(key{1})/255; end
S.C=C;
end
