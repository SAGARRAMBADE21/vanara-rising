extends CharacterBody3D

signal out_of_fight(enemy: CharacterBody3D)

class Senses:
    var noises: Array[Vector3] = []

    func note(_id: int, position: Vector3) -> void:
        noises.append(position)

var kind: StringName
var encounter_id: StringName
var reward := true
var health := 100
var configured := false
var senses := Senses.new()

func _ready() -> void:
    configured = kind != &"" and encounter_id != &""

func finish() -> void:
    if kind != &"vali":
        Events.actor_defeated.emit(kind, encounter_id)
        if reward:
            Events.item_collected.emit(&"ember_shard", 1)
        queue_free.call_deferred()
    out_of_fight.emit(self)
