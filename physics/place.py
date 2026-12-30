"""Works out where loose stones, branches and floating logs begin: python physics/place.py, after plants/place.py. Writes physics/places.json:
[kind, x, y, z (metres on the map), turn, size, model number 0..1]. unreal/physics.py lets them fall and keeps where they come to rest."""
import json

import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

Image.MAX_IMAGE_PIXELS = None
land = json.load(open("land/ground.json"))
z = (np.asarray(Image.open("land/ground.png")).astype(np.float32) - 32768) / 128 * land["scale_z"] / 100 + land["location_z_cm"] / 100
N = z.shape[0]
zones = np.load("ground/work/zones.npz")
full = lambda a: np.kron(a, np.ones((2, 2), np.float32))[:N, :N]
shore, depth, near_cliff = full(zones["shore"]), zones["depth"], full(zones["near_cliff"])
gy, gx = np.gradient(nd.gaussian_filter(z, 2))
slope = np.degrees(np.arctan(np.hypot(gx, gy)))[:N - 1, :N - 1]
shore, depth, near_cliff, low = shore[:N - 1, :N - 1], depth[:N - 1, :N - 1], near_cliff[:N - 1, :N - 1], z[:N - 1, :N - 1] < 440      # above it the stones wear snow
plants = json.load(open("plants/places.json"))
solid = cKDTree(np.array([r[:2] for k in ("alder", "oak", "bamboo", "banana", "cherry", "stone", "boulder", "trunk", "stump", "root") for r in plants[k]]))
rng = np.random.default_rng(97)
level = json.load(open("land/water.json"))["lake"]["z"]   # height of the lake
START = np.array((2772, 2628))                          # where the player begins
out, taken = [], []


def lay(kind, where, count, small, large, free, near=0.0, high=1.3):
    """`count` things in an area, `free` metres from every trunk and big stone; the part `near` of them within 60 m of the start."""
    r, q = np.nonzero(where)
    close = np.hypot(q - START[0], r - START[1])
    for part, pick in ((near, close < 60), (1 - near, close >= 60)):
        left, order = round(count * part), rng.permutation(np.nonzero(pick)[0])
        for i in order[:40000]:
            if left == 0:
                break
            at = np.array((q[i], r[i])) + rng.random(2)
            if solid.query(at)[0] < free or any(np.hypot(*(at - t)) < free for t in taken):
                continue
            ground = float(nd.map_coordinates(z, [[at[1]], [at[0]]], order=1)[0])
            size = small + (large - small) * rng.beta(1.3, 3)
            out.append([kind, *np.round(at, 2).tolist(), round((level if kind == "log" else ground) + high * size, 3), round(rng.uniform(0, 360), 1), round(size, 3), round(rng.random(), 3)])
            taken.append(at)
            left -= 1


dry = low & (depth < -0.15)
lay("stone", dry & (shore > 1.5) & (shore < 14) & (slope < 25), 90, 0.10, 0.30, 1.0, 0.25)                 # along the water
lay("stone", dry & (shore >= 14) & (slope < 14), 90, 0.10, 0.34, 1.1, 0.15)                                # in forest and clearings
lay("stone", dry & (near_cliff > 0.3) & (slope > 14) & (slope < 34), 120, 0.14, 0.45, 1.3)                 # on the slopes below the cliffs
lay("block", dry & (near_cliff > 0.3) & (slope < 28), 30, 0.6, 1.1, 2.0)
lay("branch", dry & (shore > 1.5) & (slope < 20), 70, 0.9, 1.7, 1.2, 0.2)
lake = nd.label((depth > 0.9) & (np.abs(z[:N - 1, :N - 1] + depth - level) < 0.06))[0]
lake = lake == np.bincount(lake[lake > 0]).argmax()     # the largest deep water
print("lake: %.1f hectares, surface %.2f m" % (lake.sum() / 1e4, float((z[:N - 1, :N - 1] + depth)[lake].mean())))
lay("log", lake & (depth > 1.1) & (shore < 40), 12, 0.9, 1.5, 6.0, 0.35, 0.4)
json.dump(out, open("physics/places.json", "w"))
kinds = [r[0] for r in out]
print({k: kinds.count(k) for k in dict.fromkeys(kinds)}, "within 60 m of the start:", sum(np.hypot(r[1] - START[0], r[2] - START[1]) < 60 for r in out))
