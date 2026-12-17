import pandas as pd
from pathlib import Path
import tkinter as tk
from tkinter import filedialog, messagebox

# =====================================================
# GUI: SELECT ROOT DIRECTORY
# =====================================================
root = tk.Tk()
root.withdraw()

selected_dir = filedialog.askdirectory(
    title="Select root directory containing Eyeblink folders"
)

if not selected_dir:
    messagebox.showerror("Error", "No folder selected. Exiting.")
    raise SystemExit

ROOT_DIR = Path(selected_dir)
OUTPUT_FILE = ROOT_DIR / "summary_peaks.xlsx"

print(f"\nROOT_DIR selected:\n{ROOT_DIR}\n")

# =====================================================
# CONFIG
# =====================================================
TIME1_MIN, TIME1_MAX = 0.0, 0.35
TIME2_MIN, TIME2_MAX = 0.35000001, 2.0
N_PEAKS = 4

summary_rows = []
processed_files = []
skipped_files = []

# =====================================================
# HELPER FUNCTION
# =====================================================
def process_averaged_file(filepath):
    df = pd.read_excel(filepath)

    # --- explicit column positions ---
    time = pd.to_numeric(df.iloc[:, 0], errors="coerce")   # Time
    dff  = pd.to_numeric(df.iloc[:, 1], errors="coerce")   # dFF_mean
    z    = pd.to_numeric(df.iloc[:, 3], errors="coerce")   # z_mean

    # --- time windows ---
    mask1 = (time >= TIME1_MIN) & (time <= TIME1_MAX)
    mask2 = (time >= TIME2_MIN) & (time <= TIME2_MAX)

    def top4_mean(series, mask):
        vals = series[mask].dropna()
        if len(vals) < N_PEAKS:
            return float("nan")
        return vals.nlargest(N_PEAKS).mean()

    peak1_dff = top4_mean(dff, mask1)
    peak1_z   = top4_mean(z, mask1)
    peak2_dff = top4_mean(dff, mask2)
    peak2_z   = top4_mean(z, mask2)

    # --- RETURN ONLY (do NOT write back to file) ---
    return pd.Series({
        "Peak1_dFF": peak1_dff,
        "Peak2_dFF": peak2_dff,
        "Peak1_z": peak1_z,
        "Peak2_z": peak2_z,
    })



    # --- return F–Q for summary ---
    return df.iloc[0, 5:17]   # columns F through Q

# =====================================================
# MAIN LOOP — FINAL, MATCHES YOUR STRUCTURE
# =====================================================
for exp_dir in ROOT_DIR.iterdir():
    if not exp_dir.is_dir():
        continue

    print(f"Experiment: {exp_dir.name}")

    # CH folders are DIRECTLY inside exp_dir
    ch_dirs = [
        d for d in exp_dir.iterdir()
        if d.is_dir() and "_CH" in d.name.upper()
    ]

    if not ch_dirs:
        print("  ⚠️ No CH folders found at this level")
        continue

    for ch_dir in ch_dirs:
        print(f"  Channel: {ch_dir.name}")

        for condition in ["LIGHT_ONLY", "LIGHT_PUFF"]:
            matches = list(ch_dir.glob(f"*_{condition}_averaged.xlsx"))

            if not matches:
                skipped_files.append(
                    f"{exp_dir.name}/{ch_dir.name} — {condition} missing"
                )
                continue

            filepath = matches[0]
            print(f"    Processing: {filepath.name}")

            try:
                summary_series = process_averaged_file(filepath)

                row = summary_series.to_dict()
                row["Experiment"] = exp_dir.name
                row["Channel"] = ch_dir.name
                row["Condition"] = condition
                row["Source_File"] = filepath.name

                summary_rows.append(row)


                processed_files.append(str(filepath))

            except Exception as e:
                skipped_files.append(f"{filepath} ({e})")

# =====================================================
# SAVE SUMMARY (ALWAYS)
# =====================================================
summary_df = pd.DataFrame(summary_rows)

summary_df.to_excel(OUTPUT_FILE, index=False)

print("\n===================================")
print(f"Processed files: {len(processed_files)}")
print(f"Skipped files: {len(skipped_files)}")
print(f"Summary Excel written to:\n{OUTPUT_FILE.resolve()}")
print("===================================\n")

# =====================================================
# POPUP SUMMARY
# =====================================================
summary_text = (
    f"Processing complete.\n\n"
    f"Processed files: {len(processed_files)}\n"
    f"Skipped files: {len(skipped_files)}\n\n"
    f"Summary file:\n{OUTPUT_FILE.resolve()}\n\n"
    f"First skipped items:\n" +
    "\n".join(skipped_files[:10])
)

messagebox.showinfo("Eyeblink Data Summary", summary_text)
