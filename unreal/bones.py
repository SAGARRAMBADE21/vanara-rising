"""Run inside the Unreal editor: writes the figure's skeleton in its resting pose to Saved/bones.json, for figure/swim.py."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
mesh = unreal.load_asset("/Game/Characters/Mannequins/Meshes/SKM_Manny_Simple")
skeleton = mesh.get_editor_property("skeleton")
tool = unreal.AnimPoseExtensions
pose = tool.get_reference_pose(skeleton)
out = {}
for n in tool.get_bone_names(pose):
    here, all_ = (tool.get_ref_bone_pose(pose, n, s) for s in (unreal.AnimPoseSpaces.LOCAL, unreal.AnimPoseSpaces.WORLD))
    f = lambda t: [t.translation.x, t.translation.y, t.translation.z, t.rotation.x, t.rotation.y, t.rotation.z, t.rotation.w]
    out[str(n)] = dict(local=f(here), all=f(all_))
json.dump(out, open(os.path.join(ROOT, "Saved", "bones.json"), "w"))
str([len(out), [m for m in dir(unreal.AnimationDataController) if not m.startswith("_")][:60], [m for m in dir(unreal.AnimSequence) if "contr" in m or "model" in m], skeleton.get_path_name()])
