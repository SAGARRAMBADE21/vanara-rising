"""Run inside the Unreal editor after python figure/swim.py: turns the swimming movements into animations for the figure."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
HOME = "/Game/Swim"
assets = unreal.EditorAssetLibrary
mesh = unreal.load_asset("/Game/Characters/Mannequins/Meshes/SKM_Manny_Simple")
report = []
for name, move in json.load(open(os.path.join(ROOT, "Saved", "swim.json"))).items():
    path = f"{HOME}/{name}"
    if assets.does_asset_exist(path):
        anim = unreal.load_asset(path)
    else:
        maker = unreal.AnimSequenceFactory()
        maker.set_editor_property("target_skeleton", mesh.get_editor_property("skeleton"))
        maker.set_editor_property("preview_skeletal_mesh", mesh)
        anim = unreal.AssetToolsHelpers.get_asset_tools().create_asset(name, HOME, unreal.AnimSequence, maker)
    c = anim.get_editor_property("controller")
    c.open_bracket("swim")
    c.set_frame_rate(unreal.FrameRate(30, 1))
    c.set_number_of_frames(unreal.FrameNumber(move["frames"]))
    for bone, keys in move["tracks"].items():
        c.add_bone_curve(bone)
        c.set_bone_track_keys(bone, [unreal.Vector(*k[:3]) for k in keys], [unreal.Quat(*k[3:]) for k in keys], [unreal.Vector(1, 1, 1)] * len(keys))
    c.close_bracket()
    assets.save_loaded_asset(anim)
    report.append([name, round(anim.get_play_length(), 2)])
str(report)
