function SaveRGBStack(rgb_stack_5d, output_dir, position_name, prefix, channel_merge, z_projection)

% SaveRGBStack - 将 5D RGB 堆栈保存为 TIFF 图像
%
% 语法:
%   SaveRGBStack(rgb_stack_5d, layer_types, matching_filenames, output_dir, position_name, prefix, channel_merge, z_projection)
%
% 输入:
%   rgb_stack_5d       - [H, W, Z, Channel, 3] 的 5D 矩阵 (第5维为RGB颜色通道)
%   output_dir         - 输出路径
%   position_name      - FOV 名称
%   prefix             - 文件名前缀
%   channel_merge      - 逻辑值 (true=合并所有通道存为一个文件, false=每个通道存一个文件)
%   z_projection       - 逻辑值 (true=仅保存第一层(2D), false=保存完整Z栈(3D))

    [h, w, z, num_channels, ~] = size(rgb_stack_5d);
    
    % --- 1. 处理文件名通用部分 ---
    if ~isempty(prefix)
        prefix_str = [prefix, '_'];
    else
        prefix_str = '';
    end
    
    % --- 2. 处理 Z 轴逻辑 (z_projection) ---
    if z_projection
        % 如果开启投影/2D模式，只取第一层
        % 注意：这里按要求严格执行“只保存z=1层”，而非数学上的最大投影
        proc_stack = rgb_stack_5d(:, :, 1, :, :); 
        dim_str = '2D';
        current_z = 1;
        fprintf('  Z处理模式: 仅保存首层 (2D)\n');
    else
        % 3D 模式，保留所有数据
        proc_stack = rgb_stack_5d;
        dim_str = '3D';
        current_z = z;
        fprintf('  Z处理模式: 保存完整堆栈 (3D, %d slices)\n', z);
    end

    % 构建基础文件名: [Prefix]_[Pos]_plotback_[2D/3D]
    base_name = sprintf('%s%s_plotback_%s', prefix_str, position_name, dim_str);

    % --- 3. 根据 Channel 模式执行保存 ---
    if channel_merge
        % === 模式 A: 合并通道保存 (Merged) ===
        fprintf('  保存模式: 合并通道 (Merged)\n');
        
        % 3.1 跨通道最大投影: [H, W, Z, N, 3] -> [H, W, Z, 1, 3]
        % 这会将不同通道的颜色叠加在一起
        merged_vol_5d = max(proc_stack, [], 4);
        
        % 3.2 维度重塑: [H, W, Z, 3]
        final_rgb_vol = reshape(merged_vol_5d, [h, w, current_z, 3]);
        
        % 3.3 构建文件名
        out_name = sprintf('%s_merge.tif', base_name);
        out_path = fullfile(output_dir, out_name);
        
        % 3.4 保存
        save_tiff_internal(out_path, final_rgb_vol);
        fprintf('    -> 保存: %s\n', out_name);
        
    else
        % === 模式 B: 拆分通道保存 (Split Channels) ===
        fprintf('  保存模式: 拆分通道 (Split Channels), 共 %d 个文件\n', num_channels);
        
        for c = 1:num_channels
            % 3.1 提取当前通道数据: [H, W, Z, 1, 3]
            curr_vol_5d = proc_stack(:, :, :, c, :);
            
            % 3.2 维度重塑: [H, W, Z, 3]
            final_rgb_vol = reshape(curr_vol_5d, [h, w, current_z, 3]);
            
            % 3.3 构建文件名: ..._ch00.tif
            out_name = sprintf('%s_ch%02d.tif', base_name, c-1);
            out_path = fullfile(output_dir, out_name);
            
            % 3.4 保存
            save_tiff_internal(out_path, final_rgb_vol);
            fprintf('    -> 保存: %s\n', out_name);
        end
    end
end

%% 内部函数: Tiff 写入
function save_tiff_internal(filepath, rgb_vol)
    % rgb_vol: [H, W, Z, 3] (uint8 double 均可，这里假设已归一化或为uint8)

    t = Tiff(filepath, 'w');
    [h, w, z, ~] = size(rgb_vol);
    
    tagstruct.ImageLength = h;
    tagstruct.ImageWidth = w;
    tagstruct.Photometric = Tiff.Photometric.RGB;
    tagstruct.BitsPerSample = 8;
    tagstruct.SamplesPerPixel = 3;
    tagstruct.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
    tagstruct.Compression = Tiff.Compression.LZW; % 建议开启无损压缩
    tagstruct.Software = 'MATLAB_PlotBack_v3';
    
    for k = 1:z
        t.setTag(tagstruct);
        % 写入第 k 层切片: [H, W, 1, 3] -> squeeze -> [H, W, 3]
        slice = squeeze(rgb_vol(:, :, k, :));
        t.write(slice);
        
        if k < z
            t.writeDirectory();
        end
    end
    t.close();
end