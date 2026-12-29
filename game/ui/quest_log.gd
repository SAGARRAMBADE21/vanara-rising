extends RefCounted
## The only place in the interface that knows the shapes Quests answers with.
## They are not settled yet, so anything missing or unknown counts as nothing to show.


## The chapters up to the current one: [{title, steps: [{text, done}]}]. Later steps are left out.
static func so_far(quests: Node) -> Array[Dictionary]:
	var nothing: Array[Dictionary] = []
	if not quests or not quests.has_method("chapters") or not quests.has_method("current"):
		return nothing
	var now: Variant = quests.call("current")
	var chapters: Variant = quests.call("chapters")
	if not now is Dictionary or not chapters is Array:
		return nothing
	var log: Array[Dictionary] = []
	for chapter: Variant in chapters:
		if not chapter is Dictionary or not chapter.has("id"):
			continue
		var here: bool = str(chapter["id"]) == str(now.get("chapter_id", ""))
		var steps := _steps(chapter.get("steps"), str(now.get("step_id", "")) if here else "")
		if here and (steps.is_empty() or steps[-1]["done"]):
			steps.clear()  # an unknown step: better none than all of them
		log.append({"title": str(chapter.get("title", "")), "steps": steps})
		if here:
			return log
	return nothing  # an unknown chapter must not give the whole story away


## The text of the current step, from what so_far() answered.
static func objective(chapters: Array[Dictionary]) -> String:
	if chapters.is_empty() or chapters[-1]["steps"].is_empty():
		return ""
	return chapters[-1]["steps"][-1]["text"]


static func _steps(from: Variant, current: String) -> Array[Dictionary]:
	var steps: Array[Dictionary] = []
	if from is Array:
		for step: Variant in from:
			if step is Dictionary:
				var done := current.is_empty() or str(step.get("id", "")) != current
				steps.append({"text": str(step.get("text", "")), "done": done})
				if not done:
					break
	return steps
