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
# FILE PICKER
# ======================================================================
root = tk.Tk()
root.withdraw()
csv_path = filedialog.askopenfilename(title="Select treadmill CSV file")
if not csv_path:
    raise SystemExit("No file selected.")

df = pd.read_csv(csv_path)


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


# ======================================================================
# STEP 1 — PARSE TIME
# ======================================================================
def parse_time(t):
    if isinstance(t, str):
        parts = t.split(":")
        if len(parts) == 3:
            h, m, s = parts
            return int(h)*3600 + int(m)*60 + float(s)
    return float(t)

time_sec = np.array([parse_time(t) for t in df.iloc[:, 0]])
time_sec -= time_sec[0]


# ======================================================================
# STEP 2 — VOLTAGE CLEANUP (YOUR ORIGINAL RULES INCLUDED)
# ======================================================================
df["Voltage"] = pd.to_numeric(df.iloc[:, 1], errors="coerce")

# RULE A — Remove bad values
df.loc[df["Voltage"] > 5, "Voltage"] = np.nan
df.loc[df["Voltage"] < 0, "Voltage"] = np.nan

# RULE B — Fill missing values using interpolation
df["Voltage"] = df["Voltage"].interpolate(method="linear", limit_direction="both")

voltage = df["Voltage"].values


# ======================================================================
# STEP 3 — MAE3 ANALOG CONVERSION
# ======================================================================
# Correct formula: 0–5 V → 0–2π (absolute angle)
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
time_ds = time_sec[::factor] / 60.0  # minutes


# ======================================================================
# STEP 10 — PLOT# ======================================================================
# STEP 10 — PLOT with TTL markers (SAFE + CLEAN VERSION)
# ======================================================================

plt.figure(figsize=(18, 7))
plt.plot(time_ds, speed_ds, color="#d1901f", linewidth=1.2)

# ------------------ READ TTL COLUMN SAFELY ------------------
# Many of your TTL columns contain blanks or non-numeric values.
# This converts everything to numeric, replaces NaN with 0, then to int.
ttl = pd.to_numeric(df.iloc[:, 2], errors="coerce").fillna(0).astype(int).values

# ------------------ FIND TTL RISING EDGES ------------------
# TTL event is defined as 0 → 1 transition.
ttl_onsets_idx = np.where((ttl[:-1] == 0) & (ttl[1:] == 1))[0] + 1

print(f"Detected {len(ttl_onsets_idx)} TTL onsets.")

# ------------------ MAP TTL INDEX TO TIME (minutes) ------------------
# time_sec is the *original* time array BEFORE downsampling
ttl_times_min = time_sec[ttl_onsets_idx] / 60.0

# ------------------ PLOT TTL VERTICAL LINES ------------------
for t in ttl_times_min:
    plt.axvline(t, color="red", linestyle="--", alpha=0.35, linewidth=1)

# ------------------ FINAL PLOT FORMATTING ------------------
plt.title("Treadmill Speed (with TTL Events Marked)", fontsize=26)
plt.xlabel("Time (min)", fontsize=20)
plt.ylabel("Speed (cm/s)", fontsize=20)
plt.grid(True, linestyle="--", alpha=0.3)
plt.tick_params(labelsize=16)

plt.tight_layout()
plt.show()
