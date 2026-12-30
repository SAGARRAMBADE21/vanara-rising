"""Step 5, run inside the Unreal editor: sun, air, clouds, mist over the water, exposure and colours for the open level."""
import json
import math
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
water = json.load(open(os.path.join(ROOT, "land", "water.json")))

levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)


def one(kind, label, at=(0, 0, 0), turn=(0, 0, 0)):
    """The actor with this label, made if it is missing. turn is pitch, yaw, roll."""
    for a in actors.get_all_level_actors():
        if a.get_actor_label() == label:
            actors.destroy_actor(a)
    a = actors.spawn_actor_from_class(kind, unreal.Vector(*at), unreal.Rotator(roll=turn[2], pitch=turn[0], yaw=turn[1]))
    a.set_actor_label(label)
    return a


# 18 degrees high; of all directions tried this one lights the most of the valley floor (about 70 of 100 parts), and from the side
sun = one(unreal.DirectionalLight, "Sun", (0, 0, 150000), (-18, -142, 0))
c = sun.get_component_by_class(unreal.DirectionalLightComponent)
c.set_mobility(unreal.ComponentMobility.MOVABLE)
c.set_editor_property("intensity", 90000.0)  # lux, clear daylight
c.set_editor_property("atmosphere_sun_light", True)
c.set_editor_property("light_source_angle", 0.8)        # soft shadow edges from high trees
c.set_editor_property("volumetric_scattering_intensity", 0.38)  # more than this turns the view towards the sun into yellow haze
c.set_editor_property("enable_light_shaft_bloom", True)
c.set_editor_property("bloom_scale", 0.04)
one(unreal.SkyAtmosphere, "Air")
sky = one(unreal.SkyLight, "Skylight", (0, 0, 60000)).get_component_by_class(unreal.SkyLightComponent)
sky.set_mobility(unreal.ComponentMobility.MOVABLE)
sky.set_editor_property("real_time_capture", True)
one(unreal.VolumetricCloud, "Clouds")
fog = one(unreal.ExponentialHeightFog, "Mist", (0, 0, 2000)).get_component_by_class(unreal.ExponentialHeightFogComponent)
fog.set_editor_property("fog_density", 0.0028)
fog.set_editor_property("fog_height_falloff", 0.05)
low = fog.get_editor_property("second_fog_data")        # a thin layer that lies on the valley floor
low.set_editor_properties(dict(fog_density=0.016, fog_height_falloff=0.9, fog_height_offset=-1500.0))
fog.set_editor_property("second_fog_data", low)
fog.set_editor_property("enable_volumetric_fog", True)
fog.set_editor_property("volumetric_fog_scattering_distribution", 0.12)
fog.set_editor_property("volumetric_fog_distance", 9000.0)


def mist(label, x, y, z, radius, **values):
    """A ball of fog; x, y, z in metres on the height map."""
    f = one(unreal.LocalFogVolume, label, ((x - 2032) * 100, (y - 2032) * 100, z * 100))
    f.set_actor_scale3d(unreal.Vector(radius / 5, radius / 5, radius / 5))
    f.get_component_by_class(unreal.LocalFogVolumeComponent).set_editor_properties(values)


for a in actors.get_all_level_actors():
    if a.get_actor_label().startswith("Water mist"):
        actors.destroy_actor(a)
# a veil lies on the water: height_fog_falloff 100 thins it out over one radius, 2000 over a 20th of it (15 m on the lake)
veil = dict(radial_fog_extinction=0.0, height_fog_extinction=4.0, height_fog_offset=0.0, fog_phase_g=0.35, fog_albedo=unreal.LinearColor(1.0, 0.97, 0.92, 1))
shore = water["lake"]["shore"]
xs, ys = [p[0] for p in shore], [p[1] for p in shore]
mist("Water mist lake", sum(xs) / len(xs), sum(ys) / len(ys), water["lake"]["z"], 300, height_fog_falloff=2000.0, **veil)
count = 0
for name in ("river_in", "river_out"):
    last = None
    for p in water[name]:
        if last is None or math.hypot(p["x"] - last["x"], p["y"] - last["y"]) > 260:
            count, last = count + 1, p
            mist(f"Water mist {count}", p["x"], p["y"], p["z"], 160, height_fog_falloff=1200.0, **veil)
spray = dict(height_fog_extinction=0.0, fog_phase_g=0.2, fog_albedo=unreal.LinearColor(0.96, 0.98, 1.0, 1))
fall = json.load(open(os.path.join(ROOT, "land", "fall.json")))["points"]
foot, ledge = fall[13 * 170 + 6], fall[13 * 100 + 6]
mist("Fall mist foot", foot[0], foot[1], foot[2] + 10, 75, radial_fog_extinction=2.2, **spray)
mist("Fall mist ledge", ledge[0], ledge[1], ledge[2] + 6, 45, radial_fog_extinction=1.2, **spray)
look = one(unreal.PostProcessVolume, "Look")
look.set_editor_property("unbound", True)
grade = look.get_editor_property("settings")
part = lambda r, g, b, w: unreal.Vector4(r, g, b, w)
for name, value in {
        "auto_exposure_min_brightness": 11.0, "auto_exposure_max_brightness": 14.5, "auto_exposure_bias": -0.55,
        "local_exposure_highlight_contrast_scale": 0.75, "local_exposure_shadow_contrast_scale": 0.8,  # sky and shade both keep their detail
        # colour grading: golden light against cool green-blue shade, a little more contrast and fuller colours
        "white_temp": 6350.0, "color_contrast": part(1.0, 1.0, 1.0, 1.12), "color_saturation": part(1.0, 1.0, 1.0, 1.10),
        "color_gain_shadows": part(0.90, 1.0, 1.10, 1.0), "color_saturation_shadows": part(1.0, 1.0, 1.0, 0.94),
        "color_gain_highlights": part(1.08, 1.0, 0.88, 1.0),
        "bloom_intensity": 0.3, "vignette_intensity": 0.35, "film_grain_intensity": 0.08}.items():
    grade.set_editor_property("override_" + name, True)
    grade.set_editor_property(name, value)
look.set_editor_property("settings", grade)
levels.save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
sorted(a.get_actor_label() for a in actors.get_all_level_actors() if not isinstance(a, unreal.LandscapeProxy))
