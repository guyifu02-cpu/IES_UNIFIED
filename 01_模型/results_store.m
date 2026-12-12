classdef results_store
%RESULTS_STORE  统一结果读写：每个实验一个文件夹，latest.mat 永远指向最近一次结果。
%
%   用法：
%     results_store.save('day_ahead', R)          % 保存一次实验结果
%     R = results_store.load('day_ahead')         % 读取最近一次结果
%     results_store.save_table('ges_ablation', T) % 保存汇总表
%     T = results_store.load_table('ges_ablation')
%
%   目录：<项目根>\04_结果\<实验名>\
%          <时间戳>.mat + latest.mat            —— 完整结果
%          latest_table.mat / latest_table.csv  —— 汇总表

    methods (Static)
        function root = root()
            root = fileparts(fileparts(mfilename('fullpath')));
        end

        function outDir = folder(expName)
            outDir = fullfile(results_store.root(), '04_结果', expName);
            if ~exist(outDir, 'dir'), mkdir(outDir); end
        end

        function s = stamp()
            s = char(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
        end

        function outFile = save(expName, results)
            outDir = results_store.folder(expName);
            outFile = fullfile(outDir, [results_store.stamp() '.mat']);
            save(outFile, 'results');
            copyfile(outFile, fullfile(outDir, 'latest.mat'));
        end

        function results = load(expName)
            f = fullfile(results_store.folder(expName), 'latest.mat');
            if ~exist(f, 'file')
                error('results_store:missing', '缺少结果 %s，请先运行对应算例', expName);
            end
            S = load(f);
            results = S.results;
        end

        function save_table(expName, T)
            outDir = results_store.folder(expName);
            Tvar = T; %#ok<NASGU>
            save(fullfile(outDir, 'latest_table.mat'), 'Tvar');
            writetable(T, fullfile(outDir, 'latest_table.csv'), 'Encoding', 'UTF-8');
        end

        function T = load_table(expName)
            f = fullfile(results_store.folder(expName), 'latest_table.mat');
            if ~exist(f, 'file')
                error('results_store:missing', '缺少汇总表 %s，请先运行对应算例', expName);
            end
            S = load(f);
            T = S.Tvar;
        end
    end
end
