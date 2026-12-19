# Pellet Reaching Analysis

MATLAB and Jupyter Notebook workflow for processing dual-camera (*Above* and *Below*) 3D DeepLabCut pellet-reaching kinematics.

## Repository Contents

* Matlab scripts:


* **`PelletAnalysis.m`** — Main MATLAB script that merges *Above* and *Below* CSV files into 3D coordinates, segments reach and grasp phases, calculates 3D arc lengths and durations, and exports per-mouse Excel summaries.

* **`DataCleaner.m`** — Helper function for NaN interpolation, likelihood filtering, outlier removal, and sub-pixel duplicate jitter (prevents errors in `interparc`).

* **`startendminmax.m`** — Helper function that detects reach start (`s`), end (`e`), maximum extension (`maxind`), and minimum angle (`minind`).

* **`arclength3d.m`** — Helper function that computes 3D Euclidean arc length along `(x, y, z)` coordinates.

* **`Pellet_Reaching_Analysis_Tools.ipynp`** is a Jupyter Notebook for batch DeepLabCut video analysis, CSV extraction, behavioral outcome sorting (`s`, `f`, `d`), daily data compilation (with a `|z| < 2` outlier filter), and 3D trajectory plotting.

## Prerequisites & Dependencies

### DeepLabCut

Follow the official DeepLabCut installation guide (https://deeplabcut.github.io/DeepLabCut/docs/installation.html). There must be separate trained projects for the Above and Below cameras.

### Python 3 (Anaconda or standard Python) with Jupyter Notebook

* Python 3 with the following packages installed:

  * `deeplabcut`(may already be installed if the analysis computer is the same computer used for video labeling).

  * `pandas`

  * `numpy`

  * `scipy`

  * `matplotlib`

### MATLAB

* Must add **`interparc`** by John D'Errico.

## Data Folder Structure

Camera videos/CSVs must be in the following hierarchy before running the pipeline:

```
Experiment_Folder/cohort_and_date
├── above/
│   ├── Mouse_1/
│   │   ├── 010125/
│   │   └── 010225/
│   └── Mouse_2/
└── below/
    ├── Mouse_1/
    │   ├── 010125/
    │   └── 010225/
    └── Mouse_2/

```

## Instructions

### Step 1: Data Acquisition

During data acquisition, record a scoring sheet. This should be in the form of an Excel workbook, organized so that each sheet records the success per trial per mouse over all days. There should be three columns, so that Column A is the date in MMDDYY, B is the video file name, and C is the outcomes (S, F, D, or DNU). 

This is so that when you use the pipeline, Box 4 only copies trials labeled \`s\`, \`f\`, or \`d\` into the divided outcome folders (\`n\` and \`dnu\` are automatically skipped).

### Step 2: Analyze Videos with DeepLabCut using Jupyter Notebook (Box 1)

1. Open `Pellet_Reaching_Analysis_Tools.ipynb`.

2. Run **Box 1** twice: once pointing `basepath` to your `above/` folder (using your *Above* DLC project), and once pointing to your `below/` folder (using your *Below* DLC project).

### Step 3: Extract CSV Files Only (Notebook Box 2)

1. Point `source_directory` to the parent folder containing both `above/` and `below/`.

2. Run **Box 2** to create a  `csvonly` folder that preserves the original subfolder structure.

### Step 4: Run 3D Kinematic Analysis (MATLAB)

1. Open `PelletAnalysis.m` in MATLAB.

2. Set `baseDirectory` to the `csvonly` folder created in Step 2.

3. Run the script. It will save per-trial Reach/Grasp/WholeMovement Excel files and a per-mouse summary (`<mouse>_paw_analysis_resultsavg3d.xlsx`) inside the `below/` mouse folders.

### Step 5: Compile All-Outcome Data (Notebook Box 3)

1. Set `source_base_folder` to your `below/` folder (or an outcome-specific `below/` folder from Step 5).

2. Run **Box 3** to compile all mice into a single `mice_data_zscored.xlsx` workbook.

   * *Note:* Daily summary values exceeding **2 standard deviations** (`|z| >= 2`) from each animal's mean are excluded during compilation.

### Step 6: Separate by Behavioral Outcome (Notebook Box 4)

1. Set `excel_path` to your  scoring sheet (Step 1) and `base_dir` to your `csvonly` folder.

2. Run **Box 4** to sort trial CSVs into `Pellet Reaching s`, `f`, and `d` folders inside a new `...Divided` directory.

3. Repeat **Steps 3 and 4** on each outcome folder to generate outcome-specific summaries.