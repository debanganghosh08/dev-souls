"""Puts the draped wardrobe into the game's files (W28): assets/models/modern/drape_<who>.glb, every garment one mesh and one
surface "Drape_<sheet>" with its shapes for sitting and striding, skinned to her own skeleton."""
import json
import os

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import build_women as bw
import drape_check as dc
import drape_levels as levels
import drape_net as net
import glb
import paint
from build_modern import DEST, IMPORT
from drape_ease import HALF


class Writer(glb.Writer):
    def garment(self, name, s):
        two = lambda a, b: self.accessor(np.stack([a, b], 1).astype("<f4"), "VEC2", 34962)
        a = {"POSITION": self.accessor(s["v"].astype("<f4"), "VEC3", 34962, True), "NORMAL": self.accessor(s["n"].astype("<f4"), "VEC3", 34962),
             "TANGENT": self.accessor(s["t"].astype("<f4"), "VEC4", 34962), "TEXCOORD_0": self.accessor(s["uv"].astype("<f4"), "VEC2", 34962),
             "JOINTS_0": self.accessor(s["j"].astype("u1"), "VEC4", 34962), "WEIGHTS_0": self.accessor(s["w"].astype("<f4"), "VEC4", 34962),
             "TEXCOORD_1": self.accessor(s["cloth"].astype("<f4"), "VEC2", 34962), "TEXCOORD_2": two(s["rest"][:, 0], s["rest"][:, 1]), "TEXCOORD_3": two(s["rest"][:, 2], s["ahead"])}
        prim = {"attributes": a, "indices": self.accessor(s["tris"].ravel().astype("<u2" if len(s["v"]) < 65535 else "<u4"), "SCALAR", 34963), "material": s["mat"]}
        mesh = {"name": name, "primitives": [prim]}
        if s["shapes"]:
            prim["targets"] = [{"POSITION": self.accessor(v.astype("<f4"), "VEC3", 34962, True), "NORMAL": self.accessor(n.astype("<f4"), "VEC3", 34962)} for v, n in s["shapes"].values()]
            mesh |= {"weights": [0.0] * len(s["shapes"]), "extras": {"targetNames": list(s["shapes"])}}
        self.meshes.append(mesh)


def worn_normals(patches, at):
    """The normals of every shape made in a pose of `at`: those of the cloth as it lies in that pose, taken back through its bones. Those of the
    shape at rest say nothing where the weights change from row to row (a binding goes with her skin, the cloth under it with her
    hips): the game turned them into dark pieces. Points sewn together share theirs."""
    whole = list({id(w): w for w in (getattr(q, "whole", q) for q in patches)}.values())
    got = {}
    for name in {n for q in whole for n in q.shapes if n in at}:
        n, p, back = [], [], []
        for q in whole:
            x, w = q.shapes.get(name, q.p).reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1])
            y = dc.pose(x, w, at[name])
            n.append(q.normals(y.reshape(q.p.shape)).reshape(-1, 3)), p.append(y)
            back.append(np.einsum("nb,bij->nij", dc.four(w), at[name])[:, :, :3])
        n, first = np.concatenate(n), np.cumsum([0] + [len(y) for y in p])
        pairs = cKDTree(np.concatenate([q.p.reshape(-1, 3) for q in whole])).query_pairs(2e-5, output_type="ndarray")
        pairs = pairs[(n[pairs[:, 0]] * n[pairs[:, 1]]).sum(1) > 0.2]  # not the two sides of a fold
        m = n.copy()
        np.add.at(m, pairs[:, 0], n[pairs[:, 1]]), np.add.at(m, pairs[:, 1], n[pairs[:, 0]])
        m = net.unit(m)
        for q, a, b, turn in zip(whole, first, first[1:], back):
            if name in q.shapes:
                got[id(q), name] = net.unit(np.linalg.solve(turn, m[a:b][..., None])[..., 0]).reshape(q.p.shape)
    return got


def posed_normals(q, name, p, worn={}):
    """`name` None: as it hangs."""
    own = worn.get((id(getattr(q, "whole", q)), name))
    if own is not None:
        if not hasattr(q, "whole"):
            return calm(q, own)
        (a, b), q.whole.calm = q.part, q.calm
        return calm(q.whole, own)[:, a:b]
    if not hasattr(q, "whole") or name and name not in q.shapes:
        sewn = getattr(q, "shape_n", {}).get(name)
        return calm(q, (q.normals(p) if sewn is None else sewn) if name else q.n)
    (a, b), q.whole.calm = q.part, q.calm
    return calm(q.whole, q.whole.normals(q.whole.shapes[name]) if name else q.whole.n)[:, a:b]


INSIDE = 0.45  # centimetres: just before her skin, or its tips stand over the edge as dark specks
SHARES = (1.0, 0.42, 0.135, 0.055)  # of a garment's triangles that are left in each level (scripts/systems/modern_wear.gd: FROM)


def edges(q):
    """The first and the last row that are seen; past them the cloth is folded in behind itself (drape_net.turned)."""
    a, b = getattr(q, "fold", None) or (getattr(q, "turn", None) or (0, 0))[:2]
    return a or 0, len(q.p) - 1 - (b or 0)


def calm(q, n):
    """Normals for the levels further off, whose net is too wide for every fold: evened over what lies between two of its
    points, and at an edge those of the cloth above it, not of the fold (which would darken the whole last row)."""
    if q.calm is None:
        return n
    a, b = edges(q)
    seams = {c: n[:, c].copy() for c in getattr(q, "seams", ())}  # shared with the patch beside it
    n = n.copy()
    if b - a > 6:
        n[a:a + 2], n[b - 1:] = n[a + 2], n[b - 2]
    n[a:b + 1] = ndimage.gaussian_filter(n[a:b + 1], (*q.calm, 0), mode=("nearest", "wrap" if q.ring else "nearest", "nearest"))
    for c, m in seams.items():
        n[:, c] = m
    return net.unit(n)


def thinner(q, share):
    """The rows and columns of a patch's net for a level further off: evenly fewer, its edges kept, the folds of a flounce
    (its columns) longer than its rows. What is folded in behind a hem goes first."""
    if share >= 1:
        return q.rows, q.cols
    last = share < 0.1
    if last and q.name.startswith("wrap"):
        share *= 0.40  # (its rows are close for the seat's sake)
    if q.name.startswith(("brief", "shorts", "gym")):
        share = max(share, SHARES[2])  # so few to begin with that a seat cannot be made of less
    if q.name.startswith(levels.CLOSE) and not q.name.startswith("shorts"):
        share = max(share ** (0.6 if share > 0.1 else 0.7), 0.6 if q.name.startswith("strap") else 0)  # few to begin with, and it is these that draw her outline
    a, b = edges(q)
    rows = np.unique(np.r_[a, q.rows[(q.rows > a) & (q.rows < b)], b])
    many = lambda a, k, least: a[np.unique(np.round(np.linspace(0, len(a) - 1, max(least, int(np.ceil((len(a) - 1) * k)) + 1))).astype(int))] if len(a) > least else a
    if share > 0.2 and q.name.startswith("brief"):  # from 4 m on the outline of hip and seat was seen to have corners, and so was a hem on her lap
        return rows, many(q.cols, 0.74 if share > 0.4 else 0.40 if last else 0.54, 2)
    if share > 0.2 and q.name.startswith("wrap"):
        return rows, q.cols  # with fewer it cut into the brief under her seat
    if share > 0.1 and q.name == "yoke":  # round the top of her seat; fewer points let the skin through under it
        return many(rows, share ** 0.58, 2), many(q.cols, 1.0 if share > 0.4 else 0.75, 20)
    if share > 0.1 and q.name == "lining":  # it goes round her seat too, and it is what covers her where a tier's wide net cuts in
        return many(rows, share ** 0.20, 2), many(q.cols, share ** 0.20, 20)
    return many(rows, share ** 0.58, 2), many(q.cols, share ** 0.42, 20 if q.ring else 2)


def folded(q):
    """What is folded in at a hem is drawn INSIDE cm behind the outside: at a sharp ridge it would come through as a speck."""
    first, last = edges(q)
    return np.repeat(np.where((q.rows < first) | (q.rows > last), INSIDE, 0.0), len(q.cols))


def joined(patches, share=1.0, at={}):
    """Several patches as one surface. The coarse net of each, thinned to a `share` of it, points in no area left out."""
    full, own = [(q.rows, q.cols) for q in patches], [q.n for q in patches]
    for q in patches:
        q.rows, q.cols = thinner(q, share)
        q.calm = None if share >= 1 else tuple(0.45 * float(np.median(np.diff(k))) for k in (q.rows, q.cols))
    try:
        for q, n in [(q, posed_normals(q, None, q.p)) for q in patches]:
            q.n = n
        return _joined(patches, worn_normals(patches, at), levels.lifts(patches, edges, share < 0.1, at, 0.0010 if share >= 1 else 0.0004, 0.1 < share < 1), 0.05 if share >= 1 else levels.OVER if share > 0.2 else 1.8 if share > 0.1 else 2.5)
    finally:
        for q, (r, c), n in zip(patches, full, own):
            q.rows, q.cols, q.n = r, c, n


def _joined(patches, worn, lift, over):
    out = {k: [] for k in ("v", "n", "t", "side", "uv", "cloth", "w", "ahead")}
    names = sorted({n for q in patches for n in q.shapes})
    ways = {n: ([], []) for n in names}
    tris, at = [], 0
    for q in patches:
        n, t, _ = net.shading(q)
        size = len(q.rows) * len(q.cols)
        s, d = np.meshgrid(q.su[q.cols], q.sv[q.rows])
        up = lambda name: lift.get((id(q), name), 0.0)
        out["v"].append(q.coarse(q.p) + up(None)), out["n"].append(n.reshape(size, 3)), out["t"].append(t.reshape(size, 3)), out["side"].append(np.full(size, float(getattr(q, "side", 1))))
        out["uv"].append(q.uv_of(s, d).reshape(size, 2)), out["cloth"].append(q.coarse(q.print_at) if hasattr(q, "print_at") else np.stack([s, d], -1).reshape(size, 2)), out["w"].append(q.coarse(q.w)), out["ahead"].append(1.0 + getattr(q, "ahead", 0.0) - folded(q) + (over if lift and not q.name.startswith((*levels.CLOSE, "lining")) else 0.0))
        for name in names:
            p = q.shapes.get(name, q.p)
            if name.startswith("Half") and name not in q.shapes and "Step" + name[-1] in q.shapes:  # sewn to a patch that has them
                p = q.p + HALF * (q.shapes["Step" + name[-1]] - q.p)
            if name.startswith("Run") and name not in q.shapes and "Step" + name[-1] in q.shapes:
                ways[name][0].append(q.coarse(q.shapes["Step" + name[-1]] - q.p) + up("Step" + name[-1]) - up(None)), ways[name][1].append(q.coarse(posed_normals(q, "Step" + name[-1], q.shapes["Step" + name[-1]], worn) - q.n))
                continue
            if name.startswith("Half") and name not in q.shapes:
                n_ = q.n + HALF * (posed_normals(q, "Step" + name[-1], q.shapes["Step" + name[-1]], worn) - q.n) if "Step" + name[-1] in q.shapes else q.n
            else:
                n_ = posed_normals(q, name, p, worn)
            ways[name][0].append(q.coarse(p - q.p) + (up(name) - up(None) if name in q.shapes else 0.0)), ways[name][1].append(q.coarse(n_ - q.n))
        f = q.faces()
        a, b, c = (out["v"][-1][f[:, k]] for k in range(3))
        f = f[np.linalg.norm(np.cross(b - a, c - a), axis=1) > 1e-11]
        tris.append(f + at)
        at += size
    got = {k: np.concatenate(x) for k, x in out.items()}
    got["tris"] = np.concatenate(tris)
    got["shapes"] = {n: (np.concatenate(a), np.concatenate(b)) for n, (a, b) in ways.items()}
    return got


def write(file, rig, pieces):
    """pieces: {name: (sheet, joined patches)}"""
    w = Writer()
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    mats = {}
    for name, (sheet, g) in pieces.items():
        kind = "Drape_" + sheet
        if kind not in mats:
            mats[kind] = w.material(kind, double=True)
        j, x = paint.four(g["w"])
        s = {"v": (to_mesh[:3, :3] @ g["v"].T).T + to_mesh[:3, 3], "n": (turn @ g["n"].T).T, "t": np.concatenate([(turn @ g["t"].T).T, g["side"][:, None]], 1), "uv": g["uv"], "cloth": g["cloth"],
             "j": j, "w": x, "tris": g["tris"], "mat": mats[kind], "rest": g["v"], "ahead": g["ahead"], "shapes": {n: ((to_mesh[:3, :3] @ a.T).T, (turn @ b.T).T) for n, (a, b) in g["shapes"].items()}}
        w.garment(name, s)
    g = rig.g
    nodes = json.loads(json.dumps(g.j["nodes"]))
    old = [i for i, n in enumerate(nodes) if "skin" in n]
    stand = rig.trs(g.rest())
    for i in rig.joint_nodes:
        nodes[i]["translation"], nodes[i]["rotation"] = [float(a) for a in stand[i][0]], [float(a) for a in stand[i][1]]
    seat = {k: nodes[old[0]][k] for k in ("rotation", "scale", "translation", "matrix") if k in nodes[old[0]]}
    live = [i for i in range(len(nodes)) if i not in old and i != rig.node["Sword"]]
    to = {o: k for k, o in enumerate(live)}
    top, out = g.j["scenes"][0]["nodes"], []
    for i in live:
        n = nodes[i]
        n.pop("mesh", None)
        kids = [to[c] for c in n.pop("children", []) if c in to]
        out.append({**n, "children": kids} if kids else n)
    fresh = [{"name": m["name"], "mesh": k, "skin": 0, **seat} for k, m in enumerate(w.meshes)]
    out[to[top[0]]].setdefault("children", []).extend(range(len(out), len(out) + len(fresh)))
    skin = {"joints": [to[i] for i in rig.joint_nodes], "inverseBindMatrices": w.accessor(rig.ibm.transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4")}
    if "skeleton" in g.j["skins"][0]:
        skin["skeleton"] = to[g.j["skins"][0]["skeleton"]]
    os.makedirs(DEST, exist_ok=True)
    path = os.path.join(DEST, file + ".glb")
    w.save(path, out + fresh, [to[t] for t in top], [skin], [])
    own = IMPORT.replace("generate_lods=true", "generate_lods=false")  # its levels are cut here, and only here
    if not os.path.exists(path + ".import") or "generate_lods=false" not in open(path + ".import", encoding="utf8").read():
        open(path + ".import", "w", encoding="utf8", newline="\n").write(own)
    return path
