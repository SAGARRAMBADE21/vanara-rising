class_name EncounterSpawner
extends Node3D

const ENEMY_SCENE := "res://actors/enemies/enemy.tscn"
const QUESTS := "res://data/quests.json"
const ARROW_TIMEOUT := 30  # Places passes over an unplayed cinematic after 30 ticks.
const WORLD := 1

class Encounter:
    var id: StringName
    var center: Vector3
    var radius: float
    var waves: Array
    var flag: String
    var requires_step: bool
    var wave := -1
    var remaining := 0

var data_path := "res://data/encounters.json"
var enemy_scene: PackedScene
var flags: WorldFlags
var _use_save := false
var _encounters: Array[Encounter] = []
var _kneeling := false
var _duel: Encounter
var _arrow_started := false
var _arrow_finished_tick := -1
var _wait_ticks := 0

func _ready() -> void:
    if not FileAccess.file_exists(data_path):
        return
    var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(data_path))
    if not data is Array:
        push_warning("Expected an array of encounters in " + data_path)
        return
    if not enemy_scene:
        enemy_scene = load(ENEMY_SCENE)
    _use_save = flags == null
    if _use_save:
        flags = Save.flags
    var targets := {}
    var quests: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(QUESTS))
    for chapter: Dictionary in quests.chapters:
        for step: Dictionary in chapter.steps:
            if step.type == "clear":
                targets[StringName(step.target)] = true
    var seen := {}
    for row: Dictionary in data:
        var fight := Encounter.new()
        fight.id = row.id
        if seen.has(fight.id) or row.waves.is_empty() or row.waves.has([]):
            continue
        seen[fight.id] = true
        fight.requires_step = targets.has(fight.id)
        fight.center = _vector(row.position)
        fight.radius = row.radius
        fight.waves = row.waves
        fight.flag = row.get("flag", "encounter/" + str(fight.id))
        _encounters.append(fight)
    Events.player_kneeling.connect(_reset)
    Events.player_restored.connect(_restore)
    Events.cinematic_started.connect(_cinematic_started)
    Events.cinematic_finished.connect(_cinematic_finished)

func _physics_process(_delta: float) -> void:
    if _kneeling or _encounters.is_empty():
        return
    var player := get_tree().get_first_node_in_group(&"player") as Node3D
    if not player:
        return
    for fight in _encounters:
        if fight.remaining > 0 or flags.contains(fight.flag):
            continue
        if fight == _duel and fight.wave == fight.waves.size() - 1:
            _wait_for_arrow()
            continue
        if fight.wave == -1:
            var offset := player.global_position - fight.center
            if Vector2(offset.x, offset.z).length_squared() > fight.radius * fight.radius:
                continue
            if fight.requires_step:
                var step := Quests.current()
                if step.get("type") != "clear" or step.get("target") != fight.id:
                    continue
            if player.global_position.distance_to(_ground(fight.center)) > fight.radius:
                continue
            if fight.id == &"vali_duel":
                _duel = fight
            Events.encounter_started.emit(fight.id)
        _next_wave(fight, player.global_position)

func _next_wave(fight: Encounter, player_at: Vector3) -> void:
    fight.wave += 1
    var wave: Array = fight.waves[fight.wave]
    fight.remaining = wave.size()
    for slot in wave.size():
        var entry: Dictionary = wave[slot]
        # Equal kinds in the same wave must have independent rewards across retries.
        var reward_key := "reward/%s/%d/%d" % [fight.id, fight.wave, slot]
        var enemy = enemy_scene.instantiate()
        enemy.kind = StringName(entry.kind)
        enemy.encounter_id = fight.id
        enemy.reward = not flags.contains(reward_key)
        enemy.position = to_local(_ground(fight.center + _vector(entry.offset)))
        enemy.out_of_fight.connect(_finished.bind(fight, reward_key), CONNECT_ONE_SHOT)
        add_child(enemy)
        if fight.wave > 0:  # The first wave waits to be found, the others come looking.
            enemy.senses.note(EnemySenses.NOISE, player_at)

func _finished(enemy: Node, fight: Encounter, reward_key: String) -> void:
    # A final hit can pay out during the tick in which kneeling cancelled the wave.
    if enemy.kind != &"vali":
        flags.record(reward_key)
    if fight.wave == -1 or enemy.is_queued_for_deletion():
        return
    fight.remaining -= 1
    if fight.remaining == 0 and fight.wave == fight.waves.size() - 1 and fight != _duel:
        _clear(fight)

func _clear(fight: Encounter) -> void:
    fight.wave = -1
    flags.record(fight.flag)
    Events.encounter_cleared.emit(fight.id)

# Places can request the arrow before Vali signals out_of_fight.
func _cinematic_started(id: StringName) -> void:
    if _duel and id == &"vali_arrow":
        _arrow_started = true

func _cinematic_finished(id: StringName) -> void:
    if _duel and id == &"vali_arrow":
        _arrow_finished_tick = Engine.get_physics_frames()

func _wait_for_arrow() -> void:
    if _arrow_finished_tick >= 0:
        # abort() also emits finished. A restore in the same tick cancels this clear.
        if Engine.get_physics_frames() <= _arrow_finished_tick:
            return
    elif _arrow_started:
        return
    else:
        _wait_ticks += 1
        if _wait_ticks <= ARROW_TIMEOUT:
            return
    var fight := _duel
    _cancel_duel()
    _clear(fight)

func _cancel_duel() -> void:
    _duel = null
    _arrow_started = false
    _arrow_finished_tick = -1
    _wait_ticks = 0

func _reset() -> void:
    _kneeling = true
    _cancel_duel()
    for enemy in get_children():
        if enemy.has_signal(&"out_of_fight"):
            enemy.queue_free()
    for fight in _encounters:
        fight.wave = -1
        fight.remaining = 0

func _restore(_checkpoint_id: StringName) -> void:
    _reset()
    if _use_save:
        flags = Save.flags
    _kneeling = false

func _ground(point: Vector3) -> Vector3:
    # Look below a cave ceiling first. Some outdoor markers omit the terrain height.
    var ray := PhysicsRayQueryParameters3D.create(
        point + Vector3.UP * 2.0, point + Vector3.DOWN * 150.0, WORLD)
    var space := get_world_3d().direct_space_state
    var hit := space.intersect_ray(ray)
    if hit.is_empty():
        ray.from = point + Vector3.UP * 250.0
        hit = space.intersect_ray(ray)
    return hit.get("position", point)

func _vector(values: Array) -> Vector3:
    return Vector3(values[0], values[1], values[2])
