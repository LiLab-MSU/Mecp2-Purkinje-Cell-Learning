import pandas as pd
import tkinter as tk
from tkinter import filedialog

# -----------------------------
# Select Excel file
# -----------------------------
root = tk.Tk()
root.withdraw()

file_path = filedialog.askopenfilename(
    title="Select Excel file",
    filetypes=[("Excel files", "*.xlsx *.xls")]
)

if not file_path:
    print("No file selected. Exiting.")
    raise SystemExit

print(f"Selected file:\n{file_path}")

# -----------------------------
# Read Excel
# -----------------------------
df = pd.read_excel(file_path, header=None)

BLOCK_SIZE = 6      # 6 numbers per block
GAP_SIZE = 1        # 1 empty separator column between blocks
STEP = BLOCK_SIZE + GAP_SIZE

output_rows = []

for _, row in df.iterrows():
    values = row.to_list()
    n = len(values)

    # walk across the row: take 6 cols, skip 1 blank col, repeat
    for start in range(0, n, STEP):
        block = values[start:start + BLOCK_SIZE]

        # pad to exactly 6
        if len(block) < BLOCK_SIZE:
            block += [None] * (BLOCK_SIZE - len(block))

        # skip blocks that are completely empty
        if all(v is None or pd.isna(v) for v in block):
            continue

        output_rows.append(block)

out_df = pd.DataFrame(output_rows)

output_path = file_path.replace(".xlsx", "_blocks_to_rows.xlsx")
out_df.to_excel(output_path, index=False, header=False)

print(f"\nSaved to:\n{output_path}")
