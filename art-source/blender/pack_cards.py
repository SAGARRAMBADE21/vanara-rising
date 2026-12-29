"""Turns the pictures of the trees into the two game textures; spreads edge colours outward so that no dark rim shows."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

HERE = Path(__file__).parent
OUT = HERE.parents[1] / "game/models/nature"
data = np.load(HERE / "cards_cache.npz")
cover = data["colour"][..., 3].astype(np.float32)
near = tuple(nd.distance_transform_edt(cover < 0.6, return_distances=False, return_indices=True))
byte = lambda a: Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8))
pure = lambda kind: (data[kind][..., :3].astype(np.float32) / np.maximum(cover, 0.02)[..., None])[near]
byte(np.dstack([np.clip(pure("colour"), 0, 1) ** (1 / 2.2), cover])).save(OUT / "cards_colour.webp", quality=88, alpha_quality=90, method=5, exact=True)
byte(pure("normal")).save(OUT / "cards_normal.jpg", quality=86, subsampling=0, optimize=True)
print("cards written", *((OUT / n).stat().st_size // 1000 for n in ("cards_colour.webp", "cards_normal.jpg")), "KB")
