extends SceneTree

const FIXTURES := "res://tests/fixtures/enemy_spawner/"
var checks := 0
var failures := 0
var started: Array[StringName] = []
var cleared: Array[StringName] = []
var shards := 0

func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ", label)

func _platform(center: Vector3, size: Vector3) -> void:
    var body := StaticBody3D.new()
    var shape := CollisionShape3D.new()
    var box := BoxShape3D.new()
    box.size = size
    shape.shape = box
    body.position = center
    body.add_child(shape)
    root.add_child(body)

func _initialize() -> void:
    await process_frame
    var script = load("res://actors/enemies/encounter_spawner.gd")
    var events := root.get_node("Events")
    var quests := root.get_node("Quests")
    quests.jump_to("ch1_river", "scouts")
    var save := root.get_node("Save")
    save.folder = "user://test_enemy_spawner_%d" % OS.get_process_id()
    var recorded: Array[String] = []
    events.flag_recorded.connect(func(key): recorded.append(key))
    events.encounter_started.connect(func(id): started.append(id))
    events.encounter_cleared.connect(func(id): cleared.append(id))
    events.item_collected.connect(func(id, amount):
        if id == &"ember_shard":
            shards += amount)

    _platform(Vector3(30, 1, 0), Vector3(100, 2, 100))
    _platform(Vector3(14, 11, -3), Vector3(6, 2, 6))
    _platform(Vector3(120, 59, 0), Vector3(20, 2, 20))
    var player := CharacterBody3D.new()
    player.add_to_group(&"player")
    player.position = Vector3(4.9, 2, 0)
    root.add_child(player)
    var missing = script.new()
    missing.data_path = FIXTURES + "missing.json"
    root.add_child(missing)

    var spawner = script.new()
    spawner.data_path = FIXTURES + "encounters.json"
    spawner.enemy_scene = load(FIXTURES + "enemy.tscn")
    spawner.position = Vector3(15, 2, -4)
    root.add_child(spawner)
    await physics_frame
    await physics_frame
    _check(started.is_empty(), "outside radius")
    player.position.x = 5
    await physics_frame
    _check(started == [&"scouts"] and spawner.get_child_count() == 1, "trigger once at radius")
    var first = spawner.get_child(0)
    _check(first.senses.noises.is_empty(), "first wave waits to be found")
    _check(first.configured and first.kind == &"raider" and first.encounter_id == &"scouts", "configured before ready")
    _check(first.global_position.distance_to(Vector3(14, 2, -3)) < 0.01, "world offset on cave floor beneath roof")
    events.actor_defeated.emit(&"raider", &"scouts")
    await physics_frame
    _check(spawner.get_child_count() == 1 and cleared.is_empty(), "unrelated defeat ignored")
    first.finish()
    await process_frame
    await physics_frame
    await physics_frame
    _check(spawner.get_child_count() == 2 and shards == 1, "second wave")
    for enemy in spawner.get_children():
        _check(enemy.senses.noises == ([player.global_position] as Array[Vector3]), "second wave knows where to look")
    spawner.get_child(0).health = 1
    events.player_kneeling.emit()
    spawner.get_child(1).finish()
    var partial: Dictionary = spawner.flags.snapshot()
    _check(cleared.is_empty() and shards == 2, "one fighter remains")
    events.player_kneeling.emit()
    await process_frame
    await process_frame
    await physics_frame
    _check(spawner.get_child_count() == 0 and started.size() == 1, "no restart while kneeling")
    events.player_restored.emit(&"camp")
    await physics_frame
    _check(started == [&"scouts", &"scouts"] and spawner.get_child_count() == 1, "restart once at wave one")
    spawner.get_child(0).finish()
    await process_frame
    await physics_frame
    await physics_frame
    _check(spawner.get_child(0).health == 100 and spawner.get_child(0).reward, "fresh health and outstanding reward")
    _check(not spawner.get_child(1).reward and shards == 2, "defeat on kneeling tick stays rewarded")
    spawner.get_child(1).finish()
    spawner.get_child(0).finish()
    _check(shards == 3 and cleared == [&"scouts"], "exactly three shards and one clear")
    _check(spawner.flags.contains("encounter/scouts"), "clear flag recorded")
    _check(recorded.count("encounter/scouts") == 1 and recorded.count("reward/scouts/0/0") == 1,
        "live save announces each clear and reward once")
    var snapshot: Dictionary = spawner.flags.snapshot()
    spawner.flags.restore(partial)
    quests.jump_to("ch1_river", "scouts")
    await process_frame
    await physics_frame
    await physics_frame
    _check(started.size() == 3 and spawner.get_child_count() == 1 and
        not spawner.get_child(0).reward, "older save restarts wave one without another shard")
    spawner.get_child(0).finish()
    await process_frame
    await physics_frame
    await physics_frame
    var stale = spawner.get_child(0)
    spawner.flags.restore(partial)
    events.player_restored.emit(&"camp")
    await process_frame
    await process_frame
    await physics_frame
    _check(started.size() == 4 and not is_instance_valid(stale) and spawner.get_child_count() == 1,
        "restore during wave two replaces old actors and starts wave one")
    if spawner.get_child_count() == 1:
        spawner.get_child(0).finish()
        await process_frame
        await physics_frame
        await physics_frame
    spawner.flags.restore(snapshot)
    events.player_restored.emit(&"camp")
    await process_frame
    await physics_frame
    await physics_frame
    _check(spawner.get_child_count() == 0 and cleared.size() == 1, "restored clear removes wave two silently")
    spawner.queue_free()
    await process_frame
    spawner = script.new()
    spawner.data_path = FIXTURES + "encounters.json"
    spawner.enemy_scene = load(FIXTURES + "enemy.tscn")
    spawner.flags = load("res://save/world_flags.gd").new()
    spawner.flags.restore(snapshot)
    root.add_child(spawner)
    await physics_frame
    await physics_frame
    _check(spawner.get_child_count() == 0, "saved clear respected")
    quests.jump_to("ch3_kishkindha", "duel")
    player.position.x = 60
    await physics_frame
    spawner.get_child(0).finish()
    for tick in 31:
        await physics_frame
    _check(cleared == [&"scouts", &"vali_duel"] and shards == 3, "yield without defeat clears duel")
    _check(missing.get_child_count() == 0, "absent world data is safe")
    player.position = Vector3(121, 60, 0)
    await physics_frame
    _check(started.back() == &"peak", "radius uses ground height when data y is far below terrain")
    _check(spawner.get_child(-1).global_position.distance_to(Vector3(122, 60, 0)) < 0.01,
        "high terrain fallback reaches above 50 metres")
    var previous = spawner.get_child(-1)
    events.player_restored.emit(&"peak")
    # Simulate a restart and a late defeat before the deletion queue drains.
    spawner._physics_process(1.0 / 60.0)
    var current = spawner.get_child(-1)
    previous.finish()
    _check(previous != current and not spawner.flags.contains("encounter/peak") and
        cleared.size() == 2, "late defeat cannot clear a restarted wave")
    current.finish()
    _check(spawner.flags.contains("encounter/peak") and cleared.size() == 3,
        "only the new fighter clears the restored encounter")
    if failures == 0:
        print("OK enemy_spawner ", checks)
    quit(int(failures > 0))
