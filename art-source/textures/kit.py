"""Seamless noise and shapes for the texture scripts."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree

OUT = Path(__file__).resolve().parents[2] / "game/textures"
S = 1024
YY, XX = np.meshgrid(np.arange(S) / S, np.arange(S) / S, indexing="ij")
FY, FX = np.meshgrid(np.fft.fftfreq(S) * S, np.fft.fftfreq(S) * S, indexing="ij")
RAD = np.hypot(FX, FY)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def norm(a):
    lo, hi = np.percentile(a, (0.5, 99.5))
    return np.clip((a - lo) / (hi - lo), 0, 1).astype(np.float32)


def cloud(seed, power=1.6, low=2, high=S, stretch=(1, 1)):
    """Seamless fractal noise from 0 to 1. `stretch` (1, 0.1) makes long upright streaks."""
    r = np.hypot(FX * stretch[1], FY * stretch[0])
    gain = np.where((r >= low) & (r <= high), 1 / np.maximum(r, 1) ** power, 0)
    white = np.fft.fft2(np.random.default_rng(seed).standard_normal((S, S)))
    return norm(np.fft.ifft2(white * gain).real)


def cells(seed, count, jitter=1.0, warp=0.0, squash=1.0):
    """Seamless cells: distance to the nearest centre, to the edge, and the cell's number."""
    rng = np.random.default_rng(seed)
    side = int(np.sqrt(count))
    g = (np.stack(np.meshgrid(np.arange(side), np.arange(side)), -1).reshape(-1, 2) + 0.5 + (rng.random((side * side, 2)) - 0.5) * jitter) / side
    q = np.stack([XX, YY], -1).reshape(-1, 2)
    if warp:
        q = q + np.stack([cloud(seed + 5, 1.7), cloud(seed + 6, 1.7)], -1).reshape(-1, 2) * warp
    d, i = cKDTree(np.mod(g, 1), boxsize=1).query(np.mod(q, 1), k=2, workers=4)
    d = d.reshape(S, S, 2) * side
    return d[..., 0], d[..., 1] - d[..., 0], i.reshape(S, S, 2)[..., 0]


def mix(a, b, t):
    return a * (1 - t[..., None]) + np.asarray(b) * t[..., None]


def ramp(t, colours):
    """Colours along 0 to 1, given as 0..255 triples."""
    c = np.array(colours, float) / 255
    x = np.clip(t, 0, 1) * (len(c) - 1)
    i = np.minimum(x.astype(int), len(c) - 2)
    f = (x - i)[..., None]
    return c[i] * (1 - f) + c[i + 1] * f


def normal(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength * S / 256
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength * S / 256
    n = np.stack([-dx, -dy, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def cavity(height, size=9, strength=2.2):
    return np.clip(1 - (nd.gaussian_filter(height, size, mode="wrap") - height) * strength, 0.25, 1)


def image(a):
    return Image.fromarray(np.clip(np.asarray(a) * 255 + 0.5, 0, 255).astype(np.uint8))


def pack(colour, height, rough, strength):
    """Two images: colour + height, and normal xy + roughness + shade."""
    n = normal(height, strength)
    shade = cavity(height)
    return (np.dstack([np.clip(colour, 0, 1), norm(height)]),
            np.dstack([n[..., 0] * .5 + .5, -n[..., 1] * .5 + .5, np.clip(rough, 0.04, 1), shade]))


def stamp(count, seed, size, draw):
    """Scatters `draw(rng, size) -> (alpha, height, value)` patches, the upper ones win."""
    rng = np.random.default_rng(seed)
    height = np.zeros((S, S), np.float32)
    value = np.zeros((S, S), np.float32)
    shape = np.zeros((S, S), np.float32)
    for i in range(count):
        a, h, v = draw(rng, size)
        level = 0.25 + 0.75 * i / count
        y, x = rng.integers(0, S, 2)
        ys, xs = np.arange(y, y + a.shape[0]) % S, np.arange(x, x + a.shape[1]) % S
        box = np.ix_(ys, xs)
        on = a > 0.5
        height[box] = np.where(on, level + h * 0.12, height[box])
        value[box] = np.where(on, v, value[box])
        shape[box] = np.where(on, h, shape[box])
    return height, value, shape
