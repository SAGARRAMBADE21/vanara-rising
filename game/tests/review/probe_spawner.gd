extends SceneTree
const F := "res://tests/fixtures/enemy_spawner/"
var started: Array = []; var cleared: Array = []; var shards := 0; var player; var ev
func ticks(n: int): 
	for i in n: await physics_frame
func slab(p: Vector3, size: Vector3):
	var b := StaticBody3D.new(); var c := CollisionShape3D.new(); var x := BoxShape3D.new()
	x.size = size; c.shape = x; b.add_child(c); b.position = p; root.add_child(b); return b
func make(rows: Array, flags = null):
	var path := "user://probe.json"
	var f := FileAccess.open(path, FileAccess.WRITE); f.store_string(JSON.stringify(rows)); f.close()
	started.clear(); cleared.clear(); shards = 0
	var s = load("res://actors/enemies/encounter_spawner.gd").new()
	s.data_path = path; s.enemy_scene = load(F + "enemy.tscn")
	s.flags = flags if flags else load("res://save/world_flags.gd").new()
	root.add_child(s); return s
func row(id: String, pos: Array, waves: Array) -> Dictionary:
	return {"id": id, "position": pos, "radius": 10, "waves": waves, "flag": "encounter/" + id}
const R := {"kind":"raider","offset":[2,0,0]}
func _initialize():
	await process_frame
	ev = root.get_node("Events")
	ev.encounter_started.connect(func(i): started.append(i))
	ev.encounter_cleared.connect(func(i): cleared.append(i))
	ev.item_collected.connect(func(_i, n): shards += n)
	player = CharacterBody3D.new(); player.add_to_group(&"player"); root.add_child(player)
	print("--- A cave: floor y=0, rock above y=10..12, data y=0, player inside")
	var floor_ = slab(Vector3(0,-1,0), Vector3(100,2,100)); var roof = slab(Vector3(0,11,0), Vector3(100,2,100))
	await ticks(2)
	var s = make([row("watcher",[0,0,0],[[R]])]); await ticks(3)
	print("spawned at y ", s.get_child(0).global_position.y)
	s.free(); roof.free()
	print("--- B data y not on the ground: terrain y=30, data y=0")
	floor_.position.y = 29; player.position = Vector3(1,30,0); await ticks(2)
	s = make([row("hill",[0,0,0],[[R]])]); await ticks(5)
	print("player 1 m away on the map, radius 10: started ", started); s.free()
	print("--- B2 terrain y=60, data y=0, player at y 5 so it starts")
	floor_.position.y = 59; player.position = Vector3(1,5,0); await ticks(2)
	s = make([row("hill",[0,0,0],[[R]])]); await ticks(5)
	print("started ", started, " enemy y ", s.get_child(0).global_position.y if s.get_child_count() else "none", " (ground is 60)"); s.free()
	floor_.position.y = -1; player.position = Vector3.ZERO; await ticks(2)
	print("--- C enemy dies in the same tick after player kneels")
	s = make([row("c",[0,0,0],[[R]])]); await ticks(3)
	var e = s.get_child(0); ev.player_kneeling.emit(); e.finish(); await ticks(3)
	ev.player_restored.emit(&"camp"); await ticks(3)
	print("shards before retry ", shards, " reward flag on respawn ", s.get_child(0).reward)
	s.get_child(0).finish(); print("shards for one enemy slot ", shards, " facts ", s.flags.snapshot().facts); s.free()
	print("--- D save loaded mid fight (no kneel)")
	var w2 := [[R],[R,R]]
	s = make([row("d",[0,0,0],w2)]); var clean: Dictionary = s.flags.snapshot(); await ticks(3)
	s.get_child(0).finish(); await ticks(3)
	s.get_child(0).finish(); await ticks(2)
	s.flags.restore(clean); player.position = Vector3(500,0,0); ev.player_restored.emit(&"camp"); await ticks(5)
	print("after load, player 500 m away: enemies left ", s.get_child_count(), " wave ", s._encounters[0].wave, " remaining ", s._encounters[0].remaining)
	for c in s.get_children(): if not c.is_queued_for_deletion(): c.finish()
	print("cleared ", cleared, " with wave 1 never fought since load, facts ", s.flags.snapshot().facts); s.free()
	print("--- D2 load a save where it is already cleared, mid fight")
	player.position = Vector3.ZERO
	s = make([row("d",[0,0,0],[[R]])]); await ticks(3)
	s.flags.restore({"version":1,"facts":["encounter/d"]}); ev.player_restored.emit(&"camp"); await ticks(5)
	print("enemies left ", s.get_child_count()); if s.get_child_count(): s.get_child(0).finish()
	print("cleared emitted ", cleared); s.free()
	print("--- F enemy freed without out_of_fight")
	s = make([row("f",[0,0,0],[[R]])]); await ticks(3); s.get_child(0).queue_free(); await ticks(30)
	print("children ", s.get_child_count(), " remaining ", s._encounters[0].remaining, " cleared ", cleared); s.free()
	print("--- G kneel and restore in the same frame")
	s = make([row("g",[0,0,0],[[R,R]])]); await ticks(3); ev.player_kneeling.emit(); ev.player_restored.emit(&"camp"); await ticks(5)
	print("children ", s.get_child_count(), " remaining ", s._encounters[0].remaining); s.free()
	print("--- H empty wave / missing field")
	s = make([row("h",[0,0,0],[[R],[]])]); await ticks(5); print("started ", started, " children ", s.get_child_count()); s.free()
	print("--- I cave whose floor rises 3 m where the enemy stands, data y right at the centre")
	var step = slab(Vector3(6,1.5,0), Vector3(4,3,4)); roof = slab(Vector3(0,11,0), Vector3(100,2,100)); await ticks(2)
	s = make([row("i",[0,0,0],[[{"kind":"raider","offset":[6,0,0]}]])]); await ticks(3)
	print("enemy y ", s.get_child(0).global_position.y, " (floor there is 3, roof top 12)"); s.free(); step.free(); roof.free()
	print("--- J old enemy dies in the tick in which a load restarts the fight")
	s = make([row("j",[0,0,0],[[R]])]); await ticks(3); var old = s.get_child(0)
	ev.player_restored.emit(&"camp"); s._physics_process(1.0 / 60.0); old.finish()
	print("cleared ", cleared, " while alive: ", s.get_children().filter(func(c): return not c.is_queued_for_deletion() and c != old).size()); s.free()
	print("--- K repeated cycles: kneel in each wave 20 times")
	s = make([row("k",[0,0,0],[[R],[R,R]])]); await ticks(3)
	for i in 20:
		if i % 2: s.get_child(0).finish(); await ticks(3)
		ev.player_kneeling.emit(); await ticks(2); ev.player_restored.emit(&"camp"); await ticks(3)
	print("children ", s.get_child_count(), " shards ", shards, " cleared ", cleared)
	while cleared.is_empty():
		for c in s.get_children(): if not c.is_queued_for_deletion(): c.finish()
		await ticks(3)
	print("shards ", shards, " (3 slots) cleared ", cleared); s.free()
	print("--- L contract cave: hall floor -308, roof above, land at y 60 overhead")
	floor_.free(); slab(Vector3(-40,-309,-130), Vector3(30,2,60)); slab(Vector3(-15,-307.5,-130), Vector3(20,5,60)); slab(Vector3(-30,-294,-130), Vector3(80,2,80)); slab(Vector3(0,59,0), Vector3(400,2,400))
	player.position = Vector3(-30,60,-130); await ticks(2)
	s = make([row("watcher",[-30,-308,-130],[[{"kind":"watcher","offset":[-4,0,0]},{"kind":"raider","offset":[12,0,0]},{"kind":"raider","offset":[12,3,0]}]])]); await ticks(5)
	print("player on the land above: started ", started)
	player.position = Vector3(-32,-308,-130); await ticks(3)
	print("player in the hall: started ", started, " y of watcher / raider on a 3 m ledge with offset y 0 / same with offset y 3: ", s.get_children().map(func(e): return snappedf(e.global_position.y, 0.1)), " (floor -308, ledge -305, roof top -293)"); s.free()
	quit()
