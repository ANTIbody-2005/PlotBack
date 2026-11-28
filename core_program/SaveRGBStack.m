function SaveRGBStack(rgb_stack_5d, output_dir, position_name, prefix, channel_merge, z_projection)

% SaveRGBStack - Save a 5D RGB stack as 8-bit RGB TIFF file(s)
%
% Syntax:
%   SaveRGBStack(rgb_stack_5d, output_dir, position_name, prefix, channel_merge, z_projection)
%
% Inputs:
%   rgb_stack_5d       - [H, W, Z, Channel, 3] uint8 array (5th dimension = RGB)
%   output_dir         - output folder
%   position_name      - FOV name
%   prefix             - file name prefix
%   channel_merge      - logical (true = merge all channels into one file,
%                        false = one file per channel)
%   z_projection       - logical (true = save only the first slice (2D),
%                        false = save the full z-stack (3D))
%
% Files whose uncompressed size exceeds 2 GB are written as BigTIFF, because
% classic TIFF is limited to 4 GB.

    [h, w, z, num_channels, ~] = size(rgb_stack_5d);

    % --- 1. File name prefix ---
    if ~isempty(prefix)
        prefix_str = [prefix, '_'];
    else
        prefix_str = '';
    end

    % --- 2. Z handling (z_projection) ---
    if z_projection
        % The data were already projected, so only the first slice is kept
        proc_stack = rgb_stack_5d(:, :, 1, :, :);
        dim_str = '2D';
        current_z = 1;
        fprintf('  Z mode: first slice only (2D)\n');
    else
        % 3D mode: keep all slices
        proc_stack = rgb_stack_5d;
        dim_str = '3D';
        current_z = z;
        fprintf('  Z mode: full stack (3D, %d slices)\n', z);
    end

    % Base file name: [Prefix_]Pos_plotback_[2D/3D]
    base_name = sprintf('%s%s_plotback_%s', prefix_str, position_name, dim_str);

    % Classic TIFF stores 32-bit offsets (4 GB limit). LZW output can be larger
    % than the raw data, so switch to BigTIFF well below that limit.
    raw_bytes = h * w * current_z * 3;
    use_bigtiff = raw_bytes > 2^31;
    if use_bigtiff
        fprintf('  Output larger than 2 GB uncompressed (%.1f GB per file): writing BigTIFF\n', raw_bytes / 2^30);
    end

    % --- 3. Save according to the channel mode ---
    if channel_merge
        % === Mode A: merged channels ===
        fprintf('  Save mode: merged channels\n');

        % 3.1 Maximum over channels: [H, W, Z, N, 3] -> [H, W, Z, 1, 3]
        merged_vol_5d = max(proc_stack, [], 4);

        % 3.2 Reshape to [H, W, Z, 3]
        final_rgb_vol = reshape(merged_vol_5d, [h, w, current_z, 3]);

        % 3.3 File name
        out_name = sprintf('%s_merge.tif', base_name);
        out_path = fullfile(output_dir, out_name);

        % 3.4 Save
        save_tiff_internal(out_path, final_rgb_vol, use_bigtiff);
        fprintf('    -> saved: %s\n', out_name);

    else
        % === Mode B: one file per channel ===
        fprintf('  Save mode: split channels, %d file(s)\n', num_channels);

        for c = 1:num_channels
            % 3.1 Current channel: [H, W, Z, 1, 3]
            curr_vol_5d = proc_stack(:, :, :, c, :);

            % 3.2 Reshape to [H, W, Z, 3]
            final_rgb_vol = reshape(curr_vol_5d, [h, w, current_z, 3]);

            % 3.3 File name: ..._ch00.tif
            out_name = sprintf('%s_ch%02d.tif', base_name, c-1);
            out_path = fullfile(output_dir, out_name);

            % 3.4 Save
            save_tiff_internal(out_path, final_rgb_vol, use_bigtiff);
            fprintf('    -> saved: %s\n', out_name);
        end
    end
end

%% Local function: TIFF writer
function save_tiff_internal(filepath, rgb_vol, use_bigtiff)
    % rgb_vol: [H, W, Z, 3] uint8

    if use_bigtiff
        t = Tiff(filepath, 'w8');
    else
        t = Tiff(filepath, 'w');
    end
    closer = onCleanup(@() t.close());
    [h, w, z, ~] = size(rgb_vol);

    tagstruct.ImageLength = h;
    tagstruct.ImageWidth = w;
    tagstruct.Photometric = Tiff.Photometric.RGB;
    tagstruct.BitsPerSample = 8;
    tagstruct.SamplesPerPixel = 3;
    tagstruct.PlanarConfiguration = Tiff.PlanarConfiguration.Chunky;
    tagstruct.Compression = Tiff.Compression.LZW; % lossless compression
    tagstruct.Software = 'MATLAB_PlotBack_v3';

    for k = 1:z
        t.setTag(tagstruct);
        % Slice k: [H, W, 1, 3] -> [H, W, 3]
        slice = reshape(rgb_vol(:, :, k, :), [h, w, 3]);
        t.write(slice);

        if k < z
            t.writeDirectory();
        end
    end
end
