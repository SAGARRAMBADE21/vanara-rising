"""Run inside the Unreal editor after python physics/place.py: lays loose stones, branches and floating logs into the valley. Unreal's physics moves them:
they weigh what stone and dry wood weigh, roll and tumble when something pushes them, and the logs float.
Where physics/rest.json exists (written by settle.py), every thing starts where it came to rest and sleeps until it is touched."""
import json
import os

import unreal

ROOT = unreal.Paths.convert_relative_path_to_full(unreal.Paths.project_dir())
HOME = "/Game/Physics"
assets = unreal.EditorAssetLibrary
tools = unreal.AssetToolsHelpers.get_asset_tools()
builder = unreal.get_editor_subsystem(unreal.StaticMeshEditorSubsystem)
actors = unreal.get_editor_subsystem(unreal.EditorActorSubsystem)
parts = unreal.get_engine_subsystem(unreal.SubobjectDataSubsystem)
names = unreal.SubobjectDataBlueprintFunctionLibrary
found = {str(a.asset_name): str(a.package_name) for a in unreal.AssetRegistryHelpers.get_asset_registry().get_assets_by_path("/Game/Scans", True) if str(a.asset_class_path.asset_name) == "StaticMesh"}
MODELS = {
    "stone": [f"rock_moss_set_01_rock0{i}" for i in (1, 3, 4, 6)] + [f"rock_moss_set_02_rock{i:02d}" for i in (7, 8, 9, 11, 12)],
    "block": ["namaqualand_boulder_05_game"],
    "branch": [f"dry_branches_medium_01_{x}" for x in "abc"],
    "log": ["dead_tree_trunk_game"],
}
HULLS = {"stone": (3, 24), "block": (3, 28), "branch": (5, 14), "log": (4, 20)}       # simple bodies per model and corners of each: a moving thing cannot use its true shape
# friction, bounce, grams per cubic centimetre, how much the soil brakes its rolling
MATTER = {"stone": (0.8, 0.1, 2.6, 1.8), "wood": (0.6, 0.18, 0.6, 0.9)}


def matter(name):
    path = f"{HOME}/{name}"
    m = unreal.load_asset(path) if assets.does_asset_exist(path) else tools.create_asset(name, HOME, unreal.PhysicalMaterial, unreal.PhysicalMaterialFactoryNew())
    friction, bounce, heavy, _ = MATTER[name]
    m.set_editor_properties(dict(friction=friction, static_friction=friction * 1.15, restitution=bounce, density=heavy, raise_mass_to_power=1.0))    # else Unreal makes heavy things lighter than they are
    assets.save_loaded_asset(m)
    return m


def loose(name, hulls, corners):
    """A copy of a scanned model with a simple body, so that it may move."""
    path = f"{HOME}/{name}"
    if not assets.does_asset_exist(path):
        m = assets.duplicate_asset(found[name], path)
        m.get_editor_property("body_setup").set_editor_property("collision_trace_flag", unreal.CollisionTraceFlag.CTF_USE_DEFAULT)
        builder.remove_collisions(m)
        if not builder.set_convex_decomposition_collisions(m, hulls, corners, 200000):
            raise RuntimeError("no simple body for " + name)
        assets.save_loaded_asset(m)
    return unreal.load_asset(path)


def floating(size):
    """A kind of actor that swims: five balls along the trunk carry it. Together they push away as much water as the wood itself, so it lies three fifths deep, as dry wood does.
    Unreal allows these numbers only in a blueprint, so there is one for each size."""
    name = f"Floating_{round(size * 100)}"
    path = f"{HOME}/{name}"
    if path not in made:
        if assets.does_asset_exist(path):
            assets.delete_asset(path)
        made.append(path)
        maker = unreal.BlueprintFactory()
        maker.set_editor_property("parent_class", unreal.StaticMeshActor)
        blueprint = tools.create_asset(name, HOME, unreal.Blueprint, maker)
        mesh = models["log"][0]
        b = mesh.get_bounding_box()
        test = actors.spawn_actor_from_object(mesh, unreal.Vector(0, 0, 90000))              # weighs one log of this size
        test.set_actor_scale3d(unreal.Vector(size, size, size))
        body = test.static_mesh_component
        body.set_mobility(unreal.ComponentMobility.MOVABLE)
        body.set_collision_profile_name("PhysicsActor")
        body.set_phys_material_override(stuff["wood"])
        body.set_simulate_physics(True)
        weight = body.get_mass()
        actors.destroy_actor(test)
        wide = (weight * 1000 / MATTER["wood"][2] / 5 * 3 / 4 / 3.1416) ** (1 / 3)
        balls = ",".join(f"(RelativeLocation=(X={b.min.x + (b.max.x - b.min.x) * (0.1 + 0.2 * k)},Y={(b.min.y + b.max.y) / 2},Z={(b.min.z + b.max.z) / 2}),Radius={wide})" for k in range(5))
        data = unreal.BuoyancyData()                                              # 0.98: weight of a cubic centimetre of water; Unreal shares it out over the five balls
        data.import_text(f"(Pontoons=({balls}),bCenterPontoonsOnCOM=False,BuoyancyCoefficient={5 * 0.98},BuoyancyDamp={weight * 5},BuoyancyDamp2=0.4,BuoyancyRampMax=1.0,bApplyDragForcesInWater=True,"
                         "DragCoefficient=8.0,DragCoefficient2=0.02,AngularDragCoefficient=0.6)")
        handle, why = parts.add_new_subobject(unreal.AddNewSubobjectParams(parent_handle=parts.k2_gather_subobject_data_for_blueprint(blueprint)[0], new_class=unreal.BuoyancyComponent, blueprint_context=blueprint))
        names.get_object_for_blueprint(names.get_data(handle), blueprint).set_editor_property("buoyancy_data", data)
        unreal.BlueprintEditorLibrary.compile_blueprint(blueprint)
        assets.save_loaded_asset(blueprint)
        report.append(f"{name}: {weight:.0f} kg, balls of {wide:.0f} cm")
    return unreal.BlueprintEditorLibrary.generated_class(unreal.load_asset(path))


FLOATS, made, report = (0.9, 1.15, 1.4), [], []
for a in actors.get_all_level_actors():
    if a.get_actor_label().startswith("Loose "):
        actors.destroy_actor(a)
stuff = {k: matter(k) for k in MATTER}
models = {k: [loose(n, *HULLS[k]) for n in v] for k, v in MODELS.items()}
places = json.load(open(os.path.join(ROOT, "physics", "places.json")))
file = os.path.join(ROOT, "physics", "rest.json")
rest = json.load(open(file)) if os.path.exists(file) else {}
heavy = {}
for i, (kind, x, y, z, turn, size, pick) in enumerate(places):
    label = f"Loose {i} {kind}"
    if rest and label not in rest:
        continue                                                                 # rolled away for good
    at, way = unreal.Vector((x - 2032) * 100, (y - 2032) * 100, z * 100), unreal.Rotator(0, 0, turn)
    if label in rest:
        r = rest[label]
        at, way = unreal.Vector(*r[:3]), unreal.Quat(*r[3:]).rotator()
    if kind == "log":
        size = min(FLOATS, key=lambda f: abs(f - size))
    a = actors.spawn_actor_from_class(floating(size) if kind == "log" else unreal.StaticMeshActor, at, way)
    a.set_actor_label(label)
    a.set_actor_scale3d(unreal.Vector(size, size, size))
    a.set_editor_property("is_spatially_loaded", bool(rest))                     # while they settle, all of them are there
    a.set_editor_property("generate_overlap_events_during_level_streaming", kind == "log")  # a log that already lies in the water must notice it, else it sinks
    wood = kind in ("branch", "log")
    c = a.static_mesh_component
    c.set_mobility(unreal.ComponentMobility.MOVABLE)
    c.set_static_mesh(models[kind][int(pick * 0.9999 * len(models[kind]))])
    c.set_collision_profile_name("PhysicsActor")
    c.set_editor_property("generate_overlap_events", kind == "log")               # tells it when it touches the water
    c.set_phys_material_override(stuff["wood" if wood else "stone"])
    c.set_simulate_physics(True)
    c.set_linear_damping(0.05)
    c.set_angular_damping(MATTER["wood" if wood else "stone"][3])
    c.set_use_ccd(True)                                                          # else a fast one slips through the ground
    body = c.get_editor_property("body_instance")
    body.set_editor_property("start_awake", kind == "log" or not rest)
    body.set_editor_properties(dict(override_max_depenetration_velocity=True, max_depenetration_velocity=80.0))   # touched by the figure it gives way and does not shoot off
    c.set_editor_property("body_instance", body)
    heavy.setdefault(kind, []).append(c.get_mass())
unreal.get_editor_subsystem(unreal.LevelEditorSubsystem).save_current_level()
unreal.EditorLoadingAndSavingUtils.save_dirty_packages(True, True)
str({k: [len(v), f"{min(v):.0f} to {max(v):.0f} kg"] for k, v in heavy.items()} | {"floating": report, "hulls": {m.get_name(): builder.get_convex_collision_count(m) for v in models.values() for m in v}})
