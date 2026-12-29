extends SceneTree

const DUEL := &"vali_duel"
const ARROW := &"vali_arrow"
const FLAG := "encounter/vali_duel"
const PATROLS := ["snow_patrol", "west_patrol", "ridge_patrol"]

var checks := 0
var failures := 0
var events: Node
var quests: Node
var save: Node
var spawner: Node
var player := CharacterBody3D.new()
var starts: Array[StringName] = []
var clears: Array[StringName] = []
var words := 0
var fresh: Dictionary

func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ", label)

func _initialize() -> void:
    await process_frame
    events = root.get_node("Events")
    quests = root.get_node("Quests")
    save = root.get_node("Save")
    save.folder = "user://test_enemy_spawner_quests_%d" % OS.get_process_id()
    fresh = save.flags.snapshot()
    events.encounter_started.connect(func(id): starts.append(id))
    events.encounter_cleared.connect(func(id): clears.append(id))
    events.dialogue_requested.connect(func(id):
        if id == &"ch3_vali_last_words":
            words += 1)
    player.add_to_group(&"player")
    root.add_child(player)
    spawner = load("res://actors/enemies/encounter_spawner.gd").new()
    spawner.enemy_scene = load("res://tests/fixtures/enemy_spawner/enemy.tscn")
    root.add_child(spawner)
    var centers := {}
    for row: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/encounters.json")):
        centers[row.id] = Vector3(row.position[0], row.position[1], row.position[2])
    await physics_frame
    for id in centers:
        player.position = centers[id]
        await physics_frame
        _check(starts.has(id) == (id in PATROLS), "before quests: " + id)
    _check(starts.size() == 3, "all three patrols start freely")

    quests.jump_to("ch1_river", "courtyard")
    player.position = centers.scouts
    await physics_frame
    _check(starts.size() == 3, "a reach step does not activate scouts")
    quests.jump_to("ch1_river", "scouts")
    player.position = centers.vali_duel
    await physics_frame
    _check(starts.size() == 3, "a different clear step does not activate Vali")
    var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/quests.json"))
    for chapter: Dictionary in data.chapters:
        for step: Dictionary in chapter.steps:
            if step.type != "clear":
                continue
            player.position = centers[step.target]
            quests.jump_to(chapter.id, step.id)
            await physics_frame
            _check(starts.count(step.target) == 1, "active step starts " + step.target)
            if step.target == "watcher":
                _check(is_equal_approx(spawner.get_child(-1).global_position.y, -308.0), "Watcher uses cave height")
    _check(starts.size() == 11, "eight quest encounters and three patrols")

    player.position = centers.vali_duel
    await _restart_duel()
    var count := starts.size()
    spawner.get_child(-1).finish()
    events.story_event.emit(ARROW)
    events.cinematic_started.emit(ARROW)
    events.cinematic_finished.emit(&"vow")
    for tick in 35:
        await physics_frame
    events.story_event.emit(&"unrelated")
    _check(starts.size() == count and spawner.get_child_count() == 1, "no second wave while waiting")
    _check(_pending(), "no early flag, dialogue or clear during a long cinematic")
    events.cinematic_finished.emit(ARROW)
    await physics_frame
    await physics_frame
    events.cinematic_finished.emit(ARROW)
    await physics_frame
    _check(_complete(), "arrow finishes before last words, exactly once")

    await _restart_duel()
    events.story_event.emit(ARROW)
    events.cinematic_started.emit(ARROW)
    events.cinematic_finished.emit(ARROW)
    await physics_frame
    _check(_pending(), "instant cinematic alone cannot clear the fight")
    spawner.get_child(-1).finish()
    await physics_frame
    _check(_complete(), "instant cinematic before yield is remembered")

    await _restart_duel()
    spawner.get_child(-1).finish()
    events.story_event.emit(ARROW)
    events.cinematic_started.emit(ARROW)
    events.player_kneeling.emit()
    events.cinematic_finished.emit(ARROW)
    for tick in 32:
        await physics_frame
    _check(_pending() and spawner.get_child_count() == 0, "kneeling cancels the wait")

    await _restart_duel()
    spawner.get_child(-1).finish()
    events.cinematic_started.emit(ARROW)
    # Cinematics.abort emits finished immediately before a load.
    events.cinematic_finished.emit(ARROW)
    events.player_restored.emit(&"camp")
    await physics_frame
    await physics_frame
    _check(_pending() and spawner.get_child_count() == 1, "abort and restore keep the duel playable")
    spawner.get_child(-1).finish()
    events.story_event.emit(ARROW)
    for tick in 30:
        await physics_frame
    _check(_pending(), "allow the cinematic its full startup window")
    await physics_frame
    _check(_complete(), "missing cinematic player cannot stall the quest")
    if failures == 0:
        print("OK enemy_spawner_quests ", checks)
    quit(int(failures > 0))

func _restart_duel() -> void:
    save.flags.restore(fresh)
    quests.jump_to("ch3_kishkindha", "duel")
    clears.clear()
    words = 0
    events.player_restored.emit(&"camp")
    await process_frame
    await physics_frame
    await physics_frame
    _check(spawner.get_child_count() == 1 and spawner.get_child(-1).kind == &"vali", "fresh duel")

func _pending() -> bool:
    return not save.flags.contains(FLAG) and clears.is_empty() and words == 0 and quests.current().id == "duel"

func _complete() -> bool:
    return save.flags.contains(FLAG) and clears == [DUEL] and words == 1 and quests.current().id == "crown"
