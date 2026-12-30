"""Cuts our valley out of the measured maps at one point per metre and writes it as an Unreal height map.
python land/cut.py <folder with the GeoTIFFs>"""
import json
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None
SIZE = 4065                        # 16 x 16 components of 2 x 2 sections with 127 quads: the most Unreal's script takes in a streaming world
MIDDLE = (11428, 9714)             # column and row in metres, from the north-west corner of the 20 km map
WEST, NORTH = 260000, 4190000
here = Path(__file__).parent
c0, r0 = MIDDLE[0] - SIZE // 2, MIDDLE[1] - SIZE // 2
out = np.full((SIZE, SIZE), np.nan, np.float32)
for path in sorted(Path(sys.argv[1]).glob("*.tif")):
    im = Image.open(path)
    tie = im.tag_v2[33922]
    left, top = round(tie[3] - WEST), round(NORTH - tie[4])       # where this map starts
    a, b = max(c0, left), min(c0 + SIZE, left + im.width)
    c, d = max(r0, top), min(r0 + SIZE, top + im.height)
    if a < b and c < d:
        part = np.asarray(im.crop((a - left, c - top, b - left, d - top)), np.float32)
        spot = out[c - r0:d - r0, a - c0:b - c0]
        spot[:] = np.where(np.isnan(spot) & (part > -1000), part, spot)
assert not np.isnan(out).any(), "holes in the map"
out = out[:, ::-1]                 # mirrored: our own valley
floor = float(np.percentile(out, 1))
low, high = float(out.min()), float(out.max())
span = high - low
values = np.round((out - low) / span * 65535).astype(np.uint16)
Image.fromarray(values).save(here / "valley.png")
scale = span / 512 * 100
info = {"size": SIZE, "metres_per_point": 1, "scale_x": 100, "scale_y": 100, "scale_z": round(scale, 4),
        "location_z_cm": round((low - floor + 32768 / 128 * scale / 100) * 100, 1), "components": 16, "sections": 2, "quads": 127,
        "lowest_m": round(low - floor, 1), "highest_m": round(high - floor, 1), "source": "USGS 3DEP, CA_YosemiteNP_2019_D19, public domain"}
(here / "valley.json").write_text(json.dumps(info, indent=1))
print(info)
back = (values.astype(np.float32) - 32768) / 128 * scale / 100 + info["location_z_cm"] / 100 + floor
print("largest rounding error", float(np.abs(back - out).max()), "m; steepest step", float(np.abs(np.diff(out, axis=0)).max()), "m")
