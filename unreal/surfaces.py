"""Step 3, run inside the Unreal editor: brings the packed scans and the maps from ground/work into the project."""
import os

import unreal

WORK = os.path.join(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()), "ground", "work")
HOME = "/Game/Ground"
assets = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
BC7, RAW = unreal.TextureCompressionSettings.TC_BC7, unreal.TextureCompressionSettings.TC_VECTOR_DISPLACEMENTMAP


def bring(names, folder, **values):
    tasks = []
    for name in names:
        t = unreal.AssetImportTask()
        for k, v in dict(filename=os.path.join(WORK, name + ".tga"), destination_path=folder, destination_name=name, automated=True, replace_existing=True, save=False).items():
            t.set_editor_property(k, v)
        tasks.append(t)
    tools.import_asset_tasks(tasks)
    found = [unreal.load_asset(f"{folder}/{name}") for name in names]
    for x in found:
        x.set_editor_properties(values)
        assets.save_loaded_asset(x)
    return found


count = len([n for n in os.listdir(WORK) if n[0].isdigit()]) // 2
scans = os.path.join(WORK, "00_c.tga")
stack = unreal.load_asset(HOME + "/Colours")
fresh = stack and os.path.getmtime(unreal.SystemLibrary.get_system_path(stack)) > os.path.getmtime(scans)  # scans already in
for tail, name, srgb in () if fresh else (("c", "Colours", True), ("n", "Bumps", False)):
    slices = bring([f"{i:02d}_{tail}" for i in range(count)], HOME + "/Slices", srgb=srgb, compression_settings=RAW)
    path = f"{HOME}/{name}"
    stack = unreal.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, HOME, unreal.Texture2DArray, unreal.Texture2DArrayFactory())
    stack.set_editor_property("source_textures", slices[:1])  # a changed list makes Unreal read the scans again
    stack.set_editor_property("source_textures", slices)
    wrap = unreal.TextureAddress.TA_WRAP
    stack.set_editor_properties(dict(srgb=srgb, compression_settings=BC7, address_x=wrap, address_y=wrap, lod_group=unreal.TextureGroup.TEXTUREGROUP_WORLD))
    assets.save_loaded_asset(stack)
# always loaded in full: Unreal reads them while it spreads the grass, and blurred ones would put plants into the water
bring(["cover_a", "cover_b", "cover_c", "trace"], HOME, srgb=False, never_stream=True, compression_settings=BC7, address_x=unreal.TextureAddress.TA_CLAMP, address_y=unreal.TextureAddress.TA_CLAMP)
str(assets.list_assets(HOME, False))
