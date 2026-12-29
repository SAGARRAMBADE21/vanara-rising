"""The small plants from scanned leaves, the lotus, the fallen log and the stones.
blender -b --python plants.py [-- --look folder]
Vertex colours as in trees.py."""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *
from trees import Tree, LEAVES, BROWN, FURROWED, noise

T0 = time.time()


def cell(kind, a, b):
    x0, y0, x1, y1 = LEAVES[kind]["box"]
    return np.stack([x0 + (x1 - x0) * (0.012 + np.asarray(a) * 0.976), y0 + (y1 - y0) * (0.012 + np.asarray(b) * 0.976)], -1)


def bush(seed, names, high, wide, stems, per, size, lean=0.5):
    """Several stems from one root, bent outward, with twigs from low down to the tips."""
    t = Tree(seed, BROWN)
    r = t.r
    for i in range(stems):
        a = i * 2.39996 + r.normal(0, 0.3)
        far = np.sqrt((i + 0.5) / stems)
        out = np.array([np.cos(a), np.sin(a), 0])
        k = np.linspace(0, 1, 6)
        top = high * (1.08 - 0.45 * far ** 2) * r.uniform(0.82, 1.1)
        line = out * 0.06 + out * (far * wide * k ** (1 + lean))[:, None] + UP * (top * k ** 0.85)[:, None] + np.cumsum(r.normal(0, 0.035, (6, 3)) * high, 0) * [1, 1, 0.3] - UP * 0.08
        t.stem(line, 0.020 * high * (1.15 - 0.85 * k), 1, 0.10 + 0.55 * k, 4)
        for j in range(per):
            s = 0.16 + 0.80 * (j + r.random()) / per
            q = np.array([np.interp(s * 5, range(6), line[:, c]) for c in range(3)])
            turn = j * 2.39996 + r.random()
            go = np.array([np.cos(turn), np.sin(turn), 0]) * 0.8 + out * 0.45 * far + UP * r.uniform(0.15, 0.75)
            t.twig(q, go, names[r.integers(len(names))], size * r.uniform(0.75, 1.2) * (1.1 - 0.25 * s), 0.15 + 0.5 * s, droop=0.45)
        t.twig(line[-2], line[-1] - line[-2] + out * 0.2, names[r.integers(len(names))], size * r.uniform(0.9, 1.15), 0.6, droop=0.3)
    return t


def leaf_strip(s, name, pts, wide, fold, sway, tint, glow=(0.5, 1.0), cols=2, faces_up=True):
    """One big leaf or frond along the points."""
    n = len(pts)
    go = unit(np.gradient(pts, axis=0))
    side = unit(np.cross(go, UP + 1e-3))
    up = np.cross(side, go)
    b, X = np.linspace(0, 1, n), np.linspace(-0.5, 0.5, cols + 1)
    V, U, N, C = [], [], [], []
    for j in range(n):
        for x in X:
            V.append(pts[j] + side[j] * x * wide + up[j] * abs(x) * wide * fold)
            U.append(cell(name, x + 0.5, b[j]))
            N.append(unit(up[j] - side[j] * x * 2 * fold + UP * 0.3))
            C.append([sway * b[j] ** 1.4, 0.15 + 0.5 * b[j], glow[0] + (glow[1] - glow[0]) * b[j], tint])
    w = cols + 1
    F = [[j * w + k, j * w + k + 1, (j + 1) * w + k + 1, (j + 1) * w + k] for j in range(n - 1) for k in range(cols)]
    s.add(V, F, np.array(U), N, C, "leaf")


def fern(seed, count, long, lod):
    s, r = Shape(), np.random.default_rng(seed)
    e = LEAVES["fern"]["metres"]
    for i in range(count):
        a, age = i * 2.39996 + r.normal(0, 0.12), i / count
        out = np.array([np.cos(a), np.sin(a), 0])
        k = np.linspace(0, 1, 4 if lod else 7)[:, None]
        size = long * r.uniform(0.72, 1.12) * (1 - 0.25 * (1 - age))
        rise = 1.25 - 0.80 * age + r.normal(0, 0.06)
        pts = out * 0.03 + (out * (k * (0.72 + 0.2 * age)) + UP * (k * rise - k ** 2.1 * (rise * 0.72 + 0.12 * age))) * size
        if not lod or i % 2 == 0:
            leaf_strip(s, "fern", pts, size * e[0] / e[1] * (1.5 if lod else 1.0), 0.28, 0.6, 0.95 if age > 0.9 else r.uniform(0.1, 0.8), (0.35, 1.0))
    return s


def taro(seed, count, high, lod):
    """Elephant ear: heart leaves as long as an arm on thick bowed stalks."""
    s, r = Shape(), np.random.default_rng(seed)
    e = LEAVES["taro"]["metres"]
    for i in range(count):
        a, age = i * 2.39996 + r.normal(0, 0.15), i / count
        out = np.array([np.cos(a), np.sin(a), 0])
        k = np.linspace(0, 1, 6)
        up = high * (1.12 - 0.62 * age) * r.uniform(0.88, 1.1)
        far = high * (0.16 + 0.50 * age) * r.uniform(0.85, 1.15)
        stalk = out * (0.05 + far * k ** 1.9)[:, None] + UP * (up * (k - 0.10 * k ** 4) - 0.05)[:, None]
        if not lod:
            s.tube(stalk, np.linspace(0.026, 0.011, 6) * high, 5, "leaf", sway=0.45 * k ** 1.5)
            s.uv[-1] = np.broadcast_to(cell("taro", 0.55, 0.34), s.uv[-1].shape)
            s.c[-1] = np.stack([np.repeat(0.45 * k ** 1.5, 6), *(np.full(36, x) for x in (0.05, 0.7, 0.5))], 1)
        size = high * r.uniform(0.55, 0.78) * (0.8 + 0.3 * np.sin(age * 3))
        t = np.linspace(0, 1, 4 if lod else 6)
        drop = 0.10 + 0.55 * age + r.normal(0, 0.08)
        ang = 0.15 - drop - 1.0 * t
        run = np.concatenate([[0], np.cumsum(np.cos((ang[1:] + ang[:-1]) / 2))]) / (len(t) - 1)
        fall = np.concatenate([[0], np.cumsum(np.sin((ang[1:] + ang[:-1]) / 2))]) / (len(t) - 1)
        way = unit(out + np.array([-out[1], out[0], 0]) * r.normal(0, 0.3))
        pts = stalk[-1] - way * size * 0.18 + way * run[:, None] * size + UP * (fall * size)[:, None]
        leaf_strip(s, "taro", pts, size * 0.78 * e[0] / e[1], 0.22, 0.25, 0.97 if age > 0.92 else r.uniform(0.1, 0.8), (0.62, 1.0), cols=2 if lod else 4)
        s.c[-1] = s.c[-1] + [0.45, 0, 0, 0]
    return s


def lotus(seed):
    s, r = Shape(), np.random.default_rng(seed)
    for i in range(5):
        a, d, size = i * 1.3 + r.random(), 0.2 + r.random() * 1.1, r.uniform(0.38, 0.62)
        c = np.array([np.cos(a) * d, np.sin(a) * d, 0.015 + 0.012 * i])
        k = np.linspace(0, 2 * np.pi, 10)[:-1] + r.random() * 6
        rim = c + np.stack([np.cos(k), np.sin(k), 0.05 * np.abs(np.sin(k * 2))], 1) * size
        t = np.linspace(0, 2 * np.pi, 10)[:-1]
        uv = np.vstack([[cell("pad", 0.5, 0.5)], cell("pad", 0.5 + 0.48 * np.cos(t), 0.5 + 0.48 * np.sin(t))])
        s.add(np.vstack([[c], rim]), [[0, 1 + j, 1 + (j + 1) % 9] for j in range(9)], uv, UP, [0, 0.1, 1, r.random()], "leaf")
    head = np.array([0.1, 0, 0.30])
    s.tube([[0.1, 0, -0.5], [0.12, 0, 0], head], [0.014, 0.012, 0.012], 4, "bark")
    s.c[-1] = s.c[-1] * [1, 1, 1, 0.125]
    for ring, (count, open_, long) in enumerate(((8, 0.95, 0.27), (7, 0.55, 0.25), (5, 0.22, 0.20))):
        for j in range(count):
            a = (j + ring * 0.5) * 2 * np.pi / count
            out, side = np.array([np.cos(a), np.sin(a), 0]), np.array([-np.sin(a), np.cos(a), 0])
            line = [head + (out * np.sin(open_ * k ** 0.6 * 1.3) * k + UP * np.cos(open_ * k ** 0.6 * 1.2) * k) * long for k in (0, 0.5, 1)]
            pick = (j % 3) / 3
            v, uv = [], []
            for k, q in enumerate(line):
                w = (0.03, 0.07, 0.012)[k]
                v += [q - side * w, q + side * w]
                uv += [cell("petal", pick + 0.02, k / 2), cell("petal", pick + 0.31, k / 2)]
            s.add(v, [[0, 1, 3, 2], [2, 3, 5, 4]], np.array(uv), unit(UP * 0.7 + out * 0.5), [0.1, 0.05, 0.75 + 0.12 * ring, 0.5], "leaf")
    return s.object("lotus_0")


def rock(name, seed, size, cuts, levels, rough=0.10):
    """A ball cut by planes, then worn."""
    import bmesh
    out = []
    for lod, sub in enumerate(levels):
        r = np.random.default_rng(seed)
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
        d = unit(np.array([v.co for v in bm.verts]))
        k, f = r.normal(0, 1, (cuts, 3)), r.uniform(0.62, 0.95, cuts)
        k = unit(k * [1, 1, 0.8])
        dot = d @ k.T
        reach = np.where(dot > 0.05, f / np.maximum(dot, 0.05), 9)
        soft = -np.log(np.exp(-reach * 16).sum(1) + np.exp(-16 * 1.25)) / 16
        w = 0
        for o in range(4):
            a, b = r.normal(0, 1, (3, 3)) * 1.7 * 2 ** o, r.random(3) * 6
            w = w + np.sin(d @ a + b).prod(1) * 0.55 ** o
        v = d * (soft + w * rough)[:, None] * np.array(size)
        faces = [[x.index for x in face.verts] for face in bm.faces]
        F = np.array(faces)
        fn = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]])
        n = np.zeros_like(v)
        for c in range(3):
            np.add.at(n, F[:, c], fn)
        s = Shape()
        low = np.clip((v[:, 2] / size[2] + 1.0) * 0.8, 0.35, 1)
        s.add(v, faces, v[:, :2] * 0.3, unit(n), np.stack([low * 0, low * 0, low, low * 0 + 0.5], 1), "rock")
        out.append(s.object(f"{name}_{lod}"))
        bm.free()
    return out


def log(seed):
    t = Tree(seed, FURROWED)
    r = t.r
    k = np.linspace(0, 1, 15)
    line = np.stack([k * 7 - 3.5, 0.25 * np.sin(k * 4), 0.30 + 0.12 * np.sin(k * 5)], 1)
    lump = noise(seed)
    t.stem(line, 0.46 - 0.14 * k, 0, np.zeros(15), 20, lambda a, y: 1 + 0.07 * lump(a, y), cap=True)
    t.stem([line[5], line[5] + [0.2, 0.5, 0.7], line[5] + [0.5, 0.8, 1.2]], [0.16, 0.1, 0.05], 1, np.zeros(3), 7, cap=True)
    for i in range(12):
        q = line[r.integers(1, 14)] + [r.normal(0, 0.3), r.normal(0, 0.20), 0.30]
        t.twig(q, r.normal(0, 1, 3) * [1, 1, 0.1], "ivy_mat", r.uniform(0.7, 1.2), 0.0, face=UP + r.normal(0, 0.35, 3), droop=0.5, fold=0.4)
    for i in range(9):
        a = r.random() * 6.28
        q = line[r.integers(2, 13)] + [0, r.normal(0, 0.15), 0.30]
        t.twig(q, [np.cos(a), np.sin(a), 0.7], "fern", r.uniform(0.6, 1.0), 0.3, droop=1.2)
    return t


SMALL = {
    "bush": (lambda: bush(5, ("hazel",), 1.45, 1.05, 11, 7, 0.95), dict(thin=2, grow=1.4)),
    "bush_b": (lambda: bush(8, ("light",), 1.15, 1.00, 10, 7, 0.90), dict(thin=2, grow=1.4)),
    "bush_red": (lambda: bush(6, ("red",), 1.50, 0.90, 10, 7, 0.95, 0.3), dict(thin=2, grow=1.4)),
}
args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
clear()
objects, tris = {}, lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
for name, (make, low) in SMALL.items():
    t = make()
    objects[name] = [t.build(name, 0), t.build(name, 1, max_level=0, **low)]
objects["fern"] = [fern(9, 15, 0.95, lod).object(f"fern_{lod}") for lod in (0, 1)]
objects["banana"] = [taro(12, 11, 1.75, lod).object(f"banana_{lod}") for lod in (0, 1)]
objects["log"] = [log(19).build("log", 0)]
objects["lotus"] = [lotus(3)]
objects["rock_a"] = rock("rock_a", 101, (1.0, 0.85, 0.72), 11, (4, 2))
objects["rock_b"] = rock("rock_b", 112, (1.0, 0.7, 1.05), 9, (4, 2))
objects["rock_c"] = rock("rock_c", 127, (1.25, 1.0, 0.42), 12, (4, 2))
for name, pair in objects.items():
    print(f"{name:9s} near {'  middle '.join(str(tris(o)) for o in pair)}")
if "--look" in args:
    import tree_pictures
    tree_pictures.look({k: v * (3 - len(v)) for k, v in objects.items() if "rock" not in k}, Path(args[args.index("--look") + 1]))
else:
    export(GAME / "models/nature/plants.glb", [o for k in objects for o in objects[k]])
print("done", round(time.time() - T0, 1), "s")
