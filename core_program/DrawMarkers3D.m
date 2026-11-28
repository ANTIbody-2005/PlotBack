function spots_plot_4D = DrawMarkers3D(spots_table, ref_size, marker_size, marker_intensity)

% DrawMarkers3D - Draw cross markers for spots in a 4D volume (vectorised)
%
% Syntax:
%   spots_plot_4D = DrawMarkers3D(spots_table, ref_size, marker_size, marker_intensity)
%
% Inputs:
%   spots_table      - table with spot information. Must contain 'coords' (N x 3, [x, y, z]).
%                      Optional column: 'channel' (defaults to channel 1).
%   ref_size         - size of the target 4D array [Height, Width, Z, Channels].
%   marker_size      - cross-arm radius in pixels (integer).
%   marker_intensity - fixed marker intensity (numeric, clipped to 0-255).
%
% Output:
%   spots_plot_4D    - 4D uint8 array with the drawn markers.
%
% Each marker is a cross in the x-y plane on the spot's own z-slice. Spots whose
% centre lies outside the volume are skipped; arms crossing the image border are
% clipped.

    % --- 1. Initialise ---
    img_h = ref_size(1);
    img_w = ref_size(2);
    img_z = ref_size(3);
    img_c = ref_size(4); % number of imaging channels

    spots_plot_4D = zeros(ref_size, 'uint8');

    if isempty(spots_table)
        return;
    end

    % --- 2. Extract data ---
    coords = spots_table.coords; % [N x 3] -> (x, y, z)

    % Fixed intensity, clipped to 0-255 by the uint8 conversion
    marker_value = uint8(marker_intensity);

    if ismember('channel', spots_table.Properties.VariableNames)
        spot_channels = spots_table.channel;
    else
        spot_channels = ones(height(spots_table), 1);
    end

    if max(spot_channels) > img_c
        warning('DrawMarkers3D:channelOutOfRange', ...
                'DrawMarkers3D: spot channels go up to %d but the image has %d channel(s); spots in missing channels are skipped.', ...
                max(spot_channels), img_c);
    end

    % --- 3. Keep spots whose centre lies inside the volume ---
    % Note: in MATLAB image coordinates x is the column (W) and y is the row (H)
    valid_idx = coords(:,1) >= 1     & coords(:,1) <= img_w & ...
                coords(:,2) >= 1     & coords(:,2) <= img_h & ...
                coords(:,3) >= 1     & coords(:,3) <= img_z & ...
                spot_channels >= 1   & spot_channels <= img_c;

    num_skipped = sum(~valid_idx);
    if num_skipped > 0
        fprintf('    DrawMarkers3D: %d of %d spot(s) outside the image volume or channel range were skipped.\n', ...
                num_skipped, numel(valid_idx));
    end

    coords = coords(valid_idx, :);
    spot_channels = spot_channels(valid_idx);

    num_spots = size(coords, 1);
    if num_spots == 0
        return;
    end

    % --- 4. Build marker pixel coordinates (vectorised) ---
    x = coords(:, 1);
    y = coords(:, 2);
    z = coords(:, 3);
    ch = spot_channels;

    % Cross-arm offsets
    offsets = (-marker_size : marker_size)';
    num_offsets = length(offsets);

    % Vertical offsets without 0 (the centre is part of the horizontal line)
    v_offsets = offsets(offsets ~= 0);
    num_v_offsets = length(v_offsets);

    % --- 4.1 Horizontal line ---
    h_x = repelem(x, num_offsets) + repmat(offsets, num_spots, 1);
    h_y = repelem(y, num_offsets);
    h_z = repelem(z, num_offsets);
    h_c = repelem(ch, num_offsets);

    % --- 4.2 Vertical line ---
    v_x = repelem(x, num_v_offsets);
    v_y = repelem(y, num_v_offsets) + repmat(v_offsets, num_spots, 1);
    v_z = repelem(z, num_v_offsets);
    v_c = repelem(ch, num_v_offsets);

    marker_x = [h_x; v_x];
    marker_y = [h_y; v_y];
    marker_z = [h_z; v_z];
    marker_c = [h_c; v_c];

    % --- 5. Clip arms at the image border ---
    inside = marker_x >= 1 & marker_x <= img_w & marker_y >= 1 & marker_y <= img_h;

    % --- 6. Assign via linear indices (row, col, z, ch) = (y, x, z, ch) ---
    linear_indices = sub2ind(ref_size, marker_y(inside), marker_x(inside), ...
                             marker_z(inside), marker_c(inside));
    spots_plot_4D(linear_indices) = marker_value;

end
