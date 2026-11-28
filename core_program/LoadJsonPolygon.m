function [polygons_struct, file_names] = LoadJsonPolygon(json_dir_path, file_name_pattern)
% LoadJsonPolygon - Read 2D cell segmentation polygons from JSON (keyed by cell ID)
%
% Expected JSON format:
% {"189": [[x1,y1], [x2,y2], ...], "35": [[...]]}
%
% Output polygons_struct fields:
%   - cell_id: double (e.g. 189)
%   - coords:  double (N x 2 matrix, [X, Y])

    % --- 1. Find the file ---
    full_pattern = fullfile(json_dir_path, file_name_pattern);
    file_list = dir(full_pattern);

    if isempty(file_list)
        error('LoadJsonPolygon:fileNotFound', ...
              'LoadJsonPolygon: no file matching "%s" in "%s".', file_name_pattern, json_dir_path);
    end

    % Sort by file name and take the first match
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);

    target_file = file_list(1);
    file_names = {target_file.name};
    file_path = fullfile(target_file.folder, target_file.name);

    % --- 2. Read and decode JSON ---
    try
        raw_char = fileread(file_path);
        data_raw = jsondecode(raw_char);
    catch ME
        error('LoadJsonPolygon:readFailed', ...
              'LoadJsonPolygon: cannot read or parse JSON file "%s": %s', file_path, ME.message);
    end

    % --- 3. Parse cell_id -> coords ---
    raw_fields = fieldnames(data_raw);
    num_cells = length(raw_fields);

    % Preallocate the struct array
    polygons_struct = struct('cell_id', cell(num_cells, 1), 'coords', cell(num_cells, 1));

    valid_count = 0;

    for i = 1:num_cells
        field_key = raw_fields{i};

        % === A. Cell ID ===
        % jsondecode turns the key "189" into the field name "x189"
        id_str = field_key;
        if startsWith(id_str, 'x')
            id_str = id_str(2:end);
        end
        % Non-numeric IDs become NaN; they are still drawn
        cell_id_val = str2double(id_str);

        % === B. Coordinate matrix ===
        raw_coords = data_raw.(field_key);

        % Make sure the coordinates are double
        if ~isa(raw_coords, 'double')
            try
                % Ragged arrays are decoded as cell arrays
                if iscell(raw_coords)
                    raw_coords = cell2mat(raw_coords);
                else
                    raw_coords = double(raw_coords);
                end
            catch
                continue; % cannot convert, skip this cell
            end
        end

        % Bring into N x 2 shape
        [d1, d2] = size(raw_coords);
        final_coords = [];

        if d2 == 2 && d1 >= 3
            % Already N x 2 (normal case)
            final_coords = raw_coords;
        elseif d1 == 2 && d2 >= 3
            % 2 x N (transposed)
            final_coords = raw_coords';
        end

        % === C. Store ===
        if ~isempty(final_coords)
            valid_count = valid_count + 1;
            polygons_struct(valid_count).cell_id = cell_id_val;
            polygons_struct(valid_count).coords = final_coords;
        end
    end

    % --- 4. Trim and sort ---
    polygons_struct = polygons_struct(1:valid_count);

    % Sort by cell ID
    if ~isempty(polygons_struct)
        all_ids = [polygons_struct.cell_id];
        [~, sort_idx] = sort(all_ids);
        polygons_struct = polygons_struct(sort_idx);
    end
end
