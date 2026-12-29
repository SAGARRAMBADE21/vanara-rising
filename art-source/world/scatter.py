"""Puts trees, bushes, plants and rocks on the land. python scatter.py [preview.jpg]
Needs terrain_cache.npz from make_terrain.py. Writes game/world/terrain/plants.bin.gz and plants.json."""
import gzip, json, sys, time
from pathlib import Path
import numpy as np
from scipy import ndimage as nd
from scipy.spatial import cKDTree
import layout as L

T0 = time.time()
HERE = Path(__file__).parent
OUT = HERE.parents[1] / "game/world/terrain"
D = np.load(HERE / "terrain_cache.npz")
h = D["h"]
N = h.shape[0]
HALF = L.SIZE / 2
R = np.random.default_rng(2024)
CELL = 64


def read(field, x, z):
    k = (N - 1) / L.SIZE
    return nd.map_coordinates(np.asarray(D[field], np.float32), [(z + HALF) * k, (x + HALF) * k], order=1, mode="nearest")


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def near(x, z, ax, az, r, f):
    return 1 - smooth(r, r + f, np.hypot(x - ax, z - az))


_big = nd.gaussian_filter(R.normal(0, 1, (256, 256)), 3.0, mode="wrap")
_big /= _big.std()


def patch(x, z, size, seed):
    return nd.map_coordinates(_big, [(z / size * 8 + seed * 37) % 256, (x / size * 8 + seed * 71) % 256], order=1, mode="wrap")


def points(step):
    n = int(L.SIZE / step)
    g = (np.arange(n) + 0.5) * step - HALF
    x, z = np.meshgrid(g, g)
    j = R.uniform(-0.46, 0.46, (2, n, n)) * step
    x, z = (x + j[0]).ravel(), (z + j[1]).ravel()
    keep = np.maximum(abs(x), abs(z)) < HALF - 12
    x, z = x[keep], z[keep]
    k = {f: read(f, x, z) for f in ("h", "slope", "trail", "woods", "sand", "snow", "wet", "flat")}
    for ax, az, r in ((-345, -50, 15), (-560, 230, 17)):      # clearings with trees around them
        ring = smooth(r, r + 5, np.hypot(x - ax, z - az)) * near(x, z, ax, az, 60, 10)
        k["flat"] = k["flat"] * (1 - ring)
        k["woods"] = np.maximum(k["woods"], ring)
    return x, z, k


def biome(x, z, k):
    """How much each place is mountain, deep forest, waterside, coast, grove, red stone."""
    b = {}
    b["high"] = np.maximum(smooth(128, 172, k["h"]), smooth(-400, -480, z) * smooth(105, 130, k["h"]))
    b["deep"] = np.maximum(near(x, z, -345, -50, 90, 70), np.maximum(near(x, z, -440, 6, 60, 50), near(x, z, -310, -170, 50, 60)))
    b["grove"] = near(x, z, -560, 230, 90, 80)
    b["coast"] = smooth(560, 680, z) * (1 - smooth(30, 60, k["h"]))
    b["red"] = smooth(300, 400, x) * (1 - smooth(180, 280, abs(z - 50)))
    b["water"] = 1 - smooth(8, 34, WATER(x, z))
    return b


water_far = nd.distance_transform_edt(D["wet"] < 0.5) * (L.SIZE / (N - 1))
WATER = lambda x, z: nd.map_coordinates(water_far.astype(np.float32), [(z + HALF) * (N - 1) / L.SIZE, (x + HALF) * (N - 1) / L.SIZE], order=1, mode="nearest")

taken = [np.zeros((1, 2)) + 1e6]
out = {}


def place(kind, x, z, size, sink=0.0, tilt=0.0, turn=None, stretch=0.10, tint=None):
    n = len(x)
    y = read("h", x, z)
    low = y.copy()
    r = 0.5 * size
    for a in range(6):
        low = np.minimum(low, read("h", x + np.cos(a * 1.05) * r, z + np.sin(a * 1.05) * r))
    y = low * 0.7 + y * 0.3 - sink * size
    yaw = R.random(n) * 2 * np.pi if turn is None else turn
    e = 1.0
    up = np.stack([read("h", x - e, z) - read("h", x + e, z), np.full(n, 2 * e), read("h", x, z - e) - read("h", x, z + e)], 1)
    up /= np.linalg.norm(up, axis=1, keepdims=True)
    up = np.array([0, 1, 0]) * (1 - tilt) + up * tilt + R.normal(0, 0.025, (n, 3)) * [1, 0, 1]
    up /= np.linalg.norm(up, axis=1, keepdims=True)
    f = np.stack([np.sin(yaw), np.zeros(n), np.cos(yaw)], 1)
    right = np.cross(up, f)
    right /= np.linalg.norm(right, axis=1, keepdims=True)
    f = np.cross(right, up)
    tall = size * R.uniform(1 - stretch, 1 + stretch, n)
    a = np.zeros((n, 16), np.float32)
    for i in range(3):
        a[:, i * 4 + 0], a[:, i * 4 + 1], a[:, i * 4 + 2] = right[:, i] * size, up[:, i] * tall, f[:, i] * size
    a[:, 3], a[:, 7], a[:, 11] = x, y, z
    a[:, 12] = np.clip(0.5 + 0.22 * patch(x, z, 90, 3) + R.normal(0, 0.14, n), 0, 1) if tint is None else tint
    a[:, 13], a[:, 14], a[:, 15] = R.random(n), size, tall
    out.setdefault(kind, []).append(a)


def grow(options, step, chance, room, size, **kw):
    """options: {kind: weight function}. Picks one kind for each point that gets a plant, keeping room between them."""
    x, z, k = points(step)
    b = biome(x, z, k)
    p = np.clip(chance(x, z, k, b), 0, 1)
    ok = R.random(len(x)) < p
    x, z, k = x[ok], z[ok], {f: v[ok] for f, v in k.items()}
    b = {f: v[ok] for f, v in b.items()}
    if room:
        d, _ = cKDTree(np.concatenate(taken)).query(np.stack([x, z], 1))
        ok = d > room
        x, z, k, b = x[ok], z[ok], {f: v[ok] for f, v in k.items()}, {f: v[ok] for f, v in b.items()}
        q = np.stack([x, z], 1)      # and between themselves
        order, keep, gone = R.permutation(len(q)), np.zeros(len(q), bool), np.zeros(len(q), bool)
        tree = cKDTree(q)
        for i in order:
            if not gone[i]:
                keep[i] = True
                gone[tree.query_ball_point(q[i], room)] = True
        x, z, k, b = x[keep], z[keep], {f: v[keep] for f, v in k.items()}, {f: v[keep] for f, v in b.items()}
        taken.append(np.stack([x, z], 1))
    w = np.stack([np.maximum(f(x, z, k, b), 0) + 1e-6 for f in options.values()])
    pick = (np.cumsum(w / w.sum(0), 0) < R.random(len(x))).sum(0)
    for i, kind in enumerate(options):
        m = pick == i
        if m.any():
            place(kind, x[m], z[m], R.uniform(*size, m.sum()), **kw)


dry = lambda k: (k["wet"] < 0.05) * (k["h"] > 1.6)
free = lambda k: (1 - smooth(0.02, 0.2, k["trail"])) * (1 - smooth(0.05, 0.45, k["flat"])) * dry(k)
firm = lambda k: 1 - smooth(0.8, 1.15, k["slope"])

# Big trees first, then the wood between them.
grow({"giant": lambda x, z, k, b: 1.0 * b["deep"] + 0.35 * b["grove"] + 0.15, "banyan": lambda x, z, k, b: 0.35 * b["deep"] + 1.0 * b["grove"] + 0.25 * (1 - b["deep"])},
     15, lambda x, z, k, b: (0.62 * np.maximum(b["deep"], b["grove"]) + 0.05) * k["woods"] * free(k) * (1 - smooth(0.4, 0.6, k["slope"])) * (1 - b["high"]) * (1 - b["red"]) * (1 - b["coast"]), 9.5, (0.72, 1.12), sink=0.02)
grow({"pine": lambda x, z, k, b: 2.4 * b["high"], "pine2": lambda x, z, k, b: 1.7 * b["high"], "bare": lambda x, z, k, b: 0.10 * b["high"] + 0.20 * b["grove"] + 0.18 * b["red"] + 0.03,
      "sal": lambda x, z, k, b: (1 - b["high"]) * (1 - b["coast"]) * (0.9 + 0.7 * patch(x, z, 160, 1)), "broad": lambda x, z, k, b: (1 - b["high"]) * (1 - b["coast"]) * 0.8,
      "broad2": lambda x, z, k, b: (1 - b["high"]) * (1 - b["coast"] * 0.6) * (0.55 + 0.4 * patch(x, z, 120, 2) + 0.8 * b["red"]),
      "palm": lambda x, z, k, b: 0.9 * b["water"] * (1 - b["deep"]) * (1 - b["high"]) + 2.0 * b["coast"], "palm2": lambda x, z, k, b: 0.6 * b["water"] * (1 - b["high"]) + 1.3 * b["coast"]},
     4.6, lambda x, z, k, b: (k["woods"] * (0.66 - 0.25 * b["red"]) + 0.020 + 0.07 * b["water"] * (k["sand"] < 0.9) + 0.05 * b["coast"] + 0.16 * smooth(0, 0.6, k["snow"]) * (k["snow"] < 0.97) * b["high"]) * free(k) * firm(k), 4.3, (0.66, 1.15), sink=0.01)
# Undergrowth.
grow({"bush": lambda x, z, k, b: 0.9 * (1 - b["coast"] * 0.5), "bush_b": lambda x, z, k, b: 0.8 + 0 * x, "bush_red": lambda x, z, k, b: np.maximum(patch(x, z, 70, 5) - 0.5, 0) * 1.4 + 0.35 * b["red"],
      "banana": lambda x, z, k, b: 1.0 * b["water"] * (1 - b["high"]) + 0.35 * b["deep"] + 0.3 * b["coast"], "fern": lambda x, z, k, b: 1.5 * b["deep"] + 1.3 * b["grove"] + 0.6 * k["woods"]},
     2.7, lambda x, z, k, b: (0.42 * k["woods"] + 0.05 + 0.30 * b["water"] * (k["sand"] < 0.75) + 0.12 * smooth(0.02, 0.12, k["trail"])) * np.clip(0.75 + 0.6 * patch(x, z, 26, 6), 0.1, 1.5) * (1 - smooth(0.1, 0.45, k["trail"])) * (1 - 0.88 * k["flat"]) * dry(k) * firm(k) * (1 - 0.9 * b["high"]) * (1 - k["snow"]), 0, (0.6, 1.25), sink=0.02, tilt=0.4)
grow({"fern": lambda x, z, k, b: 1 + 0 * x}, 1.7, lambda x, z, k, b: 0.42 * np.maximum(b["deep"], b["grove"]) * np.clip(0.4 + patch(x, z, 18, 7), 0, 1.4) * (1 - smooth(0.05, 0.35, k["trail"])) * (1 - 0.7 * k["flat"]) * dry(k) * firm(k), 0, (0.5, 1.15), sink=0.02, tilt=0.5)
grow({"log": lambda x, z, k, b: 1 + 0 * x}, 22, lambda x, z, k, b: 0.42 * k["woods"] * free(k) * (k["slope"] < 0.35) * (1 - b["high"]) * (0.4 + b["deep"] + b["grove"]), 2.6, (0.75, 1.2), sink=0.05, tilt=1.0)
# Stones: along the water, on slopes, singly in the grass.
stone = {"rock_a": lambda x, z, k, b: 1.0 + 0 * x, "rock_b": lambda x, z, k, b: 0.7 + 0 * x, "rock_c": lambda x, z, k, b: 0.8 + 0 * x}
grow(stone, 13, lambda x, z, k, b: (0.16 * smooth(0.25, 0.7, k["slope"]) + 0.20 * b["water"] + 0.035 + 0.2 * b["red"]) * (1 - smooth(0.0, 0.1, k["trail"])) * (1 - smooth(0.02, 0.3, k["flat"])) * (k["slope"] < 1.6), 3.0, (1.1, 3.1), sink=0.28, tilt=0.6, stretch=0.2)
grow(stone, 3.1, lambda x, z, k, b: (0.10 * smooth(0.25, 0.7, k["slope"]) + 0.30 * smooth(0.25, 0.8, k["sand"]) * (z < 640) + 0.02) * np.clip(0.6 + 0.8 * patch(x, z, 20, 8), 0, 1.6) * (1 - smooth(0.05, 0.3, k["trail"])) * (1 - 0.9 * k["flat"]) * (k["slope"] < 1.5) * (1 - k["snow"] * 0.8), 0, (0.16, 0.75), sink=0.25, tilt=0.8, stretch=0.25)
# Rock faces on the steep ground that can be seen from the ways and places.
def faces(step, low, high, size, share, kinds):
    x, z, k = points(step)
    away = WAY(x, z)
    ok = (k["slope"] > low) & (k["slope"] <= high) & (away < 420) & (k["snow"] < 0.6) & (R.random(len(x)) < share * np.clip(1.3 - away / 420, 0, 1)) & (k["h"] > 0.5) & (k["trail"] < 0.05) & (k["flat"] < 0.55)
    x, z = x[ok], z[ok]
    gx, gz = read("h", x + 2, z) - read("h", x - 2, z), read("h", x, z + 2) - read("h", x, z - 2)
    yaw = np.arctan2(-gx, -gz) + R.normal(0, 0.16, len(x))
    s = R.uniform(*size, len(x))
    pick = R.integers(0, len(kinds), len(x))
    for i, kind in enumerate(kinds):
        m = pick == i
        place(kind, x[m], z[m], s[m], turn=yaw[m], stretch=0.18)
        a = out[kind][-1]      # a little into the slope
        back = 0.55 * a[:, 14]
        a[:, 3] -= np.sin(yaw[m]) * back
        a[:, 11] -= np.cos(yaw[m]) * back
        a[:, 7] = read("h", x[m] + np.sin(yaw[m]) * a[:, 14] * 1.4, z[m] + np.cos(yaw[m]) * a[:, 14] * 1.4) - 0.6 * a[:, 14]


line = np.ones((N, N), bool)
for x, z, *_ in L.PLACES.values():
    line[int((z + HALF) * (N - 1) / L.SIZE), int((x + HALF) * (N - 1) / L.SIZE)] = False
line &= D["trail"] < 0.5
way_far = nd.distance_transform_edt(line) * (L.SIZE / (N - 1))
WAY = lambda x, z: nd.map_coordinates(way_far.astype(np.float32), [(z + HALF) * (N - 1) / L.SIZE, (x + HALF) * (N - 1) / L.SIZE], order=1, mode="nearest")
faces(13.5, 1.25, 9.0, (1.5, 2.7), 0.95, ["cliff_a", "cliff_b", "cliff_a", "cliff_c"])
faces(11.0, 0.95, 1.6, (0.9, 1.6), 0.40, ["cliff_a", "cliff_c", "cliff_d"])
faces(26.0, 0.25, 0.8, (0.45, 1.1), 0.22, ["cliff_d"])

# Every waterfall comes down a rock wall of its own.
wall = {"cliff_a": [], "cliff_b": [], "cliff_c": []}
for name, top, bottom, width in L.FALLS:
    top, bottom = np.array(top, float), np.array(bottom, float)
    drop = (bottom - top)[[0, 2]]
    out_way = drop / max(np.hypot(*drop), 0.1)
    side = np.array([out_way[1], -out_way[0]])
    tall, turn = top[1] - bottom[1], np.arctan2(*out_way)
    s = np.clip(width / 7.0, 1.1, 2.1)
    rows, half = int(np.ceil(tall / (5.2 * s))), int(np.ceil((width * 0.5 + 9.0 * s) / (6.0 * s)))
    for r in range(rows):
        t = 1.0 - (r + 0.35) / rows
        for c in range(-half, half + 1):
            across = (c + 0.5 * (r % 2)) * 6.0 * s + R.uniform(-1, 1) * s
            beside = max(abs(across) - width * 0.5, 0.0)
            here = top[[0, 2]] + drop * np.sqrt(t) + side * across - out_way * (2.6 * s - 0.32 * beside + R.uniform(0, 1.2) * s)
            wall[list(wall)[int(R.integers(0, 3))]].append((*here, s * R.uniform(0.95, 1.3), turn + R.normal(0, 0.14), bottom[1] + tall * (1.0 - t) - 2.6 * s - 0.05 * beside * (r + 1)))
for kind, rocks in wall.items():
    x, z, size, turn, y = np.array(rocks).T
    place(kind, x, z, size, turn=turn, stretch=0.15)
    out[kind][-1][:, 7] = y

# Lotuses on still water.
for lx, lz, level, r in L.LAKES:
    n = int(r * r * 0.12)
    a, d = R.random(n) * 6.28, np.sqrt(R.uniform(0.28, 0.93, n)) * r
    x, z = lx + np.cos(a) * d, lz + np.sin(a) * d
    ok = (read("h", x, z) < level - 0.35) & (patch(x, z, 22, 9) > -0.1)
    place("lotus", x[ok], z[ok], R.uniform(0.8, 1.35, ok.sum()))
    out["lotus"][-1][:, 7] = level

# Sorted by square, so that the game can take slices.
FAR = [k for k in json.load(open(HERE.parents[1] / "game/models/nature/cards.json"))["trees"]]
body, table, at = [], {}, 0
for kind, parts in out.items():
    a = np.concatenate(parts)
    big = CELL if kind in FAR else 32
    cx, cz = ((a[:, 3] + HALF) // big).astype(int), ((a[:, 11] + HALF) // big).astype(int)
    order = np.lexsort((cx, cz))
    a, cx, cz = a[order], cx[order], cz[order]
    key = cz * 1000 + cx
    first = np.concatenate([[0], np.nonzero(np.diff(key))[0] + 1, [len(a)]])
    table[kind] = {"count": len(a), "start": at, "cell": big, "cells": [[int(cx[i]), int(cz[i]), int(i), int(j - i)] for i, j in zip(first[:-1], first[1:])]}
    body.append(a)
    at += len(a)
    print(f"{kind:9s} {len(a):6d}")
data = np.concatenate(body).astype("<f4")
data = np.round(data * 512) / 512
(OUT / "plants.bin.gz").write_bytes(gzip.compress(data.tobytes(), 7))
json.dump({"count": len(data), "kinds": table}, open(OUT / "plants.json", "w"), separators=(",", ":"))
print("total", len(data), round((OUT / "plants.bin.gz").stat().st_size / 1e6, 2), "MB", round(time.time() - T0, 1), "s")
if len(sys.argv) > 1:
    from PIL import Image, ImageDraw
    img = Image.new("RGB", (1400, 1400), (90, 100, 80))
    d = ImageDraw.Draw(img)
    colour = {"giant": (20, 70, 20), "banyan": (30, 90, 60), "pine": (30, 60, 70), "pine2": (40, 75, 85), "palm": (190, 200, 60), "palm2": (190, 200, 60), "sal": (70, 130, 40), "broad": (50, 110, 30), "broad2": (110, 150, 50), "bare": (120, 90, 70), "rock_a": (200, 200, 200), "rock_b": (200, 200, 200), "rock_c": (200, 200, 200)}
    for kind, c in colour.items():
        for a in np.concatenate(out[kind]) if kind in out else []:
            if a[14] > 0.6:
                x, y = (a[3] + HALF) / L.SIZE * 1400, (a[11] + HALF) / L.SIZE * 1400
                r = {"giant": 5, "banyan": 6}.get(kind, 1.6)
                d.ellipse([x - r, y - r, x + r, y + r], fill=c)
    img.save(sys.argv[1], quality=88)
