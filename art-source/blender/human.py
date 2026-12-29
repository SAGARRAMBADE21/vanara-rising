"""Bodies from MakeHuman (MPFB, CC0 data): shape targets by name, skins, eyes, teeth, brows, rig.
Units are metres here, the front of the body is -Y until the figure is exported."""
import importlib, sys
import bpy, numpy as np

MPFB = "bl_ext.blender_org.mpfb"


def start():
    """Switches MPFB on. kit.clear() switches it off again, so call this afterwards."""
    import addon_utils
    addon_utils.enable(MPFB, default_set=True)   # needs an entry in the preferences, which are not saved
    get = lambda name, cls: getattr(importlib.import_module(f"{MPFB}.services.{name}"), cls)
    global Human, Target, Asset, Rigs
    Human, Target = get("humanservice", "HumanService"), get("targetservice", "TargetService")
    Asset, Rigs = get("assetservice", "AssetService"), get("rigservice", "RigService")


def body(macro, targets):
    """A baked body. `x-` at the start of a target name means both sides."""
    race = dict(asian=0.0, caucasian=0.0, african=0.0)
    race.update(macro.pop("race"))
    full = dict(gender=1.0, age=0.5, muscle=0.5, weight=0.5, proportions=0.5, height=0.5, cupsize=0.5, firmness=0.5)
    full.update(macro)
    full["race"] = race
    ob = Human.create_human(scale=0.1, macro_detail_dict=full, mask_helpers=False)
    for name, amount in targets.items():
        for n in ([name.replace("x-", s + "-", 1) for s in "lr"] if name.startswith("x-") else [name]):
            path = Target.target_full_path(n)
            assert path and path.replace("\\", "/").endswith(f"/{n}.target.gz"), n
            key = Target.load_target(ob, path)
            key.slider_max = 4.0              # a Vanara goes beyond the largest human
            key.value = amount
    Target.bake_targets(ob)
    v = points(ob)
    v[:, 2] -= v[group(ob, "body")][:, 2].min()
    put(ob, v)
    return ob


def points(ob):
    v = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", v)
    return v.reshape(-1, 3).astype(float)


def put(ob, v):
    ob.data.vertices.foreach_set("co", np.asarray(v, np.float32).ravel())
    ob.data.update()


def group(ob, name):
    """The numbers of the vertices in a vertex group."""
    i = ob.vertex_groups[name].index
    return np.array([v.index for v in ob.data.vertices if any(g.group == i for g in v.groups)])


def add(ob, kind, name):
    """Eyes, Teeth, Tongue, Eyebrows, Eyelashes, Hair or Clothes from the packs, fitted to the body."""
    folder = kind.lower()
    path = Asset.find_asset_absolute_path(f"{name}/{name}.mhclo", folder)
    assert path, name
    return Human.add_mhclo_asset(path, ob, asset_type=kind, subdiv_levels=0, material_type="MAKESKIN")


def drop_helpers(ob):
    """Takes away the helper geometry, so that only the body itself is left."""
    keep = np.zeros(len(ob.data.vertices), bool)
    keep[group(ob, "body")] = True
    import bmesh
    b = bmesh.new()
    b.from_mesh(ob.data)
    b.verts.ensure_lookup_table()
    bmesh.ops.delete(b, geom=[b.verts[i] for i in np.where(~keep)[0]], context="VERTS")
    b.to_mesh(ob.data)
    b.free()


def pull(v, at, reach, move, both=False, squash=(1, 1, 1)):
    """Soft pull: moves the points around `at` by `move`, fading out at `reach` metres. `both` mirrors it."""
    for s in ((1, -1) if both else (1,)):
        d = np.linalg.norm((v - np.array(at) * (s, 1, 1)) / np.array(squash), axis=1) / reach
        w = np.clip(1 - d * d, 0, 1) ** 2
        v += w[:, None] * np.array(move) * (s, 1, 1)


def swell(v, at, reach, amount, both=False, squash=(1, 1, 1)):
    """Pushes the points around `at` away from it (or towards it when `amount` is below zero)."""
    for s in ((1, -1) if both else (1,)):
        c = np.array(at) * (s, 1, 1)
        o = v - c
        d = np.linalg.norm(o / np.array(squash), axis=1)
        w = np.clip(1 - (d / reach) ** 2, 0, 1) ** 2
        v += (w * amount / (np.linalg.norm(o, axis=1) + 1e-6))[:, None] * o


def middle(ob, v, name):
    return v[group(ob, name)].mean(0)


def vanara(ob, k):
    """Turns a human head into a Vanara's: muzzle, small chin, heavy brow. k = 1 is a macaque, 0.5 a hero of legend.
    Uses the same landmarks on every body, so it also works after the shape targets."""
    v = points(ob)
    e = middle(ob, v, "joint-l-eye")
    lips = v[group(ob, "lips")]
    front, low = lips[:, 1].min(), lips[:, 2].mean()
    b = v[group(ob, "body")]
    near = b[abs(b[:, 0]) < 0.01]
    mid = near[(near[:, 2] > low + 0.012) & (near[:, 2] < e[2])]
    n = mid[mid[:, 1].argmin()]
    teeth = group(ob, "helper-lower-teeth").tolist() + group(ob, "helper-upper-teeth").tolist() + group(ob, "helper-tongue").tolist()
    pull(v, (0, front + 0.024, low - 0.002), 0.088, (0, -0.036 * k, 0), squash=(0.92, 1.3, 0.90))                  # the muzzle, jaw and all
    swell(v, (0, front + 0.034, low + 0.004), 0.078, 0.011 * k, squash=(1.1, 1, 1.0))
    pull(v, (0.026, front + 0.006, low + 0.006), 0.030, (0.004 * k, -0.004 * k, 0), both=True)                      # full at the corners
    pull(v, (0, front, low + 0.020), 0.022, (0, -0.005 * k, 0), squash=(1.6, 1, 1))                                 # round upper lip
    pull(v, (0, n[1], n[2] + 0.004), 0.026, (0, 0.006 * k, 0.003 * k))                                              # snub nose
    pull(v, (e[0], e[1] - 0.030, e[2] + 0.024), 0.036, (0, -0.009 * k, 0.000), both=True, squash=(1.5, 1, 0.8))     # brow
    pull(v, (0, e[1] - 0.035, e[2] + 0.022), 0.030, (0, -0.007 * k, 0), squash=(1.3, 1, 0.8))
    pull(v, (e[0] * 2, e[1] + 0.004, e[2] - 0.030), 0.04, (0.003 * k, -0.003 * k, 0), both=True)                    # cheek bones
    v[teeth, 1] += 0.006 * k
    put(ob, v)


def mass(ob, k):
    """The frame of a Vanara, done before the rig: a neck like a bull, shoulders that slope up to the ears, great hands,
    and a head that sits low and forward. k = 0 is a man, 1 the kings of Kishkindha."""
    v = points(ob)
    J = lambda n: middle(ob, v, "joint-" + n)
    sh, el, wr, neck = J("l-shoulder"), J("l-elbow"), J("l-hand"), J("neck")
    pull(v, (sh[0] * 0.40, sh[1] + 0.020, sh[2] + 0.055), 0.140, (0, 0.004 * k, 0.034 * k), both=True, squash=(1.2, 1.0, 0.8))   # trapezius
    swell(v, (0, neck[1] + 0.012, neck[2] - 0.010), 0.130, 0.022 * k, squash=(1.0, 1.1, 1.0))
    swell(v, (sh[0] + 0.004, sh[1], sh[2] - 0.020), 0.125, 0.016 * k, both=True)
    top, low = J("head"), neck[2] + 0.015
    part = np.clip((v[:, 2] - low) / (top[2] - low + 0.02), 0, 1)
    part = part * part * (3 - 2 * part) * (np.hypot(v[:, 0], (v[:, 1] - top[1]) * 0.8) < 0.17)
    c = np.array([0, neck[1], neck[2]])
    v += part[:, None] * ((v - c) * (-0.05 * k) + np.array([0, -0.040 * k, -0.020 * k]))
    for s in (1, -1):
        m = np.array((s, 1, 1))
        far = np.clip(((v - wr * m) @ unit3((wr - el) * m)) / 0.05 + 0.4, 0, 1) * (np.sign(v[:, 0]) == s) * (np.linalg.norm(v - wr * m, axis=1) < 0.32)
        v += (far * 0.13 * k)[:, None] * (v - wr * m)
    put(ob, v)


GIRTH = {"upperarm": ((0.45, 0.38, 0.17),), "lowerarm": ((0.28, 0.26, 0.20), (0.60, 0.45, 0.12)), "thigh": ((0.40, 0.45, 0.09),), "calf": ((0.30, 0.26, 0.11),),
         "spine_03": ((0.5, 1.2, 0.07),), "spine_02": ((0.5, 1.2, 0.05),)}


def girth(ob, rig, k):
    """Thickens limbs and chest around their bones, so the joints stay where they are. (where along the bone, how far, how much)"""
    v = points(ob)
    names = [b.name for b in rig.data.bones]
    w = weights(ob, names)
    move = np.zeros_like(v)
    for i, n in enumerate(names):
        kind = n if n in GIRTH else n.rsplit("_", 1)[0]
        if kind in GIRTH:
            a, b = (np.array(getattr(rig.data.bones[n], x)) for x in ("head_local", "tail_local"))
            t = ((v - a) @ (b - a)) / ((b - a) @ (b - a))
            r = v - (a + t[:, None] * (b - a))
            gain = sum(m * np.exp(-((t - c) / d) ** 2) for c, d, m in GIRTH[kind])
            move += r * (gain * w[:, i] * k)[:, None]
    put(ob, v + move)


def unit3(a):
    return a / np.linalg.norm(a)


def edges(ob):
    e = np.empty(len(ob.data.edges) * 2, int)
    ob.data.edges.foreach_get("vertices", e)
    return e.reshape(-1, 2)


def relax(values, e, rounds):
    """Averages values over neighbouring vertices."""
    count = np.bincount(e.ravel(), minlength=len(values)).reshape(-1, *[1] * (values.ndim - 1)).clip(1)
    for _ in range(rounds):
        s = np.zeros_like(values)
        np.add.at(s, e[:, 0], values[e[:, 1]])
        np.add.at(s, e[:, 1], values[e[:, 0]])
        values = values * 0.5 + s / count * 0.5
    return values


def carve(ob, where, amount, sizes=((8, 0.7), (28, 1.0))):
    """Deepens the muscles: pushes every point away from the smoothed body, on a small and a large scale.
    Returns how far each point stands out (+) or lies in a furrow (-), in metres, for the paint."""
    e = edges(ob)
    for rounds, share in sizes:
        v, n = points(ob), normals(ob)
        d = ((v - relax(v, e, rounds)) * n).sum(1)
        d = 0.012 * np.tanh(d * amount * share / 0.012)
        put(ob, v + n * (d * where)[:, None])
    v, n = points(ob), normals(ob)
    return ((v - relax(v, e, 10)) * n).sum(1)


def normals(ob):
    n = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("normal", n)
    return n.reshape(-1, 3).astype(float)


def weights(ob, names):
    """Per vertex and bone name: how much the bone moves the vertex."""
    index = {ob.vertex_groups[n].index: i for i, n in enumerate(names) if n in ob.vertex_groups}
    w = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for g in v.groups:
            if g.group in index:
                w[v.index, index[g.group]] = g.weight
    return w


def set_weights(ob, names, w):
    for i, n in enumerate(names):
        g = ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n)
        for j in np.where(w[:, i] > 0.004)[0]:
            g.add([int(j)], float(w[j, i]), "REPLACE")
