# Tasks

Who does what. Each project keeps to its own files, listed in [docs/contracts.md](../docs/contracts.md).

| Task | Where | Agents | State |
| --- | --- | --- | --- |
| Framework, contracts, scene list, integration | This computer | Claude Code | in progress |
| Terrain, sky, water, plants, light, effects | This computer | Claude Code, Blender, Godot on the RTX 5050 | in progress |
| Character and prop models, animation | This computer | Claude Code, Blender | in progress |
| Player and combat | swarmrun, `vr-player-combat` | Claude Code and Codex | in progress |
| Interface | swarmrun, `vr-interface` | Codex and Claude Code | in progress |
| Enemies and bosses | guide, `vr-enemies` | Claude Code and Codex | in progress |
| Quests, dialogue engine, saves | guide, `vr-quests-saves` | Codex and Claude Code | in progress |
| Sound | guide, `vr-sound` | Claude Code and Codex | in progress |
| Story, dialogue, quest data | my-first-space, `vr-story` | Claude Code | in progress |
| Player guide and credits | my-first-space, `vr-guide` | Claude Code | done, to revisit when the player code is in |
| Zones, things to use, items, checkpoints, fights' positions | swarmrun, `vr-places` | Claude Code and Codex | starting |
| The flight over the ocean | swarmrun, `vr-flight` | Claude Code and Codex | in progress |
| Playthrough by a robot, data cross-checks | swarmrun, `vr-playthrough` | Codex and Claude Code | in progress |
| Cinematics | guide, `vr-cinematics` | Claude Code and Codex | in progress |
| Allies, crowds, animals | guide, `vr-allies` | Claude Code and Codex | in progress |
| Buildings, ruins, props, weapons | my-first-space, `vr-buildings` | Claude Code | in progress |

## Requests

Write here when you need a change in a file you do not own.

- World integration — the [Saves contract](../docs/contracts.md#saves) now specifies rebuilding the world on every load and new game. Record a flag for each placed pickup before collection events or removal, and check it on spawn.

## Contract changes

- Combat: `docs/contracts.md` now says how to build a fighter, the methods of `Combatant` (with the new signal `pushed`), the keys of `receive(hit)` and of `combat_outcome`, and that `StrikeExecutor` emits it. Nothing that was there changed.
- Added: the world as the others see it, Places, Cinematics, Flight, Allies and animals, Props, and the signal `cinematic_requested(id)`.
