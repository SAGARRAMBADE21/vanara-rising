"""Step 3: works out from the measured land which surface lies where, one point per metre.
Writes ground/work/cover_a|b|c.tga (how much of each surface; the last part of c is where flowers grow) and trace.tga (cracks, water streaks, wetness, broad variation)."""
import json

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

Image.MAX_IMAGE_PIXELS = None
land, water = json.load(open("land/ground.json")), json.load(open("land/water.json"))
z = (np.asarray(Image.open("land/ground.png")).astype(np.float32) - 32768) / 128 * land["scale_z"] / 100 + land["location_z_cm"] / 100
N = z.shape[0]
rng = np.random.default_rng(11)
CLIFF, LAYERED, MOSSY, HEIGHTS, FOREST, MEADOW, LEAVES, SHADE, PEBBLES, STONY, EARTH = range(11)


def noise(cell):
    """Smooth random patches about `cell` metres wide, middle 0, spread 1."""
    small = rng.standard_normal((N // cell + 5,) * 2).astype(np.float32)
    n = nd.zoom(small, cell, order=3 if cell > 4 else 1)[:N, :N]
    return n / n.std()


def step(low, high, v):
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def slope_of(a, metres=1):
    gy, gx = np.gradient(a, metres)
    return np.degrees(np.arctan(np.hypot(gx, gy))).astype(np.float32)


# --- where the water is: distance to the shore and height above the water
wet, level = Image.new("1", (N, N)), np.zeros((N, N), np.float32)
draw = ImageDraw.Draw(wet)
draw.polygon([tuple(p) for p in water["lake"]["shore"]], fill=1)
levels = Image.new("F", (N, N), 0.0)
paint = ImageDraw.Draw(levels)
paint.polygon([tuple(p) for p in water["lake"]["shore"]], fill=water["lake"]["z"])
for name in ("river_in", "river_out", "stream", "cascade"):
    line = water[name]
    for a, b in zip(line, line[1:]):
        for t in np.linspace(0, 1, 12):
            x, y, w, s = [a[k] + (b[k] - a[k]) * t for k in ("x", "y", "width", "z")]
            box = (x - w / 2, y - w / 2, x + w / 2, y + w / 2)
            draw.ellipse(box, fill=1)
            paint.ellipse(box, fill=s)
wet, levels = np.asarray(wet), np.asarray(levels)
shore, at = nd.distance_transform_edt(~wet, return_indices=True)
shore = shore.astype(np.float32)
above = z - levels[at[0], at[1]]
del at

# --- shape of the land
slope = slope_of(nd.gaussian_filter(z, 1.5))
broad = slope_of(nd.gaussian_filter(z, 8))
n4, n14, n45, n160 = noise(4), noise(14), noise(45), noise(160)
s = slope + 2.0 * n4 + 2.5 * n14
rock = step(37, 43, s)
near_cliff = np.sqrt(nd.zoom(nd.gaussian_filter((slope > 45).astype(np.float32)[::4, ::4], 9), 4, order=1)[:N, :N])
near_cliff = np.pad(near_cliff, ((0, N - near_cliff.shape[0]), (0, N - near_cliff.shape[1])), "edge")
high = step(330, 460, z + 35 * n45)

# --- the surfaces, laid one over the other: each new one covers what lies below it
cover = np.zeros((11, N, N), np.float32)


def lay(i, amount):
    global cover
    amount = np.clip(amount, 0, 1)
    cover *= 1 - amount
    cover[i] += amount


lay(FOREST, np.ones((N, N), np.float32))                                               # jungle everywhere; what follows are the exceptions
clearing = step(1.05, 1.3, n160 + 0.35 * n45 + 0.12 * n14) * (1 - step(6, 11, broad))
lay(MEADOW, clearing)
lay(LEAVES, clearing * step(0.35, 0.75, n45 * 0.7 + n14 * 0.35 + n4 * 0.1))            # drier patches in the clearings
lay(SHADE, step(0.3, 0.7, n45 * 0.6 - n160 * 0.4 + n14 * 0.4) * step(8, 13, broad))     # thin grass under trees
lay(EARTH, 0.7 * step(2.0, 2.4, n14 * 0.8 + n45 * 0.6 + n4 * 0.25))                    # a few small spots of bare earth
lay(HEIGHTS, high)
lay(STONY, step(0.42, 0.62, near_cliff + 0.10 * n14 + 0.05 * n45 + 0.3 * step(21, 30, s)) * (1 - 0.6 * high))
lay(MOSSY, np.maximum(step(29, 35, s), step(1.7, 2.1, n14 * 0.9 + n4 * 0.5) * step(9, 15, broad)))
lay(CLIFF, rock)
# LAYERED stays free here: its bands repeat on high walls, it is meant for the caves
strip = 1.5 + 5.0 * step(0.5, 1.6, n45 + 0.3 * n14)                                     # gravel: a narrow strip along the water, only here and there a real beach
lay(PEBBLES, step(strip + 1.5, strip - 1.0, shore + 0.9 * n14 + 0.6 * n4) * step(1.4, 0.7, above) * step(34, 26, slope))
cover[PEBBLES][wet & (slope < 40)] = 1
cover[:PEBBLES, wet & (slope < 40)] = 0
cover[PEBBLES + 1:, wet & (slope < 40)] = 0

# --- where rain runs down the rock: every point passes its water on to its lowest neighbour (2 m grid)
low = nd.gaussian_filter(z, 1)[::2, ::2]
M = low.shape[0]
low = low + 0.25 * rng.standard_normal(low.shape).astype(np.float32)
best, to = np.zeros((M, M), np.float32), np.arange(M * M).reshape(M, M).copy()
edge = np.pad(low, 1, constant_values=1e9)
for dy in (-1, 0, 1):
    for dx in (-1, 0, 1):
        if dy or dx:
            fall = (low - edge[1 + dy:M + 1 + dy, 1 + dx:M + 1 + dx]) / (dx * dx + dy * dy) ** 0.5
            more = fall > best
            best[more] = fall[more]
            to[more] = np.arange(M * M).reshape(M, M)[more] + dy * M + dx
flow = (rng.random(M * M) ** 6 * 7).tolist()
to = to.ravel().tolist()
for i in np.argsort(-low, axis=None).tolist():
    if to[i] != i:
        flow[to[i]] += flow[i]
flow = np.log2(1 + np.array(flow, np.float32).reshape(M, M))
streak = nd.gaussian_filter(step(2.4, 5.6, flow), 0.9)
streak = nd.zoom(streak, 2, order=1)[:N, :N]
streak = np.pad(streak, ((0, N - streak.shape[0]), (0, N - streak.shape[1])), "edge")
crack = np.clip(0.5 + (z - nd.gaussian_filter(z, 3)) / (0.5 + 0.03 * slope), 0, 1)
damp = np.where(wet, 1, step(1.0, 0.15, above + 0.15 * n4) * step(12, 4, shore))
foot = water["fall"]["foot"]
gy, gx = np.mgrid[0:N, 0:N].astype(np.float32)
damp = np.maximum(damp, step(75, 20, np.hypot(gx - foot[0], gy - foot[1]) + 10 * n14) * 0.9)  # spray of the waterfall
vary = np.clip(0.5 + 0.13 * n160 + 0.10 * n45 + 0.05 * n14, 0, 1)

# --- groves in blossom near the water, and flowers under them and in the clearings
n110, n9 = noise(110), noise(9)
blossom = step(0.95, 1.3, n110 + 0.2 * n45) * step(2, 5, shore) * step(260, 170, shore) * step(15, 9, broad)
flowers = np.maximum(clearing * step(-0.1, 0.9, n14 * 0.7 + n9 * 0.5), 0.75 * blossom * step(-0.6, 0.5, n9)) * (1 - cover[PEBBLES]) * (1 - rock) * ~wet
depth = np.where(wet, levels - z, -np.maximum(above, 0.0)).astype(np.float32)                                   # of the water; below 0 on land


def save(name, parts):
    a = np.zeros((4096, 4096, 4), np.uint8)
    for i, p in enumerate(parts):
        a[..., i] = np.pad((np.clip(p, 0, 1) * 255 + 0.5).astype(np.uint8), ((0, 4096 - N),) * 2, "edge")
    Image.fromarray(a, "RGBA").save(f"ground/work/{name}.tga")


save("cover_a", cover[0:4])
save("cover_b", cover[4:8])
save("cover_c", [*cover[8:11], flowers])
save("trace", (crack, streak, damp, vary))
np.savez("ground/work/zones.npz", shore=shore[::2, ::2], broad=broad[::2, ::2], near_cliff=near_cliff[::2, ::2], blossom=blossom[::2, ::2], depth=depth)  # for the plants
print("share of the land:", {n: round(float(cover[i].mean()), 3) for i, n in enumerate("cliff layered mossy heights forest meadow leaves shade pebbles stony earth".split())})
print("sum of the parts: %.3f to %.3f" % (cover.sum(0).min(), cover.sum(0).max()))
colour = np.array([(190, 165, 140), (190, 120, 70), (110, 120, 90), (140, 150, 70), (50, 95, 40), (110, 170, 60), (170, 160, 80), (70, 75, 35), (200, 200, 205), (90, 100, 70), (150, 75, 45)], np.float32)
pic = np.tensordot(cover[:, ::3, ::3], colour, (0, 0))
hill = np.gradient(z[::3, ::3], 3)
pic *= np.clip(0.85 - 0.35 * (hill[0] + hill[1]) / np.sqrt(1 + hill[0] ** 2 + hill[1] ** 2), 0.3, 1.3)[..., None]
pic[streak[::3, ::3] * rock[::3, ::3] > 0.4] *= 0.6
pic[wet[::3, ::3]] = (60, 110, 140)
Image.fromarray(np.clip(pic, 0, 255).astype(np.uint8)).save("ground/work/cover.jpg", quality=90)
