"""Step 1, run inside the Unreal editor: a new streaming level with our valley at its real size."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
LEVEL = "/Game/Maps/Valley"
info = json.load(open(os.path.join(ROOT, "land", "ground.json")))
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
lands = unreal.get_editor_subsystem(unreal.LandscapeEditorSubsystem)

if unreal.EditorAssetLibrary.does_asset_exist(LEVEL):
    levels.load_level(LEVEL)
elif not levels.new_level(LEVEL, True):
    raise RuntimeError("the level was not made")

parts = unreal.WorldPartitionBlueprintLibrary
found = parts.get_actor_descs()
found = next(x for x in found if isinstance(x, (list, unreal.Array))) if isinstance(found, tuple) else found
parts.load_actors([d.guid for d in found])  # a landscape can only be deleted when all of it is loaded
for old in lands.get_landscapes():
    lands.delete_landscape(old)
land = lands.create_landscape(
    unreal.Vector(0, 0, info["location_z_cm"]), unreal.Rotator(0, 0, 0),
    unreal.Vector(info["scale_x"], info["scale_y"], info["scale_z"]),
    unreal.IntPoint(info["components"], info["components"]), info["sections"], info["quads"], None, 4)
land.set_actor_label("Land")
lands.import_heightmap_from_file(land, "Layer", os.path.join(ROOT, "land", "ground.png"))
levels.save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
[str(lands.get_landscape_resolution(land)), str(land.get_actor_bounds(False))]
