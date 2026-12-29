extends CharacterBody3D

signal out_of_fight(enemy: CharacterBody3D)

var kind: StringName
var encounter_id: StringName
var reward := true
var health := 100
var configured := false

func _ready() -> void:
    configured = kind != &"" and encounter_id != &""

func finish() -> void:
    if kind != &"vali":
        Events.actor_defeated.emit(kind, encounter_id)
        if reward:
            Events.item_collected.emit(&"ember_shard", 1)
        queue_free.call_deferred()
    out_of_fight.emit(self)
