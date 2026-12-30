"""Step 2: finds where the river runs on the measured land, smooths the roads away and cuts the beds of river, lake and stream.
Reads valley.png and valley.json, writes ground.png and ground.json (the land Unreal loads) and water.json (courses, widths and levels)."""
import heapq
import json

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

Image.MAX_IMAGE_PIXELS = None
info = json.load(open("land/valley.json"))
STEP, MID = info["scale_z"] / 128 / 100, info["location_z_cm"] / 100
h = (np.asarray(Image.open("land/valley.png")).astype(np.float32) - 32768) * STEP + MID
N = h.shape[0]
rng = np.random.default_rng(7)

LAKE = (2750, 2440, 260, 165, 36)       # middle x, y, half length, half width, turn in degrees
FALL_TOP, FALL_FOOT = (2208, 264), (2248, 364)
K = 8
small = h[:4064, :4064].reshape(508, K, 508, K).min((1, 3))


def noise(size, cell):
    n = nd.zoom(rng.standard_normal((size // cell + 4,) * 2).astype(np.float32), cell, order=3)[:size, :size]
    return n / n.std()


def route(start, end, cost):
    """Cheapest way over the 8 m grid, start and end in metres."""
    a, b = [(p[1] // K, p[0] // K) for p in (start, end)]
    best, back, q = {a: 0.0}, {}, [(0.0, a)]
    while q:
        c, p = heapq.heappop(q)
        if p == b:
            break
        if c > best[p]:
            continue
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                v = (p[0] + dy, p[1] + dx)
                if v != p and 0 <= v[0] < 508 and 0 <= v[1] < 508:
                    n = c + cost(p, v) * (dx * dx + dy * dy) ** .5
                    if n < best.get(v, 1e18):
                        best[v], back[v] = n, p
                        heapq.heappush(q, (n, v))
    way = [b]
    while way[-1] != a:
        way.append(back[way[-1]])
    return np.array([(x * K + 4, y * K + 4) for y, x in reversed(way)], float)


def even(line, gap, soft):
    """The line smoothed over `soft` metres, with a point every `gap` metres."""
    at = np.r_[0, np.cumsum(np.hypot(*np.diff(line, axis=0).T))]
    fine = np.c_[np.interp(np.arange(0, at[-1], 2), at, line[:, 0]), np.interp(np.arange(0, at[-1], 2), at, line[:, 1])]
    fine = nd.gaussian_filter1d(fine, soft / 2, axis=0, mode="nearest")
    at = np.r_[0, np.cumsum(np.hypot(*np.diff(fine, axis=0).T))]
    want = np.linspace(0, at[-1], max(2, int(at[-1] / gap) + 1))
    return np.c_[np.interp(want, at, fine[:, 0]), np.interp(want, at, fine[:, 1])]


def sample(grid, line):
    return nd.map_coordinates(grid, [line[:, 1], line[:, 0]], order=1, mode="nearest")


# courses
low = small - nd.median_filter(small, 31)
river_cost = 0.05 + np.exp(np.clip(low + 1, -2, 5) * 1.3) + 4 * np.clip(small - np.interp(np.arange(508) * K, [0, 1200, 2600, 4064], [6, 5, 3, 3]), 0, 50)
river = even(route((4, 1680), (4058, 3690), lambda p, v: river_cost[v]), 5, 26)
stream = even(route(FALL_FOOT, (2128, 2210), lambda p, v: 1 + 6 * max(0, small[v] - small[p]) + 0.02 * max(0, small[v]) ** .5), 5, 14)
# the stream winds where the ground is flat, and ends in the river
side = np.gradient(nd.gaussian_filter1d(stream, 6, axis=0), axis=0)[:, ::-1] * [-1, 1]
side /= np.hypot(*side.T)[:, None]
run = np.arange(len(stream)) * 5.0
bend = 15 * np.sin(run / 27 + 1.7 * np.sin(run / 71)) * np.clip((45 - sample(small, stream)) / 30, 0, 1) * np.clip((run[-1] - run) / 60, 0, 1)
stream = even(stream + side * bend[:, None], 5, 5)
gap = np.array([np.hypot(*(river - q).T).min() for q in stream])
stream = stream[:np.flatnonzero(gap < 5)[0] + 1]

# smooth the valley floor: roads, ditches and building pads go, the large forms stay
wide = nd.gaussian_filter(h, 13)
slope = np.hypot(*np.gradient(nd.gaussian_filter(h, 8)))
flat = np.clip((34 - wide) / 14, 0, 1) * np.clip((0.26 - slope) / 0.12, 0, 1)
flat = nd.gaussian_filter(flat, 6)
h += flat * (wide - h + 0.35 * noise(N, 64) + 0.10 * noise(N, 16))
del wide, slope

# levels: the water only ever goes down
bank = sample(nd.gaussian_filter(h, 22), river)
level = nd.gaussian_filter1d(np.minimum.accumulate(bank - 1.0), 40, mode="nearest")
level = np.minimum.accumulate(level)
turn = np.radians(LAKE[4])
dx, dy = (river - LAKE[:2]).T
inside = np.hypot((dx * np.cos(turn) + dy * np.sin(turn)) / LAKE[2], (dy * np.cos(turn) - dx * np.sin(turn)) / LAKE[3]) < 0.92
first, last = np.flatnonzero(inside)[[0, -1]]
lake_level = float(level[first:last + 1].mean())
level[:first] = np.maximum(level[:first], lake_level)
level[first:last + 1] = lake_level
level[last + 1:] = np.minimum(level[last + 1:], lake_level)
half = 10.5 + 2.2 * nd.gaussian_filter1d(rng.standard_normal(len(river)), 14) / 0.14
half = np.clip(half, 8, 15)

join = int(np.argmin(np.hypot(*(river - stream[-1]).T)))
fall_foot = float(sample(nd.gaussian_filter(h, 6), stream[:1])[0])
stream_level = np.minimum.accumulate(sample(nd.gaussian_filter(h, 5), stream) - 0.5)
stream_level = np.maximum(np.minimum.accumulate(nd.gaussian_filter1d(stream_level, 3, mode="nearest")), level[join])
stream_half = np.interp(np.arange(len(stream)), [0, 6, 60, len(stream)], [9, 3.2, 3.0, 4.2])


def cut(line, water, halfwidth, depth, reach, steep):
    """Cuts a bed along the line; the banks rise with a changing slope and low ground beside the water is lifted."""
    x0, y0 = np.maximum(line.min(0).astype(int) - reach - 20, 0)
    x1, y1 = np.minimum(line.max(0).astype(int) + reach + 20, N)
    mark = np.ones((y1 - y0, x1 - x0), bool)
    index = np.zeros(mark.shape, np.float32)
    fine = np.linspace(0, len(line) - 1, len(line) * 6)
    px = np.interp(fine, np.arange(len(line)), line[:, 0]).round().astype(int) - x0
    py = np.interp(fine, np.arange(len(line)), line[:, 1]).round().astype(int) - y0
    ok = (px >= 0) & (py >= 0) & (px < mark.shape[1]) & (py < mark.shape[0])
    mark[py[ok], px[ok]] = False
    index[py[ok], px[ok]] = fine[ok]
    far, (iy, ix) = nd.distance_transform_edt(mark, return_indices=True)
    index = index[iy, ix]
    del iy, ix
    w, hw = [np.interp(index, np.arange(len(line)), q).astype(np.float32) for q in (water, halfwidth)]
    out = far.astype(np.float32) - hw
    side = steep * (1 + 0.8 * np.tanh(rough[y0:y1, x0:x1]))
    part = h[y0:y1, x0:x1]
    bed = w - depth * np.clip(1 - (far / hw) ** 2, 0, 1) ** 0.6
    banks = np.minimum(part, w + out * side + 12 * np.clip(out / reach, 0, 1) ** 3)
    banks = np.where(out < reach * 0.6, np.maximum(banks, w + np.minimum(out * 0.12, 0.7)), banks)
    near = np.clip((reach - out) / 12, 0, 1)
    new = np.where(out < 0, bed, part + near * (banks - part))
    soft = nd.gaussian_filter(new, 1.6)
    h[y0:y1, x0:x1] = np.where((out > 0) & (out < reach + 4), soft, new)


rough = noise(N, 48)
cut(stream, stream_level, stream_half, 0.9, 16, 0.55)
cut(river[:first + 4], level[:first + 4], half[:first + 4], 2.4, 60, 0.16)
cut(river[last - 3:], level[last - 3:], half[last - 3:], 2.4, 60, 0.16)

# lake: an uneven oval with a slow shore
a = np.linspace(0, 2 * np.pi, 360, endpoint=False)
wobble = 1 + 0.10 * np.sin(2 * a + 1.0) + 0.07 * np.sin(3 * a + 2.1) + 0.04 * np.sin(5 * a + 0.4)
lx, ly = LAKE[2] * wobble * np.cos(a), LAKE[3] * wobble * np.sin(a)
shore = np.c_[LAKE[0] + lx * np.cos(turn) - ly * np.sin(turn), LAKE[1] + lx * np.sin(turn) + ly * np.cos(turn)]
R = 420
box = Image.new("L", (2 * R, 2 * R))
ImageDraw.Draw(box).polygon([(x - LAKE[0] + R, y - LAKE[1] + R) for x, y in shore], fill=1)
wet = np.asarray(box, bool)
out = nd.distance_transform_edt(~wet) - nd.distance_transform_edt(wet)
ys, xs = slice(LAKE[1] - R, LAKE[1] + R), slice(LAKE[0] - R, LAKE[0] + R)
part = h[ys, xs]
old_bed = part.copy()
side = 0.07 * (1 + 0.7 * np.tanh(rough[ys, xs]))
bed = lake_level + np.maximum(out * side, -6 - 1.0 * np.tanh(rough[ys, xs]))
banks = np.maximum(np.minimum(part, lake_level + out * side + 12 * np.clip(out / 70, 0, 1) ** 3), lake_level + np.minimum(out * 0.08, 0.6))
near = np.clip((70 - out) / 40, 0, 1)
new = np.where(out < 0, np.minimum(bed, np.where(old_bed < lake_level, old_bed, bed)), part + near * (banks - part))
mouth = np.zeros((2 * R, 2 * R), bool)
for (x, y), w in [*zip(river[:first + 4], half), *zip(river[last - 3:], half[last - 3:])]:
    X, Y = int(x - LAKE[0] + R), int(y - LAKE[1] + R)
    if 0 <= X < 2 * R and 0 <= Y < 2 * R:
        r = int(w)
        mouth[max(0, Y - r):Y + r, max(0, X - r):X + r] = True
new = np.where((out > -25) & (out < 75), nd.gaussian_filter(new, 3), new)
h[ys, xs] = np.where(mouth & (out >= 0), np.minimum(new, old_bed), new)

LOW, HIGH = -14.0, 1275.0  # metres the new map can hold; the measured one ends at the old valley floor
assert h.min() > LOW and h.max() < HIGH
info.update(scale_z=(HIGH - LOW) / 512 * 100, location_z_cm=(HIGH + LOW) / 2 * 100, lowest_m=round(float(h.min()), 1), highest_m=round(float(h.max()), 1))
json.dump(info, open("land/ground.json", "w"), indent=1)
raw = np.round((h - (HIGH + LOW) / 2) / (info["scale_z"] / 12800) + 32768).astype(np.uint16)
Image.fromarray(raw).save("land/ground.png")


def course(line, water, halfwidth, depth, every, a=0, b=None):
    keep = np.unique(np.r_[np.arange(a, (b or len(line)), every), (b or len(line)) - 1])
    return [dict(x=round(float(line[i, 0]), 1), y=round(float(line[i, 1]), 1), z=round(float(water[i]), 2),
                 width=round(float(halfwidth[i] * 2), 1), depth=depth) for i in keep]


flat = int(np.flatnonzero(stream_level > 14)[-1])  # above this the stream is white rapids, made by fall.py
json.dump(dict(river_in=course(river, level, half, 2.4, 7, 0, min(first + 6, len(river))),
               river_out=course(river, level, half, 2.4, 7, max(0, last - 6)),
               stream=course(stream, stream_level, stream_half, 0.9, 4, flat),
               cascade=course(stream, stream_level, stream_half, 0.9, 1, 0, flat + 4),
               lake=dict(z=round(lake_level, 2), depth=6, shore=[[round(float(x), 1), round(float(y), 1)] for x, y in shore[::12]]),
               fall=dict(top=[*FALL_TOP, round(float(h[FALL_TOP[1], FALL_TOP[0]]), 1)], foot=[*FALL_FOOT, round(fall_foot, 1)])),
          open("land/water.json", "w"), indent=0)
print("river %.0f m long, from %.1f to %.1f m; lake at %.2f m; stream %.0f m long, from %.0f to %.1f m" % (
    len(river) * 5, level[0], level[-1], lake_level, len(stream) * 5, stream_level[0], stream_level[-1]))
