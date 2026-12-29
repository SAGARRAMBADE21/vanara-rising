"""Draws the hair textures. python art-source/strands/make_strands.py
fur_strands.png   a tile of upright hairs: R how tall the hair is at this spot, G a number per hair, BA the way to the middle of its tuft.
hair_locks.png    eight locks of long hair side by side, root at the top: R brightness, G depth inside the lock, B a number per hair, A cover."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree

OUT = Path(__file__).resolve().parents[2] / "game/textures/characters"
OUT.mkdir(parents=True, exist_ok=True)
rng = np.random.default_rng(7)


def spread(n, seed):
    """n points in the unit square, evenly spread, repeating at the edges."""
    r = np.random.default_rng(seed)
    p = r.random((n, 2))
    for _ in range(12):
        t = cKDTree(p, boxsize=1.0)
        d, i = t.query(p, k=5)
        away = p[:, None] - p[i[:, 1:]]
        away -= np.round(away)
        w = np.clip(1.1 / np.sqrt(n) - d[:, 1:], 0, None) / (d[:, 1:] + 1e-9)
        p = (p + 0.35 * (away * w[..., None]).sum(1)) % 1.0
    return p


def fur(size=512, hairs=4600, tufts=90):
    p, tall, number = spread(hairs, 1), 0.45 + 0.55 * rng.random(hairs) ** 0.7, rng.random(hairs)
    g = (np.arange(size) + 0.5) / size
    q = np.stack(np.meshgrid(g, g), -1).reshape(-1, 2)
    d, i = cKDTree(p, boxsize=1.0).query(q, k=3)
    r = 0.55 / np.sqrt(hairs)
    h = tall[i] * np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1))   # thinner towards the tip
    best = h.argmax(1)
    row = np.arange(len(q))
    c = spread(tufts, 2)
    _, j = cKDTree(c, boxsize=1.0).query(q, k=1)
    way = c[j] - q
    way -= np.round(way)
    way *= np.sqrt(tufts) * 0.5
    a = np.stack([h[row, best], number[i[row, best]], way[:, 0] * 0.5 + 0.5, way[:, 1] * 0.5 + 0.5], -1)
    Image.fromarray((np.clip(a, 0, 1).reshape(size, size, 4) * 255).astype(np.uint8), "RGBA").save(OUT / "fur_strands.png")


def locks(width=2048, height=2048, strips=8, over=2):
    W, H = width * over // 2, height
    sw = W // strips
    shade, deep, number, cover = (np.zeros((H, W), np.float32) for _ in range(4))
    y = np.arange(H)
    t = y / (H - 1)
    for s in range(strips):
        r = np.random.default_rng(40 + s)
        thin = s >= 6                      # the last two are loose, see-through locks for the outside
        n = 60 if thin else 210
        tufts = r.random(5) * 0.8 + 0.1
        order = np.argsort(r.random(n))
        for k in order:
            z = r.random()                  # 0 deep, 1 on top
            x0 = 0.5 + (r.random() - 0.5) * 0.92
            to = tufts[np.abs(tufts - x0).argmin()]
            pull = 0.25 + 0.55 * r.random()
            end = 0.5 + (x0 + (to - x0) * pull - 0.5) * (0.75 + 0.25 * r.random())
            wave = 0.018 * np.sin(t * (5 + 5 * r.random()) + 6.3 * r.random()) + 0.007 * np.sin(t * (17 + 12 * r.random()) + 6.3 * r.random())
            x = x0 + (end - x0) * t ** 1.4 + wave * (0.3 + t)
            stop = 0.72 + 0.28 * r.random() ** 0.6
            start = 0.0 if r.random() < 0.8 else 0.12 * r.random()
            half = (1.5 + 1.3 * r.random()) * over * 0.5
            w = half * np.clip((stop - t) / 0.22, 0, 1) ** 0.7
            on = (t >= start) & (t < stop)
            tone = 0.35 + 0.45 * r.random() + 0.2 * z
            c = s * sw + np.clip(x, 0.015, 0.985) * sw
            for dx in range(-4, 5):
                col = np.floor(c).astype(int) + dx
                e = np.clip(w - np.abs(col + 0.5 - c) + 0.5, 0, 1) * on
                ok = (col >= s * sw + 1) & (col < (s + 1) * sw - 1) & (e > 0)
                yy, xx, a = y[ok], col[ok], e[ok]
                side = 1 - 0.45 * (np.abs(xx + 0.5 - c[ok]) / (half + 0.5)) ** 2
                shade[yy, xx] = shade[yy, xx] * (1 - a) + tone * side * a
                deep[yy, xx] = deep[yy, xx] * (1 - a) + z * a
                number[yy, xx] = number[yy, xx] * (1 - a) + r.random() * a
                cover[yy, xx] = np.maximum(cover[yy, xx], a)
    # the colour under the see-through parts must not be black
    have = cover > 0.3
    for m in (shade, deep, number):
        low = gaussian_filter(m * have, 6) / (gaussian_filter(have.astype(np.float32), 6) + 1e-4)
        m[~have] = low[~have]
    a = np.stack([shade, deep, number, cover], -1)
    Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA").resize((width // 2, height // 1), Image.LANCZOS).save(OUT / "hair_locks.png")


fur()
locks()
for p in OUT.glob("*.png"):
    print(p.name, p.stat().st_size >> 10, "KB")
