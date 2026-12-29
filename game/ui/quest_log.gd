extends RefCounted
## The only place in the interface that knows the shape of Quests.chapters().
## Anything missing or unknown counts as still ahead, so that it gives nothing away.


## The chapters up to the current one: [{title, steps: [{text, done}]}]. Later steps are left out.
static func so_far(quests: Node) -> Array[Dictionary]:
	var log: Array[Dictionary] = []
	for chapter in _reached(quests.call("chapters") if quests and quests.has_method("chapters") else null):
		var steps: Array[Dictionary] = []
		for step in _reached(chapter.get("steps")):
			steps.append({"text": str(step.get("text", "")), "done": step["state"] == "done"})
		log.append({"title": str(chapter.get("title", "")), "steps": steps})
	return log


## The text of the current step, from what so_far() answered. Empty when none is under way.
static func objective(chapters: Array[Dictionary]) -> String:
	if chapters.is_empty() or chapters[-1]["steps"].is_empty() or chapters[-1]["steps"][-1]["done"]:
		return ""
	return chapters[-1]["steps"][-1]["text"]


static func _reached(list: Variant) -> Array[Dictionary]:
	var reached: Array[Dictionary] = []
	if list is Array:
		for part: Variant in list:
			if part is Dictionary and str(part.get("state")) in ["done", "current"]:
				reached.append(part)
	return reached
