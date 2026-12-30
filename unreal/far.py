"""Run inside the Unreal editor: sets the mountains of land/far.py around the valley. They are only seen from afar, so they have no collision."""
import glob
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
SOURCE, HOME = os.path.join(ROOT, "ground", "work", "far"), "/Game/Far"
assets, edit = unreal.EditorAssetLibrary, unreal.MaterialEditingLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
builder = unreal.get_editor_subsystem(unreal.StaticMeshEditorSubsystem)


def bring(files, folder):
    tasks = []
    for f in files:
        t = unreal.AssetImportTask()
        for k, v in dict(filename=f, destination_path=folder, automated=True, replace_existing=True, save=False).items():
            t.set_editor_property(k, v)
        tasks.append(t)
    tools.import_asset_tasks(tasks)
    return [p for t in tasks for p in t.get_editor_property("imported_object_paths")]


picture = unreal.load_asset(HOME + "/far_c") if assets.does_asset_exist(HOME + "/far_c") else None
done = picture and os.path.getmtime(unreal.SystemLibrary.get_system_path(picture)) > os.path.getmtime(os.path.join(SOURCE, "far_c.tga"))  # then only the material is made again
if not done:
    for a in actors.get_all_level_actors():
        if a.get_actor_label().startswith("Far "):
            actors.destroy_actor(a)
    if assets.does_directory_exist(HOME):
        assets.delete_directory(HOME)
    bring([os.path.join(SOURCE, n) for n in ("far_c.tga", "far_n.tga")], HOME)
colour, bump = unreal.load_asset(HOME + "/far_c"), unreal.load_asset(HOME + "/far_n")
if not done:
    bump.set_editor_property("srgb", False)
for t in () if done else (colour, bump):
    t.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_BC7)
    t.set_editor_property("address_x", unreal.TextureAddress.TA_CLAMP)
    t.set_editor_property("address_y", unreal.TextureAddress.TA_CLAMP)
    assets.save_loaded_asset(t)

m = unreal.load_asset(HOME + "/Mountains") if done else tools.create_asset("Mountains", HOME, unreal.Material, unreal.MaterialFactoryNew())
edit.delete_all_material_expressions(m)
m.set_editor_property("tangent_space_normal", False)
m.set_editor_property("used_with_nanite", True)


def node(kind, x, y, **values):
    n = edit.create_material_expression(m, kind, x, y)
    for k, v in values.items():
        n.set_editor_property(k, v)
    return n


def named(name):
    i = unreal.CustomInput()
    i.set_editor_property("input_name", name)
    return i


place = node(unreal.MaterialExpressionWorldPosition, -900, 0)
at = node(unreal.MaterialExpressionCustom, -650, 0, code="return (P.xy / 100 + float2(8571, 9714)) / 20000;", inputs=[named("P")], output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT2, description="Place on the 20 km map")
edit.connect_material_expressions(place, "", at, "P")
c = node(unreal.MaterialExpressionTextureSample, -350, -150, texture=colour)
n = node(unreal.MaterialExpressionTextureSample, -350, 200, texture=bump, sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_LINEAR_COLOR)
edit.connect_material_expressions(at, "", c, "UVs")
edit.connect_material_expressions(at, "", n, "UVs")
turn = node(unreal.MaterialExpressionCustom, -80, 200, code="return normalize(N * 2 - 1);", inputs=[named("N")], output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT3, description="Which way the ground faces")
edit.connect_material_expressions(n, "RGB", turn, "N")
snow = node(unreal.MaterialExpressionCustom, 150, -100, preamble=open(os.path.join(ROOT, "unreal", "snow.hlsl"), encoding="utf8").read(), description="Snow on the high parts",
            code="float3 at = P / 100;\nreturn lerp(C, VrSnowColour, VrSnow(at, N, max(length(ddx(at)), length(ddy(at)))));", inputs=[named("C"), named("N"), named("P")], output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT3)
near = node(unreal.MaterialExpressionTruncateLWC, -650, -300)
edit.connect_material_expressions(place, "", near, "")
for giver, pin, name in ((c, "RGB", "C"), (turn, "", "N"), (near, "", "P")):
    if not edit.connect_material_expressions(giver, pin, snow, name):
        raise RuntimeError("snow not connected: " + name)
edit.connect_material_property(snow, "", unreal.MaterialProperty.MP_BASE_COLOR)
edit.connect_material_property(turn, "", unreal.MaterialProperty.MP_NORMAL)
edit.connect_material_property(node(unreal.MaterialExpressionConstant, -80, 350, r=0.92), "", unreal.MaterialProperty.MP_ROUGHNESS)
edit.connect_material_property(node(unreal.MaterialExpressionConstant, -80, 430, r=0.2), "", unreal.MaterialProperty.MP_SPECULAR)
edit.recompile_material(m)
assets.save_loaded_asset(m)

if not done:
    bring(sorted(glob.glob(SOURCE + "/tile_*.glb")), HOME)
report = []
for path in () if done else sorted(assets.list_assets(HOME, True)):
    mesh = unreal.load_asset(path)
    if not isinstance(mesh, unreal.StaticMesh):
        continue
    nanite = mesh.get_editor_property("nanite_settings")
    nanite.set_editor_property("enabled", True)
    mesh.set_editor_property("nanite_settings", nanite)
    build = builder.get_lod_build_settings(mesh, 0)
    build.set_editor_property("distance_field_resolution_scale", 0.0)   # too large for it, and light never needs it so far away
    builder.set_lod_build_settings(mesh, 0, build)
    mesh.set_material(0, m)
    assets.save_loaded_asset(mesh)
    a = actors.spawn_actor_from_object(mesh, unreal.Vector(0, 0, 0))
    a.set_actor_label("Far " + mesh.get_name())
    a.set_editor_property("is_spatially_loaded", False)
    part = a.get_component_by_class(unreal.StaticMeshComponent)
    part.set_collision_enabled(unreal.CollisionEnabled.NO_COLLISION)
    box = mesh.get_bounding_box()
    report.append([mesh.get_name(), [round(v / 100) for v in (box.min.x, box.min.y, box.min.z, box.max.x, box.max.y, box.max.z)]])
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
report or "material made again"
