function mask_4d = DrawPolygonMask(polygons_struct, ref_size, voxel_size)
% DrawPolygonMask - [2D 版本] 根据多边形结构绘制 4D 掩码
% 
% 输入:
%   polygons_struct: 结构体数组, 包含 .coords (Nx2 double)
%   ref_size:        [Height, Width, Z, Channels] 参考尺寸
%   voxel_size:      double, 像素物理尺寸 (用于将 coords 转换为像素)
%
% 输出:
%   mask_4d: uint8 4D 矩阵 (0 或 255), 仅在 Z=1 层有数据

    % --- 1. 初始化参数 ---
    img_h = ref_size(1);
    img_w = ref_size(2);
    img_z = ref_size(3);
    img_c = ref_size(4);
    
    % 解析 Voxel Size (兼容标量或向量输入)
    if numel(voxel_size) == 1
        vox_y = voxel_size; vox_x = voxel_size;
    elseif numel(voxel_size) >= 2
        vox_y = voxel_size(1); % 假设 [Y, X, ...]
        vox_x = voxel_size(2);
    else
        error('DrawPolygonMask: voxel_size 格式不正确');
    end
    
    % 初始化 2D 逻辑掩码 (仅处理单层)
    mask_2d = false(img_h, img_w);
    
    if isempty(polygons_struct)
        mask_4d = zeros(ref_size, 'uint8');
        warning('DrawPolygonMask: 输入多边形结构为空。');
        return;
    end
    
    fprintf('    [DrawPolygonMask 2D] 开始绘制 (共 %d 个细胞)...\n', length(polygons_struct));
    
    total_polys_drawn = 0;
    
    % --- 2. 遍历所有细胞多边形 ---
    for i = 1:length(polygons_struct)
        % 获取坐标: Nx2 矩阵 [X, Y]
        pts = polygons_struct(i).coords; 
        
        if isempty(pts), continue; end
        
        % 2.1 坐标鲁棒性处理
        pts_d = double(pts);
        
        % 确保闭合 (poly2mask 需要闭合多边形，虽不闭合通常也会自动连线，但显式处理更安全)
        if ~isequal(pts_d(1, :), pts_d(end, :))
            pts_d(end+1, :) = pts_d(1, :);
        end
        
        % 2.2 物理坐标 -> 像素坐标
        px_x = pts_d(:, 1) / vox_x; % Column (X)
        px_y = pts_d(:, 2) / vox_y; % Row (Y)
        
        % 2.3 生成实心掩码
        % 注意: poly2mask(x, y, rows, cols) -> x对应cols, y对应rows
        filled_poly = poly2mask(px_x, px_y, img_h, img_w);
        
        if any(filled_poly(:))
            % 2.4 提取轮廓 (如果你需要实心掩码，请注释掉下面这行)
            outline = bwperim(filled_poly, 8);
            
            % 叠加到总掩码上
            mask_2d = mask_2d | outline;
            
            total_polys_drawn = total_polys_drawn + 1;
        end
    end
    
    % --- 3. 扩展为 4D 输出 ---
    % 逻辑: 2D mask -> 3D Vol (仅第1层) -> 4D (复制通道)
    
    % 3.1 扩展到 Z 轴
    mask_3d = false(img_h, img_w, img_z);
    
    % 核心逻辑：无论 ref_size(3) 多大，只绘制在第一层
    mask_3d(:, :, 1) = mask_2d;
    
    % 3.2 转换为 uint8 并扩展到通道
    mask_255 = uint8(mask_3d) * 255;
    mask_4d = repmat(mask_255, [1, 1, 1, img_c]);
    
    if total_polys_drawn == 0
        fprintf('    [DrawPolygonMask] 警告: 未能绘制任何多边形 (坐标可能超出图像范围)。\n');
    else
        fprintf('    -> 已将 %d 个多边形轮廓绘制在 Z=1 层。\n', total_polys_drawn);
    end
    
end