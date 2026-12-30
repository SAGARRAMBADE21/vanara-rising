"""Step 2, waterfall, run inside the Unreal editor: the sheets of water from land/fall.json, their material and the mist at the foot."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
plan = json.load(open(os.path.join(ROOT, "land", "fall.json")))
half = json.load(open(os.path.join(ROOT, "land", "ground.json")))["size"] // 2
levels = unreal.get_editor_subsystem(unreal.LevelEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
assets = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
edit = unreal.MaterialEditingLibrary
HOME = "/Game/Water"

for a in actors.get_all_level_actors():
    if a.get_actor_label().startswith("Fall"):
        actors.destroy_actor(a)
for name in ("Fall", "FallWater"):
    if assets.does_asset_exist(f"{HOME}/{name}"):
        assets.delete_asset(f"{HOME}/{name}")

task = unreal.AssetImportTask()
for k, v in dict(filename=os.path.join(ROOT, "land", "fall.png"), destination_path=HOME, destination_name="FallNoise", automated=True, replace_existing=True, save=False).items():
    task.set_editor_property(k, v)
tools.import_asset_tasks([task])
noise = unreal.load_asset(HOME + "/FallNoise")
noise.set_editor_property("srgb", False)
noise.set_editor_property("compression_settings", unreal.TextureCompressionSettings.TC_MASKS)
assets.save_loaded_asset(noise)

# the V of the mesh is the time the water has been falling, so an even flow of the texture speeds up downwards
FLOW = """
float layer = floor(UV.x / 2 + 0.001), u = UV.x - 2 * layer, age = UV.y - 3.7 * layer;
float3 a = Tex.Sample(TexSampler, float2(UV.x * 0.9, (UV.y - T) * 0.22)).rgb;
float3 b = Tex.Sample(TexSampler, float2(UV.x * 0.55 + 0.31, (UV.y - T * 0.86) * 0.30)).rgb;
float thin = layer > 2.5 ? 0.35 : saturate(age / 9);
float middle = 1 - abs(2 * u - 1);
float body = (a.g + b.g) * 0.55 + (a.r + b.r - 1) * 0.5 + (b.b - 0.5) * 0.4;
float c = saturate((body + middle * lerp(0.95, 0.6, thin) - lerp(0.72, 0.86, thin)) * lerp(2.0, 1.25, thin));
float cover = c * c * (3 - 2 * c) * lerp(0.85, 0.5, thin) * saturate(middle * 5);
return float2(cover, 0.55 + 0.45 * a.r);
"""
m = tools.create_asset("FallWater", HOME, unreal.Material, unreal.MaterialFactoryNew())
for k, v in dict(blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, two_sided=True, translucency_lighting_mode=unreal.TranslucencyLightingMode.TLM_SURFACE_PER_PIXEL_LIGHTING).items():
    m.set_editor_property(k, v)


def node(kind, x, y, **values):
    n = edit.create_material_expression(m, kind, x, y)
    for k, v in values.items():
        n.set_editor_property(k, v)
    return n


inputs = []
for name in ("UV", "T", "Tex"):
    i = unreal.CustomInput()
    i.set_editor_property("input_name", name)
    inputs.append(i)
flow = node(unreal.MaterialExpressionCustom, -500, 0, code=FLOW, inputs=inputs, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT2, description="Falling water")
edit.connect_material_expressions(node(unreal.MaterialExpressionTextureCoordinate, -800, -100), "", flow, "UV")
edit.connect_material_expressions(node(unreal.MaterialExpressionTime, -800, 0), "", flow, "T")
edit.connect_material_expressions(node(unreal.MaterialExpressionTextureObject, -800, 100, texture=noise, sampler_type=unreal.MaterialSamplerType.SAMPLERTYPE_MASKS), "", flow, "Tex")
cover = node(unreal.MaterialExpressionComponentMask, -250, 100, r=True, g=False, b=False, a=False)
light = node(unreal.MaterialExpressionComponentMask, -250, -50, r=False, g=True, b=False, a=False)
tint = node(unreal.MaterialExpressionMultiply, -100, -100)
edit.connect_material_expressions(flow, "", cover, "")
edit.connect_material_expressions(flow, "", light, "")
edit.connect_material_expressions(light, "", tint, "A")
edit.connect_material_expressions(node(unreal.MaterialExpressionConstant3Vector, -250, -200, constant=unreal.LinearColor(0.70, 0.76, 0.80, 1)), "", tint, "B")
edit.connect_material_property(tint, "", unreal.MaterialProperty.MP_BASE_COLOR)
edit.connect_material_property(cover, "", unreal.MaterialProperty.MP_OPACITY)
edit.connect_material_property(node(unreal.MaterialExpressionConstant, -100, 250, r=0.75), "", unreal.MaterialProperty.MP_ROUGHNESS)
edit.recompile_material(m)
assets.save_loaded_asset(m)


def spot(x, y, z):
    return unreal.Vector((x - half) * 100, (y - half) * 100, z * 100)


root = spot(*plan["points"][6])
buffers = unreal.GeometryScriptSimpleMeshBuffers()
buffers.set_editor_property("vertices", [spot(*p) - root for p in plan["points"]])
buffers.set_editor_property("uv0", [unreal.Vector2D(*t) for t in plan["uvs"]])
buffers.set_editor_property("triangles", [unreal.IntVector(*f) for f in plan["faces"]])
shape = unreal.DynamicMesh()
unreal.GeometryScript_MeshEdits.append_buffers_to_mesh(shape, buffers)
choice = unreal.GeometryScriptCreateNewStaticMeshAssetOptions()
choice.set_editor_property("enable_recompute_normals", True)
choice.set_editor_property("enable_collision", False)
unreal.GeometryScript_NewAssetUtils.create_new_static_mesh_asset_from_mesh(shape, HOME + "/Fall", choice)
mesh = unreal.load_asset(HOME + "/Fall")
mesh.set_material(0, m)
builder = unreal.get_editor_subsystem(unreal.StaticMeshEditorSubsystem)
build = builder.get_lod_build_settings(mesh, 0)
build.set_editor_property("use_full_precision_u_vs", True)  # the time in V runs to some hundred seconds
builder.set_lod_build_settings(mesh, 0, build)
assets.save_loaded_asset(mesh)
a = actors.spawn_actor_from_object(mesh, root)
a.set_actor_label("Fall water")
c = a.get_component_by_class(unreal.StaticMeshComponent)
c.set_editor_property("cast_shadow", False)

# mist: a dense ball at the pool and a thinner one where the water meets the ledge
foot, ledge = plan["points"][13 * 170 + 6], plan["points"][13 * 100 + 6]
for name, p, size, density in (("Fall mist foot", foot, 70, 9.0), ("Fall mist ledge", ledge, 45, 4.0)):
    f = actors.spawn_actor_from_class(unreal.LocalFogVolume, spot(p[0], p[1], p[2] + size * 0.2))
    f.set_actor_label(name)
    f.set_actor_scale3d(unreal.Vector(size / 5, size / 5, size / 5))
    k = f.get_component_by_class(unreal.LocalFogVolumeComponent)
    k.set_radial_fog_extinction(density)
    k.set_height_fog_extinction(0.0)
    k.set_fog_albedo(unreal.LinearColor(0.95, 0.97, 1.0, 1))
levels.save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
[mesh.get_num_triangles(0), str(mesh.get_bounding_box())[-150:], edit.get_statistics(m).get_editor_property("num_pixel_shader_instructions")]
