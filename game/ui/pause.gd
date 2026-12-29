extends "res://ui/menu_screen.gd"
## The pause menu, and the journal over the game. Stays in the tree during play and opens on the
## `pause` and `journal` actions.

signal back_to_checkpoint
signal back_to_title

const OPTIONS := preload("res://ui/options.tscn")
const JOURNAL := preload("res://ui/journal.tscn")

var _mouse_before := Input.MOUSE_MODE_VISIBLE

@onready var _screen: Control = %Screen
@onready var _menu: Control = %Menu
@onready var _continue: Button = %Continue
@onready var _journal: Button = %Journal
@onready var _options: Button = %Options


func _ready() -> void:
	super()
	_screen.hide()
	_continue.pressed.connect(close)
	_journal.pressed.connect(func() -> void: open_page(JOURNAL, _menu, _journal.grab_focus))
	_options.pressed.connect(func() -> void: open_page(OPTIONS, _menu, _options.grab_focus))
	%Checkpoint.pressed.connect(_leave_by.bind(back_to_checkpoint))
	%Title.pressed.connect(_leave_by.bind(back_to_title))


func _unhandled_input(event: InputEvent) -> void:
	if page:
		return
	if _screen.visible:
		if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			close()
	elif get_tree().paused:
		return  # the press belongs to whoever holds the pause
	elif event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		open()
	elif event.is_action_pressed("journal"):
		get_viewport().set_input_as_handled()
		open_journal()


func open() -> void:
	if _stop_game():
		_continue.grab_focus()


## Straight to the journal, and straight back to the game when it closes.
func open_journal() -> void:
	if _stop_game():
		open_page(JOURNAL, _menu, close)


func _stop_game() -> bool:
	# Someone else holds the pause, or the menu is still closing.
	if get_tree().paused:
		return false
	get_tree().paused = true
	_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_screen.show()
	return true


func close() -> void:
	if not _screen.visible:
		return
	_screen.hide()
	Input.mouse_mode = _mouse_before
	# The press that closed the menu must not reach the player as a jump or a dodge.
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().physics_frame
	get_tree().paused = false


func _leave_by(way_out: Signal) -> void:
	await close()
	way_out.emit()
