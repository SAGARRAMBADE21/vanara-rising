"""Blender -b --python build.py -- /tmp/scans [scan_id ...]"""
from collections import defaultdict
from pathlib import Path
from string import ascii_lowercase
import json
import struct
import sys

import bpy
import numpy as np
from mathutils import Quaternion
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / 'game/models/nature/undergrowth'
sys.path.insert(0, str(HERE.parent))
import fetch
from fetch import plan, get

IDS = """fern_02 shrub_01 shrub_02 shrub_03 shrub_04 shrub_sorrel_01 nettle_plant
weed_plant_02 anthurium_botany_01 calathea_orbifolia_01 pachira_aquatica_01
periwinkle_plant grass_bermuda_01 moss_01 didelta_spinosa dry_branches_medium_01 bark_debris_01""".split()
SMALL = ['moss_01', 'grass_bermuda_01', 'pachira_aquatica_01_bark', 'shrub_sorrel_01']
LARGE = [i for i in IDS if i not in SMALL]
SIZE = 4096
PAD = 16


def download(folder, ids):
    ids = [name for name in ids if not (folder / 'models' / name / '.complete').exists()]
    if not ids:
        return
    fetch.TEXTURES = fetch.LEAVES = []
    fetch.MODELS = ids
    jobs = plan(folder)
    # Poly Haven's 2K glTF references JPEGs, which drop opacity.
    for name in ids:
        for key, versions in fetch.read('https://api.polyhaven.com/files/' + name).items():
            if key.lower() in ('alpha', 'opacity', 'leaves_alpha', 'translucency'):
                f = versions['2k']['png']
                jobs.append((f['url'], folder / 'models' / name / 'textures' / Path(f['url']).name, f['size']))
    with fetch.ThreadPoolExecutor(4) as pool:
        list(pool.map(get, jobs))
    for name in ids:
        (folder / 'models' / name / '.complete').touch()


def tile(name):
    if name in SMALL:
        i = SMALL.index(name)
        return 3072 + i % 2 * 512, 3072 + i // 2 * 512, 512
    i = LARGE.index(name)
    return i % 4 * 1024, i // 4 * 1024, 1024


def pixels(path, size):
    pic = bpy.data.images.load(str(path))
    pic.colorspace_settings.name = 'Non-Color'
    pic.alpha_mode = 'CHANNEL_PACKED'
    pic.scale(size, size)
    rgba = np.empty((size, size, 4), 'f')
    pic.pixels.foreach_get(rgba.ravel())
    bpy.data.images.remove(pic)
    return np.rint(255 * rgba[::-1]).clip(0, 255).astype('uint8')


def save(path, data):
    pic = bpy.data.images.new(path.stem, width=SIZE, height=SIZE, alpha=True)
    pic.colorspace_settings.name = 'Non-Color'
    pic.alpha_mode = 'CHANNEL_PACKED'
    pic.pixels.foreach_set((data[::-1].astype('f') / 255).ravel())
    pic.file_format = 'WEBP'
    pic.filepath_raw = str(path)
    pic.save(quality=95)
    bpy.data.images.remove(pic)


def bleed(colour, normal):
    # Keep one code point of coverage so WebP retains RGB under the cutout.
    colour[:, :, 3] = colour[:, :, 3].clip(1)
    filled = (colour[:, :, 3] >= 125) & (colour[:, :, :3].max(axis=2) > 12)
    # Also fill the gutters at tile boundaries, where a neighbouring opaque
    # bark tile would otherwise sit beside black RGB in an empty corner.
    for power in range(10):
        if filled.all():
            break
        frontier = filled.copy()
        step = 1 << power
        for dy, dx in [(a*step, b*step) for a in (-1, 0, 1) for b in (-1, 0, 1) if a or b]:
            a = slice(max(0, dy), len(filled) + min(0, dy))
            b = slice(max(0, dx), len(filled) + min(0, dx))
            c = slice(max(0, -dy), len(filled) + min(0, -dy))
            d = slice(max(0, -dx), len(filled) + min(0, -dx))
            y, x = np.nonzero(filled[c, d] & ~frontier[a, b])
            y += a.start
            x += b.start
            colour[y, x, :3] = colour[y-dy, x-dx, :3]
            normal[y, x] = normal[y-dy, x-dx]
            frontier[y, x] = True
        filled = frontier


def atlases(folder, ids):
    colour = np.zeros((SIZE, SIZE, 4), np.uint8)
    normal = np.zeros_like(colour)
    for name in ids:
        for mat in ([name + '_bark', name + '_leaves'] if name == 'pachira_aquatica_01' else [name]):
            x, y, w = tile(mat.removesuffix('_leaves'))
            path = folder / name / 'textures'
            def channel(s):
                return pixels(path / f'{mat}_{s}', w - 2 * PAD)
            c = channel('diff_2k.jpg')
            print('atlas', mat, flush=True)
            n = channel('nor_gl_2k.jpg')
            n[:, :, 2] = channel('arm_2k.jpg')[:, :, 1]
            n[:, :, 3] = 1
            alpha = 'opacity_2k.png' if mat == 'periwinkle_plant' else 'alpha_2k.png'
            if (path / f'{mat}_{alpha}').exists():
                c[:, :, 3] = channel(alpha)[:, :, 0]
                if (path / f'{mat}_translucency_2k.png').exists():
                    n[:, :, 3] = channel('translucency_2k.png')[:, :, 1]
                else:
                    n[:, :, 3] = (80 + c[:, :, 1] * 0.85).clip(0, 255)
                n[:, :, 3] = n[:, :, 3].clip(1)
                bleed(c, n)
            for dst, src in [(colour, c), (normal, n)]:
                dst[y:y+w, x:x+w] = np.pad(src, ((PAD, PAD), (PAD, PAD), (0, 0)), mode='edge')
    save(OUT / 'undergrowth_colour.webp', colour)
    save(OUT / 'undergrowth_normal.webp', normal)


def subset(data, faces):
    take, index = np.unique(faces.ravel(), return_inverse=True)
    return *(a[take] for a in data[:-1]), index.reshape(-1, 3)


def parts(folder, name):
    path = folder / name
    g = json.loads((path / (name + '.gltf')).read_text())
    buf = (path / g['buffers'][0]['uri']).read_bytes()

    def read(i):
        a = g['accessors'][i]
        v = g['bufferViews'][a['bufferView']]
        dtype = {5126: 'f', 5123: 'H', 5125: 'I'}[a['componentType']]
        return np.frombuffer(buf[v['byteOffset']:v['byteOffset'] + v['byteLength']], dtype).reshape(a['count'], -1)

    groups = defaultdict(list)
    for node in sorted(g['nodes'], key=lambda n: n['name']):
        prim = g['meshes'][node['mesh']]['primitives'][0]
        attrs = prim['attributes']
        p, uv = read(attrs['POSITION']), read(attrs['TEXCOORD_0'])
        if 'rotation' in node:
            q = node['rotation']
            p = p @ np.array(Quaternion(q[-1:] + q[:3]).to_matrix()).T
        f = read(prim['indices']).reshape(-1, 3)
        data = p, uv, f
        # Two source files lay out several plants along X inside a single mesh.
        if name == 'shrub_01':
            labels = np.digitize(-p[:, 0], [.15, .45, .75, 1., 1.2, 1.45, 1.78, 2.18])
            for i in range(9):
                groups[i].append((name, subset(data, f[labels[f[:, 0]] == i])))
        elif name == 'shrub_04':
            for leaf in islands(data):
                centre = leaf[0][:, 0].mean()
                groups[int(np.digitize(-centre, [.09, .27, .42]))].append((name, leaf))
        elif name == 'pachira_aquatica_01':
            mat = name + '_bark' if 'bark' in node['name'] else name
            groups[node['name'][-1]].append((mat, data))
        else:
            groups[node['name']].append((name, data))
    for suffix, key in zip(ascii_lowercase, sorted(groups)):
        group = groups[key]
        yield name + '_' + suffix, group


def islands(data):
    p, uv, f = data
    # Weld for connectivity only. Keep split vertices for UV seams.
    idx = np.unique(p.round(6), axis=0, return_inverse=True)[1].flatten()
    while True:
        labels = idx[f]
        low = labels.min(axis=1)
        if (labels == low[:, None]).all():
            break
        jump = np.arange(len(p))
        np.minimum.at(jump, labels, low[:, None])
        idx = jump[jump[idx]]
    order = low.argsort(kind='stable')
    for face in np.split(f[order], np.flatnonzero(np.diff(low[order])) + 1):
        yield subset(data, face)


def simplify(data, count):
    p, uv, f = data
    if len(f) <= count:
        return data
    mesh = bpy.data.meshes.new('surface')
    # Collapse across UV seams, then split just those corners whose UVs differ.
    # Normalising each component keeps tiny stems above Blender's tolerances.
    scale = max(np.ptp(p, axis=0).max(), 1e-6)
    centre = p.mean(0)
    xyz, weld = np.unique(((p-centre) / scale).round(6), axis=0, return_inverse=True)
    mesh.from_pydata(xyz.tolist(), [], weld.ravel()[f].tolist())
    mesh.uv_layers.new().data.foreach_set('uv', uv[f].astype('f').ravel())
    obj = bpy.data.objects.new('leaf', mesh)
    bpy.context.collection.objects.link(obj)
    mod = obj.modifiers.new('reduce', 'DECIMATE')
    mod.ratio = count / len(f)
    mod.use_collapse_triangulate = True
    out = obj.evaluated_get(bpy.context.evaluated_depsgraph_get()).data
    xyz = np.empty((len(out.vertices), 3), 'f')
    out.vertices.foreach_get('co', xyz.ravel())
    indices = np.empty(len(out.loops), 'i')
    out.loops.foreach_get('vertex_index', indices)
    coords = np.empty((len(out.loops), 2), 'f')
    out.uv_layers.active.data.foreach_get('uv', coords.ravel())
    bpy.data.objects.remove(obj, do_unlink=True)
    bpy.data.meshes.remove(mesh)
    _, corners, faces = np.unique(np.column_stack([indices, coords.round(6)]),
                                  axis=0, return_index=True, return_inverse=True)
    return xyz[indices[corners]] * scale + centre, coords[corners], faces.reshape(-1, 3)


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True).clip(1e-10)


LITTER = {'dry_branches_medium_01', 'bark_debris_01'}


def is_stem(name, mat, uv, faces):
    # Stem islands in each source texture. On anthurium and weed the petiole
    # is integral to the leaf and the flutter gradient starts at the root.
    u, v = uv.min(0)
    return (name in LITTER or mat.endswith('_bark')
            or name in ('shrub_01', 'shrub_03') and v > .9
            or name == 'shrub_02' and uv[:, 0].max() < .22
            or name == 'shrub_04' and u > .74
            or name == 'shrub_sorrel_01' and (u > .93 or v > .84)
            or name == 'nettle_plant' and u > .94
            or name == 'calathea_orbifolia_01' and (u > .87 or v > .94)
            or name == 'periwinkle_plant' and uv[:, 0].max() < .1
            or name == 'pachira_aquatica_01' and faces <= 100
            or name == 'didelta_spinosa' and faces == 54)


def stalk(p, uv, limit, width=.009):
    # Fit a tapered three-sided section along the scanned branch. Thin closed
    # tubes otherwise keep dozens of triangles when collapse stops early.
    axis = np.linalg.eigh(np.cov(p.T))[1][:, -1]
    d = p @ axis
    side = unit(np.cross(axis, np.eye(3)[np.abs(axis).argmin()]))
    up = np.cross(axis, side)
    radius = np.linalg.norm(np.ptp(p, axis=0)) * width
    steps = max(1, limit // 6)
    rings = []
    coords = []
    faces = []
    for i, cut in enumerate(np.linspace(d.min(), d.max(), steps+1)):
        near = np.argsort(abs(d-cut))[:min(12, len(p))]
        centre = p[near].mean(axis=0)
        centre += (cut-centre@axis) * axis
        for j in range(3):
            angle = 2*np.pi*j/3
            taper = 1.3 - .8 * np.clip(centre[1] / max(.001, p[:, 1].max()), 0, 1)
            rings.append(centre + radius*taper*(side*np.cos(angle) + up*np.sin(angle)))
            coords.append(uv[near].mean(0))
            if i:
                a, b = 3*i+j, 3*i+(j+1)%3
                faces.extend([[a-3, b-3, b], [a-3, b, a]])
    return np.array(rings), np.array(coords), np.array(faces)


def forks(p, uv, level):
    # Traced leaders of pachira C & D. A collapse across the fork joins two
    # trunks with an opaque triangle. Follow the branching centreline instead.
    if p[:, 1].max() < 1.1:
        paths = [
            [(0, -.01, 0), (-.03, .16, -.03), (.02, .5, -.19), (.18, .94, -.32)],
            [(-.03, .16, -.03), (-.07, .52, 0), (-.2, .78, -.02)],
            [(.01, .44, -.16), (-.06, .68, -.25), (-.02, .99, -.34)],
            [(-.03, .18, -.03), (.02, .37, .04), (.03, .57, .11)]]
    else:
        paths = [
            [(0, -.01, 0), (-.04, .2, -.02), (.02, .63, -.08), (-.02, 1.6, -.03)],
            [(-.03, .2, -.03), (.09, .4, -.16), (.26, .86, -.22)],
            [(.07, .4, -.15), (.21, .62, -.06), (.35, .85, .01)],
            [(-.04, .18, -.02), (-.11, .44, .04), (-.19, .78, .06)]]
    xyz, coords, faces = [], [], []
    for k, path in enumerate(paths):
        for i, centre in enumerate(np.array(path)):
            offset = len(xyz)
            radius = (.037 if k == 0 else .017) * (1-.78*i/(len(path)-1))
            sides = 3 if level == 2 else 6
            ring = np.argsort(np.linalg.norm(p-centre, axis=1))[:sides]
            for j in range(sides):
                angle = 2*np.pi*j/sides
                xyz.append(centre + radius*np.array([np.sin(angle), 0, np.cos(angle)]))
                coords.append(uv[ring[j]])
                if i:
                    a, b = offset + j, offset + (j+1)%sides
                    faces.extend([[a-sides, b-sides, b], [a-sides, b, a]])
    return np.array(xyz), np.array(coords), np.array(faces)


def levels(name, group):
    from mathutils.kdtree import KDTree
    rng = np.random.default_rng(23)
    parts = []
    for mat, data in group:
        for p, uv, f in islands(data):
            wood = is_stem(name, mat, uv, len(f))
            parts.append((wood, mat, p, uv, f, rng.uniform(.04, .98)))
    wood_points = [p for wood, _, p, *_ in parts if wood]
    base = np.vstack(wood_points or [a[2] for a in parts])
    root = np.zeros(3)
    if name in ('shrub_01', 'shrub_04', 'didelta_spinosa'):
        root = base[base[:, 1] <= base[:, 1].min() + .002].mean(0)
        root[1] = 0
    if name in LITTER:
        root[1] = np.percentile(base[:, 1], 5)
    for _, _, p, *_ in parts:
        p -= root
    tree = None
    if wood_points and name not in LITTER:
        trunk = np.vstack(wood_points)
        tree = KDTree(len(trunk))
        for i, v in enumerate(trunk):
            tree.insert(v, i)
        tree.balance()
    leaves = []
    for wood, mat, p, uv, f, tint in parts:
        if tree and not wood:
            foot = p[np.argmin([tree.find(v)[2] for v in p])]
        else:
            foot = p[np.argmin(np.linalg.norm(p, axis=1))]
        span = np.linalg.norm(np.ptp(p, axis=0))
        leaves.append((wood, mat, p, uv, f, tint, foot, span))

    total = sum(len(a[4]) for a in leaves)
    forked = name == 'pachira_aquatica_01' and group[0][1][0][:, 1].max() > .95
    small = name in ('shrub_sorrel_01', 'nettle_plant', 'weed_plant_02', 'periwinkle_plant')
    budgets = [1800, 570, 145] if small else [3940, 990, 200]
    for level, budget in enumerate(budgets):
        if total > 30:
            budget = min(budget, round(total * [1, .54, .26][level]))
        if name in ('periwinkle_plant', 'shrub_sorrel_01') and level == 2:
            budget = min(195, round(total * .43))
        # Keep the framework. Rank foliage by spread, giving outer leaves and
        # previously uncovered crown sectors priority when thinning the plant.
        ranked = sorted(leaves, key=lambda a: a[-1], reverse=True)
        sectors = defaultdict(int)
        scores = []
        for wood, mat, p, uv, f, tint, foot, span in ranked:
            x, y, z = p.mean(0)
            sector = int((np.arctan2(z, x) + np.pi)*2), int(y*4/max(.001, base[:, 1].max()))
            score = span / (1 + sectors[sector]) ** .48
            if not wood:
                sectors[sector] += 1
            if name == 'didelta_spinosa' and not wood:
                a, b, c = p[f].transpose(1, 0, 2)
                area = np.linalg.norm(np.cross(b-a, c-a), axis=1).sum() / 2
                # The longest islands are slender twigs. Keep broad foliage
                # in the outer crown alongside the supporting branches.
                score *= min(1., 3*area / span**2)
            if wood and name == 'shrub_04' and level == 2 and span < base[:, 1].max()*.27:
                score *= .25
            elif wood and name == 'pachira_aquatica_01' and mat == name:
                score *= .25
            elif wood:
                score = span * 10
            scores.append(score)
        capacity = budget // (10 if name == 'fern_02' else 6)
        if name == 'didelta_spinosa':
            capacity = budget // 4
        sparse = level == 2 and name in ('shrub_02', 'shrub_04', 'periwinkle_plant')
        if sparse:
            capacity = budget // 4
        if total <= 30:
            capacity = len(leaves)
        chosen = [ranked[i] for i in np.argsort(-np.array(scores))[:max(1, capacity)]]
        weights = np.array([min(len(f), 300) ** .5 * span ** .55 * (1.4 if wood else 1)
                            for wood, mat, p, uv, f, _, _, span in chosen])
        minimum = 3 if name == 'didelta_spinosa' or sparse else 4
        limits = (minimum + weights / weights.sum() * max(0, budget - len(weights)*minimum)).astype(int)
        if budget >= total:
            limits = [len(a[4]) for a in chosen]
        chunks = []
        for (wood, mat, p, uv, f, tint, foot, span), limit in zip(chosen, limits):
            if wood and name in ('shrub_02', 'shrub_04', 'periwinkle_plant') and limit < 60:
                v, tex, tri = stalk(p, uv, limit, .005 if name == 'shrub_02' else .009)
            elif forked and mat.endswith('_bark') and level:
                if len(f) < 1500:
                    continue
                v, tex, tri = forks(p, uv, level)
            else:
                v, tex, tri = simplify((p, uv, f), limit)
            if not len(tri):
                continue
            if not wood:
                gain = min(1.3, (len(leaves) / len(chosen)) ** .26)
                if name == 'didelta_spinosa':
                    gain = min(2.8, (len(leaves) / len(chosen)) ** .35)
                    centre = p.mean(0)
                    v = centre + (v-centre) * gain
                else:
                    if sparse:
                        gain = min(1.8, (len(leaves)/len(chosen)) ** .5)
                    if name == 'pachira_aquatica_01' and level == 2:
                        gain *= 1.12
                    v = foot + (v - foot) * gain
            x, y, w = tile(mat)
            if name == 'periwinkle_plant' and wood:
                tex[:, 1] = tex[:, 1] % 1
            tex = (np.array([x, y]) + PAD + tex.clip(0, 1) * (w - 2*PAD)) / SIZE
            flutter = np.linalg.norm(v - foot, axis=1)
            flutter = (flutter / max(flutter.max(), 1e-7)) ** 1.6 * (0 if wood else 1)
            col = np.column_stack([np.linalg.norm(v, axis=1), flutter, np.ones(len(v)), np.full(len(v), tint)])
            chunks.append((v, tex, col, np.full(len(v), wood), tri))
        # On non-manifold twigs the modifier can stop early. Drop complete
        # lower-priority components, never a partial fan of triangles.
        while sum(len(c[-1]) for c in chunks) > [4000, 1000, 200][level]:
            chunks.pop()
        if sparse:
            attach(chunks)
        yield finish(chunks, name)


def attach(chunks):
    # Coarse stalks straighten between bends. Move each petiole to the
    # nearest surviving stem, letting the tip keep its silhouette.
    stems = [c for c in chunks if c[3][0]]
    if not stems:
        return
    offsets = np.cumsum([0] + [len(c[0]) for c in stems])
    surface = BVHTree.FromPolygons(np.vstack([c[0] for c in stems]).tolist(),
                                  np.vstack([c[-1]+i for c, i in zip(stems, offsets)]).tolist(),
                                  all_triangles=True)
    for v, _, col, wood, _ in chunks:
        if not wood[0]:
            joint = col[:, 1].argmin()
            target, _, _, distance = surface.find_nearest(v[joint])
            if target is not None:
                v += (np.array(target)-v[joint]) * (1-.7*col[:, 1:2])
                col[:, 0] = np.linalg.norm(v, axis=1)
                col[joint, 1] = 0


def finish(chunks, name):
    offsets = np.cumsum([0] + [len(c[0]) for c in chunks])
    f = np.vstack([c[-1]+i for c, i in zip(chunks, offsets)])
    p, uv, col, wood = (np.concatenate(a) for a in list(zip(*chunks))[:-1])
    a, b, c = p[f].transpose(1, 0, 2)
    face_normals = np.cross(b-a, c-a)
    keep = np.linalg.norm(face_normals, axis=1) > 1e-12
    f = f[keep]
    normals = np.zeros_like(p)
    np.add.at(normals, f, face_normals[keep, None])
    normals = unit(normals)
    radial = unit((p - (p.max(0) + p.min(0)) / 2) / np.ptp(p, axis=0).clip(.001))
    normals[~wood] = unit(.54 * normals[~wood] + .46 * radial[~wood])
    if name not in LITTER and p[:, 1].min() > 0:
        low = np.argmin(np.linalg.norm(p, axis=1))
        p[low, 1] = 0
    col[:, 0] = (col[:, 0] / col[:, 0].max()) ** 1.4
    col[p[:, 1] <= 0, :2] = 0
    col[col[:, 0].argmin(), :2] = 0
    if name in LITTER:
        col[:, :2] = 0
        col[:, 3] = .4 + .15 * np.sin(18 * p[:, 2])
    elif np.ptp(col[:, 3]) == 0:
        # Single grass or moss tuft. Give each constituent blade a stable tint.
        col[:, 3] += .04 * np.sin(9 * uv[:, 0] * SIZE)
    if np.ptp(p[:, 1]) < .1 and name not in LITTER:
        col[:, :2] *= .22
    bvh = BVHTree.FromPolygons(p.tolist(), f.tolist(), all_triangles=True)
    dirs = unit(np.array([[np.cos(i*2.4), .3 + i/7, np.sin(i*2.4)] for i in range(12)]))
    eps = np.ptp(p, axis=0).max() * .001
    for i, v in enumerate(p):
        blocked = sum(bvh.ray_cast(v + d * eps, d)[0] is not None for d in dirs)
        col[i, 2] = 1 - .65 * blocked / len(dirs)
    # Even an isolated grass blade receives less sky at the soil line.
    col[:, 2] -= .08 * (1-col[:, 0]) * (col[:, 2]-.35)
    normals[np.linalg.norm(normals, axis=1) < .99] = [0, 1, 0]
    return subset((p, normals, uv, col, f), f)


def export(piece, meshes):
    doc = dict(asset={'version': '2.0'}, scene=0, scenes=[dict(nodes=[0, 1, 2])],
               nodes=[], meshes=[], accessors=[], bufferViews=[])
    buf = bytearray()

    def accessor(a, dtype, kind, **extra):
        data = a.astype(dtype).tobytes()
        i = len(doc['accessors'])
        doc['bufferViews'].append(dict(buffer=0, byteOffset=len(buf), byteLength=len(data)))
        buf.extend(data)
        buf.extend(bytes(-len(buf) % 4))
        doc['accessors'].append(dict(bufferView=i, count=len(a), type=kind,
                                     componentType={'f': 5126, 'B': 5121, 'H': 5123}[dtype], **extra))
        return i

    for i, (p, n, uv, col, f) in enumerate(meshes):
        name = f'{piece}_{i}'
        attrs = dict(POSITION=accessor(p, 'f', 'VEC3', min=p.min(0).tolist(), max=p.max(0).tolist()),
                     NORMAL=accessor(n, 'f', 'VEC3'), TEXCOORD_0=accessor(uv, 'f', 'VEC2'),
                     COLOR_0=accessor(np.rint(col.clip(0, 1)*255), 'B', 'VEC4', normalized=True))
        doc['nodes'].append(dict(mesh=i, name=name))
        doc['meshes'].append(dict(name=name, primitives=[dict(attributes=attrs, indices=accessor(f.ravel(), 'H', 'SCALAR'))]))
    doc['buffers'] = [dict(byteLength=len(buf))]
    js = json.dumps(doc, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    (OUT / (piece + '.glb')).write_bytes(struct.pack('<4sIII4s', b'glTF', 2, 28+len(js)+len(buf), len(js), b'JSON') +
                                        js + struct.pack('<I4s', len(buf), b'BIN\0') + buf)
    p = meshes[0][0]
    return dict(height=round(float(p[:, 1].max()), 5),
                radius=round(float(np.linalg.norm(p[:, [0, 2]], axis=1).max()), 5),
                triangles=[len(m[-1]) for m in meshes])


def generate(folder, ids):
    ids = ids or IDS
    folder = Path(folder).resolve()
    OUT.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    manifest = OUT / 'undergrowth.json'
    info = json.loads(manifest.read_text()) if manifest.exists() else {}
    for name in ids:
        for piece, group in parts(folder / 'models', name):
            info[piece] = export(piece, list(levels(name, group)))
            print(piece, info[piece], flush=True)
        manifest.write_text(json.dumps(info, indent=2, sort_keys=True) + '\n')


def main(folder, *ids):
    if any(i not in IDS for i in ids):
        raise ValueError('unknown source')
    folder = Path(folder).resolve()
    OUT.mkdir(exist_ok=True, parents=True)
    ids = ids or IDS
    manifest = OUT / 'undergrowth.json'
    info = json.loads(manifest.read_text()) if manifest.exists() else {}
    active = [i for i in IDS if i in ids or i + '_a' in info]
    download(folder, active)
    atlases(folder / 'models', active)
    generate(folder, ids)


if __name__ == '__main__':
    main(*sys.argv[sys.argv.index('--')+1:])
