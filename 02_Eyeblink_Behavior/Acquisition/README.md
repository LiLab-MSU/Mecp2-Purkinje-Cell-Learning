
# Eyeblink Conditioning — Acquisition

This folder contains MATLAB scripts used for stimulus presentation and high-speed video acquisition during delay and trace eyeblink conditioning experiments associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

## Acquisition Scripts

- `EBAOnline_main_v2_Delay.m` — Delay eyeblink conditioning.
- `EBAOnline_main_v2_Trace.m` — Trace eyeblink conditioning.

The general acquisition procedures are the same for both scripts. Select the appropriate script according to the experimental paradigm.

## Hardware and Software Requirements

- MATLAB R2023b or R2025b
- MATLAB Image Acquisition Toolbox
- Appropriate GenTL camera support package and drivers
- MATLAB Support Package for Arduino Hardware
- Arduino Uno
- High-speed camera supporting Mono8 acquisition
- Blue LED for conditioned stimulus (CS) presentation
- Air-puff system for unconditioned stimulus (US) presentation

The acquisition scripts use MATLAB's `videoinput` interface and Arduino digital outputs for camera acquisition and stimulus control.

## Acquisition Instructions

### 1. Camera Configuration

For MATLAB R2023b and R2025b:

1. Open MATLAB and confirm that Image Acquisition Toolbox and the required camera support packages are installed.
2. If available, open the **Image Acquisition** app from the **APPS** tab.
3. Locate the camera in the Hardware Browser and select **Mono8 (default)**.
4. If the camera is not detected, refresh the hardware list and verify that the appropriate drivers and support packages are installed.
5. Start the camera preview and adjust the camera settings.
6. Save the camera configuration if supported.
7. Close the Image Acquisition app.

Camera availability can also be checked programmatically:

```matlab
imaqhwinfo
imaqhwinfo('gentl')
```

The acquisition scripts use the `videoinput` interface. Camera compatibility and acquisition settings should be verified for the installed MATLAB release.

### 2. Organize Experimental Folders

Create folders to store experimental videos using the following laboratory directory structure:

`Video / Mouse_ID / Experiment_Day /`

Experimental day identifiers:

- `A1–A12`: Acquisition
- `E1–E3`: Extinction
- `RA1–RA2`: Reacquisition
  
Set the MATLAB **Current Folder** to the folder where the experimental videos should be saved.

### 3. Run the Acquisition Program

1. Open the appropriate MATLAB script:
   - `EBAOnline_main_v2_Delay.m` for delay conditioning.
   - `EBAOnline_main_v2_Trace.m` for trace conditioning.
2. Verify the camera configuration and Arduino connection.
3. Run the selected script.
4. Click **Start Preview** to inspect the mouse's eye position.
5. Stop the preview if the camera region of interest (ROI) requires adjustment.
6. Adjust `h_Main.h_Video.ROIPosition` in the script as needed.
7. Run the script again and verify that the eye is appropriately positioned.
8. Click **Stim. Protocol**.
9. Enter the experiment name (e.g., `Exp`) when prompted.
10. The acquisition program presents the stimuli and saves grayscale AVI video files.
11. A **Protocol finished** message appears when the programmed trials have completed.

### 4. Acquisition Parameters

Both scripts specify:

- 110 trials per session
- Nominal acquisition rate of 250 frames per second
- Approximately 90% paired CS–US trials and 10% CS-only trials
- Approximately 15–20 seconds between trial starts

**Delay Eyeblink Conditioning**

- Blue LED CS duration: approximately 350 ms
- CS-to-US onset interval: approximately 320 ms
- Air-puff US duration: approximately 30 ms
- CS and US overlap

**Trace Eyeblink Conditioning**

- Blue LED CS duration: approximately 50 ms
- Stimulus-free trace interval: approximately 270 ms
- Air-puff US duration: approximately 30 ms
- CS and US do not overlap

These parameters describe the programmed timing. Actual physical stimulus timing may differ because of hardware and software latency.

### 5. Hardware-Specific Configuration

The acquisition scripts contain laboratory-specific settings:

- Arduino COM port: `COM3`
- Camera ROI and exposure settings
- Camera acquisition frame rate
- Arduino digital pin assignments:
  - `D3`: Blue LED
  - `D9`: Air puff
  - `D11`: TTL synchronization

These settings must be verified before running the scripts on another acquisition system.

The deposited scripts contain configuration inconsistencies involving camera-source variable references and frame-rate assignments. They are retained as the supplied acquisition-code versions and have not been independently validated on another system.

### 6. Video Processing and Behavioral Analysis

The acquisition scripts produce grayscale AVI files for subsequent eyelid-response processing.

The remaining pipeline is organized into:

- `../Processing/` — Video preprocessing, eyelid tracking, and extraction of eyelid movements.
- `../Analysis/` — Conditioned-response detection, eyelid closure quantification, learning curves, and statistical analysis.

The processing and analysis scripts are documented separately.

## Reproducibility

These acquisition scripts are provided to document the experimental procedures associated with this study.

The laboratory uses MATLAB R2023b and R2025b. Before reproducing the experiments, users should confirm MATLAB compatibility, camera configuration, Arduino connectivity, and stimulus timing on their specific hardware.
