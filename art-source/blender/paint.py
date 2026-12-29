"""Paints a body in its UV square: every texel knows where on the body it lies, so masks are written in metres."""
import bpy, numpy as np


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def tris(ob):
    me = ob.data
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    v, l = np.empty(n * 3, int), np.empty(n * 3, int)
    me.loop_triangles.foreach_get("vertices", v)
    me.loop_triangles.foreach_get("loops", l)
    uv = np.empty(len(me.loops) * 2)
    me.uv_layers[0].data.foreach_get("uv", uv)
    return v.reshape(-1, 3), uv.reshape(-1, 2)[l.reshape(-1, 3)]


def unwrap_values(ob, values, size):
    """Draws per-vertex values (n, k) into the UV square. Returns (size, size, k) with row 0 at v = 0, and the filled mask."""
    v, uv = tris(ob)
    out, hit = np.zeros((size, size, values.shape[1]), np.float32), np.zeros((size, size), bool)
    p = uv * size - 0.5
    lo, hi = np.floor(p.min(1)).astype(int), np.ceil(p.max(1)).astype(int)
    lo, hi = np.clip(lo, 0, size - 1), np.clip(hi, 0, size - 1)
    for t in range(len(v)):
        a, b, c = p[t]
        d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-9:
            continue
        x, y = np.arange(lo[t, 0], hi[t, 0] + 1), np.arange(lo[t, 1], hi[t, 1] + 1)
        X, Y = np.meshgrid(x, y)
        w1 = ((X - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (Y - a[1])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (X - a[0]) * (b[1] - a[1])) / d
        ok = (w1 >= -0.02) & (w2 >= -0.02) & (w1 + w2 <= 1.02)
        if ok.any():
            w1, w2 = w1[ok][:, None], w2[ok][:, None]
            q = values[v[t]]
            out[Y[ok], X[ok]] = q[0] * (1 - w1 - w2) + q[1] * w1 + q[2] * w2
            hit[Y[ok], X[ok]] = True
    return out, hit


def bleed(img, hit, steps=12):
    """Spreads the colours over the seams, so that small pictures of the texture show no gaps."""
    img, hit = img.copy(), hit.copy()
    for _ in range(steps):
        total, count = np.zeros_like(img), np.zeros(hit.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            h = np.roll(hit, (dy, dx), (0, 1))
            total += np.roll(img, (dy, dx), (0, 1)) * h[..., None]
            count += h
        new = ~hit & (count > 0)
        img[new] = total[new] / count[new][:, None]
        hit |= new
    return img


def blur(img, radius):
    """Three box blurs, close to a Gaussian."""
    img = img.astype(np.float32)
    for axis in (0, 1):
        for _ in range(3):
            pad = [(0, 0)] * img.ndim
            pad[axis] = (radius + 1, radius)
            c = np.cumsum(np.pad(img, pad, mode="edge"), axis)
            n = img.shape[axis]
            img = (np.take(c, np.arange(2 * radius + 1, n + 2 * radius + 1), axis) - np.take(c, np.arange(0, n), axis)) / (2 * radius + 1)
    return img


def noise(size, cells, seed, wrap=True):
    """Smooth random picture in 0..1."""
    g = np.random.default_rng(seed).random((cells, cells)).astype(np.float32)
    x = np.arange(size) / size * cells
    i, f = x.astype(int), x % 1
    f = f * f * (3 - 2 * f)
    j = (i + 1) % cells
    a = g[i][:, i] * (1 - f) + g[i][:, j] * f
    b = g[j][:, i] * (1 - f) + g[j][:, j] * f
    return a * (1 - f)[:, None] + b * f[:, None]


def fbm(size, cells, seed, octaves=5):
    return sum(noise(size, cells * 2 ** i, seed + i) * 0.5 ** (i + 1) for i in range(octaves)) / (1 - 0.5 ** octaves)


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.clip(c, 0, None) + 0.055) / 1.055) ** 2.4)


def srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.clip(c, 0, None) ** (1 / 2.4) - 0.055)


def load(path, size=None):
    """The picture as floats, row 0 at the bottom, just like the UV square."""
    im = bpy.data.images.load(str(path), check_existing=False)
    if size and im.size[0] != size:
        im.scale(size, size)
    a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
    im.pixels.foreach_get(a)
    a = a.reshape(im.size[1], im.size[0], 4).copy()
    bpy.data.images.remove(im)
    return a


def save(path, a, data=False):
    h, w = a.shape[:2]
    if a.shape[2] == 3:
        a = np.concatenate([a, np.ones((h, w, 1), np.float32)], 2)
    im = bpy.data.images.new(path.stem, w, h, alpha=True, is_data=data)
    im.alpha_mode = "CHANNEL_PACKED"
    im.pixels.foreach_set(np.clip(a, 0, 1).astype(np.float32).ravel())
    im.filepath_raw, im.file_format = str(path), "PNG"
    im.save()
    bpy.data.images.remove(im)
