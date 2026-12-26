"""The realistic woman of Blender's Human Base Meshes (CC0, read by read_base_mesh.py) laid over a body of build_women.py: her
own head, neck, hands and feet, the figure of that body, so that its skeleton, clips and clothes fit her. Metres, y up,
facing +z, in the proportions the file is written in (not those the clothes are cut in: see folk.Frame)."""
import os

import geom
import numpy as np
import scipy.sparse as sp
from scipy.sparse.csgraph import dijkstra
from scipy.sparse.linalg import splu
from scipy.spatial import cKDTree
from tailor import ease

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
NUMBERS = os.path.join(ROOT, ".cache", "dl", "blender-human-base", "numbers")
# the islands of her map: where the middle of the left one lies, in her own metres
ISLANDS = {"face": (0.033, 1.502, 0.097), "ear": (0.074, 1.508, 0.042), "lids": (0.031, 1.535, 0.113), "mouth_low": (0.017, 1.461, 0.119), "mouth_up": (0.015, 1.479, 0.128),
           "palm": (0.378, 0.770, 0.071), "back_hand": (0.387, 0.776, 0.069), "wrist": (0.327, 0.898, 0.013), "arm": (0.237, 1.085, -0.018), "foot": (0.152, 0.023, 0.055),
           "shin_back": (0.110, 0.396, -0.047), "shin": (0.120, 0.391, 0.011), "ankle": (0.126, 0.142, -0.021), "ankle_back": (0.118, 0.138, -0.063), "thigh": (0.103, 0.756, 0.065),
           "thigh_back": (0.088, 0.742, -0.044), "seat": (0.066, 0.993, -0.034), "lap": (0.084, 1.004, 0.090), "breast": (0.092, 1.254, 0.072), "back": (0.089, 1.277, -0.040)}
# her joints, left side, in her own metres
JOINTS = {"UpperArm": (0.152, 1.318, -0.026), "LowerArm": (0.250, 1.045, -0.026), "Wrist": (0.342, 0.866, 0.025),
          "UpperLeg": (0.084, 0.872, 0.004), "LowerLeg": (0.104, 0.470, 0.000), "Foot": (0.124, 0.088, -0.037)}
FINGERS = ("Thumb", "Index", "Middle", "Ring", "Pinky")
EYE = np.array([0.03285695, 1.53443636, 0.12195462])
HEAD = 1.005  # her head's size


class Mesh:
    """One level of her sculpt."""

    def __init__(self, name, level=0):
        d = np.load(os.path.join(NUMBERS, f"GEO-{name}_{level}.npz"))
        w = d["world"]
        v = d["v"].astype(float)
        if "." in name:
            v = v @ w[:3, :3].T + w[:3, 3] - [-1.34, 0, 0]
        self.v = np.stack([v[:, 0], v[:, 2], -v[:, 1]], 1)
        self.vi, self.uv, start, total = d["vi"], d["uv"].astype(float), d["start"], d["total"]
        self.start, self.total = start, total
        quad = np.stack([start, start + 1, start + 2], 1), np.stack([start, start + 2, start + 3], 1)[total == 4]
        self.corners = np.concatenate(quad)  # triangles as places in the list of corners
        self.face_of = np.concatenate([np.arange(len(start)), np.nonzero(total == 4)[0]])
        self.tris = self.vi[self.corners]
        e = np.concatenate([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]])
        n = len(self.v)
        a = sp.csr_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n))
        self.near = ((a + a.T) > 0).astype(float).tocsr()

    def islands(self):
        """-> for every face, the name of its island."""
        k = np.unique(np.concatenate([self.vi[:, None], np.round(self.uv * 1e5)], 1).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        e = np.concatenate([self.corners[:, [0, 1]], self.corners[:, [1, 2]]])
        n = k.max() + 1
        part = sp.csgraph.connected_components(sp.csr_matrix((np.ones(len(e)), (k[e[:, 0]], k[e[:, 1]])), (n, n)), directed=False)[1]
        of, name = part[k[self.start]], np.empty(part.max() + 1, "U12")
        for q in range(len(name)):
            p = self.v[np.unique(self.vi[np.repeat(of == q, self.total)])].mean(0) * [1, 1, 1]
            p[0] = abs(p[0])
            name[q] = min(ISLANDS, key=lambda n: np.linalg.norm(p - ISLANDS[n]))
        return name[of]

    def normals(self, v=None):
        return geom.smooth_normals(self.v if v is None else v, self.tris)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def frame3(along, across):
    x = unit(np.asarray(along, float))
    z = unit(np.cross(x, across))
    return np.stack([x, np.cross(z, x), z])


def turn_to(a, b):
    """The least rotation that takes direction a to b, as a matrix for row vectors: p @ R."""
    a, b = unit(np.asarray(a, float)), unit(np.asarray(b, float))
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return (np.eye(3) + k + k @ k / (1 + c)).T


def closest(p, n, tv, tn, tree, tris, of):
    """The nearest place on a surface that faces the same way: over the triangles round the nearest vertices."""
    best, far = p.copy(), np.full(len(p), 9.0)
    _, near = tree.query(p, k=6)
    for k in range(6):
        for m in range(of.shape[1]):
            t = of[near[:, k], m]
            ok = t >= 0
            a, b, c = (tv[tris[t[ok], q]] for q in range(3))
            fn = np.cross(b - a, c - a)
            x = on_triangle(p[ok], a, b, c)
            d = np.linalg.norm(x - p[ok], axis=1) + 9.0 * ((unit(fn) * n[ok]).sum(1) < 0.25)
            i = np.nonzero(ok)[0][d < far[ok]]
            best[i], far[i] = x[d < far[ok]], d[d < far[ok]]
    return best, far


def on_triangle(p, a, b, c):
    ab, ac, ap = b - a, c - a, p - a
    d00, d01, d11 = (ab * ab).sum(1), (ab * ac).sum(1), (ac * ac).sum(1)
    d20, d21 = (ap * ab).sum(1), (ap * ac).sum(1)
    det = np.maximum(d00 * d11 - d01 * d01, 1e-18)
    v, w = (d11 * d20 - d01 * d21) / det, (d00 * d21 - d01 * d20) / det
    v, w = np.clip(v, 0, 1), np.clip(w, 0, 1)
    s = np.maximum(v + w, 1.0)
    return a + ab * (v / s)[:, None] + ac * (w / s)[:, None]


def round_vertex(tris, n, most=8):
    """For each vertex up to `most` of its triangles, -1 where there are fewer."""
    out, fill = np.full((n, most), -1), np.zeros(n, int)
    for k, t in enumerate(tris):
        for i in t:
            if fill[i] < most:
                out[i, fill[i]] = k
                fill[i] += 1
    return out


class Woman:
    """Her mesh at `level`, on the body `own` of build_women.py: {"v", "tris", "w", "bones", "own"}; `form`: her points once
    her face has been made, in place of the plain ones."""

    def __init__(self, target, level=1, form=None):
        self.m, self.t = Mesh("body_female_realistic", level), target
        self.part = self.m.islands()
        self.plain = self.m.v
        if form is not None:
            self.m.v = form
        self.ix = {n: k for k, n in enumerate(target["bones"])}
        self.verts_of = lambda *names: np.unique(self.m.tris[np.isin(self.part[self.m.face_of], names)])
        self.pose()
        self.wrap()
        self.weigh()

    def fingers(self, v, tris, hand, root, side):
        """-> finger of each hand vertex, its way from the tip, and the tips: thumb, index .. pinky."""
        n = len(v)
        e = np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]])
        e = e[np.isin(e, hand).all(1)]
        g = sp.csr_matrix((np.linalg.norm(v[e[:, 0]] - v[e[:, 1]], axis=1), (e[:, 0], e[:, 1])), (n, n))
        g = g.maximum(g.T)
        far = dijkstra(g, indices=root, min_only=True)
        tips = []
        order = hand[np.argsort(-far[hand])]
        for i in order[np.isfinite(far[order])]:
            if far[i] > 0.55 * far[order[np.isfinite(far[order])]].max() and all(far[j] <= far[i] for j in g[i].indices) and all(np.linalg.norm(v[i] - v[j]) > 0.013 for j in tips):
                tips.append(i)
            if len(tips) == 5:
                break
        way = dijkstra(g, indices=tips)[:, hand]
        tips = np.array(tips)
        thumb = np.argmin(far[tips])
        rest = [k for k in range(5) if k != thumb]
        rest.sort(key=lambda k: np.linalg.norm(v[tips[k]] - v[tips[thumb]]))
        order = [thumb] + rest
        return np.argmin(way[order], 0), way[order], tips[order]

    def pose(self):
        """Bends her into the resting pose of the body: every limb laid along the body's own."""
        v, t, ix = self.m.v, self.t, self.ix
        own = t["own"]
        size = own["UpperLeg.L"][1] / JOINTS["UpperLeg"][1]
        out = np.stack([v[:, 0], np.interp(v[:, 1], [0, 0.872, 1.318, 1.42, 1.7], [0, own["UpperLeg.L"][1], own["UpperArm.L"][1], own["Neck"][1] + 0.028, own["Neck"][1] + 0.028 + 0.28 * HEAD]), v[:, 2]], 1)
        out[:, [0, 2]] *= size
        out[:, 2] += own["UpperArm.L"][2] - JOINTS["UpperArm"][2] * size
        torso, moved = out, out.copy()
        self.joint = {}
        limb = np.zeros(len(v), bool)
        limb[self.verts_of("arm", "wrist", "palm", "back_hand")] = True
        limb |= v[:, 1] > 1.16
        for s, L in ((1, "L"), (-1, "R")):
            j = {n: np.array(p) * [s, 1, 1] for n, p in JOINTS.items()}
            mine = v[:, 0] * s > 0.0
            # arm
            hand = np.intersect1d(self.verts_of("palm", "back_hand"), np.nonzero(mine)[0])
            root = np.intersect1d(hand, self.verts_of("wrist"))
            finger, way, tips = self.fingers(v, self.m.tris, hand, root, s)
            th = np.nonzero(t["w"][:, [ix[n] for n in ix if n.endswith("." + L) and n[:-3] in FINGERS or n == "Wrist." + L]].sum(1) > 0.35)[0]
            wr, el = own["Wrist." + L], own["LowerArm." + L]
            cut = th[(t["v"][th] - wr) @ unit(wr - el) < 0.004]
            f2, way2, tips2 = self.fingers(t["v"], t["tris"], th, cut, s)
            at = lambda vv, hh, ff, ww, k, d: vv[hh][(ff == k) & (np.abs(ww[k] - d) < 0.0045)].mean(0)
            up, low = (j["UpperArm"], j["LowerArm"], j["Wrist"]), (own["UpperArm." + L], el, wr)
            along = lambda a, b: ((v - a) @ unit(b - a)) / np.linalg.norm(b - a)
            arm = ease(-0.06, 0.24, along(up[0], up[1])) * ease(0.085, 0.125, v[:, 0] * s) * (v[:, 1] < 1.40) * limb
            fore = ease(-0.13, 0.13, along(up[1], up[2])) * arm
            held = np.zeros(len(v))
            held[hand] = 1
            dist = np.linalg.norm(v[root].mean(0) - v, axis=1)
            held = np.maximum(held, ease(0.030, 0.0, dist) * (fore > 0.9))

            def lay(a, b, a2, b2, thick):
                r = turn_to(b - a, b2 - a2)
                x = unit(b - a)
                k = np.linalg.norm(b2 - a2) / np.linalg.norm(b - a)
                p = v - a
                l = (p @ x)[:, None] * x
                return ((p - l) * thick + l * k) @ r + a2
            moved += (lay(up[0], up[1], low[0], low[1], size) - moved) * arm[:, None]
            moved += (lay(up[1], up[2], low[1], low[2], size) - moved) * fore[:, None]
            # the hand is hers: turned as a whole, by its knuckles
            knuckle = lambda vv, hh, ff, ww, k: at(vv, hh, ff, ww, k, 0.066 if k else 0.045)
            k1 = [knuckle(v, hand, finger, way, k) for k in range(5)]
            k2 = [knuckle(t["v"], th, f2, way2, k) for k in range(5)]
            a, b = frame3((k1[1] + k1[4]) / 2 - j["Wrist"], k1[1] - k1[4]), frame3((k2[1] + k2[4]) / 2 - wr, k2[1] - k2[4])
            much = 1.02
            whole = (v - j["Wrist"]) @ a.T @ b * much + wr
            moved += (whole - moved) * held[:, None]
            # and every finger as the body holds it
            n = 0
            for k, f in enumerate(FINGERS):
                on = np.zeros(len(v))
                reach = np.full(len(v), 9.0)
                reach[hand[finger == k]] = way[k][finger == k]
                ds = (0.052, 0.027) if k == 0 else (0.068, 0.043, 0.022)
                chain = [at(whole, hand, finger, way, k, d) for d in ds] + [whole[tips[k]]]
                goal = [at(t["v"], th, f2, way2, k, d) for d in ds] + [t["v"][tips2[k]]]
                here, shift = whole.copy(), chain[0]
                for q in range(len(ds)):
                    # keep the length of her finger, take the direction of the other's
                    r = turn_to(chain[q + 1] - chain[q], goal[q + 1] - goal[q])
                    if q == 0:
                        start = chain[0]
                    w = ease(ds[q] + 0.007, ds[q] - 0.007, reach)[:, None]
                    part = (whole - chain[q]) @ r + start
                    here = here * (1 - w) + part * w
                    self.joint[f"{f}{q + (2 if k else 2)}.{L}"] = start
                    start = (chain[q + 1] - chain[q]) @ r + start
                    n += 1
                on[hand[finger == k]] = 1
                moved = np.where((on > 0)[:, None], here, moved)
            self.joint["Wrist." + L] = wr
            # leg
            leg = ease(0.955, 0.80, v[:, 1]) * ease(-0.005, 0.03, v[:, 0] * s) * (arm < 0.01)
            legs = [j["UpperLeg"], j["LowerLeg"], j["Foot"]], [own[n + "." + L] for n in ("UpperLeg", "LowerLeg", "Foot")]
            moved += (lay(legs[0][0], legs[0][1], legs[1][0], legs[1][1], size) - moved) * leg[:, None]
            shin = ease(0.52, 0.42, v[:, 1]) * leg
            moved += (lay(legs[0][1], legs[0][2], legs[1][1], legs[1][2], size) - moved) * shin[:, None]
            foot = self.verts_of("foot")
            f1 = v[np.intersect1d(foot, np.nonzero(mine)[0])]
            tf = t["v"][(t["w"][:, ix["Foot." + L]] > 0.6)]
            heading = lambda p, ankle: p[np.argsort(-p[:, 2])[:40]].mean(0) - ankle
            h1, h2 = heading(f1, j["Foot"]), heading(tf, legs[1][2])
            a, b = frame3(h1 * [1, 0, 1], [0, 1, 0]), frame3(h2 * [1, 0, 1], [0, 1, 0])
            k = np.ptp(tf[:, 2]) / np.ptp(f1[:, 2])
            foot_at = (v - j["Foot"]) @ a.T @ b * [1, 1, 1] * k + legs[1][2]
            foot_at[:, 1] += t["v"][:, 1].min() - foot_at[np.intersect1d(foot, np.nonzero(mine)[0]), 1].min()
            w = ease(0.115, 0.060, v[:, 1]) * mine * (leg > 0.5)
            moved += (foot_at - moved) * w[:, None]
        # the head keeps its form
        self.eye = np.array([0, 0, 0.0])
        neck = own["Head"]
        head = (v - [0, 1.42, -0.012]) * HEAD + [0, own["Neck"][1] + 0.028, neck[2] - 0.052]
        w = ease(1.375, 1.432, v[:, 1]) * ease(0.115, 0.075, np.abs(v[:, 0]))
        self.seat = lambda p: (p - [0, 1.42, -0.012]) * HEAD + [0, own["Neck"][1] + 0.028, neck[2] - 0.052]
        moved += (head - moved) * w[:, None]
        self.v = moved
        self.posed = moved.copy()

    def wrap(self, rounds=14):
        """Draws trunk, arms and legs onto the surface of the body, softly: its size, her muscles and bones."""
        m, t = self.m, self.t
        v0 = m.v
        n = len(v0)
        want = np.ones(n)
        want[self.verts_of("palm", "back_hand")] = 0
        want[self.verts_of("foot", "ear", "lids", "mouth_low", "mouth_up")] = 0
        for s in (1, -1):
            wr = self.t["own"]["Wrist.L"] * [s, 1, 1]
            want *= ease(0.018, 0.075, np.linalg.norm(self.v - wr, axis=1))
        want *= ease(0.095, 0.17, v0[:, 1]) * ease(1.405, 1.355, v0[:, 1] - 0.0 * v0[:, 0])
        self.want = want
        lap = sp.diags(np.asarray(m.near.sum(1)).ravel()) - m.near
        tn = geom.smooth_normals(t["v"], t["tris"])
        tree, of = cKDTree(t["v"]), round_vertex(t["tris"], len(t["v"]))
        for k in range(rounds):
            nor = m.normals(self.v)
            q, far = closest(self.v, nor, t["v"], tn, tree, t["tris"], of)
            sure = want * (far < 0.09) * ease(0.09, 0.03, far)
            hold = np.where(want < 0.01, 3.0, 0.0)
            stiff = np.geomspace(60, 0.9, rounds)[k]
            a = sp.diags(sure + hold + 1e-4) + stiff * lap
            solve = splu(a.tocsc())
            go = solve.solve((q - self.v) * sure[:, None])
            self.v = self.v + go
            self.v[:, 0] = self.v[:, 0]
        self.far = np.where(want > 0.9, far, 0)

    def weigh(self):
        """Weights of the body where she lies on it; her own reckoning for head and fingers."""
        t, ix = self.t, self.ix
        d, k = cKDTree(t["v"]).query(self.v, k=6)
        x = 1 / (d + 1e-4) ** 2
        w = (t["w"][k] * (x / x.sum(1, keepdims=True))[..., None]).sum(1)
        for _ in range(6):
            w = 0.5 * w + 0.5 * (self.m.near @ w) / np.asarray(self.m.near.sum(1))
        v = self.m.v
        up = ease(1.385, 1.455, v[:, 1] - 0.35 * np.clip(v[:, 2] - 0.02, -0.03, 0.10)) * (np.abs(v[:, 0]) < 0.11)
        up[self.verts_of("ear", "lids", "mouth_low", "mouth_up")] = 1
        w *= (1 - up)[:, None]
        w[:, ix["Head"]] += up
        self.w = w / w.sum(1, keepdims=True)
