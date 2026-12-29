# Boss recheck · 47aae89 including main 7a1cd5d

**Hold the merge.** Two failures remain. Both reproduce with the standard boss fixture. File references below are relative to `game/actors/enemies/`.

## 1. Vali can still take damage below 12%

`enemy_combatant.gd:6,19–26` compares damage with the available health plus 0.001. It caps damage only when this comparison succeeds. Smaller excess damage reaches Combatant and leaves Vali fighting below his minimum, in violation of `docs/contracts.md:157`.

Start a fresh Vali with a fighter 3 m in front. At APPROACH call the fixture’s `strike(player, vali, amount)` and advance 105 physics ticks. Each row starts at 420 HP.

| Damage | Result |
|---|---|
| 189 | 231 HP, phase 1 as required |
| 189.0005 | 230.9995 HP, still phase 1 because `boss_brain.gd:63` subtracts the same tolerance |
| 369.6005 | **50.3995 HP, still fighting**, spent and immune both false |
| 369.6, then 0.001 after the 105 ticks | 50.4 HP, then **50.399 HP with no yield** |

A synthetic stress test repeating 0.001 damage with zero poise damage until health reached zero produced a normal defeat, a shard and out_of_fight without vali_arrow. This tests the damage interface, not a claim about ordinary player damage. A single hit already demonstrates the fault.

Cap applied damage at the remaining health above the minimum independently of the yield decision. Distinguish numerical rounding from real damage. From the minimum, any positive hit that lands must trigger yield. Keep guarding, parries and zero damage harmless. Test a small positive excess both from full health and at the minimum.

## 2. Freeing a visible target breaks every subsequent senses update

`enemy_senses.gd:28–29,42` passes a freed object to the typed `standing(body: Node3D)` function. Godot rejects the argument before its validity check runs. The update exits before `_choose()`, leaving visible true with an invalid target. The unsafe call predates this change and blocks the lost-player case during throws.

In the boss fixture put Vikataksha at the origin, set `brain._called = true`, restrict attacks to `vikataksha_throw`, set `data.ring = 9` and put the fighter at (0, 0, −9). At TELEGRAPH confirm hold and visible. Call `player.queue_free()` and advance four ticks. Four script errors point to line 42 from `enemy.gd:246`. The same happened with the real general encounter and a closer ally. Check validity before passing the target to the typed function. Verify subsequent sensing works and no throw transfers to the ally. Watch the Godot log because these errors can leave the process exit code at zero.

## Throw behavior to clarify

- `vikataksha_brain.gd:66–79` checks player membership at release. With the real spawner, six ticks after TELEGRAPH I added a 20 × 4 × 1 wall 4 m ahead, or moved the player 60 m farther away. In both runs clear and visible were false at STRIKE, yet a rock launched toward the live player position via `boulder.gd:34`. No evidence of damage through walls. If loss of sight is meant to cancel a throw, require visibility at release. Dead targets and targets removed from the player group already cancel correctly.
- `vikataksha_brain.gd:13–35` refreshes hold only on tick. Defeat during TELEGRAPH left hold true three ticks later because `enemy.gd:238–241` skips that tick path. Kneel and restore also leave the old senses object held if retained for inspection, but destroy the actor. A fresh general starts unheld. Clear hold on defeat and exit for consistency. I saw no carryover into a new fight, so this is nonblocking.

## Checks that passed

- Eight existing Godot 4.8 scripts passed at fixed 60 fps. I ran the enemy reset, Vali, Vikataksha, Watcher, boss fights, spawner quests, states and director scripts. I reused the existing import and skipped the full suite.
- Real encounter spawner, Quests and test fighter on a flat floor. Both player_kneeling and player_restored immediately cancelled a pending grab, spreading ring and phase change. Controls without reset dealt 16 plus stagger, dealt 14 and started phase two respectively.
- Ring hits at 0, 0.30 and 0.34 m and misses at 0.346, 0.35 and 0.36 m match the requested tolerance.
- Vali fought at 50.405 and 50.4. Parried, blocked and zero-damage blows did not yield him. A subsequent 1-damage hit and duplicate finishing hit produced one vali_arrow then one out_of_fight, no defeat or shard. A returned boulder at 55 HP applied only 4.6 and yielded him.
- A nearer ally no longer steals the throw. Hold lasted through recovery and cleared on the next selection and after stagger.

No author files or shared branches changed. The cave floor and visual model checks were outside this recheck.
