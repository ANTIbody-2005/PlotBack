function mask_4d = DrawPolygonMask(polygons_struct, ref_size, voxel_size)

% DrawPolygonMask - 根据多边形结构绘制4D掩码

    % --- 1. 初始化 ---
    img_h = ref_size(1);
    img_w = ref_size(2);
    img_z = ref_size(3);
    img_c = ref_size(4);
    
    % (V8 逻辑) 解析 Voxel Size
    if numel(voxel_size) == 1
        vox_y = voxel_size; vox_x = voxel_size; vox_z = voxel_size;
    elseif numel(voxel_size) == 3
        vox_y = voxel_size(1); % 假设 [Y, X, Z]
        vox_x = voxel_size(2);
        vox_z = voxel_size(3);
    else
        error('DrawPolygonMask: voxel_size 必须是 1x1 或 1x3 数组');
    end
    
    % 初始化 3D 逻辑矩阵 (Y, X, Z)
    mask_3d = false(img_h, img_w, img_z);
    
    if isempty(polygons_struct)
        mask_4d = zeros(ref_size, 'uint8');
        return;
    end
    
    fprintf('    [DrawPolygonMask] 开始绘制 (共 %d 个 Z 区间)...\n', length(polygons_struct));
    
    % === V9 调试: 计数器 ===
    total_polys_drawn = 0;
    total_slices_written = 0;
    
    % --- 2. 遍历 Z 层级 ---
    for i = 1:length(polygons_struct)
        layer = polygons_struct(i);
        
        % 2.1 计算 Z 轴索引范围 (V8 逻辑)
        z_start_idx = floor(layer.z_start / vox_z) + 1;
        z_end_idx   = floor(layer.z_end / vox_z) + 1;
        z_indices = z_start_idx : z_end_idx;
        z_indices = z_indices(z_indices >= 1 & z_indices <= img_z);
        
        if isempty(z_indices)
            continue; 
        end
        
        % 2.2 在 2D 平面上绘制该层所有多边形
        slice_mask = false(img_h, img_w);
        polys = layer.coords; % {cell}
        
        current_layer_polys_drawn = 0;
        
        for k = 1:length(polys)
            pts = polys{k}; % [Mx2] double: [x, y] in microns
            
            % === 核心修正 v9: 确保坐标鲁棒性 ===
            % 1. 确保是 double
            pts_d = double(pts);
            
            % 2. 确保闭合 (poly2mask 的要求)
            if ~isequal(pts_d(1, :), pts_d(end, :))
                pts_d(end+1, :) = pts_d(1, :);
            end
            
            % 3. 坐标转换 (V8 逻辑)
            px_x = pts_d(:, 1) / vox_x; % X (Cols)
            px_y = pts_d(:, 2) / vox_y; % Y (Rows)
            
            % 4. 栅格化 (V8 逻辑)
            filled_poly = poly2mask(px_x, px_y, img_h, img_w);
            
            if any(filled_poly(:))
                outline = bwperim(filled_poly, 8);
                slice_mask = slice_mask | outline;
                current_layer_polys_drawn = current_layer_polys_drawn + 1;
            end
        end
        
        % 2.3 复制到所有对应的 Z 切片 (V8 逻辑)
        if any(slice_mask(:))
            for z = z_indices
                mask_3d(:, :, z) = mask_3d(:, :, z) | slice_mask;
            end
            total_slices_written = total_slices_written + length(z_indices);
        end
        
        total_polys_drawn = total_polys_drawn + current_layer_polys_drawn;
    end
    
    % --- 3. 扩展为 4D 并转为 uint8 (V8 逻辑) ---
    mask_255 = uint8(mask_3d) * 255;
    mask_4d = repmat(mask_255, [1, 1, 1, img_c]);
    
    % % === V9 调试: 打印总结 ===
    % fprintf('    [DrawPolygonMask] 绘制总结:\n');
    % fprintf('    -> 成功绘制了 %d 个多边形轮廓。\n', total_polys_drawn);
    % fprintf('    -> 轮廓被写入 %d 个 2D 切片。\n', total_slices_written);
    
    if total_polys_drawn == 0
        fprintf('    [DrawPolygonMask] 警告: 没有绘制任何多边形。坐标可能超出边界或 poly2mask 失败。\n');
    end
    
end