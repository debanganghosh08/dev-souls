"""Rounds the flat-sided CC0 beasts off and gives them a coat: assets/models/animals/<name>.glb -> <name>_coat.glb.

Skeleton, nodes and clips stay as they came. The body is welded, subdivided by Loop's rule (with its bone weights), and
drawn back out so the smooth form keeps the size of the faceted one. Each vertex then carries what coat.gdshader needs:
COLOR its coat colour (sRGB), CUSTOM0 its resting place in metres, CUSTOM1.xyz which way its hair lies at rest and .w how
long that hair is, TANGENT the same direction to be carried along by the bones.

    PYTHONPATH= python tools/build_beasts.py [name ...]
"""
import json
import struct
import sys
from pathlib import Path

import numpy as np

HOME = Path(__file__).resolve().parent.parent / "assets/models/animals"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)]) / 255.0


# materials: name in the source -> (surface in the result, colour). `back` is laid over what faces up, `under` over what
# faces down, `leg` over the lower legs, `muzzle` over the front of the head. `eyes` gives a blind toy a pair: how far
# along the head from the back, and their radius in metres. `skin` is the colour of a bare wing. size: metres per unit of the posed glb.
BEASTS = {
    "deer": {"levels": 2, "size": 0.33, "hair": 0.012, "head": 0.84, "slim": 0.86,
             "mats": {"Main": ("Coat", "#65503a"), "Main_Light": ("Coat", "#978671"), "Main_Dark": ("Coat", "#3d2b1d"), "Hooves": ("Horn", "#3a3027"),
                      "Eye_Lighter": ("Coat", "#4e3d2c"), "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806")},
             "back": "#40332a", "under": "#a39a88", "leg": "#45382b", "muzzle": "#33261c"},
    "wolf": {"levels": 2, "size": 0.36, "hair": 0.03, "head": 0.92, "slim": 0.95,
             "mats": {"Main": ("Coat", "#443e36"), "Main_Light": ("Coat", "#6b6153"), "Eyes_Black": ("Eye", "#1d1306"), "Nose": ("Horn", "#0e0d0d")},
             "back": "#25231f", "under": "#776d5e", "leg": "#574d3f", "muzzle": "#5d5548"},
    "rat": {"levels": 1, "size": 0.17, "hair": 0.012, "head": 1.0, "slim": 1.0,
            "mats": {"Grey": ("Coat", "#403830"), "Pink": ("Horn", "#63473d"), "Bead": ("Eye", "#070605")},
            "eyes": (0.5, 0.0105),
            "back": "#221d19", "under": "#5d5144", "leg": "#40372e", "muzzle": "#362e27"},
    "spider": {"levels": 1, "size": 0.4, "hair": 0.014, "head": 1.0, "slim": 1.0,
               "mats": {"Material": ("Coat", "#2c2620"), "Material.001": ("Horn", "#120d0b")},
               "back": "#17130f", "under": "#3b3226", "leg": "#211b15", "muzzle": "#1c1712"},
    "bat": {"levels": 2, "size": 0.24, "hair": 0.016, "head": 0.86, "slim": 0.9,
            "mats": {"Main": ("Coat", "#3a2e25"), "Belly": ("Coat", "#5c4a3a"), "Black": ("Coat", "#1c1613"), "Nose": ("Horn", "#2a1d19"), "Bead": ("Eye", "#070605")},
            "eyes": (0.3, 0.014), "skin": "#2b1f1a",
            "back": "#231b16", "under": "#5d4c3d", "leg": "#2a201a", "muzzle": "#241b16"},
    # --- W23: the beasts of field, fold and wood, made of the three above that share one set of bones and clips.
    # from: the glb it is made of. drop: materials left out. shape/puff/marks/locks/extras: see reshape, puff, marks, build.
    "cow": {"from": "bull", "levels": 2, "size": 0.25, "hair": 0.05, "head": 1.0, "slim": 1.0, "drop": ["Horns"],
            "mats": {"Main": ("Coat", "#8a4a22"), "Main_Light": ("Coat", "#a8683a"), "Muzzle": ("Coat", "#5a3a30"), "Hooves": ("Horn", "#2e2620"),
                     "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806"), "HornX": ("Horn", "#e0cc9c")},
            "back": "#6e3618", "under": "#9a5a30", "leg": "#7a4220", "muzzle": "#4a2e26",
            "puff": {"body": 0.03, "neck": 0.035, "thigh": 0.02, "head": 0.012},
            "locks": {"body": 1.0, "leg": 0.45, "head": 0.5, "brow": 0.9, "neck": 1.2, "tail": 1.3, "belly": 1.3},
            "extras": [{"surf": "HornX", "at": [0.05, 0.085, -0.045], "path": [[0.11, 0.03, 0.0], [0.25, 0.05, 0.03], [0.36, 0.17, 0.06], [0.39, 0.29, 0.06]], "r": 0.033, "tip": 0.005, "fade": 0.5}]},
    "sheep": {"from": "bull", "levels": 2, "size": 0.185, "hair": 0.03, "head": 0.95, "slim": 0.9, "drop": ["Horns"],
              "mats": {"Main": ("Coat", "#cfc6b2"), "Main_Light": ("Coat", "#d6ceba"), "Muzzle": ("Coat", "#2a2420"), "Hooves": ("Horn", "#1d1916"),
                       "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806")},
              "back": "#c9bfa9", "under": "#b5aa94", "leg": "#2a2420", "muzzle": "#1f1b18",
              "shape": {"tail": 0.3}, "puff": {"body": 0.05, "neck": 0.045, "thigh": 0.035, "head": 0.004},
              "marks": {"face": "#2a2420"}, "locks": {"body": 1.0, "leg": 0.1, "head": 0.1, "neck": 1.0, "tail": 0.8, "thigh": 0.8}},
    "boar": {"from": "bull", "levels": 2, "size": 0.2, "hair": 0.028, "head": 1.12, "slim": 0.95, "drop": ["Horns"],
             "mats": {"Main": ("Coat", "#3a3028"), "Main_Light": ("Coat", "#4a3e33"), "Muzzle": ("Coat", "#2a2320"), "Hooves": ("Horn", "#141110"),
                      "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806"), "Tusk": ("Horn", "#e0d8c4")},
             "back": "#1f1a16", "under": "#4a3e33", "leg": "#1c1815", "muzzle": "#2a2320",
             "shape": {"body": [0.92, 1.22], "muzzle": 1.7, "muzzle_from": 0.3, "jowl": 0.88, "neck": 1.25, "tail": 0.35}, "puff": {"body": 0.012, "neck": 0.05},
             "locks": {"body": 1.0, "leg": 0.3, "head": 0.45, "neck": 2.0, "tail": 0.6},
             "extras": [{"surf": "Tusk", "at": [0.04, -0.06, 0.2], "path": [[0.014, 0.025, 0.012], [0.02, 0.06, 0.004]], "r": 0.012, "tip": 0.002}]},
    "stag": {"from": "deer", "levels": 2, "size": 0.42, "hair": 0.016, "head": 0.86, "slim": 0.9,
             "mats": {"Main": ("Coat", "#6b4a30"), "Main_Light": ("Coat", "#978671"), "Main_Dark": ("Coat", "#3d2b1d"), "Hooves": ("Horn", "#3a3027"),
                      "Eye_Lighter": ("Coat", "#4e3d2c"), "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806"), "Antler": ("Horn", "#8d7a5c")},
             "back": "#40332a", "under": "#a39a88", "leg": "#45382b", "muzzle": "#33261c",
             "shape": {"neck": 1.22}, "puff": {"neck": 0.02}, "locks": {"neck": 2.6},
             "extras": [{"surf": "Antler", "at": [0.05, 0.1, -0.04], "path": [[0.07, 0.14, -0.06], [0.2, 0.3, -0.16], [0.24, 0.5, -0.12], [0.2, 0.66, 0.0]], "r": 0.022, "tip": 0.005, "fade": 1.25},
                        {"surf": "Antler", "at": [0.07, 0.15, -0.05], "path": [[0.03, 0.05, 0.1], [0.05, 0.14, 0.17]], "r": 0.014, "tip": 0.003, "fade": 1.3},
                        {"surf": "Antler", "at": [0.2, 0.38, -0.17], "path": [[0.06, 0.06, 0.1], [0.1, 0.17, 0.14]], "r": 0.013, "tip": 0.003, "fade": 1.3},
                        {"surf": "Antler", "at": [0.25, 0.56, -0.13], "path": [[0.07, 0.08, -0.04], [0.11, 0.18, -0.05]], "r": 0.012, "tip": 0.003, "fade": 1.3}]},
    "goat": {"from": "deer", "levels": 2, "size": 0.26, "hair": 0.04, "head": 0.9, "slim": 1.15,
             "mats": {"Main": ("Coat", "#d4d0c4"), "Main_Light": ("Coat", "#dcd8cc"), "Main_Dark": ("Coat", "#c2bdb0"), "Hooves": ("Horn", "#1d1a18"),
                      "Eye_Lighter": ("Coat", "#b0a898"), "Eye_Black": ("Eye", "#0c0806"), "Eye_White": ("Eye", "#0c0806"), "HornX": ("Horn", "#26221f"), "Beard": ("Coat", "#d4d0c4")},
             "back": "#cfcabd", "under": "#bcb6a8", "leg": "#c4bfb2", "muzzle": "#a09488",
             "shape": {"neck": 1.3, "ear": 0.8}, "puff": {"body": 0.03, "neck": 0.035, "thigh": 0.03},
             "locks": {"body": 1.0, "leg": 0.4, "head": 0.3, "neck": 1.2, "tail": 1.0, "belly": 1.4},
             "extras": [{"surf": "HornX", "at": [0.028, 0.085, -0.03], "path": [[0.006, 0.08, -0.03], [0.014, 0.14, -0.09]], "r": 0.014, "tip": 0.003},
                        {"surf": "Beard", "pair": False, "at": [0.0, -0.075, 0.05], "path": [[0.0, -0.05, -0.005], [0.0, -0.1, -0.015]], "r": 0.018, "tip": 0.004, "hair": 0.035, "comb": [0, -1.0, 0]}]},
    "fox": {"from": "wolf", "levels": 2, "size": 0.2, "hair": 0.022, "head": 0.9, "slim": 0.82,
            "mats": {"Main": ("Coat", "#a4541f"), "Main_Light": ("Coat", "#c98c5a"), "Eyes_Black": ("Eye", "#1d1306"), "Nose": ("Horn", "#0e0d0d")},
            "back": "#8a3f14", "under": "#d9d0c0", "leg": "#2a1e18", "muzzle": "#c9a078",
            "shape": {"ear": 1.3, "neck": 0.9}, "marks": {"tip": "#e8e2d6", "bib": "#ddd6c8"},
            "locks": {"body": 1.0, "leg": 0.3, "head": 0.35, "neck": 1.3, "tail": 2.6}},
    "dog": {"from": "wolf", "levels": 2, "size": 0.27, "hair": 0.014, "head": 0.95, "slim": 0.95,
            "mats": {"Main": ("Coat", "#a08256"), "Main_Light": ("Coat", "#b89c70"), "Eyes_Black": ("Eye", "#1d1306"), "Nose": ("Horn", "#0e0d0d")},
            "back": "#7d6240", "under": "#c9b594", "leg": "#a88c62", "muzzle": "#3a2e24",
            "shape": {"ear": 0.8}},
    "bear": {"from": "wolf", "levels": 2, "size": 0.58, "hair": 0.05, "head": 1.0, "slim": 1.45,
             "mats": {"Main": ("Coat", "#3d2a1c"), "Main_Light": ("Coat", "#4a3524"), "Eyes_Black": ("Eye", "#1d1306"), "Nose": ("Horn", "#0e0d0d")},
             "back": "#2a1c12", "under": "#3a2a1e", "leg": "#20160f", "muzzle": "#6a5038",
             "shape": {"body": [1.2, 1.15], "neck": 1.4, "ear": 0.45, "tail": 0.15, "muzzle": 0.92, "jowl": 1.2},
             "puff": {"body": 0.06, "neck": 0.07, "thigh": 0.06, "head": 0.03, "leg": 0.03},
             "locks": {"body": 1.0, "leg": 0.55, "head": 0.4, "neck": 1.3, "tail": 0.5}},
}
ORDER = ["Coat", "Horn", "Eye"]
KINDS = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}
WIDE = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


class Glb:
    def __init__(self, path):
        raw = path.read_bytes()
        size = struct.unpack("<I", raw[12:16])[0]
        self.j = json.loads(raw[20:20 + size])
        self.bin = bytearray(raw[28 + size:])

    def read(self, i):
        a = self.j["accessors"][i]
        v = self.j["bufferViews"][a["bufferView"]]
        kind, n = np.dtype(KINDS[a["componentType"]]), WIDE[a["type"]]
        start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        step = v.get("byteStride", kind.itemsize * n)
        rows = np.frombuffer(bytes(self.bin[start:start + step * (a["count"] - 1) + kind.itemsize * n]), "u1")
        at = np.arange(a["count"])[:, None] * step + np.arange(kind.itemsize * n)
        out = rows[at].copy().view(kind).reshape(a["count"], n)
        if a.get("normalized"):
            out = out / float(np.iinfo(kind).max)
        return out

    def add(self, a, kind, target, bounds=False):
        while len(self.bin) % 4:
            self.bin.append(0)
        code = {v: k for k, v in KINDS.items()}[a.dtype.str if a.dtype.itemsize > 1 else a.dtype.str[1:]]
        self.j["bufferViews"].append({"buffer": 0, "byteOffset": len(self.bin), "byteLength": a.nbytes, "target": target})
        self.bin += a.tobytes()
        out = {"bufferView": len(self.j["bufferViews"]) - 1, "componentType": code, "count": len(a), "type": kind}
        if bounds:
            out["min"], out["max"] = a.min(0).tolist(), a.max(0).tolist()
        self.j["accessors"].append(out)
        return len(self.j["accessors"]) - 1

    def globals(self):
        def local(n):
            x, y, z, w = n.get("rotation", [0, 0, 0, 1])
            r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
            m = np.eye(4)
            m[:3, :3] = r * np.array(n.get("scale", [1, 1, 1]))
            m[:3, 3] = n.get("translation", [0, 0, 0])
            return np.array(n["matrix"]).reshape(4, 4).T if "matrix" in n else m

        out, parent = {}, {}
        nodes = self.j["nodes"]

        def walk(i, m):
            out[i] = m @ local(nodes[i])
            for c in nodes[i].get("children", []):
                parent[c] = i
                walk(c, out[i])

        for i in self.j["scenes"][self.j.get("scene", 0)]["nodes"]:
            walk(i, np.eye(4))
        return out, parent

    def save(self, path):
        while len(self.bin) % 4:
            self.bin.append(0)
        self.j["buffers"] = [{"byteLength": len(self.bin)}]
        text = json.dumps(self.j, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        path.write_bytes(struct.pack("<4sIIII", b"glTF", 2, 28 + len(text) + len(self.bin), len(text), 0x4E4F534A) + text
                         + struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def loop(n, tris):
    """One step of Loop subdivision: the weights (row, column, value, rows) for whatever the vertices carry, and the new triangles."""
    half = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
    far = np.concatenate([tris[:, 2], tris[:, 0], tris[:, 1]])
    edges, which, count = np.unique(np.sort(half, 1), axis=0, return_inverse=True, return_counts=True)
    which = which.ravel()
    e = len(edges)
    inner = count == 2
    mid = np.arange(e)
    own = np.where(inner, 0.375, 0.5)
    r, c, v = [mid + n, mid + n], [edges[:, 0], edges[:, 1]], [own, own]
    ok = inner[which]
    r.append(which[ok] + n), c.append(far[ok]), v.append(np.full(ok.sum(), 0.125))
    rim = np.zeros(n, bool)
    rim[edges[~inner].ravel()] = True
    a, b = edges[:, 0], edges[:, 1]
    val = np.bincount(edges.ravel(), minlength=n)
    beta = np.where(val == 3, 3.0 / 16.0, 3.0 / (8.0 * np.maximum(val, 1)))
    for p, q in ((a, b), (b, a)):
        soft = ~rim[p]
        r.append(p[soft]), c.append(q[soft]), v.append(beta[p[soft]])
        edge = rim[p] & ~inner
        r.append(p[edge]), c.append(q[edge]), v.append(np.full(edge.sum(), 0.125))
    r, c, v = np.concatenate(r), np.concatenate(c), np.concatenate(v)
    left = 1.0 - np.bincount(r, v, minlength=n + e)[:n]
    m = (np.concatenate([r, np.arange(n)]), np.concatenate([c, np.arange(n)]), np.concatenate([v, left]), n + e)
    t = len(tris)
    ab, bc, ca = which[:t] + n, which[t:2 * t] + n, which[2 * t:] + n
    new = np.concatenate([np.stack([tris[:, 0], ab, ca], 1), np.stack([tris[:, 1], bc, ab], 1), np.stack([tris[:, 2], ca, bc], 1), np.stack([ab, bc, ca], 1)])
    return m, new


def run(steps, a):
    for r, c, v, rows in steps:
        flat = a.reshape(len(a), -1)
        a = np.stack([np.bincount(r, v * flat[c, k], minlength=rows) for k in range(flat.shape[1])], 1)
    return a


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-12)


def ramp(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return (t * t * (3 - 2 * t))[:, None]


TORSO = ("Body", "Back", "Torso", "Torso2", "Torso3")


def reshape(shape, names, joints, parent, local, pose, pts, wts):
    """Makes another beast of the same bones: `neck` and `leg` across their bones, `ear` and `tail` about their roots,
    `muzzle` along the nose, `body` (wide, deep) about the spine. All in the space the vertices rest in."""
    turn = np.linalg.inv(pose[0][:3, :3])
    side, up = unit((turn @ [1.0, 0, 0])[None])[0], unit((turn @ [0, 1.0, 0])[None])[0]
    fore = np.cross(side, up)
    pts = pts.copy()

    def along(i):
        kids = [k for k, c in enumerate(joints) if parent.get(c) == joints[i] and np.linalg.norm(local[k] - local[i]) > 1e-9]
        return unit((local[kids[0]] - local[i])[None])[0] if kids else fore

    for i, n in enumerate(names):
        w = wts[:, [i]]
        if not w.any() or "IK" in n or "Pole" in n:
            continue
        off = pts - local[i]
        if n in TORSO and "body" in shape:
            wide, deep = shape["body"]
            x, y = pts @ side - local[names.index("Body")] @ side, off @ up
            pts += (side * (x * (wide - 1.0))[:, None] + up * (y * (deep - 1.0))[:, None]) * w
        elif n.startswith("Neck") and "neck" in shape:
            d = along(i)
            pts += (off - (off @ d)[:, None] * d) * (shape["neck"] - 1.0) * w
        elif "Leg" in n and "leg" in shape:
            d = along(i)
            pts += (off - (off @ d)[:, None] * d) * (shape["leg"] - 1.0) * w
        elif n.startswith("Ear") and "ear" in shape:
            root = local[names.index("Ear1" + n[-2:])]
            pts += (pts - root) * (shape["ear"] - 1.0) * w
        elif n.startswith("Tail") and "tail" in shape:
            pts += (pts - local[names.index("Tail1")]) * (shape["tail"] - 1.0) * w
        elif n == "Head" and "muzzle" in shape:
            t = off @ fore
            mine = wts[:, i] > 0.5
            from_here = np.quantile(t[mine], shape.get("muzzle_from", 0.45))
            pts += fore * (np.maximum(t - from_here, 0.0) * (shape["muzzle"] - 1.0))[:, None] * w
            if "jowl" in shape:  # a broad or a narrow head
                pts += side * ((off @ side) * (shape["jowl"] - 1.0))[:, None] * w
    return pts


def puff(spec, names, v, w, cage, pose, bare):
    """Wool and fat: the smooth body pushed out along its own normals by so many metres on each part."""
    k = spec["puff"]

    def part(*words):
        return w[:, [i for i, n in enumerate(names) if any(x in n for x in words)]].sum(1)

    low = part("LowerLeg", "LowLeg", "Foot", "FF", "IK")
    head, neck, tail = part("Head", "Ear"), part("Neck"), part("Tail")
    thigh = np.clip(part("Leg", "Shoulder") - low, 0, 1)
    body = np.clip(1.0 - low - head - neck - tail - thigh, 0, 1)
    out = body * k.get("body", 0.0) + neck * k.get("neck", 0.0) + thigh * k.get("thigh", 0.0) + head * k.get("head", 0.0) + tail * k.get("tail", 0.0) + low * k.get("leg", 0.0)
    out[bare] = 0.0
    face = np.cross(v[cage[:, 1]] - v[cage[:, 0]], v[cage[:, 2]] - v[cage[:, 0]])
    normal = np.zeros_like(v)
    for c in range(3):
        np.add.at(normal, cage[:, c], face)
    return v + unit(normal) * (out / (spec["size"] * np.cbrt(abs(np.linalg.det(pose[0][:3, :3])))))[:, None]


def marks(k, colour, rest, up, part, aft):
    """What the plain shading of a wild coat does not say: a dark face, a white tail tip, socks, a saddle, stripes."""
    def lay(share, hue):
        return colour * (1 - share) + rgb(hue) * share

    if "face" in k:
        colour = lay(np.clip(part("Head", "Ear"), 0, 1)[:, None] * k.get("face_much", 0.9), k["face"])
    if "ear" in k:
        colour = lay(np.clip(part("Ear"), 0, 1)[:, None] * 0.9, k["ear"])
    if "tip" in k:  # the end of the tail
        along = rest @ aft
        tail = part("Tail")
        far = along[tail > 0.5]
        colour = lay(ramp(along, np.quantile(far, 0.55), np.quantile(far, 0.8)) * np.clip(tail, 0, 1)[:, None], k["tip"])
    if "tail" in k:
        colour = lay(np.clip(part("Tail"), 0, 1)[:, None] * 0.9, k["tail"])
    if "socks" in k:
        colour = lay(np.clip(part("LowerLeg", "Foot", "FF", "IK"), 0, 1)[:, None] * ramp(-rest[:, 1], -k.get("socks_to", 0.2), -0.02), k["socks"])
    if "bib" in k:  # throat and chest
        fore = -(rest @ aft)
        chest = ramp(fore, np.quantile(fore, 0.45), np.quantile(fore, 0.7)) * ramp(-up[:, 1], -0.25, 0.5) * (1 - np.clip(part("LowerLeg", "Foot", "FF", "IK"), 0, 1))[:, None]
        colour = lay(chest * 0.9, k["bib"])
    if "saddle" in k:
        trunk = np.clip(part(*TORSO, "Shoulder", "Neck", "Tail"), 0, 1)[:, None]
        colour = lay(ramp(up[:, 1], k.get("saddle_from", 0.0), 0.6) * trunk * 0.92, k["saddle"])
    if "stripes" in k:
        hue, per_metre, much = k["stripes"]
        along = rest @ aft + 0.35 * np.abs(rest[:, 0]) + 0.05 * np.sin(rest[:, 1] * 40.0)
        band = (0.5 + 0.5 * np.sin(along * per_metre * 2 * np.pi)) ** 3
        colour = lay(band[:, None] * much * ramp(up[:, 1], -0.5, 0.3), hue)
    if "dapple" in k:
        hue, per_metre, much = k["dapple"]
        spot = np.sin(rest[:, 0] * per_metre * 5.1 + 1.0) * np.sin(rest[:, 1] * per_metre * 6.3) * np.sin(rest[:, 2] * per_metre * 5.7 + 2.0)
        colour = lay(ramp(spot, 0.1, 0.45) * much, hue)
    return colour


def tube(line, wide, tip, around, steps, flat, side):
    """A horn, tusk, tine or beard along `line` (metres, smoothed): points, normals, triangles and the way it runs."""
    line = np.asarray(line, float)
    if len(line) > 2:  # Catmull-Rom through the points given
        p = np.r_[[2 * line[0] - line[1]], line, [2 * line[-1] - line[-2]]]
        out = []
        for i in range(len(line) - 1):
            for t in np.linspace(0, 1, steps, endpoint=False):
                a, b, c, d = p[i], p[i + 1], p[i + 2], p[i + 3]
                out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - 3 * c + d - a) * t ** 3))
        line = np.array(out + [line[-1]])
    n = len(line)
    way = unit(np.gradient(line, axis=0))
    u = unit(side[None] - (way @ side)[:, None] * way)
    w = np.cross(way, u)
    turn = np.linspace(0, 2 * np.pi, around, endpoint=False)
    reach = np.linspace(0, 1, n)
    r = (wide + (tip - wide) * reach ** 1.3)[:, None, None]
    ring = np.cos(turn)[None, :, None] * u[:, None] * flat + np.sin(turn)[None, :, None] * w[:, None]
    at = (line[:, None] + ring * r).reshape(-1, 3)
    normal = unit((np.cos(turn)[None, :, None] * u[:, None] / flat + np.sin(turn)[None, :, None] * w[:, None]).reshape(-1, 3))
    at, normal = np.r_[at, [line[-1] + way[-1] * tip]], np.r_[normal, [way[-1]]]
    tri = []
    for i in range(n - 1):
        for q in range(around):
            a, b, c, d = i * around + q, i * around + (q + 1) % around, (i + 1) * around + (q + 1) % around, (i + 1) * around + q
            tri += [[a, b, c], [a, c, d]]
    tri += [[(n - 1) * around + q, (n - 1) * around + (q + 1) % around, n * around] for q in range(around)]
    lay = np.r_[np.repeat(way, around, 0), [way[-1]]]
    return at, normal, np.array(tri), lay


def build(name, into=None):
    spec = BEASTS[name]
    g = Glb(HOME / f"{spec.get('from', name)}.glb")
    j = g.j
    node = next(n for n in j["nodes"] if "mesh" in n and "skin" in n)
    skin = j["skins"][node["skin"]]
    names = [j["nodes"][k]["name"] for k in skin["joints"]]
    pts, wts, tris, mats, base = [], [], [], [], 0
    for p in j["meshes"][node["mesh"]]["primitives"]:
        a = p["attributes"]
        v, jt, w = g.read(a["POSITION"]).astype(float), g.read(a["JOINTS_0"]), g.read(a["WEIGHTS_0"]).astype(float)
        dense = np.zeros((len(v), len(names)))
        np.add.at(dense, (np.arange(len(v))[:, None], jt), w)
        t = g.read(p["indices"]).reshape(-1, 3).astype(int)
        pts.append(v), wts.append(dense), tris.append(t + base)
        mats += [j["materials"][p["material"]]["name"]] * len(t)
        base += len(v)
    pts, wts, tris, mats = np.concatenate(pts), np.concatenate(wts), np.concatenate(tris), np.array(mats)
    grid = np.abs(pts).max() * 4e-4
    _, first, back = np.unique(np.round(pts / grid).astype(int), axis=0, return_index=True, return_inverse=True)
    pts, wts, tris = pts[first], wts[first] / wts[first].sum(1, keepdims=True), back.ravel()[tris]
    whole = (tris[:, 0] != tris[:, 1]) & (tris[:, 1] != tris[:, 2]) & (tris[:, 2] != tris[:, 0])
    tris, mats = tris[whole], mats[whole]
    if "drop" in spec:  # a bull's horns, where the beast made of it grows its own
        keep = ~np.isin(mats, spec["drop"])
        tris, mats = tris[keep], mats[keep]
        used, back = np.unique(tris, return_inverse=True)
        pts, wts, tris = pts[used], wts[used], back.reshape(-1, 3)

    world, parent = g.globals()
    ibm = g.read(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
    pose = np.array([world[k] @ ibm[i] for i, k in enumerate(skin["joints"])])
    head_at = np.array([world[k][:3, 3] for k in skin["joints"]])

    # a toy's big head and thick legs, drawn in toward their own bones in the space the vertices rest in
    local = np.array([np.linalg.inv(m)[:3, 3] for m in ibm])
    for i, n in enumerate(names):
        size = spec["head"] if n == "Head" or n.startswith("Ear") else spec["slim"] if "Leg" in n and "IK" not in n else 1.0
        if size != 1.0:
            hub = local[names.index("Head")] if n.startswith("Ear") else local[i]
            off = pts - hub
            if "Leg" in n:  # only across the bone
                kids = [k for k, c in enumerate(skin["joints"]) if parent.get(c) == skin["joints"][i]]
                along = unit((local[kids[0]] - local[i])[None])[0] if kids else np.array([0, 0, 1.0])
                off = off - (off @ along)[:, None] * along
            pts = pts + off * (size - 1.0) * wts[:, [i]]
    if "shape" in spec:
        pts = reshape(spec["shape"], names, skin["joints"], parent, local, pose, pts, wts)

    n0 = len(pts)
    steps, surf, cage, count = [], mats, tris, n0
    for _ in range(spec["levels"]):
        m, cage = loop(count, cage)
        surf, count = np.concatenate([surf] * 4), m[3]
        steps.append(m)
    held = pts.copy()
    for _ in range(4):  # the smooth form shrinks from its cage: push the cage out until it comes back
        held += 0.75 * (pts - run(steps, held)[:n0])
    v, w = run(steps, held), run(steps, wts)
    if "puff" in spec:
        bare = np.zeros(len(v), bool)  # a nose, a hoof and an eye grow no wool
        bare[np.unique(cage[np.array([spec["mats"][n][0] != "Coat" for n in surf])])] = True
        v = puff(spec, names, v, w, cage, pose, bare)

    top = np.argsort(-w, 1)[:, :4]
    tw = np.take_along_axis(w, top, 1)
    tw /= tw.sum(1, keepdims=True)
    face = np.cross(v[cage[:, 1]] - v[cage[:, 0]], v[cage[:, 2]] - v[cage[:, 0]])
    normal = np.zeros_like(v)
    for k in range(3):
        np.add.at(normal, cage[:, k], face)
    normal = unit(normal)
    blend = np.einsum("vk,kab->vab", w, pose)
    rest = (np.einsum("vab,vb->va", blend[:, :3, :3], v) + blend[:, :3, 3]) * spec["size"]
    up = unit(np.einsum("vab,vb->va", blend[:, :3, :3], normal))

    # hair lies from the nose to the tail, down the legs and out along the ears
    tail = next((i for i, n in enumerate(names) if n in ("Tail1", "Abdomen", "Hips")), 0)
    aft = unit((head_at[tail] - head_at[names.index("Head")])[None])[0]
    lie = np.zeros((len(names), 3))
    for i, k in enumerate(skin["joints"]):
        kids = [q for q, c in enumerate(skin["joints"]) if parent.get(c) == k and np.linalg.norm(head_at[q] - head_at[i]) > 1e-4]
        d = np.mean([head_at[q] - head_at[i] for q in kids], 0) if kids else head_at[i] - world[parent[k]][:3, 3]
        lie[i] = unit(d[None])[0]
        if "Leg" not in names[i] and "Tail" not in names[i] and "Ear" not in names[i] and "Foot" not in names[i]:
            lie[i] = aft * 0.93 + np.array([0, -0.36, 0])
    flow = w @ lie
    flow = unit(flow - (flow * up).sum(1, keepdims=True) * up)
    turned = np.linalg.inv(blend[:, :3, :3])
    tangent = unit(np.einsum("vab,vb->va", turned, flow))

    # colour: each source material's own, run into its neighbours, then the shading every wild coat has
    kinds = list(spec["mats"])
    share = np.zeros((len(v), len(kinds)))
    for k, n in enumerate(kinds):
        mine = np.zeros(n0)
        for c in range(3):
            np.add.at(mine, tris[:, c], (mats == n).astype(float))
        share[:, k] = run(steps, mine)[:, 0]
    share /= np.maximum(share.sum(1, keepdims=True), 1e-9)
    colour = share @ np.array([rgb(spec["mats"][n][1]) for n in kinds])

    def part(*words):
        return w[:, [i for i, n in enumerate(names) if any(x in n for x in words)]].sum(1)

    tall = rest[:, 1].max()
    leg, skull = part("LowerLeg", "LowLeg", "Foot", "FF", "IK", "Leg3"), part("Head", "Face")
    trunk = 1.0 - np.clip(leg + skull + part("Ear"), 0, 1)
    ridge = ramp(up[:, 1], 0.55, 1.0) * trunk[:, None]
    belly = ramp(-up[:, 1], 0.1, 0.85) * (1.0 - leg[:, None])
    colour = colour * (1 - 0.8 * ridge) + rgb(spec["back"]) * 0.8 * ridge
    colour = colour * (1 - 0.75 * belly) + rgb(spec["under"]) * 0.75 * belly
    dark = np.clip(leg, 0, 1)[:, None] * 0.7
    colour = colour * (1 - dark) + rgb(spec["leg"]) * dark
    if skull.max() > 0.5:
        nose = -(rest @ aft)
        front = nose[skull > 0.6]
        snout = ramp(nose, np.quantile(front, 0.72), front.max()) * np.clip(skull, 0, 1)[:, None] * 0.75
        colour = colour * (1 - snout) + rgb(spec["muzzle"]) * snout
    hair = spec["hair"] * np.clip(1.0 - 0.72 * leg - 0.7 * skull - 0.55 * part("Ear"), 0.15, 1.0)
    hair *= 1.0 + 0.7 * np.clip(part("Neck", "Tail"), 0, 1)
    if "marks" in spec:
        colour = marks(spec["marks"], colour, rest, up, part, aft)
    if "locks" in spec:  # how long the hair is on each part, as a share of `hair`
        k = spec["locks"]
        thigh = np.clip(part("UpperLeg", "BackLeg") - leg, 0, 1)
        hair = spec["hair"] * (trunk * k.get("body", 1.0) + np.clip(leg, 0, 1) * k.get("leg", 0.28) + skull * k.get("head", 0.3) + part("Ear") * k.get("ear", 0.25)
                               + thigh * (k.get("thigh", 1.0) - k.get("body", 1.0)))
        hair *= 1.0 + (k.get("neck", 1.7) - 1.0) * np.clip(part("Neck"), 0, 1) + (k.get("tail", 1.7) - 1.0) * np.clip(part("Tail"), 0, 1)
        hair *= 1.0 + (k.get("belly", 1.0) - 1.0) * belly.ravel() * trunk
        if "brow" in k:  # a fringe over the eyes
            hair += spec["hair"] * k["brow"] * skull * ramp(up[:, 1], 0.2, 0.9).ravel() * (1.0 - snout.ravel() / 0.75 if skull.max() > 0.5 else 1.0)
    if "skin" in spec:
        wing = ramp(part("Wing"), 0.25, 0.7).ravel()
        hair *= 1.0 - wing
        colour = colour * (1 - wing[:, None]) + rgb(spec["skin"]) * wing[:, None]
        for n in j["nodes"]:  # the toy's eyes were a mesh of their own
            if n is not node:
                n.pop("mesh", None)
        j["meshes"] = [j["meshes"][node["mesh"]]]
        node["mesh"] = 0

    home = np.array([ORDER.index(spec["mats"][n][0]) for n in surf])
    if (home == 2).any():  # no hair hangs over an eye
        eye = rest[np.unique(cage[home == 2])]
        near = np.full(len(v), 9.0)
        for i in range(0, len(eye), 256):
            near = np.minimum(near, np.sqrt(((rest[:, None] - eye[None, i:i + 256]) ** 2).sum(2)).min(1))
        hair *= 0.08 + 0.92 * ramp(near, 0.004, 0.045).ravel()
    if "eyes" in spec:
        along, size = spec["eyes"]
        nose = -(rest @ aft)
        upright = abs(aft[1]) > 0.7  # a bat hangs its body under its head and looks along z
        side = np.array([1.0, 0, 0]) if upright else np.cross(aft, [0, 1.0, 0])
        far = [np.quantile(nose[skull > 0.6], q) for q in (0.02, 0.98)]
        for s in (-1.0, 1.0):
            look = np.abs(up[:, 2] - 0.8) if upright else np.abs(up[:, 1] - 0.45)
            off = np.abs(nose - (far[0] + (far[1] - far[0]) * along)) * 6 + look * 0.05 - s * (up @ side) * 0.05 + (skull < 0.6) * 9
            k = int(np.argmin(off))
            a, b = np.meshgrid(np.linspace(0, np.pi, 9), np.linspace(0, 2 * np.pi, 13), indexing="ij")
            out = np.c_[(np.sin(a) * np.cos(b)).ravel(), np.cos(a).ravel(), (np.sin(a) * np.sin(b)).ravel()]
            at = rest[k] - up[k] * size * 0.25 + out * size
            quad = np.array([[i * 13 + q, i * 13 + q + 1, i * 13 + q + 14, i * 13 + q + 13] for i in range(8) for q in range(12)]) + len(v)
            tri = np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]])
            back = np.linalg.inv(blend[k])
            v = np.r_[v, (at / spec["size"]) @ back[:3, :3].T + back[:3, 3]]
            normal = np.r_[normal, unit(out @ turned[k].T)]
            rest, up, flow = np.r_[rest, at], np.r_[up, out], np.r_[flow, np.repeat(flow[[k]], len(out), 0)]
            tangent, colour = np.r_[tangent, np.repeat(tangent[[k]], len(out), 0)], np.r_[colour, np.zeros_like(out)]
            top, tw, hair = np.r_[top, np.repeat(top[[k]], len(out), 0)], np.r_[tw, np.repeat(tw[[k]], len(out), 0)], np.r_[hair, np.zeros(len(out))]
            skull, nose = np.r_[skull, np.zeros(len(out))], np.r_[nose, np.zeros(len(out))]
            cage, surf, home = np.r_[cage, tri], np.r_[surf, ["Bead"] * len(tri)], np.r_[home, [2] * len(tri)]

    grown = len(v)
    crown = (rest * skull[:, None]).sum(0) / max(skull.sum(), 1e-9)  # the middle of the head: horns are placed from it, in metres
    for extra in spec.get("extras", []):
        hub = names.index(extra.get("bone", "Head"))
        centre = crown if extra.get("bone", "Head") == "Head" else head_at[hub] * spec["size"]
        fore = unit((-aft * np.array([1, 0, 1.0]))[None])[0]
        frame = np.array([np.cross([0, 1.0, 0], fore), [0, 1.0, 0], fore])  # side, up, forward
        back = np.linalg.inv(pose[hub])
        for s in ((1.0, -1.0) if extra.get("pair", True) else (1.0,)):
            flip = np.array([s, 1.0, 1.0])
            line = np.array([extra["at"]] + [np.add(extra["at"], q) for q in extra["path"]]) * flip @ frame + centre
            at, out, tri, lay = tube(line, extra["r"], extra.get("tip", 0.0), extra.get("round", 8), extra.get("steps", 5), extra.get("flat", 1.0), frame[0] * s)
            n = len(at)
            tri = tri + len(v)
            v = np.r_[v, (at / spec["size"]) @ back[:3, :3].T + back[:3, 3]]
            normal = np.r_[normal, unit(out @ back[:3, :3].T)]
            if "comb" in extra:
                lay = np.repeat(unit(np.array([extra["comb"]]) * flip @ frame), n, 0)
            rest, up, flow = np.r_[rest, at], np.r_[up, out], np.r_[flow, lay]
            tangent = np.r_[tangent, unit(lay @ back[:3, :3].T)]
            shade = rgb(spec["mats"][extra["surf"]][1]) * np.linspace(1.0, extra.get("fade", 1.0), n)[:, None]
            colour = np.r_[colour, shade]
            top, tw = np.r_[top, np.tile([hub, 0, 0, 0], (n, 1))], np.r_[tw, np.tile([1.0, 0, 0, 0], (n, 1))]
            hair = np.r_[hair, np.full(n, extra.get("hair", 0.0))]
            cage, surf = np.r_[cage, tri], np.r_[surf, [extra["surf"]] * len(tri)]
            home = np.r_[home, [ORDER.index(spec["mats"][extra["surf"]][0])] * len(tri)]

    def prim(rows, material):
        used, idx = np.unique(cage[rows], return_inverse=True)
        c = colour[used].copy()
        if material != 0:  # horn and eye keep a clean edge
            own = np.zeros((len(v), 3))
            for n in kinds:
                f = cage[rows & (surf == n)]
                own[f.ravel()] = rgb(spec["mats"][n][1])
            c = own[used]
            c[used >= grown] = colour[used[used >= grown]]  # what was added here brings its own
        f4 = lambda a: np.ascontiguousarray(a, "<f4")
        att = {"POSITION": g.add(f4(v[used]), "VEC3", 34962, True), "NORMAL": g.add(f4(normal[used]), "VEC3", 34962),
               "TANGENT": g.add(f4(np.c_[tangent[used], np.ones(len(used))]), "VEC4", 34962), "COLOR_0": g.add(f4(np.c_[c, np.ones(len(used))]), "VEC4", 34962),
               "TEXCOORD_0": g.add(f4(rest[used][:, [2, 1]]), "VEC2", 34962), "TEXCOORD_1": g.add(f4(rest[used][:, [0, 1]]), "VEC2", 34962),
               "TEXCOORD_2": g.add(f4(rest[used][:, :2]), "VEC2", 34962), "TEXCOORD_3": g.add(f4(np.c_[rest[used][:, 2], hair[used]]), "VEC2", 34962),
               "TEXCOORD_4": g.add(f4(flow[used][:, :2]), "VEC2", 34962), "TEXCOORD_5": g.add(f4(np.c_[flow[used][:, 2], hair[used]]), "VEC2", 34962),
               "JOINTS_0": g.add(np.ascontiguousarray(top[used], "u1"), "VEC4", 34962), "WEIGHTS_0": g.add(f4(tw[used]), "VEC4", 34962)}
        idx = np.ascontiguousarray(idx.ravel(), "<u2" if len(used) < 65535 else "<u4")
        return {"attributes": att, "indices": g.add(idx, "SCALAR", 34963), "material": material}

    prims = [prim(home == k, k) for k in range(3) if (home == k).any()]
    j["materials"] = [{"name": n, "pbrMetallicRoughness": {"baseColorFactor": [0.3, 0.2, 0.12, 1], "metallicFactor": 0.0}} for n in ORDER]
    j["meshes"][node["mesh"]] = {"name": name.capitalize(), "primitives": prims}
    if "after" in spec:  # tools/build_horse.py hangs mane, tail and tack on as meshes of their own
        spec["after"](dict(g=g, node=node, names=names, v=v, normal=normal, rest=rest, up=up, blend=blend, w=w, top=top, tw=tw, cage=cage, home=home,
                           head_at=head_at * spec["size"], size=spec["size"], aft=aft, pose=pose))
    # every clip came twice, once with the armature's name before it
    plain = {a["name"] for a in j["animations"] if "|" not in a["name"]}
    j["animations"] = [a for a in j["animations"] if a["name"].split("|")[-1] not in plain or a["name"] in plain]
    out = (Path(into) if into else HOME) / f"{name}_coat.glb"
    trim(g)
    g.save(out)
    print(f"{out.name}: {len(tris)} -> {len(cage)} triangles, {len(v)} vertices, {out.stat().st_size / 1e6:.1f} MB, stands {tall:.2f} m, "
          f"{len(j['animations'])} clips, faces aft {np.round(aft, 2)}")
    return rest, colour, cage, home, hair


def trim(g):
    """Leaves out the bytes nothing points at any more: the old meshes and the doubled clips."""
    j = g.j
    used = {}

    def keep(i):
        return used.setdefault(i, len(used))

    for m in j["meshes"]:
        for p in m["primitives"]:
            p["attributes"] = {k: keep(i) for k, i in p["attributes"].items()}
            p["indices"] = keep(p["indices"])
    for s in j["skins"]:
        s["inverseBindMatrices"] = keep(s["inverseBindMatrices"])
    for a in j["animations"]:
        for s in a["samplers"]:
            s["input"], s["output"] = keep(s["input"]), keep(s["output"])
    fresh, views, accessors = bytearray(), [], []
    for i in used:
        a = dict(j["accessors"][i])
        data = g.read(i) if not a.get("normalized") else None
        assert data is not None, "a normalized accessor would lose its type"
        while len(fresh) % 4:
            fresh.append(0)
        view = {"buffer": 0, "byteOffset": len(fresh), "byteLength": data.nbytes}
        target = j["bufferViews"][a["bufferView"]].get("target")
        if target:
            view["target"] = target
        fresh += data.tobytes()
        views.append(view)
        a["bufferView"] = len(views) - 1
        a.pop("byteOffset", None)
        accessors.append(a)
    j["accessors"], j["bufferViews"], g.bin = accessors, views, fresh


if __name__ == "__main__":
    asked = sys.argv[1:]
    where = asked[asked.index("--out") + 1] if "--out" in asked else None  # elsewhere than the game's own folder: to compare
    asked = [a for a in asked if a not in ("--out", where)]
    for beast in asked or BEASTS:
        build(beast, where)
