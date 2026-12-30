"""The mountains beyond the playable world: 14 km of eroded range, forest and coast, seen from afar only.
python art-source/world/make_vista.py [picture]   ->  game/world/terrain/vista.bin.gz (mesh), vista.webp (colour), vista_shape.webp (normal, forest)"""
import gzip, sys, time
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

sys.path.insert(0, str(Path(__file__).parent))
from rivers import rivers_cut

OUT = Path(__file__).resolve().parents[2] / "game/world/terrain"
WORLD, HALF, N = 2048, 7000.0, 1400
t0 = time.time()
ax = np.linspace(-HALF, HALF, N, dtype=np.float32)
X, Z = np.meshgrid(ax, ax)
CELL = ax[1] - ax[0]


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def noise_d(x, z, seed):
    """Smooth noise in -1..1 with its slopes."""
    r = np.random.default_rng(seed).random((512, 512)).astype(np.float32) * 2 - 1
    i, j = np.floor(x).astype(int), np.floor(z).astype(int)
    fx, fz = x - i, z - j
    u, v = fx ** 3 * (fx * (fx * 6 - 15) + 10), fz ** 3 * (fz * (fz * 6 - 15) + 10)
    du, dv = 30 * fx ** 2 * (fx * (fx - 2) + 1), 30 * fz ** 2 * (fz * (fz - 2) + 1)
    a, b, c, d = r[j & 511, i & 511], r[j & 511, (i + 1) & 511], r[(j + 1) & 511, i & 511], r[(j + 1) & 511, (i + 1) & 511]
    k1, k2, k4 = b - a, c - a, a - b - c + d
    return a + k1 * u + k2 * v + k4 * u * v, du * (k1 + k4 * v), dv * (k2 + k4 * u)


def bigger(a, m):
    return np.asarray(Image.fromarray(a.astype(np.float32)).resize((m, m), Image.BICUBIC))


coast = 860 + 330 * noise_d(X / 1500 + 3, Z / 1500, 91)[0] + 120 * noise_d(X / 420, Z / 420, 92)[0] + 700 * smooth(1500, 5200, np.abs(X)) * noise_d(X / 2600, Z / 9000 + 2, 93)[0]
wide = noise_d(X / 2400 + 40, Z / 2400 + 11, 77)[0]
north, sides = smooth(300, -4600, Z), smooth(700, 3200, np.abs(X))
lift = (0.10 + 1.0 * north ** 1.4 + 0.34 * sides) * (1 + 0.55 * wide) * smooth(60, 900, coast - Z)
h = None
for m, rounds in ((175, 90), (350, 45), (700, 16)):
    small = lambda a: bigger(a, m)
    sea = small(Z - coast) > 0
    fixed = sea.copy()
    fixed[0, :] = fixed[:, 0] = fixed[:, -1] = True
    if h is None:                       # a first tilt towards the nearest shore or rim, so that every spot drains
        h = nd.distance_transform_edt(~fixed) * 6.0 + small(noise_d(X / 400, Z / 400, 5)[0]) * 9
    h = np.where(sea, 0, small(h) + small(noise_d(X / 60, Z / 60, 6 + m)[0]) * 2)
    h = rivers_cut(np.where(fixed, 0, np.maximum(h, 1)), small(lift) * 26, fixed, 2 * HALF / m, rounds, 0.055)
    print("rivers", m, round(time.time() - t0, 1), "highest", round(float(h.max())))
h = bigger(h, N)
tall = np.percentile(h, 99.9)
h = h * 1250 / tall
rough = noise_d(X / 120, Z / 120, 41)[0] * 14 + noise_d(X / 48, Z / 48, 42)[0] * 7
h = h + rough * smooth(20, 220, h) + 6
h = np.where(Z - coast > 0, -30 * smooth(0, 160, Z - coast), h * smooth(0, 60, coast - Z) + 1)

# meet the edge of the playable world
c = np.load(Path(__file__).parent / "terrain_cache.npz")
inner = c["h"].astype(np.float32)
M = inner.shape[0]
at = lambda x, z: nd.map_coordinates(inner, [np.clip((z + WORLD / 2) / WORLD * (M - 1), 0, M - 1), np.clip((x + WORLD / 2) / WORLD * (M - 1), 0, M - 1)], order=1)
out = np.maximum(np.abs(X), np.abs(Z)) - WORLD / 2
edge = at(X, Z)
edge = np.where(out > 0, nd.gaussian_filter(edge, 3), edge)
meet = 1 - smooth(0, 620, out)
h = np.where(out > -60, h * (1 - meet) + (edge - 0.8) * meet, edge - 40)

gz, gx = np.gradient(h, CELL)
slope = np.hypot(gx, gz)
n = np.stack([-gx, np.ones_like(h), -gz], -1)
n /= np.linalg.norm(n, axis=-1, keepdims=True)
f1, f2 = noise_d(X / 340, Z / 340, 31)[0], noise_d(X / 90, Z / 90, 32)[0]
snow = smooth(640, 860, h + f1 * 120 + 60 * f2) * (1 - smooth(0.95, 1.6, slope))
woods = (1 - smooth(0.85, 1.25, slope + 0.16 * f2)) * (1 - smooth(470, 680, h + f1 * 90)) * smooth(3, 12, h) * smooth(-0.85, -0.35, f1 + 0.5 * f2)
sand = (1 - smooth(3, 9, h)) * (h > -4)
col = np.array([.235, .215, .195]) * (0.85 + 0.25 * f1[..., None] * 0.5 + 0.2 * f2[..., None] * 0.5) + smooth(0.8, 1.6, slope)[..., None] * np.array([.05, .045, .04])
meadow = np.array([.115, .125, .055])
col = col * (1 - ((1 - smooth(0.7, 1.1, slope)) * 0.8)[..., None]) + meadow * ((1 - smooth(0.7, 1.1, slope)) * 0.8)[..., None]
tree = np.array([.030, .052, .024]) * (1 + 0.35 * f2[..., None]) + np.array([.02, .012, 0]) * np.clip(f1, 0, 1)[..., None]
for m, c_ in ((woods, tree), (sand, np.array([.36, .31, .23])), (snow, np.array([.80, .84, .90]))):
    col = col * (1 - m[..., None]) + c_ * m[..., None]
hollow = np.clip(1 - (nd.gaussian_filter(h, 8) - h) * 0.012, 0.45, 1.15)
col = np.clip(col * hollow[..., None], 0, 1)
show = lambda a: np.where(a <= .0031308, a * 12.92, 1.055 * np.clip(a, 0, None) ** (1 / 2.4) - .055)
image = lambda a: Image.fromarray(np.clip(a * 255 + .5, 0, 255).astype(np.uint8)).resize((2048, 2048), Image.LANCZOS)
image(show(col)).save(OUT / "vista.webp", quality=90, method=6)
image(np.dstack([n[..., 0] * .5 + .5, n[..., 2] * .5 + .5, woods * (1 - snow)])).save(OUT / "vista_shape.webp", quality=92, method=6)

# rings that start on the square edge of the world and widen
AROUND, RINGS = 640, 150
s = np.arange(AROUND) / AROUND * 4
k, f = np.floor(s).astype(int), (s % 1) * 2 - 1
ox, oz = np.choose(k, [f, np.ones_like(f), -f, -np.ones_like(f)]), np.choose(k, [-np.ones_like(f), f, np.ones_like(f), -f])
r = (WORLD / 2 - 3) * (HALF * 0.99 / (WORLD / 2 - 3)) ** (np.linspace(0, 1, RINGS) ** 1.0)
px, pz = (r[:, None] * ox).astype(np.float32), (r[:, None] * oz).astype(np.float32)
hy = nd.map_coordinates(h, [(pz + HALF) / CELL, (px + HALF) / CELL], order=1)
hy[0] = at(px[0], pz[0]) - 2.0
pts = np.stack([px, hy, pz], -1).astype("<f4")
(OUT / "vista.bin.gz").write_bytes(gzip.compress(np.array([RINGS, AROUND], "<i4").tobytes() + pts.tobytes(), 6))
for p in ("vista.bin.gz", "vista.webp", "vista_shape.webp"):
    print(p, (OUT / p).stat().st_size >> 10, "KB")
print("done", round(time.time() - t0, 1), "range", h.min(), h.max())
if len(sys.argv) > 1:
    lit = np.clip(n @ np.array([-.55, .6, -.58]), 0, 1)[..., None] * 1.6 + .25
    a = np.where((h < 0)[..., None], [.02, .06, .09], col * lit)
    Image.fromarray(np.clip(show(a) * 255, 0, 255).astype(np.uint8)).resize((1200, 1200), Image.LANCZOS).save(sys.argv[1], quality=88)
