""" 
Generate inverse_distance.hex for force_pe's 1/r^3 LUT
constants must match force_pe
"""
import os
import sys

DATA_WIDTH = 40
ADDR_WIDTH = 10
R2_SHIFT = 10 # LUT step in px^2
LUT_SHIFT = 40 # values scaled by 2^LUT_SHIFT
EPSILON = 4 # softening factor (px^2)

def main():
    out = "./inverse_distance.hex"
    digits = (DATA_WIDTH + 3) // 4
    max_val = (1 << (DATA_WIDTH - 1)) - 1  # read as signed

    with open(out, "w") as f:
        for k in range(1 << ADDR_WIDTH):
            r2 = k << R2_SHIFT
            val = round((1 << LUT_SHIFT) / (r2 + EPSILON) ** 1.5)
            
            if val > max_val:
                raise ValueError(f"entry {k} = {val} overflows {DATA_WIDTH}-bit signed; lower LUT_SHIFT")
            
            f.write(f"{val:0{digits}x}\n")

    print(f"wrote {1 << ADDR_WIDTH} entries to {out}")


if __name__ == "__main__":
    main()
