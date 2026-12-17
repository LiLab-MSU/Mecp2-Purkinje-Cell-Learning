# Eyeblink Conditioning — Video Processing

This directory contains custom MATLAB scripts for processing high-speed video recordings collected during delay and trace eyeblink conditioning experiments associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

The processing pipeline extracts eyelid-response signals from grayscale AVI recordings, normalizes the signals, and saves the results as MATLAB `.mat` files for subsequent behavioral analysis.

## 1. Software Requirements

- MATLAB R2023b or R2025b (RRID: SCR_001622)
- MATLAB Image Processing Toolbox

The processing scripts use functions including `VideoReader`, `strel`, `imdilate`, `graythresh`, and `imhist`.

## 2. Files Included

| MATLAB File | Description |
|---|---|
| `funVideoProcess.m` | Extracts eyelid-response signals from video frames using image thresholding and morphological processing. |
| `funStandardization.m` | Normalizes extracted eyelid-response signals. |
| `funFileSort.m` | Sorts video files in numerical order. |
| `funVideotransfertoData.m` | Converts AVI recordings into normalized MATLAB `.mat` data. |
| `funBatchvideo_Adopted2.m` | Batch-processes multiple experimental sessions. |
| `ALLINONE_funPlotProcessFlashOnly.m` | Integrated video-processing pipeline for extinction (flash-only) experiments. |
| `estimateBestThreshold.m` | Estimates an image-intensity threshold for eyelid detection. |
| `funPlotProcess_Adopted.m` | Processes and plots eyelid-response traces from an individual experimental session. |
| `funPlotProcess_withfigure.m` | Processes or loads data from one session and displays individual and average eyelid-response traces. |

## 3. Experimental Data Organization

Organize video recordings using the following directory structure:

```text
Eyeblink_Program/
├── Video/
│   ├── Mouse_01/
│   │   ├── Mouse_01-A1/
│   │   ├── ...
│   │   ├── Mouse_01-A12/
│   │   ├── Mouse_01-E1/
│   │   ├── Mouse_01-E2/
│   │   ├── Mouse_01-E3/
│   │   ├── Mouse_01-RA1/
│   │   └── Mouse_01-RA2/
│   └── Mouse_02/
├── Data/
└── VideoProcessing/
```

Experimental session identifiers:

- **A1–A12:** Acquisition
- **E1–E3:** Extinction
- **RA1–RA2:** Reacquisition

Each animal has separate experimental session folders containing grayscale AVI recordings.

If example videos and their processed results are provided, the corresponding processed MATLAB data files are stored in the `Data` folder.

## 4. Image Threshold Selection

Before processing videos, determine an appropriate image-intensity threshold for detecting eyelid movements.

Run:

`estimateBestThreshold.m`

### Procedure

1. Open `estimateBestThreshold.m` in MATLAB.
2. Run the function.
3. Select an example AVI video when prompted.
4. The program estimates candidate thresholds using:
   - Otsu's method
   - Histogram-valley analysis
   - Image contrast slope
5. The program displays the candidate thresholds, recommended value, and intensity histogram.
6. Inspect the results and select an appropriate threshold for processing.

The supplied `funVideoProcess.m` uses the following threshold:

```matlab
bw = frame > 180;
```

The threshold value (`180`) may be adjusted when appropriate for the recording conditions.

**Important:** The threshold should remain consistent with the settings used to generate the reported experimental data. Extinction recordings should be processed using threshold settings compatible with the corresponding acquisition baseline.

The integrated flash-only processor contains its own video-processing function and threshold setting. Changing the threshold in the separate `funVideoProcess.m` does not automatically update the integrated script.

## 5. Processing an Individual Experimental Session

Two scripts can be used to process and visualize an individual session:

- `funPlotProcess_Adopted.m`
- `funPlotProcess_withfigure.m`

### Procedure

1. Open the selected MATLAB script.
2. Verify the project directory settings if required.
3. Run the script.
4. Select the experimental session folder containing the AVI recordings.
5. If the processed `.mat` file does not already exist, the program converts the videos into normalized eyelid-response traces.
6. Individual trial traces and the average response trace are displayed.
7. The processed results are saved in the project's `Data` folder.

Output files are named:

`V_yourvideoname.mat`

For example:

`V_Mouse_01-A1.mat`

**Note:** The uploaded `funPlotProcess_Adopted.m` contains a machine-specific project directory that may need to be updated for another computer.

The uploaded `funPlotProcess_withfigure.m` automatically determines the project directory from the selected session folder.

## 6. Batch Processing of Acquisition and Reacquisition Data

For batch processing, use:

`funBatchvideo_Adopted2.m`

### Procedure

1. Open `funBatchvideo_Adopted2.m` in MATLAB.
2. Run the batch-processing function.
3. When prompted, select the main `Video` folder containing the animal subfolders.
4. The program identifies experimental session folders.
5. The videos are converted into normalized eyelid-response traces.
6. Processed data are saved in the `Data` directory located beside the selected `Video` folder.

Output files follow the naming convention:

`V_yourvideoname.mat`

The batch-processing program uses the following functions:

- `funVideotransfertoData.m`
- `funVideoProcess.m`
- `funStandardization.m`
- `funFileSort.m`

### Important Notes

The supplied batch processor recognizes acquisition, extinction, and reacquisition folder names.

However, **extinction data should not be processed using standard session normalization for the final analysis**. Extinction recordings require the separate A12-based normalization described in Section 7.

The uploaded file `funBatchvideo_Adopted2.m` declares the primary function `funBatchvideo_AnalyzeAll`. The MATLAB filename and function declaration should be reconciled in a tested version before executing the function by name.

The batch processor skips existing processed `.mat` files.

## 7. Processing Extinction (Flash-Only) Data

Extinction experiments (E1–E3) are processed using:

`ALLINONE_funPlotProcessFlashOnly.m`

This is the integrated flash-only processing pipeline used in the study.

Unlike acquisition and reacquisition data, extinction recordings are normalized using the final acquisition session (**A12**) as the reference baseline.

### Procedure

1. Open `ALLINONE_funPlotProcessFlashOnly.m` in MATLAB.
2. Run the function.
3. Select the main `Video` folder containing the animal directories.
4. The script automatically identifies each animal's A12 baseline folder.
5. Reference eyelid-response traces are extracted from the A12 recordings, excluding every tenth trial.
6. The program identifies the extinction recording folders.
7. Extinction videos are processed using the A12-derived normalization parameters.
8. The processed `.mat` files are saved in the project's `Data` folder.

### Important Notes

- The integrated script includes its own video-processing, normalization, and numerical-sorting functions.
- The integrated script uses an image-intensity threshold of `180`.
- Threshold settings should be consistent with those used for the corresponding acquisition session.
- The uploaded script searches for E1–E10 folders, although the study uses E1–E3.
- If extinction recordings were initially processed by the standard batch processor, regenerate their final processed data using the integrated flash-only pipeline.
- Preserve original results when necessary for reproducibility and verify the newly generated files before downstream analysis.

## 8. Viewing Processed Eyeblink Responses

Processed eyelid traces can be visualized using:

- `funPlotProcess_Adopted.m`
- `funPlotProcess_withfigure.m`

### Procedure

1. Open the selected plotting script.
2. Select the desired experimental session folder.
3. The script loads the existing processed `.mat` file or generates one if necessary.
4. The program displays individual trial traces and the average eyelid-response trace.

These figures can be used to inspect eyelid-response variability and identify potential recording artifacts.

## 9. Processing Output

The primary output is a MATLAB `.mat` file containing:

`EyeblinkData`

This variable contains normalized eyelid-response traces for individual trials.

The main processing workflow consists of:

1. Reading AVI video recordings.
2. Applying image-intensity thresholding.
3. Performing morphological processing.
4. Extracting frame-by-frame eyelid-response signals.
5. Normalizing the signals.
6. Saving the processed traces as MATLAB data files.

The processed data are subsequently used to calculate conditioned-response percentages, eyelid closure amplitudes, learning curves, extinction performance, and reacquisition performance.

These downstream calculations are documented separately in the `../Analysis/` directory.

## 10. Reproducibility Notes

The processing scripts document the MATLAB-based eyelid-response extraction procedures used for delay and trace eyeblink conditioning.

Before applying the scripts to another dataset, verify:

- MATLAB version and Image Processing Toolbox availability.
- Correct project directory and video folder structure.
- Appropriate image-intensity threshold.
- Consistent acquisition and extinction processing settings.
- Correct normalization method.
- Required helper functions and filename compatibility.

The supplied code contains laboratory-specific directory references and some differences between file names and declared primary function names. These should be checked before running the code on another system.

The code versions and parameter settings used to generate the published results should remain traceable. Any updated or corrected versions should be documented and validated separately.
