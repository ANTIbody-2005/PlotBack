function [image_data_4D, file_names] = LoadImageStack(image_dir_path, file_name_pattern)

% LoadImageStack - 读取多通道3D TIFF图像(最高16位)并合并为4D矩阵(uint8)
%
% 语法:
%   [image_data_4D, file_names] = LoadImageStack(image_dir_path, file_name_pattern)
%
% 输入:
%   image_dir_path    - 图像所在的文件夹路径
%   file_name_pattern - 文件名匹配模式 (例如 'Pos01_*.tif' 或 'image.tif')
%
% 输出:
%   image_data_4D     - [Height, Width, Z, Channels] 的 uint8 矩阵
%   file_names       - 找到并加载的原始文件名列表 (Cell Array)


    % --- 1. 查找文件 ---
    full_pattern = fullfile(image_dir_path, file_name_pattern);
    file_list = dir(full_pattern);
    
    if isempty(file_list)
        warning('LoadImageStack: 在 "%s" 中未找到匹配 "%s" 的文件。', image_dir_path, file_name_pattern);
        image_data_4D = [];
        file_names = {};
        return;
    end
    
    % 按文件名排序
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);

    if numel(file_list) > 3
        fprintf('LoadImageStack: 发现 %d 个文件, 仅加载前3个通道...\n', numel(file_list));
        file_list = file_list(1:3);
    end

    num_channels = numel(file_list);
    file_names = {file_list.name}; % 提取文件名列表作为第二个输出
    

    % --- 2. 读取第一个文件获取维度信息 ---
    firstPath = fullfile(file_list(1).folder, file_list(1).name);
    try
        info = imfinfo(firstPath);
    catch ME
        error('LoadImageStack: 无法读取图像信息: %s\n%s', firstPath, ME.message);
    end
    
    numSlices = numel(info);
    height = info(1).Height;
    width = info(1).Width;
    bitDepth = info(1).BitDepth;
    
    % 预分配 4D 矩阵 [H, W, Z, C]
    image_data_4D = zeros(height, width, numSlices, num_channels, 'uint8');
    

    % --- 3. 读取数据 (对8位以上数据执行最大值归一化) ---
    if bitDepth <= 8
        % --- 8位及以下数据: 直接读取 ---
        for c = 1:num_channels
            currentPath = fullfile(file_list(c).folder, file_list(c).name);
            try
                t = Tiff(currentPath, 'r');
                for z = 1:numSlices
                    t.setDirectory(z);
                    image_data_4D(:, :, z, c) = t.read();
                end
                t.close();
            catch ME
                warning('LoadImageStack: 读取文件 "%s" 时出错: %s (该通道保持为空)', file_list(c).name, ME.message);
            end
        end
    else
        % --- 8位以上数据: 归一化到 0-255 ---
        for c = 1:num_channels
            currentPath = fullfile(file_list(c).folder, file_list(c).name);
            
            % 临时分配高位深矩阵
            chanStack = zeros(height, width, numSlices, 'uint16');
            chanMax = 0;
            
            try
                t = Tiff(currentPath, 'r');
                for z = 1:numSlices
                    t.setDirectory(z);
                    frame = t.read();
                    
                    % 确保转换为 uint16 进行处理
                    if ~isa(frame, 'uint16')
                        frame = uint16(frame);
                    end
                    chanStack(:, :, z) = frame;
                    
                    % 记录最大值用于归一化
                    m = max(frame(:));
                    if m > chanMax, chanMax = m; end
                end
                t.close();
            catch ME
                warning('LoadImageStack: 读取文件 "%s" 时出错: %s (通道保持为0)', file_list(c).name, ME.message);
                continue;
            end
            
            % 执行线性归一化
            if chanMax > 0
                scale = 255.0 / double(chanMax);
                % 逐层处理防止double3D数组爆内存(虽然基本不可能)
                for z = 1:numSlices
                    image_data_4D(:, :, z, c) = uint8(round(double(chanStack(:, :, z)) * scale));
                end
            end
        end
    end
end