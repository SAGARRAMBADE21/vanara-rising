"""Real heights: joins the USGS 1 m maps of Yosemite Valley into one map with a point every two metres.
python measured.py <folder with the GeoTIFFs> [picture.jpg]     writes yosemite_2m.npy into that folder
The maps are public domain (USGS 3D Elevation Program, project CA_YosemiteNP_2019_D19)."""
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image

Image.MAX_IMAGE_PIXELS = None


def join(folder):
    parts = {}
    for path in sorted(Path(folder).glob("*.tif")):
        x, y = map(int, re.search(r"x(\d+)y(\d+)", path.name).groups())
        im = Image.open(path)
        assert im.mode == "F", (path.name, im.mode)
        scale, tie = im.tag_v2[33550][0], im.tag_v2[33922]
        a = np.asarray(im)
        # every map has a rim of a few metres that overlaps its neighbour
        r0, c0 = round((tie[4] - y * 10000) / scale), round((x * 10000 - tie[3]) / scale)
        a = a[r0:r0 + 10000, c0:c0 + 10000]
        assert a.shape == (10000, 10000), (path.name, a.shape)
        bad = a < -1000
        a = np.where(bad, np.nan, a).reshape(5000, 2, 5000, 2)
        parts[x, y] = np.nanmean(a, axis=(1, 3)).astype(np.float32)
        print(path.name, "holes", round(float(bad.mean()) * 100, 1), "%", np.nanmin(parts[x, y]), np.nanmax(parts[x, y]), flush=True)
    xs, ys = sorted({k[0] for k in parts}), sorted({k[1] for k in parts}, reverse=True)
    return np.block([[parts[x, y] for x in xs] for y in ys]), xs[0] * 10000, ys[0] * 10000


def shade(h, cell):
    gy, gx = np.gradient(h, cell)
    light = np.clip((gx * 0.6 + gy * 0.6 + 0.9) / np.sqrt(gx ** 2 + gy ** 2 + 1) / 1.25, 0, 1)
    return light


if __name__ == "__main__":
    import warnings
    warnings.simplefilter("ignore")
    h, west, north = join(sys.argv[1])
    np.save(Path(sys.argv[1]) / "yosemite_2m.npy", h)
    print("map", h.shape, "west", west, "north", north)
    if len(sys.argv) > 2:
        small = h[::6, ::6]
        Image.fromarray((np.nan_to_num(shade(small, 12)) * 255).astype(np.uint8)).save(sys.argv[2], quality=88)
