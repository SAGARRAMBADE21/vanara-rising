"""Run inside the Unreal editor after grass.py and trees.py: makes the pictures of the bought plants smaller. They come in 8K and 4K, far more than one can see
on a blade of grass, and together with everything else they do not fit into 8 GB of graphics memory; the game then drops to 10 pictures a second."""
import unreal

assets = unreal.EditorAssetLibrary
registry = unreal.AssetRegistryHelpers.get_asset_registry()
PACKS = ("PN_GrassLibrary", "PN_GroundFoliage", "PN_tropicalGroundPlants", "PN_Banana")
report, saved = [], 0
for pack in PACKS:
    for a in registry.get_assets_by_path("/Game/" + pack, True):
        if str(a.asset_class_path.asset_name) != "Texture2D":
            continue
        t = a.get_asset()
        size = max(t.blueprint_get_size_x(), t.blueprint_get_size_y())
        colour = t.get_editor_property("srgb")
        most = 4096 if size > 4096 else 2048 if size > 2048 and not colour else 0       # 8K to 4K; bumps and masks from 4K to 2K, leaf colours stay
        if most and not t.get_editor_property("max_texture_size"):
            t.set_editor_property("max_texture_size", most)
            assets.save_loaded_asset(t)
            report.append(f"{t.get_name()} {size} to {most}")
str([len(report), report])
