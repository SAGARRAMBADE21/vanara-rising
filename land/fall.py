"""Step 2, waterfall: the sheets of water over the cliff at their true path, and the texture of falling water.
Reads ground.png and ground.json, writes fall.json (points in metres) and fall.png. The texture is computed, nothing is copied."""
import json

import numpy as np
from PIL import Image
from scipy import ndimage as nd

Image.MAX_IMAGE_PIXELS = None
info = json.load(open("land/ground.json"))
h = (np.asarray(Image.open("land/ground.png")).astype(np.float32) - 32768) * info["scale_z"] / 12800 + info["location_z_cm"] / 100
LIP = np.array([2219.0, 296.0])
OUT = np.array([0.42, 0.908])
SIDE = np.array([OUT[1], -OUT[0]])
FOOT = json.load(open("land/water.json"))["cascade"][0]["z"]


def ground(p):
    return nd.map_coordinates(h, [p[..., 1], p[..., 0]], order=1, mode="nearest")


reach = np.arange(-12, 130, 0.5)


def sheet(speed, top, bottom, ahead, columns=13):
    """One curtain: leaves the lip with this speed (m/s), top and bottom width, metres ahead of the rock."""
    lip = float(ground(LIP[None])[0])
    z = np.r_[lip + 0.4, np.linspace(lip, FOOT + 0.3, 170)]
    part = (lip - z).clip(0)
    u = np.linspace(-1, 1, columns)
    far = np.zeros((len(z), columns))
    base = LIP + 0 * SIDE
    for j, c in enumerate(u):
        wide = c * np.interp(part, [0, 60, 430], [top / 2, top * 0.75, bottom / 2])
        spots = base + wide[:, None, None] * SIDE + reach[None, :, None] * OUT
        rock = ground(spots) > z[:, None] - 0.6
        wall = np.where(rock.any(1), reach[rock.shape[1] - 1 - rock[:, ::-1].argmax(1)], reach[0])
        far[:, j] = np.maximum(speed * np.sqrt(2 * part / 9.81) - 1, wall + 0.8 + ahead)
    far = np.maximum.accumulate(far, 0)
    far = np.maximum(far, nd.gaussian_filter(far, (2.5, 1.2), mode="nearest"))
    wide = u[None] * np.interp(part, [0, 60, 430], [top / 2, top * 0.75, bottom / 2])[:, None]
    points = np.concatenate([base + wide[..., None] * SIDE + far[..., None] * OUT, np.repeat(z[:, None, None], columns, 1)], -1)
    # time the water needs: free fall, slowed down where it runs over rock
    middle = points[:, columns // 2]
    way = np.r_[0, np.linalg.norm(np.diff(middle, axis=0), axis=1)]
    pace = np.clip(np.sqrt(speed ** 2 + 2 * 9.81 * part * 0.55), 4, 46)
    when = np.cumsum(way / pace)
    uv = np.stack(np.broadcast_arrays((u[None] + 1) / 2, when[:, None]), -1)
    return points, uv


points, uvs, faces, start = [], [], [], 0
for n, (speed, top, bottom, ahead) in enumerate([(4.0, 13, 30, 0.0), (5.2, 10, 24, 1.6), (6.0, 6, 34, 3.2)]):
    p, t = sheet(speed, top, bottom, ahead)
    t = t + [n * 2, n * 3.7]  # each curtain reads another part of the texture
    r, c = p.shape[:2]
    a = (np.arange((r - 1) * c).reshape(r - 1, c)[:, :-1]).ravel() + start
    faces += [np.c_[a, a + c, a + 1], np.c_[a + 1, a + c, a + c + 1]]
    points.append(p.reshape(-1, 3))
    uvs.append(t.reshape(-1, 2))
    start += r * c
# rapids: a ribbon down the bed of the steep stream, as the fourth curtain
way = json.load(open("land/water.json"))["cascade"]
line = np.array([[q["x"], q["y"], q["z"]] for q in way])
wide = np.array([q["width"] for q in way]) * 0.55
at = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
fine = np.arange(0, at[-1], 1.5)
line = np.stack([nd.gaussian_filter1d(np.interp(fine, at, line[:, k]), 2, mode="nearest") for k in range(3)], -1)
wide = np.interp(fine, at, wide)
run = np.gradient(line, axis=0)
fall = np.clip(-run[:, 2] / np.maximum(np.hypot(run[:, 0], run[:, 1]), 0.05), 0, 3)
across = np.stack([-run[:, 1], run[:, 0]], -1) / np.maximum(np.hypot(run[:, 0], run[:, 1]), 0.05)[:, None]
u = np.linspace(-1, 1, 9)
flat = line[:, None, :2] + (wide[:, None] * u)[..., None] * across[:, None]
high = np.maximum(line[:, 2:] + 0.12, ground(flat) + 0.18)
p = np.concatenate([flat, high[..., None]], -1)
when = np.cumsum(1.5 / (2.2 + 5 * np.sqrt(fall)))
t = np.stack(np.broadcast_arrays((u[None] + 1) / 2 + 6, when[:, None] + 11.1), -1)
r, c = p.shape[:2]
a = (np.arange((r - 1) * c).reshape(r - 1, c)[:, :-1]).ravel() + start
faces += [np.c_[a, a + c, a + 1], np.c_[a + 1, a + c, a + c + 1]]
points.append(p.reshape(-1, 3))
uvs.append(t.reshape(-1, 2))
points, uvs, faces = map(np.concatenate, (points, uvs, faces))
json.dump(dict(points=np.round(points, 2).tolist(), uvs=np.round(uvs, 4).tolist(), faces=faces.tolist()), open("land/fall.json", "w"), separators=(",", ":"))

SIZE = 1024
rng = np.random.default_rng(11)
fy, fx = np.meshgrid(np.fft.fftfreq(SIZE) * SIZE, np.fft.fftfreq(SIZE) * SIZE, indexing="ij")


def waves(across, along, power):
    """Seamless noise; across and along are the typical number of features per tile."""
    f = np.hypot(fx / across, fy / along)
    n = np.fft.ifft2(np.fft.fft2(rng.standard_normal((SIZE, SIZE))) * np.exp(-f ** power)).real
    return np.argsort(np.argsort(n, None)).reshape(SIZE, SIZE) / SIZE ** 2  # even spread from 0 to 1


streaks = 0.6 * waves(90, 7, 1.2) + 0.4 * waves(220, 14, 1.2)
plumes = waves(9, 7, 1.0)
plumes = np.maximum.reduce([np.roll(plumes, -k, 0) - k / 420 for k in range(0, 240, 12)])  # heads with long tails above them
plumes = (plumes - plumes.min()) / np.ptp(plumes)
broad = waves(3, 2, 1.0)
Image.fromarray((np.dstack([streaks, plumes, broad]) * 255).round().astype(np.uint8)).save("land/fall.png")
print("lip %.0f m, foot %.0f m, %d points, %d faces" % (ground(LIP[None])[0], FOOT, len(points), len(faces)))
