"""The trees: grown with the Modular Tree extension, bark on tubes, scanned twigs (leaves.json) in the crown.
blender -b --python trees.py -- [names...] [--look folder] [--no-cards]
Vertex colour: red = sway, green = leaf flutter, blue = light that gets in, alpha = leaf: own tint, bark: layer of bark_colour (n + 0.5) / 8.
Each has <kind>_0 near, <kind>_1 for the middle, <kind>_2 that only throws the shadow, and pictures from eight sides for the distance."""
import json, sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import addon_utils, bpy, numpy as np
from kit import *

T0 = time.time()
LEAVES = json.loads((Path(__file__).parent / "leaves.json").read_text())
BROWN, FURROWED, SMOOTH, PALM, PINE = range(5)
METRES = (1.0, 1.0, 1.8, 1.3, 2.0)
NESTED = dict(start=("distribution", "start"), end=("distribution", "end"), density=("distribution", "density"), turn=("distribution", "phillotaxis"),
              weight=("gravity", "strength"), stiff=("gravity", "stiffness"), up=("gravity", "up_attraction"),
              split=("split", "probability"), split_radius=("split", "radius"), split_angle=("split", "angle"), crown=("crown", "shape"), base=("crown", "base_size"), spread=("crown", "angle_variation"))


def grow(seed, trunk, *levels):
    """Lets Modular Tree grow a tree and reads its stems back: [level, points, radii, stem it stands on, node there]."""
    from m_tree import m_tree as m
    def fill(f, kw):
        for k, v in kw.items():
            wrap = lambda v: m.PropertyWrapper(m.ConstantProperty(float(v)))
            if k in NESTED:
                a, b = NESTED[k]
                setattr(getattr(f, a), b, getattr(m.CrownShape, v) if k == "crown" else v)
            else:
                setattr(f, k, wrap(v) if isinstance(getattr(f, k), m.PropertyWrapper) else v)
        return f
    stems = []
    for level in range(len(levels) + 1):    # growing it again with one level more tells the levels apart
        root = last = fill(m.TrunkFunction(), dict(trunk, seed=seed))
        for i, kw in enumerate(levels[:level]):
            f = fill(m.BranchFunction(), dict(kw, seed=seed + 7 * i + 1))
            last.add_child(f)
            last = f
        tree = m.Tree()
        tree.set_trunk_function(root)
        tree.execute_functions()
        mesh = m.BasicMesher().mesh_tree(tree)
        V = np.array(mesh.get_vertices(), float).reshape(-1, 8, 3)
        Q = np.array(mesh.get_polygons()).reshape(-1, 4) // 8
        P = V.mean(1)
        R = np.linalg.norm(V - P[:, None], axis=2).mean(1)
        after = np.full(len(P), -1)
        a, b = Q.min(1), Q.max(1)
        after[a[a != b]] = b[a != b]
        first = np.setdiff1d(np.arange(len(P)), after[after >= 0])
        found = []
        for i in first:
            line = [i]
            while after[line[-1]] >= 0:
                line.append(after[line[-1]])
            if len(line) > 1:
                found.append((P[line], R[line]))
        stems.append(found)
    out, seen = [], set()
    for level, found in enumerate(stems):
        for pts, radii in found:
            key = (*np.round(pts[0], 3), *np.round(pts[1], 3))
            if key in seen:
                continue
            seen.add(key)
            out.append([level, pts, radii, -1, 0])
    nodes = np.concatenate([s[1] for s in out])
    owner = np.concatenate([np.full(len(s[1]), i) for i, s in enumerate(out)])
    place = np.concatenate([np.arange(len(s[1])) for s in out])
    for i, s in enumerate(out[1:], 1):
        d = np.linalg.norm(nodes - s[1][0], axis=1)
        d[owner >= i] = 1e9
        k = d.argmin()
        s[3], s[4] = int(owner[k]), int(place[k])
    return out


def along(line, s):
    n = len(line) - 1
    return np.array([np.interp(s * n, range(n + 1), line[:, k]) for k in range(line.shape[1])]) if line.ndim == 2 else np.interp(s * n, range(n + 1), line)


def noise(seed, count=5, size=1.0):
    r = np.random.default_rng(seed)
    A, B, C = r.integers(1, 6, count), r.uniform(0.8, 3.2, count) * r.choice([-1, 1], count), r.random(count) * 6.28
    return lambda a, y: sum(np.sin(a * i + y * j + k) for i, j, k in zip(A, B, C)) * size / count ** 0.5


class Tree:
    def __init__(self, seed, bark, low_sides=5):
        self.r = np.random.default_rng(seed)
        self.bark, self.stems, self.cards, self.patches, self.solid = bark, [], [], [], None

    def stem(self, pts, radii, level, sway=(0.0, 0.1), sides=None, flare=None, bark=None, cap=False):
        self.stems.append(dict(pts=np.asarray(pts, float), radii=np.asarray(radii, float), level=level, sway=np.asarray(sway, float) if len(sway) == len(pts) else np.linspace(*sway, len(pts)),
                               sides=sides, flare=flare, bark=self.bark if bark is None else bark, cap=cap))
        return self.stems[-1]

    def twig(self, at, way, name, size=1.0, sway=0.6, face=None, droop=0.35, fold=0.25):
        self.cards.append((np.asarray(at, float), unit(way), name, size, sway, face, droop, fold))

    # ---- light in the crown
    def light(self):
        """How thick the leaves stand in small cubes: from it the light that comes in from above and the round shape of each bough."""
        C = np.array([c[0] + c[1] * LEAVES[c[2]]["metres"][1] * c[3] * 0.55 for c in self.cards])
        area = np.array([np.prod(LEAVES[c[2]]["metres"]) * c[3] ** 2 * 0.36 for c in self.cards])
        step = max(np.ptp(C, axis=0).max() / 34, 0.25)
        low = C.min(0) - step * 4
        shape = tuple(np.ceil((C.max(0) + step * 4 - low) / step).astype(int) + 1)
        grid = np.zeros(shape)
        np.add.at(grid, tuple(((C - low) / step).round().astype(int).T), area / step ** 3)
        def soft(g, times):
            for _ in range(times):
                for k in range(3):
                    g = (np.roll(g, 1, k) + 2 * g + np.roll(g, -1, k)) / 4
            return g
        g1, g2 = soft(grid, 1), soft(grid, 5)
        slope = np.stack(np.gradient(g2), -1)
        k = np.arange(26)
        way = np.stack([np.sin(np.arccos(1 - (k + 0.5) / 26 * 1.25)) * np.cos(k * 2.39996), np.sin(np.arccos(1 - (k + 0.5) / 26 * 1.25)) * np.sin(k * 2.39996), 1 - (k + 0.5) / 26 * 1.25], 1)
        mid, half = (C.max(0) + C.min(0)) / 2, np.maximum(np.ptp(C, axis=0) / 2, 0.5)
        limit = np.array(shape) - 1

        def read(P):
            P = np.asarray(P, float)
            total = np.zeros(len(P))
            for w in way:
                deep = np.zeros(len(P))
                for s in range(1, 15):
                    i = ((P + w * step * (s - 0.2) - low) / step).round().astype(int)
                    ok = ((i >= 0) & (i <= limit)).all(1)
                    deep[ok] += g1[tuple(i[ok].T)]
                total += np.exp(-deep * step * 0.5) * (0.4 + max(w[2], 0))
            total /= (0.4 + np.maximum(way[:, 2], 0)).sum()
            i = np.clip(((P - low) / step).round().astype(int), 0, limit)
            n = unit(-slope[tuple(i.T)] + 1e-6 * UP)
            return total, unit(n * 0.75 + unit((P - mid) / half) * 0.45 + UP * 0.15)
        return read

    # ---- mesh
    def tube(self, s, t, lod):
        pts, radii, sway = t["pts"], t["radii"], t["sway"]
        if lod:
            keep = np.unique(np.linspace(0, len(pts) - 1, max(int(len(pts) * 0.45) + 1, 3)).astype(int))
            if t["flare"] is not None:
                keep = np.unique(np.concatenate([[0, 2, 4], np.linspace(5, len(pts) - 1, 8).astype(int)]))
            pts, radii, sway = pts[keep], radii[keep], sway[keep]
        sides = t["sides"] or int(np.clip(round(2 * np.pi * radii[0] / 0.09), 4, 14))
        if lod:
            sides = (18 if t["sides"] > 40 else 10) if t["flare"] is not None else max(min(sides // 2, 6), 3) if lod == 1 else 3
        n = len(pts)
        go = unit(np.gradient(pts, axis=0))
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        a = np.linspace(0, 2 * np.pi, sides + 1)
        size = METRES[t["bark"]]
        around = max(round(2 * np.pi * np.median(radii[:max(n // 2, 1)]) / size), 1)
        rise = np.concatenate([[0], np.cumsum(np.diff(run) / np.maximum(2 * np.pi * (radii[1:] + radii[:-1]) / 2 / around, 0.05))])
        ref = np.array([1.0, 0, 0]) if abs(go[0][0]) < 0.8 else np.array([0, 1.0, 0])
        V, N, U, C = [], [], [], []
        for i in range(n):
            x = unit(ref - go[i] * (ref @ go[i]))
            y = np.cross(go[i], x)
            ref = x
            ring = np.cos(a)[:, None] * x + np.sin(a)[:, None] * y
            k = np.ones(sides + 1) if t["flare"] is None else t["flare"](a, run[i])
            V.append(pts[i] + ring * (radii[i] * k)[:, None])
            N.append(ring)
            U.append(np.stack([a / (2 * np.pi) * around, np.full(sides + 1, rise[i])], 1))
            C.append(np.tile([sway[i], 0.0, 1.0, (t["bark"] + 0.5) / 8], (sides + 1, 1)))
        V, N, C = np.array(V), np.array(N), np.array(C)
        if t["flare"] is not None:
            du = np.roll(V[:, :-1], -1, 1) - np.roll(V[:, :-1], 1, 1)
            N = unit(np.cross(np.concatenate([du, du[:, :1]], 1), np.gradient(V, axis=0)))
            hollow = np.linalg.norm(V[:, :-1] - pts[:, None], axis=2)
            around_ = (np.roll(hollow, 2, 1) + np.roll(hollow, -2, 1)) / 2
            dark = np.clip(1 - 2.2 * np.maximum(around_ / hollow - 1, 0), 0.35, 1)
            C[..., 2] = np.concatenate([dark, dark[:, :1]], 1)
        w = sides + 1
        F = [[i * w + j, i * w + j + 1, (i + 1) * w + j + 1, (i + 1) * w + j] for i in range(n - 1) for j in range(sides)]
        start = s.count
        s.add(V.reshape(-1, 3), F, np.concatenate(U), N.reshape(-1, 3), C.reshape(-1, 4), "bark")
        if t["cap"]:
            s.add(V[-1][:-1], [list(range(sides))], np.stack([np.cos(a), np.sin(a)], 1)[:-1] * 0.2, go[-1], C[-1][0], "bark")
        return start

    def card(self, s, c, lod, light, glow, puff, rows=2, cols=2):
        at, way, name, size, sway, face, droop, fold = c
        e = LEAVES[name]
        w, h = e["metres"][0] * size, e["metres"][1] * size
        u0, v0, u1, v1 = e["box"]
        side = unit(np.cross(way, face))
        up = np.cross(side, way)
        t, x = np.linspace(0, 1, rows + 1), np.linspace(0, 1, cols + 1)
        a = droop * 0.35 - droop * 1.3 * t
        step = 1 / rows
        fwd = np.concatenate([[0], np.cumsum((np.cos(a[1:]) + np.cos(a[:-1])) / 2 * step)])
        high = np.concatenate([[0], np.cumsum((np.sin(a[1:]) + np.sin(a[:-1])) / 2 * step)])
        T, X = np.meshgrid(t, x, indexing="ij")
        across = (X - e["foot"]) * w
        V = at + way * (np.interp(T, t, fwd) * h)[..., None] + up * (np.interp(T, t, high) * h - np.abs(across) * fold)[..., None] + side * across[..., None]
        n = unit(np.cross(np.gradient(V, axis=1), np.gradient(V, axis=0)))
        n = n * np.sign((n @ puff).mean() + 1e-6)
        N = unit(puff * 0.8 + n * 0.5 + unit(V - V.mean((0, 1))) * 0.18)
        C = np.empty((*T.shape, 4))
        C[..., 0], C[..., 1], C[..., 2], C[..., 3] = np.clip(sway + 0.1 * T, 0, 1), 0.15 + 0.85 * T, glow * (0.82 + 0.18 * T), self.r.random()
        m = 0.002
        U = np.stack([u0 + m + (u1 - u0 - 2 * m) * X, v0 + m + (v1 - v0 - 2 * m) * T], -1)
        k = cols + 1
        F = [[j * k + i, j * k + i + 1, (j + 1) * k + i + 1, (j + 1) * k + i] for j in range(rows) for i in range(cols)]
        s.add(V.reshape(-1, 3), F, U.reshape(-1, 2), N.reshape(-1, 3), C.reshape(-1, 4), "leaf")

    def build(self, name, lod, thin=5, grow=1.9, max_level=1, thinnest=0.0):
        s, r = Shape(), np.random.default_rng(3)
        for t in self.stems:
            if lod and (t["level"] > max_level or t["radii"][0] < thinnest):
                continue
            self.tube(s, t, lod)
        if self.cards:
            read = self.light()
            cards = self.cards
            if lod:
                cards = [cards[i] for i in np.sort(r.permutation(len(cards))[:max(len(cards) // thin, 1)])]
                big = []
                for at, way, kind, size, sway, face, droop, fold in cards:
                    h = LEAVES[kind]["metres"][1] * size
                    big.append((at - way * h * (grow - 1) * 0.5, way, kind, size * grow, sway, face, droop, fold))
                cards = big
            glow, puff = read([c[0] + c[1] * LEAVES[c[2]]["metres"][1] * c[3] * 0.5 for c in cards])
            glow = np.clip(0.16 + 1.05 * glow, 0.18, 1)
            for i, c in enumerate(cards):
                face = c[5]
                if face is None:
                    face = unit(UP * 0.75 + puff[i] * 0.7 + r.normal(0, 0.45, 3))
                c = (*c[:5], unit(face - c[1] * (face @ c[1])), *c[6:])
                self.card(s, c, lod, read, glow[i], puff[i], *((2, 2), (2, 1), (1, 1))[lod])
        for p in self.patches:
            if not lod or p[0]:
                s.add(*p[1])
        self.r = np.random.default_rng(11)
        return s.object(f"{name}_{lod}")


def ribs(count, size, height, seed, sharp=0.20, lumps=0.05):
    """Root flares: walls that run out at the foot of the trunk. size is how many trunk radii they stand out."""
    r = np.random.default_rng(seed)
    turn = r.random() * 6.28 + np.arange(count) * 2 * np.pi / count + r.normal(0, 0.16, count)
    big, tall, lump = r.uniform(0.5, 1.2, count), height * r.uniform(0.6, 1.4, count), noise(seed + 5)

    def flare(a, y):
        out = np.ones_like(a)
        y = max(y - 0.8, 0)
        for i in range(count):
            k = np.exp(-(y / tall[i]) ** 0.85)
            d = np.angle(np.exp(1j * (a - turn[i] - 0.12 * y / max(height, 1))))
            out += size * big[i] * k * np.exp(-np.abs(d / (sharp + 0.34 * (1 - k))) ** 1.6)
        return out + lumps * lump(a, y) * (0.6 + 0.4 * np.exp(-y / 3))
    return flare


def trunk_line(t, height, first, dense=0.22, upto=3.5):
    """More rings near the ground, where the roots flare and the eye is close."""
    pts, radii = t[1], t[2]
    pts = np.vstack([pts[0] - [0, 0, 0.8], pts])
    radii = np.concatenate([[radii[0]], radii])
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    at = np.unique(np.concatenate([[0, 0.5, 0.7], np.arange(0.8, upto + 0.8, dense), np.arange(upto + 0.8, run[-1], 0.75), [run[-1]]]))
    return np.stack([np.interp(at, run, pts[:, k]) for k in range(3)], 1), np.interp(at, run, radii), at


def leafy(seed, bark, names, trunk, levels, sides=26, flare=None, size=1.0, sag=0.0, face=None, ends=True, keep=1.0, sway=0.045, dense=0.22, upto=3.5, twig_level=None, shy=0.0, tilt=0.35):
    """A broadleaf tree: the last level that is grown is where the twigs of the atlas sit."""
    t = Tree(seed, bark)
    r = t.r
    grown = grow(seed, trunk, *levels)
    last = twig_level or len(levels)
    height = trunk["length"]
    pts, radii, _ = trunk_line(grown[0], height, 0, dense, upto)
    blow = [np.clip(grown[0][1][:, 2] / height, 0, 1) * 0.12]
    t.stem(pts, radii, 0, np.clip(pts[:, 2] / height, 0, 1) * 0.12, sides, flare or ribs(6, 0.85, 0.75, seed))
    low = min((s[1][0][2] for s in grown if s[0] == 1), default=0)
    for i, (level, pts, radii, on, node) in enumerate(grown[1:], 1):
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
        blow.append(np.clip(blow[on][min(node, len(blow[on]) - 1)] + run * sway * (1 + level * 0.6), 0, 0.95))
        if level < last:
            collar = 1 + 0.55 * np.exp(-run / max(radii[0] * 2.2, 0.05))
            n = len(pts)
            pick = np.unique(np.concatenate([[0, min(1, n - 1)], np.linspace(0, n - 1, max(n // 3 + 1, 3)).astype(int)])) if radii[0] < 0.10 else np.arange(n)
            if radii[0] > 0.012 * size:
                t.stem(pts[pick], (radii * collar)[pick], level, blow[i][pick])
            if ends and level >= last - 1:
                t.twig(pts[-1] - unit(pts[-1] - pts[-2]) * 0.10, unit(pts[-1] - pts[-2]) + UP * 0.05, names[r.integers(len(names))], size * r.uniform(0.9, 1.15), blow[i][-1], droop=tilt)
        elif r.random() < keep and pts[0][2] > low - 0.5:
            way = unit(pts[min(3, len(pts) - 1)] - pts[0]) - UP * sag
            t.twig(pts[0], way, names[r.integers(len(names))], size * r.uniform(0.78, 1.18), blow[i][len(pts) // 2], droop=tilt * r.uniform(0.5, 1.6))
    top = grown[0][1][-1]
    for i in range(5):
        a = i * 2.39996
        t.twig(top - UP * 0.25 * i * size, np.array([np.cos(a), np.sin(a), 1.4 - 0.2 * i]), names[i % len(names)], size, 0.35, droop=tilt)
    t.grown = grown
    return t


def climbers(t, strands, high, size=1.0, seed=5):
    """Ivy flat on the trunk: strands that wander up, thick at the foot and thin at the end."""
    r = np.random.default_rng(seed)
    trunk = t.stems[0]
    pts, radii, flare = trunk["pts"], trunk["radii"], trunk["flare"]
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))])
    lean = r.random() * 6.28
    e = LEAVES["ivy_mat"]
    G = np.linspace(-0.5, 0.5, 4)
    F = [[j * 4 + k, j * 4 + k + 1, j * 4 + k + 5, j * 4 + k + 4] for j in range(3) for k in range(3)]
    for i in range(strands):
        a, y, end, step = lean + r.normal(0, 0.75), 0.75, high * r.uniform(0.35, 1.0), 0
        while y < end:
            k = size * r.uniform(0.75, 1.15) * (1.15 - 0.70 * y / end)
            w, h = e["metres"][0] * k, e["metres"][1] * k
            turn = r.random() * 6.28
            tone, lift = r.random(), r.uniform(0.02, 0.08)
            V, N, U = [], [], []
            for b in G:
                for q in G:
                    dx, dy = (q * np.cos(turn) - b * np.sin(turn)) * w, (q * np.sin(turn) + b * np.cos(turn)) * h
                    at = np.clip(y + dy, 0.3, run[-1])
                    c, R = np.array([np.interp(at, run, pts[:, m]) for m in range(3)]), np.interp(at, run, radii)
                    aa = a + dx / R / 1.15
                    out = np.array([np.cos(aa), np.sin(aa), 0])
                    V.append(c + out * (R * float(flare(np.array([aa]), at)[0]) + lift + 0.05 * np.cos(q * 3) * np.cos(b * 3)))
                    N.append(unit(out + UP * 0.25 + r.normal(0, 0.12, 3)))
                    U.append([e["box"][0] + (e["box"][2] - e["box"][0]) * (q + 0.5) * 0.996, e["box"][1] + (e["box"][3] - e["box"][1]) * (b + 0.5) * 0.996])
            t.patches.append((step % 2 == 0, (np.array(V), F, np.array(U), np.array(N), [0.0, 0.25, 0.92, tone], "leaf")))
            step += 1
            a += r.normal(0, 0.16) / max(np.interp(y, run, radii), 0.3) * 0.8
            y += h * r.uniform(0.32, 0.5)


def creeping_roots(t, count, long, thick, seed):
    """Roots that run out over the ground from the foot of the trunk."""
    r = np.random.default_rng(seed)
    base = t.stems[0]["radii"][1]
    for i in range(count):
        a, k = i * 2 * np.pi / count + r.normal(0, 0.2), np.linspace(0, 1, 9)
        size = long * r.uniform(0.6, 1.2)
        way = a + np.cumsum(r.normal(0, 0.16, 9))
        step = np.stack([np.cos(way), np.sin(way), way * 0], 1) * size / 8
        pts = np.cumsum(step, 0) + np.array([np.cos(a), np.sin(a), 0]) * base * 0.6
        big = thick * r.uniform(0.6, 1.1)
        pts[:, 2] = np.interp(k, [0, 0.15, 0.5, 1], [0.35 * base + big, big * 0.7, big * 0.15, -big * 1.4]) + r.normal(0, big * 0.15, 9)
        t.stem(pts, big * (1.25 - k * 0.9), 1, np.zeros(9), 9)


def banyan():
    t = leafy(53, SMOOTH, ("fig_a", "fig_b"), dict(length=8.4, start_radius=1.05, end_radius=0.42, shape=0.6, up_attraction=0.4, resolution=1.6, randomness=0.5),
              (dict(length=12.0, start=0.34, end=1.0, density=1.9, start_angle=66, start_radius=0.50, randomness=0.55, up=0.13, flatness=0.25, weight=2.6, stiff=0.5, split=0.35, split_angle=38, resolution=1.3, break_chance=0.0),
               dict(length=4.4, start=0.28, end=0.97, density=0.62, start_angle=48, start_radius=0.42, randomness=0.6, up=0.22, flatness=0.35, weight=2.0, stiff=0.4, split=0.2, resolution=1.4, break_chance=0.0),
               dict(length=1.2, start=0.35, end=1.0, density=1.0, start_angle=50, start_radius=0.4, randomness=0.4, up=0.3, flatness=0.3, weight=1.5, split=0.0, resolution=2.5, break_chance=0.0)),
              sides=64, flare=ribs(9, 0.85, 2.0, 53, 0.17, 0.07), size=1.55, dense=0.2, upto=5.0)
    r = np.random.default_rng(54)
    for i in range(13):    # stems that grew down and around the trunk and joined it
        k = np.linspace(0, 1, 12)
        a = i * 2 * np.pi / 13 + r.normal(0, 0.15) + (r.uniform(-0.8, 0.8)) * k
        up = r.uniform(3.2, 6.5)
        out = np.interp(k, [0, 0.12, 1], [1.75, 1.22, 0.92]) * r.uniform(0.92, 1.06) + 0.05 * np.sin(k * 9 + i)
        big = r.uniform(0.09, 0.24)
        t.stem(np.stack([np.cos(a) * out, np.sin(a) * out, k * up - 0.4], 1), big * np.interp(k, [0, 0.12, 1], [1.8, 1.0, 0.75]), 1, np.zeros(12), 9)
    limbs = [s for s in t.grown if s[0] == 1]
    order = r.permutation(len(limbs))
    for i in order[:12]:   # roots from the limbs down to the ground, thick ones as props
        pts = limbs[i][1]
        for s in r.uniform(0.30, 0.85, 2):
            top = along(pts, s)
            if np.hypot(*top[:2]) < 2.2 or top[2] > 11:
                continue
            k = np.linspace(0, 1, 9)[:, None]
            foot = np.array([top[0] + r.normal(0, 0.35), top[1] + r.normal(0, 0.35), -0.6])
            line = foot * (1 - k) + top * k + r.normal(0, 0.07, (9, 3)) * np.sin(k * np.pi)
            big = r.uniform(0.05, 0.20)
            t.stem(line, big * np.interp(k[:, 0], [0, 0.10, 0.2, 0.93, 1], [2.2, 1.3, 1, 0.9, 1.5]), 1, np.zeros(9), 8)
            for _ in range(r.integers(1, 4)):
                w = line + r.normal(0, 0.10, 3) * [1, 1, 0] + np.sin(k * 7 + r.random() * 6) * 0.05
                t.stem(w, np.full(9, big * 0.28), 2, np.zeros(9), 5)
    for i in order:        # and thin ones that still hang
        pts = limbs[i][1]
        for s in r.uniform(0.2, 0.95, 6):
            top, drop = along(pts, s), r.uniform(1.2, 4.2)
            if top[2] - drop < 1.5:
                continue
            k = np.linspace(0, 1, 6)[:, None]
            t.stem(top - UP * k * drop + r.normal(0, 0.05, (6, 3)) * k, 0.022 * (1.2 - k[:, 0]), 2, np.linspace(0.15, 0.9, 6), 3)
    creeping_roots(t, 11, 4.2, 0.24, 55)
    climbers(t, 7, 6.0, 1.3, 56)
    return t


def giant():
    t = leafy(41, SMOOTH, ("sal_a", "fig_b", "sal_b"), dict(length=25.0, start_radius=1.02, end_radius=0.34, shape=0.85, up_attraction=0.95, resolution=0.8, randomness=0.2),
              (dict(length=11.0, start=0.62, end=1.0, density=1.6, start_angle=62, start_radius=0.42, randomness=0.6, up=0.22, flatness=0.2, weight=2.6, stiff=0.5, split=0.35, split_angle=40, resolution=1.1, break_chance=0.0, spread=18.0),
               dict(length=4.4, start=0.34, end=0.97, density=0.62, start_angle=48, start_radius=0.42, randomness=0.6, up=0.3, flatness=0.35, weight=2.0, stiff=0.4, split=0.3, resolution=1.4, break_chance=0.0),
               dict(length=1.4, start=0.30, end=1.0, density=1.05, start_angle=50, start_radius=0.4, randomness=0.4, up=0.3, flatness=0.3, weight=1.5, split=0.0, resolution=2.0, break_chance=0.0)),
              sides=64, flare=ribs(7, 2.1, 2.6, 41, 0.13, 0.05), size=1.9, dense=0.22, upto=8.0)
    creeping_roots(t, 9, 5.0, 0.30, 42)
    climbers(t, 8, 15.0, 1.6, 43)
    r = np.random.default_rng(44)
    for i, s in enumerate([s for s in t.grown if s[0] == 1][:16]):
        for k in r.uniform(0.2, 0.9, 2):
            t.twig(along(s[1], k), -UP + r.normal(0, 0.06, 3), "ivy_long", r.uniform(1.6, 2.8), 0.5, face=r.normal(0, 1, 3) * [1, 1, 0.05], droop=0.05, fold=0.1)
    return t


def conifer(seed, height, radius, reach, density, size):
    t = Tree(seed, PINE)
    r = t.r
    grown = grow(seed, dict(length=height, start_radius=radius, end_radius=0.02, shape=0.9, up_attraction=1.0, resolution=1.2, randomness=0.12))
    pts, radii, _ = trunk_line(grown[0], height, 0, 0.25, 2.5)
    t.stem(pts, radii, 0, np.clip(pts[:, 2] / height, 0, 1) ** 1.4 * 0.2, 20, ribs(6, 0.40, 0.45, seed))
    z, turn = height * 0.13, 0.0
    while z < height * 0.985:
        k = z / height
        count = int(r.integers(4, 7)) if k < 0.9 else 3
        long = (reach * (1 - k) ** 0.80 + 0.35) * (0.75 + 0.25 * min(k / 0.25, 1))
        turn += r.uniform(0.3, 1.2)
        for j in range(count):
            a = turn + j * 2 * np.pi / count + r.normal(0, 0.18)
            me = long * r.uniform(0.72, 1.12)
            q = np.array([np.interp(z + r.uniform(-0.2, 0.2), pts[:, 2], pts[:, c]) for c in range(3)])
            rise = -0.42 + 0.95 * k + r.normal(0, 0.08)     # low boughs hang, high ones climb, all tips turn up
            s = np.linspace(0, 1, 6)
            out = np.array([np.cos(a), np.sin(a), 0])
            line = q + out * (s * me)[:, None] + UP * ((rise * s + 0.22 * s ** 2.4 - 0.10 * np.sin(s * np.pi)) * me)[:, None]
            blow = 0.05 + 0.16 * k + s * 0.35
            t.stem(line, np.interp(s, [0, 1], [0.022 + 0.012 * me, 0.006]), 1, blow, 5)
            n = max(int(me * density), 2)
            across = np.array([-out[1], out[0], 0])
            for i in range(n):
                x = 0.16 + 0.80 * (i + r.random() * 0.5) / n
                side = 1 if i % 2 else -1
                go = unit(along(line, min(x + 0.1, 1)) - along(line, max(x - 0.1, 0)))
                t.twig(along(line, x), go * 0.75 + across * side * r.uniform(0.45, 0.85) - UP * r.uniform(0.0, 0.20), ("fir_a", "fir_b")[r.integers(2)], size * r.uniform(0.75, 1.1) * (0.55 + 0.45 * min(me / 2, 1)) * (1 - 0.25 * x),
                       0.1 + 0.16 * k + x * 0.35, face=UP + r.normal(0, 0.28, 3), droop=0.45, fold=0.22)
            t.twig(line[-2], line[-1] - line[-2], ("fir_a", "fir_b")[r.integers(2)], size * r.uniform(0.75, 1.0) * (0.55 + 0.45 * min(me / 2, 1)), blow[-1], face=UP + r.normal(0, 0.2, 3), droop=0.3, fold=0.2)
        z += (0.34 + 0.5 * (1 - k)) * r.uniform(0.8, 1.2) * (height / 21) ** 0.4
    for j in range(3):
        t.twig(pts[-1] - UP * 0.7, UP, "fir_a", size * 0.8, 0.4, face=[np.cos(j * 2.1), np.sin(j * 2.1), 0], droop=0.0)
    for j in range(16):     # dead stubs under the crown
        z = r.uniform(0.05, 0.22) * height
        a = r.random() * 6.28
        q = np.array([np.interp(z, pts[:, 2], pts[:, c]) for c in range(3)])
        long = r.uniform(0.3, 1.3)
        t.stem([q, q + np.array([np.cos(a), np.sin(a), -0.1]) * long * 0.6, q + np.array([np.cos(a), np.sin(a), -0.3]) * long], [0.022, 0.014, 0.004], 2, [0.02, 0.05, 0.1], 4)
    return t


def palm(seed, height, lean, count, radius, long):
    t = Tree(seed, PALM)
    r = t.r
    k = np.linspace(0, 1, 30)
    line = np.stack([lean * k ** 1.8, 0.25 * np.sin(k * 3), k * (height + 0.8) - 0.8], 1)
    lump = noise(seed)
    step = lambda a, y: 1 + 0.55 * np.exp(-max(y - 0.8, 0) / 0.45) + 0.05 * np.abs(np.sin(y * 9)) + 0.03 * lump(a, y)
    t.stem(line, radius * (1.1 - 0.35 * k), 0, k * 0.25, 18, step)
    top = line[-1]
    leaf = LEAVES["blade"]
    u0, v0, u1, v1 = leaf["box"]
    for i in range(count):
        turn, age = i * 2.39996 + r.normal(0, 0.1), i / (count - 1)
        out = np.array([np.cos(turn), np.sin(turn), 0])
        rise = 1.25 - 1.95 * age + r.uniform(-0.1, 0.1)
        s = np.linspace(0, 1, 9)
        size = long * r.uniform(0.85, 1.1) * (0.75 + 0.25 * min(age * 4, 1))
        pts = top + UP * 0.05 + (out * (s * (0.98 - 0.12 * age))[:, None] + UP * (s * rise * 0.8 - s ** 2 * (0.72 + 0.35 * rise))[:, None]) * size
        blow = 0.25 + 0.6 * s
        t.stem(pts, np.interp(s, [0, 0.1, 1], [0.045, 0.024, 0.005]), 1, blow, 5)
        dry = age > 0.88
        n = 34
        V, F, U, N, C = [], [], [], [], []
        for j in range(n):
            x = 0.10 + 0.89 * j / (n - 1)
            at, go = along(pts, x), unit(along(pts, min(x + 0.04, 1)) - along(pts, max(x - 0.04, 0)))
            side = unit(np.cross(go, UP))
            up = np.cross(side, go)
            wide = 0.72 * np.sin(np.clip(0.12 + 0.84 * x, 0, 1) * np.pi) ** 0.55 * long / 3.9
            for q in (1, -1):
                way = unit(go * (0.35 + 0.9 * x) + side * q + up * 0.30 + r.normal(0, 0.06, 3))
                w = wide * r.uniform(0.85, 1.1)
                flat = unit(np.cross(way, up)) * 0.021 * (1.25 if dry else 1)
                sag = 0.30 + 0.35 * age + r.uniform(0, 0.15)
                p = [at, at + way * w * 0.55 - UP * w * 0.10 * sag, at + way * w - UP * w * 0.75 * sag]
                b = len(V)
                for m, (c, thin) in enumerate(zip(p, (0.6, 1.0, 0.12))):
                    V += [c - flat * thin, c + flat * thin]
                    U += [[u0 + (u1 - u0) * 0.485, v0 + (v1 - v0) * (0.05 + 0.44 * m)], [u0 + (u1 - u0) * 0.515, v0 + (v1 - v0) * (0.05 + 0.44 * m)]]
                    N += [unit(up * 0.9 + UP * 0.35 + way * 0.2)] * 2
                    C += [[0.25 + 0.6 * x + 0.1 * m / 2, 0.25 + 0.35 * m, np.clip(0.55 + 0.45 * x - 0.15 * age, 0.35, 1), 1.0 if dry else r.uniform(0.2, 0.75)]] * 2
                F += [[b, b + 1, b + 3, b + 2], [b + 2, b + 3, b + 5, b + 4]]
        t.patches.append((False, (np.array(V), F, np.array(U), np.array(N), np.array(C), "leaf")))
        # the middle level takes the baked frond, folded along its stalk
        e = LEAVES["palm"]
        V, U, N, C, F = [], [], [], [], []
        for j in range(4):
            x = j / 3
            at, go = along(pts, x), unit(along(pts, min(x + 0.06, 1)) - along(pts, max(x - 0.06, 0)))
            side = unit(np.cross(go, UP))
            up = np.cross(side, go)
            for q in (-1, 0, 1):
                V.append(at + side * q * 0.72 * long / 3.9 + up * (0.24 * abs(q) - 0.10 * age * abs(q)))
                U.append([e["box"][0] + (e["box"][2] - e["box"][0]) * (0.5 + 0.49 * q), e["box"][1] + (e["box"][3] - e["box"][1]) * (0.06 + 0.93 * x)])
                N.append(unit(up + UP * 0.4 - side * q * 0.2))
                C.append([0.25 + 0.6 * x, 0.3 + 0.3 * abs(q), np.clip(0.6 + 0.4 * x - 0.15 * age, 0.35, 1), 1.0 if dry else 0.5])
            if j:
                b = (j - 1) * 3
                F += [[b, b + 1, b + 4, b + 3], [b + 1, b + 2, b + 5, b + 4]]
        t.patches.append(("only", (np.array(V), F, np.array(U), np.array(N), np.array(C), "leaf")))
    for i in range(7):      # nuts
        a = i * 0.9
        q, k = top + np.array([np.cos(a) * 0.21, np.sin(a) * 0.21, -0.20 - 0.08 * (i % 2)]), np.linspace(0.05, np.pi - 0.05, 7)
        t.stem(np.stack([k * 0, k * 0, -np.cos(k) * 0.13], 1) + q, np.sin(k) * 0.115, 2, np.full(7, 0.25), 9)
    return t


def bare(seed):
    t = Tree(seed, FURROWED)
    grown = grow(seed, dict(length=9.5, start_radius=0.44, end_radius=0.09, shape=0.6, up_attraction=0.55, resolution=2.0, randomness=0.9),
                 dict(length=5.0, start=0.34, end=0.98, density=1.1, start_angle=52, start_radius=0.42, randomness=1.3, up=0.12, flatness=0.1, weight=1.0, stiff=0.6, split=0.45, split_angle=45, resolution=2.2, break_chance=0.02),
                 dict(length=2.2, start=0.25, end=0.97, density=1.5, start_angle=50, start_radius=0.40, randomness=1.3, up=0.1, flatness=0.1, weight=1.0, stiff=0.6, split=0.4, split_angle=45, resolution=2.6, break_chance=0.06),
                 dict(length=0.8, start=0.2, end=0.97, density=1.7, start_angle=48, start_radius=0.45, randomness=1.0, up=0.1, flatness=0.1, weight=0.5, split=0.1, resolution=3.0, break_chance=0.05))
    pts, radii, _ = trunk_line(grown[0], 9.5, 0, 0.2, 3.0)
    t.stem(pts, radii, 0, pts[:, 2] / 9.5 * 0.06, 26, ribs(6, 0.8, 0.6, seed, 0.2, 0.08))
    for level, p, rad, on, node in grown[1:]:
        run = np.linspace(0, 1, len(p))
        t.stem(p, rad * (1 + 0.5 * np.exp(-run * 6)), level, 0.04 + 0.07 * level + 0.12 * run, None if level < 3 else 3)
    creeping_roots(t, 6, 1.8, 0.13, seed)
    return t


wide = dict(up=0.22, weight=3.0, stiff=0.35, break_chance=0.0)
TREES = {
    "sal": (lambda: leafy(11, BROWN, ("sal_a", "sal_b"), dict(length=17.5, start_radius=0.36, end_radius=0.05, shape=0.8, up_attraction=0.95, resolution=1.5, randomness=0.28),
            (dict(wide, length=6.0, start=0.42, end=0.98, density=2.7, start_angle=54, start_radius=0.42, randomness=0.5, flatness=0.1, split=0.25, split_angle=35, resolution=1.6, up=0.38, crown="Hemispherical"),
             dict(wide, length=2.5, start=0.18, end=0.97, density=1.7, start_angle=45, start_radius=0.42, randomness=0.5, flatness=0.25, split=0.2, resolution=2.0, up=0.3),
             dict(wide, length=0.8, start=0.15, end=1.0, density=2.9, start_angle=48, start_radius=0.4, randomness=0.3, flatness=0.2, split=0.0, resolution=3.0)), size=1.12), dict(thin=3, grow=1.62)),
    "broad": (lambda: leafy(23, FURROWED, ("heart_a", "heart_a", "heart_b"), dict(length=8.8, start_radius=0.42, end_radius=0.10, shape=0.6, up_attraction=0.5, resolution=1.8, randomness=0.9),
              (dict(wide, length=6.6, start=0.27, end=0.98, density=2.1, start_angle=56, start_radius=0.48, randomness=0.7, flatness=0.2, split=0.35, split_angle=40, resolution=1.6, up=0.30),
               dict(wide, length=2.7, start=0.20, end=0.97, density=1.7, start_angle=46, start_radius=0.42, randomness=0.6, flatness=0.3, split=0.25, resolution=2.0),
               dict(wide, length=0.9, start=0.20, end=1.0, density=2.6, start_angle=48, start_radius=0.4, randomness=0.3, flatness=0.25, split=0.0, resolution=3.0)), size=1.2), dict(thin=3, grow=1.62)),
    "broad2": (lambda: leafy(37, FURROWED, ("jac_a",), dict(length=6.0, start_radius=0.30, end_radius=0.12, shape=0.6, up_attraction=0.4, resolution=2.0, randomness=1.2),
               (dict(wide, length=6.6, start=0.40, end=0.99, density=2.0, start_angle=48, start_radius=0.52, randomness=0.7, flatness=0.25, split=0.4, split_angle=42, resolution=1.6, up=0.36),
                dict(wide, length=2.4, start=0.28, end=0.97, density=1.7, start_angle=48, start_radius=0.42, randomness=0.6, flatness=0.6, split=0.25, resolution=2.0, up=0.2),
                dict(wide, length=0.8, start=0.25, end=1.0, density=2.4, start_angle=50, start_radius=0.4, randomness=0.3, flatness=0.6, split=0.0, resolution=3.0)), size=1.25, tilt=0.55), dict(thin=3, grow=1.62)),
    "giant": (giant, dict(thin=4, grow=1.8)),
    "banyan": (banyan, dict(thin=4, grow=1.8)),
    "pine": (lambda: conifer(61, 21.0, 0.31, 5.2, 2.6, 1.45), dict(thin=3, grow=1.55)),
    "pine2": (lambda: conifer(67, 14.0, 0.23, 4.0, 2.7, 1.25), dict(thin=3, grow=1.55)),
    "palm": (lambda: palm(71, 10.5, 2.2, 21, 0.17, 3.9), {}),
    "palm2": (lambda: palm(79, 7.5, -1.4, 18, 0.16, 3.4), {}),
    "bare": (lambda: bare(87), dict(max_level=2)),
}


def patches_for(t, lod):
    """The palm swaps its leaflets for baked fronds in the middle level."""
    t.patches = [(p[0] if p[0] != "only" else True, p[1]) for p in t.all if (p[0] == "only") == bool(lod) or p[0] is True and lod]


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    look = Path(args[args.index("--look") + 1]) if "--look" in args else None
    names = [a for a in args if a in TREES] or list(TREES)
    clear()
    addon_utils.enable("bl_ext.blender_org.modular_tree", default_set=False)
    objects, tris = {}, lambda o: sum(len(p.vertices) - 2 for p in o.data.polygons)
    for name in names:
        make, low = TREES[name]
        t = make()
        t.all = t.patches
        pair = []
        for lod in (0, 1):
            patches_for(t, lod)
            if lod == 0:
                t.patches = [p for p in t.all if p[0] != "only"]
            pair.append(t.build(name, lod, **(low if lod else {})))
        patches_for(t, 1)
        if t.cards:
            t.patches = []
        pair.append(t.build(name, 2, **dict(low, thin=low.get("thin", 3) * 2, grow=low.get("grow", 1.6) * 1.12, max_level=min(low.get("max_level", 1), 1), thinnest=0.07)))
        objects[name] = pair
        v = np.empty(len(pair[0].data.vertices) * 3)
        pair[0].data.vertices.foreach_get("co", v)
        v = v.reshape(-1, 3)
        print(f"{name:8s} near {tris(pair[0]):6d} middle {tris(pair[1]):5d} shadow {tris(pair[2]):5d} twigs {len(t.cards):5d} high {v[:, 2].max():.1f} wide {np.percentile(np.abs(v[:, :2]), 99):.1f} foot {t.stems[0]['radii'][0]:.2f}  {time.time() - T0:.1f}s")
    if look:
        import tree_pictures
        tree_pictures.look(objects, look)
    else:
        export(GAME / "models/nature/trees.glb", [o for k in objects for o in objects[k]])
        if "--no-cards" not in args:
            import tree_pictures
            tree_pictures.cards(objects)
    print("done", round(time.time() - T0, 1), "s")
