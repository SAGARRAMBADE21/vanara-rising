"""Blender 5.3: -b --python build.py -- /tmp/scans [scan or piece id]."""
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from math import pi
import json
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[2] / "game/models/nature/rocks"
sys.path.insert(0, str(HERE.parent))
import fetch
from fetch import plan, get

WALLS = ("namaqualand_cliff_01", "namaqualand_cliff_02", "rock_face_01", "rock_face_02", "mountainside")
WOOD = ("tree_stump_01", "tree_stump_02", "dead_tree_trunk", "dead_tree_trunk_02",
        "bark_debris_01", "single_root", "root_cluster_01")
SOURCES = WALLS + ("rock_moss_set_01", "rock_moss_set_02", "boulder_01",
                   "namaqualand_boulder_03", "namaqualand_boulder_05") + WOOD
MAPS = {"colour": "diff", "normal": "nor_gl", "arm": "arm"}


def fetch_missing(root, ids):
    missing = []
    for source in ids:
        path = root / "models" / source / f"{source}.gltf"
        if path.exists():
            doc = json.loads(path.read_text())
            if all((path.parent / part["uri"]).is_file() for part in doc["buffers"] + doc["images"]):
                continue
        missing.append(source)
    if missing:
        fetch.MODELS, fetch.TEXTURES, fetch.LEAVES = missing, [], []
        with ThreadPoolExecutor(4) as pool:
            list(pool.map(get, plan(root)))


def pictures(folder, name, size, crop):
    for key, suffix in MAPS.items():
        path = folder / "textures" / f"{folder.name}_{suffix}_2k.jpg"
        rough = key == "arm" and not path.exists()
        if rough:
            path = path.with_name(path.name.replace("_arm_", "_rough_"))
        output = OUT / f"{name}_{key}.webp"
        if output.exists() and output.stat().st_mtime > path.stat().st_mtime:
            with output.open("rb") as stream:
                header = stream.read(30)
            if (header[12:16] == b"VP8 " and len(header) == 30 and
                    int.from_bytes(header[4:8], "little")+8 == output.stat().st_size and
                    header[26:30] == size.to_bytes(2, "little")*2):
                continue
        src = bpy.data.images.load(str(path))
        src.colorspace_settings.name = "Non-Color"
        data = np.empty((src.size[1], src.size[0], 4), np.float32)
        src.pixels.foreach_get(data.ravel())
        x, y, w = crop
        data = data[y:y+w, x:x+w].copy()
        if rough:
            data[:, :, 0] = 1
            data[:, :, 2] = 0
        dst = bpy.data.images.new(key, w, w, alpha=False)
        dst.colorspace_settings.name = "Non-Color"
        dst.pixels.foreach_set(data.ravel())
        dst.scale(size, size)
        dst.file_format = 'WEBP'
        dst.save(filepath=str(output), quality=90)
        bpy.data.images.remove(dst)
        bpy.data.images.remove(src)


def crop_uv(mesh, source):
    grid = 3 if source.startswith("rock_moss") else 2 if source == "bark_debris_01" else 1
    layer = mesh.uv_layers.active.data
    uv = np.empty((len(layer), 2), np.float32)
    layer.foreach_get("uv", uv.ravel())
    cell = np.floor(uv.mean(0) * grid)
    offset = np.floor(cell * 2048 / grid)
    width = round(2048 / grid)
    layer.foreach_set("uv", ((uv * 2048 - offset) / width).ravel())
    return int(offset[0]), int(offset[1]), width


def clean_rim(bm):
    # A few scans have pinched boundary loops and fins sharing one edge.
    for _ in range(16):
        bad = {v for e in bm.edges if len(e.link_faces) > 2 for v in e.verts}
        rim = {v for e in bm.edges if e.is_boundary for v in e.verts}
        bad.update(v for v in rim if sum(e.is_boundary for e in v.link_edges) != 2)
        if not bad:
            break
        bmesh.ops.delete(bm, geom=list(bad), context='VERTS')
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context='VERTS')


def close_scan(mesh, source):
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bmesh.ops.remove_doubles(bm, verts=list(bm.verts), dist=0.000005)
    clean_rim(bm)
    border = [e for e in bm.edges if e.is_boundary]
    if border:
        bm.normal_update()
        bmesh.ops.holes_fill(bm, edges=border, sides=100)
        border = [e for e in bm.edges if e.is_boundary]
    if border:
        # Recess the closure behind the scanned perimeter, keeping the rim intact.
        wall = source in WALLS
        original = set(bm.faces)
        rim = {v for e in border for v in e.verts}
        center = sum((v.co for v in rim), Vector()) / len(rim)
        foot = min(v.co.z for v in rim)
        extent = max((v.co-center).length for v in rim)
        axis = Vector((0, 1, -0.66)).normalized() if wall else Vector((0, 0, -1))
        result = bmesh.ops.extrude_edge_only(bm, edges=border)
        inner = [v for v in result["geom"] if isinstance(v, bmesh.types.BMVert)]
        for v in inner:
            p = v.co - center
            v.co = center + p * .93 + axis * (extent * .15 - .35 * p.dot(axis))
            if wall:
                v.co.z = max(v.co.z, foot)
        bmesh.ops.holes_fill(bm, edges=[e for e in bm.edges if e.is_boundary])
        bm.normal_update()
        uv = bm.loops.layers.uv.active
        for f in bm.faces:
            if f not in original:
                n = max(range(3), key=lambda i: abs(f.normal[i]))
                u, t = (n+1)%3, (n+2)%3
                for loop in f.loops:
                    p = (loop.vert.co - center) * (.34 / extent)
                    loop[uv].uv = (.5 + p[u], .5 + p[t])
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bmesh.ops.recalc_face_normals(bm, faces=list(bm.faces))
    bm.to_mesh(mesh)
    bm.free()
    mesh.update()
    mesh.shade_smooth()


def simplify(obj, count):
    if len(obj.data.polygons) > count:
        bpy.context.view_layer.objects.active = obj
        mod = obj.modifiers.new("Outline", "DECIMATE")
        mod.ratio = count / len(obj.data.polygons)
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)


def distant_mesh(child, obj, target):
    # Tiny scan tunnels can prevent collapse to the last level. Seal them
    # on a coarse copy, then copy back the UVs and shading from level zero.
    previous = child.data
    child.data = obj.data.copy()
    bpy.data.meshes.remove(previous)
    mod = child.modifiers.new("Seal pores", "REMESH")
    mod.mode = "VOXEL"
    mod.voxel_size = max(obj.dimensions) / 40
    bpy.ops.object.modifier_apply(modifier=mod.name)
    mod = child.modifiers.new("Triangulate", "TRIANGULATE")
    bpy.ops.object.modifier_apply(modifier=mod.name)
    simplify(child, target)
    child.data.shade_smooth()
    if not child.data.uv_layers:
        child.data.uv_layers.new(name=obj.data.uv_layers.active.name)
    mod = child.modifiers.new("Scan UV", "DATA_TRANSFER")
    mod.object = obj
    mod.use_loop_data = True
    mod.data_types_loops = {"UV"}
    mod.loop_mapping = "POLYINTERP_NEAREST"
    bpy.ops.object.modifier_apply(modifier=mod.name)


def fit_collision(mesh, base):
    """Pull projecting edges and faces inward too, especially across crevices."""
    tree = BVHTree.FromPolygons([v.co for v in base.vertices],
                                [p.vertices[:] for p in base.polygons], all_triangles=True)
    vertices = [v.co.copy() for v in mesh.vertices]
    faces = [p.vertices[:] for p in mesh.polygons]
    # Level shallow walking surfaces without flattening steep banks.
    for p in mesh.polygons:
        if p.normal.z > .97:
            z = [vertices[i].z for i in p.vertices]
            if max(z)-min(z) < .055:
                for i in p.vertices:
                    vertices[i].z = sum(z)/3
    for steps in (3, 6, 12):
        samples = [(x/steps, y/steps, 1-(x+y)/steps)
                   for x in range(steps+1) for y in range(steps-x+1)]
        for _ in range(12):
            moves = {}
            for face in faces:
                a, b, c = (vertices[i] for i in face)
                for weights in samples:
                    x, y, z = weights
                    point = a*x + b*y + c*z
                    hit, normal, _, distance = tree.find_nearest(point)
                    if distance < .045 or normal.dot(point-hit) <= 0:
                        continue
                    delta = (hit-point) * ((distance-.025)/distance)
                    for i, w in zip(face, weights):
                        if w > .15 and (i not in moves or moves[i].length < delta.length*w):
                            moves[i] = delta*w
            if not moves:
                break
            for i, move in moves.items():
                vertices[i] += move
        if max((v.co-vertices[0]).length for v in mesh.vertices) < 3:
            break
    for v, co in zip(mesh.vertices, vertices):
        v.co = co
    mesh.update()


def bounds(mesh):
    coords = np.empty((len(mesh.vertices), 3), np.float32)
    mesh.vertices.foreach_get("co", coords.ravel())
    return coords.min(0), coords.max(0)


def piece(source, obj, name, folder):
    kind = "wall" if source in WALLS else "wood" if source in WOOD else "boulder"
    if name in {"rock_moss_set_02_08", "rock_moss_set_02_09", "rock_moss_set_02_10", "rock_moss_set_02_12"}:
        kind = "scree"
    small = source == "bark_debris_01" or kind == "scree"
    divisor = 1 if kind == "wall" else 6 if small else 3
    size = 2048 if kind == "wall" else 512 if small else 1024
    mesh = obj.data
    mesh.materials.clear()
    mesh.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    crop = crop_uv(mesh, source)
    close_scan(mesh, source)
    # The scans face -Y in Blender. Turning them maps their front to Godot -Z.
    mesh.transform(Matrix.Rotation(pi, 4, 'Z'))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    obj.name = mesh.name = name + "_0"
    simplify(obj, 25000 // divisor)
    mesh = obj.data
    lo, hi = bounds(mesh)
    mesh.transform(Matrix.Translation((-(lo[0]+hi[0])/2, -(lo[1]+hi[1])/2, -lo[2])))
    mesh.update()
    counts = [len(mesh.polygons)]
    for level, limit in enumerate([6000, 1500, 350, 390], 1):
        child = bpy.data.objects.new(name + "_" + ("hull" if level == 4 else str(level)), mesh.copy())
        bpy.context.collection.objects.link(child)
        child.select_set(True)
        child.data.name = child.name
        simplify(child, limit if level == 4 else limit // divisor)
        if level == 3 and len(child.data.polygons) > limit // divisor + 1:
            distant_mesh(child, obj, limit // divisor)
            child.data.name = child.name
        if level == 4:
            child.data.uv_layers.remove(child.data.uv_layers.active)
            fit_collision(child.data, mesh)
        else:
            mod = child.modifiers.new("Level zero normals", "DATA_TRANSFER")
            mod.object = obj
            mod.use_loop_data = True
            mod.data_types_loops = {"CUSTOM_NORMAL"}
            mod.loop_mapping = "POLYINTERP_NEAREST"
            bpy.ops.object.modifier_apply(modifier=mod.name)
        counts.append(len(child.data.polygons))
    bpy.ops.export_scene.gltf(filepath=str(OUT / (name + ".glb")), use_selection=True,
                              export_format='GLB', export_materials='NONE', export_animations=False,
                              export_cameras=False, export_yup=True)
    pictures(folder, name, size, crop)
    print(name, counts, flush=True)
    return dict(size=[round(float(x), 5) for x in (hi-lo)[[0, 2, 1]]], triangles=counts[:4],
                hull=counts[4], pictures=dict.fromkeys(MAPS, size), suits=kind)


def main(root, target=None):
    ids = [s for s in SOURCES if not target or target == s or target.startswith(s + "_") and
           (s.startswith("rock_moss") or s == "bark_debris_01")]
    if not ids:
        raise ValueError(target)
    fetch_missing(root, ids)
    OUT.mkdir(parents=True, exist_ok=True)
    manifest = OUT / "rocks.json"
    rocks = json.loads(manifest.read_text()) if target and manifest.exists() else {}
    for source in ids:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        folder = root / "models" / source
        bpy.ops.import_scene.gltf(filepath=str(folder / (source + ".gltf")), merge_vertices=True)
        objects = sorted((o for o in bpy.context.scene.objects if o.type == 'MESH'), key=lambda o: o.name)
        for o in objects:
            name = source
            if source.startswith("rock_moss"):
                name += "_" + o.name[-2:]
            elif source == "bark_debris_01":
                name = o.name
            if target in (None, source, name):
                rocks[name] = piece(source, o, name, folder)
        manifest.write_text(json.dumps(rocks, indent=2, sort_keys=True) + "\n")
    if target and target not in SOURCES and target not in rocks:
        raise ValueError(target)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--")+1:]
    main(Path(args[0]).resolve(), *args[1:])
