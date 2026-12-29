"""Shared Blender helpers: mesh building from arrays, GLB export, GPU rendering."""
import bpy, numpy as np
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
GAME = ROOT / "game"
UP = np.array([0.0, 0.0, 1.0])


def unit(v):
    v = np.asarray(v, float)
    return v / (np.linalg.norm(v, axis=-1, keepdims=True) + 1e-9)


def clear():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def use_gpu(samples=16):
    """Cycles on the NVIDIA card through OptiX. Stops if the card is not there."""
    prefs = bpy.context.preferences.addons["cycles"].preferences
    prefs.compute_device_type = "OPTIX"
    prefs.get_devices()
    found = [d for d in prefs.devices if d.type == "OPTIX"]
    assert found, "no OptiX device"
    for d in prefs.devices:
        d.use = d.type == "OPTIX"
    s = bpy.context.scene
    s.render.engine = "CYCLES"
    s.cycles.device = "GPU"
    s.cycles.samples = samples
    s.cycles.use_denoising = False
    print("rendering on", found[0].name)
    return s


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


class Shape:
    """Collects vertices, faces, UVs, normals and colours for each material."""

    def __init__(self):
        self.v, self.f, self.uv, self.n, self.c, self.m, self.count = [], [], [], [], [], [], 0
        self.mats = []

    def add(self, v, f, uv, n, c, mat):
        if mat not in self.mats:
            self.mats.append(mat)
        v = np.asarray(v, float).reshape(-1, 3)
        k = len(v)
        self.v.append(v)
        self.uv.append(np.broadcast_to(uv, (k, 2)))
        self.n.append(np.broadcast_to(n, (k, 3)))
        self.c.append(np.broadcast_to(c, (k, 4)))
        for face in f:
            self.f.append([i + self.count for i in face])
            self.m.append(self.mats.index(mat))
        self.count += k

    def tube(self, pts, radii, sides, mat, repeat=2.0, sway=0.0, flare=None, cap=False, occ=1.0):
        """A tube along the points. flare(angle, height along) can change the radius."""
        pts, radii = np.asarray(pts, float), np.asarray(radii, float)
        n = len(pts)
        tangent = unit(np.gradient(pts, axis=0))
        ref = np.array([1.0, 0, 0]) if abs(tangent[0][0]) < 0.8 else np.array([0, 1.0, 0])
        a = np.linspace(0, 2 * np.pi, sides + 1)
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        sway = np.broadcast_to(sway, n)
        V, U, N, C = [], [], [], []
        for i in range(n):
            x = unit(ref - tangent[i] * (ref @ tangent[i]))
            y = np.cross(tangent[i], x)
            ref = x
            ring = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
            r = radii[i] * (np.ones(sides + 1) if flare is None else flare(a, run[i]))
            V.append(pts[i] + ring * r[:, None])
            N.append(ring)
            U.append(np.stack([a / (2 * np.pi) * repeat, np.full(sides + 1, run[i] / 2.4)], 1))
            C.append(np.tile([sway[i], 0.0, occ, 0.5], (sides + 1, 1)))
        V, N = np.array(V), np.array(N)
        if flare is not None:   # real normals where the trunk has ribs
            dv = np.gradient(V, axis=0)
            du = np.roll(V[:, :-1], -1, 1) - np.roll(V[:, :-1], 1, 1)
            du = np.concatenate([du, du[:, :1]], 1)
            N = unit(np.cross(du, dv))
        w = sides + 1
        F = [[i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j] for i in range(n - 1) for j in range(sides)]
        self.add(V.reshape(-1, 3), F, np.concatenate(U), N.reshape(-1, 3), np.concatenate(C), mat)
        if cap:
            self.add(V[-1][:-1], [list(range(sides))], np.stack([np.cos(a), np.sin(a)], 1)[:-1] * 0.3, tangent[-1], [sway[-1], 0, occ, 0.5], mat)

    def object(self, name):
        me = bpy.data.meshes.new(name)
        V = np.concatenate(self.v)
        me.from_pydata(V.tolist(), [], self.f)
        for m in self.mats:
            me.materials.append(material(m))
        me.polygons.foreach_set("material_index", self.m)
        me.polygons.foreach_set("use_smooth", [True] * len(self.f))
        loops = np.zeros(len(me.loops), int)
        me.loops.foreach_get("vertex_index", loops)
        layer = me.uv_layers.new(name="UVMap")
        layer.data.foreach_set("uv", np.concatenate(self.uv)[loops].ravel())
        col = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        col.data.foreach_set("color", np.concatenate(self.c).ravel())
        me.color_attributes.active_color = col
        me.normals_split_custom_set_from_vertices(unit(np.concatenate(self.n)).tolist())
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def export(path, objects):
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.ops.export_scene.gltf(filepath=str(path), use_selection=True, export_format="GLB", export_yup=True, export_apply=False,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_image_format="NONE", export_animations=False, export_tangents=False)
    print("wrote", path.name, round(path.stat().st_size / 1e6, 2), "MB")
