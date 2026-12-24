"""Alters a fitted garment before it is thinned, for tools/build_humans.py: takes parts off, draws sleeves in,
shortens and splits a skirt so it can run and roll, and rehangs its weights. Metres, y up, facing +z."""
import numpy as np


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Cloth:
    """A garment in the making. `skin` is the point of the body under each vertex, `edge` the distance in metres to
    a torn edge (1 = nowhere near one), which the shader frays."""

    def __init__(self, garment, verts, base_verts, weights):
        self.verts, self.tris, self.uvs, self.tri_uvs = verts.copy(), garment.tris, garment.uvs, garment.tri_uvs
        self.skin = (base_verts[garment.refs] * garment.bary[:, :, None]).sum(1)
        self.weights = garment.weights(weights)
        self.edge = np.ones(len(verts))
        self.piece = pieces(len(verts), self.tris)

    KEEP = ("verts", "skin", "weights", "edge", "piece")

    def drop(self, gone):
        """Leaves out every triangle that has a vertex in `gone` (a mask)."""
        k = ~gone[self.tris].any(1)
        self.tris, self.tri_uvs = self.tris[k], self.tri_uvs[k]

    def cut(self, d, where=None):
        """Slices every triangle that crosses d = 0, `where` allows it. The two banks of the cut share nothing."""
        d = np.where(np.abs(d) < 1e-7, 1e-7, d)
        side = d[self.tris] > 0
        cross = side.any(1) & ~side.all(1)
        if where is not None:
            cross &= where[self.tris].all(1)
        tris, tuv = list(map(tuple, self.tris[~cross])), list(map(tuple, self.tri_uvs[~cross]))
        made, made_uv, blend, blend_uv = {}, {}, [], []
        n, m = len(self.verts), len(self.uvs)

        def mid(store, rows, first, a, b, bank, t):
            key = (min(a, b), max(a, b), bank)
            if key not in store:
                store[key] = first + len(rows)
                rows.append((a, b, t))
            return store[key]

        for t, u in zip(self.tris[cross], self.tri_uvs[cross]):
            for bank in (True, False):
                poly, poly_uv = [], []
                for k in range(3):
                    a, b, ua, ub = t[k], t[(k + 1) % 3], u[k], u[(k + 1) % 3]
                    if (d[a] > 0) == bank:
                        poly.append(a)
                        poly_uv.append(ua)
                    if (d[a] > 0) != (d[b] > 0):
                        f = d[a] / (d[a] - d[b])
                        poly.append(mid(made, blend, n, a, b, bank, f))
                        poly_uv.append(mid(made_uv, blend_uv, m, ua, ub, bank, f))
                for k in range(1, len(poly) - 1):
                    tris.append((poly[0], poly[k], poly[k + 1]))
                    tuv.append((poly_uv[0], poly_uv[k], poly_uv[k + 1]))
        self.tris, self.tri_uvs = np.array(tris), np.array(tuv)
        if blend:
            a, b, f = np.array([r[0] for r in blend]), np.array([r[1] for r in blend]), np.array([r[2] for r in blend])
            for name in self.KEEP:
                x = getattr(self, name)
                g = f.reshape(-1, *[1] * (x.ndim - 1))
                setattr(self, name, np.concatenate([x, x[a] if name == "piece" else x[a] * (1 - g) + x[b] * g]))
            a, b, f = np.array([r[0] for r in blend_uv]), np.array([r[1] for r in blend_uv]), np.array([r[2] for r in blend_uv])
            self.uvs = np.concatenate([self.uvs, self.uvs[a] * (1 - f[:, None]) + self.uvs[b] * f[:, None]])
        # which bank each vertex is on: the new ones know, the old ones by their own d
        bank = np.concatenate([d > 0, np.array([k[2] for k in made], bool)]) if made else d > 0
        return bank


def pieces(count, tris):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    i = np.concatenate([tris[:, 0], tris[:, 1]])
    j = np.concatenate([tris[:, 1], tris[:, 2]])
    return connected_components(coo_matrix((np.ones(len(i)), (i, j)), (count, count)), directed=False)[1]


KNOWN = {"from", "kind", "tris", "drop", "least", "unrope", "hollow", "hang", "uncape", "cape", "sleeveless", "hug", "sleeve", "droop", "below", "above", "bald", "skirt", "follow"}
PAINT = {"size", "albedo", "normal", "empty", "share", "gain", "colour", "tint", "bump", "light", "rough", "cut", "texture", "border", "thick", "floor", "flip", "gamma", "rough_var"}


def alter(cloth, spec, joints, bones):
    odd = set(spec) - KNOWN - PAINT
    if odd:
        raise KeyError(f"a garment is to be altered in a way nobody knows: {sorted(odd)}")
    ix = {n: k for k, n in enumerate(bones)}
    if "uncape" in spec or "cape" in spec:  # the robe's shoulder piece, off or alone
        size = np.bincount(cloth.piece[cloth.tris[:, 0]], minlength=cloth.piece.max() + 1)
        low = np.array([cloth.verts[cloth.piece == p][:, 1].min() if size[p] else 9 for p in range(len(size))])
        is_cape = (size > 2000) & (low > 1.25)
        cloth.drop(is_cape[cloth.piece] if "uncape" in spec else ~is_cape[cloth.piece])
    for box in spec.get("drop", []):  # whole pieces that fit inside a box, e.g. the rope
        lo, hi = np.array(box[0]), np.array(box[1])
        for p in np.unique(cloth.piece):
            mine = cloth.piece == p
            if (cloth.verts[mine] >= lo).all() and (cloth.verts[mine] <= hi).all():
                cloth.drop(mine)
    if "least" in spec:  # laces and buckles that a figure of the crowd has no triangles for
        size = np.bincount(cloth.piece[cloth.tris[:, 0]], minlength=cloth.piece.max() + 1)
        cloth.drop(size[cloth.piece] < spec["least"])
    if "unrope" in spec:  # whatever small thing is tied round the waist
        for p in np.unique(cloth.piece):
            v = cloth.verts[cloth.piece == p]
            if abs(v[:, 0].mean()) < 0.15 and np.ptp(v[:, 1]) < 0.35 and 0.8 < v[:, 1].mean() < 1.25:
                cloth.drop(cloth.piece == p)
    if "sleeveless" in spec:
        mid = np.array([abs(cloth.verts[cloth.piece == p][:, 0].mean()) for p in range(cloth.piece.max() + 1)])
        cloth.drop(mid[cloth.piece] > 0.15)
    if "hug" in spec:
        hug(cloth, *spec["hug"])
    if "hang" in spec:
        hang(cloth, spec["hang"], ix)
    if "hollow" in spec:  # a shirt that is only seen at neck and arms is not there under the breast of the coat
        cloth.drop((np.abs(cloth.verts[:, 0]) < spec["hollow"][0]) & (cloth.verts[:, 1] < spec["hollow"][1]))
    if "sleeve" in spec:
        sleeves(cloth, spec["sleeve"], joints)
    if "droop" in spec:
        droop(cloth, spec["droop"], joints)
    if "below" in spec:  # what a robe hides for good
        cloth.drop(cloth.verts[:, 1] > spec["below"])
    if "above" in spec:  # and what a boot does
        cloth.drop(cloth.verts[:, 1] < spec["above"])
    if "bald" in spec:
        bald(cloth, spec["bald"], joints)
    if "skirt" in spec:
        skirt(cloth, spec["skirt"], joints, ix)
    return cloth


def hug(c, share, above):
    """Lies closer to the body above a height, so what is worn over it has room."""
    k = 1 - (1 - share) * ease(above - 0.06, above + 0.06, c.verts[:, 1])
    c.verts = c.skin + (c.verts - c.skin) * k[:, None]


def hang(c, share, ix):
    """Lets the body of a close garment fall from the breast and the shoulder blades instead of following the waist."""
    v = c.verts
    arm = c.weights[:, [k for n, k in ix.items() if n.startswith(("UpperArm", "LowerArm", "Wrist"))]].sum(1)
    mid = v[(arm < 0.3) & (np.abs(v[:, 1] - 1.2) < 0.1), 2].mean()
    th, r = np.arctan2(v[:, 0], v[:, 2] - mid), np.hypot(v[:, 0], v[:, 2] - mid)
    ys, ts = np.linspace(1.42, 1.02, 21), np.linspace(-np.pi, np.pi, 37)
    a = np.argmin(np.abs(v[:, 1][:, None] - ys), 1)
    b = np.argmin(np.abs(th[:, None] - ts), 1) % 36
    t = np.zeros((21, 36))
    k = (arm < 0.3) & (v[:, 1] < 1.43) & (v[:, 1] > 1.01)
    np.maximum.at(t, (a[k], b[k]), r[k])
    for _ in range(3):
        t = np.maximum(t, np.where(t == 0, np.maximum(np.roll(t, 1, 1), np.roll(t, -1, 1)), 0))
    t = np.maximum.accumulate(t, 0)
    for _ in range(4):
        t = np.maximum(t, 0.4 * t + 0.3 * (np.roll(t, 1, 1) + np.roll(t, -1, 1)))
    from scipy.ndimage import map_coordinates
    want = map_coordinates(t, [np.interp(-v[:, 1], -ys, np.arange(21)), (th + np.pi) / (2 * np.pi) * 36], order=1, mode="grid-wrap")
    use = share * (1 - ease(0.2, 0.6, arm)) * ease(1.40, 1.30, v[:, 1]) * ease(1.05, 1.13, v[:, 1])
    grown = np.maximum(want, r) * use + r * (1 - use)
    c.verts = np.stack([grown * np.sin(th), v[:, 1], mid + grown * np.cos(th)], 1)


def sleeves(c, spec, joints):
    """Draws the forearm of a wide sleeve in, as if bound, and ends it short of the hand."""
    for s, sign in (("L", 1), ("R", -1)):
        el, wr = joints[f"LowerArm.{s}"], joints[f"Wrist.{s}"]
        axis = (wr - el) / np.linalg.norm(wr - el)
        along = (c.verts - el) @ axis / np.linalg.norm(wr - el)
        arm = (c.verts[:, 0] * sign > 0.2) & (c.verts[:, 1] > 1.0) & (c.piece != np.bincount(c.piece).argmax())
        k = np.where(arm, ease(-0.15, 0.45, along), 0) * (1 - spec["share"])
        c.verts = c.verts + (c.skin - c.verts) * k[:, None]
        if "end" in spec:  # torn off there
            left = np.where(arm, (spec["end"] - along) * np.linalg.norm(wr - el), 1.0)
            c.drop(left < 0)
            c.edge = np.minimum(c.edge, np.maximum(left, 0))


def droop(c, spec, joints):
    """A pointed hood lies against the back of the head instead of standing out behind it."""
    h, off = joints["Head"], c.verts - c.skin
    d = np.linalg.norm(off, axis=1)
    back = ease(h[2] + 0.03, h[2] - 0.07, c.verts[:, 2]) * ease(h[1] - 0.08, h[1] + 0.05, c.verts[:, 1])
    less = np.where(d > spec["near"], spec["near"] + (d - spec["near"]) * spec["share"], d)
    c.verts = c.skin + off * (1 + (less / np.maximum(d, 1e-6) - 1) * back)[:, None]


def bald(c, spec, joints):
    """Hair a hood hides is not there to poke through it."""
    h = joints["Head"]
    c.drop((c.verts[:, 2] < h[2] + spec["behind"]) | (c.verts[:, 1] < h[1] - 0.02))


def follow(c, other, above):
    """Hangs from the bones the way the cloth over it does, so the two never cross."""
    from scipy.spatial import cKDTree
    used = np.unique(other.tris)
    w = other.weights[used[cKDTree(other.skin[used]).query(c.skin, k=4)[1]]].mean(1)
    k = ease(above - 0.10, above + 0.04, c.verts[:, 1])[:, None]
    c.weights = c.weights * (1 - k) + w * k


def skirt(c, spec, joints, ix):
    """Cuts the skirt at the knee and up the middle, front and back, and gives each half to its own leg."""
    trunk = c.piece == np.bincount(c.piece[c.tris[:, 0]]).argmax()
    for name, z in (("front", 1), ("back", -1)):
        top = spec[name]
        c.cut(np.where(trunk, c.verts[:, 1] - top, 1.0))
        trunk = c.piece == c.piece[np.argmax(trunk)]
    ang = lambda v: np.arctan2(v[:, 0], v[:, 2])
    line = lambda v: spec["hem"] + 0.022 * np.sin(2 * ang(v) + 0.8) + 0.014 * np.sin(5 * ang(v) + 2.0)
    bank = c.cut(np.where(trunk, c.verts[:, 1] - line(c.verts), 1.0))
    c.drop(~bank)
    trunk = c.piece == c.piece[np.argmax(trunk)]
    mid = c.verts[:, 2].copy() - joints["UpperLeg.L"][2]
    side = np.sign(c.verts[:, 0])
    for name, z in (("front", 1), ("back", -1)):
        top = spec[name]
        zone = trunk & (c.verts[:, 1] <= top + 1e-6) & (c.verts[:, 2] * z > 0)
        grown = c.cut(np.where(trunk, c.verts[:, 0], 1.0), zone)
        fresh = len(grown) - len(side)
        side = np.concatenate([side, np.where(grown[len(side):], 1.0, -1.0)]) if fresh else side
        trunk = c.piece == c.piece[np.argmax(trunk)]
        near = trunk & (c.verts[:, 1] <= top + 1e-6) & (c.verts[:, 2] * z > 0)
        c.edge = np.where(near, np.minimum(c.edge, np.abs(c.verts[:, 0]) + 0.35 * ease(top - 0.05, top, c.verts[:, 1])), c.edge)
    c.edge = np.where(trunk, np.minimum(c.edge, np.maximum(c.verts[:, 1] - line(c.verts), 0)), c.edge)
    v = c.verts
    # weights: hips above, the thigh of its own side below, only a little of the shin
    y = v[:, 1]
    open_top = np.where(v[:, 2] > 0, spec["front"], spec["back"])
    leg = ease(spec["top"], spec.get("rides", open_top - 0.02), y)
    # shut at its top, the slit opens downwards to a point, not to a box
    apart = ease(open_top, open_top - 0.24, y)
    width = 0.05 + 0.09 * ease(open_top - 0.10, spec["top"], y)
    left = np.clip((v[:, 0] / width * (1 - apart) + side * apart) * 0.5 + 0.5, 0, 1)
    left = left * left * (3 - 2 * left)
    knee = joints["LowerLeg.L"][1]
    shin = ease(knee + 0.05, knee - 0.12, y) * np.where(v[:, 2] - joints["LowerLeg.L"][2] < 0, 0.7, 0.3)
    w = np.zeros_like(c.weights)
    for s, share in (("L", left), ("R", 1 - left)):
        w[:, ix[f"UpperLeg.{s}"]] = leg * share * (1 - shin)
        w[:, ix[f"LowerLeg.{s}"]] = leg * share * shin
    w[:, ix["Body"]] = 1 - leg
    use = np.where(trunk, ease(spec["top"] + 0.10, spec["top"] - 0.02, y), 0)[:, None]
    c.weights = c.weights * (1 - use) + w * use
    # nothing of the leg may be nearer the air than the cloth over it
    off = c.verts - c.skin
    d = np.linalg.norm(off, axis=1)
    lack = np.where(trunk & (y < 1.12), np.clip(spec.get("room", 0.014) - d, 0, None), 0)
    c.verts = c.verts + off / np.maximum(d, 1e-6)[:, None] * lack[:, None]
