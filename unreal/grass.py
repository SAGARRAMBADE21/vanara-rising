"""Step 4, run inside the Unreal editor: which grass and low plants grow on which ground. Unreal spreads them around the camera;
the land's material says where (see ground.py). Numbers: plants on 10 square metres, seen up to so many metres, smallest and largest size."""
import re

import unreal

HOME = "/Game/Plants"
assets = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
registry = unreal.AssetRegistryHelpers.get_asset_registry()
meshes = {str(a.asset_name): a for a in registry.get_assets_by_path("/Game", True) if str(a.asset_class_path.asset_name) == "StaticMesh"}
KINDS = {
    "Meadow": [("lowGrass_0[346]_", 40, 70, 0.6, 1.1), ("grass_0[23]_0[1-5]_", 3.5, 60, 0.7, 1.2), ("grass_0[59]_0[1-4]_", 0.8, 60, 0.8, 1.2),
               ("ground_(05|06|10|12)_", 6, 45, 0.9, 1.6), ("weed_plant_02_[abc]_", 1.5, 35, 1.5, 2.6)],
    "Woodland": [("lowGrass_0[1258]_", 28, 55, 0.7, 1.4), ("ground_(05|06|10|12|13)_", 30, 45, 1.1, 2.2), ("tropicalPlant_0[45]_", 0.9, 70, 0.6, 1.4),
                 ("nettle_plant_(tall|medium)_", 2.0, 45, 2.5, 4.5), ("fern_02_[abcd]$", 3.0, 55, 0.9, 1.7), ("calathea_orbifolia_01_[abc]$", 1.0, 50, 0.9, 1.8), ("dry_branches_medium_01_", 0.7, 50, 0.9, 1.8), ("bark_debris_01_", 0.5, 30, 0.8, 1.5), ("rottenLeaves_", 0.25, 45, 0.7, 1.1)],
    "Thicket": [("tropicalPlant_02_", 2.5, 120, 0.4, 1.25), ("tropicalPlant_03_", 2.0, 100, 0.6, 1.3), ("anthurium_botany_01_[abc]$", 2.0, 60, 0.9, 1.7),
                ("calathea_orbifolia_01_[abc]$", 2.0, 50, 0.9, 1.8)],
    "Cassia": [("tropicalPlant_01_", 2.2, 120, 0.4, 1.2), ("tropicalPlant_03_", 1.5, 100, 0.6, 1.2), ("fern_02_[abcd]$", 4.0, 55, 0.9, 1.7)],
    "Flowers": [("periwinkle_plant_0[1-4]_", 30, 60, 1.3, 2.4), ("lowGrass_0[1258]_", 25, 55, 0.6, 1.1), ("weed_plant_02_[abc]_", 2, 35, 1.5, 2.6)],
    "Rough": [("grass_0[1246]_0[1-6]_", 16, 60, 0.7, 1.3), ("lowGrass_0[68]_", 14, 60, 0.5, 1.0), ("weed_plant_02_[abc]_", 1.5, 35, 1.5, 2.6), ("shrub_03_[abcd]$", 7, 50, 1.4, 2.8),
              ("rock_moss_set_02_rock(08|10|12)", 0.35, 90, 0.12, 0.45)],
    "Beach": [("rock_moss_set_02_rock(07|08|09|10|12)", 2.2, 80, 0.08, 0.36), ("dry_branches_medium_01_", 0.5, 50, 0.8, 1.7), ("grass_0[59]_0[1-4]_", 3.0, 60, 0.5, 1.0), ("ground_(05|10)_", 2.5, 45, 1.0, 1.9),
              ("weed_plant_02_[abc]_", 0.8, 35, 1.5, 2.6)],
}
MOST = 5    # models for each line above: every model is loaded on its own, so many of them make the grass appear late


def span(low, high):
    x = unreal.FloatInterval()
    x.set_editor_properties(dict(min=low, max=high))
    return x


def whole(kind, value):
    x = kind()
    x.set_editor_property("default", value)
    return x


report = []
for name, rows in KINDS.items():
    path = f"{HOME}/{name}"
    grass = unreal.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, HOME, unreal.LandscapeGrassType, unreal.LandscapeGrassTypeFactory())
    varieties = []
    for want, count, far, small, large in rows:
        fits = [a for n, a in sorted(meshes.items()) if re.match(want, n)]
        found = [a.get_asset() for a in fits[::max(1, -(-len(fits) // MOST))]]
        tall = "tropical" in want
        each = count * 10 / max(1, len(found))  # Unreal counts per 10 x 10 m, whatever its label says
        for mesh in found:
            v = unreal.GrassVariety()
            v.set_editor_properties(dict(
                grass_mesh=mesh, grass_density=whole(unreal.PerPlatformFloat, each), grass_density_quality=whole(unreal.PerQualityLevelFloat, each),
                start_cull_distance=whole(unreal.PerPlatformInt, int(far * 70)), end_cull_distance=whole(unreal.PerPlatformInt, far * 100),
                start_cull_distance_quality=whole(unreal.PerQualityLevelInt, int(far * 70)), end_cull_distance_quality=whole(unreal.PerQualityLevelInt, far * 100),
                scaling=unreal.GrassScaling.UNIFORM, scale_x=span(small, large), random_rotation=True, align_to_surface=not tall, use_grid=False,
                cast_dynamic_shadow=tall or "grass_0" in want, cast_contact_shadow=not tall, affect_distance_field_lighting=False, receives_decals=False,
                weight_attenuates_max_scale=True, max_scale_weight_attenuation=0.5, instance_world_position_offset_disable_distance=2500 if tall else 1500))
            varieties.append(v)
        report.append(f"{name}: {len(found)} models for {want}")
    grass.set_editor_properties(dict(grass_varieties=varieties, enable_density_scaling=True))
    assets.save_loaded_asset(grass)
"; ".join(report)
