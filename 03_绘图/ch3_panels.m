function page=ch3_panels(id,D,S)
%CH3_PANELS 将算例转换为有物理单位的列向量。每个面板一个纵轴。
% 时段量按中心画柱，平均功率按左边界画阶梯，状态包括 0 和 24 h。
C=S.C; page.size=S.single; page.cols=1; page.key={}; page.x='Time (h)';
P={}; t=(.5:23.5)'; edges=(0:24)'; hours=(0:23)';
if id<=9
    A=D.day.DA; q=D.day.data;
elseif ismember(id,[10 16:20])
    R=D.roll; A=R.DA; I=R.ID15; dt=R.params.ID15.dt;
    n=R.params.ID15.T; k=n/24;
    assert(k==fix(k) && abs(n*dt-24)<1e-8 && R.params.T==24 && R.params.dt==1);
    ti=(0:n-1)'*dt; daid=[C.da;C.id];
    key={'Day-ahead','Intraday'};
end
if id==11 || id==12
    L=D.ges;
    if iscell(L.case_id), tags=L.case_id; else, tags=cellstr(L.case_id); end
    [~,idx]=sort(tags);
    for j=1:4, assert(strncmp(tags{idx(j)},sprintf('G%d',j-1),2)); end
    assert(numel(tags)==4);
    page.x='Storage configuration'; tags={'G0','G1','G2','G3'};
    % 旧版 run_ges_ablation.throughput 直接加总 96 个 kW 样本。
    dt=.25;
    throughput=dt.*[L.BES_throughput(:) L.HVAC_throughput(:) L.EV_throughput(:)];
    throughput=throughput(idx,:);
elseif id>=13 && id<=15
    M=[D.low.abl.metrics]; scale=D.low.emScale; assert(numel(M)==4);
    tags={'S0','S1','S2','S3'}; page.x='Scenario';
end
switch id
    case 4
        supply=series(A,{'P_WT','P_PV','P_CHP_e','P_buy','P_BES_dis','P_EV_dis'},24);
        demand=q.P_load_e_fix_DA(:)-A.dr_e(:)+sum(series(A,{'P_HVAC_actual','P_EV_ch',...
            'P_BES_ch','P_P2G_in','P_CCS','P_sell'},24),2);
        P{1}=balance(t,supply,demand,[C.wind;C.pv;C.chp;C.buy;C.bes;C.ev],...
            {'Wind','PV','CHP','Grid','BES','EV','Demand'},'Electric power (kW)',C);
        page.size=[10 6.5];
    case 5
        P{1}=balance(t,series(A,{'P_CHP_h','P_GB_h'},24),q.P_load_h_DA(:)-A.dr_h(:),...
            [C.heat;C.boiler],{'CHP','Boiler','Demand'},'Heat output (kW)',C);
    case 6
        demand=q.P_load_g_DA(:)+A.G_CHP(:)+A.G_GB(:);
        P{1}=balance(t,series(A,{'G_buy','P_P2G_out'},24),demand,[C.gas;C.sng],...
            {'Gas supply','P2G','Demand'},'Gas input (kW)',C);
    case 7
        P{1}=panel('steps',hours,series(A,{'P_WT','P_PV'},24),[C.wind;C.pv],...
            'Power (kW)',{'Wind','PV'});
    case 8
        % 分列显示功率与能量，横向同一设备，纵向同一时刻。避免共享双轴的误读。
        page.size=[14 10.8]; page.cols=2;
        names={'BES','HVAC','EV'}; colors=[C.bes;C.hvac;C.ev];
        for j=1:3
            f=names{j}; col=colors(j,:);
            Y=series(A,{['P_' f '_dis'],['P_' f '_ch']},24); Y(:,2)=-Y(:,2);
            P{2*j-1}=panel('stack',t,Y,[col;.60+.40*col],[f ' (kW)'],{});
            P{2*j}=panel('line',edges,A.(['E_' f])(:),col,[f ' (kWh)'],{});
        end
        page.key={'Discharge (+)','Charge (-)','Energy'};
        page.keyColors=[.28 .33 .38;.74 .76 .79;.18 .21 .25]; page.keyKinds='bbl';
    case 9
        page.size=S.pair;
        P{1}=panel('group',t,series(A,{'E_CO2_raw','E_CCS','E_CO2_net'},24)/1000,...
            [C.raw;C.cap;C.delta],'Hourly mass (t)',{'Gross','Captured','Net'});
        P{2}=panel('line',edges,[0 0;cumsum(series(A,{'E_CO2_net','E_tilde_t'},24),1)]/1000,...
            [C.delta;C.da],'Cumulative mass (t)',{'Net emissions','Allowance'});
    case 10
        page.x='Cost component'; cost=@(v)[v.C_su v.C_CCS v.C_ct];
        P{1}=panel('group',1:4,[[cost(A.cost) 0];[cost(I.cost) I.cost.C_dev]]',daid,...
            'Cost (CNY)',key,{'Start/stop','CCS','Carbon','Deviation'});
    case 11
        page.cols=2; page.size=S.grid;
        metrics=[L.ID_total_cost(:) L.ID_total_emission(:)/1000 L.ID_peak_grid_buy(:)];
        metrics=metrics(idx,:)-metrics(idx(1),:);
        y=[metrics(:,1:2) sum(throughput,2)/1000 metrics(:,3)];
        labs={'Cost change (CNY)','Emissions change (t)','Throughput (MWh)','Peak change (kW)'};
        for j=1:4
            P{j}=panel('values',1:4,y(:,j),C.cases,labs{j},{},tags);
        end
        page.x='';
    case 12
        P{1}=panel('stack',1:4,throughput/1000,[C.bes;C.hvac;C.ev],...
            'Throughput (MWh)',{'BES','HVAC','EV'},tags);
    case 13
        y=[[M.ID_raw_emission];[M.ID_CCS_capture];[M.ID_P2G_CO2_use];[M.ID_net_emission]]'/scale;
        P{1}=panel('group',1:4,y,[C.raw;C.cap;C.p2g;C.delta],...
            'Carbon dioxide (t)',{'Gross','Captured','P2G use','Net'},tags);
    case 14
        y=[[M.ID_buy_cost];[M.ID_om_cost];[M.ID_start_cost];[M.ID_curtail_cost];...
            [M.ID_CCS_cost];[M.ID_carbon_cost];[M.ID_deviation_cost];-[M.ID_sell_revenue]]';
        P{1}=panel('stack',1:4,y,C.costs,'Cost (thousand CNY)',...
            {'Purchases','O&M','Start/stop','Curtailment','CCS','Carbon','Deviation','Sales'},tags);
        page.size=[11 6.8];
    case 15
        page.x=''; page.size=[11 6];
        P{1}=panel('values',1:4,D.low.contrib(:)/scale,C.cases,'Avoided emissions (t)',{},...
            {'Trading','CCS-P2G','Interaction','Total'});
    case 16
        page.size=S.pair; page.key=key; page.keyKinds='ld'; page.keyColors=daid;
        for j=1:2
            f={'P_WT','P_PV'}; names={'Wind (kW)','PV (kW)'};
            P{j}=panel('steps',ti,[repelem(A.(f{j})(:),k),I.(f{j})(:)],daid,names{j},{});
        end
    case 17
        page.cols=2; page.size=S.grid; page.key=[key {'Hourly ID - DA'}];
        page.keyKinds='ldb'; page.keyColors=[daid;C.delta];
        for j=1:2
            f={'P_buy','G_buy'}; a=A.(f{j})(:); b=I.(f{j})(:);
            names={'Grid import (kW)','Gas import (kW)'};
            P{j}=panel('steps',ti,[repelem(a,k),b],daid,names{j},{});
            P{j+2}=panel('group',t,mean(reshape(b,k,24),1)'-a,C.delta,'Deviation (kW)',{});
        end
    case 18
        page.size=S.triple; page.key=key; page.keyKinds='ld'; page.keyColors=daid;
        for j=1:3
            f={'E_BES','E_HVAC','E_EV'}; lab={'BES','HVAC','EV'};
            P{j}=panel('line',edges,A.(f{j})(:),C.da,[lab{j} ' (kWh)'],{});
            % 日前 25 个边界点和日内 97 个边界点分别画，保留原始采样。
            P{j}.second=struct('x',[ti;24],'y',I.(f{j})(:),'color',C.id);
        end
    case 19
        page.size=S.pair; page.key=key; page.keyKinds='ld'; page.keyColors=daid;
        qd=A.E_tilde_t(:); qi=I.E_q_t_executed(:);
        P{1}=panel('steps',hours,[qd sum(reshape(qi,k,24),1)']/1000,daid,'Hourly quota (t)',{});
        P{2}=panel('line',edges,[0;cumsum(A.E_CO2_net(:)-qd)]/1000,C.da,'Cumulative gap (t)',{});
        P{2}.second=struct('x',[ti;24],'y',[0;cumsum(I.E_t(:)-qi)]/1000,'color',C.id);
    case 20
        page.size=S.wide; page.cols=2; page.x='';
        % E_* 为每时段质量，P_* 和 G_buy 为平均功率，时间只乘一次。
        y=[sum(A.E_CO2_net) A.E_q sum(A.E_CCS);sum(I.E_t) I.E_q sum(I.E_CCS)]/1000;
        P{1}=panel('group',1:2,y,[C.delta;C.da;C.cap],'Carbon dioxide (t)',...
            {'Net','Quota','CCS'},{'DA','ID'});
        keys={'P_buy','G_buy','P_P2G_in'};
        y=[sum(series(A,keys,24),1);dt*sum(series(I,keys,n),1)]/1000;
        P{2}=panel('group',1:2,y,[C.buy;C.gas;C.p2g],'Energy (MWh)',...
            {'Grid','Gas','P2G'},{'DA','ID'});
    otherwise
        [page,P]=sensitivity(id,D,S,page);
end
for j=1:numel(P)
    if isfield(P{j},'second')
        b=P{j}.second;
        assert(numel(b.x)==numel(b.y) && all(isfinite(b.y)),'Invalid state history');
    end
end
page.panels=P;
end

function y=series(s,keys,n)
y=zeros(n,numel(keys));
for j=1:numel(keys), y(:,j)=reshape(s.(keys{j}),n,1); end
end

function p=balance(t,y,load,colors,labels,ylab,C)
p=panel('balance',t,[y load],[colors;C.ink],ylab,labels);
end

function p=panel(kind,x,y,colors,label,legend,tags)
if nargin<7, tags={}; end
assert(~isempty(y) && all(isfinite(y(:))) && all(isfinite(x(:))) && all(diff(x(:))>0),...
    'Missing, invalid or unordered chart data');
assert(size(y,1)==numel(x) || strcmp(kind,'matrix'));
p=struct('kind',kind,'x',x(:),'y',y,'colors',colors,'label',label,...
    'legend',{legend},'tags',{tags});
end

function [page,P]=sensitivity(id,D,S,page)
C=S.C; page.size=S.pair; P={};
if id>=26
    s=D.quota; r=s.G; f=s.fs(:); q=s.qs(:);
    assert(all([r.ok]) && numel(r)==numel(f)*numel(q),'Incomplete quota grid');
    z=nan(numel(f),numel(q)); cost=z; net=z;
    for j=1:numel(r)
        a=find(abs(f-r(j).f)<1e-8); b=find(abs(q-r(j).q)<1e-8);
        assert(isscalar(a) && isscalar(b) && isnan(z(a,b)),'Duplicate or unknown grid point');
        z(a,b)=r(j).ccs/1000; cost(a,b)=r(j).cost; net(a,b)=r(j).co2/1000;
    end
    page.x='Allowance factor';
    if id==26
        page.size=S.heatmap;
        P{1}=panel('matrix',q,z,[],'Carbon price factor',{},f);
        return
    end
    a=find(abs(f-1)<1e-8); assert(isscalar(a),'Missing reference price');
    x=q; cost=cost(a,:)'; net=net(a,:)';
else
    if ismember(id,[23 24])
        r=D.discount.R; x=[r.d]'; page.x='Reward discount factor';
    else
        r=D.price.R; x=[r.f]'; page.x='Carbon price factor';
    end
    assert(all([r.ok]),'Incomplete sensitivity scan. Check failed points before drawing.');
    cost=[r.cost]'; net=[r.co2]'/1000; ccs=[r.ccs]'/1000; ct=[r.cct]';
end
if id==25
    page.key={'Computed','Piecewise fit'}; page.keyColors=[C.ink;C.ink]; page.keyKinds='ol';
    P{1}=panel('fit',x,[net piecewise(x,net)],C.delta,'Net emissions (t)',{});
    P{2}=panel('fit',x,[ccs piecewise(x,ccs)],C.cap,'Captured mass (t)',{});
elseif ismember(id,[22 24])
    P{1}=panel('points',x,ccs,C.cap,'Captured mass (t)',{});
    P{2}=panel('points',x,ct,C.p2g,'Trading cost (CNY)',{});
else
    P{1}=panel('points',x,cost,C.da,'Cost (CNY)',{});
    P{2}=panel('points',x,net,C.delta,'Net emissions (t)',{});
end
end

function fit=piecewise(x,y)
% 连续分段线性最小二乘。每侧至少 3 个点，不把拟合折点当作推荐运行区间。
assert(numel(x)>=5 && all(isfinite([x;y])) && all(diff(x)>0));
best=inf;
for j=3:numel(x)-2
    X=[ones(size(x)) x max(0,x-x(j))]; pred=X*(X\y);
    err=sum((y-pred).^2);
    if err<best, best=err; fit=pred; end
end
end
