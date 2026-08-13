This is a visualization tool developed to enable quality control during the decoding process of image-based spatial transcriptomics (specifically, STARmap and its extensions). 

This tool can overlay .tif (raw or processed fluorescence image), .csv (decoded spot coordinates), .json/.geojson (polygonal boundaries of cell segmentation) into an RGB image, distinguishing the layers by specifying color channels.

This tool is mainly used for auxiliary quality control after large-scale HPC calculations, so the output results need to be viewed with FIJI.

**Yes, this tool is mainly for our own use**

How to use:

In a SLURM system
```bash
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
```

Parameter description: 

R/G/B_DIR: Point to the upper level of Position, such as ./01_data/round001 or ./02_registration; or use the Position wildcard form ./02_registration/*/interm to specify the folder across Positions.

R/G/B_FILENAME: Retrieve file names, supports tif(z-stack), csv(spots table), json/geojson(polygons); allows the use of wildcards, such as "*rawNorm*.tif".

OUTPUT_DIR: OUTPUT_DIR/PlotBack will be created automatically, and all output files are saved in this path.

PREFIX: (Optional) Add a unified prefix before the output file name to facilitate distinguishing the results of different tasks.

Example:
```bash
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
```
