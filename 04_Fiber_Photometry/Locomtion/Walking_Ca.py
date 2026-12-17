# ======================================================================
# =========================  Walking_Ca.py  =============================
# ======================================================================
# Fiber Photometry + Treadmill Synchronization (Version A, CLEAN BUILD)
# ======================================================================

import os
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import seaborn as sns

from scipy.optimize import curve_fit
from scipy.signal import savgol_filter, medfilt
from scipy.ndimage import gaussian_filter1d
from sklearn.linear_model import HuberRegressor

import tkinter as tk
from tkinter import filedialog, messagebox
from datetime import datetime

# ======================================================================
# ========================== PREFIX EXTRACTOR ===========================
# ======================================================================

def extract_prefix_from_path(path):
    """
    Extracts the session folder name.
    Example:
        /Users/.../2025_07_17-08_30_13/Fluorescence.csv
    → "2025_07_17-08_30_13"
    """
    folder = os.path.dirname(path)
    return os.path.basename(folder)

# ======================================================================
# ====================== GLOBAL SETTINGS ================================
# ======================================================================

SMOOTH_METHOD = "None"
GAUSS_SIGMA = 0.0
SAVGOL_WIN = 31
SAVGOL_POLY = 3
MEDIAN_KERNEL = 15

USE_ARPLS = False

ONSET_METHOD = "10%"
THRESH_N = 10.0

baseline_window = (-1.0, 0.0)
analysis_window = (-1.0, 2.0)
window1 = (0.0, 0.320)
window2 = (0.321, 2.000)

SAVE_PNG_OPTION = "Both"
COMPUTE_AVERAGES = True

CUSTOM_TICKS = True
TICK_STEP = 0.1

# ======================================================================
# ====================== TREADMILL LOADER (VERSION A) ==================
# ======================================================================

def load_treadmill(path):
    """
    Expected treadmill CSV format:
        Time, Voltage, TTL
    Output:
        Time (s), speed, ttl
    """
    df = pd.read_csv(path)
    df.columns = df.columns.str.strip()

    # Convert timestamp → seconds
    if df["Time"].dtype == object:
        t = pd.to_datetime(df["Time"], format="%H:%M:%S.%f")
        df["Time"] = (t - t.iloc[0]).dt.total_seconds()
    else:
        df["Time"] = df["Time"].astype(float)

    df.rename(columns={
        "Voltage": "speed",
        "TTL": "ttl"
    }, inplace=True)

    return df[["Time", "speed", "ttl"]]

# ======================================================================
# ==================== TREADMILL SEGMENT FUNCTIONS =====================
# ======================================================================

def get_treadmill_trial_segment(df_tread, start_time, window):
    """
    Extract treadmill speed + TTL inside Ca analysis window.
    """
    w0, w1 = window
    mask = (df_tread["Time"] >= start_time + w0) & \
           (df_tread["Time"] <= start_time + w1)

    seg = df_tread.loc[mask]
    if seg.empty:
        return None

    return {
        "t_time": seg["Time"].values - start_time,
        "speed":  seg["speed"].values,
        "ttl":    seg["ttl"].values
    }


def summarize_treadmill(seg):
    """
    Compute treadmill summary for Excel row 0.
    Speed-based metrics.
    """
    if seg is None:
        return {
            "Tread_AvgSpeed": np.nan,
            "Tread_MaxSpeed": np.nan,
            "Tread_LocoFraction": np.nan
        }

    speed = seg["speed"]
    ttl   = seg["ttl"]

    return {
        "Tread_AvgSpeed": float(np.mean(speed)),
        "Tread_MaxSpeed": float(np.max(speed)),
        "Tread_LocoFraction": float(np.mean(ttl))
    }
# ======================================================================
# ========================== SMOOTHING =================================
# ======================================================================

def apply_smoothing(signal):
    """Apply smoothing according to GUI selection."""
    global SMOOTH_METHOD, GAUSS_SIGMA, SAVGOL_WIN, SAVGOL_POLY, MEDIAN_KERNEL

    if SMOOTH_METHOD == "None":
        return signal

    if SMOOTH_METHOD == "Gaussian":
        return gaussian_filter1d(signal, sigma=float(GAUSS_SIGMA))

    if SMOOTH_METHOD == "SavGol":
        win = int(SAVGOL_WIN)
        if win % 2 == 0:
            win += 1
        poly = min(int(SAVGOL_POLY), win - 1)
        return savgol_filter(signal, win, poly)

    if SMOOTH_METHOD == "Median":
        k = int(MEDIAN_KERNEL)
        if k % 2 == 0:
            k += 1
        return medfilt(signal, k)

    return signal

# ======================================================================
# =========================== BASELINE =================================
# ======================================================================

def arpls_baseline(y, lam=1e5, ratio=1e-6, itermax=100):
    """arPLS baseline (fallback when ISOS fitting fails)."""
    L = len(y)
    D = np.diff(np.eye(L), 2)
    H = lam * (D.T @ D)
    w = np.ones(L)

    for _ in range(itermax):
        W = np.diag(w)
        Z = np.linalg.solve(W + H, w * y)
        d = y - Z
        w_new = np.where(d > 0, ratio, 1)
        if np.linalg.norm(w - w_new) < 1e-3:
            break
        w = w_new

    return Z

def biexponential(x, a, b, c, d):
    return a*np.exp(-b*x) + c*np.exp(-d*x)

def isos_biexponential_fit(time, gcamp, isos):
    """
    Fit ISOS → scale to GCAMP using Huber regression.
    Returns scaled baseline + fitted ISOS.
    """
    p0 = [np.max(isos), 1e-4, np.min(isos), 1e-4]
    params, _ = curve_fit(biexponential, time, isos, p0=p0, maxfev=20000)
    isos_fit = biexponential(time, *params)

    huber = HuberRegressor()
    huber.fit(isos_fit.reshape(-1,1), gcamp)
    scaled = huber.predict(isos_fit.reshape(-1,1))

    return scaled, isos_fit

# ======================================================================
# ============================= FILE LOADERS ============================
# ======================================================================

def load_fluorescence(path):
    """
    Load Fluorescence.csv (finos format: first row = header, second row = column names)
    Converts TimeStamp (ms) → Time (s)
    """
    df = pd.read_csv(path, skiprows=1)
    df.columns = df.columns.str.strip()
    df["Time"] = df["TimeStamp"] / 1000.0
    return df

def load_ttl(path):
    """
    Load Events.csv
    Converts TimeStamp (ms) → Time (s)
    """
    df = pd.read_csv(path)
    df.columns = df.columns.str.strip()
    df["Time"] = df["TimeStamp"] / 1000.0
    return df

# ======================================================================
# ========================== TTL DETECTION ===============================
# ======================================================================

def get_ttl_start_times(ttl_df):
    """
    TTL for Ca2+ is falling-edge: 1 → 0.
    Only use Name == 'Input4'.
    """
    df = ttl_df[ttl_df["Name"] == "Input4"]
    state = df["State"].values
    time  = df["Time"].values

    idx = np.where((state[:-1] == 1) & (state[1:] == 0))[0]
    return time[idx + 1]
# ======================================================================
# ====================== DFF + Z-SCORE PROCESSING ======================
# ======================================================================

def compute_dff_and_zscore(full_fluo_df, trial_df, ch470, ch410, ttl_time):
    """Compute smoothed dF/F, z-score, and TTL-aligned time vector."""

    time_trial = trial_df["Time"].values
    gcamp_raw  = trial_df[ch470].values
    isos_raw   = trial_df[ch410].values

    # Smoothed trial signals
    gcamp = apply_smoothing(gcamp_raw)

    # Smooth full traces for baseline
    full_time  = full_fluo_df["Time"].values
    full_gcamp = apply_smoothing(full_fluo_df[ch470].values)
    full_isos  = apply_smoothing(full_fluo_df[ch410].values)

    # Baseline fit
    try:
        if USE_ARPLS:
            baseline_full = arpls_baseline(full_gcamp)
        else:
            baseline_full, _ = isos_biexponential_fit(full_time, full_gcamp, full_isos)
    except:
        baseline_full = arpls_baseline(full_gcamp)

    # Interpolate baseline for the trial window
    baseline_interp = np.interp(time_trial, full_time, baseline_full)

    # dF/F computation
    dff = (gcamp - baseline_interp) / baseline_interp * 100.0

    # Z-score using baseline window
    b0 = ttl_time + baseline_window[0]
    b1 = ttl_time + baseline_window[1]
    mask = (trial_df["Time"] >= b0) & (trial_df["Time"] <= b1)

    base_mean = float(np.mean(dff[mask]))
    base_std  = float(np.std(dff[mask]))

    z = (dff - base_mean) / base_std

    # Align time such that TTL onset = 0
    aligned_t = time_trial - ttl_time

    return aligned_t, dff, z, baseline_interp


# ======================================================================
# ============================== PEAKS =================================
# ======================================================================

def compute_peak(time, sig, window):
    """Return (peak_value, peak_time) inside a time window."""
    w0, w1 = window
    m = (time >= w0) & (time <= w1)
    if not np.any(m):
        return np.nan, np.nan

    seg = sig[m]
    tseg = time[m]
    idx = np.argmax(seg)
    return float(seg[idx]), float(tseg[idx])


def onset_10pct(time, signal, window, peak_value, baseline):
    """Onset = time reaching 10% of (peak - baseline)."""
    threshold = baseline + 0.1 * (peak_value - baseline)
    w0, w1 = window

    m = (time >= w0) & (time <= w1)
    seg = signal[m]
    tseg = time[m]

    idx = np.where(seg >= threshold)[0]
    return float(tseg[idx[0]]) if len(idx) > 0 else np.nan


def onset_threshold(time, signal, window, base_mean, base_std):
    """Onset = first time signal > base_mean + N*std."""
    threshold = base_mean + THRESH_N * base_std
    w0, w1 = window

    m = (time >= w0) & (time <= w1)
    seg = signal[m]
    tseg = time[m]

    idx = np.where(seg >= threshold)[0]
    return float(tseg[idx[0]]) if len(idx) > 0 else np.nan


# ======================================================================
# ================== AVERAGING OF TRIALS (dFF + Z) ======================
# ======================================================================

def compute_average_and_save(channel_folder, prefix, time_list, dff_list, z_list):
    """Compute average curves and export averaged.xlsx."""

    if len(time_list) == 0:
        return None

    # Trim all trials to the shortest trial length
    min_len = min(len(t) for t in time_list)
    T = np.array([t[:min_len] for t in time_list])
    D = np.array([d[:min_len] for d in dff_list])
    Z = np.array([z[:min_len] for z in z_list])

    time_vec = T[0]
    avg_dff = D.mean(axis=0)
    sem_dff = D.std(axis=0) / np.sqrt(D.shape[0])
    avg_z   = Z.mean(axis=0)
    sem_z   = Z.std(axis=0) / np.sqrt(Z.shape[0])

    # dF/F peaks (averaged curve)
    Peak1_dFF, Peak1_t = compute_peak(time_vec, avg_dff, window1)
    Peak2_dFF, Peak2_t = compute_peak(time_vec, avg_dff, window2)

    # Baseline for onset detection
    mask = (time_vec >= baseline_window[0]) & (time_vec <= baseline_window[1])
    base_mean = float(np.mean(avg_dff[mask]))
    base_std  = float(np.std(avg_dff[mask]))

    if ONSET_METHOD == "10%":
        Peak1_Onset = onset_10pct(time_vec, avg_dff, window1, Peak1_dFF, base_mean)
        Peak2_Onset = onset_10pct(time_vec, avg_dff, window2, Peak2_dFF, base_mean)
    else:
        Peak1_Onset = onset_threshold(time_vec, avg_dff, window1, base_mean, base_std)
        Peak2_Onset = onset_threshold(time_vec, avg_dff, window2, base_mean, base_std)

    # Z-score peaks
    Peak1_z, Peak1_z_t = compute_peak(time_vec, avg_z, window1)
    Peak2_z, Peak2_z_t = compute_peak(time_vec, avg_z, window2)

    if ONSET_METHOD == "10%":
        Peak1_Onset_z = onset_10pct(time_vec, avg_z, window1, Peak1_z, 0)
        Peak2_Onset_z = onset_10pct(time_vec, avg_z, window2, Peak2_z, 0)
    else:
        Peak1_Onset_z = onset_threshold(time_vec, avg_z, window1, 0, 1)
        Peak2_Onset_z = onset_threshold(time_vec, avg_z, window2, 0, 1)

    # Save averaged.xlsx
    df_avg = pd.DataFrame({
        "Time": time_vec,
        "dFF_mean": avg_dff,
        "dFF_sem": sem_dff,
        "z_mean": avg_z,
        "z_sem": sem_z,

        "Peak1_dFF": [Peak1_dFF] + [np.nan]*(len(time_vec)-1),
        "Peak1_t_dFF": [Peak1_t] + [np.nan]*(len(time_vec)-1),
        "Peak1_Onset_dFF": [Peak1_Onset] + [np.nan]*(len(time_vec)-1),

        "Peak2_dFF": [Peak2_dFF] + [np.nan]*(len(time_vec)-1),
        "Peak2_t_dFF": [Peak2_t] + [np.nan]*(len(time_vec)-1),
        "Peak2_Onset_dFF": [Peak2_Onset] + [np.nan]*(len(time_vec)-1),

        "Peak1_z": [Peak1_z] + [np.nan]*(len(time_vec)-1),
        "Peak1_t_z": [Peak1_z_t] + [np.nan]*(len(time_vec)-1),
        "Peak1_Onset_z": [Peak1_Onset_z] + [np.nan]*(len(time_vec)-1),

        "Peak2_z": [Peak2_z] + [np.nan]*(len(time_vec)-1),
        "Peak2_t_z": [Peak2_z_t] + [np.nan]*(len(time_vec)-1),
        "Peak2_Onset_z": [Peak2_Onset_z] + [np.nan]*(len(time_vec)-1)
    })

    df_avg.to_excel(os.path.join(channel_folder, f"{prefix}_averaged.xlsx"),
                    index=False)

    return time_vec, avg_dff, sem_dff, avg_z, sem_z
# ======================================================================
# ======================= OVERLAY + AVERAGE PLOTTING ===================
# ======================================================================

def plot_overlay_and_average(channel_folder, prefix, all_trials,
                             time_vec, avg_dff, sem_dff, avg_z, sem_z):

    dff_all = []
    z_all   = []
    overlay_norm_dff = []
    overlay_norm_z   = []

    for (t, dff, z, base_mean) in all_trials:
        dff_all.append(dff)
        z_all.append(z)

        overlay_norm_dff.append((t, dff - base_mean))
        overlay_norm_z.append((t, z))

    dff_all = np.concatenate(dff_all)
    z_all   = np.concatenate(z_all)

    dmin, dmax = np.min(dff_all), np.max(dff_all)
    zmin, zmax = np.min(z_all),  np.max(z_all)

    fig, axes = plt.subplots(2, 1, figsize=(10, 8), sharex=True)

    # ---------------------- dF/F Overlay ----------------------
    ax = axes[0]
    for (t, sig) in overlay_norm_dff:
        ax.plot(t, sig, color="purple", alpha=0.15, linewidth=1)

    ax.plot(time_vec, avg_dff, color="black", linewidth=2)
    ax.fill_between(time_vec, avg_dff - sem_dff, avg_dff + sem_dff,
                    color="black", alpha=0.25)

    ax.axvline(0, color="k", linestyle="--")
    ax.set_ylabel("dF/F (%)")
    ax.set_ylim(dmin - 1, dmax + 1)
    ax.set_title(f"{prefix} — dF/F Overlay + Average")

    # ---------------------- Z-score Overlay ----------------------
    ax = axes[1]
    for (t, sig) in overlay_norm_z:
        ax.plot(t, sig, color="blue", alpha=0.15, linewidth=1)

    ax.plot(time_vec, avg_z, color="black", linewidth=2)
    ax.fill_between(time_vec, avg_z - sem_z, avg_z + sem_z,
                    color="black", alpha=0.25)

    ax.axvline(0, color="k", linestyle="--")
    ax.set_ylabel("Z-score")
    ax.set_ylim(zmin - 1, zmax + 1)
    ax.set_title(f"{prefix} — Z-score Overlay + Average")
    ax.set_xlabel("Time (s)")

    plt.tight_layout()
    plt.savefig(os.path.join(channel_folder, f"{prefix}_overlay_average.png"))
    plt.close()


# ======================================================================
# ============================ HEATMAP =================================
# ======================================================================

def plot_heatmap(channel_folder, prefix, time_vec, z_matrix):
    plt.figure(figsize=(10, 6))
    sns.heatmap(z_matrix, cmap="viridis", cbar=True)

    if CUSTOM_TICKS:
        xticks = np.linspace(0, len(time_vec) - 1, 10).astype(int)
        plt.xticks(xticks, [f"{time_vec[i]:.1f}" for i in xticks], rotation=0)

    plt.title(f"{prefix} Z-score Heatmap")
    plt.xlabel("Time (s)")
    plt.ylabel("Trial")

    plt.tight_layout()
    plt.savefig(os.path.join(channel_folder, f"{prefix}_heatmap.png"))
    plt.close()


# ======================================================================
# =============== TREADMILL TRIAL SEGMENT + METRICS ====================
# ======================================================================

def get_treadmill_trial_segment(df_tread, start_time, window):
    """
    Extract treadmill data aligned to Ca trial window.
    Returns dict or None.
    """
    w0, w1 = window
    mask = (df_tread["Time"] >= start_time + w0) & \
           (df_tread["Time"] <= start_time + w1)

    seg = df_tread.loc[mask]
    if seg.empty:
        return None

    return {
        "t_time": seg["Time"].values - start_time,
        "speed":  seg["speed"].values,
        "ttl":    seg["ttl"].values
    }


def summarize_treadmill(seg):
    """
    Compute summary metrics for treadmill trial.
    These are stored only in the Ca-trial Excel (row 0).
    """
    if seg is None:
        return {
            "Tread_AvgSpeed": np.nan,
            "Tread_MaxSpeed": np.nan,
            "Tread_LocoFraction": np.nan
        }

    speed = seg["speed"]
    ttl   = seg["ttl"]  # locomotion TTL indicator

    return {
        "Tread_AvgSpeed": float(np.mean(speed)),
        "Tread_MaxSpeed": float(np.max(speed)),
        "Tread_LocoFraction": float(np.mean(ttl))
    }


# ======================================================================
# ======================== SESSION SUMMARY SAVER ========================
# ======================================================================

def save_session_summary(channel_folder, prefix, session_summary):
    """
    Saves a single Excel file summarizing all trials’ peak/onset metrics.
    """
    if len(session_summary) == 0:
        return

    df = pd.DataFrame(session_summary)
    df.sort_values("Trial", inplace=True)

    df.to_excel(os.path.join(channel_folder,
                             f"{prefix}_summary_peaks_onsets.xlsx"),
                index=False)
# ======================================================================
# ======================== ANALYZE SESSION (Version A) =================
# ======================================================================

def analyze_session(fluo_path, ttl_path, tread_path, out_folder):

    prefix_base = extract_prefix_from_path(fluo_path)

    # -----------------------------
    # Load all data
    # -----------------------------
    fluo = load_fluorescence(fluo_path)
    ttl  = load_ttl(ttl_path)
    tread_df = load_treadmill(tread_path)

    starts = get_ttl_start_times(ttl)
    if len(starts) == 0:
        print("⚠ No TTL pulses (falling edges) found in Events.csv.")
        return

    # Detect channel bases: Ch1, Ch2, ...
    channels = sorted({c.split("-")[0] for c in fluo.columns if "470" in c})

    # ==================================================================
    # ========================== CHANNEL LOOP ===========================
    # ==================================================================
    for ch in channels:

        prefix = f"{prefix_base}_{ch}"
        channel_folder = os.path.join(out_folder, prefix)
        os.makedirs(channel_folder, exist_ok=True)

        # Storage for averaging & summary
        all_trials = []
        time_list  = []
        dff_list   = []
        z_list     = []
        session_summary = []

        ch470 = f"{ch}-470"
        ch410 = f"{ch}-410"

        # ==============================================================
        # ======================== TRIAL LOOP ===========================
        # ==============================================================
        for trial_idx, t0 in enumerate(starts, start=1):

            # ----------------------------------------------------------
            # Slice Ca trial data around TTL
            # ----------------------------------------------------------
            trial_df = fluo[
                (fluo["Time"] >= t0 + analysis_window[0]) &
                (fluo["Time"] <= t0 + analysis_window[1])
            ]
            if len(trial_df) < 5:
                continue

            # Compute trial dFF and Z
            t, dff, z, baseline_interp = compute_dff_and_zscore(
                fluo, trial_df, ch470, ch410, t0
            )

            # ----------------------------------------------------------
            # Compute Ca peaks & onsets
            # ----------------------------------------------------------
            Peak1_dFF, Peak1_t = compute_peak(t, dff, window1)
            Peak2_dFF, Peak2_t = compute_peak(t, dff, window2)

            # baseline for onset
            mask = (t >= baseline_window[0]) & (t <= baseline_window[1])
            base_mean = float(np.mean(dff[mask]))
            base_std  = float(np.std(dff[mask]))

            if ONSET_METHOD == "10%":
                Peak1_Onset_dFF = onset_10pct(t, dff, window1, Peak1_dFF, base_mean)
                Peak2_Onset_dFF = onset_10pct(t, dff, window2, Peak2_dFF, base_mean)
            else:
                Peak1_Onset_dFF = onset_threshold(t, dff, window1, base_mean, base_std)
                Peak2_Onset_dFF = onset_threshold(t, dff, window2, base_mean, base_std)

            # Z peaks
            Peak1_z, Peak1_z_t = compute_peak(t, z, window1)
            Peak2_z, Peak2_z_t = compute_peak(t, z, window2)

            if ONSET_METHOD == "10%":
                Peak1_Onset_z = onset_10pct(t, z, window1, Peak1_z, 0)
                Peak2_Onset_z = onset_10pct(t, z, window2, Peak2_z, 0)
            else:
                Peak1_Onset_z = onset_threshold(t, z, window1, 0, 1)
                Peak2_Onset_z = onset_threshold(t, z, window2, 0, 1)

            # ----------------------------------------------------------
            # Treadmill alignment + summary
            # ----------------------------------------------------------
            tread_seg = get_treadmill_trial_segment(tread_df, t0, analysis_window)
            tread_metrics = summarize_treadmill(tread_seg)

            # ----------------------------------------------------------
            # SAVE Ca TRIAL (separate Excel file)
            # ----------------------------------------------------------
            df_ca = pd.DataFrame({
                "Time": t,
                "dFF": dff,
                "z": z
            })

            # First row = metrics
            df_ca.loc[0, "Peak1_dFF"] = Peak1_dFF
            df_ca.loc[0, "Peak1_t_dFF"] = Peak1_t
            df_ca.loc[0, "Peak1_Onset_dFF"] = Peak1_Onset_dFF

            df_ca.loc[0, "Peak2_dFF"] = Peak2_dFF
            df_ca.loc[0, "Peak2_t_dFF"] = Peak2_t
            df_ca.loc[0, "Peak2_Onset_dFF"] = Peak2_Onset_dFF

            df_ca.loc[0, "Peak1_z"] = Peak1_z
            df_ca.loc[0, "Peak1_t_z"] = Peak1_z_t
            df_ca.loc[0, "Peak1_Onset_z"] = Peak1_Onset_z

            df_ca.loc[0, "Peak2_z"] = Peak2_z
            df_ca.loc[0, "Peak2_t_z"] = Peak2_z_t
            df_ca.loc[0, "Peak2_Onset_z"] = Peak2_Onset_z

            # Add treadmill metrics to same first row
            for k, v in tread_metrics.items():
                df_ca.loc[0, k] = v

            df_ca.to_excel(
                os.path.join(channel_folder, f"{prefix}_trial_{trial_idx}_Ca.xlsx"),
                index=False
            )

            # ----------------------------------------------------------
            # SAVE treadmill trial (separate Excel file)
            # ----------------------------------------------------------
            if tread_seg:
                df_tread = pd.DataFrame({
                    "Time":  tread_seg["t_time"],
                    "Speed": tread_seg["speed"],
                    "TTL":   tread_seg["ttl"]
                })
                df_tread.to_excel(
                    os.path.join(channel_folder, f"{prefix}_trial_{trial_idx}_Tread.xlsx"),
                    index=False
                )

            # ----------------------------------------------------------
            # PNG EXPORTS (Version A logic)
            # ----------------------------------------------------------
            if SAVE_PNG_OPTION in ("Ca Only", "Both"):
                plt.figure(figsize=(10, 4))
                plt.plot(t, dff, color="purple")
                plt.axvline(0, linestyle="--", color="k")
                plt.title(f"{prefix} Trial {trial_idx} — dF/F")
                plt.tight_layout()
                plt.savefig(os.path.join(
                    channel_folder, f"{prefix}_trial_{trial_idx}_Ca.png"))
                plt.close()

            if SAVE_PNG_OPTION in ("Tread Only", "Both") and tread_seg:
                plt.figure(figsize=(10, 4))
                plt.plot(tread_seg["t_time"], tread_seg["speed"], color="green")
                plt.axvline(0, linestyle="--", color="k")
                plt.title(f"{prefix} Trial {trial_idx} — Treadmill Speed")
                plt.tight_layout()
                plt.savefig(os.path.join(
                    channel_folder, f"{prefix}_trial_{trial_idx}_Tread.png"))
                plt.close()

            # ----------------------------------------------------------
            # Store for averaging
            # ----------------------------------------------------------
            all_trials.append((t, dff, z, base_mean))
            time_list.append(t)
            dff_list.append(dff)
            z_list.append(z)

            # Add to session summary Excel
            row = {
                "Trial": trial_idx,

                "Peak1_dFF": Peak1_dFF,
                "Peak1_t_dFF": Peak1_t,
                "Peak1_Onset_dFF": Peak1_Onset_dFF,

                "Peak2_dFF": Peak2_dFF,
                "Peak2_t_dFF": Peak2_t,
                "Peak2_Onset_dFF": Peak2_Onset_dFF,

                "Peak1_z": Peak1_z,
                "Peak1_t_z": Peak1_z_t,
                "Peak1_Onset_z": Peak1_Onset_z,

                "Peak2_z": Peak2_z,
                "Peak2_t_z": Peak2_z_t,
                "Peak2_Onset_z": Peak2_Onset_z,
            }
            row.update(tread_metrics)
            session_summary.append(row)

        # ==============================================================
        # Save summary file
        # ==============================================================
        save_session_summary(channel_folder, prefix, session_summary)

        # ==============================================================
        # Averages + overlay + heatmap
        # ==============================================================
        if COMPUTE_AVERAGES and len(time_list) > 1:

            avg = compute_average_and_save(
                channel_folder, prefix,
                time_list, dff_list, z_list
            )

            if avg:
                time_vec, avg_dff, sem_dff, avg_z, sem_z = avg

                plot_overlay_and_average(
                    channel_folder, prefix,
                    all_trials,
                    time_vec, avg_dff, sem_dff,
                    avg_z, sem_z
                )

                Zmat = np.array([z[:len(time_vec)] for z in z_list])
                plot_heatmap(channel_folder, prefix, time_vec, Zmat)

    print("✔ Session complete:", prefix_base)
# ======================================================================
# ============================= GUI CLASS ===============================
# ======================================================================

class PhotometryGUI:
    def __init__(self, master):
        master.title("Fiber Photometry + Treadmill Analysis (Version A)")
        master.geometry("720x1100")

        # =============================
        # Scrollable window container
        # =============================
        container = tk.Frame(master)
        container.pack(fill="both", expand=True)

        self.canvas = tk.Canvas(container)
        self.canvas.pack(side="left", fill="both", expand=True)

        scrollbar = tk.Scrollbar(container, orient="vertical",
                                 command=self.canvas.yview)
        scrollbar.pack(side="right", fill="y")
        self.canvas.configure(yscrollcommand=scrollbar.set)

        self.frame = tk.Frame(self.canvas)
        self.canvas.create_window((0, 0), window=self.frame, anchor="nw")
        self.canvas.bind("<Configure>",
            lambda e: self.canvas.configure(scrollregion=self.canvas.bbox("all"))
        )

        # =============================
        # TITLE
        # =============================
        tk.Label(self.frame,
                 text="Fiber Photometry + Treadmill Analysis Suite",
                 font=("Arial", 18, "bold")).pack(pady=12)

        # ==============================================================
        # File selectors
        # ==============================================================
        self._add_file_selector("Fluorescence.csv", "fluo_entry", self.load_fluo)
        self._add_file_selector("Events.csv", "ttl_entry", self.load_ttl)
        self._add_file_selector("Treadmill.csv", "tread_entry", self.load_tread)

        # Output folder
        tk.Label(self.frame, text="Output Folder").pack()
        self.out_entry = tk.Entry(self.frame, width=70)
        self.out_entry.pack()
        tk.Button(self.frame, text="Browse", command=self.load_output).pack(pady=4)

        # ==============================================================
        # Baseline method
        # ==============================================================
        tk.Label(self.frame, text="Baseline Method", font=("Arial",12,"bold")).pack(pady=6)
        self.base_var = tk.StringVar(value="ISOS")
        tk.Radiobutton(self.frame, text="ISOS Fit", variable=self.base_var, value="ISOS").pack()
        tk.Radiobutton(self.frame, text="arPLS",   variable=self.base_var, value="ARPLS").pack()

        # ==============================================================
        # Smoothing method
        # ==============================================================
        tk.Label(self.frame, text="Smoothing", font=("Arial",12,"bold")).pack(pady=6)
        self.smooth_var = tk.StringVar(value="None")
        for opt in ["None", "Gaussian", "SavGol", "Median"]:
            tk.Radiobutton(self.frame, text=opt, variable=self.smooth_var,
                           value=opt, command=self.update_smooth_ui).pack()

        self.smooth_frame = tk.Frame(self.frame)
        self.smooth_frame.pack(pady=5)

        # ==============================================================
        # Onset detection method
        # ==============================================================
        tk.Label(self.frame, text="Onset Method", font=("Arial",12,"bold")).pack(pady=6)
        self.onset_var = tk.StringVar(value="10%")
        tk.Radiobutton(self.frame, text="10% Rise", variable=self.onset_var, value="10%").pack()
        tk.Radiobutton(self.frame, text="Threshold", variable=self.onset_var, value="THRESH").pack()

        tk.Label(self.frame, text="Threshold N").pack()
        self.thresh_entry = tk.Entry(self.frame, width=10)
        self.thresh_entry.insert(0, "10")
        self.thresh_entry.pack()

        # ==============================================================
        # Windows
        # ==============================================================
        self._add_window_entry("Baseline Window", "-1.0,0.0", "basewin_entry")
        self._add_window_entry("Analysis Window", "-1.0,2.0", "anawin_entry")
        self._add_window_entry("Window 1", "0.0,0.320", "win1_entry")
        self._add_window_entry("Window 2", "0.321,2.000", "win2_entry")

        # ==============================================================
        # PNG Export Mode
        # ==============================================================
        tk.Label(self.frame, text="PNG Saving Options", font=("Arial",12,"bold")).pack(pady=6)
        self.png_var = tk.StringVar(value="Both")
        for opt in ["None", "Ca Only", "Tread Only", "Both"]:
            tk.Radiobutton(self.frame, text=opt, variable=self.png_var, value=opt).pack()

        # ==============================================================
        # Averages toggle
        # ==============================================================
        self.avg_var = tk.BooleanVar(value=True)
        tk.Checkbutton(
            self.frame,
            text="Compute Averages / Overlay / Heatmap",
            variable=self.avg_var
        ).pack(pady=6)

        # ==============================================================
        # Run buttons
        # ==============================================================
        tk.Button(self.frame, text="Run Single Session",
                  bg="lightblue", command=self.run_single).pack(pady=10)

        tk.Button(self.frame, text="Run Batch",
                  bg="lightgreen", command=self.run_batch).pack(pady=5)

        self.status = tk.Label(self.frame, text="", fg="blue")
        self.status.pack(pady=15)

        # Initialize smoothing UI
        self.update_smooth_ui()

    # ----------------------------------------------------------------------
    # Helpers for file selectors and window entry fields
    # ----------------------------------------------------------------------
    def _add_file_selector(self, label, attr, callback):
        tk.Label(self.frame, text=label).pack()
        entry = tk.Entry(self.frame, width=70)
        entry.pack()
        setattr(self, attr, entry)
        tk.Button(self.frame, text="Browse", command=callback).pack(pady=4)

    def _add_window_entry(self, label, default, attr):
        tk.Label(self.frame, text=label).pack()
        entry = tk.Entry(self.frame, width=20)
        entry.insert(0, default)
        entry.pack()
        setattr(self, attr, entry)

    def _browse_to_entry(self, entry, title):
        path = filedialog.askopenfilename(title=title, filetypes=[("CSV Files","*.csv")])
        if path:
            entry.delete(0, tk.END)
            entry.insert(0, path)

    # ----------------------------------------------------------------------
    # File load buttons
    # ----------------------------------------------------------------------
    def load_fluo(self):
        self._browse_to_entry(self.fluo_entry, "Select Fluorescence.csv")

    def load_ttl(self):
        self._browse_to_entry(self.ttl_entry, "Select Events.csv")

    def load_tread(self):
        self._browse_to_entry(self.tread_entry, "Select Treadmill.csv")

    def load_output(self):
        path = filedialog.askdirectory(title="Select Output Folder")
        if path:
            self.out_entry.delete(0, tk.END)
            self.out_entry.insert(0, path)

    # ----------------------------------------------------------------------
    # UI for smoothing controls
    # ----------------------------------------------------------------------
    def update_smooth_ui(self):
        for w in self.smooth_frame.winfo_children():
            w.destroy()

        method = self.smooth_var.get()
        if method == "Gaussian":
            tk.Label(self.smooth_frame, text="Sigma (0–10)").pack()
            self.gauss_slider = tk.Scale(
                self.smooth_frame, from_=0, to=10, resolution=0.1,
                orient=tk.HORIZONTAL, length=250)
            self.gauss_slider.set(0.0)
            self.gauss_slider.pack()

        elif method == "SavGol":
            tk.Label(self.smooth_frame, text="Window (odd 5–101)").pack()
            self.sg_win = tk.Scale(
                self.smooth_frame, from_=5, to=101, resolution=2,
                orient=tk.HORIZONTAL, length=250)
            self.sg_win.set(31)
            self.sg_win.pack()

            tk.Label(self.smooth_frame, text="Polyorder (1–5)").pack()
            self.sg_poly = tk.Scale(
                self.smooth_frame, from_=1, to=5, resolution=1,
                orient=tk.HORIZONTAL, length=250)
            self.sg_poly.set(3)
            self.sg_poly.pack()

        elif method == "Median":
            tk.Label(self.smooth_frame, text="Kernel (odd)").pack()
            self.med_slider = tk.Scale(
                self.smooth_frame, from_=5, to=101, resolution=2,
                orient=tk.HORIZONTAL, length=250)
            self.med_slider.set(15)
            self.med_slider.pack()

    # ----------------------------------------------------------------------
    # RUN SINGLE SESSION
    # ----------------------------------------------------------------------
    def run_single(self):
        global USE_ARPLS, SMOOTH_METHOD
        global GAUSS_SIGMA, SAVGOL_WIN, SAVGOL_POLY, MEDIAN_KERNEL
        global ONSET_METHOD, THRESH_N
        global baseline_window, analysis_window, window1, window2
        global SAVE_PNG_OPTION, COMPUTE_AVERAGES

        fluo = self.fluo_entry.get()
        ttl  = self.ttl_entry.get()
        tread = self.tread_entry.get()
        out  = self.out_entry.get()

        if not (os.path.exists(fluo) and os.path.exists(ttl) and os.path.exists(tread)):
            messagebox.showerror("Error", "Missing one or more input files.")
            return

        # Update globals from GUI
        USE_ARPLS = (self.base_var.get() == "ARPLS")
        SMOOTH_METHOD = self.smooth_var.get()

        if SMOOTH_METHOD == "Gaussian":
            GAUSS_SIGMA = float(self.gauss_slider.get())
        elif SMOOTH_METHOD == "SavGol":
            SAVGOL_WIN  = int(self.sg_win.get())
            SAVGOL_POLY = int(self.sg_poly.get())
        elif SMOOTH_METHOD == "Median":
            MEDIAN_KERNEL = int(self.med_slider.get())

        ONSET_METHOD = self.onset_var.get()
        THRESH_N = float(self.thresh_entry.get())

        baseline_window = tuple(map(float, self.basewin_entry.get().split(",")))
        analysis_window = tuple(map(float, self.anawin_entry.get().split(",")))
        window1 = tuple(map(float, self.win1_entry.get().split(",")))
        window2 = tuple(map(float, self.win2_entry.get().split(",")))

        SAVE_PNG_OPTION = self.png_var.get()
        COMPUTE_AVERAGES = self.avg_var.get()

        analyze_session(fluo, ttl, tread, out)
        self.status.config(text="✔ Done", fg="green")

    # ----------------------------------------------------------------------
    # RUN BATCH
    # ----------------------------------------------------------------------
    def run_batch(self):
        rootdir = filedialog.askdirectory(title="Select root folder (sessions)")
        out_parent = filedialog.askdirectory(title="Select output folder")

        if not (rootdir and out_parent):
            return

        for folder in os.listdir(rootdir):
            path = os.path.join(rootdir, folder)
            if not os.path.isdir(path):
                continue

            fluo  = os.path.join(path, "Fluorescence.csv")
            ttl   = os.path.join(path, "Events.csv")
            tread = os.path.join(path, "Treadmill.csv")

            if os.path.exists(fluo) and os.path.exists(ttl) and os.path.exists(tread):
                out_folder = os.path.join(out_parent, folder)
                os.makedirs(out_folder, exist_ok=True)
                analyze_session(fluo, ttl, tread, out_folder)

        self.status.config(text="✔ Batch complete", fg="green")


# ======================================================================
# ============================== MAIN ==================================
# ======================================================================

if __name__ == "__main__":
    root = tk.Tk()
    app = PhotometryGUI(root)
    root.mainloop()
