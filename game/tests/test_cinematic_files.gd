extends SceneTree
## Every file of res://data/cinematics/: is it valid, does it play to its end, does it skip at every shot.
## Name files after "--" to look at those only: ... --script res://tests/test_cinematic_files.gd -- vow

const DIR := "res://data/cinematics/"
const IDS: Array[String] = ["opening", "rama_test", "vow", "vali_arrow", "army_rally", "cave_out", "vision_ashoka", "wings", "remember", "leap", "ending"]
const ANIMATIONS: Array[String] = ["idle", "walk", "run", "sprint", "jump", "fall", "land", "dodge", "attack_1", "attack_2", "attack_3", "heavy", "guard", "parry",
	"hit", "down", "pray", "sit", "climb", "cheer", "roar", "talk"]
## The sounds of docs/briefs/vr-sound.md. The files themselves may be absent.
const SOUNDS: Array[String] = ["step_grass", "step_rock", "step_water", "step_snow", "step_wood", "swing_light", "swing_heavy", "hit_flesh", "hit_armor", "block", "parry",
	"gada_slam", "leap_charge", "leap", "land_soft", "land_hard", "dodge", "ember_burst", "raider_shout", "brute_roar", "wolf_growl", "wolf_bite", "watcher_hum",
	"arrow", "conch", "bell", "fire_crackle", "thunder", "pickup", "heal", "boulder"]
const MUSIC: Array[String] = ["dawn", "forest", "night_city", "duel", "muster", "cave", "ashoka", "battle", "flight", "title"]
const DATA_KEYS: Array[String] = ["place", "origin", "yaw", "ground", "event", "actors", "shots", "cues", "events"]
const SHOT_KEYS: Array[String] = ["seconds", "from", "to", "ease", "sway"]
const VIEW_KEYS: Array[String] = ["at", "look", "fov"]
const ACTOR_KEYS: Array[String] = ["id", "model", "at", "yaw", "prop"]
const EVENT_KEYS: Array[String] = ["time", "seconds", "sfx", "at", "music", "mood", "shake", "slow", "effect", "to", "dialogue", "fade", "color"]
const TIMED: Array[String] = ["mood", "slow", "effect", "fade"]
## do -> [needed, allowed besides]
const CUES := {
	"act": [["anim", "seconds"], []], "hold": [["anim"], []], "release": [["anim"], []],
	"move": [["to", "seconds"], []], "turn": [["yaw", "seconds"], []], "grow": [["to", "seconds"], []],
	"look": [[], ["at", "target", "seconds"]],
}
const CHILD := """
extends "res://cinematics/cinematics.gd"
func _dialogue_open() -> bool:
	return false
"""


class World extends Node3D:
	var terrain: Node3D


var checks := 0
var failed := 0
var missing := {}
var where := ""
var world := World.new()
var view := Camera3D.new()
var dialogues := {}
var moods: Dictionary
var movie: Variant
var log_: Array[String] = []


func _initialize() -> void:
	await process_frame
	# The real heights and places, without the meshes, textures and collision that build() makes.
	var terrain: Node3D = load("res://world/terrain.gd").new()
	terrain.info = _json("res://world/terrain/world.json")
	terrain.heights = FileAccess.get_file_as_bytes("res://world/terrain/height.bin.gz").decompress(
		terrain.samples * terrain.samples * 4, FileAccess.COMPRESSION_GZIP).to_float32_array()
	world.terrain = terrain
	world.add_child(terrain)
	world.add_to_group(&"world")
	root.add_child(world)
	root.add_child(view)
	view.make_current()
	for file in DirAccess.get_files_at("res://data/dialogue/"):
		dialogues.merge(_json("res://data/dialogue/" + file))
	moods = _json("res://audio/moods.json")
	var script := GDScript.new()
	script.source_code = CHILD
	script.reload()
	movie = script.new()
	movie.set_process(false)
	root.add_child(movie)
	var events := root.get_node("Events")
	events.cinematic_finished.connect(func(id: StringName) -> void: log_.append("end " + id))
	events.story_event.connect(func(id: StringName) -> void: log_.append("story " + id))

	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = PackedStringArray(IDS)
		for file in DirAccess.get_files_at(DIR) if DirAccess.dir_exists_absolute(DIR) else PackedStringArray():
			if file.ends_with(".json"):
				_check(file.get_basename() in IDS, "%s is not a cinematic of the contract" % file)
	for id in ids:
		where = id
		if not FileAccess.file_exists(DIR + id + ".json"):
			missing["cinematic " + id] = true
			continue
		var data: Variant = _json(DIR + id + ".json")
		_check(data is Dictionary, "is not a JSON object")
		var before := failed
		if data is Dictionary:
			_validate(data)
		if failed == before and data is Dictionary:
			_play(StringName(id), data)
		await process_frame
	for thing: String in missing:
		print("not delivered yet: ", thing)
	if failed == 0:
		print("OK cinematic_files ", checks)
	quit(1 if failed else 0)


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL %s: %s" % [where, label])
	return ok


func _known(entry: Dictionary, keys: Array, label: String) -> void:
	for key: String in entry:
		_check(key in keys, "%s has an unknown field '%s'" % [label, key])


func _has(entry: Dictionary, keys: Array, label: String) -> bool:
	var ok := true
	for key: String in keys:
		ok = _check(entry.has(key), "%s has no '%s'" % [label, key]) and ok
	return ok


func _point(value: Variant, label: String) -> void:
	var good: bool = value is Array and value.size() == 3
	if good:
		for part: Variant in value:
			good = good and part is float
	_check(good, label + " is not [x, y, z]")


func _number(entry: Dictionary, key: String, low: float, high: float, label: String) -> void:
	if entry.has(key):
		_check(entry[key] is float and entry[key] >= low and entry[key] <= high, "%s: '%s' must be a number from %s to %s" % [label, key, low, high])


func _delivered(path: String, thing: String) -> void:
	if not ResourceLoader.exists(path):
		missing[thing] = true


func _validate(data: Dictionary) -> void:
	_known(data, DATA_KEYS, "the file")
	if not _has(data, ["actors", "shots", "cues", "events"], "the file"):
		return
	_check(data.has("place") != data.has("origin"), "needs a place or an origin, not both")
	if data.has("place"):
		_check(world.terrain.info.places.has(data.place), "unknown place '%s'" % data.place)
	if data.has("origin"):
		_point(data.origin, "origin")
	_number(data, "yaw", -360, 360, "the file")

	var length := 0.0
	_check(not data.shots.is_empty(), "no shots")
	for i: int in data.shots.size():
		var shot: Dictionary = data.shots[i]
		var label := "shot %d" % i
		_known(shot, SHOT_KEYS, label)
		if not _has(shot, ["seconds", "from", "to"], label):
			continue
		_number(shot, "seconds", 0.1, 60, label)
		_number(shot, "sway", 0, 1, label)
		_check(shot.get("ease", "linear") in ["linear", "in", "out", "in_out"], label + ": unknown ease")
		length += float(shot.seconds)
		for end: String in ["from", "to"]:
			_known(shot[end], VIEW_KEYS, label + " " + end)
			if _has(shot[end], VIEW_KEYS, label + " " + end):
				_point(shot[end].at, "%s %s at" % [label, end])
				_point(shot[end].look, "%s %s look" % [label, end])
				_check(shot[end].at != shot[end].look, "%s %s looks at itself" % [label, end])
				_number(shot[end], "fov", 5, 120, label)

	var actors: Array[String] = []
	for actor: Dictionary in data.actors:
		var label := "actor %s" % actor.get("id", "?")
		_known(actor, ACTOR_KEYS, label)
		if not _has(actor, ["id", "model", "at", "yaw"], label):
			continue
		_check(actor.id not in actors, label + " is there twice")
		actors.append(actor.id)
		_point(actor.at, label + " at")
		_number(actor, "yaw", -360, 360, label)
		var kind := "props" if actor.get("prop", false) else "characters"
		_delivered("res://models/%s/%s.glb" % [kind, actor.model], "%s/%s.glb" % [kind, actor.model])

	var held := {}
	for cue: Dictionary in load("res://cinematics/stage.gd").in_order(data.cues):
		var label := "cue at %s" % cue.get("time")
		if not _has(cue, ["time", "actor", "do"], label) or not _check(CUES.has(cue.do), "%s: unknown '%s'" % [label, cue.do]):
			continue
		_number(cue, "time", 0, length, label)
		_check(cue.actor in actors, "%s: unknown actor '%s'" % [label, cue.actor])
		_known(cue, ["time", "actor", "do"] + CUES[cue.do][0] + CUES[cue.do][1], label)
		if not _has(cue, CUES[cue.do][0], label):
			continue
		_number(cue, "seconds", 0, 60, label)
		if cue.has("anim"):
			_check(cue.anim in ANIMATIONS, "%s: unknown animation '%s'" % [label, cue.anim])
		match cue.do:
			"move": _point(cue.to, label + " to")
			"grow": _number(cue, "to", 0, 50, label)
			"turn": _number(cue, "yaw", -360, 360, label)
			"hold": held[cue.actor] = cue.anim
			"release": _check(held.get(cue.actor) == cue.anim, "%s: '%s' is not held" % [label, cue.anim])
			"look":
				_check(cue.has("at") != cue.has("target"), label + ": look needs an at or a target")
				if cue.has("at"):
					_point(cue.at, label + " at")
				if cue.has("target"):
					_check(cue.target in actors and cue.target != cue.actor, "%s: unknown target '%s'" % [label, cue.target])

	for event: Dictionary in data.events:
		var label := "event at %s" % event.get("time")
		_known(event, EVENT_KEYS, label)
		if not _has(event, ["time"], label):
			continue
		_number(event, "time", 0, length, label)
		_number(event, "seconds", 0, 60, label)
		_check(EVENT_KEYS.any(func(key: String) -> bool: return key not in ["time", "seconds", "at", "to", "color"] and event.has(key)), label + " does nothing")
		for key in TIMED:
			if event.has(key):
				_has(event, ["seconds"], label)
		for key: String in ["at", "to"]:
			if event.has(key):
				_point(event[key], "%s %s" % [label, key])
		_number(event, "shake", 0, 1, label)
		_number(event, "slow", 0.05, 2, label)
		_number(event, "fade", 0, 1, label)
		if event.has("color"):
			_check(Color.html_is_valid(event.color), label + ": color is not #rrggbb")
		if event.has("sfx"):
			_check(event.sfx in SOUNDS or ResourceLoader.exists("res://audio/sfx/%s_1.wav" % event.sfx), "%s: unknown sound '%s'" % [label, event.sfx])
		if event.has("music"):
			_check(event.music in MUSIC or event.music == "", "%s: unknown music '%s'" % [label, event.music])
			if event.music != "" and not ResourceLoader.exists("res://audio/music/%s.wav" % event.music):
				_delivered("res://audio/music/%s.ogg" % event.music, "music " + event.music)
		if event.has("mood"):
			_check(moods.has(event.mood), "%s: unknown mood '%s'" % [label, event.mood])
		if event.has("dialogue"):
			_check(dialogues.has(event.dialogue), "%s: unknown dialogue '%s'" % [label, event.dialogue])
		if event.has("effect"):
			_has(event, ["at"], label)
			var path := "res://cinematics/effects/%s.gd" % event.effect
			if _check(ResourceLoader.exists(path), "%s: unknown effect '%s'" % [label, event.effect]):
				var node: Node = load(path).new()
				_check(node is Node3D and node.has_method(&"play"), "effect %s needs play(from, to, seconds)" % event.effect)
				node.free()


func _play(id: StringName, data: Dictionary) -> void:
	var slowed := 0.0
	for event: Dictionary in data.events:
		if event.has("slow"):
			slowed += event.seconds * (1.0 - event.slow)
	for rate: int in [30, 60, 144]:
		log_.clear()
		movie.begin(id, data)
		var length: float = movie._stage.length + slowed
		var real := 0.0
		while movie.playing() != &"" and real < length + 5.0:
			movie.step(1.0 / rate)
			real += 1.0 / rate
		_check(absf(real - length) < 0.25, "%d fps: lasts %.2f s, not %.2f" % [rate, real, length])
		_left(data, "%d fps" % rate)
	var start := 0.0
	for i: int in data.shots.size():
		log_.clear()
		movie.begin(id, data)
		while movie._time < start + float(data.shots[i].seconds) * 0.5:
			movie.step(0.1)
		movie.skip()
		movie.skip()
		_left(data, "skipped in shot %d" % i)
		start += float(data.shots[i].seconds)


func _left(data: Dictionary, label: String) -> void:
	_check(movie.playing() == &"" and log_.size() == (2 if data.has("event") else 1) and log_[0] == "end " + where, "%s: ends once: %s" % [label, log_])
	if data.has("event"):
		_check(log_.count("story " + String(data.event)) == 1, "%s: event once" % label)
	_check(view.current and Engine.time_scale == 1.0, label + ": camera and time scale")
	_check(movie._stage == null and movie._hidden.is_empty(), label + ": nobody left")
