"""Kit for the props: shapes from points, normals, UVs, vertex colour and binary glTF.

Stone and other carved bodies come from carve.py, which returns the same Part.
A Part is one closed body (or an open sheet) of one material. +Y is up, -Z the front, metres.
Faces run counter-clockwise seen from outside. Python's standard library only.
"""
import json
import math
import random
import struct
from dataclasses import dataclass

MATERIALS = ("stone", "carved", "gold", "metal", "wood", "bark", "cloth", "bone", "clay", "leaf", "glow", "water")
TAU = 2 * math.pi


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def unit(a):
    d = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2])
    return (a[0] / d, a[1] / d, a[2] / d) if d > 1e-12 else (0.0, 1.0, 0.0)


# Noise

_rand = random.Random(20)
_PERM = list(range(256))
_rand.shuffle(_PERM)
_PERM += _PERM
_VALUE = [_rand.uniform(-1, 1) for _ in range(512)]


def noise(x, y, z):
    """Smooth value noise from -1 to 1, one lump per unit."""
    i, j, k = math.floor(x), math.floor(y), math.floor(z)
    x -= i
    y -= j
    z -= k
    x = x * x * (3 - 2 * x)
    y = y * y * (3 - 2 * y)
    z = z * z * (3 - 2 * z)
    p, v = _PERM, _VALUE
    a = p[i & 255]
    b = p[(i + 1) & 255]
    j &= 255
    k &= 255
    j1 = (j + 1) & 255
    aa, ab, ba, bb = p[a + j] + k, p[a + j1] + k, p[b + j] + k, p[b + j1] + k
    n0 = v[aa] + x * (v[ba] - v[aa])
    n1 = v[ab] + x * (v[bb] - v[ab])
    n2 = v[aa + 1] + x * (v[ba + 1] - v[aa + 1])
    n3 = v[ab + 1] + x * (v[bb + 1] - v[ab + 1])
    n0 += y * (n1 - n0)
    n2 += y * (n3 - n2)
    return n0 + z * (n2 - n0)


def fbm(x, y, z, octaves=3):
    total, size = 0.0, 1.0
    for _ in range(octaves):
        total += size * noise(x, y, z)
        x, y, z, size = x * 2.03 + 17.1, y * 2.03 + 5.3, z * 2.03 + 9.7, size * 0.5
    return total


# Part

class Part:
    """v: points, f: triangles. n and uv hold one entry per corner (three per triangle), or None."""

    def __init__(self, v, f, mat="stone", tint=0.5, crease=35, uv=None, field=None, eps=0.002, detail=1.0):
        self.v, self.f, self.mat, self.tint, self.crease = v, f, mat, tint, crease
        self.n, self.uv = None, uv
        self.field, self.eps = field, eps    # the carved shape itself, for exact normals
        self.detail = detail                 # above 1 simplify() leaves it more triangles; a number or f(x, y, z)

    def like(self, v, f, uv=None, field=None):
        return Part(v, f, self.mat, self.tint, self.crease, uv, field, self.eps, self.detail)

    def dye(self, tint):
        self.tint = tint
        return self

    def moved(self, x=0.0, y=0.0, z=0.0):
        g = self.field
        out = self.like([(p[0] + x, p[1] + y, p[2] + z) for p in self.v], self.f, self.uv,
                        g and (lambda a, b, c: g(a - x, b - y, c - z)))
        out.n = self.n
        return out

    def turned(self, degrees, axis="y"):
        """Turn round an axis through the origin, counter-clockwise when the axis points at you."""
        c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
        if axis == "x":
            def go(p, s=s): return (p[0], c * p[1] - s * p[2], s * p[1] + c * p[2])
        elif axis == "y":
            def go(p, s=s): return (c * p[0] + s * p[2], p[1], -s * p[0] + c * p[2])
        else:
            def go(p, s=s): return (c * p[0] - s * p[1], s * p[0] + c * p[1], p[2])
        g = self.field
        out = self.like([go(p) for p in self.v], self.f, self.uv, g and (lambda x, y, z: g(*go((x, y, z), -s))))
        out.n = self.n and [go(n) for n in self.n]
        return out

    def scaled(self, x, y=None, z=None):
        y, z = x if y is None else y, x if z is None else z
        return self.like([(p[0] * x, p[1] * y, p[2] * z) for p in self.v], self.f)

    def bent(self, fn):
        """Move every point through fn(x, y, z) -> (x, y, z)."""
        return self.like([fn(*p) for p in self.v], self.f, self.uv)

    def mirrored(self, axis="x"):
        a = "xyz".index(axis)
        v = [tuple(-c if i == a else c for i, c in enumerate(p)) for p in self.v]
        uv = self.uv and [c for i in range(0, len(self.uv), 3) for c in (self.uv[i], self.uv[i + 2], self.uv[i + 1])]
        return self.like(v, [(p, r, q) for p, q, r in self.f], uv)

    def displaced(self, fn):
        """Push every point out along its normal by fn(x, y, z) metres."""
        acc = [(0.0, 0.0, 0.0)] * len(self.v)
        for t in self.f:
            n = cross(sub(self.v[t[1]], self.v[t[0]]), sub(self.v[t[2]], self.v[t[0]]))
            for i in t:
                acc[i] = (acc[i][0] + n[0], acc[i][1] + n[1], acc[i][2] + n[2])
        out = []
        for p, n in zip(self.v, acc):
            n, d = unit(n), fn(*p)
            out.append((p[0] + n[0] * d, p[1] + n[1] * d, p[2] + n[2] * d))
        return self.like(out, self.f, self.uv)

    def divided(self, longest):
        """Split edges until none is longer than `longest`, so that displaced() has points to move."""
        v, f = list(self.v), self.f
        while True:
            mid, out = {}, []
            for t in f:
                e = [None] * 3
                for i in range(3):
                    a, b = t[i], t[(i + 1) % 3]
                    if math.dist(v[a], v[b]) > longest:
                        key = (min(a, b), max(a, b))
                        if key not in mid:
                            mid[key] = len(v)
                            v.append(tuple((p + q) / 2 for p, q in zip(v[a], v[b])))
                        e[i] = mid[key]
                a, b, c = t
                x, y, z = e
                cut = sum(m is not None for m in e)
                if cut == 0:
                    out.append(t)
                elif cut == 3:
                    out += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]
                else:
                    while x is None or (cut == 2 and z is not None):
                        a, b, c, x, y, z = b, c, a, y, z, x
                    out += [(a, x, c), (x, b, c)] if cut == 1 else [(x, b, y), (a, x, y), (a, y, c)]
            f = out
            if not mid:
                return self.like(v, f)


def spread(part, places, tint=0.12, seed=1):
    """Copies at (x, y, z, turn in degrees, scale), each with its own tint."""
    rnd, out = random.Random(seed), []
    for x, y, z, turn, size in places:
        copy = part if size == 1 else part.scaled(size)
        out.append(copy.turned(turn).moved(x, y, z).dye(min(1, max(0, part.tint + rnd.uniform(-tint, tint)))))
    return out


# Shapes

def _fill(points):
    """Triangles over a flat outline, as indices. The outline runs counter-clockwise round its normal."""
    n = [0.0, 0.0, 0.0]
    for p, q in zip(points, points[1:] + points[:1]):
        c = cross(p, q)
        n = [n[i] + c[i] for i in range(3)]
    n = unit(n)

    def turn(a, b, c):
        return dot(cross(sub(points[b], points[a]), sub(points[c], points[a])), n)

    left, out = list(range(len(points))), []
    while len(left) > 3:
        best = None
        for i in range(len(left)):
            a, b, c = left[i - 1], left[i], left[(i + 1) % len(left)]
            area = turn(a, b, c)
            if area <= 1e-14:
                continue
            if any(turn(a, b, p) >= 0 and turn(b, c, p) >= 0 and turn(c, a, p) >= 0 for p in left if p not in (a, b, c)):
                continue
            shape = area / max(math.dist(points[a], points[c]), 1e-9) ** 2
            if best is None or shape > best[0]:
                best = (shape, i, (a, b, c))
        if best is None:    # only slivers left
            best = (0, 1, (left[0], left[1], left[2]))
        out.append(best[2])
        left.pop(best[1])
    out.append(tuple(left))
    return out


def loft(rings, loop=False, caps=True, **kw):
    """Skin over rings of equally many points. Seen from outside a ring runs left to right, the next ring lies above.
    Points at the same place are welded, so a ring may shrink to a point."""
    v, index, f, uv = [], {}, [], []

    def add(p):
        key = (round(p[0], 6), round(p[1], 6), round(p[2], 6))
        if key not in index:
            index[key] = len(v)
            v.append(p)
        return index[key]

    ids = [[add(p) for p in ring] for ring in rings]
    m, up = len(rings[0]), 0.0
    wide = max(rings, key=lambda r: sum(math.dist(r[j], r[j - 1]) for j in range(m)))
    along = [0.0]
    for j in range(m):
        along.append(along[-1] + math.dist(wide[j], wide[(j + 1) % m]) / 2)
    for i in range(len(rings) if loop else len(rings) - 1):
        k = (i + 1) % len(rings)
        step = sum(math.dist(rings[i][j], rings[k][j]) for j in range(m)) / m / 2
        for j in range(m):
            q = (j + 1) % m
            quad = [(ids[i][j], (along[j], up)), (ids[i][q], (along[j + 1], up)),
                    (ids[k][q], (along[j + 1], up + step)), (ids[k][j], (along[j], up + step))]
            cut = (0, 1, 2, 0, 2, 3)
            if math.dist(v[quad[0][0]], v[quad[2][0]]) > math.dist(v[quad[1][0]], v[quad[3][0]]) + 1e-9:
                cut = (0, 1, 3, 1, 2, 3)
            for t in (cut[:3], cut[3:]):
                a, b, c = (quad[x][0] for x in t)
                if a != b and b != c and a != c:
                    f.append((a, b, c))
                    uv += [quad[x][1] for x in t]
        up += step
    if caps and not loop:
        for ring, flip in ((ids[0], True), (ids[-1], False)):
            ring = [p for j, p in enumerate(ring) if p != ring[j - 1]]
            if len(ring) < 3:
                continue
            pts = [v[p] for p in ring]
            x = unit(sub(pts[1], pts[0]))
            n = unit(cross(x, sub(pts[len(pts) // 2], pts[0])))
            y = cross(n, x)
            for t in _fill(pts):
                t = t[::-1] if flip else t
                f.append(tuple(ring[i] for i in t))
                uv += [(dot(sub(pts[i], pts[0]), x) / 2, dot(sub(pts[i], pts[0]), y) / 2) for i in t]
    return Part(v, f, uv=uv, **kw)


def lathe(profile, sides=24, relief=None, **kw):
    """Turn (radius, height) points, foot first, round Y. relief(angle, height, radius) adds to the radius."""
    rings = []
    for r, y in profile:
        ring = []
        for j in range(sides):
            a = TAU * j / sides
            q = r + (relief(a, y, r) if relief and r > 0 else 0)
            ring.append((q * math.sin(a), y, q * math.cos(a)))
        rings.append(ring)
    return loft(rings, **kw)


def circle(radius, sides=12, turn=0.0):
    return [(radius * math.cos(TAU * i / sides + turn), radius * math.sin(TAU * i / sides + turn)) for i in range(sides)]


def spline(points, steps=6, loop=False):
    """A smooth curve through the points (any number of coordinates)."""
    n, out = len(points), []
    for i in range(n if loop else n - 1):
        p = [points[(i + k) % n] if loop else points[min(max(i + k, 0), n - 1)] for k in (-1, 0, 1, 2)]
        for s in range(steps):
            t = s / steps
            out.append(tuple(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3)
                             for a, b, c, d in zip(*p)))
    return out if loop else out + [tuple(points[-1])]


def sweep(path, section, size=None, twist=0.0, loop=False, side=None, **kw):
    """Carry a flat section (counter-clockwise (a, b) points) along a path without needless twist.
    size(t) scales it, a number or a pair; twist is in degrees over the whole length; a points to `side` at the start."""
    n, rings = len(path), []
    tangents = []
    for i in range(n):
        a = path[i - 1] if loop or i else path[0]
        b = path[(i + 1) % n] if loop or i < n - 1 else path[-1]
        tangents.append(unit(sub(b, a)))
    t = tangents[0]
    ref = side or ((1.0, 0.0, 0.0) if abs(t[0]) < 0.8 else (0.0, 0.0, 1.0))
    u = unit(sub(ref, tuple(t[i] * dot(ref, t) for i in range(3))))
    frames = []
    for t in tangents:
        u = unit(sub(u, tuple(t[i] * dot(u, t) for i in range(3))))
        frames.append((u, cross(t, u)))
    if loop:    # share out the turn that is left when the ring closes
        t, (u0, w0) = tangents[0], frames[0]
        last = unit(sub(u, tuple(t[i] * dot(u, t) for i in range(3))))
        twist -= math.degrees(math.atan2(dot(last, w0), dot(last, u0)))
    for i, (p, (u, w)) in enumerate(zip(path, frames)):
        s = i / (n if loop else n - 1)
        k = size(s) if size else 1.0
        kx, ky = k if isinstance(k, tuple) else (k, k)
        c, d = math.cos(math.radians(twist * s)), math.sin(math.radians(twist * s))
        rings.append([tuple(p[q] + u[q] * (a * kx * c - b * ky * d) + w[q] * (a * kx * d + b * ky * c) for q in range(3))
                      for a, b in section])
    return loft(rings, loop=loop, **kw)


def tube(path, radius, sides=10, **kw):
    """A round rod. radius is a number or a function of the way along, 0 to 1."""
    if callable(radius):
        return sweep(path, circle(1.0, sides), size=radius, **kw)
    return sweep(path, circle(radius, sides), **kw)


def box(x, y, z, bevel=0.0, steps=1, **kw):
    """A block standing on y = 0, its edges cut (steps 1) or rounded (steps 2 and more)."""
    hx, hz, rings = x / 2, z / 2, []
    if bevel <= 0:
        outline = [(-hx, hz), (hx, hz), (hx, -hz), (-hx, -hz)]
        return loft([[(a, h, b) for a, b in outline] for h in (0.0, y)], **kw)
    turns = [math.pi / 2 * i / steps for i in range(steps + 1)]
    levels = [(bevel - bevel * math.cos(a), bevel * math.sin(a)) for a in turns]
    levels += [(y - h, r) for h, r in reversed(levels)]
    for h, r in levels:
        ring = []
        for sx, sz, start in ((1, 1, 0), (1, -1, 1), (-1, -1, 2), (-1, 1, 3)):
            for a in turns:
                a += start * math.pi / 2
                ring.append((sx * (hx - bevel) + r * math.sin(a), h, sz * (hz - bevel) + r * math.cos(a)))
        rings.append(ring)
    return loft(rings, **kw)


def prism(outline, depth, bevel=0.0, **kw):
    """A flat outline ((x, y), counter-clockwise seen from +Z) made `depth` thick round z = 0, its rims cut."""
    def inset(d):
        out = []
        for i, p in enumerate(outline):
            a, b = outline[i - 1], outline[(i + 1) % len(outline)]
            e, g = unit((p[0] - a[0], p[1] - a[1], 0)), unit((b[0] - p[0], b[1] - p[1], 0))
            k = max(1 + e[0] * g[0] + e[1] * g[1], 0.3)
            out.append((p[0] - d * (e[1] + g[1]) / k, p[1] + d * (e[0] + g[0]) / k))
        return out
    h, flat = depth / 2, list(outline)
    if bevel <= 0:
        return loft([[(x, y, z) for x, y in flat] for z in (-h, h)], **kw)
    small = inset(bevel)
    return loft([[(x, y, z) for x, y in o] for o, z in ((small, -h), (flat, bevel - h), (flat, h - bevel), (small, h))], **kw)


def petal(curve, width, thick, cup=0.0, face=1, across=8, along=12, **kw):
    """One free lotus petal over +Z. curve is its middle line as (out, up) points from root to tip. It is `thick` at the
    rib, swells by `cup` towards the side it shows: down and out for face 1, up and in for face -1."""
    line, rings = spline(curve, 8), []
    way = [0.0]
    for p, q in zip(line, line[1:]):
        way.append(way[-1] + math.dist(p, q))
    for i in range(along + 1):
        v = 1 - (1 - i / along) ** 1.4      # closer together at the tip
        k = max(1, next((n for n, w in enumerate(way) if w >= v * way[-1] - 1e-9), len(way) - 1))
        t = (v * way[-1] - way[k - 1]) / (way[k] - way[k - 1])
        p, q = line[k - 1], line[k]
        out, up = p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t
        step = math.dist(p, q)
        nz, ny = (q[1] - p[1]) / step, -(q[0] - p[0]) / step
        if i == along:
            rings.append([(0.0, up, out)] * (2 * across + 2))
            continue
        k = (v - 0.45) / 0.55
        wide = width / 2 * (0.7 + 0.3 * math.sin(math.pi / 2 * v / 0.45) if k < 0 else (1 - k * k) ** 0.85)
        slim = 1 - 0.45 * v
        show, back = [], []
        for j in range(across + 1):
            u = 2 * j / across - 1
            body = thick / 2 * slim * (0.45 + 0.55 * math.sqrt(1 - u * u))
            swell = cup * (1 - u * u) * min(1.0, 4 * (1 - v))
            rib = thick * 0.5 * max(0.0, 1 - abs(u) * across / 2) * (1 - v)
            rim = thick * 0.3 * slim * (abs(abs(u) - 1 + 2 / across) < 1e-6)
            show.append((u * wide, swell + body + rib + rim))
            back.append((u * wide, swell - body))
        high, low = (show, back) if face > 0 else ([(x, -o) for x, o in back], [(x, -o) for x, o in show])
        rings.append([(x, up + ny * o, out + nz * o) for x, o in high + low[::-1]])
    return loft(rings, **kw)


def arch(inner, outer, depth, stones, bevel=0.01, joint=0.004, start=0.0, end=180.0, **kw):
    """The wedge stones of a round arch about the origin, from +X over the top, one Part each."""
    out = []
    for i in range(stones):
        a, b = (math.radians(start + (end - start) * (i + k) / stones) for k in (0, 1))
        a, b = a + joint / inner / 2, b - joint / inner / 2
        turns = [a + (b - a) * k / 3 for k in range(4)]
        out.append(prism([(outer * math.cos(t), outer * math.sin(t)) for t in turns]
                         + [(inner * math.cos(t), inner * math.sin(t)) for t in reversed(turns)], depth, bevel, **kw))
    return out


# Finish: normals, UVs, shade in the corners

def smooth(part):
    """Fill part.n: corners share a normal where the surface turns less than part.crease. Large faces count more, so a
    chip in the edge of a flat stone does not smudge the shading of the whole face."""
    v, raw, weight, at = part.v, [], [], [[] for _ in part.v]
    g, e = part.field, part.eps
    for t in part.f:
        p = [v[i] for i in t]
        turned = cross(sub(p[1], p[0]), sub(p[2], p[0]))
        flat, size = unit(turned), math.hypot(*turned)
        mid = [sum(q[i] for q in p) / 3 for i in range(3)]
        for i in range(3):
            n = flat
            if g:
                x, y, z = (p[i][k] + 0.2 * (mid[k] - p[i][k]) for k in range(3))
                a, b, c, d = g(x + e, y - e, z - e), g(x - e, y - e, z + e), g(x - e, y + e, z - e), g(x + e, y + e, z + e)
                n = unit((a - b - c + d, -a - b + c + d, -a + b - c + d))
                if dot(n, flat) < 0.55:
                    n = flat
            s, r = unit(sub(p[(i + 1) % 3], p[i])), unit(sub(p[(i + 2) % 3], p[i]))
            at[t[i]].append(len(raw))
            raw.append(n)
            weight.append(math.acos(max(-1.0, min(1.0, dot(s, r)))) * size + 1e-12)
    limit, part.n = math.cos(math.radians(part.crease)), [None] * len(raw)
    for corners in at:
        for c in corners:
            n, x, y, z = raw[c], 0.0, 0.0, 0.0
            for o in corners:
                m = raw[o]
                if n[0] * m[0] + n[1] * m[1] + n[2] * m[2] >= limit:
                    w = weight[o]
                    x += m[0] * w
                    y += m[1] * w
                    z += m[2] * w
            part.n[c] = unit((x, y, z))
    return part


def unwrap(part, how="box"):
    """Fill part.uv in metres (1 UV = 2 m): "box" lays it on from six sides, "round" wraps it about Y."""
    uv, size = [], 1.0
    if how == "round":
        size = math.sqrt(sum(p[0] ** 2 + p[2] ** 2 for p in part.v) / len(part.v))
    for t in part.f:
        p = [part.v[i] for i in t]
        n = cross(sub(p[1], p[0]), sub(p[2], p[0]))
        a, b, c = abs(n[0]), abs(n[1]), abs(n[2])
        if b > 1.2 * max(a, c):
            uv += [(q[0] / 2, q[2] / 2) for q in p]
        elif how == "round":
            turn = [math.atan2(q[0], q[2]) for q in p]
            turn = [w + TAU if max(turn) - w > math.pi else w for w in turn]
            uv += [(w * size / 2, -q[1] / 2) for w, q in zip(turn, p)]
        elif a > c:
            uv += [(-q[2] / 2 if n[0] > 0 else q[2] / 2, -q[1] / 2) for q in p]
        else:
            uv += [(q[0] / 2 if n[2] > 0 else -q[0] / 2, -q[1] / 2) for q in p]
    part.uv = uv
    return part


class DepthMap:
    """What a far eye in direction d sees of the triangles: for each cell the height towards d."""

    def __init__(self, points, faces, d, cells):
        d = unit(d)
        u = unit(cross((0.0, 1.0, 0.0) if abs(d[1]) < 0.9 else (1.0, 0.0, 0.0), d))
        w = cross(d, u)
        flat = [(p[0] * u[0] + p[1] * u[1] + p[2] * u[2], p[0] * w[0] + p[1] * w[1] + p[2] * w[2],
                 p[0] * d[0] + p[1] * d[1] + p[2] * d[2]) for p in points]
        x0, y0 = min(p[0] for p in flat), min(p[1] for p in flat)
        span = max(max(p[0] for p in flat) - x0, max(p[1] for p in flat) - y0) + 1e-6
        k = (cells - 3) / span
        flat = [((x - x0) * k + 1, (y - y0) * k + 1, h) for x, y, h in flat]
        grid = [-1e9] * (cells * cells)
        ceil = math.ceil
        for a, b, c in faces:
            ax, ay, ah = flat[a]
            bx, by, bh = flat[b]
            cx, cy, ch = flat[c]
            area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
            if -1e-9 < area < 1e-9:
                continue
            hx = ((bh - ah) * (cy - ay) - (ch - ah) * (by - ay)) / area
            hy = ((ch - ah) * (bx - ax) - (bh - ah) * (cx - ax)) / area
            if ay > by:
                ax, ay, ah, bx, by, bh = bx, by, bh, ax, ay, ah
            if by > cy:
                bx, by, bh, cx, cy, ch = cx, cy, ch, bx, by, bh
            if ay > by:
                ax, ay, ah, bx, by, bh = bx, by, bh, ax, ay, ah
            for y in range(ceil(ay), ceil(cy)):
                l = ax + (cx - ax) * (y - ay) / (cy - ay)
                r = ax + (bx - ax) * (y - ay) / (by - ay) if y < by else bx + (cx - bx) * (y - by) / (cy - by)
                if l > r:
                    l, r = r, l
                l, r = ceil(l), ceil(r)
                h = ah + hx * (l - ax) + hy * (y - ay)
                for i in range(y * cells + l, y * cells + r):
                    if h > grid[i]:
                        grid[i] = h
                    h += hx
        self.d, self.u, self.w, self.x0, self.y0, self.k, self.cells, self.grid = d, u, w, x0, y0, k, cells, grid

    def above(self, x, y, z):
        """How far the first surface towards d lies above this point (negative: nothing above)."""
        u, w, d = self.u, self.w, self.d
        i = int((x * u[0] + y * u[1] + z * u[2] - self.x0) * self.k + 1.5)
        j = int((x * w[0] + y * w[1] + z * w[2] - self.y0) * self.k + 1.5)
        if 0 <= i < self.cells and 0 <= j < self.cells:
            return self.grid[j * self.cells + i] - (x * d[0] + y * d[1] + z * d[2])
        return -1e9


def shades(spots, points, faces, reach, ground, turns=44, cells=440):
    """Shade in the corners for (point, normal) pairs: 0 in the open, 1 where little sky gets in."""
    dark, light = [0.0] * len(spots), [1e-6] * len(spots)
    for i in range(turns):
        y = 1 - (2 * i + 1) / turns
        r, a = math.sqrt(1 - y * y), i * 2.399963
        d = (r * math.cos(a), y, r * math.sin(a))
        m = DepthMap(points, faces, d, cells)
        cell = 1 / m.k
        for s, (p, n) in enumerate(spots):
            c = n[0] * d[0] + n[1] * d[1] + n[2] * d[2]
            if c < 0.08:
                continue
            light[s] += c
            far = m.above(p[0] + n[0] * cell, p[1] + n[1] * cell, p[2] + n[2] * cell)
            if far < cell * (0.6 + math.sqrt(1 - min(c * c, 1.0)) / c):
                far = 1e9
            if ground and y < 0:
                far = min(far, max(p[1], 0) / -y)
            if far < 1e8:
                dark[s] += c / (1 + (far / reach) ** 2)
    return [min(1.0, d / w) for d, w in zip(dark, light)]


# Writing

@dataclass
class Prop:
    """One entry of a model file's PROPS. build() returns the Parts; the rest fills docs/props.md and the check."""
    id: str
    build: object
    what: str
    place: str
    size: tuple                 # x, y, z in metres
    most: int                   # triangles allowed
    collision: str = "none"     # box, boxes, mesh or none
    boxes: tuple = ()           # (x, y, z of the middle of the foot, size x, y, z, turn in degrees)
    origin: str = "middle of the foot"
    ground: bool = True         # it stands on the ground, which shades its foot
    reach: float = 0.15         # metres over which corners shade each other
    sheets: tuple = ()          # materials that may be open sheets
    close: tuple = ()           # close views for look.py: (x, y, z looked at, distance, turn, height in degrees)
    looked: str = ""            # what changed after looking at the pictures


def _pack(parts, reach, ground):
    """{material: (positions, normals, uvs, colours, indices)}"""
    points, faces, out = [], [], {}
    for p in parts:
        base = len(points)
        points += p.v
        faces += [(a + base, b + base, c + base) for a, b, c in p.f]
    for p in parts:
        if p.n is None:
            smooth(p)
        if p.uv is None:
            unwrap(p)
        rows, index, corner = out.setdefault(p.mat, ([], [], {}))
        corner.clear()
        for i, t in enumerate(p.f):
            for k in range(3):
                n, uv = p.n[i * 3 + k], p.uv[i * 3 + k]
                key = (t[k], round(n[0], 2), round(n[1], 2), round(n[2], 2), round(uv[0], 4), round(uv[1], 4))
                if key not in corner:
                    corner[key] = len(rows)
                    rows.append((p.v[t[k]], n, uv, p.tint))
                index.append(corner[key])
    for mat, (rows, index, _) in out.items():
        dark = shades([(r[0], r[1]) for r in rows], points, faces, reach, ground)
        out[mat] = (rows, dark, index)
    return out


def write(path, prop, parts, far=None):
    """Write <id>, <id>_far and <id>-colonly into one binary glTF file."""
    blob, views, accessors, meshes, nodes, materials = bytearray(), [], [], [], [], []

    def add(data, kind, shape, count, target, **more):
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        accessors.append({"bufferView": len(views) - 1, "componentType": kind, "count": count, "type": shape, **more})
        return len(accessors) - 1

    def floats(rows):
        return struct.pack(f"<{len(rows) * len(rows[0])}f", *(c for r in rows for c in r))

    def points(rows):
        data = floats(rows)
        flat = struct.unpack(f"<{len(rows) * 3}f", data)
        return add(data, 5126, "VEC3", len(rows), 34962, min=[min(flat[i::3]) for i in range(3)], max=[max(flat[i::3]) for i in range(3)])

    def indices(ids, count):
        wide = count > 65535
        return add(struct.pack(f"<{len(ids)}{'I' if wide else 'H'}", *ids), 5125 if wide else 5123, "SCALAR", len(ids), 34963)

    def node(name, primitives):
        meshes.append({"name": name, "primitives": primitives})
        nodes.append({"name": name, "mesh": len(meshes) - 1})

    for name, group in ((prop.id, parts), (prop.id + "_far", far)):
        if not group:
            continue
        primitives = []
        for mat, (rows, dark, ids) in sorted(_pack(group, prop.reach, prop.ground).items()):
            if mat not in materials:
                materials.append(mat)
            colour = bytes(c for r, d in zip(rows, dark) for c in (0, 0, round(d * 255), round(r[3] * 255)))
            primitives.append({"attributes": {
                "POSITION": points([r[0] for r in rows]),
                "NORMAL": add(floats([r[1] for r in rows]), 5126, "VEC3", len(rows), 34962),
                "TEXCOORD_0": add(floats([r[2] for r in rows]), 5126, "VEC2", len(rows), 34962),
                "COLOR_0": add(colour, 5121, "VEC4", len(rows), 34962, normalized=True)},
                "indices": indices(ids, len(rows)), "material": materials.index(mat)})
        node(name, primitives)
    if prop.boxes:
        rows, ids = [], []
        for x, y, z, sx, sy, sz, turn in prop.boxes:
            b = box(sx, sy, sz).turned(turn).moved(x, y, z)
            ids += [i + len(rows) for t in b.f for i in t]
            rows += b.v
        node(prop.id + "-colonly", [{"attributes": {"POSITION": points(rows)}, "indices": indices(ids, len(rows))}])
    while len(blob) % 4:
        blob.append(0)
    head = json.dumps({"asset": {"version": "2.0", "generator": "vanara-rising props"}, "scene": 0,
                       "scenes": [{"nodes": list(range(len(nodes)))}], "nodes": nodes, "meshes": meshes,
                       "materials": [{"name": m} for m in materials], "accessors": accessors, "bufferViews": views,
                       "buffers": [{"byteLength": len(blob)}]}, separators=(",", ":")).encode()
    head += b" " * (-len(head) % 4)
    with open(path, "wb") as file:
        file.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(head) + len(blob), len(head), 0x4E4F534A) + head
                   + struct.pack("<II", len(blob), 0x004E4942) + blob)
