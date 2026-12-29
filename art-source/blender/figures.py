"""Builds one figure. blender -b --python figures.py -- <id> <clay|full> [folder for pictures]"""
import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
import bpy, numpy as np
from kit import *
from sculpt import *
import vanara

T0 = time.time()
ID, MODE = sys.argv[sys.argv.index("--") + 1:][:2]
LOOK = Path(sys.argv[sys.argv.index("--") + 3]) if len(sys.argv) > sys.argv.index("--") + 3 else None
say = lambda *a: print(*a, round(time.time() - T0, 1), "s", flush=True)

clear()
scene = use_gpu(32)
J = vanara.JOINTS
trunk, face = Clay(), Clay()
vanara.body(trunk, J, heavy=1.12)
vanara.head(face, J["head"])
d, lo = trunk.field((-0.78, -0.26, -0.01), (0.78, 0.36, 1.74), 0.005)
high_body = mesh(d, lo, 0.005, "body_high", 1)
say("body", len(high_body.data.polygons))
o = np.array(J["head"])
d, lo = face.field(o + (-0.125, -0.13, -0.10), o + (0.125, 0.14, 0.25), 0.0016)
high_head = mesh(d, lo, 0.0016, "head_high", 1)
say("head", len(high_head.data.polygons))

if MODE == "clay":
    cam = studio(scene, 24, (600, 760))
    skin = material("clay")
    skin.use_nodes = True
    p = skin.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0.42, 0.24, 0.15, 1)
    p.inputs["Roughness"].default_value = 0.55
    white = material("eye")
    white.use_nodes = True
    white.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.8, 0.78, 0.74, 1)
    white.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.1
    for ob in (high_body, high_head):
        ob.data.materials.append(skin)
    for s in (1, -1):
        e = vanara.eye_at(o) * (s, 1, 1)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.0146, location=e, segments=48, ring_count=24)
        bpy.context.object.data.materials.append(white)
        bpy.ops.object.shade_smooth()
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.0068, location=e + (0, 0.0086, 0), segments=32, ring_count=16)
        dark = material("iris"); dark.use_nodes = True
        dark.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.03, 0.012, 0.005, 1)
        dark.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.08
        bpy.context.object.data.materials.append(dark)
    shots = {"1front": ((0.6, 5.6, 1.15), (0, 0, 0.93), 100), "2side": ((5.2, 2.0, 1.2), (0, 0, 0.93), 100), "3back": ((-2.6, -5.0, 1.3), (0, 0, 0.93), 100),
             "4face": ((0.0, 1.5, 1.72), (0, 0, 1.72), 150), "5face34": ((0.75, 1.25, 1.75), (0, 0.02, 1.72), 150), "6faceside": ((1.45, 0.25, 1.72), (0, 0.03, 1.72), 150)}
    for name, (eye, at, lens) in shots.items():
        shoot(cam, LOOK / f"{name}.png", eye, at, lens)
    say("pictures")
