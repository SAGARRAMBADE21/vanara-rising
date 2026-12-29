"""Draws a built prop without a graphics card: python3 art-source/props/look.py id [--out folder] [--view x,y,z,distance,turn,height]

Views: front, side, three quarters, the close views the model file names, and from 30 m at the size it has on a
1080p screen, enlarged three times. All in one sheet, <id>.png, and one by one. The grey figure is 2.1 m tall like Hanuman.
The far view shows the _far mesh when there is one. turn 0 looks at the front (-Z), 90 at the +X side.
"""
import argparse
import math
import multiprocessing
import struct
import zlib
from pathlib import Path

import check
from build import props
from carve import table
from mesh import TAU, DepthMap, cross, dot, spline, sub, tube, unit

# base colour, metal, roughness
LOOKS = {"stone": ((0.27, 0.26, 0.245), 0, 0.9), "carved": ((0.29, 0.275, 0.25), 0, 0.85), "gold": ((1.0, 0.56, 0.15), 1, 0.27),
         "metal": ((0.42, 0.40, 0.38), 1, 0.42), "wood": ((0.24, 0.13, 0.07), 0, 0.7), "bark": ((0.20, 0.15, 0.11), 0, 0.95),
         "cloth": ((0.23, 0.035, 0.028), 0, 0.95), "bone": ((0.66, 0.59, 0.45), 0, 0.6), "clay": ((0.46, 0.20, 0.10), 0, 0.85),
         "leaf": ((0.13, 0.24, 0.06), 0, 0.7), "glow": ((3.0, 1.5, 0.5), 0, 1), "water": ((0.05, 0.10, 0.11), 0, 0.1),
         "figure": ((0.16, 0.16, 0.17), 0, 0.9)}
SUN = unit((-0.62, 0.72, -0.62))
SUNLIGHT = (2.5, 2.2, 1.8)
GROUND = (0.20, 0.185, 0.15)


def sky(x, y, z, rough):
    """Light from a direction: mist at the horizon, blue above, dark trees and ground below."""
    soft = 0.05 + rough * 0.5
    up = max(0.0, y) ** 0.6
    r, g, b = 1.05 - 0.72 * up, 1.02 - 0.55 * up, 0.98 - 0.28 * up
    tree = 0.16 + 0.07 * math.sin(math.atan2(x, z) * 5 + 1) + 0.04 * math.sin(math.atan2(x, z) * 11)
    t = min(1.0, max(0.0, (y - tree + soft) / (2 * soft)))
    t = t * t * (3 - 2 * t)
    low = min(1.0, max(0.0, -y * 1.5))
    s = max(0.0, x * SUN[0] + y * SUN[1] + z * SUN[2]) ** (2 / (rough * rough + 0.01)) * (0.8 / (rough + 0.08))
    return (r * t + (1 - t) * (0.13 + 0.16 * low) + s * 1.3, g * t + (1 - t) * (0.12 + 0.12 * low) + s * 1.1, b * t + (1 - t) * (0.08 + 0.07 * low) + s * 0.8)


def figure(x, z):
    """A plain standing figure, 2.1 m."""
    def limb(line, sides=14):
        fine = spline(line, 5)
        return tube([p[:3] for p in fine], lambda t: tuple(a for a in (max(0.004, _mix(fine, t, 3)), max(0.004, _mix(fine, t, 4)))),
                    sides, side=(1.0, 0.0, 0.0), mat="figure")
    parts = [limb([(0, 0.98, 0, .02, .02), (0, 1.0, 0, .17, .12), (0, 1.2, 0, .155, .11), (0, 1.5, 0, .22, .14), (0, 1.68, 0, .2, .11), (0, 1.75, 0, .07, .07), (0, 1.83, 0, .06, .06)]),
             limb([(0, 1.79, 0, .02, .02), (0, 1.84, 0, .075, .09), (0, 1.96, 0, .095, .115), (0, 2.06, 0, .07, .085), (0, 2.1, 0, .01, .01)])]
    for s in (-1, 1):
        parts.append(limb([(s * .07, 1.12, 0, .02, .02), (s * .09, 1.05, 0, .085, .1), (s * .11, .8, 0, .09, .095), (s * .12, .5, 0, .06, .07), (s * .13, .33, .01, .06, .07), (s * .13, .1, .01, .04, .045), (s * .13, 0, 0, .05, .06)]))
        parts.append(limb([(s * .15, 1.7, 0, .01, .01), (s * .2, 1.65, 0, .065, .075), (s * .245, 1.5, 0, .065, .07), (s * .275, 1.25, 0, .045, .05), (s * .285, 1.05, -.03, .042, .045), (s * .285, .86, -.05, .035, .05), (s * .285, .78, -.05, .01, .02)]))
    return [p.moved(x, 0, z) for p in parts]


def _mix(rows, t, k):
    i = min(int(t * (len(rows) - 1)), len(rows) - 2)
    f = t * (len(rows) - 1) - i
    return rows[i][k] * (1 - f) + rows[i + 1][k] * f


class Scene:
    """What is drawn. rough is a lighter copy of it, for the soft shadow on the ground."""

    def __init__(self, primitives, man=None, rough=None):
        self.p, self.n, self.shade, self.tint, self.f, self.mat = [], [], [], [], [], []
        for mat, a, tris in primitives:
            base = len(self.p)
            self.p += a["POSITION"]
            self.n += a["NORMAL"]
            self.shade += [c[2] for c in a["COLOR_0"]]
            self.tint += [c[3] for c in a["COLOR_0"]]
            self.f += [(x + base, y + base, z + base) for x, y, z in tris]
            self.mat += [mat] * len(tris)
        for part in figure(*man) if man else ():
            acc = part.displaced(lambda *_: 1.0)
            base = len(self.p)
            self.p += part.v
            self.n += [sub(b, a) for a, b in zip(part.v, acc.v)]
            self.shade += [0.15] * len(part.v)
            self.tint += [0.5] * len(part.v)
            self.f += [(x + base, y + base, z + base) for x, y, z in part.f]
            self.mat += ["figure"] * len(part.f)
        self.sun = DepthMap(self.p, self.f, SUN, 1800)
        self.sky, points, faces = [], self.p, self.f
        if rough:
            points, faces = check.weld(rough)
            faces = [t[:3] for t in faces]
        for i in range(24):
            y = (i + 0.5) / 24
            r = math.sqrt(1 - y * y)
            d = (r * math.cos(i * 2.399963), y, r * math.sin(i * 2.399963))
            self.sky.append((y, DepthMap(points, faces, d, 160)))

        self.open = table(self.openness, 0.02 * max(1.0, max(p[1] for p in self.p) / 3))
        self.wide = 4 * max(max(abs(c) for c in p) for p in self.p)

    def openness(self, x, z):
        """The part of the sky that a spot on the ground sees."""
        return sum(w for w, m in self.sky if m.above(x, 0.0, z) < 0.01) / sum(w for w, _ in self.sky)

    def sunlit(self, x, y, z, slack):
        cell, total = 0.7 / self.sun.k, 0
        u, w = self.sun.u, self.sun.w
        for a, b in ((-0.5, -1), (1, -0.5), (0.5, 1), (-1, 0.5)):
            a, b = a * cell, b * cell
            total += self.sun.above(x + u[0] * a + w[0] * b, y + u[1] * a + w[1] * b, z + u[2] * a + w[2] * b) < slack
        return total / 4

    def ground(self, x, z):
        light = self.open(x, z) if abs(x) < self.wide and abs(z) < self.wide else 1.0
        s = self.sunlit(x, 0.0, z, 0.01) * SUN[1]
        line = 0.9 if (math.floor(x) + math.floor(z)) % 2 else 1.0
        return [g * line * (s * l + light * k) for g, l, k in zip(GROUND, SUNLIGHT, (0.75, 0.85, 1.0))]

    def surface(self, t, a, b, c, eye):
        i, j, k = self.f[t]
        p, q, r = self.p[i], self.p[j], self.p[k]
        x, y, z = p[0] * a + q[0] * b + r[0] * c, p[1] * a + q[1] * b + r[1] * c, p[2] * a + q[2] * b + r[2] * c
        l, m, n = self.n[i], self.n[j], self.n[k]
        nx, ny, nz = unit((l[0] * a + m[0] * b + n[0] * c, l[1] * a + m[1] * b + n[1] * c, l[2] * a + m[2] * b + n[2] * c))
        open_ = 1 - (self.shade[i] * a + self.shade[j] * b + self.shade[k] * c)
        base, metal, rough = LOOKS[self.mat[t]]
        tint = (0.7 + 0.6 * self.tint[i]) * (0.55 + 0.45 * open_)    # dirt gathers where little light gets in
        face = nx * SUN[0] + ny * SUN[1] + nz * SUN[2]
        cell = 1.5 / self.sun.k
        sun = self.sunlit(x + nx * cell, y + ny * cell, z + nz * cell, cell * 2.5) if face > 0 else 0.0
        vx, vy, vz = unit((eye[0] - x, eye[1] - y, eye[2] - z))
        k = 2 * (vx * nx + vy * ny + vz * nz)
        rx, ry, rz = k * nx - vx, k * ny - vy, k * nz - vz
        if metal:
            e = sky(rx, ry, rz, rough)
            f = sky(nx, ny, nz, 1.0)
            o = open_ * open_
            return [tint * g * (o * (0.75 * s + 0.25 * d) * (0.55 + 0.45 * sun) + 0.12 * max(face, 0) * sun * l) for g, s, d, l in zip(base, e, f, SUNLIGHT)]
        if self.mat[t] == "glow":
            return list(base)
        half = unit((vx + SUN[0], vy + SUN[1], vz + SUN[2]))
        gloss = (1 - rough) * max(0.0, nx * half[0] + ny * half[1] + nz * half[2]) ** (4 / (rough * rough)) * 0.8
        up = 0.5 + 0.5 * ny
        amb = [open_ * (up * s + (1 - up) * g) for s, g in zip((0.85, 0.98, 1.15), (0.4, 0.36, 0.29))]
        return [tint * g * (max(face, 0) * sun * l + e) + gloss * sun * l for g, l, e in zip(base, SUNLIGHT, amb)]


GAMMA = [round(255 * (i / 4095) ** (1 / 2.2)) for i in range(4096)]


def draw(scene, target, distance, turn, height, w, h, fov=30.0, fine=2):
    """RGB rows of one view."""
    a, e = math.radians(turn), math.radians(height)
    back = (math.sin(a) * math.cos(e), math.sin(e), -math.cos(a) * math.cos(e))
    eye = tuple(t + distance * b for t, b in zip(target, back))
    if eye[1] < 0.05:
        eye = (eye[0], 0.05, eye[2])
        back = unit(sub(eye, target))
    right = unit(cross((0, 1, 0), back))
    up = cross(back, right)
    W, H = w * fine, h * fine
    k = H / 2 / math.tan(math.radians(fov) / 2)
    flat = []
    for p in scene.p:
        q = sub(p, eye)
        d = -dot(q, back)
        flat.append((W / 2 + k * dot(q, right) / d, H / 2 - k * dot(q, up) / d, 1 / d) if d > 0.02 else None)
    depth, ids = [0.0] * (W * H), [-1] * (W * H)
    ceil = math.ceil
    for n, (i, j, l) in enumerate(scene.f):
        p, q, r = flat[i], flat[j], flat[l]
        if not (p and q and r):
            continue
        area = (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
        if area >= -1e-9:    # seen from behind
            continue
        (x0, y0, d0), (x1, y1, d1), (x2, y2, d2) = p, q, r
        dx = ((d1 - d0) * (y2 - y0) - (d2 - d0) * (y1 - y0)) / area
        dy = ((d2 - d0) * (x1 - x0) - (d1 - d0) * (x2 - x0)) / area
        a, b, c = sorted((p, q, r), key=lambda s: s[1])
        for y in range(max(0, ceil(a[1] - 0.5)), min(H, ceil(c[1] - 0.5))):
            v = y + 0.5
            s = a[0] + (c[0] - a[0]) * (v - a[1]) / (c[1] - a[1])
            t = a[0] + (b[0] - a[0]) * (v - a[1]) / (b[1] - a[1]) if v < b[1] else b[0] + (c[0] - b[0]) * (v - b[1]) / (c[1] - b[1])
            if s > t:
                s, t = t, s
            s, t = max(0, ceil(s - 0.5)), min(W, ceil(t - 0.5))
            d = d0 + dx * (s + 0.5 - x0) + dy * (v - y0)
            for m in range(y * W + s, y * W + t):
                if d > depth[m]:
                    depth[m] = d
                    ids[m] = n
                d += dx
    rows = []
    for y in range(h):
        row = bytearray()
        for x in range(w):
            seen = {}
            for v in range(fine):
                o = (y * fine + v) * W + x * fine
                for u in range(fine):
                    t = ids[o + u]
                    if t in seen:
                        seen[t][0] += 1
                    else:
                        seen[t] = [1, x * fine + u + 0.5, y * fine + v + 0.5]
            r = g = b = 0.0
            for t, (count, sx, sy) in seen.items():
                if t >= 0:
                    p, q, s = (flat[i] for i in scene.f[t])
                    area = (q[0] - p[0]) * (s[1] - p[1]) - (q[1] - p[1]) * (s[0] - p[0])
                    m = ((q[0] - sx) * (s[1] - sy) - (q[1] - sy) * (s[0] - sx)) / area
                    o = ((s[0] - sx) * (p[1] - sy) - (s[1] - sy) * (p[0] - sx)) / area
                    m, o, l = m * p[2], o * q[2], (1 - m - o) * s[2]
                    z = m + o + l
                    colour = scene.surface(t, m / z, o / z, l / z, eye)
                else:
                    ux, uy = (sx - W / 2) / k, (H / 2 - sy) / k
                    way = [right[i] * ux + up[i] * uy - back[i] for i in range(3)]
                    far = -eye[1] / way[1] if way[1] < -1e-6 else 1e9
                    fade = min(1.0, far / 90) if far < 90 else 1.0
                    haze = (0.62, 0.66, 0.68)
                    colour = haze
                    if fade < 1:
                        colour = [a * (1 - fade) + b * fade for a, b in zip(scene.ground(eye[0] + way[0] * far, eye[2] + way[2] * far), haze)]
                r += colour[0] * count
                g += colour[1] * count
                b += colour[2] * count
            for c in (r, g, b):
                c = c / fine / fine * 0.52
                c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14)    # film curve
                row.append(GAMMA[min(4095, max(0, int(c * 4095)))])
        rows.append(bytes(row))
    return rows


def png(path, rows):
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))
    Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", len(rows[0]) // 3, len(rows), 8, 2, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(b"".join(b"\0" + r for r in rows), 6)) + chunk(b"IEND", b""))


def shot(job):
    name, kind, target, distance, turn, height, size = job
    if kind == "far":    # 30 m away on a 1080p screen with a 60 degree lens, times three
        small = draw(SCENES["far"], target, 30, turn, height, size // 3, size // 3, 2 * math.degrees(math.atan(size / 3 / 1080 * math.tan(math.radians(30)))))
        rows = [b"".join(r[i:i + 3] * 3 for i in range(0, len(r), 3)) for r in small for _ in range(3)]
    else:
        rows = draw(SCENES[kind], target, distance, turn, height, size, size)
    return name, rows


SCENES = {}


def main():
    ask = argparse.ArgumentParser()
    ask.add_argument("id")
    ask.add_argument("--out", default="/tmp/props")
    ask.add_argument("--size", type=int, default=600)
    ask.add_argument("--view", action="append", help="only this view: x,y,z looked at, distance, turn, height in degrees")
    args = ask.parse_args()
    prop = props()[args.id]
    meshes = check.read(check.MODELS / f"{prop.id}.glb")
    points = [p for _, a, _ in meshes[prop.id] for p in a["POSITION"]]
    lo, hi = check.bounds(points)
    mid = tuple((a + b) / 2 for a, b in zip(lo, hi))
    long = max(math.dist(lo, hi) * 0.62, 0.05)
    away = long / math.tan(math.radians(15)) * 1.02
    side = hi[0] + 0.55
    tall = max(hi[1], 2.1)
    wide = max(tall, side + 0.4 - lo[0]) * 0.56
    man = ((lo[0] + side + 0.4) / 2, tall / 2, 0.0)
    jobs = []
    if args.view:
        for i, v in enumerate(args.view):
            v = [float(c) for c in v.split(",")]
            jobs.append((f"view{i + 1}", "near", tuple(v[:3]), *v[3:], args.size))
    else:
        jobs += [("front", "man", man, wide / math.tan(math.radians(15)), 0, 4, args.size),
                 ("side", "near", mid, away, 90, 6, args.size), ("quarter", "near", mid, away, -38, 16, args.size)]
        jobs += [(f"close{i + 1}", "near", c[:3], *c[3:], args.size) for i, c in enumerate(prop.close)]
        jobs.append(("far", "far", (mid[0], max(mid[1], 1), 0), 30, -25, 3, args.size))
        jobs.append(("behind", "near", mid, away, 150, 24, args.size))
    kinds = {j[1] for j in jobs}
    if "near" in kinds:
        SCENES["near"] = Scene(meshes[prop.id], rough=meshes.get(prop.id + "_far"))
    if "man" in kinds:
        SCENES["man"] = Scene(meshes[prop.id], (side, 0))
    if "far" in kinds:
        SCENES["far"] = Scene(meshes.get(prop.id + "_far") or meshes[prop.id], (side + 0.3, 0))
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    with multiprocessing.get_context("fork").Pool(2) as pool:
        done = pool.map(shot, jobs, chunksize=1)
    for name, rows in done:
        png(out / f"{prop.id}_{name}.png", rows)
    if len(done) > 1:
        across, blank = min(3, len(done)), bytes([190]) * (3 * args.size)
        sheet = []
        for i in range(0, len(done), across):
            line = [r for _, r in done[i:i + across]]
            for y in range(args.size):
                sheet.append(b"".join(r[y] for r in line) + blank * (across - len(line)))
        png(out / f"{prop.id}.png", sheet)
    print(out / f"{prop.id}.png" if len(done) > 1 else out / f"{prop.id}_{done[0][0]}.png")


if __name__ == "__main__":
    main()
