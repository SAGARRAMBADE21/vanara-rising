"""Run inside the Unreal editor: loads the whole valley. After a start the editor shows only the actors that are always loaded."""
import unreal

world = unreal.WorldPartitionBlueprintLibrary
found = world.get_actor_descs()
found = next(x for x in found if isinstance(x, (list, unreal.Array))) if isinstance(found, tuple) else found
world.load_actors([d.guid for d in found])
for zone in unreal.GameplayStatics.get_all_actors_of_class(unreal.get_editor_subsystem(unreal.UnrealEditorSubsystem).get_editor_world(), unreal.WaterZone):
    zone.get_component_by_class(unreal.BoxComponent).set_visibility(False)  # its frame is a red line across the valley; the setting does not survive a restart
[len(found), len(unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors())]
