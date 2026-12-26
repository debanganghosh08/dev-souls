"""The women's garments that are cut from the body itself (tools/build_women.py): tops, sleeves, hose and shoes. Every body
of MakeHuman has the same mesh, so a cut drawn once by distances sits on all of them and moves as the skin under it does.
Cloth is not skin, though: it bridges what lies between two hills (hull), is smoothed, and never comes nearer than its
own thickness. Metres, y up, facing +z, on the wanderer's heights (folk.Frame)."""
import geom
import lined
import numpy as np
import plate
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from tailor import ease

TILE = plate.TILE
TH = np.linspace(-np.pi, np.pi, 73)
ARM = ("UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb")


class Piece:
    """Split vertices with all that travels to the shader. `along` and `dist`: metres along the nearest hem and away from
    it (trims are sewn there). `hang`: from the place a hanging point is held by to the point itself, 0 where it is not."""
    KEYS = ("verts", "normals", "uvs", "weights", "along", "dist", "hang", "place")

    def __init__(self, verts, tris, uvs, weights, along=None, dist=None, hang=None, weld=1e-5):
        n = len(verts)
        self.verts, self.tris, self.uvs, self.weights = np.asarray(verts, float), np.asarray(tris, int), np.asarray(uvs, float), np.asarray(weights, float)
        self.along = np.zeros(n) if along is None else np.asarray(along, float)
        self.dist = np.ones(n) if dist is None else np.asarray(dist, float)
        self.hang = np.zeros((n, 3)) if hang is None else np.asarray(hang, float)
        self.place = np.unique(np.round(self.verts / weld).astype(int), axis=0, return_inverse=True)[1].reshape(-1)
        a = self.place[self.tris]
        self.tris = self.tris[(a[:, 0] != a[:, 1]) & (a[:, 1] != a[:, 2]) & (a[:, 2] != a[:, 0])]
        self.smooth()

    def smooth(self):
        m = self.place.max() + 1
        p = np.zeros((m, 3))
        p[self.place] = self.verts
        self.normals = geom.smooth_normals(p, self.place[self.tris])[self.place]

    def thin(self, target, guard=None):
        if target and len(self.tris) > target:
            t = geom.thin_out(self.verts, self.normals, self.uvs, self.tris, target, self.place, guard)
            used, self.tris = geom.compact(t, len(self.verts))
            for k in self.KEYS:
                setattr(self, k, getattr(self, k)[used])
        return self


def halved(piece, far):
    """A piece with every edge longer than `far` over the breast split in the middle: a pack's net is too wide there to be round."""
    on, t = over_breast(piece), piece.tris
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
    e, back = np.unique(e, axis=0, return_inverse=True)
    # an edge is split by where it runs, so that both sides of a seam in the uvs split alike
    split = on[e].all(1) & (np.linalg.norm(piece.verts[e[:, 0]] - piece.verts[e[:, 1]], axis=1) > far)
    new = np.where(split, len(piece.verts) + np.cumsum(split) - 1, -1)[back.reshape(3, -1)].T
    pair = e[split]
    for k in Piece.KEYS:
        if k != "place":
            a = getattr(piece, k)
            setattr(piece, k, np.concatenate([a, a[pair].mean(1).astype(a.dtype)]))
    out = []
    for (a, b, c), (x, y, z) in zip(t.tolist(), new.tolist()):  # x between a and b, y between b and c, z between c and a
        for _ in range(3):  # turned until the split edges come first
            if x >= 0 and (y >= 0 or z < 0) or x < 0 and y < 0 and z < 0:
                break
            a, b, c, x, y, z = b, c, a, y, z, x
        if x < 0:
            out.append((a, b, c))
        elif y < 0:
            out += [(a, x, c), (x, b, c)]
        elif z < 0:
            out += [(x, b, y), (a, x, y), (a, y, c)]
        else:
            out += [(a, x, z), (x, b, y), (z, y, c), (x, y, z)]
    piece.tris = np.array(out)
    piece.place = np.unique(np.round(piece.verts / 1e-5).astype(int), axis=0, return_inverse=True)[1].reshape(-1)
    return piece


def over_breast(piece):
    """Which points of a piece lie in front over the chest."""
    p, n = piece.verts, piece.normals
    return (np.abs(p[:, 0]) < 0.17) & (p[:, 2] > 0.02) & (p[:, 1] > 1.235) & (p[:, 1] < 1.50) & (n[:, 2] > 0.15)


def kept(piece, step=0.018):
    """What thinning never takes: a point of the cloth every `step` over the breast. Spanned by a few long triangles the lined
    round of it would come out as flats with points between."""
    p, k = piece.verts, np.flatnonzero(over_breast(piece))
    out = np.zeros(len(p))
    if len(k):
        near, free, first = cKDTree(p[k]).query_ball_point(p[k], step), np.ones(len(k), bool), []
        for i in range(len(k)):  # none nearer to another than a step, or slivers come between them
            if free[i]:
                first.append(k[i])
                free[near[i]] = False
        out[np.isin(piece.place, piece.place[first])] = 1e9
    return out


def sew(*pieces):
    """Several pieces as one."""
    out, at = Piece.__new__(Piece), np.cumsum([0] + [len(p.verts) for p in pieces])
    places = np.cumsum([0] + [p.place.max() + 1 for p in pieces])
    for k in Piece.KEYS:
        setattr(out, k, np.concatenate([getattr(p, k) + (places[i] if k == "place" else 0) for i, p in enumerate(pieces)]))
    out.tris = np.concatenate([p.tris + a for p, a in zip(pieces, at)])
    return out


def loose(mesh):
    """What plate/gear/mantle/folk hand back, as a Piece (their uvs run downwards or up as they like)."""
    v, t, u, w = mesh[:4]
    return Piece(v, t, u, w)


def clip(a, tris, d):
    """Keeps d > 0 of a mesh and draws the line cleanly through the triangles it crosses. `a`: arrays by vertex."""
    d = np.where(np.abs(d) < 1e-6, 1e-6, d)
    n = (d[tris] > 0).sum(1)
    rows, made, pairs = [tuple(t) for t in tris[n == 3]], {}, []

    def mid(i, j):
        k = (min(i, j), max(i, j))
        if k not in made:
            made[k] = len(d) + len(pairs)
            pairs.append(k)
        return made[k]

    for t in tris[(n == 1) | (n == 2)]:
        poly = []
        for k in range(3):
            i, j = t[k], t[(k + 1) % 3]
            if d[i] > 0:
                poly.append(i)
            if (d[i] > 0) != (d[j] > 0):
                poly.append(mid(i, j))
        rows += [(poly[0], poly[k], poly[k + 1]) for k in range(1, len(poly) - 1)]
    if pairs:
        i, j = np.array(pairs).T
        f = d[i] / (d[i] - d[j])
        a = {k: np.concatenate([x, x[i] * (1 - f.reshape(-1, *[1] * (x.ndim - 1))) + x[j] * f.reshape(-1, *[1] * (x.ndim - 1))]) for k, x in a.items()}
    used, t = geom.compact(np.array(rows, int), len(next(iter(a.values()))))
    return {k: x[used] for k, x in a.items()}, t


def ring(edges, n):
    e = np.unique(np.concatenate([edges, edges[:, ::-1]]), axis=0)
    return e, np.maximum(np.bincount(e[:, 0], minlength=n), 1)


def average(x, e, count):
    x = x.reshape(len(x), -1)
    out = np.stack([np.bincount(e[:, 0], x[e[:, 1], c], len(x)) for c in range(x.shape[1])], 1) / count[:, None]
    return out


def lined_zone(form, y, th):
    """Where cloth lies over the breast and shows nothing of it: 1 there, 0 at the shoulder, the waist and the back."""
    up = y - form.bust
    return ease(0.150, 0.100, up) * ease(-0.170, -0.105, up) * ease(1.95, 1.50, np.abs(th))


def let_out(lack, rows, cols):
    """Room so that nothing lacks: each lack spread `rows` and `cols` wide and evened over as much. No small shape is left of it."""
    pad = 2 * rows
    x = ndimage.maximum_filter(np.pad(np.maximum(lack, 0)[:, :-1], ((pad, pad), (0, 0)), mode="edge"), (2 * rows + 1, 2 * cols + 1), mode=("nearest", "wrap"))
    x = ndimage.gaussian_filter(x, (rows / 2, cols / 2), mode=("nearest", "wrap"))[pad:-pad]
    return np.concatenate([x, x[:, :1]], 1)


def smooth_look(form, table, y, th):
    """Form.look() without the corners a straight line from row to row leaves: a spline through the table."""
    i = np.clip((np.asarray(y, float) - form.ys[0]) / 0.01, 0, len(form.ys) - 1.0)
    j = np.mod(np.asarray(th, float) + np.pi, 2 * np.pi) / (2 * np.pi) * (len(TH) - 1)
    return ndimage.map_coordinates(np.concatenate([table[:, -7:-1], table[:, :-1], table[:, :7]], 1), [i, j + 6], order=3, mode="nearest")


def evened(form, table, least):
    """A table with the shapes of the breast evened out of it, let out again softly where it came nearer than `least`."""
    y, th = np.meshgrid(form.ys, TH, indexing="ij")
    zone, wide = lined_zone(form, y, th), 4
    soft = ndimage.gaussian_filter(table[:, :-1], (3.0, wide), mode=("nearest", "wrap"))
    out = table + (np.concatenate([soft, soft[:, :1]], 1) - table) * zone
    return out + let_out((least - out) * zone, 3, wide)


def evened_w(form):
    """The body's own weights evened out over the chest: what the edge of a top follows, without every step in them."""
    if not hasattr(form, "_evened"):
        w, m = form.w.copy(), ease(1.2, 1.3, form.v[:, 1]) * (1 - ease(0.4, 0.8, form.arm))
        for _ in range(20):
            w = w + m[:, None] * 0.7 * (average(w, form.e, form.count) - w)
        form._evened = w
    return form._evened


def one_chest(form):
    """The weights of cloth over the breast: one and the same from under it to over it. The padded shape stands
    well off the bones, so where the body's weights go from Torso to Chest it would crease as soon as she stands
    at ease; as one stiff cup it only goes along. Eased into the body's own weights above, below and at the arms."""
    if not hasattr(form, "_one"):
        y = form.v[:, 1]
        m = ease(form.bust - 0.20, form.bust - 0.13, y) * ease(form.bust + 0.16, form.bust + 0.10, y) * (1 - ease(0.10, 0.50, form.arm))
        for _ in range(12):
            m = average(m[:, None], form.e, form.count)[:, 0]
        core = (np.abs(y - form.bust) < 0.08) & (form.arm < 0.02)
        mean = form.w[core].mean(0)
        mean[mean < 0.02] = 0.0
        mean = mean / mean.sum()
        # towards the shoulders it goes over into the body's own, evened: a step in those would crease the cloth as she moves
        own = form.w + (evened_w(form) - form.w) * (ease(form.bust + 0.02, form.bust + 0.09, y) * (1 - ease(0.45, 0.80, form.arm)))[:, None]
        w = own + (mean[None, :] - own) * m[:, None]
        for _ in range(4):
            w = w + m[:, None] * 0.5 * (average(w, form.e, form.count) - w)
        form._one = w / w.sum(1, keepdims=True)
    return form._one


class Form:
    """A dressmaker's dummy of one body."""

    def __init__(self, base, body, weights, bones):
        import mh
        self.body, self.bones, self.joints = body, list(bones), body.joints
        self.ix = {n: k for k, n in enumerate(self.bones)}
        self.v, self.w = body.verts[:13380], weights[:13380]
        self.tris = mh.fan(base.body)[0]
        self.uv_tris, self.base = mh.fan(base.body)[1], base
        self.n = geom.smooth_normals(self.v, self.tris)
        edges = np.concatenate([self.tris[:, [0, 1]], self.tris[:, [1, 2]], self.tris[:, [2, 0]]])
        self.e, self.count = ring(edges, len(self.v))
        self.arm = self.w[:, [k for n, k in self.ix.items() if n.startswith(ARM)]].sum(1)
        a = self.arm.copy()
        for _ in range(12):  # an armhole is a clean line
            a = 0.4 * a + 0.6 * average(a, self.e, self.count)[:, 0]
        self.armhole = a
        self.side = np.where(self.v[:, 0] >= 0, 1.0, -1.0)
        self.table()

    def table(self):
        """The hull of the trunk (and of both legs together) by height and angle."""
        v = self.v[(self.arm < 0.45) & (self.v[:, 1] < 1.56)]
        self.ys = np.arange(0.10, 1.555, 0.01)
        mids, rows = [], []
        for y in self.ys:
            off = np.abs(v[:, 1] - y)
            s = v[off < max(0.012, np.partition(off, 40)[40])][:, [0, 2]]
            mids.append((s[:, 1].max() + s[:, 1].min()) / 2 if y > 0.8 else np.nan)
            rows.append(s)
        mids = np.array(mids)
        mids = np.where(np.isnan(mids), mids[np.argmax(~np.isnan(mids))], mids)
        for _ in range(12):
            mids[1:-1] = (mids[:-2] + 2 * mids[1:-1] + mids[2:]) / 4
        self.mid = mids
        r = np.array([plate.reach(s, np.array([0.0, m]), TH) for s, m in zip(rows, mids)])
        self.hull = plate.calm(r, 3)
        self.hull[:, -1] = self.hull[:, 0]
        girth = np.hypot(np.diff(self.hull * np.sin(TH), axis=1), np.diff(self.hull * np.cos(TH), axis=1)).sum(1)
        at = (self.ys > 1.16) & (self.ys < 1.30)
        self.waist = float(np.clip(self.ys[at][np.argmin(girth[at])], 1.185, 1.255))
        front = np.abs(TH) < 0.7
        up = (self.ys > 1.30) & (self.ys < 1.46)
        depth = (self.hull * np.cos(TH))[:, front].max(1) + self.mid
        self.bust = float(self.ys[up][np.argmax(depth[up])])
        # necklines are modest: they end well over the breast, a pointed one a little lower than a straight one
        self.modest, self.vee = max(1.498, self.bust + 0.110), max(1.474, self.bust + 0.090)
        # cloth goes straight from the breast to the waist, not in under it
        cloth = self.hull.copy()
        span = (self.ys >= self.waist) & (self.ys <= self.bust)
        k = np.nonzero(span)[0]
        f = (self.ys[k] - self.ys[k[0]]) / max(self.ys[k[-1]] - self.ys[k[0]], 1e-6)
        line = cloth[k[0]][None] * (1 - f[:, None]) + cloth[k[-1]][None] * f[:, None]
        cloth[k] = np.maximum(cloth[k], cloth[k] * 0.45 + line * 0.55)
        cloth = plate.calm(cloth, 3)
        # over the breast woven stuff has the great shape only, bridges what lies between, and stands off by a finger
        ys, th = self.ys[:, None], np.abs(TH)[None]
        wide = lambda a, s: ndimage.gaussian_filter1d(ndimage.gaussian_filter1d(a, s, axis=0), s * 1.7, axis=1, mode="wrap")
        soft = wide(cloth, 4.4)
        soft = soft + wide(ndimage.maximum_filter(np.clip(cloth - soft, 0, None), (11, 21)), 4.0) + 0.005
        at = ease(self.bust + 0.14, self.bust + 0.05, ys) * ease(self.bust - 0.20, self.bust - 0.08, ys) * ease(1.95, 1.35, th)
        self.cloth = cloth + (soft - cloth) * at
        self.cloth[:, -1] = self.cloth[:, 0]
        self.over = self.cloth

    @property
    def on(self):
        """The weights of cloth: the body's own, and over the breast of a woman those of one_chest()."""
        return one_chest(self) if getattr(self, "lined_chest", False) else self.w

    def look(self, table, y, th):
        """table(y, th), smoothly between its rows."""
        i = np.clip((np.asarray(y, float) - self.ys[0]) / 0.01, 0, len(self.ys) - 1.001)
        j = (np.mod(np.asarray(th, float) + np.pi, 2 * np.pi)) / (2 * np.pi) * (len(TH) - 1)
        j = np.clip(j, 0, len(TH) - 1.001)
        a, b, f, g = i.astype(int), j.astype(int), i % 1, j % 1
        return (table[a, b] * (1 - f) + table[a + 1, b] * f) * (1 - g) + (table[a, b + 1] * (1 - f) + table[a + 1, b + 1] * f) * g

    def middle(self, y):
        return np.interp(y, self.ys, self.mid)

    def polar(self, p):
        z = p[:, 2] - self.middle(p[:, 1])
        return np.arctan2(p[:, 0], z), np.hypot(p[:, 0], z)

    def draped(self, off, rounds=10, table=None, over=None):
        """The whole body in cloth of `off` metres: trunk on its hull, limbs close; smoothed and never nearer than off."""
        table = self.cloth if table is None else table
        v, y = self.v, self.v[:, 1]
        off = np.broadcast_to(np.asarray(off, float), len(v))
        th, r = self.polar(v)
        k = ease(1.50, 1.41, y) * ease(0.80, 0.95, y) * (1 - ease(0.10, 0.55, self.arm))
        want = np.maximum(self.look(table, y, th), r)
        grown = r + (want - r) * k
        p = np.stack([grown * np.sin(th), y, self.middle(y) + grown * np.cos(th)], 1) + self.n * off[:, None]
        n = self.n
        for q in range(rounds):
            p = 0.45 * p + 0.55 * average(p, self.e, self.count)
            n = geom.smooth_normals(p, self.tris) if q % 3 == 0 else n
            lack = np.clip(off * 0.9 - ((p - v) * self.n).sum(1), 0, None)
            p = p + self.n * lack[:, None]
        # the skin's mesh is drawn in rings there and hangs over itself: the cloth's is evened out before it is laid
        sides = (1.80, 1.30) if off.max() > 0.018 else (1.50, 1.00)  # what is worn over other things does not follow her side
        at = self.chest_mask(p, self.arm, sides)
        q = p.copy()
        for _ in range(90):
            q = q + at[:, None] * (average(q, self.e, self.count) - q)
        q = self.calm_chest(q, off, self.arm, table, sides)
        seam = 4 * at * (1 - at)  # where it goes over into the armhole and the shoulder it is eased, not creased
        for _ in range(10):
            seam = np.maximum(seam, average(seam, self.e, self.count)[:, 0])
        seam = seam * ease(0.75, 0.45, self.arm)
        th, r = self.polar(q)
        for _ in range(14):  # how far it stands out is evened, not where on the cloth a point is: that would bunch it (and more
            # rounds flatten the outer side of the breast, which leaves a ridge before the armhole)
            r = r + 0.7 * seam * (average(r, self.e, self.count)[:, 0] - r)
        q = np.stack([r * np.sin(th), q[:, 1], self.middle(q[:, 1]) + r * np.cos(th)], 1)
        self.laid = v + (q - v) * at[:, None]  # necklines are drawn on the cloth, not on what is under it
        return q

    def chest_mask(self, p, arm, sides=(1.50, 1.00)):
        y, th = p[:, 1], self.polar(p)[0]
        return ease(self.bust + 0.13, self.bust + 0.07, y) * ease(self.bust - 0.20, self.bust - 0.125, y) * ease(*sides, np.abs(th)) * (1 - ease(0.10, 0.40, arm))

    def calm_chest(self, p, off, arm, table=None, sides=(1.50, 1.00)):
        """Lays cloth over the breast on the dummy's table alone: nothing of the skin's own small shapes is left in it."""
        th, r = self.polar(p)
        y = p[:, 1]
        at = self.chest_mask(p, arm, sides)
        r = r + (smooth_look(self, self.cloth if table is None else table, y, th) + off - r) * at
        return np.stack([r * np.sin(th), y, self.middle(y) + r * np.cos(th)], 1)

    def calm_normals(self, p, n, off, arm, table=None, sides=(1.50, 1.00)):
        """The shading of that same evened shape for cloth laid on it: a pack's net has too few points there to give its own."""
        table, (th, _), y = self.cloth if table is None else table, self.polar(p), p[:, 1]

        def at(t, h):
            r = smooth_look(self, table, h, t) + off
            return np.stack([r * np.sin(t), h, self.middle(h) + r * np.cos(t)], 1)
        out = np.cross(at(th, y + 0.006) - at(th, y - 0.006), at(th + 0.03, y) - at(th - 0.03, y))
        out *= np.sign((out * np.stack([np.sin(th), 0 * th, np.cos(th)], 1)).sum(1))[:, None] / np.maximum(np.linalg.norm(out, axis=1), 1e-12)[:, None]
        n = n + (out - n) * (self.chest_mask(p, arm, sides) * ((out * n).sum(1) > 0.3))[:, None]
        return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)

    def hug(self, p, f, off):
        """Over the shoulders and behind the neck an edge lies on the body: from in front nobody looks in under it."""
        off = (off * ease(-0.002, 0.045, f) + 0.0012)[:, None]  # and there it lies close
        k = ease(0.060, 0.012, f) * ease(1.485, 1.525, self.v[:, 1]) * ease(0.150, 0.095, self.v[:, 2]) * (1 - ease(0.3, 0.6, self.arm))
        return p + (self.v + self.n * off - p) * k[:, None]

    def lay_over(self, pieces):
        """The table of what stands out furthest at the hips, skirts and all: what is bound over them keeps clear of the pleats."""
        v = np.concatenate([p.verts for p in pieces])
        v = v[(v[:, 1] > self.waist - 0.20) & (v[:, 1] < self.waist + 0.03)]
        self.over = self.cloth.copy()
        for i in np.nonzero((self.ys > self.waist - 0.17) & (self.ys < self.waist + 0.02))[0]:
            s = v[np.abs(v[:, 1] - self.ys[i]) < 0.013]
            if len(s) > 30:
                self.over[i] = np.maximum(self.over[i], plate.reach(s[:, [0, 2]], np.array([0.0, self.mid[i]]), TH))
        near = (self.ys > self.waist - 0.17) & (self.ys < self.waist + 0.06)
        self.over[near] = np.maximum(plate.calm(self.over, 2), self.over)[near]
        self.over[:, -1] = self.over[:, 0]

    def bumps(self, piece):
        """How uneven a piece is over the breast: the sharpest turn of its shading there, in radians a metre, from one
        point to the next. Cloth that hangs turns by 10 to 30; cut from the skin it has small shapes that turn by 60 to 200."""
        at, hem, n = (np.zeros((piece.place.max() + 1, *np.shape(x)[1:])) for x in (piece.verts, piece.dist, piece.normals))
        at[piece.place], hem[piece.place], n[piece.place] = piece.verts, piece.dist, piece.normals
        t = piece.place[piece.tris]
        links = coo_matrix((np.ones(t.size), (t.ravel(), np.roll(t, 1, 1).ravel())), shape=(len(at),) * 2)
        whole = connected_components(links, directed=False)[1]  # a lace or a band is a thing of its own
        th, r = self.polar(at)
        big = np.bincount(whole, (np.abs(th) < 0.9) & (np.abs(at[:, 1] - self.bust) < 0.09))[whole] > 20
        here = big & (np.abs(th) < 0.9) & (np.abs(at[:, 1] - self.bust) < 0.09) & (hem > 0.025)
        e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
        e = e[here[e].all(1)]
        if not len(e):
            return 0.0
        turn = np.arccos(np.clip((n[e[:, 0]] * n[e[:, 1]]).sum(1), -1, 1)) / np.maximum(np.linalg.norm(at[e[:, 0]] - at[e[:, 1]], axis=1), 0.008)
        self.worst = np.round(at[e[np.argmax(turn), 0]], 3).tolist()
        return float(turn.max())

    def limb(self, p):
        """How far along the arm a point is: 0 shoulder, 1 elbow, 2 wrist; and its angle round the arm (0 in front)."""
        s, th = np.zeros(len(p)), np.zeros(len(p))
        for side, sign in (("L", 1), ("R", -1)):
            a, b, c = (self.joints[f"{n}.{side}"] for n in ("UpperArm", "LowerArm", "Wrist"))
            here = p[:, 0] * sign >= 0
            u1, u2 = (b - a) @ (b - a), (c - b) @ (c - b)
            t1, t2 = (p - a) @ (b - a) / u1, (p - b) @ (c - b) / u2
            low = t2 > 0
            t = np.where(low, 1 + t2, np.minimum(t1, 1.0))
            axis = np.where(low[:, None], (c - b) / np.sqrt(u2), (b - a) / np.sqrt(u1))
            from_ = np.where(low[:, None], b, a)
            d = p - from_
            d = d - axis * (d * axis).sum(1, keepdims=True)
            ahead = np.array([0, 0, 1.0]) - axis * axis[:, 2:3]
            out = np.cross(axis, ahead)
            q = np.arctan2((d * out).sum(1), (d * ahead).sum(1)) * sign
            s, th = np.where(here, t, s), np.where(here, q, th)
        return s, th

    def nearest(self, p, trunk=True, k=6):
        """Weights of the cloth on the body next to these points."""
        if not hasattr(self, "_near"):
            pick = np.nonzero((self.arm < 0.5) & (self.v[:, 1] > 0.75) & (self.v[:, 1] < 1.62))[0]
            self._near = (cKDTree(self.v[pick]), pick), (cKDTree(self.v), np.arange(len(self.v)))
        tree, pick = self._near[0 if trunk else 1]
        return self.on[pick[tree.query(p, k=k)[1]]].mean(1)


# ---- uvs: metres over TILE, unwrapped at the back or on the underside

def wrapped(piece_arrays, tris, th, turn, v_of):
    """A uv from an angle: triangles over the seam get corners of their own. -> new arrays, tris, uvs."""
    q = th[tris]
    over = np.ptp(q, axis=1) > np.pi
    low = over[:, None] & (q < 0)
    n = len(th)
    corner = tris.copy()
    need = np.unique(tris[low])
    to = np.full(n, -1)
    to[need] = n + np.arange(len(need))
    corner[low] = to[tris[low]]
    a = {k: np.concatenate([x, x[need]]) for k, x in piece_arrays.items()}
    th2 = np.concatenate([th, th[need] + 2 * np.pi])
    v2 = np.concatenate([v_of, v_of[need]])
    return a, corner, np.stack([th2 * turn, v2], 1)


def torso_piece(form, p, tris, fields, along, turn=0.17, dist_to=0, kind=None):
    """Clips the draped body by every field (metres or weight, kept where > 0). The first `dist_to`+1 fields are hems."""
    a = {"verts": p, "weights": form.on, "along": along, **{f"f{k}": f for k, f in enumerate(fields)}}
    if kind:
        a["laid"] = form.laid
        a, tris = finer(form, a, tris, kind)
    for k in range(len(fields)):
        a, tris = clip(a, tris, a[f"f{k}"])
    dist = np.min([a[f"f{k}"] for k in range(dist_to + 1)], 0)
    th = form.polar(a["verts"])[0]
    keep = {"verts": a["verts"], "weights": a["weights"], "along": a["along"], "dist": dist}
    keep, tris, uv = wrapped(keep, tris, th, turn / TILE, a["verts"][:, 1] / TILE)
    return Piece(keep["verts"], tris, uv, keep["weights"], keep["along"], np.clip(keep["dist"], 0, 1))


def finer(form, a, tris, kind, rounds=3):
    """Smaller triangles along the neckline, so that a round one is round. `a` has verts and laid; -> with f0 and along."""
    for left in range(rounds, -1, -1):
        a["f0"], a["along"] = neckline(form, kind, a["laid"])
        if not left:
            return a, tris
        near = (np.abs(a["f0"][tris]).min(1) < 0.012) | (np.ptp(np.sign(a["f0"][tris]), axis=1) > 0)
        t = tris[near]
        e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
        e, back = np.unique(e, axis=0, return_inverse=True)
        i, j, k = (back.reshape(3, -1) + len(a["verts"]))
        a = {n: np.concatenate([x, (x[e[:, 0]] + x[e[:, 1]]) / 2]) for n, x in a.items()}
        tris = np.concatenate([tris[~near], *(np.stack(q, 1) for q in ((t[:, 0], i, k), (i, t[:, 1], j), (k, j, t[:, 2]), (i, j, k)))])


def neckline(form, kind, v=None):
    """Distance in metres from the opening for the head, positive where there is cloth; and metres along it."""
    v = getattr(form, "laid", form.v) if v is None else v
    c = np.array([0.0, 1.585, form.joints["Neck"][2] + 0.012])
    d = v - c
    q = np.arctan2(d[:, 0], d[:, 2])
    a, front = np.abs(q), d[:, 2] > 0
    if kind == "round":
        r = 0.118 + 0.022 * np.cos(q) ** 2 * front + 0.004 * ease(1.0, 1.6, a)
        f = np.linalg.norm(d * [0.92, 1, 1], axis=1) - r
    elif kind == "scoop":  # a shift's, wide and gathered
        r = 0.128 + 0.030 * np.cos(q) ** 2 * front
        f = np.linalg.norm(d * [0.88, 1, 1], axis=1) - r
        f = np.where(front, np.maximum(f, form.modest + 0.004 + 0.5 * np.abs(v[:, 0]) ** 1.5 - v[:, 1]), f)
    elif kind == "boat":
        r = 0.108 + 0.004 * np.cos(q) ** 2
        f = np.linalg.norm(d * [0.72, 1, 1], axis=1) - r
    elif kind == "square":
        low = np.where(front, form.modest, 1.50)
        f = np.maximum(np.abs(v[:, 0]) - 0.104, low - v[:, 1])
    elif kind == "vee":
        low = form.vee
        front_f = (low + 1.55 * np.abs(v[:, 0]) - v[:, 1]) / 1.8
        back_f = np.linalg.norm(d, axis=1) - 0.118
        k = ease(-0.03, 0.05, d[:, 2])
        f = np.maximum(front_f, np.abs(v[:, 0]) - 0.115) * k + back_f * (1 - k)
    elif kind == "collar":
        f = 1.648 - 0.021 * np.cos(q) - v[:, 1]  # below the bend from throat to chin, which runs too flat to be cut in a line
    elif kind == "bodice":
        low = np.where(front, 1.418 + 0.10 * np.maximum(np.abs(v[:, 0]) - 0.05, 0), 1.47)
        f = np.maximum(np.abs(v[:, 0]) - 0.098, low - v[:, 1])
    else:
        raise KeyError(kind)
    if kind in ("round", "boat"):
        f = np.where(front, np.maximum(f, form.modest - v[:, 1]), f)
    if kind != "collar":  # the head above the opening is no shoulder
        f = np.minimum(f, 1.595 + 0.055 * ease(0.070, 0.088, np.abs(v[:, 0])) - v[:, 1])
    return f, q * 0.13


def lip(piece, step=0.018):
    """What must not be thinned out: the edge round the neck is seen against bare skin and keeps its curve."""
    return np.maximum(0.4 * ((piece.dist < 0.002) & (piece.verts[:, 1] > 1.43)), kept(piece, step))


def top(form, kind, off, foot, few, armhole=0.52, table=None, stiff=0):
    """A bodice without sleeves, down to `foot`."""
    p = form.draped(off, 10 + stiff, table)
    f, along = neckline(form, kind)
    if kind == "collar":  # it stands six millimetres off the neck, which folk_face.py makes narrower there
        y = form.v[:, 1]
        k = ease(1.585, 1.63, y)
        thin = 0.115 * ease(1.575, 1.62, y) * ease(1.67, 1.645, y)
        q = form.v * np.stack([1 - thin, 1 + 0 * y, 1 + 0 * y], 1) + form.n * 0.0085
        p = p * (1 - k)[:, None] + q * k[:, None]
    else:
        p = form.hug(p, f, 0.0065)
    fields = [f, (armhole - form.armhole) * 0.1, p[:, 1] - foot]
    piece = torso_piece(form, p, form.tris, fields, along, kind=kind)
    return lined.thinned(piece, few, lip, (1.0,), lined.asked(form))


def wrap_top(form, off, foot, few):
    """One side laid over the other: the hem of the upper one runs on from the neck down across to the waist."""
    p = form.draped(off, 12)
    f, along = neckline(form, "vee")
    p = form.hug(p, f, 0.0065)
    v = form.laid
    run = (form.vee - v[:, 1]) / 1.55 + v[:, 0]  # the same slope, on over the middle
    cross = np.where((v[:, 1] < form.vee + 0.015) & (v[:, 2] > form.middle(v[:, 1])), np.abs(run) / 1.2 + 0.0005, 9.0)
    out = geom.smooth_normals(p, form.tris)  # the way out of the cloth, not of the skin with its small shapes
    for _ in range(20):
        out = average(out, form.e, form.count)
    a = {"verts": p + out * (0.004 * ease(0.016, -0.016, run) * ease(form.vee + 0.01, form.vee - 0.05, v[:, 1]))[:, None], "weights": form.on, "along": np.where(cross < f, v[:, 1] * 1.2, along), "f0": f,
         "f1": (0.52 - form.armhole) * 0.1, "f2": p[:, 1] - foot, "dist": np.minimum(np.clip(f, 0, 9), cross)}
    tris = form.tris
    for k in ("f0", "f1", "f2"):
        a, tris = clip(a, tris, a[k])
    th = form.polar(a["verts"])[0]
    keep, tris, uv = wrapped({k: a[k] for k in ("verts", "weights", "along", "dist")}, tris, th, 0.17 / TILE, a["verts"][:, 1] / TILE)
    piece = Piece(keep["verts"], tris, uv, keep["weights"], keep["along"], np.clip(keep["dist"], 0, 1))
    return lined.thinned(piece, few, lip, (1.0,), lined.asked(form))


def sleeve(form, off, end, few, start=0.34, puff=None, cuff=True, rounds=6, crumple=0.0):
    """Both sleeves, from under the armhole to `end` (0 shoulder, 1 elbow, 2 wrist). `puff`: extra room by the place along."""
    s, th = form.limb(form.v)
    room = np.full(len(form.v), off, float)
    if puff is not None:
        room = room + puff(s)
    p = form.draped(room, rounds)
    if crumple:
        fold = np.sin(s * 23 + 1.7 * np.sin(th + s * 5)) * 0.6 + np.sin(s * 41 + 2 * th) * 0.3
        p = p + form.n * (crumple * fold * ease(0.1, 0.5, s) * ease(end, end - 0.15, s))[:, None]
    reach = np.where(s > 1, 0.24, 0.27)
    a = {"verts": p, "weights": form.w, "s": s, "th": th, "f0": (end - s) * reach, "f1": (form.armhole - start) * 0.1}
    tris = form.tris
    a, tris = clip(a, tris, a["f1"])
    a, tris = clip(a, tris, a["f0"])
    keep, tris, uv = wrapped({k: a[k] for k in ("verts", "weights", "f0")}, tris, a["th"], 0.05 / TILE, -a["s"] * 0.25 / TILE)
    dist = np.clip(keep["f0"], 0, 1) if cuff else np.ones(len(keep["f0"]))
    return Piece(keep["verts"], tris, uv, keep["weights"], uv[:, 0] * TILE, dist).thin(few)


def chemise(form, few):
    """The linen under a bodice: gathered at the neck, wide in the arm, drawn in at the wrist."""
    s, th = form.limb(form.v)
    v = form.v
    arm = ease(0.2, 0.6, form.armhole)
    wide = lambda q: 0.020 * ease(0.15, 0.7, q) * ease(1.99, 1.55, q) + 0.012 * ease(0.9, 1.5, q) * ease(1.99, 1.80, q)
    p = form.draped(0.0045 + arm * wide(s), 6)
    droop = arm * 0.020 * ease(0.9, 1.6, s) * ease(1.95, 1.8, s)
    p = p - np.array([0, 1.0, 0]) * (droop * (0.5 + 0.5 * np.clip(-form.n[:, 1], -1, 1)))[:, None]
    fold = np.sin(8 * th + 3.1 * s) * 0.55 + np.sin(13 * th + 1.3 - 4 * s) * 0.3 + np.sin(s * 19 + 2 * th) * 0.35
    p = p + form.n * (arm * 0.0052 * fold * ease(2.0, 1.9, s))[:, None]
    f, along = neckline(form, "scoop")
    p = form.hug(p, f, 0.0030)
    q = along / 0.13
    p = p + form.n * (0.0028 * np.sin(q * 34) * ease(0.055, 0.0, f) * (f > -0.03) + 0.002)[:, None]
    fields = {"f0": f, "f1": (1.985 - s) * 0.24 + (1 - arm) * 9, "f2": np.where(arm > 0.5, 1.0, v[:, 1] - 1.27)}
    a, tris = {"verts": p, "weights": form.on, "along": along, "arm": arm, "s": s, "tha": th, "laid": form.laid, **fields}, form.tris
    a, tris = finer(form, a, tris, "scoop", 2)
    for k in ("f0", "f1", "f2"):
        a, tris = clip(a, tris, a[k])
    pol = form.polar(a["verts"])[0]
    limb = a["arm"] > 0.5
    # the trunk and the arms have a uv each; a triangle belongs to where most of it is
    out = []
    mine = limb[tris].sum(1) >= 2
    for part, ang, turn, up in ((~mine, pol, 0.17, a["verts"][:, 1]), (mine, a["tha"], 0.07, -a["s"] * 0.25)):
        for sign in ((0,) if part is not mine else (1, -1)):
            t = tris[part & ((a["verts"][tris].mean(1)[:, 0] * sign > 0) if sign else True)]
            keep, t2, uv = wrapped({"verts": a["verts"], "weights": a["weights"], "along": a["along"], "f0": a["f0"], "f1": a["f1"]}, t, ang, turn / TILE, up / TILE)
            used, t2 = geom.compact(t2, len(uv))
            d = np.minimum(np.clip(keep["f0"], 0, 1), np.clip(keep["f1"], 0, 1))[used]
            out.append(Piece(keep["verts"][used], t2, uv[used], keep["weights"][used], keep["along"][used], d))
    whole = sew(*out)
    whole.place = np.unique(np.round(whole.verts / 1e-5).astype(int), axis=0, return_inverse=True)[1].reshape(-1)
    whole.smooth()
    return lined.thinned(whole, few, lip, (1.0,), lined.asked(form))


def hose(form, off, high, low, few):
    """Close legs from `low` to `high`."""
    v = form.v
    p = form.draped(off, 4)
    leg = form.w[:, [form.ix[f"{b}.{s}"] for b in ("UpperLeg", "LowerLeg", "Foot") for s in "LR"]].sum(1)
    th = np.zeros(len(v))
    for side, sign in (("L", 1), ("R", -1)):
        j = [form.joints[f"{b}.{side}"] for b in ("UpperLeg", "LowerLeg", "Foot")]
        y = np.array([q[1] for q in j])[::-1]
        cx, cz = (np.interp(v[:, 1], y, np.array([q[k] for q in j])[::-1]) for k in (0, 2))
        here = v[:, 0] * sign >= 0
        th = np.where(here, np.arctan2((v[:, 0] - cx) * sign, v[:, 2] - cz), th)
    a = {"verts": p, "weights": form.w, "f0": high - v[:, 1], "f1": v[:, 1] - low, "f2": np.where(form.arm > 0.02, -1.0, 1.0), "th": th}
    tris = form.tris
    for k in ("f2", "f0", "f1"):
        a, tris = clip(a, tris, a[k])
    keep, tris, uv = wrapped({"verts": a["verts"], "weights": a["weights"]}, tris, a["th"], 0.08 / TILE, a["verts"][:, 1] / TILE)
    return Piece(keep["verts"], tris, uv, keep["weights"]).thin(few)


def slippers(form, bones, few):
    """Turned shoes: the foot in slices from heel to toe, open over the instep; and the stocking down into them."""
    out = []
    for side, sign in (("L", 1), ("R", -1)):
        foot = form.v[(form.v[:, 1] < 0.115) & (form.v[:, 0] * sign > 0)]
        ankle, toe = form.joints[f"Foot.{side}"], form.joints[f"Toe.{side}"]
        f = (toe - ankle) * [1, 0, 1]
        f = f / np.linalg.norm(f)
        x = np.cross([0, 1.0, 0], f)
        run, over = foot @ f, foot @ x
        a, b = run.min(), run.max()
        rows, n = [], 17
        ph = np.linspace(-np.pi, np.pi, n)
        floor = foot[:, 1].min()
        for t in (0.0, 0.012, 0.05, 0.14, 0.26, 0.38, 0.50, 0.62, 0.73, 0.83, 0.91, 0.965, 0.99, 1.0):
            at = a + (b - a) * t
            near = np.abs(run - at) < 0.016
            s = np.stack([over[near], foot[near, 1]], 1)
            mid = np.array([(s[:, 0].max() + s[:, 0].min()) / 2, floor + 0.026])
            r = plate.reach(s, mid, ph)  # 0 is up, the seam runs under the sole
            r = r + 0.0065 + 0.0050 * np.clip(np.abs(ph) / np.pi * 2.2 - 1.2, 0, 1)  # the welt of the sole stands out
            tuck = min(t / 0.05, 1.0) ** 0.5 if t < 0.05 else (max(1 - ((t - 0.91) / 0.09) ** 2, 0.0) ** 0.5 if t > 0.91 else 1.0)
            r = r * (0.12 + 0.88 * tuck)
            pt = mid[None] + r[:, None] * np.stack([np.sin(ph), np.cos(ph)], 1)
            rows.append((at + (0.004 if t == 1 else -0.004 if t == 0 else 0)) * f[None] + pt[:, :1] * x[None] + np.stack([np.zeros(n), pt[:, 1], np.zeros(n)], 1))
        g = np.array(rows)
        g[..., 1] = np.maximum(g[..., 1], floor - 0.010)
        import gear
        heap = gear.Heap()
        heap.grid(g, np.stack([np.tile(ph * 0.05 / TILE, (len(rows), 1)), np.tile((np.linspace(a, b, len(rows)) / TILE)[:, None], (1, n))], -1))
        v, t, u, _ = plate.finish(heap, None)
        w = np.zeros((len(v), len(bones)))
        w[:, form.ix[f"Foot.{side}"]] = 1
        # the throat of the shoe
        rel = (v @ f - ankle @ f)
        throat = np.hypot((rel - 0.012) / 0.078, ((v @ x) - ankle @ x) / 0.062)
        d = np.where(v[:, 1] > 0.052, (throat - 1) * 0.06, 0.2)
        arr, t = clip({"v": v, "u": u, "w": w, "d": d}, t, d)
        out.append(Piece(arr["v"], t, arr["u"], arr["w"], arr["v"] @ f, np.clip(arr["d"], 0, 1)))
    stock = hose(form, 0.0022, 0.50, 0.045, few)
    return sew(*out), stock
