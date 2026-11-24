"""
Generate the initial configurations loaded by top.v (config/init/*.hex).
"""

import math
import os
import random
import sys

# fixed point
DW = 40
FRAC = 28
Q_MAX = (1 << (DW - 1)) / (1 << FRAC)    # largest representable value, 2048 - eps

# screen
COLS, ROWS = 640, 480
CX, CY = COLS / 2, ROWS / 2

# physics constants (must match the hardware)
G = 0.05             # gm = G * mass
EPS = 4.0             # softening (px^2)
MASS_K = 100.0        # mass = MASS_K * r^2
V_SCALE = 1.0         # 1.0 = circular orbit, < 1 falls inwards, > 1 swings outwards

# body generation
R_MIN, R_MAX, GAP = 3, 15, 10        # radius range, min px between body edges
D_MIN, D_MAX = 80, 200               # separation range for the N = 2 orbit (centre to centre)
COLORS = [0x1FF, 0x1C0, 0x038, 0x007, 0x1F8, 0x03F, 0x1C7]   # RRRGGGBBB

OUT_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "config", "init")

# convert to fixed point
def to_q(v):
    if abs(v) >= Q_MAX:
        raise ValueError(f"{v} does not fit Q{DW - FRAC}.{FRAC}")
    return int(round(v * (1 << FRAC))) & ((1 << DW) - 1)


def pack(vals, width):
    word = 0
    for i, v in enumerate(vals):
        word |= (v & ((1 << width) - 1)) << (i * width)
    return word


def mass(r):
    return MASS_K * r * r


def make_orbit(rng):
    """two bodies on a circular orbit around the screen centre"""
    while True:
        r = [rng.randint(R_MIN, R_MAX) for _ in range(2)]
        d = rng.uniform(D_MIN, D_MAX)
        if d <= r[0] + r[1] + GAP:
            continue

        m = [mass(ri) for ri in r]
        gm = [G * mi for mi in m]
        theta = rng.uniform(0, 2 * math.pi)
        c, s = math.cos(theta), math.sin(theta)
        spin = rng.choice([-1, 1])

        # distance of each body from the centre of mass (the heavier one sits closer)
        rho = [d * m[1] / (m[0] + m[1]), d * m[0] / (m[0] + m[1])]
        x = [CX + rho[0] * c, CX - rho[1] * c]
        y = [CY + rho[0] * s, CY - rho[1] * s]

        # (v_rel^2 / d) = (gm0 + gm1) * d / (d^2 + EPS)^1.5
        v_rel = V_SCALE * math.sqrt((gm[0] + gm[1]) * d * d / (d * d + EPS) ** 1.5)
        v = [v_rel * m[1] / (m[0] + m[1]), -v_rel * m[0] / (m[0] + m[1])]
        vx = [spin * -s * vi for vi in v]
        vy = [spin * c * vi for vi in v]

        # keep both bodies fully on screen
        if all(r[i] <= x[i] <= COLS - 1 - r[i] and r[i] <= y[i] <= ROWS - 1 - r[i] for i in range(2)):
            return dict(x=x, y=y, vx=vx, vy=vy, r=r, gm=gm, d=d, v_rel=v_rel)


def make_random(rng, n):
    """n non-overlapping bodies, zero velocity"""
    bodies = []
    while len(bodies) < n:
        r = rng.randint(R_MIN, R_MAX)
        x = rng.uniform(r, COLS - 1 - r)
        y = rng.uniform(r, ROWS - 1 - r)
        if all(math.dist((x, y), (bx, by)) > r + br + GAP for bx, by, br in bodies):
            bodies.append((x, y, r))
    return dict(x=[b[0] for b in bodies], y=[b[1] for b in bodies],
                vx=[0.0] * n, vy=[0.0] * n, r=[b[2] for b in bodies],
                gm=[G * mass(b[2]) for b in bodies], d=None, v_rel=None)


def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 2
    num_configs = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    rng = random.Random(1)

    configs = [make_orbit(rng) if n == 2 else make_random(rng, n) for _ in range(num_configs)]

    os.makedirs(OUT_DIR, exist_ok=True)

    fields = [  # name, key, width, encoder
        ("x",     "x",  DW, to_q),
        ("y",     "y",  DW, to_q),
        ("vx",    "vx", DW, to_q),
        ("vy",    "vy", DW, to_q),
        ("gm",    "gm", DW, to_q),
        ("r",     "r",  10, int),
        ("color", None, 9,  None),
    ]
    for name, key, width, enc in fields:
        with open(os.path.join(OUT_DIR, f"{name}.hex"), "w") as f:
            for c, cfg in enumerate(configs):
                if key is None:
                    vals = [COLORS[(c + i) % len(COLORS)] for i in range(n)]   # distinct colors per body
                    words = vals
                else:
                    vals = cfg[key]
                    words = [enc(v) for v in vals]
                shown = [round(v, 3) if isinstance(v, float) else v for v in vals]
                f.write(f"{pack(words, width):0{(n * width + 3) // 4}x}  // cfg {c}: {shown}\n")

    print(f"wrote {num_configs} configs x {n} bodies to {os.path.normpath(OUT_DIR)}")
    for c, cfg in enumerate(configs):
        if cfg["d"] is not None:
            period = 2 * math.pi * cfg["d"] / cfg["v_rel"] if cfg["v_rel"] else float("inf")
            print(f"  cfg {c}: r={cfg['r']} d={cfg['d']:.0f}px v_rel={cfg['v_rel']:.3f}px/t "
                  f"orbit period={period:.0f} time units  gm={[round(g, 1) for g in cfg['gm']]}")


if __name__ == "__main__":
    main()
