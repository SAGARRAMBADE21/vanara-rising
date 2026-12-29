"""One sheet of lit pictures of the rendered surfaces. python look_surfaces.py out.jpg [names]"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

D = Path(__file__).parent / "surfaces_cache"
names = sys.argv[2:] or sorted(p.name[:-11] for p in D.glob("*_colour.png"))
sun = np.array([-0.55, 0.45, 0.70]) / np.linalg.norm([0.55, 0.45, 0.70])
tiles = []
for n in names:
    c, m, e = (np.asarray(Image.open(D / f"{n}_{k}.png").convert("RGB").resize((800, 800), Image.LANCZOS), np.float32) / 255 for k in ("colour", "normal", "shade"))
    lit = np.clip(((m * 2 - 1) @ sun), 0, 1)[..., None] * 2.4 + 0.55 * e[..., 1:2]
    out = c ** 2.2 * lit * (0.45 + 0.55 * e[..., 1:2])
    tiles.append(np.clip((out / (1 + out * 0.35)) ** (1 / 2.2) * 255, 0, 255).astype(np.uint8))
rows = [np.concatenate((tiles + [tiles[0] * 0] * 3)[i:i + 4], 1) for i in range(0, len(tiles), 4)]
Image.fromarray(np.concatenate(rows)).save(sys.argv[1], quality=88)
