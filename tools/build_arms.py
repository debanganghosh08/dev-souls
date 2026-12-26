"""Builds every weapon, shield and hand light of the game as a textured model (C-ARMS).

    python -I tools/fetch_arms.py                     the CC0 scans it paints with, once (75 MB), then
    python -I tools/build_arms.py [--only sword,bow]  then Godot once with --import, then
    python -I tools/build_arms.py --pack              and Godot once more with --import

Writes assets/models/arms/<name>.glb: one mesh, one material, point up, grip centre at the origin, metres. The shapes
are in tools/arms/catalogue.py and armoury.py (the knights' arms, W23-D, which go to assets/models/armoury/), what they are made of in tools/arms/skins.py. The second pass sets VRAM compression on
the pictures Godot took out of the glb files, whose .import files are git-ignored. `--check` prints without writing.
Needs numpy, scipy and Pillow.
"""
import glob
import hashlib
import json
import os
import re
import site
import sys
import time
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, os.path.join(HERE, "humans"))
sys.path.insert(0, os.path.join(HERE, "arms"))
sys.path.append(site.getusersitepackages())

import numpy as np  # noqa: E402

import armoury  # noqa: E402, F401  adds its own to catalogue.ARMS
import bake  # noqa: E402
import catalogue  # noqa: E402
import glb  # noqa: E402
import skins  # noqa: E402

MODELS = os.path.join(ROOT, "assets", "models")
OUT = os.path.join(MODELS, "arms")
SCANS = ["Metal062C", "Metal052C", "Metal046B", "Metal025", "Rust007", "Leather033C", "Wood060", "Wood062", "Wood049"]


def paint(sheet, scan, seed):
    shape = (sheet.h, sheet.w)
    near, light = sheet.measure()
    part = sheet.part[sheet.on]
    col, height, rough, metal, glow = np.zeros((*shape, 3)), np.zeros(shape), np.ones(shape), np.zeros(shape), np.zeros(shape)
    for k, piece in enumerate(sheet.parts):
        mine = part == k
        if not mine.any():
            continue
        on = np.zeros(shape, bool)
        on[sheet.on] = mine
        spot = skins.Spot(sheet, k, on, {n: d[mine] for n, d in near.items()}, light[mine], seed)
        skin = piece.skin if callable(piece.skin) else skins.SKINS[piece.skin]
        col[on], height[on], rough[on], metal[on] = skin(scan, spot)
        if "fire" in piece.look:
            spot.glow = piece.look["fire"](spot)
        if hasattr(spot, "glow"):
            glow[on] = spot.glow
    shade = np.ones(shape)
    shade[sheet.on] = light
    normal = sheet.bumps(height)
    # what a real light would never reach is dark in the picture too: the engine's own shade is too coarse for this
    col = col * (0.55 + 0.45 * shade)[..., None]
    f = sheet.spread
    return f(col), normal, np.stack([f(shade), f(np.clip(rough, 0.16, 1)), f(np.clip(metal, 0, 1))], -1), f(glow)


def build(name, spec, scan, write=True):
    t0 = time.time()
    parts = spec["make"]()
    sheet = bake.Sheet(parts, *spec["size"])
    lo, hi = sheet.verts.min(0), sheet.verts.max(0)
    print(f"{name}: {len(sheet.tris)} triangles, {len(sheet.verts)} corners, {np.round(lo, 3)} .. {np.round(hi, 3)}, {sheet.per_metre / 1000:.2f} px/mm, "
          f"{sheet.on.mean() * 100:.0f} % of {sheet.w}x{sheet.h}", end="", flush=True)
    if not write:
        print()
        return len(sheet.tris)
    col, normal, orm, glow = paint(sheet, scan, zlib.crc32(name.encode()) % 997)
    w = glb.Writer()
    im = bake.picture
    maps = [w.image(bake.crisp(im(col)), "albedo", 94), w.image(im(normal), "normal"), w.image(im(orm), "orm", 93)]
    mat = w.material("Arms", *maps)
    if spec.get("glow") or any("fire" in p.look for p in parts):
        w.materials[mat]["emissiveTexture"] = {"index": w.image(im(np.repeat(glow[..., None], 3, 2)), "glow", 92)}
        w.materials[mat]["emissiveFactor"] = [1, 1, 1]
    w.materials[mat]["pbrMetallicRoughness"].update({"metallicFactor": 1.0, "roughnessFactor": 1.0})
    mesh = w.mesh("Arm", [(sheet.verts, sheet.normals, sheet.uv, None, None, sheet.tris, mat, None, None)])
    out = os.path.join(MODELS, spec.get("to", "arms"))
    os.makedirs(out, exist_ok=True)
    save(w, os.path.join(out, name + ".glb"), [{"name": "Arm", "mesh": mesh}])
    print(f"; {time.time() - t0:.0f} s", flush=True)
    return len(sheet.tris)


def save(w, path, nodes):
    w.save(path, nodes, [0], [], [])


def credit(names):
    """One row of tools/assets-manifest.json for each arm: ours, painted with CC0 scans."""
    path = os.path.join(HERE, "assets-manifest.json")
    rows = []
    for name in names:
        dest = f"assets/models/{catalogue.ARMS[name].get('to', 'arms')}/{name}.glb"
        blob = open(os.path.join(ROOT, dest), "rb").read()
        rows.append({"id": "arms-" + name, "source": "ambientcg", "name": f"{name.replace('_', ' ').capitalize()} (built here, painted with ambientCG scans)",
                     "author": "Dev Souls (shape, painting); Lennart Demes, ambientCG (" + ", ".join(SCANS) + ")", "source_url": "https://ambientcg.com and https://docs.ambientcg.com/license/",
                     "licence": "CC0 1.0", "file_url": "built by tools/build_arms.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest})
    book = json.load(open(path, encoding="utf8"))
    mine = {r["dest"] for r in rows}
    files = [f for f in book["files"] if f["dest"] not in mine]
    for row in rows:
        at = next((k for k, f in enumerate(files) if f["dest"].lower() > row["dest"].lower()), len(files))
        files.insert(at, row)
    book["files"] = files
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def pack():
    """Block compression in the .import files of every sheet built here."""
    changed = 0
    for path in sorted(glob.glob(os.path.join(MODELS, "arm[so]*", "*.import"))):
        sheet = os.path.basename(path).split(".")[0]
        text = open(path, encoding="utf8").read()
        if 'importer="texture"' not in text:
            continue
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
    only = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else list(catalogue.ARMS)
    scan, check = skins.Scans(os.path.join(ROOT, ".cache", "dl")), "--check" in sys.argv
    total = sum(build(n, catalogue.ARMS[n], scan, not check) for n in only)
    print(f"{len(only)} arms, {total} triangles")
    if not check:
        credit(only)


if __name__ == "__main__":
    main()
