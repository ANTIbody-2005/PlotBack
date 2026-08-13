function [polygons_struct, file_names] = LoadJsonPolygon(json_dir_path, file_name_pattern)

% LoadJsonPolygon - 处理来自 jsondecode 的 3D 矩阵输出


    % --- 1. 查找文件 ---
    full_pattern = fullfile(json_dir_path, file_name_pattern);
    file_list = dir(full_pattern);
    
    if isempty(file_list)
        warning('LoadJsonPolygon: 在 "%s" 中未找到匹配 "%s" 的文件。', json_dir_path, file_name_pattern);
        polygons_struct = [];
        file_names = {};
        return;
    end
    
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);
    
    target_file = file_list(1);
    file_names = {target_file.name};
    file_path = fullfile(target_file.folder, target_file.name);
    
    fprintf('    正在读取 JSON: %s ...\n', target_file.name);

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
    
    % --- 3. 解析数据结构 ---
    raw_fields = fieldnames(data_raw);
    valid_layers = {};
    
    fprintf('    JSON 包含 %d 个字段，正在解析 Z 层级...\n', length(raw_fields));
    
    total_polys_found = 0;
    
    for i = 1:length(raw_fields)
        field_key = raw_fields{i};
        
        % === Z 轴解析 (v4 逻辑) ===
        tokens = regexp(field_key, '(\d+)', 'match');
        num_tokens = length(tokens);
        
        z_start_str = '';
        z_end_str = '';

        if num_tokens == 4
            z_start_str = [tokens{1} '.' tokens{2}];
            z_end_str   = [tokens{3} '.' tokens{4}];
        elseif num_tokens == 2
            z_start_str = tokens{1};
            z_end_str   = tokens{2};
        elseif num_tokens == 3
            if length(tokens{1}) > length(tokens{2})
                 z_start_str = tokens{1};
                 z_end_str   = [tokens{2} '.' tokens{3}];
            else
                 z_start_str = [tokens{1} '.' tokens{2}];
                 z_end_str   = tokens{3};
            end
        else
            continue; 
        end
        
        z_start = str2double(z_start_str);
        z_end   = str2double(z_end_str);
        
        if isnan(z_start) || isnan(z_end)
            continue; 
        end
        
        % --- 3.2 提取多边形 ---
        layer_content = data_raw.(field_key);
        if ~isfield(layer_content, 'features') || isempty(layer_content.features)
            continue;
        end
        
        feats = layer_content.features;
        
        if iscell(feats)
            num_feats = length(feats);
        elseif isstruct(feats)
            num_feats = length(feats);
        else
             continue;
        end

        layer_coords = cell(num_feats, 1);
        valid_count = 0;
        
        for k = 1:num_feats
            try
                if iscell(feats)
                    geom = feats{k}.geometry;
                else
                    geom = feats(k).geometry;
                end
                
                if ~isfield(geom, 'coordinates') || isempty(geom.coordinates)
                    continue;
                end
                
                raw_pts = geom.coordinates;
                pts_mat = [];

                % === 核心修正 v8: 检查3D矩阵或Cell ===
                if isnumeric(raw_pts) && ndims(raw_pts) == 3
                    % 假设: [1 x N x 2] 矩阵
                    % (GeoJSON [[...]] 结构, 第1维是环, 第2维是点, 第3维是XY)
                    pts_mat = squeeze(raw_pts(1, :, :));
                    
                elseif iscell(raw_pts)
                    % 备用逻辑: 假设: {1x1} -> {Nx1} or {1xN} -> [1x2]
                    curr = raw_pts;
                    if iscell(curr) && ~isempty(curr) && iscell(curr{1})
                        curr = curr{1}; % 解包外环
                    end
                    
                    if iscell(curr) && ~isempty(curr) && isnumeric(curr{1})
                         pts_mat = cat(1, curr{:});
                    end
                end
                
                % === 维度检查 (v4 逻辑) ===
                if ~isempty(pts_mat) && isnumeric(pts_mat)
                    [dim1, dim2] = size(pts_mat);
                    
                    if dim2 == 2 && dim1 >= 3
                        % 正常: Nx2
                        valid_count = valid_count + 1;
                        layer_coords{valid_count} = double(pts_mat);
                    elseif dim1 == 2 && dim2 >= 3
                        % 转置: 2xN -> 转回 Nx2
                        valid_count = valid_count + 1;
                        layer_coords{valid_count} = double(pts_mat'); 
                    end
                end
                
            catch ME
                fprintf('    [DEBUG] 解析 Z 层 %s (Poly %d) 时出错: %s (已跳过)\n', field_key, k, ME.message);
            end
        end
        
        % 保存有效层
        if valid_count > 0
            layer_struct.z_start = z_start;
            layer_struct.z_end = z_end;
            layer_struct.coords = layer_coords(1:valid_count); 
            valid_layers{end+1} = layer_struct; %#ok<AGROW>
            total_polys_found = total_polys_found + valid_count;
        else
            fprintf('    [DEBUG] Z 层 %s (%.2f-%.2f) 已识别，但未能提取任何有效多边形 (valid_count=0)。\n', field_key, z_start, z_end);
        end
    end
    
    % 转换为结构体数组
    if isempty(valid_layers)
        polygons_struct = [];
        fprintf('    警告: 未识别到任何有效的 Z 层级 (0 Z layers)。\n');
    else
        polygons_struct = [valid_layers{:}];
        fprintf('    -> 成功识别 %d 个 Z 层级，共 %d 个多边形切片。\n', length(polygons_struct), total_polys_found);
    end
end