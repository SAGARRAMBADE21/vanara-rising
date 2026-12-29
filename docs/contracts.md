# Contracts

Everyone who writes code or data for Vanara Rising works to this page. It says who owns which files and what each part promises to the others. If a contract has to change, change this page in the same commit and say so in `review/tasks.md`.

Engine: **Godot 4.8 stable**, typed GDScript, Forward+, built-in Jolt, 60 physics ticks per second. No add-ons.

## The player

You play Hanuman. One unit is one metre, `-Z` is forward, `+Y` is up. Hanuman stands 2.1 m tall.

Reverence is a rule of the design, not decoration. Hanuman, Rama, Lakshmana, Sita and the other figures of the Ramayana are never mocked, never killed by the player and never shown in gore. When Hanuman's health runs out he **kneels to gather his strength** and wakes at the last checkpoint. Nobody in the game says he died. Fallen rakshasas turn to ash and embers.

## Who owns which files

| Area | Files | Written by |
| --- | --- | --- |
| World, terrain, sky, water, effects, models, scenes, integration | `game/world/`, `game/effects/`, `game/models/`, `game/textures/`, `game/main.*`, `game/core/`, `game/actors/character_model.gd`, `art-source/blender/`, `art-source/textures/` | This computer |
| Player and combat | `game/actors/player/`, `game/combat/`, `game/tests/test_player*.gd`, `game/tests/test_combat*.gd` | swarmrun, project `vr-player-combat` |
| Interface | `game/ui/`, `game/tests/test_ui*.gd` | swarmrun, project `vr-interface` |
| Enemies and bosses | `game/actors/enemies/`, `game/data/enemies.json`, `game/tests/test_enemy*.gd` | guide, project `vr-enemies` |
| Quests, dialogue engine, saves | `game/quests/`, `game/save/`, `game/tests/test_quest*.gd`, `game/tests/test_save*.gd` | guide, project `vr-quests-saves` |
| Sound | `game/audio/`, `art-source/audio/`, `game/tests/test_audio*.gd` | guide, project `vr-sound` |
| Story, dialogue text, quest data, codex | `review/story.md`, `game/data/quests.json`, `game/data/dialogue/`, `game/data/codex.json`, `game/data/check_data.py` | my-first-space, project `vr-story` |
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
- `AttackDef` (`res://combat/attack_def.gd`, a `Resource`) is shared, never changed at run time. Fields: `id`, `windup`, `active`, `recovery` (in ticks), `damage`, `stamina`, `reach`, `radius`, `knockback`, `poise`, `heavy`, `parryable`, `anim`, `lunge`.
- `StrikeWindow` (`res://combat/strike_window.gd`) is the framework's template, half-open window with one claim per target.
- `StrikeExecutor` (`res://combat/strike_executor.gd`) is used by the player **and** by enemies: `start(def: AttackDef) -> bool`, `cancel()`, `tick()`, `busy() -> bool`, `phase() -> StringName` (`&"idle"`, `&"windup"`, `&"active"`, `&"recovery"`), signals `phase_changed(phase)` and `landed(outcome)`.
- `Combatant.receive(hit: Dictionary) -> StringName` answers `&"ignored"`, `&"dodged"`, `&"parried"`, `&"blocked"` or `&"hit"`, resolved in that order.
- `Combatant` signals: `health_changed(now, most)`, `stamina_changed(now, most)`, `staggered(seconds)`, `defeated()`.
- Every body in a fight joins the group `combatant`, and has `get_combatant() -> Combatant`.

First light strike: 12 ticks windup, 5 active, 16 recovery. Contact is eligible on ticks 12 to 16.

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

States: patrol, investigate, approach, circle, telegraph, strike, recover, staggered, defeated. `AttackDirector` (group coordinator) lets at most two enemies attack at once. Permission is given back on interruption, despawn, defeat and timeout.

`EncounterSpawner` (`res://actors/enemies/encounter_spawner.gd`) reads `game/data/encounters.json` (owned by this computer), starts an encounter when the player comes within `radius`, emits `encounter_started` and `encounter_cleared`, and never repeats an encounter whose flag `encounter/<id>` is recorded.

## Quests

`game/data/quests.json`:

```json
{ "version": 1, "chapters": [
  { "id": "ch1_river", "title": "The River at Dawn", "steps": [
    { "id": "pray", "text": "Offer water to the rising sun", "type": "interact", "target": "sun_offering", "count": 1,
      "marker": "sun_offering", "mood": "dawn", "start_dialogue": "ch1_wake", "end_dialogue": "", "flags": ["ch1/prayed"] } ] } ] }
```

Step types: `reach` (a zone or trigger id), `interact`, `collect`, `clear` (an encounter id), `talk` (a dialogue id), `event` (an id given to `Events.story_event`). `marker` is an id the world knows.

`Quests`: `start()`, `current() -> Dictionary`, `snapshot()`, `restore(value) -> bool`. Dialogue ids are the file's keys in `game/data/dialogue/<chapter_id>.json`:

```json
{ "ch1_wake": [ { "speaker": "hanuman", "text": "…", "mood": "calm" } ] }
```

Speakers: `hanuman rama lakshmana sugriva vali tara angada jambavan nala nila swayamprabha sampati sita rakshasi vikataksha matanga narrator`.

`Dialogue`: `play(id)`, `advance()`, `active() -> bool`, signals `line_shown(speaker, text, mood)`, `closed(id)`. The interface draws it.

## Saves

`Save` writes `user://saves/slot_<n>.json`: version, checkpoint id, chapter and step, progression and facts. It checks a full candidate before it replaces live state, writes to a temporary file first and keeps a backup. `Save.flags` is the framework's `world_flags` template. A test uses its own folder, never the player's.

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
