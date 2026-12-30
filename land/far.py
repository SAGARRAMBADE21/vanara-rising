"""The mountains around our valley, out to 10 km: python land/far.py <yosemite_2m.npy>
Writes ground/work/far/tile_R_C.glb (24 pieces around the landscape) and far_c.tga (colour) and far_n.tga (which way the ground faces).
The heights are the measured ones around the piece that land/cut.py takes, mirrored in the same way."""
import json
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd

Image.MAX_IMAGE_PIXELS = None
OUT = Path("ground/work/far")
OUT.mkdir(parents=True, exist_ok=True)
EAST, SOUTH = 11428, 9714                               # the middle of our valley in the 20 km map (see land/cut.py)
rng = np.random.default_rng(5)
full = np.load(sys.argv[1], mmap_mode="r")[:, ::-1]     # mirrored; one point every two metres
LEFT, TOP = EAST - 19999, -SOUTH                        # where the mirrored map begins, in metres from the middle of the valley

land = json.load(open("land/ground.json"))
near = (np.asarray(Image.open("land/ground.png")).astype(np.float32) - 32768) / 128 * land["scale_z"] / 100 + land["location_z_cm"] / 100


def heights(x, y):
    """Measured height at a grid of places (metres from the middle)."""
    c, r = (np.asarray(x) - LEFT) / 2, (np.asarray(y) - TOP) / 2
    c0, r0 = np.clip(np.floor(c).astype(int), 0, 9998), np.clip(np.floor(r).astype(int), 0, 9998)
    fc, fr = np.clip(c - c0, 0, 1)[None, :], np.clip(r - r0, 0, 1)[:, None]
    a = np.asarray(full[r0[0]:r0[-1] + 2, c0[0]:c0[-1] + 2])
    r0, c0 = r0 - r0[0], c0 - c0[0]
    g = lambda i, j: a[np.ix_(r0 + i, c0 + j)]
    return ((g(0, 0) * (1 - fc) + g(0, 1) * fc) * (1 - fr) + (g(1, 0) * (1 - fc) + g(1, 1) * fc) * fr).astype(np.float32)


line = np.arange(-2032, 2033)
wide = heights(line[::8], line[::8]) - near[::8, ::8]
floor = float(np.median(wide))
print("floor %.2f m; measured minus ours: %.2f m typical difference, border %.2f m" % (
    floor, np.median(np.abs(wide - floor)), np.median(np.abs(np.r_[wide[0], wide[-1], wide[:, 0], wide[:, -1]] - floor))))


def tile(name, x0, x1, y0, y1, cell):
    x, y = np.arange(x0, x1 + 1, cell), np.arange(y0, y1 + 1, cell)
    h = heights(x, y) - floor
    for value, edge in ((-2032, 0), (2032, -1)):       # meets the landscape exactly
        inside = lambda v: (v >= -2032) & (v <= 2032)
        if x0 == 2032 and value == 2032 or x1 == -2032 and value == -2032:
            m = inside(y)
            h[m, 0 if x0 == 2032 else -1] = near[y[m] + 2032, value + 2032]
        if y0 == 2032 and value == 2032 or y1 == -2032 and value == -2032:
            m = inside(x)
            h[0 if y0 == 2032 else -1, m] = near[value + 2032, x[m] + 2032]
    gy, gx = np.gradient(h, cell)
    up = np.dstack((-gx, np.ones_like(h), -gy))
    up /= np.linalg.norm(up, axis=2, keepdims=True)
    gridx, gridy = np.meshgrid(x, y)
    rows, cols = h.shape
    points, ups = np.dstack((gridx, h, gridy)).reshape(-1, 3), up.reshape(-1, 3)
    n = np.arange(rows * cols).reshape(rows, cols)
    a, b, c, d = n[:-1, :-1].ravel(), n[:-1, 1:].ravel(), n[1:, :-1].ravel(), n[1:, 1:].ravel()
    faces = [np.c_[a, c, b], np.c_[b, c, d]]
    rim = np.r_[n[0, :-1], n[:-1, -1], n[-1, :0:-1], n[:0:-1, 0]]   # a curtain hangs down from the border, so no crack shows between two pieces
    low = points[rim] - (0, 60, 0)
    m = len(points) + np.arange(len(rim))
    nxt, mn = np.roll(rim, -1), np.roll(m, -1)
    faces += [np.c_[rim, nxt, m], np.c_[nxt, mn, m]]
    points, ups, faces = np.r_[points, low].astype("<f4"), np.r_[ups, ups[rim]].astype("<f4"), np.concatenate(faces).astype("<u4")
    body = points.tobytes() + ups.tobytes() + faces.tobytes()
    p, f = points.nbytes, faces.nbytes
    head = json.dumps({"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": name}],
                       "meshes": [{"name": name, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1}, "indices": 2}]}],
                       "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(points), "type": "VEC3", "min": points.min(0).tolist(), "max": points.max(0).tolist()},
                                     {"bufferView": 1, "componentType": 5126, "count": len(points), "type": "VEC3"},
                                     {"bufferView": 2, "componentType": 5125, "count": faces.size, "type": "SCALAR"}],
                       "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": p}, {"buffer": 0, "byteOffset": p, "byteLength": p}, {"buffer": 0, "byteOffset": 2 * p, "byteLength": f}],
                       "buffers": [{"byteLength": len(body)}]}).encode()
    head += b" " * (-len(head) % 4)
    (OUT / (name + ".glb")).write_bytes(struct.pack("<4sII", b"glTF", 2, 28 + len(head) + len(body)) + struct.pack("<I4s", len(head), b"JSON") + head + struct.pack("<I4s", len(body), b"BIN\0") + body)
    return len(faces)


xs, ys = (-8560, -6096, -2032, 2032, 6096, 11424), (-9712, -6096, -2032, 2032, 6096, 10272)
count = 0
for r in range(5):
    for c in range(5):
        if (r, c) != (2, 2):
            count += tile(f"tile_{r}_{c}", xs[c], xs[c + 1], ys[r], ys[r + 1], 8 if 1 <= r <= 3 and 1 <= c <= 3 else 16)
print("triangles", count)

# --- colour and direction, one picture of 4096 points for the whole 20 km (4.9 m a point)
P = 4096
step20 = 20000 / P
x, y = LEFT + (np.arange(P) + 0.5) * step20, TOP + (np.arange(P) + 0.5) * step20
h = heights(np.clip(x, LEFT, LEFT + 19998), np.clip(y, TOP, TOP + 19998)) - floor


def step(low, high, v):
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def noise(cell):
    n = nd.zoom(rng.standard_normal((int(P / cell) + 5,) * 2).astype(np.float32), cell, order=1)[:P, :P]
    return n / n.std()


gy, gx = np.gradient(nd.gaussian_filter(h, 0.7), step20)
slope = np.degrees(np.arctan(np.hypot(gx, gy)))
n1, n2, n6, n30 = rng.standard_normal((P, P)).astype(np.float32), noise(2), noise(6), noise(30)
bare = step(36, 44, slope + 2 * n2)
wood = (1 - bare) * step(-0.9, 0.1, n6 * 0.6 + n30 * 0.5 + 1.5 * step(700, 100, h) - 0.4) * step(47, 34, slope)
mean = lambda i: np.asarray(Image.open(next(Path("ground/work").glob(f"{i:02d}_c.tga"))).convert("RGB").resize((1, 1), Image.BOX))[0, 0].astype(np.float32)
rock, grass = mean(0), mean(3)
crown = np.array((52, 68, 30), np.float32)
hollow = np.clip((h - nd.gaussian_filter(h, 5)) / 14, -1, 1)      # cracks darker, edges lighter
colour = rock * (1 + 0.20 * hollow + 0.05 * n2 + 0.04 * n30)[..., None]
colour += (grass * (1 + 0.06 * n2)[..., None] - colour) * (1 - bare)[..., None]
colour += (crown * (1 + 0.22 * n1 + 0.12 * n6)[..., None] - colour) * (wood * 0.92)[..., None]
Image.fromarray(np.dstack((np.clip(colour, 0, 255), bare * 255)).astype(np.uint8), "RGBA").save(OUT / "far_c.tga")
roof = nd.gaussian_filter(n1, 0.6) * 5.0 * wood                    # the crowns of a forest are uneven
gy, gx = np.gradient(h + roof, step20)
up = np.dstack((-gx, -gy, np.ones_like(h)))
up /= np.linalg.norm(up, axis=2, keepdims=True)
Image.fromarray((up * 127.5 + 127.5).round().astype(np.uint8)).save(OUT / "far_n.tga")
Image.fromarray(np.clip(colour * np.clip(up @ np.array((-0.5, -0.4, 0.77)), 0.1, 1)[..., None], 0, 255).astype(np.uint8)[::4, ::4]).save(OUT / "far.jpg", quality=88)
print("rock %.0f %%, forest %.0f %%" % (bare.mean() * 100, wood.mean() * 100), "mean colours", rock.round(), grass.round())
