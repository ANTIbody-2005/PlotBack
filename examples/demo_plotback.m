% Self-contained synthetic demonstration of PlotBack.
% Run from the repository root: run('examples/demo_plotback.m')
repo_root = fileparts(fileparts(mfilename('fullpath')));
addpath(fullfile(repo_root, 'core_program'));

demo_dir = tempname;
mkdir(demo_dir);
out_dir = fullfile(demo_dir, 'output');

% Generate synthetic fluorescence (no experimental data).
[X, Y] = meshgrid(1:128, 1:128);
centers = [22 19; 47 24; 83 17; 108 36; 32 49; 61 43; 88 60; 18 80; 53 77; 75 97; 108 113; 33 111];
signal = 12 + mod(7*X + 11*Y, 13);
for k = 1:size(centers, 1)
    signal = signal + 205 * exp(-((X-centers(k,1)).^2 + ...
        (Y-centers(k,2)).^2)/(2*2.6^2));
end
imwrite(uint8(round(signal)), fullfile(demo_dir, 'fluorescence.tif'));

% Omit the final true spot and add one spurious detection for QC illustration.
coords = [centers(1:end-1,:); 102 95];
spots = table(coords(:,1), coords(:,2), ones(size(coords,1),1), ...
    'VariableNames', {'x','y','z'});
writetable(spots, fullfile(demo_dir, 'spots.csv'));

PlotBack('Synthetic', ...
    demo_dir, 'spots.csv', ...
    demo_dir, 'fluorescence.tif', ...
    '', '', out_dir, ...
    'marker_size', 3, 'channel_merge', true, 'z_projection', true);

tiff_path = fullfile(out_dir, 'Synthetic_plotback_2D_merge.tif');
imwrite(imread(tiff_path), fullfile(out_dir, 'demo_overlay.png'));
fprintf('Demo output: %s\n', out_dir);
