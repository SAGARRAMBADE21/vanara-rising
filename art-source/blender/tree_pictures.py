"""Pictures of the trees: a look at them while they are being made, and the eight sides of each for the distance."""
import json
from pathlib import Path
import bpy, numpy as np
from kit import *

SIDES, CELL = 8, 256


def picture(name, space):
    im = bpy.data.images.load(str(GAME / "textures" / name), check_existing=True)
    im.colorspace_settings.name, im.alpha_mode = space, "CHANNEL_PACKED"
    return im


def shade(mat, part):
    """part: look (lit), colour or normal (given out as it is)."""
    m = material(mat)
    m.use_nodes = True
    t = m.node_tree
    t.nodes.clear()

    def new(kind, **kw):
        n = t.nodes.new(kind)
        for a, b in kw.items():
            setattr(n, a, b)
        return n
    link = t.links.new
    out, tint, sep, tex = new("ShaderNodeOutputMaterial"), new("ShaderNodeVertexColor", layer_name="Color"), new("ShaderNodeSeparateColor"), new("ShaderNodeTexImage")
    link(tint.outputs[0], sep.inputs[0])
    if mat == "leaf":
        tex.image = picture("leaves_colour.webp", "sRGB")
    else:       # five barks below each other
        tex.image = picture("bark_colour.webp", "sRGB")
        uv, cut, layer = new("ShaderNodeUVMap"), new("ShaderNodeSeparateXYZ"), new("ShaderNodeMath", operation="MULTIPLY_ADD")
        link(uv.outputs[0], cut.inputs[0])
        flo, frac, add, down, put = new("ShaderNodeMath", operation="FLOOR"), new("ShaderNodeMath", operation="FRACT"), new("ShaderNodeMath", operation="ADD"), new("ShaderNodeMath", operation="DIVIDE"), new("ShaderNodeCombineXYZ")
        eight = new("ShaderNodeMath", operation="MULTIPLY")
        eight.inputs[1].default_value = 8
        link(tint.outputs[1], eight.inputs[0]), link(eight.outputs[0], flo.inputs[0])
        turn = new("ShaderNodeMath", operation="SUBTRACT")
        turn.inputs[0].default_value = 4
        link(flo.outputs[0], turn.inputs[1]), link(cut.outputs[1], frac.inputs[0]), link(frac.outputs[0], add.inputs[0]), link(turn.outputs[0], add.inputs[1])
        down.inputs[1].default_value = 5
        link(add.outputs[0], down.inputs[0]), link(cut.outputs[0], put.inputs[0]), link(down.outputs[0], put.inputs[1]), link(put.outputs[0], tex.inputs[0])
    dim = new("ShaderNodeMapRange")
    dim.inputs[3].default_value = 0.42 if mat == "leaf" else 0.3
    link(sep.outputs[2], dim.inputs[0])
    mul = new("ShaderNodeVectorMath", operation="SCALE")
    link(tex.outputs[0], mul.inputs[0]), link(dim.outputs[0], mul.inputs["Scale"])
    if part == "normal":
        emit = new("ShaderNodeEmission")
        geo, tr = new("ShaderNodeAttribute", attribute_name="flat_normal"), new("ShaderNodeVectorTransform", vector_type="NORMAL", convert_from="WORLD", convert_to="CAMERA")
        half = new("ShaderNodeVectorMath", operation="MULTIPLY_ADD")
        half.inputs[1].default_value, half.inputs[2].default_value = (0.5, 0.5, -0.5), (0.5, 0.5, 0.5)
        link(geo.outputs["Vector"], tr.inputs[0]), link(tr.outputs[0], half.inputs[0]), link(half.outputs[0], emit.inputs[0])
        shown = emit
    elif part == "colour":
        shown = new("ShaderNodeEmission")
        link(mul.outputs[0], shown.inputs[0])
    else:
        diff = new("ShaderNodeBsdfDiffuse")
        link(mul.outputs[0], diff.inputs[0])
        shown = diff
        if mat == "leaf":
            thr, both = new("ShaderNodeBsdfTranslucent"), new("ShaderNodeMixShader")
            both.inputs[0].default_value = 0.35
            link(mul.outputs[0], thr.inputs[0]), link(diff.outputs[0], both.inputs[1]), link(thr.outputs[0], both.inputs[2])
            shown = both
    if mat == "leaf":
        gone, mix, sharp = new("ShaderNodeBsdfTransparent"), new("ShaderNodeMixShader"), new("ShaderNodeMath", operation="GREATER_THAN")
        sharp.inputs[1].default_value = 0.42
        link(tex.outputs[1], sharp.inputs[0]), link(sharp.outputs[0], mix.inputs[0]), link(gone.outputs[0], mix.inputs[1]), link(shown.outputs[0], mix.inputs[2]), link(mix.outputs[0], out.inputs[0])
    else:
        link(shown.outputs[0], out.inputs[0])


def camera(scene, width, height):
    scene.render.resolution_x, scene.render.resolution_y = width, height
    cam = bpy.data.objects.get("cam") or bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    if not cam.users_collection:
        scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, cam.data.clip_end = "ORTHO", 300
    return cam


def points(ob):
    v = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", v)
    return v.reshape(-1, 3)


def look(objects, folder):
    """Both levels of each tree in one row, in sunlight."""
    folder.mkdir(parents=True, exist_ok=True)
    scene = use_gpu(24)
    scene.cycles.transparent_max_bounces = 40
    scene.cycles.max_bounces = 3
    scene.world = bpy.data.worlds.new("w")
    scene.world.use_nodes = True
    scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.60, 0.85, 1)
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.exposure = 0.6
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color, sun.rotation_euler = 4.5, 0.01, (1, 0.93, 0.82), (0.8, 0.25, 0.6)
    scene.collection.objects.link(sun)
    for m in ("bark", "leaf"):
        shade(m, "look")
    everything = [o for pair in objects.values() for o in pair]
    for name, pair in objects.items():
        P = points(pair[0])
        high, wide = P[:, 2].max() * 1.03, np.percentile(np.abs(P[:, :2]), 99.9) * 2.1
        cam = camera(scene, int(720 * max(wide * 2 / high, 0.5)), 720)
        for o in everything:
            o.hide_render = o not in pair
        pair[0].location.x, pair[1].location.x = -wide / 2, wide / 2
        for o in pair[2:]:
            o.hide_render = True
        cam.data.ortho_scale = max(high, wide * 2)
        cam.location, cam.rotation_euler = (0, -80, high / 2 + 0.0), (np.pi / 2, 0, 0)
        scene.render.filepath = str(folder / f"{name}.png")
        bpy.ops.render.render(write_still=True)


def cards(objects):
    """Eight sides of every tree, colour with cover and normals, into cards_cache.npz for pack_cards.py."""
    scene = use_gpu(24)
    scene.render.film_transparent = True
    scene.cycles.transparent_max_bounces, scene.cycles.max_bounces = 64, 0
    scene.view_settings.view_transform = "Raw"
    scene.render.image_settings.file_format, scene.render.image_settings.color_mode = "OPEN_EXR", "RGBA"
    cam = camera(scene, CELL, CELL)
    trees = {n: p[0] for n, p in objects.items()}
    for ob in [o for p in objects.values() for o in p]:
        ob.hide_render = True
    for ob in trees.values():
        me = ob.data
        n = np.zeros(len(me.loops) * 3, np.float32)
        me.corner_normals.foreach_get("vector", n)
        me.attributes.new("flat_normal", "FLOAT_VECTOR", "CORNER").data.foreach_set("vector", n)
    got, sizes = {}, {}
    shot = Path(__file__).parent / "shot.exr"
    for part in ("colour", "normal"):
        big = np.zeros((len(trees) * CELL, SIDES * CELL, 4), np.float16)
        for m in ("bark", "leaf"):
            shade(m, part)
        for y, (name, ob) in enumerate(trees.items()):
            P = points(ob)
            size = float(max(np.percentile(np.hypot(P[:, 0], P[:, 1]), 99.7) * 2.04, P[:, 2].max() * 1.02))
            sizes[name] = round(size, 3)
            cam.data.ortho_scale = size
            ob.hide_render = False
            for k in range(SIDES):      # side k is seen from the angle k * 45 degrees, counted from +x to +y
                a = k * 2 * np.pi / SIDES
                cam.location = (np.cos(a) * 100, np.sin(a) * 100, size / 2)
                cam.rotation_euler = (np.pi / 2, 0, a + np.pi / 2)
                scene.render.filepath = str(shot)
                bpy.ops.render.render(write_still=True)
                im = bpy.data.images.load(str(shot))
                im.colorspace_settings.name = "Non-Color"
                a_ = np.empty(CELL * CELL * 4, np.float32)
                im.pixels.foreach_get(a_)
                bpy.data.images.remove(im)
                big[y * CELL:(y + 1) * CELL, k * CELL:(k + 1) * CELL] = a_.reshape(CELL, CELL, 4)[::-1]
            ob.hide_render = True
        got[part] = big
    shot.unlink(missing_ok=True)
    np.savez_compressed(Path(__file__).parent / "cards_cache.npz", **got)
    (GAME / "models/nature/cards.json").write_text(json.dumps({"sides": SIDES, "rows": len(trees), "trees": {n: {"cell": i, "size": sizes[n]} for i, n in enumerate(trees)}}, indent=1) + "\n", encoding="utf-8")
