语法:

sbatch --array=1-1%1 \
    submit_plotback.sh \
    R_DIR \
    R_FILENAME \
    G_DIR \
    G_FILENAME \
    B_DIR \
    B_FILENAME \
    OUTPUT_DIR \
    PREFIX


参数说明:
R/G/B_DIR: 指向Position上一层, 例如 ./01_data/round001 或者 ./02_registration; 或者使用Position通配形式 ./02_registration/*/interm 来跨过Position指定文件夹
R/G/B_FILENAME: 检索文件名，支持tif(z-stack), csv(spots table), json/geojson(polygons); 允许使用通配符, 例如"*rawNorm*.tif"
OUTPUT_DIR: 自动创建OUTPUT_DIR/PlotBack, 所有输出文件保存在该路径
PREFIX: (可选)在输出文件名前增加统一前缀, 便于区分不同任务结果

范例:
sbatch --array=1%256 \
    /gpfs/share/home/2300012260/02_Scripts/05_PlotBack/03_plotBack_v3/submit_plotback.sh \
    /gpfs/share/home/2300012260/01_project/08_projGBM/01_Data/002_spotFindingTest_251104/001_bfDecon/02_registration002_pureSpotiflow \
    allSpots_spotiflow.csv \
    "/gpfs/share/home/2300012260/01_project/08_projGBM/01_Data/002_spotFindingTest_251104/001_bfDecon/02_registration002_pureSpotiflow/*/interm" \
    "*rawNorm_round_1_*.tif" \
    /gpfs/share/home/2300012260/01_project/08_projGBM/01_Data/002_spotFindingTest_251104/001_bfDecon/01_data/round001 \
    "*.tif" \
    /gpfs/share/home/2300012260/01_project/08_projGBM/02_Scripts/00_para_test/005_plotback \
    test