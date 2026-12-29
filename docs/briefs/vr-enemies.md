# vr-enemies

Files: `game/actors/enemies/`, `game/data/enemies.json`, `game/tests/test_enemy*.gd`.

- `enemy.tscn`, `enemy.gd`: one scene for every kind, driven by `enemies.json` (model id, scale, health, poise, speeds, sight, attacks, armour). Layer 3, group `combatant`. Body through `CharacterModel`, model id from the data (`raider`, `spear`, `brute`, `wolf`, `watcher`, `vali`, `vikataksha`).
- A small typed state machine: patrol, investigate, approach, circle, telegraph, strike, recover, staggered, defeated. Last known position and time are kept per actor and expire after 6 s. Sight is a cone plus a ray; a hit or a nearby fight also wakes them. Leash back to the spawn point after 45 m.
- Movement: navigation when a map exists and is synchronised, otherwise steer straight, slide along walls and keep 1.4 m apart. The terrain is uneven: follow it with gravity and `move_and_slide`. Never walk off a drop deeper than 3 m.
- Attacks use `StrikeExecutor`, the same as the player. `vr-player-combat` in swarmrun writes it at this moment to the contract. Until it is on `main`, use a fake with the same interface in the tests, then switch to the real one.
- Every windup is clear: pose, `Events.telegraph`, a short glint. Light attacks 24 to 34 ticks of windup, heavy ones 40 to 56. A recovery the player can use.
- `attack_director.gd`: at most two attackers at once, permission returned on interruption, despawn, defeat and timeout. The others circle and pick a free side.
- `encounter_spawner.gd` as in the contracts. Data format, file owned by this computer: `[{"id":"scouts","position":[x,y,z],"radius":28,"waves":[[{"kind":"raider","offset":[4,0,-3]}]],"flag":"encounter/scouts"}]`. Put `y` on the ground with a ray from above. Player kneels: remove the enemies, heal and reset the encounter without duplicates. A cleared encounter never comes back.
- Defeated: `act(&"down")`, ash and embers (a small `CPUParticles3D`), gone after 2 s, `Events.actor_defeated`, one `ember_shard`.
- **Vali**, team `duel`: one phase flag per encounter. Phase 1: fast fists, grab with a clear telegraph, leaps. Below 55 %: finishes his recovery, takes hold of his golden necklace (roar, 1.5 s), new pattern: longer chains, ground slam with a ring to jump over. Below 12 % he can't be hurt any more: `Events.story_event(&"vali_arrow")`, kneels, encounter cleared. The player never kills him.
- **Vikataksha**, tusked general: phase 1 axe sweeps and commands two raiders forward. Phase 2 below 50 %: storm, thrown boulders (projectile that can be countered back), charge, triple slam. Then he falls to ash.
- **Watcher**: a large cave guardian. Its white eyes show the next attack: narrow for a sweep, wide for a slam. Weak from behind.
- **Shade wolf**: runs in a pack, one feints while another bites.

Tests: state changes, permission returned in every case, encounter reset and no second reward, phases switch once and only after recovery, Vali can't fall below his limit, 12 enemies for 60 s without growth in nodes.
