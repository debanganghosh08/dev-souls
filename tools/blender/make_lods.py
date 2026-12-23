"""Game-ready LODs from a Poly Haven glTF scan (G-SCATTER).

    blender -b --factory-startup --python tools/blender/make_lods.py -- --manifest tools/lod-manifest.json [--only id,id] [--force]
    blender -b --factory-startup --python tools/blender/make_lods.py -- --src a.gltf --id name --class boulder

Writes assets/models/lod/<id>/<id>.gltf + .bin holding, per source object, nodes <object>_L0, _L1 (, _L2)
at the triangle targets of its class, plus <id>.lods.json (triangles and bounds, read by nobody at runtime:
it is for whoever writes data/dressing). Textures are NOT copied: the glTF points back at the source
asset's own textures by relative path, so Godot imports each texture once whatever uses it.

Every object is baked to world scale and re-centred: origin at the middle of its footprint, at its lowest
point. Class `cliff` is also turned so its open rock face looks down -Y in Blender, which is +Z in Godot:
LevelDressing's `face: slope` then points +Z out of the hillside.

Leaf cards (a material with an alpha map beside its base colour, or a non-opaque alphaMode) are thinned by
dropping whole loose cards and growing the survivors, because edge collapse shreds a card. Everything else
is collapsed.
"""
import json
import math
import os
import sys

import bmesh
import bpy
import numpy as np
from mathutils import Matrix

CLASSES = {
    "cliff": [12000, 3000, 600],
    "boulder": [4000, 1000, 200],
    "stone": [600, 120],
    "plant": [1500, 400],
    "log": [3000, 800, 200],
    "tree": [30000, 9000, 2500],
}
ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT_ROOT = os.path.join(ROOT, "assets", "models", "lod")
MAX_CARD_GROW = 1.8
# Set per asset and level in process(): the manifest's "grow" caps how far thinned cards are enlarged, so a
# leaf seen close up (L0) keeps its real size. CARD_SIZES collects the kept cards' longest side, for the report.
GROW_CAP = [MAX_CARD_GROW]
CARD_SIZES = []


def args_after_dashes():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = {"force": False}
    i = 0
    while i < len(argv):
        key = argv[i].lstrip("-")
        if key == "force":
            out["force"] = True
            i += 1
        else:
            out[key] = argv[i + 1]
            i += 2
    return out


def card_materials(src):
    """Names of the glTF materials that are alpha cards."""
    with open(src, "r", encoding="utf-8") as f:
        doc = json.load(f)
    folder = os.path.dirname(src)
    names = set()
    for mat in doc.get("materials", []):
        card = mat.get("alphaMode", "OPAQUE") != "OPAQUE"
        tex = mat.get("pbrMetallicRoughness", {}).get("baseColorTexture")
        if tex is not None:
            uri = doc["images"][doc["textures"][tex["index"]]["source"]].get("uri", "")
            alpha = os.path.splitext(uri.replace("_diff_", "_alpha_"))[0] + ".png"
            if "_diff_" in uri and os.path.exists(os.path.join(folder, alpha)):
                card = True
        if card:
            names.add(mat.get("name", ""))
    return names


def tri_count(obj):
    me = obj.data
    totals = np.zeros(len(me.polygons), dtype=np.int32)
    me.polygons.foreach_get("loop_total", totals)
    return int((totals - 2).sum())


def coords(me):
    co = np.zeros(len(me.vertices) * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    return co.reshape(-1, 3)


def set_coords(me, co):
    me.vertices.foreach_set("co", co.reshape(-1))
    me.update()


def only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def bake_and_centre(obj, cls):
    """World transform into the mesh, cliff face turned to -Y, origin at the foot. Returns open-face measure."""
    me = obj.data
    obj.parent = None
    me.transform(obj.matrix_world)
    obj.matrix_world = Matrix.Identity(4)
    openness = 0.0
    if cls == "cliff":
        n = len(me.polygons)
        normals = np.zeros(n * 3)
        areas = np.zeros(n)
        me.polygons.foreach_get("normal", normals)
        me.polygons.foreach_get("area", areas)
        mean = (normals.reshape(-1, 3) * areas[:, None]).sum(axis=0) / max(areas.sum(), 1e-9)
        openness = float(math.hypot(mean[0], mean[1]))
        if openness > 0.12:
            me.transform(Matrix.Rotation(-math.pi / 2.0 - math.atan2(mean[1], mean[0]), 4, "Z"))
    co = coords(me)
    lo = co.min(axis=0)
    hi = co.max(axis=0)
    co -= np.array([(lo[0] + hi[0]) / 2.0, (lo[1] + hi[1]) / 2.0, lo[2]])
    set_coords(me, co)
    return openness


def collapse(obj, target):
    n = tri_count(obj)
    if n <= target * 1.1 or n == 0:
        return
    only(obj)
    mod = obj.modifiers.new("lod", "DECIMATE")
    mod.ratio = max(target / n, 0.0005)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    left = tri_count(obj)
    if left > target * 1.5:
        # Some scans carry coincident, unwelded vertices that collapse will not cross: weld and go again.
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bm.to_mesh(obj.data)
        bm.free()
        obj.data.update()
        left = tri_count(obj)
        print("LOD weld %s: %d tris after welding" % (obj.name, left))
        if left > target * 1.1:
            mod = obj.modifiers.new("lod", "DECIMATE")
            mod.ratio = max(target / left, 0.0005)
            bpy.ops.object.modifier_apply(modifier=mod.name)


def islands(me):
    """Connected-component label per vertex (smallest vertex index in the component)."""
    edges = np.zeros(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", edges)
    edges = edges.reshape(-1, 2)
    label = np.arange(len(me.vertices), dtype=np.int64)
    for _ in range(400):
        low = np.minimum(label[edges[:, 0]], label[edges[:, 1]])
        before = label.copy()
        np.minimum.at(label, edges[:, 0], low)
        np.minimum.at(label, edges[:, 1], low)
        label = label[label]
        if np.array_equal(before, label):
            break
    return label


def thin_cards(obj, target, seed):
    """Drops whole loose cards down to about `target` triangles and grows the rest to keep the mass."""
    n = tri_count(obj)
    if n <= target * 1.1 or n == 0:
        return
    me = obj.data
    label = islands(me)
    ids, inverse = np.unique(label, return_inverse=True)
    if len(ids) < 24:
        collapse(obj, target)
        return
    starts = np.zeros(len(me.polygons), dtype=np.int64)
    totals = np.zeros(len(me.polygons), dtype=np.int64)
    me.polygons.foreach_get("loop_start", starts)
    me.polygons.foreach_get("loop_total", totals)
    loop_verts = np.zeros(len(me.loops), dtype=np.int64)
    me.loops.foreach_get("vertex_index", loop_verts)
    island_tris = np.bincount(inverse[loop_verts[starts]], weights=totals - 2, minlength=len(ids))
    if island_tris.max() > n * 0.5:
        collapse(obj, target)
        return
    # Whole cards in a seeded random order until the budget is spent: the same cards every run.
    order = np.random.default_rng(seed).permutation(len(ids))
    spent = np.cumsum(island_tris[order])
    keep_island = np.zeros(len(ids), dtype=bool)
    keep_island[order[spent <= target]] = True
    if not keep_island.any():
        keep_island[order[0]] = True
    keep_fraction = max(float(island_tris[keep_island].sum()) / n, 1e-4)
    co = coords(me)
    counts = np.bincount(inverse, minlength=len(ids)).astype(np.float64)
    centre = np.stack([np.bincount(inverse, weights=co[:, k], minlength=len(ids)) / counts for k in range(3)], axis=1)
    grow = min(1.0 / math.sqrt(keep_fraction), GROW_CAP[0])
    co = centre[inverse] + (co - centre[inverse]) * grow
    longest = np.zeros(len(ids))
    for k in range(3):
        lo = np.full(len(ids), np.inf)
        hi = np.full(len(ids), -np.inf)
        np.minimum.at(lo, inverse, co[:, k])
        np.maximum.at(hi, inverse, co[:, k])
        longest = np.maximum(longest, hi - lo)
    CARD_SIZES.extend(longest[keep_island].tolist())
    set_coords(me, co)
    drop = ~keep_island[inverse]
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.nonzero(drop)[0]], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    me.update()


def decimate(obj, target, cards, seed):
    """Brings one object to about `target` triangles, cards and solid parts each in their own way."""
    n = tri_count(obj)
    if n <= target * 1.1:
        return obj
    names = [slot.material.name if slot.material else "" for slot in obj.material_slots]
    has_cards = any(name in cards for name in names)
    if not has_cards:
        collapse(obj, target)
        return obj
    if len(names) == 1:
        thin_cards(obj, target, seed)
        return obj
    name = obj.name
    only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.separate(type="MATERIAL")
    bpy.ops.object.mode_set(mode="OBJECT")
    parts = list(bpy.context.selected_objects)
    solid = [p for p in parts if not (p.material_slots and p.material_slots[0].material and p.material_slots[0].material.name in cards)]
    card = [p for p in parts if p not in solid]
    solid_tris = sum(tri_count(p) for p in solid)
    card_tris = sum(tri_count(p) for p in card)
    solid_budget = min(solid_tris, int(target * 0.4))
    card_budget = max(target - solid_budget, int(target * 0.3))
    for p in solid:
        collapse(p, max(int(solid_budget * tri_count(p) / max(solid_tris, 1)), 12))
    for k, p in enumerate(card):
        thin_cards(p, max(int(card_budget * tri_count(p) / max(card_tris, 1)), 8), seed + k)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    joined = bpy.context.view_layer.objects.active
    joined.name = name
    return joined


def process(entry):
    src = os.path.join(ROOT, entry["src"])
    asset = entry["id"]
    cls = entry.get("class", "boulder")
    targets = entry.get("tris", CLASSES[cls])
    out_dir = os.path.join(OUT_ROOT, asset)
    out_path = os.path.join(out_dir, asset + ".gltf")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src, merge_vertices=True)
    cards = card_materials(src)
    wanted = entry.get("objects")
    sources = [o for o in bpy.context.scene.objects if o.type == "MESH" and (wanted is None or o.name in wanted)]
    sources.sort(key=lambda o: o.name)
    report = {"id": asset, "class": cls, "src": entry["src"], "objects": {}}
    made = []
    for index, obj in enumerate(sources):
        base = obj.name[:-5] if obj.name.endswith("_LOD0") else obj.name
        openness = bake_and_centre(obj, cls)
        co = coords(obj.data)
        size = (co.max(axis=0) - co.min(axis=0)).tolist()
        info = {"source_tris": tri_count(obj), "size_xyz_blender": [round(v, 3) for v in size], "open_face": round(openness, 3), "tris": []}
        for level, target in enumerate(targets):
            lod = obj.copy()
            lod.data = obj.data.copy()
            bpy.context.scene.collection.objects.link(lod)
            lod.name = "%s_tmp%d" % (base, level)
            caps = entry.get("grow", [MAX_CARD_GROW])
            GROW_CAP[0] = float(caps[min(level, len(caps) - 1)])
            del CARD_SIZES[:]
            lod = decimate(lod, int(target), cards, 1000 * index + level)
            lod.name = "%s_L%d" % (base, level)
            lod.data.name = lod.name
            for poly in lod.data.polygons:
                poly.use_smooth = True
            info["tris"].append(tri_count(lod))
            if CARD_SIZES:
                info.setdefault("card_cm_median", []).append(round(float(np.median(CARD_SIZES)) * 100.0, 1))
            made.append(lod)
        report["objects"][base] = info
        print("LOD %s %s %s" % (asset, base, json.dumps(info)))
    os.makedirs(out_dir, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for lod in made:
        lod.select_set(True)
    bpy.ops.export_scene.gltf(filepath=out_path, export_format="GLTF_SEPARATE", use_selection=True,
            export_keep_originals=True, export_animations=False, export_yup=True, export_apply=False)
    with open(os.path.join(out_dir, asset + ".lods.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, indent="\t")


def main():
    args = args_after_dashes()
    if "manifest" in args:
        with open(args["manifest"], "r", encoding="utf-8") as f:
            entries = json.load(f)["assets"]
        chosen = set(args["only"].split(",")) if "only" in args else None
        for entry in entries:
            if chosen is not None and entry["id"] not in chosen:
                continue
            if not args["force"] and os.path.exists(os.path.join(OUT_ROOT, entry["id"], entry["id"] + ".gltf")):
                print("LOD %s exists, skipped (use --force)" % entry["id"])
                continue
            process(entry)
    else:
        process({"id": args["id"], "src": os.path.relpath(os.path.abspath(args["src"]), ROOT).replace("\\", "/"), "class": args.get("class", "boulder")})
    print("LOD done")


main()
