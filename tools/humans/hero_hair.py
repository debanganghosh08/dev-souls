"""Hair of the women seen close: combed from a parting, held out by its own fullness, falling over or behind the shoulders and never
into them. It falls in clumps: every clump has one line and one wave, and all its cards follow them - a wide dark one close to the
head, several lighter ones on top, now and then a loose hair - so that the whole reads as big soft waves. Every card is a picture
of many hairs (hero_strands.py). Millimetres of the face (heroine.O). What one woman wears: hero_hairs.json."""
import json
import os
from types import SimpleNamespace as Bag

import numpy as np
from hero_strands import COLUMNS
from realistic import HEAD, unit
from scipy import ndimage as nd
from scipy.interpolate import PchipInterpolator
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from tailor import ease

BOOK = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "hero_hairs.json"), encoding="utf8"))

M = 200  # points of a line before it is thinned out
SKULL, AXES = np.array([0, 28.0, -78.0]), np.array([75.0, 92.0, 98.0])
AXIS_Z = -72.0
MOST = 47900  # triangles of a main woman's hair seen from near; with the closed shell under it (2,016) under fifty thousand
MOST_B = 14000  # and from 4 to 12 m: the whole woman, dressed, stays under 48,000 there
OPEN_AT = [-300, -190, -120, -60, 20, 46, 60, 100]
LEVELS = [-480, -330, -240, -150, -70, 0, 60, 105, 140]  # heights at which "side" and "back" say how far the hair stands off


def hairline(p):
    """How far inside the hair a point of the scalp lies, in mm; below 0: skin."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    front = y - (53.5 - 2.6 * np.exp(-((p[:, 0] - 4) / 8) ** 2) - 0.0066 * x ** 2 - 0.55 * np.clip(x - 38, 0, 99) + 0.8 * np.sin(p[:, 0] / 6.1 + 0.8) + 0.5 * np.sin(p[:, 0] / 2.9))  # a soft arch, a little lower in the middle
    behind = np.minimum(-58 - (z + 0.25 * np.clip(y - 20, -60, 40)), (y + 52 - 0.55 * (z + 100)) * 0.8)
    ear = np.sqrt(((x - 74) / 14) ** 2 + ((y + 26) / 36) ** 2 + ((z + 78) / 24) ** 2)  # and none on the ear
    return np.maximum(front, np.minimum(behind, (ear - 1.0) * 22))


def folk_line(p):
    """The same for the women of the Vale: their faces are painted (folk_face.py) and their hair is cut (folk_hair.py) after this one."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    front = y - (52.0 - 2.5 * np.exp(-(x / 11) ** 2) + 1.5 * np.exp(-((x - 26) / 9) ** 2) - 0.0052 * x ** 2 - 0.9 * np.clip(x - 40, 0, 99))
    behind = np.minimum(-58 - (z + 0.25 * np.clip(y - 20, -60, 40)), (y + 52 - 0.55 * (z + 100)) * 0.8)
    ear = np.sqrt(((x - 74) / 14) ** 2 + ((y + 26) / 36) ** 2 + ((z + 78) / 24) ** 2)
    return np.maximum(front, np.minimum(behind, (ear - 1.0) * 22))


def rim(p, spec):
    """Where the hairs themselves begin: before the ears a soft, uneven line a few mm behind the painted one, never drawn with a ruler."""
    if "rim" not in spec:
        return folk_line(p)
    x, seed = p[:, 0], spec.get("seed", 7)
    much, peak, corner = spec["rim"]
    off = much * (0.9 + 0.55 * np.sin(x / 7.9 + seed) + 0.35 * np.sin(x / 3.7 + 2.1 * seed) + 0.25 * np.sin(x / 17.0 + 0.7 * seed))
    off = off - peak * np.exp(-((x - spec["part"] * 0.6) / 9.0) ** 2) + corner * np.exp(-((np.abs(x) - 33) / 11.0) ** 2)
    return hairline(p) - off * ease(5, 30, p[:, 1])


def body_of(her):
    """Where hair cannot go: her skin, and as much again as cloth is thick."""
    if hasattr(her, "body"):  # folk_hair.py brings its own
        return her.body
    w = her.woman
    v = (w.v - her.place([[0, 0, 0]])) / HEAD * 1e3
    n = her.mesh.normals(w.v)
    k = v[:, 1] > -640
    k[w.verts_of("ear", "lids", "mouth_low", "mouth_up")] = False  # hair is led round the ear (Comb.strands)
    x, y, z = her.head.p.T
    k &= ((np.abs(x) - 74) / 14) ** 2 + ((y + 26) / 36) ** 2 + ((z + 78) / 24) ** 2 > 1
    return v[k], n[k], w.w[k]


class Comb:
    def __init__(self, her, spec):
        self.s = spec
        self.v, self.n, self.w = body_of(her)
        self.tree = cKDTree(self.v)
        self.hold = None  # heights, and how far from the head the outline lies there
        m = her.mesh
        face = np.nonzero(her.part[m.face_of] == "face")[0]
        q = her.head.p
        mid = q[m.tris[face]].mean(1)
        inside = rim(mid, spec)
        a, b, c = (q[m.tris[face, k]] for k in range(3))
        far, out = self.hull(mid)
        ok = (inside > 0) & ((unit(np.cross(b - a, c - a)) * out).sum(1) > 0.5) & (np.abs(far) < 25)  # nothing grows inside the ear
        face, inside = face[ok], inside[ok]
        q = her.face
        a, b, c = (q[m.tris[face, k]] for k in range(3))
        nor = np.cross(b - a, c - a)
        self.roots = Bag(a=a, b=b, c=c, n=unit(nor), area=np.linalg.norm(nor, axis=1), edge=inside)

    def coat(self, x, y, front):
        """How far forward (or back) the figure reaches at a place on her breast or back."""
        if not hasattr(self, "_coat"):
            gx, gy = np.arange(-210, 211, 15.0), np.arange(-620, -139, 15.0)
            t = cKDTree(self.v[:, :2])
            near = t.query_ball_point(np.stack(np.meshgrid(gx, gy, indexing="ij"), -1).reshape(-1, 2), 13)
            z = np.array([[self.v[i, 2].max(), self.v[i, 2].min()] if i else [np.nan] * 2 for i in near]).reshape(len(gx), len(gy), 2)
            for a in range(len(gx)):  # above the shoulder: as at its top
                for k in range(2):
                    col = z[a, :, k]
                    ok = np.isfinite(col)
                    z[a, :, k] = np.interp(gy, gy[ok], col[ok]) if ok.any() else np.nan
            z = np.where(np.isfinite(z), z, -80.0)
            for _ in range(3):
                z[1:-1] = (z[:-2] + 2 * z[1:-1] + z[2:]) / 4
            self._coat = gx, gy, z
        gx, gy, z = self._coat
        i, j = np.clip(np.round((x - gx[0]) / 15).astype(int), 0, len(gx) - 1), np.clip(np.round((np.minimum(y, -215) - gy[0]) / 15).astype(int), 0, len(gy) - 1)
        return np.where(front, z[i, j, 0], z[i, j, 1])

    def outward(self, g):
        """The way out of the hair at every point of a line: that of the round of her head, and on breast and back her own."""
        out = smooth(self.hull(g.reshape(-1, 3))[1].reshape(g.shape).copy(), 6)
        low = ease(-120, -260, g[..., 1])[..., None]
        return unit(smooth(out * (1 - low) + self.n[self.tree.query(g.reshape(-1, 3))[1]].reshape(g.shape) * low, 10))

    def pick(self, rng, count, weight=None, spread=1):
        """Roots on the scalp; with `spread` they are the best spaced among that many times as many."""
        if spread > 1:
            p, n, e = self.pick(rng, count * spread, weight)
            took = [0]
            far = np.linalg.norm(p - p[0], axis=1)
            while len(took) < count:
                took.append(int(np.argmax(far)))
                far = np.minimum(far, np.linalg.norm(p - p[took[-1]], axis=1))
            took = rng.permutation(took)
            return p[took], n[took], e[took]
        r = self.roots
        w = r.area * (1 if weight is None else weight(r))
        k = rng.choice(len(w), count, p=w / w.sum())
        u = rng.random((count, 2))
        u[u.sum(1) > 1] = 1 - u[u.sum(1) > 1]
        return r.a[k] + u[:, :1] * (r.b - r.a)[k] + u[:, 1:] * (r.c - r.a)[k], r.n[k], r.edge[k]

    def hull(self, p):
        """Way out from the head and the column of hair round the neck: distance and direction."""
        d = p - SKULL
        e = d / AXES
        r = np.linalg.norm(e, axis=1)
        out = unit(e / AXES)
        far = (r - 1) * np.linalg.norm(d, axis=1) / np.maximum(r, 1e-6)
        c = np.stack([p[:, 0], np.zeros(len(p)), p[:, 2] - AXIS_Z], 1)
        ax = np.array([72.0, 1, 82.0])
        f = c / ax
        rc = np.linalg.norm(f, axis=1)
        oc = unit(f / ax * [1, 0, 1])
        fc = (rc - 1) * np.linalg.norm(c, axis=1) / np.maximum(rc, 1e-6)
        k = ease(28, -25, p[:, 1])[:, None]
        return far * (1 - k[:, 0]) + fc * k[:, 0], unit(out * (1 - k) + oc * k)

    def full(self, p):
        """How far the outermost hair stands off there."""
        s = self.s
        y = p[:, 1]
        th = np.abs(np.degrees(np.arctan2(p[:, 0], p[:, 2] - AXIS_Z)))
        side = np.interp(y, LEVELS, s["side"])
        back = np.interp(y, LEVELS, s["back"])
        k = ease(100, 165, th)
        return (side * (1 - k) + back * k) * (1 - s.get("close", 0.72) * ease(-55, 0, p[:, 2]) * ease(20, 45, y)) * (1 - s.get("under", 0.0) * ease(35, 90, y) * ease(-105, -60, p[:, 2]))  # and close over the forehead, and on top under what is swept over it

    def side(self, p, rng):
        """1: it falls to her left of the parting, which is never a clean line."""
        part = np.where(p[:, 2] > -110, self.s["part"], self.s["part"] * ease(-150, -110, p[:, 2]))
        return np.where(p[:, 0] > part + rng.normal(0, 1, len(p)) * self.s.get("mess", 3.0), 1.0, -1.0)

    def round(self, p0, side, rng, first=None):
        """Where round the head every lock comes down, in degrees: the foremost roots next to the face, the hindmost in the nape."""
        at, phi = np.abs(np.arctan2(p0[:, 0] - self.s["part"] * 0.6, p0[:, 2] + 40)) + rng.normal(0, 0.10, len(p0)), np.zeros(len(p0))
        for k in (1, -1):
            mine = np.nonzero(side == k)[0]
            rank = np.empty(len(mine))
            rank[np.argsort(at[mine])] = (np.arange(len(mine)) + 0.5) / max(len(mine), 1)
            phi[mine] = np.interp(rank, [0, 1], first or self.s.get("round", [60, 178]))
        return phi

    def ways(self, p0, side, layer, rng, first=None, swoop=None, phi=None, shift=None):
        """The middle line of every lock, laid by hand as it were: over the head on the round of the hair to the height of her ears,
        each at its own place round the head, then down before the shoulder or behind it. -> (locks, M, 3) from root to floor"""
        s, n = self.s, len(p0)
        lay = layer[:, None]
        e0 = (p0 - SKULL) / AXES
        far0 = self.hull(p0)[0]
        phi = self.round(p0, side, rng, first) if phi is None else phi
        a = np.radians(phi)
        e1 = unit(np.stack([np.sin(a) * side, np.full(n, -0.36), np.cos(a)], 1))
        d0 = unit(e0)
        between = np.arccos(np.clip((d0 * e1).sum(1), -1, 1))[:, None]
        t = np.linspace(0, 1, 40)[None]
        d = (np.sin((1 - t) * between)[..., None] * d0[:, None] + np.sin(t * between)[..., None] * e1[:, None]) / np.maximum(np.sin(between), 1e-4)[..., None]
        ahead = (ease(-70, 0, p0[:, 2]) * ease(20, 50, p0[:, 1]))[:, None]
        ahead = ahead if swoop else ahead * (0.35 + 0.65 * ease(6, 34, np.abs(p0[:, 0] - s["part"])))[:, None]
        rise = np.sin(np.pi * t ** 0.75) * ahead * (swoop or s.get("swoop", 0.45))
        d = unit(d + rise[..., None] * np.array([0, 1.0, -0.55]))
        base = SKULL + d * AXES
        full = self.full(base.reshape(-1, 3)).reshape(n, -1) * lay
        # flat on the head for the first three centimetres, then it lifts
        way = t * between * 95
        g = ease(s.get("flat_for", 26), s.get("flat_for", 26) + s.get("lifts_in", 60), way)
        g = np.maximum(g, ease(0.55, 1.0, t))
        off = far0[:, None] * (1 - g) + np.maximum(full, 3.0) * g - 2.0 * (1 - g)
        over = base + unit(d / AXES) * off[..., None]
        # down from there
        y = np.linspace(over[:, -1, 1], -640, 90, axis=1)[:, 1:]
        front = phi < s.get("before", 84)
        gx = np.where(front, np.interp(phi, [s.get("round", [45])[0], s.get("before", 84)], s.get("front_x", [58, 128])), np.interp(phi, [s.get("before", 84), 180], [s.get("back_x", 165), 0])) + (rng.normal(0, 7, n) if shift is None else shift)
        gx = gx[:, None] * (1 - s.get("taper", 0.28) * ease(-260, -540, y)) * side[:, None]
        clear = s.get("clear", 13) + 26 * lay
        coat = self.coat(gx.ravel(), y.ravel(), np.repeat(front, y.shape[1])).reshape(y.shape)
        gz = coat + np.where(front, 1, -1)[:, None] * clear
        flat = np.stack([np.zeros(y.size), y.ravel(), np.full(y.size, -300.0)], 1)
        flat[:, 0], flat[:, 2] = np.repeat(np.sin(a) * side, y.shape[1]) * 100, np.repeat(np.cos(a), y.shape[1]) * 100 + AXIS_Z
        r = 74 + self.full(flat).reshape(y.shape) * lay
        cx, cz = np.sin(a)[:, None] * side[:, None] * r, AXIS_Z + np.cos(a)[:, None] * r
        k = np.where(front[:, None], ease(-35, s.get("rests", -225), y), ease(-20, s.get("rests_behind", s.get("rests", -225)), y))
        x, z = cx * (1 - k) + gx * k, cz * (1 - k) + gz * k
        fade = ease(over[:, -1:, 1] - 90, over[:, -1:, 1], y)
        x, z = x + (over[:, -1:, 0] - cx[:, :1]) * fade, z + (over[:, -1:, 2] - cz[:, :1]) * fade
        way = np.concatenate([over, np.stack([x, y, z], 2)], 1)
        return smooth(even(way, 160), 14)


def even(p, m, weight=None):
    """The same lines with m points, evenly spread (or closer together where `weight` is high)."""
    seg = np.linalg.norm(np.diff(p, axis=1), axis=2)
    if weight is not None:
        seg = seg * (weight[:, 1:] + weight[:, :-1]) / 2
    run = np.concatenate([np.zeros((len(p), 1)), np.cumsum(seg, 1)], 1)
    out = np.empty((len(p), m, p.shape[2]))
    for i in range(len(p)):
        at = np.linspace(0, run[i, -1], m)
        for k in range(p.shape[2]):
            out[i, :, k] = np.interp(at, run[i], p[i, :, k])
    return out


def cut(p, length, m):
    """The first `length` mm of every line, as m even points."""
    run = np.concatenate([np.zeros((len(p), 1)), np.cumsum(np.linalg.norm(np.diff(p, axis=1), axis=2), 1)], 1)
    out = np.empty((len(p), m, 3))
    for i in range(len(p)):
        at = np.linspace(0, min(length[i], run[i, -1]), m)
        for k in range(3):
            out[i, :, k] = np.interp(at, run[i], p[i, :, k])
    return out


def smooth(a, rounds=3):
    for _ in range(rounds):
        a[:, 1:-1] = (a[:, :-2] + 2 * a[:, 1:-1] + a[:, 2:]) / 4
    return a


def shell(comb, spec):
    """What lies under the curls: one closed dark cloth of hair from the parting over the head and down behind (or before) the
    shoulders. No card is needed to hide skull, neck and back; and it alone casts the shadow of the hair, at every distance."""
    s = spec.get("shell", {})
    lines, rows, lay = s.get("lines", 26), s.get("rows", 30), s.get("layer", 0.30)
    out, wide = [], comb.s.get("back_x", 165)
    comb.s = {**spec, "back_x": min(wide, s.get("back_x", 122))}  # never beside the locks that hang over it
    for hand in (1.0, -1.0):
        z = np.interp(np.linspace(0, 1, lines), [0, 0.55, 1], [s.get("front", 8.0), -80.0, -150.0])
        x = np.full(lines, spec["part"] * 1.0) * ease(-160, -110, z) - hand * 2.5  # each lies a little over the other
        # up on the skull, where the parting runs
        p0 = np.stack([x, np.full(lines, 95.0), z], 1)
        for _ in range(12):
            f, o = comb.hull(p0)
            p0 = p0 - o * [0, 1, 0] * f[:, None] / np.maximum(o[:, 1:2], 0.3)
            p0[:, 2] = z
        mesh = cKDTree(comb.roots.a)
        near = mesh.query(p0)[1]
        p0 = p0 + (comb.roots.a[near] - p0) * [0, 1, 0] + [0, 1.0, 0]
        phi = np.interp(np.linspace(0, 1, lines), [0, 1], s.get("round", [80, 180]))
        g = cut(comb.ways(p0, np.full(lines, hand), np.full(lines, lay), np.random.default_rng(1), phi=phi, swoop=s.get("swoop", 0.3)), np.interp(phi, [80, 120, 180], s.get("length", [430, 520, 560])), 400 if s.get("crown", 0) else rows)
        near_ = s.get("crown", 0)
        f = np.linspace(0, 1, rows) if not near_ else np.concatenate([np.linspace(0, 190 / 540, near_, endpoint=False), np.linspace(190 / 540, 1, rows - near_)])  # a round outline needs close rows on the crown
        g = g[:, np.round(f * 399).astype(int)] if near_ else g
        flat = g.reshape(-1, 3)  # low over the crown, so that no lock begins beneath it
        far, way = comb.hull(flat)
        g = (flat - way * (np.maximum(far - 1.5, 0) * 0.78 * ease(5, 62, flat[:, 1]))[:, None]).reshape(g.shape)
        if "arch" in spec:  # under one round over the head it stands so high that no sky is seen between the locks
            flat = g.reshape(-1, 3)
            far, way = comb.hull(flat)
            back = ease(*spec["arch"], flat[:, 2])
            high = s.get("high", 22.0) * np.maximum(back, ease(3, 26, np.abs(flat[:, 0] - spec["part"]))) * np.repeat(0.55 + 0.45 * ease(0, -32, z - z[0]), rows) * np.where(np.tile(np.arange(rows), lines) == 0, 0.6 + 0.3 * back, 1)  # low where it begins, or its edge would show
            high = high * (1 + s.get("broad", 0.0) * ease(8, 50, np.abs(flat[:, 0])) * ease(150, 60, np.abs(flat[:, 0])))
            g = (flat + way * (np.maximum(high - far, 0) * ease(52, 88, flat[:, 1]))[:, None]).reshape(g.shape)
        comb.over = getattr(comb, "over", {}) | {hand: g}
        n = comb.hull(g.reshape(-1, 3))[1].reshape(g.shape)
        t = unit(np.gradient(g, axis=1))
        a = (np.arange(lines - 1)[:, None] * rows + np.arange(rows - 1)[None]).ravel()
        q = g.reshape(-1, 3)
        a = a[np.maximum(np.linalg.norm(q[a] - q[a + rows], axis=1), np.linalg.norm(q[a + 1] - q[a + 1 + rows], axis=1)) < 70]  # it parts over the shoulder
        tris = np.concatenate([np.stack([a, a + 1, a + rows + 1], 1), np.stack([a, a + rows + 1, a + rows], 1)])
        u = np.repeat(np.abs(np.arange(lines) * 0.5 % 4 - 2) * 0.95 + 0.05, rows) / COLUMNS  # strands of the two close columns, to and fro
        sag = ease(30, -60, g[..., 1])  # beside the neck it is only the dark behind the curls
        light = np.clip(0.50 - 0.34 * sag, 0.1, 1) * np.ones((lines, rows))
        crest = ease(*s.get("striped", (5, 84)), g[..., 1]) * float("arch" in spec)  # on top it is hair like the locks over it, so that these are no comb before the sky
        light = light + s.get("crest", 0.32) * crest
        solid = np.where(f < s.get("solid", 0.80), 6.0, 1.2)[None] * np.ones((lines, 1))
        if "arch" in spec:  # it begins thin, among the hairs at the brow: no dark edge
            solid = np.minimum(solid, np.interp(np.arange(lines), [0, 1, 2], [0.7, 1.7, 6.0])[:, None])
        solid[:2, f > 0.45] = np.array([[0.5], [1.2]])  # no straight edge beside the neck
        out.append(Bag(v=q, n=n.reshape(-1, 3), t=unit(np.cross(t, n)).reshape(-1, 3), uv=np.stack([u.ravel(), np.tile(0.15 + 0.80 * f, lines)], 1), tris=tris, light=light.ravel(), dense=np.where(crest > 0.02, np.minimum(solid, 2.9 + 3.1 * ease(100, 128, g[..., 1])), solid).ravel(), hue=np.zeros(lines * rows), low=np.zeros(lines * rows), odd=np.zeros(lines * rows), arc=np.zeros(lines * rows)))
    comb.s = spec
    return out


def one_line(of, *all_):
    """From the crown to the jaw the outline is one round: where it is narrower than a line drawn over it, all hair there moves outward,
    the more the further out it lies. The brow is left as it is."""
    p = np.concatenate([b.v for b in of]) - [0, 0, AXIS_Z]
    r, th = np.hypot(p[:, 0], p[:, 2]), np.degrees(np.arctan2(p[:, 0], p[:, 2]))
    ys, az = np.arange(-120.0, np.percentile(p[:, 1], 99.7), 6.0), np.arange(-180, 180, 15.0)
    wide = np.zeros((len(az), len(ys)))
    for i, a in enumerate(az):
        near = np.abs((th - a + 180) % 360 - 180) < 14
        for k, y in enumerate(ys):
            q = r[near & (np.abs(p[:, 1] - y) < 7)]
            wide[i, k] = np.percentile(q, 95) if len(q) > 12 else 1.0
    wide = nd.gaussian_filter(wide, [0.6, 0.8], mode=["wrap", "nearest"])
    full = wide.copy()
    for i in range(len(az)):  # the least line over it that is nowhere hollow
        for k in range(len(ys)):
            for a in range(k):
                b = np.arange(k + 1, len(ys))
                if len(b):
                    full[i, k] = max(full[i, k], (wide[i, a] + (wide[i, b] - wide[i, a]) * (ys[k] - ys[a]) / (ys[b] - ys[a])).max())
    more = nd.gaussian_filter(np.clip(full / np.maximum(wide, 25), 1, 1.2), [0.8, 1.0], mode=["wrap", "nearest"]) - 1
    look = lambda t, th, y: nd.map_coordinates(t, [((th + 180) / 15) % len(az), np.clip((y - ys[0]) / 6.0, 0, len(ys) - 1)], order=1, mode="grid-wrap")
    for b in {id(b): b for parts in all_ for b in parts}.values():
        x, z = b.v[:, 0], b.v[:, 2] - AXIS_Z
        far, a = np.hypot(x, z), np.degrees(np.arctan2(x, z))
        k = 1 + look(more, a, b.v[:, 1]) * ease(0.35, 0.75, far / np.maximum(look(wide, a, b.v[:, 1]), 25)) * ease(35, 70, np.abs(a)) * ease(-115, -85, b.v[:, 1])
        most = look(full, a, b.v[:, 1]) * (1.02 + 0.06 * ease(0, -60, b.v[:, 1])) + 200 * ease(-95, -125, b.v[:, 1]) + 200 * ease(70, 35, np.abs(a))
        k = (far * k - soft(far * k, most, 4.0)) / np.maximum(far, 1e-3)  # and above the cheek nothing sticks out of it
        b.v = np.stack([x * k, b.v[:, 1], z * k + AXIS_Z], 1)


def settled(under, of, *all_):
    """On the round of the head the locks lie close on each other: where one would stand off its neighbours before the sky, it comes down
    to them. The outline itself stays."""
    v, n = np.concatenate([b.v for b in under]), np.concatenate([b.n for b in under])
    shell_ = cKDTree(v)

    def above(p):  # the place on the shell, the way out, how high over it
        gap, i = shell_.query(p, k=4)
        w = 1 / np.maximum(gap, 0.5) ** 2
        w = (w / w.sum(1, keepdims=True))[..., None]
        out = unit((n[i] * w).sum(1))
        high = ((p - (v[i] * w).sum(1)) * out).sum(1)
        return p - out * high[:, None], out, high

    p = np.concatenate([b.v for b in of])
    foot, _, high = above(p[p[:, 1] > 25])
    ground = cKDTree(foot)
    some = foot[np.random.default_rng(3).choice(len(foot), min(2500, len(foot)), False)]
    usual = np.maximum(np.percentile(high[ground.query(some, k=90)[1]], CLOSE[0], axis=1), CLOSE[2])
    places = cKDTree(some)
    for b in {id(b): b for parts in all_ for b in parts}.values():
        at = np.flatnonzero(b.v[:, 1] > 30)
        if not len(at):
            continue
        foot, out, high = above(b.v[at])
        most = usual[places.query(foot, k=min(24, len(some)))[1]].mean(1) + CLOSE[1]
        move = np.zeros_like(b.v)
        move[at] = out * (soft(high, most, 2.0) * ease(35, 65, b.v[at, 1]) * ease(90, 60, high))[:, None]
        e = np.concatenate([b.tris[:, [0, 1]], b.tris[:, [1, 2]], b.tris[:, [2, 0]]])
        e = np.concatenate([e, e[:, ::-1]])
        many = np.maximum(np.bincount(e[:, 0], minlength=len(b.v)), 1)[:, None]
        for _ in range(4):  # a lock comes down as a whole, without a crimp
            move = 0.4 * move + 0.6 * np.stack([np.bincount(e[:, 0], move[e[:, 1], c], len(b.v)) for c in range(3)], 1) / many
        b.v = b.v - move


CLOSE = (72, 1.0, 5.0)  # as high as so many of a hundred of its neighbours and so many mm more, and never closer on the shell than the last


ARMS = [("UpperArm.L", "Shoulder.L"), ("UpperArm.R", "Shoulder.R")]


def hung(comb, spec, b, bones, place, shaded=True):
    """The light that comes through what lies over it, and its bones: it hangs from the head; what lies on shoulders and breast goes with them."""
    if shaded:
        through = 1 - spec.get("gaps", 0.75) * (1 - b["through"]) if "through" in b else covered(b, spec.get("gaps", 0.75))
        b["light"] = np.maximum(b["light"] * through, b["low"])
        if "arch" in spec:  # the bottom of the parting is hair in the light, not a hole
            x, y, z = b["v"].T
            b["light"] = np.maximum(b["light"], 0.78 * ease(24, 8, np.abs(x - spec["part"])) * ease(54, 64, y) * ease(-70, -30, z))
            b["light"] = np.maximum(b["light"], spec.get("crown_light", 0.0) * ease(-40, 50, y))  # on the round of the head what is seen is never deep: a lock that dives under its neighbour must not look cut off
    far, near = cKDTree(comb.v).query(b["v"], k=4)
    k = 0.85 * ease(-150, -270, b["v"][:, 1])
    k = np.maximum(k, 0.92 * ease(-75, -165, b["v"][:, 1]) * ease(75, 22, far[:, 0]))[:, None]  # what comes down on a shoulder rises with it, or it is cut off there
    own = comb.w[near].mean(1)
    for arm, joint in ARMS:  # but no arm swings it
        own[:, bones.index(joint)] += own[:, bones.index(arm)]
        own[:, bones.index(arm)] = 0
    head = np.zeros((1, len(bones)))
    head[0, bones.index("Head")] = 1
    w = head * (1 - k) + own * k
    return Bag(verts=place(b["v"]), normals=b["n"], tangents=b["t"], uvs=b["uv"], tris=b["tris"], weights=w / w.sum(1, keepdims=True), uv2=np.stack([b["dense"], b["hue"]], 1), faces=[], kind="Hero_hair", light=b["light"], bent=np.stack([b["odd"], b["arc"]], 1))


def cards_of(b):
    t = b["tris"] if isinstance(b, dict) else b.tris
    v = b["v"] if isinstance(b, dict) else b.v
    return connected_components(coo_matrix((np.ones(len(t) * 2), (t[:, [0, 1]].ravel(), t[:, [1, 2]].ravel())), (len(v), len(v))), directed=False)[1]


def strays(parts, mass, most):
    """A single card that stands more than `most` out of the outline of all others, seen from anywhere before or behind her, goes."""
    for _ in range(3):
        pts, own = [], []
        for number, b in enumerate(parts):
            e = np.concatenate([b.tris[:, [0, 1]], b.tris[:, [1, 2]]])
            f = np.linspace(0, 1, 7)[:, None, None]
            card = cards_of(b)
            pts.append((b.v[e[:, 0]] * (1 - f) + b.v[e[:, 1]] * f).reshape(-1, 3))
            own.append(np.tile(card[e[:, 0]] + number * 100000, 7))
        p, own = np.concatenate(pts), np.concatenate(own)
        gone = set()
        for turn in np.radians(np.arange(-90, 91, 15)):
            across = p[:, 0] * np.cos(turn) - (p[:, 2] - AXIS_Z) * np.sin(turn)
            for y in np.arange(-150, 100, 3.0):
                k = np.nonzero(np.abs(p[:, 1] - y) < 1.5)[0]
                for side in (1, -1):
                    order = k[np.argsort(-side * across[k])]
                    if len(order) < 40:
                        continue
                    who, first = np.unique(own[order], return_index=True)
                    first = np.sort(first)[:5]  # the five that reach furthest
                    far = side * across[order[first]]
                    for n in range(len(first) - 3):
                        if far[n] - far[n + 3] > most:
                            gone.add(int(own[order[first[n]]]))
        gone = {k for k in gone if k // 100000 < mass}
        if not gone:
            return
        print("  strays:", len(gone))
        for number, b in enumerate(parts):
            card = cards_of(b)
            stay = ~np.isin(card, [k % 100000 for k in gone if k // 100000 == number])
            if not stay.all():
                t = b.tris[stay[b.tris[:, 0]]]
                for key, x in list(vars(b).items()):
                    if key != "tris":
                        setattr(b, key, x[stay])
                b.tris = (np.cumsum(stay) - 1)[t]


def coarser(b, inner, most, slack):
    """Where a card runs nearly straight a row of it goes, the straightest and the most hidden first, until `most` triangles are left or
    the next one would move a hair by more than `slack` mm. Nothing gets thinner by it."""
    t, v = b["tris"], b["v"]
    card = cards_of(b)
    order = np.argsort(card, kind="stable")
    lines = [k.reshape(-1, 2) for k in np.split(order, np.flatnonzero(np.diff(card[order])) + 1) if inner[k[0]]]
    to = np.arange(len(v))
    left = len(t)
    for _ in range(4):
        found = []
        for n, k in enumerate(lines):
            if len(k) < 5:
                continue
            i = np.arange(1, len(k) - 1, 2)
            a, m, c = v[k[i - 1]], v[k[i]], v[k[i + 1]]
            way = c - a
            f = np.clip(((m - a) * way).sum(2) / np.maximum((way ** 2).sum(2), 1e-6), 0, 1)
            off = np.linalg.norm(a + way * f[..., None] - m, axis=2).max(1)
            found.append(np.stack([off * (0.4 + 0.6 * b["through"][k[i]].max(1)), np.full(len(i), n), i], 1))
        found = np.concatenate(found)
        found = found[np.argsort(found[:, 0], kind="stable")]
        found = found[found[:, 0] < slack][:max((left - most + 1) // 2, 0)]
        if not len(found):
            break
        left -= 2 * len(found)
        for n in np.unique(found[:, 1]).astype(int):
            k, i = lines[n], found[found[:, 1] == n, 2].astype(int)
            to[k[i]] = k[i - 1]
            lines[n] = np.delete(k, i, 0)
    t = to[t]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]
    stay = np.bincount(t.ravel(), minlength=len(v)) > 0
    print("  coarser: %d of %d triangles left" % (len(t), len(b["tris"])))
    return dict({k: x[stay] for k, x in b.items() if k != "tris"}, tris=(np.cumsum(stay) - 1)[t]), inner[stay]


def thinned(b, inner, most, part):
    """Triangles go until `most` are left. First, of the cards marked `inner`, whole cards, the most hidden first: a lock that broke off in
    sight looked chopped. Then the stretches nobody can see under those that are left, with a row more on both sides: measured after the
    cards are gone, or a cut end lies open where its cover was taken. The ends, which make the outline below, and what lies beside the
    parting stay."""
    t, v = b["tris"], b["v"]
    if len(t) <= most:
        return b
    card = cards_of(b)
    order = np.argsort(card, kind="stable")
    rows_of = [k for k in np.split(order, np.flatnonzero(np.diff(card[order])) + 1) if inner[k[0]]]
    ends = np.percentile(v[inner, 1], 0.5) + 120
    keep = (np.abs(v[:, 0] - part) < 12) & (v[:, 1] > 45)
    of = card[t[:, 0]]
    size = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1)
    count = np.bincount(of, minlength=card.max() + 1)
    sure = np.bincount(of, keep[t].any(1) | ~inner[t[:, 0]], minlength=len(count)) > 0
    # how open a card lies: its more open half counts, for one bare stretch is enough to be missed
    mean = np.sqrt(np.bincount(of, size * b["through"][t].mean(1) ** 2, minlength=len(count)) / np.maximum(np.bincount(of, size, minlength=len(count)), 1e-6))
    mean[sure] = 9
    rank = np.argsort(mean, kind="stable")
    rank = rank[count[rank] > 0]
    ahead = np.cumsum(count[rank])

    def out_of_sight(stay, through):
        seen = np.full(len(v), 9.0)
        for k in rows_of:
            rows = np.where(keep[k] | (v[k, 1] < ends), 9.0, through[k]).reshape(-1, 2).max(1)
            seen[k] = np.repeat(nd.maximum_filter1d(rows, 5), 2)
        deep = np.where(stay, seen[t].max(1), 9.0)
        turn = np.argsort(deep, kind="stable")
        return turn[deep[turn] < 0.05]

    hidden = len(out_of_sight(np.ones(len(t), bool), b["through"]))
    for _ in range(8):
        gone = rank[:int(np.searchsorted(ahead, len(t) - most - hidden)) + 1] if len(t) - most > hidden else rank[:0]
        stay = ~np.isin(of, gone)
        turn = out_of_sight(stay, covered(dict(b, tris=t[stay]), 1.0))
        left = int(stay.sum()) - most
        if len(turn) >= left:
            break
        hidden = max(hidden - (left - len(turn)), 0)
    stay[turn[:max(left, 0)]] = False
    print("  thinned: %d of %d whole cards, the most open %.2f, and %d triangles out of sight; %d left" % (len(gone), (count > 0).sum(), mean[gone].max(initial=0), max(min(left, len(turn)), 0), stay.sum()))
    t = t[stay]
    stay = np.bincount(t.ravel(), minlength=len(v)) > 0
    return dict({k: x[stay] for k, x in b.items() if k != "tris"}, tris=(np.cumsum(stay) - 1)[t])


def grow(who, her, fig, bones, spec=None):
    """-> {"H_Hair": seen from near, "H_HairB": from 4 to 12 m, "H_HairC": beyond}: the same locks with fewer and wider cards; "H_HairIn": what
    lies under them at every distance."""
    own, spec = spec is None, spec or BOOK["women"][who]
    comb = Comb(her, spec)
    near_, mid_, far_ = [], [], []
    if spec.get("swept"):
        import hero_guides
        comb.hold = hero_guides.outline(comb, spec)
    for number, c in enumerate(spec["clumps"]):
        clumps(comb, spec, np.random.default_rng([spec.get("seed", 7), 1, number]), (near_, mid_, far_), **c)
    for number, c in enumerate(spec.get("swept", [])):
        hero_guides.swept(comb, spec, np.random.default_rng([spec.get("seed", 7), 4, number]), (near_, mid_, far_), **c)
    mass, mass_b = len(near_), len(mid_)  # what comes after it is hairline, parting and the curls in front: they are never thinned
    for number, c in enumerate(spec["cards"]):
        short(comb, spec, np.random.default_rng([spec.get("seed", 7), 2, number]), (near_, mid_, far_), **c)
    for number, c in enumerate(spec.get("frame", [])):
        frame(comb, spec, np.random.default_rng([spec.get("seed", 7), 3, number]), (near_, mid_, far_), **c)
    under = shell(comb, spec)
    for c in spec.get("cap", []):
        cap(comb, spec, None, (near_, mid_, far_), **c)
    if "arch" in spec:
        for _ in range(spec.get("rounds", 3)):
            one_line(near_, near_, mid_, far_, under)
        if "crown" in spec["shell"]:
            settled(under, near_, near_, mid_, far_)
    for b in under:  # its long rows cut across the bend of the nape: there it draws back under the locks, but not into her
        near, i = comb.tree.query(b.v)
        far, way = comb.hull(b.v)
        room = ((b.v - comb.v[i]) * comb.n[i]).sum(1)
        b.v = b.v - way * (np.clip(room - 5, 0, spec["shell"].get("back_off", 14 if "crown" in spec["shell"] else 0)) * ease(15, -70, b.v[:, 1]))[:, None]
    if own and spec.get("stray"):
        strays(near_, mass, spec["stray"])
    out = {}
    for name, parts in (("H_Hair", near_), ("H_HairB", mid_), ("H_HairC", far_), ("H_HairIn", under)):
        if not parts:
            continue
        at, bag = 0, {k: [] for k in ("v", "n", "t", "uv", "tris", "light", "dense", "hue", "low", "odd", "arc")}
        for p in parts:
            for k in bag:
                bag[k].append(getattr(p, k) + (at if k == "tris" else 0))
            at += len(p.v)
        b = {k: np.concatenate(x) for k, x in bag.items()}
        if name in ("H_Hair", "H_HairB") and own:
            inner = np.arange(at) < sum(len(p.v) for p in parts[:mass if name == "H_Hair" else mass_b])
            b["through"] = covered(b, 1.0)  # the shade stays that of all of them
            most = spec.get("most", MOST) if name == "H_Hair" else spec.get("most_b", MOST_B)
            if "slack" in spec:  # near and far
                b, inner = coarser(b, inner, most, spec["slack"][name != "H_Hair"])
            b = thinned(b, inner, most, spec["part"])
        out[name] = hung(comb, spec, b, bones, her.place, name != "H_HairIn")
    print("  hair:", {n: len(p.tris) for n, p in out.items()})
    return out


def uneven(p, s):
    """No hairline is drawn with a ruler: here it is close, there thin."""
    k = p[:, 0] * 0.9 + p[:, 2] * 0.45 + s.get("seed", 7)
    return 0.40 + 0.60 * np.clip(0.5 + 0.35 * np.sin(k / 4.3) + 0.30 * np.sin(k / 9.7 + 1.3) + 0.25 * np.sin(k / 2.1 + 0.4), 0, 1)


GROWS = {  # where on the scalp a kind of hair grows: r.a a place there, r.edge how far inside the hair it lies
    "front": lambda r, s: np.exp(-((r.edge - 12) / 11.0) ** 2) * (r.a[:, 2] > -55) * (r.edge > 8),
    "edge": lambda r, s: (r.edge < 19) * uneven(r.a, s) * np.clip((r.edge - 1) / 9, 0, 1) ** 1.6 * (r.a[:, 1] > -20) * (r.a[:, 2] > -80),
    "part": lambda r, s: np.exp(-((r.a[:, 0] - s["part"]) / 9.0) ** 2) * (r.a[:, 1] > 45) * (r.edge > 7) * (r.a[:, 2] > -88),
    "top": lambda r, s: (ease(-10, 60, r.a[:, 1]) + 0.2) * (r.edge > 6),
    "fore": lambda r, s: np.exp(-((r.a[:, 0] - s["part"]) / 50.0) ** 2) * ease(5, 11, r.edge) * (r.edge < 42) * (r.a[:, 1] > 45) * (r.a[:, 2] > -45),  # over the forehead
    "crown": lambda r, s: np.exp(-((r.a[:, 0] - s["part"]) / 26.0) ** 2) * ease(30, 60, r.a[:, 1]) * (r.edge > 9),  # beside the parting
    "back": lambda r, s: ease(-60, -110, r.a[:, 2]) + 0.05,
}


def clumps(comb, spec, rng, into, count, layer, length, cards, grow="top", first=None, swoop=None, size=None, beat=None):
    """`count` clumps, each with its own line down from the scalp and its own wave from the height of her ears on; neighbours swing
    nearly together. `cards`: the layers of cards that follow them (see below)."""
    weigh = lambda r: GROWS[grow](r, spec) * 1.0
    p0, _, _ = comb.pick(rng, count, weigh, 5)
    side, lay, long = comb.side(p0, rng), rng.uniform(*layer, count), rng.uniform(*length, count)
    phi, shift = comb.round(p0, side, rng, first), rng.normal(0, 6, count)
    place = np.radians(phi) * side
    c = waves(spec, rng, count, place, size, beat)
    pool, _, edges = comb.pick(rng, 5000, weigh)
    pool_side = comb.side(pool, rng)
    for number, q in enumerate(cards):
        for level, k in enumerate(q.get("levels", [1, 0.5, 0.25])):
            gen = np.random.default_rng([spec.get("seed", 7), count, number, level])
            i = chosen(gen, count, q["each"] * k)
            if len(i):
                follow(comb, spec, gen, into[level], c, i, p0, (pool, pool_side), side, lay, long, phi, shift, swoop, level, q)


def waves(spec, rng, count, place, size, beat):
    """What each clump has of its own: how long and how wide its waves are, where they begin; neighbours swing nearly together."""
    return Bag(beat=rng.uniform(*(beat or spec["beat"]), count), size=rng.uniform(*(size or spec["size"]), count), hand=np.where(rng.random(count) < spec.get("against", 0.25), -1.0, 1.0),
               phase=2.4 * np.sin(place * 1.7 + 0.6) + 1.2 * np.sin(place * 4.3) + rng.normal(0, spec.get("own", 0.8), count), start=rng.normal(0, spec.get("start", 18), count), slow=rng.uniform(0, 6.3, count), tone=rng.uniform(0, 1, count))


def chosen(gen, count, many):
    """Which clumps get a card, and how often: less than one for each, and only some have it."""
    return np.repeat(np.arange(count), int(np.ceil(many))) if many >= 1 else np.sort(gen.permutation(count)[:int(round(count * many))])


def follow(comb, spec, gen, into, c, i, p0, pool, side, lay, long, phi, shift, swoop, level, q, way=None):
    """One layer of cards. each: cards a clump; lay: how deep under its line (1: on it); wide: mm; steps: rows; cols: strips of the
    sheet; spread: mm about the middle of the clump; dim, thick: how light and how close."""
    n, own = len(i), q.get("reach", 15.0)
    root = np.empty((n, 3))
    for j in range(n):  # a clump gathers its hairs from a patch of scalp
        ok = np.nonzero((pool[1] == side[i[j]]) & (np.linalg.norm(pool[0] - p0[i[j]], axis=1) < own))[0]
        root[j] = pool[0][gen.choice(ok)] if len(ok) else p0[i[j]]
    deep = lay[i] * q.get("lay", 1.0) * gen.uniform(0.95, 1.05, n)
    g = way(root, deep) if way else comb.ways(root, side[i], deep, gen, None, swoop, phi[i] + gen.normal(0, 1.5, n), shift[i])
    much = long[i] * gen.uniform(q.get("shortest", 0.8), 1.0, n)
    if "level" in spec:  # cut to one height all round
        far = (g[..., 1] < spec["level"] + gen.normal(0, spec.get("ragged", 8), n)[:, None]) & (np.arange(g.shape[1]) > g.shape[1] // 8)
        far = np.where(far.any(1), np.argmax(far, 1), g.shape[1] - 1)
        much = np.minimum(much, length_along(g)[np.arange(n), far])
    g = cut(g, much, M)
    out = comb.outward(g)
    run = length_along(g)
    t = unit(np.gradient(g, axis=1))
    x = unit(np.cross(t, out))
    y = np.cross(x, t)
    below = np.argmax(g[..., 1] < spec.get("wave_from", 0.0), axis=1)
    s = run - run[np.arange(n), below][:, None] + c.start[i, None]
    grown = ease(-45, spec.get("ease", 120.0), s) * np.interp(run / run[:, -1:], [0, 0.6, 1], [1, 1, spec.get("ends", 0.75)])
    led = way is not None
    if led:  # it comes smooth out of the skin
        grown = grown * ease(*spec.get("soon", (25, 110)), run)
    grown = grown * (1 - spec.get("calm", 0.0) * ease(40, 95, g[..., 1]))  # over the head it lies nearly smooth: no wave makes a knob of the outline
    a = 2 * np.pi * s / c.beat[i, None] * (1 + 0.14 * np.clip(s, 0, 900) / 500) + c.phase[i, None] + 0.35 * np.sin(s / 105.0 + c.slow[i, None]) + gen.normal(0, q.get("cross", 0.22), (n, 1))
    r = c.size[i, None] * grown * gen.uniform(0.85, 1.15, (n, 1)) * q.get("swing", 1.0)
    flat = spec.get("flat", 0.6)
    way = x * (np.cos(a) * c.hand[i, None])[..., None] + y * (np.sin(a) * flat)[..., None]
    line = g + way * r[..., None] + y * (r * flat)[..., None]
    t = unit(np.gradient(line, axis=1))
    face = unit(out + q.get("roll", 0.55) * way * grown[..., None] + gen.normal(0, 0.10, (n, 1, 3)))
    x = unit(nd.gaussian_filter1d(np.cross(t, face), 5, axis=1, mode="nearest"))
    f = np.linspace(0, 1, M)
    wide = q.get("spread", 9.0) * np.interp(f, [0, 0.12, 0.3, 0.6, 0.85, 1], [0.2, 0.7, 1.15, 1.0, 0.6, 0.25])
    alone = len(np.unique(i)) == n
    o = np.zeros((n, 2)) if alone else np.stack([gen.uniform(-1, 1, n), gen.normal(0, q.get("rise", 0.35), n)], 1)
    o[:, 1] = o[:, 1].clip(-0.6, 0.6) + q.get("over", 0.0)
    v = line + x * (o[:, :1] * wide)[..., None] + out * ((o[:, 1:] * wide * (ease(20, 120, run) if led else 1 if q.get("over", 0.0) < 0.5 else grown)))[..., None]
    broad = [w * (1, 1.45, 2.0)[level] for w in q["wide"]]
    into.extend(lay_cards(comb, spec, gen, Bag(v=v, face=face, mid=g, out=out, lay=lay[i] * q.get("lay", 1.0), aside=o[:, :1] * wide, reach=wide + np.mean(broad) / 2, raised=o[:, 1], slim=q.get("slim", float(level < 3 and (p0[:, 2] > -55).mean() > 0.9)), tone=c.tone[i], edge=np.full(n, 99.0)),
                          broad, max(int(q["steps"] * (1, 0.66, 0.29)[level]), 4), q["cols"], dim=q.get("dim", 1.0), thick=[x * (1, 1.12, 1.25)[level] for x in q.get("thick", (1.5, 1.3, 1.0))], hue=q.get("hue", (0, 0.5)), bends=True, even=q.get("even", 0.035), root=q.get("root", 0.0), led=q.get("led", False)))


def short(comb, spec, rng, into, count, layer, length, wide, steps, cols, grow, levels=(1, 1), swoop=None, lean=0.0, first=None, **more):
    """Hairs without a wave: those that close the parting, those that come out of the forehead, the finest along the hairline."""
    p0, _, edge = comb.pick(rng, count, lambda r: GROWS[grow](r, spec) * 1.0)
    side, lay, long = comb.side(p0, rng), rng.uniform(*layer, count), rng.uniform(*length, count)
    if more.pop("over", False):  # some lie across the parting
        side = np.where(rng.random(count) < 0.35, -side, side)
    g = cut(comb.ways(p0, side, lay, rng, first, swoop), long, M)
    out = comb.outward(g)
    x = unit(np.cross(unit(np.gradient(g, axis=1)), out))
    f = np.linspace(0, 1, M)
    v = g + x * (rng.normal(0, lean, (count, 1)) * f[None] ** 1.4 * long[:, None])[..., None]  # not side by side like the teeth of a comb
    face = unit(out + rng.normal(0, 0.06, (count, 1, 3)))
    for level, every in enumerate((1, *levels)):
        if every:
            k = np.arange(0, count, every)
            into[level].extend(lay_cards(comb, spec, np.random.default_rng([count, level]), Bag(v=v[k], face=face[k], mid=g[k], out=out[k], lay=lay[k], aside=np.zeros((len(k), 1)), reach=np.full(M, 1e3), raised=np.zeros(len(k)), slim=float(grow in ("fore", "part")), tone=rng.random(len(k)), edge=edge[k]),
                                         [w * (1, 1.3, 1.6)[level] for w in wide], max(int(steps * (1, 0.6, 0.45)[level]), 4), cols, low=0.34 if grow == "edge" else 0.0, **more))


def frame(comb, spec, rng, into, path, each, hand=(1, -1), length=300, wide=(8, 14), steps=40, cols=(3, 4, 5, 6, 7, 8), spread=5.0, size=6.0, beat=70.0, wave_from=30.0, levels=(1, 0.7, 0.6), dim=0.95, at_root=1.6, **more):
    """A lock beside her face, led by hand: `path` goes through places of her left side (mirrored for -1), then on down as it came."""
    for side in hand:
        p = np.array(path, float) * [side, 1, 1]
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
        g = PchipInterpolator(run, p, axis=0)(np.linspace(0, run[-1], M))
        g = np.concatenate([g, g[-1:] + np.linspace(0, 1, 60)[1:, None] * [0, -max(length - run[-1], 1.0), 0]])
        hug = comb.s.get("hug", 0.0)  # no further off the brow than this until it has left it: in profile it comes out from under the hair
        for _ in range(3 if hug else 0):
            i = comb.tree.query(g)[1]
            off = ((g - comb.v[i]) * comb.n[i]).sum(1)
            way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g, axis=0), axis=1))])
            g = g - comb.n[i] * (soft(off, hug + comb.s.get("hug_root", 0.0) * ease(80, 25, way), 2.0) * ease(105, 45, way))[:, None]
            g = smooth(g[None].copy(), 4)[0]
        k = ease(-105, -225, g[:, 1])  # before the shoulder it lies on her breast, never on top of the shoulder
        g[:, 0] += k * (side * np.minimum(np.abs(g[:, 0]), 74) - g[:, 0])
        g[:, 2] += k * np.maximum(comb.coat(g[:, 0], g[:, 1], np.full(len(g), True)) + comb.s.get("cloth", 9) + 6 - g[:, 2], 0)
        phase, bias = rng.uniform(0, 6.3), rng.normal(0, 2.0, 3)
        for level, share in enumerate(levels):
            gen = np.random.default_rng([spec.get("seed", 7), int(abs(p[0]).sum() * 10), int(side) + 1, level])
            n = max(int(round(each * share)), 1)
            line = np.repeat(even(smooth(g[None].copy(), 30), M), n, 0) + bias * np.linspace(0, 1, M)[None, :, None]
            line = cut(line, length * gen.uniform(0.72, 1.0, n), M)
            out = unit(comb.hull(line.reshape(-1, 3))[1]).reshape(line.shape)
            x = unit(np.cross(unit(np.gradient(line, axis=1)), out))
            f, s = np.linspace(0, 1, M)[None], length_along(line)
            o = np.stack([gen.uniform(-1, 1, n), gen.uniform(-0.3, 0.5, n)], 1)
            fan = spread * np.interp(f, [0, 0.3, 0.7, 1], [at_root, 1.0, 0.8, 0.45])
            a = 2 * np.pi * s / beat * (1 + 0.1 * s / 300) + phase + gen.normal(0, 0.22, (n, 1))
            r = size * ease(wave_from, wave_from + 90, s) * gen.uniform(0.85, 1.15, (n, 1))
            way = x * np.cos(a)[..., None] + out * (0.6 * np.sin(a))[..., None]
            v = line + x * (o[:, :1] * fan)[..., None] + out * (o[:, 1:] * fan + 2.5 * np.sin(np.pi * np.clip(s / 90, 0, 1)))[..., None] + way * r[..., None]
            face = unit(out + 0.4 * way + gen.normal(0, 0.08, (n, 1, 3)))
            into[level].extend(lay_cards(comb, spec, gen, Bag(v=v, face=face, mid=line, out=out, lay=np.full(n, 0.95), aside=o[:, :1] * fan, reach=np.full(M, spread + np.mean(wide) / 2), raised=o[:, 1], slim=0.0, tone=gen.random(n), edge=np.full(n, 99.0)),
                                         [w * (1, 1.25, 1.45)[level] for w in wide], max(int(steps * (1, 0.66, 0.4)[level]), 5), cols, dim=dim, bends=True, free=True, **more))


CROSS = 8  # rows of the shell a lock of the crown may begin on the other side


def cap(comb, spec, rng, into, count, wide=(16, 28), steps=9, length=(110, 260), cols=(3, 4, 5, 6, 7, 8), lift=(1.0, 5.0), back=(-34, 60), drift=1.6, wave=3.0, levels=(1, 0.5, 0.3), dim=0.95, thick=(1.6, 1.5, 1.0), lines=(0.0, 1.0), beat=90.0, among=(0.85, 1.05), start=None, **more):
    """Locks over the crown: they lie on the closed shell and follow it from the parting down over the round of the head, so that nowhere
    the shell itself is seen. Behind the forehead they begin across the middle, and no line is left there. `start`: they all begin on
    the parting itself, at most so many mm from it, as far back as the crown: a lock that lies over it is lit the other way round than
    its neighbours there, and many of them make a line of steps."""
    for level, share in enumerate(levels):
        gen = np.random.default_rng([spec.get("seed", 7), 9, count, level])
        n = max(int(count * share), 1)
        hand = np.where(np.arange(n) % 2 == 0, 1.0, -1.0)
        k = lines[0] + (lines[1] - lines[0]) * (gen.permutation(n) + gen.random(n)) / n
        z = np.empty((n, M, 3))
        long = gen.uniform(*length, n)
        for i in range(n):
            mine, other = comb.over[hand[i]], comb.over[-hand[i]]
            most = len(mine) - 1.001
            a = k[i] * most
            whole = np.concatenate([other[int(round(a))][CROSS:0:-1], mine[int(round(a))]]) if mine[int(round(a)), 0, 2] < -48 else mine[int(round(a))]
            begin = 0.0 if len(whole) == len(mine[0]) else np.linalg.norm(np.diff(whole[:CROSS + 1], axis=0), axis=1).sum()
            s0 = max(begin + gen.uniform(*back), 0.0) if begin else gen.uniform(0, 1) ** 2 * back[1]
            if start is not None:
                far = ease(-100, -130, mine[int(round(a)), 0, 2])
                s0 = max(begin + (1 - far) * (2.5 + gen.uniform(0, start)) + far * gen.uniform(*back), 0.0)
            at = s0 + np.linspace(0, 1, M) * long[i]
            row = np.clip(a + drift * gen.normal(0, 1) * np.linspace(0, 1, M) ** 1.3, 0, most)
            pts = []
            for j in (0, 1):  # between two lines of the shell, slowly over to the next
                idx = np.clip(np.floor(row).astype(int) + j, 0, len(mine) - 1)
                q = np.empty((M, 3))
                for g in np.unique(idx):
                    line = np.concatenate([other[g][CROSS:0:-1], mine[g]]) if begin else mine[g]
                    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
                    if begin:
                        run = run - np.linalg.norm(np.diff(line[:CROSS + 1], axis=0), axis=1).sum() + begin
                    here = idx == g
                    q[here] = np.stack([np.interp(at[here], run, line[:, c]) for c in range(3)], 1)
                pts.append(q)
            f = (row - np.floor(row))[:, None]
            z[i] = pts[0] * (1 - f) + pts[1] * f
        z = smooth(z, 20)
        out = comb.outward(z)
        x = unit(np.cross(unit(np.gradient(z, axis=1)), out))
        run = length_along(z)
        f = np.linspace(0, 1, M)[None]
        a = 2 * np.pi * run / beat + gen.uniform(0, 6.3, (n, 1))
        r = (wave * ease(20, 140, run) + 0.75 * np.mean(spec["size"]) * ease(170, 330, run)) * gen.uniform(0.6, 1.2, (n, 1))
        rise = gen.uniform(*lift, n)[:, None] * ease(0, 25, run) * (1 + 0.6 * np.sin(np.pi * f)) - 4.0 * ease(0.75, 1.0, f)
        flat = z.reshape(-1, 3)  # further down they come out among the locks that hang there
        off = (comb.full(flat) * np.repeat(gen.uniform(*among, n), M) - comb.hull(flat)[0]).reshape(rise.shape)
        rise = rise + np.maximum(off - rise, 0) * ease(35, 170, run)
        v = z + x * (np.cos(a) * r)[..., None] + out * (rise + 0.6 * r * (1 + np.sin(a)))[..., None]
        face = unit(out + gen.normal(0, 0.06, (n, 1, 3)))
        lay = gen.uniform(0.85, 1.05, n)
        into[level].extend(lay_cards(comb, spec, gen, Bag(v=v, face=face, mid=z, out=out, lay=lay, aside=np.zeros((n, 1)), reach=np.full(M, 1e3), raised=np.zeros(n), slim=0.0, tone=gen.random(n), edge=np.full(n, 99.0)),
                                     [w * (1, 1.4, 1.9)[level] for w in wide], max(int(steps * (1, 0.8, 0.6)[level]), 5), cols, dim=dim, thick=list(thick), bends=True, free=True, **more))


def soft(x, most, bend):
    """How much of x lies over `most`, begun gently."""
    return np.maximum(x - (most - 0.5 * bend * np.exp(-np.abs(x - most) / bend)), 0)


def lay_cards(comb, spec, gen, c, width, steps, cols, dim=1.0, thick=(1.6, 1.3, 0.9), hue=(0.0, 1.0), bends=False, root=0.0, low=0.0, even=0.035, free=False, led=False):
    """Turns lines into cards: out of skin and cloth, off the face, with as many rows as the bends ask for, and with their light."""
    v, long = c.v, np.linalg.norm(np.diff(c.v, axis=1), axis=2).sum(1).mean()
    for _ in range(6 if free else 2):
        q = v.reshape(-1, 3)
        i = comb.tree.query(q)[1]
        gap = ((q - comb.v[i]) * comb.n[i]).sum(1)
        clear = np.where(comb.v[i, 1] < -140, spec.get("cloth", 9.0), 6.0 if free else 3.0 if led else 1.5)
        hit = (gap < clear) & (np.linalg.norm(q - comb.v[i], axis=1) < 50) & (np.tile(np.arange(M), len(v)) > 8)
        v = smooth((q + comb.n[i] * np.where(hit, np.clip(clear - gap, 0, 20), 0)[:, None]).reshape(v.shape), 4 if free else 9 if bends else 2)  # it bends over a shoulder, it does not break
    if long > 200 and not free and not led:  # in profile brow, eye, cheek and mouth stay free: a lock that would lie before them hangs further back
        for _ in range(3):
            y = v[..., 1]
            window = ease(-175, -125, y) * ease(48, 26, y) * ease(8, 34, np.arange(M))[None]  # never its root
            over = np.where(window > 0.2, v[..., 2] - np.interp(y, [-135, -60, 10, 40], spec.get("behind", [-20, -30, -34, -20])), -1)
            v[..., 2] -= np.clip(over.max(1), 0, 60)[:, None] * window
    if long > 60 and not free and not led and not spec.get("under"):
        low_, slope, crown = spec.get("peak", (3.5, 0.30, 0.0))  # beside the parting nothing stands up like a knob; behind it the crown fills the dip
        if long < 300 and spec.get("peak"):  # the short ones that close the parting lie flat
            low_, slope, crown = min(low_, 2.5), max(slope, 0.2), 0.0
        top = comb.roots.a[:, 1].max() + low_ + slope * np.abs(v[..., 0] - spec["part"]) + crown * ease(-30, -85, v[..., 2])
        v[..., 1] = np.minimum(v[..., 1], top - 3 * np.exp(-np.abs(v[..., 1] - top) / 6))
        v = smooth(v, 4)
    if comb.hold is not None and long > 200 and not free:  # no single lock stands out of the outline, none falls over the arm
        far, out = comb.hull(v.reshape(-1, 3))
        far, y = far.reshape(v.shape[:2]), v[..., 1]
        most = np.interp(y, comb.hold[0], comb.hold[1])
        v = v - out.reshape(v.shape) * (soft(far, most, 9) * ease(-170, -110, y))[..., None]
        wide = spec.get("over_front", 106) + (spec.get("over_back", 138) - spec.get("over_front", 106)) * ease(-55, -95, v[..., 2])
        v[..., 0] -= np.sign(v[..., 0]) * soft(np.abs(v[..., 0]), wide, 8) * ease(-120, -175, y)
        v = smooth(v, 4)
    if led:  # a round head: it rises evenly from the parting, behind the forehead there is no valley, and nothing stands up out of it
        far, out = comb.hull(v.reshape(-1, 3))
        far = far.reshape(v.shape[:2])
        low_, slope, crown, most = spec.get("roof", (7.0, 0.42, 16.0, 34.0))
        k = ease(*spec["arch"], v[..., 2]) if "arch" in spec else 0.0  # further back than that nothing is left of the parting: one round over the head
        top = most * k + (1 - k) * np.minimum(low_ + slope * np.abs(v[..., 0] - spec["part"] * ease(-100, -40, v[..., 2])) + crown * ease(5, -65, v[..., 2]), most)
        more = np.maximum(far - (top - 4 * np.exp(-np.abs(far - top) / 8)), 0) * ease(35, 75, v[..., 1])
        v = smooth(v - out.reshape(v.shape) * more[..., None], 4)
    x, y, z = np.abs(v[..., 0]), v[..., 1], v[..., 2]
    th = np.degrees(np.arctan2(x, z - AXIS_Z))
    bare = (y < 30) & (y > -112) & (z > -58) & (th < np.interp(y, OPEN_AT, spec["open"]))
    far, away = comb.hull(v.reshape(-1, 3))
    under = v.reshape(-1, 3) - away * np.maximum(far, 0)[:, None]  # the place on the head it hangs over
    brow = (rim(under, spec).reshape(y.shape) < (0.5 if low else 5.0)) & (under[:, 1].reshape(y.shape) > 15) & (z > -45) & (far.reshape(y.shape) < 70) & (np.arange(M) > (0 if long > 200 else 6 if long > 60 else 12))
    if 60 < long < 200:  # nor may a short one lie on ear or temple
        brow |= ((hairline if "rim" in spec else folk_line)(v.reshape(-1, 3)).reshape(y.shape) < -3) & (z > -100) & (y < 20) & (np.arange(M) > 6)
    ear = ((x - 76) / 15) ** 2 + ((y + 24) / 38) ** 2 + ((z + 70) / 34) ** 2 < 1  # whole or covered, never cut by a lock
    bare |= ((ear & (np.arange(M) > (0 if long > 60 else 6))).sum(1) > 1)[:, None]
    good = (bare.sum(1) < 3) & (brow.sum(1) < 2) | free | led
    if long > 200 and not free and not led and "back_from" in spec:  # the front belongs to the combed locks: loose ones begin behind them
        good &= v[:, 0, 2] < spec["back_from"]
    v, n = v[good], int(good.sum())
    if not n:
        return []
    face, mid, out, lay, aside, raised, tone, edge = (x[good] for x in (c.face, c.mid, c.out, c.lay, np.broadcast_to(c.aside, (len(good), c.aside.shape[1])), c.raised, c.tone, c.edge))
    run = length_along(v)
    bend = np.linalg.norm(np.gradient(unit(np.gradient(v, axis=1)), axis=1), axis=2) / np.maximum(np.gradient(run, axis=1), 1e-3)
    want = np.sqrt(np.clip(bend, 0, 0.12)) + even
    aside = np.broadcast_to(aside, (n, M))
    both = even_by(np.concatenate([v, face, mid, out, (run / run[:, -1:])[..., None], aside[..., None]], 2), want, run, np.ones(n), steps)
    v, face, mid, out, f, aside = both[..., :3], unit(both[..., 3:6]), both[..., 6:9], unit(both[..., 9:12]), both[..., 12], both[..., 13]
    side = unit(np.cross(unit(np.gradient(v, axis=1)), face))
    half = (gen.uniform(*width, n) / 2)[:, None] * np.interp(f, [0, 0.10, 0.25, 0.65, 1], [0.28 - 0.08 * c.slim, 0.85 - 0.30 * c.slim, 1.0, 0.95, 0.40])
    far, away = comb.hull(v.reshape(-1, 3))  # and no card is wider than the hair it lies on: its side does not hang over the brow
    within = rim(v.reshape(-1, 3) - away * np.maximum(far, 0)[:, None], spec).reshape(n, steps)
    within = np.minimum(within, (hairline if "rim" in spec else folk_line)(v.reshape(-1, 3)).reshape(n, steps) + 0.4 * np.maximum(far, 0).reshape(n, steps))
    within = within + 60 * ease(18, 55, f * long) if led else within  # once it has left the skin it may hang over it
    half = half if free else np.where((v[..., 1] > 10) & (v[..., 2] > -50) & (far.reshape(n, steps) < 45), np.minimum(half, np.maximum(within * 1.3 - (0 if low else 3.0), 0.6)), half)
    u = np.asarray(cols)[gen.integers(len(cols), size=n)]
    u0, u1 = (u + 0.008) / COLUMNS, (u + 0.992) / COLUMNS
    # on the sheet the hairs begin one after the other; at the hairline and the parting they stand close from the skin on, further in no card shows its end
    open_ = np.minimum(rim(v[:, 0], spec), np.where(v[:, 0, 2] > -62, np.abs(v[:, 0, 0] - spec["part"]), 99)) if led else np.full(n, 99.0)
    shows = ease(24, 12, open_)[:, None]
    flip, first = gen.random(n) < 0.5, 0.04 + 0.20 * shows if led else np.full((n, 1), 0.003)
    u0, u1 = np.where(flip, u1, u0), np.where(flip, u0, u1)
    uv = np.stack([np.stack([np.repeat(u0[:, None], steps, 1), np.repeat(u1[:, None], steps, 1)], 2), np.repeat((first + (0.997 - first) * f)[..., None], 2, 2)], -1)
    flat = v.reshape(-1, 3)
    deep = np.clip(comb.hull(flat)[0].reshape(n, steps) / np.maximum(comb.full(flat).reshape(n, steps), 12), 0, 1.1)
    down = ease(-120, -230, v[..., 1])
    deep = deep * (1 - down) + np.clip(lay[:, None] + 0.1, 0, 1.1) * down
    deep = np.clip(deep, 0.80 * ease(-20, 40, v[..., 1]), 1.1 - 0.22 * ease(5, 58, v[..., 1]))  # the crown lies open to the sky
    deep = np.maximum(deep, spec.get("lit", 0.78)) if free else deep
    inner = ((v - mid) * out).sum(2)  # the far side of a wave lies in its shade
    light = (0.22 + 0.78 * deep ** 1.5) * (0.975 + 0.05 * tone[:, None]) * gen.uniform(0.987, 1.013, (n, 1)) * (1 + 0.030 * np.clip(inner - 6, -18, 18)) * (1 + 0.30 * raised[:, None].clip(-1, 0.5)) * dim * np.interp(f, [0, 0.55, 1], [1, 1, 1.25])
    reach = np.interp(f, np.linspace(0, 1, M), c.reach)
    edges = [np.clip(light * (1 - spec.get("valley", 0.5) * (0.35 + 0.65 * ease(20, -50, v[..., 1])) * np.clip(np.abs(aside + k * half) / reach, 0, 1.1) ** 2), 0.10, 1.25) for k in (-1, 1)]  # between two clumps it is dark
    tint = np.clip((hue[0] + (hue[1] - hue[0]) * (0.35 + 0.3 * tone))[:, None] * (0.45 + 0.65 * deep), 0, 1)
    soon = np.minimum((14.0 + 46.0 * (1 - shows) if led else np.full((n, 1), 80.0 if long > 300 else 28.0)) / long, 0.25)  # single hairs come out of the skin, not a ribbon
    solid = np.where(f < soon, root + (thick[0] - root) * f / soon, thick[0] + (np.interp(f, [0.75, 1], [thick[1], thick[2]]) - thick[0]) * np.clip((f - soon) / (0.75 - soon), 0, 1))
    solid = np.where(f > 0.75, np.interp(f, [0.75, 1], [thick[1], thick[2]]), solid)
    if low:  # the outermost are few and fine
        solid = solid * ((0.40 + 0.60 * ease(1, 13, edge)) * gen.uniform(0.55, 1.1, n))[:, None]
    bow = unit(out * 0.82 + face * 0.42)  # lit as one round head of hair, and only a little as a card
    nor = np.stack([unit(bow - side * 0.4), unit(bow + side * 0.4)], 2)
    # between two rows a card is straight, but its hairs need not be: how far a smooth line would lie beside the card, in the measure of the sheet
    step = np.diff(v, axis=1)
    size = np.linalg.norm(step, axis=2)
    turn = np.zeros((n, steps))
    turn[:, 1:-1] = ((step[:, 1:] / np.maximum(size[:, 1:, None], 1e-3) - step[:, :-1] / np.maximum(size[:, :-1, None], 1e-3)) * side[:, 1:-1]).sum(2)
    size = np.stack([np.concatenate([size[:, :1], size], 1), np.concatenate([size, size[:, -1:]], 1)]).mean(0)
    arc = np.clip(turn * size / (4 * np.maximum(half, 0.5)), -0.5, 0.5) * (u1 - u0)[:, None]
    a = np.arange(n * steps).reshape(n, steps)[:, :-1].ravel() * 2
    least = np.full((n, 1), max(low, spec.get("frame_light", 0.0) if free and c.reach[0] < 1e3 else 0.0))  # nothing over it makes it darker than that
    if led:  # where the hair leaves the brow it stands in the light: no dark edge over the forehead
        least = spec.get("rim_light", 0.0) * ease(22, 8, rim(v[:, 0], spec))[:, None] * ease(0.7, 0.2, f) * np.ones((n, steps))
    two = lambda x: np.repeat(np.broadcast_to(x, (n, steps)).ravel(), 2)
    return [Bag(v=np.stack([v - side * half[..., None], v + side * half[..., None]], 2).reshape(-1, 3), n=nor.reshape(-1, 3), t=np.repeat(side.reshape(-1, 3), 2, 0), uv=uv.reshape(-1, 2), tris=np.concatenate([np.stack([a, a + 1, a + 3], 1), np.stack([a, a + 3, a + 2], 1)]),
                light=np.stack(edges, -1).ravel(), dense=two(solid), hue=two(tint), low=two(least), odd=two(np.arange(steps)[None] % 2.0), arc=two(arc))]


def length_along(p):
    return np.concatenate([np.zeros((len(p), 1)), np.cumsum(np.linalg.norm(np.diff(p, axis=1), axis=2), 1)], 1)

def covered(b, much):
    """How much light the hair lying over it lets through to every point: what gives the dark between two curls."""
    v, n = b["v"], unit(b["n"])
    c = v[b["tris"]]
    mid = np.concatenate([c.mean(1), (c[:, 0] + c[:, 1]) / 2, (c[:, 1] + c[:, 2]) / 2])
    area = np.tile(np.linalg.norm(np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]), axis=1) / 6, 3)
    tree = cKDTree(mid)
    over = np.zeros(len(v))
    out = unit(nd.uniform_filter1d(n, 5, axis=0))
    for far, r in ((10, 8), (22, 13), (38, 19)):
        near = tree.query_ball_point(v + out * far, r, workers=4)
        over += np.array([area[k].sum() if k else 0.0 for k in near]) / (np.pi * r * r)
    return 1 - much * (1 - np.exp(-0.55 * over))


def even_by(a, want, run, short, m):
    """Rows of a (its first three columns a line) at m places each, closer together where `want` is high, up to `short` of the way."""
    step = np.diff(run, axis=1) * (want[:, 1:] + want[:, :-1]) / 2
    s = np.concatenate([np.zeros((len(a), 1)), np.cumsum(step, 1)], 1)
    out = np.empty((len(a), m, a.shape[2]))
    for i in range(len(a)):
        end = np.interp(run[i, -1] * short[i], run[i], s[i])
        at = np.linspace(0, end, m)
        for k in range(a.shape[2]):
            out[i, :, k] = np.interp(at, s[i], a[i, :, k])
    return out
