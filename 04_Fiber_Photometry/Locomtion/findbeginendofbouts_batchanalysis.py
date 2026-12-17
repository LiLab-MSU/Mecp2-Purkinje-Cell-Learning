import os
import numpy as np
import pandas as pd
import matplotlib.pyplot as plt
import tkinter as tk
from tkinter import filedialog, simpledialog

from scipy.signal import savgol_filter, butter, filtfilt
from scipy.ndimage import gaussian_filter1d


# ======================================================================
# SAFE & ADVANCED SMOOTHING FUNCTION
# ======================================================================

def parse_time(t):
    if isinstance(t, str):
        parts = t.split(":")
        if len(parts) == 3:
            h, m, s = parts
            return int(h)*3600 + int(m)*60 + float(s)
    return float(t)

def smooth_signal(x, Fs, window_ms, method):
    """Apply smoothing: movmean, sgolay, gauss, butter with safety checks."""
    if window_ms <= 0:
        return x

    window_samples = int((window_ms / 1000.0) * Fs)

    # Minimum safe length
    if window_samples < 5:
        window_samples = 5

    # SG filter requires odd window
    if window_samples % 2 == 0:
        window_samples += 1

    # ---------- MOVING AVERAGE ----------
    if method == "movmean":
        kernel = np.ones(window_samples) / window_samples
        return np.convolve(x, kernel, mode="same")

    # ---------- SAVITZKY–GOLAY ----------
    if method == "sgolay":
        polyorder = 3
        if window_samples <= polyorder:
            window_samples = polyorder + 2
        if window_samples % 2 == 0:
            window_samples += 1
        return savgol_filter(x, window_samples, polyorder)

    # ---------- GAUSSIAN ----------
    if method == "gauss":
        sigma = window_samples / 6
        return gaussian_filter1d(x, sigma=sigma)

    # ---------- BUTTERWORTH LOWPASS ----------
    if method == "butter":
        cutoff = 2.0  # Hz cutoff
        b, a = butter(2, cutoff / (Fs / 2), btype="low")
        return filtfilt(b, a, x)

    return x


# ======================================================================
# BOUT DETECTION
# ======================================================================
def detect_locomotion_bouts(time_sec,
                            speed_cm_s,
                            speed_threshold=1.5,
                            min_bout_duration=1.0,
                            min_inter_bout_interval=2.0):
    """
    Detect locomotion bouts using speed threshold, minimum duration and
    minimum inter-bout interval.

    Parameters are all in *seconds* except speed_threshold.
    """

    time_sec = np.asarray(time_sec)
    speed_cm_s = np.asarray(speed_cm_s)

    # 1) moving vs not moving
    moving = speed_cm_s >= speed_threshold

    # 2) rising/falling edges
    starts = np.where((~moving[:-1]) & (moving[1:]))[0] + 1
    ends   = np.where((moving[:-1]) & (~moving[1:]))[0] + 1

    # handle edges where trace starts/ends in locomotion
    if moving[0]:
        starts = np.insert(starts, 0, 0)
    if moving[-1]:
        ends = np.append(ends, len(moving) - 1)

    if len(starts) == 0 or len(ends) == 0:
        return []

    # ensure pairing
    if ends[0] < starts[0]:
        ends = ends[1:]
    if len(ends) > len(starts):
        ends = ends[:len(starts)]

    # 3) merge bouts separated by short rest
    merged_s, merged_e = [], []
    curr_s, curr_e = starts[0], ends[0]
    for s, e in zip(starts[1:], ends[1:]):
        rest = time_sec[s] - time_sec[curr_e]
        if rest < min_inter_bout_interval:
            curr_e = e
        else:
            merged_s.append(curr_s)
            merged_e.append(curr_e)
            curr_s, curr_e = s, e
    merged_s.append(curr_s)
    merged_e.append(curr_e)

    # 4) filter by minimum duration
    bouts = []
    for s, e in zip(merged_s, merged_e):
        dur = time_sec[e] - time_sec[s]
        if dur >= min_bout_duration:
            bouts.append({
                "start_idx": int(s),
                "end_idx": int(e),
                "start_time": float(time_sec[s]),
                "end_time": float(time_sec[e]),
                "duration": float(dur),
                "mean_speed": float(np.nanmean(speed_cm_s[s:e+1])),
                "max_speed": float(np.nanmax(speed_cm_s[s:e+1]))
            })
    return bouts


# ======================================================================
# FILE PICKER
# ======================================================================
root = tk.Tk()
root.withdraw()

folder = filedialog.askdirectory(title="Select folder with treadmill CSV files")
if not folder:
    raise SystemExit("No folder selected.")

csv_files = sorted([
    os.path.join(folder, f)
    for f in os.listdir(folder)
    if f.lower().endswith(".csv")
])

if len(csv_files) == 0:
    raise SystemExit("No CSV files found in selected folder.")


# ======================================================================
# USER OPTIONS GUI
# ======================================================================
root = tk.Tk()
root.withdraw()

smooth_type = simpledialog.askstring(
    "Smoothing Type",
    "Choose smoothing type:\n\n"
    "movmean = Moving average\n"
    "sgolay  = Savitzky–Golay (recommended)\n"
    "gauss   = Gaussian\n"
    "butter  = Butterworth low-pass\n"
)
if smooth_type is None:
    smooth_type = "sgolay"

smoothing_ms = simpledialog.askfloat(
    "Smoothing Window (ms)",
    "Enter smoothing window (ms):\nRecommended 100–200 ms\nDefault = 150"
)
if smoothing_ms is None or smoothing_ms < 0:
    smoothing_ms = 150

downsample_hz = simpledialog.askfloat(
    "Downsample Hz",
    "Enter downsample rate (Hz):\nRecommended 10–20 Hz"
)
if downsample_hz is None or downsample_hz <= 0:
    downsample_hz = 20

wheel_radius = simpledialog.askfloat(
    "Wheel Radius (cm)",
    "Enter wheel radius (cm):\nDefault = 8.0 cm"
)
if wheel_radius is None or wheel_radius <= 0:
    wheel_radius = 8.0

# ---- NEW: bout detection thresholds ----
speed_thresh = simpledialog.askfloat(
    "Bout Speed Threshold (cm/s)",
    "Minimum speed to count as locomotion (cm/s).\nDefault = 5",
)
if speed_thresh is None or speed_thresh <= 0:
    speed_thresh = 5

min_bout_dur = simpledialog.askfloat(
    "Min Bout Duration (s)",
    "Minimum bout duration in seconds.\nDefault = 2.0",
)
if min_bout_dur is None or min_bout_dur <= 0:
    min_bout_dur = 2.0

min_inter_bout = simpledialog.askfloat(
    "Min Inter-bout Interval (s)",
    "Minimum rest time between bouts in seconds.\nDefault = 10.0",
)
if min_inter_bout is None or min_inter_bout < 0:
    min_inter_bout = 10.0


for csv_path in csv_files:
    print("\n======================================")
    print("Processing:", csv_path)
    print("======================================")

    df = pd.read_csv(
        csv_path,
        engine="python",
        on_bad_lines="skip",
        sep=None,
        usecols=[0, 1, 2]
    )

    base = os.path.splitext(csv_path)[0]


# ======================================================================
# STEP 1 — PARSE TIME
# ======================================================================
   

    time_sec = np.array([parse_time(t) for t in df.iloc[:, 0]])
    time_sec -= time_sec[0]


    # ======================================================================
    # STEP 2 — VOLTAGE CLEANUP
    # ======================================================================
    df["Voltage"] = pd.to_numeric(df.iloc[:, 1], errors="coerce")

    df.loc[df["Voltage"] > 5, "Voltage"] = np.nan
    df.loc[df["Voltage"] < 0, "Voltage"] = np.nan

    df["Voltage"] = df["Voltage"].interpolate(method="linear", limit_direction="both")
    voltage = df["Voltage"].values


    # ======================================================================
    # STEP 3 — MAE3 ANALOG CONVERSION
    # ======================================================================
    angle = (voltage / 5.0) * (2*np.pi)


    # ======================================================================
    # STEP 4 — SAMPLING RATE
    # ======================================================================
    dt = np.mean(np.diff(time_sec))
    Fs = 1.0 / dt
    print("Sampling rate:", Fs, "Hz")


    # ======================================================================
    # STEP 5 — SMOOTH + UNWRAP ANGLE
    # ======================================================================
    angle_smooth = smooth_signal(angle, Fs, smoothing_ms, smooth_type)
    angle_unwrapped = np.unwrap(angle_smooth)


    # ======================================================================
    # STEP 6 — VELOCITY → SPEED
    # ======================================================================
    angular_velocity = np.gradient(angle_unwrapped, dt)
    speed = angular_velocity * wheel_radius    # cm/s


    # ======================================================================
    # STEP 7 — SPEED CLEANUP (REMOVE ARTIFACTS)
    # ======================================================================
    speed[(speed > 200) | (speed < -20)] = np.nan
    speed = pd.Series(speed).interpolate().values


    # ======================================================================
    # STEP 8 — SMOOTH SPEED
    # ======================================================================
    speed_smooth = smooth_signal(speed, Fs, smoothing_ms, smooth_type)


    # ======================================================================
    # STEP 9 — DOWNSAMPLE
    # ======================================================================
    factor = int(Fs / downsample_hz)
    factor = max(factor, 1)

    speed_ds = speed_smooth[::factor]
    time_ds_sec = time_sec[::factor]          # seconds
    time_ds_min = time_ds_sec / 60.0          # minutes for plotting


    # ======================================================================
    # STEP 10 — DETECT BOUTS
    # ======================================================================
    bouts = detect_locomotion_bouts(
        time_sec=time_ds_sec,
        speed_cm_s=speed_ds,
        speed_threshold=speed_thresh,
        min_bout_duration=min_bout_dur,
        min_inter_bout_interval=min_inter_bout
    )
    print(f"Detected {len(bouts)} locomotion bouts.")


    # ======================================================================
    # STEP 11 — TTL DETECTION
    # ======================================================================
    ttl = pd.to_numeric(df.iloc[:, 2], errors="coerce").fillna(0).astype(int).values
    ttl_onsets_idx = np.where((ttl[:-1] == 0) & (ttl[1:] == 1))[0] + 1
    print(f"Detected {len(ttl_onsets_idx)} TTL onsets.")

    ttl_times_sec = time_sec[ttl_onsets_idx]     # seconds
    ttl_times_min = ttl_times_sec / 60.0         # minutes for plotting

    # ======================================================================
    # STEP 12 — ALIGN BOUTS TO NEAREST TTL & SAVE TO EXCEL
    # ======================================================================

    rows = []

    # Last TTL time (in seconds), if any
    if len(ttl_times_sec) > 0:
        last_ttl_time = ttl_times_sec[-1]
    else:
        last_ttl_time = None

    for i, b in enumerate(bouts, start=1):
        bout_start = b["start_time"]  # seconds
        bout_end   = b["end_time"]    # seconds

        # ---- NEW RULE: skip bouts that start >15 s after last TTL ----
        if (last_ttl_time is not None) and (bout_start > last_ttl_time + 15.0):
            # Do not include this bout in the alignment Excel
            continue

        if len(ttl_times_sec) == 0:
            closest_trial = np.nan
            closest_ttl_time = np.nan
            delta_t = np.nan
        else:
            # find nearest TTL onset (either before or after)
            idx = np.searchsorted(ttl_times_sec, bout_start)
            candidates = []
            if idx > 0:
                candidates.append(idx - 1)
            if idx < len(ttl_times_sec):
                candidates.append(idx)
            # choose candidate with minimal |time difference|
            best = min(candidates, key=lambda k: abs(ttl_times_sec[k] - bout_start))
            closest_trial = best + 1              # 1-based trial number
            closest_ttl_time = ttl_times_sec[best]
            delta_t = bout_start - closest_ttl_time  # positive = bout after TTL

        rows.append({
            "BoutID": i,
            "BoutStart_sec": bout_start,
            "BoutEnd_sec": bout_end,
            "Duration_sec": b["duration"],
            "MeanSpeed_cm_s": b["mean_speed"],
            "MaxSpeed_cm_s": b["max_speed"],
            "ClosestTTLTrial": closest_trial,
            "ClosestTTLTime_sec": closest_ttl_time,
            "BoutStart_minus_TTL_sec": delta_t,
        })

    if rows:
        align_df = pd.DataFrame(rows)
        base = os.path.splitext(csv_path)[0]
        out_excel = base + "_bout_ttl_alignment.xlsx"
        align_df.to_excel(out_excel, index=False)
        print(f"Saved bout–TTL alignment to: {out_excel}")
    else:
        print("No bouts to save alignment for (after TTL filtering).")

    # ======================================================================
    # STEP 13 — PLOT with TTL markers & bout markers
    # ======================================================================

    plt.figure(figsize=(18, 7))
    plt.plot(time_ds_min, speed_ds, color="#d1901f", linewidth=1.2, label="Speed")

    # ----- TTL -----
    for t in ttl_times_min:
        plt.axvline(t, color="red", linestyle="--", alpha=0.35, linewidth=1)

    # ----- Bout start/end labels -----
    for b in bouts:
        t_start_min = b["start_time"] / 60.0
        t_end_min   = b["end_time"] / 60.0

        # Start of bout (green)
        plt.axvline(t_start_min, color="green", linestyle="-", alpha=0.8,
                    linewidth=1.5)
        # End of bout (magenta)
        plt.axvline(t_end_min, color="magenta", linestyle="-", alpha=0.8,
                    linewidth=1.5)

    # Dummy lines for legend
    start_line = plt.Line2D([0], [0], color="green", lw=2, label="Bout start")
    end_line   = plt.Line2D([0], [0], color="magenta", lw=2, label="Bout end")
    ttl_line   = plt.Line2D([0], [0], color="red", lw=2, ls="--", label="TTL")

    plt.legend(handles=[start_line, end_line, ttl_line], fontsize=14, loc="upper right")

    plt.title("Treadmill Speed with TTL and Locomotion Bouts", fontsize=26)
    plt.xlabel("Time (min)", fontsize=20)
    plt.ylabel("Speed (cm/s)", fontsize=20)
    plt.grid(True, linestyle="--", alpha=0.3)
    plt.tick_params(labelsize=16)

    plt.tight_layout()

    plot_path = base + "_speed_plot.png"
    plt.savefig(plot_path, dpi=200)
    plt.close()


