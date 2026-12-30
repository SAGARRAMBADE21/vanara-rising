class_name EnemyBrain
extends RefCounted
## Decides what an enemy does. The enemy itself knows how to move, look and take a blow.

signal changed(from: State, to: State)

enum State { PATROL, INVESTIGATE, APPROACH, CIRCLE, TELEGRAPH, STRIKE, RECOVER, STAGGERED, DEFEATED, ROAR, YIELDED }

const LEASH := 45.0
const FIGHTING: Array[State] = [State.APPROACH, State.CIRCLE, State.TELEGRAPH, State.STRIKE, State.RECOVER, State.STAGGERED, State.ROAR]
const ATTACKING: Array[State] = [State.TELEGRAPH, State.STRIKE, State.RECOVER]
const OVER: Array[State] = [State.DEFEATED, State.YIELDED]
const AIM_UNTIL := 0.7  # The share of the windup in which it still turns with the target. Then it lunges.
const FEINT := 0.9

var state := State.PATROL
var time := 0.0  # seconds in this state

var _enemy: Enemy
var _going_home := false
var _wander: Vector3
var _wait := 0.0
var _rest := 0.0
var _stagger := 0.0
var _feint := 0.0
var _attack: Dictionary
var _windup := 0.0
var _swing := 0.0  # seconds since the attack began


func _init(enemy: Enemy) -> void:
	_enemy = enemy


func fighting() -> bool:
	return state in FIGHTING


func feinting() -> bool:
	return _feint > 0.0


func going_home() -> bool:
	return _going_home


func go(next: State) -> void:
	if state in OVER or next == state:
		return
	if state in ATTACKING and next not in ATTACKING:
		_enemy.executor.cancel()
	if next not in ATTACKING and next != State.APPROACH:
		_enemy.director().release(_enemy)
		_attack = {}
	if next not in FIGHTING:
		_enemy.director().leave_side(_enemy)
	_feint = 0.0
	time = 0.0
	var from := state
	state = next
	changed.emit(from, next)


func tick(delta: float) -> void:
	time += delta
	_rest = maxf(_rest - delta, 0.0)
	if state in [State.INVESTIGATE, State.APPROACH, State.CIRCLE] and _enemy.from_home() > LEASH:
		_going_home = true
		_enemy.senses.forget()
		go(State.PATROL)
	match state:
		State.PATROL:
			_patrol(delta)
		State.INVESTIGATE:
			_investigate(delta)
		State.APPROACH:
			_approach()
		State.CIRCLE:
			_circle(delta)
		State.TELEGRAPH, State.STRIKE, State.RECOVER:
			_fight(delta)
		State.STAGGERED:
			_stagger -= delta
			if _stagger <= 0.0:
				_resume()


func stagger(seconds: float) -> void:
	_stagger = maxf(_stagger, seconds) if state == State.STAGGERED else seconds
	go(State.STAGGERED)


## Called when it was hit. Blows bring it back from its way home, unless it is still too far out.
func provoked() -> void:
	if _enemy.from_home() < LEASH - 10.0:
		_going_home = false


## Runs in as if to bite and springs back, while a pack mate really attacks.
func feint() -> void:
	_feint = FEINT


## Each tick after it left the fight.
func after(_delta: float) -> void:
	pass


## It is taken out of the world, for whatever reason.
func left() -> void:
	pass


func _patrol(delta: float) -> void:
	if _going_home:
		_enemy.senses.forget()
		_enemy.move_to(_enemy.home, _enemy.data.run)
		if _enemy.from_home() < 2.0:
			_going_home = false
		return
	if _enemy.senses.has_lead():
		_resume()
		return
	_wait -= delta
	if _wait > 0.0:
		return
	if _wander == Vector3.ZERO:
		var way := Vector3.FORWARD.rotated(Vector3.UP, _enemy.random.randf() * TAU)
		_wander = _enemy.home + way * _enemy.random.randf_range(2.0, 6.0)
	_enemy.move_to(_wander, _enemy.data.walk)
	if _enemy.flat_distance(_wander) < 0.6 or _wait < -8.0:
		_wander = Vector3.ZERO
		_wait = _enemy.random.randf_range(1.5, 4.0)


func _investigate(delta: float) -> void:
	if _enemy.senses.visible:
		go(State.APPROACH)
	elif not _enemy.senses.has_lead():
		go(State.PATROL)
	elif _enemy.flat_distance(_enemy.senses.lead()) > 1.5:
		_enemy.move_to(_enemy.senses.lead(), _enemy.data.run * 0.7)
	else:
		_enemy.face(_enemy.global_position + _enemy.forward().rotated(Vector3.UP, 1.6 * delta))


func _approach() -> void:
	var target := _enemy.senses.target
	if not target or not _enemy.senses.visible:
		_resume()
		return
	var there := _enemy.senses.lead()
	var distance := _enemy.flat_distance(there)
	if not _enemy.director().holds(_enemy):
		if not _attack.is_empty():  # It took too long. Somebody else may try first.
			_attack = {}
			_tire()
		if distance < _enemy.data.ring + 1.0:
			go(State.CIRCLE)
		else:
			_enemy.move_to(_place(target), _enemy.data.run)
		return
	if _attack.is_empty():
		_attack = _pick(distance)
	_enemy.face(there)
	if distance > _attack.range[1]:
		_enemy.move_to(there, _enemy.data.run)
	elif distance < _attack.range[0]:
		_enemy.move_to(_place(target), _enemy.data.circle * 1.5)
		_enemy.face(there)
	elif _enemy.facing(there) and _enemy.senses.clear:
		_begin()


func _circle(delta: float) -> void:
	var target := _enemy.senses.target
	if not target or not _enemy.senses.visible:
		_resume()
		return
	var there := _enemy.senses.lead()
	if _feint > 0.0:
		_run_feint(there, delta)
		return
	if _enemy.flat_distance(there) > _enemy.data.ring + 4.0:
		go(State.APPROACH)
		return
	if _rest <= 0.0 and _enemy.director().request(_enemy):
		_attack = _pick(_enemy.flat_distance(there))
		go(State.APPROACH)
		return
	_enemy.move_to(_place(target), _enemy.data.circle)
	_enemy.face(there)


func _run_feint(there: Vector3, delta: float) -> void:
	var before := _feint
	_feint -= delta
	var away := (_enemy.global_position - there) * Vector3(1.0, 0.0, 1.0)
	if _feint > FEINT * 0.45:
		_enemy.move_to(there + away.normalized() * 2.4, _enemy.data.run)
	else:
		if before > FEINT * 0.45:
			_enemy.model.act(&"attack_1", FEINT * 0.45)
		_enemy.move_to(there + away.normalized() * _enemy.data.ring, _enemy.data.run)
	_enemy.face(there)


func _begin() -> void:
	var def := _enemy.attacks[_attack.id]
	if not _enemy.executor.start(def):
		_tire()
		go(State.CIRCLE)
		return
	_windup = def.windup * Enemy.TICK
	_swing = 0.0
	_enemy.director().extend(_enemy, (def.windup + def.active + def.recovery) * Enemy.TICK + 0.5)
	go(State.TELEGRAPH)
	_enemy.warn(def)
	if _enemy.data.get("pack", false):
		_ask_for_feint()


func _fight(delta: float) -> void:
	if not _enemy.director().holds(_enemy):
		_tire()
		go(State.CIRCLE)
		return
	_swing += delta
	match _enemy.executor.phase():
		&"windup":
			if _swing < _windup * _aim():
				_enemy.face(_enemy.senses.lead())
			else:
				_lunge()
		&"active":
			if state == State.TELEGRAPH:
				go(State.STRIKE)
			_lunge()
		&"recovery":
			go(State.RECOVER)
		_:
			_finished()


func _finished() -> void:
	_tire()
	_resume()


func _aim() -> float:
	return _attack.get("aim", AIM_UNTIL)


func _lunge() -> void:
	_enemy.lunge(_attack.lunge / (_windup * (1.0 - _aim()) + _attack.active * Enemy.TICK), _attack.reach + 0.4)


## Back to whatever fits what it knows now.
func _resume() -> void:
	if _enemy.senses.visible:
		go(State.CIRCLE if fighting() and state != State.APPROACH else State.APPROACH)
	elif _enemy.senses.has_lead():
		go(State.INVESTIGATE)
	else:
		go(State.PATROL)


func _tire() -> void:
	_rest = _enemy.random.randf_range(_enemy.data.rest[0], _enemy.data.rest[1])


func _place(target: Node3D) -> Vector3:
	var center := _enemy.senses.lead()
	var side := _enemy.director().side(_enemy, target)
	var offset := _enemy.global_position - center
	offset.y = 0.0
	# A straight line to a far-side slot runs into the player and the front rank.
	# Approach the slot along the circle, one short chord at a time.
	if offset.length_squared() > 0.01:
		var angle := offset.signed_angle_to(side, Vector3.UP)
		if absf(angle) > PI / 3.0:
			side = offset.normalized().rotated(Vector3.UP, signf(angle) * PI / 3.0)
	return center + side * _enemy.data.ring


## One of the attacks that reach from here, or any attack when none does.
func _pick(distance: float) -> Dictionary:
	var openers: Array = _enemy.data.attacks.filter(_opens)
	var fitting := openers.filter(_fits.bind(distance))
	if fitting.is_empty():
		fitting = openers
	var total := 0.0
	for attack: Dictionary in fitting:
		total += attack.weight
	var roll := _enemy.random.randf() * total
	for attack: Dictionary in fitting:
		roll -= attack.weight
		if roll <= 0.0:
			return attack
	return fitting.back()


## Whether it may begin with this attack. One without a weight only follows another.
func _opens(attack: Dictionary) -> bool:
	return attack.weight > 0


func _fits(attack: Dictionary, distance: float) -> bool:
	return distance >= attack.range[0] and distance <= attack.range[1]


func _ask_for_feint() -> void:
	var free: EnemyBrain
	for node in _enemy.get_tree().get_nodes_in_group(&"combatant"):
		var mate := node as Enemy
		if not mate or not _enemy.pack_mate(mate):
			continue
		if mate.brain.feinting():
			return
		if mate.brain.state == State.CIRCLE:
			free = mate.brain
	if free:
		free.feint()
