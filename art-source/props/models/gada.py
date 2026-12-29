"""Hanuman's mace. Cast and chased metal, so it is built from turned and lofted shapes with clean lines, not carved."""
import math

from carve import bulge
from mesh import TAU, Prop, lathe, loft, petal, spread

RIBS = 10


def ring(r, y0, y1, out, steps=4):
    """A round moulding between two heights."""
    return bulge((r, y0), (r, y1), out, steps)


def around(count, half=0.0):
    return [(0, 0, 0, 360 * (i + half) / count, 1) for i in range(count)]


def dented(x, y, z):
    """Two old blows between the girdle and the crown, wide and shallow."""
    for turn, high in ((0.72, 1.298), (3.9, 1.292)):
        d = math.dist((x, y, z), (0.18 * math.sin(turn), high, 0.18 * math.cos(turn)))
        if d < 0.05:
            k = 1 - 0.05 * (1 - (d / 0.05) ** 2) ** 2
            x, z = x * k, z * k
    return x, y, z


def nicked(x, y, z):
    """The girdle takes the blows first: its rims are knocked in at a few places."""
    for turn, high, size, deep in ((0.5, 1.25, 0.022, 0.005), (2.6, 1.19, 0.03, 0.006), (3.35, 1.25, 0.016, 0.004), (5.3, 1.25, 0.03, 0.0045)):
        d = math.dist((x, y, z), (0.206 * math.sin(turn), high, 0.206 * math.cos(turn)))
        if d < size:
            k = deep * (1 - (d / size) ** 2)
            x, y, z = x * (1 - 2.5 * k), y + (k if high < 1.22 else -k), z * (1 - 2.5 * k)
    return x, y, z


def ribs(angle, y, r):
    t = angle / TAU * RIBS
    t = 2 * abs(t - round(t))
    return -0.058 * min(1.0, r / 0.19) * (0.85 * (1 - math.sqrt(1 - 0.97 * t * t)) + 0.15 * t)


def twisted(y0, y1, r0, r1, turn, flutes=6, points=6, rows=14):
    """A length of shaft with hollow flutes that wind round it and run out before the ends."""
    rings = []
    for i in range(rows + 1):
        s = i / rows
        y = y0 + (y1 - y0) * (0.5 - 0.5 * math.cos(math.pi * s))
        deep = 0.0085 * min(1.0, math.sin(math.pi * s) * 2.2)
        row = []
        for j in range(flutes * points):
            t = j / points % 1.0
            a = TAU * j / (flutes * points) + turn * (y - y0) / (y1 - y0)
            r = r0 + (r1 - r0) * s - deep * math.sin(math.pi * t) ** 0.8
            row.append((r * math.sin(a), y, r * math.cos(a)))
        rings.append(row)
    return loft(rings, mat="gold", crease=38)


def strap(y0, y1, r, pitch=0.026, thick=0.0042, points=12):
    """One strap wound upwards round the grip, each turn lying over the last."""
    turns = (y1 - y0) / pitch
    rings, count = [], int((turns - 1.16) * points)
    for i in range(count + 1):
        a, y = TAU * i / points, y0 + pitch * i / points
        section = [(r + 0.0005, y + pitch * 1.12), (r + thick * 0.75, y + pitch * 1.14), (r + thick, y + pitch * 1.02), (r + thick * 0.92, y + pitch * 0.5),
                   (r + thick * 0.4, y), (r - 0.002, y)]
        rings.append([(q * math.sin(a), h, q * math.cos(a)) for q, h in section])
    return loft(rings, mat="cloth", crease=50, tint=0.45)


def build_gada():
    gold = {"mat": "gold", "crease": 40}
    core = [(0.05, 1.075)] + [(0.2 * math.cos(a) ** 0.72, 1.22 + 0.139 * math.sin(a)) for a in (math.radians(d) for d in range(-64, 65, 8))] + [(0.05, 1.363)]
    head = lathe(core, RIBS * 10, ribs, **gold).bent(dented)
    neck = lathe([(0.04, 0.925)] + ring(0.043, 0.935, 0.963, 0.01) + ring(0.04, 0.966, 0.976, 0.004) + [(0.043, 0.985), (0.06, 1.03), (0.08, 1.085)], 28, **gold)
    crown = lathe([(0.088, 1.352)] + ring(0.09, 1.356, 1.368, 0.006) + [(0.066, 1.374)] + ring(0.064, 1.386, 1.398, 0.007) + [(0.036, 1.401), (0.029, 1.405)]
                  + bulge((0.03, 1.409), (0.024, 1.445), 0.02, 8) + ring(0.022, 1.447, 1.457, 0.006) + [(0.015, 1.459), (0.019, 1.467), (0.0135, 1.48), (0.006, 1.495), (0.0, 1.5)], 24, **gold)
    band = [(0.170, 1.192), (0.198, 1.188)] + ring(0.202, 1.19, 1.2, 0.005, 3) + [(0.2015, 1.203), (0.2015, 1.237)] + ring(0.202, 1.24, 1.25, 0.005, 3) + [(0.198, 1.252), (0.170, 1.248)]
    girdle = loft([[(r * math.sin(a), y, r * math.cos(a)) for r, y in reversed(band)] for a in (TAU * i / 50 for i in range(50))], loop=True, **gold).bent(nicked)
    boss = lathe([(0.02, -0.004)] + bulge((0.0205, 0.0), (0.014, 0.005), 0.004, 3) + [(0.0135, 0.003)] + bulge((0.013, 0.004), (0.0, 0.0145), 0.0035, 4), 12, **gold)
    boss = boss.turned(90, "x").moved(0, 1.22, 0.2015)
    outer = petal([(0.03, 0.972), (0.064, 0.985), (0.108, 1.015), (0.15, 1.057), (0.178, 1.1), (0.2, 1.121)], 0.098, 0.015, 0.009, across=6, along=8, **gold)
    inner = petal([(0.03, 0.985), (0.064, 1.005), (0.104, 1.04), (0.143, 1.083), (0.169, 1.126), (0.186, 1.148)], 0.094, 0.015, 0.008, across=6, along=8, **gold)
    upper = petal([(0.03, 1.383), (0.07, 1.383), (0.11, 1.373), (0.14, 1.353), (0.166, 1.332), (0.182, 1.328)], 0.088, 0.013, 0.007, -1, 6, 8, **gold)

    foot = lathe([(0.0, 0.0), (0.007, 0.001), (0.013, 0.007), (0.017, 0.015)] + bulge((0.024, 0.018), (0.025, 0.074), 0.02, 9) + ring(0.028, 0.077, 0.09, 0.006) + [(0.028, 0.093), (0.02, 0.0945)], 32,
                 lambda a, y, r: -0.007 * (2 * abs(a / TAU * 8 - round(a / TAU * 8))) ** 2.5 if 0.018 < y < 0.074 else 0.0, **gold)
    core_grip = lathe([(0.0275, 0.093), (0.0275, 0.412)], 16, mat="cloth", tint=0.3)
    guard = lathe([(0.02, 0.4085), (0.031, 0.41)] + ring(0.031, 0.411, 0.423, 0.006) + [(0.035, 0.426), (0.05, 0.434)] + ring(0.0505, 0.436, 0.449, 0.006)
                  + [(0.05, 0.451), (0.036, 0.459)] + ring(0.033, 0.461, 0.474, 0.006) + [(0.033, 0.476), (0.02, 0.478)], 26, **gold)
    knop = lathe([(0.02, 0.655), (0.034, 0.656)] + ring(0.034, 0.657, 0.667, 0.005, 3) + ring(0.035, 0.669, 0.701, 0.013, 5) + ring(0.034, 0.703, 0.713, 0.005, 3) + [(0.034, 0.714), (0.02, 0.715)], 36,
                 lambda a, y, r: -0.005 * (2 * abs(a / TAU * 9 - round(a / TAU * 9))) ** 2 if 0.669 < y < 0.701 and r > 0.036 else 0.0, **gold)
    collar = lathe([(0.02, 0.905), (0.037, 0.907)] + ring(0.037, 0.909, 0.922, 0.006) + [(0.037, 0.926), (0.02, 0.927)], 28, **gold)
    shaft = [twisted(0.476, 0.657, 0.031, 0.033, 1.5), twisted(0.713, 0.908, 0.033, 0.036, -1.6)]
    return ([head, neck, crown, girdle, foot, core_grip, strap(0.0935, 0.41, 0.0275), guard, knop, collar] + shaft + spread(boss, around(RIBS), 0)
            + spread(outer, around(RIBS), 0) + spread(inner, around(RIBS, 0.5), 0) + spread(upper, around(RIBS, 0.5), 0))


PROPS = [Prop("gada", build_gada, "Hanuman's mace, gold, with a ribbed head between two lotus flowers", "in Hanuman's hand, grip at y = 0.27",
              (0.415, 1.5, 0.43), 25000, reach=0.03, ground=False,
              close=((0, 1.22, 0, 1.1, -25, 12), (0, 0.3, 0, 1.0, -25, 10), (0, 1.03, 0, 0.75, 20, -12)),
              looked="""
Five rounds. The first head was carved like stone: ragged petal rims, dents like bullet holes, and it looked like a gourd. It is now turned and lofted as metal would be: ten deep ribs, held by a girdle with a boss on each rib. The petals became twice as thick, with a raised rim, and point the way a lotus does. The shaft got thicker, its fluting winds cleanly, and the grip is one strap with visible laps. Wear: nicks in the rims of the girdle, which meets the blow first, and two shallow dents above it.
""")]
