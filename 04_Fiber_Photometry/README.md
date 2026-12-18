# Fiber Photometry — Processing and Analysis

This directory contains custom Python and MATLAB scripts for fiber photometry processing, locomotion analysis, and statistical evaluation of Purkinje-cell calcium activity during associative eyeblink conditioning.

The scripts are associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

## 1. Overview

The code is organized into three components:

1. **Processing** — Fluorescence signal processing, TTL alignment, ΔF/F and z-score calculation, and extraction of calcium-response peaks.
2. **Locomotion** — Treadmill speed calculation, locomotion bout detection, and synchronization of locomotion with experimental TTL events.
3. **Analysis** — Statistical evaluation of calcium responses in relation to conditioned-response (CR) percentage, CR amplitude, experimental phase, and genotype.

Together, these scripts support the analysis of Purkinje-cell calcium dynamics during acquisition, extinction, and reacquisition of conditioned eyeblink responses.

## 2. Software Requirements

### Python

Python 3 with the following packages:

- NumPy
- pandas
- SciPy
- Matplotlib
- seaborn
- scikit-learn
- openpyxl
- Tkinter for graphical file-selection interfaces

### MATLAB

MATLAB R2023b and R2025b (RRID: SCR_001622).

The statistical analysis requires the Statistics and Machine Learning Toolbox.

## 3. Directory Structure

```text
04_Fiber_Photometry/
├── Processing/
│   ├── photometry_full_suite_deleteruns_puffwithwithoutseperate.py
│   ├── DATASUMMARYcopy.py
│   └── README.md
├── Locomotion/
│   ├── speedconversion.py
│   ├── findbeginendofbouts_batchanalysis.py
│   ├── Walking_Ca.py
│   └── README.md
├── Analysis/
│   ├── Datatranspose.py
│   ├── PC_Ca2_CRpercent_CRamplitude_FULL_withgenotypecompwithexcel.m
│   └── README.md
└── README.md
```

## 4. Processing

**Directory:** `Processing/`

This folder contains scripts for preprocessing fiber photometry recordings, aligning fluorescence signals with experimental TTL events, and quantifying calcium responses.

The main workflow includes:

- Reading fluorescence recordings and TTL event timestamps.
- Reference-channel correction and baseline estimation.
- Calculation of ΔF/F and z-scores.
- Trial alignment to conditioned-stimulus presentations.
- Separate analysis of light-only and light-plus-air-puff trials.
- Optional exclusion of locomotion-associated trials.
- Extraction of calcium-response peaks and onset times.
- Batch summarization of calcium-response measurements.

### Main Scripts

- `photometry_full_suite_deleteruns_puffwithwithoutseperate.py` — Main photometry-processing pipeline.
- `DATASUMMARYcopy.py` — Consolidates calcium-response peak measurements across experimental sessions.

See [Processing/README.md](Processing/README.md) for detailed instructions.

## 5. Locomotion

**Directory:** `Locomotion/`

This folder contains Python scripts for treadmill speed calculation, locomotion bout detection, and synchronization of locomotion with fiber photometry measurements.

The main workflow includes:

- Conversion of treadmill encoder voltage into speed.
- Smoothing and downsampling treadmill recordings.
- Identification of locomotion bouts.
- Alignment of locomotion bouts with experimental TTL events.
- Generation of locomotion bout and TTL-alignment files.
- Combined analysis of treadmill movement and calcium activity.

### Main Scripts

- `speedconversion.py` — Converts treadmill encoder voltage into locomotion speed.
- `findbeginendofbouts_batchanalysis.py` — Detects locomotion bouts and associates them with TTL events.
- `Walking_Ca.py` — Integrates treadmill and fiber photometry measurements.

See [Locomotion/README.md](Locomotion/README.md) for detailed instructions.

## 6. Analysis

**Directory:** `Analysis/`

This folder contains scripts for organizing calcium-response measurements and examining their relationships with conditioned eyeblink performance.

The analysis includes:

- Preparation and restructuring of Excel datasets.
- Comparisons of calcium-response amplitudes across experimental phases.
- Relationships between calcium activity and CR percentage.
- Relationships between calcium activity and CR amplitude.
- Genotype comparisons between wild-type (WT) and knockout (KO) animals.
- Linear mixed-effects modeling and correlation analysis.
- Generation of statistical summaries and figures.

### Main Scripts

- `Datatranspose.py` — Reformats Excel measurements for downstream analysis.
- `PC_Ca2_CRpercent_CRamplitude_FULL_withgenotypecompwithexcel.m` — Performs calcium–behavior statistical analyses, including genotype comparisons and Excel exports.

See [Analysis/README.md](Analysis/README.md) for detailed instructions.

## 7. Overall Analysis Workflow

The recommended sequence is:

**Step 1 — Photometry processing**

Use `Processing/photometry_full_suite_deleteruns_puffwithwithoutseperate.py` to process raw fluorescence recordings and generate trial-aligned calcium-response measurements.

**Step 2 — Locomotion analysis**

When treadmill recordings are available, use `Locomotion/speedconversion.py` and `Locomotion/findbeginendofbouts_batchanalysis.py` to calculate movement speed and identify locomotion-associated TTL trials.

The resulting bout-alignment files can be used to exclude selected locomotion-associated trials during photometry averaging, when required by the analysis protocol.

**Step 3 — Calcium-response summaries**

Use `Processing/DATASUMMARYcopy.py` to consolidate calcium-response peak measurements from processed experimental sessions.

**Step 4 — Behavioral data integration**

Combine calcium-response measurements with CR percentage and amplitude data generated by the eyeblink-conditioning behavioral analysis pipeline in `../02_Eyeblink_Behavior/`.

**Step 5 — Statistical analysis**

Use `Analysis/Datatranspose.py` when necessary to reformat Excel data, then run `Analysis/PC_Ca2_CRpercent_CRamplitude_FULL_withgenotypecompwithexcel.m` to examine calcium–behavior relationships, genotype differences, and experimental phase effects.

`Locomotion/Walking_Ca.py` provides an additional integrated analysis of treadmill and calcium recordings when required.

## 8. Experimental Conditions

The eyeblink-conditioning experiments include:

- **Acquisition (A1–A12)**
- **Extinction (E1–E3)**
- **Reacquisition (RA1–RA2)**

Photometry recordings distinguish light-only from light-plus-air-puff trials.

The experiment-specific analysis windows, baseline procedures, trial-exclusion criteria, and statistical parameters are described in the README files for the relevant subdirectories.

## 9. Reproducibility

The scripts are provided to document custom processing and analysis procedures associated with the study.

Before reproducing the results, users should verify:

- Software versions and required Python packages.
- Input fluorescence and TTL event formats.
- Reference-channel correction and baseline procedures.
- Timing of conditioned and unconditioned stimuli.
- Calcium-response analysis windows.
- Locomotion detection and exclusion criteria.
- Experimental phase and genotype assignments.
- Correspondence between analysis parameters and the reported manuscript results.

The scripts and parameters used to generate the published results should remain traceable. Any modified or updated code versions should be documented and validated separately.
