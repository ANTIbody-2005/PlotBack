function PlotBack(position_name, ...
                  r_dir, r_filename, ...
                  g_dir, g_filename, ...
                  b_dir, b_filename, ...
                  output_dir, ...
                  varargin)

% PlotBack - Overlay images, spot coordinates and cell outlines as an RGB stack
%
% Syntax:
%   PlotBack(pos_name, r_dir, r_file, g_dir, g_file, b_dir, b_file, out_dir, ...)
%
% Description:
%   Loads up to three layers (3D TIFF images, spot CSVs or polygon JSONs; a layer
%   may be left empty) into the red, green and blue channels of an 8-bit RGB
%   stack and saves it as TIFF. At least one layer must be a TIFF image, which
%   defines the output size.
%
% Required arguments:
%   position_name  - char, FOV name (used in output file names)
%   x_dir          - char, folder of the R/G/B layer file
%   x_filename     - char, file name (wildcards allowed; '' leaves the layer empty)
%   output_dir     - char, output folder
%
% Optional name-value arguments:
%   channel_merge    - logical (default: false)
%                      true:  merge imaging channels (maximum over channels)
%                      false: save one RGB TIFF per imaging channel
%   z_projection     - logical (default: false)
%                      true:  maximum-intensity projection over z
%                      false: keep the z-stack
%   marker_size      - integer (default: 1), cross-arm radius of spot markers in
%                      pixels (e.g. 1 gives a 3x3 cross)
%   marker_intensity - numeric (default: 255), marker intensity (clipped to 0-255)
%   norm_quantile    - numeric in (0, 1] (default: 1), intensity quantile of each
%                      TIFF that is mapped to 255 (1 = maximum intensity)
%   prefix           - char (default: ''), prefix for output file names
%   voxel_size       - scalar or [Y, X, Z] (default: [1, 1, 1]), polygon
%                      coordinate units per pixel

    %% --- 1. Parse arguments ---
    p = inputParser;

    % Required arguments
    addRequired(p, 'position_name', @ischar);
    addRequired(p, 'r_dir', @ischar);
    addRequired(p, 'r_filename', @ischar);
    addRequired(p, 'g_dir', @ischar);
    addRequired(p, 'g_filename', @ischar);
    addRequired(p, 'b_dir', @ischar);
    addRequired(p, 'b_filename', @ischar);
    addRequired(p, 'output_dir', @ischar);

    % Optional arguments
    default_channel_merge = false;
    default_z_projection = false;
    default_marker_size = 1;
    default_marker_intensity = 255;
    default_norm_quantile = 1;
    default_prefix = '';
    default_voxel_size = [1, 1, 1]; % physical units per pixel

    addParameter(p, 'channel_merge', default_channel_merge, @islogical);
    addParameter(p, 'z_projection', default_z_projection, @islogical);
    addParameter(p, 'marker_size', default_marker_size, ...
                 @(x) isnumeric(x) && isscalar(x) && x >= 0 && x == round(x));
    addParameter(p, 'marker_intensity', default_marker_intensity, @(x) isnumeric(x) && isscalar(x));
    addParameter(p, 'norm_quantile', default_norm_quantile, ...
                 @(x) isnumeric(x) && isscalar(x) && x > 0 && x <= 1);
    addParameter(p, 'prefix', default_prefix, @ischar);
    addParameter(p, 'voxel_size', default_voxel_size, @(x) isnumeric(x) && (numel(x)==1 || numel(x)==3));

    try
        parse(p, position_name, r_dir, r_filename, g_dir, g_filename, b_dir, b_filename, output_dir, varargin{:});
    catch ME
        error('PlotBack:badArguments', 'PlotBack: invalid arguments: %s', ME.message);
    end

    opts = p.Results;

    % Make sure the output folder exists
    if ~exist(opts.output_dir, 'dir')
        mkdir(opts.output_dir);
    end

    % Print the run configuration
    fprintf('\n--- PlotBack: %s ---\n', opts.position_name);
    fprintf('R layer : %s\n', layer_label(opts.r_dir, opts.r_filename));
    fprintf('G layer : %s\n', layer_label(opts.g_dir, opts.g_filename));
    fprintf('B layer : %s\n', layer_label(opts.b_dir, opts.b_filename));
    fprintf('Output  : %s\n', opts.output_dir);
    fprintf('-------------------------\n');


    %% --- 2. Initialise layer information ---
    layers = struct('id', {'R', 'G', 'B'}, ...
                    'idx', {1, 2, 3}, ... % index along the 5th (RGB) dimension
                    'dir', {opts.r_dir, opts.g_dir, opts.b_dir}, ...
                    'raw_fname', {opts.r_filename, opts.g_filename, opts.b_filename}, ...
                    'fnames', {{}, {}, {}}, ...
                    'type', {'', '', ''}, ...
                    'image_size', {[], [], []}, ...
                    'data', {[], [], []});


    %% --- 3. Load data ---
    for i = 1:3
        if isempty(layers(i).raw_fname)
            continue;
        end

        working_dir = layers(i).dir;
        [~, ~, ext] = fileparts(layers(i).raw_fname);

        if strcmpi(ext, '.tif') || strcmpi(ext, '.tiff')
            layers(i).type = 'image';
            % LoadImageStack returns a [H, W, Z, C] uint8 array and the file names
            [img_data, found_files] = LoadImageStack(working_dir, layers(i).raw_fname, opts.norm_quantile);
            raw_size = size4(img_data);

            if opts.z_projection
                img_data = max(img_data, [], 3); % maximum projection over z
            end
            if opts.channel_merge
                img_data = max(img_data, [], 4); % maximum over imaging channels
            end

            layers(i).data = img_data;
            layers(i).fnames = found_files;
            layers(i).image_size = size4(img_data);
            fprintf('  Layer %s (image): %d file(s), size [%s] -> [%s] (H x W x Z x C)\n', ...
                    layers(i).id, numel(found_files), size_str(raw_size), size_str(layers(i).image_size));

        elseif strcmpi(ext, '.csv')
            layers(i).type = 'spots';
            % LoadSpotsData returns a table and the file name
            [spots_table, found_files] = LoadSpotsData(working_dir, layers(i).raw_fname);

            if opts.z_projection
                spots_table.z(:) = 1; % all spots on the single projected slice
                spots_table.coords(:, 3) = 1;
            end
            if opts.channel_merge
                spots_table.channel(:) = 1; % all spots on the merged channel
            end
            layers(i).data = spots_table;
            layers(i).fnames = found_files;
            fprintf('  Layer %s (spots): %d spot(s)\n', layers(i).id, height(spots_table));

        elseif strcmpi(ext, '.json') || strcmpi(ext, '.geojson')
            layers(i).type = 'polygons';
            % LoadJsonPolygon returns a struct array and the file name
            [polygons_struct, found_files] = LoadJsonPolygon(working_dir, layers(i).raw_fname);

            layers(i).data = polygons_struct;
            layers(i).fnames = found_files;
            fprintf('  Layer %s (polygons): %d cell(s)\n', layers(i).id, length(polygons_struct));

        else
            error('PlotBack:badFileType', ...
                  'PlotBack: layer %s has an unsupported file type: "%s" (expected .tif/.tiff, .csv or .json/.geojson).', ...
                  layers(i).id, layers(i).raw_fname);
        end
    end


    %% --- 4. Check image sizes ---
    image_ids = find(strcmp({layers.type}, 'image'));
    if isempty(image_ids)
        error('PlotBack:noImage', ...
              'PlotBack: at least one layer must be a TIFF image (.tif/.tiff) to define the output size.');
    end

    ref_id = image_ids(1);
    ref_size = layers(ref_id).image_size; % reference size [H, W, Z, C]
    for i = image_ids(2:end)
        if ~isequal(layers(i).image_size, ref_size)
            error('PlotBack:sizeMismatch', ...
                  ['PlotBack: image layers differ in size (H x W x Z x C, after projection/merging): ' ...
                   'layer %s (%s) is [%s], layer %s (%s) is [%s].'], ...
                  layers(ref_id).id, layers(ref_id).raw_fname, size_str(ref_size), ...
                  layers(i).id, layers(i).raw_fname, size_str(layers(i).image_size));
        end
    end


    %% --- 5. Build the 5D RGB stack ---
    % Dimensions: [Height, Width, Z-slice, Channel, Layer(3)]
    rgb_stack_5d = zeros(ref_size(1), ref_size(2), ref_size(3), ref_size(4), 3, 'uint8');

    for i = 1:3
        switch layers(i).type
            case 'image'
                rgb_stack_5d(:, :, :, :, i) = layers(i).data;

            case 'spots'
                spots_table = layers(i).data;
                if isempty(spots_table), continue; end
                rgb_stack_5d(:, :, :, :, i) = DrawMarkers3D(spots_table, ref_size, ...
                                                            opts.marker_size, opts.marker_intensity);

            case 'polygons'
                poly_struct = layers(i).data;
                if isempty(poly_struct), continue; end
                rgb_stack_5d(:, :, :, :, i) = DrawPolygonMask(poly_struct, ref_size, opts.voxel_size);
        end
    end


    %% --- 6. Save ---
    SaveRGBStack(rgb_stack_5d, opts.output_dir, ...
                 opts.position_name, opts.prefix, opts.channel_merge, opts.z_projection);

    fprintf('--- PlotBack finished: %s ---\n\n', opts.position_name);
end

%% Local helper functions
function s = size4(a)
    % Size of an array as [H, W, Z, C] (trailing singleton dimensions included)
    s = [size(a, 1), size(a, 2), size(a, 3), size(a, 4)];
end

function s = size_str(sz)
    s = strjoin(arrayfun(@num2str, sz, 'UniformOutput', false), ' x ');
end

function s = layer_label(dir_path, file_name)
    if isempty(file_name)
        s = '(empty)';
    else
        s = fullfile(dir_path, file_name);
    end
end
