function [polygons_struct, file_names] = LoadJsonPolygon(json_dir_path, file_name_pattern)
% LoadJsonPolygon - 读取 2D 细胞分割 JSON 数据 (按 cell_id 组织)
%
% 输入 JSON 格式示例:
% {"189": [[x1,y1], [x2,y2], ...], "35": [[...]]}
%
% 输出 polygons_struct 结构:
%   - cell_id: double (例如 189)
%   - coords:  double (N x 2 矩阵, [X, Y])

    % --- 1. 查找文件 (保持原逻辑) ---
    full_pattern = fullfile(json_dir_path, file_name_pattern);
    file_list = dir(full_pattern);
    
    if isempty(file_list)
        warning('LoadJsonPolygon: 在 "%s" 中未找到匹配 "%s" 的文件。', json_dir_path, file_name_pattern);
        polygons_struct = [];
        file_names = {};
        return;
    end
    
    % 按文件名排序并取第一个
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);
    
    target_file = file_list(1);
    file_names = {target_file.name};
    file_path = fullfile(target_file.folder, target_file.name);

    % --- 2. 读取与解码 JSON ---
    try
        fid = fopen(file_path); 
        raw_char = fread(fid, inf, '*char')'; 
        fclose(fid); 
        data_raw = jsondecode(raw_char);
    catch ME
        warning('LoadJsonPolygon: JSON 解析失败: %s', ME.message);
        polygons_struct = [];
        return;
    end
    
    % --- 3. 解析数据结构 (针对 2D cell_id -> coords) ---
    raw_fields = fieldnames(data_raw);
    num_cells = length(raw_fields);
    
    % 预分配结构体数组以提高速度
    % cell_id 存为 double 方便计算，coords 存为 Nx2 double
    polygons_struct = struct('cell_id', cell(num_cells, 1), 'coords', cell(num_cells, 1));
    
    valid_count = 0;
    
    for i = 1:num_cells
        field_key = raw_fields{i};
        
        % === A. 解析 Cell ID ===
        % MATLAB jsondecode 会将 "189" 变为 "x189"，需要处理
        id_str = field_key;
        if startsWith(id_str, 'x')
            id_str = id_str(2:end); % 去掉开头的 'x'
        end
        % 尝试将 ID 转为数字，如果包含 '_' (如 "189_1") 可能需要特殊处理，此处假设为纯数字
        cell_id_val = str2double(id_str);
        
        % 如果转换失败（例如 key 是非数字字符串），保留 NaN 或原始哈希
        if isnan(cell_id_val)
            % 如果你需要支持非数字ID，可以在这里修改逻辑，或者仅打印警告
            % fprintf('    [警告] 无法解析 ID: %s\n', field_key);
        end

        % === B. 提取坐标矩阵 ===
        raw_coords = data_raw.(field_key);
        
        % 确保数据是 double 类型
        if ~isa(raw_coords, 'double')
            try
                % 处理可能是 cell 类型的偶发情况
                if iscell(raw_coords)
                    raw_coords = cell2mat(raw_coords);
                else
                    raw_coords = double(raw_coords);
                end
            catch
                continue; % 格式无法转换，跳过
            end
        end
        
        % 检查维度并修正为 N x 2
        [d1, d2] = size(raw_coords);
        final_coords = [];
        
        if d2 == 2 && d1 >= 3
            % 已经是 Nx2 (正常情况)
            final_coords = raw_coords;
        elseif d1 == 2 && d2 >= 3
            % 是 2xN (转置情况)
            final_coords = raw_coords';
        end
        
        % === C. 存入结果 ===
        if ~isempty(final_coords)
            valid_count = valid_count + 1;
            polygons_struct(valid_count).cell_id = cell_id_val;
            polygons_struct(valid_count).coords = final_coords;
        end
    end
    
    % --- 4. 清理与排序 ---
    % 截断未使用的预分配空间
    polygons_struct = polygons_struct(1:valid_count);
    
    % 为了绘图方便，通常按 ID 大小排序
    if ~isempty(polygons_struct)
        all_ids = [polygons_struct.cell_id];
        [~, sort_idx] = sort(all_ids);
        polygons_struct = polygons_struct(sort_idx);
    end
end