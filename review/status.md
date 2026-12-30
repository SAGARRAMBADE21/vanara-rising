# Status

30 December 2026, evening. Claude Code and the XO Cowork Spaces have stopped; Codex on the owner's computer continues with [codex.md](codex.md).

Codex is reviewing task 1 in order. See [the branch table](codex.md#1-bring-the-finished-parts-into-main).

The game can **not** be played from start to end yet. The parts below exist and have tests, but no scene joins them.

| Part | State |
| --- | --- |
| Land, water, sky, weather, light, distant mountains | in `main`, being improved |
| Player, combat, camera | in `main` |
| Menus, HUD, dialogue | in `main`, never seen on a real screen in the joined game |
| Quests, dialogue engine, saves, story texts | in `main` |
| Places, checkpoints, things to use | in `main` |
| Sound | sources in `main`, not encoded to Ogg yet |
| Enemies | all seven kinds in `main`. The Watcher needs the cave floor in task 5. No character art accepted |
| Allies, crowds, animals, flight, late cinematics, props | in branches `wip-vr-...`, not reviewed |
| Trees and plants from scans | in `plants`, not finished |
| Rocks and cliffs from scans | in `vr-rocks-stones` and `vr-rocks-cliffs`, not finished |
| Undergrowth from scans | in `wip-vr-undergrowth`, not finished |
| Air effects, climbing routes | only in the Space `aircliff`, whose GitHub sign-in expired |
| Figures | none accepted. The first Hanuman was rejected |
| Main scene, Windows build, play-through | not started |

## Task 1 checks

- Bosses on Windows with Godot 4.8 headless. Baseline 51/51, integrated 56/56 with `--fixed-physics` for tick tests. The real-time and multi-rate checks keep their own clocks. Story data check passed. The story and reload probe passed 749 checks with simulated fights. The separate encounter probe passed 67 checks with real enemies and synthetic blows. Neither establishes a manual play-through.
- Regression checks cover world and climbable walls, a projectile in flight when its thrower falls, the edge of Vali's shock wave and surrounding a target. No new models or textures in this change. The boss tests use temporary floors and stand-ins.
