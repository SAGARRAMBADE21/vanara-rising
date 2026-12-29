extends "res://ui/menu_screen.gd"
## The title screen. Whoever shows it starts or loads the journey on its signals.

signal new_game
signal continue_game

const OPTIONS := preload("res://ui/options.tscn")

var _has_save := false
var _sure := false

@onready var _menu: Control = %Menu
@onready var _continue: Button = %Continue
@onready var _new: Button = %New
@onready var _options: Button = %Options


func _ready() -> void:
	super()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var save := get_node_or_null("/root/Save")
	_has_save = save != null and save.has_method("has_save") and save.call("has_save")
	_continue.visible = _has_save
	_continue.pressed.connect(continue_game.emit)
	_new.pressed.connect(_on_new)
	_new.focus_exited.connect(_ask.bind(false))
	_options.pressed.connect(func() -> void: open_page(OPTIONS, _menu, _options.grab_focus))
	%Leave.pressed.connect(get_tree().quit)
	(_continue if _has_save else _new).grab_focus()


func _on_new() -> void:
	# A new journey writes over the saved one, so it takes a second press.
	if _has_save and not _sure:
		_ask(true)
	else:
		new_game.emit()


func _ask(sure: bool) -> void:
	_sure = sure
	_new.text = "Replace the saved journey?" if sure else "New journey"
