# Boss review · b81ec9a

**Hold the merge.** I found damage after a reset, two incorrect combat boundaries and a throw that can switch to an ally. The existing suite ended with **49 of 49 passed**. The reproductions below ran separately in Godot 4.8 at 60 physics ticks per second.

## Fix before merging

### 1. A cancelled encounter can still hit or change phase

`game/actors/enemies/encounter_spawner.gd:156–170` queues the enemies for deletion. Until the frame ends, `enemy.gd:231–250` still runs the brain and executor. `shock_ring.gd:42–53` still accepts a source queued for deletion.

Use the real spawner with `Quests.jump_to("ch3_kishkindha","duel")`, a flat floor under (186,81.906,−172) and the test fighter 2 m in front of Vali. Perform each check from the SceneTree physics_frame callback. Repeat with each of `Events.player_restored.emit(&"test")` and `Events.player_kneeling.emit()`. A vulnerable fighter isolates whether the outgoing attack is cancelled.

- Use the boss fixture's `only(foe, ["vali_grab"])`. At telegraph place the fighter 1.1 m along Vali's forward vector. Wait until `executor.phase() == &"active"`, emit the reset before the next tick, then advance one tick. The old grab hit for 16 and staggered the fighter.
- Force `vali_slam`. Eight ticks after STRIKE put the fighter at `ring.position + Vector3.RIGHT * (ring._reach + 0.04)`. Reset and advance one tick. The old ring hit for 14.
- In a normal fight wait for RECOVER and then CIRCLE, deal 200 damage to Vali, emit the reset in that same frame, then advance one tick. The cancelled boss announced phase 2.

Stop queued enemies before the brain or strike runs. Reject queued ring sources like the boulder already does. Test that outcomes, stagger and phase events stop immediately. Checking the child count a few ticks later missed all three cases.

### 2. A jump at exactly 0.35 m still takes ring damage

`game/actors/enemies/shock_ring.gd:56–64`, `docs/contracts.md:156`. On flat ground with the ring at the origin, hold fighters 5 m away at the following foot heights until the ring passes.

| Height in metres | 0 | 0.34 | 0.35 | 0.36 | 0.50 |
| --- | --- | --- | --- | --- | --- |
| Damage | 14 | 14 | **14** | 0 | 0 |

The contract includes 0.35 m in the safe range. The ray can include its endpoint. Check the clearance against the hit position with a small numerical tolerance.

### 3. Vali can enter phase two or yield early

- `game/actors/enemies/boss_brain.gd:60–63`. Deal 189 damage at APPROACH. Health is 231/420, exactly 55%, yet phase 2 starts. The multiplied threshold rounds just above 231. Damage of 188.99 stays in phase 1. Use a strict comparison that handles the exact boundary.
- `game/actors/enemies/enemy_combatant.gd:17–27`. From full health, 369.595 damage leaves 50.405 HP. Vali becomes immune and emits the arrow and out_of_fight while still 0.005 above his 50.4 floor. The 0.01 allowance is too wide. A hit of 369.6 or 5,000 leaves 50.399999999999977, about 2.13 × 10⁻¹⁴ below the stored minimum. That last difference is rounding only. Enforce the stated minimum and test both sides of the boundary.

### 4. A boulder can switch to an ally it cannot hit

`game/actors/enemies/vikataksha_brain.gd:60–74` checks the player group at selection but reads the current target at release. `boulder.gd:32,57` uses world and player layers and accepts only the designated target.

Force `vikataksha_throw` with the boss at the origin, ring distance 8 and player at (0,0,−8). Once TELEGRAPH starts, add a vanara combatant at (0,0,−3) on layer 4, outside the player group. At STRIKE the rock targets that ally with mask 3. Neither fighter takes damage. Retain the intended player or revalidate the target at release. The existing test checks only attack selection.

## Integration findings

- **Watcher needs the world team's hall floor.** On real WorldTerrain there was no layer 1 hit between 10 m above and 30 m below (−30,−308,−130). The Watcher spawned at (−30,−308,−135) and fell to y = −321.02 in about a second. With a temporary 26 m radius floor in the specified hall he attacked, awarded one shard and advanced the quest to `ascetic`. The missing cave is a world integration blocker. Keep the floor out of enemy code.
- **Storm is already active.** `game/data/quests.json:87–90` requests storm for the host and general. Phase two requests storm again in `vikataksha_brain.gd:54–57`, which `game/world/moods.gd:156–158` ignores when already current. The thunder cue remains. If a visible weather change is required, coordinate it with the world and quest owners.
- **Single-blow phase skips are possible with synthetic damage.** From full health 369.6 makes Vali yield and 650 before armour defeats Vikataksha. From just above the phase boundaries the respective hits must exceed 180.6 and 325 before armour. Main has the combat core and camera, but no playable attack table or maximum power. A counter itself staggers and refunds stamina. It deals no damage. Check maximum charged damage when player code lands. Preserve Vali's immediate protection at 12%.
- **Keep the grab blockable.** A timed guard returned blocked, no damage and no pin. The combat contract allows blocking unparryable strikes. The general's helpers are also consistent with the encounter contract. They emitted two raider defeats, never paid extra shards, and did not hold up the general's clear.

## Coverage and limits

The full command was `python3 tools/run_tests.py --godot /tmp/godot48/Godot_v4.8-stable_linux.x86_64`. All ordinary-enemy, boss, combat, spawner, Places, quest, save, cinematic, UI and audio tests passed. The ordinary enemies' positive attack weights and radii up to 0.7 m preserve their original selection and 1.4 m spacing.

An additional 53 checks passed using real Save in an isolated test folder, Quests, Dialogue, Places, encounter data, spawner, terrain, Combatant and StrikeExecutor with a test fighter. Kneeling and restoring during roar, grab, leap, spreading ring, yielded state, helpers and boulder flight left no stale children or bar after cleanup. Retries began at phase 1 and full health. Vali emitted one arrow, Places requested the film, then out_of_fight fired once. Simulated film completion unlocked the clear and last dialogue with no ash, defeat or shard. A separate returned boulder starting from 55 HP dealt only 4.6, leaving Vali immune and yielded. The general advanced the quest to `peak` with one shard.

Automatic review rejected applying the author’s patch to the main checkout and adding a test fixture there. I ran the exact commit and separate temporary scripts. Compared with main `9611555`, the combat, spawner, Places, quest, save, encounter and terrain height data used here match. The newer rendering and UI changes were outside this run. No boss models, real player controller or arrow film were available for visual verification. No author files or shared branches were changed.
