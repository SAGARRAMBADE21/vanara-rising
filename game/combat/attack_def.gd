class_name AttackDef
extends Resource
## One strike as data. Shared between everyone who uses it, so never change it at run time.

@export var id: StringName
## Physics ticks.
@export var windup := 12
@export var active := 5
@export var recovery := 16
@export var damage := 10.0
@export var stamina := 0.0
## Metres from the hand to the middle of the striking sphere, and the size of that sphere.
@export var reach := 0.8
@export var radius := 0.5
## Measures `reach` from the middle of the body instead, for a shock all around it.
@export var from_body := false
## Metres per second given to the one who is pushed.
@export var knockback := 3.0
@export var poise := 10.0
@export var heavy := false
@export var parryable := true
@export var anim: StringName = &"attack_1"
## Metres the controller moves the body forward during the strike.
@export var lunge := 0.0
