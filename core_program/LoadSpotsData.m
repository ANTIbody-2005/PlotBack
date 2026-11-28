function [spots_table, file_names] = LoadSpotsData(spots_dir_path, file_name_pattern)

% LoadSpotsData - Read and parse a spot CSV file
%
% Syntax:
%   [spots_table, file_names] = LoadSpotsData(spots_dir_path, file_name_pattern)
%
% Inputs:
%   spots_dir_path    - folder containing the CSV file
%   file_name_pattern - file name (e.g. 'spots.csv'; with a wildcard such as
%                       '*.csv' only the first match is read)
%
% Outputs:
%   spots_table       - table with spot information (x, y, z, channel, coords, ...)
%   file_names        - cell array with the name of the loaded file (length 1)
%
% Coordinates are 1-based (x = column, y = row, z = slice). The optional
% 'channel' column holds 1-based numbers or labels such as 'ch00' (= channel 1).


    % --- 1. Find the file ---
    full_pattern = fullfile(spots_dir_path, file_name_pattern);
    file_list = dir(full_pattern);

    if isempty(file_list)
        error('LoadSpotsData:fileNotFound', ...
              'LoadSpotsData: no file matching "%s" in "%s".', file_name_pattern, spots_dir_path);
    end

    % Sort by file name
    [~, idx] = sort({file_list.name});
    file_list = file_list(idx);

    % With several matches, read only the first one
    if length(file_list) > 1
        warning('LoadSpotsData:multipleFiles', ...
                'LoadSpotsData: %d files match, reading only the first: %s', length(file_list), file_list(1).name);
        file_list = file_list(1);
    end

    file_names = {file_list(1).name};
    file_path = fullfile(file_list(1).folder, file_list(1).name);

    % --- 2. Read the CSV ---
    try
        opts = detectImportOptions(file_path);

        % Read only the columns that are needed
        orig_vars = opts.VariableNames;
        var_names_lower = lower(orig_vars);
        cols_to_keep = {'x', 'y', 'z', 'intensity', 'channel', 'probability'};
        idx_to_keep = ismember(var_names_lower, cols_to_keep);
        opts.SelectedVariableNames = orig_vars(idx_to_keep);

        % Force numeric columns to double (a header-only file would otherwise be read as text)
        num_vars = orig_vars(ismember(var_names_lower, {'x', 'y', 'z', 'intensity', 'probability'}));
        opts = setvartype(opts, num_vars, 'double');
        spots_table = readtable(file_path, opts);

        % Use lower-case column names
        spots_table.Properties.VariableNames = lower(spots_table.Properties.VariableNames);

    catch ME
        error('LoadSpotsData:readFailed', ...
              'LoadSpotsData: cannot read CSV file "%s": %s', file_path, ME.message);
    end

    % --- 3. Validate and post-process ---

    % Check required columns
    required_cols = {'x', 'y', 'z'};
    if ~all(ismember(required_cols, spots_table.Properties.VariableNames))
        error('LoadSpotsData:missingColumns', ...
              'LoadSpotsData: "%s" lacks the required x, y, z columns.', file_path);
    end

    % Rounded coordinates in one column (used as pixel indices)
    spots_table.coords = round(table2array(spots_table(:, required_cols)));

    % Parse channel labels (e.g. 'ch00' -> 1, 'ch01' -> 2)
    if ismember('channel', spots_table.Properties.VariableNames)
        channel = spots_table.channel;
        if iscell(channel) || isstring(channel)
            channel = cellstr(channel);
            parsed = cellfun(@(s) sscanf(s, 'ch%d', 1), channel, 'UniformOutput', false);
            bad = cellfun(@isempty, parsed);
            if any(bad)
                error('LoadSpotsData:badChannel', ...
                      ['LoadSpotsData: unrecognised channel label "%s" in "%s"; ' ...
                       'expected a 1-based number or a label such as "ch00".'], ...
                      channel{find(bad, 1)}, file_path);
            end
            % Labels are 0-based ('ch00' is the first channel)
            spots_table.channel = reshape(cell2mat(parsed), [], 1) + 1;
        end
    else
        % Without a channel column all spots belong to channel 1
        spots_table.channel = ones(height(spots_table), 1);
    end

end
