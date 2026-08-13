function PlotBack(position_name, ...
                  r_dir, r_filename, ...
                  g_dir, g_filename, ...
                  b_dir, b_filename, ...
                  output_dir, ...
                  varargin)

% PlotBack - 通用多通道可视化工具
%
% 语法:
%   PlotBack(pos_name, r_dir, r_file, g_dir, g_file, b_dir, b_file, out_dir, ...)
%
% 描述:
%   该函数读取需要置于 RGB 三个layer的内容（ 3D 图像或 CSV 斑点坐标，也可以为空；至少需要一张图像），
%   将其合成为可视化图像并保存。
%
% 必需参数:
%   position_name  - 字符型，位置名称 (用于文件命名)
%   x_dir          - 字符型，R/G/B layer文件的文件夹路径
%   x_filename     - 字符型，文件名 (支持通配符 *，或空字符串来表示不使用该layer)
%   output_dir     - 字符型，输出目录
%
% 可选参数 (varargin):
%   channel_merge - 逻辑值 (default: false)
%                    true:  图像合并保存 (对通道维做最大投影)
%                    false: 不同通道分开保存为单通道
%   z_projection   - 逻辑值 (default: false)
%                    true:  对 Z 轴做最大投影后再保存
%                    false: 保持原始 Z 轴
%   marker_size    - 数值型 (default: 1)，斑点标记十字的延伸半径 (例如，1 表示3*3的十字)
%   prefix         - 字符型 (default: '')，输出文件名的前缀

    %% --- 1. 参数解析 ---
    p = inputParser;
    
    % 必需参数
    addRequired(p, 'position_name', @ischar);
    addRequired(p, 'r_dir', @ischar);
    addRequired(p, 'r_filename', @ischar);
    addRequired(p, 'g_dir', @ischar);
    addRequired(p, 'g_filename', @ischar);
    addRequired(p, 'b_dir', @ischar);
    addRequired(p, 'b_filename', @ischar);
    addRequired(p, 'output_dir', @ischar);
    
    % 可选参数
    default_channel_merge = false;
    default_z_projection = false;
    default_marker_size = 1;
    default_marker_intensity = 255;
    default_prefix = '';
    default_voxel_size = [1, 1, 1]; % 默认体素大小 (um/pixel)


    addParameter(p, 'channel_merge', default_channel_merge, @islogical);
    addParameter(p, 'z_projection', default_z_projection, @islogical);
    addParameter(p, 'marker_size', default_marker_size, @isnumeric);
    addParameter(p, 'marker_intensity', default_marker_intensity, @isnumeric);
    addParameter(p, 'prefix', default_prefix, @ischar);
    addParameter(p, 'voxel_size', default_voxel_size, @(x) isnumeric(x) && (numel(x)==1 || numel(x)==3));

    try
        parse(p, position_name, r_dir, r_filename, g_dir, g_filename, b_dir, b_filename, output_dir, varargin{:});
    catch ME
        error('输入参数解析错误: %s', ME.message);
    end
    
    opts = p.Results;
    
    % 确保输出目录存在
    if ~exist(opts.output_dir, 'dir')
        mkdir(opts.output_dir);
    end
    
    % 运行前输出参数信息
    fprintf('\n--- 开始 PlotBack 任务 ---\n');
    fprintf('FOV (position_name) : %s\n', opts.position_name);
    fprintf('R layer 目录 (r_dir) : %s\n', opts.r_dir);
    fprintf('R layer 文件名 (r_filename) : %s\n', opts.r_filename);
    fprintf('G layer 目录 (g_dir) : %s\n', opts.g_dir);
    fprintf('G layer 文件名 (g_filename) : %s\n', opts.g_filename);
    fprintf('B layer 目录 (b_dir) : %s\n', opts.b_dir);
    fprintf('B layer 文件名 (b_filename) : %s\n', opts.b_filename);
    fprintf('输出目录 (output_dir) : %s\n', opts.output_dir);
    fprintf('-------------------------\n\n');


    %% --- 2. 初始化 Layer 信息 ---
    layers = struct('id', {'R', 'G', 'B'}, ...
                    'idx', {1, 2, 3}, ... % 对应第 5 维的索引
                    'dir', {opts.r_dir, opts.g_dir, opts.b_dir}, ...
                    'raw_fname', {opts.r_filename, opts.g_filename, opts.b_filename}, ...
                    'fnames', {{}, {}, {}}, ...
                    'type', {'', '', ''}, ...
                    'data', {[], [], []});

    ref_size = []; % 参考图像尺寸 [H, W, Z, C]


    %% --- 3. 数据加载 ---
    for i = 1:3
        if isempty(layers(i).raw_fname)
            continue; 
        end

        working_dir = layers(i).dir;
        [~, ~, ext] = fileparts(layers(i).raw_fname);

        if strcmpi(ext, '.tif') || strcmpi(ext, '.tiff')
            layers(i).type = 'image';
            % LoadImageStack 返回 [H, W, Z, C] 和 文件名Cell
            [img_data, found_files] = LoadImageStack(working_dir, layers(i).raw_fname);
            
            layers(i).data = img_data;
            layers(i).fnames = found_files;
            
            [h, w, z, c] = size(img_data);

            curr_size = [h, w, z, c];
            layers(i).image_size = curr_size;

            if opts.z_projection
                layers(i).data = max(layers(i).data, [], 3); % Z 轴最大投影
                layers(i).image_size(3) = 1;
            end
            if opts.channel_merge
                layers(i).data = max(layers(i).data, [], 4); % 通道维最大投影
                layers(i).image_size(4) = 1;
            end

            if isempty(ref_size)
                ref_size = layers(i).image_size;
                fprintf('  Layer %s (Image): 图像尺寸 [%d, %d, %d, %d], data尺寸 [%d, %d, %d, %d]\n', ...
                    layers(i).id, curr_size(1), curr_size(2), curr_size(3), curr_size(4), layers(i).image_size(1), layers(i).image_size(2), layers(i).image_size(3), layers(i).image_size(4));
            else
                if all(ref_size == layers(i).image_size)
                    fprintf('  Layer %s (Image): 图像尺寸 [%d, %d, %d, %d], data尺寸 [%d, %d, %d, %d]\n', ...
                        layers(i).id, curr_size(1), curr_size(2), curr_size(3), curr_size(4), layers(i).image_size(1), layers(i).image_size(2), layers(i).image_size(3), layers(i).image_size(4));
                else
                    fprintf('  Layer %s (Image): 图像尺寸 [%d, %d, %d, %d] 与当前ref_size不匹配\n', ...
                            layers(i).id, layers(i).image_size(1), layers(i).image_size(2), layers(i).image_size(3), layers(i).image_size(4));
                end
            end


        elseif strcmpi(ext, '.csv')
            layers(i).type = 'spots';
            % LoadSpotsData 返回 Table 和 文件名Cell
            [spots_table, found_files] = LoadSpotsData(working_dir, layers(i).raw_fname);
            
            layers(i).data = spots_table;
            layers(i).fnames = found_files;
            if opts.z_projection
                layers(i).data.z = ones(height(spots_table), 1); % Z 设为 1
                layers(i).data.coords(:, 3) = 1;
            end
            if opts.channel_merge
                layers(i).data.channel = ones(height(spots_table), 1); % Channel 设为 1
            end
            fprintf('  Layer %s (Spots): %d 个斑点\n', layers(i).id, height(spots_table));


        elseif strcmpi(ext, '.json') || strcmpi(ext, '.geojson')
            layers(i).type = 'polygons';
            % LoadJsonPolygon 返回 结构体数组 和 文件名Cell
            [polygons_struct, found_files] = LoadJsonPolygon(working_dir, layers(i).raw_fname);
            
            layers(i).data = polygons_struct;
            layers(i).fnames = found_files;
            fprintf('  Layer %s (Polygon): %d 个 cell\n', layers(i).id, length(polygons_struct));

        else
            error('Layer %s 文件类型不合法: %s, 跳过该layer!', layers(i).id, layers(i).raw_fname);
        end
    end

    if isempty(ref_size)
        error('Error: 无法PlotBack，至少需要一个图像文件 (.tif) 来确定输出图像尺寸!');
    end


    %% --- 4. 构建 5D RGB 堆栈 ---
    % 维度定义: [Height, Width, Z-slice, Channel(N), Layer(3)]

    
    % 初始化 5D 矩阵
    rgb_stack_5d = zeros(ref_size(1), ref_size(2), ref_size(3), ref_size(4), 3, 'uint8');
    
    fprintf('  创建 5D 矩阵 [H=%d, W=%d, Z=%d, Ch=%d, Layer=3]...\n', ...
            ref_size(1), ref_size(2), ref_size(3), ref_size(4));


    % 遍历 Layers 并填充数据
    for i = 1:3 

        if isempty(layers(i).type)
            % 跳过空 Layer

            continue;

        elseif strcmp(layers(i).type, 'image')
            % 图像处理: 直接填入
            
            curr_image = layers(i).data;
            rgb_stack_5d(:, :, :, :, i) = curr_image;
            
        elseif strcmp(layers(i).type, 'spots')
            % 斑点处理: 绘制斑点
            
            spots_table = layers(i).data;
            if isempty(spots_table), continue; end

            layer_4d_data = DrawMarkers3D(spots_table, ref_size, opts.marker_size, opts.marker_intensity);
            rgb_stack_5d(:, :, :, :, i) = layer_4d_data;

        elseif strcmp(layers(i).type, 'polygons')
            % 多边形处理: 绘制多边形掩膜

            poly_struct = layers(i).data;
            if isempty(poly_struct), continue; end
            
            layer_4d_data = DrawPolygonMask(poly_struct, ref_size, opts.voxel_size);
            rgb_stack_5d(:, :, :, :, i) = layer_4d_data;

        end
    end


    %% --- 5. 保存结果 ---
    % layer_types = {layers(1).type, layers(2).type, layers(3).type};
    % matching_filenames = {layers(1).fnames, layers(2).fnames, layers(3).fnames};
    
    SaveRGBStack(rgb_stack_5d,opts.output_dir, ...
                 opts.position_name, opts.prefix, opts.channel_merge, opts.z_projection);

    fprintf('\n--- PlotBack 完成 ---\n\n');
end