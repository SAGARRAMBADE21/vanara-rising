"""Solid bodies for stone, cast metal and heavy wood.

A field is a function (x, y, z) -> metres to the surface, below zero inside the body. Fields are joined, cut, chipped
and roughened; carve() finds the surface as a dense closed Part; simplify() thins it to the triangle limit and keeps
triangles where the form turns. Distances only have to be right near the surface.
"""
import gc
import heapq
import math
import random

from mesh import TAU, Part, cross, noise, spline, sub, unit

_floor, _sqrt = math.floor, math.sqrt
gc.disable()    # millions of small tuples and no cycles: collecting takes a third of the time


# Fields

def ball(x0, y0, z0, r):
    return lambda x, y, z: _sqrt((x - x0) ** 2 + (y - y0) ** 2 + (z - z0) ** 2) - r


def block(x0, y0, z0, x1, y1, z1, r=0.0):
    """A box between two corners, edges rounded by r."""
    cx, cy, cz = (x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2
    hx, hy, hz = abs(x1 - x0) / 2 - r, abs(y1 - y0) / 2 - r, abs(z1 - z0) / 2 - r

    def f(x, y, z):
        a, b, c = abs(x - cx) - hx, abs(y - cy) - hy, abs(z - cz) - hz
        if a <= 0 and b <= 0 or b <= 0 and c <= 0 or a <= 0 and c <= 0:
            return max(a, b, c) - r
        return _sqrt(max(a, 0.0) ** 2 + max(b, 0.0) ** 2 + max(c, 0.0) ** 2) - r
    return f


def rod(p, q, r0, r1=None):
    """A round-ended stick from p to q, r0 thick at p and r1 at q."""
    r1 = r0 if r1 is None else r1
    px, py, pz = p
    dx, dy, dz = q[0] - px, q[1] - py, q[2] - pz
    k = 1 / (dx * dx + dy * dy + dz * dz)

    def f(x, y, z):
        x, y, z = x - px, y - py, z - pz
        t = (x * dx + y * dy + z * dz) * k
        t = 0.0 if t < 0 else 1.0 if t > 1 else t
        return _sqrt((x - dx * t) ** 2 + (y - dy * t) ** 2 + (z - dz * t) ** 2) - r0 - (r1 - r0) * t
    return f


def outline(points):
    """Distance to a closed flat outline as g(a, b), below zero inside."""
    edges = []
    for (ax, ay), (bx, by) in zip(points, points[1:] + points[:1]):
        dx, dy = bx - ax, by - ay
        if dx * dx + dy * dy > 1e-14:
            edges.append((ax, ay, dx, dy, 1 / (dx * dx + dy * dy), by))

    def g(x, y):
        best, inside = 1e18, False
        for ax, ay, dx, dy, k, by in edges:
            u, v = x - ax, y - ay
            if (ay > y) != (by > y) and u < dx * v / dy:
                inside = not inside
            t = (u * dx + v * dy) * k
            t = 0.0 if t < 0 else 1.0 if t > 1 else t
            u -= dx * t
            v -= dy * t
            d = u * u + v * v
            if d < best:
                best = d
        return -_sqrt(best) if inside else _sqrt(best)
    return g


def table(g, cell):
    """The flat function g(a, b), read from a grid that is filled when asked. Cheap where g is dear."""
    memo = {}

    def at(i, j):
        v = memo[i, j] = g(i * cell, j * cell)
        return v

    def f(a, b):
        a /= cell
        b /= cell
        i, j = _floor(a), _floor(b)
        a -= i
        b -= j
        get = memo.get
        p, q, r, s = get((i, j)), get((i + 1, j)), get((i, j + 1)), get((i + 1, j + 1))
        if p is None:
            p = at(i, j)
        if q is None:
            q = at(i + 1, j)
        if r is None:
            r = at(i, j + 1)
        if s is None:
            s = at(i + 1, j + 1)
        p += a * (q - p)
        r += a * (s - r)
        return p + b * (r - p)
    return f


def squared(x, z):
    """Like the distance from the axis, but for a square plan with worn corners."""
    x, z = x * x, z * z
    x, z = x * x, z * z
    x, z = x * x, z * z
    return (x * x + z * z) ** 0.0625


def turned(profile, cell=0.002, relief=None, plan=math.hypot):
    """A body turned round Y from (radius, height) points, foot first. relief(angle, height, radius) raises it.
    With plan=squared the same mouldings run round a square."""
    line = [p for p in profile]
    g = table(outline([(-1.0, line[0][1])] + line + [(-1.0, line[-1][1])]), cell)
    if relief is None:
        return lambda x, y, z: g(plan(x, z), y)

    def f(x, y, z):
        r = plan(x, z)
        d = g(r, y)
        return d - relief(math.atan2(x, z), y, r) if -0.1 < d < 0.1 else d
    return f


def column(sides, half, y0, y1, r=0.0, turn=0.0):
    """An upright shaft with flat sides, `half` from the axis to each side, edges rounded by r."""
    step = TAU / sides
    normals = [(math.sin(turn + i * step), math.cos(turn + i * step)) for i in range(sides)]
    side, cy, hy = 2 * (half - r) * math.tan(step / 2), (y0 + y1) / 2, abs(y1 - y0) / 2 - r

    def f(x, y, z):
        i = round((math.atan2(x, z) - turn) / step) % sides
        a, b = normals[i]
        d = x * a + z * b - half + r
        e = abs(x * b - z * a) - side / 2
        if e > 0 and d > 0:
            d = _sqrt(d * d + e * e)
        h = abs(y - cy) - hy
        if h <= 0 or d <= 0:
            return max(d, h) - r
        return _sqrt(d * d + h * h) - r
    return f


def join(*fields, soft=0.0):
    """All of them together; soft is the width of the fillet between them."""
    if soft <= 0:
        return lambda x, y, z: min([f(x, y, z) for f in fields])

    def g(x, y, z):
        d = 1e9
        for f in fields:
            e = f(x, y, z)
            h = soft - abs(d - e)
            d = min(d, e) - (h * h / (4 * soft) if h > 0 else 0)
        return d
    return g


def cut(field, *tools, soft=0.0):
    """The field with the tools taken away."""
    def g(x, y, z):
        d = field(x, y, z)
        for t in tools:
            e = -t(x, y, z)
            h = soft - abs(d - e)
            d = max(d, e)
            if h > 0:
                d += h * h / (4 * soft)
        return d
    return g


def placed(field, x=0.0, y=0.0, z=0.0, turn=0.0, tilt=0.0, lean=0.0):
    """The field leaned (degrees round Z), tilted (round X), turned (round Y), then moved."""
    cy, sy = math.cos(math.radians(turn)), math.sin(math.radians(turn))
    cx, sx = math.cos(math.radians(tilt)), math.sin(math.radians(tilt))
    cz, sz = math.cos(math.radians(lean)), math.sin(math.radians(lean))

    def f(a, b, c):
        a, b, c = a - x, b - y, c - z
        a, c = cy * a - sy * c, sy * a + cy * c
        b, c = cx * b + sx * c, -sx * b + cx * c
        a, b = cz * a + sz * b, -sz * a + cz * b
        return field(a, b, c)
    return f


def rough(field, depth, size, octaves=2):
    """Uneven stone: lumps `size` wide, `depth` high."""
    def f(x, y, z):
        d = field(x, y, z)
        if -4 * depth < d < 4 * depth:
            s, h = 1 / size, depth
            for _ in range(octaves):
                d += h * noise(x * s + 3.7, y * s, z * s)
                s *= 2.1
                h *= 0.5
        return d
    return f


def snapped(field, point, normal, depth, size, seed=0):
    """Broken off at a plane: everything on the side of the normal is gone, the face left is stepped and uneven."""
    n = unit(normal)
    px, py, pz = point
    s = 1 / size

    def f(x, y, z):
        d = field(x, y, z)
        e = (x - px) * n[0] + (y - py) * n[1] + (z - pz) * n[2]
        if e > -3 * depth:
            a, b, c = x * s + seed * 7.3, y * s, z * s
            big = noise(a, b, c)
            e += depth * (big + 0.9 * abs(noise(a * 2.2, b * 2.2 + 5, c * 2.2)) + 0.3 * noise(a * 5, b * 5, c * 5 + 3))
            if e > d:
                return e
        return d
    return f


_WAYS = [unit((a, b, c)) for a in (-1, 0, 1) for b in (-1, 0, 1) for c in (-1, 0, 1) if a or b or c]


def chipped(field, lo, hi, count, size, seed=1, only=None, sharp=0.1):
    """Take `count` shells off the edges that stick out, size = (least, most) depth in metres.
    only(x, y, z) says where; a number above 1 makes chips there more likely."""
    rnd = random.Random(seed)
    least, most = size
    found = []
    for _ in range(count * 40):
        p = [rnd.uniform(a, b) for a, b in zip(lo, hi)]
        for _ in range(5):
            d, e = field(*p), 0.002
            g = [(field(p[0] + e * (i == 0), p[1] + e * (i == 1), p[2] + e * (i == 2)) - d) / e for i in range(3)]
            k = max(g[0] ** 2 + g[1] ** 2 + g[2] ** 2, 0.2)
            p = [a - d * b / k for a, b in zip(p, g)]
        if abs(field(*p)) > 0.004 or not all(a - 0.01 <= q <= b + 0.01 for q, a, b in zip(p, lo, hi)):
            continue
        like = only(*p) if only else 1
        if not like:
            continue
        s, total, way = most * 1.2, 0.0, [0.0, 0.0, 0.0]
        for w in _WAYS:
            d = field(p[0] + w[0] * s, p[1] + w[1] * s, p[2] + w[2] * s) / s
            total += d
            way = [a + b * d for a, b in zip(way, w)]
        edge = total / len(_WAYS)
        if edge > sharp:
            found.append((edge * like * rnd.uniform(0.3, 1), p, unit(way)))
    found.sort(reverse=True)
    grid, side, kept = {}, 0.15, []
    for _, p, way in found:
        depth = least + (most - least) * rnd.random() ** 2.5
        if any(math.dist(p, q) < 2.0 * (depth + e) for q, e in kept):
            continue
        kept.append((p, depth))
        r = depth * rnd.uniform(3, 9)
        way = unit([w + rnd.uniform(-0.35, 0.35) for w in way])
        c = [a + w * (r - depth) for a, w in zip(p, way)]
        wide = 1.5 * _sqrt(2 * r * depth) + depth
        chip = (c[0], c[1], c[2], r, depth * 0.35, 1 / (depth * 2.5))
        cells = [range(_floor((a - wide) / side), _floor((a + wide) / side) + 1) for a in p]
        for i in cells[0]:
            for j in cells[1]:
                for k in cells[2]:
                    grid.setdefault((i, j, k), []).append(chip)
        if len(kept) == count:
            break

    def f(x, y, z):
        d = field(x, y, z)
        near = grid.get((_floor(x / side), _floor(y / side), _floor(z / side)))
        if near:
            for cx, cy, cz, r, h, s in near:
                e = r - _sqrt((x - cx) ** 2 + (y - cy) ** 2 + (z - cz) ** 2)
                if e > d - h:
                    e += h * noise(x * s, y * s, z * s)
                    if e > d:
                        d = e
        return d
    return f


# Profiles and relief

def bulge(p, q, out, steps=8):
    """Points on an arc from p to q that swells to the right of the way by `out` metres (left when negative)."""
    dx, dy = q[0] - p[0], q[1] - p[1]
    long = math.hypot(dx, dy)
    nx, ny = dy / long, -dx / long
    if abs(out) < 1e-9:
        return [p, q]
    half = 2 * math.atan2(2 * abs(out), long)     # half of the arc's angle
    r = long / 2 / math.sin(half)
    pts = []
    for i in range(steps + 1):
        a = -half + 2 * half * i / steps
        t = 0.5 + r * math.sin(a) / long
        h = (r * math.cos(a) - r * math.cos(half)) * (1 if out > 0 else -1)
        pts.append((p[0] + dx * t + nx * h, p[1] + dy * t + ny * h))
    return pts


def strokes(lines):
    """Relief drawn as limbs. Each line is a list of (a, b, half width, height); returns h(a, b), 0 beside them.
    Lines given later lie over the earlier ones, each limb is rounded like a body."""
    limbs = []
    for line in lines:
        fine = spline(line, 5) if len(line) > 2 else line
        limbs.append((min(p[0] - p[2] for p in fine), max(p[0] + p[2] for p in fine),
                      min(p[1] - p[2] for p in fine), max(p[1] + p[2] for p in fine), list(zip(fine, fine[1:]))))

    def h(a, b):
        best = 0.0
        for x0, x1, y0, y1, bones in limbs:
            if not (x0 <= a <= x1 and y0 <= b <= y1):
                continue
            top = 0.0
            for (px, py, r0, h0), (qx, qy, r1, h1) in bones:
                dx, dy = qx - px, qy - py
                t = ((a - px) * dx + (b - py) * dy) / (dx * dx + dy * dy + 1e-12)
                t = 0.0 if t < 0 else 1.0 if t > 1 else t
                r = r0 + (r1 - r0) * t
                k = ((a - px - dx * t) ** 2 + (b - py - dy * t) ** 2) / (r * r)
                if k < 1:
                    e = (h0 + (h1 - h0) * t) * _sqrt(1 - k * k)
                    if e > top:
                        top = e
            if top > best:
                best = top
        return best
    return h


# Surface

def carve(field, lo, hi, cell, seek=6, **kw):
    """The surface of a field as a dense closed Part, one point for each cell of `cell` metres it passes through.
    Looks for the body between lo and hi at every `seek` cells, then follows its surface; keeps the largest body."""
    ox, oy, oz = (a - cell * 0.437 for a in lo)
    row = 4096
    lay = row * row
    memo = {}

    def at(k):
        v = memo.get(k)
        if v is None:
            v = memo[k] = field(ox + (k % row) * cell, oy + (k // row % row) * cell, oz + (k // lay) * cell) or 1e-9
        return v

    size = [int((b - a) / cell / seek) + 2 for a, b in zip(lo, hi)]
    todo, seen, active = [], set(), {}
    for k in range(size[2]):
        for j in range(size[1]):
            for i in range(size[0]):
                c = (i + j * row + k * lay) * seek
                v = at(c)
                for step, last in ((1, i == size[0] - 1), (row, j == size[1] - 1), (lay, k == size[2] - 1)):
                    if not last and (v < 0) != (at(c + step * seek) < 0):
                        for s in range(seek):
                            if (at(c + s * step) < 0) != (at(c + (s + 1) * step) < 0):
                                todo.append(c + s * step)
    # corner numbers: bit 0 is x, bit 1 is y, bit 2 is z
    jump = [(n & 1) + (n >> 1 & 1) * row + (n >> 2) * lay for n in range(8)]
    faces = [(sum(1 << n for n in range(8) if (n >> a & 1) == s), (1 if s else -1) * (1, row, lay)[a])
             for a in range(3) for s in (0, 1)]
    edges = [(a, a | 1 << b) for b in range(3) for a in range(8) if not a >> b & 1]
    get = memo.get
    while todo:
        c = todo.pop()
        if c in seen:
            continue
        seen.add(c)
        v = [get(c + j) for j in jump]
        if None in v:
            v = [at(c + j) for j in jump]
        mask = 0
        for n in range(8):
            if v[n] < 0:
                mask |= 1 << n
        if mask == 0 or mask == 255:
            continue
        active[c] = v
        for m, step in faces:
            if mask & m not in (0, m) and c + step not in seen:
                todo.append(c + step)
        if c % row > 4000 or c // row % row > 4000 or c < 0:
            raise ValueError("carve: the body reaches out of lo to hi")
        if len(active) > 1500000:
            raise ValueError("carve: too many cells, use a larger one")
    if not active:
        raise ValueError("carve: nothing found between lo and hi")

    ids, points, rim = {}, [], 0.03 * cell
    for c, v in active.items():
        x = y = z = n = 0
        for a, b in edges:
            p, q = v[a], v[b]
            if (p < 0) != (q < 0):
                t = p / (p - q)
                x += (a & 1) + t * ((b & 1) - (a & 1))
                y += (a >> 1 & 1) + t * ((b >> 1 & 1) - (a >> 1 & 1))
                z += (a >> 2) + t * ((b >> 2) - (a >> 2))
                n += 1
        px, py, pz = ox + (c % row + x / n) * cell, oy + (c // row % row + y / n) * cell, oz + (c // lay + z / n) * cell
        s = 4 * cell
        gx = (v[1] + v[3] + v[5] + v[7] - v[0] - v[2] - v[4] - v[6]) / s
        gy = (v[2] + v[3] + v[6] + v[7] - v[0] - v[1] - v[4] - v[5]) / s
        gz = (v[4] + v[5] + v[6] + v[7] - v[0] - v[1] - v[2] - v[3]) / s
        k = -field(px, py, pz) / max(gx * gx + gy * gy + gz * gz, 0.3)
        k = max(-0.45 * cell, min(0.45 * cell, k))
        ids[c] = len(points)
        # a point stays in its own cell, so no two fall together
        i, j, l = ox + c % row * cell, oy + c // row % row * cell, oz + c // lay * cell
        points.append((min(max(px + gx * k, i + rim), i + cell - rim), min(max(py + gy * k, j + rim), j + cell - rim),
                       min(max(pz + gz * k, l + rim), l + cell - rim)))

    tris = []
    for c, v in active.items():
        for other, a, b in ((1, row, lay), (2, lay, 1), (4, 1, row)):
            if (v[0] < 0) != (v[other] < 0):
                q = [ids[c], ids[c - a], ids[c - a - b], ids[c - b]]
                if v[0] >= 0:
                    q.reverse()
                p = [points[i] for i in q]
                if math.dist(p[0], p[2]) <= math.dist(p[1], p[3]):
                    tris += [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
                else:
                    tris += [(q[0], q[1], q[3]), (q[1], q[2], q[3])]

    root = list(range(len(points)))

    def top(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for a, b, c in tris:
        root[top(b)] = top(a)
        root[top(c)] = top(a)
    count = {}
    for t in tris:
        r = top(t[0])
        count[r] = count.get(r, 0) + 1
    best = max(count, key=lambda r: (count[r], -r))
    new, v, f = {}, [], []
    for t in tris:
        if top(t[0]) == best:
            for i in t:
                if i not in new:
                    new[i] = len(v)
                    v.append(points[i])
            f.append(tuple(new[i] for i in t))
    return Part(v, f, field=field, eps=cell * 0.6, **kw)


def simplify(parts, most):
    """Thin all parts together to at most `most` triangles, taking first what changes the shape least."""
    px, py, pz, faces, owner, quad = [], [], [], [], [], []
    for n, part in enumerate(parts):
        base = len(px)
        px += [p[0] for p in part.v]
        py += [p[1] for p in part.v]
        pz += [p[2] for p in part.v]
        owner += [n] * len(part.v)
        quad += [(0.0,) * 11] * len(part.v)
        faces += [(a + base, b + base, c + base) for a, b, c in part.f]
    at = [set() for _ in px]

    def add(i, a, b, c, d, w):
        q = quad[i]
        quad[i] = (q[0] + w * a * a, q[1] + w * a * b, q[2] + w * a * c, q[3] + w * a * d, q[4] + w * b * b,
                   q[5] + w * b * c, q[6] + w * b * d, q[7] + w * c * c, q[8] + w * c * d, q[9] + w * d * d, q[10] + w)

    edges = {}
    for i, (a, b, c) in enumerate(faces):
        x, y, z = cross((px[b] - px[a], py[b] - py[a], pz[b] - pz[a]), (px[c] - px[a], py[c] - py[a], pz[c] - pz[a]))
        area = _sqrt(x * x + y * y + z * z)
        for p in (a, b, c):
            at[p].add(i)
        for p, q in ((a, b), (b, c), (c, a)):
            edges[min(p, q), max(p, q)] = edges.get((min(p, q), max(p, q)), 0) + 1
        if area > 1e-14:
            x, y, z = x / area, y / area, z / area
            much = parts[owner[a]].detail
            if callable(much):
                much = much(px[a], py[a], pz[a])
            d, w = -(x * px[a] + y * py[a] + z * pz[a]), area / 2 * much
            for p in (a, b, c):
                add(p, x, y, z, d, w)
    for i, t in enumerate(faces):    # hold the rims of open sheets
        for p, q in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            if edges[min(p, q), max(p, q)] == 1:
                e = (px[q] - px[p], py[q] - py[p], pz[q] - pz[p])
                n = cross((px[t[1]] - px[t[0]], py[t[1]] - py[t[0]], pz[t[1]] - pz[t[0]]),
                          (px[t[2]] - px[t[0]], py[t[2]] - py[t[0]], pz[t[2]] - pz[t[0]]))
                x, y, z = unit(cross(e, n))
                for k in (p, q):
                    add(k, x, y, z, -(x * px[p] + y * py[p] + z * pz[p]), 5 * (e[0] ** 2 + e[1] ** 2 + e[2] ** 2))

    age, heap = [0] * len(px), []

    def offer(a, b, put):
        p, q = quad[a], quad[b]
        xx, xy, xz, xd, yy, yz, yd, zz, zd, dd, w = [s + t for s, t in zip(p, q)]
        ax, ay, az, bx, by, bz = px[a], py[a], pz[a], px[b], py[b], pz[b]
        long = (ax - bx) ** 2 + (ay - by) ** 2 + (az - bz) ** 2
        c0, c1, c2 = yy * zz - yz * yz, xz * yz - xy * zz, xy * yz - xz * yy
        det = xx * c0 + xy * c1 + xz * c2
        mx, my, mz = (ax + bx) / 2, (ay + by) / 2, (az + bz) / 2
        best = None
        if det > 1e-4 * w * w * w:
            x = -(c0 * xd + c1 * yd + c2 * zd) / det
            y = -(c1 * xd + (xx * zz - xz * xz) * yd + (xy * xz - xx * yz) * zd) / det
            z = -(c2 * xd + (xy * xz - xx * yz) * yd + (xx * yy - xy * xy) * zd) / det
            if (x - mx) ** 2 + (y - my) ** 2 + (z - mz) ** 2 < 1.2 * long:
                best = (xd * x + yd * y + zd * z + dd, x, y, z)
        if best is None:
            for x, y, z in ((mx, my, mz), (ax, ay, az), (bx, by, bz)):
                e = (x * (xx * x + 2 * (xy * y + xz * z + xd)) + y * (yy * y + 2 * (yz * z + yd)) + z * (zz * z + 2 * zd) + dd)
                if best is None or e < best[0]:
                    best = (e, x, y, z)
        put(heap, (max(best[0], 0.0) + 2e-5 * long * w, a, b, age[a], age[b], best[1], best[2], best[3]))

    for a, b in edges:
        offer(a, b, lambda h, e: h.append(e))
    heapq.heapify(heap)
    alive = len(faces)
    while alive > most and heap:
        _, a, b, i, j, x, y, z = heapq.heappop(heap)
        if age[a] != i or age[b] != j:
            continue
        both = at[a] & at[b]
        near, far = set(), set()
        for t in at[a]:
            near.update(faces[t])
        for t in at[b]:
            far.update(faces[t])
        if len(near & far) - 2 != len(both):
            continue
        fits = True
        for p, group in ((a, at[a]), (b, at[b])):
            ox, oy, oz = px[p], py[p], pz[p]
            for t in group:
                if t in both:
                    continue
                q, r, s = faces[t]
                if r == p:
                    q, r, s = r, s, q
                elif s == p:
                    q, r, s = s, q, r
                rx, ry, rz = px[r], py[r], pz[r]
                ex, ey, ez = px[s] - rx, py[s] - ry, pz[s] - rz
                ux, uy, uz = ox - rx, oy - ry, oz - rz
                n0, n1, n2 = ey * uz - ez * uy, ez * ux - ex * uz, ex * uy - ey * ux
                ux, uy, uz = x - rx, y - ry, z - rz
                m0, m1, m2 = ey * uz - ez * uy, ez * ux - ex * uz, ex * uy - ey * ux
                size = m0 * m0 + m1 * m1 + m2 * m2
                turn = n0 * m0 + n1 * m1 + n2 * m2
                edge = max(ex * ex + ey * ey + ez * ez, ux * ux + uy * uy + uz * uz)
                old = n0 * n0 + n1 * n1 + n2 * n2
                if size < 0.0025 * edge * edge or turn <= 0 or turn * turn < 0.12 * size * old:
                    fits = False
                    break
            if not fits:
                break
        if not fits:
            continue
        for t in both:
            for p in faces[t]:
                if p != a and p != b:
                    at[p].discard(t)
            faces[t] = None
        alive -= len(both)
        at[a] -= both
        for t in at[b] - both:
            faces[t] = tuple(a if p == b else p for p in faces[t])
            at[a].add(t)
        at[b] = set()
        px[a], py[a], pz[a] = x, y, z
        quad[a] = tuple([s + t for s, t in zip(quad[a], quad[b])])
        age[a] += 1
        age[b] = -1
        ring = set()
        for t in at[a]:
            ring.update(faces[t])
        ring.discard(a)
        for p in sorted(ring):
            offer(a, p, heapq.heappush)

    out = []
    for n, part in enumerate(parts):
        out.append((part, [], [], {}))
    for t in faces:
        if t:
            part, v, f, new = out[owner[t[0]]]
            for i in t:
                if i not in new:
                    new[i] = len(v)
                    v.append((px[i], py[i], pz[i]))
            f.append(tuple(new[i] for i in t))
    return [part.like(v, f, field=part.field) for part, v, f, _ in out if f]
