extends CharacterBody3D

const WORLD := 1 | 64  # Solid ground and climbable faces.
const PLAYER := 2
const ENEMY := 4
const SPEED := 19.0
const GRAVITY := 9.8
const MAX_FLIGHT := 4.0

var _source: CharacterBody3D
var _target: CharacterBody3D
var _returned := false
var _elapsed := 0.0
var _tick := 0

func _ready() -> void:
    Events.player_kneeling.connect(queue_free)
    set_physics_process(false)

# Add to the world and set global_position at the throwing hand before launch.
func launch(thrower: CharacterBody3D, target: CharacterBody3D) -> void:
    _source = thrower
    _target = target
    _returned = false
    _tick = 0
    _aim()
    reset_physics_interpolation()
    set_physics_process(true)

func _aim() -> void:
    _elapsed = 0.0
    collision_mask = WORLD | (ENEMY if _returned else PLAYER)
    # Aim once per leg so a sidestep can evade the throw.
    var offset := _target.global_position + Vector3.UP - global_position
    var duration := maxf(offset.length() / SPEED, 1.0 / 60.0)
    velocity = offset / duration + Vector3.UP * (0.5 * GRAVITY * duration)

func _physics_process(delta: float) -> void:
    _tick += 1
    _elapsed += delta
    if is_queued_for_deletion() or _elapsed > MAX_FLIGHT or not _present(_source) or not _present(_target):
        queue_free()
        return
    var fall := Vector3.DOWN * GRAVITY * delta
    var collision := move_and_collide((velocity + fall * 0.5) * delta)
    # Retain world collisions and spend the rest of this tick's travel past bystanders.
    while _returned and collision and collision.get_collider() != _target:
        var body := collision.get_collider() as PhysicsBody3D
        if not body or body.collision_layer & WORLD:
            break
        add_collision_exception_with(body)
        collision = move_and_collide(collision.get_remainder())
    velocity += fall
    $Rock.rotate_x(5.0 * delta)
    if not collision:
        return
    if collision.get_collider() == _target:
        var result := _impact(collision.get_position())
        if result == &"parried" and not _returned and _present(_source) and _present(_target):
            var thrower := _source
            _source = _target
            _target = thrower
            _returned = true
            _aim()
            return
    queue_free()

func _present(actor: Variant) -> bool:
    return (is_instance_valid(actor) and actor.is_inside_tree() and
        not actor.is_queued_for_deletion() and not actor.get_combatant().is_defeated())

func _impact(contact: Vector3) -> StringName:
    var strike := AttackDef.new()
    strike.id = &"boulder"
    strike.heavy = true
    strike.parryable = not _returned
    strike.damage = 24.0
    strike.poise = 30.0
    strike.knockback = 6.0
    var target: Combatant = _target.get_combatant()
    var hit := {
        "attacker": _source.get_combatant(), "strike": strike,
        "damage": strike.damage, "position": contact,
    }
    var outcome := {
        "attacker_id": _source.get_instance_id(), "target_id": _target.get_instance_id(),
        "strike": strike.id, "tick": _tick, "position": contact,
        "surface": target.surface, "heavy": strike.heavy,
    }
    var result := target.receive(hit)
    outcome.result = result
    outcome.damage = hit.damage if result == &"hit" else 0.0
    Events.combat_outcome.emit(outcome)
    return result
