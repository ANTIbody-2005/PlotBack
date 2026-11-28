function [image_data_4D, file_names] = LoadImageStack(image_dir_path, file_name_pattern, norm_quantile)

% LoadImageStack - Load grayscale 2D/3D TIFFs (one file per channel) as a 4D uint8 array
%
% Syntax:
%   [image_data_4D, file_names] = LoadImageStack(image_dir_path, file_name_pattern, norm_quantile)
%
% Inputs:
%   image_dir_path    - folder containing the images
%   file_name_pattern - file name or wildcard pattern (e.g. 'Pos01_*.tif' or 'image.tif');
%                       matches are sorted by name and at most 3 are loaded
%   norm_quantile     - (optional, default 1) intensity quantile in (0, 1] mapped to 255;
%                       1 = maximum intensity
%
% Outputs:
%   image_data_4D     - [Height, Width, Z, Channels] uint8 array
%   file_names        - cell array of the loaded file names
%
% Supported pixel types: single-sample (grayscale) TIFFs with unsigned or signed
% integer (1-32 bit) or floating-point (32/64 bit) pixels. 8-bit unsigned images
% are used as-is when norm_quantile is 1. All other images are scaled linearly
% per file so that 0 maps to 0 and the norm_quantile intensity of the whole
% stack maps to 255; values outside this range are clipped.

    if nargin < 3 || isempty(norm_quantile)
        norm_quantile = 1;
    end

    % --- 1. Find files ---
    full_pattern = fullfile(image_dir_path, file_name_pattern);
    file_list = dir(full_pattern);

    if isempty(file_list)
        error('LoadImageStack:fileNotFound', ...
              'LoadImageStack: no file matching "%s" in "%s".', file_name_pattern, image_dir_path);
    end

    % Sort by file name
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);

    if numel(file_list) > 3
        fprintf('LoadImageStack: found %d files, loading only the first 3 channels...\n', numel(file_list));
        file_list = file_list(1:3);
    end

    num_channels = numel(file_list);
    file_names = {file_list.name};
    file_paths = cellfun(@fullfile, {file_list.folder}, file_names, 'UniformOutput', false);


    % --- 2. Check file formats and sizes ---
    infos = cell(1, num_channels);
    for c = 1:num_channels
        try
            infos{c} = imfinfo(file_paths{c});
        catch ME
            error('LoadImageStack:readFailed', ...
                  'LoadImageStack: cannot read image info of "%s": %s', file_paths{c}, ME.message);
        end
        info = infos{c}(1);

        if ~strcmpi(info.Format, 'tif')
            error('LoadImageStack:badFormat', ...
                  'LoadImageStack: "%s" is not a TIFF file (detected format: %s).', file_paths{c}, info.Format);
        end
        if isfield(info, 'SamplesPerPixel') && info.SamplesPerPixel ~= 1
            error('LoadImageStack:notGrayscale', ...
                  'LoadImageStack: "%s" has %d samples per pixel (e.g. RGB); expected a single-channel grayscale TIFF.', ...
                  file_paths{c}, info.SamplesPerPixel);
        end
        if c > 1
            ref = infos{1}(1);
            if info.Height ~= ref.Height || info.Width ~= ref.Width || numel(infos{c}) ~= numel(infos{1})
                error('LoadImageStack:sizeMismatch', ...
                      'LoadImageStack: "%s" is %d x %d x %d but "%s" is %d x %d x %d (H x W x Z).', ...
                      file_paths{c}, info.Height, info.Width, numel(infos{c}), ...
                      file_paths{1}, ref.Height, ref.Width, numel(infos{1}));
            end
        end
    end

    img_h = infos{1}(1).Height;
    img_w = infos{1}(1).Width;
    num_slices = numel(infos{1});

    % Preallocate the 4D array [H, W, Z, C]
    image_data_4D = zeros(img_h, img_w, num_slices, num_channels, 'uint8');


    % --- 3. Read each channel and convert to uint8 ---
    for c = 1:num_channels
        try
            stack = read_tiff_stack(file_paths{c}, num_slices);
        catch ME
            error('LoadImageStack:readFailed', ...
                  'LoadImageStack: error while reading "%s": %s', file_paths{c}, ME.message);
        end

        if isa(stack, 'uint8') && norm_quantile == 1
            image_data_4D(:, :, :, c) = stack;
            fprintf('    %s: uint8, %d slice(s), used as-is\n', file_names{c}, num_slices);
            continue;
        end

        ref_value = intensity_reference(stack, norm_quantile);
        if ref_value > 0
            scale = 255 / ref_value;
            for z = 1:num_slices
                % uint8() rounds and clips (negative values and NaN become 0)
                image_data_4D(:, :, z, c) = uint8(double(stack(:, :, z)) * scale);
            end
        else
            warning('LoadImageStack:noSignal', ...
                    'LoadImageStack: "%s" has no positive intensity; the channel is left black.', file_paths{c});
        end

        if norm_quantile == 1
            ref_label = 'maximum';
        else
            ref_label = sprintf('%g quantile', norm_quantile);
        end
        fprintf('    %s: %s, %d slice(s), scaled by %s = %g\n', ...
                file_names{c}, class(stack), num_slices, ref_label, ref_value);
    end
end

%% Local helper functions
function stack = read_tiff_stack(file_path, num_slices)
    % Read all pages of a grayscale TIFF in their native pixel class
    t = Tiff(file_path, 'r');
    closer = onCleanup(@() t.close());
    for z = 1:num_slices
        t.setDirectory(z);
        frame = t.read();
        if islogical(frame)
            frame = uint8(frame) * 255; % 1-bit masks: 0/1 -> 0/255
        end
        if z == 1
            stack = zeros(size(frame, 1), size(frame, 2), num_slices, 'like', frame);
        end
        stack(:, :, z) = frame;
    end
end

function ref_value = intensity_reference(stack, q)
    % Intensity mapped to 255: the maximum (q = 1) or the q-quantile of all voxels
    ref_value = double(max(stack(:))); % max ignores NaN
    if q >= 1 || ~(ref_value > 0)
        return;
    end

    % Histogram-based quantile (65536 bins between 0 and the maximum), slice by
    % slice to avoid sorting the whole stack
    n_bins = 65536;
    edges = linspace(0, ref_value, n_bins + 1);
    edges(1) = -Inf; % values <= 0 fall into the first bin
    counts = zeros(1, n_bins);
    for z = 1:size(stack, 3)
        counts = counts + histcounts(double(stack(:, :, z)), edges);
    end
    k = find(cumsum(counts) >= q * sum(counts), 1, 'first');
    ref_value = edges(k + 1);
end
