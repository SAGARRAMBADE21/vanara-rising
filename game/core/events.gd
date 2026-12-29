extends Node
## The one place where the parts of the game talk to each other.
@warning_ignore_start("unused_signal")

# World
signal zone_entered(zone_id: StringName)
signal checkpoint_reached(id: StringName, position: Vector3)
signal mood_requested(mood_id: StringName, seconds: float)
signal marker_changed(position: Vector3, shown: bool)
signal story_event(id: StringName)
signal cinematic_requested(id: StringName)
signal cinematic_started(id: StringName)
signal cinematic_finished(id: StringName)

# Things in reach
signal interact_focus(id: StringName, prompt: String)
signal interact_blur(id: StringName)
signal interacted(id: StringName)
signal item_collected(item_id: StringName, amount: int)

# Fights
signal encounter_started(id: StringName)
signal encounter_cleared(id: StringName)
signal actor_defeated(kind: StringName, encounter_id: StringName)
signal combat_outcome(outcome: Dictionary)
signal telegraph(actor: Node3D, seconds: float, heavy: bool)
signal boss_shown(id: StringName, title: String)
signal boss_health(now: float, most: float)
signal boss_phase(id: StringName, phase: int)
signal boss_hidden(id: StringName)

# Player
signal player_health(now: float, most: float)
signal player_stamina(now: float, most: float)
signal player_prana(now: float, most: float)
signal player_leap_charge(amount: float)
signal player_kneeling()
signal player_restored(checkpoint_id: StringName)
signal lock_changed(target: Node3D)
signal camera_shake(strength: float)

# Story
signal dialogue_requested(id: StringName)
signal dialogue_finished(id: StringName)
signal quest_step_changed(chapter_id: StringName, step_id: StringName, text: String)
signal chapter_started(chapter_id: StringName, title: String)
signal chapter_completed(chapter_id: StringName)
signal game_completed()
signal flag_recorded(key: String)
signal toast(text: String)

# Sound
signal sfx(id: StringName, position: Vector3)
signal music(id: StringName)
