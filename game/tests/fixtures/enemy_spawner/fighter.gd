extends CharacterBody3D

var response := &"hit"
var hits: Array[Dictionary] = []

func get_combatant() -> Node:
    return self

func receive(hit: Dictionary) -> StringName:
    hits.append(hit.duplicate())
    return response
