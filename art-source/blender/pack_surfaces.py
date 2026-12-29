"""Finishes the rendered surfaces (grain, pits, hairline cracks, lichen, damp) and writes the game's textures.
python pack_surfaces.py <size> [--sheet out.jpg]      colour + height in alpha; detail = normal x, y, roughness, shade"""
import sys
from pathlib import Path
import numpy as np
from PIL import Image

HERE = Path(__file__).parent
SRC, OUT = HERE / "surfaces_cache", HERE.parents[1] / "game/textures"
N = int(sys.argv[1])


def field(seed, beta=2.0, low=1, high=1e9, stretch=(1, 1), n=N):
    f = np.fft.fftfreq(n, 1 / n).astype(np.float32)
    fy, fx = f[:, None] * stretch[1], f[None] * stretch[0]
    k = np.hypot(fx, fy)
    amp = np.where((k >= low) & (k <= high), np.maximum(k, 1e-3) ** -beta, 0)
    v = np.fft.ifft2(np.fft.fft2(np.random.default_rng(seed).normal(size=(n, n)).astype(np.float32)) * amp).real
    return ((v - v.mean()) / v.std()).astype(np.float32)


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def slope(h, metres):
    """Normal of a height in metres over a tile of this size. Image rows go down, so y is turned."""
    k = N / metres / 2
    return -(np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k


def load(name):
    r = lambda k: np.asarray(Image.open(SRC / f"{name}_{k}.png").convert("RGB").resize((N, N), Image.LANCZOS), np.float32) / 255
    e = r("extra")
    return r("colour") ** 2.2, r("normal") * 2 - 1, e[..., 0], e[..., 2], r("shade")[..., 1]


def finish(col, nor, h, rough, shade, metres, relief=None, tint=None, cavity=0.55):
    nx, ny, nz = nor[..., 0], nor[..., 1], np.maximum(nor[..., 2], 0.15)
    gx, gy = nx / nz, ny / nz
    if relief is not None:
        x, y = slope(relief, metres)
        gx, gy = gx + x, gy + y
    size = np.sqrt(1 + gx * gx + gy * gy)
    if tint is not None:
        col = col * tint
    col = col * (1 - cavity + cavity * shade[..., None])
    c = np.dstack([np.clip(col, 0, 1) ** (1 / 2.2), h])
    d = np.dstack([gx / size * 0.5 + 0.5, gy / size * 0.5 + 0.5, rough, shade])
    return np.clip(c, 0, 1), np.clip(d, 0, 1)


def put(col, spot, colour, amount):
    a = np.clip(spot * amount, 0, 1)[..., None]
    return col * (1 - a) + np.array(colour, np.float32) * a


def stony(seed, metres):
    """Grain, pits and hairline cracks of stone: height in metres and a grey tint."""
    big, mid, fine = field(seed, 1.7, 3), field(seed + 1, 1.2, 14), field(seed + 2, 0.75, 60, N * 0.33)
    line = np.abs(field(seed + 3, 1.55, 3, 70)) + np.abs(field(seed + 4, 1.2, 20, 200)) * 0.018
    where = smooth(0.1, 0.9, field(seed + 5, 1.8, 2, 20))
    crack = (1 - smooth(0.004, 0.022, line)) * where
    pits = smooth(1.35, 2.0, field(seed + 6, 0.6, 40, N * 0.2))
    relief = metres * (0.0011 * big + 0.0008 * mid + 0.00030 * fine - 0.0022 * crack - 0.0010 * pits)
    tint = np.clip(1 + 0.09 * mid + 0.085 * fine - 0.45 * crack - 0.30 * pits + 0.05 * big, 0.35, 1.6)[..., None]
    return relief, tint, mid, fine


def grass():
    c, n, h, r, s = load("grass")
    return finish(c * (1 + 0.10 * field(1, 1.8, 1, 12))[..., None], n, h, 0.72 + 0 * r, s, 2.0, cavity=0.75)


def litter():
    c, n, h, r, s = load("litter")
    f = field(2, 0.8, 40, N * 0.4)
    c = c * (1 + 0.08 * f + 0.10 * field(3, 1.8, 1, 10))[..., None]
    return finish(c, n, h, 0.70 + 0.05 * f, s, 2.2, 0.0005 * f, cavity=0.7)


def trail():
    c, n, h, r, s = load("trail")
    f, m = field(4, 0.7, 50, N * 0.4), field(5, 1.3, 6)
    return finish(c * (1 + 0.10 * f + 0.07 * m)[..., None], n, h, np.clip(r - 0.05 + 0.04 * f, 0, 1), s, 3.0, 0.0011 * f + 0.0016 * m)


def gravel():
    c, n, h, r, s = load("gravel")
    f = field(6, 0.7, 50, N * 0.4)
    return finish(c * (1 + 0.09 * f + 0.05 * field(7, 1.2, 12))[..., None], n, h, np.clip(r + 0.04 * f, 0, 1), s, 2.4, 0.0004 * f, cavity=0.7)


def rock():
    c, n, h, r, s = load("rock")
    relief, tint, mid, fine = stony(11, 7.0)
    c = c * tint
    streak = smooth(0.5, 1.6, field(17, 1.5, 3, 200, (0.12, 1)))
    c = put(c, streak, (0.045, 0.042, 0.038), 0.45)
    c = put(c, smooth(0.9, 1.7, field(18, 1.4, 5, 200)) * smooth(-0.6, 0.6, fine), (0.30, 0.31, 0.21), 0.55)
    c = put(c, smooth(1.0, 1.9, field(19, 1.6, 4, 200)), (0.26, 0.145, 0.07), 0.35)
    return finish(c, n, h, np.clip(0.80 + 0.06 * fine - 0.12 * streak, 0, 1), s, 7.0, relief * 1.25, cavity=0.72)


def snow():
    a, b, f = field(41, 2.2, 1, 40), field(42, 1.2, 12), field(43, 0.4, 100, N * 0.4)
    relief = 6.0 * (0.0065 * a + 0.00045 * b + 0.00004 * f)
    flat = np.dstack([a * 0, a * 0, a * 0 + 1])
    c = np.array([0.80, 0.86, 0.95]) * (1 + 0.035 * a + 0.02 * b)[..., None]
    return finish(c, flat, 0.5 + 0.15 * a, np.clip(0.50 + 0.12 * f, 0, 1), np.clip(0.92 + 0.06 * a, 0, 1), 6.0, relief)


def paving():
    c, n, h, r, s = load("paving")
    relief, tint, mid, fine = stony(51, 3.2)
    slab = smooth(0.55, 0.72, h)
    c = c * (1 + (tint - 1) * slab[..., None])
    c = put(c, slab * smooth(0.7, 1.6, field(57, 1.5, 3, 120)), (0.045, 0.060, 0.020), 0.6)
    c = put(c, slab * smooth(1.0, 1.8, field(58, 1.3, 8, 200)), (0.32, 0.32, 0.24), 0.5)
    return finish(c, n, h, np.clip(r + 0.05 * fine, 0, 1), s, 3.2, relief * slab, cavity=0.7)


def bark():
    c, n, h, r, s = load("bark")
    grain, fine = field(61, 1.1, 8, 1e9, (0.09, 1)), field(62, 0.7, 60, N * 0.4)
    c = c * np.clip(1 + 0.16 * grain + 0.08 * fine, 0.3, 1.7)[..., None]
    c = put(c, smooth(1.0, 1.8, field(63, 1.4, 4, 160)) * smooth(0.4, 0.8, h), (0.26, 0.28, 0.20), 0.5)
    return finish(c, n, h, 0.86 + 0.04 * fine, s, 1.3, 0.0012 * grain + 0.0004 * fine, cavity=0.8)


def boulder():
    relief, tint, mid, fine = stony(71, 2.6)
    big = field(77, 2.1, 1, 30)
    speck = field(78, 0.3, N * 0.10, N * 0.45)
    flat = np.dstack([big * 0, big * 0, big * 0 + 1])
    tone = np.array([0.205, 0.188, 0.165]) * (1 + 0.16 * big + 0.10 * speck)[..., None] * tint
    tone = put(tone, smooth(0.8, 1.6, field(79, 1.3, 6, 260)) * smooth(-0.5, 0.7, fine), (0.33, 0.34, 0.25), 0.7)
    tone = put(tone, smooth(1.2, 2.0, field(80, 1.5, 4, 200)), (0.24, 0.13, 0.06), 0.4)
    h = np.clip(0.5 + 0.12 * big + 0.06 * mid, 0, 1)
    shade = np.clip(0.88 + 0.10 * mid + 0.05 * fine, 0.3, 1)
    return finish(tone, flat, h, np.clip(0.80 + 0.06 * fine, 0, 1), shade, 2.6, relief * 1.1 + 0.010 * big, cavity=0.6)


image = lambda a: Image.fromarray((a * 255 + 0.5).astype(np.uint8))
done = {f.__name__: f() for f in (grass, litter, rock, gravel, snow, trail, paving, bark, boulder)}
if "--sheet" in sys.argv:
    sun = np.array([-0.55, 0.45, 0.70]) / np.linalg.norm([0.55, 0.45, 0.70])
    tiles = []
    for c, d in done.values():
        k = max(N // 1024, 1)
        c, d = c[::k, ::k][:900, :900], d[::k, ::k][:900, :900]
        nx, ny = d[..., 0] * 2 - 1, d[..., 1] * 2 - 1
        lit = np.clip(nx * sun[0] + ny * sun[1] + np.sqrt(np.clip(1 - nx * nx - ny * ny, 0, 1)) * sun[2], 0, 1)
        o = c[..., :3] ** 2.2 * (lit * 2.8 + 0.6 * d[..., 3])[..., None]
        tiles.append(np.clip(o / (1 + o * 0.3), 0, 1) ** (1 / 2.2))
    image(np.concatenate([np.concatenate(tiles[i:i + 3], 1) for i in (0, 3, 6)])).save(sys.argv[sys.argv.index("--sheet") + 1], quality=82)
else:
    order = [done[k] for k in ("grass", "litter", "rock", "gravel", "snow", "trail", "paving")]
    for i, part in enumerate(("colour", "detail")):
        image(np.concatenate([d[i] for d in order])).save(OUT / f"ground_{part}.webp", quality=(82, 84)[i], alpha_quality=60, method=2, exact=True)
        for name in ("bark", "boulder"):
            image(done[name][i]).save(OUT / f"{name}_{part}.webp", quality=(82, 84)[i], alpha_quality=60, method=4, exact=True)
print("ok")
