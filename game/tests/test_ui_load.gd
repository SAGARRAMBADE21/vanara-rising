extends SceneTree
## No script of the interface may preload a scene. Godot 4.8 can stop for ever when such a script is
## loaded with load_threaded_request(): the worker that compiles it holds the script cache while it
## waits for the preloaded scene, and a second worker that took over that scene needs the same cache
## for the scene's own script. It depends on timing, so this looks for the cause, not for the stall.

const FOLDER := "res://ui"


func _initialize() -> void:
	var preloads := RegEx.create_from_string("preload\\(\\s*[\"'][^\"']+\\.t?scn[\"']")
	var seen := 0
	var failed := 0
	for file in DirAccess.get_files_at(FOLDER):
		if file.get_extension() != "gd":
			continue
		seen += 1
		for hit in preloads.search_all(FileAccess.get_file_as_string(FOLDER.path_join(file))):
			failed += 1
			print("FAIL %s: %s) can stop a load in the background; load() it when it is needed" % [file, hit.get_string()])
	if not seen:
		failed += 1
		print("FAIL no scripts in ", FOLDER)
	if not failed:
		print("OK ui_load %d" % seen)
	quit(1 if failed else 0)
