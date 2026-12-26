"""Hangs cloth in Blender (W28): blender -b --factory-startup -t 10 --python drape_sim.py -- in.npz out.npz
in.npz: v, quads, rest (the flat measure of the cloth), pin (0..1), body (steps, n, 3), body_t, pins (steps, m, 3) with
pin_ids: where the pinned points are at every step; frames = [settle, move, settle]; set: json of the numbers below;
floor: heights (steps) of a seat under her, or empty. out.npz: v, the cloth at the end. y is up in both files."""
import json
import sys
import time

import bpy
import numpy as np

src, dst = sys.argv[sys.argv.index("--") + 1:][:2]
d = np.load(src, allow_pickle=True)
say = {"quality": 8, "mass": 0.18, "tension": 18, "compression": 14, "shear": 5, "bending": 0.25, "air": 1.0, "damp": 6.0, "self": True, "gap": 0.0028, "self_gap": 0.0022, "gravity": 1.0,
       "shrink": 0.0, "pressure": 0.0, "friction": 8.0} | json.loads(str(d["set"]))
up = lambda v: np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1)
back = lambda v: np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1)
bpy.ops.wm.read_factory_settings(use_empty=True)
s = bpy.context.scene
s.render.fps = 24
a, m, z = [int(x) for x in d["frames"]]
steps = len(d["body"])
s.frame_start, s.frame_end = 1, a + m + z


def thing(name, v, faces):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(up(v).tolist(), [], faces.tolist())
    o = bpy.data.objects.new(name, mesh)
    s.collection.objects.link(o)
    return o


def move(o, stages):
    """One shape for every step, each handed over to the next between frames a and a + m."""
    o.shape_key_add(name="Basis")
    keys = []
    for k in range(1, len(stages)):
        key = o.shape_key_add(name=f"s{k}")
        key.data.foreach_set("co", up(stages[k]).ravel())
        keys.append(key)
    at = lambda k: a + m * k / max(len(stages) - 1, 1)
    for k, key in enumerate(keys, 1):
        for f, x in ((at(k - 1), 0.0), (at(k), 1.0)) + (((at(k + 1), 0.0),) if k < len(keys) else ()):
            key.value = x
            key.keyframe_insert("value", frame=f)
    if o.data.shape_keys.animation_data:
        for c in o.data.shape_keys.animation_data.action.fcurves:
            for p in c.keyframe_points:
                p.interpolation = "LINEAR"


def collide(o, gap):
    o.modifiers.new("c", "COLLISION")
    o.collision.thickness_outer, o.collision.thickness_inner = gap, 0.02
    o.collision.cloth_friction, o.collision.damping = say["friction"], 0.6


body = thing("body", d["body"][0], d["body_t"])
move(body, d["body"])
collide(body, 0.0025)
if len(d["floor"]):
    x, y = np.meshgrid(np.linspace(-0.5, 0.5, 9), np.linspace(-0.6, 0.6, 9))
    i = np.arange(81).reshape(9, 9)
    q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    seat = thing("seat", np.stack([x.ravel(), np.full(81, d["floor"][0]), y.ravel()], 1), q)
    move(seat, np.stack([np.stack([x.ravel(), np.full(81, h), y.ravel()], 1) for h in d["floor"]]))
    collide(seat, 0.002)
cloth = thing("cloth", d["v"], d["quads"])
stages = np.repeat(d["v"][None], steps, 0)
stages[:, d["pin_ids"]] = d["pins"]
move(cloth, stages)
rest = cloth.shape_key_add(name="rest")
rest.data.foreach_set("co", up(d["rest"]).ravel())
rest.value = 0.0
g = cloth.vertex_groups.new(name="pin")
for i, x in enumerate(d["pin"]):
    if x > 0:
        g.add([i], float(x), "REPLACE")
c = cloth.modifiers.new("cloth", "CLOTH")
t, k = c.settings, c.collision_settings
t.quality, t.mass, t.air_damping = say["quality"], say["mass"], say["air"]
t.tension_stiffness, t.compression_stiffness, t.shear_stiffness, t.bending_stiffness = say["tension"], say["compression"], say["shear"], say["bending"]
t.tension_damping, t.compression_damping, t.shear_damping, t.bending_damping = say["damp"], say["damp"], say["damp"], 0.5
t.bending_model = "ANGULAR"
t.vertex_group_mass, t.pin_stiffness = "pin", 1.0
t.rest_shape_key = rest
t.effector_weights.gravity = say["gravity"]
t.shrink_min = say["shrink"]
if say["pressure"]:
    t.use_pressure, t.uniform_pressure_force = True, say["pressure"]
k.use_collision, k.distance_min, k.collision_quality = True, say["gap"], 4
k.use_self_collision, k.self_distance_min, k.self_friction = say["self"], say["self_gap"], 3.0
c.point_cache.frame_start, c.point_cache.frame_end = 1, s.frame_end
t0, seen = time.time(), []
keep = [int(x) for x in d["keep"]] if "keep" in d.files else []
for f in range(1, s.frame_end + 1):
    s.frame_set(f)
    if f == s.frame_end or f in keep:
        e = cloth.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
        v = np.empty(len(e.vertices) * 3, np.float32)
        e.vertices.foreach_get("co", v)
        seen.append(back(v.reshape(-1, 3)))
print(f"draped {len(d['v'])} points, {s.frame_end} frames, {time.time() - t0:.0f} s")
np.savez(dst, v=seen[-1], seen=np.array(seen))
