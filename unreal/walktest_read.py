"""Run inside the Unreal editor: writes what walktest.py saw to Saved/walk.json and, if there is a file Saved/stop, ends the game."""
import json
import os
import sys

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
box = sys.modules.get("walktest_box")
json.dump(dict(frames=box.frames, track=box.track, goal=box.goal, stuck=box.stuck, note=box.note), open(os.path.join(ROOT, "Saved", "walk.json"), "w"))
if os.path.exists(os.path.join(ROOT, "Saved", "stop")):
    os.remove(os.path.join(ROOT, "Saved", "stop"))
    unreal.unregister_slate_post_tick_callback(box.handle)
    box.handle = None
    unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).editor_request_end_play()
f"{box.time:.0f} s, {len(box.frames)} frames, point {box.goal}, stuck {box.stuck}, {box.note}, at {box.track[-1] if box.track else None}"
