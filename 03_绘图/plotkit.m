function plotkit(page,S,base)
%PLOTKIT 共享渲染器。用最终印刷尺寸布置绘图区、图例和字级，不再修改 ylim 给图例腾位置。
W=page.size(1)*72/2.54; H=page.size(2)*72/2.54;
fig=figure('Visible','off','Color','w','Units','points','Position',[40 40 W H],...
    'PaperUnits','centimeters','PaperSize',page.size,'PaperPosition',[0 0 page.size],...
    'PaperPositionMode','manual','InvertHardcopy','off');
cleanup=onCleanup(@()close(fig));
oct=exist('OCTAVE_VERSION','builtin')~=0;
tick=.012;
if oct
    % Octave 9 的 gnuplot SVG 终端按像素处理字号；物理尺寸由 viewBox 恢复。
    scale=15.22/page.size(1);
    S.tick=S.tick*scale; S.label=S.label*scale;
    S.legend=S.legend*scale; S.note=S.note*scale;
    tick=.004;
end
P=page.panels; cols=page.cols; rows=numel(P)/cols;
assert(rows==fix(rows) && rows>0);
% 图例有自己的独立行。所有同列坐标轴使用相同的起点和宽度。
header=3;
if ~isempty(page.key)
    header=header+key_strip(fig,[2 H-header W-4],page.key,page.keyKinds,page.keyColors,S);
end
bottom=31; if isempty(page.x), bottom=20; end
left=43; right=11; gapX=54; gapY=12;
if isempty(page.x), gapY=25; end
if strcmp(P{1}.kind,'matrix')
    header=header+key_strip(fig,[2 H-header W-4],{'Captured carbon dioxide (t)'},' ',[0 0 0],S);
end
aw=(W-left-right-(cols-1)*gapX)/cols;
bands=zeros(1,rows);
for i=1:numel(P)
    r=ceil(i/cols); p=P{i};
    if ~isempty(p.legend)
        kinds=repmat('b',1,numel(p.legend));
        if strcmp(p.kind,'balance'), kinds(end)='m';
        elseif strcmp(p.kind,'line'), kinds='ld';
        elseif strcmp(p.kind,'steps'), kinds='ll'; end
        span=W/cols-5;
        bands(r)=max(bands(r),numel(key_rows(p.legend,span))*12+2);
        P{i}.legendKinds=kinds;
    end
end
ah=(H-header-5-bottom-sum(bands)-(rows-1)*gapY)/rows;
assert(ah>35 && aw>108,'Enlarge page rather than shrinking text');
for i=1:numel(P)
    r=ceil(i/cols); c=mod(i-1,cols); p=P{i};
    top=H-header-(r-1)*(ah+gapY)-sum(bands(1:r-1));
    if ~isempty(p.legend)
        key_strip(fig,[2+c*W/cols top W/cols-5],p.legend,p.legendKinds,p.colors,S);
    end
    pos=[left+c*(aw+gapX) top-bands(r)-5-ah aw ah];
    ax=axes('Parent',fig,'Units','points','Position',pos,'Color','w',...
        'FontName',S.font,'FontUnits','points','FontSize',S.tick,'LineWidth',S.axis,...
        'XColor',S.C.ink,'YColor',S.C.ink,'Box','on','TickDir','in','TickLength',[tick tick],...
        'XGrid','off','YGrid','off','Layer','top');
    hold(ax,'on');
    paint(ax,p,S);
    if numel(P)>1 && (cols>1 || ismember(p.kind,{'points','fit'}))
        lab=['(' char('a'+i-1) ') ' p.label];
    else
        lab=p.label;
    end
    ylabel(ax,lab,'FontName',S.font,'FontSize',S.label,'FontWeight','normal','Interpreter','none');
    if r==rows && ~isempty(page.x)
        xlabel(ax,page.x,'FontName',S.font,'FontSize',S.label,'FontWeight','normal','Interpreter','none');
    elseif ~isempty(page.x)
        set(ax,'XTickLabel',[]);
    end
    set(ax,'Position',pos);
end
drawnow;
export_page(fig,base,page.size,S.dpi,oct);
end

function paint(ax,p,S)
x=p.x; y=p.y; y(abs(y)<1e-8)=0; cl=p.colors; n=size(y,2);
if strcmp(p.kind,'matrix')
    heatmap_cells(ax,p,S); return
end
cat=~isempty(p.tags);
time=any(strcmp(p.kind,{'steps','line','balance','group','stack'})) && ~cat;
if time
    xl=[0 24]; ticks=0:4:24;
    if get_width(ax)<180, ticks=0:6:24; end
elseif cat
    xl=[.45 numel(x)+.55]; ticks=x;
else
    pad=.035*(x(end)-x(1)); xl=[x(1)-pad x(end)+pad];
    stride=ceil(numel(x)/7); ticks=x(1:stride:end);
    if numel(x)==20 && abs(x(end)-2)<1e-6, ticks=[.1 .5 1 1.5 2]; end
end
switch p.kind
    case {'steps','line','points','fit'}
        raw=y(:);
        if isfield(p,'second'), raw=[raw;p.second.y]; end
        [yl,yt]=limits(raw,false,false);
        if strcmp(p.kind,'fit')
            plot(ax,x,y(:,2),'-','LineWidth',S.lw,'Color',cl);
            dots(ax,x,y(:,1),cl,S);
        else
            styles={'-','--'};
            if strcmp(p.kind,'steps') && ~isempty(p.legend), styles{2}='-'; end
            for j=1:n
                if strcmp(p.kind,'steps')
                    [xx,yy]=stairs([x;24],[y(:,j);y(end,j)]);
                else
                    xx=x; yy=y(:,j);
                end
                plot(ax,xx,yy,styles{j},'LineWidth',S.lw,'Color',cl(j,:));
                if strcmp(p.kind,'points'), dots(ax,x,y(:,j),cl(j,:),S); end
            end
            if isfield(p,'second')
                a=p.second;
                plot(ax,a.x,a.y,'--','LineWidth',S.lw,'Color',a.color);
                ix=5:4:numel(x)-1; dots(ax,x(ix),y(ix),cl,S);
            end
        end
    case {'balance','group','stack','values'}
        stacked=ismember(p.kind,{'balance','stack'});
        m=n-double(strcmp(p.kind,'balance')); vals=y(:,1:m);
        raw=[0; y(:)];
        if stacked, raw=[raw;sum(max(0,vals),2);sum(min(0,vals),2)]; end
        annotate=strcmp(p.kind,'values');
        [yl,yt]=limits(raw,true,annotate);
        if annotate
            for j=1:numel(x)
                blocks(ax,x(j),0,y(j),.55,cl(j,:));
                up=y(j)>=0;
                if y(j)==0 && yl(2)==0, up=false; end
                y0=y(j)+(2*up-1)*diff(yl)*.085;
                text(ax,x(j),y0,short_number(y(j)),'HorizontalAlignment','center',...
                    'FontName',S.font,'FontSize',S.note,'Color',S.C.ink);
            end
        elseif stacked
            above=zeros(size(x)); below=above;
            for j=1:m
                yy=vals(:,j); origin=above; origin(yy<0)=below(yy<0);
                blocks(ax,x,origin,origin+yy,.80,cl(j,:));
                above=above+max(0,yy); below=below+min(0,yy);
            end
        else
            for j=1:m
                blocks(ax,x+.8*(j-(m+1)/2)/m,zeros(size(x)),y(:,j),.74/m,cl(j,:));
            end
        end
        if strcmp(p.kind,'balance')
            plot(ax,x,y(:,end),'-','Color',S.C.ink,'LineWidth',S.primary);
            ix=1:2:numel(x); dots(ax,x(ix),y(ix,end),S.C.ink,S);
        end
    otherwise, error('ch3:kind','Unknown chart kind %s',p.kind);
end
if yl(1)<0 && yl(2)>0 && any(strcmp(p.kind,{'values','stack','group'}))
    plot(ax,xl,[0 0],'-','LineWidth',S.axis,'Color',S.C.ink);
end
set(ax,'XLim',xl,'XTick',ticks,'YLim',yl,'YTick',yt,'YTickLabel',number_labels(yt));
if cat
    set(ax,'XTickLabel',p.tags);
else
    set(ax,'XTickLabel',number_labels(ticks));
end
end

function w=get_width(ax)
pos=get(ax,'position'); w=pos(3);
end

function dots(ax,x,y,c,S)
plot(ax,x,y,'o','Color',c,'MarkerFaceColor','white','LineWidth',1,'MarkerSize',S.ms);
end

function blocks(ax,x,y0,y1,width,color)
use=(y0~=y1); x=x(use)'; y0=y0(use)'; y1=y1(use)';
if isempty(x), return; end
lo=x-width/2; hi=x+width/2;
patch('Parent',ax,'XData',[lo;hi;hi;lo],'YData',[y0;y0;y1;y1],'FaceColor',color,'EdgeColor','none');
end

function [lim,tick]=limits(data,bar,labels)
lo=min(data); hi=max(data); span=hi-lo;
if span<1e-8*max(1,abs(hi))
    if abs(hi)<1e-8
        lim=[-.08 1]; tick=[0 .25 .5 .75 1]; return
    else, lo=lo-.05*abs(hi); hi=hi+.05*abs(hi); end
end
space=(hi-lo)*(.07+.12*labels);
if ~bar || lo<0, lo=lo-space; end
if ~bar || hi>0, hi=hi+space; end
step=(hi-lo)/4;
sizes=10^floor(log10(step))*[1 1.5 2 2.5 3 4 5 6 8 10];
step=sizes(find(sizes>=step,1)); tick=(ceil(lo/step):floor(hi/step))*step;
lim=[lo hi];
end

function t=number_labels(x)
x(x==0)=0;
t=arrayfun(@(v)sprintf('%.8g',v),x,'UniformOutput',false);
end

function t=short_number(y)
if abs(y)>=100, t=sprintf('%.0f',y); else, t=sprintf('%.3g',y); end
end

function heatmap_cells(ax,p,S)
z=p.y; z(abs(z)<1e-8)=0;
nr=size(z,1); nc=size(z,2);
range=max(z(:))-min(z(:)); scale=max(range,1e-10);
for i=1:nr
    for j=1:nc
        w=(z(i,j)-min(z(:)))/scale;
        col=[.94 .96 .98]*(1-w)+[.09 .28 .52]*w;
        blocks(ax,j,i-.483,i+.483,.978,col);
        ink=S.C.ink; if w>.55, ink=[1 1 1]; end
        text(ax,j,i,sprintf('%.3f',z(i,j)),'Color',ink,'HorizontalAlignment','center',...
            'FontName',S.font,'FontSize',S.note);
    end
end
set(ax,'XLim',[.5 nc+.5],'YLim',[.5 nr+.5],'XTick',1:nc,'YTick',1:nr,...
    'XTickLabel',number_labels(p.x),'YTickLabel',number_labels(p.tags),'TickLength',[0 0]);
end

function rows=key_rows(labels,span)
% 按单词实际长度估算图例行宽，避免等宽表格浪费横向空间。
w=cellfun(@(s)26+4.25*numel(s),labels);
% 多行图例优先均衡排列，例如七项排成四加三。
for nrows=1:numel(w)
    cuts=ceil((0:nrows)*numel(w)/nrows);
    rows=cell(1,nrows); ok=true;
    for j=1:nrows
        rows{j}=cuts(j)+1:cuts(j+1);
        if sum(w(rows{j}))>span, ok=false; break; end
    end
    if ok, return; end
end
error('ch3:key','Legend label too long for the final page width.');

end

function height=key_strip(fig,pos,labels,kinds,colors,S)
% 独立的图例轴保留可编辑线型和文字，放在数据框外。
rows=key_rows(labels,pos(3)); height=12*numel(rows)+2;
a=axes('Parent',fig,'Units','points','Position',[pos(1) pos(2)-height pos(3) height],...
    'Visible','off','XLim',[0 pos(3)],'YLim',[0 height],'Tag','ch3_key');
hold(a,'on');
for j=1:numel(rows)
    idx=rows{j}; widths=cellfun(@(s)26+4.25*numel(s),labels(idx));
    x=(pos(3)-sum(widths))/2+3; y=height-7-(j-1)*12;
    for k=1:numel(idx)
        i=idx(k); c=colors(i,:);
        switch kinds(i)
            case 'b', blocks(a,x+6,y-2.8,y+2.8,11,c);
            case {'l','d','m'}
                style='-'; if kinds(i)=='d', style='--'; end
                plot(a,[x x+13],[y y],style,'Color',c,'LineWidth',S.lw);
                if kinds(i)=='m', dots(a,x+6.5,y,c,S); end
            case 'o', dots(a,x+6.5,y,c,S);
        end
        text(a,x+16,y,labels{i},'FontName',S.font,'FontSize',S.legend,'Color',S.C.ink,...
            'Interpreter','none','VerticalAlignment','middle','HorizontalAlignment','left');
        x=x+widths(k);
    end
end
end

function export_page(fig,base,cm,dpi,oct)
if ~oct
    % 固定 PaperSize 保留版心，避免裁边再次缩放。导出错误交给调用者。
    savefig(fig,[base '.fig']);
    print(fig,[base '.pdf'],'-dpdf','-painters');
    print(fig,[base '.png'],'-dpng',sprintf('-r%d',dpi));
    if ispc, print(fig,[base '.emf'],'-dmeta','-painters'); end
else
    % 无头校验使用 gnuplot SVG 和 Inkscape。只向 shell 传内部生成的安全文件名。
    [folder,name]=fileparts(base);
    assert(~isempty(regexp(name,'^Fig3-[0-9]+$','once')));
    orig=pwd; guard=onCleanup(@()cd(orig)); cd(folder);
    svg=[name '.svg']; sz=round(cm*72/2.54);
    print(fig,svg,'-dsvg',sprintf('-S%d,%d',sz));
    str=fileread(svg);
    % gnuplot 的默认虚线段比小时均值阶梯还长，按 pt 缩短。
    str=regexprep(str,'stroke-dasharray=''[0-9.]+,[0-9.]+''','stroke-dasharray=''4.0,2.0''');
    str=regexprep(str,'<svg\s+',sprintf('<svg width="%.3fcm" height="%.3fcm" ',cm),'once');
    fid=fopen(svg,'w'); assert(fid>=0); fprintf(fid,'%s',str); fclose(fid);
    for ext={'pdf','png'}
        cmd=sprintf('inkscape %s --export-area-page --export-background=white --export-dpi=%d -o %s.%s',svg,dpi,name,ext{1});
        [status,msg]=system(cmd);
        if status~=0, error('ch3:export','Cannot convert SVG with Inkscape. %s',msg); end
    end
end
end
