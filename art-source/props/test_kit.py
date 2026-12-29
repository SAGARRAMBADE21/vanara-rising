"""Builds every shape of the kit and checks it, under a minute: python3 art-source/props/test_kit.py"""
import math
import sys
import tempfile
from concurrent.futures import ProcessPoolExecutor
from functools import partial
from pathlib import Path

import carve as c
import check
import mesh as m

m.shades = partial(m.shades, turns=8, cells=64)    # the real models test the shade in full
RING = [(math.cos(a / 24 * m.TAU), 0.5, math.sin(a / 24 * m.TAU)) for a in range(24)]
STAR = [((0.5 if i % 2 else 0.2) * math.sin(-i * math.pi / 5), (0.5 if i % 2 else 0.2) * math.cos(i * math.pi / 5)) for i in range(10)]
BAR = [(-.2, -.1), (.2, -.1), (.2, .1), (-.2, .1)]


def solid():
    chipped = c.chipped(c.block(-0.5, 0, -0.5, 0.5, 1, 0.5, 0.03), (-0.5, 0, -0.5), (0.5, 1, 0.5), 12, (0.02, 0.06))
    return c.carve(chipped, (-0.6, -0.1, -0.6), (0.6, 1.1, 0.6), 0.04)


def stump():
    body = c.join(c.rod((0, 0, 0), (0, 1, 0), 0.2), c.ball(0, 0.3, 0, 0.35), soft=0.1)
    return c.carve(c.rough(c.snapped(body, (0, .9, 0), (0.2, 1, 0), 0.04, 0.2), 0.01, 0.1), (-.5, -.5, -.5), (.5, 1.3, .5), 0.03)


SHAPES = {    # name: (build, volume or None)
    "box": (lambda: m.box(1, 2, 3), 6),
    "bevel": (lambda: m.box(1, 1, 1, 0.05), None),
    "round": (lambda: m.box(1, 1, 1, 0.1, 4), None),
    "lathe": (lambda: m.lathe([(0, 0), (0.5, 0), (0.5, 1), (0, 1)], 64), math.pi / 4),
    "cup": (lambda: m.lathe([(0.3, 0), (0.5, 0.6), (0.4, 1)]), None),
    "tube": (lambda: m.tube([(0, 0, 0), (0, 1, 0), (1, 2, 0)], lambda t: 0.2 - 0.1 * t), None),
    "ring": (lambda: m.tube(RING, 0.1, loop=True), None),
    "twist": (lambda: m.sweep([(0, 0, 0), (0, 1, 0)], BAR, twist=20), None),
    "prism": (lambda: m.prism(STAR, 0.3, 0.01), None),
    "mirror": (lambda: m.prism(STAR, 0.3).mirrored("z").mirrored("x"), None),
    "wedge": (lambda: m.arch(1, 1.4, 0.5, 9)[2], None),
    "petal": (lambda: m.petal([(0.1, 0), (0.3, 0.1), (0.5, 0.4)], 0.3, 0.05, 0.03), None),
    "petal up": (lambda: m.petal([(0.1, 0), (0.3, 0.1), (0.5, 0)], 0.3, 0.05, 0.03, -1), None),
    "divided": (lambda: m.box(1, 1, 1).divided(0.2).displaced(lambda *p: 0.02 * m.fbm(*p)), None),
    "turned": (lambda: m.box(1, 1, 1).turned(30, "x").turned(40).turned(50, "z").moved(1, 2, 3), 1),
    "carved": (solid, None),
    "thin": (lambda: c.simplify([solid()], 700)[0], None),
    "column": (lambda: c.carve(c.column(8, 0.5, 0, 2, 0.02), (-.6, -.1, -.6), (.6, 2.1, .6), 0.05), 8 * math.tan(math.pi / 8) * 0.25 * 2),
    "pot": (lambda: c.carve(c.turned([(0, 0), (0.3, 0)] + c.bulge((0.3, 0), (0.2, 0.6), 0.15) + [(0, 0.6)]), (-.5, -.1, -.5), (.5, .7, .5), 0.03), None),
    "stump": (stump, None),
}


def faults(part, size=None, want=None):
    size = size or tuple(b - a for a, b in zip(*check.bounds(part.v)))
    prop = m.Prop("kit", None, "", "", size, 9000, origin="any")
    prop.reach = 0.1
    with tempfile.TemporaryDirectory() as folder:
        path = Path(folder) / "kit.glb"
        m.write(path, prop, [part], c.simplify([part], len(part.f) // 4) if len(part.f) > 4000 else None)
        bad = check.examine(prop, check.read(path))
    volume = sum(m.dot(part.v[a], m.cross(part.v[b], part.v[d])) for a, b, d in part.f) / 6
    if want and abs(volume / want - 1) > 0.02:
        bad.append(f"volume {volume:.4f}, expected {want:.4f}")
    return bad


def run(name):
    build, want = SHAPES[name]
    part = build()
    return name, len(part.f), faults(part, want=want)


if __name__ == "__main__":
    failed = 0
    with ProcessPoolExecutor(2) as pool:
        for name, count, bad in pool.map(run, SHAPES):
            failed += bool(bad)
            print("FAIL" if bad else "OK  ", name, count, *bad, flush=True)
    whole = m.box(1, 1, 1, 0.05)    # the checker has to notice damage
    for name, faces in (("hole", whole.f[1:]), ("inside out", [t[::-1] for t in whole.f])):
        noticed = faults(whole.like(whole.v, faces), (1, 1, 1))
        failed += not noticed
        print("OK  " if noticed else "FAIL", "the checker notices:", name)
    sys.exit(failed > 0)
