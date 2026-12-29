class_name Places
extends Node3D
## Puts the quests into the land, from res://data/places.json. The only part that turns the player's
## presence into zones, checkpoints, used things, items, dialogue and cinematics.
##
## Angles in the file are degrees, 0 looks along -Z. `radius` is a sphere around `at`.
## Facts in Save.flags: `place/<id>` for used things and opened gates, `place/<id>/<spot>` for items.

const Interactable := preload("res://places/interactable.gd")
const Look := preload("res://places/place_look.gd")
const PLACES := "res://data/places.json"
const ENCOUNTERS := "res://data/encounters.json"
const QUESTS := "res://data/quests.json"
const CHECKPOINT_RADIUS := 6.0
const FADE := 0.6
const FILM_DELAY := 15    # ticks without dialogue before a cinematic
const FILM_TIMEOUT := 30  # ticks until a cinematic that has not begun is asked for again, or passed over
const MARKER_TICKS := 10
const CAVE_ROOF := -150.0

var places: Array = []  # a test may fill these two before build()
var encounters: Array = []

var _terrain: Node
var _player: Node3D
var _steps: Array[Dictionary] = []  # every step of the game in order, with `chapter` and `first`
var _order: Dictionary = {}         # step id -> index
var _chapter_end: Dictionary = {}   # chapter id -> index of its last step
var _targets: Dictionary = {}
var _step: Dictionary = {}
var _now := -1

var _live: Dictionary = {}    # place id -> {entry, at, node, use, spots}
var _inside: Dictionary = {}  # place ids the player stands in
var _dirty := true
var _loaded := true           # the player may stand at the checkpoint they were just loaded from
var _busy: Dictionary = {}    # the place in use
var _action: Tween
var _cover: ColorRect

var _films: Array[StringName] = []
var _film: StringName = &""
var _film_started := false
var _film_shown := false       # it has a file and was on the screen
var _over := {}                # the cinematic that ended since the last tick
var _wait := 0
var _arrow_asked := false

var _marker := Vector3.INF
var _marker_shown := false
var _unknown: Dictionary = {}
var _tick := 0

@onready var _save: Node = get_node("/root/Save")
@onready var _quests: Node = get_node("/root/Quests")
@onready var _dialogue: Node = get_node("/root/Dialogue")


func _ready() -> void:
	add_to_group("saved")
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_cover = ColorRect.new()
	_cover.color = Color(0, 0, 0, 0)
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_cover)
	var touch := func(_a: Variant = null, _b: Variant = null, _c: Variant = null) -> void: _dirty = true
	Events.quest_step_changed.connect(touch)
	Events.chapter_completed.connect(touch)
	Events.game_completed.connect(touch)
	Events.flag_recorded.connect(touch)
	Events.dialogue_finished.connect(_on_dialogue_finished)
	Events.cinematic_started.connect(_on_cinematic_started)
	Events.cinematic_finished.connect(_film_over)
	Events.story_event.connect(_on_story_event)
	Events.player_kneeling.connect(_cancel)
	Events.player_restored.connect(_on_restored)


func build(world: Node3D) -> void:
	_terrain = world.terrain
	if places.is_empty():
		places = _read(PLACES)
	if encounters.is_empty():
		encounters = _read(ENCOUNTERS)
	_steps.clear()
	for chapter: Dictionary in (JSON.parse_string(FileAccess.get_file_as_string(QUESTS)) as Dictionary).chapters:
		for step: Dictionary in chapter.steps:
			var known := step.duplicate()
			known.chapter = chapter.id
			known.first = step == chapter.steps[0]
			_order[step.id] = _steps.size()
			_chapter_end[chapter.id] = _steps.size()
			_targets[step.target] = true
			_steps.append(known)
	_reset()


# --- saves -------------------------------------------------------------------------------------

func save_key() -> String:
	return "places"


## Everything worth keeping is a fact in Save.flags.
func snapshot() -> Dictionary:
	return {"version": 1}


func restore(value: Variant) -> bool:
	_reset()
	return value is Dictionary


func _reset() -> void:
	_cancel()
	for id: String in _live.keys():
		_drop(id, false)
	_inside.clear()
	_films.clear()
	_film = &""
	_film_started = false
	_over = {}
	_arrow_asked = false
	_marker = Vector3.INF
	_step = {}
	_loaded = true
	_dirty = true


# --- where things are --------------------------------------------------------------------------

## The nearest place that answers this marker and is not finished yet.
func marker_position(id: StringName) -> Vector3:
	var open: Array[Vector3] = []
	var finished: Array[Vector3] = []
	for entry: Dictionary in places:
		if entry.id != id and _target(entry) != id and String(id) not in entry.get("marker", []):
			continue
		if entry.type == "collect":
			var left := _spots_left(entry)
			for i: int in entry.spots.size():
				(open if i in left else finished).append(_ground(entry.spots[i]))
		else:
			(finished if _has("place/" + entry.id) else open).append(_ground(entry.at))
	if open.is_empty():
		for fight: Dictionary in encounters:
			if fight.id == id:
				open.append(_ground(fight.position))
	if open.is_empty():
		open = finished
	if open.is_empty() and _terrain.info.places.has(String(id)):
		open.append(_terrain.place(String(id)))
	if open.is_empty():
		if not _unknown.has(id):
			_unknown[id] = true
			push_warning("No place answers the marker '%s'" % id)
		return Vector3.ZERO
	return _nearest(open)


func _nearest(points: Array[Vector3]) -> Vector3:
	var best := points[0]
	if _player:
		for point in points:
			if point.distance_squared_to(_player.global_position) < best.distance_squared_to(_player.global_position):
				best = point
	return best


func _ground(at: Array) -> Vector3:
	if at.size() == 3:
		return Vector3(at[0], at[1], at[2])
	return Vector3(at[0], _terrain.height_at(at[0], at[1]), at[1])


func _show_marker() -> void:
	var shown: bool = _step.get("marker", "") != ""
	var at := Vector3.ZERO
	if shown:
		at = marker_position(StringName(_step.marker))
		at = _way(at)
	if shown != _marker_shown or not at.is_equal_approx(_marker):
		_marker = at
		_marker_shown = shown
		Events.marker_changed.emit(at, shown)


## The cave does not lie under the land: from the other side the way leads through a travel.
## Travels on the land are shortcuts, the marker stays with the target.
func _way(target: Vector3) -> Vector3:
	if not _player or _in_cave(target) == _in_cave(_player.global_position):
		return target
	var ways: Array[Vector3] = []
	for live: Dictionary in _live.values():
		if live.entry.type == "travel" and _in_cave(_ground(live.entry.to)) == _in_cave(target):
			ways.append(live.at)
	return target if ways.is_empty() else _nearest(ways)


func _in_cave(at: Vector3) -> bool:
	return at.y < CAVE_ROOF


# --- what exists now ---------------------------------------------------------------------------

func _refresh() -> void:
	_dirty = false
	_read_step()
	for entry: Dictionary in places:
		var id: String = entry.id
		if entry.type == "gate" and _opens(entry):
			_record("place/" + id)
		var wanted := _exists(entry)
		if _live.has(id) and (not wanted or entry.type == "collect" and _live[id].spots.keys() != _spots_left(entry)):
			_drop(id, not wanted)
		if wanted and not _live.has(id):
			_make(entry)
		if wanted and _live[id].use:
			_live[id].use.enable(_usable(entry))


func _read_step() -> void:
	var id: String = _quests.current().get("id", "")
	if _order.has(id):
		_now = _order[id]
	else:
		_now = _steps.size() if _steps[-1].flags.all(_has) else -1
	if id == _step.get("id", ""):
		return
	_step = _steps[_now] if _order.has(id) else {}
	_arrow_asked = false
	_marker = Vector3.INF  # a new step says where it is, also when that is the same spot
	if _busy.get("type", "") == "talk":
		_busy = {}  # a talk that was cleared never says that it ended
	# The player may already stand where the new step wants them.
	for entry: Dictionary in places:
		if _target(entry) == _step.get("target", ""):
			_inside.erase(entry.id)
	_await_film()


func _exists(entry: Dictionary) -> bool:
	if entry.get("chapter", "") not in ["", _step.get("chapter", "-")]:
		return false
	if not entry.get("steps", []).is_empty() and _step.get("id", "") not in entry.steps:
		return false
	match entry.type:
		"gate": return not _has("place/" + entry.id)
		"collect": return not _spots_left(entry).is_empty()
		"travel": return not entry.has("after") or _now > _chapter_end[entry.after]
	return true


## Quest things wait for their step. Everything else can be used once, a travel always.
func _usable(entry: Dictionary) -> bool:
	if entry.type == "travel":
		return true
	if entry.type == "interact" and _has("place/" + entry.id):
		return false
	return not _targets.has(_target(entry)) or _target(entry) == _step.get("target", "")


func _opens(entry: Dictionary) -> bool:
	if entry.opens.has("step"):
		return _now >= _order[entry.opens.step]
	return _has(entry.opens.flag)


## An event step without a marker has no spot to walk to.
func _starts_itself(entry: Dictionary) -> bool:
	return _step.get("type", "") == "event" and _step.marker == "" and _target(entry) == _step.target


func _spots_left(entry: Dictionary) -> Array:
	return range(entry.spots.size()).filter(func(i: int) -> bool: return not _has("place/%s/%d" % [entry.id, i]))


func _target(entry: Dictionary) -> String:
	return entry.get("target", entry.id)


func _make(entry: Dictionary) -> void:
	var node := Node3D.new()
	node.name = String(entry.id)
	add_child(node)
	var at := Vector3.ZERO
	if entry.type != "collect":
		at = _ground(entry.at)
		node.position = at
	var live := {"entry": entry, "at": at, "node": node, "use": null, "spots": {}}
	_live[entry.id] = live
	match entry.type:
		"interact", "talk", "travel":
			live.use = Interactable.new(StringName(_target(entry)), entry.get("prompt", "Speak" if entry.type == "talk" else "Use"))
			live.use.used.connect(_use.bind(entry))
			node.add_child(live.use)
			if entry.has("prop"):
				_add(node, Look.prop(entry.prop), entry)
			for someone: Dictionary in entry.get("people", []):
				var model: Node3D = Look.person(someone)
				var offset: Array = someone.get("offset", [0, 0])
				model.position = Vector3(offset[0], 0.0, offset[1])
				if entry.at.size() == 2:
					model.position.y = _terrain.height_at(at.x + offset[0], at.z + offset[1]) - at.y
				node.add_child(model)
		"person":
			node.add_child(Look.person(entry))
		"gate":
			_add(node, Look.gate(entry.prop), entry)
		"collect":
			for i: int in _spots_left(entry):
				var item: Node3D = Look.prop(entry.get("prop", entry.item))
				item.position = _ground(entry.spots[i])
				node.add_child(item)
				live.spots[i] = item


func _add(node: Node3D, prop: Node3D, entry: Dictionary) -> void:
	prop.rotation.y = deg_to_rad(entry.get("yaw", 0.0))
	node.add_child(prop)


func _drop(id: String, slowly: bool) -> void:
	var live: Dictionary = _live[id]
	var node: Node3D = live.node
	_live.erase(id)
	_inside.erase(id)
	node.name = "gone"
	if slowly and live.entry.type == "gate":
		Events.sfx.emit(&"boulder", node.global_position)
		var sink := node.create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		sink.tween_property(node, "position:y", node.position.y - Look.bounds(node).size.y - 0.5, 1.6)
		sink.tween_callback(node.queue_free)
	else:
		node.queue_free()


# --- the player's presence ---------------------------------------------------------------------

func _physics_process(_delta: float) -> void:
	if not _terrain:
		return
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _dirty:
		_refresh()
		_tick = 0
	if _player:
		_look()
	_play_films()
	if _tick % MARKER_TICKS == 0:
		_show_marker()
	_tick += 1


func _look() -> void:
	var here := _player.global_position
	for id: String in _live:
		var live: Dictionary = _live[id]
		var entry: Dictionary = live.entry
		if entry.type == "collect":
			for i: int in live.spots.keys():
				if here.distance_to(live.spots[i].position) < entry.radius:
					_collect(live, i)
			continue
		if entry.type not in ["zone", "checkpoint", "cinematic"]:
			continue
		var reach: float = entry.get("radius", CHECKPOINT_RADIUS if entry.type == "checkpoint" else 0.0)
		if here.distance_to(live.at) >= reach:
			_inside.erase(id)
		elif not _inside.has(id):
			_inside[id] = true
			_enter(entry, live.at)
	_loaded = false


func _enter(entry: Dictionary, at: Vector3) -> void:
	match entry.type:
		"zone":
			Events.zone_entered.emit(StringName(_target(entry)))
		"checkpoint":
			if _loaded and _save.checkpoint_id == entry.id:
				return
			Events.checkpoint_reached.emit(StringName(entry.id), at)
			# Later the mood belongs to the step, not to the start of the chapter.
			if entry.get("mood", "") != "" and _step.get("first", false):
				Events.mood_requested.emit(StringName(entry.mood), 3.0)
		"cinematic":
			if not _starts_itself(entry):
				_queue(entry.cinematic)


func _collect(live: Dictionary, spot: int) -> void:
	var entry: Dictionary = live.entry
	var item: Node3D = live.spots[spot]
	live.spots.erase(spot)
	var new := _record("place/%s/%d" % [entry.id, spot])
	item.queue_free()
	if not new:
		return
	Events.sfx.emit(&"pickup", item.position)
	Events.item_collected.emit(StringName(entry.item), 1)
	if entry.has("texts"):
		Events.toast.emit(entry.texts[spot])


# --- using things ------------------------------------------------------------------------------

func _use(player: Node3D, entry: Dictionary) -> void:
	if not _busy.is_empty() or _dirty or not _usable(entry):
		return
	_player = player
	_busy = entry
	match entry.type:
		"talk":
			Events.dialogue_requested.emit(StringName(_dialogue_of(entry)))
		"travel":
			_travel(entry)
		"interact":
			var seconds: float = entry.get("hold", 0.0)
			if seconds <= 0.0:
				_used(entry)
				return
			player.set_control(false)
			for child in player.get_children():
				if child is CharacterModel and entry.get("anim", "") != "":
					child.act(StringName(entry.anim), seconds)
			_begin().tween_interval(seconds)
			_action.tween_callback(func() -> void:
				_end()
				_used(entry))


## The cinematic comes first: what a finished step asks for must not talk over it.
func _used(entry: Dictionary) -> void:
	if entry.has("cinematic"):
		_queue(entry.cinematic)
	else:
		_count(entry)


func _count(entry: Dictionary) -> void:
	_busy = {}
	_dirty = true
	if _record("place/" + entry.id):
		Events.interacted.emit(StringName(_target(entry)))


func _travel(entry: Dictionary) -> void:
	_player.set_control(false)
	Events.sfx.emit(&"conch", _player.global_position)
	_begin().tween_property(_cover, "color:a", 1.0, FADE)
	_action.tween_callback(func() -> void:
		_player.teleport(_ground(entry.to), deg_to_rad(entry.get("yaw", 0.0)))
		if entry.get("mood", "") != "":
			Events.mood_requested.emit(StringName(entry.mood), 0.0))
	_action.tween_interval(0.2)
	_action.tween_property(_cover, "color:a", 0.0, FADE)
	_action.tween_callback(func() -> void:
		_busy = {}
		_end())


func _begin() -> Tween:
	_action = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	return _action


func _end() -> void:
	_action = null
	_player.set_control(true)


## A load or a fall in the middle of an action: it did not happen, and the player is free again.
func _cancel() -> void:
	if _busy.has("cinematic"):
		_films.erase(StringName(_busy.cinematic))
	_busy = {}
	if _action:
		_action.kill()
		_cover.color.a = 0.0
		if is_instance_valid(_player):
			_end()
		_action = null


func _dialogue_of(entry: Dictionary) -> String:
	return entry.get("dialogue", _target(entry))


func _on_dialogue_finished(id: StringName) -> void:
	if _busy.get("type", "") == "talk" and _dialogue_of(_busy) == id:
		if _busy.has("cinematic"):
			_queue(_busy.cinematic)
		_busy = {}


# --- cinematics --------------------------------------------------------------------------------

func _queue(id: String) -> void:
	if _film != id and StringName(id) not in _films:
		_films.append(StringName(id))


## The step waits for its cinematic, the first time and again after one that was broken off.
func _await_film() -> void:
	for entry: Dictionary in places:
		if entry.type == "cinematic" and _target(entry) == _step.get("target", ""):
			_inside.erase(entry.id)
			if _starts_itself(entry):
				_queue(entry.cinematic)


func _play_films() -> void:
	if not _over.is_empty():
		_settle()
	if _film != &"":
		_wait += 1
		if not _film_started and _wait > FILM_TIMEOUT:
			_wait = 0
			var cinema := _cinematics()
			if not cinema:
				push_warning("Nobody plays the cinematic '%s'" % _film)
				_film_over(_film)
			elif cinema.playing() == &"":
				Events.cinematic_requested.emit(_film)  # an abort dropped it while it waited
	elif not _films.is_empty():
		_wait = 0 if _dialogue.active() else _wait + 1
		if _wait >= FILM_DELAY:
			_request(_films.pop_front())


## A tick after the end, because a cinematic also ends when the game is about to be loaded.
func _settle() -> void:
	var film := _over
	_over = {}
	if _busy.get("type", "") == "interact" and _busy.get("cinematic", "") == film.id:
		if film.shown and not _cinematics():
			_busy = {}
		else:
			_count(_busy)
	if film.told or _step.get("type", "") != "event":
		return
	for entry: Dictionary in places:
		if entry.type == "cinematic" and entry.cinematic == film.id and _target(entry) == _step.target:
			if film.shown:
				_await_film()  # broken off: its file would have told the event
			else:
				Events.story_event.emit(StringName(_step.target))  # nothing to show must not block the story
			return


func _cinematics() -> Node:
	var found := get_tree().root.find_children("*", "Cinematics", true, false)
	return null if found.is_empty() else found[0]


func _request(id: StringName) -> void:
	_wait = 0
	_film_started = false
	_film_shown = false
	_film = id
	Events.cinematic_requested.emit(id)


## Vali's last moment in the duel. At once, so that it comes before his last words.
func _on_story_event(id: StringName) -> void:
	if not _over.is_empty() and id == _step.get("target", ""):
		_over.told = true
	if id == &"vali_arrow" and _step.get("target", "") == "vali_duel" and not _arrow_asked:
		_arrow_asked = true
		_request(id)


func _on_cinematic_started(id: StringName) -> void:
	if id == _film:
		_film_started = true
		var cinema := _cinematics()
		_film_shown = cinema != null and cinema.playing() == id


func _film_over(id: StringName) -> void:
	if id != _film or id == &"":
		return
	_over = {"id": String(id), "shown": _film_shown, "told": false}
	_film = &""
	_film_shown = false
	_wait = 0


## Cinematics has dropped everything it was asked for. What it showed did not happen.
func _on_restored(_checkpoint: StringName) -> void:
	_cancel()
	_film = &""
	_over = {}
	_arrow_asked = false
	_await_film()


# --- facts -------------------------------------------------------------------------------------

func _has(key: String) -> bool:
	return _save.flags.contains(key)


## True when the fact is new.
func _record(key: String) -> bool:
	return _save.flags.record(key)


func _read(path: String) -> Array:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null
	if value is Array:
		return value
	push_error("%s is missing or not a list" % path)
	return []
