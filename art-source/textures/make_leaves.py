"""One sheet with every kind of leaf, 4 by 4 cells of 512 pixels, colour and cut-out."""
import sys

import numpy as np
from PIL import Image
from scipy import ndimage as nd

from kit import OUT

C, SS = 512, 2
R = C * SS


class Cell:
    def __init__(self, seed):
        self.rgb = np.zeros((R, R, 3), np.float32)
        self.a = np.zeros((R, R), np.float32)
        self.rng = np.random.default_rng(seed)

    def leaf(self, x, y, angle, length, width, colour, shape=2.0, tip=.35, ribs=16, light=1.0, bend=0.0):
        """Places one leaf with its foot at x, y (0..1, y up). Angle 0 points up."""
        n = int(length * R * 1.5) + 8
        cx, cy = x * R, (1 - y) * R
        dx, dy = np.sin(angle), -np.cos(angle)
        mx, my = cx + dx * length * R / 2, cy + dy * length * R / 2
        x0, y0 = int(mx - n / 2), int(my - n / 2)
        xs, ys = np.arange(max(x0, 0), min(x0 + n, R)), np.arange(max(y0, 0), min(y0 + n, R))
        if len(xs) == 0 or len(ys) == 0:
            return
        px, py = np.meshgrid(xs - cx, ys - cy)
        u = (px * dx + py * dy) / (length * R)
        v = (-px * dy + py * dx) / (length * R) - bend * u * u
        uu = np.clip(u, 0, 1)
        half = width / length * np.clip(1 - np.abs(2 * uu ** (1 - tip * .6) - 1) ** shape, 0, 1)
        inside = (u > 0) & (u < 1) & (np.abs(v) < half)
        s = np.abs(v) / np.maximum(half, 1e-4)
        rib = np.exp(-(v * length * R / (1.6 * SS)) ** 2)
        vein = .5 + .5 * np.cos((u * 1.15 - np.abs(v) * .9) * ribs * 2 * np.pi)
        tone = light * (.80 + .22 * u - .16 * s * (v > 0) + .10 * (v < 0) + .22 * rib - .07 * vein * (1 - rib))
        c = np.array(colour)[None, None] * tone[..., None]
        edge = (s > .9)[..., None] * .12
        box = np.ix_(ys, xs)
        self.rgb[box] = np.where(inside[..., None], c * (1 - edge), self.rgb[box])
        self.a[box] = np.where(inside, 1, self.a[box])

    def stem(self, points, width, colour):
        p = np.array(points) * R
        p[:, 1] = R - p[:, 1]
        yy, xx = np.mgrid[0:R, 0:R].astype(np.float32)
        for (ax, ay), (bx, by) in zip(p, p[1:]):
            pad = width * R + 3
            x0, x1 = int(max(min(ax, bx) - pad, 0)), int(min(max(ax, bx) + pad, R))
            y0, y1 = int(max(min(ay, by) - pad, 0)), int(min(max(ay, by) + pad, R))
            if x1 <= x0 or y1 <= y0:
                continue
            X, Y = xx[y0:y1, x0:x1], yy[y0:y1, x0:x1]
            l2 = max((bx - ax) ** 2 + (by - ay) ** 2, 1e-6)
            t = np.clip(((X - ax) * (bx - ax) + (Y - ay) * (by - ay)) / l2, 0, 1)
            d = np.hypot(X - ax - t * (bx - ax), Y - ay - t * (by - ay))
            on = d < width * R / 2
            self.rgb[y0:y1, x0:x1] = np.where(on[..., None], np.array(colour) * (1.1 - d / (width * R))[..., None], self.rgb[y0:y1, x0:x1])
            self.a[y0:y1, x0:x1] = np.where(on, 1, self.a[y0:y1, x0:x1])

    def done(self):
        idx = nd.distance_transform_edt(self.a < .5, return_distances=False, return_indices=True)
        rgb = self.rgb[idx[0], idx[1]]
        small = lambda m: np.asarray(Image.fromarray(m.astype(np.float32)).resize((C, C), Image.BOX))
        return np.dstack([small(rgb[..., i]) for i in range(3)] + [small(self.a)])


def pick(rng, colours):
    a, b = np.array(colours[0]), np.array(colours[1])
    return (a + (b - a) * rng.random()) * (.85 + .3 * rng.random())


GREEN = ([.16, .26, .07], [.36, .46, .13])
DEEP = ([.08, .18, .06], [.20, .34, .11])
LIME = ([.30, .42, .10], [.52, .58, .20])


def twig(seed, colours, count, length, width, shape=2.0, tip=.35, spread=1.15, dead=.04):
    c = Cell(seed)
    r = c.rng
    limbs = [((.5, .0), (.5, .92))] + [((.5, h), (.5 + s * (.3 + r.random() * .12), h + .16 + r.random() * .16)) for h, s in ((.16, 1), (.26, -1), (.42, 1), (.54, -1), (.66, 1))]
    for a, b in limbs:
        c.stem([a, b], .011, [.26, .18, .11])
    for i in range(count):
        a, b = limbs[r.integers(len(limbs))]
        t = .18 + .82 * r.random()
        x, y = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t
        base = np.arctan2(b[0] - a[0], b[1] - a[1])
        colour = pick(r, colours) if r.random() > dead else np.array([.46, .34, .12])
        c.leaf(x, y, base + (r.random() - .5) * 2 * spread, length * (.7 + .5 * r.random()), width * (.8 + .4 * r.random()), colour, shape, tip, 9, .55 + .55 * i / count, (r.random() - .5) * .3)
    return c.done()


def pine(seed):
    c = Cell(seed)
    r = c.rng
    c.stem([(.5, 0), (.5, .95)], .016, [.24, .16, .10])
    for h in np.linspace(.03, .86, 15):
        for s in (-1, 1):
            tip = (.5 + s * (.42 * (1 - h * .72)), h + .12 - .03 * h)
            c.stem([(.5, h), tip], .007, [.22, .16, .09])
            for t in np.linspace(.05, 1, 34):
                x, y = .5 + (tip[0] - .5) * t, h + (tip[1] - h) * t
                for q in (-1, 1):
                    c.leaf(x, y, s * 1.25 + q * (.75 + r.random() * .35), .052, .0042, pick(r, ([.07, .15, .09], [.18, .28, .14])), 4, 0, 1, .7 + .5 * r.random())
    return c.done()


def fern(seed):
    c = Cell(seed)
    r = c.rng
    for lean, tall, x in ((0, .97, .5),):
        c.stem([(x, 0), (x + lean, tall)], .009, [.30, .30, .10])
        for h in np.linspace(.06, .97, 34):
            size = .40 * np.sin(np.pi * min(h * .82 + .16, 1)) ** .8 * (1.05 - h * .55)
            for s in (-1, 1):
                c.leaf(x, h * tall, s * (1.32 - h * .35), size, .024, pick(r, LIME if h > .5 else GREEN), 2.4, .5, 22, .75 + .35 * r.random(), -s * .16)
    return c.done()


def palm(seed):
    c = Cell(seed)
    r = c.rng
    for h in np.linspace(.02, .97, 58):
        size = .47 * np.sin(np.pi * min(h * .8 + .18, 1)) ** .55 * (1 - .3 * h)
        for s in (-1, 1):
            c.leaf(.5, h, s * (1.12 - h * .5) + (r.random() - .5) * .1, size, .013, pick(r, GREEN), 2.6, .3, 1, .7 + .4 * r.random(), -s * .1)
    c.stem([(.5, 0), (.5, .99)], .014, [.44, .42, .18])
    return c.done()


def banana(seed):
    c = Cell(seed)
    c.leaf(.5, .01, 0, .98, .20, [.27, .42, .12], 2.6, .15, 44)
    r = c.rng
    for _ in range(11):       # the wind tears the blade between its veins
        y, s = .15 + .75 * r.random(), r.choice([-1, 1])
        yy, xx = np.mgrid[0:R, 0:R]
        u, v = (xx / R - .5) * s, 1 - yy / R - y
        c.a[(u > .03 + r.random() * .05) & (np.abs(v - u * .55) < .003 + u * .012)] = 0
    c.stem([(.5, 0), (.5, .96)], .013, [.56, .58, .28])
    return c.done()


def vine(seed):
    c = Cell(seed)
    r = c.rng
    for k in range(7):
        x = .1 + k * .13 + r.random() * .03
        low = r.random() * .3
        pts = [(x + .012 * np.sin(h * 14 + k), 1 - h * (1 - low)) for h in np.linspace(0, 1, 16)]
        c.stem(pts, .0055, [.24, .20, .11])
        for px, py in pts:
            for _ in range(4):
                c.leaf(px, py - r.random() * .05, np.pi + (r.random() - .5) * 2.4, .055 + .03 * r.random(), .021, pick(r, GREEN), 1.8, .5, 6, .6 + .5 * r.random())
    return c.done()


def grass(seed, colours, count, heads=False):
    c = Cell(seed)
    r = c.rng
    for i in range(count):
        lean = (r.random() - .5) * 1.0
        tall = .45 + .5 * r.random()
        c.leaf(.5 + (r.random() - .5) * .62, 0, lean * .55, tall, .0125 + .006 * r.random(), pick(r, colours), 3.0, .1, 1, .5 + .55 * i / count, lean * .35)
        if heads and i % 4 == 0:
            x, y = .5 + (r.random() - .5) * .5, .55 + .3 * r.random()
            c.stem([(x, 0), (x + lean * .1, y)], .005, [.5, .44, .2])
            for t in np.linspace(0, 1, 13):
                for s in (-1, 1):
                    c.leaf(x + lean * .1, y + t * .15, s * .5, .04, .007, [.66, .56, .30], 2, .3, 1, .9)
    return c.done()


def flower(seed):
    """Gajapushpi, the garland flower: heavy orange blossoms over broad leaves."""
    c = Cell(seed)
    r = c.rng
    for i in range(26):
        c.leaf(.5 + (r.random() - .5) * .2, .02, (r.random() - .5) * 2.4, .34 + .16 * r.random(), .055, pick(r, DEEP), 2, .4, 10, .6 + .4 * r.random(), .1)
    for x, y in ((.30, .56), (.5, .80), (.70, .60), (.42, .42), (.62, .40), (.20, .36), (.80, .38)):
        c.stem([(.5, .05), (x, y)], .008, [.22, .30, .10])
        for ring, (n, l, col) in enumerate(((13, .115, [.90, .34, .06]), (11, .088, [1.0, .50, .08]), (9, .056, [1.0, .72, .18]))):
            for k in range(n):
                c.leaf(x, y, k / n * 2 * np.pi + ring * .3, l, .024, np.array(col) * (.85 + .25 * r.random()), 1.8, .5, 3, 1.0)
        for k in range(12):
            c.leaf(x, y, k / 12 * 2 * np.pi, .02, .008, [.62, .26, .05], 2, .3, 1)
    return c.done()


def lotus_leaf(seed):
    c = Cell(seed)
    yy, xx = np.mgrid[0:R, 0:R] / R
    dx, dy = xx - .5, yy - .5
    rad, ang = np.hypot(dx, dy), np.arctan2(dy, dx)
    edge = .465 + .012 * np.sin(ang * 9) + .008 * np.sin(ang * 23)
    ribs = np.exp(-(np.mod(ang / (2 * np.pi) * 22, 1) - .5) ** 2 / .003) * smooth_in(rad)
    notch = (np.abs(ang) < .09) & (rad > .1)
    c.a = ((rad < edge) & ~notch).astype(np.float32)
    tone = .7 + .5 * rad + .28 * ribs + .05 * np.sin(ang * 5)
    c.rgb = np.array([.17, .34, .15])[None, None] * tone[..., None] + (np.exp(-(rad / .03) ** 2) * .3)[..., None]
    c.rgb = np.where((rad > edge - .015)[..., None], np.array([.40, .34, .16]), c.rgb).astype(np.float32)
    return c.done()


def smooth_in(r):
    return np.clip(r * 6, 0, 1) * np.clip((.47 - r) * 8, 0, 1)


def petals(seed):
    c = Cell(seed)
    for i, x in enumerate((.17, .5, .83)):
        c.leaf(x, .03, 0, .92, .15, [[.96, .66, .74], [.98, .84, .88], [.95, .50, .62]][i], 2.0, .55, 0.01)
    yy = np.linspace(1, 0, R)[:, None, None]
    c.rgb = c.rgb * (.86 + .2 * yy) + np.array([.10, .0, .04]) * np.clip(yy - .6, 0, 1)
    return c.done()


def ground_cover(seed):
    c = Cell(seed)
    r = c.rng
    for i in range(70):
        x, y = .5 + (r.random() - .5) * .8, .05 + .8 * r.random()
        for k in range(3):
            c.leaf(x, y, k * 2.09 + r.random(), .10 + .05 * r.random(), .045, pick(r, GREEN), 1.7, .1, 5, .5 + .6 * i / 70)
    return c.done()


if __name__ == "__main__":
    cells = [
        twig(1, GREEN, 170, .15, .046), twig(2, DEEP, 150, .17, .060, 2.2), twig(3, DEEP, 105, .20, .078, 1.8, .2), twig(4, LIME, 260, .09, .034, 1.8),
        pine(5), fern(6), palm(7), banana(8),
        vine(9), twig(10, ([.30, .10, .06], [.55, .26, .08]), 170, .13, .045), grass(11, GREEN, 60), grass(12, ([.36, .36, .14], [.62, .56, .28]), 54, True),
        flower(13), lotus_leaf(14), petals(15), ground_cover(16),
    ]
    sheet = np.concatenate([np.concatenate(cells[i:i + 4], 1) for i in range(0, 16, 4)])
    im = Image.fromarray(np.clip(sheet * 255 + .5, 0, 255).astype(np.uint8), "RGBA")
    im.save(OUT / "leaves.png", optimize=True)
    if len(sys.argv) > 1:
        bg = Image.new("RGBA", im.size, (120, 130, 140, 255))
        bg.alpha_composite(im)
        bg.convert("RGB").resize((1024, 1024)).save(sys.argv[1], quality=88)
