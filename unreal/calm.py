"""Run inside the Unreal editor: switches the slowdown of an editor window in the background off, or on again. Off while pictures are taken."""
import unreal

settings = unreal.get_default_object(unreal.load_class(None, "/Script/UnrealEd.EditorPerformanceSettings"))
settings.set_editor_property("bThrottleCPUWhenNotForeground", not settings.get_editor_property("bThrottleCPUWhenNotForeground"))
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).editor_set_viewport_realtime(True)   # without this a window opened again shows only half-finished pictures
"slows down in the background: " + str(settings.get_editor_property("bThrottleCPUWhenNotForeground"))
