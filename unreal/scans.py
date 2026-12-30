"""Run inside the Unreal editor: brings the photo-scanned stones, wood, shrubs and flowers of Poly Haven (CC0) into the project, ready for drawing in large numbers."""
import os

import unreal

SOURCE = os.path.join(os.path.dirname(os.path.dirname(unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir()))), "sources", "models")
HOME = "/Game/Scans"
# without a cut-out for their leaves (needs the small alpha pictures of Poly Haven): anthurium_botany_01, calathea_orbifolia_01, fern_02, shrub_01 to 04, shrub_sorrel_01
HARD = ["boulder_01", "namaqualand_boulder_03", "namaqualand_boulder_05", "rock_moss_set_01", "rock_moss_set_02", "dead_tree_trunk", "dead_tree_trunk_02", "tree_stump_01", "tree_stump_02",
        "root_cluster_01", "single_root", "bark_debris_01", "dry_branches_medium_01"]
SOFT = ["nettle_plant", "pachira_aquatica_01", "periwinkle_plant", "weed_plant_02", "didelta_spinosa"]
assets = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
builder = unreal.get_editor_subsystem(unreal.StaticMeshEditorSubsystem)
report = []
for name in HARD + SOFT:
    folder = f"{HOME}/{name}"
    file = os.path.join(SOURCE, name, name + "_game.gltf")   # made by plants/cut.py
    if not assets.does_directory_exist(folder):
        t = unreal.AssetImportTask()
        for k, v in dict(filename=file, destination_path=folder, automated=True, replace_existing=True, save=False).items():
            t.set_editor_property(k, v)
        tools.import_asset_tasks([t])
    for path in assets.list_assets(folder, True):
        x = unreal.load_asset(path)
        if isinstance(x, unreal.StaticMesh):
            nanite = x.get_editor_property("nanite_settings")
            if not nanite.get_editor_property("enabled"):
                nanite.set_editor_property("enabled", True)
                if name in SOFT:
                    nanite.set_editor_property("shape_preservation", unreal.NaniteShapePreservation.PRESERVE_AREA)   # leaves keep their mass from afar
                x.set_editor_property("nanite_settings", nanite)
            if name in HARD:                                          # one can stand on stones and trunks: their true shape is solid
                x.get_editor_property("body_setup").set_editor_property("collision_trace_flag", unreal.CollisionTraceFlag.CTF_USE_COMPLEX_AS_SIMPLE)
            b = x.get_bounding_box()
            report.append([x.get_name(), [round((b.max.x - b.min.x) / 100, 2), round((b.max.y - b.min.y) / 100, 2), round((b.max.z - b.min.z) / 100, 2)], round(b.min.z / 100, 2), x.get_num_triangles(0)])
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
report
