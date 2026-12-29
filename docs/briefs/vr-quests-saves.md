# vr-quests-saves

Files: `game/quests/`, `game/save/`, `game/tests/test_quest*.gd`, `game/tests/test_save*.gd`.

- `quest_service.gd` (autoload `Quests`): reads `res://data/quests.json` and checks it. Knows the step types in the contracts, listens to `Events`, moves on once per step, records the step's flags, asks for `start_dialogue`, `end_dialogue` and `mood`, emits `quest_step_changed`, `chapter_started`, `chapter_completed`, `game_completed`. An event for a later step does not count early, except `clear` and `collect`, which are remembered as flags or counts. `start()`, `current()`, `chapters()`, `progress()`, `jump_to(chapter_id, step_id)` for tests, `snapshot()`, `restore()`.
- `dialogue_service.gd` (autoload `Dialogue`): loads `res://data/dialogue/*.json`, `play(id)`, `advance()`, `active()`, signals `line_shown`, `closed`, and `Events.dialogue_finished`. An unknown id prints a warning, closes at once and never blocks the game. Requests while one is open wait in a queue.
- `save_service.gd` (autoload `Save`): `flags` (`WorldFlags`, already in the folder from the framework), `save_now(slot := 0)`, `load_slot(slot := 0) -> bool`, `has_save(slot := 0)`, `delete_slot(slot)`, `new_game()`, `checkpoint(id, position, yaw)`. Saves by itself at a checkpoint and when a chapter ends. Nodes in the group `saved` with `save_key()`, `snapshot()` and `restore(value) -> bool` take part. `Events.flag_recorded` after a new flag.
- Writing: a temporary file in the same folder, check for errors, keep the old file as `.bak`, then rename. Loading: check the whole candidate first, fall back to the backup, refuse unknown versions with a clear message, leave live progress as it was. `Save.folder` can be set by a test.
- Order on load: facts first, then quests, then the player, then triggers.

Write a small `quests.json` fixture inside `game/tests/fixtures/` for the tests. The real file comes from `vr-story` in my-first-space and must pass the same check.

Tests: every step type, no double completion, events out of order, collect counts across a save, malformed and unsupported saves, an interrupted write, a full run through the outline with simulated events, relaunch in a new process keeps the gate open and the item gone.
