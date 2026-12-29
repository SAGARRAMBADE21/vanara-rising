# Tasks

Who does what. Each project keeps to its own files, listed in [docs/contracts.md](../docs/contracts.md).

| Task | Where | Agents | State |
| --- | --- | --- | --- |
| Framework, contracts, scene list, integration | This computer | Claude Code | in progress |
| Terrain, sky, water, plants, light, effects | This computer | Claude Code, Blender, Godot on the RTX 5050 | in progress |
| Character and prop models, animation | This computer | Claude Code, Blender | in progress |
| Player and combat | swarmrun, `vr-player-combat` | Claude Code and Codex | starting |
| Interface | swarmrun, `vr-interface` | Codex and Claude Code | starting |
| Enemies and bosses | guide, `vr-enemies` | Claude Code and Codex | starting |
| Quests, dialogue engine, saves | guide, `vr-quests-saves` | Codex and Claude Code | starting |
| Sound | guide, `vr-sound` | Claude Code and Codex | starting |
| Story, dialogue, quest data | my-first-space, `vr-story` | Claude Code | starting |
| Player guide and credits | my-first-space, `vr-guide` | Claude Code | starting |

## Requests

Write here when you need a change in a file you do not own.

## Contract changes

- Combat: `docs/contracts.md` now says how to build a fighter, the methods of `Combatant` (with the new signal `pushed`), the keys of `receive(hit)` and of `combat_outcome`, and that `StrikeExecutor` emits it. Nothing that was there changed.
