"""
Generate random, non-overlapping corrdinate for bodies with colors (VGA demo)
Usage:  python sw/gen_configs.py [N_BODIES] (default 8)
"""
import math
import os
import random
import sys

NUM_CONFIGS = 10
COLS, ROWS = 640, 480
R_MIN, R_MAX, GAP = 6, 24, 10      # radius range, min px between body edges
COLORS = [0x1FF, 0x1C0, 0x038, 0x007, 0x1F8, 0x03F, 0x1C7]   # RRRGGGBBB


def make_config(n):
    bodies = []
    while len(bodies) < n:
        r = random.randint(R_MIN, R_MAX)
        x = random.randint(r, COLS - 1 - r)
        y = random.randint(r, ROWS - 1 - r)
        if all(math.dist((x, y), (bx, by)) > r + br + GAP for bx, by, br, _ in bodies):
            bodies.append((x, y, r, random.choice(COLORS)))
    return bodies


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 8
    random.seed(1)

    configs = [make_config(n) for _ in range(NUM_CONFIGS)]

    # one file per field
    for field, (name, width) in enumerate((("x", 10), ("y", 10), ("r", 10), ("color", 9))):
        with open(f"./{name}.hex", "w") as f:
            for c, bodies in enumerate(configs):
                vals = [b[field] for b in bodies]
                word = 0
                for i, v in enumerate(vals):
                    word |= v << (i * width)
                f.write(f"{word:0{(n * width + 3) // 4}x}  // cfg {c}: {vals}\n")

    print(f"wrote {NUM_CONFIGS} configs x {n} bodies to x.hex, y.hex, r.hex, color.hex")


if __name__ == "__main__":
    main()
