"""Packs the scanned grounds into two texture arrays of 3 x 5 layers.
python pack_ground.py <folder with the scans> [layer size]
ground_colour.webp: colour with some of the shade in it, height in alpha. ground_detail.jpg: normal x, y (up is green), roughness."""
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import numpy as np
from PIL import Image

SRC = Path(sys.argv[1]).resolve() / "textures"
OUT = Path(__file__).parents[2] / "game/textures"
N = int(sys.argv[2]) if len(sys.argv) > 2 else 2048
# The order is the layer number in ground.gdshaderinc. Then: mean colour wanted (linear), how grey, shade kept in the colour
LAYERS = [
    ("forrest_ground_01", (0.120, 0.130, 0.046), 0.00, 0.8), ("forest_leaves_02", (0.128, 0.098, 0.036), 0.20, 0.8), ("forest_leaves_04", (0.112, 0.070, 0.034), 0.25, 0.8),
    ("dry_decay_leaves", (0.115, 0.062, 0.032), 0.20, 0.8), ("brown_mud_leaves_01", (0.095, 0.082, 0.030), 0.00, 0.8), ("forest_ground_04", (0.108, 0.080, 0.050), 0.10, 0.7),
    ("rocky_trail_02", (0.190, 0.128, 0.080), 0.15, 0.7), ("ganges_river_pebbles", (0.180, 0.160, 0.135), 0.10, 0.9), ("river_small_rocks", (0.150, 0.130, 0.100), 0.15, 0.9),
    ("coast_sand_01", (0.300, 0.235, 0.155), 0.00, 0.6), ("snow_02", (0.720, 0.760, 0.830), 0.60, 0.3), ("rock_face_03", (0.158, 0.138, 0.112), 0.55, 0.9),
    ("cliff_side", (0.205, 0.098, 0.044), 0.05, 0.9), ("aerial_rocks_02", (0.135, 0.115, 0.058), 0.10, 0.9), ("monastery_stone_floor", (0.150, 0.122, 0.098), 0.25, 0.9),
]


def read(name, part, mode="RGB"):
    im = Image.open(SRC / name / f"{part}.jpg").convert(mode)
    return np.asarray(im if im.size == (N, N) else im.resize((N, N), Image.LANCZOS), np.float32) / 255


def layer(entry):
    name, want, grey, shade = entry
    c, arm, h, n = read(name, "Diffuse") ** 2.2, read(name, "arm"), read(name, "Displacement", "L"), read(name, "nor_gl")
    c += (c.mean(2, keepdims=True) - c) * grey
    c *= np.array(want, np.float32) / c.mean((0, 1))
    if name == "snow_02":  # the scan has grass stalks in it
        c = np.maximum(c, 0.62)
    c *= 1 - shade + shade * arm[..., :1]
    low, high = np.percentile(h[::8, ::8], (0.5, 99.5))
    h = np.clip((h - low) / (high - low), 0, 1)
    colour = np.dstack([np.clip(c, 0, 1) ** (1 / 2.2), h])
    detail = np.dstack([n[..., :2], arm[..., 1]])
    return [(a * 255 + 0.5).astype(np.uint8) for a in (colour, detail)]


with ThreadPoolExecutor(5) as pool:
    done = list(pool.map(layer, LAYERS))
sheet = lambda i: Image.fromarray(np.concatenate([np.concatenate([d[i] for d in done[r:r + 3]], 1) for r in range(0, 15, 3)]))
sheet(0).save(OUT / "ground_colour.webp", quality=84, alpha_quality=70, method=2, exact=True)
sheet(1).save(OUT / "ground_detail.jpg", quality=84, subsampling=0, optimize=True)
print(*(f"{p.name} {p.stat().st_size / 1e6:.1f} MB" for p in (OUT / "ground_colour.webp", OUT / "ground_detail.jpg")))
