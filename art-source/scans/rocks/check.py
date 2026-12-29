"""Audit the actual exported GLBs, not Blender's pre-export meshes."""
from pathlib import Path
import json
import struct
import sys

import bpy
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ROOT = Path(__file__).resolve().parents[3] / "game/models/nature/rocks"


def read_glb(path):
    raw = path.read_bytes()
    magic, version, length, count, kind = struct.unpack_from("<4sIII4s", raw)
    assert (magic, version, length, kind) == (b'glTF', 2, len(raw), b'JSON')
    doc = json.loads(raw[20:20+count])
    assert not doc.get("images") and not doc.get("textures")
    assert len(doc["nodes"]) == len(doc["meshes"]) == 5

    def array(index):
        a = doc["accessors"][index]
        view = doc["bufferViews"][a["bufferView"]]
        width = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]
        offset = 28 + count + a.get("byteOffset", 0) + view.get("byteOffset", 0)
        dtype = {5123: '<u2', 5125: '<u4', 5126: '<f4'}[a["componentType"]]
        data = np.frombuffer(raw, dtype, a["count"] * width, offset)
        assert np.isfinite(data).all()
        return data.reshape(-1, width)

    meshes = {}
    for node in doc["nodes"]:
        assert not set(node) & {"matrix", "scale", "rotation", "translation"}
        m = doc["meshes"][node["mesh"]]
        assert node["name"] == m["name"]
        p, = m["primitives"]
        assert p.get("mode", 4) == 4
        attrs = p["attributes"]
        v = array(attrs["POSITION"])
        normals = array(attrs["NORMAL"])
        assert len(v) == len(normals)
        assert np.allclose(np.linalg.norm(normals, axis=1), 1, atol=.002), "invalid normals"
        if not m["name"].endswith("_hull"):
            assert len(v) == len(array(attrs["TEXCOORD_0"]))
        f = array(p["indices"]).reshape(-1, 3)
        # Splitting loops at UV seams creates multiple copies of the same point.
        v, index = np.unique(v, axis=0, return_inverse=True)
        meshes[m["name"]] = (v, index.ravel()[f])
    return meshes


def topology(v, f):
    a, b, c = v[f].transpose(1, 0, 2)
    area = np.linalg.norm(np.cross(b-a, c-a), axis=1)
    edges = np.concatenate([f[:, [0,1]], f[:, [1,2]], f[:, [2,0]]])
    directed = np.sort(edges[:, 0]*len(v) + edges[:, 1])
    reverse = np.sort(edges[:, 1]*len(v) + edges[:, 0])
    assert area.min() > 1e-10, "zero-area face"
    assert np.array_equal(directed, reverse), "open or reversed edge"
    assert np.all(np.diff(directed)), "non-manifold edge"


def inside(tree, p):
    # At a concave crease either incident triangle can be the nearest one.
    # Its face normal alone cannot tell which side of the boundary we are on.
    direction = Vector((.976, .157, -.311)).normalized()
    odd = False
    while True:
        hit, _, _, _ = tree.ray_cast(p, direction)
        if hit is None:
            return odd
        p = hit + direction*.00001
        odd = not odd


class Projection(AssertionError):
    def __init__(self, p, distance):
        self.point = p
        super().__init__(f"hull projects {distance:.5f} m at {tuple(p)}")


def clearance(tree, v, f, limit=.08):
    # Distance changes by at most the distance travelled. Only split
    # faces where the centroid distance plus radius can exceed 8 cm.
    peak = 0
    points = v if isinstance(v[0], Vector) else [Vector(p) for p in v]
    stack = [(points[i], points[j], points[k]) for i,j,k in f]
    while stack:
        a, b, c = stack.pop()
        p = (a+b+c)/3
        hit, normal, _, d = tree.find_nearest(p)
        if (d < .045 and (p-hit).dot(normal) < 0) or (d >= .045 and inside(tree,p)):
            d = -d
        peak = max(peak, d)
        if d > limit:
            raise Projection(p, d)
        radius = max((a-p).length, (b-p).length, (c-p).length)
        if d + radius <= limit or radius < 1e-5:
            continue
        ab, bc, ca = (a-b).length_squared, (b-c).length_squared, (c-a).length_squared
        if bc > ab and bc >= ca:
            a,b,c = b,c,a
        elif ca > ab:
            a,b,c = c,a,b
        mid = (a+b)*.5
        stack.extend(((a,mid,c), (mid,b,c)))
    return peak


def audit(name, item):
    meshes = read_glb(ROOT / (name + ".glb"))
    kind = item["suits"]
    assert kind in ("boulder", "scree", "wood", "wall")
    small = kind == "scree" or name.startswith("bark_debris_")
    size = 2048 if kind == "wall" else 512 if small else 1024
    divisor = 1 if kind == "wall" else 6 if small else 3
    assert len(item["triangles"]) == 4
    for i, target in enumerate((25000, 6000, 1500, 350)):
        v, f = meshes[name + "_" + str(i)]
        assert len(f) == item["triangles"][i] and 0 < len(f) <= target // divisor + 1, (i,len(f))
        topology(v, f)
    base, faces = meshes[name + "_0"]
    lo, hi = base.min(0), base.max(0)
    assert np.allclose(hi-lo, item["size"], atol=1e-5), "size"
    assert np.allclose([hi[0]+lo[0], lo[1], hi[2]+lo[2]], 0, atol=1e-5), "foot"
    tree = BVHTree.FromPolygons(base.tolist(), faces.tolist(), all_triangles=True)
    v, f = meshes[name + "_hull"]
    topology(v, f)
    assert len(f) == item["hull"] and len(f) < 400
    a, b, c = v[f].transpose(1, 0, 2)
    assert (a*np.cross(b, c)).sum() > 0, "inverted hull"
    error = clearance(tree, v, f)
    for key in ("colour", "normal", "arm"):
        path = ROOT / f"{name}_{key}.webp"
        with path.open("rb") as stream:
            assert stream.read(12)[8:] == b"WEBP"
        image = bpy.data.images.load(str(path))
        assert item["pictures"][key] == size and tuple(image.size) == (size, size)
        bpy.data.images.remove(image)
    print("OK", name, item["triangles"], "hull", len(f), "outside sample", round(error,4), flush=True)


if __name__ == "__main__":
    total = sum(p.stat().st_size for p in ROOT.rglob("*") if p.is_file())
    assert total < 70_000_000, total
    rocks = json.loads((ROOT / "rocks.json").read_text())
    ids = sys.argv[sys.argv.index("--")+1:] if "--" in sys.argv else []
    if not ids:
        assert rocks and set(rocks) == {p.stem for p in ROOT.glob("*.glb")}
    failed = []
    for name in ids or rocks:
        try:
            audit(name, rocks[name])
        except Exception as exc:
            print("FAIL", name, repr(exc), flush=True)
            failed.append(name)
    assert not failed, failed
    print(f"OK {len(ids or rocks)} pieces, {total:,} bytes")
