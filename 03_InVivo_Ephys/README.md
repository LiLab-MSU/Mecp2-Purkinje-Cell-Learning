# In Vivo Extracellular Electrophysiology — Data Processing and Spike Analysis

This directory contains custom MATLAB scripts used for preprocessing in vivo extracellular recordings and analyzing cerebellar Purkinje-cell simple spikes (SmSpk) and complex spikes (CxSpk).

The scripts are associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

## 1. Scripts Included

| MATLAB Script | Description |
|---|---|
| `invivotxtsperatetestbatchanalysisthreelines.m` | Batch-processes exported electrophysiology text files into three numeric columns: time, TTL signal, and extracellular recording signal. |
| `ephfilters_simple_spike.m` | Detects negative-going simple-spike candidates, extracts spike waveforms, calculates firing-related measurements, and supports TTL-aligned analysis. |
| `ephfilters_complex_spike.m` | Detects positive-going complex-spike candidates using configurable thresholds and waveform criteria, with optional TTL-aligned analysis. |

## 2. Software Requirements

- MATLAB R2023b or R2025b (RRID: SCR_001622)
- MATLAB Signal Processing Toolbox

The scripts use functions including `butter`, `filtfilt`, `findpeaks`, and `designfilt`.

## 3. Overview of the Analysis Workflow

The processing workflow consists of three main stages:

1. Export extracellular recordings from the acquisition software.
2. Reformat the exported data into numeric columns.
3. Detect and analyze simple spikes or complex spikes using the appropriate MATLAB script.

The analysis scripts can produce spike timing measurements, firing-rate information, interspike interval distributions, waveform plots, and TTL-aligned responses.

## 4. Export Electrophysiology Recordings

1. Open the recorded electrophysiological data in the acquisition software.
2. Export the recordings as text (`.txt`) files.
3. Use milliseconds for the exported time axis.
4. Include the TTL synchronization signal when stimulus-aligned analysis is required.

The three-column analysis format is:

| Column | Data |
|---|---|
| 1 | Time (ms) |
| 2 | TTL signal |
| 3 | Extracellular recording signal |

Additional extracellular recording channels may be included in subsequent columns if supported by the analysis script.

## 5. Preprocess Exported Text Files

**Script:** `invivotxtsperatetestbatchanalysisthreelines.m`

This script reformats exported text data into three numerical columns.

### Procedure

1. Open MATLAB.
2. Open `invivotxtsperatetestbatchanalysisthreelines.m`.
3. Run the script.
4. Select the folder containing the original exported `.txt` files.
5. The program processes the files in the selected folder. If none are found there, it searches subfolders.
6. The script extracts three numeric values from each valid line.
7. Cleaned files are saved in a `SplitResults` folder beside the corresponding input files.

### Output

Each cleaned file is named:

`originalfilename_split.txt`

The output contains:

```text
Time_ms    TTL    Current_mV
```

### Important Notes

- The parser expects numeric values containing exactly six digits after the decimal point.
- Lines that do not match the expected format may be skipped.
- Confirm that the resulting three columns correspond to the correct recorded channels.
- Verify signal units against the acquisition software before subsequent analysis.

## 6. Simple-Spike Detection and Analysis

**Script:** `ephfilters_simple_spike.m`

This script detects negative-going extracellular simple-spike candidates and performs firing-related analyses.

### Procedure

1. Open `ephfilters_simple_spike.m` in MATLAB.
2. Run the script.
3. Select the folder containing the cleaned electrophysiology `.txt` files.
4. Enter the recording sampling frequency.
5. Select the filtering method.
6. Specify the frequency cutoffs.
7. Choose whether to apply a 60 Hz notch filter.
8. Select the spike-detection threshold method.
9. Enter the simple-spike refractory period.
10. Enable TTL-aligned analysis if required.
11. Enter the pre-stimulus window, post-stimulus window, and PSTH bin size.
12. Review the generated spike detections, waveforms, and firing-related outputs.

### Suggested Simple-Spike Parameters

| Parameter | Suggested Setting |
|---|---|
| Sampling rate | 40,000 Hz |
| Filter | Band-pass |
| Band-pass range | 300–3,000 Hz |
| Notch filter | 60 Hz, if required |
| Threshold method | Standard-deviation multiplier |
| Threshold multiplier | Approximately 4–5 SD |
| Refractory period | 1–2 ms |

These are example laboratory settings. The specific values used for each recording should be documented and verified against the final analysis.

### Simple-Spike Analysis

The script supports:

- Band-pass or high-pass filtering.
- Optional 60 Hz notch filtering.
- Negative-going spike detection.
- Spike waveform extraction.
- Spike timing and interspike interval analysis.
- Firing-rate measurements.
- Stimulus-aligned spike analysis.
- Generation of spike-detection figures and exported results.

## 7. Complex-Spike Detection and Analysis

**Script:** `ephfilters_complex_spike.m`

This script detects positive-going complex-spike candidates using configurable filtering and thresholding procedures.

It provides a basic threshold-based detection mode and a more selective mode incorporating waveform characteristics.

### Procedure

1. Open `ephfilters_complex_spike.m` in MATLAB.
2. Run the script.
3. Select the folder containing the cleaned electrophysiology `.txt` recordings.
4. Enter the sampling rate.
5. Select the filtering method.
6. Enter the appropriate frequency cutoffs.
7. Choose whether to apply a 60 Hz notch filter.
8. Select the threshold method.
9. Choose the complex-spike detection mode.
10. Enter the refractory period.
11. Enable TTL-aligned analysis if required.
12. Enter the pre-stimulus window, post-stimulus window, and PSTH bin size.
13. Review the generated results and detected complex-spike waveforms.

### Suggested Complex-Spike Parameters

| Parameter | Suggested Setting |
|---|---|
| Sampling rate | 40,000 Hz |
| Filter | Band-pass |
| Band-pass range | 30–3,000 Hz |
| Notch filter | 60 Hz, if required |
| Threshold method | Standard-deviation multiplier |
| Threshold multiplier | Approximately 3–4 SD |
| Detection mode | Automatic waveform/shape screening |
| Refractory period | 15 ms |
| Pre-stimulus window | 1 s |
| Post-stimulus window | 2 s |
| PSTH bin size | 0.02 s |

These parameters are based on the laboratory's analysis instructions. Users should verify the settings corresponding to the reported experimental data.

### Complex-Spike Analysis

The script supports:

- Signal filtering and noise reduction.
- Positive-going candidate-spike detection.
- Configurable spike-detection thresholds.
- Optional waveform and spikelet-based screening.
- Complex-spike refractory-period constraints.
- Spike waveform extraction and visualization.
- Spike timing and interspike interval analysis.
- TTL-aligned spike analysis.
- Export of analysis measurements and figures.

## 8. TTL-Aligned Analysis

The simple-spike and complex-spike analysis scripts support alignment of electrophysiological activity to TTL events.

TTL synchronization signals are stored in the second column of the processed recordings.

The user can specify:

- Pre-stimulus recording window.
- Post-stimulus recording window.
- PSTH bin width.

For example, the laboratory's complex-spike instructions specify:

- Pre-stimulus window: 1 s
- Post-stimulus window: 2 s
- PSTH bin width: 20 ms

The resulting analyses can be used to examine stimulus-associated changes in neuronal firing.

TTL detection thresholds and event timing should be verified against the recorded synchronization signals.

## 9. Example Analysis Workflow

1. Export recordings as `.txt` files with time in milliseconds.
2. Run `invivotxtsperatetestbatchanalysisthreelines.m`.
3. Verify the cleaned time, TTL, and electrophysiological signal columns.
4. Run `ephfilters_simple_spike.m` to identify and analyze simple-spike candidates.
5. Run `ephfilters_complex_spike.m` to identify and analyze complex-spike candidates.
6. Review waveforms and spike-detection results.
7. Inspect firing-rate measurements and TTL-aligned responses.
8. Retain the outputs used to generate the reported experimental figures and statistics.

## 10. Reproducibility and Quality Control

The scripts are provided to document the custom analysis procedures associated with the study.

Before reproducing the analysis, verify:

- MATLAB version and toolbox availability.
- Input file structure and signal units.
- Recording sampling rate.
- Correct simple-spike and complex-spike waveform polarity.
- Filtering and notch-filter settings.
- Detection thresholds and refractory periods.
- Complex-spike waveform-selection criteria.
- TTL synchronization thresholds.
- PSTH settings and stimulus-alignment windows.

Spike identification should be validated using extracellular waveform morphology and recording quality. Threshold-based detection alone does not establish definitive simple-spike or complex-spike identity.

The deposited scripts should correspond to the versions used to generate the published results. Any corrections or updated versions should be documented and validated separately.
