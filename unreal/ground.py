"""Step 3, run inside the Unreal editor: the land's material (unreal/ground.hlsl) and its place on the land."""
import os

import unreal

HERE = os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "unreal")
HOME = "/Game/Ground"
assets = unreal.EditorAssetLibrary
edit = unreal.MaterialEditingLibrary
Kind = unreal.CustomMaterialOutputType


def read(name):
    return open(os.path.join(HERE, name), encoding="utf8").read()


m = unreal.load_asset(HOME + "/Land")
if m:
    edit.delete_all_material_expressions(m)
else:
    m = unreal.AssetToolsHelpers.get_asset_tools().create_asset("Land", HOME, unreal.Material, unreal.MaterialFactoryNew())
m.set_editor_property("tangent_space_normal", False)


def node(kind, x, y, **values):
    n = edit.create_material_expression(m, kind, x, y)
    n.set_editor_properties(values)
    return n


def named(kind, key, name, **values):
    x = kind()
    x.set_editor_properties({key: name, **values})
    return x


PICTURES = {"Col": "Colours", "Nra": "Bumps", "CoverA": "cover_a", "CoverB": "cover_b", "CoverC": "cover_c", "Trace": "trace"}
sums = node(unreal.MaterialExpressionCustom, -400, 0, code=read("ground.hlsl"), preamble=read("ground_parts.hlsl"), description="Surface of the land",
            output_type=Kind.CMOT_FLOAT3, inputs=[named(unreal.CustomInput, "input_name", n) for n in ("P", "N", *PICTURES)],
            additional_outputs=[named(unreal.CustomOutput, "output_name", "Bump", output_type=Kind.CMOT_FLOAT3), named(unreal.CustomOutput, "output_name", "Rest", output_type=Kind.CMOT_FLOAT2)])
near = node(unreal.MaterialExpressionTruncateLWC, -900, -300)
edit.connect_material_expressions(node(unreal.MaterialExpressionWorldPosition, -1100, -300), "", near, "")
metres = node(unreal.MaterialExpressionMultiply, -700, -300, const_b=0.01)
edit.connect_material_expressions(near, "", metres, "A")
edit.connect_material_expressions(metres, "", sums, "P")
edit.connect_material_expressions(node(unreal.MaterialExpressionVertexNormalWS, -900, -150), "", sums, "N")
types = unreal.MaterialSamplerType
for i, (name, asset) in enumerate(PICTURES.items()):
    n = node(unreal.MaterialExpressionTextureObject, -900, i * 150, texture=unreal.load_asset(f"{HOME}/{asset}"),
             sampler_type=types.SAMPLERTYPE_COLOR if name == "Col" else types.SAMPLERTYPE_LINEAR_COLOR)
    edit.connect_material_expressions(n, "", sums, name)
edit.connect_material_property(sums, "return", unreal.MaterialProperty.MP_BASE_COLOR)
edit.connect_material_property(sums, "Bump", unreal.MaterialProperty.MP_NORMAL)
for x, (flags, slot) in enumerate((((True, False), unreal.MaterialProperty.MP_ROUGHNESS), ((False, True), unreal.MaterialProperty.MP_AMBIENT_OCCLUSION))):
    k = node(unreal.MaterialExpressionComponentMask, -100, 200 + 120 * x, r=flags[0], g=flags[1], b=False, a=False)
    edit.connect_material_expressions(sums, "Rest", k, "")
    edit.connect_material_property(k, "", slot)
edit.connect_material_property(node(unreal.MaterialExpressionConstant, -100, 450, r=0.35), "", unreal.MaterialProperty.MP_SPECULAR)
edit.recompile_material(m)
assets.save_loaded_asset(m)
for land in unreal.get_editor_subsystem(unreal.LandscapeEditorSubsystem).get_landscapes():
    land.set_editor_property("landscape_material", m)
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
"done"
