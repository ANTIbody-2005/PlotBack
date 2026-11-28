# PlotBack

**Visual quality control for imaging-based spatial transcriptomics.**

PlotBack overlays detected or decoded transcript coordinates, fluorescence microscopy images, and cell segmentation outlines in a common RGB image. It was developed for STARmap and related imaging-based workflows, where comparing computational outputs against the original images helps identify missed spots, false detections, and spatial alignment problems.

The output is an 8-bit RGB TIFF image or z-stack that can be inspected in Fiji/ImageJ. PlotBack is a visualization utility, not a spot detector, decoder, registration algorithm, or segmentation method.

## Example output

![Synthetic fluorescence image with red cross markers overlaid on green fluorescent spots](examples/demo_overlay.png)

*Illustrative synthetic preview: green = fluorescence intensity; red = reported spot coordinates. The unmatched green spot and unmatched red marker illustrate how an overlay can reveal missed and spurious detections. The preview was generated independently using the same synthetic image and marker rules as the MATLAB demo below; it is not a MATLAB execution result or experimental data.*

## Features

- Combine up to three layers, assigning each to red, green, or blue.
- Overlay 2D/3D fluorescence TIFFs, transcript coordinates from CSV, or 2D cell segmentation outlines from JSON.
- Retain the z-stack or generate a maximum-intensity z-projection.
- Merge imaging channels or export separate RGB TIFFs per imaging channel.
- Process multiple fields of view using an optional SLURM job-array wrapper.

## Requirements

- MATLAB R2023a is the version specified by the original cluster script. Other releases have not been verified.
- Image Processing Toolbox for polygon outlines (`poly2mask`, `bwperim`). The TIFF-and-CSV demo does not use these functions.
- Fiji/ImageJ (optional, recommended for inspecting TIFF stacks).
- Bash, SLURM, and a configured MATLAB environment only for cluster batch processing.

No Python environment or external MATLAB package is required by the core code. Memory usage scales with the image dimensions, z-slices, and imaging channels.

## Quick start (local MATLAB)

Clone the repository:

```bash
git clone https://github.com/ANTIbody-2005/PlotBack.git
cd PlotBack
```

From the repository root in MATLAB, run:

```matlab
run('examples/demo_plotback.m')
```

The script creates a synthetic fluorescence TIFF and spot CSV in a temporary directory, calls PlotBack with the fluorescence in green and spots in red, and saves an RGB TIFF and a PNG preview. It prints the output path. No experimental data, SLURM, or lab-specific directory structure is needed.

### Use your own files

```matlab
addpath('core_program');

PlotBack('Position001', ...
    'data/Position001', 'spots.csv', ...   % red
    'data/Position001', 'image.tif', ...   % green
    '', '', ...                           % blue unused
    'output', ...
    'marker_size', 3, ...
    'channel_merge', true, ...
    'z_projection', false);
```

The example assumes those two input files exist and share a coordinate system. The result is `output/Position001_plotback_3D_merge.tif`. Open it in Fiji to inspect the overlay slice by slice.

## Input formats

| Input | Expected format |
| --- | --- |
| TIFF (`.tif`, `.tiff`) | Grayscale 2D image or multi-page z-stack; each matched file represents one imaging channel. At least one TIFF layer is required to define the output dimensions. |
| CSV (`.csv`) | Required numeric columns: `x`, `y`, `z` (case-insensitive). Coordinates are rounded to MATLAB's 1-based pixel/slice indices: x = column, y = row, z = slice. Optional `channel`: 1-based numeric channel or labels such as `ch00`; defaults to channel 1. |
| JSON (`.json`, `.geojson`) | Object mapping cell IDs to arrays of `[x, y]` polygon vertices. The current parser does not support standard GeoJSON FeatureCollections. Outlines are rasterized only on the first z-slice and repeated across imaging channels. |

Minimal spot CSV:

```csv
x,y,z
25,40,1
72,61,1
```

Minimal polygon JSON:

```json
{"1": [[10,10], [30,10], [30,35], [10,35]]}
```

TIFF filenames may use wildcards (e.g. `ch*.tif`); files are sorted by name and at most the first three are loaded. CSV and polygon filename patterns use the first matching file after sorting. Image layers should have matching dimensions after any projection/merging. PlotBack does not register images or transform spot coordinates between reference frames.

### Optional parameters

| Name | Default | Description |
| --- | --- | --- |
| `channel_merge` | `false` | Merge imaging channels by maximum intensity; otherwise write one RGB TIFF per imaging channel. |
| `z_projection` | `false` | Maximum-intensity projection for fluorescence; place all spot markers in z = 1. |
| `marker_size` | `1` | Integer cross-arm radius in pixels. |
| `marker_intensity` | `255` | Fixed marker intensity, clipped to 0–255. |
| `prefix` | `''` | Optional output filename prefix. |
| `voxel_size` | `[1,1,1]` | Polygon coordinate scale in physical units per pixel: scalar or `[Y,X,Z]`. Only Y and X are used for 2D outlines. |

Images above 8-bit depth (up to 16-bit) are normalized independently per TIFF to 0–255 using their maximum intensity. Therefore, the output is intended for visual inspection, not quantitative fluorescence measurement. Spot markers extending beyond the image boundary are skipped.

## Batch processing on SLURM

The supplied `submit_plotback.sh` is the original cluster-specific wrapper. Before using it, set `SCRIPT_PATH` to your local checkout's `core_program` directory, adjust the MATLAB module, SLURM partition, memory, CPU count and time limits for your cluster, and create the log directory.

For a directory containing `Position001`, `Position002`, etc., use the parent directory for each active layer. A quoted wildcard in a directory such as `/data/registration/*/interm` is replaced with the corresponding position name.

```bash
mkdir -p logs_plotback

sbatch --array=1-10%4 submit_plotback.sh \
    /data/spots 'spots.csv' \
    /data/images 'ch*.tif' \
    '' '' \
    /data/output demo
```

Adjust the array bounds to the actual number of positions. The wrapper identifies positions from the first active layer, sorts them naturally, and writes results to `/data/output/PlotBack/`. It uses `channel_merge=true` and `z_projection=false` by default; edit the MATLAB call to change these settings.

## Repository structure

```text
core_program/
  PlotBack.m          Main RGB overlay workflow
  LoadImageStack.m    TIFF loading and intensity scaling
  LoadSpotsData.m     CSV parsing
  LoadJsonPolygon.m   Polygon parsing
  DrawMarkers3D.m     Cross-marker rendering
  DrawPolygonMask.m   Cell outline rendering
  SaveRGBStack.m      RGB TIFF export
examples/
  demo_plotback.m     Self-contained synthetic example
  demo_overlay.png    Synthetic preview
submit_plotback.sh    Cluster-specific SLURM wrapper
```

## Project status

Developed as a research utility for imaging-based spatial transcriptomics quality control. The repository contains the visualization code and a synthetic example; no unpublished biological datasets are included. The standalone example has been checked against the source interface, but has not yet been executed in MATLAB in this documentation update.
