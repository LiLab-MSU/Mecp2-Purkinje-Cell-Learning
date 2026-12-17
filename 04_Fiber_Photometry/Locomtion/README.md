# Locomotion Analysis — Treadmill and Fiber Photometry

This directory contains custom Python scripts for analyzing treadmill locomotion, detecting movement bouts, aligning locomotion with experimental TTL events, and examining the relationship between locomotion and Purkinje-cell calcium activity.

The scripts are associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

## 1. Scripts Included

| Python Script | Description |
|---|---|
| `speedconversion.py` | Converts treadmill encoder voltage recordings into movement speed (cm/s) and displays speed traces with TTL event markers. |
| `findbeginendofbouts_batchanalysis.py` | Batch-processes treadmill recordings, detects locomotion bouts, and aligns each detected bout with the nearest TTL event. |
| `Walking_Ca.py` | Integrates fiber photometry recordings, treadmill measurements, and TTL events to analyze calcium signals alongside locomotion-related measurements. |

## 2. Software Requirements

Python 3 with the following packages:

- NumPy
- pandas
- SciPy
- Matplotlib
- seaborn
- scikit-learn
- openpyxl

Tkinter is used for graphical file-selection interfaces.

Install the required Python packages using:

```bash
python -m pip install numpy pandas scipy matplotlib seaborn scikit-learn openpyxl
```

## 3. Input Data

### Treadmill Recordings

The treadmill analysis scripts use CSV recordings containing:

- `Time` — Recording timestamps.
- `Voltage` — Analog treadmill encoder output.
- `TTL` — Experimental synchronization signal.

The encoder voltage is converted to angular position and then movement speed.

### Fiber Photometry Recordings

`Walking_Ca.py` additionally requires:

- `Fluorescence.csv` — Fiber photometry recordings.
- `Events.csv` — Experimental event timestamps.
- `Treadmill.csv` — Treadmill speed and synchronization recordings.

The combined analysis aligns treadmill and calcium signals using recorded event times.

## 4. Convert Treadmill Voltage to Speed

**Script:** `speedconversion.py`

### Procedure

1. Open a terminal or Python development environment.
2. Navigate to the directory containing the script.
3. Run:

```bash
python speedconversion.py
```

4. Select a treadmill CSV file when prompted.
5. Choose the smoothing method.
6. Specify the smoothing window and downsampling rate.
7. Enter the treadmill wheel radius.
8. The program converts encoder voltage into movement speed and displays the resulting trace.

### Speed Calculation

The script converts encoder voltage into angular position:

```text
Angle (radians) = (Voltage / 5) × 2π
```

Angular velocity is calculated from the unwrapped angular position.

Linear treadmill speed is then calculated as:

```text
Speed (cm/s) = Angular velocity (rad/s) × Wheel radius (cm)
```

### User-Adjustable Parameters

The script provides options for:

- Smoothing method: moving average, Savitzky–Golay, Gaussian, or Butterworth low-pass.
- Smoothing window: default 150 ms.
- Downsampling rate: default 20 Hz.
- Wheel radius: default 8 cm.

The script also removes implausible speed values and interpolates across detected artifacts.

### Output

The program displays a treadmill speed plot with experimental TTL events indicated by vertical markers.

TTL events are identified from rising-edge transitions (0 → 1) in the recorded TTL signal.

## 5. Detect Locomotion Bouts and Align Them with TTL Events

**Script:** `findbeginendofbouts_batchanalysis.py`

This script identifies locomotion bouts from treadmill speed recordings and determines their temporal relationships to experimental TTL events.

### Procedure

1. Open a terminal or Python environment.
2. Run:

```bash
python findbeginendofbouts_batchanalysis.py
```

3. Select the folder containing treadmill CSV recordings.
4. Choose the smoothing method and smoothing window.
5. Specify the downsampling rate and treadmill wheel radius.
6. Enter the locomotion bout-detection parameters.
7. The program processes the CSV recordings in the selected folder.
8. Detected bouts are aligned with the nearest TTL events.
9. Results are saved as Excel files and displayed graphically.

### Locomotion Bout Detection

A locomotion bout is defined using a minimum speed threshold and duration.

The script provides configurable parameters, including:

- Minimum locomotion speed: default 5 cm/s.
- Minimum bout duration: default 2 seconds.
- Minimum interval between bouts: user-adjustable.

These settings should be verified against those used in the reported experiments.

### TTL Alignment

For each detected locomotion bout, the script identifies the closest TTL onset.

The program records:

- Locomotion bout number
- Bout start and end times
- Bout duration
- Mean speed
- Maximum speed
- Closest TTL trial number
- Closest TTL timestamp
- Time difference between bout onset and the nearest TTL event

Bouts beginning more than 15 seconds after the final TTL event are omitted from the alignment Excel output.

### Output

The script generates Excel files named:

`*_bout_ttl_alignment.xlsx`

These files contain locomotion bout measurements and their corresponding TTL-trial alignment information.

The program also displays treadmill speed traces with TTL events and movement-bout boundaries.

## 6. Integrate Locomotion and Calcium Activity

**Script:** `Walking_Ca.py`

This script combines treadmill recordings with fiber photometry data to investigate calcium activity in relation to locomotion and experimental stimulus presentations.

### Procedure

1. Open a terminal or Python environment.
2. Run:

```bash
python Walking_Ca.py
```

3. The graphical interface opens.
4. Select the corresponding:
   - `Fluorescence.csv`
   - `Events.csv`
   - `Treadmill.csv`
5. Select the output directory.
6. Configure the baseline, smoothing, and analysis windows.
7. Run the analysis for a single session or use batch mode for multiple sessions.
8. Review the generated calcium and treadmill measurements, figures, and Excel files.

### Analysis Functions

The program supports:

- Fluorescence preprocessing and reference-channel correction.
- Calculation of ΔF/F and z-scores.
- Alignment of calcium activity to TTL events.
- Calcium-response peak and onset detection.
- Extraction of treadmill signals around experimental events.
- Quantification of locomotion-related measurements.
- Generation of averaged responses and visualization figures.
- Export of trial-level and session-level results.

### Default Photometry Analysis Windows

The supplied script defines:

| Parameter | Time relative to TTL |
|---|---|
| Baseline | −1 to 0 s |
| Full analysis | −1 to 2 s |
| Early response | 0 to 0.320 s |
| Late response | 0.321 to 2.000 s |

These windows should be verified against the experimental timing and reported analysis methods.

## 7. Connection to Fiber Photometry Processing

Locomotion bout alignment can be used to identify movement-associated trials during calcium-response analysis.

The main photometry-processing script in:

`../Processing/photometry_full_suite_deleteruns_puffwithwithoutseperate.py`

can read the locomotion alignment files:

`*_bout_ttl_alignment.xlsx`

It uses the `ClosestTTLTrial` column to identify trials associated with detected locomotion bouts.

When the alignment file is present, these trials can be excluded from the averaged calcium responses.

This workflow helps separate selected calcium-response measurements from periods associated with treadmill locomotion.

## 8. Recommended Analysis Workflow

1. Collect treadmill encoder and TTL recordings.
2. Run `speedconversion.py` to inspect treadmill speed and synchronization events.
3. Run `findbeginendofbouts_batchanalysis.py` to identify locomotion bouts and generate TTL alignment files.
4. Use the resulting alignment files during fiber photometry processing when locomotion-associated trial exclusion is required.
5. Run `Walking_Ca.py` when combined analysis of treadmill measurements and calcium activity is needed.
6. Export and inspect the resulting quantitative measurements and plots.

## 9. Reproducibility Notes

Before applying these scripts to another dataset, verify:

- Python package dependencies.
- Input CSV column names and timestamp formats.
- Treadmill encoder voltage range.
- Wheel radius used for speed conversion.
- Smoothing and downsampling parameters.
- Locomotion speed and duration thresholds.
- TTL event definitions.
- Time alignment between treadmill and photometry recordings.
- Criteria used to exclude locomotion-associated trials.

The scripts are provided to document custom locomotion and calcium-analysis procedures associated with the study. The analysis settings and code versions used to produce the published results should remain traceable.
