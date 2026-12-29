"""The ground: grass, forest floor, rock, river gravel, snow, trail, paving. One strip per map."""
import sys

import numpy as np
from scipy import ndimage as nd

from kit import S, XX, YY, cells, cloud, image, mix, norm, OUT, pack, ramp, smooth, stamp


def turned(rng, size, make):
    a = rng.random() * np.pi * 2
    y, x = np.mgrid[-1:1:size * 1j, -1:1:size * 1j]
    return make(x * np.cos(a) + y * np.sin(a), -x * np.sin(a) + y * np.cos(a), rng)


def blade(rng, size):
    def make(u, v, r):
        bend, w = (r.random() - .5) * .9, .05 + r.random() * .035
        width = w * np.clip(1 - np.abs(u) ** 1.5, 0, 1)
        d = np.abs(v - bend * u * u)
        return (d < width).astype(np.float32), 1 - d / np.maximum(width, 1e-3), r.random()
    return turned(rng, size, make)


def leaf(rng, size):
    def make(u, v, r):
        fat = .26 + r.random() * .3
        width = fat * np.clip(1 - np.abs(u) ** 2.2, 0, 1) * (1 - .35 * u)
        inside = (np.abs(v) < width) & (np.abs(u) < .96)
        rib = np.exp(-(v / .025) ** 2)
        vein = .5 + .5 * np.cos((u * 1.2 + np.abs(v) * 1.1) * 34)
        return inside.astype(np.float32), np.clip(.55 + np.abs(v) / fat * .5 - rib * .5 - vein * .1, 0, 1), r.random()
    return turned(rng, size, make)


def grass():
    h, v, s = stamp(7000, 1, 92, blade)
    base = cloud(3, 1.4)
    colour = ramp(v * .75 + base * .25, [(38, 52, 20), (62, 84, 28), (92, 108, 40), (124, 122, 58)])
    colour = mix(np.broadcast_to(np.array([52, 42, 28]) / 255, colour.shape).copy(), 0, np.zeros((S, S))) * (h < .2)[..., None] + colour * (h >= .2)[..., None]
    colour *= (.45 + .65 * norm(h))[..., None]
    return pack(colour, nd.gaussian_filter(h, .8, mode="wrap") * .6 + base * .4, .82 - .12 * v, 3.0)


def litter():
    soil = cloud(11, 1.3)
    h, v, s = stamp(1500, 12, 74, leaf)
    t, tv, ts = stamp(260, 13, 150, lambda r, z: turned(r, z, lambda u, w, q: ((np.abs(w - .12 * np.sin(u * 4 + q.random() * 6)) < .018) * 1., 1 - np.abs(w) * 30 * 0, q.random())))
    leaves = ramp(v, [(48, 30, 18), (96, 58, 28), (128, 84, 40), (78, 74, 34), (58, 66, 30)])
    colour = np.where((h > 0)[..., None], leaves * (.55 + .6 * s)[..., None], ramp(soil, [(26, 20, 14), (52, 40, 27)]))
    colour = np.where((t > h)[..., None], ramp(tv, [(58, 44, 32), (96, 78, 58)]), colour)
    moss = smooth(.62, .8, cloud(17, 1.8))
    colour = mix(colour, np.array([48, 68, 22]) / 255, moss * .7)
    hh = np.maximum(h, t) * .75 + soil * .3 + moss * .1
    return pack(colour * (.55 + .5 * norm(hh))[..., None], nd.gaussian_filter(hh, .7, mode="wrap"), .78 + .12 * soil - .14 * (h > 0), 2.6)


def rock():
    big = cloud(21, 1.9, stretch=(1, 2.2))
    d, edge, i = cells(22, 90, 1, .16)
    cracks = 1 - smooth(0, .09, edge + (cloud(23, 1.2) - .5) * .05)
    d2, edge2, i2 = cells(24, 900, 1, .06)
    fine = cloud(25, 1.05)
    tone = np.random.default_rng(4).random(i.max() + 1)[i]
    layers = .5 + .5 * np.sin((YY * 9 + big * 1.5) * 2 * np.pi)
    h = big * .55 + tone * .16 + fine * .16 + layers * .1 - cracks * .3 - (1 - smooth(0, .06, edge2)) * .05
    colour = ramp(norm(big * .5 + tone * .3 + fine * .4), [(66, 62, 58), (104, 97, 88), (140, 130, 116), (170, 160, 144)])
    rust = smooth(.55, .8, cloud(27, 1.7, stretch=(2.5, 1)))
    colour = mix(colour, np.array([118, 86, 60]) / 255, rust * .4)
    lichen = smooth(.66, .8, cloud(28, 1.5)) * smooth(.4, .6, fine)
    colour = mix(colour, np.array([128, 132, 98]) / 255, lichen * .55)
    return pack(colour * (1 - cracks * .6)[..., None], h, .72 + .2 * fine, 5.2)


def gravel():
    d, edge, i = cells(31, 1500, .9, .02)
    big_d, big_edge, big_i = cells(32, 150, 1, .03)
    rng = np.random.default_rng(6)
    tone, tint, size = rng.random(i.max() + 1), rng.random(i.max() + 1), rng.random(i.max() + 1)
    pebble = smooth(.02, .5, edge) * (.4 + .6 * size[i])
    large = (rng.random(big_i.max() + 1)[big_i] > .62) * smooth(.06, .5, big_edge)
    h = np.maximum(pebble * .45, large) + cloud(33, 1.4) * .1
    colour = ramp(tone[i], [(72, 70, 68), (112, 106, 98), (150, 140, 124), (178, 170, 156)])
    colour = mix(colour, np.array([126, 92, 72]) / 255, (tint[i] > .8) * .55)
    colour = np.where((large > pebble * .45)[..., None], ramp(rng.random(big_i.max() + 1)[big_i], [(84, 82, 80), (134, 127, 116), (120, 104, 90)]), colour)
    sand = 1 - smooth(.05, .22, h)
    colour = mix(colour, np.array([128, 112, 86]) / 255, sand * .85) * (.62 + .45 * norm(h))[..., None]
    return pack(colour, h, .62 + .25 * sand, 4.4)


def snow():
    a, b = cloud(41, 2.0), cloud(42, 1.0, 60)
    drift = .5 + .5 * np.sin((XX * 7 + a * 1.7) * 2 * np.pi)
    h = a * .7 + drift * .12 + b * .05
    return pack(ramp(norm(a + b * .3), [(200, 212, 230), (232, 238, 246), (250, 251, 253)]), h, .42 + .25 * b, 1.6)


def trail():
    a, b = cloud(51, 1.6), cloud(52, 1.0, 20)
    d, edge, i = cells(53, 420, 1, .04)
    stone = (np.random.default_rng(8).random(i.max() + 1)[i] > .84) * smooth(.05, .45, edge)
    h = a * .5 + b * .16 + stone * .5
    colour = ramp(norm(a * .7 + b * .4), [(78, 58, 40), (112, 86, 60), (146, 116, 84), (166, 138, 104)])
    colour = mix(colour, np.array([132, 124, 112]) / 255, (stone > .15) * .8)
    return pack(colour * (.7 + .35 * norm(h))[..., None], h, .86 - .1 * stone, 2.8)


def paving():
    rows = 6
    row = np.floor(YY * rows)
    shift = np.mod(row * .5, 1) / 4
    u, v = np.mod((XX + shift) * 4, 1), np.mod(YY * rows, 1)
    n = np.floor(np.mod(XX + shift, 1) * 4) + row * 4
    wob = (cloud(61, 1.6) - .5) * .05
    gap = np.minimum(np.minimum(u, 1 - u) * rows / 4 * 1.0, np.minimum(v, 1 - v)) + wob
    slab = smooth(.015, .055, gap)
    tone = np.random.default_rng(9).random(64)[n.astype(int)]
    wear, fine = cloud(62, 1.8), cloud(63, 1.0, 10)
    pits = smooth(.7, .82, cloud(64, 1.1, 24))
    h = slab * (.6 + tone * .1) + wear * .22 + fine * .06 - pits * .06
    colour = ramp(norm(tone * .5 + wear * .5 + fine * .25), [(96, 88, 78), (134, 122, 106), (164, 150, 130)])
    moss = (1 - slab) * .9 + smooth(.72, .86, wear) * .5
    colour = mix(colour, np.array([58, 66, 34]) / 255, np.clip(moss, 0, 1) * .75)
    return pack(colour * (.7 + .35 * norm(h))[..., None], h, .6 + .25 * fine + .1 * (1 - slab), 3.6)


if __name__ == "__main__":
    done = [f() for f in (grass, litter, rock, gravel, snow, trail, paving)]
    image(np.concatenate([d[0] for d in done])).save(OUT / "ground_colour.webp", quality=90, method=4)
    image(np.concatenate([d[1] for d in done])).save(OUT / "ground_detail.webp", quality=93, method=4)
    if len(sys.argv) > 1:
        view = np.concatenate([np.concatenate([d[0][:512, :512, :3], d[1][:512, :512, :3]]) for d in done[:4]], 1)
        view2 = np.concatenate([np.concatenate([d[0][:512, :512, :3], d[1][:512, :512, :3]]) for d in done[4:]], 1)
        view2 = np.pad(view2, ((0, 0), (0, 512), (0, 0)))
        image(np.concatenate([view, view2])).resize((1024, 1024)).save(sys.argv[1], quality=88)
