# Contracts

Everyone who writes code or data for Vanara Rising works to this page. It says who owns which files and what each part promises to the others. If a contract has to change, change this page in the same commit and say so in `review/tasks.md`.

Engine: **Godot 4.8 stable**, typed GDScript, Forward+, built-in Jolt, 60 physics ticks per second. No add-ons.

## The player

You play Hanuman. One unit is one metre, `-Z` is forward, `+Y` is up. Hanuman stands 2.1 m tall.

Reverence is a rule of the design, not decoration. Hanuman, Rama, Lakshmana, Sita and the other figures of the Ramayana are never mocked, never killed by the player and never shown in gore. When Hanuman's health runs out he **kneels to gather his strength** and wakes at the last checkpoint. Nobody in the game says he died. Fallen rakshasas turn to ash and embers.

## Who owns which files

| Area | Files | Written by |
| --- | --- | --- |
| World, terrain, sky, water, effects, models, scenes, integration | `game/world/`, `game/effects/`, `game/models/characters/`, `game/models/nature/`, `game/textures/`, `game/main.*`, `game/core/`, `game/actors/character_model.gd`, `art-source/blender/`, `art-source/textures/`, `art-source/scans/fetch.py` | This computer |
| Player and combat | `game/actors/player/`, `game/combat/`, `game/tests/test_player*.gd`, `game/tests/test_combat*.gd` | swarmrun, project `vr-player-combat` |
| Interface | `game/ui/`, `game/tests/test_ui*.gd` | swarmrun, project `vr-interface` |
| Enemies and bosses | `game/actors/enemies/`, `game/data/enemies.json`, `game/tests/test_enemy*.gd` | guide, project `vr-enemies` |
| Quests, dialogue engine, saves | `game/quests/`, `game/save/`, `game/tests/test_quest*.gd`, `game/tests/test_save*.gd` | guide, project `vr-quests-saves` |
| Sound | `game/audio/`, `art-source/audio/`, `game/tests/test_audio*.gd` | guide, project `vr-sound` |
| Story, dialogue text, quest data, codex | `review/story.md`, `game/data/quests.json`, `game/data/dialogue/`, `game/data/codex.json`, `game/data/check_data.py` | my-first-space, project `vr-story` |
| Places in the world: zones, things to use, items, checkpoints, people, fights' positions | `game/places/`, `game/data/places.json`, `game/data/encounters.json`, `game/tests/test_places*.gd` | swarmrun, project `vr-places` |
| The flight over the ocean | `game/flight/`, `game/tests/test_flight*.gd` | my-first-space, project `vr-flight` |
| Cinematics | `game/cinematics/`, `game/data/cinematics/`, `game/tests/test_cinematic*.gd` | my-first-space, project `vr-cinematics` |
| Allies, crowds and animals | `game/actors/allies/`, `game/actors/animals/`, `game/data/allies.json`, `game/data/animals.json`, `game/tests/test_ally*.gd`, `game/tests/test_animal*.gd` | my-first-space, project `vr-allies` |
| Buildings, ruins, props and weapons | `art-source/props/`, `game/models/props/`, `docs/props.md` | my-first-space, project `vr-buildings` |
| Rocks and cliffs from scans | `art-source/scans/rocks/`, `game/models/nature/rocks/`, `docs/rocks.md` | cliffassets, project `vr-rocks` |
| Undergrowth from scans | `art-source/scans/undergrowth/`, `game/models/nature/undergrowth/`, `docs/undergrowth.md` | cliffassets, project `vr-undergrowth` |
| Air: mist, wind, drifting things, shafts of light | `game/effects/air/`, `game/data/air.json`, `game/tests/test_air*.gd`, `game/tests/show_air.gd`, `docs/air.md` | aircliff, project `vr-air` |
| Climbing routes | `game/world/climb/`, `game/data/climb.json`, `art-source/world/climb_routes.py`, `game/tests/test_climb*.gd`, `docs/climb.md` | aircliff, project `vr-climb` |
| Whole-game playthrough by a robot, data cross-checks | `tools/playthrough/`, `game/tests/test_flow*.gd`, `review/test-report.md` | swarmrun, project `vr-playthrough` |
| Player guide and credits | `docs/guide.md`, `docs/credits.md`, `game/data/tips.json` | my-first-space, project `vr-guide` |

Do not edit a file you do not own. Need a change in one? Write it under "Requests" in `review/tasks.md`.

## Autoloads

`Events`, `Settings`, `Save`, `Quests`, `Dialogue`, `Sound`. Parts talk through signals on `Events` and never reach into each other's nodes. The full list of signals is in `game/core/events.gd`. The most used:

- `zone_entered(zone_id)`, `checkpoint_reached(id, position)`
- `interacted(id)`, `item_collected(item_id, amount)`
- `encounter_started(id)`, `encounter_cleared(id)`, `actor_defeated(kind, encounter_id)`
- `combat_outcome(outcome)`: a Dictionary with `attacker_id`, `target_id`, `strike`, `tick`, `position`, `surface`, `result`, `damage`, `heavy`
- `dialogue_requested(id)`, `dialogue_finished(id)`
- `quest_step_changed(chapter_id, step_id, text)`, `chapter_completed(chapter_id)`
- `flag_recorded(key)`, `mood_requested(mood_id, seconds)`, `toast(text)`
- `sfx(id, position)`, `music(id)`

`Settings.get_value(key)` gives `reduced_flash`, `reduced_motion`, `reduced_detail`, `camera_shake`, `captions`, `mouse_sensitivity`, `pad_sensitivity`, `invert_y`, `volume_master`, `volume_music`, `volume_effects`, `volume_ambience`, `volume_voice`, `quality`. It emits `Settings.changed(key)`. It also registers every input action and stores remaps.

## Input actions

`move_forward`, `move_back`, `move_left`, `move_right`, `look_left`, `look_right`, `look_up`, `look_down`, `jump` (hold to charge the great leap), `sprint`, `dodge`, `attack_light`, `attack_heavy`, `guard` (tap at the right moment to counter), `lock_on`, `interact`, `focus` (prana: heal), `journal`, `pause`. Read them only through InputMap.

## Characters on screen

Every actor shows its body through `CharacterModel` (`res://actors/character_model.gd`):

```gdscript
var model := CharacterModel.new()
model.setup(&"hanuman")               # loads res://models/characters/<id>.glb, or a stand-in when it is missing
add_child(model)
model.set_motion(speed_mps, grounded) # every physics tick: idle, walk, run, sprint, fall
model.act(&"attack_1", 0.55)          # plays an action stretched to exactly that many seconds
model.stop_act()
model.hold(&"guard")                  # loops until release(&"guard")
model.flash(Color.WHITE, 0.1)
model.bone_position(&"hand_r")        # world position, for weapon sweeps
```

Animation names in every humanoid: `idle walk run sprint jump fall land dodge attack_1 attack_2 attack_3 heavy guard parry hit down pray sit climb cheer roar talk`. A missing one falls back to the nearest.

Models never move the body. The controller owns all movement.

## Combat

- `Combatant` (`res://combat/combatant.gd`, a `Node` child of each `CharacterBody3D`) owns live health, stamina, poise, guard and invulnerability. Teams: `&"vanara"`, `&"rakshasa"`, `&"duel"`.
- `AttackDef` (`res://combat/attack_def.gd`, a `Resource`) is shared, never changed at run time. Fields: `id`, `windup`, `active`, `recovery` (in ticks), `damage`, `stamina`, `reach`, `radius`, `from_body`, `knockback`, `poise`, `heavy`, `parryable`, `anim`, `lunge`.
- `StrikeWindow` (`res://combat/strike_window.gd`) is the framework's template, half-open window with one claim per target.
- `StrikeExecutor` (`res://combat/strike_executor.gd`) is used by the player **and** by enemies: `start(def: AttackDef) -> bool`, `cancel()`, `tick()`, `busy() -> bool`, `phase() -> StringName` (`&"idle"`, `&"windup"`, `&"active"`, `&"recovery"`), signals `phase_changed(phase)` and `landed(outcome)`.
- `Combatant.receive(hit: Dictionary) -> StringName` answers `&"ignored"`, `&"dodged"`, `&"parried"`, `&"blocked"` or `&"hit"`, resolved in that order.
- `Combatant` signals: `health_changed(now, most)`, `stamina_changed(now, most)`, `staggered(seconds)`, `defeated()`.
- Every body in a fight joins the group `combatant`, and has `get_combatant() -> Combatant`.

First light strike: 12 ticks windup, 5 active, 16 recovery. Contact is eligible on ticks 12 to 16.

### Building a fighter

```gdscript
var combatant := Combatant.new()          # set team, max_health, max_stamina, max_poise, surface before adding it
add_child(combatant)                      # changed a maximum later? call combatant.revive()
var executor := StrikeExecutor.new()
add_child(executor)
executor.setup(self, combatant, model)    # body: CharacterBody3D, Combatant, CharacterModel
```

- Turn the **body** (`rotation.y`), not only the model: its `-Z` decides what is in front, for strikes, guard and counter.
- Every physics tick: read input or decide, move, then `executor.tick()`. The first call after `start()` is tick 0.
- `start()` plays `def.anim` and takes `def.stamina` once. It answers `false` while busy, staggered or defeated, or with too little stamina. `cancel()` also stops the animation. A stagger or a defeat ends the strike by itself, and the controller shows `hit` or `down`.
- `executor.power` (1.0) multiplies the damage: stronger gada, charged blow.
- `reach` goes from the hand to the middle of the striking sphere, `radius` is its size. `lunge` is in metres and `knockback` in metres per second. The controller applies both.
- A strike touches bodies and `Area3D` hurtboxes on layers 2, 3 and 4. A hurtbox is a child of its body. Keep other areas (sight, interact) off those layers. A ground shock is a strike with a wide `radius` and `from_body = true`: `reach` then goes from the middle of the body instead of the hand, so 0 puts the sphere right around it.

### Combatant

- `health`, `stamina`, `poise`: read them, change them through the methods.
- `heal(amount)`, `spend_stamina(amount) -> bool` (all or nothing), `stagger(seconds)`, `revive()` (full, clears every clock, also after a defeat).
- `set_guard(held)`: safe to call each tick, only the press opens the counter window. `is_guarding()`.
- `guard_next(held, age)`: for a guard that could not rise when its button went down `age` ticks ago, because of a strike for example. At the start of the next tick, before anyone acts, the rest of the counter window opens, and the guard is up if `held`. A press during a stagger opens no counter.
- `clear_windows()`: ends a dodge and a counter window at once, for a teleport or a cut.
- `start_dodge()`: starts the clock, tick 0 is this tick, invulnerable on ticks 2 to 14. The controller moves the body and pays the stamina.
- `immune = true`: every hit is `ignored` (cinematics, kneeling, a boss changing phase).
- `can_act()`, `is_staggered()`, `is_defeated()`.
- One more signal: `pushed(velocity)`, which the controller adds to its own movement.
- Counter: guard pressed 0 to 9 ticks before contact, also when it is already let go. The attacker is staggered for 1.2 s and the defender gets 20 stamina. A strike with `parryable = false` can still be blocked. Counter and block work 75 degrees to each side of the front.
- Block: costs as much stamina as the blow has damage, no health. Too little stamina breaks the guard: stagger 0.9 s, the result is still `blocked`.
- Poise: every hit takes `def.poise`. At zero the target is staggered for 0.5 s and pushed, and poise is full again. It also fills after 2 s without a hit. A blow that defeats follows the same rules, but gives `pushed` and then `defeated` instead of a stagger. A heavy hit always pushes, but it interrupts through poise like any other, so give heavy strikes a high `poise`.
- Press and contact in the same tick depend on who acts first. From one tick on the order of the actors in the tree does not matter.

### A hit and its outcome

`receive(hit)` takes `attacker: Combatant`, `strike: AttackDef`, `damage: float`, `position: Vector3`. The executor fills it. Something without an executor (a boulder) calls `receive` itself and emits `Events.combat_outcome` with the same keys. For armour or a limit to health, extend `Combatant`, change `hit["damage"]` in `receive` and return `super(hit)`.

`StrikeExecutor` emits `landed` and then `Events.combat_outcome`, once for each strike and target:

| Key | Value |
| --- | --- |
| `attacker_id`, `target_id` | `get_instance_id()` of the two bodies |
| `strike` | `AttackDef.id` |
| `tick` | tick of the strike at contact, 12 to 16 for the first light strike |
| `position` | point of contact in the world, on the body or hurtbox that was struck |
| `surface` | `Combatant.surface` of the target: `&"flesh"` or `&"armor"` |
| `result` | what `receive` answered. Show nothing for `ignored` |
| `damage` | damage of the blow, 0 unless the result is `hit` |
| `heavy` | `AttackDef.heavy` |

## The player's scene

`res://actors/player/player.tscn`, a `CharacterBody3D` (no `class_name`, find him through the group `player`) on layer 2 in the groups `player`, `combatant` and `saved`. The camera is its child `CameraRig`. He walks on layers 1 and 7, enemies on layer 3 stop him, allies do not. He climbs bodies on layer 7 only, and not through a layer 1 wall that stands more than 5 cm in front of one.

- `setup(character)`: `&"hanuman"` or `&"sugriva"`, with full health.
- `set_control(enabled)`: for dialogue and cinematics. Without control he is `immune`, and strike, roll, leap and plunge end at once: no blow lands any more, he moves no further sideways, falls straight down and the field of view goes back. On a wall he holds on, and a step over its top edge that has begun is finished.
- When control returns, or the game goes on after a pause, movement and sprint go on if their keys are still down. Every other button that is down at that moment, the lock-on button too, has to be let go and pressed again. A press after that moment counts at once.
- Counter: the 0 to 9 ticks count from the press of guard, also when the press came during his own strike. In the first tick after the strike the rest of them opens, whoever acts first. If guard is let go by then, there is a counter but no block.
- A press during a stagger opens no counter. Guard still held after a strike or a stagger comes up again and blocks, without a new counter.
- A strike turns to the locked enemy at any distance, without a lock to the nearest within 4 m. The lunge carries him about 2 m, so a locked enemy further away than 4 m draws the blow but is not reached.
- `teleport(position, yaw)`: position of the feet. Ends whatever he was doing, turns the camera and lets go of the lock. Until the first checkpoint the last teleport counts as one.
- `Events.checkpoint_reached` sets the place he returns to. `set_checkpoint(id, position, yaw)` does the same with a direction.
- `leap_level` (1 to 3), `can_focus`, `can_charge`, `ember_shards`: set them as the story goes on. `save_key()` is `"player"`; `snapshot()` and `restore(value) -> bool` carry these four.
- `Events.item_collected`: he counts `ember_shard` (2 % damage each, at most 40 %) and is healed by `lotus` (40) and `mango` (15). Nobody else needs to.
- At zero health: `player_kneeling`, 2.5 s later `player_restored(checkpoint_id)` with full health at the checkpoint.
- Back to the checkpoint without harm when he is below `y = -120` and also 100 m below the ground he last stood on or was teleported to, because the cave lies at -300. So teleport him into the cave, do not only set his position.
- Something to use is a node in the group `interactable` with a collider on layer 5, its own or a child's, and `interact_id`, `prompt`, `interact(player)`. He takes the nearest within about 2 m. The node itself emits `interacted`.

## Enemies

`res://actors/enemies/enemy.tscn`, root `CharacterBody3D` with script `enemy.gd`. Set `kind: StringName` and `encounter_id: StringName` before adding it. The kinds come from `game/data/enemies.json`:

| Kind | Who |
| --- | --- |
| `raider` | rakshasa with a great axe, slow windup |
| `spear` | rakshasa with a trident, long reach, keeps its distance |
| `brute` | horned rakshasa, armour, sweeping blows |
| `shade_wolf` | blue-grey wolf of the night, fast, hunts in packs |
| `watcher` | cave guardian with white eyes, a mini boss |
| `vali` | the duel, two phases, never killed by the player |
| `vikataksha` | tusked rakshasa general, an original character, last boss, two phases |

States: patrol, investigate, approach, circle, telegraph, strike, recover, staggered, defeated, and for bosses roar and yielded. `AttackDirector` (group coordinator) lets at most two enemies attack at once. Permission is given back on interruption, despawn, defeat and timeout.

Bosses (`watcher`, `vali`, `vikataksha`):

- `boss_shown(kind, title)` and `boss_health` when the boss enters the fight, `boss_hidden(kind)` when it falls, yields, gives up the chase or is taken out of the world. `boss_phase(kind, 2)` comes once, at the start of a 1.5 s roar in which the boss is `immune`.
- A ground shock is the strike `ground_shock`: a ring along the ground, not parryable, that misses whoever is 0.35 m or more in the air. Vikataksha's boulder is the strike `boulder` and can be countered back.
- Vali's health stops at 12 %. With the blow that would take him lower he leaves the group `combatant`, emits `story_event(&"vali_arrow")` and then `out_of_fight`, with no `actor_defeated` and no shard. He kneels there, in the group `hidden_in_cinematics`, until the duel is cleared and no dialogue is open.
- Vikataksha sends two raiders of his own encounter, which give no shard. They fall or leave with him.

`EncounterSpawner` (`res://actors/enemies/encounter_spawner.gd`) reads `game/data/encounters.json` (owned by `vr-places`). Within `radius`, a fight targeted by a `clear` step in `quests.json` starts only when `Quests.current()` is a `clear` step with that target. Patrols without a quest step start freely. The spawner emits `encounter_started` and `encounter_cleared` and never repeats a recorded `encounter/<id>`.

When Vali yields, the spawner waits for `cinematic_finished(&"vali_arrow")` before recording `encounter/vali_duel` or emitting `encounter_cleared(&"vali_duel")`. If the cinematic never starts, the duel clears after 30 physics ticks. Once it starts there is no timeout. Kneeling or restoring the player cancels the wait, including a restore in the same tick as a cinematic abort.

## Quests

`game/data/quests.json`:

```json
{ "version": 1, "chapters": [
  { "id": "ch1_river", "title": "The River at Dawn", "steps": [
    { "id": "pray", "text": "Offer water to the rising sun", "type": "interact", "target": "sun_offering", "count": 1,
      "marker": "sun_offering", "mood": "dawn", "start_dialogue": "ch1_wake", "end_dialogue": "", "flags": ["ch1/prayed"] } ] } ] }
```

Step types: `reach` (a zone or trigger id), `interact`, `collect`, `clear` (an encounter id), `talk` (a dialogue id), `event` (an id given to `Events.story_event`). `marker` is an id the world knows.

`Quests`: `start()`, `current() -> Dictionary`, `snapshot()`, `restore(value) -> bool`, `announce()`. Dialogue ids are the file's keys in `game/data/dialogue/<chapter_id>.json`:

```json
{ "ch1_wake": [ { "speaker": "hanuman", "text": "…", "mood": "calm" } ] }
```

Speakers: `hanuman rama lakshmana sugriva vali tara angada jambavan nala nila swayamprabha sampati sita rakshasi vikataksha matanga narrator`.

`Dialogue`: `play(id)`, `advance()`, `active() -> bool`, signals `line_shown(speaker, text, mood)`, `closed(id)`. The interface draws it.

A scene built after `Save.load_slot()` or `Save.new_game()` has missed what was announced before it was there. Once it is ready and listening, it calls `Quests.announce()`. That emits `mood_requested` and `quest_step_changed` for the current step again, and `line_shown` for the open dialogue line. It never moves the story on and never repeats `chapter_started`, `chapter_completed` or `game_completed`. Call it once for the whole scene, not from each part.

## The world as the others see it

`GameWorld` (`res://world/world.gd`) is a `Node3D` in the group `world`: `terrain.height_at(x, z) -> float`, `terrain.normal_at(x, z) -> Vector3`, `terrain.place(id) -> Vector3`, `terrain.info` (the content of `res://world/terrain/world.json`: named places as `[x, y, z]`, rivers, lakes, falls). The named places, trails and waters are drawn in `art-source/world/layout.py`. A test that needs only heights builds a `WorldTerrain` (`res://world/terrain.gd`, `build()`), which takes under a second.

Three parts lie outside the land:

- **The cave**, floor at about `y = -300`. Entry `(0, -300, 0)`, passage to `(0, -302, -40)`, lamp hall around `(10, -304, -75)` with a radius of 22, lamps at `(-6, -304, -70)`, `(24, -304, -66)`, `(12, -304, -94)`, the watcher's hall around `(-30, -308, -130)` with a radius of 26, the golden garden of Swayamprabha around `(-10, -306, -190)` with a radius of 24, the gate at `(10, -306, -212)`.
- **The ashoka garden**, open air, centre `(4000, 40, 0)`, radius 40. Seen in a vision only.
- **The flight**, from `(486, 420, 700)` south over the clouds to `z = 9000`.

Collision layers: 1 world, 2 player, 3 enemy, 4 ally, 5 interact, 6 trigger, 7 climb, 8 water.

## Places

`Places` (`res://places/places.gd`, `Node3D`) builds everything in `game/data/places.json`: `build(world: Node3D)`. It shows only what the present step needs, and it answers `marker_position(id: StringName) -> Vector3` for every marker in `quests.json`. It is the only part that turns the player's presence into `Events.zone_entered`, `interacted`, `item_collected`, `checkpoint_reached`, `dialogue_requested` and `cinematic_requested`.

`places.json` is a list. Every entry has `id`, `type`, `at` (`[x, z]` on the ground, `[x, y, z]` in the cave), `chapter` (`""` = any) and `steps` (`[]` = always): when it exists. `target` (default `id`) is what it is called in the quests, `marker` a list of further marker ids it answers. `yaw` is in degrees, 0 looks along `-Z`. `radius` is a sphere around `at`.

| Type | Fields |
| --- | --- |
| `zone` | `radius` |
| `interact` | `prompt`, `prop`, `hold` (seconds it takes), `anim`, `cinematic` (plays before it counts) |
| `talk` | `dialogue`, `people` [{`model`, `anim`, `yaw`, `offset` [x, z]}], `cinematic` (plays after the talk) |
| `collect` | `item`, `spots`, `radius`, `prop` (default: the item), `texts` (one line for each spot). The order of the spots never changes |
| `checkpoint` | `yaw`, `mood` (only in the first step of the chapter), `radius` (6) |
| `person` | `model`, `anim`, `yaw` |
| `cinematic` | `cinematic`, `radius`. For an `event` step without a marker it starts by itself, when no dialogue is open |
| `gate` | `prop`, `yaw`, `opens`: `{"step": id}` or `{"flag": key}` |
| `travel` | `prompt`, `to`, `yaw`, `mood`, `after` (a finished chapter) |

An `interact` works once. One that a quest step names, and a `talk`, only while that step is current. Facts in `Save.flags`: `place/<id>` for used things and opened gates, `place/<id>/<spot>` for items.

The file of a cinematic for an `event` step must name the step's target as its `event`. Shown without it, Places takes it for broken off (`abort()`) and plays it again. Without a file or a player of cinematics, Places tells the event itself, once.

## Cinematics

`Cinematics` (`res://cinematics/cinematics.gd`, `Node`) listens to `Events.cinematic_requested(id)`, plays `res://data/cinematics/<id>.json`, emits `cinematic_started(id)` and `cinematic_finished(id)`, and then `story_event(<event>)` when the file names one. While it plays, the player has no control (`set_control(false)`) and is `immune`. Ids: `opening`, `rama_test`, `vow`, `vali_arrow`, `army_rally`, `cave_out`, `vision_ashoka`, `wings`, `remember`, `leap`, `ending`.

- One plays at a time, later requests wait. A file that is missing or can't play gives a warning, starts and finishes at once, and its dialogues and story event, if the file can be read, still come once each, so the story is never blocked.
- The scene has its own figures. Everything in the groups `player`, `combatant` and `hidden_in_cinematics` is hidden while it plays and shown again afterwards, if it was shown before. Put people of a place and crowds into `hidden_in_cinematics`.
- Holding `interact` or `pause` for 0.8 s skips. A tap on `interact` still belongs to the dialogue. A tap on `pause` reaches the menu when the key is let go, so the menu must read `pause` in `_unhandled_input`, not by asking `Input`.
- A skip still gives the last `mood` and `music`, every `dialogue` not yet asked for, `cinematic_finished` and the story event, each once. Skipped sounds and effects stay silent.
- The last picture stays while a dialogue is open. After a skip the player gets control back when no dialogue is open or waiting any more.
- `abort()` ends it at once without a story event and drops what waits. Call it before a save is loaded. `player_restored` and removing the node do the same.
- `playing() -> StringName` is empty when nothing plays.

### The file

- Top level: `place` (a named place of the world) or `origin` `[x, y, z]`, `yaw` (default 0), `ground` (default true: `y` is the height above the terrain at that `x`, `z`; false: `y` is relative to the origin), optional `event`, and the lists `actors`, `shots`, `cues`, `events`.
- Positions are `[x, y, z]` in metres from the place, turned by its yaw. Every yaw is in degrees and relative to the yaw at the top. `-Z` is forward. Times are seconds from the start.
- `actors`: `id`, `model`, `at`, `yaw`, and `"prop": true` for a model from `res://models/props/`.
- `shots`, one after the other: `seconds`, `from` and `to` with `at`, `look`, `fov` each, `ease` (`linear`, `in`, `out`, `in_out`), `sway` 0 to 1. Both ends are placed in the world first and then blended, so the camera does not follow every bump. It never goes below the ground when `ground` is true.
- `cues`: `time`, `actor`, `do`, and

| `do` | Fields | What it does |
| --- | --- | --- |
| `act` | `anim`, `seconds` | plays an action once. A held pose comes back after it |
| `hold`, `release` | `anim` | keeps a pose until it is released. `hold` `down` sinks down and stays there |
| `move` | `to`, `seconds` | straight, at constant speed, feet on the ground. Walks or runs by its speed unless a pose is held. Does not turn the actor |
| `turn` | `yaw`, `seconds` | turns the shorter way |
| `look` | `at` or `target` (an actor), optional `seconds` (0.6) | turns the body there and keeps following until the next `turn` or `look` |
| `grow` | `to`, `seconds` | scales evenly from the feet. 0 makes the actor disappear |

- `seconds: 0` on `move`, `turn` and `grow` means at once. Equal times keep the order of the file.
- `events`: `time` and one or more of `sfx` (with `at`, else at the camera), `music` (`""` fades to silence), `mood` (with `seconds`), `shake`, `slow` (time scale, with `seconds` of real time), `effect` (with `at`, `to`, `seconds`), `dialogue`, `fade` (opacity 0 to 1, with `seconds`, `color` `#rrggbb`, else black).
- An effect is `res://cinematics/effects/<id>.gd`, a `Node3D` with `play(from: Vector3, to: Vector3, seconds: float)` in world positions. It is freed at the end and on a skip.
- `godot --headless --path game --script res://tests/test_cinematic_files.gd -- <id>` checks and plays one file.

## Flight

`Flight` (`res://flight/flight.gd`, `Node3D`): `begin(player: Node3D)` takes over the controls and the camera, `finished` is emitted at the end, together with `Events.story_event(&"flight_done")`.

## Allies and animals

`res://actors/allies/ally.tscn`: set `kind` (from `allies.json`) before adding. Team `vanara`, layer 4. `res://actors/animals/animal.tscn`: set `kind` (from `animals.json`). `Crowd` (`res://actors/allies/crowd.gd`): `fill(center, radius, count, kinds)` for hundreds of vanaras that only cheer, sit or run, without physics.

## Props

`res://models/props/<id>.glb`, listed with size, origin and collision in `docs/props.md`. Origin at the middle of the foot, `-Z` is the front. Materials by name: `stone`, `carved`, `gold`, `metal`, `wood`, `bark`, `cloth`, `bone`, `clay`, `leaf`, `glow`, `water`. The game puts its own shaders on these names.

## Saves

`Save` writes `user://saves/slot_<n>.json`: version, checkpoint id, chapter and step, progression and facts. It checks a full candidate before it replaces live state, writes to a temporary file first and keeps a backup. `Save.flags` is the framework's `world_flags` template. A test uses its own folder, never the player's.

The game rebuilds the world on every load and new game. Call `new_game()` or `load_slot()` before building the new world. Every `saved` node in the tree at that moment, the player included, belongs to the old world and must be freed. None is kept.

Each placed pickup needs a stable, unique flag key. On collection the world calls `Save.flags.record(key)` before emitting `item_collected` or freeing the pickup. When the pickup appears, the world checks `Save.flags.contains(key)` and skips it if already collected.

The game has one journey, in slot 0. Automatic saves always go there, so the title screen offers one Continue and no other slots.

`load_slot()` can return `false` even when `has_save()` is `true`, for example when a save names a step this version does not know. The title screen must handle that: stay open and say that the journey could not be loaded.

## Tests

`game/tests/test_<area>_<topic>.gd` extends `SceneTree`, prints `OK <name> <checks>` and quits with 0, or prints `FAIL` lines and quits with 1. Run one with:

```
godot --headless --path game --script res://tests/test_combat_window.gd
```

`python tools/run_tests.py --godot <path>` runs them all. A test passes only with the `OK` line, exit code 0 and no `ERROR:` or `SCRIPT ERROR` in the output.

## Git

- Branch from `main`, small commits, plain messages. Merge to `main` only when your tests pass.
- Before a push: `git pull --rebase origin main`. Never force-push `main`.
- Never commit a key, a token, a password, an email address or anything from `.xo/`, `.claude/` or `.codex/`.
- Commit as `SAGARRAMBADE21 <241298048+SAGARRAMBADE21@users.noreply.github.com>`.
