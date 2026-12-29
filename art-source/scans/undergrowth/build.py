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

IDS = """fern_02 shrub_01
shrub_02 shrub_03 shrub_04 shrub_sorrel_01
nettle_plant weed_plant_02 anthurium_botany_01
calathea_orbifolia_01
pachira_aquatica_01
periwinkle_plant grass_bermuda_01
moss_01
didelta_spinosa dry_branches_medium_01
bark_debris_01""".split()
SMALL = ['moss_01', 'grass_bermuda_01', 'pachira_aquatica_01_bark', 'shrub_sorrel_01']
LARGE = [i for i in IDS if i not in SMALL]
SIZE = 4096
PAD = 16


def download(folder, ids):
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
    filled = colour[:, :, 3] >= 125
    for _ in range(14):
        frontier = filled.copy()
        for dy, dx in [(1, 0), (-1, 0), (0, 1), (0, -1)]:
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
            n = channel('nor_gl_2k.jpg')
            n[:, :, 2] = channel('arm_2k.jpg')[:, :, 1]
            n[:, :, 3] = 0
            alpha = 'opacity_2k.png' if mat == 'periwinkle_plant' else 'alpha_2k.png'
            if (path / f'{mat}_{alpha}').exists():
                c[:, :, 3] = channel(alpha)[:, :, 0]
                if (path / f'{mat}_translucency_2k.png').exists():
                    n[:, :, 3] = channel('translucency_2k.png')[:, :, 1]
                else:
                    n[:, :, 3] = (80 + c[:, :, 1] * 0.85).clip(0, 255)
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
        else:
            groups[node['name']].append((name, data))
    for suffix, group in zip(ascii_lowercase, groups.values()):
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
    mesh.from_pydata(p.tolist(), [], f.tolist())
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
    tex = np.zeros((len(xyz), 2), 'f')
    tex[indices] = coords
    return subset((xyz, tex, indices), indices.reshape(-1, 3))


def unit(v):
    return v / np.linalg.norm(v, axis=-1, keepdims=True).clip(1e-10)


def levels(name, group):
    rng = np.random.default_rng(23)
    parts = []
    for mat, data in group:
        for p, uv, f in islands(data):
            wood = name == 'shrub_01' and uv[:, 1].min() > .9
            parts.append((wood, mat, p, uv, f, rng.uniform(.04, .98)))
    wood_points = [p for wood, _, p, *_ in parts if wood]
    base = np.vstack(wood_points or [a[2] for a in parts])
    root = base[base[:, 1] < base[:, 1].min() + .002].mean(0)
    root[1] = 0
    if name == 'fern_02':
        root[:] = 0
    for _, _, p, *_ in parts:
        p -= root
    tree = None
    if wood_points:
        from mathutils.kdtree import KDTree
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
        area = np.linalg.norm(np.ptp(p, axis=0))
        leaves.append((wood, mat, p, uv, f, tint, foot, area))
    for level, budget in enumerate([3900, 980, 196]):
        chosen = sorted(leaves, key=lambda a: (a[0], a[-1]), reverse=True)
        count = len(chosen)
        chosen = chosen[:budget // (10 if name == 'fern_02' else 6)]
        weights = np.array([min(len(f), 120) ** .5 * area ** .55 * (1.4 if wood else 1)
                            for wood, mat, p, uv, f, _, _, area in chosen])
        limits = (4 + weights / weights.sum() * (budget - len(weights)*4)).astype(int)
        chunks = []
        for (wood, mat, p, uv, f, tint, foot, area), limit in zip(chosen, limits):
            v, tex, tri = simplify((p, uv, f), limit)
            if not len(tri):
                continue
            gain = min(1.22, (count / len(chosen)) ** .24)
            if not wood:
                v = foot + (v - foot) * gain
            x, y, w = tile(mat)
            tex = (np.array([x, y]) + PAD + tex.clip(0, 1) * (w - 2*PAD)) / SIZE
            flutter = np.linalg.norm(v - foot, axis=1)
            flutter = flutter / max(flutter.max(), 1e-7) * (0 if wood else 1)
            col = np.column_stack([np.linalg.norm(v, axis=1), flutter, np.ones(len(v)), np.full(len(v), tint)])
            chunks.append((v, tex, col, np.full(len(v), wood), tri))
        yield finish(chunks)


def finish(chunks):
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
    col[:, 0] = (col[:, 0] / col[:, 0].max()) ** 1.4
    col[p[:, 1] <= 0, :2] = 0
    bvh = BVHTree.FromPolygons(p.tolist(), f.tolist(), all_triangles=True)
    dirs = unit(np.array([[np.cos(i*2.4), .3 + i/7, np.sin(i*2.4)] for i in range(12)]))
    eps = np.ptp(p, axis=0).max() * .001
    for i, v in enumerate(p):
        blocked = sum(bvh.ray_cast(v + d * eps, d)[0] is not None for d in dirs)
        col[i, 2] = 1 - .65 * blocked / len(dirs)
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


def main(folder, *ids):
    ids = ids or IDS
    folder = Path(folder).resolve()
    OUT.mkdir(exist_ok=True, parents=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    download(folder, ids)
    manifest = OUT / 'undergrowth.json'
    info = json.loads(manifest.read_text()) if manifest.exists() else {}
    atlases(folder / 'models', [i for i in IDS if i in ids or i + '_a' in info])
    for name in ids:
        for piece, group in parts(folder / 'models', name):
            info[piece] = export(piece, list(levels(name, group)))
            print(piece, info[piece], flush=True)
    manifest.write_text(json.dumps(info, indent=2, sort_keys=True) + '\n')


if __name__ == '__main__':
    main(*sys.argv[sys.argv.index('--')+1:])
