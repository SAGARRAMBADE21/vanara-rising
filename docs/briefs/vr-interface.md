# vr-interface

Files: `game/ui/`, `game/tests/test_ui*.gd`.

Quiet, warm and readable: dark translucent ground, brass and saffron lines (`#d9a441`, `#e8842c`), parchment text (`#f3e6cf`). Drawn in code or with Godot's own nodes and a `Theme` built in `ui/theme.gd`. Original ornaments only (simple lotus, lamp and wave lines drawn with `_draw`). Godot's default font at good sizes is fine. Everything reachable with keyboard, mouse and pad, with a clear focus.

- `hud.tscn` (`CanvasLayer`): health and stamina as two thin arcs or bars low on the left, prana as three lamp flames, leap charge ring near the centre only while charging, objective text at the top right that fades after 6 s, marker with distance at the screen edge (from `Events.marker_changed`), interact prompt with the real key name, lock-on ring, boss bar with name, toast line, zone name shown large once on entry, telegraph ring at the screen edge for attacks from outside the view.
- `dialogue_view.tscn`: speaker name, text that writes itself, skip and advance with `interact`, `jump` or `attack_light`, letterbox bars. Listens to `Dialogue.line_shown` and `closed`.
- `title.tscn`: title "Vanara Rising", Continue (only with a save), New journey, Options, Leave. `signal new_game`, `signal continue_game`.
- `pause.tscn`: Continue, Journal, Options, Back to checkpoint, Title. Pauses the tree.
- `options.tscn`: every key in `Settings.DEFAULTS`, plus remapping of keyboard actions, plus reset.
- `journal.tscn`: opens during play with `journal`, closes with the same key or `ui_cancel`. The current objective at the top, then chapters and steps from `Quests`, the codex from `res://data/codex.json`.
- `fade.gd`: black and white fades, and chapter cards ("Chapter One", title). `await Fade.to_black(0.6)`.
- `end.tscn`: closing card and credits from `docs/credits.md` copied to `res://ui/credits.txt`.
- Warnings are never by sound alone and never by colour alone. With `reduced_flash` no full-screen flashes, with `reduced_motion` no sliding.

`Quests`, `Dialogue` and `Save` are being written at the same time, so work against the contracts and use small fakes in the tests.
