#!/bin/bash
#SBATCH -o logs_plotback/Plotback_%A_%a.out
#SBATCH -e logs_plotback/Plotback_%A_%a.err
#SBATCH -J PlotBack
#SBATCH -p C64M256G
#SBATCH -c 16
#SBATCH --mem=64G
#SBATCH --time=12:00:00
#SBATCH --array=1-10%10

# --- 0. 环境设置 ---
module purge
module load matlab/2023a

# 定义 MATLAB 脚本所在的绝对路径
SCRIPT_PATH="/gpfs/share/home/2300012260/02_Scripts/05_PlotBack/03_plotBack_v3/core_program"

# --- 1. 接收命令行参数 ---
R_DIR="$1"
R_FILE_NAME="$2"
G_DIR="$3"
G_FILE_NAME="$4"
B_DIR="$5"
B_FILE_NAME="$6"
OUTPUT_DIR="$7"
PREFIX="${8:-""}"

# 检查必需参数
if [ -z "$OUTPUT_DIR" ]; then
    echo "错误: 参数不足。必须提供至少7个参数 (R/G/B DIR+FILE, OUTPUT_DIR)。" >&2
    exit 1
fi

# --- 2. 确定基准目录并检索 Position 列表 ---
base_search_dir=""
if [ -n "$R_FILE_NAME" ]; then
    base_search_dir="$R_DIR"
elif [ -n "$G_FILE_NAME" ]; then
    base_search_dir="$G_DIR"
elif [ -n "$B_FILE_NAME" ]; then
    base_search_dir="$B_DIR"
fi

if [ -z "$base_search_dir" ]; then
    echo "错误: R, G, B 的 filename 均为空" >&2
    exit 1
fi

# 新逻辑: 如果路径包含 '*', 则基准目录是 '*' 之前的部分
# 我们使用 '%/\**' 来贪婪匹配到最后一个 '/*'
if [[ "$base_search_dir" == *"*"* ]]; then
    search_path="${base_search_dir%/\**}"
else
    search_path="$base_search_dir"
fi

echo "正在从以下目录检索 Position: $search_path"

# 获取 Position 列表
declare -a positions
readarray -t positions < <(find "${search_path}" -maxdepth 1 -type d -name "Position*" | sort -V)

if [ ${#positions[@]} -eq 0 ]; then
    echo "错误: 在目录 ${search_path} 中未找到任何 'Position*' 文件夹。" >&2
    exit 1
fi

# --- 3. 计算当前任务对应的 Position ---
OFFSET=${OFFSET:-0}
TASK_ID=$(( SLURM_ARRAY_TASK_ID + OFFSET ))
index=$((TASK_ID - 1))

if [[ "$index" -lt 0 || "$index" -ge ${#positions[@]} ]]; then
    echo "错误: SLURM_ARRAY_TASK_ID (${TASK_ID}) 超出有效范围 [1-${#positions[@]}]。" >&2
    exit 1
fi

position_name=$(basename "${positions[$index]}")
echo "-------------------"
echo "任务 ID: ${TASK_ID}"
echo "处理 Position: ${position_name}"
echo "-------------------"

# --- 4. 路径解析逻辑 ---

# 定义路径解析函数
# 输入: $1 = 原始输入路径 (e.g., "/path/*/interm" or "/path/regular")
# 输入: $2 = position_name (e.g., "Position01")
# 输出: 赋值给全局变量 resolved_path
resolve_path() {
    local input_val="$1"
    local pos_name="$2"
    
    if [ -z "$input_val" ]; then
        resolved_path=""
        return
    fi

    # 检查是否包含 '*'
    if [[ "$input_val" == *"*"* ]]; then
        # 路径包含 *: 替换第一个 '*' 为 position_name
        # 注意: 这只替换第一个匹配的 '*'
        resolved_path="${input_val/\*/$pos_name}"
    else
        # 路径不含 *: 默认在末尾附加 position_name
        resolved_path="${input_val}/${pos_name}"
    fi
}

# 分别解析三个通道
resolve_path "$R_DIR" "$position_name"
r_dir="$resolved_path"

resolve_path "$G_DIR" "$position_name"
g_dir="$resolved_path"

resolve_path "$B_DIR" "$position_name"
b_dir="$resolved_path"

# 文件名直接赋值
r_file_name="$R_FILE_NAME"
g_file_name="$G_FILE_NAME"
b_file_name="$B_FILE_NAME"

# --- 5. 准备输出目录 ---
if [ ! -d "$OUTPUT_DIR" ]; then
    echo "目录不存在，创建: $OUTPUT_DIR"
    mkdir -p "$OUTPUT_DIR"
fi

output_dir="$OUTPUT_DIR/PlotBack"
if [ ! -d "$output_dir" ]; then
    echo "输出目录不存在，创建: $output_dir"
    mkdir -p "$output_dir"
fi

# --- 6. 调用 MATLAB ---
echo "Matlab 参数配置:"
echo "  [DEBUG] r_dir: $r_dir"
echo "  [DEBUG] r_file_name: $r_file_name"
echo "  [DEBUG] g_dir: $g_dir"
echo "  [DEBUG] g_file_name: $g_file_name"
echo "  [DEBUG] b_dir: $b_dir"
echo "  [DEBUG] b_file_name: $b_file_name"
echo "  [DEBUG] output_dir: $output_dir"
echo "  [DEBUG] prefix: $PREFIX"

start_time=$(date +%s)

# 构造 MATLAB 命令字符串
CMD="addpath('$SCRIPT_PATH'); \
     PlotBack('$position_name', \
              '$r_dir', '$r_file_name', \
              '$g_dir', '$g_file_name', \
              '$b_dir', '$b_file_name', \
              '$output_dir', \
              'prefix', '$PREFIX', \
              'channel_merge', true, \
              'z_projection', false);"

matlab -batch "$CMD"

end_time=$(date +%s)
echo "总耗时: $(($end_time - $start_time)) 秒"
echo "任务完成。"