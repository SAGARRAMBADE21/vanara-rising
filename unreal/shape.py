"""Step 1, run inside the Unreal editor: a new streaming level with our valley at its real size, and a sky to see it by."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
LEVEL = "/Game/Maps/Valley"
info = json.load(open(os.path.join(ROOT, "land", "valley.json")))
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
lands = unreal.get_editor_subsystem(unreal.LandscapeEditorSubsystem)

if unreal.EditorAssetLibrary.does_asset_exist(LEVEL):
    levels.load_level(LEVEL)
elif not levels.new_level(LEVEL, True):
    raise RuntimeError("the level was not made")

for old in lands.get_landscapes():
    lands.delete_landscape(old)
land = lands.create_landscape(
    unreal.Vector(0, 0, info["location_z_cm"]), unreal.Rotator(0, 0, 0),
    unreal.Vector(info["scale_x"], info["scale_y"], info["scale_z"]),
    unreal.IntPoint(info["components"], info["components"]), info["sections"], info["quads"], None, 4)
land.set_actor_label("Land")
lands.import_heightmap_from_file(land, "Layer", os.path.join(ROOT, "land", "valley.png"))


def one(kind, label, at=(0, 0, 0), turn=(0, 0, 0)):
    """The actor with this label, made if it is missing. turn is pitch, yaw, roll."""
    for a in actors.get_all_level_actors():
        if a.get_actor_label() == label:
            actors.destroy_actor(a)
    a = actors.spawn_actor_from_class(kind, unreal.Vector(*at), unreal.Rotator(roll=turn[2], pitch=turn[0], yaw=turn[1]))
    a.set_actor_label(label)
    return a


sun = one(unreal.DirectionalLight, "Sun", (0, 0, 150000), (-24, -52, 0))
c = sun.get_component_by_class(unreal.DirectionalLightComponent)
c.set_mobility(unreal.ComponentMobility.MOVABLE)
c.set_editor_property("intensity", 90000.0)  # lux, clear daylight
c.set_editor_property("atmosphere_sun_light", True)
one(unreal.SkyAtmosphere, "Air")
sky = one(unreal.SkyLight, "Skylight", (0, 0, 60000)).get_component_by_class(unreal.SkyLightComponent)
sky.set_mobility(unreal.ComponentMobility.MOVABLE)
sky.set_editor_property("real_time_capture", True)
one(unreal.VolumetricCloud, "Clouds")
fog = one(unreal.ExponentialHeightFog, "Mist", (0, 0, 2000)).get_component_by_class(unreal.ExponentialHeightFogComponent)
fog.set_editor_property("fog_density", 0.006)
fog.set_editor_property("fog_height_falloff", 0.08)
fog.set_editor_property("volumetric_fog", True)
look = one(unreal.PostProcessVolume, "Look")
look.set_editor_property("unbound", True)
grade = look.get_editor_property("settings")
for name, value in {"auto_exposure_min_brightness": 11.0, "auto_exposure_max_brightness": 15.0, "auto_exposure_bias": 0.5}.items():
    grade.set_editor_property("override_" + name, True)
    grade.set_editor_property(name, value)
look.set_editor_property("settings", grade)
levels.save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
print("LAND", lands.get_landscape_resolution(land), land.get_actor_location(), land.get_actor_scale3d())
