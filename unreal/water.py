"""Step 2, run inside the Unreal editor: river, lake and stream on the beds that land/water.py cut."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
plan = json.load(open(os.path.join(ROOT, "land", "water.json")))
half = json.load(open(os.path.join(ROOT, "land", "valley.json")))["size"] // 2
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
WATER = "/Water/Materials/WaterSurface/"
# Absorption: how far red, green and blue light get (cm) and a factor; Scattering: how milky the water is
COLOURS = {"Absorption": (22, 50, 50, 2.2), "Scattering": (1, 1, 1, 0.03), "Water Albedo": (0.30, 0.46, 0.38, 0.18)}
CALM = {"Default Near Normal Strength": 0.12, "Default Distant Normal Strength": 0.16, "Default Distant Normal StrengthB": 0.12}


def look(parent, name, numbers):
    """Our own copy of one of Unreal's water materials: dark blue-green mountain water."""
    path = "/Game/Water/" + name
    m = unreal.load_asset(path) if unreal.EditorAssetLibrary.does_asset_exist(path) else unreal.AssetToolsHelpers.get_asset_tools().create_asset(
        name, "/Game/Water", unreal.MaterialInstanceConstant, unreal.MaterialInstanceConstantFactoryNew())
    edit = unreal.MaterialEditingLibrary
    edit.set_material_instance_parent(m, unreal.load_asset(WATER + parent))
    for k, v in COLOURS.items():
        edit.set_material_instance_vector_parameter_value(m, k, unreal.LinearColor(*v))
    for k, v in numbers.items():
        edit.set_material_instance_scalar_parameter_value(m, k, v)
    edit.update_material_instance(m)
    unreal.EditorAssetLibrary.save_loaded_asset(m)
    return m


def spot(x, y, z):
    return unreal.Vector((x - half) * 100, (y - half) * 100, z * 100)


for a in actors.get_all_level_actors():
    if isinstance(a, (unreal.WaterBody, unreal.WaterZone)):
        actors.destroy_actor(a)

zone = actors.spawn_actor_from_class(unreal.WaterZone, unreal.Vector(0, 0, 0))
zone.set_actor_label("Water zone")
zone.set_editor_property("zone_extent", unreal.Vector2D(406400, 406400))
zone.set_editor_property("render_target_resolution", unreal.IntPoint(2048, 2048))
zone.set_editor_property("half_precision_texture", False)  # the stream starts 350 m above the lake
zone.get_component_by_class(unreal.BoxComponent).set_visibility(False)  # its outline showed as a dark line over the far shore


def body(kind, label, points, closed):
    """A water body whose outline or course runs through the points."""
    a = actors.spawn_actor_from_class(kind, points[0])
    a.set_actor_label(label)
    c = a.get_component_by_class(unreal.WaterBodyComponent)
    c.set_editor_property("affects_landscape", False)
    c.set_water_zone_override(zone)  # without this the zone does not know the body and draws nothing
    s = c.get_water_spline()
    s.set_closed_loop(closed, False)
    s.set_spline_points(points, unreal.SplineCoordinateSpace.WORLD, True)
    s.k2_synchronize_and_broadcast_data_change()
    return a, c, s


def river(name, label, speed):
    line = plan[name]
    a, c, s = body(unreal.WaterBodyRiver, label, [spot(p["x"], p["y"], p["z"]) for p in line], False)
    for i, p in enumerate(line):
        c.set_river_width_at_spline_input_key(i, p["width"] * 100)
        c.set_river_depth_at_spline_input_key(i, p["depth"] * 100)
        c.set_water_velocity_at_spline_input_key(i, speed)
    c.set_water_material(RIVER)
    c.set_lake_transition_material(MEETING)
    finish(c, s)
    return s


def finish(c, s):
    """Unreal builds the drawn shape only after a property change, not after the points were set by a script."""
    s.k2_synchronize_and_broadcast_data_change()
    c.set_editor_property("shape_dilation", 1024.0)


RIVER = look("Water_Material_River", "River", {})
MEETING = look("Transitions/Water_Material_River_To_Lake_Transition", "RiverMeetsLake", CALM)
STILL = look("Water_Material_Lake", "Lake", CALM)
made = [river("river_in", "River above the lake", 110), river("river_out", "River below the lake", 110), river("stream", "Stream", 260)]
lake = plan["lake"]
a, c, s = body(unreal.WaterBodyLake, "Lake", [spot(x, y, lake["z"]) for x, y in lake["shore"]], True)
c.set_water_material(STILL)
waves = unreal.new_object(unreal.GerstnerWaterWaves, a)
maker = unreal.new_object(unreal.GerstnerWaterWaveGeneratorSimple, waves)
for k, v in dict(num_waves=12, seed=3, min_wavelength=90.0, max_wavelength=700.0, min_amplitude=0.3, max_amplitude=2.2, wind_angle_deg=35.0, direction_angular_spread_deg=70.0).items():
    maker.set_editor_property(k, v)
waves.set_editor_property("gerstner_wave_generator", maker)
a.set_water_waves(waves)
finish(c, s)
for x in actors.get_all_level_actors():
    if "WaterBrushManager" in x.get_actor_label():  # would press the water into the land a second time
        actors.destroy_actor(x)
levels.save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
[[m.get_number_of_spline_points() for m in made], s.get_number_of_spline_points(), sorted(x.get_actor_label() for x in actors.get_all_level_actors() if not isinstance(x, unreal.LandscapeProxy)), str(c.get_water_waves())]
