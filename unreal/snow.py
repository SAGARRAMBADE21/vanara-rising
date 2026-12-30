"""Run inside the Unreal editor: snowy versions of the materials of trees, ferns, bushes, stones and dead wood, in /Game/Snow.
unreal/trees.py uses them for everything that stands high up. The snow line itself is in unreal/snow.hlsl."""
import os

import unreal

HERE = os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "unreal")
HOME, LIBRARY = "/Game/Snow", "/Game/Megaplant_Library/"
MODELS = [LIBRARY + p for p in ("Tree_Black_Alder/Tree_Black_Alder_01/Tree_Black_Alder_01_A", "Tree_English_Oak/Tree_English_Oak_Forest_01/Tree_English_Oak_Forest_01_A",
                                "Tree_Yoshino_Cherry/Tree_Yoshino_Cherry_01/Tree_Yoshino_Cherry_01_A", "Plant_Bracken_Fern/Plant_Bracken_Fern_01/Plant_Bracken_Fern_01_A")]
SCANS = ("didelta_spinosa", "rock_moss_set_01", "rock_moss_set_02", "boulder_01", "namaqualand_boulder_03", "namaqualand_boulder_05", "dead_tree_trunk", "dead_tree_trunk_02", "tree_stump_01", "tree_stump_02",
         "root_cluster_01", "single_root")
assets, edit = unreal.EditorAssetLibrary, unreal.MaterialEditingLibrary
Kind, Out = unreal.CustomMaterialOutputType, unreal.MaterialProperty
# it lies on what faces up, on the side of a leaf that one sees from above, thicker the higher one gets
CODE = """float3 at = P / 100;
float up = N.z * (Side < 0 ? -1 : 1);
float grain = VrNoise(at.xy * 9 + at.z * 5) * 0.6 + VrNoise(at.xy * 31 + at.z * 17) * 0.4;
float deep = VrCold(at, N);
return deep * smoothstep(0.30, 0.55, up + 0.35 * deep + 0.5 * (grain - 0.5));"""


def join(giver, pin, taker, name):
    if not edit.connect_material_expressions(giver, pin, taker, name):
        raise RuntimeError(f"not connected: {pin} to {name}")


def master(source, name):
    """A copy of a master material with snow laid over its colour."""
    path = f"{HOME}/{name}"
    if assets.does_asset_exist(path):
        assets.delete_asset(path)
    m = assets.duplicate_asset(source, path)

    def node(kind, x, y, **values):
        n = edit.create_material_expression(m, kind, x, y)
        n.set_editor_properties(values)
        return n

    def pins(*names):
        given = []
        for n in names:
            i = unreal.CustomInput()
            i.set_editor_property("input_name", n)
            given.append(i)
        return given

    where = node(unreal.MaterialExpressionTruncateLWC, 2600, 900)
    join(node(unreal.MaterialExpressionWorldPosition, 2400, 900), "", where, "")
    snow = node(unreal.MaterialExpressionCustom, 2900, 900, code=CODE, preamble=open(os.path.join(HERE, "snow.hlsl"), encoding="utf8").read(), description="How much snow", inputs=pins("P", "N", "Side"), output_type=Kind.CMOT_FLOAT1)
    join(where, "", snow, "P")
    join(node(unreal.MaterialExpressionVertexNormalWS, 2600, 1000), "", snow, "N")
    join(node(unreal.MaterialExpressionTwoSidedSign, 2600, 1100), "", snow, "Side")

    def over(giver, pin, value, x, y):
        mix = node(unreal.MaterialExpressionLinearInterpolate, x, y)
        join(giver, pin, mix, "A")
        join(node(unreal.MaterialExpressionConstant3Vector, x - 200, y + 100, constant=unreal.LinearColor(*value)) if isinstance(value, tuple) else node(unreal.MaterialExpressionConstant, x - 200, y + 100, r=value), "", mix, "B")
        join(snow, "", mix, "Alpha")
        return mix

    white = (0.72, 0.79, 0.90)
    if m.get_editor_property("use_material_attributes"):
        last = edit.get_material_property_input_node(m, Out.MP_MATERIAL_ATTRIBUTES)
        pin = edit.get_material_property_input_node_output_name(m, Out.MP_MATERIAL_ATTRIBUTES)
        apart, together = node(unreal.MaterialExpressionBreakMaterialAttributes, 2600, 0), node(unreal.MaterialExpressionMakeMaterialAttributes, 3600, 0)
        join(last, pin, apart, "")
        new = {"BaseColor": over(apart, "BaseColor", white, 3200, -200), "Roughness": over(apart, "Roughness", 0.78, 3200, 100), "SubsurfaceColor": over(apart, "SubsurfaceColor", (0.30, 0.34, 0.40), 3200, 400)}
        missing = []
        for name in edit.get_material_expression_input_names(together):
            name = str(name)
            if name in new:
                join(new[name], "", together, name)
            elif not edit.connect_material_expressions(apart, name, together, name):
                missing.append(name)
        if not edit.connect_material_property(together, "", Out.MP_MATERIAL_ATTRIBUTES):
            raise RuntimeError("snow not connected")
        report.append([name_of(m), "not passed on:", missing])
    else:
        for out, value in ((Out.MP_BASE_COLOR, white), (Out.MP_ROUGHNESS, 0.78)):
            giver, pin = edit.get_material_property_input_node(m, out), edit.get_material_property_input_node_output_name(m, out)
            edit.connect_material_property(over(giver, pin, value, 3200, 0), "", out)
        m.set_editor_properties(dict(used_with_nanite=True, used_with_instanced_static_meshes=True))
    edit.recompile_material(m)
    assets.save_loaded_asset(m)
    return m


def name_of(x):
    return str(x.get_name())


masters, done, report = {}, {}, []


def snowy(material):
    """The same material with a snowy master at its root."""
    key = material.get_path_name()
    if key in done:
        return done[key]
    if isinstance(material, unreal.Material):
        done[key] = master(key.split(".")[0], "Master_" + name_of(material))
        return done[key]
    parent = snowy(material.get_editor_property("parent"))
    path = f"{HOME}/{name_of(material)}"
    if assets.does_asset_exist(path):
        assets.delete_asset(path)
    copy = assets.duplicate_asset(key.split(".")[0], path)
    edit.set_material_instance_parent(copy, parent)
    edit.update_material_instance(copy)
    assets.save_loaded_asset(copy)
    done[key] = copy
    return copy


for path in MODELS:
    for slot in unreal.load_asset(path).materials:
        snowy(slot.material_interface)
for name in SCANS:
    for path in assets.list_assets("/Game/Scans/" + name, True):
        x = unreal.load_asset(path)
        if isinstance(x, unreal.MaterialInstanceConstant):
            snowy(x)
str([len(done), report])
