"""Step 4: works out where the trees, bamboo, bananas and ferns stand. Grass and low plants grow by themselves from the land's material.
Reads the maps of ground/cover.py, writes plants/places.json: for every kind a list of [x, y, z (metres), turn, size, model number 0..1]."""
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
shore, broad, near_cliff = zones["shore"], zones["broad"], zones["near_cliff"]
gy, gx = np.gradient(nd.gaussian_filter(z, 1))
rng = np.random.default_rng(23)


def patches(cell):
    n = nd.zoom(rng.standard_normal((N // cell + 5,) * 2).astype(np.float32), cell / 4, order=1)[:N // 4 + 2, :N // 4 + 2]
    return n / n.std()


clump30, clump90 = patches(30), patches(90)


def step(low, high, v):
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


class Spots:
    """Candidate places, one per cell of a shaken grid, with what the maps say about each."""

    def __init__(self, gap):
        n = int((N - 20) / gap)
        r, q = np.mgrid[0:n, 0:n].astype(np.float32)
        self.x = (10 + (q + 0.5 * (r % 2) + rng.uniform(0.08, 0.92, q.shape)) * gap).ravel().clip(3, N - 4)
        self.y = (10 + (r + rng.uniform(0.08, 0.92, r.shape)) * gap).ravel().clip(3, N - 4)
        i, j = self.y.astype(int), self.x.astype(int)
        for name, m in dict(cliff=cliff, mossy=mossy, heights=heights, forest=forest, meadow=meadow, leaves=leaves, shade=shade, pebbles=pebbles, stony=stony, earth=earth).items():
            setattr(self, name, m[i, j] / np.float32(255))
        for name, m in dict(shore=shore, broad=broad, near_cliff=near_cliff).items():
            setattr(self, name, m[np.minimum(i // 2, m.shape[0] - 1), np.minimum(j // 2, m.shape[1] - 1)])
        self.c30, self.c90 = clump30[i // 4, j // 4], clump90[i // 4, j // 4]
        self.slope = np.degrees(np.arctan(np.hypot(gx[i, j], gy[i, j])))
        self.dry = (self.pebbles < 0.3) & (self.shore > 3.5)

    def grow(self, chance, small, large, sink=0.0):
        """Keeps places by chance; plants stand upright and a little into the ground on slopes."""
        keep = (rng.random(self.x.size) < chance) & self.dry
        x, y = self.x[keep], self.y[keep]
        size = small + (large - small) * rng.beta(2, 2, x.size)
        high = nd.map_coordinates(z, (y, x), order=1) - sink * size * np.tan(np.radians(np.minimum(self.slope[keep], 50)))
        return np.c_[x, y, high, rng.uniform(0, 360, x.size), size, rng.random(x.size)]


out = {}
s = Spots(9.0)                                         # the roof of the jungle: broad crowns of 10 to 16 m that touch each other
wood = np.maximum(s.forest, s.shade)
out["alder"] = s.grow((wood * 0.8 + 0.35 * s.stony) * step(40, 30, s.slope) * step(-2.2, -1.2, s.c30), 0.95, 1.6, 0.4)
s = Spots(6.0)                                         # slim trees between them, alone on the slopes
wood = np.maximum(s.forest, s.shade)
out["oak"] = np.r_[
    s.grow((wood * 0.5 + s.stony * 0.75 + s.mossy * 0.6 * step(-1.3, 0.2, s.c30)) * step(47, 38, s.slope), 0.7, 1.35, 0.5),
    s.grow(s.heights * 0.45 * step(-0.7, 0.6, s.c90 + 0.4 * s.c30) * step(36, 26, s.slope), 0.5, 1.0, 0.5)]
lone = Spots(45.0)                                     # single broad trees in the clearings
out["alder"] = np.r_[out["alder"], lone.grow((lone.meadow + lone.leaves) * 0.5 * (lone.shore > 25), 1.05, 1.6, 0.4)]
s = Spots(3.2)
out["bamboo"] = s.grow(step(0.75, 1.15, s.c90 * 0.8 + s.c30 * 0.5) * step(95, 40, s.shore) * step(5, 11, s.shore) * (s.cliff < 0.2) * step(30, 20, s.slope) * 0.8, 0.6, 1.1, 0.15)
s = Spots(4.0)
wet = np.maximum(step(70, 25, s.shore) * step(0.55, 0.95, -s.c90 * 0.6 + s.c30 * 0.7), s.stony * step(160, 60, s.shore) * 0.5)
out["banana"] = s.grow(wet * np.maximum(np.maximum(s.forest, s.shade), 0.35 * s.meadow + s.stony) * step(34, 24, s.slope) * 0.7, 0.75, 1.25, 0.1)
s = Spots(4.5)
wood = np.maximum(s.forest, s.shade)
out["fern"] = s.grow((wood * (0.55 + 0.35 * step(-0.5, 0.8, s.c30)) + 0.35 * s.stony + 0.12 * s.mossy) * step(42, 32, s.slope), 0.7, 1.7, 0.05)

json.dump({k: np.round(v, 3).tolist() for k, v in out.items()}, open("plants/places.json", "w"))
print({k: len(v) for k, v in out.items()})
hill = np.gradient(z[::3, ::3], 3)
pic = np.repeat((np.clip(0.75 - 0.35 * (hill[0] + hill[1]) / np.sqrt(1 + hill[0] ** 2 + hill[1] ** 2), 0.25, 1.1) * 200)[..., None], 3, 2)
for k, colour in dict(oak=(20, 90, 20), alder=(70, 150, 40), bamboo=(190, 220, 40), banana=(255, 120, 0)).items():
    v = out[k]
    pic[(v[:, 1] / 3).astype(int), (v[:, 0] / 3).astype(int)] = colour
Image.fromarray(np.clip(pic, 0, 255).astype(np.uint8)).save("ground/work/places.jpg", quality=90)
