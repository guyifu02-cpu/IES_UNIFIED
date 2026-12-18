function test_ch3_plots()
%TEST_CH3_PLOTS 无求解器测试。合成数据只写入临时目录，绝不写入论文图目录。
S=thesis_style(); titles=ch3_titles();
assert(isequal(size(titles),[24 2]) && all(~cellfun(@isempty,titles(:))));
assert(S.lw>=1 && S.lw<=2 && S.primary>=1 && S.primary<=2);
A=struct('P_buy',zeros(1,24),'G_buy',1:24,'P_P2G_in',ones(1,24),...
    'E_CO2_net',40*ones(1,24),'E_q',480,'E_tilde_t',20*ones(1,24),...
    'E_CCS',zeros(1,24),'P_PV',max(0,sin(((1:24)-6)*pi/12))*3600,...
    'P_WT',1800+400*cos((1:24)*pi/9));
I=struct('P_buy',repmat([0 1 2 3],1,24),'G_buy',repelem(1:24,4),...
    'P_P2G_in',ones(1,96),'E_CCS',ones(1,96),'E_t',10*ones(1,96),...
    'E_q',480,'E_q_t_executed',5*ones(1,96));
for key={'E_BES','E_HVAC','E_EV'}
    A.(key{1})=1000+500*sin((0:24)*pi/12);
    I.(key{1})=1000+500*sin((0:96)*pi/48)+20*sin((0:96)*pi/8);
end
D.roll=struct('DA',A,'ID15',I,'params',struct('T',24,'dt',1,'ID15',struct('T',96,'dt',.25)));
D.day=struct('DA',A,'data',struct());
p=ch3_panels(17,D,S);
assert(p.cols==2 && numel(p.panels)==4 && all(p.panels{3}.y==1.5) && all(p.panels{4}.y==0));
p=ch3_panels(18,D,S);
assert(numel(p.panels)==3 && isequal(p.panels{1}.x,[0:24]') && numel(p.panels{1}.second.y)==97);
p=ch3_panels(19,D,S);
assert(all(p.panels{1}.y(:)==.02) && abs(p.panels{2}.second.y(end)-.48)<1e-10);
p=ch3_panels(20,D,S);
assert(isequal(p.panels{1}.y(2,:),[.96 .48 .096]));
assert(isequal(p.panels{2}.y(:,3),[.024;.024]));
D.ges=struct('case_id',{{'G1_BES','G3_all','G2_BH','G0_none'}},...
    'ID_total_cost',[40 10 30 60],'ID_total_emission',[30 20 10 50],...
    'ID_peak_grid_buy',[1 3 2 0],'BES_throughput',[4000 12000 8000 0],...
    'HVAC_throughput',[0 0 0 0],'EV_throughput',[0 0 0 0]);
p=ch3_panels(11,D,S);
assert(isequal(p.panels{1}.y(:)',[0 -20 -30 -50]));
assert(isequal(p.panels{3}.y(:)',[0 1 2 3]));
D.quota.fs=[.8 1]; D.quota.qs=[.8 1 1.2]; k=0;
for f=D.quota.fs
    for q=D.quota.qs
        k=k+1;
        D.quota.G(k)=struct('f',f,'q',q,'cost',80000*q,'co2',1000*q,'ccs',k*100,'ok',true);
    end
end
p=ch3_panels(26,D,S);
assert(isequal(p.panels{1}.y,[.1 .2 .3;.4 .5 .6]));
D.quota.G(1).ok=false; must_reject(@()ch3_panels(26,D,S));
D.roll.ID15.P_buy(3)=NaN; must_reject(@()ch3_panels(17,D,S));
% 验证单次选图不依赖其他算例，和可复用的中英文题注清单。
tmp=tempname(); mkdir(tmp); mkdir(fullfile(tmp,'rolling'));
mkdir(fullfile(tmp,'day_ahead'));
results=D.day; save(fullfile(tmp,'day_ahead','latest.mat'),'results','-v7');
results=D.roll; results.ID15=I;
save(fullfile(tmp,'rolling','latest.mat'),'results','-v7');
manifest=plot_ch3([7 17 18],tmp,tmp);
for j=1:3
    base=fullfile(tmp,manifest{j,2}); assert(exist([base '.pdf'],'file')==2);
    meta=imfinfo([base '.png']);
    assert(abs(meta.Width-manifest{j,3}/2.54*S.dpi)<4);
    assert(abs(meta.Height-manifest{j,4}/2.54*S.dpi)<4);
    if ~exist('OCTAVE_VERSION','builtin'), assert(exist([base '.fig'],'file')==2); end
    if ispc && ~exist('OCTAVE_VERSION','builtin'), assert(exist([base '.emf'],'file')==2); end
end
assert(exist(fullfile(tmp,'captions.tsv'),'file')==2);
fprintf('PASS  ch3 plots, units, input checks and export sizes. Temporary illustrations: %s\n',tmp);
end

function must_reject(f)
caught=false;
try, f(); catch, caught=true; end
assert(caught,'Invalid chart data was accepted');
end
