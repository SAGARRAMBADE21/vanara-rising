"""Sculpting with smooth volumes: pieces are added, pressed in or cut out, and every piece belongs to a bone."""
import bpy, numpy as np, openvdb
from kit import unit, material

V3 = lambda *a: np.array(a, float)
mirror = lambda p: np.array([-p[0], p[1], p[2]], float)


def turn(x=0, y=0, z=0):
    a, b, c = np.radians([x, y, z])
    X = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    Y = np.array([[np.cos(b), 0, np.sin(b)], [0, 1, 0], [-np.sin(b), 0, np.cos(b)]])
    Z = np.array([[np.cos(c), -np.sin(c), 0], [np.sin(c), np.cos(c), 0], [0, 0, 1]])
    return Z @ Y @ X


def along(a, b, up=(0, 1, 0)):
    """Axes of a piece whose z runs from a to b."""
    z = unit(np.subtract(b, a))
    x = unit(np.cross(up, z))
    return np.stack([x, np.cross(z, x), z], 1)


class Clay:
    def __init__(self):
        self.ops = []

    def _put(self, op, both):
        self.ops.append(op)
        if both:
            o = dict(op)
            for k in ("a", "b", "at"):
                if k in o:
                    o[k] = mirror(o[k])
            if "axes" in o:
                m = np.diag([-1.0, 1, 1])
                o["axes"] = m @ o["axes"] @ m
            if o["bone"].endswith(".R"):
                o["bone"] = o["bone"][:-1] + "L"
            self.ops.append(o)

    def cone(self, a, b, ra, rb, bone, k=0.02, both=True, cut=False, squash=None, bulge=0.0):
        """Limb from a to b. squash = (direction, factor) flattens it, bulge thickens its middle."""
        self._put(dict(kind="cone", a=np.array(a, float), b=np.array(b, float), ra=ra, rb=rb, k=k, bone=bone, cut=cut, squash=squash, bulge=bulge), both)

    def blob(self, at, radii, bone, k=0.02, both=True, cut=False, axes=None, power=2.0):
        """Ellipsoid; power above 2 makes it boxier."""
        r = np.broadcast_to(np.array(radii, float), 3)
        self._put(dict(kind="blob", at=np.array(at, float), r=r, k=k, bone=bone, cut=cut, axes=np.eye(3) if axes is None else axes, power=power), both)

    def path(self, points, radii, bone, k=0.01, both=True, cut=False, squash=None):
        for i in range(len(points) - 1):
            self.cone(points[i], points[i + 1], radii[i], radii[i + 1], bone, k, both, cut, squash)

    @staticmethod
    def _box(o):
        if o["kind"] == "cone":
            r = max(o["ra"], o["rb"]) * (1 + abs(o["bulge"])) + 1e-3
            return np.minimum(o["a"], o["b"]) - r, np.maximum(o["a"], o["b"]) + r
        e = np.abs(o["axes"]) @ o["r"]
        return o["at"] - e, o["at"] + e

    @staticmethod
    def _dist(o, x, y, z):
        if o["kind"] == "cone":
            a, d = o["a"], o["b"] - o["a"]
            px, py, pz = x - a[0], y - a[1], z - a[2]
            t = np.clip((px * d[0] + py * d[1] + pz * d[2]) / max(d @ d, 1e-12), 0, 1)
            qx, qy, qz = px - d[0] * t, py - d[1] * t, pz - d[2] * t
            f = 1.0
            if o["squash"] is not None:
                n, f = unit(o["squash"][0]), o["squash"][1]
                s = (qx * n[0] + qy * n[1] + qz * n[2]) * (1 / f - 1)
                qx, qy, qz = qx + s * n[0], qy + s * n[1], qz + s * n[2]
            r = o["ra"] + (o["rb"] - o["ra"]) * t
            if o["bulge"]:
                r = r * (1 + o["bulge"] * np.sin(np.pi * t))
            return (np.sqrt(qx * qx + qy * qy + qz * qz) - r) * min(1.0, (1 + f) / 2)
        A, c, r = o["axes"], o["at"], o["r"]
        px, py, pz = x - c[0], y - c[1], z - c[2]
        u = [(px * A[0, i] + py * A[1, i] + pz * A[2, i]) / r[i] for i in range(3)]
        if o["power"] != 2.0:
            w = o["power"]
            m = (np.abs(u[0]) ** w + np.abs(u[1]) ** w + np.abs(u[2]) ** w) ** (1 / w)
            return (m - 1) * r.min()
        k0 = np.sqrt(u[0] ** 2 + u[1] ** 2 + u[2] ** 2)
        k1 = np.sqrt((u[0] / r[0]) ** 2 + (u[1] / r[1]) ** 2 + (u[2] / r[2]) ** 2)
        return k0 * (k0 - 1) / np.maximum(k1, 1e-6)

    def field(self, lo, hi, voxel, extra=None):
        lo, hi = np.array(lo, float), np.array(hi, float)
        n = np.ceil((hi - lo) / voxel).astype(int)
        ax = [(lo[i] + np.arange(n[i]) * voxel).astype(np.float32) for i in range(3)]
        d = np.full(n, 0.1, np.float32)
        for o in self.ops:
            a, b = self._box(o)
            m = o["k"] + 5 * voxel
            i0 = np.clip(((a - m - lo) / voxel).astype(int), 0, n)
            i1 = np.clip(((b + m - lo) / voxel).astype(int) + 2, 0, n)
            if (i1 <= i0).any():
                continue
            s = tuple(slice(p, q) for p, q in zip(i0, i1))
            e = self._dist(o, ax[0][s[0]][:, None, None], ax[1][s[1]][None, :, None], ax[2][s[2]][None, None, :]).astype(np.float32)
            g, k = d[s], o["k"]
            if o["cut"]:
                e = -e
                h = np.maximum(k - np.abs(g - e), 0) / k
                d[s] = np.maximum(g, e) + h * h * k * 0.25
            else:
                h = np.maximum(k - np.abs(g - e), 0) / k
                d[s] = np.minimum(g, e) - h * h * k * 0.25
        if extra is not None:
            d = extra(d, ax)
        return d, lo

    def weights(self, points, bones, soft=0.012):
        """How much each bone holds each point: by the distance to the pieces of that bone."""
        w = np.zeros((len(points), len(bones)))
        best = np.full((len(points), len(bones)), 1.0)
        for o in self.ops:
            if not o["cut"]:
                j = bones.index(o["bone"])
                best[:, j] = np.minimum(best[:, j], self._dist(o, *points.T))
        w = np.exp(-(best - best.min(1, keepdims=True)) / soft)
        w[w < 0.02] = 0
        top = np.argsort(-w, 1)[:, 4:]
        np.put_along_axis(w, top, 0, 1)
        return w / w.sum(1, keepdims=True)


def mesh(d, lo, voxel, name, smooth=0):
    for _ in range(smooth):
        for axis in range(3):
            d = (np.roll(d, 1, axis) + 2 * d + np.roll(d, -1, axis)) / 4
    d = np.clip(d, -3 * voxel, 3 * voxel).astype(np.float32)
    g = openvdb.FloatGrid(3 * voxel)
    g.copyFromArray(d)
    p, _, q = g.convertToPolygons(isovalue=0.0)
    me = bpy.data.meshes.new(name)
    me.from_pydata((np.asarray(p) * voxel + lo).tolist(), [], np.asarray(q)[:, ::-1].tolist())
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def thin(ob, count, name):
    c = ob.copy()
    c.data = ob.data.copy()
    c.name = c.data.name = name
    bpy.context.scene.collection.objects.link(c)
    pick(c)
    d = c.modifiers.new("thin", "DECIMATE")
    d.ratio = min(count / (2.0 * len(ob.data.polygons)), 1.0)
    bpy.ops.object.modifier_apply(modifier="thin")
    return c


def pick(*obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[-1]


def studio(scene, samples=48, size=(700, 900)):
    """A calm studio for judging: key light, sky fill, grey ground."""
    w = bpy.data.worlds.new("studio")
    scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.42, 0.48, 0.56, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
    for name, energy, rot, colour in (("key", 3.6, (55, 0, 145), (1, 0.93, 0.84)), ("rim", 2.4, (60, 0, -30), (0.75, 0.86, 1))):
        l = bpy.data.objects.new(name, bpy.data.lights.new(name, "SUN"))
        l.data.energy, l.data.color, l.data.angle = energy, colour, 0.15
        l.rotation_euler = np.radians(rot)
        scene.collection.objects.link(l)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.view_settings.view_transform = "AgX"
    return cam


def shoot(cam, path, eye, at, lens=70):
    from mathutils import Vector
    cam.data.lens = lens
    cam.location = eye
    cam.rotation_euler = (Vector(at) - Vector(eye)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
