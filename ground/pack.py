"""Step 3: packs the scans for the graphics card, two pictures per surface at 2048 points:
<number>_c.tga = colour + height, <number>_n.tga = bump direction (2) + roughness + shade. Levels the brightness of the scans."""
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image

SRC = Path(__file__).resolve().parents[2] / "sources" / "polyhaven"
OUT = Path("ground/work")
# name, mean brightness wanted, colour strength, tint: real stone, soil and grass reflect 10 to 30 percent of the light
SURFACES = [
    ("rock_face_03", 0.25, 0.62, (1.00, 1.00, 1.00)),
    ("cliff_side", 0.22, 0.50, (1.00, 1.00, 1.00)),
    ("mossy_rock", 0.16, 0.85, (1.02, 1.00, 0.94)),
    ("aerial_grass_rock", 0.15, 0.80, (0.72, 1.00, 1.05)),
    ("brown_mud_leaves_01", 0.11, 0.90, (0.84, 1.00, 0.95)),
    ("forrest_ground_01", 0.13, 1.10, (0.74, 1.00, 0.72)),
    ("leafy_grass", 0.13, 0.95, (0.84, 1.00, 0.85)),
    ("sparse_grass", 0.09, 0.90, (0.82, 1.00, 0.95)),
    ("ganges_river_pebbles", 0.22, 0.90, (1.00, 0.99, 0.95)),
    ("coast_sand_rocks_02", 0.12, 0.90, (1.00, 1.00, 1.00)),
    ("red_mud_stones", 0.11, 0.58, (1.00, 1.00, 1.00)),
]
LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)


def load(name, kind):
    im = Image.open(SRC / f"{name}_{kind}.jpg")
    return np.asarray(im.convert("L" if kind == "height" else "RGB").resize((2048, 2048), Image.BOX), np.float32) / 255


def pack(job):
    i, (name, bright, strength, tint) = job
    c = load(name, "color")
    c = np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
    grey = (c @ LUMA)[..., None]
    c = np.clip(grey + (c - grey) * strength, 0, None) * np.array(tint, np.float32)
    c = np.clip(c * bright / float((c @ LUMA).mean()), 0, 1)
    c = np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
    h = load(name, "height")
    low, high = np.percentile(h, (1, 99))
    h = np.clip((h - low) / (high - low), 0, 1)
    n, arm = load(name, "normal"), load(name, "arm")
    for tail, parts in (("c", (c[..., 0], c[..., 1], c[..., 2], h)), ("n", (n[..., 0], n[..., 1], arm[..., 1], arm[..., 0]))):
        Image.fromarray((np.stack(parts, -1) * 255 + 0.5).astype(np.uint8), "RGBA").save(OUT / f"{i:02d}_{tail}.tga")
    return f"{i:2d} {name}: roughness {arm[..., 1].mean():.2f}, shade {arm[..., 0].mean():.2f}"


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    with ProcessPoolExecutor(3) as pool:
        print(*pool.map(pack, enumerate(SURFACES)), sep="\n")
