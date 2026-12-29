extends SceneTree

var checks := 0
var failures := 0
var scene: PackedScene
var boss
var player
var outcomes: Array[Dictionary] = []

func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ", label)

func _fighter(layer: int, point: Vector3) -> CharacterBody3D:
    var actor := load("res://tests/fixtures/enemy_spawner/fighter.gd").new() as CharacterBody3D
    actor.collision_layer = layer
    actor.position = point
    var collider := CollisionShape3D.new()
    collider.shape = CapsuleShape3D.new()
    collider.position.y = 1.0
    actor.add_child(collider)
    root.add_child(actor)
    return actor

func _throw() -> CharacterBody3D:
    outcomes.clear()
    player.hits.clear()
    boss.hits.clear()
    var stone = scene.instantiate()
    root.add_child(stone)
    stone.global_position = boss.global_position + Vector3.UP * 2
    stone.launch(boss, player)
    return stone

func _wait_for_impact(stone: CharacterBody3D) -> void:
    for tick in 100:
        await physics_frame
        if not is_instance_valid(stone) or stone.is_queued_for_deletion():
            return
    _check(false, "projectile did not resolve")

func _initialize() -> void:
    await process_frame
    scene = load("res://actors/enemies/boulder.tscn")
    var events := root.get_node("Events")
    events.combat_outcome.connect(func(outcome): outcomes.append(outcome))
    boss = _fighter(4, Vector3.ZERO)
    player = _fighter(2, Vector3(0, 0, -6))
    await physics_frame
    for result in [&"hit", &"blocked", &"dodged", &"ignored"]:
        player.response = result
        await _wait_for_impact(_throw())
        _check(player.hits.size() == 1 and boss.hits.is_empty(), str(result) + " consumes projectile")
        _check(outcomes.size() == 1 and outcomes[0].result == result and
            (outcomes[0].damage > 0) == (result == &"hit"), str(result) + " outcome")

    player.response = &"parried"
    var counter := _throw()
    boss.position.x = 2.0
    await _wait_for_impact(counter)
    _check(player.hits.size() == 1 and player.hits[0].parryable, "counterable incoming hit")
    _check(boss.hits.size() == 1 and boss.hits[0].attacker == player and
        not boss.hits[0].parryable and boss.hits[0].damage > 0, "counter follows moved thrower")
    _check(outcomes.size() == 2 and outcomes[0].result == &"parried" and
        outcomes[1].target_id == boss.get_instance_id() and outcomes[1].result == &"hit", "both outcomes")
    boss.position.x = 0.0

    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(5, 5, 0.04)
    shape.shape = box
    wall.add_child(shape)
    wall.position.z = -3.0
    root.add_child(wall)
    await physics_frame
    await _wait_for_impact(_throw())
    _check(player.hits.is_empty() and outcomes.is_empty(), "thin world obstacle blocks throw")
    wall.queue_free()
    await process_frame
    var missed := _throw()
    player.position.x = 5.0
    for tick in 250:
        await physics_frame
    _check(not is_instance_valid(missed) and outcomes.is_empty(), "sidestep avoids projectile and miss expires")
    player.position.x = 0.0
    var cancelled := _throw()
    events.player_kneeling.emit()
    await _wait_for_impact(cancelled)
    _check(player.hits.is_empty(), "kneeling clears projectiles")
    var orphan := _throw()
    boss.queue_free()
    await _wait_for_impact(orphan)
    _check(player.hits.is_empty(), "removed thrower cancels projectile")
    if failures == 0:
        print("OK enemy_boulder ", checks)
    quit(int(failures > 0))
