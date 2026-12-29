"""Builds one figure and writes res://models/characters/<id>.glb and its textures.
blender -b --python art-source/blender/figures.py -- <id> [size of the skin texture]"""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *
import human as H, hair, paint
from paint import smooth
from cast import CAST

T0 = time.time()
ARGS = sys.argv[sys.argv.index("--") + 1:]
ID, SIZE = ARGS[0], int(ARGS[1]) if len(ARGS) > 1 else 2048
C = CAST[ID]
OUT, TEX = GAME / "models/characters", GAME / "textures/characters"
RNG = np.random.default_rng(sum(map(ord, ID)))
say = lambda *a: print(*a, round(time.time() - T0, 1), "s", flush=True)
UPPER = ["spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r", "neck_01"]

clear()
H.start()

# ---- the body
ob = H.body(dict(C["macro"]), C["targets"])
if C.get("muzzle"):
    H.vanara(ob, C["muzzle"])
v = H.points(ob)
J = {g.name[6:]: v[H.group(ob, g.name)].mean(0) for g in ob.vertex_groups if g.name.startswith("joint-")}
rig = H.Human.add_builtin_rig(ob, "game_engine")
parts = {"eyes": H.add(ob, "Eyes", "high-poly"), "teeth": H.add(ob, "Teeth", "teeth_base"), "lashes": H.add(ob, "Eyelashes", "eyelashes01"), "tongue": H.add(ob, "Tongue", "tongue01")}
H.drop_helpers(ob)
bones = [b.name for b in rig.data.bones]
W = H.weights(ob, bones)
w = lambda *names: W[:, [bones.index(n) for n in names]].sum(1)
arms, hands = w("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r"), None
fingers = [b for b in bones if b[:5] in ("index", "middl", "ring_", "pinky", "thumb")]
hands, digits = w("hand_l", "hand_r"), w(*fingers)
feet, toes, head = w("foot_l", "foot_r"), w("ball_l", "ball_r"), w("head")
H.carve(ob, np.clip(w("spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r") + arms + w("thigh_l", "thigh_r", "calf_l", "calf_r") * 0.8, 0, 1), C.get("carve", 0.5))
P, N, E = H.points(ob), H.normals(ob), H.edges(ob)
region = lambda n: np.isin(np.arange(len(P)), H.group(ob, n)).astype(float)
lips, ears, nails, scalp = region("lips"), region("ears"), np.maximum(region("fingernails"), region("toenails")), region("scalp")
say("body", len(P), "points, height", round(P[:, 2].max(), 3))

# ---- where the fur grows and how it lies
eye, mouth = J["l-eye"], P[H.group(ob, "lips")]
lip = np.array([0, mouth[:, 1].min(), mouth[:, 2].mean()])
X, Y, Z = P.T
side = np.sign(X)
along = np.zeros_like(P)
bone = lambda n: np.array(rig.data.bones[n].tail_local) - np.array(rig.data.bones[n].head_local)
flow = {"upperarm": bone, "lowerarm": bone, "thigh": bone, "calf": bone, "clavicle": bone}
for n in bones:
    k = n.rsplit("_", 1)[0]
    d = unit(bone(n)) if k in ("upperarm", "lowerarm", "hand", "thigh", "calf", "clavicle", "ball") or n in fingers else np.array([0, 0.15, -1.0])
    along += W[:, [bones.index(n)]] * d
face_out = P - np.array([0, lip[1] - 0.01, (lip[2] + eye[2]) / 2])
along = along * (1 - head)[:, None] + unit(face_out * (1, 1.2, 1.2) + (0, 0.02, 0)) * head[:, None]
comb = along - N * (along * N).sum(1, keepdims=True)
comb = H.relax(unit(comb), E, 6)
comb -= N * (comb * N).sum(1, keepdims=True)

outer = np.zeros(len(P))     # 1 on the outside of an arm or leg, 0 on the inside
for s, x in (("l", 1), ("r", -1)):
    for n in ("upperarm_", "lowerarm_", "hand_", "thigh_", "calf_"):
        a = unit(bone(n + s))
        o = np.array([x, 0.35, 0.25])
        outer += W[:, bones.index(n + s)] * smooth(-0.45, 0.55, N @ unit(o - a * (a @ o)))
back = smooth(-0.35, 0.45, N[:, 1])
trunk = w(*UPPER, "pelvis")
muzzle = smooth(0.075, 0.045, np.linalg.norm((P - lip - (0, 0.022, 0.012)) / (1.0, 1, 0.95), axis=1))
sockets = sum(smooth(0.034, 0.018, np.linalg.norm((P - eye * (s, 1, 1) - (0, -0.02, 0)) / (1.25, 1, 0.8), axis=1)) for s in (1, -1))
nose = smooth(0.032, 0.016, np.linalg.norm(P - (0, lip[1] + 0.004, (lip[2] + eye[2]) / 2 + 0.004), axis=1) / 1.25)
bare_face = np.clip(muzzle + sockets + nose + lips, 0, 1)
rim = (abs(X) - 0.045) / 0.03                    # out to the sides of the face
fur = np.zeros(len(P))
fur += arms * (0.004 + 0.015 * outer) + w("lowerarm_l", "lowerarm_r") * 0.007
fur += hands * 0.007 * smooth(0.2, 0.75, outer)
fur += w("thigh_l", "thigh_r") * (0.003 + 0.011 * outer) + w("calf_l", "calf_r") * (0.007 + 0.009 * outer) + feet * 0.007 * smooth(0.1, 0.8, N[:, 2])
shoulder = smooth(0.10, 0.20, abs(X)) * smooth(J["spine-2"][2], J["l-shoulder"][2], Z)
fur += trunk * (0.013 * back + 0.017 * shoulder * (0.15 + 0.85 * back))
fur += w("neck_01") * 0.008
fur += head * np.where(bare_face > 0.5, 0.0006, 0.004 + 0.012 * np.clip(rim, 0, 1)) * (1 - 0.85 * ears) * (1 - 0.5 * scalp)
fur = H.relax(fur, E, 9) * (1 - digits) * (1 - toes) * (1 - 0.92 * bare_face * head) * (1 - nails) * C["length"]
fur = np.clip(fur, 0, 0.03)
say("fur")

# ---- long hair, beard, brows and tufts
faces = [tuple(p.vertices) for p in ob.data.polygons]
skin = hair.Skin(P, faces)
long, short = hair.Ribbons(), hair.Ribbons()
if C.get("hair"):
    h = C["hair"]
    line = eye[2] + 0.052 + 0.010 * np.cos(X / 0.03)                       # hairline over the forehead
    crown = head * smooth(-0.004, 0.012, Z - np.where(Y < -0.045, line, eye[2] + 0.02 - smooth(-0.045, 0.02, Y) * 0.085)) * (1 - ears)
    for clear, space, wide, share in ((0.004, 0.0125, 0.034, 0.92), (0.013, 0.0125, 0.030, 1.0), (0.024, 0.0165, 0.026, 1.04)):
        pts, ns, val = skin.roots(crown, space / h["locks"] ** 0.5, RNG)
        for p, n, m in zip(pts, ns, val):
            back_way = np.array([p[0] * 5.0, 1.0, 0.1 if p[1] < 0 else -1.2])
            d = unit(back_way - n * (back_way @ n)) + n * (0.12 + 9 * clear)
            l = h["length"] * share * RNG.uniform(0.75, 1.1)
            q = hair.grow(skin, p - n * 0.002, n, d, l, 15, 1.0, 1.5, clear * RNG.uniform(0.6, 1.3) + 0.003, 0.42, RNG)
            out = np.array([skin.near(x)[1] for x in q])
            strip = RNG.integers(6, 8) if share > 1.02 and RNG.random() < 0.4 else RNG.integers(0, 6)
            long.add(q, wide * RNG.uniform(0.75, 1.2), out, strip, RNG.random(), twist=RNG.normal(0, 0.35))
    say("hair", len(long.root), "locks")
if C.get("beard"):
    b = C["beard"]
    chin = J["jaw"] if "jaw" in J else lip
    low = smooth(lip[2] + 0.012, lip[2] - 0.012, Z) * smooth(0.045, 0.02, Y - lip[1] - 0.06) * smooth(lip[2] - 0.085, lip[2] - 0.065, Z)
    jaw = smooth(0.040, 0.056, abs(X)) * smooth(lip[2] + 0.030 + 0.5 * (abs(X) - 0.045).clip(0), lip[2] + 0.010 + 0.5 * (abs(X) - 0.045).clip(0), Z) * smooth(lip[2] - 0.085, lip[2] - 0.06, Z) * smooth(0.09, 0.07, Y - lip[1] - 0.045)
    tache = smooth(0.006, 0.009, Z - lip[2]) * smooth(0.017, 0.012, Z - lip[2]) * smooth(0.042, 0.034, abs(X)) * smooth(0.002, 0.006, abs(X)) * smooth(0.03, 0.02, Y - lip[1])
    mask = head * np.clip(np.maximum(low, jaw), 0, 1) * (1 - ears) * (1 - lips)
    for clear, space, wide in ((0.003, 0.0075, 0.016), (0.009, 0.0085, 0.014)):
        pts, ns, val = skin.roots(mask, space, RNG)
        for p, n, m in zip(pts, ns, val):
            front = smooth(0.06, 0.02, abs(p[0]))
            l = b["length"] * (0.38 + 0.62 * front) * RNG.uniform(0.7, 1.1) * (0.6 + 0.4 * m)
            d = np.array([p[0] * 5, -0.25 * front + 0.35 * (1 - front), -1.0]) + n * 0.55
            q = hair.grow(skin, p - n * 0.0015, n, d, l, 8, 1.0, 1.6, clear * RNG.uniform(0.5, 1.3) + 0.002, 0.5, RNG)
            short.add(q, wide * RNG.uniform(0.7, 1.2), n, RNG.integers(0, 8), RNG.random(), taper=0.4, twist=RNG.normal(0, 0.3))
    pts, ns, val = skin.roots(head * tache, 0.0045, RNG)
    for p, n, m in zip(pts, ns, val):
        d = np.array([np.sign(p[0]) * (0.5 + abs(p[0]) * 22), -0.05, -0.75]) + n * 0.35
        q = hair.grow(skin, p - n * 0.001, n, d, b["length"] * 0.27 * RNG.uniform(0.7, 1.1), 6, 1.0, 1.0, 0.0035, 0.3, RNG)
        short.add(q, 0.0085 * RNG.uniform(0.7, 1.2), n, RNG.integers(0, 8), RNG.random(), taper=0.4)
    say("beard", len(short.root))
brow = sum(smooth(1.0, 0.6, np.sqrt(((P[:, 0] - s * eye[0] * 1.12) / 0.030) ** 2 + ((Z - eye[2] - 0.0215 + 6.0 * (abs(X) - eye[0] * 1.1) ** 2 * 1.5) / 0.0062) ** 2)) for s in (1, -1)) * smooth(0, -0.02, Y - eye[1])
pts, ns, val = skin.roots(head * brow, 0.0036, RNG)
for p, n, m in zip(pts, ns, val):
    d = np.array([np.sign(p[0]) * 1.0, 0.1, 0.25 + 12 * (eye[0] - abs(p[0]))]) + n * 0.5
    q = hair.grow(skin, p - n * 0.001, n, d, 0.0125 * RNG.uniform(0.7, 1.2), 4, 1.0, 0.1, 0.003, 0.2, RNG)
    short.add(q, 0.0045, n, RNG.integers(0, 8), RNG.random(), taper=0.4)
tuft = np.clip(trunk * shoulder * back + arms * outer * 0.5 + w("calf_l", "calf_r") * outer * 0.25, 0, 1) * (fur > 0.012)
pts, ns, val = skin.roots(tuft, 0.0165, RNG)
idx = [int(np.argmin(((P - p) ** 2).sum(1))) for p in pts]
furry = hair.Ribbons()
for p, n, i in zip(pts, ns, idx):
    q = hair.grow(skin, p - n * 0.002, n, comb[i] + n * 0.45, 0.050 * RNG.uniform(0.6, 1.2) * C["length"], 5, 1.0, 0.18, 0.007, 0.3, RNG)
    furry.add(q, 0.0105 * RNG.uniform(0.7, 1.3), n, RNG.integers(0, 8), RNG.random(), taper=0.35)
say("tufts", len(furry.root))

# ---- weights for the hair: it follows the skin where it grows, and the shoulders where it lies on them
def follow(ribbons, name, loose):
    o = ribbons.object(name, material("hair" if name != "tufts" else "tuft"))
    root, pos, t = np.concatenate(ribbons.root), np.concatenate(ribbons.v), np.concatenate(ribbons.c)[:, 0]
    near = lambda q: np.array([int(np.argmin(((P - x) ** 2).sum(1))) for x in q])
    uniq, inv = np.unique(root.round(5), axis=0, return_inverse=True)
    wr = W[near(uniq)][inv.ravel()]
    if loose:
        step = near(pos)
        k = smooth(J["neck"][2] + 0.03, J["neck"][2] - 0.10, pos[:, 2])[:, None] * 0.75
        wr = wr * (1 - k) + H.relax(W, E, 10)[step] * k
    H.set_weights(o, bones, wr)
    m = o.modifiers.new("Armature", "ARMATURE")
    m.object = rig
    o.parent = rig
    return o

pieces = []
for r, n, loose in ((long, "hair", True), (short, "beard", False), (furry, "tufts", False)):
    if r.count:
        pieces.append(follow(r, n, loose))
say("hair weights")

# ---- the skin, painted
S = SIZE
img, hit = paint.unwrap_values(ob, np.concatenate([P, N, np.stack([lips, ears, nails, bare_face * head, fur / 0.03, back, head, hands + digits, feet + toes, outer, scalp, trunk], 1)], 1), S)
px, pn = img[..., :3], unit(img[..., 3:6])
m_lips, m_ears, m_nails, m_face, m_fur, m_back, m_head, m_hand, m_foot, m_outer, m_scalp, m_trunk = [img[..., i] for i in range(6, 18)]
src = [p for p in H.Asset.list_mhmat_assets("skins") if C["skin"] in str(p)][0].parent
base = paint.linear(paint.load(next(p for p in src.glob("*.png") if "NRM" not in p.name and "SPEC" not in p.name), S)[..., :3])
lum = base @ np.array([0.25, 0.6, 0.15], np.float32)
low = paint.blur(np.where(hit, lum, 0), S // 50) / (paint.blur(hit.astype(np.float32), S // 50) + 1e-4)
detail = np.clip(lum / (low + 1e-3), 0.55, 1.6)
detail = 1 + (detail - 1) * (1 - 0.7 * m_scalp)
tone, face, palm = (np.array(C[k], np.float32) for k in ("tone", "face", "palm"))
mix = lambda a, b, t: a * (1 - t[..., None]) + b * t[..., None]
spots = paint.fbm(S, 9, 3)
col = np.broadcast_to(tone, (S, S, 3)) * (0.86 + 0.28 * spots)[..., None]
col = mix(col, tone * (0.62, 0.52, 0.5), 0.55 * m_back * m_trunk)
inner = smooth(0.3, -0.5, pn[..., 2]) * m_hand
col = mix(col, palm, np.clip(inner + smooth(-0.2, -0.7, pn[..., 2]) * m_foot, 0, 1))
f = m_face * (0.85 + 0.15 * spots)
col = mix(col, face, np.clip(f, 0, 1))
eye_d = np.minimum(*[np.linalg.norm((px - eye * np.array([s, 1, 1]) - (0, -0.02, 0)) / (1.3, 1, 0.8), axis=2) for s in (1, -1)])
col = mix(col, face * (0.42, 0.34, 0.36), 0.75 * smooth(0.030, 0.012, eye_d) * (m_head > 0.5))        # dark skin round the eyes
col = mix(col, face * (0.60, 0.42, 0.42), 0.8 * smooth(0.2, 0.8, m_lips))
col = mix(col, face * (0.8, 0.62, 0.6), 0.6 * m_ears)
col = mix(col, np.array([0.075, 0.042, 0.028], np.float32), 0.85 * smooth(0.4, 0.8, m_nails))
col = col * detail[..., None] ** (1.25, 1.35, 1.35)
fx, fy, fz = px[..., 0], px[..., 1], px[..., 2]
brown = smooth(0.0, 0.03, eye[1] + 0.02 - fy)
if C.get("tilaka", True) and ID == "hanuman":        # a white U with a red line, as in the old pictures of Hanuman
    z = fz - eye[2] - 0.022
    u = np.where(z > 0.006, abs(abs(fx) - 0.0095 - 0.05 * z), np.hypot(fx, (z - 0.006) * 1.1) - 0.0095)
    rough = 0.6 + 0.4 * paint.noise(S, 512, 5)
    white = smooth(0.0024, 0.0014, abs(u)) * smooth(-0.006, -0.002, z) * smooth(0.050, 0.044, z) * brown * rough
    red = smooth(0.0022, 0.0012, abs(fx)) * smooth(0.0, 0.004, z) * smooth(0.046, 0.036, z) * brown * rough
    col = mix(col, np.array([0.72, 0.66, 0.56], np.float32), white * 0.9)
    col = mix(col, np.array([0.45, 0.035, 0.02], np.float32), red * 0.9)
root, tips, dark = (np.array(C[k], np.float32) for k in ("fur", "tips", "back"))
under = smooth(0.12, 0.60, m_fur)
col = mix(col, root * 0.8, 0.8 * under)               # the fur grows on darker ground
shine = np.clip(0.42 + 0.10 * (spots - 0.5) - 0.12 * m_face - 0.16 * smooth(0.3, 0.8, m_lips) + 0.25 * under, 0.15, 1)
paint.save(TEX / f"{ID}_skin.png", paint.bleed(paint.srgb(col), hit))
half = S // 2
shrink = lambda a: a.reshape(half, 2, half, 2, -1).mean((1, 3))
fc = mix(np.broadcast_to(root, (S, S, 3)), dark, np.clip(m_back * m_trunk * 0.75 + (1 - m_outer) * 0.2 * (1 - m_head), 0, 1))
fc = mix(fc, tips * 0.62, 0.55 * m_head * (1 - m_scalp) + 0.35 * smooth(0.45, 0.8, spots) * (1 - m_head))
paint.save(TEX / f"{ID}_fur.png", shrink(np.concatenate([paint.bleed(paint.srgb(fc * (0.8 + 0.4 * spots[..., None])), hit), paint.bleed(m_fur[..., None], hit)], 2)))
nrm = paint.load(next((H.Asset.list_mhmat_assets("skins")[0].parents[1] / "mindfront_aksel_skin").glob("*NRM*")), S)[..., :3]
nrm[..., :2] = 0.5 + (nrm[..., :2] - 0.5) * 1.15
paint.save(TEX / f"{ID}_relief.png", np.concatenate([nrm[..., :2], paint.bleed(shine[..., None], hit)], 2), data=True)
say("painted")

# ---- one skin material, strand coordinates in metres, comb direction in tangent space
me = ob.data
me.materials.clear()
me.materials.append(material("skin"))
me.polygons.foreach_set("material_index", [0] * len(me.polygons))
me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
nl = len(me.loops)
lv = np.empty(nl, int)
me.loops.foreach_get("vertex_index", lv)
uv = np.empty(nl * 2)
me.uv_layers[0].data.foreach_get("uv", uv)
uv = uv.reshape(-1, 2)
me.uv_layers[0].name = "UVMap"
key = {}
ids = np.array([key.setdefault((int(a), round(float(b), 5), round(float(c), 5)), len(key)) for a, (b, c) in zip(lv, uv)])
parent = np.arange(len(key))
def find(i):
    while parent[i] != i:
        parent[i] = parent[parent[i]]
        i = parent[i]
    return i
for p in me.polygons:
    l = list(p.loop_indices)
    for q in l[1:]:
        parent[find(ids[q])] = find(ids[l[0]])
island = np.array([find(i) for i in ids])
tv, tuv = paint.tris(ob)
a3 = np.linalg.norm(np.cross(P[tv[:, 1]] - P[tv[:, 0]], P[tv[:, 2]] - P[tv[:, 0]]), axis=1)
e1, e2 = tuv[:, 1] - tuv[:, 0], tuv[:, 2] - tuv[:, 0]
a2 = abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0])
tl = np.empty(len(me.loop_triangles) * 3, int)
me.loop_triangles.foreach_get("loops", tl)
ti = island[tl.reshape(-1, 3)[:, 0]]
scale = {i: np.sqrt(a3[ti == i].sum() / max(a2[ti == i].sum(), 1e-9)) for i in np.unique(ti)}
strand = uv * np.array([scale.get(i, 1.0) for i in island])[:, None]
me.uv_layers.new(name="strand").data.foreach_set("uv", strand.ravel())
me.calc_tangents(uvmap="UVMap")
tan, sign = np.empty(nl * 3), np.empty(nl)
me.loops.foreach_get("tangent", tan)
me.loops.foreach_get("bitangent_sign", sign)
tan = tan.reshape(-1, 3)
bit = np.cross(N[lv], tan) * sign[:, None]
enc = np.stack([(comb[lv] * tan).sum(1), (comb[lv] * bit).sum(1)], 1)
me.free_tangents()
me.uv_layers.new(name="comb").data.foreach_set("uv", enc.ravel())
c = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
c.data.foreach_set("color", np.stack([fur / 0.03, bare_face * head, np.ones(len(P)), np.ones(len(P))], 1).ravel())
me.color_attributes.active_color = c
for name, p in parts.items():
    p.data.materials.clear()
    p.data.materials.append(material({"eyes": "eye", "teeth": "teeth", "tongue": "tongue", "lashes": "lash"}[name]))
    for mod in list(p.modifiers):
        if mod.type != "ARMATURE":
            p.modifiers.remove(mod)
say("ready", {n: len(p.data.polygons) for n, p in parts.items()})

# ---- into the game: metres of the figure, facing -Z in Godot
size = C["height"] / P[:, 2].max()
rig.scale = (size,) * 3
rig.rotation_euler = (0, 0, np.pi)
everything = [ob, *parts.values(), *pieces, rig]
bpy.ops.object.select_all(action="DESELECT")
for o in everything:
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
OUT.mkdir(parents=True, exist_ok=True)
bpy.ops.export_scene.gltf(filepath=str(OUT / f"{ID}.glb"), use_selection=True, export_format="GLB", export_yup=True, export_apply=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_image_format="NONE", export_animations=False, export_tangents=True, export_skins=True)
bpy.ops.wm.save_as_mainfile(filepath=str(ROOT.parent / "sources" / f"{ID}.blend"))
say("wrote", round((OUT / f"{ID}.glb").stat().st_size / 1e6, 2), "MB")
