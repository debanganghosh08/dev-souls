"""Builds the children of the player's House (W24-F): four child bodies out of MakeHuman's CC0 data, with the same
tools as the women of the Vale (tools/build_women.py, tools/humans/*; nothing there is changed, and no file is read
that tools/fetch_humans.py has not fetched already, so the credit rows are the same).

    python -I tools/build_children.py [--only slight,sturdy]       then Godot with --import

A child is a child: MakeHuman's age 0.19 (its child of about ten, none of the grown shape mixed in), in its own proportions and at its own height,
so it plays wick's own clips solved again for its legs (tools/humans/glb.py) and needs no library. Each file carries a
small chest of plain clothes under the names the women's pieces have, so scripts/systems/folk_look.gd paints them from
the sheets that are there already: no new texture. Worn at once it is under 8000 triangles (printed for every body):
    tunic   Top_round Sleeve_long Skirt_short Belt Trousers Boots
    dress   Chemise Top_round Sleeve_short Skirt_knee Hose Slippers
    smock   Shift Hose Slippers
Files: assets/models/children/folk_w_kid_<build>.glb. The babe in the cradle is no figure: scripts/systems/family/cradle.gd.
"""
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_folk as bf  # noqa: E402,F401
import build_humans as bh  # noqa: E402
import build_women as bw  # noqa: E402  (its Writer, and the islands of the skin sheets)
import numpy as np  # noqa: E402

import cuts  # noqa: E402
import extras  # noqa: E402
import folk  # noqa: E402
import geom  # noqa: E402,F401
import hairs  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import rig as rigs  # noqa: E402
import skirts  # noqa: E402
import tailor  # noqa: E402
import women  # noqa: E402
from cuts import sew  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

OUT = os.path.join(bh.ROOT, "assets", "models", "children")
PACK = ("Trousers", "Boots")
HAIR = {"Short": ("hair/short02", 900), "Pixie": ("hair/short04", 900), "Bob": ("hair/bob02", 1100), "Tail": ("hair/ponytail01", 1100), "Braid": ("hair/braid01", 1100)}
# A calm, kind face at rest: the corners of the mouth a little up, the brows open. Every build has it.
KIND = {"mouth/mouth-angles-up": 0.6, "eyebrows/eyebrows-trans-up": 0.4, "@eyes/eye-scale-incr": 0.3, "@cheek/cheek-volume-incr": 0.25, "head/head-round": 0.3}
BUILDS = {
    "slight": {"stature": 1.24, "brows": "eyebrow012", "shape": {"gender": 0.3, "age": 0.19, "muscle": 0.4, "weight": 0.35, "height": 0.5, "proportions": 0.6, "race": {"caucasian": 0.6, "asian": 0.4}}},
    "sturdy": {"stature": 1.27, "brows": "eyebrow010", "shape": {"gender": 0.7, "age": 0.19, "muscle": 0.55, "weight": 0.66, "height": 0.5, "proportions": 0.5, "race": {"caucasian": 0.6, "african": 0.4}}},
    "tall": {"stature": 1.36, "brows": "eyebrow012", "shape": {"gender": 0.5, "age": 0.195, "muscle": 0.45, "weight": 0.4, "height": 0.6, "proportions": 0.6, "race": {"african": 0.5, "caucasian": 0.5}}},
    "small": {"stature": 1.12, "brows": "eyebrow010", "shape": {"gender": 0.5, "age": 0.19, "muscle": 0.4, "weight": 0.5, "height": 0.45, "proportions": 0.5, "race": {"asian": 0.5, "caucasian": 0.5}}},
}
WORN = {"tunic": ("Top_round", "Sleeve_long", "Skirt_short", "Belt", "Trousers", "Boots"), "dress": ("Chemise", "Top_round", "Sleeve_short", "Skirt_knee", "Hose", "Slippers"),
        "smock": ("Shift", "Hose", "Slippers")}


def figure(base, bones, spec, model):
    """As women.figure, with a child's few garments."""
    parts = {n: {"from": folk.CUTS[n][0], **folk.CUTS[n][1]} for n in PACK}
    parts |= {n: {"from": h[0]} for n, h in HAIR.items()}
    parts |= {n: {"from": f[0] % spec["brows"] if "%s" in f[0] else f[0]} for n, f in folk.FACE.items()}
    shape = dict(spec["shape"], detail=dict(KIND, **spec["shape"].get("detail", {})))
    body = bh.Body(base, {"shape": shape, "stature": spec["stature"], "keep": {}, "parts": parts})
    own = dict(body.joints)
    frame = folk.Frame(own, body.verts[:13380, 1].max(), model.joints, model.verts[:13380, 1].max())
    body.verts = frame.bend(body.verts)
    body.fits = {n: frame.bend(v) for n, v in body.fits.items()}
    body.joints = {n: frame.bend(p[None])[0] for n, p in own.items()}
    body.weights = rigs.spread(base, bones, body.joints, base.weights, body.verts[:, 1])
    cloth = {n: tailor.alter(tailor.Cloth(g, body.fits[n], body.verts, body.weights), parts[n], body.joints, bones) for n, g in body.clothes.items()}
    return body, own, frame, cloth, cuts.Form(base, body, body.weights, bones)


def chest(body, cloth, form, brows):
    """-> {piece: [(Piece, sheet)]}: plain clothes only."""
    got = {}
    add = lambda name, sheet, piece: got.__setitem__(name, [(piece, sheet)])
    add("Skin", "Skin", women.of_chunk(women.skin(form, 2000)))
    for n, c in cloth.items():
        few = HAIR[n][1] if n in HAIR else folk.CUTS[n][2] if n in PACK else None
        piece = women.of_chunk(bh.Chunk(c.verts, c.tris, c.uvs * folk.TILES.get(n, 1.0), c.tri_uvs, c.weights, edge=c.edge).thin_out(min(few, 600) if n in PACK else few))
        add(n, "Hair_w_" + n.lower() if n in HAIR else folk.CUTS[n][3] if n in PACK else n, piece)
    head = hairs.Round(form.v[form.w[:, form.ix["Head"]] > 0.9], body.joints["Head"])
    add("Brows", "Hair_w_" + bf.BROWS[brows].lower(), hairs.brows(got["Brows"][0][0]))
    add("Lashes", "Lashes", hairs.lashes(got["Lashes"][0][0], got["Eyes"][0][0].verts))
    hairs.swept(got["Bob"][0][0], head)
    hairs.swept(got["Braid"][0][0], head)
    w = form.waist
    knee, _ = skirts.skirt(form, 0.47, 0.26, 13, 0.022, 49, 2, upper=6, lower=4)
    short, _ = skirts.skirt(form, 0.66, 0.20, 11, 0.016, 49, 3, upper=5, lower=3)
    add("Skirt_knee", "Wool", knee)
    add("Skirt_short", "Wool", short)
    form.lay_over([knee, short])
    add("Chemise", "Linen", cuts.chemise(form, 700))
    add("Top_round", "Wool", cuts.top(form, "round", 0.0095, w - 0.035, 900))
    add("Sleeve_long", "Wool", cuts.sleeve(form, 0.0068, 1.97, 800, crumple=0.0022))
    add("Sleeve_short", "Wool", cuts.sleeve(form, 0.010, 0.66, 450, puff=lambda s: 0.010 * tailor.ease(0.2, 0.66, s)))
    smock = skirts.robe(form, 0.008, 0.40, 0.17, 13, 0.014, 37, 10, "round", few=800, back=1.15)
    add("Shift", "Linen", sew(smock, cuts.sleeve(form, 0.010, 1.55, 450, puff=lambda s: 0.010 * tailor.ease(0.2, 1.5, s))))
    add("Hose", "Yarn", cuts.hose(form, 0.0030, 1.02, 0.05, 600))
    shoe, stocking = cuts.slippers(form, form.bones, 150)
    got["Slippers"] = [(shoe.thin(420), "Hide"), (stocking, "Yarn")]
    add("Belt", "Hide", extras.band(form, w - 0.014, w + 0.014, 0.024, cols=41, rows=3))
    for n in ("Skirt_knee", "Skirt_short"):
        women.outward(got[n][0][0])
    return got


def shades(got):
    one = lambda n: got[n][0][0]
    sheds = [one(n) for n in ("Skin", "Top_round", "Sleeve_long", "Skirt_short", "Trousers", "Boots")]
    light = {}
    for n in got:
        for k, (p, sheet) in enumerate(got[n]):
            sparse = n in folk.FACE or sheet.startswith(("Hair", "Brows"))
            light[(n, k)] = paint.shade({"Hair" if sparse else "x": p}, sheds + ([] if sparse or n in ("Skin", "Top_round", "Sleeve_long", "Skirt_short", "Trousers", "Boots") else [p]), 48)["Hair" if sparse else "x"]
    return light


def write(name, frame, rig, got):
    w = bw.Writer()
    light = shades(got)
    scalp, face = got["Short"][0][0], got["Skin"][0][0]
    near = scalp.verts[scalp.tris]
    face.dist = cKDTree(np.concatenate([near.mean(1), scalp.verts, (near + near[:, [1, 2, 0]]).reshape(-1, 3) / 2])).query(face.verts)[0]
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    mats = {}

    def surface(n, k):
        p, kind = got[n][k]
        if n == "Skin":
            p = paint.Painter.tuck(p)
        if kind not in mats:
            mats[kind] = w.material(kind, double=True)
        v, nor = frame.back(p.verts, p.normals)
        uv = np.stack([p.uvs[:, 0], 1 - p.uvs[:, 1]], 1)
        t, side = bw.tangents(v, nor, uv, p.tris)
        j, x = paint.four(p.weights)
        hairy = kind.startswith(("Hair", "Lashes"))
        s = {"v": (to_mesh[:3, :3] @ v.T).T + to_mesh[:3, 3], "n": (turn @ nor.T).T, "t": np.concatenate([(turn @ t.T).T, side[:, None]], 1), "uv": uv, "j": j, "w": x,
             "tris": p.tris, "mat": mats[kind], "rest": p.verts, "light": light[(n, k)], "along": light[(n, k)] if n == "Skin" else np.ones(len(v)) if hairy else p.along,
             "dist": p.dist, "held": None}
        if np.abs(p.hang).max() > 0:
            down = v - frame.back(p.verts - p.hang, p.normals)[0]
            down[np.abs(p.hang).sum(1) == 0] = 0
            b = np.cross(nor, t) * side[:, None]
            s |= {"held": np.stack([(down * nor).sum(1), (down * t).sum(1), (down * b).sum(1)], 1), "down": down, "fold": bw.octa(nor)}
        return s

    w.mesh("Face", [surface(n, 0) for n in folk.FACE])
    for n in got:
        if n not in folk.FACE and got[n]:
            w.mesh(n, [surface(n, k) for k in range(len(got[n]))])
    os.makedirs(OUT, exist_ok=True)
    bh.save(w, rig, os.path.join(OUT, name + ".glb"), ("Gun", "Shoot", "Sword", "Punch", "Kick", "Death", "Roll", "Hit"))


def build(base, model, build_id):
    t0 = time.time()
    name = "folk_w_kid_" + build_id
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    spec = BUILDS[build_id]
    body, own, frame, cloth, form = figure(base, rig.bones, spec, model)
    got = chest(body, cloth, form, spec["brows"])
    rig.wear(own)
    write(name, frame, rig, got)
    tris = {n: sum(len(p.tris) for p, _ in c) for n, c in got.items()}
    face = sum(tris[n] for n in folk.FACE)
    for outfit, pieces in WORN.items():
        total = tris["Skin"] + face + max(tris[h] for h in HAIR) + sum(tris[n] for n in pieces)
        print(f"  {outfit}: {total} triangles worn at once" + ("  OVER 8000" if total > 8000 else ""), flush=True)
    nose = form.v[np.argmax(form.v[:, 2] * (form.w[:, form.ix['Head']] > 0.9) * (np.abs(form.v[:, 0]) < 0.004))]
    top = own["Head"][1]
    print(f"{name}: {tris}; head joint at {top:.2f} m; nose (bent) {nose[1]:.3f} {nose[2]:.3f}; {os.path.getsize(os.path.join(OUT, name + '.glb')) / 1e6:.1f} MB; {time.time() - t0:.0f} s", flush=True)


def main():
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(BUILDS)
    store = mh.Store(os.path.join(bh.ROOT, ".cache", "dl"))
    base = mh.Base(store)
    model = bh.Body(base, bh.RECIPES["wanderer"])
    for build_id in only:
        build(base, model, build_id)


if __name__ == "__main__":
    main()
