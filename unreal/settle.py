"""Run inside the Unreal editor, twice, after physics.py without physics/rest.json: the first run starts the game, so that every loose thing falls and rolls until it lies;
the second one, some 15 seconds later, writes where it lies to physics/rest.json and ends the game. Then physics.py again, so that everything lies (and floats) in its place before the game starts."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
world = unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_game_world()
if not world:
    levels.editor_request_begin_play()
    out = "falling"
else:
    file = os.path.join(ROOT, "physics", "rest.json")
    rest, lost, moving = json.load(open(file)) if os.path.exists(file) else {}, [], []      # what is too far away to be loaded keeps its place
    for a in unreal.GameplayStatics.get_all_actors_of_class(world, unreal.StaticMeshActor):
        label = a.get_actor_label()
        if not label.startswith("Loose "):
            continue
        at, q, speed = a.get_actor_location(), a.get_actor_transform().rotation, a.get_velocity().length()
        if at.z < -1500 or "log" in label and at.z < -250:
            lost.append(label)
            continue
        if speed > 5 and "log" not in label:
            moving.append([label, round(speed)])                 # still on its way after all this time: left out
            continue
        rest[label] = [round(v, 2) for v in (at.x, at.y, at.z)] + [round(v, 5) for v in (q.x, q.y, q.z, q.w)]
    json.dump(rest, open(file, "w"))
    levels.editor_request_end_play()
    out = [len(rest), "fell out of the world:", lost, "still moving:", moving]
str(out)
