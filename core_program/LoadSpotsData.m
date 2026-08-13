function [spots_table, file_names] = LoadSpotsData(spots_dir_path, file_name_pattern)

% LoadSpotsData - 读取并解析斑点CSV文件
%
% 语法:
%   [spots_table, file_names] = LoadSpotsData(spots_dir_path, file_name_pattern)
%
% 输入:
%   spots_dir_path    - CSV文件所在的文件夹路径
%   file_name_pattern - 文件名 (例如 'spots.csv', 如果输入通配符如 '*.csv'，只会读取第一个匹配的文件)
%
% 输出:
%   spots_table       - 包含斑点信息的 Table (x, y, z, intensity, channel 等)
%   file_names        - 包含单个被加载文件名的 Cell Array (长度为1)


    % --- 1. 查找文件 ---
    full_pattern = fullfile(spots_dir_path, file_name_pattern);
    file_list = dir(full_pattern);
    
    if isempty(file_list)
        warning('LoadSpotsData: 在 "%s" 中未找到匹配 "%s" 的文件。', spots_dir_path, file_name_pattern);
        spots_table = [];
        file_names = {};
        return;
    end
    
    % 按文件名排序
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);

    % 如果有多个文件，只取第一个
    if length(file_list) > 1
        warning('LoadSpotsData: 找到 %d 个匹配文件，仅读取第一个: %s', length(file_list), file_list(1).name);
        file_list = file_list(1);
    end
    
    file_names = {file_list(1).name}; % 记录文件名 (长度为1)
    file_path = fullfile(file_list(1).folder, file_list(1).name);
    
    % --- 2. 读取并解析 CSV ---
    try
        opts = detectImportOptions(file_path);
        
        % 优化读取，只读取需要的列
        orig_vars = opts.VariableNames;
        
        var_names_lower = lower(orig_vars);
        cols_to_keep = {'x', 'y', 'z', 'intensity', 'channel', 'probability'};
        idx_to_keep = ismember(var_names_lower, cols_to_keep);
        
        % 按照原始变量名设置选择列
        opts.SelectedVariableNames = orig_vars(idx_to_keep);
        spots_table = readtable(file_path, opts);
        
        % 读取后再统一转为小写
        spots_table.Properties.VariableNames = lower(spots_table.Properties.VariableNames);
        
    catch ME
        warning('LoadSpotsData: 无法加载CSV文件 "%s". 错误: %s', file_names{1}, ME.message);
        spots_table = [];
        return;
    end
    
    % --- 3. 数据验证与处理 ---
    
    % 验证必需的列是否存在
    required_cols = {'x', 'y', 'z'};
    if ~all(ismember(required_cols, spots_table.Properties.VariableNames))
        warning('LoadSpotsData: 文件 "%s" 缺少必需的 x, y, z 列。', file_names{1});
        spots_table = [];
        return;
    end
    
    % 将坐标合并为一列并四舍五入 (便于后续绘图索引)
    spots_table.coords = round(table2array(spots_table(:, required_cols)));
    
    % 解析通道信息 (例如，'ch00' -> 1, 'ch01' -> 2)
    if ismember('channel', spots_table.Properties.VariableNames)
        if iscell(spots_table.channel) % 如果是 'ch00' 这种字符串
            % 从字符串中提取数字并加1（因为通道通常从0开始）
            spots_table.channel = cellfun(@(s) sscanf(s, 'ch%d') + 1, spots_table.channel);
        end
    else
        % 如果没有channel列，默认所有点都属于通道1
        spots_table.channel = ones(height(spots_table), 1);
    end
    
end