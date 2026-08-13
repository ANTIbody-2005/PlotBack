function spots_plot_4D = DrawMarkers3D(spots_table, ref_size, marker_size, marker_intensity)

% DrawMarkers3D - 在4D空间中基于Table信息绘制十字标记 (矢量化)
%
% 语法:
%   spots_plot_4D = DrawMarkers3D(spots_table, ref_size, marker_size, marker_intensity)
%
% 输入:
%   spots_table      - 包含斑点信息的 Table。必须包含 'coords' (Nx3)。
%                      可选列: 'channel' (若无则默认为Ch1)。
%   ref_size         - 目标 4D 矩阵的尺寸 [Height, Width, Z, Channels]。
%   marker_size      - 标记十字的半径 (整数)。
%   marker_intensity - 标记的固定强度值 (数值)。
%
% 输出:
%   spots_plot_4D    - 绘制了斑点的 4D uint8 矩阵。

    % --- 1. 初始化 ---
    img_h = ref_size(1);
    img_w = ref_size(2);
    img_z = ref_size(3);
    img_c = ref_size(4); % 数据通道数
    
    % 初始化全零 4D 矩阵 (uint8)
    spots_plot_4D = zeros(ref_size, 'uint8');
    
    if isempty(spots_table)
        return;
    end
    
    % --- 2. 提取与预处理数据 ---
    coords = spots_table.coords; % [N x 3] -> (x, y, z)
    
    % 处理固定强度值 (Clamp to 0-255)
    if marker_intensity > 255
        val_u8 = uint8(255);
    elseif marker_intensity < 0
        val_u8 = uint8(0);
    else
        val_u8 = uint8(marker_intensity);
    end
    
    % 生成强度向量 (所有点使用相同的固定强度)
    marker_values = repmat(val_u8, height(spots_table), 1);
    
    % 处理通道 (Channel)
    if ismember('channel', spots_table.Properties.VariableNames)
        spot_channels = spots_table.channel;
    else
        % 默认为通道 1
        spot_channels = ones(height(spots_table), 1);
    end

    if max(spot_channels) > img_c
        warning('DrawMarkers3D: spots_table 中的 channel 大于 ref_size 的通道数 (%d)! 超出通道将被忽略.', img_c);
    elseif max(spot_channels) < img_c
        warning('DrawMarkers3D: spots_table 中的 channel 小于 ref_size 的通道数 (%d)! 缺失通道将没有斑点.', img_c);
    end

    % --- 3. 过滤边界外的点 ---
    % 确保十字标记的中心在图像内，且延伸后不越界 (防止 sub2ind 报错)
    % 注意: MATLAB 图像坐标中, x对应列(W), y对应行(H)
    
    valid_idx = coords(:,1) > marker_size & coords(:,1) <= img_w - marker_size & ...
                coords(:,2) > marker_size & coords(:,2) <= img_h - marker_size & ...
                coords(:,3) >= 1          & coords(:,3) <= img_z & ...
                spot_channels >= 1        & spot_channels <= img_c;
    
    coords = coords(valid_idx, :);
    marker_values = marker_values(valid_idx);
    spot_channels = spot_channels(valid_idx);
    
    num_spots = size(coords, 1);
    if num_spots == 0
        return;
    end
    
    % --- 4. 矢量化生成标记坐标 ---
    x = coords(:, 1);
    y = coords(:, 2);
    z = coords(:, 3);
    ch = spot_channels;
    
    % 定义十字延伸半径
    offsets = -marker_size : marker_size; 
    num_offsets = length(offsets);
    
    % 垂直线偏移 (剔除0，避免中心点重复绘制)
    v_offsets = offsets(offsets ~= 0);
    num_v_offsets = length(v_offsets);
    
    % 计算总像素点数
    total_marker_points = num_spots * (num_offsets + num_v_offsets);
    
    % 预分配坐标数组
    % 注意: 最终赋值需要的是 (row, col, z, ch) -> (y, x, z, ch)
    marker_x = zeros(total_marker_points, 1);
    marker_y = zeros(total_marker_points, 1);
    marker_z = zeros(total_marker_points, 1);
    marker_c = zeros(total_marker_points, 1);
    marker_val_vec = zeros(total_marker_points, 1, 'uint8');
    
    % --- 4.1 构建水平线 (Horizontal Line) ---
    current_idx = 1;
    end_idx = current_idx + num_spots * num_offsets - 1;
    
    marker_x(current_idx:end_idx) = repelem(x, num_offsets) + repmat(offsets', num_spots, 1);
    marker_y(current_idx:end_idx) = repelem(y, num_offsets);
    marker_z(current_idx:end_idx) = repelem(z, num_offsets);
    marker_c(current_idx:end_idx) = repelem(ch, num_offsets);
    marker_val_vec(current_idx:end_idx) = repelem(marker_values, num_offsets);
    
    current_idx = end_idx + 1;
    
    % --- 4.2 构建垂直线 (Vertical Line) ---
    end_idx = current_idx + num_spots * num_v_offsets - 1;
    
    marker_x(current_idx:end_idx) = repelem(x, num_v_offsets);
    marker_y(current_idx:end_idx) = repelem(y, num_v_offsets) + repmat(v_offsets', num_spots, 1);
    marker_z(current_idx:end_idx) = repelem(z, num_v_offsets);
    marker_c(current_idx:end_idx) = repelem(ch, num_v_offsets);
    marker_val_vec(current_idx:end_idx) = repelem(marker_values, num_v_offsets);
    
    % --- 5. 线性索引赋值 ---
    % 将 (y, x, z, ch) 转换为 4D 矩阵的线性索引
    linear_indices = sub2ind(ref_size, marker_y, marker_x, marker_z, marker_c);
    
    % 赋值
    spots_plot_4D(linear_indices) = marker_val_vec;

end