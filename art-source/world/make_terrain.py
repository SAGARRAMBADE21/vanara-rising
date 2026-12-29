"""Shapes the terrain and writes height, normal and ground maps for the game."""
import gzip
import json
from pathlib import Path
import sys
import time

import numpy as np
from PIL import Image
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).parent))
import layout as L
from rivers import rivers_cut

OUT = Path(__file__).resolve().parents[2] / "game/world/terrain"
DRAFT = "--draft" in sys.argv      # half resolution, for trying out the layout
STEP = 2 if DRAFT else 1
N = L.SIZE // STEP + 1
ax = np.linspace(-L.SIZE / 2, L.SIZE / 2, N, dtype=np.float32)
X, Z = np.meshgrid(ax, ax)
t0 = time.time()


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise(scale, seed, octaves=5, gain=0.5, ridged=False, warp=None):
    out, amp, total = np.zeros((N, N), np.float32), 1.0, 0.0
    for o in range(octaves):
        cells = max(int(L.SIZE / (scale / 2 ** o)) + 1, 2)
        if cells > N:
            break
        grid = np.random.default_rng(seed + o * 101).random((cells + 3, cells + 3), np.float32) * 2 - 1
        big = Image.fromarray(grid).resize((N, N), Image.BICUBIC, box=(1, 1, cells + 1, cells + 1))
        v = np.asarray(big, np.float32) * 1.7
        if ridged:
            v = 1 - np.abs(v) * 1.9
        out += v * amp
        total += amp
        amp *= gain
    out /= total
    if warp is not None:
        half = L.SIZE / 2
        out = nd.map_coordinates(out, [(Z + warp[1] + half) / STEP, (X + warp[0] + half) / STEP], order=1, mode="nearest")
    return out


def path_field(points, reach=110):
    """Distance to a line of (x, z, h), up to `reach`, and the height at the nearest spot."""
    best = np.full((N, N), 1e9, np.float32)
    height = np.zeros((N, N), np.float32)
    half = L.SIZE / 2
    for (x0, z0, h0), (x1, z1, h1) in zip(points, points[1:]):
        c0, c1 = (int(np.clip((v + half) / STEP, 0, N)) for v in (min(x0, x1) - reach, max(x0, x1) + reach))
        r0, r1 = (int(np.clip((v + half) / STEP, 0, N)) for v in (min(z0, z1) - reach, max(z0, z1) + reach))
        box = (slice(r0, r1), slice(c0, c1))
        x, z, dx, dz = X[box], Z[box], x1 - x0, z1 - z0
        t = np.clip(((x - x0) * dx + (z - z0) * dz) / max(dx * dx + dz * dz, 1e-6), 0, 1)
        d = np.hypot(x - x0 - t * dx, z - z0 - t * dz)
        near = d < best[box]
        best[box] = np.where(near, d, best[box])
        height[box] = np.where(near, h0 + t * (h1 - h0), height[box])
    return best, height


def bump(x, z, r, f):
    return 1 - smooth(r, r + f, np.hypot(X - x, Z - z))


warp = (noise(260, 11, 3) * 60, noise(260, 23, 3) * 60)
hills = noise(520, 31, 6, 0.5, warp=warp)
ridge = noise(430, 47, 6, 0.52, ridged=True, warp=warp)
fine = noise(48, 59, 4, 0.5)

# The large shape: high in the north, falling to the sea, walls to the east and west.
south = smooth(-900, 820, Z)
h = 118 - 96 * south + hills * 30
north = 1 - smooth(-760, -430, Z)
h += north * (70 + 150 * np.clip(ridge, 0, 1))
rim = smooth(700, 980, np.abs(X + hills * 60)) * (1 - smooth(600, 800, Z) * 0.6)
h += rim * (110 + 150 * np.clip(ridge, 0, 1))
# The Vindhya ridge the southern party has to cross.
vindhya = np.exp(-((Z - 500 - hills * 40) / 62) ** 2) * smooth(-1000, -300, X + 700)
h += vindhya * (58 + 62 * np.clip(ridge, 0, 1))
# Rishyamuka hill, the massif around Kishkindha, the hill behind the shrine, Mahendra.
h += bump(-225, -372, 30, 150) * 34
city = np.hypot((X - 180) / 1.1, Z + 290)
h += smooth(66, 112, city) * (1 - smooth(150, 290, city)) * (92 + 26 * ridge)
h += np.exp(-(((X + 545) / 70) ** 2 + ((Z - 20) / 88) ** 2)) * 62
h += np.exp(-(((X - 486) / 118) ** 2 + ((Z - 604) / 104) ** 2)) * 150
h += bump(-640, -470, 60, 90) * 34
# Green peaks wherever the route does not pass.
keep = np.zeros((N, N), np.float32)
for x, z, y, r, f in L.PLACES.values():
    keep = np.maximum(keep, bump(x, z, r + 20, 120))
for pts, half in L.TRAILS:
    keep = np.maximum(keep, 1 - smooth(26, 128, path_field(L.spline([(a, b, 0) for a, b in pts], 24), 140)[0]))
inland = 1 - smooth(640, 740, Z)
keep = np.maximum(keep, bump(-320, -90, 90, 90))     # the great forest lies in rolling ground
h += bump(-330, -90, 110, 80) * noise(64, 171, 3, 0.45) * 7
peaks = smooth(-0.05, 0.42, noise(210, 131, 3, 0.45, warp=warp)) * (0.55 + 0.6 * np.clip(noise(120, 151, 4, 0.5, ridged=True, warp=warp), 0, 1))
h += peaks * 105 * (1 - keep) * inland * (1 - bump(500, 50, 100, 60))
# The hills so far are only a wish for how high the land should be. Now it rises to that while rain and rivers cut it, so that
# ridges, spurs and valleys belong together. Trails, places and water stay where they are and are what the valleys drain to.
def carve_land(h):
    wish = nd.gaussian_filter(h, 10 / STEP)
    low = lambda a, m: np.asarray(Image.fromarray(a.astype(np.float32)).resize((m, m), Image.BICUBIC))
    small = low(wish, 513)
    floor = nd.gaussian_filter(nd.grey_erosion(small, size=(45, 45)), 12)
    floor = np.minimum(floor, small)
    water = np.zeros((N, N), np.float32)
    for name, (pts, half) in L.RIVERS.items():
        water = np.maximum(water, 1 - smooth(half + 4, half + 8, path_field(L.spline(pts, 9, 4.5, len(name)))[0]))
    for x, z, level, r in L.LAKES:
        water = np.maximum(water, bump(x, z, r, 10))
    hold = np.maximum(np.maximum(water, keep > 0.55), Z > 760).astype(np.float32)
    rise = np.maximum(small - floor, 0)
    now = floor + rise * 0.25
    for m, rounds in ((513, 70), (1025, 14)):
        f = low(hold, m) > 0.5
        f[0, :] = f[-1, :] = f[:, 0] = f[:, -1] = True
        goal, bottom = low(small, m), low(floor, m)
        now = np.where(f, goal, np.maximum(low(now, m), bottom) + np.random.default_rng(m).random((m, m)).astype(np.float32) * 1.5)
        cell = L.SIZE / (m - 1)
        now = rivers_cut(now, low(rise, m) * 0.10, f, cell, rounds, 0.030, 0.12)
        tall = nd.gaussian_filter(np.maximum(now - bottom, 0), 70 / cell) + 1
        now = np.where(f, goal, bottom + np.maximum(now - bottom, 0) * np.clip((nd.gaussian_filter(np.maximum(goal - bottom, 0), 70 / cell) + 1) / tall, 0.3, 4.0))
    out = low(now, N)
    w = nd.gaussian_filter(np.clip(keep * 1.6 - 0.2, 0, 1), 14 / STEP)
    w = np.maximum(w, smooth(700, 790, Z))
    return h * w + (out + fine * 1.6 + noise(17, 63, 2) * 0.7) * (1 - w)


h = carve_land(h)
print("rivers cut the hills", round(time.time() - t0, 1))
# Rock pillars and tables of the red cliffs.
mesa = noise(74, 71, 2, 0.4)
region = bump(500, 50, 90, 90)
h += region * smooth(0.02, 0.16, mesa) * (44 + 26 * noise(150, 83, 2))
# Stone breaks into steps on steep ground.
step = 13.0
level = np.floor(h / step + fine * 0.35)
part = h / step + fine * 0.35 - level
terraced = (level + smooth(0.5, 0.95, part) - fine * 0.35) * step
gz, gx = np.gradient(nd.gaussian_filter(h, 5 / STEP), STEP)
steep = smooth(0.42, 0.95, np.hypot(gx, gz))
rocky = np.clip(region + smooth(60, 105, city) * (1 - smooth(200, 300, city)) + vindhya * 0.8 + rim * 0.5 + bump(-600, -440, 80, 60) + bump(-520, 20, 60, 40) + peaks * 0.2, 0, 1) * steep
h = h * (1 - rocky * 0.72) + terraced * rocky * 0.72
# Sea.
coast = 772 + hills * 46 - bump(486, 604, 60, 200) * -46
h = np.where(True, h, h) * (1 - smooth(-40, 26, Z - coast)) + (-14 - 10 * smooth(0, 180, Z - coast)) * smooth(-40, 26, Z - coast)
print("shape", round(time.time() - t0, 1))


def erode(a, rounds=70):
    """Water carries soil downhill (small pipe model at half resolution)."""
    b = a[::2 // STEP, ::2 // STEP].copy()
    base = b.copy()
    water, soil = np.zeros_like(b), np.zeros_like(b)
    for i in range(rounds):
        water += 0.02
        level = b + water
        flow_out, moved_w, moved_s = np.zeros_like(b), np.zeros_like(b), np.zeros_like(b)
        diffs = [np.maximum(level - np.roll(level, s, a_), 0) for s, a_ in ((1, 0), (-1, 0), (1, 1), (-1, 1))]
        total = sum(diffs) + 1e-6
        out = np.minimum(water, total * 0.25)
        for (s, a_), d in zip(((1, 0), (-1, 0), (1, 1), (-1, 1)), diffs):
            part = out * d / total
            moved_w += np.roll(part, -s, a_)
            moved_s += np.roll(soil * d / total * (out / (water + 1e-6)), -s, a_)
        soil = soil * (1 - out / (water + 1e-6)) + moved_s
        water = (water - out + moved_w) * 0.97
        cap = np.minimum(out * total * 0.12, 0.6)
        change = np.clip((cap - soil) * 0.35, -0.25, 0.25)
        b -= change
        soil += change
        slip = sum(np.maximum(np.abs(b - np.roll(b, s, a_)) - 3.2, 0) * np.sign(np.roll(b, s, a_) - b) for s, a_ in ((1, 0), (-1, 0), (1, 1), (-1, 1)))
        b += slip * 0.08
    delta = nd.zoom(b - base, (N / b.shape[0], N / b.shape[1]), order=1)
    return a + np.clip(delta, -9, 7)


h = erode(h)
print("erosion", round(time.time() - t0, 1))

# Water beds.
wet = np.zeros((N, N), np.float32)
shore = np.zeros((N, N), np.float32)
surface = np.full((N, N), -100, np.float32)
for name, (pts, half) in L.RIVERS.items():
    pts = L.spline(pts, 9, 4.5, len(name))
    d, level = path_field(pts)
    d = d + fine * 4
    bed = level - 2.6 * (1 - smooth(0, half, d)) - 0.1
    away = np.maximum(d - half, 0)
    valley = level + 0.024 * away ** 2 + 0.22 * away + smooth(0, 10, away) * 1.2
    h = np.where(d < half, np.minimum(bed, h), np.minimum(h, valley))
    h = np.where((d < half + 1) & (h < level - 3.4), level - 3.4, h)
    wet = np.maximum(wet, 1 - smooth(half * 0.9, half + 5, d))
    shore = np.maximum(shore, 1 - smooth(half, half + 15, d))
    surface = np.where(d < half + 6, level, surface)
for x, z, level, r in L.LAKES:
    d = np.hypot(X - x, Z - z) + fine * r * 0.25
    h = np.where(d < r, np.minimum(h, level - 5.5 * (1 - smooth(r * 0.3, r, d)) - 0.15), np.minimum(h, level + 0.03 * np.maximum(d - r, 0) ** 2 + 0.2 * np.maximum(d - r, 0) + 1.2 * smooth(r, r + 8, d)))
    wet = np.maximum(wet, 1 - smooth(r * 0.95, r + 4, d))
    shore = np.maximum(shore, 1 - smooth(r, r + 16, d))
    surface = np.where(d < r + 6, level, surface)

# Trails, then places. Water stays water.
trail = np.zeros((N, N), np.float32)


def ground(x, z):
    return float(nd.map_coordinates(h, [[(z + L.SIZE / 2) / STEP], [(x + L.SIZE / 2) / STEP]], order=1)[0])


known = {(p[0], p[1]): p[2] for p in L.PLACES.values()}
for pts, half in L.TRAILS:
    line = []
    line = [p[:2] for p in L.spline([(a, b) for a, b in pts], 11, 3.2, half)]
    line = [min(((q[0], q[1]) for q in known if np.hypot(q[0] - p[0], q[1] - p[1]) < 0.5), default=p) for p in line]
    along = np.array([ground(*p) for p in line])
    fixed = np.array([known.get((p[0], p[1]), np.nan) for p in line])
    for _ in range(60):
        along = np.where(np.isnan(fixed), nd.uniform_filter1d(along, 5, mode="nearest"), fixed)
    d, level = path_field([(p[0], p[1], a) for p, a in zip(line, along)], 90)
    beside = np.maximum(d - half - 5, 0)      # a way runs in a valley, never in a slot
    h = np.where(d < 88, np.minimum(h, level + 1.5 + 0.34 * beside + 0.0075 * beside ** 2 + fine * 2 * smooth(0, 14, beside)), h)
    w = (1 - smooth(half + 1, half + 17, d + fine * 3)) * (1 - wet)
    h = h * (1 - w) + (level + fine * 0.35) * w
    trail = np.maximum(trail, (1 - smooth(half * 0.35, half * 1.15, d + fine * 2.4)) * (1 - wet))
flat = np.zeros((N, N), np.float32)
for x, z, y, r, f in L.PLACES.values():
    w = bump(x, z, r, f) * (1 - wet)
    h = h * (1 - w) + (y + fine * 0.4 * smooth(0, r, np.hypot(X - x, Z - z))) * w
    flat = np.maximum(flat, w)

# The gorge under the giant branch: steep walls, a clear drop.
d, level = path_field([(-368, -400, 60), (-366, -300, 52), (-380, -214, 47)])
edge = smooth(17, 25, d + fine * 6)
inside = 1 - smooth(24, 34, d)
h = np.where(inside > 0, h * (1 - inside) + (np.minimum(h, level - 2.2) * (1 - edge) + np.maximum(h, 78) * edge) * inside, h)
h += fine * 0.5 * (1 - flat) * (1 - wet)
h = h.astype(np.float32)
print("water, trails", round(time.time() - t0, 1), "range", h.min(), h.max())

gz, gx = np.gradient(nd.gaussian_filter(h, 0.6 / STEP), STEP)
slope = np.hypot(gx, gz)
n = np.stack([-gx, np.ones_like(h), -gz], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
snow = smooth(168, 206, h + fine * 16 + hills * 10) * (1 - smooth(0.9, 1.7, slope)) * (1 - smooth(-460, -380, Z))
sand = np.clip(np.maximum(shore * (1 - smooth(1.0, 2.0, slope)), (1 - smooth(2.5, 8, h)) * smooth(560, 680, Z)), 0, 1)
woods = smooth(-0.24, 0.2, hills + noise(120, 97, 3) * 0.7)
woods = np.maximum(woods, peaks * (1 - keep))
for x, z, r, f, a in [(-345, -50, 90, 70, 1), (-440, 6, 60, 50, 1), (-560, 230, 90, 80, 1), (-300, -200, 60, 60, .8), (70, 190, 100, 60, 0), (420, 70, 90, 80, .15), (236, 726, 100, 60, 0), (168, -178, 60, 30, .1), (-500, -300, 40, 40, .35)]:
    w = bump(x, z, r, f)
    woods = woods * (1 - w) + a * w
woods *= (1 - snow) * (1 - sand) * (1 - smooth(0.75, 1.15, slope)) * (h > 3)
occl = np.clip(1 - (nd.gaussian_filter(h, 14 / STEP) - h) * 0.045, 0.35, 1)

lo, hi = float(np.floor(h.min())), float(np.ceil(h.max()))
save = lambda a, name: Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)).save(OUT / name, optimize=True)
if not DRAFT:
    (OUT / "height.bin.gz").write_bytes(gzip.compress((np.round(h * 32) / 32).astype("<f4").tobytes(), 6))
    save(np.dstack([n[:-1, :-1, 0] * .5 + .5, n[:-1, :-1, 2] * .5 + .5, occl[:-1, :-1]]), "normal.png")
    save(np.dstack([trail, woods, sand, snow])[:-1, :-1], "ground.png")
places = {k: [v[0], round(ground(v[0], v[1]), 2), v[1]] for k, v in L.PLACES.items()}
if not DRAFT:
    json.dump({"size": L.SIZE, "samples": N, "low": lo, "high": hi, "places": places,
               "rivers": {k: {"points": [[round(p[0], 2), round(p[2], 2), round(p[1], 2)] for p in L.spline(v[0], 9, 4.5, len(k))], "half": v[1]} for k, v in L.RIVERS.items()},
               "lakes": [[x, y, z, r] for x, z, y, r in L.LAKES],
               "falls": [{"id": i, "top": t, "bottom": b, "width": w} for i, t, b, w in L.FALLS]}, open(OUT / "world.json", "w"), indent=1)
    np.savez(Path(__file__).parent / "terrain_cache.npz", h=h.astype(np.float32), slope=slope.astype(np.float16), trail=trail.astype(np.float16), woods=woods.astype(np.float16), sand=sand.astype(np.float16), snow=snow.astype(np.float16), wet=wet.astype(np.float16), flat=flat.astype(np.float16))

# A shaded picture for checking, when a path is given.
picture = next((a for a in sys.argv[1:] if not a.startswith("--")), None)
if not picture:
    sys.exit()
sun = np.array([-0.55, 0.62, -0.56])
lit = np.clip(n @ sun, 0, 1)[..., None] * 0.85 + 0.2
col = np.where(slope[..., None] > 0.95, [.46, .42, .38], [.36, .46, .22])
col = col * (1 - woods[..., None]) + np.array([.14, .28, .11]) * woods[..., None]
for m, c in ((sand, [.62, .56, .44]), (trail, [.6, .47, .3]), (snow, [.93, .95, 1])):
    col = col * (1 - m[..., None]) + np.array(c) * m[..., None]
col = np.where((h < surface - .05)[..., None] | (h < 0)[..., None], [.16, .36, .46], col) * lit
Image.fromarray(np.clip(col * 255, 0, 255).astype(np.uint8)).resize((1400, 1400), Image.LANCZOS).save(Path(picture), quality=88)
print("done", round(time.time() - t0, 1))
for k, v in L.PLACES.items():
    if abs(places[k][1] - v[2]) > 2.5:
        print("off:", k, places[k][1], "wanted", v[2])
