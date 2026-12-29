extends "res://tests/places_stage.gd"
## Single rules on flat ground: facts, double use, gates, travel, checkpoints, markers, loads in the middle of things.

const LIST := [
	{"id": "offer", "type": "interact", "target": "sun_offering", "at": [0, 0], "chapter": "ch1_river", "steps": ["pray", "branch", "courtyard"], "prop": "x", "hold": 0.5, "anim": "pray", "cinematic": "vow"},
	{"id": "bell", "type": "interact", "at": [500, 0], "chapter": "", "steps": [], "prompt": "Ring"},
	{"id": "wide", "type": "zone", "target": "great_branch", "at": [0, 0], "chapter": "", "steps": [], "radius": 30},
	{"id": "court", "type": "zone", "target": "rishyamuka_court", "at": [200, 0], "chapter": "ch1_river", "steps": ["courtyard"], "radius": 10},
	{"id": "start", "type": "checkpoint", "at": [100, 0], "chapter": "ch1_river", "steps": [], "yaw": 0, "mood": "dawn"},
	{"id": "fruit", "type": "collect", "item": "mango", "at": [300, 0], "chapter": "", "steps": [], "radius": 1.5, "spots": [[300, 0], [320, 0], [340, 0]]},
	{"id": "stones", "type": "collect", "item": "stone", "at": [400, 0], "chapter": "", "steps": [], "radius": 1.5, "spots": [[400, 0], [420, 0]], "texts": ["first", "second"]},
	{"id": "door", "type": "gate", "prop": "x", "at": [600, 0], "yaw": 90, "chapter": "", "steps": [], "opens": {"step": "courtyard"}},
	{"id": "flagged", "type": "gate", "prop": "x", "at": [650, 0], "yaw": 0, "chapter": "", "steps": [], "opens": {"flag": "ch1/scouts"}},
	{"id": "on", "type": "travel", "prompt": "Go", "at": [700, 0], "to": [900, 0], "yaw": 90, "mood": "forest", "chapter": "", "steps": [], "after": "ch1_river"},
	{"id": "down", "type": "travel", "prompt": "Enter", "at": [750, 0], "to": [0, -300, 0], "yaw": 0, "mood": "cave", "chapter": "ch5_cave", "steps": []},
	{"id": "lamp", "type": "interact", "target": "cave_lamp", "at": [0, -304, -70], "chapter": "ch5_cave", "steps": ["lamps"]},
	{"id": "matanga_forest", "type": "zone", "at": [910, 0], "chapter": "ch2_forest", "steps": ["enter"], "radius": 5},
	{"id": "vision", "type": "cinematic", "target": "vision_ashoka", "at": [4000, 40, 0], "chapter": "ch6_sampati", "steps": ["vision"], "cinematic": "vision_ashoka", "radius": 40},
	{"id": "ch6_sampati", "type": "talk", "at": [1000, 0], "chapter": "ch6_sampati", "steps": ["sampati"], "dialogue": "ch6_sampati", "people": [{"model": "sampati", "anim": "sit", "yaw": 0, "offset": [1, 1]}], "cinematic": "after_talk"},
]
const AWAY := Vector3(-900, 10, 0)


func _initialize() -> void:
	await process_frame
	set_stage()
	world = Fakes.FlatWorld.new()
	root.add_child(world)
	list = LIST
	fights = [{"id": "scouts", "position": [200, 10, 0]}]
	save.new_game()
	build(AWAY)
	close_dialogue()
	await ticks(3)
	await _test_use()
	await _test_zone()
	await _test_items()
	await _test_gates()
	await _test_checkpoint()
	await _test_travel()
	await _test_cave_marker()
	await _test_same_spot()
	await _test_talk_and_vision()
	await _test_long_film()
	await _test_nobody_plays()
	finish("places_rules")


func _jump(chapter: String, step: String) -> void:
	quests.jump_to(chapter, step)
	close_dialogue()
	await ticks(3)


func _child(id: String) -> Node:
	return places.get_node_or_null(id)


func _test_use() -> void:
	await go(Vector3(0, 10, 0))
	save_game()
	check(use("sun_offering"), "the offering is there")
	check(not player.control, "no control while the hands are busy")
	use("sun_offering")
	await ticks(10)
	await load_game(player.position)
	check(player.control, "a load in the middle of the action frees the player")
	await ticks(60)
	check(times("used/sun_offering") == 0 and not save.flags.contains("place/offer"), "the interrupted offering did not happen")
	use("sun_offering")
	await ticks(33)
	events.player_kneeling.emit()
	await ticks(60)
	check(times("film/vow") == 0 and times("used/sun_offering") == 0, "kneeling before the cinematic takes it back")
	use("sun_offering")
	use("sun_offering")
	await ticks(33)
	check(player.control and times("used/sun_offering") == 0, "the cinematic comes before the step ends")
	for i in 60:
		use("sun_offering")
		await physics_frame
	check(times("film/vow") == 1 and times("used/sun_offering") == 1, "used once, one cinematic")
	check(save.flags.contains("place/offer"), "the use is a fact")
	check(_child("offer") != null and not use("sun_offering"), "it stays to be seen, but not to be used")
	await go(Vector3(500, 10, 0))
	check(use("bell"), "an optional thing")
	await ticks(3)
	check(times("used/bell") == 1 and not use("bell"), "an optional thing works once")


func _test_zone() -> void:
	# The step `branch` began while the player stood in its zone.
	check(step_id() == "courtyard", "a step whose zone the player is already in ends, now " + step_id())
	var entered := times("zone/great_branch")
	await go(Vector3(5, 10, 0))
	await ticks(10)
	check(times("zone/great_branch") == entered + 1, "one entry for one visit")
	await go(AWAY)
	await go(Vector3(5, 10, 0))
	check(times("zone/great_branch") == entered + 2, "a second visit is a second entry")
	await go(Vector3(0, 60, 0))
	await go(Vector3(0, 60, 0))
	check(times("zone/great_branch") == entered + 2, "high above is outside")


func _test_items() -> void:
	await go(Vector3(300, 10, 0))
	await ticks(5)
	check(times("item/mango") == 1, "one mango")
	save_game()
	await go(Vector3(320, 10, 0))
	check(times("item/mango") == 2, "two mangoes")
	await load_game(AWAY)
	check(_child("fruit") != null and _child("fruit").get_child_count() == 2, "after the load the second mango is back, the first is not")
	await go(Vector3(300, 10, 0))
	check(times("item/mango") == 2, "the first mango never counts again")
	await go(Vector3(320, 10, 0))
	await go(Vector3(340, 10, 0))
	check(times("item/mango") == 4 and _child("fruit") == null, "nothing is left of an empty place")
	await go(Vector3(420, 10, 0))
	check(times("toast/second") == 1 and times("toast/first") == 0, "a stone shows its own line")
	check(save.flags.contains("place/stones/1") and not save.flags.contains("place/stones/0"), "a stone keeps its own fact")


func _test_gates() -> void:
	check(_child("door") == null and save.flags.contains("place/door"), "a gate opens when its step begins")
	var wall := _child("flagged")
	check(wall != null and not wall.find_children("*", "StaticBody3D", true, false).is_empty(), "a closed gate is solid")
	save_game(2)
	save.flags.record("ch1/scouts")
	await ticks(120)
	check(_child("flagged") == null and not is_instance_valid(wall), "a flag opens a gate, and it is gone after a while")
	save_game()
	await load_game(AWAY)
	check(_child("flagged") == null, "it stays open after a load")
	await load_game(AWAY, 2)
	check(_child("flagged") != null, "an older save has it closed")


func _test_checkpoint() -> void:
	var dawns := times("mood/dawn")
	await go(Vector3(100, 10, 0))
	check(times("checkpoint/start") == 1, "reached once")
	check(times("mood/dawn") == dawns, "the mood belongs to the step after the start of the chapter")
	await load_game(player.position, 0)
	await ticks(5)
	check(times("checkpoint/start") == 1, "a load on the spot is not a new visit")
	await go(AWAY)
	await _jump("ch1_river", "pray")
	dawns = times("mood/dawn")
	await go(Vector3(100, 10, 0))
	check(times("checkpoint/start") == 2 and times("mood/dawn") == dawns + 1, "the start of the chapter brings its mood")


func _test_travel() -> void:
	check(_child("on") == null, "no travel before the chapter is over")
	await _jump("ch2_forest", "enter")
	await go(Vector3(700, 10, 0))
	var forests := times("mood/forest")
	check(use("on"), "travel after the chapter")
	await ticks(20)
	check(not player.control and player.position.x == 700.0, "first the fade")
	await ticks(100)
	check(player.position == Vector3(900, 10, 0) and is_equal_approx(player.yaw, PI / 2), "moved and turned")
	check(player.control and times("mood/forest") == forests + 1, "control and mood")
	await go(Vector3(700, 10, 0))
	check(use("on"), "a second time")
	await ticks(10)
	events.player_kneeling.emit()
	await ticks(100)
	check(player.control and player.position.x == 700.0, "kneeling stops the travel")
	check(places._cover.color.a == 0.0, "the screen is clear again")


func _test_cave_marker() -> void:
	await _jump("ch5_cave", "lamps")
	await go(AWAY)
	await ticks(12)
	check(markers[-1] == [Vector3(750, 10, 0), true], "from the land the marker shows the way into the cave")
	check(places.marker_position(&"cave_lamp") == Vector3(0, -304, -70), "the lamp itself is in the cave")
	await go(Vector3(0, -300, 0))
	await ticks(12)
	check(markers[-1] == [Vector3(0, -304, -70), true], "in the cave it shows the lamp")
	await _jump("ch2_forest", "enter")
	await go(Vector3(690, 10, 0))
	await ticks(12)
	check(_child("on") != null and markers[-1][0] == Vector3(910, 10, 0), "a shortcut on the land does not take the marker from the target")
	check(places.marker_position(&"scouts") == Vector3(200, 10, 0), "fights answer with their position")


func _test_same_spot() -> void:
	await go(AWAY)
	await _jump("ch1_river", "courtyard")
	await ticks(12)
	var before := markers.size()
	await go(Vector3(200, 10, 0))
	await ticks(12)
	check(step_id() == "scouts" and markers.size() == before + 1, "a new step at the same spot shows its marker once")
	check(markers[-1] == [Vector3(200, 10, 0), true], "at the same spot")


func _test_long_film() -> void:
	await ticks(40)  # the last cinematic of the test before
	film_ticks = 100
	await _jump("ch6_sampati", "vision")
	await ticks(80)
	check(step_id() == "vision", "a cinematic that plays is never cut short")
	await ticks(60)
	check(step_id() == "wings", "its end ends the step")
	film_ticks = 5


func _test_talk_and_vision() -> void:
	await _jump("ch6_sampati", "sampati")
	await go(Vector3(1000, 10, 0))
	check(use("ch6_sampati"), "someone to talk to")
	use("ch6_sampati")
	check(dialogue.active() and times("talk/ch6_sampati") == 1, "asked once while the talk goes on")
	while step_id() == "sampati" and dialogue.active():
		dialogue.advance()
	check(step_id() == "vision", "the talk ends the step")
	await ticks(60)
	check(dialogue.active(), "the vision has its own words first")
	check(times("film/vision_ashoka") == 0, "the vision waits for the dialogue")
	close_dialogue()
	await ticks(80)
	check(times("film/after_talk") == 1 and times("film/vision_ashoka") == 1, "then both cinematics, one after the other")
	check(step_id() == "wings", "the vision ends its step")
	check(markers[-1][1] == true, "marker shown")
	await _jump("ch6_sampati", "vision")
	await ticks(12)
	check(markers[-1][1] == false, "no marker, none shown")


func _test_nobody_plays() -> void:
	film_answers = false
	save.new_game()
	build(AWAY)
	close_dialogue()
	await ticks(3)
	await go(Vector3(0, 10, 0))
	heard.clear()
	use("sun_offering")
	await ticks(120)
	check(times("used/sun_offering") == 1, "without cinematics the game still goes on")
	heard.clear()
	await _jump("ch6_sampati", "vision")
	await ticks(150)
	check(step_id() == "wings", "an event without its cinematic ends as well")
	check(times("film/vision_ashoka") == 1 and times("story/vision_ashoka") == 1, "asked once, told once")
