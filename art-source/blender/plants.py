"""Trees, plants and rocks, and the pictures of the trees for the distance.
blender -b --python plants.py [-- --no-cards]
Vertex colour: red = sway, green = leaf flutter, blue = light that gets in, alpha = own tint."""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *

T0 = time.time()
LEAF = {"a": 0, "b": 1, "banyan": 2, "bush": 3, "pine": 4, "fern": 5, "palm": 6, "banana": 7, "vine": 8, "red": 9, "grass": 10, "tall": 11, "flower": 12, "pad": 13, "petal": 14, "cover": 15}


def cell(kind, a, b):
    i = LEAF[kind]
    a, b = 0.012 + np.asarray(a) * 0.976, 0.012 + np.asarray(b) * 0.976
    return np.stack([(i % 4 + a) / 4, 1 - (i // 4 + 1 - b) / 4], -1)


class Plant:
    def __init__(self, seed):
        self.r = np.random.default_rng(seed)
        self.tubes, self.cards, self.strips = [], [], []

    def limb(self, start, d, length, r0, r1, n=6, wander=0.12, lift=0.0, level=1, sides=6, sway=(0, 0.3), mat="bark", **kw):
        pts, d = [np.asarray(start, float)], unit(d)
        for _ in range(n):
            d = unit(d + self.r.normal(0, wander, 3) + UP * lift)
            pts.append(pts[-1] + d * length / n)
        pts = np.array(pts)
        t = np.linspace(0, 1, n + 1)
        self.tubes.append((level, dict(pts=pts, radii=r0 + (r1 - r0) * t ** 0.8, sides=sides, mat=mat, sway=np.linspace(*sway, n + 1), **kw)))
        return pts

    def card(self, at, along, kind, size, sway=0.5, face=None, wide=1.0, sag=0.0):
        self.cards.append((np.asarray(at, float), unit(along), kind, size, sway, face, wide, sag))

    def frond(self, pts, widths, kind, sway, fold=0.25, tint=0.5):
        self.strips.append((np.asarray(pts, float), np.asarray(widths, float), kind, sway, fold, tint))

    def build(self, name, lod, thin=3, grow=1.55, spin=0, low_sides=5, max_level=1):
        s, r = Shape(), np.random.default_rng(7)
        for level, t in self.tubes:
            if lod and level > max_level:
                continue
            t = dict(t)
            if lod:
                keep = np.unique(np.linspace(0, len(t["pts"]) - 1, max(len(t["pts"]) // 2 + 1, 3)).astype(int))
                t.update(pts=t["pts"][keep], radii=t["radii"][keep], sway=t["sway"][keep], sides=low_sides if t.get("flare") is None else 12)
            s.tube(**t)
        if self.cards:
            P = np.array([c[0] + c[1] * c[3] * 0.5 for c in self.cards])
            lo, hi = np.percentile(P, 4, 0), np.percentile(P, 96, 0)
            mid, half = (lo + hi) / 2 - [0, 0, (hi - lo)[2] * 0.12], np.maximum((hi - lo) / 2, 0.5)
            for i, (at, along, kind, size, sway, face, wide, sag) in enumerate(self.cards):
                if lod and i % thin:
                    continue
                size = size * (grow if lod else 1)
                out = (P[i] - mid) / half
                deep = np.linalg.norm(out)
                face = unit(r.normal(0, 1, 3) + UP * 0.6) if face is None else unit(face)
                side = unit(np.cross(along, face))
                up = np.cross(side, along)
                w = size * wide / 2
                a, b = np.array([0, 1, 1, 0]), np.array([0, 0, 1, 1])
                v = at + side * ((a - 0.5) * 2 * w)[:, None] + along * (b * size)[:, None] - UP * (b * sag * size)[:, None]
                n = unit(unit(out * [1, 1, 0.9] + UP * 0.15) + up * np.sign(up @ out + 1e-6) * 0.22 + (v - v.mean(0)) / size * 0.5)
                occ = np.clip(0.30 + 0.62 * deep ** 1.6 + 0.12 * out[2], 0.16, 1.0)
                c = np.zeros((4, 4))
                c[:, 0], c[:, 1], c[:, 2], c[:, 3] = sway, b * 0.9 + 0.1, occ, r.random()
                s.add(v, [[0, 1, 2, 3]], cell(kind, a, b), n, c, "leaf")
        for i, (pts, widths, kind, sway, fold, tint) in enumerate(self.strips):
            if lod:
                keep = np.unique(np.linspace(0, len(pts) - 1, 3).astype(int))
                pts, widths = pts[keep], widths[keep]
            n = len(pts)
            t = unit(np.gradient(pts, axis=0))
            side = unit(np.cross(t, UP + 1e-3))
            up = np.cross(side, t)
            cols = [0, 1] if lod else [0, 0.5, 1]
            b = np.linspace(0, 1, n)
            V, U, N, C = [], [], [], []
            for j in range(n):
                for a in cols:
                    x = a * 2 - 1
                    V.append(pts[j] + side[j] * x * widths[j] / 2 + up[j] * abs(x) * widths[j] * 0.5 * fold)
                    U.append(cell(kind, a, b[j]))
                    N.append(unit(up[j] - side[j] * x * fold + UP * 0.35))
                    C.append([sway * b[j] ** 1.5, 0.15 + 0.5 * abs(x) * b[j], 0.45 + 0.55 * b[j], tint])
            w = len(cols)
            F = [[j * w + k, j * w + k + 1, (j + 1) * w + k + 1, (j + 1) * w + k] for j in range(n - 1) for k in range(w - 1)]
            s.add(V, F, np.array(U), N, C, "leaf")
        return s.object(f"{name}_{lod}")


def ribs(count, size, height, seed):
    r = np.random.default_rng(seed)
    turn, big = r.random() * 6.28, r.uniform(0.6, 1.2, count)

    def flare(a, y):
        k = np.exp(-y / height)
        out = np.ones_like(a)
        for i in range(count):
            d = np.angle(np.exp(1j * (a - turn - i * 2 * np.pi / count)))
            out += size * big[i] * k * np.exp(-(d / (0.16 + 0.20 * (1 - k))) ** 2)
        return out * (1 + 0.06 * np.sin(a * 5 + y) + 0.04 * np.sin(a * 9 - y * 1.7))
    return flare


def tree(seed, height, clear, radius, reach, limbs, kind, leaf, per, crown, rise=0.55, bend=0.05, buttress=0, vines=0, hanging=0, twigs=4, sides=11, lift=0.05):
    p = Plant(seed)
    r = p.r
    n = 14
    flare = ribs(buttress or 5, 1.7 if buttress else 0.32, height * (0.09 if buttress else 0.035), seed)
    first = np.array([0.0, 0, -0.8])
    trunk = p.limb(first, UP, height * 0.9 + 0.8, radius, radius * 0.22, n, bend, 0.10, level=0, sides=30 if buttress else sides + 5, sway=(0, 0.12), repeat=3 if buttress else 2, flare=flare)
    at = lambda t: np.array([np.interp(t * n, range(n + 1), trunk[:, k]) for k in range(3)])
    for i in range(limbs):
        t = clear + (0.98 - clear) * ((i + 0.5) / limbs) ** 0.85
        turn = i * 2.39996 + r.uniform(-0.4, 0.4)
        out = np.array([np.cos(turn), np.sin(turn), 0])
        long = reach * crown((t - clear) / (1 - clear)) * r.uniform(0.82, 1.15)
        climb = rise + 0.5 * (t - clear) / (1 - clear)
        big = radius * (0.42 - 0.26 * t) * (long / reach) ** 0.5
        b = p.limb(at(t), out + UP * climb, long, big, big * 0.25, 7, 0.13, lift, level=1, sides=7, sway=(0.08, 0.45))
        ends = [b]
        for j in range(twigs):
            s = 0.34 + 0.62 * (j + r.random() * 0.6) / twigs
            q = np.array([np.interp(s * 7, range(8), b[:, k]) for k in range(3)])
            way = unit(b[-1] - b[0])
            across = unit(np.cross(way, UP)) * (1 if j % 2 else -1)
            ends.append(p.limb(q, way * 0.7 + across * r.uniform(0.5, 1.0) + UP * r.uniform(-0.1, 0.5), long * r.uniform(0.26, 0.44), big * 0.32, 0.012, 4, 0.2, 0.05, level=2, sides=4, sway=(0.35, 0.7)))
        for e, line in enumerate(ends):
            for k in range(per if e else per + 2):
                s = (0.45 if e == 0 else 0.15) + (0.55 if e == 0 else 0.85) * (k + r.random()) / per
                s = min(s, 1.0)
                m = len(line) - 1
                q = np.array([np.interp(s * m, range(m + 1), line[:, c]) for c in range(3)])
                go = unit(unit(line[-1] - line[0]) * 0.8 + unit(r.normal(0, 1, 3)) * 0.95 + UP * 0.18)
                p.card(q - go * leaf * 0.12, go, kind, leaf * r.uniform(0.75, 1.2), r.uniform(0.5, 0.9))
        if i < vines:
            for _ in range(3):
                q = b[r.integers(2, 7)]
                long_v = r.uniform(2.2, 4.8)
                p.card(q, -UP + r.normal(0, 0.05, 3), "vine", long_v, 0.9, face=out + r.normal(0, 0.5, 3), wide=0.42)
        if i < hanging:     # roots that reach down from the limbs
            for s in (3, 5):
                q = b[s]
                foot = np.array([q[0] + r.normal(0, 0.4), q[1] + r.normal(0, 0.4), -0.6])
                k = np.linspace(0, 1, 7)[:, None]
                line = q * (1 - k) + foot * k + r.normal(0, 0.10, (7, 3)) * np.sin(k * np.pi)
                thick = r.uniform(0.07, 0.26)
                p.tubes.append((1, dict(pts=line[::-1], radii=np.interp(np.linspace(0, 1, 7), [0, .12, 1], [thick * 1.9, thick, thick * 0.8]), sides=7, mat="bark", sway=np.zeros(7))))
                for _ in range(3):
                    q2 = b[r.integers(2, 7)] + r.normal(0, 0.2, 3)
                    drop = r.uniform(1.5, 4.5)
                    p.tubes.append((2, dict(pts=[q2, q2 - UP * drop * 0.5 + r.normal(0, 0.08, 3), q2 - UP * drop], radii=[0.03, 0.022, 0.008], sides=3, mat="bark", sway=np.array([0.2, 0.6, 1.0]))))
    return p


def pine(seed, height, radius, reach, layers=17):
    p = Plant(seed)
    r = p.r
    trunk = p.limb([0, 0, -0.6], UP, height + 0.6, radius, 0.03, 12, 0.02, 0.1, level=0, sides=9, sway=(0, 0.25), flare=ribs(5, 0.3, 0.6, seed))
    for i in range(layers):
        t = 0.16 + 0.82 * (i / (layers - 1)) ** 0.92
        z = t * height
        c = np.array([np.interp(z, trunk[:, 2], trunk[:, k]) for k in range(3)])
        long = reach * (1 - t) ** 0.72 + 0.5
        count = 7 if t < 0.8 else 5
        for j in range(count):
            turn = i * 1.1 + j * 2 * np.pi / count + r.uniform(-0.2, 0.2)
            out = np.array([np.cos(turn), np.sin(turn), r.uniform(-0.30, -0.02) + t * 0.5])
            face = UP + np.array([np.cos(turn + 1.57), np.sin(turn + 1.57), 0]) * r.uniform(-0.45, 0.45)
            p.card(c + unit(out) * 0.08, out, "pine", long * r.uniform(0.85, 1.12), 0.3 + 0.4 * t, face=face, wide=0.86, sag=0.10)
            if t < 0.75:
                p.card(c + unit(out) * long * 0.25, out + UP * 0.35, "pine", long * 0.62, 0.35 + 0.4 * t, face=np.cross(out, UP) + UP * 0.6, wide=0.85, sag=0.06)
    return p


def palm(seed, height, lean, fronds=17, radius=0.17, long=3.9):
    p = Plant(seed)
    r = p.r
    t = np.linspace(0, 1, 11)
    line = np.stack([lean * t ** 1.8, 0.25 * np.sin(t * 3), t * (height + 0.5) - 0.5], 1)
    ring = lambda a, y: a * 0 + 1 + 0.45 * np.exp(-y / 0.7) + 0.05 * np.sin(y * 14)
    p.tubes.append((0, dict(pts=line, radii=radius * (1.15 - 0.45 * t), sides=9, mat="bark", sway=t * 0.25, flare=ring)))
    top = line[-1]
    for i in range(fronds):
        turn = i * 2.4
        rise = 1.15 - 1.75 * i / fronds + r.uniform(-0.1, 0.1)
        out = np.array([np.cos(turn), np.sin(turn), 0])
        k = np.linspace(0, 1, 7)[:, None]
        size = long * r.uniform(0.85, 1.1)
        pts = top + UP * 0.05 + (out * k * 0.95 + UP * (k * rise * 0.75 - k ** 2 * (0.75 + 0.35 * rise))) * size
        p.frond(pts, 1.25 * np.array([0.5, 1, 1.15, 1.1, 1, 0.8, 0.5]), "palm", 0.8, 0.45, r.random())
    for i in range(6):
        a = i * 1.05
        q = top + np.array([np.cos(a), np.sin(a), 0]) * 0.2 - UP * 0.22
        ball(p, q, 0.13)
    return p


def ball(p, at, size):
    t = np.linspace(0.05, np.pi - 0.05, 6)
    p.tubes.append((1, dict(pts=np.stack([np.zeros(6), np.zeros(6), -np.cos(t) * size], 1) + at, radii=np.sin(t) * size, sides=7, mat="bark", sway=np.full(6, 0.25))))


def rosette(seed, kind, count, long, wide, rise, droop, jitter=0.15, sway=0.6, segments=6, base=0.0, fold=0.3, taper=None):
    p = Plant(seed)
    r = p.r
    for i in range(count):
        turn = i * 2.4 + r.uniform(-0.2, 0.2)
        out = np.array([np.cos(turn), np.sin(turn), 0])
        k = np.linspace(0, 1, segments)[:, None]
        up = rise * (1 - 0.6 * i / count) * r.uniform(0.85, 1.15)
        size = long * r.uniform(1 - jitter, 1 + jitter)
        pts = out * base + (out * k + UP * (k * up - k ** 2 * droop)) * size
        p.frond(pts, wide * (np.ones(segments) if taper is None else np.array(taper)), kind, sway, fold, r.random())
    return p


def bush(seed, kind, size, count, high):
    p = Plant(seed)
    r = p.r
    for i in range(count):
        turn, lift = i * 2.4, r.random() ** 0.7
        out = np.array([np.cos(turn) * (1 - lift * 0.55), np.sin(turn) * (1 - lift * 0.55), 0.2 + lift * high])
        if i % 4 == 0:
            p.limb(out * 0.05 - UP * 0.1, out, size * 0.8, 0.025, 0.006, 3, 0.12, 0.05, level=2, sides=4, sway=(0.1, 0.4))
        p.card(unit(out) * size * r.uniform(0.05, 0.45), out + r.normal(0, 0.25, 3), kind, size * r.uniform(0.6, 0.95), 0.35 + 0.3 * lift)
    return p


def tuft(seed, kind, count, size, spread, lean=0.25, wide=1.0):
    p = Plant(seed)
    r = p.r
    for i in range(count):
        a = i * np.pi / count + r.uniform(-0.2, 0.2)
        off = r.normal(0, spread, 3) * [1, 1, 0]
        p.card(off - UP * 0.04, UP + r.normal(0, lean, 3) * [1, 1, 0], kind, size * r.uniform(0.8, 1.15), 0.6, face=[np.cos(a), np.sin(a), 0.05], wide=wide)
    return p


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
    p = Plant(seed)
    r = p.r
    t = np.linspace(0, 1, 9)
    line = np.stack([t * 7 - 3.5, 0.25 * np.sin(t * 4), 0.30 + 0.12 * np.sin(t * 5)], 1)
    p.tubes.append((0, dict(pts=line, radii=0.46 - 0.14 * t, sides=12, mat="bark", sway=np.zeros(9), cap=True, flare=lambda a, y: 1 + 0.08 * np.sin(a * 3 + y) + 0.06 * np.sin(a * 7 - y * 2))))
    p.tubes.append((1, dict(pts=[line[3], line[3] + [0.2, 0.5, 0.7], line[3] + [0.5, 0.8, 1.2]], radii=[0.16, 0.1, 0.05], sides=6, mat="bark", sway=np.zeros(3), cap=True)))
    for i in range(14):
        q = line[r.integers(1, 8)] + [r.normal(0, 0.3), r.normal(0, 0.18), 0.33]
        p.card(q, UP * 0.4 + r.normal(0, 0.5, 3), ("cover", "fern")[i % 2], r.uniform(0.35, 0.7), 0.2)
    return p


def bare(seed, height):
    p = Plant(seed)
    r = p.r
    trunk = p.limb([0, 0, -0.6], UP + np.array([0.12, 0, 0]), height, 0.42, 0.08, 9, 0.11, 0.05, level=0, sides=11, sway=(0, 0.1), flare=ribs(5, 0.55, 0.7, seed))
    for i in range(9):
        a, q = i * 2.4, trunk[3 + i * 6 // 9]
        b = p.limb(q, [np.cos(a), np.sin(a), 0.55], height * r.uniform(0.22, 0.42), 0.13, 0.02, 6, 0.26, 0.04, level=1, sides=6, sway=(0.05, 0.3))
        for j in (2, 3, 4, 5):
            p.limb(b[j], (b[j] - b[j - 1]) + r.normal(0, 0.22, 3), height * r.uniform(0.07, 0.17), 0.035, 0.006, 4, 0.28, 0.03, level=2, sides=4, sway=(0.2, 0.5))
    return p


round_crown = lambda t: 0.62 + 0.62 * np.sin(np.clip(t * 1.1 + 0.25, 0, 1.25) * np.pi / 1.25) * (1 - 0.42 * t)
flat_crown = lambda t: 1.08 - 0.45 * t ** 2

TREES = {
    "sal":     (lambda: tree(11, 19, 0.44, 0.40, 4.7, 12, "a", 1.75, 3, round_crown, rise=0.62, twigs=4), dict(thin=3, grow=1.6)),
    "broad":   (lambda: tree(23, 14, 0.30, 0.44, 6.2, 11, "b", 1.8, 3, round_crown, rise=0.62, bend=0.10, twigs=5), dict(thin=3, grow=1.6)),
    "broad2":  (lambda: tree(37, 11, 0.26, 0.32, 5.0, 10, "a", 1.5, 3, flat_crown, rise=0.75, bend=0.13, twigs=5), dict(thin=3, grow=1.6)),
    "giant":   (lambda: tree(41, 33, 0.46, 1.15, 10.5, 13, "b", 2.6, 4, flat_crown, rise=0.50, bend=0.035, buttress=7, vines=9, twigs=5), dict(thin=3, grow=1.6)),
    "banyan":  (lambda: tree(53, 17, 0.26, 1.15, 12.0, 12, "banyan", 2.1, 4, flat_crown, rise=0.40, bend=0.05, buttress=9, vines=8, hanging=9, twigs=6, lift=0.02), dict(thin=3, grow=1.6)),
    "pine":    (lambda: pine(61, 21, 0.34, 4.4), dict(thin=2, grow=1.3)),
    "pine2":   (lambda: pine(67, 14, 0.25, 3.4, 14), dict(thin=2, grow=1.3)),
    "palm":    (lambda: palm(71, 10.5, 2.2), {}),
    "palm2":   (lambda: palm(79, 7.5, -1.4, 15, 0.16, 3.4), {}),
    "bare":    (lambda: bare(83, 11), dict(max_level=2, low_sides=4)),
}
SMALL = {
    "bush":     lambda: bush(5, "bush", 1.5, 38, 0.9),
    "bush_b":   lambda: bush(8, "b", 1.25, 34, 0.7),
    "bush_red": lambda: bush(6, "red", 1.4, 34, 0.9),
    "fern":     lambda: rosette(9, "fern", 11, 1.05, 0.42, 0.95, 0.75, segments=5),
    "banana":   lambda: rosette(12, "banana", 9, 2.5, 0.78, 1.6, 1.15, segments=6, base=0.05, fold=0.35),
    "tall":     lambda: tuft(14, "tall", 5, 1.45, 0.16),
    "flower":   lambda: tuft(15, "flower", 3, 0.75, 0.10, 0.12),
    "cover":    lambda: rosette(16, "cover", 5, 0.62, 0.62, 0.35, 0.3, segments=2, fold=0.0),
    "vine":     lambda: tuft(17, "vine", 1, 1.0, 0.0, 0.0),
    "log":      lambda: log(19),
}

clear()
nature = GAME / "models/nature"
objects, tris = {}, lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
for name, (make, low) in TREES.items():
    p = make()
    objects[name] = [p.build(name, 0), p.build(name, 1, **low)]
    print(f"{name:9s} {tris(objects[name][0]):6d} {tris(objects[name][1]):6d}  {time.time() - T0:.1f}s")
for name, make in SMALL.items():
    objects[name] = [make().build(name, 0)]
    print(f"{name:9s} {tris(objects[name][0]):6d}")
objects["lotus"] = [lotus(3)]
objects["rock_a"] = rock("rock_a", 101, (1.0, 0.85, 0.72), 11, (4, 2))
objects["rock_b"] = rock("rock_b", 112, (1.0, 0.7, 1.05), 9, (4, 2))
objects["rock_c"] = rock("rock_c", 127, (1.25, 1.0, 0.42), 12, (4, 2))
export(nature / "trees.glb", [o for k in TREES for o in objects[k]])
export(nature / "plants.glb", [o for k in objects if k not in TREES for o in objects[k]])

if "--no-cards" not in sys.argv:
    # Pictures of each tree for the distance: colour with cover, and normals.
    scene = use_gpu(24)
    CELL = 512
    scene.render.resolution_x = scene.render.resolution_y = CELL
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.world = bpy.data.worlds.new("w")
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    cam.data.type = "ORTHO"
    scene.collection.objects.link(cam)
    scene.camera = cam

    def shade(mat, kind, picture):
        m = material(mat)
        m.use_nodes = True
        t = m.node_tree
        t.nodes.clear()
        new = lambda k, **kw: [(n := t.nodes.new(k)), [setattr(n, a, b) for a, b in kw.items()]][0]
        out, emit = new("ShaderNodeOutputMaterial"), new("ShaderNodeEmission")
        tex = new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(GAME / "textures" / picture), check_existing=True)
        if kind == "colour":
            col, mul = new("ShaderNodeVertexColor", layer_name="Color"), new("ShaderNodeVectorMath", operation="SCALE")
            sep = new("ShaderNodeSeparateColor")
            t.links.new(col.outputs[0], sep.inputs[0])
            t.links.new(tex.outputs[0], mul.inputs[0])
            t.links.new(sep.outputs[2], mul.inputs["Scale"])
            t.links.new(mul.outputs[0], emit.inputs[0])
        else:
            geo, tr = new("ShaderNodeAttribute", attribute_name="flat_normal"), new("ShaderNodeVectorTransform", vector_type="NORMAL", convert_from="WORLD", convert_to="CAMERA")
            half = new("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
            half.inputs[1].default_value, half.inputs[2].default_value = (0.5, 0.5, -0.5), (0.5, 0.5, 0.5)
            t.links.new(geo.outputs["Vector"], tr.inputs[0])
            t.links.new(tr.outputs[0], half.inputs[0])
            t.links.new(half.outputs[0], emit.inputs[0])
        if mat == "leaf":
            clear_, mix, cut = new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader"), new("ShaderNodeMath", operation="GREATER_THAN")
            cut.inputs[1].default_value = 0.4
            t.links.new(tex.outputs[1], cut.inputs[0])
            t.links.new(cut.outputs[0], mix.inputs[0])
            t.links.new(clear_.outputs[0], mix.inputs[1])
            t.links.new(emit.outputs[0], mix.inputs[2])
            t.links.new(mix.outputs[0], out.inputs[0])
        else:
            t.links.new(emit.outputs[0], out.inputs[0])

    scene.cycles.transparent_max_bounces = 64
    import json, tempfile
    tmp = Path(tempfile.mkdtemp())
    sheet = {}
    for ob in bpy.data.objects:
        if ob.type == "MESH":
            ob.hide_render = True
            me = ob.data
            n = np.zeros(len(me.loops) * 3, np.float32)
            me.corner_normals.foreach_get("vector", n)
            a = me.attributes.new("flat_normal", "FLOAT_VECTOR", "CORNER")
            a.data.foreach_set("vector", n)
    for kind in ("colour", "normal"):
        shade("bark", kind, "bark_colour.webp")
        shade("leaf", kind, "leaves.png")
        scene.view_settings.view_transform = "Standard" if kind == "colour" else "Raw"
        for name in TREES:
            ob = objects[name][0]
            v = np.array([x.co for x in ob.data.vertices])
            width, top = np.percentile(np.abs(v[:, :2]).max(1), 99.8) * 2.04, v[:, 2].max() * 1.02
            size = max(width, top)
            cam.data.ortho_scale = size
            cam.location = (0, -60, size / 2)
            cam.rotation_euler = (np.pi / 2, 0, 0)
            cam.data.clip_end = 200
            ob.hide_render = False
            scene.render.filepath = str(tmp / f"{name}_{kind}.png")
            bpy.ops.render.render(write_still=True)
            ob.hide_render = True
            sheet[name] = round(float(size), 3)
    from importlib import util
    cols, rows = 4, 3
    W, H = cols * CELL, rows * CELL
    arrays = {}
    for kind in ("colour", "normal"):
        big = np.zeros((H, W, 4), np.float32)
        for i, name in enumerate(TREES):
            img = bpy.data.images.load(str(tmp / f"{name}_{kind}.png"))
            img.colorspace_settings.name = "Non-Color"
            a = np.array(img.pixels[:], np.float32).reshape(CELL, CELL, 4)[::-1]
            r_, c_ = divmod(i, cols)
            big[r_ * CELL:(r_ + 1) * CELL, c_ * CELL:(c_ + 1) * CELL] = a
        arrays[kind] = big
    np.savez_compressed(Path(__file__).parent / "cards_cache.npz", **arrays)
    (nature / "cards.json").write_text(json.dumps({"columns": cols, "rows": rows, "trees": {n: {"cell": i, "size": sheet[n]} for i, n in enumerate(TREES)}}, indent=1) + "\n", encoding="utf-8")
print("done", round(time.time() - T0, 1), "s")
