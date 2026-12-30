"""Run inside the Unreal editor before swim.py: the rings and the foam that a swimmer leaves on the water.
Makes a material and an actor; the actor grows and fades by itself, its small program is in swim.py."""
import unreal

HOME = "/Game/Swim"
assets, tools, edit = unreal.EditorAssetLibrary, unreal.AssetToolsHelpers.get_asset_tools(), unreal.MaterialEditingLibrary
RINGS = """
float2 p = (UV - 0.5) * 2;
float broken = Tex.Sample(TexSampler, UV * 0.22 + Turn * 1.7).r;
float r = length(p) * (0.93 + 0.14 * broken);                                 // not a perfect circle
float ring = smoothstep(0.35, 0.75, r) * smoothstep(1.0, 0.80, r) * smoothstep(0.25, 0.7, broken) * (1 - Age) * (1 - Age);
float2 slope = p / max(length(p), 0.001) * cos(r * 24 - 2) * ring;
float bubbles = Tex.Sample(TexSampler, UV * (0.5 + 0.5 * Age) + Turn).r;
float foam = smoothstep(0.28 + Age * 0.6, 0.7 + Age * 0.5, bubbles) * smoothstep(0.75, 0.15, r) * saturate(1 - Age * 1.2);
float near = saturate(1 - abs(Behind) / 45);                                  // only on the water itself, not across the body
return float4(slope * 0.5, saturate(ring * 0.22 + foam * 0.7) * near * smoothstep(0, 0.08, Age), foam);
"""


def node(kind, x, y, **values):
    e = edit.create_material_expression(m, kind, x, y)
    for k, v in values.items():
        e.set_editor_property(k, v)
    return e


if assets.does_asset_exist(HOME + "/M_Ripple"):
    m = unreal.load_asset(HOME + "/M_Ripple")
    edit.delete_all_material_expressions(m)
else:
    m = tools.create_asset("M_Ripple", HOME, unreal.Material, unreal.MaterialFactoryNew())
m.set_editor_properties(dict(blend_mode=unreal.BlendMode.BLEND_TRANSLUCENT, disable_depth_test=True,
                             translucency_lighting_mode=unreal.TranslucencyLightingMode.TLM_SURFACE_PER_PIXEL_LIGHTING))
names = ("UV", "Age", "Turn", "Behind", "Tex")
inputs = []
for name in names:
    i = unreal.CustomInput()
    i.set_editor_property("input_name", name)
    inputs.append(i)
rings = node(unreal.MaterialExpressionCustom, -500, 0, code=RINGS, inputs=inputs, output_type=unreal.CustomMaterialOutputType.CMOT_FLOAT4, description="Rings on the water")
gap = node(unreal.MaterialExpressionSubtract, -800, 200)
edit.connect_material_expressions(node(unreal.MaterialExpressionSceneDepth, -1000, 200), "", gap, "A")
edit.connect_material_expressions(node(unreal.MaterialExpressionPixelDepth, -1000, 300), "", gap, "B")
number = lambda name, y, slot: node(unreal.MaterialExpressionScalarParameter, -800, y, parameter_name=name, use_custom_primitive_data=True, primitive_data_index=slot)
sources = (node(unreal.MaterialExpressionTextureCoordinate, -800, -100), number("Age", 0, 0), number("Turn", 100, 1), gap,
           node(unreal.MaterialExpressionTextureObject, -800, 400, texture=unreal.load_asset("/Water/Textures/Foam/T_WaterFlow_03_Foam_Tiled")))
for source, name in zip(sources, names):
    edit.connect_material_expressions(source, "", rings, name)


def part(y, **channels):
    e = node(unreal.MaterialExpressionComponentMask, -250, y, **{c: channels.get(c, False) for c in "rgba"})
    edit.connect_material_expressions(rings, "", e, "")
    return e


up = node(unreal.MaterialExpressionAppendVector, -50, 0)
edit.connect_material_expressions(part(0, r=True, g=True), "", up, "A")
edit.connect_material_expressions(node(unreal.MaterialExpressionConstant, -250, 80, r=1.0), "", up, "B")
colour = node(unreal.MaterialExpressionLinearInterpolate, -50, 250)
rough = node(unreal.MaterialExpressionLinearInterpolate, -50, 400, const_a=0.04, const_b=0.8)
foam = part(250, a=True)
edit.connect_material_expressions(node(unreal.MaterialExpressionConstant3Vector, -250, 330, constant=unreal.LinearColor(0.012, 0.03, 0.035, 1)), "", colour, "A")
edit.connect_material_expressions(node(unreal.MaterialExpressionConstant3Vector, -250, 430, constant=unreal.LinearColor(0.62, 0.68, 0.70, 1)), "", colour, "B")
edit.connect_material_expressions(foam, "", colour, "Alpha")
edit.connect_material_expressions(foam, "", rough, "Alpha")
for source, target in ((up, "NORMAL"), (part(150, b=True), "OPACITY"), (colour, "BASE_COLOR"), (rough, "ROUGHNESS")):
    edit.connect_material_property(source, "", getattr(unreal.MaterialProperty, "MP_" + target))
edit.recompile_material(m)
assets.save_loaded_asset(m)

if not assets.does_asset_exist(HOME + "/Ripple"):
    maker = unreal.BlueprintFactory()
    maker.set_editor_property("parent_class", unreal.StaticMeshActor)
    tools.create_asset("Ripple", HOME, unreal.Blueprint, maker)
blueprint = unreal.load_asset(HOME + "/Ripple")
ripple = unreal.get_default_object(unreal.BlueprintEditorLibrary.generated_class(blueprint))
ripple.set_editor_property("initial_life_span", 3.0)
face = ripple.static_mesh_component
face.set_editor_properties(dict(mobility=unreal.ComponentMobility.MOVABLE, static_mesh=unreal.load_asset("/Engine/BasicShapes/Plane"), override_materials=[m], cast_shadow=False))
face.set_collision_profile_name("NoCollision")
face.set_editor_property("generate_overlap_events", False)
unreal.BlueprintEditorLibrary.compile_blueprint(blueprint)
assets.save_loaded_asset(blueprint)
[str(face.static_mesh), str(face.get_material(0)), edit.get_statistics(m).num_pixel_shader_instructions]
