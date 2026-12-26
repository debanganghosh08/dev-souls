"""Builds the modern wardrobe of the women of the Vale (W25-M): for each of the ten bodies of tools/build_women.py one file
assets/models/modern/<body>.glb with every piece of data/dresses_modern.json, skinned to that body's own skeleton, and no
clips. scripts/systems/modern_wear.gd hangs the pieces an outfit names under the woman's skeleton.

    python -I tools/build_modern.py [--only tall,round] [--jobs 3]     all bodies (after tools/build_women.py), then Godot --import
    python -I tools/build_modern.py --only tall --preview DIR           also flat pictures of every outfit, without Godot
    python -I tools/build_modern.py --credit                            the rows of tools/assets-manifest.json alone

Reads what tools/build_women.py reads (MakeHuman's CC0 body); cuts: tools/humans/modern.py, modern_shoes.py. Nothing is
downloaded. The attributes are those of build_women.py (human_dress.gdshader reads them). Checked on every build: chest
pieces are smooth (Form.bumps), bare skin stays in its bands, every mini skirt has its shorts, the seat is covered.
"""
import hashlib
import json
import os
import subprocess
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_women as bw  # noqa: E402
from build_women import bh, mh, paint, rigs, women  # noqa: E402
import numpy as np  # noqa: E402

import glb  # noqa: E402
import modern  # noqa: E402
from cuts import Piece  # noqa: E402

DEST = os.path.join(bh.ROOT, "assets", "models", "modern")
BOOK = os.path.join(bh.ROOT, "data", "dresses_modern.json")
IMPORT = """[remap]

importer="scene"
importer_version=1
type="PackedScene"

[params]

nodes/apply_root_scale=true
nodes/root_scale=1.0
meshes/ensure_tangents=true
meshes/generate_lods=true
meshes/create_shadow_meshes=true
meshes/light_baking=0
skins/use_named_skins=true
animation/import=false
"""


LEGS = 0.905  # women.free(): the body's own bare legs end here


def check(form, got):
    crotch = modern.crotch(form)
    for n in modern.SHORTED:  # shorts are sewn in: cloth lies between the legs, where no skirt hangs
        v = got[n][0][0].verts
        if not ((np.abs(v[:, 0]) < 0.03) & (v[:, 1] < crotch + 0.01) & (v[:, 1] > crotch - 0.04)).any():
            raise SystemExit(f"{n}: no shorts sewn in")
    for n in modern.SEAT:
        low = min(p.verts[:, 1].min() for p, _ in got[n])
        if low > crotch - 0.045:
            raise SystemExit(f"{n}: ends at {low:.3f}, the seat is at {crotch:.3f}")
        if low > LEGS - 0.03:
            raise SystemExit(f"{n}: ends at {low:.3f}, the bare legs begin at {LEGS:.3f}")


def lights(form, got):
    """Ambient light baked for each piece as it is likeliest worn: on the body, under nothing."""
    dummy = Piece(form.v, form.tris, np.zeros((len(form.v), 2)), form.w)
    out = {}
    for n, c in got.items():
        mine = {(n, k): p for k, (p, _) in enumerate(c)}
        sheds = [dummy] + [p for p, _ in c]
        out.update(paint.shade(mine, sheds, 40))
    return out


def write(name, frame, rig, got, light):
    w = bw.Writer()
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    mats = {}

    def surface(n, k):
        p, kind = got[n][k]
        if kind not in mats:
            mats[kind] = w.material(kind, double=True)
        v, nor = frame.back(p.verts, p.normals)
        uv = np.stack([p.uvs[:, 0], 1 - p.uvs[:, 1]], 1)
        t, side = bw.tangents(v, nor, uv, p.tris)
        j, x = paint.four(p.weights)
        s = {"v": (to_mesh[:3, :3] @ v.T).T + to_mesh[:3, 3], "n": (turn @ nor.T).T, "t": np.concatenate([(turn @ t.T).T, side[:, None]], 1), "uv": uv, "j": j, "w": x,
             "tris": p.tris, "mat": mats[kind], "rest": p.verts, "light": light[(n, k)], "along": p.along, "dist": p.dist, "held": None, "faces": []}
        if np.abs(p.hang).max() > 0:
            down = v - frame.back(p.verts - p.hang, p.normals)[0]
            down[np.abs(p.hang).sum(1) == 0] = 0
            b = np.cross(nor, t) * side[:, None]
            s |= {"held": np.stack([(down * nor).sum(1), (down * t).sum(1), (down * b).sum(1)], 1), "down": down, "fold": bw.octa(nor)}
        if hasattr(p, "sit"):  # how it lies when she sits (cast_dress.seated); NeatLegs mixes it in
            s |= {"faces": [((to_mesh[:3, :3] @ (p.sit[0] - v).T).T, (turn @ (p.sit[1] - nor).T).T)], "shapes": ["Sit"]}
        return s

    for n in got:
        w.mesh(n, [surface(n, k) for k in range(len(got[n]))])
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
    fresh = [{"name": m["name"], "mesh": k, "skin": 0, **seat} for k, m in enumerate(w.meshes)]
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
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w", encoding="utf8", newline="\n").write(IMPORT)
    return path


def build(base, model, name, preview=None):
    import cast_dress  # here, for it needs this file itself
    t0 = time.time()
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    spec = bw.BOOK["bodies"]["folk_w_" + name]
    body, own, frame, _cloth, form = women.figure(base, rig.bones, spec, model)
    form.glb = os.path.join(bh.CHARS, f"folk_w_{name}.glb")  # the skin as it is drawn: edges are laid on that
    got = modern.chest(form, rig.bones)
    check(form, got)
    cast_dress.sit_down(form, name, got)
    rig.wear(own)
    cast_dress.wear_band(form, name, rig)  # may refuse: then neither file is written
    path = write(name, frame, rig, got, lights(form, got))
    tris = {n: sum(len(p.tris) for p, _ in c) for n, c in got.items()}
    print(f"{name}: {len(got)} pieces, {sum(tris.values())} triangles, {os.path.getsize(path) / 1e6:.2f} MB, {time.time() - t0:.0f} s", flush=True)
    print("  " + " ".join(f"{n[2:]}={t}" for n, t in tris.items()), flush=True)
    if preview:
        import modern_preview
        modern_preview.sheets(form, got, json.load(open(BOOK, encoding="utf8")), os.path.join(preview, name))


def hero(base, model, who):
    """assets/models/modern/hero_<who>.glb: a heroine's own outfits, cut on her own figure (.cache/heroes/<who>_body.npz)."""
    t0 = time.time()
    folk = json.load(open(os.path.join(HERE, "humans", "heroes.json"), encoding="utf8"))["women"][who]["body"]
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    body, own, frame, _cloth, form = women.figure(base, rig.bones, bw.BOOK["bodies"]["folk_w_" + folk], model)
    her = modern.hero_form(form, np.load(os.path.join(bh.ROOT, ".cache", "heroes", who + "_body.npz"), allow_pickle=True))
    got = modern.hero_chest(her, rig.bones, who)
    rig.wear(own)
    light = lights(her, got)
    for key, shade in light.items():  # a bow or a ruffle sewn on stands a finger off its own cloth: that is no dark hollow
        if isinstance(shade, np.ndarray) and shade.dtype.kind == "f":
            light[key] = np.maximum(shade, 0.80 * shade.max())
    path = write("hero_" + who, frame, rig, got, light)
    tris = {n: sum(len(p.tris) for p, _ in c) for n, c in got.items()}
    print(f"hero {who}: {len(got)} pieces, {sum(tris.values())} triangles, {os.path.getsize(path) / 1e6:.2f} MB, {time.time() - t0:.0f} s", flush=True)
    print("  " + " ".join(f"{n[2:]}={t}" for n, t in tris.items()), flush=True)


def credit():
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    rows = [f for f in book["files"] if not f["dest"].startswith("assets/models/modern/")]
    for name in sorted(os.listdir(DEST)):
        if not name.endswith(".glb"):
            continue
        dest = "assets/models/modern/" + name
        blob = open(os.path.join(DEST, name), "rb").read()
        row = {"id": "modern-" + name.split(".")[0], "source": "own", "name": f"Modern wardrobe of the body {name.split('.')[0]} (skirts, shorts, tops, jackets, dresses, shoes, swimwear)",
               "author": "Dev Souls (cut in code, tools/humans/modern.py); MakeHuman team (the body the pieces are cut on)", "source_url": "tools/build_modern.py", "licence": "CC0 1.0",
               "file_url": "built by tools/build_modern.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest}
        if name.startswith("drape_"):
            row["name"] = f"Draped clothes of the figure {name[6:-4]} (band top and what else hangs on it)"
            row["author"] = "Dev Souls (cut and hung in code, tools/build_drape.py and tools/humans/cast_dress.py); MakeHuman team (the body the pieces are cut on)"
        at = next((k for k, f in enumerate(rows) if f["dest"].lower() > dest.lower()), len(rows))
        rows = rows[:at] + [row] + rows[at:]
    book["files"] = rows
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def main():
    said = lambda flag: sys.argv[sys.argv.index(flag) + 1] if flag in sys.argv else None
    if "--credit" in sys.argv:
        return credit()
    names = [n.replace("folk_w_", "") for n in (said("--only").split(",") if said("--only") else bw.BOOK["bodies"])]
    names.sort(key=lambda n: n != "middle")  # the sheet of the band tops is baked with her (humans/cast_dress.py: REF)
    jobs = int(said("--jobs") or 1)
    if jobs > 1 and len(names) > 1:
        left, running = list(names), []
        if left[0] == "middle":  # alone: the others need the sheet she writes
            if subprocess.run([sys.executable, "-I", os.path.abspath(__file__), "--only", left.pop(0)]).returncode:
                raise SystemExit("middle was refused")
        while left or running:
            while left and len(running) < jobs:
                running.append(subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "--only", left.pop(0)]))
            time.sleep(1)
            if any(p.poll() not in (None, 0) for p in running):
                sys.exit("a body failed")
            running = [p for p in running if p.poll() is None]
        return
    store = mh.Store(os.path.join(bh.ROOT, ".cache", "dl"))
    base = mh.Base(store)
    model = bh.Body(base, bh.RECIPES["wanderer"])
    if said("--hero"):
        return [hero(base, model, who) for who in said("--hero").split(",")]
    for name in names:
        build(base, model, name, said("--preview"))


if __name__ == "__main__":
    main()
