extends CharacterBody3D

var combatant: Combatant

func _ready() -> void:
    combatant = Combatant.new()
    combatant.team = &"vanara" if collision_layer == 2 else &"rakshasa"
    add_child(combatant)

func get_combatant() -> Combatant:
    return combatant
