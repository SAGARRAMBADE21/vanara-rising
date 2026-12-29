"""Builds branchlets from scanned leaves and takes their pictures for the leaf atlas.
blender -b --python twigs.py -- <folder with the scans> [names...]
Needs scans/cache/cut_*.png (pack_leaves.py cut). Writes scans/cache/twig_<name>.npz: colour with cover, normal x, y and how much light goes through."""
import sys, time, json
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *

ARGS = sys.argv[sys.argv.index("--") + 1:]
SRC, ONLY = Path(ARGS[0]).resolve(), ARGS[1:]
CACHE = Path(__file__).parents[1] / "scans/cache"
CUT = json.loads((CACHE / "cut.json").read_text())
SETS = list(CUT["sets"])
UNIT = 512
T0 = time.time()


class Twig:
    """Flat on the ground, foot at 0,0, growing along y; the eye looks down from above."""

    def __init__(self, seed):
        self.s, self.r = Shape(), np.random.default_rng(seed)

    def stem(self, pts, r0, r1, green=0.3):
        n = len(pts)
        self.s.tube(pts, np.linspace(r0, r1, n), 6, "stem")
        self.s.c[-1] = np.tile([green, 0.5, 0.5, 1.0], (len(self.s.v[-1]), 1))

    def curve(self, at, turn, long, bend=0.0, lift=0.0, n=8, wave=0.05, z=0.0):
        """Points of a stem; turn is the angle from y to the right."""
        pts, a = [np.array([*at[:2], at[2] if len(at) > 2 else z], float)], turn
        for i in range(n):
            a += bend / n + self.r.normal(0, wave)
            pts.append(pts[-1] + np.array([np.sin(a), np.cos(a), lift * (1 - 2 * i / n)]) * long / n)
        return np.array(pts)

    def leaf(self, kind, at, turn, long, tilt=0.0, roll=0.0, droop=0.35, fold=0.18, wide=1.0, pick=None, tone=None, rows=7):
        r, cells = self.r, CUT["sets"][kind]
        pick = r.integers(len(cells)) if pick is None else pick[r.integers(len(pick))]
        e, row = cells[pick], SETS.index(kind)
        out = np.array([np.sin(turn), np.cos(turn), 0.0])
        side = np.array([out[1], -out[0], 0.0])
        side = side * np.cos(roll) + UP * np.sin(roll)
        t, x = np.linspace(0, 1, rows), np.linspace(0, 1, 5)
        a = tilt - droop * t
        step = 1 / (rows - 1)
        fwd = np.concatenate([[0], np.cumsum((np.cos(a[1:]) + np.cos(a[:-1])) / 2 * step)])
        high = np.concatenate([[0], np.cumsum((np.sin(a[1:]) + np.sin(a[:-1])) / 2 * step)])
        V, U = [], []
        for j in range(rows):
            for q in x:
                across = (q - e["foot"]) * e["w"] * 320 / (e["h"] * 640) * wide
                V.append(np.asarray(at) + (out * fwd[j] + UP * high[j] + side * across + np.cross(side, out) * abs(across) * fold) * long)
                u, v = 0.5 + (q - 0.5) * e["w"], 4 / 640 + t[j] * e["h"]
                U.append([(pick + u) / CUT["columns"], 1 - (row + 1 - v) / CUT["rows"]])
        F = [[j * 5 + k, j * 5 + k + 1, (j + 1) * 5 + k + 1, (j + 1) * 5 + k] for j in range(rows - 1) for k in range(4)]
        G = np.array(V).reshape(rows, 5, 3)
        n = unit(np.cross(np.gradient(G, axis=1), np.gradient(G, axis=0))).reshape(-1, 3)
        n *= np.sign(n[:, 2:3].mean() + 1e-9)
        self.s.add(V, F, np.array(U), n, [r.uniform(0.0, 1.0) if tone is None else tone, 0, 0, 1], "cut")

    def leaves(self, pts, kind, long, gap, angle=0.9, start=0.12, tip=True, spread=0.18, tilt=(-0.1, 0.45), shrink=0.35, both=False, **kw):
        """Leaves by turns left and right along a stem, one more at the tip."""
        r = self.r
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        side = 1 if r.random() < 0.5 else -1
        way = lambda s: (lambda d: np.arctan2(d[0], d[1]))(self.at(pts, min(s + 0.02, 1)) - self.at(pts, max(s - 0.02, 0)))
        s = start
        while s < 0.97:
            for k in ((1, -1) if both else (1,)):
                size = long * (1 - shrink * s ** 2) * r.uniform(0.8, 1.12)
                a = way(s) + side * k * (angle * (1 - 0.35 * s) + r.normal(0, spread))
                self.leaf(kind, self.at(pts, s) + UP * r.uniform(0, 0.012), a, size, r.uniform(*tilt), r.normal(0, 0.35), **kw)
            side = -side
            s += gap / run[-1] * r.uniform(0.75, 1.25)
        if tip:
            self.leaf(kind, pts[-1], way(1.0) + r.normal(0, 0.12), long * (1 - shrink) * r.uniform(0.95, 1.2), r.uniform(0, 0.3), r.normal(0, 0.2), **kw)

    @staticmethod
    def at(pts, s):
        n = len(pts) - 1
        return np.array([np.interp(s * n, range(n + 1), pts[:, k]) for k in range(3)])


def branched(seed, kind, long, leaf, gap, arms, angle=1.0, arm=0.70, thick=0.007, **kw):
    t = Twig(seed)
    main = t.curve((0, 0), t.r.normal(0, 0.05), long, t.r.normal(0, 0.15), 0.05)
    t.stem(main, thick, thick * 0.35)
    t.leaves(main, kind, leaf, gap, start=0.16, **kw)
    side = 1
    for i in range(arms):
        s = 0.04 + 0.74 * (i + t.r.random() * 0.4) / arms
        a = side * (angle + t.r.normal(0, 0.10)) * (1 - 0.3 * s)
        q = t.curve(t.at(main, s), a, long * arm * (1 - 0.55 * s) * t.r.uniform(0.85, 1.1), -side * 0.35, t.r.uniform(-0.25, 0.25))
        t.stem(q, thick * 0.6, thick * 0.25, 0.6)
        t.leaves(q, kind, leaf * 0.95, gap, start=0.14, **kw)
        side = -side
    return t


def rosettes(seed, kind, long, leaf, arms, count=8, thick=0.011, **kw):
    """Thick twigs with the leaves in whorls at their ends."""
    t = Twig(seed)
    main = t.curve((0, 0), 0, long * 0.62, t.r.normal(0, 0.2), 0.05)
    ends = [main]
    side = 1
    for i in range(arms):
        s = 0.05 + 0.75 * i / arms
        ends.append(t.curve(t.at(main, s), side * t.r.uniform(0.85, 1.2), long * (0.52 - 0.30 * s), -side * 0.5, t.r.uniform(-0.2, 0.2)))
        side = -side
    for k, q in enumerate(ends):
        t.stem(q, thick * (1 if k == 0 else 0.7), thick * 0.45, 0.2)
        d = q[-1] - q[-2]
        way = np.arctan2(d[0], d[1])
        for i in range(count):
            a = way + (i * 2.39996 + 0.4) % (2 * np.pi) - np.pi
            back = abs((a - way + np.pi) % (2 * np.pi) - np.pi) / np.pi
            t.leaf(kind, t.at(q, 1 - 0.16 * back - 0.02 * t.r.random()) + UP * 0.02 * i / count, a, leaf * t.r.uniform(0.72, 1.1) * (1 - 0.3 * back), t.r.uniform(-0.1, 0.4), t.r.normal(0, 0.3), **kw)
        for i in range(3):
            t.leaf(kind, t.at(q, 0.35 + 0.16 * i), way + (1 if i % 2 else -1) * t.r.uniform(0.7, 1.1), leaf * t.r.uniform(0.6, 0.9), 0.1, t.r.normal(0, 0.3), **kw)
    return t


def feathers(seed, count, long, leaf):
    """Jacaranda: big feathered leaves around the end of a branch."""
    t = Twig(seed)
    main = t.curve((0, 0), 0, long * 0.26, 0.1, 0.0)
    t.stem(main, 0.012, 0.007, 0.1)
    for i in range(count):
        k = i / (count - 1) * 2 - 1
        t.leaf("jac", t.at(main, 1 - 0.75 * abs(k)) + UP * 0.01 * i, k * 1.25 + t.r.normal(0, 0.08), leaf * (1 - 0.18 * abs(k)) * t.r.uniform(0.9, 1.1), t.r.uniform(0, 0.3), t.r.normal(0, 0.25), 0.5, 0.10, pick=[0, 0, 2], rows=9)
    return t


def frond(seed, kind, long, pairs, leaf, angle, shape, pick=None, thick=0.006, wide=1.0, **kw):
    """One stalk with leaflets on both sides: palm and fern."""
    t = Twig(seed)
    main = t.curve((0, 0), 0, long, 0.0, 0.0, wave=0.01, n=12)
    t.stem(main, thick, thick * 0.2, 0.8)
    for i in range(pairs):
        s = 0.06 + 0.92 * i / (pairs - 1)
        for side in (1, -1):
            t.leaf(kind, t.at(main, s) + UP * 0.002 * i, side * (angle * (1 - 0.55 * s) + t.r.normal(0, 0.05)), leaf * shape(s) * t.r.uniform(0.9, 1.08), t.r.uniform(-0.05, 0.2), side * -0.35 + t.r.normal(0, 0.15), 0.25, 0.1, wide, pick, **kw)
    t.leaf(kind, main[-1], 0, leaf * shape(1) * 1.1, 0, 0, 0.1, 0.1, wide, pick)
    return t


def hanging(seed, long, leaf, gap, strands, width, kind="ivy", **kw):
    t = Twig(seed)
    for i in range(strands):
        x = (i - (strands - 1) / 2) / max(strands, 1) * width
        q = t.curve((x, 0), 0, long * t.r.uniform(0.72, 0.98), t.r.normal(0, 0.2), 0.0, n=12, wave=0.09)
        t.stem(q, 0.005, 0.002, 0.4)
        t.leaves(q, kind, leaf, gap, angle=1.25, start=0.02, spread=0.5, shrink=0.45, **kw)
    return t


def mat_of_ivy(seed, size, leaf, count, kind="ivy"):
    t = Twig(seed)
    for i in range(count):
        a, d = i * 2.39996, size * np.sqrt((count - 1 - i) / count) * 0.38
        t.leaf(kind, [np.sin(a) * d, size / 2 + np.cos(a) * d, 0.004 * i], a + t.r.normal(0, 0.8), leaf * t.r.uniform(0.65, 1.15), t.r.uniform(0, 0.4), t.r.normal(0, 0.3))
    return t


def single(seed, kind, pick):
    t = Twig(seed)
    t.leaf(kind, [0, 0, 0], 0, 0.5, 0, 0, 0.1, 0.12, pick=[pick], tone=0.5, rows=12)
    return t


def fir(seed, arms, long):
    """Copies of the scanned saplings laid out as one flat bough."""
    if not any(o.name.startswith("fir_sapling") for o in bpy.data.objects):
        bpy.ops.import_scene.gltf(filepath=str(SRC / "models/fir_sapling/fir_sapling.gltf"))
    source = sorted((o for o in bpy.data.objects if o.name.startswith("fir_sapling") and o.type == "MESH" and o.users_collection), key=lambda o: o.name)[:3]
    r, out = np.random.default_rng(seed), []
    from mathutils import Matrix

    def put(k, at, turn, size):
        o = bpy.data.objects.new(f"bough_{seed}", source[k].data)
        bpy.context.scene.collection.objects.link(o)
        lay = Matrix.Translation((*at, 0.0)) @ Matrix.Rotation(-turn, 4, "Z") @ Matrix.Diagonal((size * 0.75, size, size * 0.35, 1)) @ Matrix.Rotation(-np.pi / 2, 4, "X") @ Matrix.Rotation(r.random() * 6.28, 4, "Z")
        o.matrix_world = lay
        out.append(o)
    put(0, (0, 0), 0, long / 1.29)
    for i in range(arms):
        s, side = 0.08 + 0.68 * i / arms, 1 if i % 2 else -1
        put(int(r.integers(3)), (0, s * long), side * (1.0 - 0.35 * s), long * (0.62 - 0.44 * s) / 0.95 * r.uniform(0.85, 1.05))
    for o in source:
        o.hide_render = True
    return out


swell = lambda s: np.sin(np.clip(0.10 + 0.86 * s, 0, 1) * np.pi) ** 0.6
# name: size in the atlas (512 px each), what it is
CELLS = {
    "sal_a": (2, 2, lambda: branched(1, "sal", 0.80, 0.17, 0.050, 8)),
    "sal_b": (2, 2, lambda: branched(2, "sal", 0.74, 0.19, 0.056, 7, angle=1.1)),
    "heart_a": (2, 2, lambda: branched(3, "heart", 0.80, 0.20, 0.044, 8, tilt=(-0.3, 0.3), droop=0.7)),
    "heart_b": (2, 2, lambda: branched(4, "peepal", 0.74, 0.21, 0.052, 7, tilt=(-0.3, 0.3), droop=0.7)),
    "fig_a": (2, 2, lambda: rosettes(5, "fig", 0.86, 0.20, 7, pick=[1, 2, 3, 5, 1, 2, 5, 0])),
    "fig_b": (2, 2, lambda: rosettes(6, "fig", 0.80, 0.21, 6, 9, pick=[1, 2, 3, 5, 1, 2, 5, 4])),
    "jac_a": (2, 2, lambda: feathers(7, 7, 0.95, 0.60)),
    "fir_a": (2, 2, lambda: fir(8, 18, 0.97)),
    "fir_b": (2, 2, lambda: fir(9, 21, 0.95)),
    "hazel": (2, 2, lambda: branched(10, "hazel", 0.46, 0.125, 0.038, 7, pick=[1, 1, 2])),
    "light": (2, 2, lambda: branched(11, "light", 0.46, 0.100, 0.028, 8)),
    "red": (2, 2, lambda: branched(12, "dry", 0.46, 0.105, 0.029, 8, pick=[0, 1, 2, 3, 0, 2])),
    "ivy_long": (1, 4, lambda: hanging(13, 1.30, 0.085, 0.034, 3, 0.16)),
    "ivy_mat": (2, 2, lambda: mat_of_ivy(14, 0.58, 0.115, 90)),
    "palm": (1, 2, lambda: frond(15, "blade", 2.10, 58, 0.44, 1.05, swell, [0, 2, 3, 5], 0.014, 1.7)),
    "fern": (1, 2, lambda: frond(16, "lance", 0.55, 26, 0.165, 1.35, lambda s: (1 - s) ** 0.75 * min(1, 0.55 + 4 * s) + 0.10, [0, 2, 3], 0.004, 0.75)),
    "taro": (1, 1, lambda: single(17, "peepal", 1)),
    "blade": (1, 1, lambda: single(18, "blade", 3)),
}


PICTURES = {}


def shade(name, part):
    """Every material only gives out what the picture needs: colour, or normal, or light through."""
    m = bpy.data.materials[name]
    m.use_nodes = True
    t = m.node_tree
    pics = [n.image.name for n in t.nodes if n.type == "TEX_IMAGE" and n.image]
    keep = PICTURES.setdefault(name, {("normal" if "nor" in k else "colour" if "diff" in k else "arm"): k for k in pics})
    t.nodes.clear()

    def new(kind, **kw):
        n = t.nodes.new(kind)
        for a, b in kw.items():
            setattr(n, a, b)
        return n
    link = t.links.new
    out, emit, geo = new("ShaderNodeOutputMaterial"), new("ShaderNodeEmission"), new("ShaderNodeNewGeometry")
    tint = new("ShaderNodeVertexColor", layer_name="Color")
    sep = new("ShaderNodeSeparateColor")
    link(tint.outputs[0], sep.inputs[0])
    tex = det = None
    if name == "cut":
        tex, det = new("ShaderNodeTexImage", image=picture("cut_colour.png", "sRGB")), new("ShaderNodeTexImage", image=picture("cut_detail.png", "Non-Color"))
    elif keep:
        tex, det = new("ShaderNodeTexImage", image=bpy.data.images[keep["colour"]]), new("ShaderNodeTexImage", image=bpy.data.images[keep["normal"]])
        det.image.colorspace_settings.name = "Non-Color"

    if part == "colour":
        occ = new("ShaderNodeAmbientOcclusion", samples=8)
        occ.inputs["Distance"].default_value = 0.07
        dark = new("ShaderNodeMapRange")
        dark.inputs[3].default_value, dark.inputs[4].default_value = 0.38, 1.0
        link(occ.outputs["AO"], dark.inputs[0])
        mul = new("ShaderNodeVectorMath", operation="SCALE")
        link(dark.outputs[0], mul.inputs["Scale"])
        link(mul.outputs[0], emit.inputs[0])
        if tex and name == "cut":     # each leaf a little different; the underside is paler
            hue = new("ShaderNodeHueSaturation")
            a, b, c = (new("ShaderNodeMapRange") for _ in range(3))
            a.inputs[3].default_value, a.inputs[4].default_value = 0.485, 0.515
            b.inputs[3].default_value, b.inputs[4].default_value = 0.72, 1.25
            c.inputs[3].default_value, c.inputs[4].default_value = 1.0, 0.72
            link(sep.outputs[0], a.inputs[0]), link(sep.outputs[0], b.inputs[0]), link(geo.outputs["Backfacing"], c.inputs[0])
            link(a.outputs[0], hue.inputs["Hue"]), link(b.outputs[0], hue.inputs["Value"]), link(c.outputs[0], hue.inputs["Saturation"])
            link(tex.outputs[0], hue.inputs["Color"])
            link(hue.outputs[0], mul.inputs[0])
        elif tex:
            link(tex.outputs[0], mul.inputs[0])
        else:
            mix = new("ShaderNodeMix", data_type="RGBA")
            mix.inputs[6].default_value, mix.inputs[7].default_value = (0.085, 0.060, 0.040, 1), (0.10, 0.12, 0.035, 1)
            link(sep.outputs[0], mix.inputs[0])
            link(mix.outputs[2], mul.inputs[0])
    else:
        join, half = new("ShaderNodeCombineXYZ"), new("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        half.inputs[1].default_value, half.inputs[2].default_value = (0.5, 0.5, 0.0), (0.5, 0.5, 0.0)
        split = new("ShaderNodeSeparateXYZ")
        if det:
            if name == "cut":
                two, three = new("ShaderNodeSeparateColor"), new("ShaderNodeCombineColor")
                link(det.outputs[0], two.inputs[0]), link(two.outputs[0], three.inputs[0]), link(two.outputs[1], three.inputs[1])
                three.inputs[2].default_value = 0.93
            bump = new("ShaderNodeNormalMap")
            link((three if name == "cut" else det).outputs[0], bump.inputs["Color"])
            link(bump.outputs[0], half.inputs[0])
        else:
            link(geo.outputs["Normal"], half.inputs[0])
        link(half.outputs[0], split.inputs[0])
        link(split.outputs[0], join.inputs[0]), link(split.outputs[1], join.inputs[1])
        if name == "cut":
            link(two.outputs[2], join.inputs[2])
        else:
            join.inputs[2].default_value = 0.05 if name == "stem" or "branch" in name else 0.55
        link(join.outputs[0], emit.inputs[0])
    if name == "cut":
        gone, mix, sharp = new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader"), new("ShaderNodeMath", operation="GREATER_THAN")
        sharp.inputs[1].default_value = 0.5
        link(tex.outputs[1], sharp.inputs[0]), link(sharp.outputs[0], mix.inputs[0])
        link(gone.outputs[0], mix.inputs[1]), link(emit.outputs[0], mix.inputs[2]), link(mix.outputs[0], out.inputs[0])
    else:
        link(emit.outputs[0], out.inputs[0])


def picture(name, space):
    im = bpy.data.images.load(str(CACHE / name), check_existing=True)
    im.colorspace_settings.name = space
    im.alpha_mode = "CHANNEL_PACKED"
    return im


clear()
scene = use_gpu(32)
scene.render.film_transparent = True
scene.render.filter_size = 1.1
scene.cycles.transparent_max_bounces = 48
scene.cycles.max_bounces = 0
scene.view_settings.view_transform = "Raw"
scene.render.image_settings.file_format = "OPEN_EXR"
scene.render.image_settings.color_mode = "RGBA"
scene.world = bpy.data.worlds.new("w")
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
cam.data.type, cam.data.clip_end = "ORTHO", 50
scene.collection.objects.link(cam)
scene.camera = cam
for name, (w, h, make) in CELLS.items():
    if ONLY and name not in ONLY:
        continue
    t = make()
    group = t if isinstance(t, list) else [t.s.object(name)]
    scene.render.resolution_x, scene.render.resolution_y = w * UNIT, h * UNIT
    bpy.context.view_layer.update()
    P = []
    for o in group:
        v = np.empty(len(o.data.vertices) * 3, np.float32)
        o.data.vertices.foreach_get("co", v)
        M = np.array(o.matrix_world)
        P.append(v.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3])
    P = np.concatenate(P)
    low, high = P.min(0) - 0.004, P.max(0) + 0.004     # the foot stays on the lower edge
    across = max(high[0] - low[0], high[1] * w / h)
    tall, middle = across * h / w, (low[0] + high[0]) / 2
    cam.data.ortho_scale = max(across, tall)
    cam.location = (middle, tall / 2, 10)
    got = {}
    for part in ("colour", "detail"):
        for m in {m.name for o in group for m in o.data.materials}:
            shade(m, part)
        scene.render.filepath = str(CACHE / "shot.exr")
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(str(CACHE / "shot.exr"))
        im.colorspace_settings.name = "Non-Color"
        a = np.empty(w * h * UNIT * UNIT * 4, np.float32)
        im.pixels.foreach_get(a)
        got[part] = a.reshape(h * UNIT, w * UNIT, 4)[::-1].astype(np.float16)
        bpy.data.images.remove(im)
    np.savez(CACHE / f"twig_{name}.npz", **got, metres=np.array([across, tall]), foot=0.5 - middle / across)
    for o in group:
        bpy.data.objects.remove(o)
    print(f"{name:9s} cover {got['colour'][..., 3].mean():.2f}  {time.time() - T0:.1f}s")
(CACHE / "shot.exr").unlink(missing_ok=True)
