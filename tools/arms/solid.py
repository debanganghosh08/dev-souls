"""Shapes for tools/build_arms.py. Everything is a grid of points swept along something: a blade is a section drawn
out along the arm, a pommel is turned, a shield is a sheet. Metres; arms are drawn point up (+y), grip centre at the
origin, edge or striking face towards +x. A Part keeps its own flat coordinates in metres (a across, b along), which
is what the painter works in."""
import numpy as np


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bump(x, mid, wide):
    return np.exp(-((np.asarray(x, float) - mid) / wide) ** 2)


class Part:
    """points (rows, cols, 3); `ring`: the last column is the first again. `rows`/`cols`: which lines are creases."""

    def __init__(self, points, skin, ring=True, rows=(), cols=(), dense=(1.0, 1.0), flat=None, look=None, name=""):
        p = np.asarray(points, float)
        self.p = np.concatenate([p, p[:, :1]], 1) if ring else p
        self.ring, self.skin, self.look, self.dense, self.name = ring, skin, look or {}, dense, name
        self.rows, self.cols = set(rows), set(cols)
        if ring and 0 in self.cols:
            self.cols.add(self.p.shape[1] - 1)
        if flat is None:
            across = np.linalg.norm(np.diff(self.p, axis=1), axis=2).max(0)
            along = np.linalg.norm(np.diff(self.p, axis=0), axis=2)
            along = np.maximum(along.mean(1), 0.6 * along.max(1))
            a = np.concatenate([[0], np.cumsum(across)])
            b = np.concatenate([[0], np.cumsum(along)])
            self.flat = np.stack([np.tile(a, (len(b), 1)), np.tile(b[:, None], (1, len(a)))], -1)
        else:
            self.flat = np.asarray(flat, float)
            self.flat = self.flat - self.flat.reshape(-1, 2).min(0)
        self.size = self.flat.reshape(-1, 2).max(0)
        self.from_ = np.zeros(2)  # where this piece begins on the whole it was cut from

    def halves(self):
        """The same piece as two, one after the other along its length, so that a long pole need not lie on the sheet
        in one go. What is painted on them runs on across the cut."""
        r = self.p.shape[0]
        b = self.flat[:, 0, 1]
        k = int(np.clip(np.argmin(np.abs(b - b[-1] / 2)), 1, r - 2))
        out = []
        for lo, hi in ((0, k + 1), (k, r)):
            q = Part.__new__(Part)
            q.__dict__.update(self.__dict__)
            q.p, q.flat = self.p[lo:hi], self.flat[lo:hi] - [0, b[lo]]
            q.rows = {h - lo for h in self.rows if lo <= h < hi}
            q.size, q.from_ = self.flat[lo:hi].reshape(-1, 2).max(0) - [0, b[lo]], self.from_ + [0, b[lo]]
            q.whole = getattr(self, "whole", self.size)
            out.append(q)
        return out

    def move(self, turn=None, by=(0, 0, 0)):
        if turn is not None:
            self.p = self.p @ np.asarray(turn, float).T
        self.p = self.p + np.asarray(by, float)
        return self

    def mesh(self):
        """-> verts, normals, flat uvs, tris; corners are split at creases, and only there and at the uv seam."""
        r, c = self.p.shape[:2]
        i, j = np.meshgrid(np.arange(r - 1), np.arange(c - 1), indexing="ij")
        i, j = i.ravel(), j.ravel()
        # the shorter diagonal of every cell
        d1 = np.linalg.norm(self.p[i, j] - self.p[i + 1, j + 1], axis=1)
        d2 = np.linalg.norm(self.p[i + 1, j] - self.p[i, j + 1], axis=1)
        one = d1 <= d2
        corner = lambda di, dj: np.stack([i + di, j + dj, i, j], 1)
        A, B, C, D = corner(0, 0), corner(0, 1), corner(1, 0), corner(1, 1)
        t = np.concatenate([np.stack([A, D, C], 1)[one], np.stack([A, B, D], 1)[one], np.stack([A, B, C], 1)[~one], np.stack([B, D, C], 1)[~one]])
        ri, cj, ci, cc = t[..., 0], t[..., 1], t[..., 2], t[..., 3]
        hr, hc = np.isin(ri, list(self.rows)), np.isin(cj, list(self.cols))
        side_r, side_c = np.where(hr, ci, -1), np.where(hc, cc, -1)
        pos = self.p[ri, cj]
        face = np.cross(pos[:, 1] - pos[:, 0], pos[:, 2] - pos[:, 0])
        keep = np.linalg.norm(face, axis=1) > 1e-13
        ri, cj, side_r, side_c, pos, face = ri[keep], cj[keep], side_r[keep], side_c[keep], pos[keep], face[keep]
        same = cj % (c - 1) if self.ring else cj
        shut = np.linalg.norm(self.p - self.p[:, :1], axis=2).max(1) < 1e-7  # a row drawn together to a point
        same = np.where(shut[ri] & ~hr[keep], 0, same)
        key = np.stack([ri, same, side_r, side_c], -1).reshape(-1, 4)
        _, inv = np.unique(key, axis=0, return_inverse=True)
        n = np.zeros((inv.max() + 1, 3))
        np.add.at(n, inv.ravel(), np.repeat(face, 3, 0))
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-15)
        full = np.concatenate([np.stack([ri, cj], -1).reshape(-1, 2), inv.reshape(-1, 1)], 1)
        u, first, idx = np.unique(full, axis=0, return_index=True, return_inverse=True)
        verts, uv = self.p[u[:, 0], u[:, 1]], self.flat[u[:, 0], u[:, 1]]
        return verts, n[u[:, 2]], uv, idx.reshape(-1, 3)


# ---- outlines of a cut across something, (cols, 2), counter-clockwise seen from its end

def oval(rx, rz, n=16, power=2.0):
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    c, s = np.cos(a), np.sin(a)
    k = lambda v: np.sign(v) * np.abs(v) ** (2 / power)
    return np.stack([rx * k(c), rz * k(s)], 1)


def block(w, h, cut):
    """A rectangle with its corners taken off."""
    x, y = w / 2, h / 2
    return np.array([[x, -y + cut], [x, y - cut], [x - cut, y], [-x + cut, y], [-x, y - cut], [-x, -y + cut], [-x + cut, -y], [x - cut, -y]])


def sweep(path, cuts, side=(1, 0, 0), cap=(True, True), creases=(), **kw):
    """`cuts` (one per point of `path`) laid square to the path; cut x lies along `side`. Ends are closed flat."""
    path = np.asarray(path, float)
    cuts = np.asarray(cuts, float)
    if cuts.ndim == 2:
        cuts = np.tile(cuts, (len(path), 1, 1))
    way = np.gradient(path, axis=0)
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    x = np.asarray(side, float) - way * (way @ np.asarray(side, float))[:, None]
    x /= np.linalg.norm(x, axis=1, keepdims=True)
    z = np.cross(x, way)
    rows = path[:, None] + cuts[..., :1] * x[:, None] + cuts[..., 1:] * z[:, None]
    hard = set(creases)
    if cap[0]:
        rows = np.concatenate([np.repeat(rows[:1].mean(1, keepdims=True), rows.shape[1], 1), rows])
        hard = {h + 1 for h in hard} | {1}
    if cap[1]:
        hard |= {len(rows) - 1}
        rows = np.concatenate([rows, np.repeat(rows[-1:].mean(1, keepdims=True), rows.shape[1], 1)])
    return Part(rows[:, ::-1], kw.pop("skin"), rows=hard, **kw)


def upright(ys, cuts, **kw):
    """The usual case: along +y, cut x along x."""
    ys = np.asarray(ys, float)
    return sweep(np.stack([ys * 0, ys, ys * 0], 1), cuts, **kw)


def turned(profile, n=16, squash=1.0, axis="y", at=(0, 0, 0), creases=(), **kw):
    """`profile` [(radius, along)] turned round an axis; ends on the axis are closed by themselves."""
    prof = np.asarray(profile, float)
    a = np.linspace(0, 2 * np.pi, n, endpoint=False)
    ring = np.stack([np.cos(a), np.sin(a) * squash], 1)
    p = np.stack([prof[:, :1] * ring[None, :, 0], np.tile(prof[:, 1:], (1, n)), -prof[:, :1] * ring[None, :, 1]], -1)
    # out of y: the axis onto x or z
    if axis == "z":
        p = p[..., [0, 2, 1]] * [1, -1, 1]
    elif axis == "x":
        p = p[..., [1, 0, 2]] * [1, -1, 1]
    return Part(p + np.asarray(at, float), kw.pop("skin"), rows=creases, **kw)


def sheet(inner_out, bend, thick, skin, look=None, flip=False, dense=(1, 1), name="", creases=()):
    """One face of a board: rings of (x, y) from the middle outwards, `bend(x, y)` -> z. Flat uvs are the plan view."""
    q = np.asarray(inner_out, float)
    z = bend(q[..., 0], q[..., 1]) + thick
    p = np.concatenate([q, z[..., None]], -1)
    p = np.concatenate([p, p[:, :1]], 1)
    flat = p[..., :2] * ([-1, 1] if flip else [1, 1])
    if not flip:
        p, flat = p[:, ::-1], flat[:, ::-1]
    return Part(p[::-1], skin, ring=False, flat=flat[::-1], look=look, dense=dense, name=name, rows=creases)


def edges(verts, tris):
    """Creases of a closed surface: points along them, how sharp (radians, + for a ridge, - for a hollow)."""
    w, inv = np.unique(np.round(verts, 6), axis=0, return_inverse=True)
    t = inv.reshape(-1)[tris]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 2] != t[:, 0])]
    n = np.cross(w[t[:, 1]] - w[t[:, 0]], w[t[:, 2]] - w[t[:, 0]])
    ln = np.linalg.norm(n, axis=1)
    t, n = t[ln > 1e-13], n[ln > 1e-13] / ln[ln > 1e-13][:, None]
    seen, pts, how = {}, [], []
    for f, tri in enumerate(t):
        for a, b in ((0, 1), (1, 2), (2, 0)):
            k = (min(tri[a], tri[b]), max(tri[a], tri[b]))
            if k not in seen:
                seen[k] = f
                continue
            g = seen[k]
            ang = np.arccos(np.clip(n[f] @ n[g], -1, 1))
            if ang < 0.12:
                continue
            far = w[[v for v in t[g] if v not in k][0]] - w[k[0]] if any(v not in k for v in t[g]) else 0
            sign = -1 if n[f] @ far > 1e-9 else 1
            m = max(2, int(np.linalg.norm(w[k[0]] - w[k[1]]) / 0.0012))
            s = np.linspace(0, 1, m)[:, None]
            pts.append(w[k[0]] * (1 - s) + w[k[1]] * s)
            how.append(np.full(m, sign * ang))
    if not pts:
        return np.zeros((0, 3)), np.zeros(0)
    return np.concatenate(pts), np.concatenate(how)
