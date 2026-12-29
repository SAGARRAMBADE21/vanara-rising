"""Ground, rock and bark textures. Each one is a small scene of real geometry (leaves, blades, stones, broken blocks)
that repeats without a seam, seen from straight above through an orthographic camera.
blender -b --python surfaces.py -- <size> [names]   writes <name>_{colour,normal,extra}.png to surfaces_cache/
pack_surfaces.py turns them into the game's textures."""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import clear, use_gpu, unit

ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["1024"]
SIZE = int(ARGS[0])
OUT = Path(__file__).parent / "surfaces_cache"
OUT.mkdir(exist_ok=True)


def field(seed, n=512, beta=2.0, low=1, high=1e9, stretch=(1, 1)):
    """Noise that repeats, 0 to 1."""
    f = np.fft.fftfreq(n, 1 / n)
    fy, fx = np.meshgrid(f * stretch[1], f * stretch[0], indexing="ij")
    k = np.hypot(fx, fy)
    amp = np.where((k >= low) & (k <= high), np.maximum(k, 1e-6) ** -beta, 0)
    v = np.fft.ifft2(np.fft.fft2(np.random.default_rng(seed).normal(size=(n, n))) * amp).real
    v = (v - v.mean()) / v.std()
    return np.clip(0.5 + v * 0.22, 0, 1)


def at(a, x, y):
    """Reads a repeating field at x, y in 0..1."""
    n = a.shape[0]
    x, y = np.mod(x, 1) * n, np.mod(y, 1) * n
    i, j = x.astype(int) % n, y.astype(int) % n
    fx, fy = x - np.floor(x), y - np.floor(y)
    i1, j1 = (i + 1) % n, (j + 1) % n
    return (a[j, i] * (1 - fx) + a[j, i1] * fx) * (1 - fy) + (a[j1, i] * (1 - fx) + a[j1, i1] * fx) * fy


def smooth(a, b, v):
    t = np.clip((v - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def ico(sub):
    import bmesh
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    v = np.array([p.co for p in bm.verts])
    f = np.array([[p.index for p in t.verts] for t in bm.faces])
    bm.free()
    return unit(v), f


ICO = {}


def ball(sub):
    if sub not in ICO:
        ICO[sub] = ico(sub)
    return ICO[sub]


class Tile:
    def __init__(self, size, seed):
        self.s, self.r = size, np.random.default_rng(seed)
        self.v, self.f, self.c, self.g, self.n = [], [], [], [], 0

    def add(self, v, f, c, rough=0.85):
        v = np.asarray(v, np.float32).reshape(-1, 3)
        self.v.append(v)
        self.f.append(np.asarray(f, np.int64) + self.n)
        self.c.append(np.broadcast_to(np.asarray(c, np.float32), (len(v), 3)))
        self.g.append(np.broadcast_to(np.asarray(rough, np.float32), (len(v),)))
        self.n += len(v)

    def many(self, v, f, c, rough=0.85):
        """v: (count, points, 3) in place already. Pieces over the edge come back on the other side."""
        count, k = v.shape[:2]
        c = np.broadcast_to(c, (count, k, 3))
        rough = np.broadcast_to(np.asarray(rough, np.float32).reshape(-1, 1) if np.ndim(rough) else rough, (count, k))
        lo, hi = v.min(1), v.max(1)
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                m = (lo[:, 0] + dx * self.s < self.s) & (hi[:, 0] + dx * self.s > 0) & (lo[:, 1] + dy * self.s < self.s) & (hi[:, 1] + dy * self.s > 0)
                if m.any():
                    w = v[m] + np.array([dx, dy, 0]) * self.s
                    F = (f[None] + (np.arange(len(w)) * k)[:, None, None]).reshape(-1, f.shape[1])
                    self.add(w.reshape(-1, 3), F, c[m].reshape(-1, 3), rough[m].reshape(-1))

    def soil(self, height, colour, rough=0.95, n=720):
        m = 0.04 * self.s
        g = np.linspace(-m, self.s + m, n)
        x, y = np.meshgrid(g, g)
        z = height(x / self.s, y / self.s)
        i = np.arange((n - 1) * n).reshape(n - 1, n)[:, :-1].ravel()
        self.add(np.stack([x, y, z], -1), np.stack([i, i + 1, i + n + 1, i, i + n + 1, i + n], 1).reshape(-1, 3), colour(x / self.s, y / self.s).reshape(-1, 3), rough)

    def spread(self, n):
        return self.r.uniform(0, self.s, (n, 2))

    def pack(self, sizes, tight=0.94):
        """Throws discs from large to small so that they hardly overlap."""
        P, R = np.zeros((0, 2)), np.zeros(0)
        for size, tries in sizes:
            for q in self.spread(tries):
                rr = size * self.r.uniform(0.75, 1.25)
                if len(P):
                    d = np.abs(P - q)
                    d = np.minimum(d, self.s - d)
                    if (np.hypot(d[:, 0], d[:, 1]) < (R + rr) * tight).any():
                        continue
                P, R = np.vstack([P, q]), np.append(R, rr)
        return P, R

    def render(self, name, low, high):
        t0 = time.time()
        clear()
        V, F, C, G = (np.concatenate(a) for a in (self.v, self.f, self.c, self.g))
        me = bpy.data.meshes.new(name)
        me.vertices.add(len(V))
        me.vertices.foreach_set("co", V.astype(np.float32).ravel())
        me.loops.add(F.size)
        me.loops.foreach_set("vertex_index", F.astype(np.int32).ravel())
        me.polygons.add(len(F))
        me.polygons.foreach_set("loop_start", np.arange(0, F.size, 3, dtype=np.int32))
        me.update(calc_edges=True)
        me.polygons.foreach_set("use_smooth", np.ones(len(F), bool))
        a = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        a.data.foreach_set("color", np.concatenate([C, G[:, None]], 1).astype(np.float32).ravel())
        ob = bpy.data.objects.new(name, me)
        s = use_gpu(16)
        s.collection.objects.link(ob)
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        cam.data.type, cam.data.ortho_scale, cam.location = "ORTHO", self.s, (self.s / 2, self.s / 2, 20)
        s.collection.objects.link(cam)
        s.camera = cam
        s.render.resolution_x = s.render.resolution_y = SIZE
        s.cycles.pixel_filter_type = "BLACKMAN_HARRIS"
        s.cycles.max_bounces = 2
        s.world = bpy.data.worlds.new("w")
        m = bpy.data.materials.new("m")
        me.materials.append(m)
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        out, emit = t.nodes.new("ShaderNodeOutputMaterial"), t.nodes.new("ShaderNodeEmission")
        t.links.new(emit.outputs[0], out.inputs[0])
        col = t.nodes.new("ShaderNodeVertexColor")
        col.layer_name = "Col"
        geo = t.nodes.new("ShaderNodeNewGeometry")
        half = t.nodes.new("ShaderNodeVectorMath")
        half.operation = "MULTIPLY_ADD"
        half.inputs[1].default_value = half.inputs[2].default_value = (0.5, 0.5, 0.5)
        t.links.new(geo.outputs["Normal"], half.inputs[0])
        sep, rng, com = t.nodes.new("ShaderNodeSeparateXYZ"), t.nodes.new("ShaderNodeMapRange"), t.nodes.new("ShaderNodeCombineColor")
        rng.inputs["From Min"].default_value, rng.inputs["From Max"].default_value = low, high
        t.links.new(geo.outputs["Position"], sep.inputs[0])
        t.links.new(sep.outputs["Z"], rng.inputs["Value"])
        t.links.new(rng.outputs[0], com.inputs[0])
        t.links.new(col.outputs[1], com.inputs[2])
        s.render.image_settings.color_mode = "RGB"
        white = t.nodes.new("ShaderNodeBsdfDiffuse")
        white.inputs[0].default_value = (1, 1, 1, 1)
        for kind, socket, view in (("colour", col.outputs[0], "Standard"), ("normal", half.outputs[0], "Raw"), ("extra", com.outputs[0], "Raw"), ("shade", None, "Raw")):
            if socket:
                t.links.new(socket, emit.inputs[0])
            else:       # how much sky each point sees
                t.links.new(white.outputs[0], out.inputs[0])
                s.world.use_nodes = True
                s.world.node_tree.nodes["Background"].inputs[0].default_value = (1, 1, 1, 1)
                s.cycles.max_bounces, s.cycles.samples = 0, 64
            s.view_settings.view_transform = view
            s.render.filepath = str(OUT / f"{name}_{kind}.png")
            bpy.ops.render.render(write_still=True)
        print(f"{name}: {len(V)} points, {time.time() - t0:.1f} s", flush=True)


def turn(yaw, tilt, way):
    """Rotation matrices: yaw around z, then a tilt around a level axis."""
    n = len(yaw)
    c, s = np.cos(yaw), np.sin(yaw)
    Z = np.zeros((n, 3, 3))
    Z[:, 0, 0], Z[:, 0, 1], Z[:, 1, 0], Z[:, 1, 1], Z[:, 2, 2] = c, -s, s, c, 1
    k = np.stack([np.cos(way), np.sin(way), np.zeros(n)], 1)
    K = np.zeros((n, 3, 3))
    K[:, 0, 2], K[:, 1, 2], K[:, 2, 0], K[:, 2, 1] = k[:, 1], -k[:, 0], -k[:, 1], k[:, 0]
    S, C = np.sin(tilt)[:, None, None], np.cos(tilt)[:, None, None]
    return (np.eye(3) + S * K + (1 - C) * (K @ K)) @ Z


def shades(r, n, palette, weights, spread=0.18, hue=0.05):
    p = np.array(palette)[r.choice(len(palette), n, p=np.array(weights) / sum(weights))]
    return p * r.lognormal(0, spread, (n, 1)) * (1 + r.normal(0, hue, (n, 3)))


def leaves(t, n, long, palette, weights, height, lift=0.02, curl=1.0, tilt=0.22, fat=(0.34, 0.62), rough=0.62):
    r = t.r
    a, b = 9, 5
    u, w = np.linspace(0, 1, a), np.linspace(-1, 1, b)
    U, W = np.meshgrid(u, w, indexing="ij")
    i = np.arange((a - 1) * b).reshape(a - 1, b)[:, :-1].ravel()
    f = np.stack([i, i + b, i + b + 1, i, i + b + 1, i + 1], 1).reshape(-1, 3)
    L = r.uniform(*long, n)
    fatness = r.uniform(*fat, n)[:, None, None]
    peak = r.uniform(0.75, 1.25, n)[:, None, None]
    edge = np.sin(np.pi * np.clip(U, 0.001, 0.999)[None] ** peak) ** 0.85 * (1 + 0.05 * np.sin(U[None] * 40 + W[None]))
    x = (U[None] - 0.5) * np.ones_like(edge)
    y = W[None] * edge * fatness * 0.5
    cup, bend, twist = (r.normal(0, k * curl, n)[:, None, None] for k in (0.9, 0.55, 0.5))
    z = cup * y ** 2 * 2.2 + bend * (U[None] - 0.5) ** 2 + twist * x * y + 0.035 * np.abs(W[None]) * edge * np.abs(np.sin(U[None] * 26))
    v = np.stack([x, y, z], -1).reshape(n, -1, 3) * L[:, None, None]
    p = t.spread(n)
    v = np.einsum("nij,nkj->nki", turn(r.random(n) * 6.283, np.abs(r.normal(0, tilt, n)), r.random(n) * 6.283), v)
    v += np.concatenate([p, (height(p[:, 0] / t.s, p[:, 1] / t.s) + r.uniform(0.002, lift, n))[:, None]], 1)[:, None]
    base = shades(r, n, palette, weights)
    rib = np.where(np.abs(W) < 0.01, 1.28, 1.0) * (1 - 0.22 * np.abs(W) ** 3)
    spots = r.normal(0, 0.09, (n, a * b))
    fade = r.uniform(-0.4, 0.4, n)[:, None] * (U.ravel()[None] - 0.5)
    c = base[:, None] * (rib.ravel()[None] * (1 + spots + fade))[..., None]
    t.many(v, f, np.clip(c, 0.004, 1), rough)


def blades(t, n, long, palette, weights, height, pitch=(0.25, 1.0), wide=(0.0022, 0.0042)):
    r = t.r
    k = np.linspace(0, 1, 6)
    L, yaw, up = r.uniform(*long, n), r.random(n) * 6.283, r.uniform(*pitch, n)
    droop = r.uniform(0.3, 1.5, n)
    out = np.stack([np.cos(yaw), np.sin(yaw)], 1)
    side = np.stack([-np.sin(yaw), np.cos(yaw)], 1)
    ang = up[:, None] - droop[:, None] * k[None]
    run = np.cumsum(np.cos(ang), 1) / 6
    z = np.cumsum(np.sin(ang), 1) / 6
    p = t.spread(n)
    w = r.uniform(*wide, n)[:, None] * (1 - k[None] ** 2 * 0.92)
    mid = p[:, None] + out[:, None] * (run * L[:, None])[..., None]
    h0 = height(p[:, 0] / t.s, p[:, 1] / t.s)
    zz = np.maximum(h0[:, None] + z * L[:, None], h0[:, None] + 0.001)
    left = np.concatenate([mid - side[:, None] * w[..., None], zz[..., None]], -1)
    right = np.concatenate([mid + side[:, None] * w[..., None], zz[..., None] + (w * 0.8)[..., None]], -1)
    v = np.stack([left, right], 2).reshape(n, -1, 3)
    f = np.array([[2 * i, 2 * i + 1, 2 * i + 3, 2 * i, 2 * i + 3, 2 * i + 2] for i in range(5)]).reshape(-1, 3)
    c = shades(r, n, palette, weights)[:, None] * np.repeat(0.55 + 0.6 * k, 2)[None, :, None]
    t.many(v, f, np.clip(c, 0.003, 1), 0.6)


def twigs(t, n, long, height, colour=(0.115, 0.08, 0.055)):
    r = t.r
    k, a = np.linspace(0, 1, 9), np.arange(6) * np.pi / 3
    for _ in range(n):
        L, yaw = r.uniform(*long), r.random() * 6.283
        thick = L * r.uniform(0.012, 0.026)
        line = np.stack([k * L, np.cumsum(r.normal(0, 0.035 * L, 9)), np.zeros(9)], 1)
        c, s = np.cos(yaw), np.sin(yaw)
        line = line @ np.array([[c, s, 0], [-s, c, 0], [0, 0, 1]])
        q = r.uniform(0, t.s, 2)
        line[:, :2] += q
        line[:, 2] = height(line[:, 0] / t.s, line[:, 1] / t.s).max() * 0.6 + height(line[:, 0] / t.s, line[:, 1] / t.s) * 0.4 + thick * 0.7 + r.uniform(0, 0.012)
        way = unit(line[-1] - line[0])
        side = unit(np.cross(way, [0, 0, 1]))
        R = thick * (1.1 - 0.7 * k)[:, None, None] * (1 + r.normal(0, 0.08, (9, 6, 1)))
        v = line[:, None] + R * (np.cos(a)[None, :, None] * side + np.sin(a)[None, :, None] * np.array([0, 0, 1]))
        f = np.array([[i * 6 + j, i * 6 + (j + 1) % 6, (i + 1) * 6 + (j + 1) % 6, i * 6 + j, (i + 1) * 6 + (j + 1) % 6, (i + 1) * 6 + j] for i in range(8) for j in range(6)]).reshape(-1, 3)
        tone = np.array(colour) * r.lognormal(0, 0.35)
        t.many(v.reshape(1, -1, 3), f, tone * (1 + r.normal(0, 0.15, (1, 54, 1))), 0.85)


def stones(t, p, size, palette, weights, z, sub=2, flat=0.62, rough=0.55, bands=0.35):
    """Water-worn stones."""
    r, n = t.r, len(p)
    d, f = ball(sub)
    v = np.repeat(d[None], n, 0)
    for o in range(3):
        A, b = r.normal(0, 1.1 * 1.7 ** o, (n, 3, 3)), r.random((n, 1, 3)) * 6.283
        v = v * (1 + 0.10 * 0.6 ** o * np.sin(np.einsum("nkj,nji->nki", v, A) + b).prod(-1, keepdims=True) * 2)
    q = r.uniform([0.85, 0.62, flat * 0.75], [1.18, 0.95, flat * 1.25], (n, 3))
    v = v * (q * size[:, None])[:, None]
    M = turn(r.random(n) * 6.283, np.abs(r.normal(0, 0.18, n)), r.random(n) * 6.283)
    c = shades(r, n, palette, weights, 0.18, 0.022)[:, None] * np.ones((n, len(d), 1))
    way = unit(r.normal(0, 1, (n, 3)))
    band = np.sin(np.einsum("kj,nj->nk", d, way) * r.uniform(5, 16, (n, 1)) + r.random((n, 1)) * 6)
    c = c * (1 + bands * (r.random((n, 1)) > 0.6) * band * 0.5 + r.normal(0, 0.06, (n, len(d))))[..., None]
    v = np.einsum("nij,nkj->nki", M, v)
    v[..., :2] += p[:, None]
    v[..., 2] += z[:, None]
    t.many(v, f, np.clip(c, 0.004, 1), rough)


def blocks(t, n, size, stretch, depth, palette, tone, sub=4, sharp=26, lean=0.12, chamfer=5, dip=0.0, wear=0.035, rough=0.88):
    """Broken rock: rounded boxes with broken corners, lying in beds. depth: how far in the tile the middles lie."""
    r = t.r
    d, f = ball(sub)
    L = r.uniform(*size, n)
    box = np.array([[1, 0, 0], [-1, 0, 0], [0, 1, 0], [0, -1, 0], [0, 0, 1], [0, 0, -1]], float)
    v = np.zeros((n, len(d), 3))
    for i in range(n):
        k = unit(np.vstack([box + r.normal(0, 0.10, (6, 3)), r.normal(0, 1, (chamfer, 3))]))
        off = np.concatenate([r.uniform(0.5, 0.72, 6), r.uniform(0.6, 0.86, chamfer)])
        dot = d @ k.T
        reach = np.where(dot > 0.04, off / np.maximum(dot, 0.04), 30)
        soft = -np.log(np.exp(-np.minimum(reach, 6) * sharp).sum(1)) / sharp
        q = d * soft[:, None]
        w = 0
        for o in range(3):
            A, b = r.normal(0, 1, (3, 3)) * 2.6 * 2.1 ** o, r.random(3) * 6.283
            w = w + np.sin(q @ A + b).prod(1) * 0.6 ** o
        v[i] = q * (1 + wear * w * 2)[:, None]
    s = np.array(stretch) * r.uniform(0.8, 1.25, (n, 3))
    v = v * (s * L[:, None])[:, None]
    M = turn(dip + r.normal(0, 0.07, n), np.abs(r.normal(0, lean, n)), r.random(n) * 6.283)
    v = np.einsum("nij,nkj->nki", M, v)
    p = t.spread(n)
    v[..., :2] += p[:, None]
    v[..., 2] += (r.uniform(*depth, n) - (s[:, 2] * L) * 0.6)[:, None]
    c = shades(r, n, palette, [1] * len(palette), 0.13, 0.010)[:, None] * tone(v[..., 0] / t.s, v[..., 1] / t.s, v[..., 2])[..., None]
    t.many(v, f, np.clip(c, 0.004, 1), rough)


DIRT = np.array([(0.030, 0.020, 0.013), (0.075, 0.052, 0.034)])


def dirt(seed, dark, light, beta=1.5):
    a = field(seed, 1024, beta)
    return lambda x, y: np.array(dark) + (np.array(light) - np.array(dark)) * at(a, x, y)[..., None]


def heap(seed, amount, beta=1.9, fine=0.12):
    a, b = field(seed, 512, beta), field(seed + 1, 1024, 1.1, 24)
    return lambda x, y: amount * (at(a, x, y) + fine * at(b, x, y))


def grass():
    t = Tile(2.0, 1)
    h = heap(2, 0.05)
    t.soil(h, dirt(3, (0.028, 0.022, 0.012), (0.07, 0.055, 0.03)))
    green = [(0.055, 0.105, 0.018), (0.085, 0.150, 0.026), (0.125, 0.185, 0.036), (0.040, 0.075, 0.018), (0.30, 0.235, 0.10), (0.20, 0.17, 0.065)]
    blades(t, 26000, (0.05, 0.10), green, [3, 3, 2, 3, 0.9, 0.9], h, (0.1, 0.7))
    leaves(t, 2600, (0.012, 0.028), [(0.05, 0.11, 0.02), (0.075, 0.15, 0.03), (0.04, 0.085, 0.022)], [2, 2, 2], lambda x, y: h(x, y) + 0.022, 0.02, 0.5, 0.35, (0.75, 1.0), 0.5)
    blades(t, 46000, (0.055, 0.125), green, [3, 4, 2.4, 2, 0.5, 0.6], h, (0.5, 1.35))
    leaves(t, 60, (0.04, 0.08), [(0.20, 0.12, 0.05), (0.28, 0.18, 0.07)], [1, 1], lambda x, y: h(x, y) + 0.05, 0.02)
    t.render("grass", 0.0, 0.16)


def litter():
    t = Tile(2.2, 11)
    h = heap(12, 0.07)
    t.soil(h, dirt(13, (0.018, 0.012, 0.008), (0.05, 0.035, 0.022)))
    brown = [(0.150, 0.085, 0.042), (0.215, 0.130, 0.066), (0.095, 0.055, 0.032), (0.300, 0.205, 0.115), (0.345, 0.200, 0.060), (0.110, 0.115, 0.040), (0.060, 0.038, 0.026)]
    leaves(t, 2600, (0.05, 0.12), [(c[0] * 0.55, c[1] * 0.52, c[2] * 0.5) for c in brown], [3, 2, 3, 1, 0.5, 1, 3], h, 0.015, 0.7)
    twigs(t, 90, (0.10, 0.42), h)
    leaves(t, 2100, (0.06, 0.145), brown, [3, 3, 2, 2, 0.8, 0.7, 1.4], h, 0.045, 1.15, 0.30)
    twigs(t, 45, (0.06, 0.24), lambda x, y: h(x, y) + 0.035, (0.17, 0.125, 0.09))
    leaves(t, 420, (0.018, 0.045), [(0.045, 0.095, 0.022), (0.07, 0.13, 0.03)], [1, 1], lambda x, y: h(x, y) + 0.04, 0.03, 0.6, 0.3, (0.6, 0.9), 0.5)
    t.render("litter", 0.0, 0.17)


def trail():
    t = Tile(3.0, 21)
    worn = field(24, 512, 2.3, 1, 14)
    a = heap(22, 0.075, 2.1, 0.10)
    h = lambda x, y: a(x, y) + 0.05 * at(worn, x, y)
    t.soil(h, dirt(23, (0.098, 0.068, 0.045), (0.205, 0.152, 0.105), 1.35), 0.93, 1100)
    n = 9000
    p = t.spread(n)
    stones(t, p, t.r.uniform(0.002, 0.007, n), [(0.17, 0.13, 0.095), (0.25, 0.20, 0.155), (0.12, 0.095, 0.075)], [2, 2, 1], h(p[:, 0] / t.s, p[:, 1] / t.s), 1, 0.7, 0.9, 0)
    n = 900
    p = t.spread(n)
    size = 0.008 + 0.022 * t.r.random(n) ** 3
    stones(t, p, size, [(0.21, 0.185, 0.155), (0.30, 0.27, 0.23), (0.15, 0.135, 0.12), (0.26, 0.18, 0.13)], [2, 2, 1, 1], h(p[:, 0] / t.s, p[:, 1] / t.s) - size * 0.05, 2, 0.55, 0.75)
    n = 70
    p = t.spread(n)
    size = t.r.uniform(0.03, 0.075, n)
    stones(t, p, size, [(0.21, 0.185, 0.155), (0.27, 0.245, 0.21)], [1, 1], h(p[:, 0] / t.s, p[:, 1] / t.s) - size * 0.22, 3, 0.5, 0.75)
    leaves(t, 120, (0.05, 0.11), [(0.15, 0.09, 0.045), (0.24, 0.15, 0.07), (0.09, 0.06, 0.035)], [2, 1, 2], h, 0.012, 0.8)
    twigs(t, 24, (0.06, 0.20), h)
    t.render("trail", -0.01, 0.17)


def gravel():
    t = Tile(2.4, 31)
    h = heap(32, 0.04)
    t.soil(h, dirt(33, (0.085, 0.068, 0.050), (0.20, 0.165, 0.125), 1.2))
    p, size = t.pack([(0.13, 60), (0.085, 160), (0.055, 420), (0.034, 1100), (0.020, 2600), (0.012, 5200)], 0.90)
    low = h(p[:, 0] / t.s, p[:, 1] / t.s)
    tones = [(0.165, 0.165, 0.160), (0.255, 0.240, 0.215), (0.095, 0.097, 0.100), (0.270, 0.190, 0.135), (0.150, 0.165, 0.130), (0.480, 0.455, 0.405), (0.200, 0.135, 0.110)]
    for lo, hi, sub in ((0.045, 9, 4), (0.02, 0.045, 3), (0, 0.02, 2)):
        m = (size >= lo) & (size < hi)
        stones(t, p[m], size[m] * 1.06, tones, [4, 4, 3, 1.6, 2, 0.7, 1], low[m] + size[m] * 0.12, sub, 0.62, 0.42)
    n = 9000
    q = t.spread(n)
    stones(t, q, t.r.uniform(0.002, 0.006, n), tones, [4, 4, 3, 2, 2, 1, 1], h(q[:, 0] / t.s, q[:, 1] / t.s) + 0.003, 1, 0.7, 0.6, 0)
    t.render("gravel", 0.0, 0.17)


ROCK = [(0.185, 0.168, 0.145), (0.240, 0.218, 0.188), (0.140, 0.129, 0.115), (0.205, 0.176, 0.142)]


def rock():
    t = Tile(7.0, 41)
    strata, stain = field(42, 512, 1.6, 2, 60, (1, 0.18)), field(43, 512, 1.7, 1, 80, (0.28, 1))
    tone = lambda x, y, z: (0.74 + 0.46 * at(strata, x, y)) * (0.70 + 0.55 * at(stain, x, y)) * np.clip(1.0 + z * 0.22, 0.6, 1.2)
    t.soil(lambda x, y: x * 0 - 1.5, lambda x, y: np.zeros(x.shape + (3,)) + 0.03, n=8)
    blocks(t, 80, (1.6, 3.0), (1.2, 0.85, 0.7), (-0.85, -0.30), ROCK, tone, 5, 46, 0.22, 9, dip=0.16, wear=0.030)
    blocks(t, 190, (0.7, 1.5), (1.25, 0.75, 0.7), (-0.62, 0.02), ROCK, tone, 5, 46, 0.26, 9, dip=0.16, wear=0.030)
    blocks(t, 420, (0.2, 0.6), (1.2, 0.7, 0.8), (-0.52, 0.0), ROCK, tone, 4, 40, 0.30, 8, dip=0.16)
    blocks(t, 700, (0.05, 0.2), (1.2, 0.8, 0.8), (-0.55, -0.12), ROCK, tone, 3, 30, 0.5, 6, dip=0.16)
    t.render("rock", -1.2, 0.35)


def bark():
    t = Tile(1.3, 61)
    grain = field(62, 1024, 1.2, 3, 400, (0.10, 1))
    tone = lambda x, y, z: (0.55 + 0.85 * at(grain, x, y)) * np.clip(1.15 + z * 9, 0.35, 1.25)
    t.soil(lambda x, y: x * 0 - 0.075, lambda x, y: np.zeros(x.shape + (3,)) + np.array([0.030, 0.019, 0.013]), n=8)
    tones = [(0.150, 0.118, 0.092), (0.205, 0.170, 0.140), (0.115, 0.086, 0.066), (0.175, 0.128, 0.094)]
    blocks(t, 260, (0.10, 0.20), (0.36, 1.75, 0.22), (-0.045, -0.022), tones, tone, 4, 20, 0.07, 5, dip=0.0, wear=0.07)
    blocks(t, 330, (0.07, 0.16), (0.36, 1.85, 0.24), (-0.030, 0.0), tones, tone, 4, 20, 0.08, 6, dip=0.0, wear=0.08)
    blocks(t, 260, (0.03, 0.07), (0.5, 1.7, 0.30), (-0.022, 0.004), tones, tone, 3, 16, 0.12, 4, dip=0.0, wear=0.08)
    t.render("bark", -0.07, 0.03)


def paving():
    t = Tile(3.2, 71)
    r = t.r
    h = heap(72, 0.05)
    low = lambda x, y: h(x, y) - 0.035
    t.soil(low, dirt(73, (0.028, 0.022, 0.014), (0.085, 0.066, 0.045)))
    tones = [(0.205, 0.182, 0.150), (0.165, 0.150, 0.127), (0.235, 0.205, 0.165), (0.140, 0.126, 0.108)]
    rows = np.array([0, 0.62, 1.12, 1.80, 2.52, 3.2])
    n = 34
    wear, chips = field(74, 512, 1.8), field(75, 1024, 1.3, 10, 200)
    k = np.linspace(-1, 1, n)
    X, Y = np.meshgrid(k, k, indexing="ij")
    i = np.arange((n - 1) * n).reshape(n - 1, n)[:, :-1].ravel()
    f = np.stack([i, i + n, i + n + 1, i, i + n + 1, i + 1], 1).reshape(-1, 3)
    for a, b in zip(rows[:-1], rows[1:]):
        cuts = np.sort(r.uniform(0.1, 0.9, 3)) * 0.35 + np.array([0.12, 0.38, 0.62])
        x0 = r.uniform(0, 0.4)
        edges = np.concatenate([[0], cuts, [1]]) * t.s + x0
        for c, d in zip(edges[:-1], edges[1:]):
            gap = r.uniform(0.008, 0.026)
            w, l = (d - c) / 2 - gap, (b - a) / 2 - gap
            px, py = (c + d) / 2 + X * w, (a + b) / 2 + Y * l
            rim = np.minimum((1 - np.abs(X)) * w, (1 - np.abs(Y)) * l)
            corner = np.hypot(np.maximum(np.abs(X) * w - w + 0.06, 0), np.maximum(np.abs(Y) * l - l + 0.06, 0))
            nibble = at(chips, px / t.s, py / t.s)
            z = 0.075 + r.uniform(-0.012, 0.012) + X * r.normal(0, 0.009) + Y * r.normal(0, 0.009) + 0.020 * (at(wear, px / t.s, py / t.s) - 0.5)
            fall = 0.05 * (1 - smooth(0.0, 0.022 + 0.035 * smooth(0.5, 0.85, nibble), rim)) + 0.05 * smooth(0.055, 0.075, corner)
            z = z - fall - 0.010 * smooth(0.62, 0.80, nibble) - 0.12 * (rim <= 1e-6)
            tone = shades(r, 1, tones, [1, 1, 1, 1], 0.10, 0.012)[0] * (0.80 + 0.35 * at(wear, px / t.s, py / t.s))[..., None] * (0.86 + 0.28 * nibble)[..., None]
            t.many(np.stack([px, py, z], -1).reshape(1, -1, 3), f, tone.reshape(1, -1, 3), 0.75)
    blades(t, 9000, (0.02, 0.055), [(0.06, 0.11, 0.02), (0.10, 0.15, 0.03)], [1, 1], lambda x, y: low(x, y) + 0.018, (0.4, 1.4), (0.0015, 0.003))
    leaves(t, 17000, (0.006, 0.018), [(0.05, 0.085, 0.016), (0.085, 0.12, 0.024), (0.12, 0.13, 0.035)], [2, 2, 1], low, 0.05, 0.6, 0.5, (0.7, 1), 0.7)
    leaves(t, 46, (0.05, 0.11), [(0.15, 0.09, 0.045), (0.24, 0.15, 0.07)], [1, 1], lambda x, y: x * 0 + 0.085, 0.01, 0.8, 0.1)
    n = 500
    p = t.spread(n)
    stones(t, p, 0.004 + 0.012 * r.random(n) ** 2, tones, [1, 1, 1, 1], low(p[:, 0] / t.s, p[:, 1] / t.s) + 0.03, 1, 0.6, 0.8, 0)
    t.render("paving", -0.02, 0.10)


for make in (grass, litter, trail, gravel, rock, bark, paving):
    if len(ARGS) < 2 or make.__name__ in ARGS[1:]:
        make()
