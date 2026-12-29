"""Checks a prop's .glb by reading it back as a stranger would: python3 art-source/props/check.py [ids]"""
import json
import math
import struct
import sys
from pathlib import Path

from mesh import MATERIALS

ROOT = Path(__file__).resolve().parents[2]
MODELS = ROOT / "game/models/props"
KINDS = {5121: ("B", 1), 5123: ("H", 2), 5125: ("I", 4), 5126: ("f", 4)}
WIDTH = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def read(path):
    """{mesh name: [(material, {attribute: rows}, triangles)]}. Raises ValueError where the file breaks glTF 2.0."""
    data = Path(path).read_bytes()

    def need(ok, why):
        if not ok:
            raise ValueError(why)
    magic, version, size, head, kind = struct.unpack_from("<4sIIII", data)
    need(magic == b"glTF" and version == 2 and size == len(data) and kind == 0x4E4F534A, "bad glb header")
    need(head % 4 == 0, "JSON chunk not aligned")
    doc = json.loads(data[20:20 + head])
    length, kind = struct.unpack_from("<II", data, 20 + head)
    need(kind == 0x004E4942 and 28 + head + length == len(data) and length % 4 == 0, "bad binary chunk")
    blob = data[28 + head:]
    need(doc["buffers"] == [{"byteLength": length}], "buffer length differs from the chunk")

    def rows(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        code, wide = KINDS[a["componentType"]]
        n = WIDTH[a["type"]]
        need(view["byteOffset"] % 4 == 0 and view["byteOffset"] + view["byteLength"] <= length, "view outside the buffer")
        need(a["count"] * n * wide <= view["byteLength"], "accessor outside its view")
        flat = struct.unpack_from(f"<{a['count'] * n}{code}", blob, view["byteOffset"])
        if a.get("normalized"):
            flat = [c / 255 for c in flat]
        out = list(zip(*(flat[k::n] for k in range(n)))) if n > 1 else list(flat)
        if "min" in a:
            need(a["min"] == [min(flat[k::n]) for k in range(n)] and a["max"] == [max(flat[k::n]) for k in range(n)], "min or max is wrong")
        need(code != "f" or all(math.isfinite(c) for c in flat), "a number is not finite")
        return out

    out = {}
    for node in doc["nodes"]:
        mesh = doc["meshes"][node["mesh"]]
        need(mesh["name"] == node["name"], "node and mesh have different names")
        out[mesh["name"]] = []
        for p in mesh["primitives"]:
            ids = rows(p["indices"])
            attributes = {k: rows(i) for k, i in p["attributes"].items()}
            need("min" in doc["accessors"][p["attributes"]["POSITION"]], "positions without min and max")
            need(len({len(v) for v in attributes.values()}) == 1, "attributes of different length")
            need(len(ids) % 3 == 0 and max(ids) < len(attributes["POSITION"]), "bad indices")
            mat = doc["materials"][p["material"]]["name"] if "material" in p else None
            out[mesh["name"]].append((mat, attributes, list(zip(ids[::3], ids[1::3], ids[2::3]))))
    return out


def weld(primitives):
    """(points, [(a, b, c, material)]) with points at one place joined."""
    index, points, faces = {}, [], []
    for mat, attributes, tris in primitives:
        here = []
        for p in attributes["POSITION"]:
            key = tuple(round(c, 5) for c in p)
            if key not in index:
                index[key] = len(points)
                points.append(p)
            here.append(index[key])
        faces += [(here[a], here[b], here[c], mat) for a, b, c in tris]
    return points, faces


def bodies(points, faces):
    root = list(range(len(points)))

    def top(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i
    for a, b, c, _ in faces:
        root[top(b)] = top(a)
        root[top(c)] = top(a)
    out = {}
    for t in faces:
        out.setdefault(top(t[0]), []).append(t)
    return list(out.values())


def bounds(points):
    return [min(p[i] for p in points) for i in range(3)], [max(p[i] for p in points) for i in range(3)]


def examine(prop, meshes):
    """The list of faults. prop is the mesh.Prop the file was built from."""
    bad = []
    near = sum(len(t) for _, _, t in meshes.get(prop.id, []))
    names = {prop.id} | ({prop.id + "_far"} if near > 4000 else set()) | ({prop.id + "-colonly"} if prop.boxes else set())
    if set(meshes) != names:
        return [f"meshes are {sorted(meshes)}, expected {sorted(names)}"]
    if near > prop.most:
        bad.append(f"{near} triangles, at most {prop.most}")
    if prop.id + "_far" in meshes:
        far = sum(len(t) for _, _, t in meshes[prop.id + "_far"])
        if not 0.15 * near < far <= 0.26 * near:
            bad.append(f"the far mesh has {far} triangles, a quarter of {near} is wanted")
    if (prop.collision in ("box", "boxes")) != bool(prop.boxes) or (prop.collision == "box" and len(prop.boxes) != 1):
        bad.append(f"collision is {prop.collision} but there are {len(prop.boxes)} boxes")

    for name, primitives in meshes.items():
        points, faces = weld(primitives)
        lo, hi = bounds(points)
        mats = [m for m, _, _ in primitives]
        if name.endswith("-colonly"):
            size = max(b - a for a, b in zip(*bounds(weld(meshes[prop.id])[0])))
            if any(c < a - 0.05 * size for c, a in zip(lo, bounds(weld(meshes[prop.id])[0])[0])):
                bad.append("a collision box stands out of the model")
        else:
            if len(set(mats)) != len(mats) or any(m not in MATERIALS for m in mats):
                bad.append(f"{name}: materials {mats}")
            slack = 0.02 if name == prop.id else 0.05
            for axis, a, b, want in zip("xyz", lo, hi, prop.size):
                if abs(b - a - want) > max(slack * want, 0.005):
                    bad.append(f"{name}: {b - a:.3f} m along {axis}, listed as {want}")
            if prop.origin == "middle of the foot" and abs(lo[1]) > 0.01 * max(prop.size):
                bad.append(f"{name}: the foot is at y = {lo[1]:.3f}")
        for mat, attributes, tris in primitives:
            if name.endswith("-colonly"):
                continue
            pos = attributes["POSITION"]
            if any(abs(math.hypot(*n) - 1) > 1e-3 for n in attributes["NORMAL"]):
                bad.append(f"{name}/{mat}: a normal is not of length 1")
            if any(c[0] or c[1] for c in attributes["COLOR_0"]):
                bad.append(f"{name}/{mat}: red or green in the vertex colour")
            against, thin, area_m, area_uv = 0, 0, 0.0, 0.0
            for t in tris:
                p, q, r = (pos[i] for i in t)
                e, g = [b - a for a, b in zip(p, q)], [b - a for a, b in zip(p, r)]
                n = (e[1] * g[2] - e[2] * g[1], e[2] * g[0] - e[0] * g[2], e[0] * g[1] - e[1] * g[0])
                size = math.hypot(*n)
                area_m += size / 2
                if size < 1e-10:
                    thin += 1
                    continue
                m = [sum(attributes["NORMAL"][i][k] for i in t) for k in range(3)]
                against += sum(a * b for a, b in zip(m, n)) <= 0
                (a, b), (c, d), (s, u) = (attributes["TEXCOORD_0"][i] for i in t)
                area_uv += abs((c - a) * (u - b) - (s - a) * (d - b)) / 2
            if thin:
                bad.append(f"{name}/{mat}: {thin} triangles without area")
            if against > len(tris) * 0.002:
                bad.append(f"{name}/{mat}: {against} triangles face away from their normals")
            if not 0.7 < math.sqrt(area_uv * 4 / area_m) < 1.35:
                bad.append(f"{name}/{mat}: 1 UV covers {2 / math.sqrt(area_uv * 4 / area_m):.2f} m, 2 m is wanted")
        spans = []
        for body in bodies(points, faces):
            edges, volume = {}, 0.0
            for a, b, c, _ in body:
                for e in ((a, b), (b, c), (c, a)):
                    edges[e] = edges.get(e, 0) + 1
                p, q, r = points[a], points[b], points[c]
                volume += (p[0] * (q[1] * r[2] - q[2] * r[1]) + p[1] * (q[2] * r[0] - q[0] * r[2]) + p[2] * (q[0] * r[1] - q[1] * r[0])) / 6
            spans.append(bounds([points[i] for t in body for i in t[:3]]))
            if all(t[3] in prop.sheets for t in body):
                continue
            where = "at " + ", ".join(f"{(a + b) / 2:.2f}" for a, b in zip(*spans[-1]))
            holes = sum(n != edges.get((b, a), 0) for (a, b), n in edges.items())
            if holes:
                bad.append(f"{name}: a body {where} has {holes} open edges")
            elif volume <= 0:
                bad.append(f"{name}: a body {where} is inside out")
        if not name.endswith("-colonly"):    # every body touches another one
            todo, left = [0], set(range(1, len(spans)))
            while todo:
                lo, hi = spans[todo.pop()]
                near_by = {i for i in left if all(spans[i][0][k] < hi[k] + 0.004 and spans[i][1][k] > lo[k] - 0.004 for k in range(3))}
                left -= near_by
                todo += near_by
            if left:
                bad.append(f"{name}: {len(left)} bodies float")
    return bad


def check(prop):
    path = MODELS / f"{prop.id}.glb"
    try:
        return examine(prop, read(path))
    except (OSError, ValueError, KeyError, struct.error) as error:
        return [str(error)]


if __name__ == "__main__":
    from build import props
    every, failed = props(), 0
    for id in sys.argv[1:] or [i for i in every if (MODELS / f"{i}.glb").exists()]:
        faults = check(every[id])
        failed += bool(faults)
        print("FAIL" if faults else "OK  ", id, *("\n     " + f for f in faults))
    sys.exit(failed > 0)
