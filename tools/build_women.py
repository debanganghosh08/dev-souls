"""Builds the women of the Vale (W23-A): ten bodies out of MakeHuman's CC0 data, each with the whole chest of pieces that
data/dresses.json puts dresses together from (tools/build_folk.py, whose header says what is read and why that is allowed).

    python -I tools/fetch_humans.py                                          the data, once
    python -I tools/build_women.py [--only slim,...] [--jobs 4]              bodies, sheets, credit; then Godot with --import
    python -I tools/build_women.py --sheets [Skin_w_fair,Wool,...]           the sheets alone
    python -I tools/build_women.py --credit                                  the rows of tools/assets-manifest.json alone
    python -I tools/build_women.py --hair --no-sheets [--only ...]          their hair alone, half a minute a body
    python -I tools/build_women.py --pack                                    and Godot once more with --import

Bodies, skins and hair sheets: tools/humans/women.json. Cuts: tools/humans/{women,cuts,skirts,extras,hairs}.py. Cloth, patterns and
borders are drawn by tools/humans/cloths.py. scripts/systems/human_dress.gdshader reads what is written here:
    UV2      x metres along the nearest hem, y metres away from it; of hair: x how dense it is; of a head: its place in the sheet of brows
    CUSTOM0  the resting place in metres and the baked light, as every folk has it
    CUSTOM1  from the point a hanging vertex is held by to the vertex, in its own normal, tangent and binormal, in metres;
             w and CUSTOM2.w: the resting normal, folded into an octahedron
    CUSTOM2  the same way in the resting figure: x left, y up, z ahead
Skin, Face and Bindi carry the faces of folk_faces.json as blend shapes (folk_face.py makes the head); face_shape.gd says who has which.
"""
import json
import os
import struct
import subprocess
import sys
import time
import types

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_folk as bf  # noqa: E402
import build_humans as bh  # noqa: E402
import numpy as np  # noqa: E402

import extras  # noqa: E402
import folk  # noqa: E402
import folk_face  # noqa: E402
import folk_hair  # noqa: E402
import glb  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import rig as rigs  # noqa: E402
import women  # noqa: E402

BOOK = json.load(open(os.path.join(HERE, "humans", "women.json"), encoding="utf8"))
# head, both hands, inside of the eyelids, trunk, both arms -> place in a sheet of 1024 x 2048
paint.ISLANDS = [((0.638, 0.146, 0.997, 0.821), (0, 0), 1.0), ((0.118, 0.630, 0.643, 0.977), (0, 1386), 0.605),
                 ((0.358, 0.008, 0.5575, 0.200), (656, 1390), 0.80), ((0.5665, 0.008, 0.766, 0.200), (656, 1712), 0.80),
                 ((0.009, 0.544, 0.154, 0.636), (742, 430), 0.92), ((0.006, 0.746, 0.193, 0.890), (742, 0), 0.72), ((0.568, 0.746, 0.755, 0.890), (742, 214), 0.72),
                 # right leg, right foot, right half of the waist (the left ones are folded over: women.folded)
                 ((0.114, 0.134, 0.372, 0.482), (742, 610), 0.50), ((0.012, 0.006, 0.206, 0.172), (742, 978), 0.68), ((0.135, 0.434, 0.383, 0.636), (742, 1219), 0.40)]

HEAD = 4600  # triangles of a head


class Writer(glb.Writer):
    lean = True  # what lies between 0 and 1 is written in two bytes
    twice = ()  # meshes that stand there a second time as <name>_low: under a hat the shader cuts them

    def share(self, a):
        k = self.accessor(np.round(a * 65535).astype("<u2"), f"VEC{a.shape[1]}", 34962)
        self.accessors[k]["normalized"] = True
        return k

    def way(self, a):
        """A direction in six bytes (and two to spare)."""
        if not self.lean:
            return self.accessor(a.astype("<f4"), f"VEC{a.shape[1]}", 34962)
        b = np.zeros((len(a), 4), "<i2")
        b[:, :a.shape[1]] = np.round(np.clip(a, -1, 1) * 32767)
        self.accessors.append({"bufferView": self.view(b.tobytes(), 34962), "componentType": 5122, "normalized": True, "count": len(a), "type": f"VEC{a.shape[1]}"})
        self.views[-1]["byteStride"] = 8
        return len(self.accessors) - 1

    def save(self, path, nodes, *rest):
        for name in self.twice:
            k = next(i for i, n in enumerate(nodes) if n.get("name") == name)
            next(n for n in nodes if k in n.get("children", []))["children"].append(len(nodes))
            nodes.append({**nodes[k], "name": name + "_low"})
        super().save(path, nodes, *rest)

    def mesh(self, name, surfaces):
        if name == "Sword":
            return super().mesh(name, surfaces)
        prims = []
        for s in surfaces:
            two = lambda a, b: self.accessor(np.stack([a, b], 1).astype("<f4"), "VEC2", 34962)
            share = lambda a, kind: self.share(a) if self.lean and a.min() >= 0 and a.max() <= 1 else self.accessor(a.astype("<f4"), kind, 34962)
            a = {"POSITION": self.accessor(s["v"].astype("<f4"), "VEC3", 34962, True), "NORMAL": self.way(s["n"]),
                 "TANGENT": self.way(s["t"]), "TEXCOORD_0": share(s["uv"], "VEC2"),
                 "JOINTS_0": self.accessor(s["j"].astype("u1"), "VEC4", 34962), "WEIGHTS_0": share(s["w"], "VEC4"),
                 "TEXCOORD_1": two(s["along"], s["dist"]), "TEXCOORD_2": two(s["rest"][:, 0], s["rest"][:, 1]), "TEXCOORD_3": two(s["rest"][:, 2], s["light"])}
            if s["held"] is not None:
                h, d, o = s["held"], s["down"], s["fold"]
                a |= {"TEXCOORD_4": two(h[:, 0], h[:, 1]), "TEXCOORD_5": two(h[:, 2], o[:, 0]), "TEXCOORD_6": two(d[:, 0], d[:, 1]), "TEXCOORD_7": two(d[:, 2], o[:, 1])}
            idx = s["tris"].ravel().astype("<u2" if len(s["v"]) < 65535 else "<u4")
            prims.append({"attributes": a, "indices": self.accessor(idx, "SCALAR", 34963), "material": s["mat"]})
            if s["faces"]:
                prims[-1]["targets"] = [{"POSITION": self.accessor(v.astype("<f4"), "VEC3", 34962, True), "NORMAL": self.accessor(n.astype("<f4"), "VEC3", 34962)} for v, n in s["faces"]]
        self.meshes.append({"name": name, "primitives": prims})
        if surfaces[0]["faces"]:
            self.meshes[-1] |= {"weights": [0.0] * len(surfaces[0]["faces"]), "extras": {"targetNames": surfaces[0].get("shapes") or list(folk_face.WAYS)}}
        return len(self.meshes) - 1


def tangents(v, n, uv, tris):
    """Along u, as a normal map wants it, and whether the picture is mirrored."""
    e1, e2 = v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]]
    d1, d2 = uv[tris[:, 1]] - uv[tris[:, 0]], uv[tris[:, 2]] - uv[tris[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]
    f = np.sign(det)[:, None]
    tu, tv = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * f, (e2 * d1[:, :1] - e1 * d2[:, :1]) * f
    t, b = np.zeros_like(v), np.zeros_like(v)
    for k in range(3):
        np.add.at(t, tris[:, k], tu)
        np.add.at(b, tris[:, k], tv)
    t = t - n * (t * n).sum(1, keepdims=True)
    lost = np.linalg.norm(t, axis=1) < 1e-12
    t[lost] = np.cross(n[lost], [0.31, 0.2, 0.93])
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
    side = np.where((np.cross(n, t) * b).sum(1) < 0, -1.0, 1.0)
    return t, side


def strands(p, t):
    """The third way of a card of hair always runs from root to tip, however its strip of the sheet is turned. p: verts, normals, uvs, tris."""
    a, b, c = p.tris.T
    e, f, d, g = p.verts[b] - p.verts[a], p.verts[c] - p.verts[a], p.uvs[b] - p.uvs[a], p.uvs[c] - p.uvs[a]
    down = (f * d[:, :1] - e * g[:, :1]) * np.sign(d[:, :1] * g[:, 1:] - g[:, :1] * d[:, 1:])
    way = np.zeros_like(p.verts)
    for k in (a, b, c):
        np.add.at(way, k, down)
    return np.where((np.cross(p.normals, t) * way).sum(1) < 0, -1.0, 1.0)


def octa(n):
    p = n / np.abs(n).sum(1, keepdims=True)
    low = p[:, 2] < 0
    q = p[:, :2].copy()
    q[low] = (1 - np.abs(p[low][:, [1, 0]])) * np.where(p[low][:, :2] >= 0, 1, -1)
    return q


def write(name, frame, rig, got, light, bow=None):
    """`bow`: folk_face.Slender, by which the neck of the finished figure, and with it all that lies there, is bent."""
    path = os.path.join(bh.CHARS, name + ".glb")
    w = Writer()
    w.twice = folk_hair.NAMES
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    mats = {}

    def surface(n, k):
        p, kind = got[n][k]
        own = getattr(p, "own", None)  # what folk_face.py has made stands in her own metres already
        if kind == "Skin" and own is None:
            p = paint.Painter.tuck(p)
        if kind not in mats:
            mats[kind] = w.material(kind, double=True)
        v, nor = (own.v, own.n) if own else frame.back(p.verts, p.normals)
        was = v
        if bow:
            v, nor = bow(v), bow.turned(v, nor)
        uv = p.uvs if own else np.stack([p.uvs[:, 0], 1 - p.uvs[:, 1]], 1)
        t, side = tangents(v, nor, uv, p.tris)
        bent = getattr(own, "bent", None)  # hair as folk_hair.py lays it
        if bent is not None:
            t = own.tangents
            side = strands(types.SimpleNamespace(verts=v, normals=nor, uvs=uv, tris=p.tris), t)
        j, x = paint.four(p.weights)
        s = {"v": (to_mesh[:3, :3] @ v.T).T + to_mesh[:3, 3], "n": (turn @ nor.T).T, "t": np.concatenate([(turn @ t.T).T, side[:, None]], 1), "uv": uv, "j": j, "w": x,
             "tris": p.tris, "mat": mats[kind], "rest": p.verts if bent is None else np.stack([bent[:, 0], bent[:, 1], p.verts[:, 1]], 1), "held": None, "faces": []}
        loose = n.startswith(("Afro", "Curl", "Waves"))
        s["light"] = 1.0 if own and own.light is not None else light[(n, k)] * (p.dist if loose else 1)
        s["along"] = p.along if loose or not kind.startswith("Hair") else np.ones(len(v))
        s["dist"] = np.ones(len(v)) if kind == "Skin" else p.dist
        if own:
            s["along"], s["dist"] = own.uv2.T
            s["light"] = s["light"] if own.light is None else own.light
            if own.lids is not None:
                s["light"] = np.where(own.lids, 1.0, s["light"])
            s["faces"] = [((to_mesh[:3, :3] @ go.T).T, (turn @ twist.T).T) for go, twist in (own.ways if not bow else [(bow(was + go) - v, twist) for go, twist in own.ways])]
        if np.abs(p.hang).max() > 0:
            held = frame.back(p.verts - p.hang, p.normals)[0]
            down = v - (bow(held) if bow else held)
            down[np.abs(p.hang).sum(1) == 0] = 0
            b = np.cross(nor, t) * side[:, None]
            s |= {"held": np.stack([(down * nor).sum(1), (down * t).sum(1), (down * b).sum(1)], 1), "down": down, "fold": octa(nor)}
        return s

    if "Eyes" in got:
        w.mesh("Face", [surface(n, 0) for n in ("Eyes", "Lashes")])  # brows are painted
    for n in got:
        if n not in folk.FACE and got[n]:
            w.mesh(n, [surface(n, k) for k in range(len(got[n]))])
    if "Eyes" in got:
        bh.save(w, rig, path, ("Shoot",))
    else:
        patch(path, w)


def patch(path, w):
    """Puts the meshes of `w` into a finished glb in place of those of the same names."""
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    j, old = json.loads(b[20:20 + n]), b[28 + n:]
    material = {m["name"]: k for k, m in enumerate(j["materials"])}
    there = {m["name"]: m for m in j["meshes"]}
    for a in w.accessors:
        a["bufferView"] += len(j["bufferViews"])
    at, first = len(j["accessors"]), len(j["bufferViews"])
    blobs = [old[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in j["bufferViews"]]
    blobs += [bytes(w.bin[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]]) for v in w.views]
    j["accessors"] += w.accessors
    j["bufferViews"] += w.views
    for m in w.meshes:
        there[m["name"]]["primitives"] = [{**p, "attributes": {k: a + at for k, a in p["attributes"].items()}, "indices": p["indices"] + at, "material": material[w.materials[p["material"]]["name"]]} for p in m["primitives"]]
    # what nothing asks for any more goes
    used = {i for m in j["meshes"] for p in m["primitives"] for i in (*p["attributes"].values(), p["indices"], *(k for t in p.get("targets", []) for k in t.values()))}
    used |= {s[k] for c in j["animations"] for s in c["samplers"] for k in ("input", "output")} | {s["inverseBindMatrices"] for s in j["skins"]}
    to = {a: k for k, a in enumerate(sorted(used))}
    for m in j["meshes"]:
        for p in m["primitives"]:
            p["attributes"], p["indices"] = {k: to[a] for k, a in p["attributes"].items()}, to[p["indices"]]
            p.update({"targets": [{k: to[a] for k, a in t.items()} for t in p["targets"]]} if "targets" in p else {})
    for c in j["animations"]:
        for s in c["samplers"]:
            s["input"], s["output"] = to[s["input"]], to[s["output"]]
    for s in j["skins"]:
        s["inverseBindMatrices"] = to[s["inverseBindMatrices"]]
    j["accessors"] = [j["accessors"][a] for a in sorted(used)]
    seen = {v: k for k, v in enumerate(sorted({a["bufferView"] for a in j["accessors"]}))}
    out, views = bytearray(), []
    for v in seen:
        out += bytes(-len(out) % 4)
        views.append({**j["bufferViews"][v], "byteOffset": len(out)})
        out += blobs[v]
    out += bytes(-len(out) % 4)
    for a in j["accessors"]:
        a["bufferView"] = seen[a["bufferView"]]
    j["bufferViews"], j["buffers"] = views, [{"byteLength": len(out)}]
    text = json.dumps(j, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(text) + len(out), len(text), 0x4E4F534A) + text + struct.pack("<II", len(out), 0x004E4942) + bytes(out))


def build(store, base, model, name):
    t0 = time.time()
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    spec = BOOK["bodies"][name]
    body, own, frame, cloth, form = women.figure(base, rig.bones, spec, model)
    bones = list(rig.bones)
    if "--hair" in sys.argv:  # only the hair again, on a body that is there
        got = {}
        head = folk_face.head_of(form, frame, body, bones)
        folk_face.comb_all(got, head, bones, frame)
        rig.wear(own)
        write(name, frame, rig, got, {}, folk_face.Slender(head))
        print(f"{name}: { {n: len(c[0][0].tris) for n, c in got.items()} }; {time.time() - t0:.0f} s", flush=True)
        return
    got, _bare = women.chest(base, rig.bones, body, cloth, form, spec["brows"])
    head = folk_face.wear(got, form, body, bones, frame, paint.Painter.tuck(women.skin(form, None)), HEAD)
    # over her own hair, pinned up
    hair = got["Bun"][0][0].verts
    hair = np.concatenate([hair[hair[:, 1] > body.joints["Head"][1] - 0.03], got["Skin"][0][0].verts[got["Skin"][0][0].weights[:, bones.index("Head")] > 0.9]])
    dressed = np.concatenate([got[n][0][0].verts for n in ("Top_round", "Sleeve_long")])
    brow = body.joints["Head"][1] + 0.128
    got["Veil"] = [(extras.veil(form, hair, brow, dressed), "Linen")]
    got["Circlet"] = [(extras.circlet(form, hair, brow), "Gold")]
    rig.wear(own)
    write(name, frame, rig, got, women.shades({n: c for n, c in got.items() if n not in folk_hair.NAMES}), folk_face.Slender(head))
    tris = {n: sum(len(p.tris) for p, _ in c) for n, c in got.items()}
    print(f"{name}: {tris}; waist {form.waist:.2f} bust {form.bust:.2f}; {os.path.getsize(os.path.join(bh.CHARS, name + '.glb')) / 1e6:.1f} MB; {time.time() - t0:.0f} s", flush=True)
    print(f"  head {head.tall:.3f}, its skull {head.off:.1f} mm from the old one", flush=True)


def said(flag, default=None):
    if flag not in sys.argv:
        return None
    k = sys.argv.index(flag) + 1
    return [n for n in sys.argv[k].split(",") if n] if k < len(sys.argv) and not sys.argv[k].startswith("--") else default


def main():
    import women_sheets as sheets
    if "--pack" in sys.argv:
        return sheets.pack()
    names = [n if n.startswith("folk_") else "folk_w_" + n for n in said("--only") or BOOK["bodies"]] if not {"--sheets", "--credit"} & set(sys.argv) else []
    jobs = int((said("--jobs") or ["1"])[0])
    store = mh.Store(os.path.join(bh.ROOT, ".cache", "dl"))
    if jobs > 1 and len(names) > 1:
        left, running = list(names), []
        while left or running:
            while left and len(running) < jobs:
                running.append(subprocess.Popen([sys.executable, "-I", os.path.abspath(__file__), "--only", left.pop(0), "--no-sheets", "--no-credit", *(["--hair"] if "--hair" in sys.argv else [])]))
            time.sleep(1)
            if any(p.poll() not in (None, 0) for p in running):
                sys.exit("a body failed")
            running = [p for p in running if p.poll() is None]
        base = mh.Base(store)
    else:
        base = mh.Base(store)
        model = bh.Body(base, bh.RECIPES["wanderer"])
        for name in names:
            build(store, base, model, name)
    if not {"--no-sheets", "--credit"} & set(sys.argv):
        sheets.draw(store, base, said("--sheets"))
    if "--no-credit" not in sys.argv:
        sheets.credit(store, base)


if __name__ == "__main__":
    main()
