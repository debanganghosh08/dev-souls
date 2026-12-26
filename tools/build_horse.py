"""The riding horse: assets/models/animals/horse.glb -> horse_coat.glb.

The body goes through build_beasts.py (rounded, combed). Its vertex colour is not a coat but three masks for
horse_coat.gdshader, so one mesh wears every coat of data/horses.json: R shade (0.5 is the coat's own colour), G the
points (legs, muzzle), B the pale underside. Mane, forelock and tail are hair cards (UV: x along the root, y 0 at the
root and 1 at the tip); saddle, bridle, reins, stirrups, saddlebags and barding are meshes of their own under the same
skeleton (surfaces Leather, Cloth, Steel), shown or hidden by horse_look.gd. All measures are metres on the standing
horse: +z to the nose, y up, withers at 1.55.

    PYTHONPATH= python tools/build_horse.py
"""
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_beasts as bb  # noqa: E402

SPEC = {"levels": 2, "size": 0.42, "hair": 0.006, "head": 0.94, "slim": 0.88, "drop": ["Hair"],
        "mats": {"Main": ("Coat", "#800000"), "Main_Light": ("Coat", "#8c0000"), "Main_Dark": ("Coat", "#70c000"), "Muzzle": ("Coat", "#70e000"),
                 "Hooves": ("Horn", "#2c2824"), "Eye_Black": ("Eye", "#0a0705"), "Eye_White": ("Eye", "#0a0705")},
        "back": "#640000", "under": "#9a0050", "leg": "#80ff00", "muzzle": "#70e000",
        "puff": {"body": 0.016, "neck": 0.02, "thigh": 0.028, "head": 0.0},
        "shape": {"muzzle": 1.3, "muzzle_from": 0.4, "jowl": 0.8, "ear": 0.78, "leg": 0.8}}
LEATHER, DARK, CLOTH, STEEL, BRASS = "#4a2e1c", "#2c1c12", "#ffffff", "#8d9094", "#a88a4a"
MATS = ["Leather", "Cloth", "Steel", "Mane"]


class Part:
    """Loose geometry in standing metres, each point bound to up to four bones."""

    def __init__(self):
        self.p, self.n, self.c, self.uv, self.j, self.w, self.t, self.m = [], [], [], [], [], [], [], []
        self.count = 0

    def add(self, p, n, tris, colour, mat, joints, weights, uv=None):
        p = np.asarray(p, float)
        self.p.append(p), self.n.append(np.asarray(n, float)), self.c.append(np.tile(bb.rgb(colour), (len(p), 1)) if isinstance(colour, str) else colour)
        self.uv.append(np.ones((len(p), 2)) if uv is None else uv)
        self.j.append(np.broadcast_to(joints, (len(p), 4))), self.w.append(np.broadcast_to(weights, (len(p), 4)))
        self.t.append(np.asarray(tris) + self.count)
        self.m += [mat] * len(tris)
        self.count += len(p)

    def box(self, centre, half, colour, mat, joints, weights, round_=0.0, turn=0.0):
        """A box of 3x3 faces, its corners drawn in: a bag, a buckle, a stirrup tread."""
        g = np.linspace(-1, 1, 4)
        for axis in range(3):
            for s in (-1.0, 1.0):
                a, b = np.meshgrid(g, g, indexing="ij")
                q = np.zeros((16, 3))
                q[:, axis], q[:, (axis + 1) % 3], q[:, (axis + 2) % 3] = s, a.ravel(), b.ravel()
                ball = bb.unit(q) * np.abs(q).max(1, keepdims=True)
                q = q * (1 - round_) + ball * round_
                n = bb.unit(q * (1 - round_) + np.eye(3)[axis] * s * (1 - round_ * 0.5))
                quad = np.array([[i * 4 + k, i * 4 + k + 1, i * 4 + k + 5, i * 4 + k + 4] for i in range(3) for k in range(3)])
                tri = np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]])
                if s < 0:
                    tri = tri[:, ::-1]
                pts = q * half
                c_, s_ = np.cos(turn), np.sin(turn)
                rot = np.array([[1, 0, 0], [0, c_, -s_], [0, s_, c_]])
                self.add(pts @ rot.T + centre, n @ rot.T, tri, colour, mat, joints, weights)

    def strip(self, line, across, wide, colour, mat, joints, weights, thick=0.004):
        """A strap along `line`, `wide` across; seen from both sides."""
        line, across = np.asarray(line, float), bb.unit(np.asarray(across, float).reshape(-1, 3))
        across = np.broadcast_to(across, line.shape)
        way = bb.unit(np.gradient(line, axis=0))
        out = bb.unit(np.cross(way, across))
        n = len(line)
        joints, weights = np.broadcast_to(joints, (n, 4)), np.broadcast_to(weights, (n, 4))
        for s in (1.0, -1.0):
            p = np.r_[line - across * wide / 2, line + across * wide / 2] + np.r_[out, out] * s * thick / 2
            quad = np.array([[i, i + 1, n + i + 1, n + i] for i in range(n - 1)])
            tri = np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]])
            self.add(p, np.r_[out, out] * s, tri if s > 0 else tri[:, ::-1], colour, mat, np.r_[joints, joints], np.r_[weights, weights])

    def write(self, c, name):
        g, j, pose, size = c["g"], c["g"].j, c["pose"], c["size"]
        p, n, col, uv = np.concatenate(self.p), np.concatenate(self.n), np.concatenate(self.c), np.concatenate(self.uv)
        jt, w, tris, mats = np.concatenate(self.j).astype(int), np.concatenate(self.w).astype(float), np.concatenate(self.t), np.array(self.m)
        w = w / w.sum(1, keepdims=True)
        blend = np.einsum("vk,vkab->vab", w, pose[jt])
        back = np.linalg.inv(blend)
        v = np.einsum("vab,vb->va", back[:, :3, :3], p / size) + back[:, :3, 3]
        nb = bb.unit(np.einsum("vab,vb->va", back[:, :3, :3], n))
        f4 = lambda a: np.ascontiguousarray(a, "<f4")
        col = np.where(col <= 0.04045, col / 12.92, ((col + 0.055) / 1.055) ** 2.4)
        prims = []
        for m in sorted(set(self.m)):
            used, idx = np.unique(tris[mats == m], return_inverse=True)
            att = {"POSITION": g.add(f4(v[used]), "VEC3", 34962, True), "NORMAL": g.add(f4(nb[used]), "VEC3", 34962),
                   "COLOR_0": g.add(f4(np.c_[col[used], np.ones(len(used))]), "VEC4", 34962), "TEXCOORD_0": g.add(f4(uv[used]), "VEC2", 34962),
                   "JOINTS_0": g.add(np.ascontiguousarray(jt[used], "u1"), "VEC4", 34962), "WEIGHTS_0": g.add(f4(w[used]), "VEC4", 34962)}
            prims.append({"attributes": att, "indices": g.add(np.ascontiguousarray(idx.ravel(), "<u2" if len(used) < 65535 else "<u4"), "SCALAR", 34963),
                          "material": len(bb.ORDER) + MATS.index(m)})
        j["meshes"].append({"name": name, "primitives": prims})
        me = j["nodes"].index(c["node"])
        j["nodes"].append({"name": name, "mesh": len(j["meshes"]) - 1, "skin": c["node"]["skin"]})
        for holder in j["nodes"]:
            if me in holder.get("children", []):
                holder["children"].append(len(j["nodes"]) - 1)
        for scene in j["scenes"]:
            if me in scene["nodes"]:
                scene["nodes"].append(len(j["nodes"]) - 1)
        print(f"  {name}: {len(tris)} triangles")


def lift(c, part, inside, off, colour, mat):
    """The hide itself where `inside` > 0, stood `off` metres out: a blanket, a strap, a plate."""
    rest, up, cage = c["rest"], c["up"], c["cage"][c["home"] == 0]
    keep = cage[(inside[cage] > 0).any(1)]
    used, idx = np.unique(keep, return_inverse=True)
    o = off[used] if isinstance(off, np.ndarray) else off
    uv = np.c_[np.clip(inside[used] * 40.0, -1, 1), np.zeros(len(used))]  # horse_gear.gdshader cuts the edge where this crosses 0
    part.add(rest[used] + up[used] * np.reshape(o, (-1, 1)), up[used], idx.reshape(-1, 3), colour, mat, c["top"][used], c["tw"][used], uv)


def band(x, a, b, soft=0.004):
    return np.minimum(x - a, b - x)


def after(c):
    j, rest, up, names, w = c["g"].j, c["rest"], c["up"], c["names"], c["w"]
    j["materials"] += [{"name": n, "pbrMetallicRoughness": {"baseColorFactor": [1, 1, 1, 1], "metallicFactor": 0.0}, "doubleSided": n == "Mane"} for n in MATS]
    bone = {n: i for i, n in enumerate(names)}
    at = c["head_at"]
    one = lambda n: (np.array([bone[n], 0, 0, 0]), np.array([1.0, 0, 0, 0]))
    x, y, z = rest[:, 0], rest[:, 1], rest[:, 2]
    part_w = lambda *words: w[:, [i for i, n in enumerate(names) if any(k in n for k in words)]].sum(1)
    leg = part_w("Leg", "Shoulder")
    trunk = (y > 0.95) & (leg < 0.75)
    skull = part_w("Head", "Ear")
    hd = skull > 0.6
    poll = rest[hd][np.argmax(rest[hd][:, 1] - np.abs(rest[hd][:, 0]) * 3 - (part_w("Ear")[hd] > 0.2) * 9)]
    nose = rest[hd][np.argmax(rest[hd][:, 2])]
    axis = bb.unit((nose - poll)[None])[0]
    t = ((rest - poll) @ axis) / np.linalg.norm(nose - poll)
    print("poll", poll.round(2), "nose", nose.round(2))
    top = lambda zz: y[(np.abs(x) < 0.03) & (np.abs(z - zz) < 0.03) & (leg < 0.5)].max()

    tack = Part()
    on = trunk.astype(float) * 2 - 1
    lift(c, tack, np.minimum.reduce([on, band(z, -0.24, 0.40), up[:, 1] - 0.05]), 0.012, CLOTH, "Cloth")
    seat = np.minimum.reduce([on, band(z, -0.17, 0.36), up[:, 1] - 0.42])
    rise = 0.03 + 0.075 * np.exp(-((z - 0.34) / 0.05) ** 2) * np.clip(up[:, 1], 0, 1) ** 3 + 0.07 * np.clip((-0.02 - z) / 0.14, 0, 1) ** 2 + 0.012 * (np.abs(x) > 0.1)
    lift(c, tack, seat, rise, LEATHER, "Leather")
    lift(c, tack, np.minimum.reduce([on, band(z, -0.02, 0.30), band(up[:, 1], -0.12, 0.5)]), 0.022, DARK, "Leather")
    lift(c, tack, np.minimum.reduce([on, band(z, 0.19, 0.265)]), 0.017, DARK, "Leather")
    lift(c, tack, np.minimum.reduce([band(z, 0.50, 0.56), part_w("Torso3", "Neck1", "Shoulder") - 0.3, y - 1.0]), 0.014, LEATHER, "Leather")  # breast strap
    # bridle: headstall behind the ears, browband, noseband, and a cheek piece down each side
    side = np.abs(up[:, 0])
    across = (rest - poll) - np.outer(t * np.linalg.norm(nose - poll), axis)
    drop = across[:, 1] * axis[2] - across[:, 2] * axis[1]  # how far under the line of the face
    head = hd.astype(float) * 2 - 1
    lift(c, tack, np.minimum.reduce([head, band(t, 0.60, 0.665)]), 0.009, DARK, "Leather")
    lift(c, tack, np.minimum.reduce([head, band(t, 0.10, 0.145), 0.75 - side + (up @ axis > -0.2) * 0]), 0.009, DARK, "Leather")
    lift(c, tack, np.minimum.reduce([(skull > 0.25).astype(float) * 2 - 1, band(t, -0.09, -0.035), -(part_w("Ear") - 0.3)]), 0.009, DARK, "Leather")
    lift(c, tack, np.minimum.reduce([head, band(t, -0.06, 0.64), side - 0.55, band(drop - 0.075 - 0.04 * t, -0.016, 0.016)]), 0.009, DARK, "Leather")
    # the bit ring, and the rein from it to the pommel, on each side
    hand = np.array([0.0, top(0.33) + 0.12, 0.30])
    for s in (-1.0, 1.0):
        m = hd & (np.abs(t - 0.66) < 0.03) & (x * s > 0)
        ring = rest[m][np.argmax(drop[m] + np.abs(rest[m][:, 0]))] + np.array([s * 0.012, -0.01, 0.0])
        tack.box(ring, [0.006, 0.022, 0.022], BRASS, "Steel", *one("Head"), round_=0.8)
        u = np.linspace(0, 1, 12)[:, None]
        end = hand + np.array([s * 0.09, 0, 0])
        line = ring * (1 - u) + end * u + np.array([s * 0.05, -0.10, 0]) * np.sin(u * np.pi) ** 1.5
        k = np.clip(u.ravel() * 1.15, 0, 1)
        jn = np.tile([bone["Head"], bone["Neck2"], bone["Torso3"], 0], (12, 1))
        wn = np.c_[(1 - k) ** 2, 2 * k * (1 - k), k ** 2, np.zeros(12)]
        tack.strip(line, [1, 0.2, 0], 0.016, DARK, "Leather", jn, wn)
        # stirrup leather and iron
        hang = np.array([s * 0.0, 0, 0.17])
        m = trunk & (np.abs(z - 0.17) < 0.03) & (x * s > 0) & (np.abs(up[:, 1]) < 0.25)
        wide = np.abs(rest[m][:, 0]).max() + 0.035
        hi = top(0.17) - 0.16
        leather = np.array([[s * (wide - 0.01), hi, 0.17], [s * wide, hi - 0.2, 0.17], [s * (wide + 0.01), hi - 0.50, 0.17]])
        tack.strip(leather, [0, 0, 1], 0.028, DARK, "Leather", *one("Torso2"))
        foot = leather[-1] + np.array([0, -0.075, 0])
        tack.box(foot + [0, -0.055, 0], [0.012, 0.008, 0.06], STEEL, "Steel", *one("Torso2"), round_=0.3)
        for dz in (-0.055, 0.055):
            tack.box(foot + [0, 0.0, dz], [0.01, 0.06, 0.006], STEEL, "Steel", *one("Torso2"), round_=0.3)
        tack.box(foot + [0, 0.06, 0], [0.012, 0.008, 0.06], STEEL, "Steel", *one("Torso2"), round_=0.3)
        print("  stirrup", foot.round(3), "hand", end.round(3))
    tack.write(c, "Tack")

    bags = Part()
    lift(c, bags, np.minimum.reduce([on, band(z, -0.36, -0.30), up[:, 1] - 0.0]), 0.02, DARK, "Leather")
    lift(c, bags, np.minimum.reduce([on, band(z, -0.44, -0.24), up[:, 1] - 0.75]), 0.03, CLOTH, "Cloth")  # bedroll's blanket
    hi = top(-0.33)
    bags.box([0, hi + 0.085, -0.34], [0.27, 0.06, 0.07], "#6b6450", "Cloth", *one("Torso"), round_=0.85)
    for s in (-1.0, 1.0):
        m = trunk & (np.abs(z + 0.33) < 0.04) & (x * s > 0)
        wide = np.abs(rest[m][:, 0]).max()
        bags.box([s * (wide + 0.055), hi - 0.27, -0.33], [0.07, 0.13, 0.16], LEATHER, "Leather", *one("Torso"), round_=0.45)
        bags.box([s * (wide + 0.125), hi - 0.2, -0.33], [0.012, 0.075, 0.165], DARK, "Leather", *one("Torso"), round_=0.3)
        bags.box([s * (wide + 0.14), hi - 0.27, -0.33], [0.006, 0.02, 0.02], BRASS, "Steel", *one("Torso"), round_=0.5)
    bags.write(c, "Bags")

    plate = Part()
    neck = part_w("Neck")
    lift(c, plate, np.minimum.reduce([neck - 0.45, up[:, 1] - 0.25 + 0.5 * np.abs(up[:, 0]) * 0, band(z, 0.5, 2.0)]), 0.02 + 0.006 * np.sin(z * 55.0) ** 2, STEEL, "Steel")
    lift(c, plate, np.minimum.reduce([head, band(t, 0.06, 0.82), (up @ np.array([0, axis[2], -axis[1]])) - 0.35]), 0.016, STEEL, "Steel")
    chest = np.minimum.reduce([on, z - 0.40, up[:, 2] - 0.05, 1.38 - y])
    lift(c, plate, chest, 0.024, STEEL, "Steel")
    lift(c, plate, np.minimum.reduce([on, -0.2 - z, up[:, 1] + 0.45]), 0.022 + 0.05 * np.clip(-up[:, 1], 0, 1), CLOTH, "Cloth")  # the trapper over the croup
    lift(c, plate, np.minimum.reduce([on, z - 0.40, 0.05 - up[:, 2] + 0 * z, up[:, 1] + 0.3, 0.58 - z]), 0.02, CLOTH, "Cloth")
    plate.write(c, "Barding")

    # hair: cards hung from the crest of the neck, a forelock, and a tail on its own bones
    hair = Part()
    rng = np.random.default_rng(7)
    crest = []
    for zz in np.arange(0.50, 0.98, 0.035):  # the ridge has no vertex on the centre line: look a hand to either side
        m = (np.abs(x) < 0.15) & (np.abs(z - zz) < 0.025) & (y > 1.4) & (skull < 0.5)
        if m.any():
            crest.append(int(np.flatnonzero(m)[np.argmax(y[m])]))
    line = rest[crest] * [0, 1, 1]
    n = len(line)
    for layer, (lean, long, sides) in enumerate([(0.15, 0.24, 1.0), (0.17, 0.18, 1.0), (0.13, 0.21, 1.0), (0.19, 0.15, 1.0), (0.1, 0.11, 1.0), (0.06, 0.05, -1.0)]):
        rows = 5
        fall = np.linspace(0, 1, rows)
        length = long * (0.75 + 0.35 * np.sin(np.linspace(0.3, np.pi * 0.9, n))) * (1 + 0.15 * rng.standard_normal(n).cumsum() / np.sqrt(n))
        grid = np.zeros((n, rows, 3))
        for r, f in enumerate(fall):
            grid[:, r] = line + np.c_[sides * (0.012 + lean * (0.55 + 0.45 * np.linspace(1.0, 0.6, n)) * np.sin(min(f * 1.6, 1.0) * np.pi / 2) ** 0.8), -length * f ** 1.5 + 0.014 - 0.004 * layer, -0.05 * f * np.ones(n)]
        normal = np.tile([sides * 0.85, 0.5, 0.0], (n * rows, 1))
        uv = np.c_[np.repeat(np.arange(n) / 7.0 + layer * 0.37, rows), np.tile(fall, n)]
        quad = np.array([[i * rows + r, (i + 1) * rows + r, (i + 1) * rows + r + 1, i * rows + r + 1] for i in range(n - 1) for r in range(rows - 1)])
        hair.add(grid.reshape(-1, 3), normal, np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]]), "#ffffff", "Mane",
                 np.repeat(c["top"][crest], rows, 0), np.repeat(c["tw"][crest], rows, 0), uv)
    for k, (dx, long) in enumerate([(-0.03, 0.2), (0.0, 0.24), (0.03, 0.19)]):  # forelock
        f = np.linspace(0, 1, 5)[:, None]
        mid = poll + [dx * 0.4, 0.012, 0.0] + axis * (0.02 + long * f) + np.array([dx, 0.028, 0.012]) * np.sin(f * np.pi / 2)
        edge = np.array([0.028, 0, 0])
        p = np.r_[mid - edge, mid + edge]
        quad = np.array([[i, i + 1, 5 + i + 1, 5 + i] for i in range(4)])
        uv = np.c_[np.r_[np.full(5, k * 0.61), np.full(5, k * 0.61 + 0.5)], np.r_[f.ravel(), f.ravel()]]
        hair.add(p, np.tile([0, 0.6, 0.8], (10, 1)), np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]]), "#ffffff", "Mane", *one("Head"), uv)
    # the tail hangs from its root and only its first hand follows the tail bones: the rest sways in the shader
    root = np.array(at[bone["Tail1"]]) * [0, 1, 1]
    drop = np.linspace(0, 1, 9)
    chain = root + np.c_[np.zeros(9), -0.82 * drop ** 1.15 - 0.02, -0.13 * np.sin(np.clip(drop * 1.6, 0, 1) * np.pi / 2) - 0.03 * drop]
    hold = np.clip(1.0 - drop * 4.0, 0.0, 1.0)
    f = np.linspace(0, 1, len(chain))
    width = 0.035 + 0.11 * np.sin(np.clip(f * 1.25, 0, 1) * np.pi) ** 0.7 + 0.03 * f
    for k in range(7):
        a = k * np.pi / 7 + 0.2
        across = np.array([np.cos(a), 0.0, np.sin(a) * 0.6])
        off = np.array([np.sin(a * 2.0) * 0.012, 0, -0.01 * (k % 3)])
        left, right = chain + off - across * width[:, None] / 2, chain + off + across * width[:, None] / 2
        m = len(chain)
        quad = np.array([[i, i + 1, m + i + 1, m + i] for i in range(m - 1)])
        uv = np.c_[np.r_[np.full(m, k * 0.43), np.full(m, k * 0.43 + 0.9)], np.r_[f, f]]
        jn = np.c_[np.full(m, bone["Tail1"]), np.full(m, bone["Body"]), np.zeros((m, 2), int)]
        wn = np.c_[hold, 1.0 - hold, np.zeros((m, 2))]
        hair.add(np.r_[left, right], np.tile(bb.unit(np.cross([0, -1.0, 0], across)[None]), (2 * m, 1)), np.concatenate([quad[:, [0, 1, 2]], quad[:, [0, 2, 3]]]),
                 "#ffffff", "Mane", np.r_[jn, jn], np.r_[wn, wn], uv)
    hair.write(c, "Mane")
    print("  withers", round(top(0.45), 3), "saddle", round(top(0.1), 3), "croup", round(top(-0.4), 3))


if __name__ == "__main__":
    bb.BEASTS["horse"] = dict(SPEC, after=after)
    bb.build("horse", sys.argv[1] if len(sys.argv) > 1 else None)
