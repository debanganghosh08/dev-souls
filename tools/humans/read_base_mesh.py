"""Runs inside Blender: takes the realistic woman out of Blender's Human Base Meshes v1.4.1 (CC0) as plain numbers, at every
level of her sculpt, for tools/humans/heroes.py.

    blender --background --factory-startup --disable-autoexec <bundle.blend> --python tools/humans/read_base_mesh.py -- <out dir>

Only the realistic objects are read: nothing stylised, no rig."""
import os
import sys

import bpy
import numpy as np

WANTED = ("GEO-body_female_realistic", "GEO-head_animation_realistic", "GEO-head_sculpting_realistic")
out = sys.argv[sys.argv.index("--") + 1]
os.makedirs(out, exist_ok=True)


def numbers(mesh):
    n, loops, polys = len(mesh.vertices), len(mesh.loops), len(mesh.polygons)
    v, vi, start, total = np.empty(n * 3, "f4"), np.empty(loops, "i4"), np.empty(polys, "i4"), np.empty(polys, "i4")
    mesh.vertices.foreach_get("co", v)
    mesh.loops.foreach_get("vertex_index", vi)
    mesh.polygons.foreach_get("loop_start", start)
    mesh.polygons.foreach_get("loop_total", total)
    got = {"v": v.reshape(-1, 3), "vi": vi, "start": start, "total": total}
    sets = np.empty(polys, "i4")
    mesh.polygons.foreach_get("material_index", sets)
    got["mat"] = sets
    if mesh.uv_layers:
        uv = np.empty(loops * 2, "f4")
        mesh.uv_layers.active.data.foreach_get("uv", uv)
        got["uv"] = uv.reshape(-1, 2)
    for a in mesh.attributes:
        if a.domain in ("FACE", "POINT") and a.data_type in ("INT", "FLOAT", "BOOLEAN") and not a.name.startswith("."):
            x = np.empty(len(a.data), "f4")
            a.data.foreach_get("value", x)
            got[a.domain + "_" + a.name] = x
    return got


for ob in bpy.data.objects:
    if ob.type != "MESH" or not ob.name.startswith(WANTED):
        continue
    if ob.name not in bpy.context.scene.collection.all_objects:
        bpy.context.scene.collection.objects.link(ob)
    many = next((m for m in ob.modifiers if m.type == "MULTIRES"), None)
    print("BASE", ob.name, len(ob.data.vertices), [m.type for m in ob.modifiers], many.total_levels if many else 0, [m.name if m else None for m in ob.data.materials], [a.name for a in ob.data.attributes], tuple(round(x, 3) for x in ob.dimensions), ob.parent, flush=True)
    for level in range((many.total_levels if many else 0) + 1):
        if many:
            many.levels = many.sculpt_levels = many.render_levels = level
        ob.hide_viewport = False
        bpy.context.view_layer.update()
        eva = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
        got = numbers(eva.to_mesh())
        got["world"] = np.array(ob.matrix_world, "f4")
        np.savez_compressed(os.path.join(out, f"{ob.name}_{level}.npz"), **got)
        eva.to_mesh_clear()
