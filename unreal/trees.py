"""Step 4, run inside the Unreal editor: sets the trees, bamboo, bananas and ferns of plants/places.json into the valley.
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
    "banana": [f"/Game/PN_Banana/Meshes/bananaMesh/banana_0{a}_0{b}" for a in (1, 2) for b in (3, 4, 5, 6, 7, 6, 7)],
}
WIND = "/Game/Plants/Wind"
SMALLEST = {"fern": 0.10, "bamboo": 0.20}           # smaller than this part of the picture: stands still, and its shadow is drawn only once
places = json.load(open(os.path.join(ROOT, "plants", "places.json")))
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
parts = unreal.get_engine_subsystem(unreal.SubobjectDataSubsystem)
names = unreal.SubobjectDataBlueprintFunctionLibrary
registry = unreal.AssetRegistryHelpers.get_asset_registry()
bananas = {str(a.asset_name): str(a.package_name) for a in registry.get_assets_by_path("/Game/PN_Banana", True)}
MODELS["banana"] = [bananas[p.split("/")[-1]] for p in MODELS["banana"]]

if not unreal.EditorAssetLibrary.does_asset_exist(WIND):
    unreal.AssetToolsHelpers.get_asset_tools().create_asset("Wind", "/Game/Plants", unreal.DynamicWindData, unreal.DynamicWindDataFactory())
wind = unreal.load_asset(WIND)
for a in actors.get_all_level_actors():
    if a.get_actor_label().startswith("Plants "):
        actors.destroy_actor(a)

groups = {}
for kind, rows in places.items():
    for x, y, z, turn, size, pick in rows:
        model = MODELS[kind][int(pick * 0.9999 * len(MODELS[kind]))]
        groups.setdefault((int(y // 1016), int(x // 1016)), {}).setdefault((kind, model), []).append(
            unreal.Transform(unreal.Vector((x - 2032) * 100, (y - 2032) * 100, z * 100), unreal.Rotator(0, 0, turn), unreal.Vector(size, size, size)))
count = 0
for (row, column), models in sorted(groups.items()):
    home = actors.spawn_actor_from_class(unreal.Actor, unreal.Vector(0, 0, 0))
    home.set_actor_label(f"Plants {row} {column}")
    home.set_editor_property("is_spatially_loaded", False)  # forests are seen from far away
    root = parts.k2_gather_subobject_data_for_instance(home)[0]
    for (kind, model), spots in models.items():
        moving = kind != "banana"
        handle, why = parts.add_new_subobject(unreal.AddNewSubobjectParams(parent_handle=root, new_class=unreal.InstancedSkinnedMeshComponent if moving else unreal.HierarchicalInstancedStaticMeshComponent))
        c = names.get_object(names.get_data(handle))
        c.set_mobility(unreal.ComponentMobility.STATIC)
        if moving:
            c.set_skinned_asset_and_update(unreal.load_asset(model))
            c.set_editor_properties(dict(transform_provider=wind, animation_min_screen_size=SMALLEST.get(kind, 0.25)))
            if kind == "fern":
                c.set_editor_properties(dict(instance_start_cull_distance=12000, instance_end_cull_distance=16000))
            c.add_instances(spots, [0] * len(spots), False, True)
        else:
            c.set_static_mesh(unreal.load_asset(model))
            c.add_instances(spots, False, True)
        count += len(spots)
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
f"{count} plants in {len(groups)} groups"
