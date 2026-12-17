# ======================================================================
# ========================= PART 1: IMPORTS =============================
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
# ===================== GLOBAL SETTINGS ================================
# ======================================================================

USE_ARPLS = False

SMOOTH_METHOD = "None"
GAUSS_SIGMA = 0.0
SAVGOL_WIN = 31
SAVGOL_POLY = 3
MEDIAN_KERNEL = 15

ONSET_METHOD = "10%"
THRESH_N = 10.0

baseline_window = (-1.0, 0.0)
analysis_window = (-1.0, 2.0)
window1 = (0.0, 0.320)
window2 = (0.321, 2.000)

SAVE_PNG = True
COMPUTE_AVERAGES = True

CUSTOM_TICKS = True
TICK_STEP = 0.1

# ======================================================================
# ===================== TRIAL GROUP DEFINITIONS =========================
# ======================================================================

# Light-only trials by index (NOT rotation-related)
# These will later be averaged separately from other trials
LIGHT_ONLY_TRIALS = set(range(10, 111, 10))  # 10, 20, 30, ..., 110

# ======================================================================
# ======== LOAD ROTATION TRIALS TO EXCLUDE FROM AVERAGING ================
# ======================================================================

def load_trials_to_exclude_from_rotation(session_folder):
    """
    Looks for a *_bout_ttl_alignment.xlsx file in the session folder.
    If found, reads the 'ClosestTTLTrial' column and returns a set of
    trial indices to exclude from averaging.

    If no file or no column is found, returns an empty set.
    """
    files = [
        f for f in os.listdir(session_folder)
        if f.endswith("_bout_ttl_alignment.xlsx")
    ]

    if len(files) == 0:
        return set()

    try:
        df = pd.read_excel(os.path.join(session_folder, files[0]))
    except Exception:
        return set()

    if "ClosestTTLTrial" not in df.columns:
        return set()

    return set(
        df["ClosestTTLTrial"]
        .dropna()
        .astype(int)
        .tolist()
    )

# ======================================================================
# ===================== SMOOTHING FUNCTIONS =============================
# ======================================================================

def apply_smoothing(signal):
    """Apply Gaussian, SavGol, Median, or None."""
    global GAUSS_SIGMA, SAVGOL_WIN, SAVGOL_POLY, MEDIAN_KERNEL, SMOOTH_METHOD

    if SMOOTH_METHOD == "None":
        return signal

    elif SMOOTH_METHOD == "Gaussian":
        return gaussian_filter1d(signal, sigma=float(GAUSS_SIGMA))

    elif SMOOTH_METHOD == "SavGol":
        win = int(SAVGOL_WIN)
        if win % 2 == 0:
            win += 1
        poly = min(int(SAVGOL_POLY), win - 1)
        return savgol_filter(signal, win, poly)

    elif SMOOTH_METHOD == "Median":
        k = int(MEDIAN_KERNEL)
        if k % 2 == 0:
            k += 1
        return medfilt(signal, k)

    return signal


# ======================================================================
# ===================== BASELINE METHODS ================================
# ======================================================================

def arpls_baseline(y, lam=1e5, ratio=1e-6, itermax=100):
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
    p0 = [np.max(isos), 1e-4, np.min(isos), 1e-4]
    params, _ = curve_fit(biexponential, time, isos, p0=p0, maxfev=20000)
    isos_fit = biexponential(time, *params)

    huber = HuberRegressor()
    huber.fit(isos_fit.reshape(-1,1), gcamp)
    scaled = huber.predict(isos_fit.reshape(-1,1))
    return scaled, isos_fit


# ======================================================================
# ========================== FILE LOADING ===============================
# ======================================================================

def load_fluorescence(path):
    df = pd.read_csv(path, skiprows=1)
    df.columns = df.columns.str.strip()
    df["Time"] = df["TimeStamp"] / 1000.0
    return df


def load_ttl(path):
    df = pd.read_csv(path)
    df.columns = df.columns.str.strip()
    df["Time"] = df["TimeStamp"] / 1000.0
    return df


def get_ttl_start_times(ttl_df):
    starts = ttl_df[(ttl_df["Name"] == "Input4") & (ttl_df["State"] == 0)]
    return starts["Time"].values
# ======================================================================
# ====================== TRIAL-LEVEL PROCESSING =========================
# ======================================================================

def compute_dff_and_zscore(full_fluo_df, trial_df, ch470, ch410, ttl_time):
    """
    Computes:
    - Smoothed 470 & 410
    - Baseline via isos fit or arPLS
    - dF/F (%) normalized to baseline
    - Z-score normalized to baseline window
    - Time aligned to TTL onset (t = 0)
    """

    time_trial = trial_df["Time"].values
    gcamp_raw  = trial_df[ch470].values
    isos_raw   = trial_df[ch410].values

    # Trial smoothing
    gcamp = apply_smoothing(gcamp_raw)

    # Full-trace smoothing
    full_time  = full_fluo_df["Time"].values
    full_gcamp = apply_smoothing(full_fluo_df[ch470].values)
    full_isos  = apply_smoothing(full_fluo_df[ch410].values)

    # Baseline via ISOS or arPLS
    try:
        if USE_ARPLS:
            baseline_full = arpls_baseline(full_gcamp)
        else:
            baseline_full, _ = isos_biexponential_fit(full_time, full_gcamp, full_isos)
    except:
        baseline_full = arpls_baseline(full_gcamp)

    # Interpolate baseline to trial time
    baseline_interp = np.interp(time_trial, full_time, baseline_full)



    # ------------------ RAW dF/F ------------------
    dff_raw = (gcamp - baseline_interp) / baseline_interp * 100.0

    # ------------------ BASELINE WINDOW ------------------
    b0 = ttl_time + baseline_window[0]
    b1 = ttl_time + baseline_window[1]
    mask = (trial_df["Time"] >= b0) & (trial_df["Time"] <= b1)

    base_mean = dff_raw[mask].mean()
    base_std  = dff_raw[mask].std()

    # ------------------ BASELINE-SUBTRACTED dF/F ------------------
    dff = dff_raw - base_mean

    # ------------------ Z-SCORE (baseline-subtracted) ------------------
    z = dff / base_std


    # Align to TTL onset
    aligned_t = time_trial - ttl_time

    return aligned_t, dff, z, baseline_interp


# ======================================================================
# ====================== PEAK & ONSET FUNCTIONS =========================
# ======================================================================

def compute_peak(time, sig, window):
    w0, w1 = window
    m = (time >= w0) & (time <= w1)
    if not np.any(m):
        return np.nan, np.nan
    seg = sig[m]
    tseg = time[m]
    idx = np.argmax(seg)
    return seg[idx], tseg[idx]


def onset_10pct(time, signal, window, peak, baseline):
    threshold = baseline + 0.1 * (peak - baseline)
    w0, w1 = window
    m = (time >= w0) & (time <= w1)
    seg = signal[m]
    tseg = time[m]
    idx = np.where(seg >= threshold)[0]
    return tseg[idx[0]] if len(idx) > 0 else np.nan


def onset_threshold(time, signal, window, base_mean, base_std):
    threshold = base_mean + THRESH_N * base_std
    w0, w1 = window
    m = (time >= w0) & (time <= w1)
    seg = signal[m]
    tseg = time[m]
    idx = np.where(seg >= threshold)[0]
    return tseg[idx[0]] if len(idx) > 0 else np.nan


# ======================================================================
# ========== AVERAGING + PEAK/ONSET FOR AVERAGED TRACE =================
# ======================================================================

def compute_average_and_save(channel_folder, prefix, time_list, dff_list, z_list):
    if len(time_list) == 0:
        return None

    # Equalize time length
    min_len = min(len(t) for t in time_list)
    T = np.array([t[:min_len] for t in time_list])
    D = np.array([d[:min_len] for d in dff_list])
    Z = np.array([z[:min_len] for z in z_list])

    time_vec = T[0]
    avg_dff = D.mean(axis=0)
    sem_dff = D.std(axis=0) / np.sqrt(D.shape[0])
    avg_z   = Z.mean(axis=0)
    sem_z   = Z.std(axis=0) / np.sqrt(Z.shape[0])

    # Averaged dFF peaks
    Peak1_dFF, Peak1_t = compute_peak(time_vec, avg_dff, window1)
    Peak2_dFF, Peak2_t = compute_peak(time_vec, avg_dff, window2)

    mask = (time_vec >= baseline_window[0]) & (time_vec <= baseline_window[1])
    base_mean = avg_dff[mask].mean()
    base_std  = avg_dff[mask].std()

    if ONSET_METHOD == "10%":
        Peak1_Onset = onset_10pct(time_vec, avg_dff, window1, Peak1_dFF, base_mean)
        Peak2_Onset = onset_10pct(time_vec, avg_dff, window2, Peak2_dFF, base_mean)
    else:
        Peak1_Onset = onset_threshold(time_vec, avg_dff, window1, base_mean, base_std)
        Peak2_Onset = onset_threshold(time_vec, avg_dff, window2, base_mean, base_std)

    # Averaged z peaks
    Peak1_z, Peak1_z_t = compute_peak(time_vec, avg_z, window1)
    Peak2_z, Peak2_z_t = compute_peak(time_vec, avg_z, window2)

    if ONSET_METHOD == "10%":
        Peak1_Onset_z = onset_10pct(time_vec, avg_z, window1, Peak1_z, 0)
        Peak2_Onset_z = onset_10pct(time_vec, avg_z, window2, Peak2_z, 0)
    else:
        Peak1_Onset_z = onset_threshold(time_vec, avg_z, window1, 0, 1)
        Peak2_Onset_z = onset_threshold(time_vec, avg_z, window2, 0, 1)

    # Save averaged.xlsx using prefix
    df_avg = pd.DataFrame({
        "Time": time_vec,
        "dFF_mean": avg_dff,
        "dFF_sem": sem_dff,
        "z_mean": avg_z,
        "z_sem": sem_z,

        # dFF metrics
        "Peak1_dFF": [Peak1_dFF] + [np.nan] * (len(time_vec) - 1),
        "Peak1_t_dFF": [Peak1_t] + [np.nan] * (len(time_vec) - 1),
        "Peak1_Onset_dFF": [Peak1_Onset] + [np.nan] * (len(time_vec) - 1),

        "Peak2_dFF": [Peak2_dFF] + [np.nan] * (len(time_vec) - 1),
        "Peak2_t_dFF": [Peak2_t] + [np.nan] * (len(time_vec) - 1),
        "Peak2_Onset_dFF": [Peak2_Onset] + [np.nan] * (len(time_vec) - 1),

        # z metrics
        "Peak1_z": [Peak1_z] + [np.nan] * (len(time_vec) - 1),
        "Peak1_t_z": [Peak1_z_t] + [np.nan] * (len(time_vec) - 1),
        "Peak1_Onset_z": [Peak1_Onset_z] + [np.nan] * (len(time_vec) - 1),

        "Peak2_z": [Peak2_z] + [np.nan] * (len(time_vec) - 1),
        "Peak2_t_z": [Peak2_z_t] + [np.nan] * (len(time_vec) - 1),
        "Peak2_Onset_z": [Peak2_Onset_z] + [np.nan] * (len(time_vec) - 1)
    })

    df_avg.to_excel(os.path.join(channel_folder, f"{prefix}_averaged.xlsx"), index=False)

    return time_vec, avg_dff, sem_dff, avg_z, sem_z

# ======================================================================
# ====================== OVERLAY + AVERAGE PLOTTING ====================
# ======================================================================

def plot_overlay_and_average(channel_folder, prefix, all_trials, time_vec,
                             avg_dff, sem_dff, avg_z, sem_z):

    dff_all = []
    z_all   = []
    overlay_norm_dff_trials = []
    overlay_norm_z_trials   = []

    for (t, dff, z, base_mean) in all_trials:
        dff_all.append(dff)
        z_all.append(z)

        # overlay normalization: subtract baseline
        overlay_norm_dff_trials.append((t, dff))   # dff already baseline-subtracted
        overlay_norm_z_trials.append((t, z))       # z already baseline-normalized


    dff_all = np.concatenate(dff_all)
    z_all   = np.concatenate(z_all)

    dmin, dmax = np.min(dff_all), np.max(dff_all)
    zmin, zmax = np.min(z_all),  np.max(z_all)

    fig, axes = plt.subplots(2, 1, figsize=(10, 8), sharex=True)

    # ============ dF/F overlay ============
    ax = axes[0]
    for (t, d_norm) in overlay_norm_dff_trials:
        ax.plot(t, d_norm, color="purple", alpha=0.15, linewidth=1)

    ax.plot(time_vec, avg_dff, color="black", linewidth=2)
    ax.fill_between(time_vec, avg_dff - sem_dff, avg_dff + sem_dff,
                    color="black", alpha=0.25)

    ax.set_ylabel("dF/F (%)")
    ax.set_ylim(dmin - 1, dmax + 1)
    ax.axvline(0, color="k", linestyle="--")
    ax.set_title(f"{prefix} — dF/F Overlay + Average")

    if CUSTOM_TICKS:
        ticks = np.arange(round(time_vec.min(), 1),
                          round(time_vec.max(), 1) + TICK_STEP,
                          TICK_STEP)
        ax.set_xticks(ticks)
        ax.set_xticklabels([f"{v:.1f}" for v in ticks])

    # ============ Z-score overlay ============
    ax = axes[1]
    for (t, zz) in overlay_norm_z_trials:
        ax.plot(t, zz, color="blue", alpha=0.15, linewidth=1)

    ax.plot(time_vec, avg_z, color="black", linewidth=2)
    ax.fill_between(time_vec, avg_z - sem_z, avg_z + sem_z,
                    color="black", alpha=0.25)

    ax.set_ylabel("Z-score")
    ax.set_ylim(zmin - 1, zmax + 1)
    ax.axvline(0, color="k", linestyle="--")
    ax.set_title(f"{prefix} — Z-score Overlay + Average")
    ax.set_xlabel("Time (s)")

    plt.tight_layout()
    plt.savefig(os.path.join(channel_folder, f"{prefix}_overlay_average.png"))
    plt.close()


# ======================================================================
# ========================= HEATMAP PLOTTING ============================
# ======================================================================

def plot_heatmap(channel_folder, prefix, time_vec, z_matrix):

    plt.figure(figsize=(10, 6))
    sns.heatmap(z_matrix, cmap="viridis", cbar=True)
    plt.title(f"{prefix} Z-score Heatmap")

    if CUSTOM_TICKS:
        xticks = np.linspace(0, len(time_vec) - 1, 10).astype(int)
        plt.xticks(xticks, [f"{time_vec[i]:.1f}" for i in xticks], rotation=0)

    plt.xlabel("Time (s)")
    plt.ylabel("Trial")

    plt.tight_layout()
    plt.savefig(os.path.join(channel_folder, f"{prefix}_heatmap.png"))
    plt.close()


# ======================================================================
# ======================== SESSION SUMMARY WRITER =======================
# ======================================================================

def save_session_summary(channel_folder, prefix, session_summary):
    """
    Saves session-wide peak/onset values, one row per trial:
    → <prefix>_summary_peaks_onsets.xlsx
    """
    if len(session_summary) == 0:
        return

    df = pd.DataFrame(session_summary)
    df.sort_values("Trial", inplace=True)

    df.to_excel(os.path.join(channel_folder,
                             f"{prefix}_summary_peaks_onsets.xlsx"),
                index=False)
# ======================================================================
# ============================ MAIN SESSION =============================
# ======================================================================

def extract_prefix_from_path(path):
    """
    Example:
        /Users/.../Sessions/2025_07_17-08_30_13/Fluorescence.csv
    → returns "2025_07_17-08_30_13"
    """
    folder = os.path.dirname(path)
    prefix = os.path.basename(folder)
    return prefix


def analyze_session(fluo_path, ttl_path, out_folder):

    # ----------------------------------------------------------
    # Extract session prefix (timestamp folder name)
    # ----------------------------------------------------------
    prefix_base = extract_prefix_from_path(fluo_path)   # e.g., "2025_07_17-08_30_13"

    # ----------------------------------------------------------
    # Load rotation trials to exclude from averaging (NEW)
    # ----------------------------------------------------------
    session_folder = os.path.dirname(fluo_path)
    trials_to_exclude_from_avg = load_trials_to_exclude_from_rotation(session_folder)

    if len(trials_to_exclude_from_avg) > 0:
        print(f"⚠ Excluding trials from averaging: {sorted(trials_to_exclude_from_avg)}")
    else:
        print("✔ No rotation file found — averaging all trials")

    # ----------------------------------------------------------
    # Load data
    # ----------------------------------------------------------
    fluo = load_fluorescence(fluo_path)
    ttl  = load_ttl(ttl_path)
    starts = get_ttl_start_times(ttl)

    if len(starts) == 0:
        print("⚠ No TTL pulses found.")
        return

    # Find channels dynamically (all -470 channels → channel base names)
    channels = sorted({c.split("-")[0] for c in fluo.columns if "470" in c})


    # ==================================================================
    # ======================= CHANNEL LOOP ==============================
    # ==================================================================
    for ch in channels:

        # Make channel-specific prefix
        # e.g. 2025_07_17-08_30_13_Ch1
        prefix = f"{prefix_base}_{ch}"

        # Create channel subfolder in output
        channel_folder = os.path.join(out_folder, prefix)
        os.makedirs(channel_folder, exist_ok=True)

    
        # ===================== AVERAGING STORAGE =====================

        # Light + puff trials
        all_trials_lp = []
        time_list_lp  = []
        dff_list_lp   = []
        z_list_lp     = []

        # Light-only trials (10,20,30,...)
        all_trials_lo = []
        time_list_lo  = []
        dff_list_lo   = []
        z_list_lo     = []


        # Storage for session-wide summary Excel
        session_summary = []

        ch470 = f"{ch}-470"
        ch410 = f"{ch}-410"

        # ================================================================
        # ------------------------ TRIAL LOOP -----------------------------
        # ================================================================
        for trial_idx, t0 in enumerate(starts, start=1):

            trial_df = fluo[
                (fluo["Time"] >= t0 + analysis_window[0]) &
                (fluo["Time"] <= t0 + analysis_window[1])
            ]

            if len(trial_df) < 5:
                continue

            # dF/F + z-score
            t, dff, z, baseline_interp = compute_dff_and_zscore(
                fluo, trial_df, ch470, ch410, t0
            )

            # ----- Peaks (dFF) -----
            Peak1_dFF, Peak1_t = compute_peak(t, dff, window1)
            Peak2_dFF, Peak2_t = compute_peak(t, dff, window2)

            mask = (t >= baseline_window[0]) & (t <= baseline_window[1])
            base_mean = dff[mask].mean()
            base_std  = dff[mask].std()

            if ONSET_METHOD == "10%":
                Peak1_Onset_dFF = onset_10pct(t, dff, window1, Peak1_dFF, base_mean)
                Peak2_Onset_dFF = onset_10pct(t, dff, window2, Peak2_dFF, base_mean)
            else:
                Peak1_Onset_dFF = onset_threshold(t, dff, window1, base_mean, base_std)
                Peak2_Onset_dFF = onset_threshold(t, dff, window2, base_mean, base_std)

            # ----- Peaks (z) -----
            Peak1_z, Peak1_z_t = compute_peak(t, z, window1)
            Peak2_z, Peak2_z_t = compute_peak(t, z, window2)

            if ONSET_METHOD == "10%":
                Peak1_Onset_z = onset_10pct(t, z, window1, Peak1_z, 0)
                Peak2_Onset_z = onset_10pct(t, z, window2, Peak2_z, 0)
            else:
                Peak1_Onset_z = onset_threshold(t, z, window1, 0, 1)
                Peak2_Onset_z = onset_threshold(t, z, window2, 0, 1)

            # ============================================================
            #     Save per-trial Excel INCLUDING PREFIX
            # ============================================================

            df_trial = pd.DataFrame({
                "Time": t,
                "dFF": dff,
                "z": z,

                # dFF metrics
                "Peak1_dFF": [Peak1_dFF] + [np.nan] * (len(t) - 1),
                "Peak1_t_dFF": [Peak1_t] + [np.nan] * (len(t) - 1),
                "Peak1_Onset_dFF": [Peak1_Onset_dFF] + [np.nan] * (len(t) - 1),

                "Peak2_dFF": [Peak2_dFF] + [np.nan] * (len(t) - 1),
                "Peak2_t_dFF": [Peak2_t] + [np.nan] * (len(t) - 1),
                "Peak2_Onset_dFF": [Peak2_Onset_dFF] + [np.nan] * (len(t) - 1),

                # z metrics
                "Peak1_z": [Peak1_z] + [np.nan] * (len(t) - 1),
                "Peak1_t_z": [Peak1_z_t] + [np.nan] * (len(t) - 1),
                "Peak1_Onset_z": [Peak1_Onset_z] + [np.nan] * (len(t) - 1),

                "Peak2_z": [Peak2_z] + [np.nan] * (len(t) - 1),
                "Peak2_t_z": [Peak2_z_t] + [np.nan] * (len(t) - 1),
                "Peak2_Onset_z": [Peak2_Onset_z] + [np.nan] * (len(t) - 1),
            })

            trial_filename = f"{prefix}_trial_{trial_idx}.xlsx"
            df_trial.to_excel(os.path.join(channel_folder, trial_filename), index=False)

            # ------------------------------------------------------------
            # Save per-trial PNG also with prefix
            # ------------------------------------------------------------
            if SAVE_PNG:
                plt.figure(figsize=(10, 4))
                plt.plot(t, dff, color="purple")
                plt.axvline(0, color="k", linestyle="--")
                plt.title(f"{prefix} Trial {trial_idx} dF/F")
                plt.tight_layout()
                plt.savefig(os.path.join(channel_folder,
                                         f"{prefix}_trial_{trial_idx}.png"))
                plt.close()

            # Save for averaging
              # Save for averaging (exclude rotation trials ONLY here)
       # ===================== AVERAGING ASSIGNMENT =====================

            # Rotation trials → NEVER averaged
            if trial_idx in trials_to_exclude_from_avg:
                pass

            # Light-only trials (10,20,30,...)
            elif trial_idx in LIGHT_ONLY_TRIALS:
                all_trials_lo.append((t, dff, z, base_mean))
                time_list_lo.append(t)
                dff_list_lo.append(dff)
                z_list_lo.append(z)

            # Light + puff trials
            else:
                all_trials_lp.append((t, dff, z, base_mean))
                time_list_lp.append(t)
                dff_list_lp.append(dff)
                z_list_lp.append(z)



            # Add row to session summary
            session_summary.append({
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
                "Peak2_Onset_z": Peak2_Onset_z
            })

        # ==================================================================
        # ---------------------- SAVE SESSION SUMMARY ----------------------
        # ==================================================================

        save_session_summary(channel_folder, prefix, session_summary)

         # ==================================================================
        # ---------------------------- AVERAGING ----------------------------
        # ==================================================================

        # ===================== LIGHT + PUFF AVERAGE =====================
        if COMPUTE_AVERAGES and len(time_list_lp) > 1:

            prefix_lp = f"{prefix}_LIGHT_PUFF"

            avg = compute_average_and_save(
                channel_folder, prefix_lp,
                time_list_lp, dff_list_lp, z_list_lp
            )

            if avg is not None:
                time_vec, avg_dff, sem_dff, avg_z, sem_z = avg

                plot_overlay_and_average(
                    channel_folder, prefix_lp,
                    all_trials_lp,
                    time_vec,
                    avg_dff, sem_dff,
                    avg_z, sem_z
                )

                Zmat = np.array([z[:len(time_vec)] for z in z_list_lp])
                plot_heatmap(channel_folder, prefix_lp, time_vec, Zmat)


        # ===================== LIGHT-ONLY AVERAGE =====================
        if COMPUTE_AVERAGES and len(time_list_lo) > 1:

            prefix_lo = f"{prefix}_LIGHT_ONLY"

            avg = compute_average_and_save(
                channel_folder, prefix_lo,
                time_list_lo, dff_list_lo, z_list_lo
            )

            if avg is not None:
                time_vec, avg_dff, sem_dff, avg_z, sem_z = avg

                plot_overlay_and_average(
                    channel_folder, prefix_lo,
                    all_trials_lo,
                    time_vec,
                    avg_dff, sem_dff,
                    avg_z, sem_z
                )

                Zmat = np.array([z[:len(time_vec)] for z in z_list_lo])
                plot_heatmap(channel_folder, prefix_lo, time_vec, Zmat)
      

                
# ======================================================================
# ============================ GUI CLASS ================================
# ======================================================================

class PhotometryGUI:
    def __init__(self, master):
        self.master = master
        master.title("Fiber Photometry Analysis Suite")
        master.geometry("720x950")

        # Main scrolling container
        container = tk.Frame(master)
        container.pack(fill="both", expand=True)

        self.canvas = tk.Canvas(container)
        self.canvas.pack(side="left", fill="both", expand=True)

        scrollbar = tk.Scrollbar(container, orient="vertical",
                                 command=self.canvas.yview)
        scrollbar.pack(side="right", fill="y")

        self.canvas.configure(yscrollcommand=scrollbar.set)

        self.frame = tk.Frame(self.canvas)
        self.canvas.create_window((0,0), window=self.frame, anchor="nw")

        self.canvas.bind("<Configure>",
            lambda e: self.canvas.configure(scrollregion=self.canvas.bbox("all"))
        )

        # ------------------------------ UI ------------------------------

        tk.Label(self.frame, text="Fiber Photometry Analysis Suite",
                 font=("Arial",16,"bold")).pack(pady=10)

        tk.Label(self.frame, text="Fluorescence.csv").pack()
        self.fluo_entry = tk.Entry(self.frame, width=70)
        self.fluo_entry.pack()
        tk.Button(self.frame, text="Browse", command=self.load_fluo).pack(pady=4)

        tk.Label(self.frame, text="Events.csv").pack()
        self.ttl_entry = tk.Entry(self.frame, width=70)
        self.ttl_entry.pack()
        tk.Button(self.frame, text="Browse", command=self.load_ttl).pack(pady=4)

        tk.Label(self.frame, text="Output Folder").pack()
        self.out_entry = tk.Entry(self.frame, width=70)
        self.out_entry.pack()
        tk.Button(self.frame, text="Browse", command=self.load_output).pack(pady=4)

        # Baseline method
        tk.Label(self.frame, text="Baseline Method", font=("Arial",12,"bold")).pack(pady=6)
        self.base_var = tk.StringVar(value="ISOS")
        tk.Radiobutton(self.frame, text="ISOS Fit", variable=self.base_var,
                       value="ISOS").pack()
        tk.Radiobutton(self.frame, text="arPLS", variable=self.base_var,
                       value="ARPLS").pack()

        # Smoothing
        tk.Label(self.frame, text="Smoothing", font=("Arial",12,"bold")).pack(pady=6)
        self.smooth_var = tk.StringVar(value="None")

        tk.Radiobutton(self.frame, text="None", value="None",
                       variable=self.smooth_var, command=self.update_smooth_ui).pack()
        tk.Radiobutton(self.frame, text="Gaussian", value="Gaussian",
                       variable=self.smooth_var, command=self.update_smooth_ui).pack()
        tk.Radiobutton(self.frame, text="SavGol", value="SavGol",
                       variable=self.smooth_var, command=self.update_smooth_ui).pack()
        tk.Radiobutton(self.frame, text="Median", value="Median",
                       variable=self.smooth_var, command=self.update_smooth_ui).pack()

        self.smooth_frame = tk.Frame(self.frame)
        self.smooth_frame.pack(pady=5)

        # Onset method
        tk.Label(self.frame, text="Onset Method", font=("Arial",12,"bold")).pack(pady=6)
        self.onset_var = tk.StringVar(value="10%")
        tk.Radiobutton(self.frame, text="10% Rise", variable=self.onset_var,
                       value="10%").pack()
        tk.Radiobutton(self.frame, text="Threshold", variable=self.onset_var,
                       value="THRESH").pack()

        tk.Label(self.frame, text="Threshold N").pack()
        self.thresh_entry = tk.Entry(self.frame, width=10)
        self.thresh_entry.insert(0,"10")
        self.thresh_entry.pack()

        tk.Label(self.frame, text="Baseline Window").pack()
        self.basewin_entry = tk.Entry(self.frame,width=20)
        self.basewin_entry.insert(0,"-1.0,0.0")
        self.basewin_entry.pack()

        tk.Label(self.frame, text="Analysis Window").pack()
        self.anawin_entry = tk.Entry(self.frame,width=20)
        self.anawin_entry.insert(0,"-1.0,2.0")
        self.anawin_entry.pack()

        tk.Label(self.frame, text="Window 1").pack()
        self.win1_entry = tk.Entry(self.frame,width=20)
        self.win1_entry.insert(0,"0.0,0.320")
        self.win1_entry.pack()

        tk.Label(self.frame, text="Window 2").pack()
        self.win2_entry = tk.Entry(self.frame,width=20)
        self.win2_entry.insert(0,"0.321,2.000")
        self.win2_entry.pack()

        # PNG saving
        self.savepng_var = tk.BooleanVar(value=True)
        tk.Checkbutton(self.frame, text="Save PNG",
                       variable=self.savepng_var).pack(pady=6)

        # Averaging
        self.avg_var = tk.BooleanVar(value=True)
        tk.Checkbutton(self.frame,
            text="Compute Averages / Overlay / Heatmap",
            variable=self.avg_var).pack(pady=6)

        # Run buttons
        tk.Button(self.frame, text="Run Single Session",
                  bg="lightblue", command=self.run_single).pack(pady=10)

        tk.Button(self.frame, text="Run Batch",
                  bg="lightgreen", command=self.run_batch).pack(pady=5)

        self.status = tk.Label(self.frame, text="", fg="blue")
        self.status.pack(pady=15)

        self.update_smooth_ui()


    # ------------------------ UI Helper Methods ------------------------

    def update_smooth_ui(self):
        for w in self.smooth_frame.winfo_children():
            w.destroy()

        method = self.smooth_var.get()

        if method == "Gaussian":
            tk.Label(self.smooth_frame,text="Sigma (0–10)").pack()
            self.gauss_slider = tk.Scale(self.smooth_frame,
                from_=0, to=10, resolution=0.1,
                orient=tk.HORIZONTAL, length=250)
            self.gauss_slider.set(0.0)
            self.gauss_slider.pack()

        elif method == "SavGol":
            tk.Label(self.smooth_frame,text="Window (odd 5–101)").pack()
            self.sg_win = tk.Scale(self.smooth_frame,
                from_=5, to=101, resolution=2,
                orient=tk.HORIZONTAL, length=250)
            self.sg_win.set(31)
            self.sg_win.pack()

            tk.Label(self.smooth_frame,text="Polyorder (1–5)").pack()
            self.sg_poly = tk.Scale(self.smooth_frame,
                from_=1, to=5, resolution=1,
                orient=tk.HORIZONTAL, length=250)
            self.sg_poly.set(3)
            self.sg_poly.pack()

        elif method == "Median":
            tk.Label(self.smooth_frame,text="Kernel (odd)").pack()
            self.med_slider = tk.Scale(self.smooth_frame,
                from_=5, to=101, resolution=2,
                orient=tk.HORIZONTAL, length=250)
            self.med_slider.set(15)
            self.med_slider.pack()


    def load_fluo(self):
        path = filedialog.askopenfilename(
            title="Select Fluorescence.csv",
            filetypes=[("CSV Files","*.csv")]
        )
        if path:
            self.fluo_entry.delete(0, tk.END)
            self.fluo_entry.insert(0, path)

    def load_ttl(self):
        path = filedialog.askopenfilename(
            title="Select Events.csv",
            filetypes=[("CSV Files","*.csv")]
        )
        if path:
            self.ttl_entry.delete(0, tk.END)
            self.ttl_entry.insert(0, path)

    def load_output(self):
        path = filedialog.askdirectory(title="Select Output Folder")
        if path:
            self.out_entry.delete(0, tk.END)
            self.out_entry.insert(0, path)


    # ---------------------- RUN SINGLE SESSION -------------------------

    def run_single(self):
        global USE_ARPLS, SMOOTH_METHOD
        global GAUSS_SIGMA, SAVGOL_WIN, SAVGOL_POLY, MEDIAN_KERNEL
        global ONSET_METHOD, THRESH_N
        global baseline_window, analysis_window, window1, window2
        global SAVE_PNG, COMPUTE_AVERAGES

        fluo = self.fluo_entry.get()
        ttl  = self.ttl_entry.get()
        out  = self.out_entry.get()

        if not (os.path.exists(fluo) and os.path.exists(ttl)):
            messagebox.showerror("Error", "Missing input files.")
            return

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

        SAVE_PNG = self.savepng_var.get()
        COMPUTE_AVERAGES = self.avg_var.get()

        analyze_session(fluo, ttl, out)
        self.status.config(text="✔ Done", fg="green")


    # -------------------------- RUN BATCH ------------------------------

    def run_batch(self):
        rootdir = filedialog.askdirectory(title="Select root folder")
        out_parent = filedialog.askdirectory(title="Select output folder")

        if not (rootdir and out_parent):
            return

        for folder in os.listdir(rootdir):
            path = os.path.join(rootdir, folder)
            if not os.path.isdir(path):
                continue

            fluo = os.path.join(path, "Fluorescence.csv")
            ttl  = os.path.join(path, "Events.csv")

            if os.path.exists(fluo) and os.path.exists(ttl):
                out_folder = os.path.join(out_parent, folder)
                os.makedirs(out_folder, exist_ok=True)
                analyze_session(fluo, ttl, out_folder)

        self.status.config(text="✔ Batch complete", fg="green")
# ======================================================================
# ============================== LAUNCH ================================
# ======================================================================

if __name__ == "__main__":
    root = tk.Tk()
    app = PhotometryGUI(root)
    root.mainloop()
