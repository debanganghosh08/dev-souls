"""Builds the crowd (C-BODY part 2): villagers, the nameless and the hollow, out of the same MakeHuman data and with the
same tailoring as the player (tools/build_humans.py, whose header says what is read and why that is allowed).

    python -I tools/build_folk.py [--only folk_man,...] [--sheets Bone,...] [--no-sheets] [--no-credit]   then Godot with --import, then
    python -I tools/build_folk.py --pack                                         and Godot once more with --import

One glb a body, assets/models/characters/folk_<name>.glb: wick's skeleton and clips, and a chest of clothes that fit
that body, every piece a node of its own and none of them painted. The pictures are loose files everybody shares,
assets/textures/people/<sheet>_{albedo,normal,orm}; some are the player's. data/people_sheets.json (written here) tells
scripts/systems/human_look.gd where each sheet is and how bright it is, so that data can name a colour and get it.
Bodies, skins and sheets: tools/humans/folk.json. Cuts: tools/humans/folk.py.

A body with "bones" is a skeleton (tools/humans/bones.py): the flesh is only what its rags are cut on, and stays out
of the file; "chest" says which rags go in, "few" how many triangles they may have.
"""
import glob
import hashlib
import json
import os
import re
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_humans as bh  # noqa: E402
import numpy as np  # noqa: E402

import beard  # noqa: E402
import bones as dry  # noqa: E402
import folk  # noqa: E402
import gear  # noqa: E402
import geom  # noqa: E402
import glb  # noqa: E402
import mantle  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import plate  # noqa: E402
import rig as rigs  # noqa: E402
import tailor  # noqa: E402

BOOK = json.load(open(os.path.join(HERE, "humans", "folk.json"), encoding="utf8"))
PEOPLE = os.path.join(bh.ROOT, "assets", "textures", "people")
SHEETS = os.path.join(bh.ROOT, "data", "people_sheets.json")
TOPS = ("Coat", "Tunic", "Gown", "Habit", "Rags", "Mail", "Jersey", "Smock")
LONG = ("Gown", "Habit")
HEAD = ("Hood", "Scarf", "Cap", "Wide", "Kettle", "Helm", "Blindfold") + tuple(n for n, c in folk.CUTS.items() if c[0].startswith("hair/"))
BROWS = {"eyebrow009": "Brows", "eyebrow012": "Brows_thin", "eyebrow010": "Brows_old"}


class Trunk:
    """The body of a few tops together, without their arms, as plate.cuirass wants it."""

    def __init__(self, tops, half=0.2):
        self.verts = np.concatenate([c.verts for c in tops])
        at = np.cumsum([0] + [len(c.verts) for c in tops])
        t = np.concatenate([c.tris + a for c, a in zip(tops, at)])
        self.tris = t[(np.abs(self.verts[t][..., 0]) < half).all(1)]
        self.weights = np.concatenate([c.weights for c in tops])
        self.piece = np.zeros(len(self.verts), int)


def tailored(base, rig, spec, model, quick=False):
    """-> body, frame, {piece: Chunk}, {piece: sheet}; everything still at the wanderer's heights. `quick` stops at
    what the painter needs: bare skin, eyes and the garments as they come."""
    parts = {n: {"from": c[0], **c[1]} for n, c in folk.CUTS.items()}
    parts |= {n: {"from": f[0] % spec["brows"] if "%s" in f[0] else f[0]} for n, f in folk.FACE.items()}
    body = bh.Body(base, {"shape": spec["shape"], "stature": spec["stature"], "keep": {"neck": 0.12, "wrist": spec.get("wrist", 0.08)}, "parts": parts})
    own = dict(body.joints)
    top = body.verts[:13380, 1].max()
    frame = folk.Frame(own, top, model.joints, model.verts[:13380, 1].max())
    body.verts = frame.bend(body.verts)
    body.fits = {n: frame.bend(v) for n, v in body.fits.items()}
    body.joints = {n: frame.bend(p[None])[0] for n, p in own.items()}
    weights = rigs.spread(base, rig.bones, body.joints, base.weights, body.verts[:, 1])
    cloth = {n: tailor.alter(tailor.Cloth(g, body.fits[n], body.verts, weights), parts[n], body.joints, rig.bones) for n, g in body.clothes.items()}
    tailor.follow(cloth["Trousers"], cloth["Tunic"], 0.70)
    got, sheet = {}, {}
    worn, body.clothes = body.clothes, {}  # nothing is hidden for good: one day it is worn without the hood
    tris, tuv = bh.bare(body, rig.bones, weights)
    ix = {n: k for k, n in enumerate(rig.bones)}
    face = np.clip(weights[:, ix["Head"]], 0, 1) * (body.verts[:, 2] > body.joints["Head"][2] + 0.02)
    got["Skin"] = bh.Chunk(body.verts, tris, base.uvs, tuv, weights, geom.smooth_normals(body.verts, mh.fan(base.body)[0])).thin_out(None if quick else 2500, face)
    body.clothes, body.weights = worn, weights
    for n, c in cloth.items():
        few = spec.get("few", {}).get(n, folk.CUTS[n][2]) if n in folk.CUTS else None
        got[n] = bh.Chunk(c.verts, c.tris, c.uvs * folk.TILES.get(n, 1.0), c.tri_uvs, c.weights, edge=c.edge).thin_out(None if quick else few)
        sheet[n] = folk.CUTS[n][3] if n in folk.CUTS else BROWS[spec["brows"]] if n == "Brows" else n
    if not quick:
        made(base, body, rig, cloth, got, sheet, spec.get("few", {}))
        for n in ("Cap", "Wide", "Scarf"):
            got[n].uvs = got[n].uvs * folk.TILES[n]
        if "bones" in spec:
            unfleshed(body, rig, cloth, got, sheet, spec)
    return body, own, frame, got, sheet


def unfleshed(body, rig, cloth, got, sheet, spec):
    """The skeleton, what holds it together, and a rag about its hips."""
    solids, soft = dry.make(body, rig.bones, cloth["Eyes"].verts[cloth["Eyes"].verts[:, 0] > 0].mean(0), spec["bones"])
    for n, (v, t, u, tu, w, nor, free) in solids.items():
        got[n], sheet[n] = bh.Chunk(v, t, u, tu, w, nor), "Bone"
        got[n].open = free[got[n].place]
    for n, m in soft.items():
        if m:
            got[n], sheet[n] = bh.Chunk(m[0], m[1], m[2], m[1], m[3], edge=m[4]), {"Linen": "Weave"}.get(n, "Hide")
    c = cloth["Rags"]
    low = (c.verts[c.tris][..., 1] < 1.125).all(1) & (np.abs(c.verts[c.tris][..., 0]) < 0.30).all(1)
    got["Loin"] = bh.Chunk(c.verts, c.tris[low], c.uvs, c.tri_uvs[low], c.weights, edge=c.edge).thin_out(spec["few"].get("Loin", 800))
    sheet["Loin"] = "Robe"
    top = np.concatenate([got["Skull"].verts[got["Skull"].verts[:, 1] > body.joints["Head"][1] + 0.04]])
    v, t, u, w = dry.crown(top, body.joints["Head"][1] + 0.108, rig.bones)
    got["Crown"], sheet["Crown"] = bh.Chunk(v, t, u, t, w), "Plate"


def made(base, body, rig, cloth, got, sheet, thin):
    """What no garment file holds: straps, hats, plate, a cloak, beards."""
    bones, robe = rig.bones, folk.sewn(cloth["Tunic"], cloth["Shirt"])

    def put(name, kind, mesh, few=None):
        v, t, u, w, *edge = mesh
        got[name] = bh.Chunk(v, t, u, t, w, edge=edge[0] if edge else None).thin_out(thin.get(name, few))
        sheet[name] = kind

    strap = lambda *keys: gear.make(body, robe, (), {"bones": bones, "count": 40, **{k: folk.STRAPS[k] for k in keys}})
    put("Belt", "Straps", strap("belt"), 600)
    put("Bracers", "Straps", strap("bracer"), 600)
    put("Bag", "Straps", strap("strap", "bag"), 1000)
    skin = got["Skin"]
    head = skin.verts[skin.weights[:, bones.index("Head")] > 0.9]
    low = got["Crop"].verts
    brow = body.joints["Head"][1] + 0.112
    round_head = np.concatenate([head, low[low[:, 1] > brow - 0.02]])
    put("Scarf", "Weave", folk.kerchief(body, bones, body.weights), 1600)
    bare = np.concatenate([head, got["Scarf"].verts[got["Scarf"].verts[:, 1] > brow - 0.02]])
    put("Cap", "Weave", folk.dome(round_head, brow - 0.006, [(0.96, -0.006), (1.02, -0.004), (1.03, 0.010), (1.02, 0.016)], 0.014, bones, out=0.007, tip=0.16, soft=0.07))
    put("Wide", "Weave", folk.dome(round_head, brow, [(1.86, -0.030), (1.92, -0.026), (1.84, -0.020), (1.35, 0.0), (1.06, 0.004), (1.02, 0.010)], 0.045, bones, (0.022, 0.010), tip=0.08))
    put("Straw", "Weave", folk.dome(round_head, brow, [(2.1, -0.020), (2.16, -0.016), (2.08, -0.010), (1.4, 0.004), (1.06, 0.005), (1.02, 0.012)], 0.035, bones, (0.016, 0.010)))
    put("Kettle", "Plate", folk.dome(bare, brow, [(1.38, -0.032), (1.43, -0.027), (1.38, -0.021), (1.16, 0.0), (1.03, 0.009)], 0.026, bones, out=0.010))
    put("Helm", "Plate", folk.great_helm(np.concatenate([head, skin.verts[skin.weights[:, bones.index("Neck")] > 0.5]]), body.joints, bones))
    put("Blindfold", "Weave", folk.band(head, cloth["Eyes"].verts[:, 1].mean() + 0.003, 0.021, bones))
    put("Cloak", "Weave", mantle.make(body, folk.sewn(cloth["Gown"], cloth["Shirt"], False), got["Belt"].verts, got["Hood"], bones, 0.004), 1700)
    put("Apron", "Weave", folk.apron(cloth["Gown"]), 900)
    put("Pinny", "Weave", folk.apron(cloth["Skirt"]), 900)
    put("Bib", "Hide", folk.apron(cloth["Tunic"], True), 800)
    put("Bundle", "Hide", folk.bundle(cloth["Habit"], bones))
    trunk, none = Trunk([cloth["Tunic"], cloth["Mail"]]), np.zeros((0, 3))
    breast = plate.finish(*plate.cuirass(trunk, np.array([[0.118, 1.50, 0.0], [-0.118, 1.50, 0.0]]), {"low": 1.13, "top": 1.505}))
    legs = np.concatenate([cloth[n].verts[np.unique(cloth[n].tris)] for n in ("Boots", "Trousers")])
    greaves = plate.finish(*plate.greaves(body, legs, bones, {}))
    pads, arms = [], []
    sleeves = cloth["Mail"].verts
    for s, side in (("L", 1), ("R", -1)):
        j = body.joints
        up, el = j[f"UpperArm.{s}"], j[f"LowerArm.{s}"]
        pads.append(folk.cup(up + [0.012 * side, 0.012, 0], el - up, np.array([side * 0.6, 1.0, 0.0]), 0.098, bones, {f"UpperArm.{s}": 0.55, f"Shoulder.{s}": 0.25, "Chest": 0.2}))
        arms.append(folk.tube_on(sleeves[sleeves[:, 0] * side > 0.1], up, el, (0.30, 0.86), 0.007, bones, f"UpperArm.{s}"))
    collar = folk.gorget(np.concatenate([trunk.verts, skin.verts]), bones)
    put("Halfplate", "Plate", folk.join(breast, *pads, collar, greaves), 2600)
    put("Mantle", "Weave", mantle.make(body, folk.sewn(cloth["Gown"], cloth["Mail"], False), np.concatenate([got["Belt"].verts, got["Halfplate"].verts]), got["Hood"], bones, 0.012), 1700)
    fingers = [k for k, n in enumerate(bones) if n[:-2].rstrip("1234") in ("Index", "Middle", "Ring", "Pinky", "Thumb", "Wrist")]
    keep = (skin.weights[:, fingers].sum(1) > 0.3)[skin.tris].all(1)
    used, t = geom.compact(skin.tris[keep], len(skin.verts))
    from scipy.spatial import cKDTree
    tree = cKDTree(robe.verts)
    glove = plate.finish(*plate.gauntlets(body, robe, none, (skin.verts[used], skin.normals[used], t, skin.weights[used]), lambda p: robe.weights[tree.query(p)[1]], {}))
    put("Harness", "Plate", folk.join(breast, *pads, collar, *arms, glove, folk.faulds(cloth["Tunic"], bones), greaves), 4600)
    if body.recipe["shape"]["gender"] > 0.5 and body.recipe["shape"]["age"] > 0.4:
        for n, long, layers, high in (("Stubble", 0.008, 2, 0.0), ("Beard", 0.022, 3, -0.008), ("Greatbeard", 0.075, 4, -0.008)):
            v, nor, t, u, w, thin = beard.make(base, body, skin, {"length": long, "layers": layers, "high": high, "nose": 0.009, "tris": 260})
            got[n], sheet[n] = bh.Chunk(v, t, u, t, w, nor, thin), "Beard"
    # hair as a hat leaves it
    for n in [n for n, c in folk.CUTS.items() if c[0].startswith("hair/")]:
        c = got[n]
        under = bh.Chunk(c.verts, c.tris[(c.verts[c.tris][..., 1] < brow + 0.012).all(1)], c.uvs, c.tris[(c.verts[c.tris][..., 1] < brow + 0.012).all(1)], c.weights, c.normals, c.edge)
        got[n + "_low"], sheet[n + "_low"] = under, sheet[n]


def lit(got, ragged):
    """The baked light of every piece, worn as it is likeliest worn. `ragged`: with bare forearms, so no shirt's cuffs."""
    base = [got[n] for n in ("Trousers", "Boots", "Skin", "Rags" if ragged else "Shirt")]
    out = {}
    bare = [got[n] for n in dry.SOLID if n in got]
    for n, c in got.items():
        if n in dry.SOLID or n in dry.SOFT:
            sheds = bare
        elif n in TOPS:
            sheds = [c, got["Skin"], got["Boots"], got["Shirt"]] + ([] if n in LONG else [got["Trousers"]])
        elif n == "Trousers":
            sheds = base + [got["Tunic"]]
        else:
            sheds = base + [got["Tunic"]] + ([c] if n not in ("Skin", "Boots", "Shirt") + tuple(folk.FACE) and not sparse(n) else [])
        key = "Hair" if sparse(n) else n
        out[n] = paint.shade({key: c}, sheds)[key] * getattr(c, "open", 1.0)
    # what a hood takes from the face travels in the skin's spare uv; the shader asks for it by name
    skin = got["Skin"]
    skin.edge = paint.shade({"Skin": skin}, base + [got["Tunic"], got["Hood"]])["Skin"]
    return out


def sparse(n):
    return n in ("Brows", "Lashes", "Eyes", "Stubble", "Beard", "Greatbeard") or n.split("_")[0] in ("Crop", "Swept", "Short", "Bob", "Long", "Braid")


def write(name, body, own, frame, rig, got, sheet, chest=None):
    w = glb.Writer()
    light = lit(got, body.recipe["keep"]["wrist"] > 0.1)
    if chest is not None:
        got = {n: c for n, c in got.items() if n in dry.SOLID + dry.SOFT + tuple(chest)}
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    mats = {}

    def surface(n):
        k = paint.Painter.tuck(got[n]) if n == "Skin" else got[n]
        kind = sheet.get(n, "Skin")
        if kind not in mats:
            mats[kind] = w.material(kind, double=True)
        v, nor = frame.back(k.verts, k.normals)
        j, x = paint.four(k.weights)
        return ((to_mesh[:3, :3] @ v.T).T + to_mesh[:3, 3], (turn @ nor.T).T, np.stack([k.uvs[:, 0], 1 - k.uvs[:, 1]], 1), j, x, k.tris, mats[kind], k.verts, light[n], k.edge)

    if chest is None:
        w.mesh("Face", [surface(n) for n in folk.FACE])
    for n in got:
        if n not in folk.FACE:
            w.mesh(n, [surface(n)])
    bh.save(w, rig, os.path.join(bh.CHARS, name + ".glb"), ("Shoot",))  # the archer draws in Idle_Gun_Pointing


# ---- the sheets

class Files:
    """Stands in for glb.Writer where the painter wants to put its pictures: loose files here, under a sheet's name."""

    def __init__(self, sheet):
        self.sheet, self.made = sheet, {}

    def image(self, im, name, quality=0):
        kind = name.rsplit("_", 1)[1]
        path = os.path.join(PEOPLE, f"{self.sheet}_{kind}" + (".jpg" if quality else ".png"))
        if self.sheet.startswith("Skin") and kind == "normal":
            im = im.resize((im.width // 2, im.height // 2), paint.Image.LANCZOS)
        if quality:
            im.convert("RGB").save(path, "JPEG", quality=quality, subsampling=0)
        else:
            im.save(path, "PNG", optimize=True)
        self.made[kind] = "res://" + os.path.relpath(path, bh.ROOT).replace("\\", "/")
        return kind

    def material(self, *_a, **_k):
        return None


def linear(a):
    return np.where(a <= 0.04045, a / 12.92, ((a + 0.055) / 1.055) ** 2.4)


def mean(path, clear=False):
    """The average colour of a sheet in linear light, over what is not cut away."""
    a = paint.arr(paint.Image.open(path).convert("RGBA").resize((256, 256)))
    k = a[..., 3] > 0.5 if clear else np.ones(a.shape[:2], bool)
    return [round(float(x), 4) for x in linear(a[..., :3])[k].mean(0)]


# what tools/build_women.py makes lies in the same places: its bodies, clips and sheets are left as they are
WOMEN = ("Skin_w_", "Hair_w_", "Hair_coil", "Hair_plait", "Steel", "Eyes_w_", "Pattern_", "Trims", "Grain_w_", "Gold", "Linen", "Wool", "Velvet", "Silk", "Suede", "Yarn", "Fur")


def draw(store, base, dressed, only=None):
    os.makedirs(PEOPLE, exist_ok=True)
    out = json.load(open(SHEETS, encoding="utf8"))["sheets"] if os.path.exists(SHEETS) else {}
    out = {n: s for n, s in out.items() if only or n.startswith(WOMEN)}
    disk = lambda res: os.path.join(bh.ROOT, res[6:])
    for n, spec in BOOK["sheets"].items():
        if only and n not in only:
            continue
        body, got, rig = dressed(spec.get("body", "folk_man"))
        files = Files(n)
        p = paint.Painter(store, base, body, rig, {"parts": {}, "skin": {}}, got, files)
        s = {k: v for k, v in spec.items() if k not in ("of", "body", "kind")}
        name = spec.get("of", n)
        getattr(p, "_" + spec["kind"])(name, s, got.get(name))
        out[n] = {**files.made, "kind": {"beards": "hair", "bone": "cloth"}.get(spec["kind"], spec["kind"])}
        out[n]["mean"] = mean(disk(files.made["albedo"]), spec["kind"] in ("hair", "beards"))
    for n, spec in BOOK["skins"].items():
        if only and "Skin_" + n not in only:
            continue
        body, got, rig = dressed(spec["on"])
        files = Files("Skin_" + n)
        p = paint.Painter(store, base, body, rig, {"parts": {}, "skin": spec}, got, files)
        p._skin("Skin", {}, got["Skin"])
        out["Skin_" + n] = {**files.made, "kind": "skin"}
    for n, theirs in BOOK["borrowed"].items():
        stem = os.path.join(bh.CHARS, "wanderer_" + theirs)
        found = {k: glob.glob(f"{stem}_{k}.*[gG]") for k in ("albedo", "normal", "orm")}
        out[n] = {k: "res://" + os.path.relpath(f[0], bh.ROOT).replace("\\", "/") for k, f in found.items() if f}
        out[n]["kind"] = "eyes" if n == "Eyes" else "hair" if n == "Lashes" else "cloth"
        if out[n]["kind"] == "cloth":
            out[n]["mean"] = mean(disk(out[n]["albedo"]))
    with open(SHEETS, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps({"_comment": "Written by tools/build_folk.py: where each shared sheet of the people is, and its average colour in linear light.", "sheets": out}, indent="\t") + "\n")
    print(len(out), "sheets,", round(sum(os.path.getsize(p) for p in glob.glob(os.path.join(PEOPLE, "*.*g"))) / 1e6, 1), "MB on disk")


def credit(store, base):
    """One row a figure and one a sheet in tools/assets-manifest.json."""
    authors = {}
    for n, c in list(folk.CUTS.items()) + [(n, (f[0] % "eyebrow009" if "%s" in f[0] else f[0],)) for n, f in folk.FACE.items()]:
        authors.setdefault(mh.Garment(base, c[0]).author, set()).add(n.lower())
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    who = "MakeHuman team (bodies, shapes, skins, hair, brows, eyes); " + "; ".join(sorted(f"{a} ({', '.join(sorted(p))})" for a, p in authors.items() if not a.startswith("MakeHuman")))
    rows = [(f"assets/models/characters/{n}.glb", f"{n} (figure built from MakeHuman data)", who + "; skeleton and clips Quaternius") for n in BOOK["bodies"]]
    dead = "skeleton and bone sheet made in code for this game (tools/humans/bones.py)"
    rows = [(d, n.replace("figure built", "skeleton made in code, rags built") if "bones" in BOOK["bodies"][n.split()[0]] else n, dead + "; rags: " + a if "bones" in BOOK["bodies"][n.split()[0]] else a) for d, n, a in rows]
    rows += [("assets/textures/people/" + os.path.basename(p), os.path.basename(p) + (" (drawn in code)" if os.path.basename(p).startswith("Bone_") else " (sheet made from MakeHuman data)"), dead if os.path.basename(p).startswith("Bone_") else who) for p in sorted(glob.glob(os.path.join(PEOPLE, "*.*g"))) if not os.path.basename(p).startswith(WOMEN)]
    fresh = []
    for dest, name, author in rows:
        if not os.path.exists(os.path.join(bh.ROOT, dest)):
            continue
        blob = open(os.path.join(bh.ROOT, dest), "rb").read()
        fresh.append({"id": "makehuman-" + os.path.basename(dest).split(".")[0].lower(), "source": "makehuman", "name": name, "author": author,
                      "source_url": "https://files.makehumancommunity.org/asset_packs/ and https://github.com/makehumancommunity/mpfb2", "licence": "CC0 1.0",
                      "file_url": "built by tools/build_folk.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest})
    for n in BOOK["bodies"]:  # their clips: tools/retarget_ual.py --only <names>, then tools/build_anim.gd
        path_of, like = os.path.join(bh.ROOT, "assets", "anim", f"ual_{n}.res"), next((f for f in book["files"] if f["dest"] == "assets/anim/ual_a.res"), None)
        if like and os.path.exists(path_of):
            blob = open(path_of, "rb").read()
            fresh.append({**like, "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": f"assets/anim/ual_{n}.res"})
    theirs = lambda d: d.startswith(("assets/models/characters/folk_w_", "assets/anim/ual_folk_w_")) or (d.startswith("assets/textures/people/") and os.path.basename(d).startswith(WOMEN))
    mine = lambda d: d.startswith(("assets/models/characters/folk_", "assets/textures/people/", "assets/anim/ual_folk_")) and not theirs(d)
    files = [f for f in book["files"] if not mine(f["dest"])]
    for row in fresh:
        at = next((k for k, f in enumerate(files) if f["dest"].lower() > row["dest"].lower()), len(files))
        files.insert(at, row)
    book["files"] = files
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def pack():
    changed = 0
    for path in sorted(glob.glob(os.path.join(PEOPLE, "*.import"))):
        text = open(path, encoding="utf8").read()
        fresh = text
        for key, value in (("compress/mode", 2), ("compress/normal_map", 1 if "_normal." in path else 2), ("mipmaps/generate", "true"), ("detect_3d/compress_to", 0)):
            fresh = re.sub(rf"(?m)^{key}=.*$", f"{key}={value}", fresh)
        if fresh != text:
            open(path, "w", encoding="utf8", newline="\n").write(fresh)
            changed += 1
    print(f"{changed} import files changed")


def main():
    if "--pack" in sys.argv:
        return pack()
    only = [n for n in sys.argv[sys.argv.index("--only") + 1].split(",") if n] if "--only" in sys.argv else list(BOOK["bodies"])
    store = mh.Store(os.path.join(bh.ROOT, ".cache", "dl"))
    base = mh.Base(store)
    model = bh.Body(base, bh.RECIPES["wanderer"])
    done = {}

    def dressed(name):
        if name not in done:
            rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
            body, _own, _frame, got, _sheet = tailored(base, rig, BOOK["bodies"][name], model, True)
            done[name] = (body, got, rig)
        return done[name]

    for name in only:
        t0 = time.time()
        rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
        body, own, frame, got, sheet = tailored(base, rig, BOOK["bodies"][name], model)
        rig.wear(own)
        write(name, body, own, frame, rig, got, sheet, BOOK["bodies"][name].get("chest"))
        print(f"{name}: {({n: len(c.tris) for n, c in got.items()})}; {os.path.getsize(os.path.join(bh.CHARS, name + '.glb')) / 1e6:.1f} MB; {time.time() - t0:.0f} s", flush=True)
    if "--no-sheets" not in sys.argv:
        draw(store, base, dressed, sys.argv[sys.argv.index("--sheets") + 1].split(",") if "--sheets" in sys.argv else None)
    if "--no-credit" not in sys.argv:
        credit(store, base)


if __name__ == "__main__":
    main()
