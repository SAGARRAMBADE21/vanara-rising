extends Control
## The chapters walked so far, and what has been learned on the way.

signal closed

const MenuPad := preload("res://ui/menu_pad.gd")
const QuestLog := preload("res://ui/quest_log.gd")
const UI := preload("res://ui/theme.gd")

var codex_path := "res://data/codex.json"

@onready var _list: VBoxContainer = %List
@onready var _title: Label = %EntryTitle
@onready var _text: Label = %EntryText


func _ready() -> void:
	MenuPad.bind()
	theme = UI.build()
	%Ground.color = UI.GROUND
	for label: Label in [%Heading, _title]:
		label.add_theme_color_override("font_color", UI.BRASS)
	%Back.pressed.connect(closed.emit)
	var newest: Button = _add_chapters()
	_add_codex()
	(newest if newest else %Back).grab_focus()


func _input(event: InputEvent) -> void:
	# Before the buttons see it, because Tab is also the key that moves the focus.
	if event.is_action("journal") or event.is_action("ui_cancel"):
		get_viewport().set_input_as_handled()
		if event.is_action_pressed("journal") or event.is_action_pressed("ui_cancel"):
			closed.emit()


## Lists the chapters up to the current one and returns its button. Later ones stay unnamed.
func _add_chapters() -> Button:
	_add_heading("Journey")
	var newest: Button = null
	var chapters := QuestLog.so_far(get_node_or_null("/root/Quests"))
	var objective := QuestLog.objective(chapters)
	%Objective.text = "Objective:  " + objective
	%Objective.visible = not objective.is_empty()
	for chapter in chapters:
		var lines: PackedStringArray = []
		for step: Dictionary in chapter["steps"]:
			lines.append(("Done:  " if step["done"] else "Now:  ") + step["text"])
		newest = _add_entry(chapter["title"], "\n".join(lines))
	if not newest:
		_add_note("No chapter is under way.")
	return newest


func _add_codex() -> void:
	_add_heading("Codex")
	var entries := _read_codex()
	var found := 0
	for entry: Variant in entries:
		if entry is Dictionary and _knows(entry.get("unlock")):
			_add_entry(str(entry.get("title", "")), str(entry.get("text", "")))
			found += 1
	_add_note("%d of %d found" % [found, entries.size()] if entries else "Nothing is written here yet.")


func _read_codex() -> Array:
	if not FileAccess.file_exists(codex_path):
		return []
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(codex_path)) != OK or not json.data is Array:
		return []
	return json.data


## An unlock that is not a recorded flag keeps its entry locked.
func _knows(unlock: Variant) -> bool:
	var save := get_node_or_null("/root/Save")
	var flags: Variant = save.get("flags") if save else null
	return unlock is String and flags is Object and flags.has_method("contains") and flags.call("contains", unlock)


func _add_heading(text: String) -> void:
	var heading := _add_note(text)
	heading.add_theme_color_override("font_color", UI.BRASS)
	heading.add_theme_font_size_override("font_size", 34)


func _add_note(text: String) -> Label:
	var label := Label.new()
	label.text = text
	_list.add_child(label)
	return label


func _add_entry(title: String, text: String) -> Button:
	var button := Button.new()
	button.text = title
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.focus_entered.connect(func() -> void:
		_title.text = title
		_text.text = text)
	_list.add_child(button)
	return button
