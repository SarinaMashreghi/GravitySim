""" 
Generate paths for testing for now without gravity arithmetic in
"""

import math
import os
import random
import sys

NUM_CONFIGS = 256
COLS, ROWS = 640, 480
R_MIN, R_MAX, GAP = 6, 24, 10      # radius range, min px between body edges
COLORS = [0x1FF, 0x1C0, 0x038, 0x007, 0x1F8, 0x03F, 0x1C7, 0x1E0]   # RRRGGGBBB

def pack_to_hex(vals, width) -> str :
    mask = (1 << width) - 1
    packed = 0
    for obj, v in enumerate(vals) :
        packed |= (int(v) & mask) << (obj * width)
    hex_chars = (len(vals) * width) // 4
    return f"{packed:0{hex_chars}x}"

orbit_radii = [0, 30, 60, 90, 120, 150, 180, 210]
body_radii  = [10, 6, 6, 6, 6, 6, 6, 6]
r_line = pack_to_hex(body_radii, 10)
c_line = pack_to_hex(COLORS, 9)

with open("x.hex", "w") as fx, open("y.hex", "w") as fy, open("r.hex", "w") as fr, open("color.hex", "w") as fc:
    for frame in range(NUM_CONFIGS):
        angle = 2 * math.pi * frame / NUM_CONFIGS
        xs = [round(320 + r * math.cos(angle)) for r in orbit_radii]
        ys = [round(240 + r * math.sin(angle)) for r in orbit_radii]
        fx.write(pack_to_hex(xs, 10) + "\n")
        fy.write(pack_to_hex(ys, 10) + "\n")
        fr.write(r_line + "\n")
        fc.write(c_line + "\n")