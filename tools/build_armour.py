"""Builds the player's suits of armour (W23-D): seven sets, five pieces each, on the traveller of build_humans.py.

    python -I tools/build_armour.py [--only wayfarer,royal] [--sheets]    then Godot once with --import

Reads what tools/build_humans.py reads (MakeHuman's CC0 body and clothes) plus tools/humans/knights.json, writes
assets/models/armour/<set>.glb with the meshes SuitHead, SuitChest, SuitHands, SuitLegs and SuitCape on the traveller's own bones,
and the two sheets all of them share (layers_colour.png, layers_surface.png), each with the .import file that makes a
compressed texture array of it. Shapes: humans/knights.py, humans/capes.py, humans/forge.py; sheets:
humans/armour_sheets.py. Nothing is downloaded. Needs numpy, scipy and Pillow.
"""
import hashlib
import importlib.util
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
_spec = importlib.util.spec_from_file_location("bh", os.path.join(HERE, "build_humans.py"))
bh = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bh)

import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

import armour_sheets  # noqa: E402
import capes  # noqa: E402
import geom  # noqa: E402
import glb  # noqa: E402
import knights  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import rig as rigs  # noqa: E402
import tailor  # noqa: E402

DEST = os.path.join(bh.ROOT, "assets", "models", "armour")
SETS = {k: v for k, v in json.load(open(os.path.join(HERE, "humans", "knights.json"), encoding="utf8")).items() if not k.startswith("_")}
PIECES = {"Head": knights.head, "Chest": knights.chest, "Hands": knights.hands, "Legs": knights.greaves, "Cape": capes.cape}

IMPORT = """[remap]

importer="2d_array_texture"
type="CompressedTexture2DArray"

[params]

compress/mode=2
compress/high_quality=true
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/channel_pack=1
mipmaps/generate=true
mipmaps/limit=-1
slices/horizontal=4
slices/vertical=4
"""


def measure():
    store = mh.Store(os.path.join(bh.ROOT, ".cache", "dl"))
    base = mh.Base(store)
    recipe = bh.RECIPES["wanderer"]
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    body = bh.Body(base, recipe)
    rig.wear(body.joints)
    weights = rigs.spread(base, rig.bones, body.joints, base.weights, body.verts[:, 1])
    cloth = {n: tailor.alter(tailor.Cloth(g, body.fits[n], body.verts, weights), recipe["parts"][n], body.joints, rig.bones) for n, g in body.clothes.items()}
    for n, spec in recipe["parts"].items():
        if "follow" in spec:
            tailor.follow(cloth[n], cloth[spec["follow"][0]], spec["follow"][1])
    legs = cloth["Trousers"]
    use = np.unique(legs.tris)
    man = knights.Man(body, weights, rig.bones, cloth["Boots"].verts[np.unique(cloth["Boots"].tris)], (legs.verts[use], legs.weights[use]), None)
    man.cloth = cloth
    return rig, man


class Lit:
    def __init__(self, v, n, t):
        self.verts, self.normals, self.tris = v, n, t


def forge(rig, man, name, pieces=PIECES):
    made = {p: PIECES[p](man, SETS[name]).done() for p in pieces}
    around = {k: Lit(d["v"], d["n"], d["t"]) for k, d in made.items()}
    sheds = dict(around)
    for n in ("Boots", "Trousers"):
        c = man.cloth[n]
        sheds[n] = Lit(c.verts, geom.smooth_normals(c.verts, c.tris), c.tris)
    # the cloak shades what is under it only a little: it is not always worn
    worn = paint.shade(around, [c for k, c in sheds.items()])
    bare = paint.shade(around, [c for k, c in sheds.items() if k != "Cape"])
    for k, d in made.items():
        d["light"] = np.clip(0.35 * worn[k] + 0.65 * bare[k], 0, 1) if k != "Cape" else np.maximum(worn[k], 0.45)
    return made


def write(rig, name, made):
    w = glb.Writer()
    mat = w.material("Knight")
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    for piece, d in made.items():
        j, x = paint.four(d["w"])
        v = (to_mesh[:3, :3] @ d["v"].T).T + to_mesh[:3, 3]
        w.mesh(piece, [(v, (turn @ d["n"].T).T, d["uv"], j, x, d["t"], mat, d["v"], d["light"], d["edge"])])
        prim = w.meshes[-1]["primitives"][0]["attributes"]
        prim["TEXCOORD_1"] = w.accessor(np.stack([d["sheet"] + 0.5, d["edge"]], 1).astype("<f4"), "VEC2", 34962)
        prim["COLOR_0"] = w.accessor(np.round(np.clip(np.concatenate([d["tint"], d["wear"][:, None]], 1), 0, 1) * 255).astype("u1"), "VEC4", 34962)
        w.accessors[-1]["normalized"] = True
    g = rig.g
    nodes = json.loads(json.dumps(g.j["nodes"]))
    old = [i for i, n in enumerate(nodes) if "skin" in n]
    stand = rig.trs(g.rest())
    for i, n in zip(rig.joint_nodes, rig.bones):
        nodes[i]["translation"], nodes[i]["rotation"] = [float(a) for a in stand[i][0]], [float(a) for a in stand[i][1]]
    seat = {k: nodes[old[0]][k] for k in ("rotation", "scale", "translation", "matrix") if k in nodes[old[0]]}
    sword = rig.node["Sword"]
    live = [i for i in range(len(nodes)) if i not in old and i != sword]
    to = {o: k for k, o in enumerate(live)}
    fresh = [{"name": "Suit" + m["name"], "mesh": k, "skin": 0, **seat} for k, m in enumerate(w.meshes)]
    top = g.j["scenes"][0]["nodes"]
    out = []
    for i in live:
        n = nodes[i]
        n.pop("mesh", None)
        if "children" in n:
            n["children"] = [to[c] for c in n["children"] if c in to]
            if not n["children"]:
                n.pop("children")
        out.append(n)
    out[to[top[0]]].setdefault("children", []).extend(range(len(out), len(out) + len(fresh)))
    out += fresh
    ibm = w.accessor(rig.ibm.transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4")
    skin = {"joints": [to[i] for i in rig.joint_nodes], "inverseBindMatrices": ibm}
    if "skeleton" in g.j["skins"][0]:
        skin["skeleton"] = to[g.j["skins"][0]["skeleton"]]
    os.makedirs(DEST, exist_ok=True)
    path = os.path.join(DEST, name + ".glb")
    w.save(path, out, [to[t] for t in top], [skin], [])
    return path


def draw_sheets():
    a, b = armour_sheets.sheets()
    os.makedirs(DEST, exist_ok=True)
    for name, x in (("layers_colour", a), ("layers_surface", b)):
        Image.fromarray(np.round(x * 255).astype("u1"), "RGBA").save(os.path.join(DEST, name + ".png"))
        side = os.path.join(DEST, name + ".png.import")
        if not os.path.exists(side):
            open(side, "w", encoding="utf8", newline="\n").write(IMPORT)


def credit(files):
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    rows = [f for f in book["files"] if f["dest"] not in files]
    for dest, (title, author) in files.items():
        blob = open(os.path.join(bh.ROOT, dest), "rb").read()
        row = {"id": "armour-" + os.path.basename(dest).split(".")[0].replace("_", "-"), "source": "own", "name": title, "author": author, "source_url": "tools/build_armour.py",
               "licence": "CC0 1.0", "file_url": "built by tools/build_armour.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest}
        at = next((k for k, f in enumerate(rows) if f["dest"].lower() > dest.lower()), len(rows))
        rows = rows[:at] + [row] + rows[at:]
    book["files"] = rows
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def main():
    files = {}
    if "--sheets" in sys.argv or not os.path.exists(os.path.join(DEST, "layers_colour.png")):
        draw_sheets()
        for n in ("layers_colour", "layers_surface"):
            files[f"assets/models/armour/{n}.png"] = ("Armour sheets (" + n.split("_")[1] + ")", "Dev Souls (drawn by tools/humans/armour_sheets.py)")
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(SETS)
    rig, man = measure()
    for name in only:
        t = time.time()
        made = forge(rig, man, name)
        path = write(rig, name, made)
        n = {k: len(d["t"]) for k, d in made.items()}
        print(f"{name}: {sum(n.values())} triangles {n}; {os.path.getsize(path) / 1e6:.2f} MB; {time.time() - t:.0f} s", flush=True)
        files[f"assets/models/armour/{name}.glb"] = (name.capitalize() + " armour (five pieces on the traveller's bones)", "Dev Souls (shapes); MakeHuman team (the body the arming coat and gloves are cut from)")
    credit(files)


if __name__ == "__main__":
    main()
