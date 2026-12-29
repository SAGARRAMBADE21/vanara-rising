"""flock /tmp/render.lock /tmp/blender/run.sh -b --python-exit-code 1 --python look.py -- output_dir [id ...]"""
import json
import sys
from math import cos, pi, radians, sin
from pathlib import Path

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROCKS = Path(__file__).resolve().parents[3] / "game/models/nature/rocks"


def material(name, colour):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    shader = mat.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*colour, 1)
    # Baked occlusion modulates the sky fill in this direct-light rig.
    shader.inputs["Emission Color"].default_value = (*colour, 1)
    shader.inputs["Emission Strength"].default_value = .38
    mat.cycles.emission_sampling = "NONE"
    shader.inputs["Roughness"].default_value = 0.85
    return mat


def load(name):
    bpy.ops.import_scene.gltf(filepath=str(ROCKS / f"{name}.glb"))
    ob = next(o for o in bpy.context.selected_objects if o.type == "MESH"
              and name + "_0" in (o.name, o.data.name))
    mesh = ob.data
    for obj in list(bpy.context.selected_objects):
        bpy.data.objects.remove(obj, do_unlink=True)

    mat = material(name, (1, 1, 1))
    mesh.materials.clear()
    mesh.materials.append(mat)
    nodes, link = mat.node_tree.nodes, mat.node_tree.links.new
    surface = nodes["Principled BSDF"].inputs

    def texture(kind):
        tex = nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(str(ROCKS / f"{name}_{kind}.webp"))
        if kind != "colour":
            tex.image.colorspace_settings.name = "Non-Color"
        return tex.outputs["Color"]

    channels = nodes.new("ShaderNodeSeparateColor")
    link(texture("arm"), channels.inputs["Color"])
    link(channels.outputs["Green"], surface["Roughness"])
    link(channels.outputs["Blue"], surface["Metallic"])
    ao = nodes.new("ShaderNodeMixRGB")
    ao.blend_type = "MULTIPLY"
    ao.inputs[0].default_value = 1
    link(texture("colour"), ao.inputs[1])
    link(channels.outputs["Red"], ao.inputs[2])
    link(ao.outputs[0], surface["Base Color"])
    link(ao.outputs[0], surface["Emission Color"])
    normal = nodes.new("ShaderNodeNormalMap")
    link(texture("normal"), normal.inputs["Color"])
    link(normal.outputs["Normal"], surface["Normal"])
    return mesh


def assemble(parts):
    meshes = {}
    points = []
    for name, (x, y, z), angles, scale in parts:
        if name not in meshes:
            meshes[name] = load(name)
        mesh = meshes[name]
        ob = bpy.data.objects.new(name, mesh)
        bpy.context.collection.objects.link(ob)
        # Godot YXZ in Blender's X, -Z, Y frame.
        yaw, pitch, roll = map(radians, angles)
        ob.matrix_world = (Matrix.Translation((x, -z, y)) @ Matrix.Rotation(yaw, 4, "Z")
                           @ Matrix.Rotation(pitch, 4, "X") @ Matrix.Rotation(-roll, 4, "Y")
                           @ Matrix.Scale(scale, 4))
        p = np.empty(len(mesh.vertices) * 3, np.float32)
        mesh.vertices.foreach_get("co", p)
        m = np.array(ob.matrix_world)
        points.append(p.reshape(-1, 3) @ m[:3, :3].T + m[:3, 3])
    return np.concatenate(points)


def figure():
    # A plain survey mannequin. Rings are height, lateral and forward offsets, half-width and depth.
    vertices, faces = [], []

    def loft(rows, side=1):
        start = len(vertices)
        for i, (z, x, y, w, d) in enumerate(rows):
            for j in range(16):
                t = j * pi / 8
                vertices.append((side*x + w*cos(t), y + d*sin(t), z))
                if i:
                    a, b = start + 16*i + j, start + 16*i + (j+1) % 16
                    faces.append((a-16, b-16, b, a))

    loft([(1,.01,0,.03,.03), (1.07,.01,0,.18,.12), (1.16,.01,0,.19,.14),
          (1.33,.02,0,.16,.12), (1.53,.03,0,.23,.16), (1.65,.03,0,.25,.14),
          (1.71,.03,0,.22,.1), (1.76,.03,0,.09,.08), (1.86,.03,0,.08,.07)])
    loft([(1.81,.03,-.06,.03,.03), (1.85,.03,-.05,.085,.10), (1.96,.03,-.035,.11,.13),
          (2.04,.03,-.025,.10,.115), (2.09,.03,-.025,.06,.07), (2.10,.03,-.025,0,0)])
    for s in (-1, 1):
        y = .09*s
        loft([(0,.17,y-.07,.06,.15), (.05,.17,y-.07,.064,.16), (.135,.17,y,.045,.06),
              (.33,.16,y+.02,.079,.09), (.56,.15,y-.03,.07,.08), (.86,.12,0,.112,.118),
              (1.08,.10,0,.105,.11), (1.16,.10,0,.07,.06)], s)
        loft([(.89,.36,-.13,0,0), (.98,.36,-.10,.038,.065), (1.07,.36,-.08,.036,.044),
              (1.25,.34,0,.061,.071), (1.35,.33,.02,.058,.063), (1.56,.285,0,.085,.085),
              (1.67,.25,0,.078,.076), (1.71,.225,0,0,0)], s)
    mesh = bpy.data.meshes.new("2.1 m")
    mesh.from_pydata(vertices, [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(faces))
    ob = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.collection.objects.link(ob)
    mesh.materials.append(material("Ochre", (.63, .16, .036)))
    return ob


def studio():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 48
    scene.cycles.use_denoising = True
    scene.cycles.denoising_quality = "FAST"
    scene.cycles.denoising_input_passes = "RGB_ALBEDO"
    scene.cycles.denoising_prefilter = "NONE"
    scene.cycles.max_bounces = 0
    scene.cycles.adaptive_threshold = .1
    scene.cycles.adaptive_min_samples = 2
    scene.render.resolution_x, scene.render.resolution_y = 960, 540
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.world = bpy.data.worlds.new("Sky")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs["Color"].default_value = (.47, .59, .76, 1)
    scene.world.cycles.sampling_method = "NONE"
    bpy.ops.object.light_add(type="SUN")
    sun = bpy.context.object
    sun.data.energy = 5
    sun.data.angle = radians(1.5)
    sun.data.color = (1, .81, .60)
    bpy.ops.mesh.primitive_plane_add(size=2000)
    bpy.context.object.data.materials.append(material("Ground", (.22, .19, .15)))
    bpy.ops.object.camera_add()
    scene.camera = bpy.context.object
    scene.camera.data.clip_start = .005
    return scene, sun, figure()


def inspect(name, parts, out, views=("near", "12m", "60m")):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    points = assemble(parts or [[name, [0, 0, 0], [0, 0, 0], 1]])
    scene, sun, man = studio()
    cam = scene.camera
    w, d, h = np.ptp(points, axis=0)
    # An oblique view reveals the depth under the lips and around the bend.
    approach = {"cliff_overhang_a": 38, "cliff_overhang_b": -38,
                "cliff_gorge_corner": -34}.get(name, 7)
    for view, distance, angle in (("near", 3, -22), ("12m", 12, approach), ("60m", 60, -12 if parts else 148)):
        if view not in views:
            continue
        theta = radians(angle)
        front = Vector((sin(theta), cos(theta), 0))
        left = Vector((cos(theta), -sin(theta), 0))
        extent = points @ left
        width = np.ptp(extent)
        depth = points @ front
        edge = depth.max()
        centre = (extent.min() + extent.max()) * .5
        near = view == "near"
        if near:
            distance = min(4.5, max(.24, max(w, d, h) * (.63 if h < .25 else 1.14)))
            if parts:
                # Approach the local wall instead of stopping at the outermost toe of a long cliff.
                strip = (abs(extent - centre) < 2.4) & (points[:, 2] < 3)
                if strip.any():
                    edge = depth[strip].max()
        # Keep a scale reference just beyond the silhouette, or against the wall for wide shots.
        if width < 6:
            centre -= .42 if not near else min(.38, width*.19)
            marker = extent.min() - .68
            ahead = min(0, edge)
            if near:
                ahead = min(edge, distance - max(4.3, (centre - marker + .48)*1.7))
                if h < .25:
                    marker = centre - 5.4
                    ahead = edge + distance - 13.3
                elif h < 1.4:
                    marker = centre - 2.98
                    ahead = edge + distance - 7.4
        else:
            marker = centre - min(1.46 if near else width*.24, 5)
            ahead = edge + .35
        man.location = left * marker + front * ahead
        man.rotation_euler.z = -theta + .45
        height = min(h*.48, 1.12 if near else (4 if view == "12m" else 20))
        eye = max(1.55, height) if not near else height + (0 if h < 1.4 else distance*.08)
        if near and h < .25:
            eye = height + distance * .135
        if width < 6 and not near:
            height = max(.93, height)
        if near and parts:
            height, eye = 1.39, 1.2
        target = left * centre + front * (edge if near else 0) + Vector((0, 0, height))
        cam.location = front * (edge + distance) + left * centre + Vector((0, 0, eye))
        cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
        span = max(width + 1.3, max(h, 2.1)*16/9) * 1.18
        if near:
            cam.data.lens = 26 if parts else 29
        else:
            cam.data.lens = max(23 if view == "12m" else 30, min(260, distance * 36 / span))
        sun.rotation_euler = (left * .82 - front * .55 - Vector((0, 0, .46))).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(out / f"{name}_{view}.png")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    folder, *ids = sys.argv[sys.argv.index("--") + 1:]
    cliffs = ROCKS / "cliffs.json"
    layouts = json.loads(cliffs.read_text()) if cliffs.exists() else {}
    for item in ids or sorted([p.stem for p in ROCKS.glob("*.glb")] + list(layouts)):
        asset, _, view = item.partition(":")
        if view and view not in ("near", "12m", "60m"):
            raise ValueError(item)
        views = (view,) if view else ("near", "12m", "60m")
        inspect(asset, layouts.get(asset, {}).get("parts"), Path(folder).resolve(), views)
