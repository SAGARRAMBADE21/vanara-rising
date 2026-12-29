extends Node
## Autoload `Quests`. Walks through the chapters and steps of quests.json.
## Listens to `Events`, never to the world itself.

const VERSION := 1
const SOURCE := "res://data/quests.json"
const TYPES := ["reach", "interact", "collect", "clear", "talk", "event"]
const OPTIONAL_TEXT: Array[String] = ["marker", "mood", "start_dialogue", "end_dialogue"]
const MOOD_SECONDS := 3.0
const MOST := 1_000_000_000

var _chapters: Array = []
var _chapter := -1  # -1 before the start, _chapters.size() after the end
var _step := 0
var _count := 0  # events counted for the current step, of every type but `collect` and `clear`
var _items: Dictionary = {}  # item id -> collected and not yet used by a step
var _visit := 0  # grows with every change of step
var _opened := false  # the start dialogue of the current step has been heard
var _unheard: Array[String] = []  # end dialogues asked for and not yet heard to the end
var _owed: Array[String] = []  # those of a restored snapshot, until they are asked for again
var _inbox: Array[Callable] = []
var _busy := false
var _announcing := false  # a restored step has not been announced yet
var _deferred := false


func _ready() -> void:
	Events.zone_entered.connect(func(id: StringName) -> void: _receive("reach", id))
	Events.interacted.connect(func(id: StringName) -> void: _receive("interact", id))
	Events.item_collected.connect(func(id: StringName, amount: int) -> void: _receive("collect", id, amount))
	Events.encounter_cleared.connect(func(id: StringName) -> void: _receive("clear", id))
	Events.dialogue_finished.connect(func(id: StringName) -> void:
		_unheard.erase(String(id))
		_receive("talk", id))
	Events.story_event.connect(func(id: StringName) -> void: _receive("event", id))
	if FileAccess.file_exists(SOURCE):
		load_data(SOURCE)


## Replaces the quest data and goes back to "not started". Bad data gives warnings and changes nothing.
func load_data(path: String) -> bool:
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) != OK:
		push_warning("%s, line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return false
	var faults := check(json.data)
	for fault in faults:
		push_warning("%s: %s" % [path, fault])
	if not faults.is_empty():
		return false
	_chapters = json.data["chapters"]
	for chapter: Dictionary in _chapters:
		for step: Dictionary in chapter["steps"]:
			step["count"] = int(step.get("count", 1))
			step["flags"] = step.get("flags", [])
			for key in OPTIONAL_TEXT:
				step[key] = step.get(key, "")
	_place(-1, 0)
	_items = {}
	_forget_dialogue()
	return true


## Every fault in the contents of a quests.json. Empty means good.
func check(data: Variant) -> PackedStringArray:
	var faults := PackedStringArray()
	if not data is Dictionary:
		faults.append("the file is not an object")
		return faults
	if not _is_whole(data.get("version")) or data["version"] != VERSION:
		faults.append("version must be %d" % VERSION)
	if not data.get("chapters") is Array or data["chapters"].is_empty():
		faults.append("chapters must be a list with at least one chapter")
		return faults
	var chapter_ids := {}
	for chapter: Variant in data["chapters"]:
		if not chapter is Dictionary or not _is_text(chapter.get("id")):
			faults.append("a chapter has no id")
			continue
		var name_: String = chapter["id"]
		if chapter_ids.has(name_):
			faults.append("chapter %s is there twice" % name_)
		chapter_ids[name_] = true
		if not _is_text(chapter.get("title")):
			faults.append("%s has no title" % name_)
		if not chapter.get("steps") is Array or chapter["steps"].is_empty():
			faults.append("%s has no steps" % name_)
			continue
		var step_ids := {}
		for step: Variant in chapter["steps"]:
			if not step is Dictionary or not _is_text(step.get("id")):
				faults.append("%s has a step with no id" % name_)
				continue
			if step_ids.has(step["id"]):
				faults.append("%s/%s is there twice" % [name_, step["id"]])
			step_ids[step["id"]] = true
			for fault in _check_step(step):
				faults.append("%s/%s: %s" % [name_, step["id"], fault])
	return faults


func _check_step(step: Dictionary) -> PackedStringArray:
	var faults := PackedStringArray()
	if step.get("type") not in TYPES:
		faults.append("unknown type %s" % [step.get("type")])
	for key: String in ["text", "target"]:
		if not _is_text(step.get(key)):
			faults.append("%s is missing" % key)
	for key in OPTIONAL_TEXT:
		if not step.get(key, "") is String:
			faults.append("%s must be text" % key)
	var count: Variant = step.get("count", 1)
	if not _is_whole(count) or count < 1:
		faults.append("count must be a whole number from 1")
	elif step.get("type") is String and step["type"] == "clear" and count != 1:
		faults.append("an encounter can be cleared only once, count must be 1")
	var flags: Variant = step.get("flags", [])
	if not flags is Array or not flags.all(_is_text):
		faults.append("flags must be a list of names")
	return faults


## Begins the story anew. The facts in `Save.flags` must be cleared before this.
func start() -> void:
	if _chapters.is_empty():
		push_warning("There are no quests to start")
		return
	_run(func() -> void:
		_items = {}
		_place(0, 0)
		_forget_dialogue()
		_enter())


## The step as in quests.json plus `chapter_id`, `chapter_title` and `done` (how much of `count`).
## Empty before the start and after the end.
func current() -> Dictionary:
	if not _is_running():
		return {}
	var chapter: Dictionary = _chapters[_chapter]
	var step: Dictionary = chapter["steps"][_step].duplicate(true)
	step["chapter_id"] = chapter["id"]
	step["chapter_title"] = chapter["title"]
	step["done"] = mini(_done(), step["count"])
	return step


## For the journal: `[{id, title, state, steps: [{id, text, state}]}]`, state is "done", "current" or "ahead".
func chapters() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for c in _chapters.size():
		var steps: Array[Dictionary] = []
		for s: int in _chapters[c]["steps"].size():
			var step: Dictionary = _chapters[c]["steps"][s]
			var state := _state(c, _chapter) if c != _chapter else _state(s, _step)
			steps.append({"id": step["id"], "text": step["text"], "state": state})
		list.append({"id": _chapters[c]["id"], "title": _chapters[c]["title"],
			"state": _state(c, _chapter), "steps": steps})
	return list


## `{started, finished, steps_done, steps_total}` over the whole game.
func progress() -> Dictionary:
	var done := 0
	var total := 0
	for c in _chapters.size():
		var size: int = _chapters[c]["steps"].size()
		total += size
		if c < _chapter:
			done += size
		elif c == _chapter:
			done += _step
	return {"started": _chapter >= 0, "finished": _is_finished(), "steps_done": done, "steps_total": total}


## For tests: enters a step as if it had just been reached. Records no flags for the steps passed over.
func jump_to(chapter_id: String, step_id: String) -> bool:
	var at := _find(chapter_id, step_id)
	if at.x < 0:
		return false
	_run(func() -> void:
		_place(at.x, at.y)
		_forget_dialogue()
		_enter())
	return true


func snapshot() -> Dictionary:
	var at := current()
	return {"version": VERSION, "chapter": at.get("chapter_id", ""), "step": at.get("id", ""),
		"count": _count, "opened": _opened, "unheard": _unheard.duplicate(), "items": _items.duplicate(), "finished": _is_finished()}


## True when `restore` would accept this value. Changes nothing.
func can_restore(value: Variant) -> bool:
	if not value is Dictionary or not _is_whole(value.get("version")) or value["version"] != VERSION:
		return false
	if not value.get("chapter") is String or not value.get("step") is String:
		return false
	if not value.get("finished") is bool or not value.get("opened") is bool:
		return false
	if not _is_whole(value.get("count")) or not value.get("items") is Dictionary:
		return false
	for item: Variant in value["items"]:
		if not (item is String or item is StringName) or not _is_whole(value["items"][item]):
			return false
	var unheard: Variant = value.get("unheard", [])  # missing in saves from before there was one
	if not unheard is Array or not unheard.all(_is_text):
		return false
	if value["chapter"] == "" and value["step"] == "":
		var end := Vector2i(_chapters.size() if value["finished"] else 0, 0)
		return value["count"] == 0 and _can_be_unheard(unheard, end)
	var at := _find(value["chapter"], value["step"])
	if value["finished"] or at.x < 0 or not _can_be_unheard(unheard, at):
		return false
	# A step moves on with its last event, so a running one is always short of its count.
	# Items can be enough already: a save at the end of a chapter comes before the next step looks at them.
	var step: Dictionary = _chapters[at.x]["steps"][at.y]
	return value["count"] == 0 or (step["type"] not in ["collect", "clear"] and value["count"] < step["count"])


## Only end dialogues of steps before this one can wait, each once and in the order of the story.
func _can_be_unheard(ids: Array, before: Vector2i) -> bool:
	var found := 0
	for c in _chapters.size():
		for s: int in _chapters[c]["steps"].size():
			if found < ids.size() and Vector2i(c, s) < before and ids[found] == _chapters[c]["steps"][s]["end_dialogue"]:
				found += 1
	return found == ids.size()


## Puts a snapshot back, or answers false and leaves everything as it was.
## The step is announced at the end of the frame, when the rest of a save is in place too.
func restore(value: Variant) -> bool:
	if not can_restore(value):
		return false
	if value["finished"]:
		_place(_chapters.size(), 0)
	elif value["chapter"] == "":
		_place(-1, 0)
	else:
		var at := _find(value["chapter"], value["step"])
		_place(at.x, at.y)
	_count = int(value["count"])
	_opened = value["opened"]
	_unheard.assign(value.get("unheard", []))
	_owed = _unheard.duplicate()
	_items = {}
	for item: Variant in value["items"]:
		_items[String(item)] = int(value["items"][item])
	Dialogue.hold(_unheard)
	_announcing = true
	if not _deferred:
		_deferred = true
		_run.bind(_announce_restored).call_deferred()
	return true


## For a scene that has just been built: emits the mood, the step and the open dialogue line again.
## Moves nothing on. In the frame of a restore it does nothing, because the announcement is still to come.
func announce() -> void:
	if not _announcing:
		_run(_repeat)


func _repeat() -> void:
	if _is_running():
		_announce_step()
	Dialogue.repeat_line()


func _announce_restored() -> void:
	_deferred = false
	var due := _announcing
	_announcing = false
	for id: String in _owed.duplicate():
		Events.dialogue_requested.emit(StringName(id))
	_owed = []
	if due and _is_running():
		_announce()
	Dialogue.release()


func _receive(type: String, id: StringName, amount := 1) -> void:
	# Items and fights count whenever they come. They are noted at once,
	# or a save made while a step is being announced would miss them.
	if type == "collect" and amount > 0:
		_items[String(id)] = mini(_items.get(String(id), 0) + amount, MOST)
	elif type == "clear":
		var was_busy := _busy
		_busy = true  # what a listener of the flag sends has to wait
		Save.flags.record("encounter/" + id)
		_busy = was_busy
	_run(_handle.bind(type, String(id), _visit))


## Signals can cause new events before they return. Those wait here, so that one step
## is fully announced before the next one can finish. They still belong to the step they came in.
func _run(work: Callable) -> void:
	_inbox.append(work)
	if _busy:
		return
	_busy = true
	while not _inbox.is_empty():
		var next: Callable = _inbox.pop_front()
		next.call()
		while next != _repeat and _is_running() and _done() >= _now()["count"]:
			_complete()
	_busy = false


func _handle(type: String, id: String, visit: int) -> void:
	if type in ["collect", "clear"] or not _is_running() or visit != _visit:
		return
	var step := _now()
	if type == "talk" and id == step["start_dialogue"]:
		_opened = true
	if type == step["type"] and id == step["target"]:
		_count += 1


func _done() -> int:
	var step := _now()
	match step["type"]:
		"collect":
			return _items.get(step["target"], 0)
		"clear":
			return 1 if Save.flags.contains("encounter/" + step["target"]) else 0
	return _count


func _complete() -> void:
	var step := _now()
	var chapter: Dictionary = _chapters[_chapter]
	if step["type"] == "collect":
		_items[step["target"]] -= step["count"]
	# Move first: a save made by a listener below must already hold the next step.
	var ends_chapter: bool = _step + 1 == chapter["steps"].size()
	if ends_chapter:
		_place(_chapter + 1, 0)
	else:
		_place(_chapter, _step + 1)
	for flag: String in step["flags"]:
		Save.flags.record(flag)
	if step["end_dialogue"] != "":
		if step["end_dialogue"] not in _unheard:
			_unheard.append(step["end_dialogue"])
		Events.dialogue_requested.emit(StringName(step["end_dialogue"]))
	if ends_chapter:
		Events.chapter_completed.emit(StringName(chapter["id"]))
	if _is_finished():
		Events.game_completed.emit()
	else:
		_enter()


func _enter() -> void:
	if _step == 0:
		var chapter: Dictionary = _chapters[_chapter]
		Events.chapter_started.emit(StringName(chapter["id"]), chapter["title"])
	_announce()


func _announce() -> void:
	var step := _now()
	_announce_step()
	if step["start_dialogue"] != "" and not _opened:
		Events.dialogue_requested.emit(StringName(step["start_dialogue"]))


func _announce_step() -> void:
	var step := _now()
	if step["mood"] != "":
		Events.mood_requested.emit(StringName(step["mood"]), MOOD_SECONDS)
	Events.quest_step_changed.emit(StringName(_chapters[_chapter]["id"]), StringName(step["id"]), step["text"])


func _forget_dialogue() -> void:
	_unheard = []
	_owed = []
	Dialogue.clear()


func _place(chapter: int, step: int) -> void:
	_chapter = chapter
	_step = step
	_visit += 1
	_count = 0
	_opened = false
	_announcing = false


func _find(chapter_id: String, step_id: String) -> Vector2i:
	for c in _chapters.size():
		if _chapters[c]["id"] == chapter_id:
			for s: int in _chapters[c]["steps"].size():
				if _chapters[c]["steps"][s]["id"] == step_id:
					return Vector2i(c, s)
	return Vector2i(-1, -1)


func _now() -> Dictionary:
	return _chapters[_chapter]["steps"][_step]


func _is_running() -> bool:
	return _chapter >= 0 and _chapter < _chapters.size()


func _is_finished() -> bool:
	return _chapter >= 0 and _chapter == _chapters.size()


func _state(index: int, now: int) -> String:
	return "done" if index < now else "current" if index == now else "ahead"


func _is_text(value: Variant) -> bool:
	return value is String and not value.strip_edges().is_empty()


func _is_whole(value: Variant) -> bool:
	return (value is int or value is float) and value >= 0 and value <= MOST and value == floorf(value)
