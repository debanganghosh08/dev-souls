"""Builds the men of the village (W30): the four bodies of build_folk.py with the realistic man's head of Blender's Human Base
Meshes (CC0), hair and beards of cards, and clothes cut on the body itself. Skeleton, clips and the names of all nodes stay.

    python -I tools/fetch_humans.py                      the data, once (and tools/humans/read_base_men.py inside Blender)
    python -I tools/build_men.py [--only folk_man,...]   assets/models/characters/folk_<man|lad|broad|elder>.glb
    python -I tools/build_men.py --sheets                assets/textures/men/*: one set for all of them

    python -I tools/build_men.py --credit                their rows in the asset manifest
scripts/systems/men_look.gd paints them. What a vertex carries is what build_women.py writes, and besides
    UV2      Skin, the head: place in the sheet of brows (-1 none, -2 inside the lids)     hair, beards: x how dense, y its hue
    shapes   lean, heavy: two ways a face can differ, on the skin and on the beards; shut: eyes closed, lashes too
"""
import hashlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_women as bw  # noqa: E402  (first: it finds tools/humans)
import build_folk as bf  # noqa: E402
import build_heroes as heroes  # noqa: E402
import build_humans as bh  # noqa: E402
import numpy as np  # noqa: E402

import cuts  # noqa: E402
import geom  # noqa: E402
import hero_skin as hs  # noqa: E402
import men_cloth  # noqa: E402
import men_face  # noqa: E402
import men_hair  # noqa: E402
import men_skin  # noqa: E402
import men_strands  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import rig as rigs  # noqa: E402
from types import SimpleNamespace as Bag  # noqa: E402

SHEETS = os.path.join(bh.ROOT, "assets", "textures", "men")
BODIES = tuple(men_face.BOOK["bodies"])
N = 13380  # points of the body itself
OUTER = ("Tunic", "Coat", "Gown", "Habit", "Rags", "Cloak", "Mantle", "Cape", "Smock", "Jersey")


class Writer(bw.Writer):
    def mesh(self, name, surfaces):
        k = super().mesh(name, surfaces)
        if name != "Sword" and surfaces[0]["faces"]:
            self.meshes[k]["extras"]["targetNames"] = list(men_face.WAYS)
        return k


def said(flag):
    return bw.said(flag)


def whole_skin(body, bones):
    """All of the body's skin, none of it hidden or thinned."""
    worn, body.clothes = body.clothes, {}
    body.recipe["keep"]["wrist"] = 0.17
    tris, tuv = bh.bare(body, bones, body.weights)
    body.clothes = worn
    v = body.verts
    return paint.Painter.tuck(bh.Chunk(v, tris, BASE.uvs, tuv, body.weights, geom.smooth_normals(v, mh.fan(BASE.body)[0])))


def remainder(face, skin, frame, few=1600):
    """What the new head leaves of the body: the root of the neck and the hands."""
    v, n = frame.back(skin.verts, skin.normals)
    keep = (face.cut(v)[skin.tris] < 0.015).all(1) & (v[skin.tris][:, :, 1] < face.origin[1] - 0.09).all(1)
    hand = np.clip(1.6 - 6 * np.abs(np.abs(v[:, 0]) - np.abs(v[:, 0]).max() + 0.08), 0.35, 1)
    t = geom.thin_out(v, n, skin.uvs, skin.tris[keep], few, np.unique(np.round(v * 1e6).astype(np.int64), axis=0, return_inverse=True)[1].ravel(), hand)
    k, inv = np.unique(t, return_inverse=True)
    return Bag(v=v[k], n=n[k], uv=np.stack([skin.uvs[k, 0], 1 - skin.uvs[k, 1]], 1), tris=inv.reshape(-1, 3), w=skin.weights[k], uv2=np.full((len(k), 2), -1.0), kind="Skin", ways=[(v[k] * 0, n[k] * 0)] * len(men_face.WAYS))


def head(face, plan, few):
    s = face.skin(plan, hs.laid, few)
    x0, x1, y0, y1 = hs.BOX
    uv2 = np.stack([(np.abs(s.p[:, 0]) - x0) / (x1 - x0), (y1 - s.p[:, 1]) / (y1 - y0)], 1)
    uv2[(s.face < 0.5) | (s.p[:, 2] < -45)] = -1
    uv2[s.lids > 0.5] = -2
    # where the sheet of the brows ends the corners are doubled: a triangle from inside to outside would show all of it as a line
    out = uv2[:, 0] == -1
    mixed = out[s.tris].any(1) & ~out[s.tris].all(1)
    twice = np.unique(s.tris[mixed][~out[s.tris[mixed]]])
    all_ = np.r_[np.arange(len(out)), twice]
    other = np.arange(len(out))
    other[twice] = len(out) + np.arange(len(twice))
    tris = np.where(mixed[:, None], other[s.tris], s.tris)
    uv2 = np.concatenate([uv2, np.full((len(twice), 2), -1.0)])
    return Bag(v=s.verts[all_], n=s.normals[all_], uv=s.uvs[all_], tris=tris, w=s.weights[all_], uv2=uv2, kind="Man_head", ways=[(getattr(s, n)[all_], getattr(s, n + "_n")[all_]) for n in men_face.WAYS], lids=s.lids[all_] > 0.5)


def drawn_in(v):
    """The eyeballs a little smaller behind closed lids, so that they never stand through them."""
    middle = np.stack([v[v[:, 0] * s > 0].mean(0) for s in (1, -1)])
    return (middle[(v[:, 0] < 0).astype(int)] - v) * 0.10


def still(v, shut=None):
    """The ways of what goes with none but the lids."""
    return [(shut if n == "shut" and shut is not None else v * 0, v * 0) for n in men_face.WAYS]


def on_head(face, v, bones):
    w = np.zeros((len(v), len(bones)))
    w[:, bones.index("Head")] = 1
    return w


def grown(face, bag, bones, kind, ways=False):
    """Cards of hair as a piece. What hangs below the jaw goes with the neck a little."""
    v = face.place(bag.v)
    n, t = bag.n, bag.t
    p = Bag(v=v, n=n, uv=bag.uv, tris=bag.tris, w=on_head(face, v, bones), uv2=np.stack([bag.dense, bag.hue], 1), kind=kind, t=t, light=np.clip(bag.light, 0, 1.2), ways=[])
    if not ways:
        far = np.clip((-125 - bag.v[:, 1]) / 90, 0, 0.75) * (bag.v[:, 2] < 0)
        for bone in ("Neck",):
            p.w[:, bones.index(bone)] = far
        p.w[:, bones.index("Head")] = 1 - far
    else:
        p.ways = [(face.ways[w][bag.root] * 1e-3 * men_face.TALL, n * 0) for w in men_face.WAYS]
    return p


def hairs(face, bones, joints, spec):
    """Every cut whole and as it looks under a hat, and the beards."""
    h, out = men_hair.Head(face), {}
    rim = (joints["Head"][1] + 0.112 - face.bent_eye) / men_face.TALL * 1e3
    for name, cut in men_face.BOOK["cuts"].items():
        whole = men_hair.haircut(h, cut, spec.get("recede", 0.0))
        out[name] = [grown(face, whole, bones, "Man_hair")]
        out[name + "_low"] = [grown(face, men_hair.under_hat(whole, rim), bones, "Man_hair")]
    for name, kind in men_face.BOOK["beards"].items():
        out[name] = [grown(face, men_hair.whiskers(h, kind), bones, "Man_beard", True)]
    return out


def shades(got, frame):
    """Baked light: every piece as it is likeliest worn."""
    solid = lambda n: [Bag(verts=frame.bend(p.v), normals=p.n, tris=p.tris) for p in got[n]]
    base = solid("Trousers") + solid("Boots") + solid("Shirt") + solid("Skin")
    tunic = solid("Tunic")
    for n, pieces in got.items():
        for p, s in zip(pieces, solid(n)):
            if hasattr(p, "light"):
                continue
            sheds = [s] + solid("Skin") + solid("Boots") + solid("Trousers") if n in OUTER else base + tunic
            if n not in OUTER and n not in ("Skin", "Shirt", "Trousers", "Boots", "Belt"):
                sheds = sheds + [s]
            p.light = paint.shade({n: s}, sheds)[n]
            if hasattr(p, "lids"):
                p.light = np.where(p.lids, 1.0, p.light)


def meshes(w, rig, frame, got):
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    go = lambda d: (to_mesh[:3, :3] @ d.T).T
    mats = {}

    def surface(p):
        if p.kind not in mats:
            mats[p.kind] = w.material(p.kind, double=p.kind not in ("Man_head", "Skin", "Eyes"))
        t, side = bw.tangents(p.v, p.n, p.uv, p.tris)
        t = getattr(p, "t", t)
        j, x = paint.four(p.w)
        s = {"v": go(p.v) + to_mesh[:3, 3], "n": (turn @ p.n.T).T, "t": np.concatenate([(turn @ t.T).T, side[:, None]], 1), "uv": p.uv, "j": j, "w": x, "tris": p.tris, "mat": mats[p.kind],
             "rest": p.rest if hasattr(p, "rest") else frame.bend(p.v), "light": p.light, "along": p.uv2[:, 0], "dist": p.uv2[:, 1], "held": None, "faces": [(go(a), (turn @ b.T).T) for a, b in getattr(p, "ways", [])]}
        down = getattr(p, "down", None)
        if down is not None and np.abs(down).max() > 0:
            b = np.cross(p.n, t) * side[:, None]
            s |= {"held": np.stack([(down * p.n).sum(1), (down * t).sum(1), (down * b).sum(1)], 1), "down": down, "fold": bw.octa(p.n)}
        return s
    for n, pieces in got.items():
        w.mesh(n, [surface(p) for p in pieces])


def write(name, rig, frame, got):
    w = Writer()
    meshes(w, rig, frame, got)
    bh.save(w, rig, os.path.join(bh.CHARS, name + ".glb"), ("Shoot",))


def cloth(p, kind, frame):
    """A piece of men_cloth.py, from the wanderer's heights to his own."""
    v, n = frame.back(p.verts, p.normals)
    down = v - frame.back(p.verts - p.hang, p.normals)[0]
    down[np.abs(p.hang).sum(1) == 0] = 0
    return Bag(v=v, n=n, rest=p.verts, uv=np.stack([p.uvs[:, 0], 1 - p.uvs[:, 1]], 1), tris=p.tris, w=p.weights, uv2=np.stack([p.along, p.dist], 1), kind=kind, down=down)


def build(model, name):
    t0 = time.time()
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    spec, bones = men_face.BOOK["bodies"][name], list(rig.bones)
    body, own, frame, old, _sheet = bf.tailored(BASE, rig, bf.BOOK["bodies"][name], model)
    skin = whole_skin(body, bones)
    v = frame.back(body.verts[:N], body.verts[:N] * 0)[0]
    eye = frame.back(old["Eyes"].verts, old["Eyes"].verts)[0]
    face = men_face.Face({"v": v, "w": body.weights[:N], "tris": mh.fan(BASE.body)[0], "bones": bones, "eye": eye[eye[:, 0] > 0].mean(0)}, spec)
    face.bent_eye = frame.bend(face.origin[None])[0, 1]
    plan = hs.plan_of(face.m, face.part)
    e, l = face.eyes(), face.lashes()
    form = cuts.Form(BASE, body, body.weights, rig.bones)
    got = {"Face": [Bag(v=e.verts, n=e.normals, uv=e.uvs, tris=e.tris, w=on_head(face, e.verts, bones), uv2=np.zeros((len(e.verts), 2)), kind="Eyes", light=e.light, ways=still(e.verts, drawn_in(e.verts))),
                    Bag(v=l.verts, n=l.normals, uv=l.uvs, tris=l.tris, w=on_head(face, l.verts, bones), uv2=np.ones((len(l.verts), 2)), kind="Lashes", light=np.ones(len(l.verts)), ways=still(l.verts, l.shut))],
           "Skin": [head(face, plan, spec["few"]), remainder(face, skin, frame)]}
    got |= {n: [cloth(p, kind, frame) for p, kind in pieces] for n, pieces in men_cloth.wardrobe(form, old).items()}
    got |= hairs(face, bones, body.joints, spec)
    shades(got, frame)
    rig.wear(own)
    write(name, rig, frame, got)
    lost = set(old) - set(got) - set(bf.folk.FACE)
    print(name, {n: sum(len(p.tris) for p in c) for n, c in got.items()}, f"{os.path.getsize(os.path.join(bh.CHARS, name + '.glb')) / 1e6:.1f} MB; {time.time() - t0:.0f} s", "LOST " + str(lost) if lost else "", flush=True)


def sheets():
    os.makedirs(SHEETS, exist_ok=True)
    drawn, _plan = men_skin.draw()
    for name, im in {**drawn, "Men_hair": men_strands.sheet()}.items():
        path = os.path.join(SHEETS, name + ".png")
        im.save(path)
        if not os.path.exists(path + ".import"):
            open(path + ".import", "w", encoding="utf8", newline="\n").write(heroes.TEXTURE % (1 if name in ("Men_normal", "Men_old") else 2))
        print(name, im.size, round(os.path.getsize(path) / 1e6, 2), "MB", flush=True)


def credit():
    """Their rows in tools/assets-manifest.json; then `node tools/fetch-assets.mjs --credits` writes CREDITS.md."""
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    head = "Blender Studio, Human Base Meshes v1.4.1 (realistic man's head)"
    mesh = head + "; MakeHuman team (bodies, shapes, skins, eyes); Donitz (cape, gown, habit, hood, rags); MRT (jersey, skirt, smock, trousers); Rehman Polanski (boots, mail); hair, beards, coats and tunics made in code for this game (tools/humans/men_*.py); skeleton and clips Quaternius"
    rows = {f"assets/models/characters/{n}.glb": ("makehuman-" + n, n + " (figure built from CC0 data)", mesh, "tools/build_men.py") for n in BODIES}
    rows["assets/models/characters/wanderer.glb"] = ("makehuman-wanderer", "Wanderer (figure built from CC0 data)", head + "; MakeHuman team (body, shapes, skin, eyes); Donitz (robe, hood); MRT (trousers); Rehman Polanski (boots); hair and beard made in code for this game (tools/humans/men_*.py); skeleton and clips Quaternius", "tools/build_humans.py and tools/build_men_player.py")
    for f in sorted(os.listdir(SHEETS)):
        if f.endswith(".png"):
            rows["assets/textures/men/" + f] = ("makehuman-" + f[:-4].lower(), f + " (sheet of the men)", "drawn in code for this game over the head of Blender Studio, Human Base Meshes v1.4.1", "tools/build_men.py --sheets")
    files = [f for f in book["files"] if f["dest"] not in rows]
    for dest, (key, name, author, by) in rows.items():
        blob = open(os.path.join(bh.ROOT, dest), "rb").read()
        row = {"id": key, "source": "makehuman", "name": name, "author": author, "source_url": "https://www.blender.org/download/demo-files/ (Human Base Meshes) and https://files.makehumancommunity.org/asset_packs/",
               "licence": "CC0 1.0", "file_url": "built by " + by, "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest}
        files.insert(next((k for k, f in enumerate(files) if f["dest"].lower() > dest.lower()), len(files)), row)
    book["files"] = files
    open(path, "w", encoding="utf8", newline="\n").write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")
    print(len(rows), "rows")


def main():
    global BASE
    hs.SIZE["head"] = men_skin.SIZE
    if "--sheets" in sys.argv:
        return sheets()
    if "--credit" in sys.argv:
        return credit()
    BASE = mh.Base(mh.Store(os.path.join(bh.ROOT, ".cache", "dl")))
    model = bh.Body(BASE, bh.RECIPES["wanderer"])
    for name in said("--only") or BODIES:
        build(model, name)


if __name__ == "__main__":
    main()
