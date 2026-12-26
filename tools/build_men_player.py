"""Gives the player's body (wanderer.glb of tools/build_humans.py) the head, beard, hair and hands of the men (W30). Everything else in
the file stays as it is, to the byte: skeleton, clips, clothes, hidden armour, the names of all nodes.

    python -I tools/build_men_player.py        after tools/build_humans.py --only wanderer, if that is ever run again
"""
import copy
import json
import os
import struct
import sys
from types import SimpleNamespace as Bag

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_men as men  # noqa: E402
from build_men import bh, bw, geom, hs, men_face, men_hair, men_skin, mh, np, rigs  # noqa: E402,F401

import paint  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402

PATH = os.path.join(bh.CHARS, "wanderer.glb")
HEAD = ("Skin", "Hair", "Brows", "Lashes", "Beard", "Eyes")
BARE = ("Fit_hair", "Fit_hood")  # what bare_head.gd shows while his hood is down: hidden like the armour, new nodes


class Upright:
    """The player already has the heights the clothes were cut for."""

    @staticmethod
    def bend(v):
        return v

    @staticmethod
    def back(v, n):
        return v, n


def read(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    return json.loads(b[20:20 + n]), b[28 + n:]


class Patch(men.Writer):
    """Carries over an old file without some of its meshes and what only they used."""

    def __init__(self, j, blob, drop):
        super().__init__()
        self.old, self.blob = copy.deepcopy(j), blob
        keep = [m for m in self.old["meshes"] if m["name"] not in drop]
        self.at = {}
        new, imgs = {}, {}
        for k in sorted({p["material"] for m in keep for p in m["primitives"]}):
            mat = self.old["materials"][k]
            slots = [mat[s] for s in ("normalTexture", "occlusionTexture") if s in mat] + [mat["pbrMetallicRoughness"][s] for s in ("baseColorTexture", "metallicRoughnessTexture") if s in mat["pbrMetallicRoughness"]]
            for s in slots:
                if s["index"] not in imgs:
                    im = self.old["images"][self.old["textures"][s["index"]]["source"]]
                    self.images.append(im | {"bufferView": self.carry(im["bufferView"])})
                    self.textures.append({"source": len(self.images) - 1, "sampler": 0})
                    imgs[s["index"]] = len(self.textures) - 1
                s["index"] = imgs[s["index"]]
            new[k] = len(self.materials)
            self.materials.append(mat)
        for m in keep:
            for p in m["primitives"]:
                p["material"], p["indices"] = new[p["material"]], self.number(p["indices"])
                p["attributes"] = {n: self.number(a) for n, a in p["attributes"].items()}
        self.meshes = keep
        self.skins = [s | {"inverseBindMatrices": self.number(s["inverseBindMatrices"])} for s in self.old["skins"]]
        self.clips = [a | {"samplers": [s | {"input": self.number(s["input"]), "output": self.number(s["output"])} for s in a["samplers"]]} for a in self.old["animations"]]

    def carry(self, k):
        v = self.old["bufferViews"][k]
        o = v.get("byteOffset", 0)
        return self.view(self.blob[o:o + v["byteLength"]], v.get("target"))

    def number(self, k):
        if k not in self.at:
            a = self.old["accessors"][k]
            self.accessors.append(a | {"bufferView": self.carry(a["bufferView"])})
            self.at[k] = len(self.accessors) - 1
        return self.at[k]


def folded(old, w, sheet=((0.76, 0.94), (0.055, 0.145))):
    """The hood thrown back: a roll of its cloth round the neck, thick and hanging behind. `sheet`: a whole piece of its picture."""
    a, f = np.linspace(-np.pi, np.pi, 57), np.linspace(0, 2 * np.pi, 19)
    b = np.arccos(0.985 * np.cos(a))[:, None]  # without a crease in the middle
    line = lambda *y: np.interp(b, [0, 0.8, 1.57, 2.36, np.pi], y)
    thick, high = line(0.014, 0.018, 0.024, 0.032, 0.036), line(1.578, 1.592, 1.612, 1.624, 1.624)
    away = line(0.054, 0.070, 0.077, 0.082, 0.082) + thick * 0.55
    hang = 0.035 * men_face.ease(1.3, 2.5, b) + 0.050 * np.exp(-((b - np.pi) / 0.42) ** 2)
    roll = 1 + 0.24 * np.sin(3 * f + 1.6 * np.sin(2 * a)[:, None] + 0.8) * men_face.ease(0.1, 1.2, b) + 0.10 * np.sin(5 * a[:, None] + 2 * f) + 0.05 * np.sin(11 * a[:, None] - f)
    low = men_face.ease(0.2, -1.0, np.sin(f))[None] * hang
    r = away + thick * roll * np.cos(f) + 0.55 * low
    p = np.stack([r * np.sin(a)[:, None], high + thick * roll * np.sin(f) - low, 0.045 + r * np.cos(a)[:, None]], -1)
    i = np.arange(a.size * f.size).reshape(a.size, f.size)
    q = [x.ravel() for x in (i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:])]
    tris = np.concatenate([np.stack([q[0], q[2], q[1]], 1), np.stack([q[1], q[2], q[3]], 1)])
    v = p.reshape(-1, 3)
    n = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
    if (n * (v - np.repeat(p.mean(1), f.size, 0))[tris[:, 0]]).sum() < 0:
        tris = tris[:, ::-1]
    (u0, u1), (v0, v1) = sheet
    uv = np.stack(np.broadcast_arrays(u0 + (u1 - u0) * (np.abs(a)[:, None] / np.pi), v0 + (v1 - v0) * (1 - np.abs(f / np.pi - 1))[None]), -1).reshape(-1, 2)
    d, k = cKDTree(old).query(v - [0, 0.02, 0], k=6)
    k = (w[k] * (1 / (d + 0.01))[..., None]).sum(1)
    k /= k.sum(1, keepdims=True)
    return Bag(v=v, n=geom.smooth_normals(v, tris), uv=uv, tris=tris, w=k, uv2=np.tile([1.0, 0.0], (len(v), 1)), kind="Robe", light=0.86 + 0.14 * np.clip(np.tile(np.sin(f) + 0.5, a.size), 0, 1))


def make():
    base = men.BASE = mh.Base(mh.Store(os.path.join(bh.ROOT, ".cache", "dl")))
    body = bh.Body(base, bh.RECIPES["wanderer"])
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    rig.wear(body.joints)
    bones = list(rig.bones)
    body.weights = rigs.spread(base, rig.bones, body.joints, base.weights, body.verts[:, 1])
    spec = men_face.BOOK["player"]
    skin = men.whole_skin(body, bones)
    eye = body.fits["Eyes"]
    face = men_face.Face({"v": body.verts[:men.N], "w": body.weights[:men.N], "tris": mh.fan(base.body)[0], "bones": bones, "eye": eye[eye[:, 0] > 0].mean(0)}, spec)
    e, l = face.eyes(), face.lashes()
    h = men_hair.Head(face)
    one = lambda s, kind, light: Bag(v=s.verts, n=s.normals, uv=s.uvs, tris=s.tris, w=men.on_head(face, s.verts, bones), uv2=np.zeros((len(s.verts), 2)), kind=kind, light=light)
    lashes = one(l, "Lashes", np.ones(len(l.verts)))
    lashes.ways = men.still(l.verts, l.shut)
    eyes = one(e, "Eyes", e.light)
    eyes.ways = men.still(e.verts, men.drawn_in(e.verts))
    # his brows are painted on the skin now; the node stays, for whoever asks for it by name
    brows = copy.copy(lashes)
    brows.v = face.origin + np.array([0, 0.05, -0.08]) + (lashes.v - lashes.v.mean(0)) * 0.05
    brows.tris, brows.ways = lashes.tris[:4], []
    got = {"Skin": [men.head(face, hs.plan_of(face.m, face.part), spec["few"]), men.remainder(face, skin, Upright, 1200)], "Eyes": [eyes], "Lashes": [lashes], "Brows": [brows],
           "Hair": [men.grown(face, men_hair.haircut(h, spec["hair"]), bones, "Man_hair")], "Beard": [men.grown(face, men_hair.whiskers(h, spec["beard"]), bones, "Man_beard", True)],
           "Fit_hair": [men.grown(face, men_hair.haircut(h, men_face.BOOK["cuts"]["Short"]), bones, "Man_hair")], "Fit_hood": [folded(body.verts[:men.N], body.weights[:men.N])]}
    return rig, bones, got


def main():
    hs.SIZE["head"] = men_skin.SIZE
    j, blob = read(PATH)
    rig, bones, got = make()
    names = [j["nodes"][k]["name"] for k in j["skins"][0]["joints"]]
    assert [n.replace("_", ".") for n in names] == [n.replace("_", ".") for n in bones], "the same bones in the same order"
    solid = Bag(verts=np.concatenate([p.v for p in got["Skin"]]), normals=np.concatenate([p.n for p in got["Skin"]]),
                tris=np.concatenate([got["Skin"][0].tris, got["Skin"][1].tris + len(got["Skin"][0].v)]))
    light = paint.shade({"Skin": solid}, [solid])["Skin"]
    first = len(got["Skin"][0].v)
    got["Skin"][0].light, got["Skin"][1].light = np.where(got["Skin"][0].lids, 1.0, light[:first]), light[first:]
    w = Patch(j, blob, HEAD + BARE)
    men.meshes(w, rig, Upright, got)
    at = {m["name"]: k for k, m in enumerate(w.meshes)}
    nodes = w.old["nodes"]
    for n in nodes:
        if "mesh" in n:
            n["mesh"] = at[j["meshes"][n["mesh"]]["name"]]
    here = [n.get("name") for n in nodes]
    for name in [b for b in BARE if b not in here]:
        next(n for n in nodes if here.index("Hood") in n.get("children", []))["children"].append(len(nodes))
        nodes.append(nodes[here.index("Hood")] | {"name": name, "mesh": at[name]})
    w.save(PATH, nodes, j["scenes"][0]["nodes"], w.skins, w.clips)
    count = {m["name"]: sum(w.accessors[p["indices"]]["count"] // 3 for p in m["primitives"]) for m in w.meshes}
    print(sum(c for n, c in count.items() if not n.startswith("Fit_") and n != "Sword"), "triangles", {n: count[n] for n in HEAD + BARE}, f"{os.path.getsize(PATH) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
