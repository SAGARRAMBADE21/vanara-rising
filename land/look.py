"""Shape pictures of a cut-out of the measured map, for choosing a place. Colours only show slope and height.
blender -b --python land/look.py -- <yosemite_2m.npy> <column> <row> <out folder> <name> <camera;camera...>
A camera is: x,y,height above ground,target x,target y,target height above ground,lens   (metres from the centre, x east, y north)"""
import sys
import bpy
import numpy as np
from mathutils import Vector

src, col, row, out, name, cams = sys.argv[sys.argv.index("--") + 1:]
col, row = int(col), int(row)
full = np.load(src, mmap_mode="r")


def cut(half, step):
    a = np.asarray(full[row - half:row + half + 1:step, col - half:col + half + 1:step])
    return np.ascontiguousarray(a[:, ::-1])          # mirrored: our own valley


near, far = cut(1008, 2), cut(3000, 10)
base = float(np.percentile(near, 1))
near, far = near - base, far - base


def ground(x, y):
    c = int(np.clip(round((x + 2016) / 4), 0, near.shape[1] - 1)); r = int(np.clip(round((2016 - y) / 4), 0, near.shape[0] - 1))
    return float(near[r, c])


def grid(label, h, cell, hole=0):
    n = h.shape[0]
    a = (np.arange(n) - (n - 1) / 2) * cell
    x, y = np.meshgrid(a, -a)
    z = h.copy()
    if hole:
        z[(np.abs(x) < hole) & (np.abs(y) < hole)] -= 60
    i = np.arange(n * n, dtype=np.int32).reshape(n, n)
    quads = np.stack([i[1:, :-1], i[1:, 1:], i[:-1, 1:], i[:-1, :-1]], -1).reshape(-1, 4)
    me = bpy.data.meshes.new(label)
    me.vertices.add(n * n); me.vertices.foreach_set("co", np.stack([x, y, z], -1).astype(np.float32).ravel())
    me.loops.add(quads.size); me.loops.foreach_set("vertex_index", quads.ravel())
    me.polygons.add(len(quads)); me.polygons.foreach_set("loop_start", np.arange(0, quads.size, 4, dtype=np.int32))
    me.update(calc_edges=True); me.shade_smooth()
    ob = bpy.data.objects.new(label, me); bpy.context.collection.objects.link(ob); me.materials.append(mat)


bpy.ops.wm.read_factory_settings(use_empty=True)
mat = bpy.data.materials.new("ground"); mat.use_nodes = True
t = mat.node_tree; bsdf = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED"); bsdf.inputs["Roughness"].default_value = 1
geo = t.nodes.new("ShaderNodeNewGeometry"); sep = t.nodes.new("ShaderNodeSeparateXYZ"); t.links.new(geo.outputs["True Normal"], sep.inputs[0])
ramp = t.nodes.new("ShaderNodeValToRGB"); e = ramp.color_ramp.elements
e[0].position, e[0].color = 0.62, (0.30, 0.27, 0.24, 1); e[1].position, e[1].color = 0.80, (0.055, 0.085, 0.03, 1)
g = e.new(0.985); g.color = (0.06, 0.09, 0.03, 1); g = e.new(0.999); g.color = (0.16, 0.19, 0.06, 1)
t.links.new(sep.outputs["Z"], ramp.inputs[0]); t.links.new(ramp.outputs[0], bsdf.inputs["Base Color"])
grid("near", near, 4); grid("far", far, 20, 2010)
s = bpy.context.scene
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN")); s.collection.objects.link(sun)
sun.data.energy, sun.data.angle, sun.data.color = 6.5, 0.01, (1, 0.84, 0.66); sun.rotation_euler = (1.12, 0, -0.75)
w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); bg.inputs[0].default_value = (0.42, 0.56, 0.78, 1); bg.inputs[1].default_value = 0.75
s.render.engine = "CYCLES"; p = bpy.context.preferences.addons["cycles"].preferences; p.compute_device_type = "OPTIX"; p.get_devices()
for d in p.devices: d.use = d.type == "OPTIX"
s.cycles.device, s.cycles.samples, s.cycles.use_denoising = "GPU", 32, True
s.render.resolution_x, s.render.resolution_y = 1200, 600; s.render.image_settings.file_format = "JPEG"; s.view_settings.view_transform = "AgX"
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); s.collection.objects.link(cam); s.camera = cam; cam.data.clip_end = 30000
for k, spec in enumerate(cams.split(";")):
    x, y, h, tx, ty, th, lens = map(float, spec.split(","))
    a, b = Vector((x, y, ground(x, y) + h)), Vector((tx, ty, ground(tx, ty) + th))
    cam.location, cam.rotation_euler, cam.data.lens = a, (b - a).to_track_quat("-Z", "Y").to_euler(), lens
    s.render.filepath = f"{out}/{name}{k}.jpg"; bpy.ops.render.render(write_still=True)
print("range", near.min(), near.max())
