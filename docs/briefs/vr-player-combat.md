# vr-player-combat

Hanuman moves like someone very strong and very light. Weight in the landings, no floatiness, no delay on input.

Files: `game/actors/player/`, `game/combat/`, `game/tests/test_player*.gd`, `game/tests/test_combat*.gd`.

## 1. Combat core (first, others wait for it)

`attack_def.gd`, `combatant.gd`, `strike_executor.gd`, exactly as in the contracts. `strike_window.gd` is already there from the framework; do not change its behaviour.

- Sweep a sphere of `radius` from the weapon's previous position to its present one each physics tick during the active phase (`PhysicsDirectSpaceState3D`, shape cast plus starting overlaps). The weapon position is `model.bone_position(&"hand_r")` pushed forward by `reach`. When the model has no skeleton, sweep an arc in front of the body.
- Test contacts before `advance()`. Leave out the attacker and team mates before claiming. A dodge, counter or block uses up that strike's contact too.
- Order when a hit arrives: ignored, dodged, parried, blocked, hit. A counter (guard pressed within 9 ticks before contact, from the front) staggers the attacker for 1.2 s and refunds stamina. A block costs stamina, a guard break staggers.
- One outcome per strike and target on `Events.combat_outcome`.
- Poise: light hits interrupt only when poise runs out. Heavy hits always push.
- `defeated()` fires once.

## 2. Player

`player.tscn` and `player.gd`, root `CharacterBody3D`, group `player`, layer 2, capsule 2.0 m high, 0.42 m radius, `CharacterModel` child. `setup(character: StringName)` switches between `hanuman` and `sugriva` (the duel in chapter 3).

- Walk 2.2, run 6.5, sprint 11 m/s (costs no stamina outside a fight). Quick acceleration, turning by `lerp_angle`, slopes up to 50 degrees, steps up to 0.4 m.
- Jump about 2.2 m. Coyote time 6 ticks, input buffer 8 ticks, better falling than rising gravity.
- **The great leap**: hold jump on the ground to charge up to 0.9 s, let go to leap along the camera's direction. Reach at full charge: level 1 about 18 m, level 2 about 30 m, level 3 about 55 m. `leap_level` is a property. Emits `player_leap_charge`. A tap is a normal jump.
- Climbing: while airborne or pushing against a body on layer 7, cling and move over the surface with the move keys, jump to push off, climb over the top edge. No stamina cost.
- Dodge: 0.42 s roll in the move direction, invulnerable on ticks 2 to 14, 18 stamina.
- Light chain of three (`attack_1..3`), heavy (hold for more), lunge towards the locked or nearest enemy within 4 m, input buffer 10 ticks, cancel into dodge during recovery only.
- `attack_heavy` in the air is a plunge with a ground shock (radius 4 m) once `leap_level` is 3. `attack_light` while sprinting is the shoulder charge once `can_charge` is true.
- Guard and counter as above. `focus`: hold 1.0 s, spends 1 of 3 prana to heal 45 %. Prana returns with landed hits. Only when `can_focus` is true.
- 100 health, 100 stamina, stamina returns after 0.8 s.
- Health at zero: kneel (`model.hold(&"down")`), `Events.player_kneeling`, after 2.5 s back at the last checkpoint with full health, `Events.player_restored`. Clear every buffered input, strike and lock.
- `teleport(position, yaw)`, `set_control(enabled)` for dialogue and cinematics, `snapshot()` and `restore()` for `leap_level`, `can_focus`, `can_charge`, `ember_shards`.
- Fell below `y = -120`: put back at the checkpoint without harm.
- Interact: `Area3D` finds the nearest node in group `interactable` on layer 5 with `interact_id`, `prompt` and `interact(player)`. Emits `interact_focus` and `interact_blur`.

## 3. Camera

`camera_rig.gd`: over the shoulder, 4.6 m behind, 1.7 m high, shape-cast against layer 1 so it never enters a wall, smooth return. Mouse and stick with the settings' sensitivity and invert. Lock-on keeps both fighters in view and switches with a flick. Field of view opens a little in sprint and leap (not with `reduced_motion`). Shake follows `Events.camera_shake` and the `camera_shake` setting. Works with physics interpolation, no jitter.

## Tests

Tick-exact window, one claim per target with two hurtboxes, dodge and counter boundaries just before, during and after, stamina spent once, no stuck input after a cancel, leap distance per level on a flat floor, kneel and restore leaves no stale state, same result at 30, 60 and 144 frames a second.
