"""The scanned leaves on their way into the game.
python pack_leaves.py cut <folder with the scans>   each leaf upright in its own cell of a sheet, for twigs.py
python pack_leaves.py pack                          the baked twigs of twigs.py into game/textures/leaves_*"""
import io, json, sys, zipfile
from pathlib import Path
import numpy as np
from PIL import Image
from scipy import ndimage as nd

HERE = Path(__file__).parent
CACHE = HERE / "cache"
OUT = HERE.parents[1] / "game/textures"
W, H = 320, 640
# name in twigs.py: scan, quarter turns that bring the tip up, smallest piece
SETS = {
    "heart": ("LeafSet004", 0), "hazel": ("LeafSet005", 0), "dry": ("LeafSet011", 0), "light": ("LeafSet014", 0), "ivy": ("LeafSet017", 0),
    "lance": ("LeafSet020", 0), "fig": ("LeafSet022", 0), "peepal": ("LeafSet023", 1), "sal": ("LeafSet024", 0), "blade": ("Foliage001", 0), "thin": ("Foliage006", 0),
}


def smear(a, solid):
    """Runs the colour past the edge, so that no rim shows in small mipmaps."""
    near = nd.distance_transform_edt(~solid, return_distances=False, return_indices=True)
    return a[tuple(near)]


def pictures(src, scan):
    z = zipfile.ZipFile(src / "leaves" / f"{scan}.zip")
    names = {n.split("_")[-1][:-4]: n for n in z.namelist() if n.endswith(".jpg")}
    get = lambda k, mode="RGB": np.asarray(Image.open(io.BytesIO(z.read(names[k]))).convert(mode), np.float32) / 255
    c, a, n = get("Color"), get("Opacity", "L"), get("NormalGL")
    s = get("Scattering") if "Scattering" in names else c * 0.9
    return c, a, n[..., :2], np.clip(s.max(2) / max(np.percentile(s.max(2)[a > 0.5], 98), 0.05), 0, 1)


def fronds(src):
    """The jacaranda leaves stand on black: three fronds, stalk to the left, left and right."""
    d = next((src / "models/jacaranda_tree").rglob("jacaranda_tree_leaves_diff_2k.jpg"))
    c = np.asarray(Image.open(d).convert("RGB"), np.float32) / 255
    n = np.asarray(Image.open(str(d).replace("_diff_", "_nor_gl_")).convert("RGB"), np.float32)[..., :2] / 255
    a = np.clip((c.max(2) - 0.10) / 0.10, 0, 1)
    return c, a, n, np.clip(c.max(2) * 1.5, 0, 1)


def turn(c, a, n, s, k):
    for _ in range(k % 4):
        c, a, s = np.rot90(c), np.rot90(a), np.rot90(s)
        n = np.rot90(n)
        n = np.dstack([1 - n[..., 1], n[..., 0]])
    return c, a, n, s


def cut(src):
    CACHE.mkdir(exist_ok=True)
    rows, index = [], {}
    for name, (scan, k) in [*SETS.items(), ("jac", (None, None))]:
        c, a, n, s = fronds(src) if name == "jac" else pictures(src, scan)
        lab, _ = nd.label(nd.binary_dilation(a > 0.4, iterations=3))
        cells = []
        for i, box in enumerate(nd.find_objects(lab)):
            m = lab[box] == i + 1
            if m.sum() < 5000 or max(m.shape) < 260:
                continue
            q = [c[box], a[box] * m, n[box], s[box]]
            if name == "jac":
                x0, x1 = box[1].start, box[1].stop
                q = turn(*q, -1 if (x1 > 1900 and box[0].start > 1000) else 1)
            else:
                q = turn(*q, k)
            solid = q[1] > 0.75
            q = [smear(q[0], solid), q[1], smear(q[2], solid), smear(q[3], solid)]
            h, w = q[1].shape
            f = min((W - 8) / w, (H - 8) / h)
            size = (max(int(w * f), 1), max(int(h * f), 1))
            fit = lambda x: np.dstack([np.asarray(Image.fromarray(x[..., j] if x.ndim == 3 else x).resize(size, Image.LANCZOS)) for j in range(x.shape[2] if x.ndim == 3 else 1)])
            colour, detail = np.zeros((H, W, 4), np.float32), np.full((H, W, 3), 0.5, np.float32)
            y, x = H - 4 - size[1], (W - size[0]) // 2
            put = lambda big, small: big.__setitem__((slice(y, y + size[1]), slice(x, x + size[0])), small)
            put(colour, np.dstack([fit(q[0]), fit(q[1])]))
            put(detail, np.dstack([fit(q[2]), fit(q[3])]))
            inside = np.zeros((H, W), bool)
            inside[y:y + size[1], x:x + size[0]] = True
            colour[..., :3], detail = smear(colour[..., :3], inside), smear(detail, inside)
            foot = np.nonzero(fit(q[1])[int(size[1] * 0.96):, :, 0].max(0) > 0.4)[0]
            cells.append((colour, detail, dict(w=size[0] / W, h=size[1] / H, foot=float(foot.mean() / size[0]) if len(foot) else 0.5, cover=float(solid.mean()))))
        index[name] = [e[2] for e in cells]
        rows.append(cells)
    cols = max(len(r) for r in rows)
    colour, detail = np.zeros((H * len(rows), W * cols, 4), np.float32), np.full((H * len(rows), W * cols, 3), 0.5, np.float32)
    for y, r in enumerate(rows):
        for x, e in enumerate(r):
            colour[y * H:(y + 1) * H, x * W:(x + 1) * W], detail[y * H:(y + 1) * H, x * W:(x + 1) * W] = e[0], e[1]
    save = lambda a, n: Image.fromarray(np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)).save(CACHE / n, compress_level=1)
    save(colour, "cut_colour.png"), save(detail, "cut_detail.png")
    (CACHE / "cut.json").write_text(json.dumps(dict(columns=cols, rows=len(rows), sets=index), indent=1))
    print({k: len(v) for k, v in index.items()}, colour.shape)


# mean colour wanted (linear), how grey
TONES = {
    "sal_a": ((0.070, 0.112, 0.034), 0.10), "sal_b": ((0.076, 0.118, 0.034), 0.10), "heart_a": ((0.046, 0.082, 0.026), 0.25), "heart_b": ((0.082, 0.122, 0.030), 0.22),
    "fig_a": ((0.058, 0.094, 0.032), 0.18), "fig_b": ((0.062, 0.096, 0.030), 0.18), "jac_a": ((0.078, 0.112, 0.036), 0.05), "fir_a": ((0.036, 0.054, 0.026), 0.05),
    "fir_b": ((0.040, 0.058, 0.026), 0.05), "hazel": ((0.050, 0.086, 0.034), 0.15), "light": ((0.088, 0.128, 0.040), 0.15), "red": ((0.185, 0.062, 0.030), 0.0),
    "ivy_long": ((0.050, 0.080, 0.036), 0.05), "ivy_mat": ((0.050, 0.080, 0.036), 0.05), "palm": ((0.060, 0.092, 0.030), 0.15), "fern": ((0.072, 0.118, 0.030), 0.20),
    "taro": ((0.056, 0.105, 0.030), 0.20), "blade": ((0.060, 0.092, 0.030), 0.15),
}
UNIT = 512


def pack():
    """Fills the atlas from the large to the small, and writes where each twig is and how big it is in metres."""
    free, where = np.ones((8, 8), bool), {}
    colour, detail = np.zeros((8 * UNIT, 8 * UNIT, 4), np.uint8), np.full((8 * UNIT, 8 * UNIT, 3), 128, np.uint8)
    byte = lambda a: np.clip(a * 255 + 0.5, 0, 255).astype(np.uint8)
    shape = lambda n: np.load(CACHE / f"twig_{n}.npz")["colour"].shape
    names = sorted(TONES, key=lambda n: (-shape(n)[0], -shape(n)[1]))
    for name in names:
        z = np.load(CACHE / f"twig_{name}.npz")
        c, d, foot = z["colour"].astype(np.float32), z["detail"].astype(np.float32), float(z["foot"])
        h, w = c.shape[0] // UNIT, c.shape[1] // UNIT
        y, x = next((y, x) for y in range(9 - h) for x in range(9 - w) if free[y:y + h, x:x + w].all())
        free[y:y + h, x:x + w] = False
        a = c[..., 3]
        whole = np.maximum(a, 0.02)[..., None]
        solid = a > 0.92
        rgb = smear(c[..., :3] / whole, solid)
        want, grey = TONES[name]
        rgb += (rgb.mean(2, keepdims=True) - rgb) * grey
        rgb *= np.array(want, np.float32) / rgb[solid].mean(0)
        box = (slice(y * UNIT, (y + h) * UNIT), slice(x * UNIT, (x + w) * UNIT))
        colour[box] = byte(np.dstack([np.clip(rgb, 0, 1) ** (1 / 2.2), a]))
        detail[box] = byte(smear(d[..., :3] / whole, solid))
        where[name] = dict(box=[x / 8, 1 - (y + h) / 8, (x + w) / 8, 1 - y / 8], metres=[round(float(m), 4) for m in z["metres"]], foot=round(foot, 4))
    # the lotus keeps its drawn pad and petal
    old = np.asarray(Image.open(HERE / "drawn_lotus.png").convert("RGBA"))
    y, x = next((y, x) for y in range(8) for x in range(8) if free[y, x])
    for i, name in enumerate(("pad", "petal")):
        free[y, x] = False
        a = old[:, i * UNIT:(i + 1) * UNIT]
        colour[y * UNIT:(y + 1) * UNIT, x * UNIT:(x + 1) * UNIT] = np.dstack([smear(a[..., :3], a[..., 3] > 230), a[..., 3]])
        detail[y * UNIT:(y + 1) * UNIT, x * UNIT:(x + 1) * UNIT, 2] = 60
        where[name] = dict(box=[x / 8, 1 - (y + 1) / 8, (x + 1) / 8, 1 - y / 8], metres=[1, 1], foot=0.5)
        if i == 0:
            y, x = next(((y, x) for y in range(8) for x in range(8) if free[y, x]), (y, x))
    Image.fromarray(colour).save(OUT / "leaves_colour.webp", quality=88, alpha_quality=90, method=4, exact=True)
    Image.fromarray(detail).save(OUT / "leaves_detail.jpg", quality=86, subsampling=0, optimize=True)
    (HERE.parent / "blender/leaves.json").write_text(json.dumps(where, indent=1) + "\n", encoding="utf-8")
    print("free", int(free.sum()), *(f"{p.name} {p.stat().st_size / 1e6:.1f} MB" for p in (OUT / "leaves_colour.webp", OUT / "leaves_detail.jpg")))


if __name__ == "__main__":
    if sys.argv[1] == "cut":
        cut(Path(sys.argv[2]).resolve())
    else:
        pack()
