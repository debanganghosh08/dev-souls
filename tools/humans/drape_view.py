"""Clay pictures of nets, for the builder's own eyes: blender -b --factory-startup --python drape_view.py -- in.npz out.png
in.npz: names, <name>_v, <name>_t, <name>_c (colour), views = [[turn degrees, eye height, look height, lens width metres], ...]"""
import math
import sys

import bpy
import numpy as np

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
d = np.load(src, allow_pickle=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
for name in d["names"]:
    v, t, c = d[f"{name}_v"], d[f"{name}_t"], d[f"{name}_c"]
    m = bpy.data.meshes.new(str(name))
    m.from_pydata(np.stack([v[:, 0], -v[:, 2], v[:, 1]], 1).tolist(), [], t.tolist())
    m.polygons.foreach_set("use_smooth", [True] * len(m.polygons))
    o = bpy.data.objects.new(str(name), m)
    s.collection.objects.link(o)
    mat = bpy.data.materials.new(str(name))
    mat.use_nodes = True
    b = mat.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*[float(x) for x in c], 1)
    b.inputs["Roughness"].default_value = 0.8
    m.materials.append(mat)
s.render.engine = "CYCLES"
s.cycles.samples, s.cycles.use_denoising, s.cycles.max_bounces = 24, True, 3
s.render.threads_mode, s.render.threads = "FIXED", 4
w = bpy.data.worlds.new("w")
s.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.75, 0.76, 0.8, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.angle = 2.6, 0.15
s.collection.objects.link(sun)
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
s.collection.objects.link(cam)
s.camera = cam
cam.data.type = "ORTHO"
s.render.resolution_x, s.render.resolution_y = 640, 800
s.view_settings.view_transform = "Standard"
for k, (turn, eye, look, wide) in enumerate(d["views"]):
    a = math.radians(turn)
    cam.data.ortho_scale = wide * 1.25
    at = np.array([3 * math.sin(a), -3 * math.cos(a), eye])
    to = np.array([0, 0, look]) - at
    cam.location = at.tolist()
    import mathutils
    cam.rotation_euler = mathutils.Vector(to.tolist()).to_track_quat("-Z", "Y").to_euler()
    b = a - 0.7
    sun.rotation_euler = mathutils.Vector((-math.sin(b), math.cos(b), -0.9)).to_track_quat("-Z", "Y").to_euler()
    s.render.filepath = dst.replace(".png", f"_{k}.png")
    bpy.ops.render.render(write_still=True)
