#!/usr/bin/env bash
# plotback.sh - command-line entry point for PlotBack.
# Builds RGB overlays of TIFF images, spot CSVs and polygon JSONs by calling
# core_program/PlotBack.m through `matlab -batch`. Run `bash plotback.sh -h` for usage.

set -euo pipefail

usage() {
    cat <<'EOF'
Usage: bash plotback.sh [options] -o OUTPUT_DIR LAYER [LAYER ...]

Layers (at least one must be a TIFF; each colour can be used once):
  -r, --red   PATH     file assigned to the red layer
  -g, --green PATH     file assigned to the green layer
  -b, --blue  PATH     file assigned to the blue layer
      PATH is DIR/FILE. FILE may contain wildcards (e.g. 'ch*.tif'; quote it).
      Type is taken from the extension: .tif/.tiff, .csv, .json/.geojson.
      Use {pos} as a directory name to process many fields of view (FOVs),
      e.g. 'data/{pos}/spots.csv'. FOVs are the sub-folders matching
      --pos-glob at that location.

Output:
  -o, --output DIR     output directory (created if missing)
  -p, --prefix STR     prefix for output file names
  -n, --name NAME      FOV name used in output names when PATH has no {pos}
                       (default: name of the first layer's folder)

FOV selection (only with {pos}; default: all FOVs, one after another):
      --pos-glob GLOB  folder pattern for FOV discovery (default: 'Position*')
      --position NAME  process only this FOV
      --index N        process only the N-th FOV (1-based, natural sort order).
                       Defaults to $SLURM_ARRAY_TASK_ID inside a SLURM job array.
      --all            process all FOVs even inside a SLURM job array
      --list           print the discovered FOVs (index, name) and exit

Rendering:
  -m, --merge-channels merge imaging channels into one RGB TIFF
                       (default: one RGB TIFF per imaging channel)
  -z, --z-projection   maximum-intensity z-projection; spots placed at z = 1
      --marker-size N        cross-arm radius of spot markers in pixels (default: 1)
      --marker-intensity N   marker intensity, 0-255 (default: 255)
      --voxel-size V         polygon scale, 'S' or 'Y,X,Z' (default: 1)
      --norm-quantile Q      intensity quantile of each TIFF mapped to 255, in (0, 1]
                             (default: 1 = maximum; e.g. 0.999 ignores the brightest 0.1%)

Runtime:
      --matlab CMD     MATLAB executable (default: $MATLAB, else 'matlab')
      --dry-run        print the MATLAB command instead of running it
  -h, --help           show this help

Example:
  bash plotback.sh -r 'data/{pos}/spots.csv' -b 'data/{pos}/images/ch*.tif' \
      -o results/plotback -m --marker-size 2
EOF
}

die() { echo "plotback: $*" >&2; exit 1; }

# Quote a string as a MATLAB char literal.
mq() { printf "'%s'" "${1//\'/\'\'}"; }

# Make a path absolute without resolving it (it may not exist yet).
abspath() { case "$1" in /*) printf '%s' "$1" ;; *) printf '%s/%s' "$PWD" "${1#./}" ;; esac; }

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CORE_DIR="$SCRIPT_DIR/core_program"

layer_path=("" "" "")   # R, G, B
output_dir=""
prefix=""
fov_name=""
pos_glob="Position*"
sel_position=""
sel_index=""
use_all=false
list_only=false
merge=false
zproj=false
marker_size=1
marker_intensity=255
voxel_size=""
norm_quantile=1
matlab_cmd="${MATLAB:-matlab}"
dry_run=false

need_arg() { [[ $# -ge 2 && -n "$2" ]] || die "option $1 needs a value"; }
set_layer() {
    [[ -z "${layer_path[$1]}" ]] || die "layer $2 given more than once"
    layer_path[$1]="$3"
}

[[ $# -gt 0 ]] || { usage; exit 1; }
while [[ $# -gt 0 ]]; do
    case "$1" in
        -r|--red)            need_arg "$@"; set_layer 0 red   "$2"; shift 2 ;;
        -g|--green)          need_arg "$@"; set_layer 1 green "$2"; shift 2 ;;
        -b|--blue)           need_arg "$@"; set_layer 2 blue  "$2"; shift 2 ;;
        -o|--output)         need_arg "$@"; output_dir="$2"; shift 2 ;;
        -p|--prefix)         need_arg "$@"; prefix="$2"; shift 2 ;;
        -n|--name)           need_arg "$@"; fov_name="$2"; shift 2 ;;
        --pos-glob)          need_arg "$@"; pos_glob="$2"; shift 2 ;;
        --position)          need_arg "$@"; sel_position="$2"; shift 2 ;;
        --index)             need_arg "$@"; sel_index="$2"; shift 2 ;;
        --all)               use_all=true; shift ;;
        --list)              list_only=true; shift ;;
        -m|--merge-channels) merge=true; shift ;;
        -z|--z-projection)   zproj=true; shift ;;
        --marker-size)       need_arg "$@"; marker_size="$2"; shift 2 ;;
        --marker-intensity)  need_arg "$@"; marker_intensity="$2"; shift 2 ;;
        --voxel-size)        need_arg "$@"; voxel_size="$2"; shift 2 ;;
        --norm-quantile)     need_arg "$@"; norm_quantile="$2"; shift 2 ;;
        --matlab)            need_arg "$@"; matlab_cmd="$2"; shift 2 ;;
        --dry-run)           dry_run=true; shift ;;
        -h|--help)           usage; exit 0 ;;
        *)                   die "unknown argument '$1' (see -h)" ;;
    esac
done

# --- Validate options ---
[[ -f "$CORE_DIR/PlotBack.m" ]] || die "core_program/PlotBack.m not found next to this script ($SCRIPT_DIR).
Run the script from the repository (do not submit it to sbatch directly; see README)."

has_tif=false
first_layer=""
for i in 0 1 2; do
    p="${layer_path[$i]}"
    [[ -n "$p" ]] || continue
    [[ -n "$first_layer" ]] || first_layer="$p"
    file="${p##*/}"
    case "${file##*.}" in
        tif|tiff|TIF|TIFF) has_tif=true ;;
        csv|CSV|json|JSON|geojson|GEOJSON) ;;
        *) die "unsupported file type: '$p' (expected .tif/.tiff, .csv or .json/.geojson)" ;;
    esac
    dir="$(dirname "$p")"
    [[ "$dir" != *[*?[]* ]] || die "wildcards are only allowed in the file name, not the folder: '$p'"
done
[[ -n "$first_layer" ]] || die "no layer given (use -r/-g/-b)"
$has_tif || die "at least one layer must be a TIFF image (it defines the output size)"
$list_only || [[ -n "$output_dir" ]] || die "output directory is required (-o)"

[[ "$marker_size" =~ ^[0-9]+$ ]] || die "--marker-size must be a non-negative integer"
[[ "$marker_intensity" =~ ^[0-9]+([.][0-9]+)?$ ]] || die "--marker-intensity must be a number"
num='[0-9]+([.][0-9]*)?([eE][-+]?[0-9]+)?'
if [[ -n "$voxel_size" ]]; then
    [[ "$voxel_size" =~ ^$num(,$num,$num)?$ ]] || die "--voxel-size must be 'S' or 'Y,X,Z'"
fi
[[ "$norm_quantile" =~ ^([0-9]+([.][0-9]*)?|[.][0-9]+)$ ]] && awk -v q="$norm_quantile" 'BEGIN { exit !(q > 0 && q <= 1) }' \
    || die "--norm-quantile must be a number in (0, 1]"
if [[ -n "$sel_index" ]]; then
    [[ "$sel_index" =~ ^[1-9][0-9]*$ ]] || die "--index must be a positive integer"
fi

# --- Discover FOVs ---
pos_layer=""
for p in "${layer_path[@]}"; do
    if [[ "$p" == *"{pos}"* ]]; then pos_layer="$p"; break; fi
done

fovs=()
if [[ -n "$pos_layer" ]]; then
    base="${pos_layer%%\{pos\}*}"
    rest="${pos_layer#*\{pos\}}"
    [[ -z "$base" || "$base" == */ ]] && [[ "$rest" == /* ]] \
        || die "{pos} must be a whole folder name, e.g. 'data/{pos}/spots.csv': '$pos_layer'"
    shopt -s nullglob
    for d in "$base"$pos_glob/; do
        d="${d%/}"
        fovs+=("${d##*/}")
    done
    shopt -u nullglob
    [[ ${#fovs[@]} -gt 0 ]] || die "no folders matching '$pos_glob' in '${base:-.}'"
    mapfile -t fovs < <(printf '%s\n' "${fovs[@]}" | sort -V)

    if $list_only; then
        for i in "${!fovs[@]}"; do printf '%d\t%s\n' "$((i + 1))" "${fovs[$i]}"; done
        exit 0
    fi

    [[ -z "$sel_position" || -z "$sel_index" ]] || die "use either --position or --index, not both"
    if [[ -z "$sel_position" && -z "$sel_index" ]] && ! $use_all && [[ -n "${SLURM_ARRAY_TASK_ID:-}" ]]; then
        sel_index="$SLURM_ARRAY_TASK_ID"
    fi
    if [[ -n "$sel_position" ]]; then
        found=false
        for f in "${fovs[@]}"; do [[ "$f" == "$sel_position" ]] && found=true; done
        $found || die "FOV '$sel_position' not found in '${base:-.}'"
        fovs=("$sel_position")
    elif [[ -n "$sel_index" ]]; then
        (( sel_index <= ${#fovs[@]} )) || die "--index $sel_index is out of range (1-${#fovs[@]})"
        fovs=("${fovs[$((sel_index - 1))]}")
    fi
else
    $list_only && die "--list needs a {pos} placeholder in a layer path"
    [[ -z "$sel_position" && -z "$sel_index" ]] || die "--position/--index need a {pos} placeholder in a layer path"
    if [[ -z "$fov_name" ]]; then
        fov_name="$(basename "$(dirname "$(abspath "$first_layer")")")"
    fi
    fovs=("$fov_name")
fi

# --- Build the MATLAB command ---
opts=",'channel_merge',$($merge && echo true || echo false)"
opts+=",'z_projection',$($zproj && echo true || echo false)"
opts+=",'marker_size',$marker_size,'marker_intensity',$marker_intensity"
opts+=",'norm_quantile',$norm_quantile"
opts+=",'prefix',$(mq "$prefix")"
[[ -z "$voxel_size" ]] || opts+=",'voxel_size',[${voxel_size//,/ }]"

out_abs="$(abspath "${output_dir:-.}")"
code="addpath($(mq "$CORE_DIR")); failed = {};"
for fov in "${fovs[@]}"; do
    args="$(mq "$fov")"
    for i in 0 1 2; do
        p="${layer_path[$i]//\{pos\}/$fov}"
        if [[ -z "$p" ]]; then
            args+=",'',''"
        else
            p="$(abspath "$p")"
            args+=",$(mq "$(dirname "$p")"),$(mq "${p##*/}")"
        fi
    done
    args+=",$(mq "$out_abs")$opts"
    code+=" try, PlotBack($args); catch ME, fprintf(2, '[plotback] %s failed: %s\n', $(mq "$fov"), ME.message); failed{end+1} = $(mq "$fov"); end;"
done
code+=" if ~isempty(failed), error('PlotBack failed for %d FOV(s): %s', numel(failed), strjoin(failed, ', ')); end"

if $dry_run; then
    printf '%q -batch %q\n' "$matlab_cmd" "$code"
    exit 0
fi

command -v "$matlab_cmd" >/dev/null 2>&1 \
    || die "MATLAB executable '$matlab_cmd' not found (load it, e.g. 'module load matlab', or use --matlab)"
mkdir -p "$out_abs"
echo "plotback: ${#fovs[@]} FOV(s) -> $out_abs" >&2
start=$(date +%s)
"$matlab_cmd" -batch "$code"
echo "plotback: done in $(( $(date +%s) - start )) s" >&2
