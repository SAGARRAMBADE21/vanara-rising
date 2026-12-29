class_name Combatant
extends Node
## Live health, stamina, poise, guard and invulnerability of the CharacterBody3D above it.

signal health_changed(now: float, most: float)
signal stamina_changed(now: float, most: float)
signal staggered(seconds: float)
signal defeated()
## The controller owns movement, so it adds this velocity itself.
signal pushed(velocity: Vector3)

const COUNTER_TICKS := 9
const DODGE_FIRST := 2
const DODGE_LAST := 14
const COUNTER_STAGGER := 1.2
const COUNTER_REFUND := 20.0
const GUARD_BREAK_STAGGER := 0.9
const POISE_STAGGER := 0.5
const POISE_RETURN := 2.0
## Cosine of the half angle that counts as "from the front": 75 degrees to each side.
const FRONT := 0.2588
const LONG_AGO := 1 << 30

@export var team: StringName = &"vanara"
@export var max_health := 100.0
@export var max_stamina := 100.0
@export var max_poise := 30.0
@export var stamina_rate := 35.0
@export var stamina_delay := 0.8
## What a blow lands on, for sound and sparks: flesh or armor.
@export var surface: StringName = &"flesh"

var health := 0.0
var stamina := 0.0
var poise := 0.0
## Nothing reaches this fighter at all: cinematics, kneeling, a boss changing phase.
var immune := false

var _defeated := false
var _guard_held := false
var _guard_age := LONG_AGO
## Set by guard_next(), -1 when nothing waits.
var _next_age := -1
var _next_held := false
var _dodge_age := LONG_AGO
var _stagger_left := 0
var _stamina_wait := 0
var _poise_wait := 0


func _init() -> void:
	# Every clock moves before any controller acts, so the order of the actors in the tree does not matter.
	process_physics_priority = -100


func _ready() -> void:
	revive()


## Back to full, with nothing left over from before. Call it again after changing a maximum.
func revive() -> void:
	_defeated = false
	_guard_held = false
	clear_windows()
	_stagger_left = 0
	_stamina_wait = 0
	_poise_wait = 0
	health = max_health
	stamina = max_stamina
	poise = max_poise
	health_changed.emit(health, max_health)
	stamina_changed.emit(stamina, max_stamina)


func is_defeated() -> bool:
	return _defeated


func is_staggered() -> bool:
	return _stagger_left > 0


func can_act() -> bool:
	return not _defeated and _stagger_left == 0


func heal(amount: float) -> void:
	if _defeated or amount <= 0.0:
		return
	health = minf(health + amount, max_health)
	health_changed.emit(health, max_health)


## Takes all of the amount or nothing.
func spend_stamina(amount: float) -> bool:
	if stamina < amount:
		return false
	if amount > 0.0:
		_stamina_wait = _ticks(stamina_delay)
		_set_stamina(stamina - amount)
	return true


## Safe to call every tick. Only the change from down to up opens the counter window.
func set_guard(held: bool) -> void:
	if held and not _guard_held and can_act():
		_guard_age = 0
	_guard_held = held
	_next_age = -1


## For a guard that could not rise when its button went down `age` ticks ago. From the start of the next tick on,
## the same for everyone whoever acts first, it is up if `held`, and what is left of the counter window is open.
func guard_next(held: bool, age: int) -> void:
	_next_held = held
	_next_age = age


func is_guarding() -> bool:
	return _guard_held and can_act()


## Starts the clock of the dodge. The controller moves the body and pays the stamina.
func start_dodge() -> void:
	if can_act():
		_dodge_age = 0


## Ends a dodge and a counter window at once.
func clear_windows() -> void:
	_guard_age = LONG_AGO
	_dodge_age = LONG_AGO
	_next_age = -1


func stagger(seconds: float) -> void:
	if _defeated:
		return
	_stagger_left = maxi(_stagger_left, _ticks(seconds))
	clear_windows()
	staggered.emit(seconds)


## The keys of `hit` are in docs/contracts.md.
func receive(hit: Dictionary) -> StringName:
	var attacker: Combatant = hit["attacker"]
	var strike: AttackDef = hit["strike"]
	if _defeated or immune or attacker == self or attacker.team == team:
		return &"ignored"
	if _dodge_age >= DODGE_FIRST and _dodge_age <= DODGE_LAST:
		return &"dodged"
	var body := get_parent() as Node3D
	var away := body.global_position - (attacker.get_parent() as Node3D).global_position
	away.y = 0.0
	var forward := -body.global_basis.z
	forward.y = 0.0
	away = away.normalized() if away.length_squared() > 0.0001 else -forward.normalized()
	var in_front := forward.normalized().dot(-away) >= FRONT
	if in_front and strike.parryable and _guard_age <= COUNTER_TICKS:
		_set_stamina(stamina + COUNTER_REFUND)
		attacker.stagger(COUNTER_STAGGER)
		return &"parried"
	if in_front and is_guarding():
		_stamina_wait = _ticks(stamina_delay)
		var cost: float = hit["damage"]
		var broken := stamina < cost
		_set_stamina(stamina - cost)
		if broken:
			stagger(GUARD_BREAK_STAGGER)
		return &"blocked"
	_take(hit["damage"], strike, away)
	return &"hit"


func _take(damage: float, strike: AttackDef, away: Vector3) -> void:
	health = maxf(health - damage, 0.0)
	_defeated = health <= 0.0
	health_changed.emit(health, max_health)
	poise -= strike.poise
	_poise_wait = _ticks(POISE_RETURN)
	var broken := poise <= 0.0
	if broken:
		poise = max_poise
	if strike.heavy or broken:
		pushed.emit(away * strike.knockback)
	if _defeated:
		defeated.emit()
	elif broken:
		stagger(POISE_STAGGER)


func _physics_process(_delta: float) -> void:
	if _next_age >= 0:
		_guard_held = _next_held
		if can_act():
			_guard_age = mini(_guard_age, _next_age)
		_next_age = -1
	_guard_age = mini(_guard_age + 1, LONG_AGO)
	_dodge_age = mini(_dodge_age + 1, LONG_AGO)
	_stagger_left = maxi(_stagger_left - 1, 0)
	if _poise_wait > 0:
		_poise_wait -= 1
		if _poise_wait == 0:
			poise = max_poise
	if _stamina_wait > 0:
		_stamina_wait -= 1
	elif not _defeated:
		_set_stamina(stamina + stamina_rate / Engine.physics_ticks_per_second)


func _set_stamina(value: float) -> void:
	value = clampf(value, 0.0, max_stamina)
	if value != stamina:
		stamina = value
		stamina_changed.emit(stamina, max_stamina)


func _ticks(seconds: float) -> int:
	return roundi(seconds * Engine.physics_ticks_per_second)
