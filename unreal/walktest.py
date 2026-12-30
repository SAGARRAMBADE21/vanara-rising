"""Run inside the Unreal editor: starts the game and walks the figure through the points below by itself, writing down every frame.
Run it once to start; walktest_read.py reads the result and stops the game."""
import json
import math
import os
import sys
import types

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
ROUTE = json.load(open(os.path.join(ROOT, "Saved", "route.json")))      # points in metres on the height map
box = sys.modules.setdefault("walktest_box", types.ModuleType("walktest_box"))
if getattr(box, "handle", None):
    unreal.unregister_slate_post_tick_callback(box.handle)
box.frames, box.track, box.goal, box.time, box.slow, box.stuck, box.note = [], [], 0, 0.0, 0.0, 0, ""
editor = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem)


def step(delta):
    world = editor.get_game_world()
    if not world:
        return
    try:
        who = unreal.GameplayStatics.get_player_character(world, 0)
        hand = unreal.GameplayStatics.get_player_controller(world, 0)
        if not who:
            box.note = "no figure"
            return
        box.time += delta
        box.frames.append(delta * 1000)
        at, speed = who.get_actor_location(), who.get_velocity().length()
        x, y = at.x / 100 + 2032, at.y / 100 + 2032
        if not box.track or box.time - box.track[-1][0] >= 0.5:
            box.track.append([round(box.time, 2), round(x, 1), round(y, 1), round(at.z / 100, 1), round(speed / 100, 1)])
        if box.goal >= len(ROUTE) or box.time < 4:
            return
        gx, gy = ROUTE[box.goal]
        if math.hypot(gx - x, gy - y) < 3:
            box.goal += 1
            return
        turn = math.degrees(math.atan2(gy - y, gx - x))
        box.slow = box.slow + delta if speed < 100 else 0.0
        if box.slow > 0.4:                                   # a trunk in the way: step aside
            box.stuck, box.slow, box.aside = box.stuck + 1, 0.0, box.time + 0.7
        aside = 65 if getattr(box, "aside", 0) > box.time else 0
        a = math.radians(turn + aside)
        who.add_movement_input(unreal.Vector(math.cos(a), math.sin(a), 0), 1.0, False)
        now = hand.get_control_rotation()
        gap = (turn - now.yaw + 180) % 360 - 180
        hand.set_control_rotation(unreal.Rotator(0, -8, now.yaw + gap * min(1, delta * 2)))
    except Exception as e:
        box.note = str(e)[:300]


box.aside = 0
for command in ("t.MaxFPS 0", "r.VSync 0"):
    unreal.SystemLibrary.execute_console_command(editor.get_editor_world(), command)
box.handle = unreal.register_slate_post_tick_callback(step)
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).editor_request_begin_play()
"started"
