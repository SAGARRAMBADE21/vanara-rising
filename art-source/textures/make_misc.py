"""Water, noise, bark, stone, cloth, fur and metal maps."""
import sys

import numpy as np
from scipy import ndimage as nd

from kit import S, XX, YY, cells, cloud, image, mix, norm, normal, OUT, pack, ramp, smooth

SHOW = []


def put(name, packed, both=True):
    colour, detail = packed
    image(colour[..., :3]).save(OUT / f"{name}_colour.webp", quality=88, method=4)
    if both:
        image(detail).save(OUT / f"{name}_detail.webp", quality=92, method=4)
    SHOW.append(colour[::4, ::4, :3])


def water():
    waves = cloud(71, 1.7, 3, 60) * .7 + cloud(72, 1.3, 12, 160) * .3
    n = normal(waves, 7.0)
    foam_d, foam_e, _ = cells(73, 260, 1, .08)
    foam = (1 - smooth(0, .22, foam_e)) * smooth(.3, .75, cloud(74, 1.4))
    image(np.dstack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, foam, norm(waves)])).save(OUT / "water.webp", quality=93, method=4)
    streak = cloud(75, 1.1, 2, stretch=(1, .06))
    streak2 = cloud(76, 1.0, 4, stretch=(1, .12))
    image(np.dstack([streak, streak2, cloud(77, 1.5), cloud(78, 1.9)])).save(OUT / "falls.webp", quality=90, method=4)
    image(np.dstack([cloud(81, 1.8), cloud(82, 1.4), cloud(83, 1.0), cloud(84, 2.2)])).save(OUT / "noise.webp", quality=95, method=4)


def bark():
    ridges = cloud(91, 1.3, 3, stretch=(1, .16))
    d, edge, i = cells(92, 340, 1, .1)
    fine = cloud(93, 1.0, 30, stretch=(1, .3))
    h = norm(np.abs(ridges - .5) * -1.4 + fine * .22 + smooth(0, .2, edge) * .22)
    colour = ramp(h * .8 + fine * .2, [(30, 23, 18), (72, 56, 42), (118, 98, 76), (150, 132, 108)])
    moss = smooth(.5, .74, cloud(94, 1.7)) * smooth(.35, .8, h)
    put("bark", pack(mix(colour, np.array([66, 84, 30]) / 255, moss * .75), h, .85 - .1 * h, 5))


def carved():
    """Temple stone: bands of lotus petals, beads and figures' niches."""
    v = YY * 4
    band, y = np.floor(v).astype(int), np.mod(v, 1)
    h = np.full((S, S), .5, np.float32)
    u = np.mod(XX * 8, 1) - .5
    petal = np.clip(1 - np.abs(u) * 2.3 * (1 + 1.6 * smooth(.35, .95, y)), 0, 1) * smooth(.06, .2, y) * (1 - smooth(.78, .94, y))
    h = np.where(band == 0, .3 + .55 * np.sqrt(petal) + .1 * np.exp(-(u / .03) ** 2) * (petal > 0), h)
    ub, yb = np.mod(XX * 16, 1) - .5, y - .5
    bead = np.sqrt(np.clip(1 - (ub ** 2 + (yb * .5 * 2) ** 2) * 6.5, 0, 1))
    h = np.where(band == 1, .3 + .6 * bead, h)
    uu = XX * 6 * 2 * np.pi
    vine = np.exp(-((y - .5 - .26 * np.sin(uu)) / .07) ** 2)
    curl = np.hypot(np.mod(XX * 12 + .25, 1) - .5, (y - .5 + .2 * np.sign(np.sin(uu))) * 1.4)
    swirl = np.exp(-((curl - .22) / .06) ** 2) + np.exp(-(curl / .09) ** 2)
    h = np.where(band == 2, .3 + .5 * np.clip(vine + swirl, 0, 1), h)
    ua = np.mod(XX * 5, 1) - .5
    arch = np.maximum(np.abs(ua) * 1.0 - .34, np.where(y < .45, np.hypot(ua, (y - .45) * .9) - .34, -1))
    body = np.minimum(np.hypot(ua, (y - .34) * 1.0) - .085, np.maximum(np.abs(ua) - .13 + .1 * np.abs(y - .55), np.abs(y - .64) - .2))
    h = np.where(band == 3, .34 + .4 * smooth(0, .03, arch) + .3 * np.sqrt(np.clip(-body * 9, 0, 1)), h)
    line = np.minimum(y, 1 - y)
    h = np.where(line < .05, .85, h)
    wear, fine = cloud(101, 1.7), cloud(102, 1.0, 12)
    h = nd.gaussian_filter(h, 2.4, mode="wrap") * (.8 + .2 * wear) + fine * .07 - smooth(.72, .84, cloud(103, 1.3)) * .13
    colour = ramp(norm(h * .7 + wear * .5 + fine * .15), [(58, 52, 45), (110, 98, 82), (156, 142, 118), (184, 170, 144)])
    colour = mix(colour, np.array([54, 64, 34]) / 255, smooth(.6, .85, cloud(104, 1.6)) * .5)
    put("carved", pack(colour, h, .7 + .2 * fine, 6))


def boulder():
    big, fine = cloud(111, 1.9), cloud(112, 1.0, 8)
    d, edge, i = cells(113, 40, 1, .2)
    h = big * .5 + np.random.default_rng(3).random(i.max() + 1)[i] * .2 + fine * .22 - (1 - smooth(0, .05, edge)) * .15
    colour = ramp(norm(h + fine * .3), [(62, 60, 58), (102, 98, 92), (146, 140, 130)])
    moss = smooth(.52, .72, cloud(114, 1.6))
    put("boulder", pack(mix(colour, np.array([62, 78, 34]) / 255, moss * .5), h, .7 + .2 * fine, 4))


def skin():
    """Bare, weathered vanara skin: pores, creases and short hair direction."""
    pores = cells(121, 9000, 1)[0]
    crease = 1 - smooth(0, .07, cells(122, 1400, 1, .03)[1])
    hair = cloud(123, .8, 40, stretch=(1, .14))
    h = .5 + smooth(0, .4, pores) * .16 - crease * .16 + hair * .22 + cloud(124, 1.6) * .2
    tone = norm(cloud(125, 1.6) * .7 + hair * .3)
    put("skin", pack(ramp(tone, [(168, 150, 138), (214, 202, 192), (246, 240, 234)]), h, .55 + .2 * hair, 1.7))


def fur():
    a, b = cloud(131, .9, 30, stretch=(1, .09)), cloud(132, 1.0, 12, stretch=(1, .16))
    clump = cloud(133, 1.4, 4, stretch=(1, .35))
    h = norm(a * .5 + b * .4 + clump * .5)
    put("fur", pack(ramp(h, [(70, 62, 56), (150, 140, 130), (216, 208, 198), (255, 250, 244)]), h, .78 + 0 * h, 3.4))


def cloth():
    u, v = np.sin(XX * 2 * np.pi * 128), np.sin(YY * 2 * np.pi * 128)
    weave = np.where((np.floor(XX * 128) + np.floor(YY * 128)) % 2 == 0, np.abs(u), np.abs(v))
    fold = cloud(141, 1.8, 2, 20, stretch=(1, .3))
    h = weave * .16 + fold * .9
    border = smooth(.86, .87, YY) * (1 - smooth(.97, .98, YY))
    motif = (np.hypot(np.mod(XX * 24, 1) - .5, (YY - .92) * 24 / 1.0) < .36) * border
    colour = ramp(norm(fold * .8 + weave * .3), [(150, 142, 136), (214, 208, 202), (250, 246, 242)])
    put("cloth", pack(colour, h + motif * .2, .82 - .3 * motif, 2.2))


def metal():
    dents, scratch = cloud(151, 1.7), cloud(152, .8, 60, stretch=(.1, 1))
    d, edge, i = cells(153, 60, 1, .04)
    hammer = 1 - smooth(0, .75, d)
    h = dents * .4 + hammer * .5 + scratch * .1
    tarnish = smooth(.55, .82, cloud(154, 1.5))
    colour = mix(ramp(norm(h), [(168, 162, 150), (214, 208, 196), (250, 246, 236)]), np.array([92, 78, 58]) / 255, tarnish * .55)
    put("metal", pack(colour, h, .26 + .4 * tarnish + .12 * scratch, 1.6))


if __name__ == "__main__":
    for make in (water, bark, carved, boulder, skin, fur, cloth, metal):
        make()
    if len(sys.argv) > 1:
        image(np.concatenate([np.concatenate(SHOW[:4], 1), np.concatenate((SHOW + SHOW)[4:8], 1)])).save(sys.argv[1], quality=88)
