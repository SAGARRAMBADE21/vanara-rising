"""Turns the rendered tree pictures into the two game textures; spreads edge colours outward so that no dark rim shows."""
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

HERE = Path(__file__).parent
OUT = HERE.parents[1] / "game/models/nature"
data = np.load(HERE / "cards_cache.npz")
cover = data["colour"][..., 3]
near = nd.distance_transform_edt(cover < 0.6, return_distances=False, return_indices=True)
for kind in ("colour", "normal"):
    a = data[kind][..., :3][tuple(near)]
    Image.fromarray(np.clip(np.dstack([a, cover]) * 255 + 0.5, 0, 255).astype(np.uint8)).save(OUT / f"cards_{kind}.png", optimize=False)
print("cards written")
