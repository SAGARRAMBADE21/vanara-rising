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
    if layer == 2:
        actor.rotation.y = PI
    var collider := CollisionShape3D.new()
    collider.shape = CapsuleShape3D.new()
    collider.position.y = 1.0
    actor.add_child(collider)
    root.add_child(actor)
    return actor

func _throw() -> CharacterBody3D:
    outcomes.clear()
    player.combatant.revive()
    boss.combatant.revive()
    var stone = scene.instantiate()
    root.add_child(stone)
    stone.global_position = boss.global_position + Vector3.UP * 2
    stone.launch(boss, player)
    return stone

func _defend(stone: CharacterBody3D, dodge := false) -> void:
    # Wait for the incoming stone to enter the nine-tick counter window.
    for tick in 20:
        await physics_frame
        if stone.global_position.z < -4.0:
            break
    if dodge:
        player.combatant.start_dodge()
    else:
        player.combatant.set_guard(true)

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
    boss.combatant.surface = &"armor"
    player = _fighter(2, Vector3(0, 0, -6))
    await physics_frame
    for result in [&"hit", &"blocked", &"dodged", &"ignored"]:
        var stone := _throw()
        player.combatant.immune = result == &"ignored"
        if result == &"blocked":
            player.combatant.set_guard(true)
        elif result == &"dodged":
            await _defend(stone, true)
        await _wait_for_impact(stone)
        _check(player.combatant.health == (76 if result == &"hit" else 100) and
            boss.combatant.health == 100, str(result) + " consumes projectile")
        _check(outcomes.size() == 1 and outcomes[0].result == result and
            (outcomes[0].damage > 0) == (result == &"hit"), str(result) + " outcome")
        if result == &"hit":
            _check(outcomes.size() == 1 and absf(outcomes[0].position.z + 5.5) < 0.03,
                "contact lies on the front of the player's capsule")

    player.combatant.immune = false
    var bystander = _fighter(4, Vector3(1, 0, -3))
    var counter := _throw()
    boss.position.x = 2.0
    await _defend(counter)
    await _wait_for_impact(counter)
    _check(player.combatant.health == 100 and boss.combatant.is_staggered(), "counter staggers thrower")
    _check(boss.combatant.health == 76, "counter follows moved thrower")
    _check(outcomes.size() == 2 and outcomes[0].result == &"parried" and
        outcomes[1].target_id == boss.get_instance_id() and outcomes[1].result == &"hit" and
        outcomes[1].attacker_id == player.get_instance_id() and outcomes[1].surface == &"armor" and
        outcomes[1].strike == &"boulder" and outcomes[1].damage == 24, "both outcomes")
    _check(bystander.combatant.health == 100 and boss.combatant.health == 76, "return passes through another enemy")
    boss.position.x = 0.0

    var wall := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = Vector3(5, 5, 0.04)
    shape.shape = box
    wall.add_child(shape)
    wall.position.z = -3.0
    var obstructed := _throw()
    await _defend(obstructed)
    root.add_child(wall)
    await _wait_for_impact(obstructed)
    _check(outcomes.size() == 1 and outcomes[0].result == &"parried" and
        boss.combatant.health == 100, "wall stops returning boulder")
    await physics_frame
    await _wait_for_impact(_throw())
    _check(outcomes.is_empty(), "thin world obstacle blocks throw")
    wall.collision_layer = 64
    await physics_frame
    await _wait_for_impact(_throw())
    _check(outcomes.is_empty(), "a climbable wall blocks the throw too")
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
    _check(outcomes.is_empty(), "kneeling clears projectiles")
    var stopped := _throw()
    await physics_frame
    boss.combatant.receive({"attacker": player.combatant, "strike": AttackDef.new(),
        "damage": 500.0, "position": boss.position})
    await _wait_for_impact(stopped)
    _check(outcomes.is_empty() and player.combatant.health == 100, "no hit during the throwing boss's fade")
    var orphan := _throw()
    boss.free()
    await physics_frame
    await physics_frame
    _check(not is_instance_valid(orphan) or orphan.is_queued_for_deletion(), "freed thrower cancels projectile")
    boss = _fighter(4, Vector3.ZERO)
    var lost := _throw()
    player.free()
    await physics_frame
    await physics_frame
    _check(not is_instance_valid(lost) or lost.is_queued_for_deletion(), "freed target cancels projectile")
    if failures == 0:
        print("OK enemy_boulder ", checks)
    quit(int(failures > 0))
