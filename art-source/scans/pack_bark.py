"""Packs the scanned barks into two texture arrays, one bark below the other.
python pack_bark.py <folder with the scans> [layer size]
bark_colour.webp: colour, height in alpha. bark_detail.jpg: normal x, y (up is green), roughness."""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

SRC = Path(sys.argv[1]).resolve() / "textures"
OUT = Path(__file__).parents[2] / "game/textures"
N = int(sys.argv[2]) if len(sys.argv) > 2 else 1536
# The order is the layer number in bark.gdshader and trees.py. Then: mean colour wanted (linear), how grey, shade kept in the colour
LAYERS = [
    ("bark_brown_02", (0.120, 0.096, 0.066), 0.35, 0.9), ("bark_willow", (0.092, 0.068, 0.048), 0.30, 0.9), ("japanese_camphor_bark", (0.215, 0.170, 0.128), 0.35, 0.9),
    ("palm_tree_bark", (0.230, 0.200, 0.160), 0.10, 0.8), ("pine_bark", (0.130, 0.082, 0.054), 0.20, 0.9),
]


def read(name, part, mode="RGB"):
    im = Image.open(SRC / name / f"{part}.jpg").convert(mode)
    if im.size[1] > im.size[0]:     # the palm is twice as tall: its lower half tiles well enough
        im = im.resize((im.size[0], im.size[0]), Image.LANCZOS)
    return np.asarray(im.resize((N, N), Image.LANCZOS), np.float32) / 255


colour, detail = [], []
for name, want, grey, shade in LAYERS:
    c, arm, h, n = read(name, "Diffuse") ** 2.2, read(name, "arm"), read(name, "Displacement", "L"), read(name, "nor_gl")
    c += (c.mean(2, keepdims=True) - c) * grey
    c *= np.array(want, np.float32) / c.mean((0, 1))
    c *= 1 - shade + shade * arm[..., :1]
    low, high = np.percentile(h[::8, ::8], (0.5, 99.5))
    colour.append(np.dstack([np.clip(c, 0, 1) ** (1 / 2.2), np.clip((h - low) / (high - low), 0, 1)]))
    detail.append(np.dstack([n[..., :2], arm[..., 1]]))
sheet = lambda a: Image.fromarray((np.concatenate(a) * 255 + 0.5).astype(np.uint8))
sheet(colour).save(OUT / "bark_colour.webp", quality=86, alpha_quality=80, method=4, exact=True)
sheet(detail).save(OUT / "bark_detail.jpg", quality=86, subsampling=0, optimize=True)
print(*(f"{p.name} {p.stat().st_size / 1e6:.1f} MB" for p in (OUT / "bark_colour.webp", OUT / "bark_detail.jpg")))
