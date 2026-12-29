"""Builds the props: python3 art-source/props/build.py [ids]

Every file in models/ has a list PROPS of mesh.Prop, so a new model needs no change here. Writes game/models/props/<id>.glb,
checks each one and writes docs/props.md anew from the model files and the .glb files that exist.
"""
import importlib.util
import sys
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import carve
import check
import mesh


def props():
    out = {}
    for path in sorted((HERE / "models").glob("*.py")):
        spec = importlib.util.spec_from_file_location("models_" + path.stem, path)
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for prop in module.PROPS:
            if prop.id in out:
                raise SystemExit(f"{prop.id} is listed twice, also in {path.name}")
            out[prop.id] = prop
    return out


def make(id):
    start = time.time()
    prop = props()[id]
    parts = prop.build()
    count = sum(len(p.f) for p in parts)
    far = carve.simplify(parts, count // 4) if count > 4000 else None
    check.MODELS.mkdir(parents=True, exist_ok=True)
    mesh.write(check.MODELS / f"{id}.glb", prop, parts, far)
    return id, count, time.time() - start, check.check(prop)


def table(every):
    rows, notes = [], []
    for prop in every.values():
        path = check.MODELS / f"{prop.id}.glb"
        if not path.exists():
            continue
        meshes = check.read(path)
        near, far = (sum(len(t) for _, _, t in meshes.get(prop.id + end, [])) for end in ("", "_far"))
        size = " × ".join(f"{s:g}" for s in prop.size)
        rows.append(f"| `{prop.id}` | {prop.what} | {size} | {near}{f' ({far})' if far else ''} | {prop.collision} | {prop.origin} | {prop.place} |")
        notes.append(f"### `{prop.id}`\n\n{prop.looked.strip()}\n")
    intro = (HERE / "props_intro.md").read_text()
    text = intro.replace("<!-- table -->", "\n".join(rows)).replace("<!-- notes -->", "\n".join(notes).rstrip())
    (check.ROOT / "docs/props.md").write_text(text)


if __name__ == "__main__":
    every = props()
    names = sys.argv[1:] or list(every)
    for name in names:
        if name not in every:
            raise SystemExit(f"no model named {name}")
    failed = 0
    with ProcessPoolExecutor(2) as pool:
        for id, count, seconds, faults in pool.map(make, names):
            failed += bool(faults)
            print("FAIL" if faults else "OK  ", id, f"{count} triangles, {seconds:.0f} s", *("\n     " + f for f in faults), flush=True)
    table(every)
    sys.exit(failed > 0)
