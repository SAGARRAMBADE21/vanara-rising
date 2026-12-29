"""Grass pictures from the scans. python pack_grass.py <folder with the scans>   (after pack_leaves.py cut)
grass.webp, 2048 x 1024: left 16 blades, each pulled straight and filling its strip of 64 (12 green, 4 straw); right 12 tufts and seed stalks in 4 x 3 cells of 256 x 341."""
import json, sys
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from pack_leaves import CACHE, OUT, H, W, smear

SRC = Path(sys.argv[1]).resolve()
cut = np.asarray(Image.open(CACHE / "cut_colour.png"), np.float32) / 255
info = json.loads((CACHE / "cut.json").read_text())
rows = list(info["sets"])
lum = lambda c: c @ np.array([0.3, 0.6, 0.1], np.float32)


def strip(kind, i):
    a = cut[rows.index(kind) * H:(rows.index(kind) + 1) * H, i * W:(i + 1) * W]
    c, solid = a[..., :3] ** 2.2, a[..., 3] > 0.6
    ys = np.nonzero(solid.sum(1) >= 3)[0]
    ys = np.arange(ys[0] + 6, ys[-1] - 4)
    out = np.zeros((1024, 64, 3), np.float32)
    left = np.array([np.nonzero(solid[y])[0][0] if solid[y].any() else np.nan for y in ys])
    right = np.array([np.nonzero(solid[y])[0][-1] if solid[y].any() else np.nan for y in ys])
    ok = ~np.isnan(left)
    left, right = (nd.gaussian_filter1d(np.interp(ys, ys[ok], v[ok]), 3) for v in (left, right))
    at = np.linspace(0, len(ys) - 1, 1024)
    y = np.repeat(np.interp(at, range(len(ys)), ys)[:, None], 64, 1)
    x = np.interp(at, range(len(ys)), left)[:, None] + (np.interp(at, range(len(ys)), right) - np.interp(at, range(len(ys)), left))[:, None] * np.linspace(0.12, 0.88, 64)
    for k in range(3):
        out[..., k] = nd.map_coordinates(c[..., k], [y, x], order=1, mode="nearest")
    return out


GREEN = [("blade", 0), ("thin", 0), ("blade", 2), ("thin", 2), ("blade", 3), ("thin", 7), ("blade", 5), ("thin", 8), ("blade", 8), ("thin", 1), ("blade", 3), ("thin", 0)]
sheet = np.zeros((1024, 2048, 4), np.float32)
for i in range(16):
    c = strip(*GREEN[i % 12])
    y = lum(c)[..., None]
    if i < 12:
        c = c * 0.72 + y * 0.28
        c *= np.array([0.098, 0.128, 0.034], np.float32) * (0.80 + 0.45 * ((i * 7) % 12) / 11) / c.mean((0, 1))
        old = np.linspace(1, 0, 1024)[:, None, None] ** 3 * 0.45      # tips go yellow first
        c = c * (1 - old) + lum(c)[..., None] * np.array([1.75, 1.18, 0.42], np.float32) * old
    else:
        c = y * np.array([1.62, 1.14, 0.62], np.float32) * (0.8 + 0.4 * np.random.default_rng(i).random())
        c *= 0.235 / c.mean((0, 1))[0]
    sheet[:, i * 64:(i + 1) * 64, :3], sheet[:, i * 64:(i + 1) * 64, 3] = c, 1

folder = SRC / "models/grass_bermuda_01"
pic = lambda k: np.asarray(Image.open(next(folder.rglob(f"*_{k}_2k.jpg"))).convert("RGB"), np.float32) / 255
c = pic("diff")
a = np.clip((c.max(2) - 0.09) / 0.08, 0, 1)
c = c ** 2.2
lab, n = nd.label(nd.binary_dilation(a > 0.4, iterations=4))
boxes = [b for i, b in enumerate(nd.find_objects(lab)) if (lab[b] == i + 1).sum() > 4000 and (b[1].stop - b[1].start) > 60]
boxes = sorted(boxes, key=lambda b: (b[0].start // 500, b[1].start))[:12]
for i, b in enumerate(boxes):
    q, cover = c[b], a[b]
    q = smear(q, cover > 0.8)
    q = q * 0.8 + lum(q)[..., None] * 0.2
    q *= 1.25
    h, w = cover.shape
    f = min(248 / w, 333 / h)
    size = (max(int(w * f), 1), max(int(h * f), 1))
    fit = lambda x: np.asarray(Image.fromarray(x).resize(size, Image.LANCZOS))
    y0, x0 = (i // 4) * 341, 1024 + (i % 4) * 256
    cell = np.zeros((341, 256, 4), np.float32)
    x = (256 - size[0]) // 2
    cell[341 - size[1]:, x:x + size[0]] = np.dstack([*(fit(q[..., k]) for k in range(3)), fit(cover)])
    cell[..., :3] = smear(cell[..., :3], cell[..., 3] > 0.7)
    sheet[y0:y0 + 341, x0:x0 + 256] = cell
sheet[..., :3] = np.clip(sheet[..., :3], 0, 1) ** (1 / 2.2)
Image.fromarray((np.clip(sheet, 0, 1) * 255 + 0.5).astype(np.uint8)).save(OUT / "grass.webp", quality=90, alpha_quality=92, method=5, exact=True)
print("grass.webp", (OUT / "grass.webp").stat().st_size // 1000, "KB", len(boxes), "tufts")
