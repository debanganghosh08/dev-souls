"""Makes the small birds from nothing: assets/models/animals/hen_coat.glb and raven_coat.glb (W23).

Too small to be worth a download and a rig: a body, neck, head, beak, tail, two wings and two legs of balls and tubes,
eight bones, and clips written here as a few turns of those bones (Idle, Eating, Walk, Run, Fly, Death). The vertices
carry what coat.gdshader wants, as tools/build_beasts.py gives it to the beasts, so the feathers are the same shell fur.

    PYTHONPATH= python tools/build_birds.py [hen raven] [--out DIR]
"""
import sys
from pathlib import Path

import numpy as np

from build_beasts import HOME, ORDER, Glb, rgb, tube, unit

BONES = ["Body", "Neck", "Head", "Wing.L", "Wing.R", "Tail", "Leg.L", "Leg.R"]
PARENT = [-1, 0, 1, 0, 0, 0, 0, 0]

# all in metres; z is forward. Each part: (bone, surface, colour, hair, shape...)
BIRDS = {
    "hen": {"body": ((0, 0.17, 0.0), (0.082, 0.088, 0.125), -12), "coat": "#8a5630", "breast": "#a8763e", "dark": "#2a211a", "neck_hue": "#b98a44",
            "neck": [(0, 0.215, 0.085), (0, 0.285, 0.118), (0, 0.33, 0.128)], "neck_r": (0.046, 0.03), "head": ((0, 0.34, 0.135), 0.033),
            "beak": ((0, 0.333, 0.162), (0, 0.323, 0.2), 0.013, "#c9a24a"), "comb": "#a3261c", "eye": 0.0048,
            "tail": [(0, 0.215, -0.105), (0, 0.285, -0.17), (0, 0.365, -0.2)], "tail_r": (0.05, 0.012), "tail_flat": 0.35, "tail_hair": 0.03,
            "wing": ((0.078, 0.183, -0.012), (0.018, 0.058, 0.1), 0.05), "leg": ((0.038, 0.105, 0.005), 0.0075, "#b8963f"), "hair": 0.011,
            "stride": 25, "wingbeat": 0.3},
    "raven": {"body": ((0, 0.125, 0.0), (0.058, 0.062, 0.13), -8), "coat": "#17171c", "breast": "#1c1c22", "dark": "#0d0d11", "neck_hue": "#1a1a20",
              "neck": [(0, 0.155, 0.09), (0, 0.2, 0.125), (0, 0.225, 0.14)], "neck_r": (0.042, 0.03), "head": ((0, 0.233, 0.15), 0.034),
              "beak": ((0, 0.229, 0.176), (0, 0.215, 0.245), 0.016, "#0b0b0d"), "comb": None, "eye": 0.0045,
              "tail": [(0, 0.13, -0.11), (0, 0.115, -0.2), (0, 0.1, -0.29)], "tail_r": (0.04, 0.028), "tail_flat": 0.55, "tail_hair": 0.012,
              "wing": ((0.054, 0.15, 0.03), (0.014, 0.05, 0.165), 0.125), "leg": ((0.03, 0.07, 0.0), 0.0065, "#0c0c0e"), "hair": 0.009,
              "stride": 22, "wingbeat": 0.34},
}


def ball(centre, radii, pitch=0.0, rings=9, around=14):
    a, b = np.meshgrid(np.linspace(0, np.pi, rings), np.linspace(0, 2 * np.pi, around, endpoint=False), indexing="ij")
    out = np.c_[(np.sin(a) * np.cos(b)).ravel(), np.cos(a).ravel(), (np.sin(a) * np.sin(b)).ravel()]
    c, s = np.cos(np.radians(pitch)), np.sin(np.radians(pitch))
    turn = np.array([[1, 0, 0], [0, c, -s], [0, s, c]])
    at = (out * radii) @ turn.T + centre
    normal = unit((out / np.array(radii)) @ turn.T)
    tri = []
    for i in range(rings - 1):
        for q in range(around):
            p, n = i * around + q, i * around + (q + 1) % around
            tri += [[p, n, n + around], [p, n + around, p + around]]
    return at, normal, np.array(tri)[:, ::-1]


class Mesh:
    def __init__(self):
        self.at, self.normal, self.tri, self.surf, self.colour, self.hair, self.lay, self.bones, self.weights = [], [], [], [], [], [], [], [], []
        self.count = 0

    def add(self, at, normal, tri, surf, colour, hair, lay, bone, second=None, share=None):
        n = len(at)
        self.at.append(at), self.normal.append(normal), self.tri.append(tri + self.count)
        self.surf += [surf] * len(tri)
        self.colour.append(np.broadcast_to(colour, (n, 3)) if np.ndim(colour) == 1 else colour), self.hair.append(np.broadcast_to(hair, (n,)))
        self.lay.append(np.broadcast_to(lay, (n, 3)) if np.ndim(lay) == 1 else lay)
        share = np.zeros(n) if share is None else share
        self.bones.append(np.c_[np.full(n, bone), np.full(n, bone if second is None else second), np.zeros((n, 2), int)])
        self.weights.append(np.c_[1.0 - share, share, np.zeros((n, 2))])
        self.count += n


def quat(axis, degrees):
    half = np.radians(degrees) / 2
    return np.r_[np.array(axis, float) * np.sin(half), np.cos(half)]


def mul(a, b):
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return np.array([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz])


def clips(spec):
    """name -> (seconds, {bone: [quaternion at each of the evenly spaced keys]}, {bone: [translation offsets]})"""
    X, Y, Z = (1, 0, 0), (0, 1, 0), (0, 0, 1)
    wave = lambda n, much, shift=0.0: [much * np.sin(2 * np.pi * (k / (n - 1) + shift)) for k in range(n)]
    swing, out = spec["stride"], {}
    out["Idle"] = (2.4, {"Head": [quat(Y, a) for a in (0, 18, 18, -14, -14, 0, 0)], "Neck": [quat(X, a) for a in wave(7, 3)], "Tail": [quat(X, a) for a in wave(7, 4, 0.2)]}, {})
    peck = [0, 0, 38, 44, 30, 44, 38, 6, 0]
    out["Eating"] = (2.0, {"Body": [quat(X, a) for a in peck], "Neck": [quat(X, a * 0.9) for a in peck], "Leg.L": [quat(X, -a) for a in peck], "Leg.R": [quat(X, -a) for a in peck],
                           "Head": [quat(X, a * 0.3) for a in peck]}, {})
    for name, much, lean, flap in (("Walk", swing, 2, 0), ("Run", swing * 1.5, 12, 22)):
        n = 9
        out[name] = (0.5 if name == "Walk" else 0.36, {
            "Leg.L": [quat(X, a - lean) for a in wave(n, much)], "Leg.R": [quat(X, a - lean) for a in wave(n, much, 0.5)],
            "Body": [mul(quat(X, lean), quat(Z, a)) for a in wave(n, 4)], "Neck": [quat(X, -lean * 0.6 + a) for a in wave(n, 9, 0.25)],
            "Head": [quat(X, -a) for a in wave(n, 7, 0.25)], "Tail": [quat(Y, a) for a in wave(n, 5)],
            "Wing.L": [mul(quat(Y, flap * 1.2), quat(Z, -flap + a)) for a in wave(n, flap * 0.6)], "Wing.R": [mul(quat(Y, -flap * 1.2), quat(Z, flap - a)) for a in wave(n, flap * 0.6)]}, {})
    n = 9
    beat = wave(n, 42, 0.25)
    out["Fly"] = (spec["wingbeat"], {
        "Wing.L": [mul(quat(Y, 82), quat(X, -a)) for a in beat], "Wing.R": [mul(quat(Y, -82), quat(X, -a)) for a in beat],
        "Leg.L": [quat(X, 68)] * n, "Leg.R": [quat(X, 68)] * n, "Body": [quat(X, 6 + a * 0.06) for a in beat], "Neck": [quat(X, 28)] * n, "Head": [quat(X, -22)] * n,
        "Tail": [quat(X, a * 0.12) for a in beat]}, {"Body": [(0, a * 0.0004, 0) for a in beat]})
    fall = [0, 30, 70, 92, 88, 90]
    drop = spec["body"][0][1] - spec["body"][1][0] * 0.9
    out["Death"] = (0.8, {"Body": [quat(Z, a) for a in fall], "Leg.L": [quat(X, a * 0.4) for a in fall], "Leg.R": [quat(X, -a * 0.3) for a in fall],
                          "Wing.L": [mul(quat(Y, a * 0.5), quat(Z, -a * 0.3)) for a in fall], "Neck": [quat(X, a * 0.3) for a in fall]},
                    {"Body": [(0, -drop * min(a, 90) / 90.0, 0) for a in fall]})
    return out


def build(name, into=None):
    spec = BIRDS[name]
    m = Mesh()
    coat, breast, dark = rgb(spec["coat"]), rgb(spec["breast"]), rgb(spec["dark"])
    aft, down = np.array([0, -0.35, -0.94]), np.array([0, -1.0, 0])
    centre, radii, pitch = spec["body"]
    at, normal, tri = ball(centre, radii, pitch, 11, 16)
    low = np.clip(-normal[:, 1] * 0.8 + normal[:, 2] * 0.5, 0, 1)[:, None]
    m.add(at, normal, tri, "Coat", coat * (1 - low) + breast * low, spec["hair"], aft, 0)
    neck = np.array(spec["neck"], float)
    at, normal, tri, lay = tube(neck, spec["neck_r"][0], spec["neck_r"][1], 12, 4, 1.0, np.array([1.0, 0, 0]))
    along = np.clip((at[:, 1] - neck[0, 1]) / (neck[-1, 1] - neck[0, 1]), 0, 1)
    m.add(at, normal, tri, "Coat", rgb(spec["neck_hue"]), spec["hair"] * 1.3, -lay * 0.8 + down * 0.4, 0, 1, along)
    (hx, hy, hz), hr = spec["head"]
    at, normal, tri = ball((hx, hy, hz), (hr * 0.92, hr, hr * 1.12), 0, 8, 12)
    m.add(at, normal, tri, "Coat", rgb(spec["neck_hue"]) * 0.92, spec["hair"] * 0.5, aft, 2)
    root, tip, wide, hue = spec["beak"]
    at, normal, tri, lay = tube(np.array([root, tip], float), wide, 0.002, 8, 1, 0.85, np.array([1.0, 0, 0]))
    m.add(at, normal, tri, "Horn", rgb(hue), 0.0, lay, 2)
    for side in (-1.0, 1.0):
        at, normal, tri = ball((hx + side * hr * 0.78, hy + hr * 0.18, hz + hr * 0.42), (spec["eye"],) * 3, 0, 6, 8)
        m.add(at, normal, tri, "Eye", np.zeros(3), 0.0, aft, 2)
    if spec["comb"]:
        red = rgb(spec["comb"])
        at, normal, tri, lay = tube(np.array([(0, hy + hr * 0.7, hz + hr * 0.75), (0, hy + hr * 1.45, hz + hr * 0.2), (0, hy + hr * 1.1, hz - hr * 0.75)]), 0.011, 0.005, 8, 4, 0.4, np.array([1.0, 0, 0]))
        m.add(at, normal, tri, "Horn", red, 0.0, lay, 2)
        at, normal, tri = ball((0, hy - hr * 1.0, hz + hr * 0.75), (0.007, 0.016, 0.01), 0, 6, 8)
        m.add(at, normal, tri, "Horn", red * 0.9, 0.0, down, 2)
    tail = np.array(spec["tail"], float)
    at, normal, tri, lay = tube(tail, spec["tail_r"][0], spec["tail_r"][1], 12, 4, spec["tail_flat"] if name == "hen" else 1.0 / spec["tail_flat"], np.array([1.0, 0, 0]))
    if name == "raven":  # a flat wedge, not a plume
        mid = at[:, 1].mean()
        at[:, 1] = mid + (at[:, 1] - mid) * 0.3
    m.add(at, normal, tri, "Coat", dark, spec["tail_hair"], lay, 5)
    (wx, wy, wz), wr, back = spec["wing"]
    for side, bone in ((1.0, 3), (-1.0, 4)):
        at, normal, tri = ball((side * wx, wy, wz - back), wr, -6, 8, 12)
        m.add(at, normal, tri, "Coat", coat * 0.78 + dark * 0.22, spec["hair"] * 1.2, aft, bone)
    (lx, ly, lz), lr, hue = spec["leg"]
    for side, bone in ((1.0, 6), (-1.0, 7)):
        at, normal, tri, lay = tube(np.array([(side * lx, ly + 0.03, lz), (side * lx, 0.012, lz + 0.004)]), lr * 1.5, lr, 7, 1, 1.0, np.array([1.0, 0, 0]))
        m.add(at, normal, tri, "Horn", rgb(hue), 0.0, lay, bone)
        for toe in ((0.0, 0.05), (0.028, 0.04), (-0.028, 0.04), (0.0, -0.026)):
            at, normal, tri, lay = tube(np.array([(side * lx, 0.012, lz), (side * lx + toe[0], 0.004, lz + toe[1])]), lr * 0.9, 0.002, 6, 1, 1.0, np.array([0, 1.0, 0]))
            m.add(at, normal, tri, "Horn", rgb(hue), 0.0, lay, bone)

    at, normal, tri = np.concatenate(m.at), unit(np.concatenate(m.normal)), np.concatenate(m.tri)
    colour, hair, lay = np.concatenate(m.colour), np.concatenate(m.hair), np.concatenate(m.lay)
    lay = unit(lay - (lay * normal).sum(1, keepdims=True) * normal)
    bones, weights, surf = np.concatenate(m.bones), np.concatenate(m.weights), np.array(m.surf)

    g = Glb.__new__(Glb)
    g.bin = bytearray()
    pivot = {"Body": (0, spec["leg"][0][1] + 0.03, 0), "Neck": spec["neck"][0], "Head": spec["neck"][-1], "Wing.L": (wx, wy + wr[1] * 0.5, wz), "Wing.R": (-wx, wy + wr[1] * 0.5, wz),
             "Tail": spec["tail"][0], "Leg.L": (lx, ly + 0.03, lz), "Leg.R": (-lx, ly + 0.03, lz)}
    world = np.array([pivot[b] for b in BONES], float)
    nodes = [{"name": b, "translation": (world[i] - (world[PARENT[i]] if PARENT[i] >= 0 else 0)).tolist(), "rotation": [0, 0, 0, 1]} for i, b in enumerate(BONES)]
    for i, p in enumerate(PARENT):
        if p >= 0:
            nodes[p].setdefault("children", []).append(i)
    g.j = {"asset": {"version": "2.0", "generator": "tools/build_birds.py"}, "scene": 0, "bufferViews": [], "accessors": [], "animations": []}
    inverse = np.tile(np.eye(4), (len(BONES), 1, 1))
    inverse[:, :3, 3] = -world
    f4 = lambda a: np.ascontiguousarray(a, "<f4")
    g.j["skins"] = [{"joints": list(range(len(BONES))), "inverseBindMatrices": g.add(f4(inverse.transpose(0, 2, 1).reshape(-1, 16)), "MAT4", None)}]
    g.j["bufferViews"][-1].pop("target")
    prims = []
    for k, kind in enumerate(ORDER):
        rows = surf == kind
        if not rows.any():
            continue
        used, idx = np.unique(tri[rows], return_inverse=True)
        att = {"POSITION": g.add(f4(at[used]), "VEC3", 34962, True), "NORMAL": g.add(f4(normal[used]), "VEC3", 34962),
               "TANGENT": g.add(f4(np.c_[lay[used], np.ones(len(used))]), "VEC4", 34962), "COLOR_0": g.add(f4(np.c_[colour[used], np.ones(len(used))]), "VEC4", 34962),
               "TEXCOORD_0": g.add(f4(at[used][:, [2, 1]]), "VEC2", 34962), "TEXCOORD_1": g.add(f4(at[used][:, [0, 1]]), "VEC2", 34962),
               "TEXCOORD_2": g.add(f4(at[used][:, :2]), "VEC2", 34962), "TEXCOORD_3": g.add(f4(np.c_[at[used][:, 2], hair[used]]), "VEC2", 34962),
               "TEXCOORD_4": g.add(f4(lay[used][:, :2]), "VEC2", 34962), "TEXCOORD_5": g.add(f4(np.c_[lay[used][:, 2], hair[used]]), "VEC2", 34962),
               "JOINTS_0": g.add(np.ascontiguousarray(bones[used], "u1"), "VEC4", 34962), "WEIGHTS_0": g.add(f4(weights[used]), "VEC4", 34962)}
        prims.append({"attributes": att, "indices": g.add(np.ascontiguousarray(idx.ravel(), "<u2"), "SCALAR", 34963), "material": k})
    g.j["materials"] = [{"name": n, "pbrMetallicRoughness": {"baseColorFactor": [0.3, 0.2, 0.12, 1], "metallicFactor": 0.0}} for n in ORDER]
    g.j["meshes"] = [{"name": name.capitalize(), "primitives": prims}]
    nodes.append({"name": name.capitalize(), "mesh": 0, "skin": 0})
    nodes.append({"name": "BirdArmature", "children": [0]})
    g.j["nodes"] = nodes
    g.j["scenes"] = [{"nodes": [len(nodes) - 1, len(nodes) - 2]}]
    for clip, (seconds, turns, moves) in clips(spec).items():
        anim = {"name": clip, "samplers": [], "channels": []}
        for path, tracks in (("rotation", turns), ("translation", moves)):
            for bone, keys in tracks.items():
                keys = np.array(keys, float)
                if path == "translation":
                    keys = keys + np.array(nodes[BONES.index(bone)]["translation"])
                times = g.add(f4(np.linspace(0, seconds, len(keys))), "SCALAR", None, True)
                g.j["bufferViews"][-1].pop("target")
                g.j["accessors"][times]["min"], g.j["accessors"][times]["max"] = [0.0], [float(seconds)]
                values = g.add(f4(keys), "VEC4" if path == "rotation" else "VEC3", None)
                g.j["bufferViews"][-1].pop("target")
                anim["samplers"].append({"input": times, "output": values, "interpolation": "LINEAR"})
                anim["channels"].append({"sampler": len(anim["samplers"]) - 1, "target": {"node": BONES.index(bone), "path": path}})
        g.j["animations"].append(anim)
    out = (Path(into) if into else HOME) / f"{name}_coat.glb"
    g.save(out)
    print(f"{out.name}: {len(tri)} triangles, {len(at)} vertices, {out.stat().st_size / 1e3:.0f} kB, stands {at[:, 1].max():.2f} m, {len(g.j['animations'])} clips")
    return at, colour, tri, np.array([ORDER.index(s) for s in surf]), hair


if __name__ == "__main__":
    asked = sys.argv[1:]
    where = asked[asked.index("--out") + 1] if "--out" in asked else None
    for bird in [a for a in asked if a not in ("--out", where)] or BIRDS:
        build(bird, where)
