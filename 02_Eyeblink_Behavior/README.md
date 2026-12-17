# Eyeblink Conditioning — Experimental and Analysis Pipeline

This directory contains custom MATLAB scripts used for delay and trace eyeblink conditioning experiments associated with the manuscript:

**MeCP2 is Necessary in Cerebellar Purkinje Cells for Precise Network Dynamics During Associative Motor Learning**

## Software

MATLAB R2023b and R2025b (RRID: SCR_001622).

## Experimental Sessions

- **A1–A12:** Acquisition
- **E1–E3:** Extinction
- **RA1–RA2:** Reacquisition

## Workflow

The code is organized into three stages:

### 1. Acquisition

**Directory:** `Acquisition/`

Contains MATLAB scripts for delay and trace eyeblink conditioning, including stimulus presentation, Arduino control, and high-speed video acquisition.

See [Acquisition/README.md](Acquisition/README.md) for detailed instructions.

### 2. Video Processing

**Directory:** `Processing/`

Contains MATLAB scripts for image thresholding, eyelid-response extraction, signal normalization, and conversion of AVI recordings into processed MATLAB data.

Extinction recordings are processed using the A12 acquisition session as a normalization reference.

See [Processing/README.md](Processing/README.md) for detailed instructions.

### 3. Behavioral Analysis

**Directory:** `Analysis/`

Contains MATLAB scripts for calculating conditioned-response (CR) percentage, eyelid closure amplitude, response latency, and generating behavioral trace visualizations.

See [Analysis/README.md](Analysis/README.md) for detailed instructions.

## Data Flow

**AVI recordings → Eyelid-response extraction → Normalized `V_*.mat` files → Behavioral measurements and figures**

## Reproducibility

The scripts document the acquisition, processing, and analysis procedures associated with the study. Users should consult the README file in each directory for software requirements, execution instructions, processing parameters, and hardware-specific configurations.
