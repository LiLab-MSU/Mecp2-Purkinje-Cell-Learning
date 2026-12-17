
# Fiber Photometry — Data Processing

This directory contains custom Python scripts for processing fiber photometry recordings acquired during delay and trace eyeblink conditioning experiments associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

The processing workflow extracts trial-aligned calcium signals, calculates ΔF/F and z-scores, separates light-only and light-plus-air-puff trials, and summarizes calcium-response amplitudes.

## 1. Scripts Included

| Python Script | Description |
|---|---|
| `photometry_full_suite_deleteruns_puffwithwithoutseperate.py` | Main photometry analysis pipeline for fluorescence processing, TTL alignment, signal normalization, trial classification, and calcium-response quantification. |
| `DATASUMMARYcopy.py` | Batch summary script for extracting and consolidating calcium-response peaks from processed photometry data. |

## 2. Software Requirements

Python 3 with the following packages:

- NumPy
- pandas
- SciPy
- Matplotlib
- seaborn
- scikit-learn
- openpyxl

Tkinter is used for graphical file-selection dialogs and must be available in the Python environment.

To install the main Python dependencies:

```bash
python -m pip install numpy pandas scipy matplotlib seaborn scikit-learn openpyxl
```

## 3. Input Data

The main photometry script requires:

- `Fluorescence.csv` — Raw fluorescence recordings and associated timestamps.
- `Events.csv` — Recorded TTL events and timestamps.
- A user-selected output directory.

The script identifies TTL events using the recorded `Input4` channel with `State = 0`.

For experiments involving locomotion-related trial exclusions, an optional file named:

`*_bout_ttl_alignment.xlsx`

can be used to identify trials associated with locomotion bouts.

The script reads the `ClosestTTLTrial` column when this exclusion file is available.

## 4. Run the Main Photometry Processing Script

**Script:** `photometry_full_suite_deleteruns_puffwithwithoutseperate.py`

### Procedure

1. Open a terminal or Python development environment.
2. Navigate to the directory containing the script.
3. Run:

```bash
python photometry_full_suite_deleteruns_puffwithwithoutseperate.py
```

4. Select the `Fluorescence.csv` recording when prompted.
5. Select the corresponding `Events.csv` file.
6. Choose an output folder.
7. Confirm the desired baseline correction, smoothing, and analysis settings.
8. Run the analysis.
9. Review the generated figures and Excel files.

## 5. Photometry Signal Processing

The main script includes methods for:

- Fluorescence signal processing and reference-channel correction.
- Baseline estimation, including optional asymmetric reweighted penalized least squares (arPLS).
- Calculation of ΔF/F.
- Baseline normalization and z-score calculation.
- Alignment of fluorescence signals to TTL events.
- Detection of calcium-response peaks and onset times.
- Generation of trial-level and averaged photometry traces.

### Analysis Windows

The supplied script defines the following windows relative to TTL onset:

| Parameter | Time |
|---|---|
| Baseline | −1 to 0 s |
| Full analysis | −1 to 2 s |
| Early response | 0 to 0.320 s |
| Late response | 0.321 to 2.000 s |

These windows should correspond to the experimental stimulus timing and analysis parameters used in the reported study.

## 6. Light-Only and Light-Plus-Puff Trials

The script analyzes two trial categories separately.

### Light + Puff

Trials in which the conditioned stimulus (light) is followed by an air-puff unconditioned stimulus.

### Light Only

Trials in which the light stimulus is presented without an air puff.

The script designates every tenth trial (10, 20, 30, ..., 110) as light-only trials.

Separate averages are generated for the two trial categories.

Example output filenames include:

- `*_LIGHT_PUFF_averaged.xlsx`
- `*_LIGHT_ONLY_averaged.xlsx`

These files contain averaged calcium-response measurements used for subsequent analysis.

## 7. Exclusion of Locomotion-Associated Trials

For experiments involving treadmill recordings, the script can exclude locomotion-associated trials from averaged photometry responses.

An optional file named:

`*_bout_ttl_alignment.xlsx`

provides the relevant TTL trial identifiers.

The script uses the `ClosestTTLTrial` column to identify trials associated with movement.

When the file is present and correctly formatted, the identified trials are excluded from averaging.

The procedures used for trial exclusion should match those applied to generate the reported experimental results.

## 8. Batch Summary of Calcium-Response Peaks

**Script:** `DATASUMMARYcopy.py`

This script collects quantitative calcium-response measurements from multiple experimental folders.

### Procedure

1. Open the terminal or Python environment.
2. Navigate to the directory containing the script.
3. Run:

```bash
python DATASUMMARYcopy.py
```

4. Select the root directory containing the processed experiment folders.
5. The script searches for channel folders containing `_CH` in their names.
6. It identifies the processed files:
   - `*_LIGHT_ONLY_averaged.xlsx`
   - `*_LIGHT_PUFF_averaged.xlsx`
7. Calcium-response peaks are extracted from each file.
8. Results are combined into a summary Excel workbook.

### Output

`summary_peaks.xlsx`

### Peak Calculation

For each averaged calcium-response trace, the script calculates the mean of the four highest values within each analysis window.

The following measurements are generated:

- Early ΔF/F peak
- Late ΔF/F peak
- Early z-score peak
- Late z-score peak

### Summary Analysis Windows

The summary script defines slightly different windows from the main photometry script:

- Early response: 0–0.35 s
- Late response: greater than 0.35–2.0 s

These windows are explicitly implemented in `DATASUMMARYcopy.py`.

The resulting summary values can be used for subsequent statistical comparisons and integration with eyeblink-conditioning measurements.

## 9. Processing Workflow

The overall workflow is:

1. Acquire fluorescence and TTL event recordings.
2. Run `photometry_full_suite_deleteruns_puffwithwithoutseperate.py`.
3. Extract trial-aligned ΔF/F and z-score signals.
4. Separate light-only and light-plus-puff trials.
5. Apply locomotion-associated trial exclusions when appropriate.
6. Generate averaged photometry traces.
7. Run `DATASUMMARYcopy.py`.
8. Export calcium-response peak summaries to `summary_peaks.xlsx`.
9. Use these summaries for subsequent statistical analysis.

## 10. Reproducibility Notes

Before applying this workflow to another dataset, verify:

- Python environment and package dependencies.
- Fluorescence and event CSV formats.
- TTL event channel and state definitions.
- Baseline and response windows.
- Signal correction and smoothing parameters.
- Trial classification and exclusion criteria.
- Consistency between processing and summary analysis windows.

The scripts are provided to document custom fiber photometry processing associated with the study. The specific parameters and versions used for the published analyses should remain traceable.
