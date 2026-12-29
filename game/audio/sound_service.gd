extends Node

const MOODS := preload("res://audio/moods.json")
const FADE_SECONDS := 2.5
const WARNING_DUCK_RANGE := 40.0
const WARNINGS := [&"raider_shout", &"brute_roar", &"wolf_growl", &"watcher_hum"]
const VOLUMES := {
	"volume_master": &"Master", "volume_music": &"Music", "volume_effects": &"Effects",
	"volume_ambience": &"Ambience", "volume_voice": &"Voice",
}

class Loop extends AudioStreamPlayer:
	var fade: Tween
	var target := 0.0

var _music: Dictionary[StringName, Loop] = {}
var _ambience: Dictionary[StringName, Loop] = {}
var _pool: Array[AudioStreamPlayer3D] = []
var _ui := AudioStreamPlayer.new()
var _variants: Dictionary[StringName, Array] = {}
var _missing: Dictionary[String, bool] = {}
var _warnings: Dictionary[AudioStreamPlayer3D, bool] = {}
var _duck: Tween
var _ambience_gain := 1.0


func _ready() -> void:
	for bus: StringName in [&"Master", &"Music", &"Effects", &"Ambience", &"Voice", &"Warnings"]:
		if AudioServer.get_bus_index(bus) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		if bus != &"Master":
			AudioServer.set_bus_send(AudioServer.get_bus_index(bus), &"Master")
	var limiter := AudioEffectHardLimiter.new()
	limiter.ceiling_db = -1.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index(&"Master"), limiter)
	for key: String in VOLUMES:
		_on_setting(key)
	Settings.changed.connect(_on_setting)
	for i in 24:
		var player := AudioStreamPlayer3D.new()
		player.max_db = 0.0
		add_child(player)
		player.finished.connect(_end_warning.bind(player))
		_pool.append(player)
	_ui.bus = &"Effects"
	_ui.process_mode = PROCESS_MODE_ALWAYS
	add_child(_ui)
	Events.sfx.connect(_play_effect)
	Events.music.connect(_play_music)
	Events.mood_requested.connect(_on_mood)


func _exit_tree() -> void:
	for player in get_children():
		player.stop()
	OS.delay_msec(100)  # the mixer lets go of stopped sounds on its own thread


func _on_setting(key: String) -> void:
	if not VOLUMES.has(key):
		return
	var volume := clampf(Settings.get_value(key), 0.0, 1.0)
	if key == "volume_ambience":
		volume *= _ambience_gain
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(VOLUMES[key]), volume)


func _load_stream(stem: String) -> AudioStream:
	for extension: String in [".ogg", ".wav"]:
		var path := stem + extension
		if ResourceLoader.exists(path):
			return load(path) as AudioStream
	return null


func _warn_once(stem: String) -> void:
	if not _missing.has(stem):
		_missing[stem] = true
		push_warning("Missing audio: %s" % stem)


func footstep(surface: StringName, position: Vector3, speed: float) -> void:
	if speed > 0.0:
		_play_effect(&"step_" + surface, position, remap(clampf(speed, 0, 10), 0, 10, 0.96, 1.06))


func _effect_clips(id: StringName) -> Array[AudioStream]:
	if not _variants.has(id):
		var stem := "res://audio/sfx/%s" % id
		var clips: Array[AudioStream] = []
		while true:
			var clip := _load_stream("%s_%d" % [stem, clips.size() + 1])
			if clip == null:
				break
			clips.append(clip)
		_variants[id] = clips
		if clips.is_empty():
			_warn_once(stem)
	return _variants[id]


func _play_effect(id: StringName, position: Vector3, pitch := 1.0) -> void:
	var is_ui := id.begins_with("ui_")
	if get_tree().paused and not is_ui:
		return
	var clips := _effect_clips(id)
	if clips.is_empty():
		return
	var clip: AudioStream = clips.pick_random()
	pitch *= randf_range(0.96, 1.04)
	if is_ui:
		_ui.stream = clip
		_ui.pitch_scale = pitch
		_ui.play()
		return

	# Oldest first, but prefer a free slot to interrupting a longer sound.
	var player := _pool[0]
	for candidate in _pool:
		if not candidate.playing:
			player = candidate
			break
	_pool.erase(player)
	_pool.append(player)
	_end_warning(player)
	player.stream = clip
	player.pitch_scale = pitch
	player.global_position = position
	player.bus = &"Effects"
	if id in WARNINGS:
		player.bus = &"Warnings"
		if _near_listener(position):
			_warnings[player] = true
			if _warnings.size() == 1:
				_fade_ambience_bus(0.35, 0.04)
	player.play()


func _near_listener(position: Vector3) -> bool:
	var listener: Node3D = get_viewport().get_audio_listener_3d()
	if listener == null:
		listener = get_viewport().get_camera_3d()
	return listener != null and listener.global_position.distance_to(position) <= WARNING_DUCK_RANGE


func _end_warning(player: AudioStreamPlayer3D) -> void:
	if _warnings.erase(player) and _warnings.is_empty():
		_fade_ambience_bus(1.0, 0.35)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED and not _warnings.is_empty():
		_fade_ambience_bus(1.0, 0.35)
	elif what == NOTIFICATION_UNPAUSED and not _warnings.is_empty():
		_fade_ambience_bus(0.35, 0.04)


func _fade_ambience_bus(gain: float, seconds: float) -> void:
	if _duck:
		_duck.kill()
	_duck = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_duck.tween_method(_set_gain, _ambience_gain, gain, seconds)


func _set_gain(value: float) -> void:
	_ambience_gain = value
	_on_setting("volume_ambience")


func _on_mood(id: StringName, _seconds: float) -> void:
	if not MOODS.data.has(id):
		return
	var mood: Dictionary = MOODS.data[id]
	_play_music(mood.music)
	var ids: Array[StringName] = []
	ids.assign(mood.ambience)
	set_ambience(ids)


func _play_music(id: StringName) -> void:
	var ids: Array[StringName] = []
	if not id.is_empty():
		ids.append(id)
	_crossfade(_music, &"Music", ids)


func set_ambience(ids: Array[StringName]) -> void:
	_crossfade(_ambience, &"Ambience", ids)


func _load_loop(stem: String) -> AudioStream:
	var stream := _load_stream(stem)
	if stream == null:
		_warn_once(stem)
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	elif stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		var frames := roundi(stream.get_length() * stream.mix_rate)
		if stream.format == AudioStreamWAV.FORMAT_IMA_ADPCM:
			# Godot counts the four-byte header per channel as eight samples.
			frames = stream.loop_end if stream.loop_end > 0 else frames - 8
		stream.loop_end = frames
	return stream


func _crossfade(active: Dictionary[StringName, Loop], bus: StringName, ids: Array[StringName]) -> void:
	var wanted: Array[StringName] = []
	for id in ids:
		if id in wanted:
			continue
		if not active.has(id):
			var stream := _load_loop("res://audio/%s/%s" % [bus.to_lower(), id])
			if stream == null:
				continue
			var player := Loop.new()
			player.process_mode = PROCESS_MODE_ALWAYS
			player.bus = bus
			player.stream = stream
			player.volume_linear = 0.0
			add_child(player)
			player.play()
			active[id] = player
		wanted.append(id)
	for id: StringName in active:
		var player := active[id]
		var target := 1.0 / wanted.size() if id in wanted else 0.0
		if is_equal_approx(target, player.target):
			continue
		# Reverse interrupted fades in place so shared layers stay in sync.
		if player.fade:
			player.fade.kill()
		player.target = target
		player.fade = player.create_tween()
		player.fade.tween_property(player, "volume_linear", target, FADE_SECONDS)
		if target == 0:
			player.fade.tween_callback(_retire.bind(active, id))


func _retire(active: Dictionary[StringName, Loop], id: StringName) -> void:
	active[id].queue_free()
	active.erase(id)
