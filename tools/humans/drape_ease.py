"""What bones alone cannot do to close-fitting cloth (W28). Where she bends at the hip, plain skinning folds the front of
a pair of shorts in on itself. For the seat and for either stride the cloth is posed, it is laid again on
her padded shape in that very pose (the lap closed, the thighs spanned), and the difference goes into the file as the shapes "Sit", "StepL", "StepR"
that scripts/systems/neat_legs.gd mixes in. drive() says how much of each the game uses in a pose, by the same sums."""
import hashlib
import os

import numpy as np
from scipy import ndimage, sparse
from scipy.spatial import cKDTree

import drape_check as dc
from drape_net import turned
from drape_skirts import steps
from drape_body import CACHE, STEP, Field, ease, evened, fetched, put_by

SIT_FROM, SIT_FULL, STRIDE = 0.62, 0.30, 0.60  # as in neat_legs.gd
SHAPES = {"Sit": "Sit", "StepL": "Walk 0", "StepR": "Walk 4"}


LIFT = 0.14  # metres one foot is over the other when the shape "HalfL" or "HalfR" is whole: that leg passes the other one
HALF = 0.25  # of a stride: where that is (for what is sewn to a garment with these shapes and has none)


EARLY = 0.35  # a step's shape comes in late: standing with one foot a little ahead she keeps the hanging one
RUN = 0.85, 1.35  # radians between the thighs from which on a skirt goes over from a step's shape to a run's


def lifted(lead, trail):
    """How far a garment that closes the lap goes over to its shape "Both" (both thighs lifted, as a sprint has them for a
    moment) and to "HighL", "HighR" (one lifted high, the other under her). `lead`, `trail`: radians her thighs are lifted, as her hips see it."""
    both = float(np.clip(min(1.8 * trail, 0.52 + 0.48 * trail), 0, 1) * ease(0.60, 0.90, lead))
    return both, (1 - both) * float(ease(0.86, 1.00, lead) * ease(-0.40, -0.05, trail))


def mixed(much, has):
    """The weights of a garment's own shapes `has`: one with the shapes of a passing leg goes over them, and so with a run's."""
    out = {n: much[n] for n in ("Sit", "StepL", "StepR")}
    if "HalfL" in has:
        rest = 1 - much["HalfL"] - much["HalfR"]
        out |= {"StepL": out["StepL"] * rest, "StepR": out["StepR"] * rest, "HalfL": much["HalfL"], "HalfR": much["HalfR"]}
    if "RunL" in has:
        for s in "LR":
            out |= {"Run" + s: out["Step" + s] * much["Run"], "Step" + s: out["Step" + s] * (1 - much["Run"])}
    if "Both" in has:
        both, high = much["Both"], much["HighL"] + much["HighR"]
        out = {n: x if n == "Sit" else x * (1 - both - high) for n, x in out.items()} | {n: much[n] for n in ("Both", "HighL", "HighR")}
    return out


def drive(D, m):
    at = lambda b, p: m[D.ix[b]][:, :3] @ D.joints[p] + m[D.ix[b]][:, 3]
    thigh = [at(f"UpperLeg.{s}", f"LowerLeg.{s}") - at(f"UpperLeg.{s}", f"UpperLeg.{s}") for s in "LR"]
    thigh = [t / np.linalg.norm(t) for t in thigh]
    sits = float(ease(-SIT_FROM, -SIT_FULL, -max(-thigh[0][1], -thigh[1][1])))
    swing = [np.arctan2(t[2], -t[1]) for t in thigh]
    step = float(np.clip((swing[0] - swing[1]) / STRIDE, -1, 1))
    step *= abs(step) ** EARLY * (1 - sits)
    up = [at(f"LowerLeg.{s}", f"Foot.{s}")[1] for s in "LR"]
    over = float(np.clip((up[0] - up[1]) / LIFT, -1, 1) * np.clip((0.75 - abs(step)) / 0.4, 0, 1)) * (1 - sits)
    hip = m[D.ix["Hips"]][:, :3]
    lift = [np.arctan2(t[2], -t[1]) for t in (hip.T @ t for t in thigh)]
    both, high = (x * (1 - sits) for x in lifted(max(lift), min(lift)))
    return {"Both": both, "HighL": high * (lift[0] > lift[1]), "HighR": high * (lift[0] <= lift[1]), "Sit": sits, "StepL": max(step, 0.0), "StepR": max(-step, 0.0), "HalfL": max(over, 0.0), "HalfR": max(-over, 0.0), "Run": float(ease(*RUN, abs(swing[0] - swing[1])))}


def gather(patches, main=False):
    """All patches as one mesh: points, triangles, weights. `main`: without the rows folded in behind the hems."""
    cut = lambda q, x: x[q.turn[0] or 0:len(x) - (q.turn[1] or 0)] if main and getattr(q, "turn", None) else x
    v, w = np.concatenate([cut(q, q.p).reshape(-1, 3) for q in patches]), np.concatenate([cut(q, q.w).reshape(-1, q.w.shape[-1]) for q in patches])
    tris, at = [], 0
    for q in patches:
        r, c = cut(q, q.p).shape[:2]
        i = np.arange(r * c).reshape(r, c) + at
        f = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        f = np.concatenate([f[:, [0, 1, 2]], f[:, [0, 2, 3]]])
        tris.append(f[:, ::-1] if q.flip else f)
        at += r * c
    return v, np.concatenate(tris), w


def in_pose(D, patches, m):
    """The points of `patches` in a pose as the game shows them, shapes mixed in."""
    much = drive(D, m)
    out = []
    for q in patches:
        own = mixed(much, q.shapes)
        p = q.p + sum(own[n] * (s - q.p) for n, s in q.shapes.items())
        out.append(dc.pose(p.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape))
    return out


class Posed:
    """Her hips and legs in a pose as distance fields, closed with a ball and evened: a dummy that sits or strides."""

    def __init__(self, D, m, name):
        self.D, self.m, self.name = D, m, name
        self.key = hashlib.sha1((D.key + repr(np.round(m, 4).tolist())).encode()).hexdigest()[:12]

    def body(self):
        """-> points of her skin as she stands posed, without the arms, and for each whether it is drawn."""
        D = self.D
        keep = (D.arm < 0.25) & (D.v[:, 1] < 1.25)
        t = D.tris[keep[D.tris].all(1)]
        v = dc.pose(D.v, D.w, self.m)
        p, k = dc.scatter(v, t, 0.002)
        return p, D.drawn[t[k, 0]]

    def closed(self, ball, even):
        name = os.path.join(CACHE, f"posed_{self.key}_{ball}_{even}.npz")
        for _ in range(3):
            try:
                os.utime(name)  # the ones in use are kept longest
                return Field(*fetched(name))
            except FileNotFoundError:  # not made yet, or cleared away just now by another process that needed the room
                p, _ = self.body()
                hip = self.m[self.D.ix["Hips"]]
                mid = hip[:, :3] @ np.array([0, self.D.hip, 0.05]) + hip[:, 3]
                low = mid + [-0.32, -0.40, -0.36]
                shape = np.array([161, 161, 211])
                shell = np.zeros(shape, bool)
                k = np.round((p - low) / STEP).astype(int)
                shell[tuple(k[((k >= 0) & (k < shape)).all(1)].T)] = True
                solid = np.zeros(shape, bool)
                edge = ndimage.binary_dilation(shell, iterations=1)
                for axis in (0, 1):  # a slice cut open by the end of the grid in one way is whole in the other
                    for j in range(shape[axis]):
                        cut = (slice(None),) * axis + (j,)
                        solid[cut] |= ndimage.binary_erosion(ndimage.binary_fill_holes(edge[cut]), iterations=1)
                solid |= shell
                d = np.where(solid, -1, 1) * ndimage.distance_transform_edt(~shell) * STEP
                near = np.abs(d) < 0.028
                cells = low + np.argwhere(near) * STEP
                d[near] = np.where(solid[near], -1, 1) * cKDTree(p).query(cells, workers=4)[0]
                far = np.where(d > 0, np.where(d < 0.028, d, ndimage.distance_transform_edt(d > 0) * STEP), 0) >= ball
                hull = ball - ndimage.distance_transform_edt(~far) * STEP
                field = np.where(hull > 0, np.where(d > 0, hull, np.minimum(d, 1)), hull)
                field = np.where(hull >= ball * 0.98, np.maximum(d, hull), field)
                made = evened(Field(low, field), even)
                put_by(name, low, made.values)
        return made


class Skin:
    """Her very skin in a pose (that of one leg, or all of it): unlike the fields, neither closed nor padded."""

    def __init__(self, D, m, sign=None, step=0.002):
        keep = (D.arm < 0.25) & (D.v[:, 1] < 1.25)
        if sign is not None:
            keep &= D.v[:, 0] * sign > -1e-6
        v, t = dc.pose(D.v, D.w, m), D.tris[keep[D.tris].all(1)]
        self.p, k = dc.scatter(v, t, step)
        n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        self.n = (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12))[k[:, 0] if k.ndim > 1 else k]
        self.tree = cKDTree(self.p)

    def look(self, q):
        """-> how far each point lies off her (negative: in her), and which way is out."""
        d, k = self.tree.query(q, k=20)
        f = np.exp(-((d - d[:, :1]) / 0.004) ** 2)[..., None]
        n = (self.n[k] * f).sum(1)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        return (((q[:, None] - self.p[k]) * n[:, None]).sum(-1) * f[..., 0]).sum(1) / f[..., 0].sum(1), n

    def onto(self, q, level, rounds=4):
        for _ in range(rounds):
            d, n = self.look(q)
            q = q - n * (d - level)[:, None]
        return q


def laid(x, tris, field, level, free, bare, rounds=40, off=None):
    """Points of a mesh laid on a field at `level` where free is 1, spread evenly along it; elsewhere they only keep clear
    of `bare` (the body itself). `free` 0..1. `off` 0..1: how far they do; between her thighs, where there is no room to keep clear, 0."""
    edges = np.unique(np.sort(np.concatenate([tris[:, [0, 1]], tris[:, [1, 2]], tris[:, [2, 0]]]), 1), axis=0)
    n = len(x)
    A = sparse.coo_matrix((np.ones(2 * len(edges)), (np.r_[edges[:, 0], edges[:, 1]], np.r_[edges[:, 1], edges[:, 0]])), (n, n)).tocsr()
    A = sparse.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A
    f = free[:, None]
    y = x.copy()
    for k in range(rounds):
        y = y + ((A @ y) - y) * 0.6 * f
        y = y + (field.onto(y, level, 2) - y) * f
        low = bare.at(y) < level
        y[low] += (bare.onto(y[low], level, 2) - y[low]) * (1 if off is None else off[low, None])
    return y


def sat_band(D, band, below, m, level=0.0062, wide=0.05):
    """The band of a skirt lies on her back and lap when she sits as it does when she stands; what hangs from it (each of `below`,
    its upper `wide` metres) goes with it. Gives both their shape "Sit"."""
    r, c = band.p.shape[:2]
    w = band.w.reshape(-1, band.w.shape[-1])
    x = dc.pose(band.p.reshape(-1, 3), w, m).reshape(r, c, 3)
    main = slice(3, r - 3)
    her = Posed(D, m, "Sit").closed(0.05, 8)
    stands_off = ease(level, level + 0.002, her.at(x[main]))[..., None]  # drawn in, never pushed out into the lap
    move = (her.onto(x[main].reshape(-1, 3), level, 3).reshape(-1, c, 3) - x[main]) * stands_off
    move[..., :] = ndimage.gaussian_filter(move[:, :-1], (3, 5, 0), mode=("nearest", "wrap", "nearest"))[:, np.r_[0:c - 1, 0]]
    move = np.clip(move, -0.03, 0.03)[np.r_[[0] * 3, 0:r - 6, [-1] * 3]]
    band.shapes["Sit"] = dc.unpose((x + move).reshape(-1, 3), w, m).reshape(r, c, 3)
    foot, by = x[-4], move[-4]
    for q in below:
        w = q.w.reshape(-1, q.w.shape[-1])
        y = dc.pose(q.shapes["Sit"].reshape(-1, 3), w, m)
        k = np.repeat(ease(wide, 0.0, q.sv), q.p.shape[1])
        y = y + by[cKDTree(foot).query(y)[1]] * k[:, None]
        q.shapes["Sit"] = dc.unpose(y, w, m).reshape(q.p.shape)
    # her lap pushes the lower edge of the band out to where the cloth sewn to it lies: no gap between the two
    q = below[0]
    head = dc.pose(q.shapes["Sit"].reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)[1]
    at = cKDTree(q.p[1]).query(band.p[-4])[1]
    lack = (head[at] - (x + move)[-4]) - (q.p[1][at] - band.p[-4])
    lack[:-1] = ndimage.gaussian_filter1d(lack[:-1], 4, axis=0, mode="wrap")
    lack[-1] = lack[0]
    way = ease(0.10, 1.0, np.clip((np.arange(r) - 3) / (r - 7), 0, 1))[:, None, None]
    band.shapes["Sit"] = dc.unpose((x + move + lack[None] * way).reshape(-1, 3), band.w.reshape(-1, band.w.shape[-1]), m).reshape(r, c, 3)


def even_front(D, patches, all_poses, seam, level=0.0035, shapes=SHAPES, ball=0.10, even=14, between=False):
    """Gives patches the shapes that keep their front one even panel in every pose. `between`: the seam between the legs only goes with her bones."""
    v, tris, w = gather(patches, True)
    first = np.array([min(k) for k in cKDTree(v).query_ball_point(v, 2e-5)])  # points shared along seams are one
    used, to = np.unique(first, return_inverse=True)
    t = to[tris]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    y, top = v[used][:, 1], v[:, 1].max()
    free = ease(seam - 0.010, seam + 0.025, y) * ease(top, top - 0.030, y)
    z = v[used][:, 2]
    front = z[np.abs(y - seam) < 0.004].max()
    off = 1 - ease(0.045, 0.025, np.abs(v[used][:, 0])) * ease(seam + 0.030, seam + 0.008, y) * ease(front - 0.030, front - 0.060, z) if between else None
    got = {}
    for n, p in shapes.items():  # she sits down in small steps: laid in one go the lap would end up on the seat's side
        way = steps(D, all_poses[p], 9 if n == "Sit" else 3)[1:]
        hold = None if n == "Sit" else off  # seated her thighs press on each other and the cloth with them
        x = v[used]
        for k, m in enumerate(way):
            her = Posed(D, m, p)
            x = laid(dc.pose(x, w[used], m), t, her.closed(ball, even), level, free if hold is None else free * hold, her.closed(0.03, 6), 40 if k == len(way) - 1 else 14, hold)
            if k < len(way) - 1:
                x = dc.unpose(x, w[used], m)
        got[n] = x[to]
    at = 0
    for q in patches:
        head, tail, thick, deep = q.turn
        r, c = q.p.shape[0] - head - tail, q.p.shape[1]
        for n, p in shapes.items():
            x = got[n][at:at + r * c].reshape(r, c, 3)
            whole = turned(x, q.normals(x), thick, deep, tail > 0, head > 0)
            q.shapes[n] = dc.unpose(whole.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), all_poses[p]).reshape(q.p.shape)
        at += r * c
    return patches
