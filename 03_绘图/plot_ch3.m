function manifest = plot_ch3(ids, dataDir, outDir)
%PLOT_CH3  plot_ch3([4 8 17 18])。可从独立的归档结果目录重画。
root=fileparts(fileparts(mfilename('fullpath')));
if nargin<2 || isempty(dataDir), dataDir=fullfile(root,'04_结果'); end
if nargin<3 || isempty(outDir), outDir=fullfile(root,'05_图','第三章'); end
if nargin<1 || isempty(ids), ids=last_selection(dataDir); end
if isstring(ids) && isscalar(ids), ids=char(ids); end
if isequal(ids,'all'), ids=4:27; end
assert(isnumeric(ids) && isvector(ids) && all(ismember(ids,4:27)) && numel(ids)==numel(unique(ids)),...
    'Expected distinct figure IDs between 4 and 27');
ids=ids(:)';
if ~exist(outDir,'dir'), mkdir(outDir); end
S=thesis_style(); names=ch3_titles();
if ~exist('OCTAVE_VERSION','builtin') && ~any(strcmpi(listfonts,S.font))
    warning('ch3:font','%s unavailable. Check the substitute font before submitting.',S.font);
end
D=load_ch3_results(dataDir,ids);
% 所有请求的数据先校验，确保缺失字段不会被静默画成零。
specs=cell(1,numel(ids));
for j=1:numel(ids)
    specs{j}=ch3_panels(ids(j),D,S);
end
manifest=cell(numel(ids),6);
for j=1:numel(ids)
    id=ids(j); page=specs{j}; base=sprintf('Fig3-%02d',id);
    plotkit(page,S,fullfile(outDir,base));
    manifest(j,:)={id,base,page.size(1),page.size(2),names{id-3,1},names{id-3,2}};
    fprintf('Fig 3-%d   %.1f x %.1f cm   %s\n',id,page.size(1),page.size(2),names{id-3,1});
end
if isfield(D,'source344')
    info=fullfile(dataDir,'ch3_sec44_frozen','data_manifest.json');
    if strcmp(D.source344,'ch3_sec44_frozen/S0_S3.csv') && exist(info,'file')
        copyfile(info,fullfile(outDir,'figure_data_source_3.4.4.json'));
    end
    write_text(fullfile(outDir,'source_3.4.4.txt'),D.source344);
end
% 只列出本次成功导出的图，防止旧文件进入新文档。
lines={'id	file	width_cm	height_cm	zh	en'};
for j=1:size(manifest,1)
    lines{end+1}=sprintf('%d\t%s\t%.2f\t%.2f\t%s\t%s',manifest{j,:}); %#ok<AGROW>
end
write_text(fullfile(outDir,'captions.tsv'),strjoin(lines,sprintf('\n')));
end

function write_text(path,s)
fid=fopen(path,'w','n','UTF-8'); assert(fid>=0,'Cannot write %s',path);
clean=onCleanup(@()fclose(fid));
fprintf(fid,'%s\n',s);
end

function ids=last_selection(dataDir)
ids=4:27;
f=fullfile(dataDir,'last_task.txt');
if ~exist(f,'file'), return; end
switch strtrim(fileread(f))
    case 'day_ahead', ids=4:9;
    case 'ges', ids=11:12;
    case 'lowcarbon', ids=13:15;
    case 'rolling', ids=[10 16:20];
    case 'sensitivity', ids=21:27;
    case 'all', ids=4:27;
    otherwise, error('ch3:selection','Select a chapter 3 task or call plot_ch3 with figure IDs.');
end
end
