function mask_4d = DrawPolygonMask(polygons_struct, ref_size, voxel_size)
% DrawPolygonMask - Draw 2D cell outlines into a 4D mask
%
% Inputs:
%   polygons_struct: struct array with field .coords (N x 2 double, [X, Y])
%   ref_size:        reference size [Height, Width, Z, Channels]
%   voxel_size:      scalar or [Y, X, ...], coordinate units per pixel (used to
%                    convert coords to pixels)
%
% Output:
%   mask_4d: uint8 4D array (0 or 255); the 2D outlines are drawn on every
%            z-slice and every channel

    % --- 1. Initialise ---
    img_h = ref_size(1);
    img_w = ref_size(2);
    img_z = ref_size(3);
    img_c = ref_size(4);

    % Voxel size (scalar or vector)
    if numel(voxel_size) == 1
        vox_y = voxel_size; vox_x = voxel_size;
    elseif numel(voxel_size) >= 2
        vox_y = voxel_size(1); % [Y, X, ...]
        vox_x = voxel_size(2);
    else
        error('DrawPolygonMask:badVoxelSize', 'DrawPolygonMask: voxel_size must be a scalar or [Y, X, Z].');
    end

    % 2D logical mask
    mask_2d = false(img_h, img_w);

    if isempty(polygons_struct)
        mask_4d = zeros(ref_size, 'uint8');
        warning('DrawPolygonMask:noPolygons', 'DrawPolygonMask: no polygons to draw.');
        return;
    end

    fprintf('    DrawPolygonMask: drawing %d cell(s)...\n', length(polygons_struct));

    total_polys_drawn = 0;

    % --- 2. Draw every cell polygon ---
    for i = 1:length(polygons_struct)
        % Coordinates: N x 2 matrix [X, Y]
        pts = polygons_struct(i).coords;

        if isempty(pts), continue; end

        pts_d = double(pts);

        % Close the polygon explicitly
        if ~isequal(pts_d(1, :), pts_d(end, :))
            pts_d(end+1, :) = pts_d(1, :);
        end

        % Physical coordinates -> pixel coordinates
        px_x = pts_d(:, 1) / vox_x; % column (X)
        px_y = pts_d(:, 2) / vox_y; % row (Y)

        % Filled mask; poly2mask(x, y, rows, cols): x = columns, y = rows
        filled_poly = poly2mask(px_x, px_y, img_h, img_w);

        if any(filled_poly(:))
            % Keep only the outline (remove this line to draw filled cells)
            outline = bwperim(filled_poly, 8);

            mask_2d = mask_2d | outline;

            total_polys_drawn = total_polys_drawn + 1;
        end
    end

    % --- 3. Expand to 4D: the same outline on every z-slice and channel ---
    mask_255 = uint8(mask_2d) * 255;
    mask_4d = repmat(mask_255, [1, 1, img_z, img_c]);

    if total_polys_drawn == 0
        fprintf('    DrawPolygonMask: warning: no polygon was drawn (coordinates may lie outside the image).\n');
    else
        fprintf('    -> %d cell outline(s) drawn on all %d z-slice(s).\n', total_polys_drawn, img_z);
    end

end
