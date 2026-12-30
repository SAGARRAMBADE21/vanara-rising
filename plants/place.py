"""Step 4: works out where trees, bamboo, bananas, ferns, bushes, reeds, stones and dead wood stand. Grass, flowers and twigs grow by themselves from the land's material.
Reads the maps of ground/cover.py, writes plants/places.json: for every kind a list of [x, y, z (metres), turn, size, model number 0..1, tilt forward, tilt sideways]."""
import json

import numpy as np
from PIL import Image
from scipy import ndimage as nd

Image.MAX_IMAGE_PIXELS = None
land = json.load(open("land/ground.json"))
z = (np.asarray(Image.open("land/ground.png")).astype(np.float32) - 32768) / 128 * land["scale_z"] / 100 + land["location_z_cm"] / 100
N = z.shape[0]
a, b, c = (np.asarray(Image.open(f"ground/work/cover_{k}.tga"))[:N, :N] for k in "abc")
cliff, mossy, heights = a[..., 0], a[..., 2], a[..., 3]
forest, meadow, leaves, shade = (b[..., i] for i in range(4))
pebbles, stony, earth = (c[..., i] for i in range(3))
zones = np.load("ground/work/zones.npz")
shore, broad, near_cliff, blossom, depth = (zones[k] for k in ("shore", "broad", "near_cliff", "blossom", "depth"))
gy, gx = np.gradient(nd.gaussian_filter(z, 1))
rng = np.random.default_rng(23)


def patches(cell):
    n = nd.zoom(rng.standard_normal((N // cell + 5,) * 2).astype(np.float32), cell / 4, order=1)[:N // 4 + 2, :N // 4 + 2]
    return n / n.std()


clump30, clump90, clump12 = patches(30), patches(90), patches(12)


def step(low, high, v):
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


class Spots:
    """Candidate places with what the maps say about each: one per cell of a shaken grid, or `gap` per square metre of an area."""

    def __init__(self, gap, area=None):
        if area is None:
            n = int((N - 20) / gap)
            r, q = np.mgrid[0:n, 0:n].astype(np.float32)
            self.x = (10 + (q + 0.5 * (r % 2) + rng.uniform(0.08, 0.92, q.shape)) * gap).ravel().clip(3, N - 4)
            self.y = (10 + (r + rng.uniform(0.08, 0.92, r.shape)) * gap).ravel().clip(3, N - 4)
        else:
            r, q = np.nonzero(area)
            some = rng.integers(0, r.size, int(r.size * gap))
            self.x, self.y = (np.clip(v[some] + rng.random(some.size), 3, N - 4).astype(np.float32) for v in (q, r))
        i, j = self.y.astype(int), self.x.astype(int)
        for name, m in dict(cliff=cliff, mossy=mossy, heights=heights, forest=forest, meadow=meadow, leaves=leaves, shade=shade, pebbles=pebbles, stony=stony, earth=earth).items():
            setattr(self, name, m[i, j] / np.float32(255))
        for name, m in dict(shore=shore, broad=broad, near_cliff=near_cliff, blossom=blossom).items():
            setattr(self, name, m[np.minimum(i // 2, m.shape[0] - 1), np.minimum(j // 2, m.shape[1] - 1)])
        self.c30, self.c90, self.c12 = (m[i // 4, j // 4] for m in (clump30, clump90, clump12))
        self.depth = depth[i, j]
        self.warm = step(860, 680, z[i, j] + 50 * self.c90)     # low plants end at the snow line (unreal/snow.hlsl), trees get fewer above it
        self.treeline = step(1120, 860, z[i, j] + 50 * self.c90)
        self.slope = np.degrees(np.arctan(np.hypot(gx[i, j], gy[i, j])))
        self.dry = (self.pebbles < 0.4) & (self.shore > 2.2)

    def grow(self, chance, small, large, sink=0.0, anywhere=False, few_large=False, hardy=False, tree=False):
        """Keeps places by chance; plants stand upright and a little into the ground on slopes."""
        keep = (rng.random(self.x.size) < chance * (1 if hardy else self.treeline if tree else self.warm)) & (self.dry | anywhere)
        x, y = self.x[keep], self.y[keep]
        size = small + (large - small) * (rng.beta(1, 4, x.size) if few_large else rng.beta(2, 2, x.size))
        high = nd.map_coordinates(z, (y, x), order=1) - sink * size * np.tan(np.radians(np.minimum(self.slope[keep], 50)))
        return np.c_[x, y, high, rng.uniform(0, 360, x.size), size, rng.random(x.size)]


def friends(rows, most, reach):
    """Stones lie in groups: up to `most` smaller ones around each."""
    many = rng.integers(0, most + 1, len(rows))
    r = np.repeat(rows, many, 0)
    way, far = rng.uniform(0, 2 * np.pi, len(r)), rng.uniform(0.7, 1.0, len(r)) * reach * r[:, 4]
    x, y = np.clip(r[:, 0] + np.cos(way) * far, 3, N - 4), np.clip(r[:, 1] + np.sin(way) * far, 3, N - 4)
    size = r[:, 4] * rng.uniform(0.25, 0.65, len(r))
    return np.r_[rows, np.c_[x, y, nd.map_coordinates(z, (y, x), order=1), rng.uniform(0, 360, len(r)), size, rng.random(len(r))]]


def lie(rows, sink=0.0, loose=0.0):
    """Stones and trunks follow the slope they lie on, `loose` degrees more or less, and sit `sink` of their size in the ground."""
    i, j, t = rows[:, 1].astype(int), rows[:, 0].astype(int), np.radians(rows[:, 3])
    sx, sy = gx[i, j], gy[i, j]
    forward = np.degrees(np.arctan(sx * np.cos(t) + sy * np.sin(t))) + rng.normal(0, 1, len(t)) * loose
    aside = -np.degrees(np.arctan(sy * np.cos(t) - sx * np.sin(t))) + rng.normal(0, 1, len(t)) * loose
    rows = rows.copy()
    rows[:, 2] -= sink * rows[:, 4]
    return np.c_[rows, forward, aside]


out = {}
s = Spots(9.0)                                         # the roof of the jungle: broad crowns of 10 to 16 m that touch each other
wood = np.maximum(s.forest, s.shade)
out["alder"] = s.grow((1 - 0.95 * s.blossom) * (wood * 0.8 + 0.35 * s.stony) * step(40, 30, s.slope) * step(-2.2, -1.2, s.c30), 0.95, 1.6, 0.4, tree=True)
s = Spots(6.0)                                         # slim trees between them, alone on the slopes
wood = np.maximum(s.forest, s.shade)
out["oak"] = np.r_[
    s.grow((1 - 0.95 * s.blossom) * (wood * 0.5 + s.stony * 0.75 + s.mossy * 0.6 * step(-1.3, 0.2, s.c30)) * step(47, 38, s.slope), 0.7, 1.35, 0.5, tree=True),
    s.grow(s.heights * 0.45 * step(-0.7, 0.6, s.c90 + 0.4 * s.c30) * step(36, 26, s.slope), 0.5, 1.0, 0.5, tree=True)]
lone = Spots(45.0)                                     # single broad trees in the clearings
out["alder"] = np.r_[out["alder"], lone.grow((lone.meadow + lone.leaves) * 0.5 * (lone.shore > 25), 1.05, 1.6, 0.4)]
s = Spots(3.2)
out["bamboo"] = s.grow(step(0.75, 1.15, s.c90 * 0.8 + s.c30 * 0.5) * step(95, 40, s.shore) * step(5, 11, s.shore) * (s.cliff < 0.2) * (s.blossom < 0.3) * step(30, 20, s.slope) * 0.8, 0.6, 1.1, 0.15)
s = Spots(4.0)
wet = np.maximum(step(70, 25, s.shore) * step(0.55, 0.95, -s.c90 * 0.6 + s.c30 * 0.7), s.stony * step(160, 60, s.shore) * 0.5)
out["banana"] = s.grow(wet * np.maximum(np.maximum(s.forest, s.shade), 0.35 * s.meadow + s.stony) * (1 - s.blossom) * step(34, 24, s.slope) * 0.7, 0.75, 1.25, 0.1)
s = Spots(4.5)
wood = np.maximum(s.forest, s.shade)
out["fern"] = s.grow((wood * (0.55 + 0.35 * step(-0.5, 0.8, s.c30)) + 0.35 * s.stony + 0.12 * s.mossy) * step(42, 32, s.slope), 0.7, 1.7, 0.05)

s = Spots(8.0)                                         # cherry trees in blossom: groves near the water, single ones where forest and clearing meet
rim = step(0.15, 0.35, s.meadow + s.leaves) * step(0.9, 0.6, s.meadow + s.leaves)
out["cherry"] = s.grow(np.maximum(s.blossom * 0.8, 0.25 * rim) * step(28, 18, s.slope), 0.8, 1.35, 0.2)
s = Spots(4.0)                                         # low water trees along the banks
out["pachira"] = s.grow(step(2, 3, s.shore) * step(16, 9, s.shore) * step(-0.4, 0.5, s.c30) * step(30, 20, s.slope) * 0.6, 1.6, 3.4, 0.1)
s = Spots(4.5)                                         # bushes with yellow flowers: sunny and dry places, never in the shade
sunny = 0.22 * (s.meadow + s.leaves) + 0.6 * s.earth + 0.3 * s.stony * step(0, 0.8, s.c30) + 0.5 * s.heights * step(-0.3, 0.8, s.c30)
out["bush"] = s.grow(sunny * step(38, 28, s.slope) + 0.2 * step(2, 3, s.shore) * step(14, 6, s.shore) * step(-0.5, 0.5, -s.c30), 0.6, 1.3, 0.15)

low = nd.zoom(clump30, 4, order=1)[:N, :N], nd.zoom(clump12, 4, order=1)[:N, :N]
shallow = (depth > 0.04) & (depth < 0.65)
reeds = Spots(2.6, shallow & (low[0] + 0.5 * low[1] > 0.05))
out["reed"] = reeds.grow(np.full(reeds.x.size, 1.0), 1.0, 2.0, anywhere=True)
rushes = Spots(0.04, (depth > -0.1) & (depth < 0.8) & (low[0] - 0.3 * low[1] > 0.6))       # tall bulrush in groups of its own
out["bulrush"] = rushes.grow(np.full(rushes.x.size, 1.0), 0.7, 1.15, anywhere=True)
weeds = Spots(1.6, (depth > 0.5) & (depth < 2.8) & (low[1] - 0.4 * low[0] > 0.35))
out["weed"] = weeds.grow(np.full(weeds.x.size, 1.0), 1.4, 3.2, anywhere=True)
out["weed"][:, 4] = np.minimum(out["weed"][:, 4], depth[out["weed"][:, 1].astype(int), out["weed"][:, 0].astype(int)] / 0.75)      # they stay below the surface

s = Spots(5.5)                                         # mossy stones: in shallow water, on the banks, in the forest
bank = step(-0.9, -0.2, -s.depth) * step(9, 5, s.shore) * step(-0.5, 0.7, s.c30 + 0.4 * s.c12) * 0.5
stones = s.grow(bank, 0.35, 1.7, 0.1, anywhere=True, few_large=True)
s = Spots(17.0)
wood = np.maximum(s.forest, s.shade)
stones = np.r_[stones, s.grow((0.35 * wood * step(-0.6, 0.8, s.c30) + 0.4 * s.mossy) * step(42, 32, s.slope), 0.35, 1.6, 0.1, few_large=True, hardy=True)]
out["stone"] = lie(friends(stones, 3, 2.6), 0.08, 8)
s = Spots(9.0)                                         # sandstone blocks that broke out of the walls
rows = s.grow((s.stony * 0.5 * step(-0.8, 0.6, s.c30) + 0.10 * s.heights + 0.06 * s.earth) * step(43, 34, s.slope), 0.5, 3.6, 0.15, few_large=True, hardy=True)
out["boulder"] = lie(friends(rows, 3, 2.4), 0.12, 12)
s = Spots(22.0)                                        # dead wood: fallen trunks, stumps, upturned roots; driftwood on the beaches
wood = np.maximum(s.forest, s.shade)
fallen = s.grow((0.45 * wood + 0.2 * s.stony) * step(32, 22, s.slope), 0.9, 2.2)
drift = Spots(8.0)
fallen = np.r_[fallen, drift.grow(step(9, 6, drift.shore) * (drift.depth < 0.25) * step(0.3, 1.0, drift.c30) * 0.3, 0.7, 1.7, anywhere=True)]
out["trunk"] = lie(fallen, 0.03, 1.5)
s = Spots(24.0)
wood = np.maximum(s.forest, s.shade)
out["stump"] = lie(s.grow(0.4 * wood * step(30, 20, s.slope), 0.7, 1.4), 0.05, 3)
s = Spots(30.0)
out["root"] = lie(s.grow((0.25 * np.maximum(s.forest, s.shade) + 0.4 * step(12, 6, s.shore)) * step(30, 20, s.slope), 0.6, 1.2), 0.05, 4)
s = Spots(5.5)                                         # leafy shrubs under the trees and where the forest ends
wood = np.maximum(s.forest, s.shade)
out["shrub"] = s.grow((0.22 * wood * step(-0.2, 0.9, s.c12) + 0.5 * step(0.15, 0.35, s.meadow + s.leaves) * step(0.9, 0.6, s.meadow + s.leaves) + 0.25 * s.stony) * (1 - s.blossom) * step(38, 28, s.slope), 0.8, 1.7, 0.08)

json.dump({k: np.round(v, 3).tolist() for k, v in out.items()}, open("plants/places.json", "w"))
print({k: len(v) for k, v in out.items()})
hill = np.gradient(z[::3, ::3], 3)
pic = np.repeat((np.clip(0.75 - 0.35 * (hill[0] + hill[1]) / np.sqrt(1 + hill[0] ** 2 + hill[1] ** 2), 0.25, 1.1) * 200)[..., None], 3, 2)
for k, colour in dict(oak=(20, 90, 20), alder=(70, 150, 40), bamboo=(190, 220, 40), banana=(255, 120, 0), cherry=(255, 130, 210), pachira=(0, 230, 160), bush=(250, 240, 0), reed=(120, 255, 120), boulder=(255, 255, 255), stone=(150, 170, 190), trunk=(110, 60, 20)).items():
    v = out[k]
    pic[(v[:, 1] / 3).astype(int), (v[:, 0] / 3).astype(int)] = colour
Image.fromarray(np.clip(pic, 0, 255).astype(np.uint8)).save("ground/work/places.jpg", quality=90)
