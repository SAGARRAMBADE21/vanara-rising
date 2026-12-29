extends SceneTree

const EFFECTS := [
	"step_grass", "step_rock", "step_water", "step_snow", "step_wood", "swing_light",
	"swing_heavy", "hit_flesh", "hit_armor", "block", "parry", "gada_slam", "leap_charge",
	"leap", "land_soft", "land_hard", "dodge", "ember_burst", "raider_shout", "brute_roar",
	"wolf_growl", "wolf_bite", "watcher_hum", "arrow", "conch", "bell", "fire_crackle",
	"thunder", "ui_move", "ui_accept", "ui_back", "pickup", "heal", "boulder",
]

var checks := 0
var failures := 0
var sound: Node
var events: Node
var settings: Node
var fixtures: Array[AudioStream] = []


func _initialize() -> void:
	await process_frame
	sound = root.get_node("Sound")
	events = root.get_node("Events")
	settings = root.get_node("Settings")
	_test_buses()
	_test_real_effects()
	_test_effects()
	await _test_warnings()
	_test_moods()
	_test_fades()
	_test_missing()
	await _drain_audio()
	if failures == 0:
		print("OK audio_service ", checks)
	quit(0 if failures == 0 else 1)


func _drain_audio() -> void:
	# The mixer releases stopped playbacks asynchronously, independently of game time.
	var pending := fixtures.map(func(clip: AudioStream) -> WeakRef: return weakref(clip))
	for player in sound.get_children():
		player.stop()
		player.queue_free()
	sound._variants.clear()
	fixtures.clear()
	var deadline := Time.get_ticks_msec() + 5000
	while pending.any(func(ref: WeakRef) -> bool: return ref.get_ref() != null):
		if Time.get_ticks_msec() >= deadline:
			for ref: WeakRef in pending:
				if ref.get_ref() != null:
					_check(false, "audio fixture still retained: " + ref.get_ref().resource_path)
			return
		await process_frame


func _check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", message)


# Register short clips only in this process, even when the real assets are absent.
func _clip(path: String) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.mix_rate = 8000
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	var samples := PackedByteArray()
	samples.resize(16000)
	wav.data = samples
	wav.take_over_path("res://audio/" + path)
	fixtures.append(wav)
	return wav


func _volume(bus: StringName) -> float:
	return AudioServer.get_bus_volume_linear(AudioServer.get_bus_index(bus))


func _set_volume(key: String, volume: float) -> void:
	# Exercise Settings.changed without persisting anything to user://.
	settings._values[key] = volume
	settings.changed.emit(key)


func _test_buses() -> void:
	var master := AudioServer.get_bus_index(&"Master")
	var limiter := AudioServer.get_bus_effect(master, 0) as AudioEffectHardLimiter
	_check(limiter != null and limiter.ceiling_db < 0.0, "Master peak protection")
	for bus: String in ["Master", "Music", "Effects", "Ambience", "Voice", "Warnings"]:
		var index := AudioServer.get_bus_index(bus)
		_check(index >= 0, "created " + bus)
		if bus != "Master":
			_check(AudioServer.get_bus_send(index) == &"Master", "send " + bus)
		if bus == "Warnings":
			_check(is_equal_approx(_volume(bus), 1.0), "warnings follow only Master")
			continue
		var key := "volume_" + bus.to_lower()
		var initial: float = settings.get_value(key)
		_check(is_equal_approx(_volume(bus), initial), "initial " + key)
		_set_volume(key, 0)
		_check(is_zero_approx(_volume(bus)), "mute " + bus)
		_set_volume(key, 0.42)
		_check(is_equal_approx(_volume(bus), 0.42), "update " + bus)
		_set_volume(key, initial)


func _test_real_effects() -> void:
	for id: String in EFFECTS:
		var clips: Array[AudioStream] = sound._effect_clips(id)
		var single := id.begins_with("ui_") or id in ["pickup", "heal"]
		_check(clips.size() == (1 if single else 3), "real variants for " + id)
		for clip in clips:
			_check(clip is AudioStreamWAV and not clip.stereo and clip.mix_rate == 44100
				and clip.get_length() > 0 and clip.loop_mode == AudioStreamWAV.LOOP_DISABLED,
				"one-shot mono WAV " + clip.resource_path)
			fixtures.append(clip)


func _test_effects() -> void:
	var ogg := _clip("sfx/test_hit_1.ogg")
	_clip("sfx/test_hit_1.wav")
	var wav := _clip("sfx/test_hit_2.wav")
	var pos := Vector3(2, 3, 4)
	var pool: Array = sound._pool
	_check(pool.size() == 24, "pool size")
	for i in 24:
		events.sfx.emit(&"test_hit", pos)
		var player: AudioStreamPlayer3D = pool.back()
		_check(player.playing and player.global_position == pos, "positional playback")
		_check(player.bus == &"Effects" and player.stream in [ogg, wav] and player.max_db <= 0, "effect routing and gain")
		_check(player.pitch_scale >= 0.959 and player.pitch_scale <= 1.041, "pitch range")
	_check(sound._variants[&"test_hit"] == [ogg, wav], "Ogg first, then WAV, per variant")
	var oldest: AudioStreamPlayer3D = pool.front()
	var step := _clip("sfx/step_test_1.wav")
	sound.footstep(&"test", pos, 8.0)
	_check(pool.size() == 24 and pool.back() == oldest and oldest.stream == step, "recycle for step")
	var ui := _clip("sfx/ui_test_1.wav")
	paused = true
	_check(not oldest.can_process(), "world effects pause")
	events.sfx.emit(&"ui_test", pos)
	_check(sound._ui.playing and sound._ui.stream == ui and sound._ui.can_process(), "paused UI")
	_check(pool.back() == oldest and sound._ui.bus == &"Effects", "UI bypasses pool")
	events.sfx.emit(&"gada_slam", pos)
	paused = false
	_check(pool.back() == oldest and oldest.stream == step, "drop world effects sent during pause")
	for player: AudioStreamPlayer3D in pool:
		player.stop()


func _test_warnings() -> void:
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.make_current()
	var initial: float = settings.get_value("volume_ambience")
	_set_volume("volume_ambience", 0.8)
	events.sfx.emit(&"wolf_growl", Vector3(0, 0, -300))
	_check(sound._pool.back().bus == &"Warnings" and sound._warnings.is_empty(), "no distant duck")
	var voices: Array[AudioStreamPlayer3D] = []
	for id: StringName in [&"raider_shout", &"brute_roar", &"wolf_growl", &"watcher_hum"]:
		events.sfx.emit(id, Vector3.ZERO)
		voices.append(sound._pool.back())
		_check(voices.back().bus == &"Warnings", "warning " + id)
	sound._duck.custom_step(0.1)
	_check(_volume(&"Ambience") < 0.4, "ambience ducks")
	_set_volume("volume_ambience", 0.5)
	for i in 3:
		voices[i].stop()
		voices[i].finished.emit()
	_check(_volume(&"Ambience") < 0.25 and not sound._duck.is_running(), "overlapping warnings")
	for i in 24:
		events.sfx.emit(&"test_hit", Vector3.ZERO)
	sound._duck.custom_step(0.5)
	_check(is_equal_approx(_volume(&"Ambience"), 0.5), "restore latest setting after pool steal")
	_check(voices.back().bus == &"Effects", "reset bus on reuse")
	events.sfx.emit(&"wolf_growl", Vector3.ZERO)
	sound._duck.custom_step(0.1)
	var wolf: AudioStreamPlayer3D = sound._pool.back()
	paused = true
	var deadline := Time.get_ticks_msec() + 5000
	while sound._duck.is_running() and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(is_equal_approx(_volume(&"Ambience"), 0.5), "recover ambience while warning is paused")
	paused = false
	sound._duck.custom_step(0.1)
	_check(_volume(&"Ambience") < 0.25, "duck while warning resumes")
	wolf.stop()
	wolf.finished.emit()
	sound._duck.custom_step(0.5)
	_check(is_equal_approx(_volume(&"Ambience"), 0.5), "release when warning finishes")
	_set_volume("volume_ambience", initial)
	camera.queue_free()


func _test_moods() -> void:
	var names := "dawn forest night_city monsoon snow bear_grove cliffs muster cave golden ashoka storm clouds"
	var music := "dawn forest night_city muster cave ashoka flight".split(" ")
	var ambience := "river waterfall forest night_city rain snow_wind cave ocean storm high_wind".split(" ")
	var moods: Dictionary = sound.MOODS.data
	_check(moods.size() == 13, "mood count")
	for id in names.split(" "):
		_check(moods.has(id) and moods[id].music in music, "music for " + id)
		_check(not moods[id].ambience.is_empty(), "ambience for " + id)
		for layer: String in moods[id].ambience:
			_check(layer in ambience, "ambience name " + layer)
	_check(moods.clouds.music == "flight", "clouds uses flight")


func _test_fades() -> void:
	var vorbis := AudioStreamOggVorbis.new()
	vorbis.take_over_path("res://audio/music/test_loop.ogg")
	_clip("music/test_loop.wav")
	_check(sound._load_loop("res://audio/music/test_loop") == vorbis and vorbis.loop, "Vorbis loop")
	var ima := _clip("music/test_ima.wav")
	ima.format = AudioStreamWAV.FORMAT_IMA_ADPCM
	_check(sound._load_loop("res://audio/music/test_ima").loop_end == 31992, "IMA excludes header")
	# Override the preferred paths so local Ogg exports cannot replace the test clips.
	var dawn := _clip("music/dawn.ogg")
	var river := _clip("ambience/river.ogg")
	_clip("music/forest.ogg")
	_clip("ambience/forest.ogg")
	_clip("ambience/waterfall.ogg")
	_clip("music/duel.ogg")
	events.mood_requested.emit(&"dawn", 0.1)
	var music: Dictionary = sound._music
	var ambience: Dictionary = sound._ambience
	_check(music.dawn.bus == &"Music" and ambience.river.bus == &"Ambience", "loop buses")
	paused = true
	_check(music.dawn.can_process() and ambience.river.can_process(), "loops play in pause menu")
	for stream in [dawn, river]:
		_check(stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and stream.loop_end == 8000, "WAV loop")
	music.dawn.fade.custom_step(2.6)
	ambience.river.fade.custom_step(2.6)
	events.mood_requested.emit(&"forest", 8.0)
	_check(music.forest.can_process() and ambience.waterfall.can_process(), "paused mood change")
	paused = false
	for player in [music.dawn, music.forest, ambience.river, ambience.forest, ambience.waterfall]:
		player.fade.custom_step(1.25)
	_check(is_equal_approx(music.dawn.volume_linear, 0.5), "music fades out in 2.5 s")
	_check(is_equal_approx(music.forest.volume_linear, 0.5), "music fades in in 2.5 s")
	_check(is_equal_approx(ambience.river.volume_linear, 0.5), "ambience fades out")
	_check(is_equal_approx(ambience.waterfall.volume_linear, 0.25), "two layers share gain")
	var fading: Tween = music.dawn.fade
	var previous: AudioStreamPlayer = music.dawn
	events.mood_requested.emit(&"dawn", 1.0)
	_check(music.dawn == previous and not fading.is_valid(), "reverse without restart")
	_check(is_equal_approx(music.dawn.volume_linear, 0.5), "no jump on reversal")
	for player in music.values() + ambience.values():
		player.fade.custom_step(2.6)
	_check(music.size() == 1 and ambience.size() == 1, "retire faded loops")
	events.music.emit(&"duel")
	_check(music.has(&"duel") and ambience.river.target == 1.0, "explicit music keeps ambience")
	var empty: Array[StringName] = []
	sound.set_ambience(empty)
	ambience.river.fade.custom_step(2.6)
	_check(ambience.is_empty(), "empty ambience fades to silence")


func _test_missing() -> void:
	var river: Array[StringName] = [&"river"]
	sound.set_ambience(river)
	sound._ambience.river.fade.custom_step(2.6)
	var missing: Array[StringName] = [&"test_absent"]
	var last: AudioStreamPlayer3D = sound._pool.back()
	for i in 2:
		events.sfx.emit(&"test_absent", Vector3.ZERO)
		events.music.emit(&"test_absent")
		sound.set_ambience(missing)
	_check(sound._missing.size() == 3, "one warning per missing stem")
	_check(sound._pool.back() == last, "skip missing effect")
	for player in sound._music.values() + sound._ambience.values():
		player.fade.custom_step(2.6)
	_check(sound._music.is_empty() and sound._ambience.is_empty(), "fade out stale loops")
