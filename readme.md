# PlotBack

**Visual quality control for imaging-based spatial transcriptomics.**

PlotBack overlays detected or decoded transcript coordinates, fluorescence microscopy images, and cell segmentation outlines in a common RGB image. It was developed for STARmap and related imaging-based workflows, where comparing computational outputs against the original images helps identify missed spots, false detections, and spatial alignment problems.

The output is an 8-bit RGB TIFF image or z-stack that can be inspected in Fiji/ImageJ. PlotBack is a visualization utility, not a spot detector, decoder, registration algorithm, or segmentation method.

## Example output

![PlotBack overlay with red cross markers on blue fluorescent spots](examples/demo_overlay.png)

*PlotBack overlay from real imaging data (cropped): blue = fluorescence intensity; red crosses = reported spot coordinates. Spots without a marker, or markers without an underlying spot, point to missed or spurious detections.*

## Features

- Combine up to three layers, assigning each to red, green, or blue.
- Overlay 2D/3D fluorescence TIFFs, transcript coordinates from CSV, or 2D cell segmentation outlines from JSON.
- Retain the z-stack or generate a maximum-intensity z-projection.
- Merge imaging channels or export separate RGB TIFFs per imaging channel.
- Process one field of view (FOV) or a whole folder of FOVs with a single command; runs as-is inside a SLURM job array.

## Requirements

- Bash and MATLAB (tested with R2023a). The `matlab` executable must be on `PATH`, or passed with `--matlab`.
- Image Processing Toolbox for polygon outlines (`poly2mask`, `bwperim`). Not needed for TIFF and CSV layers only.
- Fiji/ImageJ (optional, recommended for inspecting TIFF stacks).

No Python environment or external MATLAB package is required. Memory usage scales with the image dimensions, z-slices, and imaging channels.

## Quick start

```bash
git clone https://github.com/ANTIbody-2005/PlotBack.git
```

Single FOV — spots in red, fluorescence in green:

```bash
bash PlotBack/plotback.sh \
    -r data/Position001/spots.csv \
    -g data/Position001/image.tif \
    -o results --merge-channels --marker-size 3
```

This writes `results/Position001_plotback_3D_merge.tif`. Open it in Fiji to inspect the overlay slice by slice.

Many FOVs — use `{pos}` in place of the FOV folder name:

```text
data/
  Position001/  spots.csv  images/ch00.tif  images/ch01.tif
  Position002/  ...
```

```bash
bash PlotBack/plotback.sh \
    -r 'data/{pos}/spots.csv' \
    -b 'data/{pos}/images/ch*.tif' \
    -o results --merge-channels
```

FOVs are the sub-folders of `data/` that match `--pos-glob` (default `Position*`), processed in natural sort order. Quote paths containing `{pos}` or `*`. All paths can be relative to the current directory or absolute.

## Command reference

```text
bash plotback.sh [options] -o OUTPUT_DIR LAYER [LAYER ...]
```

| Option | Description |
| --- | --- |
| `-r`, `-g`, `-b PATH` | File for the red, green or blue layer, as `DIR/FILE`. `FILE` may contain wildcards (e.g. `ch*.tif`). The type is taken from the extension (`.tif`/`.tiff`, `.csv`, `.json`/`.geojson`). At least one layer must be a TIFF. |
| `-o`, `--output DIR` | Output directory (created if missing). |
| `-p`, `--prefix STR` | Prefix for output file names. |
| `-n`, `--name NAME` | FOV name in output file names when no `{pos}` is used (default: the first layer's folder name). |
| `--pos-glob GLOB` | Folder pattern for FOV discovery (default `Position*`). |
| `--position NAME` | Process only this FOV. |
| `--index N` | Process only the N-th FOV (1-based). Defaults to `$SLURM_ARRAY_TASK_ID` inside a SLURM job array. |
| `--all` | Process all FOVs even inside a SLURM job array. |
| `--list` | Print the discovered FOVs (index and name) and exit. |
| `-m`, `--merge-channels` | Merge imaging channels by maximum intensity into one RGB TIFF; otherwise one RGB TIFF per imaging channel (`_ch00`, `_ch01`, …). |
| `-z`, `--z-projection` | Maximum-intensity z-projection for images; all spot markers placed at z = 1. |
| `--marker-size N` | Cross-arm radius of spot markers in pixels (default 1). |
| `--marker-intensity N` | Marker intensity, 0–255 (default 255). |
| `--voxel-size V` | Polygon coordinate scale in physical units per pixel: `S` or `Y,X,Z` (default 1). Only Y and X are used for 2D outlines. |
| `--norm-quantile Q` | Intensity quantile of each TIFF mapped to 255, in (0, 1] (default 1 = maximum intensity). For example, `0.999` keeps a few hot pixels from darkening the whole image. |
| `--matlab CMD` | MATLAB executable (default `$MATLAB`, else `matlab`). |
| `--dry-run` | Print the MATLAB command instead of running it. |

Output files are 8-bit RGB TIFFs (LZW-compressed; BigTIFF when a file would exceed 2 GB uncompressed) named `[PREFIX_]FOV_plotback_{2D|3D}_{merge|chNN}.tif`. If an FOV fails, the remaining FOVs are still processed and the command exits with a non-zero status listing the failed FOVs.

## Input formats

| Input | Expected format |
| --- | --- |
| TIFF (`.tif`, `.tiff`) | Single-channel (grayscale) 2D image or multi-page z-stack with unsigned/signed integer or floating-point pixels; each matched file represents one imaging channel. RGB TIFFs are rejected. At least one TIFF layer is required to define the output dimensions. |
| CSV (`.csv`) | Required numeric columns: `x`, `y`, `z` (case-insensitive), **1-based**: x = column, y = row, z = slice, with (1, 1, 1) the first pixel of the first slice. Values are rounded to the nearest pixel. Optional `channel`: 1-based numeric channel or labels such as `ch00` (= channel 1); defaults to channel 1. |
| JSON (`.json`, `.geojson`) | Object mapping cell IDs to arrays of `[x, y]` polygon vertices. The current parser does not support standard GeoJSON FeatureCollections. Outlines are drawn on every z-slice and imaging channel. |

> **Coordinate convention.** Spot and polygon coordinates must be 1-based (MATLAB convention). Many Python tools report 0-based pixel coordinates; add 1 to `x`, `y` and `z` before plotting, otherwise every marker is shifted by one pixel and slice, which can be mistaken for a registration error.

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

TIFF file patterns are sorted by name and at most the first three files are loaded. CSV and polygon file patterns use the first matching file after sorting. A missing or unreadable input file is an error for that FOV (it is never silently left blank); a spot CSV with a header but no rows gives an empty layer. Image layers should have matching dimensions after any projection/merging. PlotBack does not register images or transform spot coordinates between reference frames.

8-bit unsigned images are used as-is (unless `--norm-quantile` is below 1). All other images are scaled linearly and independently per TIFF so that 0 maps to 0 and the `--norm-quantile` intensity of the whole stack (by default the maximum) maps to 255; values outside this range are clipped. Therefore, the output is intended for visual inspection, not quantitative fluorescence measurement. Markers near the image border are clipped; spots whose centre lies outside the image are skipped.

## Running on SLURM

`plotback.sh` picks its FOV from `$SLURM_ARRAY_TASK_ID`, so one array task processes one FOV. Write a small job script for your cluster, for example `plotback_job.sh`:

```bash
#!/bin/bash
#SBATCH -J plotback
#SBATCH -c 4
#SBATCH --mem=64G
#SBATCH --time=02:00:00
#SBATCH -o logs/plotback_%A_%a.out

module load matlab   # adjust to how MATLAB is provided on your cluster

bash /path/to/PlotBack/plotback.sh \
    -r 'data/{pos}/spots.csv' \
    -b 'data/{pos}/images/ch*.tif' \
    -o results --merge-channels
```

Count the FOVs, then submit one array task per FOV from the directory the relative paths refer to:

```bash
N=$(bash /path/to/PlotBack/plotback.sh -r 'data/{pos}/spots.csv' -b 'data/{pos}/images/ch*.tif' --list | wc -l)
mkdir -p logs
sbatch --array=1-"$N"%10 plotback_job.sh
```

Add `-p <partition>` (or other options) to `sbatch` as your cluster requires. Call `plotback.sh` from the job script rather than submitting it directly: `sbatch` copies the submitted script to a spool directory, so it would no longer find `core_program/` next to itself. Without `--array`, the job processes all FOVs one after another.

## Repository structure

```text
plotback.sh           Command-line entry point
core_program/
  PlotBack.m          Main RGB overlay workflow
  LoadImageStack.m    TIFF loading and intensity scaling
  LoadSpotsData.m     CSV parsing
  LoadJsonPolygon.m   Polygon parsing
  DrawMarkers3D.m     Cross-marker rendering
  DrawPolygonMask.m   Cell outline rendering
  SaveRGBStack.m      RGB TIFF export
examples/
  demo_overlay.png    Example overlay preview (real imaging data)
```

## Project status

Developed as a research utility for imaging-based spatial transcriptomics quality control. The repository contains the visualization code and a single cropped example overlay generated from real imaging data; no raw images or spot tables are included.
