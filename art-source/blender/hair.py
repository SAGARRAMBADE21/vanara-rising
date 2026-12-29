"""Hair: locks that grow from the skin, bend with gravity and lie on the body, then become curved ribbons."""
import bpy, numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from kit import unit

STRIPS = 8


class Skin:
    """The body as a surface that hair grows from and rests on."""

    def __init__(self, v, faces):
        self.v = v
        self.tris = np.array([t for f in faces for t in ([f[0], f[1], f[2]], [f[0], f[2], f[3]]) ] if len(faces[0]) == 4 else faces)
        self.tree = BVHTree.FromPolygons(v.tolist(), [tuple(f) for f in faces])

    def near(self, p):
        at, n, _, d = self.tree.find_nearest(Vector(p))
        at, n = np.array(at), np.array(n)
        return at, n, (p - at) @ n

    def roots(self, mask, spacing, rng):
        """Evenly spread points on the skin where mask (0..1 per vertex) is high. Returns points, normals, mask values."""
        t = self.tris
        a, b, c = self.v[t[:, 0]], self.v[t[:, 1]], self.v[t[:, 2]]
        cr = np.cross(b - a, c - a)
        area = np.linalg.norm(cr, axis=1) / 2
        m = mask[t].mean(1)
        p = area * m
        want = int(area[m > 0.02].sum() / spacing ** 2 * 6) + 8
        i = rng.choice(len(t), want, p=p / p.sum())
        r1, r2 = np.sqrt(rng.random(want)), rng.random(want)
        w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
        pts = (self.v[t[i]] * w[..., None]).sum(1)
        val = (mask[t[i]] * w).sum(1)
        keep, cells = [], {}
        for k in range(want):
            key = tuple((pts[k] / spacing).astype(int))
            ok = True
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for dz in (-1, 0, 1):
                        for j in cells.get((key[0] + dx, key[1] + dy, key[2] + dz), ()):
                            if ((pts[j] - pts[k]) ** 2).sum() < spacing ** 2:
                                ok = False
            if ok:
                keep.append(k)
                cells.setdefault(key, []).append(k)
        n = unit(cr)[i]
        return pts[keep], n[keep], val[keep]


def grow(skin, p, n, way, length, steps, stiff, gravity, clear, wave, rng, pull=(0, 0, -1)):
    """One lock from the point p. `way` is the direction it is combed, `clear` how far above the skin it lies."""
    pts, d = [p], unit(way)
    step = length / steps
    pull = np.array(pull, float)
    phase, side = rng.random(3) * 6.28, unit(np.cross(d, n))
    f = rng.uniform(7, 12)
    for i in range(steps):
        t = i / steps
        d = unit(d * stiff + pull * gravity * step * 10 * (0.4 + t))
        s = side * np.sin(f * t + phase[0]) + n * 0.5 * np.sin(f * 1.3 * t + phase[1])
        q = pts[-1] + unit(d + s * wave * (0.25 + t)) * step
        at, m, h = skin.near(q)
        want = clear * min(1.0, (i + 1) / 2.5)
        if h < want:
            q = at + m * want
            d = unit(d - m * min(0.0, d @ m))
        pts.append(q)
    return np.array(pts)


class Ribbons:
    def __init__(self):
        self.v, self.n, self.uv, self.f, self.c, self.root, self.count = [], [], [], [], [], [], 0

    def add(self, pts, width, out, strip, tone, taper=0.55, twist=0.0, bow=0.35, root=None):
        """A ribbon of three rows of points, bowed like a real lock. `out` is the direction away from the body."""
        k = len(pts)
        t = np.linspace(0, 1, k)
        tan = unit(np.gradient(pts, axis=0))
        out = np.broadcast_to(out, pts.shape)
        side = unit(np.cross(tan, out))
        if twist:
            a = (twist * t)[:, None]
            side = unit(side * np.cos(a) + np.cross(tan, side) * np.sin(a))
        nor = unit(np.cross(side, tan))
        nor *= np.sign((nor * out).sum(1, keepdims=True) + 1e-9)
        w = width * 0.5 * (0.55 + 0.45 * np.minimum(1, t * 6)) * (1 - (1 - taper) * t ** 1.6)
        u0, u1 = strip / STRIPS + 0.002, (strip + 1) / STRIPS - 0.002
        for j, x in enumerate((-1, 0, 1)):
            self.v.append(pts + side * (x * w)[:, None] - nor * (abs(x) * bow * w)[:, None])
            self.n.append(unit(nor + side * x * 0.75))
            self.uv.append(np.stack([np.full(k, u0 + (u1 - u0) * j / 2), 1 - t * 0.995], 1))
            self.c.append(np.stack([t, np.full(k, tone), np.ones(k), np.ones(k)], 1))
        b = self.count
        for j in range(2):
            for i in range(k - 1):
                self.f.append((b + j * k + i, b + (j + 1) * k + i, b + (j + 1) * k + i + 1, b + j * k + i + 1))
        self.root.append(np.repeat((pts[0] if root is None else root)[None], 3 * k, 0))
        self.count += 3 * k

    def object(self, name, mat):
        me = bpy.data.meshes.new(name)
        me.from_pydata(np.concatenate(self.v).tolist(), [], self.f)
        me.materials.append(mat)
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        loops = np.zeros(len(me.loops), int)
        me.loops.foreach_get("vertex_index", loops)
        me.uv_layers.new(name="UVMap").data.foreach_set("uv", np.concatenate(self.uv)[loops].ravel())
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        col.data.foreach_set("color", np.concatenate(self.c).ravel())
        me.normals_split_custom_set_from_vertices(np.concatenate(self.n).tolist())
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob
