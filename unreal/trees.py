"""Step 4, run inside the Unreal editor: sets the trees, bushes, reeds, stones and dead wood of plants/places.json into the valley.
One group per square kilometre and model; the graphics card draws them and moves them in the wind."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
LIBRARY = "/Game/Megaplant_Library/"
MODELS = {
    "alder": [LIBRARY + "Tree_Black_Alder/Tree_Black_Alder_01/Tree_Black_Alder_01_" + x for x in "ABCD"],
    "oak": [LIBRARY + "Tree_English_Oak/Tree_English_Oak_Forest_01/Tree_English_Oak_Forest_01_" + x for x in "ABCD"],
    "bamboo": [LIBRARY + "Tree_Giant_Bamboo/Tree_Giant_Bamboo_01/Tree_Giant_Bamboo_01_" + x for x in "ABCD"],
    "fern": [LIBRARY + "Plant_Bracken_Fern/Plant_Bracken_Fern_01/Plant_Bracken_Fern_01_" + x for x in "ABCD"],
    "bulrush": [LIBRARY + "Plant_Bulrush/Plant_Bulrush_01/Plant_Common_Bulrush_01_" + x for x in "ABCDEF"],
    "cherry": [LIBRARY + "Tree_Yoshino_Cherry/Tree_Yoshino_Cherry_01/Tree_Yoshino_Cherry_01_" + x for x in "DCBCDB"],
    "banana": [f"/Game/PN_Banana/Meshes/bananaMesh/banana_0{a}_0{b}" for a in (1, 2) for b in (3, 4, 5, 6, 7, 6, 7)],
}
# the models below stand still; several names joined by + belong together. Found by name, wherever their pack keeps them
STILL = {
    "pachira": [f"pachira_aquatica_01_bark_{x}+pachira_aquatica_01_leaves_{x}" for x in "abcd"],
    "bush": ["didelta_spinosa_large_LOD0", "didelta_spinosa_medium_LOD0", "didelta_spinosa_small_LOD0"],
    "shrub": [f"shrub_02_{x}" for x in "abcd"],
    "reed": ["grass_05_03_mesh", "grass_05_06_mesh", "grass_05_04_mesh", "lowGrass_04_04_SM", "lowGrass_07_02_SM"],
    "weed": ["lowGrass_04_07_SM", "ground_08_02", "ground_05_02", "ground_10_02"],              # water plants on the bed
    "stone": [f"rock_moss_set_01_rock0{i}" for i in range(1, 7)] + [f"rock_moss_set_02_rock{i:02d}" for i in range(7, 14)],
    "boulder": ["boulder_01_game", "namaqualand_boulder_03_game", "namaqualand_boulder_05_game", "namaqualand_boulder_03_game"],
    "trunk": ["dead_tree_trunk_game", "dead_tree_trunk_02_game", "dead_tree_trunk_02_game"],
    "stump": ["tree_stump_01_game", "tree_stump_02_game"],
    "root": ["root_cluster_01_game", "single_root_game", "single_root_game"],
}
SOLID = ("stone", "boulder", "trunk", "stump", "root")
SEEN = {"reed": 170, "weed": 60, "bush": 350, "shrub": 350, "stone": 450, "trunk": 500, "stump": 250, "root": 250}   # metres; all others are seen from everywhere
COLD = 470                                           # metres: from here up the snowy materials of unreal/snow.py are used
WIND = "/Game/Plants/Wind"
SMALLEST = {"fern": 0.10, "bulrush": 0.12, "bamboo": 0.20}           # smaller than this part of the picture: stands still, and its shadow is drawn only once
places = json.load(open(os.path.join(ROOT, "plants", "places.json")))
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
parts = unreal.get_engine_subsystem(unreal.SubobjectDataSubsystem)
names = unreal.SubobjectDataBlueprintFunctionLibrary
registry = unreal.AssetRegistryHelpers.get_asset_registry()
bananas = {str(a.asset_name): str(a.package_name) for a in registry.get_assets_by_path("/Game/PN_Banana", True)}
MODELS["banana"] = [bananas[p.split("/")[-1]] for p in MODELS["banana"]]
found = {str(a.asset_name): str(a.package_name) for a in registry.get_assets_by_path("/Game", True) if str(a.asset_class_path.asset_name) == "StaticMesh"}
MODELS.update({k: ["+".join(found[n] for n in m.split("+")) for m in v] for k, v in STILL.items()})

if not unreal.EditorAssetLibrary.does_asset_exist(WIND):
    unreal.AssetToolsHelpers.get_asset_tools().create_asset("Wind", "/Game/Plants", unreal.DynamicWindData, unreal.DynamicWindDataFactory())
wind = unreal.load_asset(WIND)
for a in actors.get_all_level_actors():
    if a.get_actor_label().startswith("Plants "):
        actors.destroy_actor(a)

groups = {}
for kind, rows in places.items():
    for x, y, z, turn, size, pick, *tilt in rows:
        model = MODELS[kind][int(pick * 0.9999 * len(MODELS[kind]))]
        groups.setdefault((int(y // 1016), int(x // 1016)), {}).setdefault((kind, model, z > COLD), []).append(
            unreal.Transform(unreal.Vector((x - 2032) * 100, (y - 2032) * 100, z * 100), unreal.Rotator(tilt[1], tilt[0], turn) if tilt else unreal.Rotator(0, 0, turn), unreal.Vector(size, size, size)))
count = 0
for (row, column), models in sorted(groups.items()):
    home = actors.spawn_actor_from_class(unreal.Actor, unreal.Vector(0, 0, 0))
    home.set_actor_label(f"Plants {row} {column}")
    home.set_editor_property("is_spatially_loaded", False)  # forests are seen from far away
    root = parts.k2_gather_subobject_data_for_instance(home)[0]
    for (kind, model, cold), spots in [((k, one, high), v) for (k, m, high), v in models.items() for one in m.split("+")]:
        moving = kind != "banana" and kind not in STILL
        handle, why = parts.add_new_subobject(unreal.AddNewSubobjectParams(parent_handle=root, new_class=unreal.InstancedSkinnedMeshComponent if moving else unreal.HierarchicalInstancedStaticMeshComponent))
        c = names.get_object(names.get_data(handle))
        c.set_mobility(unreal.ComponentMobility.STATIC)
        if moving:
            c.set_skinned_asset_and_update(unreal.load_asset(model))
            c.set_editor_properties(dict(transform_provider=wind, animation_min_screen_size=SMALLEST.get(kind, 0.25)))
            if kind in ("fern", "bulrush"):
                c.set_editor_properties(dict(instance_start_cull_distance=12000 if kind == "fern" else 24000, instance_end_cull_distance=16000 if kind == "fern" else 30000))
            c.add_instances(spots, [0] * len(spots), False, True)
        else:
            c.set_static_mesh(unreal.load_asset(model))
            if kind in STILL:
                c.set_collision_profile_name("BlockAll" if kind in SOLID else "NoCollision")
            if kind in SEEN:
                c.set_cull_distances(int(SEEN[kind] * 75), SEEN[kind] * 100)
            c.add_instances(spots, False, True)
        if cold:
            for i in range(c.get_num_materials()):
                white = f"/Game/Snow/{c.get_material(i).get_name()}"
                if unreal.EditorAssetLibrary.does_asset_exist(white):
                    c.set_material(i, unreal.load_asset(white))
        count += len(spots)
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
f"{count} plants in {len(groups)} groups"
