"""Rock faces: a volume broken along beds and upright joints, worn, then thinned to two levels with baked shade.
blender -b --python cliffs.py -- [picture folder]     front is -Y here, +Z in the game; origin at the middle of the foot."""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *

T0 = time.time()
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


frac = lambda v: v - np.floor(v)
rnd = lambda k, *ids: frac(np.sin(sum(i * c for i, c in zip(ids, (12.9898, 78.233, 37.719))) + k * 4.137) * 43758.5453)
step = lambda a, b, v: (lambda t: t * t * (3 - 2 * t))(np.clip((v - a) / (b - a), 0, 1))


def waves(p, seed, size, rounds=3, fall=0.5):
    r, out = np.random.default_rng(seed), 0
    for o in range(rounds):
        A, b = r.normal(0, 1, (3, 3)) / size * 2.0 ** o, r.random(3) * 6.283
        out = out + np.sin(sum(p[i][..., None] * A[i] for i in range(3)) + b).prod(-1) * fall ** o
    return out


def joints(t, k):
    """Uneven cracks across a direction: number of the piece, place in it (-0.5..0.5), distance to its edge (in pieces)."""
    t = t + 0.32 * np.sin(t * 2.3 + k) + 0.2 * np.sin(t * 5.1 + k * 2.7)
    i = np.floor(t)
    f = t - i
    return i, f - 0.5, np.minimum(f, 1 - f)


def face(p, seed, front, bed, dip):
    """How far the broken front stands out: beds and two sets of upright joints, three sizes of block."""
    x, y, z = p
    out, crack = 0, 0
    size = 1.0
    wx = 0.35 * waves(p, seed + 1, 3.0, 2)
    wz = 0.30 * waves(p, seed + 2, 4.0, 2)
    for level, (stand, keep) in enumerate(((0.62, 1.0), (0.27, 0.62), (0.10, 0.55))):
        k = seed + level * 17
        turn = 0.35 + level * 0.5
        zi, zf, ze = joints((z + x * np.tan(dip) + wz) / (bed * size) + 0.3, k)
        ai, af, ae = joints((x * np.cos(turn) + y * np.sin(turn) + wx + rnd(k + 3, zi) * bed) / (bed * 1.35 * size), k + 5)
        bi, bf, be = joints((-x * np.sin(turn) + y * np.cos(turn) + wx + rnd(k + 4, zi) * bed) / (bed * 1.6 * size), k + 9)
        there = 1.0 if level == 0 else (rnd(k + 11, *parent) < keep) * 1.0
        h = rnd(k + 6, zi, ai, bi) - 0.5
        soft = (rnd(k + 7, zi) - 0.5) * (0.9 if level == 0 else 0.4)      # soft beds lie back, hard ones make ledges
        tilt = zf * (rnd(k + 8, zi, ai, bi) - 0.62) * 0.9 + af * (rnd(k + 10, zi, ai, bi) - 0.5) * 1.1
        out = out + there * (h * 1.3 + soft + tilt) * stand * bed * 0.62
        wide = np.minimum(np.minimum(ze * bed, ae * bed * 1.35), be * bed * 1.6) * size
        crack = crack + there * stand * 0.62 * np.exp(-(wide / (0.05 + 0.05 * (2 - level))) ** 2) * (0.35 + rnd(k + 12, zi, ai))
        parent = (zi, ai, bi)
        size *= 0.37
    return front + out - crack


def make(name, seed, wide, tall, deep, outline, dip, bed, tris):
    import openvdb
    V = 0.075
    lo, hi = np.array([-wide / 2 - 1.2, -deep - 2.4, -1.4]), np.array([wide / 2 + 1.2, 3.4, tall + 1.6])
    n = np.ceil((hi - lo) / V).astype(int)
    p = [a.astype(np.float32) for a in np.meshgrid(*[lo[i] + np.arange(n[i]) * V for i in range(3)], indexing="ij")]
    x, y, z = p
    u, w = x / (wide / 2), z / tall
    front = deep * outline(u, w)
    f = face(p, seed, front, bed, dip) + 0.07 * waves(p, seed + 30, 0.9, 3, 0.55)
    side = np.floor(z / bed * 1.1 + 0.4 * np.sin(x))
    column = np.floor(x / (bed * 0.8) + 0.3 * np.sin(y * 1.3))
    top = tall * (1.0 - 0.34 * np.abs(u) ** 3) + (rnd(seed + 40, column) - 0.6) * bed * 1.1 - 0.16 * y + 0.12 * waves(p, seed + 31, 1.6, 3)
    edge = wide / 2 * (1.0 - 0.22 * np.clip(w, 0, 1) ** 2) + (rnd(seed + 41, side, np.sign(x)) - 0.5) * bed * 1.2 + 0.12 * waves(p, seed + 32, 1.6, 3)
    back = 1.1 + 1.6 * np.clip(front / deep, 0, 1) * (1 - 0.4 * np.clip(w, 0, 1)) + 0.25 * waves(p, seed + 33, 2.4, 3)
    d = np.maximum.reduce([-(y + f), y - back, z - top, np.abs(x) - edge]) * 0.7
    for axis in range(3):      # worn edges
        d = (np.roll(d, 1, axis) + 2 * d + np.roll(d, -1, axis)) / 4
    d = np.clip(d, -3 * V, 3 * V).astype(np.float32)
    d[0], d[-1], d[:, 0], d[:, -1], d[:, :, 0], d[:, :, -1] = (3 * V,) * 6
    grid = openvdb.FloatGrid(3 * V)
    grid.copyFromArray(d)
    q, _, quads = grid.convertToPolygons(isovalue=0.0)
    me = bpy.data.meshes.new(name)
    me.from_pydata((np.asarray(q) * V + lo).tolist(), [], np.asarray(quads)[:, ::-1].tolist())
    me.update()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.faces.ensure_lookup_table()      # crumbs that hang in the air go away
    seen, groups = set(), []
    for start in bm.verts:
        if start in seen:
            continue
        group, todo = [], [start]
        seen.add(start)
        while todo:
            v = todo.pop()
            group.append(v)
            for e in v.link_edges:
                o = e.other_vert(v)
                if o not in seen:
                    seen.add(o)
                    todo.append(o)
        groups.append(group)
    groups.sort(key=len)
    bmesh.ops.delete(bm, geom=[v for g in groups[:-1] for v in g], context="VERTS")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    out = []
    for lod, count in enumerate(tris):
        c = ob.copy()
        c.data = ob.data.copy()
        c.name = f"{name}_{lod}"
        bpy.context.scene.collection.objects.link(c)
        bpy.ops.object.select_all(action="DESELECT")
        c.select_set(True)
        bpy.context.view_layer.objects.active = c
        d = c.modifiers.new("thin", "DECIMATE")
        d.ratio = count / (2.0 * len(ob.data.polygons))
        bpy.ops.object.modifier_apply(modifier="thin")
        back = [q.index for q in c.data.polygons if q.center.z < -1.2]    # never seen
        import bmesh
        bm = bmesh.new()
        bm.from_mesh(c.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[bm.faces[i] for i in back], context="FACES")
        bmesh.ops.triangulate(bm, faces=bm.faces)
        bm.to_mesh(c.data)
        bm.free()
        c.data.validate()
        bpy.ops.object.shade_smooth_by_angle(angle=np.radians(38))
        c.data.materials.clear()
        c.data.materials.append(material("rock"))
        c.data.uv_layers.new(name="UVMap")
        a = c.data.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        c.data.color_attributes.active_color = a
        out.append(c)
    bpy.data.objects.remove(ob)
    return out


hump = lambda x, z, s=1.0: np.clip(1.15 - np.abs(x) ** 3 * 0.75 - np.clip(z, 0, 1) ** 4 * 0.5, 0.05, 1.2) * s
SHAPES = {
    "cliff_a": dict(seed=3, wide=14, tall=10, deep=2.2, dip=0.10, bed=2.3, tris=(20000, 3200), outline=lambda x, z: hump(x, z) * (0.85 + 0.3 * np.sin(x * 4 + 1) * np.cos(z * 4))),
    "cliff_b": dict(seed=8, wide=7.5, tall=14, deep=2.8, dip=-0.16, bed=2.6, tris=(19000, 3000), outline=lambda x, z: hump(x * 0.95, z) * (1.0 - 0.4 * z + 0.2 * np.sin(z * 9))),
    "cliff_c": dict(seed=14, wide=16, tall=6, deep=2.6, dip=0.05, bed=1.7, tris=(19000, 3000), outline=lambda x, z: hump(x, z) * (0.6 + 0.5 * np.clip(z, 0, 1) + 0.15 * np.sin(x * 7))),
    "cliff_d": dict(seed=21, wide=10, tall=7, deep=3.0, dip=0.26, bed=1.9, tris=(16000, 2600), outline=lambda x, z: np.clip(1.2 - np.abs(x * 1.05) ** 2 * 0.8 - np.clip(z, 0, 1) * (0.7 + 0.4 * x), 0.05, 1.2)),
}

clear()
scene = use_gpu(48)
scene.world = bpy.data.worlds.new("w")
scene.world.light_settings.distance = 2.2
done = {}
for name, s in SHAPES.items():
    done[name] = make(name, **s)
    print(name, [len(o.data.polygons) for o in done[name]], round(time.time() - T0, 1), "s", flush=True)
every = [o for v in done.values() for o in v]
for o in every:
    o.hide_render = True
for o in every:
    o.hide_render = False
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    m = o.data.materials[0]
    m.use_nodes = True
    bpy.ops.object.bake(type="AO", target="VERTEX_COLORS")
    a = o.data.color_attributes["Color"]
    c = np.empty(len(a.data) * 4, np.float32)
    a.data.foreach_get("color", c)
    c = c.reshape(-1, 4)
    k = np.clip(c[:, 0], 0, 1) ** 0.8
    a.data.foreach_set("color", np.stack([k * 0, k * 0, k, k * 0 + 0.5], 1).astype(np.float32).ravel())
    o.hide_render = True
print("shade baked", round(time.time() - T0, 1), "s")
export(GAME / "models/nature/cliffs.glb", every)

if ARGS:
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.rotation_euler = 4, (0.9, 0.25, -0.7)
    scene.collection.objects.link(sun)
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.6, 0.75, 1)
    scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    scene.render.resolution_x, scene.render.resolution_y = 700, 500
    scene.cycles.samples = 24
    from mathutils import Vector
    for o in every[::2]:
        o.hide_render = False
        o.data.materials[0].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.36, 0.31, 0.26, 1)
        cam.location = (11, -25, 9)
        cam.rotation_euler = (Vector((0, 0, SHAPES[o.name[:-2]]["tall"] * 0.45)) - cam.location).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(Path(ARGS[0]) / f"{o.name}.png")
        bpy.ops.render.render(write_still=True)
        o.hide_render = True
print("done", round(time.time() - T0, 1), "s")
