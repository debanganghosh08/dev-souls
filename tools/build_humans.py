"""Builds realistic textured people out of MakeHuman's CC0 data onto the game's own skeleton (C-BODY).

    python -I tools/fetch_humans.py                       the data it reads, once, then
    python -I tools/build_humans.py [--only wanderer]     then Godot once with --import, then
    python -I tools/build_humans.py --pack                and Godot once more with --import

The second pass sets VRAM compression on the pictures Godot took out of the glb: assets/ is git-ignored, so their
.import files are not kept, and the headless default is lossless.

Reads .cache/dl/mh-* (zips and data files, never unpacked, never run) and tools/humans/recipes.json, writes
assets/models/characters/<name>.glb. Needs numpy and Pillow. The licence line inside every .mhclo is read: a
garment that does not say CC0 stops the build, whatever its pack is called.

A recipe: `shape` (MakeHuman macros, see humans/mh.py), `stature` in metres before boots, `skin`, `eyes`, `keep`
(which bare skin is ever seen; everything else is cut away), and `parts`: garments fitted by their .mhclo, each with
a triangle budget. The container is wick.glb: its nodes, bone names, sword and clips (see humans/rig.py).
"""
import glob
import hashlib
import importlib.util
import json
import os
import re
import site
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, "humans"))
sys.path.append(site.getusersitepackages())

import numpy as np  # noqa: E402

import beard  # noqa: E402
import gear  # noqa: E402
import geom  # noqa: E402
import glb  # noqa: E402
import mantle  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import plate  # noqa: E402
import rig as rigs  # noqa: E402
import tailor  # noqa: E402

RECIPES = json.load(open(os.path.join(HERE, "humans", "recipes.json"), encoding="utf8"))["people"]
CHARS = os.path.join(ROOT, "assets", "models", "characters")
_spec = importlib.util.spec_from_file_location("ru", os.path.join(HERE, "retarget_ual.py"))
ru = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ru)


class Chunk:
    """A piece of surface on its way into the file: split vertices with uv, normal and weights."""

    def __init__(self, verts, tris, uvs, tri_uvs, weights, normals=None, edge=None):
        n = geom.smooth_normals(verts, tris) if normals is None else normals
        p, u, t = geom.split(tris, tri_uvs)
        self.place, self.verts, self.normals, self.uvs, self.weights, self.tris = p, verts[p], n[p], uvs[u], weights[p], t
        self.edge = np.ones(len(p)) if edge is None else edge[p]

    def thin(self, target, guard=None):
        if target and len(self.tris) > target:
            t = geom.decimate(self.verts, self.normals, self.tris, target, self.place, None if guard is None else guard[self.place])
            self.pick(t)
        return self

    def thin_out(self, target, guard=None):
        if target and len(self.tris) > target:
            self.pick(geom.thin_out(self.verts, self.normals, self.uvs, self.tris, target, self.place, None if guard is None else guard[self.place]))
        return self

    def pick(self, tris):
        keep, self.tris = geom.compact(tris, len(self.verts))
        for k in ("place", "verts", "normals", "uvs", "weights", "edge"):
            setattr(self, k, getattr(self, k)[keep])


class Body:
    def __init__(self, base, recipe):
        self.base, self.recipe = base, recipe
        raw = base.shape(recipe["shape"])
        skin = raw[: 13380]
        self.scale = recipe["stature"] / (skin[:, 1].max() - skin[:, 1].min())
        self.verts = raw * self.scale
        self.clothes = {n: mh.Garment(base, p["from"]) for n, p in recipe["parts"].items() if "from" in p}
        self.fits = {n: g.fit(self.verts) for n, g in self.clothes.items()}
        # the thickest sole stands on the ground
        self.floor = min([self.verts[: 13380, 1].min()] + [f[:, 1].min() for f in self.fits.values()])
        self.verts = self.verts - [0, self.floor, 0]
        self.fits = {n: f - [0, self.floor, 0] for n, f in self.fits.items()}
        self.joints = rigs.joints(base, self.verts, 0.0)


def bare(body, bones, weights):
    """The skin that is ever seen: head and neck, hands and a little of the wrist, less what a garment hides."""
    base, keep = body.base, body.recipe["keep"]
    ix = {n: k for k, n in enumerate(bones)}
    head = weights[:, ix["Head"]] + weights[:, ix["Neck"]]
    show = head > keep.get("neck", 0.05)
    for s in "LR":
        el, wr = body.joints[f"LowerArm.{s}"], body.joints[f"Wrist.{s}"]
        axis = rigs.unit(wr - el)
        side = body.verts[:, 0] * (1 if s == "L" else -1) > 0
        arm = weights[:, [k for n, k in ix.items() if n.endswith("." + s) and not n.startswith(("Upper", "Lower", "Shoulder", "Foot"))]].sum(1) > 0
        show |= side & (arm | (weights[:, ix[f"LowerArm.{s}"]] > 0.3)) & ((body.verts - wr) @ axis > -keep.get("wrist", 0.07))
    hidden = np.zeros(len(body.verts), bool)
    for g in body.clothes.values():
        hidden[[i for i in g.hides if i < len(hidden)]] = True
    faces = []
    for f in base.body:
        uv = base.uvs[f[2]].mean(0)
        mouth = uv[0] > 0.75 and uv[1] < 0.14
        if not mouth and all(show[i] for i in f[1]) and not all(hidden[i] for i in f[1]):
            faces.append(f)
    return mh.fan(faces)


def build(store, base, name, recipe):
    t0 = time.time()
    rig = rigs.Rig(ru, os.path.join(CHARS, "wick.glb"))
    body = Body(base, recipe)
    rig.wear(body.joints)
    weights = rigs.spread(base, rig.bones, body.joints, base.weights, body.verts[:, 1])
    chunks = {}
    cloth = {n: tailor.alter(tailor.Cloth(g, body.fits[n], body.verts, weights), recipe["parts"][n], body.joints, rig.bones)
             for n, g in body.clothes.items()}
    for n, spec in recipe["parts"].items():
        if "follow" in spec:
            tailor.follow(cloth[n], cloth[spec["follow"][0]], spec["follow"][1])
    tris, tuv = bare(body, rig.bones, weights)
    ix = {n: k for k, n in enumerate(rig.bones)}
    face = np.clip(weights[:, ix["Head"]], 0, 1) * (body.verts[:, 2] > body.joints["Head"][2] + 0.02)
    whole = geom.smooth_normals(body.verts, mh.fan(base.body)[0])
    chunks["Skin"] = Chunk(body.verts, tris, base.uvs, tuv, weights, whole).thin(recipe["keep"].get("tris"), face)
    for part, spec in recipe["parts"].items():
        if "from" in spec:
            c = cloth[part]
            chunks[part] = Chunk(c.verts, c.tris, c.uvs, c.tri_uvs, c.weights, edge=c.edge).thin(spec.get("tris"))
        elif spec["kind"] == "beards":
            v, n, t, u, w, thin = beard.make(base, body, chunks["Skin"], spec)
            chunks[part] = Chunk(v, t, u, t, w, n, thin)
        else:
            under = cloth[spec["over"][0]]
            above = [cloth[n] for n in spec["over"][1:]]
            more = (np.concatenate([c.verts for c in above]), np.concatenate([c.tris + sum(len(b.verts) for b in above[:k]) for k, c in enumerate(above)]))
            v, t, u, w = gear.make(body, under, more, {**spec, "bones": rig.bones})
            chunks[part] = Chunk(v, t, u, t, w)
    if "armour" in recipe:
        for n, (v, t, u, x) in plate.make(body, cloth, chunks, rig.bones, recipe["armour"]).items():
            chunks[n] = Chunk(v, t, u, t, x)
        v, t, u, x, torn = mantle.make(body, cloth["Robe"], chunks["Straps"].verts, chunks["Hood"], rig.bones)
        chunks["Fit_cloak"] = Chunk(v, t, u, t, x, edge=torn)
    w = glb.Writer()
    paint.Painter(store, base, body, rig, recipe, chunks, w).run()
    save(w, rig, os.path.join(CHARS, name + ".glb"))
    count = {n: len(c.tris) for n, c in chunks.items()}
    print(f"{name}: {sum(c for n, c in count.items() if not n.startswith('Fit_'))} triangles without the hidden armour {count}; stature {body.verts[:, 1].max():.3f} m; "
          f"{os.path.getsize(os.path.join(CHARS, name + '.glb')) / 1e6:.1f} MB; {time.time() - t0:.0f} s")
    return rig, body, chunks


def seat_sword(rig, nodes, clip="CharacterArmature|Sword_Slash"):
    """Moves the hilt into the fist this hand makes in the sword clip; which way the blade points stays wick's."""
    g, node = rig.g, rig.node
    c = next(a for a in g.j["animations"] if a["name"] == clip)
    now = g.globals(rig.trs(g.sample(c, g.length(c) * 0.5)))
    at = lambda n: now[node[n + ".R"]][:3, 3]
    # the hollow of the fist: between the root of each finger and its tip, a little towards the palm
    hollow = np.mean([0.5 * at(f + "2") + 0.5 * at(f + "4") for f in ("Index", "Middle", "Ring", "Pinky")], 0)
    palm = np.mean([at(f + "2") for f in ("Index", "Middle", "Ring", "Pinky")], 0)
    hollow += 0.25 * (0.5 * (at("Wrist") + palm) - hollow)
    hand = now[node["Middle1.R"]]
    sword = nodes[node["Sword"]]
    old = np.array(sword["translation"])
    turn = rig.ru.rot(rig.ru.mat([0, 0, 0], sword["rotation"], [1, 1, 1]))
    new = (np.linalg.inv(hand) @ np.append(hollow, 1))[:3]
    hilt = turn[:, 1]  # along the hilt the hand may stay where it was
    new += hilt * ((old - new) @ hilt)
    sword["translation"] = [float(x) for x in new]
    print("  sword moved in the hand by", np.round((new - old) * 100, 3), "m")


def save(w, rig, path, drop=("Gun", "Shoot")):
    g = rig.g
    nodes = json.loads(json.dumps(g.j["nodes"]))
    old = [i for i, n in enumerate(nodes) if "skin" in n]
    stand = rig.trs(g.rest())
    for i, n in zip(rig.joint_nodes, rig.bones):
        nodes[i]["translation"] = [float(x) for x in stand[i][0]]
        nodes[i]["rotation"] = [float(x) for x in stand[i][1]]
    seat_sword(rig, nodes)
    # the sword keeps its own mesh and flat materials
    sword = nodes[rig.node["Sword"]]
    surfaces = []
    for p in g.j["meshes"][sword["mesh"]]["primitives"]:
        a = p["attributes"]
        view = g.j["accessors"][p["indices"]]
        bv = g.j["bufferViews"][view["bufferView"]]
        idx = np.frombuffer(g.b, {5123: "<u2", 5125: "<u4"}[view["componentType"]], view["count"], bv.get("byteOffset", 0) + view.get("byteOffset", 0))
        m = g.j["materials"][p["material"]]
        pbr = m["pbrMetallicRoughness"]
        mat = w.material(m["name"], colour=pbr.get("baseColorFactor", [1, 1, 1, 1]), rough=pbr.get("roughnessFactor", 1), metal=pbr.get("metallicFactor", 0))
        surfaces.append((g.acc(a["POSITION"]), g.acc(a["NORMAL"]), np.zeros((g.j["accessors"][a["POSITION"]]["count"], 2)), None, None, idx.reshape(-1, 3), mat, None, None))
    sword["mesh"] = w.mesh("Sword", surfaces)
    # the new meshes stand where the old ones stood
    seat = {k: nodes[old[0]][k] for k in ("rotation", "scale", "translation", "matrix") if k in nodes[old[0]]}
    for k, i in enumerate(old):
        nodes[i] = {"name": f"_gone{k}"}
    fresh = []
    for k, m in enumerate(w.meshes):
        if m["name"] != "Sword":
            fresh.append(len(nodes))
            nodes.append({"name": m["name"], "mesh": k, "skin": 0, **seat})
    top = g.j["scenes"][0]["nodes"]
    for n in nodes:
        if "children" in n:
            n["children"] = [c for c in n["children"] if c not in old]
    nodes[top[0]]["children"] += fresh
    # drop the holes the old meshes left, so no empty node is imported
    live = [i for i in range(len(nodes)) if not nodes[i].get("name", "").startswith("_gone")]
    to = {o: k for k, o in enumerate(live)}
    clips, lost = glb.carry_clips(w, rig, drop=drop)
    if lost:
        print("  tracks left behind:", lost)
    for c in clips:
        for ch in c["channels"]:
            ch["target"]["node"] = to[ch["target"]["node"]]
    out = []
    for i in live:
        n = nodes[i]
        if "children" in n:
            n["children"] = [to[c] for c in n["children"]]
        out.append(n)
    ibm = w.accessor(rig.ibm.transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4")
    skins = [{"joints": [to[i] for i in rig.joint_nodes], "inverseBindMatrices": ibm}]
    if "skeleton" in g.j["skins"][0]:
        skins[0]["skeleton"] = to[g.j["skins"][0]["skeleton"]]
    w.save(path, out, [to[t] for t in top], skins, clips)
    r = np.array(rig.reached)
    print(f"  clips {len(clips)}; leg reach worst {r.max():.3f}, over 1 in {100 * (r > 1).mean():.1f} % of frames; wrist twist "
          f"{np.degrees(rig.q['twistL']):.0f} deg")


def credit(name, body):
    """The row of tools/assets-manifest.json for a built figure: who made what it is made of, as their own files say."""
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    dest = f"assets/models/characters/{name}.glb"
    made = {}
    for part, g in body.clothes.items():
        made.setdefault(g.author, []).append(part.lower())
    blob = open(os.path.join(ROOT, dest), "rb").read()
    row = {"id": "makehuman-" + name, "source": "makehuman", "name": f"{name.capitalize()} (figure built from MakeHuman data)",
           "author": "MakeHuman team (body, shapes, skin)" + "".join(f"; {a} ({', '.join(p)})" for a, p in sorted(made.items())) + "; skeleton and clips Quaternius",
           "source_url": "https://files.makehumancommunity.org/asset_packs/ and https://github.com/makehumancommunity/mpfb2",
           "licence": "CC0 1.0", "file_url": "built by tools/build_humans.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest}
    files = [f for f in book["files"] if f["dest"] != dest]
    at = next((k for k, f in enumerate(files) if f["dest"].lower() > dest.lower()), len(files))
    book["files"] = files[:at] + [row] + files[at:]
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def pack():
    """Block compression in the .import files of every sheet of every figure built here."""
    changed = 0
    for path in sorted(glob.glob(os.path.join(CHARS, "*_*.import"))):
        sheet = os.path.basename(path).split(".")[0]
        if sheet.split("_")[0] not in RECIPES:
            continue
        text = open(path, encoding="utf8").read()
        fresh = text
        for key, value in (("compress/mode", 2), ("compress/normal_map", 1 if sheet.endswith("_normal") else 2), ("mipmaps/generate", "true")):
            fresh = re.sub(rf"(?m)^{key}=.*$", f"{key}={value}", fresh)
        if fresh != text:
            open(path, "w", encoding="utf8", newline="\n").write(fresh)
            changed += 1
    print(f"{changed} import files changed")


def main():
    if "--pack" in sys.argv:
        return pack()
    recipes = RECIPES
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(recipes)
    store = mh.Store(os.path.join(ROOT, ".cache", "dl"))
    base = mh.Base(store)
    for name in only:
        credit(name, build(store, base, name, recipes[name])[1])


if __name__ == "__main__":
    main()
