class_name ValiBrain
extends BossBrain
## The duel. The player never defeats him: at his limit he kneels, and Rama's arrow ends it.

const QUIET := 1.0

var _cleared := false
var _quiet := 0.0


func _init(enemy: Enemy) -> void:
	super(enemy)
	Events.encounter_cleared.connect(_on_encounter_cleared)


func tick(delta: float) -> void:
	if not _enemy.combatant.spent():
		super(delta)
	elif not _enemy.is_queued_for_deletion():  # The player may have knelt in this same tick.
		go(State.YIELDED)
		_enemy.kneel()
		Events.story_event.emit(&"vali_arrow")
		_enemy.out_of_fight.emit(_enemy)


## He stays for his last words.
func after(delta: float) -> void:
	if not _cleared:
		return
	_quiet = 0.0 if Dialogue.active() else _quiet + delta
	if _quiet > QUIET:
		_enemy.leave()


## He takes hold of his golden necklace.
func _change_phase() -> void:
	super()
	_enemy.model.flash(Color.GOLD, ROAR)


func _on_encounter_cleared(id: StringName) -> void:
	if id == _enemy.encounter_id and state == State.YIELDED:
		_cleared = true
