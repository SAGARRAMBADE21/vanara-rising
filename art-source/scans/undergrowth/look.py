"""Render the exported undergrowth. See docs/undergrowth.md for commands."""
import argparse
import json
import math
from pathlib import Path
import random
import sys

import bpy
import numpy as np
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Vector


ROOT = Path(__file__).resolve().parents[3]
ASSETS = ROOT / "game/models/nature/undergrowth"
DISTANCES = (1.5, 6, 25)


def plant_material(folder):
    mat = bpy.data.materials.new("Undergrowth")
    nodes = mat.node_tree.nodes
    link = mat.node_tree.links.new

    def texture(name, space):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(folder / f"undergrowth_{name}.webp"))
        tex.image.colorspace_settings.name = space
        tex.image.alpha_mode = "CHANNEL_PACKED"
        return tex.outputs

    colour = texture("colour", "sRGB")
    pack = texture("normal", "Non-Color")
    channels = nodes.new("ShaderNodeSeparateColor")
    link(pack["Color"], channels.inputs[0])
    # Decode the tangent normal. B is roughness, not tangent Z.
    normal = nodes.new("ShaderNodeCombineColor")
    link(channels.outputs[0], normal.inputs[0])
    link(channels.outputs[1], normal.inputs[1])
    normal.inputs[2].default_value = 1
    bump = nodes.new("ShaderNodeNormalMap")
    link(normal.outputs[0], bump.inputs["Color"])

    data = nodes.new("ShaderNodeVertexColor")
    light = nodes.new("ShaderNodeSeparateColor")
    link(data.outputs["Color"], light.inputs[0])
    shade = nodes.new("ShaderNodeMixRGB")
    shade.blend_type = "MULTIPLY"
    link(colour["Color"], shade.inputs[1])
    shade.inputs[0].default_value = 0.58
    link(light.outputs[2], shade.inputs[2])

    surface = nodes["Principled BSDF"]
    link(shade.outputs[0], surface.inputs["Base Color"])
    link(channels.outputs[2], surface.inputs["Roughness"])
    link(bump.outputs[0], surface.inputs["Normal"])
    clip = nodes.new("ShaderNodeMath")
    clip.operation = "GREATER_THAN"
    link(colour["Alpha"], clip.inputs[0])
    clip.inputs[1].default_value = 0.42
    link(clip.outputs[0], surface.inputs["Alpha"])

    back = nodes.new("ShaderNodeBsdfTranslucent")
    link(shade.outputs[0], back.inputs["Color"])
    translucency = nodes.new("ShaderNodeMath")
    translucency.operation = "MULTIPLY"
    link(pack["Alpha"], translucency.inputs[0])
    link(clip.outputs[0], translucency.inputs[1])
    mix = nodes.new("ShaderNodeMixShader")
    link(translucency.outputs[0], mix.inputs[0])
    link(surface.outputs[0], mix.inputs[1])
    link(back.outputs[0], mix.inputs[2])
    link(mix.outputs[0], nodes["Material Output"].inputs["Surface"])
    return mat


def figure():
    # A 2.1 m scale silhouette with one foot slightly turned out.
    half = [(0, 2.1), (.07, 2.08), (.105, 2.03), (.11, 1.95), (.095, 1.89),
            (.07, 1.85), (.075, 1.8), (.22, 1.75), (.27, 1.71), (.30, 1.58),
            (.34, 1.38), (.355, 1.25), (.35, 1.13), (.38, 1.06), (.37, .97),
            (.34, .945), (.30, 1.01), (.295, 1.11), (.255, 1.25), (.24, 1.39),
            (.20, 1.50), (.17, 1.32), (.21, 1.18), (.215, 1.04), (.20, .83),
            (.192, .61), (.22, .43), (.19, .18), (.19, .10), (.27, .042),
            (.275, 0), (.10, 0), (.097, .08), (.10, .18), (.056, .38),
            (.058, .60), (.02, .85), (0, .955)]
    outline = half + [(-x, z) for x, z in reversed(half[1:-1])]
    mesh = bpy.data.meshes.new("Scale")
    mesh.from_pydata([(x, 0, z) for x, z in outline], [], [list(range(len(outline)))])
    obj = bpy.data.objects.new("2.1 m", mesh)
    bpy.context.collection.objects.link(obj)
    mat = bpy.data.materials.new("Slate")
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (.055, .072, .085, 1)
    shader.inputs["Roughness"].default_value = .9
    mesh.materials.append(mat)
    return obj


def studio():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_min_samples = 2
    scene.cycles.adaptive_threshold = .08
    scene.cycles.use_denoising = True
    scene.cycles.denoising_quality = "FAST"
    scene.cycles.max_bounces = 1
    scene.cycles.transparent_max_bounces = 32
    scene.render.use_persistent_data = True
    scene.render.resolution_x, scene.render.resolution_y = 960, 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.compression = 15
    scene.world = bpy.data.worlds.new("Open sky")
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (.58, .68, .8, 1)
    scene.world.cycles.sampling_method = "NONE"
    bpy.ops.object.light_add(type="SUN")
    sun = bpy.context.object
    sun.rotation_euler = Vector((.62, .86, -.41)).to_track_quat("-Z", "Y").to_euler()
    sun.data.energy = 5.5
    sun.data.angle = math.radians(4)
    sun.data.color = (1, .79, .55)
    bpy.ops.mesh.primitive_plane_add(size=300)
    soil = bpy.data.materials.new("Warm grey")
    nodes = soil.node_tree.nodes
    diffuse = nodes.new("ShaderNodeBsdfDiffuse")
    diffuse.inputs["Color"].default_value = (.26, .245, .22, 1)
    soil.node_tree.links.new(diffuse.outputs[0], nodes["Material Output"].inputs["Surface"])
    bpy.context.object.data.materials.append(soil)
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    return scene, figure()


def load_piece(folder, name, mat):
    bpy.ops.import_scene.gltf(filepath=str(folder / f"{name}.glb"), import_pack_images=False)
    meshes = []
    for level in range(3):
        obj = bpy.data.objects[f"{name}_{level}"]
        mesh = obj.data
        mesh.transform(obj.matrix_world)
        mesh.materials.clear()
        mesh.materials.append(mat)
        meshes.append(mesh)
    for obj in list(bpy.context.selected_objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    return meshes


def arrange(name, patch, pieces):
    if not patch:
        return [(name, 0, 0, 1, 0)]
    rng = random.Random(name)
    plants = []
    # Place wide crowns first. Choose the clearest of a few candidate roots
    # within the requested band so the smaller plants can fill the gaps.
    for key, count, limits, band in sorted(patch["pieces"],
            key=lambda row: pieces[row[0]]["radius"] * sum(row[2]), reverse=True):
        low, high = {"middle": (0, .68), "edge": (.65, 1), "anywhere": (0, 1)}[band]
        low, high = low * patch["radius"], high * patch["radius"]
        clump = 0
        for _ in range(count):
            size = rng.uniform(*limits)
            radius = pieces[key]["radius"] * size
            choices = []
            for _ in range(10):
                d = math.sqrt(rng.uniform(low**2, high**2))
                a = rng.random() * math.tau
                x, y = math.cos(a) * d, math.sin(a) * d
                if clump:
                    # Sorrel, grass and moss form small colonies.
                    x = rng.gauss(cx, 2.1 * radius)
                    y = rng.gauss(cy, 2.1 * radius)
                    if not low <= math.hypot(x, y) <= high:
                        continue
                gap = min((math.hypot(x-u, y-v) / (radius + pieces[k]["radius"] * s)
                           for k, u, v, s, _ in plants), default=1)
                choices.append((gap, x, y))
            if not choices:
                x, y = math.cos(a) * d, math.sin(a) * d
            else:
                _, x, y = max(choices)
            if clump:
                clump -= 1
            elif radius < .11:
                cx, cy = x, y
                clump = rng.randint(4, 12)
            plants.append((key, x, y, size, rng.random() * math.tau))
    return plants


def frame(camera, person, distance, radius, height, patch):
    near = distance == 1.5
    if near and patch:
        # Stand outside the patch and look over the near fringe.
        offset, width, gaze = radius, 3.5, .51
        person.location = (1.2, radius + .1, 0)
    elif not near and not patch:
        offset, width, gaze = 0, distance * .93, 1
        person.location = (2.03, 0, 0)
    else:
        offset = 0
        width = max(radius * 3.3, height * 2.4, .065) if near else max(
            distance * .8, radius * 2.8 + 1.2, height * 2.35)
        gaze = height * .46 if near else max(.92, height * .43)
        person.location = (width * .35 + .09 if near else radius + .45, 0, 0)
    angle = math.radians(21 if near else 15 if distance == 6 else 7)
    target = Vector((0, offset, gaze))
    camera.location = target + Vector((0, math.cos(angle), math.sin(angle))) * distance
    camera.rotation_euler = (target - camera.location).to_track_quat("-Z", "Y").to_euler()
    camera.data.lens = camera.data.sensor_width * distance / width


def render(scene, path):
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)


def read_pixels(path):
    image = bpy.data.images.load(str(path))
    image.colorspace_settings.name = "Non-Color"
    w, h = image.size
    pixels = np.empty((h, w, 4), dtype="f")
    image.pixels.foreach_get(pixels.ravel())
    bpy.data.images.remove(image)
    return pixels


def render_piece(scene, obj, plate, path):
    # The ground and reference stay fixed. Trace the plant and its entire
    # penumbra at native resolution, reusing the empty studio outside it.
    bpy.context.view_layer.update()
    points = []
    for x, y, z in obj.bound_box:
        for pt in [(x, y, z), (x + z * 1.9, y + z * 2.6, 0)]:
            points.append(world_to_camera_view(scene, scene.camera, Vector(pt))[:2])
    xy = np.array(points) * [960, 540]
    x, y = np.maximum(0, np.floor(xy.min(0)).astype(int) - 18)
    u, v = np.minimum([960, 540], np.ceil(xy.max(0)).astype(int) + 18)
    settings = scene.render
    settings.use_border = settings.use_crop_to_border = True
    settings.border_min_x, settings.border_max_x = (x + .01) / 960, (u + .01) / 960
    settings.border_min_y, settings.border_max_y = (y + .01) / 540, (v + .01) / 540
    crop = path.with_name("crop.png")
    render(scene, crop)
    settings.use_border = settings.use_crop_to_border = False
    pixels = read_pixels(crop)
    crop.unlink()
    composite = plate.copy()
    h, w = pixels.shape[:2]
    composite[y:y+h, x:x+w] = pixels
    image = bpy.data.images.new("Inspection", width=960, height=540)
    image.colorspace_settings.name = "Non-Color"
    image.pixels.foreach_set(composite.ravel())
    image.file_format = "PNG"
    image.filepath_raw = str(path)
    image.save()
    bpy.data.images.remove(image)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path)
    parser.add_argument("names", nargs="*")
    parser.add_argument("--assets", type=Path, default=ASSETS)
    parser.add_argument("--resume", action="store_true", help="skip finished frames in the same build")
    parser.add_argument("--level", type=int, choices=range(3), help="render a single detail level")
    args = parser.parse_args(sys.argv[sys.argv.index("--") + 1:])
    folder = args.assets.resolve()
    pieces = json.loads((folder / "undergrowth.json").read_text())
    patches = json.loads((ASSETS / "patches.json").read_text())
    scene, person = studio()
    mat = plant_material(folder)
    cache = {}
    plates = {}
    for name in args.names or [*pieces, *patches]:
        patch = patches.get(name)
        layout = arrange(name, patch, pieces)
        radius = (patch or pieces[name])["radius"]
        height = max(pieces[key]["height"] * size for key, _, _, size, _ in layout)
        directory = args.out.resolve() / name
        directory.mkdir(parents=True, exist_ok=True)
        for level in range(3) if args.level is None else [args.level]:
            paths = {d: directory / f"{level}_{d}m.png" for d in DISTANCES}
            pending = [d for d in DISTANCES if not args.resume or not paths[d].is_file()]
            if not pending:
                continue
            if not patch:
                for distance in pending:
                    if distance != 1.5 and distance not in plates:
                        frame(scene.camera, person, distance, radius, height, patch)
                        plate = directory.parent / f"studio_{distance}m.png"
                        if not args.resume or not plate.is_file():
                            render(scene, plate)
                        plates[distance] = read_pixels(plate)
            group = []
            for key, x, y, size, turn in layout:
                if key not in cache:
                    cache[key] = load_piece(folder, key, mat)
                obj = bpy.data.objects.new(key, cache[key][level])
                bpy.context.collection.objects.link(obj)
                obj.location = (x, y, 0)
                obj.rotation_euler.z = turn
                obj.scale = (size,) * 3
                group.append(obj)
            for distance in pending:
                frame(scene.camera, person, distance, radius, height, patch)
                if not patch and distance != 1.5:
                    render_piece(scene, group[0], plates[distance], paths[distance])
                else:
                    render(scene, paths[distance])
                print("Saved", paths[distance], flush=True)
            for obj in group:
                bpy.data.objects.remove(obj, do_unlink=True)


if __name__ == "__main__":
    main()
