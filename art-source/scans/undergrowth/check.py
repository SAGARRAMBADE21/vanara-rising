"""Run with python3 check.py or Blender --background --python-exit-code 1 --python check.py."""
import json
import os
from pathlib import Path
from string import ascii_lowercase
import struct
import sys

if 'bpy' not in sys.modules:
    launcher = '/tmp/blender/run.sh'
    os.execv(launcher, [launcher, '-b', '--python-exit-code', '1', '--python', __file__])

import bpy
import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / 'game/models/nature/undergrowth'
COUNTS = dict(fern_02=4, shrub_01=9, shrub_02=4, shrub_03=4, shrub_04=4,
              shrub_sorrel_01=11, nettle_plant=6, weed_plant_02=5,
              anthurium_botany_01=6, calathea_orbifolia_01=5, pachira_aquatica_01=4,
              periwinkle_plant=6, grass_bermuda_01=21, moss_01=12,
              didelta_spinosa=3, dry_branches_medium_01=3, bark_debris_01=4)


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def image(name):
    path = OUT / f'undergrowth_{name}.webp'
    require(path.read_bytes()[:4] == b'RIFF', path)
    im = bpy.data.images.load(str(path))
    im.colorspace_settings.name = 'Non-Color'
    im.alpha_mode = 'CHANNEL_PACKED'
    w, h = im.size
    require(0 < w <= 4096 and 0 < h <= 4096, path)
    data = np.empty((h, w, 4), 'f')
    im.pixels.foreach_get(data.ravel())
    bpy.data.images.remove(im)
    data *= 255
    return data[::-1].astype('uint8')


def textures():
    colour = image('colour')
    normal = image('normal')
    require(normal.shape == colour.shape, 'atlas sizes differ')
    require(all(np.ptp(ch) > 45 for ch in normal.transpose(2, 0, 1)), 'flat packed channels')
    filled = colour[:, :, 3] >= 107
    require(.1 < filled.mean() < .98, 'missing opacity or empty atlas')
    # Expand the opaque silhouette in all eight directions, including diagonals.
    near = filled.copy()
    for _ in range(12):
        near[:, 1:] |= near[:, :-1]
        near[:, :-1] |= near[:, 1:]
        near[1:] |= near[:-1]
        near[:-1] |= near[1:]
    # The spare 1024-square slot has no UVs. Its seam against the bark tile
    # is outside both tiles' 16-pixel texture gutters.
    near[3072:, 2048:3072] = False
    rim = colour[near & ~filled, :3]
    dark = (rim.max(1) <= 4).mean()
    pale = (rim.min(1) > 240).mean()
    require(dark + pale < .001, f'empty or white bleed pixels {dark:.4%}, {pale:.4%}')
    print(f'Atlas coverage {filled.mean():.1%}, tested {len(rim):,} pixels under the transparent border')
    return colour[:, :, 3].copy()


def glb(piece, info, alpha):
    raw = (OUT / (piece + '.glb')).read_bytes()
    magic, version, size, length, kind = struct.unpack_from('<4sIII4s', raw)
    require((magic, version, size, kind) == (b'glTF', 2, len(raw), b'JSON'), piece)
    doc = json.loads(raw[20:20 + length])
    n, kind = struct.unpack_from('<I4s', raw, 20 + length)
    binary = memoryview(raw)[28 + length:]
    require(n == len(binary) and kind == b'BIN\0', piece)

    def read(i, dtype, width):
        a = doc['accessors'][i]
        v = doc['bufferViews'][a['bufferView']]
        require(a['componentType'] == {'f': 5126, 'H': 5123, 'B': 5121}[dtype], piece)
        require(a['type'] == ['SCALAR', 'VEC2', 'VEC3', 'VEC4'][width-1], piece)
        require(dtype != 'B' or a.get('normalized'), piece)
        start = v.get('byteOffset', 0)
        return np.frombuffer(binary[start:start+v['byteLength']], dtype).reshape(a['count'], width)

    require(len(doc['nodes']) == len(doc['meshes']) == 3, piece)
    require(doc['scenes'][doc['scene']]['nodes'] == [0, 1, 2], piece)
    litter = piece.startswith(('bark_debris_', 'dry_branches_'))
    require(info['triangles'] == sorted(info['triangles'], reverse=True), piece + ' increasing level cost')
    for i, limit in enumerate((4000, 1000, 200)):
        name = f'{piece}_{i}'
        mesh = doc['meshes'][i]
        require(doc['nodes'][i] == dict(name=name, mesh=i) and mesh['name'] == name, name)
        prim, = mesh['primitives']
        a = prim['attributes']
        p = read(a['POSITION'], 'f', 3)
        normal = read(a['NORMAL'], 'f', 3)
        uv = read(a['TEXCOORD_0'], 'f', 2)
        rgba = read(a['COLOR_0'], 'B', 4)
        f = read(prim['indices'], 'H', 1).reshape(-1, 3)
        require(len(f) == info['triangles'][i] and 0 < len(f) <= limit, name + ' triangle budget')
        require(len(p) == len(normal) == len(uv) == len(rgba) and f.max() < len(p), name + ' index')
        require(np.isfinite(p).all() and np.allclose(np.linalg.norm(normal, axis=1), 1, atol=.002),
                name + ' position or normal')
        require(((uv > 0) & (uv < 1)).all(), name + ' UV')
        unused = (uv[:, 1] >= .75) & (uv[:, 0] >= .5) & (uv[:, 0] < .75)
        require(not unused.any(), name + ' UV in unused slot')
        sample = uv[f].mean(axis=1)
        if len(f) < 50:
            weights = np.array([[a, b, 12-a-b] for a in range(13) for b in range(13-a)]) / 12
            sample = (weights @ uv[f]).reshape(-1, 2)
        x, y = (sample * alpha.shape[::-1]).astype(int).T
        require(np.any(alpha[y, x] >= 107), name + ' completely transparent')
        height = float(p[:, 1].max())
        radius = float(np.linalg.norm(p[:, [0, 2]], axis=1).max())
        if i == 0:
            require(abs(height-info['height']) < .00001 and abs(radius-info['radius']) < .00001,
                    name + ' manifest dimensions')
        scale = max(info['height'], info['radius'])
        require(p[:, 1].min() <= .03*scale and height > 0, name + ' ground contact')
        if not litter:
            require(np.linalg.norm(p, axis=1).min() < .2*scale, name + ' stem origin')
            require(rgba[:, 0].min() <= 5, name + ' root sway')
        else:
            require(not rgba[:, :2].any(), name + ' litter moves')
        require((np.ptp(rgba[:, 2 if litter else 0:], axis=0) > 0).all(), name + ' constant wind or light')
        require(rgba[:, 2].min() >= 88, name + ' blocked light')


def patches(pieces, recipes):
    require(len(recipes) == 12, 'expected twelve plant communities')
    for name, recipe in recipes.items():
        require(recipe['radius'] > 0 and recipe['pieces'], name)
        for piece, count, (low, high), where in recipe['pieces']:
            require(piece in pieces, f'{name}: missing {piece}')
            require(isinstance(count, int) and count > 0 and 0 < low <= high, name)
            require(where in ('edge', 'middle', 'anywhere'), name)


def imports():
    # Raw Blender builds work before the first editor import too.
    if not any(OUT.glob('*.import')):
        return
    for model in OUT.glob('*.glb'):
        params = model.with_suffix('.glb.import').read_text().splitlines()
        require('meshes/generate_lods=false' in params, model.name + ' automatic LOD')
    for name in ('colour', 'normal'):
        params = (OUT / f'undergrowth_{name}.webp.import').read_text().splitlines()
        require('mipmaps/generate=true' in params and 'compress/normal_map=2' in params,
                name + ' atlas must retain mipmaps and all four channels')


def main(recipes=None):
    pieces = json.loads((OUT / 'undergrowth.json').read_text())
    expected = {f'{name}_{c}' for name, count in COUNTS.items() for c in ascii_lowercase[:count]}
    require(set(pieces) == expected, f'manifest mismatch {set(pieces) ^ expected}')
    require({f.stem for f in OUT.glob('*.glb')} == expected, 'GLBs differ from manifest')
    size = sum(f.stat().st_size for f in OUT.rglob('*') if f.is_file())
    require(size < 60_000_000, 'over 60 MB')
    imports()
    alpha = textures()
    for piece, info in pieces.items():
        glb(piece, info, alpha)
    if recipes is None:
        recipes = json.loads((OUT / 'patches.json').read_text())
    patches(pieces, recipes)
    print(f'OK undergrowth {len(pieces)} pieces, {3*len(pieces)} meshes, 12 communities, {size/1e6:.2f} MB')


if __name__ == '__main__':
    main()
