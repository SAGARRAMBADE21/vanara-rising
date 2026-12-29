extends Node
## Autoload `Dialogue`. Plays the lines of data/dialogue/*.json one after another. The interface draws them.

signal line_shown(speaker: String, text: String, mood: String)
signal closed(id: StringName)

const FOLDER := "res://data/dialogue"
const SPEAKERS := [
	"hanuman", "rama", "lakshmana", "sugriva", "vali", "tara", "angada", "jambavan", "nala", "nila",
	"swayamprabha", "sampati", "sita", "rakshasi", "vikataksha", "matanga", "narrator",
]

var _dialogues: Dictionary = {}  # id -> lines
var _id := &""
var _index := 0
var _queue: Array[StringName] = []
var _busy := false
var _held := false


func _ready() -> void:
	Events.dialogue_requested.connect(play)
	if DirAccess.dir_exists_absolute(FOLDER):
		load_folder(FOLDER)


## Replaces all dialogue. A file or a dialogue with a fault is left out with a warning, the rest is used.
func load_folder(folder: String) -> bool:
	clear()
	_dialogues = {}
	var good := true
	for file in DirAccess.get_files_at(folder):
		if file.get_extension() != "json":
			continue
		var path := folder.path_join(file)
		var json := JSON.new()
		var faults := PackedStringArray()
		if json.parse(FileAccess.get_file_as_string(path)) != OK:
			faults.append("line %d: %s" % [json.get_error_line(), json.get_error_message()])
		elif not json.data is Dictionary:
			faults.append("the file is not an object")
		else:
			for id: String in json.data:
				var fault := check_lines(json.data[id])
				if _dialogues.has(StringName(id)):
					fault = "is in another file too"
				if fault == "":
					_dialogues[StringName(id)] = json.data[id]
				else:
					faults.append("%s %s" % [id, fault])
		for fault in faults:
			push_warning("%s: %s" % [path, fault])
		good = good and faults.is_empty()
	return good


## What is wrong with the lines of one dialogue. Empty means good.
func check_lines(lines: Variant) -> String:
	if not lines is Array or lines.is_empty():
		return "has no lines"
	for line: Variant in lines:
		if not line is Dictionary:
			return "has a line that is not an object"
		if line.get("speaker") not in SPEAKERS:
			return "has the unknown speaker %s" % [line.get("speaker")]
		if not line.get("text") is String or line["text"].strip_edges().is_empty():
			return "has a line without text"
		if not line.get("mood", "") is String:
			return "has a mood that is not text"
	return ""


## Shows a dialogue, or puts it in the queue while another is open. One that is open or waiting is not added twice.
func play(id: StringName) -> void:
	if id == &"" or id == _id or id in _queue:
		return
	_queue.append(id)
	_play_next()


func advance() -> void:
	if not active():
		return
	_index += 1
	if _index < _dialogues[_id].size():
		_show_line()
		return
	var id := _id
	_id = &""
	# A listener that asks for a dialogue here must wait until this one is fully closed.
	var was_busy := _busy
	_busy = true
	_finish(id)
	_busy = was_busy
	_play_next()


func active() -> bool:
	return _id != &""


## Shows the open line again, for an interface that was not there the first time.
func repeat_line() -> void:
	if active():
		_show_line()


## Drops the open dialogue and the queue. `closed` is emitted for the interface,
## but not `Events.dialogue_finished`, because nobody heard it to the end.
func clear() -> void:
	_held = false
	_queue.clear()
	if active():
		var id := _id
		_id = &""
		closed.emit(id)


## Starts over with these dialogues, but shows nothing until `release`. What is asked for meanwhile comes after them.
func hold(ids: Array[String]) -> void:
	clear()
	_held = true
	for id in ids:
		_queue.append(StringName(id))


func release() -> void:
	_held = false
	_play_next()


func _play_next() -> void:
	if _busy:
		return
	_busy = true
	while not _held and not active() and not _queue.is_empty():
		var id: StringName = _queue.pop_front()
		if _dialogues.has(id):
			_id = id
			_index = 0
			_show_line()
		else:
			push_warning("There is no dialogue %s" % id)
			_finish(id)
	_busy = false


func _show_line() -> void:
	var line: Dictionary = _dialogues[_id][_index]
	line_shown.emit(line["speaker"], line["text"], line.get("mood", ""))


func _finish(id: StringName) -> void:
	closed.emit(id)
	Events.dialogue_finished.emit(id)
