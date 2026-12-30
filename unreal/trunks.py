"""Run inside the Unreal editor before walk.py: reads the lowest two metres of every tree model and writes them to Saved/trunks.json,
so that plants/trunks.py can measure where each trunk stands and how thick it is."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
LIBRARY = "/Game/Megaplant_Library/"
found = {str(a.asset_name): str(a.package_name) for a in unreal.AssetRegistryHelpers.get_asset_registry().get_assets_by_path("/Game", True) if str(a.asset_class_path.asset_name) == "StaticMesh"}
MODELS = {                                           # the same order as in trees.py
    "alder": [LIBRARY + "Tree_Black_Alder/Tree_Black_Alder_01/Tree_Black_Alder_01_" + x for x in "ABCD"],
    "oak": [LIBRARY + "Tree_English_Oak/Tree_English_Oak_Forest_01/Tree_English_Oak_Forest_01_" + x for x in "ABCD"],
    "bamboo": [LIBRARY + "Tree_Giant_Bamboo/Tree_Giant_Bamboo_01/Tree_Giant_Bamboo_01_" + x for x in "ABCD"],
    "cherry": [LIBRARY + "Tree_Yoshino_Cherry/Tree_Yoshino_Cherry_01/Tree_Yoshino_Cherry_01_" + x for x in "DCBCDB"],
    "banana": [found[f"banana_0{a}_0{b}"] for a in (1, 2) for b in (3, 4, 5, 6, 7, 6, 7)],
    "pachira": [found[f"pachira_aquatica_01_bark_{x}"] for x in "abcd"],
}
file = os.path.join(ROOT, "Saved", "trunks.json")
out = json.load(open(file)) if os.path.exists(file) else {}
new = 0
for kind, models in MODELS.items():
    if kind in out or new:                           # one kind at a time, so that the editor does not stand still for long
        continue
    seen = {}
    for path in models:
        if path not in seen:
            mesh, shape = unreal.load_asset(path), unreal.DynamicMesh()
            read = unreal.GeometryScript_AssetUtils
            what = (mesh, shape, unreal.GeometryScriptCopyMeshFromAssetOptions(), unreal.GeometryScriptMeshReadLOD())
            read.copy_mesh_from_skeletal_mesh(*what) if isinstance(mesh, unreal.SkeletalMesh) else read.copy_mesh_from_static_mesh(*what)
            points = unreal.GeometryScript_MeshQueries.get_all_vertex_positions(shape, False)
            points = next(p for p in points if isinstance(p, unreal.GeometryScriptVectorList)) if isinstance(points, tuple) else points
            points = unreal.GeometryScript_List.convert_vector_list_to_array(points)
            seen[path] = [[round(p.x, 1), round(p.y, 1), round(p.z, 1)] for p in points if -5 < p.z < 210 and abs(p.x) < 200 and abs(p.y) < 200]
    out[kind] = [seen[p] for p in models]
    new += 1
json.dump(out, open(file, "w"))
str({k: [len(m) for m in v] for k, v in out.items()} | {"left": len(MODELS) - len(out)})
