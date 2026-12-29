# vr-playthrough

Finds out whether the whole game can be finished. Files: `tools/playthrough/`, `game/tests/test_flow*.gd`, `review/test-report.md`.

- `tools/playthrough/crosscheck.py` (standard library): every id used anywhere exists. Quest targets, markers, dialogue ids, speakers, moods, encounter ids, enemy kinds, sound ids (`Events.sfx.emit(&"…")` in the code against the sound list), animation names, cinematics, props, input actions named in the guide and in the prompts. Prints a table of what is missing and who owns it.
- `test_flow_*.gd`: loads the real parts together, as `docs/contracts.md` describes them, and plays from the first step of `ch1_river` to `game_completed` without a screen. The robot acts through the same doors as a player: input actions where it is practical (walking a trail, a fight, the great leap, the flight), teleport between places to save time, dialogue advanced by the action. One test for each chapter, then one for the whole game.
- On the way it saves and reloads once in each chapter, kneels once in each fight, skips half of the cinematics, and pauses in the middle of a fight, a dialogue and a cinematic.
- After each chapter: no `ERROR` or `SCRIPT ERROR`, no growth in nodes and orphans compared with a second run, no stuck input, camera, time scale or mood.
- Many parts are being written at this moment. Start with the cross-check, then with the parts on `main`, and use the stand-ins of `docs/contracts.md` for the rest. Pull `main` often. A fault in another project's file: do not fix it, write it in `review/test-report.md` with file, steps, what happens, what should happen, and one line under "Requests" in `review/tasks.md`.
- `review/test-report.md` always shows the present state: chapter, passes or not, open faults, last commit tested.
