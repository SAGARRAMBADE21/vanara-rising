# vr-places

Puts the quests into the land. Files: `game/places/`, `game/data/places.json`, `game/data/encounters.json`, `game/tests/test_places*.gd`.

- `places.json`: one list. Each entry has `id`, `type`, `at` (`[x, z]`, the height comes from the terrain, or `[x, y, z]` in the cave), `chapter` and `steps` (when it exists; empty = always) and what its type needs. Types: `zone` (`radius`), `interact` (`prompt`, `prop`, `hold` seconds, `anim` of the player), `talk` (`dialogue`, `people`), `collect` (`item`, `spots`, `radius`), `checkpoint`, `person` (`model`, `anim`, `yaw`), `cinematic` (`cinematic`, `radius`), `gate` (closed until a step or flag), `travel` (fades and moves the player, for example the cave mouth to the cave and back).
- Every `target` and every `marker` of `game/data/quests.json` must exist. `talk`: the people stand there, and using them emits `dialogue_requested(target)`. `event`: a `cinematic` place at the marker, or, without a marker, the cinematic starts when the step starts and its `start_dialogue` has ended.
- Areas are where `art-source/world/layout.py` puts them. Pick good spots by reading the trails and the notes in `review/scenes.md`: flowers beside the trail, not on it; the shrine beneath the falls; the tiger where the trail bends. A script checks each spot: on the ground, not in water, not steeper than 35 degrees, reachable from the trail within 30 m.
- Chapter starts: checkpoint and mood for each chapter. Chapters 4 to 7 are far apart, so a finished chapter offers `travel` to the start of the next one (a conch call, fade, `Events.mood_requested`), and walking is possible as well.
- `encounters.json`: `scouts`, `raiders_forest`, `vali_duel`, `wolves_snow`, `brute_grove`, `watcher`, `shore_host`, `vikataksha`, in the format of `docs/briefs/vr-enemies.md`, with flat ground under every enemy. Add three small optional fights on long walks. The shore host has three waves and at most 8 enemies alive at once.
- Interactables are `Area3D` on layer 5 in the group `interactable`, with `interact_id`, `prompt` and `interact(player)`. Props come from `res://models/props/<id>.glb`. A missing file shows a plain stand-in.
- Collected things and opened gates are facts in `Save.flags`. They stay after a reload and never count twice. 25 lotuses and mangoes and 7 hidden stones with a line from the codex are spread over the land.
- `marker_position(id)`, `Events.marker_changed` whenever the step or its nearest unfinished target changes.

Tests: every step of every chapter can be finished in order by a robot that only teleports and uses things; a reload in the middle of each chapter goes on correctly; nothing is counted twice; every spot passes the ground check.
