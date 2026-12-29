extends CharacterBody3D

const WORLD := 1
const PLAYER := 2
const ENEMY := 4
const SPEED := 19.0
const GRAVITY := 9.8
const DAMAGE := 24.0
const MAX_FLIGHT := 4.0

var _source: CharacterBody3D
var _target: CharacterBody3D
var _returned := false
var _elapsed := 0.0

func _ready() -> void:
    Events.player_kneeling.connect(queue_free)
    set_physics_process(false)

# Add to the world and set global_position at the throwing hand before launch.
func launch(thrower: CharacterBody3D, target: CharacterBody3D) -> void:
    _source = thrower
    _target = target
    _returned = false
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
    _elapsed += delta
    if is_queued_for_deletion() or _elapsed > MAX_FLIGHT or not _present(_source) or not _present(_target):
        queue_free()
        return
    var fall := Vector3.DOWN * GRAVITY * delta
    var collision := move_and_collide((velocity + fall * 0.5) * delta)
    velocity += fall
    $Rock.rotate_x(5.0 * delta)
    if not collision:
        return
    if collision.get_collider() == _target:
        var result := _impact()
        if result == &"parried" and not _returned and _present(_source) and _present(_target):
            var thrower := _source
            _source = _target
            _target = thrower
            _returned = true
            _aim()
            return
    queue_free()

func _present(actor: CharacterBody3D) -> bool:
    return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion()

func _impact() -> StringName:
    var hit := {
        "attacker": _source, "attacker_id": _source.get_instance_id(),
        "target_id": _target.get_instance_id(), "strike": &"boulder",
        "tick": Engine.get_physics_frames(), "position": global_position,
        "direction": velocity.normalized(), "surface": &"body", "heavy": true,
        "parryable": not _returned, "damage": DAMAGE, "poise": 30.0, "knockback": 6.0,
    }
    var result: StringName = _target.get_combatant().receive(hit)
    Events.combat_outcome.emit({
        "attacker_id": hit.attacker_id, "target_id": hit.target_id, "strike": hit.strike,
        "tick": hit.tick, "position": hit.position, "surface": hit.surface, "result": result,
        "damage": DAMAGE if result == &"hit" else 0.0, "heavy": hit.heavy,
    })
    return result
