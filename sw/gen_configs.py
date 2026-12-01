"""
Generate the initial configurations loaded by top.v (config/n<N>/*.hex, one folder per N).

usage: python gen_configs.py [N] [num_configs] [tries]
    N            max bodies of the hardware (N in top.v), default 32
    num_configs  must match NUM_CONFIGS in top.v, default 10
    tries        redraws of a setup that fails the check (default 60, about 5 minutes; 400 took 90 minutes)

Two kinds of setup, with 2 to 16 bodies:
    orbits   a binary, then a star with 2, 4, 7, 11 and 15 planets on circular orbits
    random   4, 8, 12 and 16 bodies at random places, rotating slowly around their centre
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
G = 0.05              # gm = G * mass
EPS = 4.0             # softening (px^2), must match force_pe / gen_lut.py
MASS_K = 100.0        # mass = MASS_K * r^2
DT = 0.32             # default time step of top.v (dt_lvl = 4)

# body generation
EDGE = 15             # keep bodies this far (px) from the screen edge at the start
COLORS = [0x1FF, 0x1C0, 0x038, 0x007, 0x03F, 0x1C7, 0x1F8 & 0x1BF, 0x0F8]   # RRRGGGBBB
STAR_COLOR = 0x1F8    # yellow

# acceptance test
CHECK_STEPS = 3000    # about 50 s at 60 Hz
MIN_GAP = 0.5         # px between body edges, at all times (bodies never overlap)
MAX_STEP = 4.0        # px a body may move in one step
MAX_TRIES = 60        # redraws of a setup that fails the check, can be set on the command line

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
def out_dirs(nmax):
    return [os.path.join(ROOT, "config", f"n{nmax}"), os.path.join(ROOT, "DE1", "config", f"n{nmax}")]


def to_q(v):
    if abs(v) >= Q_MAX:
        raise ValueError(f"{v} does not fit Q{DW - FRAC}.{FRAC}")
    return int(round(v * (1 << FRAC))) & ((1 << DW) - 1)


def pack(vals, width):
    word = 0
    for i, v in enumerate(vals):
        word |= (v & ((1 << width) - 1)) << (i * width)
    return word


def new_body(x, y, r, color, vx=0.0, vy=0.0):
    return dict(x=x, y=y, vx=vx, vy=vy, r=r, gm=G * MASS_K * r * r, color=color)


def accel(bodies, i):
    """acceleration of body i, same law as force_pe: gm_j * d / (d^2 + EPS)^1.5"""
    ax = ay = 0.0
    bi = bodies[i]
    for j, bj in enumerate(bodies):
        if j == i:
            continue
        dx, dy = bj["x"] - bi["x"], bj["y"] - bi["y"]
        k = bj["gm"] / (dx * dx + dy * dy + EPS) ** 1.5
        ax += k * dx
        ay += k * dy
    return ax, ay


def center_of_mass(bodies):
    m = sum(b["gm"] for b in bodies)
    return (sum(b["gm"] * b["x"] for b in bodies) / m, sum(b["gm"] * b["y"] for b in bodies) / m)


def set_circular(bodies, indices, center, spin, scale=1.0):
    """velocity for a circular orbit around center, from the real net acceleration"""
    acc = [accel(bodies, i) for i in indices]
    for i, (ax, ay) in zip(indices, acc):
        b = bodies[i]
        rx, ry = b["x"] - center[0], b["y"] - center[1]
        rho = math.hypot(rx, ry)
        ux, uy = rx / rho, ry / rho
        a_in = -(ax * ux + ay * uy)             # acceleration towards the centre
        v = scale * math.sqrt(max(a_in, 0.0) * rho)
        b["vx"], b["vy"] = -spin * uy * v, spin * ux * v


def remove_drift(bodies):
    """zero total momentum, so the system does not drift"""
    m = sum(b["gm"] for b in bodies)
    mvx = sum(b["gm"] * b["vx"] for b in bodies) / m
    mvy = sum(b["gm"] * b["vy"] for b in bodies) / m
    for b in bodies:
        b["vx"] -= mvx
        b["vy"] -= mvy


def gap(a, b):
    return math.hypot(a["x"] - b["x"], a["y"] - b["y"]) - a["r"] - b["r"]


def inside(bodies):
    return all(b["r"] + EDGE <= b["x"] <= COLS - 1 - b["r"] - EDGE and
               b["r"] + EDGE <= b["y"] <= ROWS - 1 - b["r"] - EDGE for b in bodies)


def bounce(b):
    """same as wall_bounce.v: centre kept at r..size-1-r, velocity mirrored when moving outward"""
    r = b["r"]
    for p, v, hi in (("x", "vx", COLS - 1), ("y", "vy", ROWS - 1)):
        if b[p] < r:
            b[p] = r
            if b[v] < 0:
                b[v] = -b[v]
        elif b[p] > hi - r:
            b[p] = hi - r
            if b[v] > 0:
                b[v] = -b[v]


def check(bodies):
    """run the setup, returns (smallest gap between two bodies, largest move in one step, steps survived)"""
    s = [dict(b) for b in bodies]
    n = len(s)
    min_gap = min((gap(s[i], s[j]) for i in range(n) for j in range(i)), default=1e9)
    max_step = 0.0
    survived = CHECK_STEPS
    for k in range(CHECK_STEPS):
        acc = [accel(s, i) for i in range(n)]
        for b, (ax, ay) in zip(s, acc):
            b["vx"] += ax * DT                  # velocity first, then position with the new velocity
            b["vy"] += ay * DT
            sx, sy = b["vx"] * DT, b["vy"] * DT
            b["x"] += sx
            b["y"] += sy
            bounce(b)
            max_step = max(max_step, math.hypot(sx, sy))
        for i in range(n):
            for j in range(i):
                min_gap = min(min_gap, gap(s[i], s[j]))
        if min_gap < MIN_GAP or max_step > MAX_STEP:      # already failed, no need to go on
            survived = k
            break
    return min_gap, max_step, survived


def binary(rng, n):
    """two bodies on a circular orbit around their centre of mass"""
    while True:
        r = [rng.randint(4, 12) for _ in range(2)]
        d = rng.uniform(80, 200)
        theta, spin = rng.uniform(0, 2 * math.pi), rng.choice([-1, 1])
        m = [x * x for x in r]
        rho = [d * m[1] / (m[0] + m[1]), d * m[0] / (m[0] + m[1])]
        c, s = math.cos(theta), math.sin(theta)
        bodies = [new_body(CX + rho[0] * c, CY + rho[0] * s, r[0], None),
                  new_body(CX - rho[1] * c, CY - rho[1] * s, r[1], None)]
        set_circular(bodies, [0, 1], (CX, CY), spin)
        if inside(bodies):
            return bodies


def star_system(rng, n):
    """a star in the middle (n - 1 planets), planets on circular orbits around it"""
    planets = n - 1
    bodies = [new_body(CX, CY, 15, STAR_COLOR)]
    spin = rng.choice([-1, 1])
    step = 170.0 / planets                      # orbits evenly spread between 45 and 215 px
    for k in range(planets):
        rho = 45 + k * step + rng.uniform(0, step * 0.3)
        a = rng.uniform(0, 2 * math.pi)
        bodies.append(new_body(CX + rho * math.cos(a), CY + rho * math.sin(a), 3, None))
    set_circular(bodies, list(range(1, n)), (CX, CY), spin)
    remove_drift(bodies)
    return bodies


def random_bodies(rng, n):
    """n bodies at random places, rotating slowly around their centre so they do not just fall in"""
    bodies = []
    while len(bodies) < n:
        b = new_body(rng.uniform(EDGE + 40, COLS - 1 - EDGE - 40), rng.uniform(EDGE + 40, ROWS - 1 - EDGE - 40),
                     rng.randint(3, 6), None)
        if inside([b]) and all(gap(b, o) > 14 for o in bodies):
            bodies.append(b)
    cx, cy = center_of_mass(bodies)
    for b in bodies:                            # centre of mass in the middle of the screen
        b["x"] += CX - cx
        b["y"] += CY - cy
    if not inside(bodies):
        return bodies
    set_circular(bodies, list(range(n)), (CX, CY), rng.choice([-1, 1]), rng.uniform(0.4, 0.8))
    remove_drift(bodies)
    return bodies


# (name, builder, number of bodies)
SETUPS = [
    ("binary orbit",        binary,        2),
    ("orbit, 2 planets",    star_system,   3),
    ("orbit, 4 planets",    star_system,   5),
    ("orbit, 7 planets",    star_system,   8),
    ("orbit, 11 planets",   star_system,   12),
    ("orbit, 15 planets",   star_system,   16),
    ("random, 4 bodies",    random_bodies, 4),
    ("random, 8 bodies",    random_bodies, 8),
    ("random, 12 bodies",   random_bodies, 12),
    ("random, 16 bodies",   random_bodies, 16),
]


def build(index, nmax, rng):
    name, make, n = SETUPS[index % len(SETUPS)]
    n = min(n, nmax)
    best = None
    for _ in range(MAX_TRIES):
        bodies = make(rng, n)
        if not inside(bodies):
            continue
        min_gap, max_step, survived = check(bodies)
        if best is None or survived > best[3]:      # keep the draw that lasts longest
            best = (bodies, min_gap, max_step, survived)
        if survived == CHECK_STEPS:
            break
    bodies, min_gap, max_step, survived = best
    k = 0
    for b in bodies:                            # distinct colors, the star keeps its own
        if b["color"] is None:
            b["color"] = COLORS[(k + index) % len(COLORS)]
            k += 1
    return name, bodies, min_gap, max_step, survived


# ------------------------------------------------------------------ output
def main():
    nmax = int(sys.argv[1]) if len(sys.argv) > 1 else 32
    num_configs = int(sys.argv[2]) if len(sys.argv) > 2 else 10
    if len(sys.argv) > 3:
        global MAX_TRIES
        MAX_TRIES = int(sys.argv[3])
    rng = random.Random(1)

    configs = [build(c, nmax, rng) for c in range(num_configs)]

    fields = [  # name, key, width, encoder
        ("x",     "x",     DW, to_q),
        ("y",     "y",     DW, to_q),
        ("vx",    "vx",    DW, to_q),
        ("vy",    "vy",    DW, to_q),
        ("gm",    "gm",    DW, to_q),
        ("r",     "r",     10, int),
        ("color", "color", 9,  int),
    ]
    written = []
    dirs = out_dirs(nmax)
    for out_dir in dirs:
        if out_dir != dirs[0] and not os.path.isdir(os.path.dirname(out_dir)):
            continue                             # no DE1 copy of the config folder
        os.makedirs(out_dir, exist_ok=True)
        written.append(os.path.normpath(out_dir))
        for fname, key, width, enc in fields:
            with open(os.path.join(out_dir, f"{fname}.hex"), "w") as f:
                for c, (name, bodies, _, _, _) in enumerate(configs):
                    words = [enc(b[key]) for b in bodies] + [0] * (nmax - len(bodies))   # unused slots are 0
                    shown = [round(b[key], 3) if isinstance(b[key], float) else b[key] for b in bodies]
                    f.write(f"{pack(words, width):0{(nmax * width + 3) // 4}x}  // cfg {c} ({name}): {shown}\n")
        with open(os.path.join(out_dir, "count.hex"), "w") as f:     # number of bodies of every config
            for c, (name, bodies, _, _, _) in enumerate(configs):
                f.write(f"{len(bodies):x}  // cfg {c} ({name}): {len(bodies)} bodies\n")

    print(f"wrote {num_configs} configs, up to {nmax} bodies, to " + ", ".join(written))
    for c, (name, bodies, min_gap, max_step, survived) in enumerate(configs):
        status = "ok" if survived == CHECK_STEPS else f"bodies touch after {survived} steps"
        print(f"  cfg {c}: {name:20s} {len(bodies):2d} bodies   smallest gap {min_gap:5.1f} px   "
              f"largest step {max_step:4.1f} px   {status}")


if __name__ == "__main__":
    main()
