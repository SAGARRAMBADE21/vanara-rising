class_name BossBrain
extends EnemyBrain
## What the bosses share: their bar, a second phase that begins with a roar, blows in a row, leaps and ground shocks.

const ROAR := 1.5

var phase := 1

var _shown := false
var _roar_done: Callable
var _jumped := false


func _init(enemy: Enemy) -> void:
	super(enemy)
	enemy.combatant.health_changed.connect(_on_health_changed)
	enemy.executor.landed.connect(_on_landed)


func tick(delta: float) -> void:
	if fighting():
		_show()
	elif state == State.PATROL:
		_hide()
	if state == State.ROAR:
		time += delta
		_enemy.face(_enemy.senses.lead())
		if time >= ROAR:
			_enemy.combatant.immune = false
			_resume()
			_roar_done.call()
	elif _phase_due() and _free():
		_change_phase()
	else:
		super(delta)


func go(next: State) -> void:
	var from := state
	super(next)
	if state == from:
		return
	if state in OVER:
		_hide()
	elif state == State.TELEGRAPH:
		_jumped = false
	elif state == State.STRIKE:
		_strike()


func left() -> void:
	_hide()


## In the fight, and neither in the middle of an attack nor staggered.
func _free() -> bool:
	return fighting() and state not in ATTACKING and state != State.STAGGERED


func _phase_due() -> bool:
	if phase > 1 or not _enemy.data.has("second"):
		return false
	# As a share: 55 % of 420 is a little more than 231 in the computer.
	return _enemy.combatant.health / _enemy.combatant.max_health < _enemy.data.second.below


func _change_phase() -> void:
	phase = 2
	# The numbers are shared with whoever comes after it, so it changes a copy.
	_enemy.data = _enemy.data.merged(_enemy.data.second, true)
	_enemy.combatant.immune = true
	Events.boss_phase.emit(_enemy.kind, phase)
	_roar(func() -> void: pass)


func _roar(done: Callable) -> void:
	_roar_done = done
	go(State.ROAR)
	_enemy.model.act(&"roar", ROAR)
	Events.sfx.emit(StringName(_enemy.data.voice), _enemy.global_position)
	Events.camera_shake.emit(0.4)


## A boss runs in for a short blow, or it would only use its long ones from where it circles.
func _fits(attack: Dictionary, distance: float) -> bool:
	return distance >= attack.range[0]


func _finished() -> void:
	if _attack.has("then") and _enemy.senses.clear and not _phase_due():
		_attack = _named(_attack.then)
		_begin()
	else:
		super()


func _named(id: String) -> Dictionary:
	for attack: Dictionary in _enemy.data.attacks:
		if attack.id == id:
			return attack
	return {}


func _lunge() -> void:
	super()
	if _attack.get("leap", false) and not _jumped:
		_jumped = true
		_enemy.jump(_windup - _swing)
		Events.sfx.emit(&"leap", _enemy.global_position)


## The moment the blow comes down.
func _strike() -> void:
	if _attack.has("shake"):
		Events.camera_shake.emit(_attack.shake)
		Events.sfx.emit(&"gada_slam", _enemy.global_position)
	if _attack.has("ring"):
		var ring := ShockRing.new()
		ring.source = _enemy
		ring.wave = _attack.ring
		_enemy.get_parent().add_child(ring)
		ring.global_position = _enemy.global_position


func _on_landed(outcome: Dictionary) -> void:
	if outcome.result == &"hit" and _attack.has("pin"):
		instance_from_id(outcome.target_id).get_combatant().stagger(_attack.pin)


func _on_health_changed(now: float, most: float) -> void:
	if _shown:
		Events.boss_health.emit(now, most)


func _show() -> void:
	if _shown:
		return
	_shown = true
	Events.boss_shown.emit(_enemy.kind, _enemy.data.title)
	Events.boss_health.emit(_enemy.combatant.health, _enemy.combatant.max_health)


func _hide() -> void:
	if _shown:
		_shown = false
		Events.boss_hidden.emit(_enemy.kind)
