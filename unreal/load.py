"""Run inside the Unreal editor: loads the whole valley. After a start the editor shows only the actors that are always loaded."""
import unreal

world = unreal.WorldPartitionBlueprintLibrary
found = world.get_actor_descs()
found = next(x for x in found if isinstance(x, (list, unreal.Array))) if isinstance(found, tuple) else found
world.load_actors([d.guid for d in found])
[len(found), len(unreal.get_editor_subsystem(unreal.EditorActorSubsystem).get_all_level_actors())]
