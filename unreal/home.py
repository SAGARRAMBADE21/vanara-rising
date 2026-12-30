"""Run inside the Unreal editor after a wrong click: puts plants and mountains back to their place and says whether water stands wrong."""
import json
import os

import unreal

actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
actors.select_nothing()
plan = json.load(open(os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "land", "water.json")))
first = {"River above the lake": plan["river_in"][0], "River below the lake": plan["river_out"][0], "Stream": plan["stream"][0]}
back, wrong = [], []
for a in actors.get_all_level_actors():
    name, at = a.get_actor_label(), a.get_actor_location()
    if name.startswith(("Plants ", "Far ")) and at.length() > 0.01:       # these belong to the middle of the world
        a.set_actor_location(unreal.Vector(0, 0, 0), False, True)
        back.append(name)
    p = first.get(name)
    if p and (at - unreal.Vector((p["x"] - 2032) * 100, (p["y"] - 2032) * 100, p["z"] * 100)).length() > 5:
        wrong.append(name)
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
f"put back: {back}; water in the wrong place: {wrong}"
