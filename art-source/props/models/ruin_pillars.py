"""Pillars of the fallen courts: moulded foot, square block, eight-sided shaft, square block, sixteen sides, cushion,
slab and bracket, as in the halls of the south."""
import math

from carve import TAU, block, bulge, carve, chipped, cut, placed, rough, simplify, snapped, squared, strokes, table, turned
from mesh import Prop

# A vanara at full run, (across, up, half width, height) in metres from the middle of its panel
RUNNER = [
    # tail, rising behind and curling over the head
    [(-.06, -.07, .024, .03), (-.17, -.045, .022, .03), (-.255, .045, .021, .03), (-.255, .165, .021, .03), (-.18, .245, .022, .03), (-.095, .235, .024, .032), (-.085, .175, .022, .03)],
    # far arm, thrown forward
    [(.06, .125, .036, .034), (.15, .10, .029, .034), (.215, .15, .026, .034), (.245, .215, .030, .034)],
    # hind leg
    [(-.03, -.07, .058, .04), (-.115, -.145, .044, .042), (-.215, -.15, .031, .034), (-.268, -.20, .023, .028), (-.245, -.25, .021, .024)],
    # fore leg, knee high
    [(.0, -.06, .062, .048), (.135, -.055, .049, .054), (.125, -.20, .033, .044), (.12, -.262, .026, .034)],
    [(.12, -.268, .024, .034), (.195, -.272, .021, .03)],
    # trunk: broad chest, narrow waist
    [(.055, .125, .072, .054), (.025, .045, .060, .05), (-.01, -.04, .058, .046)],
    # loincloth
    [(-.06, -.045, .024, .054), (.0, -.03, .026, .058), (.055, -.045, .024, .054)],
    # near arm, bent back
    [(.02, .135, .044, .056), (-.075, .075, .035, .054), (-.135, .13, .028, .05), (-.125, .165, .033, .046)],
    # head: skull, muzzle, ear, crown
    [(.082, .213, .054, .056), (.094, .207, .052, .056)],
    [(.120, .194, .037, .056), (.150, .186, .034, .05)],
    [(.050, .200, .021, .064), (.050, .214, .021, .064)],
    [(.045, .250, .024, .06), (.128, .243, .020, .06)],
    [(.080, .262, .044, .056), (.070, .290, .036, .05)],
    [(.064, .318, .019, .046), (.063, .320, .019, .046)],
]


def ease(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def steps(rows):
    """A height read off (y, value) points."""
    def f(y):
        if y <= rows[0][0]:
            return rows[0][1]
        for (a, p), (b, q) in zip(rows, rows[1:]):
            if y < b:
                return p + (q - p) * (y - a) / (b - a)
        return rows[-1][1]
    memo = {}

    def g(y):
        k = round(y * 2000)
        if k not in memo:
            memo[k] = f(k / 2000)
        return memo[k]
    return g


def panel(u, v, wide, high):
    """0 outside a sunk panel, 1 on its floor."""
    return ease((min(wide - abs(u), high - abs(v)) + 0.004) / 0.018)


def rosette(u, v, size):
    """An open lotus seen from above: a ring, eight broad petals, a seed cup."""
    r = math.hypot(u, v) / size
    if r > 1:
        return 0.0
    if r > 0.84:
        return 0.026 * math.sqrt(1 - ((r - 0.92) / 0.08) ** 2)
    if r < 0.27:
        return 0.036 * math.sqrt(1 - 0.8 * (r / 0.27) ** 2)
    a = math.atan2(u, v) / TAU * 8
    return 0.034 * leaf(2 * (a - round(a)), (0.86 - r) / 0.66)


def leaf(u, v):
    """A plain broad petal, 0 to 1 high, with its tip at v = 0 and its root at v = 1: a pillow with a ridge."""
    if not 0 < v < 1:
        return 0.0
    wide = 1 - (1 - v / 0.55) ** 2 if v < 0.55 else 1.0
    if abs(u) >= wide:
        return 0.0
    return min(1.0, (wide - abs(u)) * 4.5) * (0.6 + 0.4 * (1 - abs(u) / wide))


def shaft_form(runner=RUNNER):
    """The upright stone from y = 0.84 to 3.86, whole and unworn."""
    figure = table(strokes(runner), 0.004)
    lotus = table(lambda u, v: rosette(u, v, 0.23), 0.004)
    flat = steps([(0.84, .40), (0.90, .40), (0.905, .388), (0.925, .388), (0.93, .40), (1.70, .40), (1.705, .386), (1.73, .386), (1.735, .392),
                  (2.10, .378), (2.105, .398), (2.135, .398), (2.14, .386), (2.28, .386), (2.285, .398), (2.315, .398), (2.32, .374),
                  (2.66, .366), (2.665, .385), (3.24, .385), (3.245, .362), (3.27, .362), (3.275, .352), (3.60, .342), (3.605, .36), (3.64, .36),
                  (3.645, .335), (3.86, .33)])
    eight = steps([(1.60, 1.36), (1.735, 1.32), (1.93, 1.0), (2.48, 1.0), (2.66, 1.34), (2.68, 1.36), (3.16, 1.36), (3.24, 1.31), (3.37, 1.0)])
    more = steps([(3.30, 1.2), (3.42, 1.0)])
    c, s = math.cos(TAU / 16), math.sin(TAU / 16)

    def f(x, y, z):
        a, b = abs(x), abs(z)
        w = flat(y)
        if a > b:
            a, b, u = b, a, (-z if x > 0 else z)
        else:
            u = x if z > 0 else -x
        # b looks out of the face, u runs along it
        d = b - w
        e = (a + b) * 0.70711 - w * eight(y)
        if y > 3.3:
            e = max(e, a * s + b * c - w * more(y))
        if 0.98 < y < 1.66:    # vanaras run round the pillar
            sunk = panel(u, y - 1.32, .325, .325)
            if sunk:
                ground = 0.05 * sunk
                d += ground - min(figure(u * 1.06, (y - 1.3) * 1.06) * 1.1, ground + 0.008)
        elif 2.70 < y < 3.20:
            d += 0.026 * panel(u, y - 2.95, .275, .24) - lotus(u, y - 2.95)
        h = 0.012 - abs(d - e)
        d = max(d, e) + (h * h / 0.048 if h > 0 else 0)
        return max(d, abs(y - 2.35) - 1.51)
    return f


def base_form():
    line = [(0.0, 0.26), (0.62, 0.26), (0.625, 0.28), (0.625, 0.39), (0.61, 0.405), (0.585, 0.41)] + bulge((0.585, 0.42), (0.465, 0.62), 0.035, 8) \
        + [(0.455, 0.63), (0.45, 0.665), (0.455, 0.69)] + bulge((0.485, 0.70), (0.485, 0.81), 0.03, 8) + [(0.45, 0.818), (0.445, 0.84), (0.0, 0.84)]

    def lotus(angle, y, r):
        if not 0.42 < y < 0.62:
            return 0.0
        q = 1.5 * math.tan((angle + TAU / 8) % (TAU / 4) - TAU / 8) + 0.5    # along the side, a petal on each corner
        return 0.04 * leaf(2 * (q - round(q)), (y - 0.42) / 0.2) - 0.012
    return turned(line, 0.004, lotus, squared)


def capital_form():
    line = [(0.0, 3.86), (0.33, 3.86)] + bulge((0.335, 3.87), (0.335, 3.93), 0.022, 6) + [(0.30, 3.94), (0.285, 3.975), (0.30, 4.005)] \
        + bulge((0.36, 4.02), (0.36, 4.30), 0.13, 14) + [(0.33, 4.31), (0.325, 4.335)] + bulge((0.33, 4.34), (0.52, 4.475), -0.035, 8) + [(0.52, 4.50), (0.0, 4.50)]

    def carving(angle, y, r):
        if 4.02 < y < 4.30:    # the ribbed cushion
            t = angle / TAU * 12
            t = 2 * abs(t - round(t))
            return -0.06 * (1 - math.sqrt(1 - 0.95 * t * t)) * min(1.0, 6 * min(y - 4.02, 4.30 - y) / 0.14)
        if 4.335 < y < 4.50:    # petals that open under the slab
            t = angle / TAU * 12
            return 0.035 * leaf(2 * (t - round(t)), (4.495 - y) / 0.155) - 0.01
        return 0.0
    return turned(line, 0.003, carving)


def bracket_form(y0=4.66):
    """Two arms along X, rolls on their underside."""
    def f(x, y, z):
        a = abs(x)
        y -= y0
        under = 0.0 if a < 0.36 else 0.34 * ((a - 0.36) / 0.64) ** 1.5
        roll = 0.0
        if a > 0.36:
            t = (a - 0.36) / 0.2134 % 1.0
            roll = 0.085 * math.sqrt(max(0.0, 1 - (2 * t - 1) ** 2)) - 0.035
        d = max((max(under - roll, 0) - y) * 0.8, y - 0.5, a - 1.0)
        side = abs(z) - 0.30 + (0.018 if 0.40 < y < 0.43 else 0.0) - (0.012 if abs(z) < 0.4 and y > 0.43 else 0.0)
        if 0.36 < a < 0.98 and abs(z) < 0.085:    # a strap down the middle of the rolls
            d = max(min(d, (max(under - 0.075, 0) - y) * 0.8), y - 0.5, a - 1.0)
        h = 0.03 - abs(d - side)
        return max(d, side) + (h * h / 0.12 if h > 0 else 0)
    return f


def worn(form, lo, hi, count, size, seed, cell, tint, lump=0.008, only=None, **kw):
    """A stone with its edges knocked off, as a Part."""
    body = chipped(rough(form, lump, 0.8, 1), lo, hi, count, size, seed, only)
    pad = 0.05
    return carve(body, [a - pad for a in lo], [b + pad for b in hi], cell, mat="carved", tint=tint, **kw)


def build_ruin_pillar_a():
    footing = cut(rough(block(-.68, -.1, -.68, .68, .265, .68, 0.03), 0.012, 0.5), block(-2, -2, -2, 2, 0, 2))
    base = snapped(base_form(), (0.50, 0.45, -0.56), (1, 0.35, -0.8), 0.035, 0.16, 1)
    shaft = shaft_form()
    shaft = snapped(shaft, (0.375, 2.18, 0.20), (1, 0.22, 0.75), 0.03, 0.17, 2)    # a flake as long as an arm
    shaft = snapped(shaft, (0.31, 3.13, -0.31), (1, 0.55, -0.9), 0.045, 0.12, 5)    # and a corner
    slab = snapped(turned([(0, 4.50), (0.50, 4.50), (0.54, 4.53), (0.56, 4.56), (0.56, 4.63), (0.55, 4.66), (0, 4.66)], 0.003, plan=squared),
                   (-0.44, 4.6, -0.50), (-0.8, 0.1, -1), 0.03, 0.14, 3)
    bracket = snapped(bracket_form(), (0.44, 4.95, 0), (1, 0.25, 0.3), 0.07, 0.26, 4)
    bracket = cut(bracket, block(-0.09, 5.06, -0.09, 0.09, 5.3, 0.09, 0.01))    # the hole for the beam's pin
    def carving(x, y, z):    # more triangles for the vanaras and the lotuses, fewer inside the joints
        return 8.0 if 0.99 < y < 1.65 else 3.0 if 2.70 < y < 3.20 else 1.5 if 0.85 < y < 3.85 else 0.05
    def spare(x, y, z):    # time was kind to the figures: chips stay on the edges between them
        u = min(abs(x), abs(z))
        return not (0.95 < y < 1.69 and u < 0.34 or 2.68 < y < 3.22 and u < 0.27)
    foot = [worn(footing, (-.7, 0, -.7), (.7, .27, .7), 6, (.03, .07), 11, 0.026, 0.42, 0.0, detail=0.2, crease=28),
            worn(base, (-.67, .26, -.67), (.67, .84, .67), 14, (.02, .05), 12, 0.014, 0.55, detail=lambda x, y, z: 0.05 if y < 0.262 or y > 0.838 else 1.2, crease=28)]
    top = [worn(shaft, (-.42, .84, -.42), (.42, 3.86, .42), 18, (.018, .05), 13, 0.012, 0.5, 0.003, spare, detail=carving, crease=28),
           worn(placed(capital_form(), 0.012, 0, -0.008), (-.54, 3.86, -.54), (.54, 4.5, .54), 7, (.015, .04), 14, 0.013, 0.58, detail=1.0, crease=28),
           worn(placed(slab, -0.015, 0, 0.01, 2), (-.6, 4.5, -.6), (.6, 4.66, .6), 8, (.018, .045), 15, 0.016, 0.45, crease=28),
           worn(placed(bracket, 0, 0, 0, -1.5), (-1.02, 4.66, -.34), (1.02, 5.16, .34), 12, (.02, .06), 16, 0.017, 0.52, detail=1.3, crease=28)]
    top = [p.moved(0, -0.848, 0).turned(-0.9, "z").turned(0.7, "x").moved(0, 0.84, 0) for p in top]    # it has begun to lean
    return simplify(foot + top, 5950)


PROPS = [Prop("ruin_pillar_a", build_ruin_pillar_a, "Standing pillar with running vanaras on its lower block, one bracket arm lost",
              "Rishyamuka court, old halls in the forest", (1.66, 5.17, 1.38), 6000, "boxes",
              ((0, 0, 0, 1.25, 0.84, 1.25, 0), (0, 0.84, 0, 0.8, 3.1, 0.8, 0), (0, 3.94, 0, 1.05, 0.72, 1.05, 0), (-0.28, 4.66, 0, 1.4, 0.5, 0.62, -1.5)),
              reach=0.18, close=((0, 1.35, 0, 3.4, 0, 6), (0, 0.6, 0, 4.4, -40, 20), (0, 4.4, 0, 4.6, 30, -14)),
              looked="""
Five rounds. The first was too busy for its triangles: strings of pearls and small petals fell apart, so the carving is now bolder and there is less of it. Chips had taken the head off a vanara; they now stay on the edges between the figures. The runner looked like a dog in a party hat and got a crown, a blunt muzzle, a stretched arm and a thick curling tail. The arrises were soapy: they are crisp now, with a few large breaks (a flake from the shaft, a corner of the upper block, one bracket arm) in place of many small ones. Flat faces no longer show smudges beside the chips. It leans by about a degree, and may be sunk up to 0.2 m into the ground.
""")]
