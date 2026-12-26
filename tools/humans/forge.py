"""The anvil of tools/build_armour.py: plates with a rolled rim, lames, straps, feathers, fur and crests, laid round
measured tubes of the body. Metres, y up, facing +z; angles round a tube are measured from the front (+z), so that
the figure's left (+x) is at +90 degrees. Every vertex carries which sheet it is made of, its colour and its wear."""
import numpy as np
from scipy.spatial import cKDTree

import plate as old
from plate import ease

PI = np.pi
STEEL, ENGRAVED, IRON, ROPE, MAIL, QUILT, HIDE, WOOL, SCALE, FUR, FEATHER, GILT, DAMASK, STITCH, EMBER, HAMMERED = range(16)
# metres of armour to one repeat of each sheet
TILE = {STEEL: 0.34, ENGRAVED: 0.17, IRON: 0.30, ROPE: 0.05, MAIL: 0.085, QUILT: 0.20, HIDE: 0.26, WOOL: 0.13, SCALE: 0.17, FUR: 0.16,
        FEATHER: 0.10, GILT: 0.17, DAMASK: 0.24, STITCH: 0.09, EMBER: 0.30, HAMMERED: 0.22}


def unit(v):
    v = np.asarray(v, float)
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def rgb(c):
    if isinstance(c, str):
        c = c.lstrip("#")
        return np.array([int(c[k:k + 2], 16) / 255 for k in (0, 2, 4)])
    return np.asarray(c, float)


class Forge:
    """What one piece of a set is made of, until it is written down."""

    def __init__(self, bones):
        self.bones, self.ix = bones, {n: k for k, n in enumerate(bones)}
        self.parts, self.n = [], 0

    def bone(self, spec, v):
        """{bone: weight} the same everywhere, an array, or a function of the points."""
        if callable(spec):
            return spec(v)
        if isinstance(spec, dict):
            w = np.zeros((len(v), len(self.bones)))
            for b, x in spec.items():
                w[:, self.ix[b]] = x
            return w / w.sum(1, keepdims=True)
        return spec

    def add(self, v, n, uv, t, sheet, tint, w, wear=0.0, edge=1.0):
        c = len(v)
        full = lambda x: np.broadcast_to(np.asarray(x, float).reshape(-1), (c,)).copy()
        self.parts.append({"v": v, "n": unit(n), "uv": np.asarray(uv, float), "t": np.asarray(t) + self.n, "sheet": np.full(c, float(sheet)),
                           "tint": np.broadcast_to(rgb(tint), (c, 3)).copy(), "wear": full(wear), "edge": full(edge), "w": self.bone(w, v)})
        self.n += c

    # ---- surfaces

    def grid(self, p, sheet, tint, w, centre=None, wrap=False, wear=0.0, edge=1.0, uv=None, flip=None, closed=False):
        """points (rows, cols, 3); `centre`: a point or points the surface looks away from."""
        p = np.asarray(p, float)
        r, c = p.shape[:2]
        n = normals(p, wrap)
        if flip is None:
            mid = p.reshape(-1, 3).mean(0) if centre is None else np.asarray(centre, float)
            flip = (n * (p - mid)).sum() < 0
        i = np.arange(r * c).reshape(r, c)
        a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
        q = p.reshape(-1, 3)
        one = np.linalg.norm(q[a] - q[e], axis=1) <= np.linalg.norm(q[b] - q[d], axis=1)
        # n = d/drow x d/dcol, so (a, d, b) looks along n
        t = np.concatenate([np.stack([a, d, e], 1)[one], np.stack([a, e, b], 1)[one], np.stack([a, d, b], 1)[~one], np.stack([b, d, e], 1)[~one]])
        area = np.linalg.norm(np.cross(q[t[:, 1]] - q[t[:, 0]], q[t[:, 2]] - q[t[:, 0]]), axis=1)
        t = t[area > 1e-11]
        if flip:
            n, t = -n, t[:, ::-1]
        if uv is None:
            uv = flat(p) / TILE[sheet]
        self.add(q, n.reshape(-1, 3), np.asarray(uv).reshape(-1, 2), t, sheet, tint, w, wear, edge)
        return n

    def plate(self, p, sheet, tint, w, trim=None, thick=0.0028, roll=0.0045, centre=None, wrap=False, uv=None, sides="tblr", bead=True):
        """A sheet of metal: the face, and round it a rim that is rolled over and shows how thick it is. `trim` is
        (sheet, colour) of the rim; `sides` which borders have one (t: first row, b: last, l and r: columns)."""
        p = np.asarray(p, float)
        r, c = p.shape[:2]
        d = np.minimum(*np.meshgrid(np.minimum(np.arange(r), np.arange(r)[::-1]), np.full(c, 99) if wrap else np.minimum(np.arange(c), np.arange(c)[::-1]), indexing="ij"))
        n = self.grid(p, sheet, tint, w, centre, wrap, wear=np.where(d == 0, 0.55, 0.0).ravel(), uv=uv)
        runs = []
        if wrap:
            runs += [(p[0], n[0], p[1], True)] if "t" in sides else []
            runs += [(p[-1], n[-1], p[-2], True)] if "b" in sides else []
        elif sides == "tblr":
            ring = [(0, j) for j in range(c)] + [(i, c - 1) for i in range(1, r)] + [(r - 1, j) for j in range(c - 2, -1, -1)] + [(i, 0) for i in range(r - 2, -1, -1)]
            i, j = np.array(ring).T
            ii, jj = np.clip(i, 1, r - 2), np.clip(j, 1, c - 2)
            runs.append((p[i, j], n[i, j], p[ii, jj], True))
        else:
            for s, (e, m, k) in {"t": (p[0], n[0], p[1]), "b": (p[-1], n[-1], p[-2]), "l": (p[:, 0], n[:, 0], p[:, 1]), "r": (p[:, -1], n[:, -1], p[:, -2])}.items():
                if s in sides:
                    runs.append((e, m, k, False))
        for e, m, k, shut in runs:
            self.rim(e, m, k - e, w, trim or (sheet, tint), thick, roll, shut, bead)
        return n

    def rim(self, e, n, inward, w, trim, thick, roll, shut, bead=True):
        way = np.gradient(e, axis=0)
        if shut:
            way[0] = way[-1] = (e[1] - e[0]) + (e[-1] - e[-2])
        way = unit(way)
        inward = unit(inward - way * (inward * way).sum(1, keepdims=True) - n * (inward * n).sum(1, keepdims=True))
        if bead:
            cut = np.array([[1.75, 0.05], [1.0, 1.0], [-0.15, 0.62], [0.1, -thick / roll]])
            wear = np.array([0.15, 0.7, 0.7, 0.3])
        else:
            cut = np.array([[0.0, 0.0], [0.0, -thick / roll], [2.2, -thick / roll]])
            wear = np.array([0.8, 0.5, 0.0])
        q = e[None] + roll * (cut[:, 0, None, None] * inward[None] + cut[:, 1, None, None] * n[None])
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(e, axis=0), axis=1))]) / TILE[trim[0]]
        across = np.linspace(0, 1, len(cut)) if trim[0] in (ROPE, STITCH) else cut[:, 0] * roll / TILE[trim[0]]
        uv = np.stack([np.tile(run, (len(cut), 1)), np.tile(across[:, None], (1, len(e)))], -1)
        self.grid(q, trim[0], trim[1], w, centre=e - n * 0.05 + inward * 0.01 if bead else e + inward * 0.05 + n * 0.02, wear=np.repeat(wear, len(e)), uv=uv, wrap=False)

    def tube(self, path, r, sheet, tint, w, sides=6, up=(0, 1, 0), flat_=1.0, wear=0.3, cap=False):
        path = np.asarray(path, float)
        r = np.broadcast_to(np.asarray(r, float), (len(path),))
        way = unit(np.gradient(path, axis=0))
        ref = np.broadcast_to(np.asarray(up, float), path.shape)
        x = unit(np.cross(way, ref))
        y = np.cross(x, way)
        a = np.linspace(0, 2 * PI, sides + 1)
        p = path[:, None] + r[:, None, None] * (np.cos(a)[None, :, None] * x[:, None] + flat_ * np.sin(a)[None, :, None] * y[:, None])
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        uv = np.stack([np.tile(run[:, None] / TILE[sheet], (1, sides + 1)), np.tile(a[None] * r.mean() / TILE[sheet] if sheet not in (ROPE,) else a[None] / (2 * PI), (len(path), 1))], -1)
        self.grid(p, sheet, tint, w, centre=path[:, None], wrap=True, wear=wear, uv=uv)

    def strap(self, path, out, width, tint, w, sheet=STITCH, thick=0.004, edge=1.0):
        """A strap along `path`, its face towards `out`."""
        path, out = np.asarray(path, float), unit(np.broadcast_to(np.asarray(out, float), np.shape(path)))
        way = unit(np.gradient(path, axis=0))
        side = unit(np.cross(out, way))
        cut = [(-0.5, -0.2), (-0.46, 1.0), (0.46, 1.0), (0.5, -0.2)]
        p = np.stack([path + side * width * a + out * thick * b for a, b in cut])
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]) / TILE[sheet]
        uv = np.stack([np.tile(run, (4, 1)), np.tile(np.array([0.0, 0.05, 0.95, 1.0])[:, None], (1, len(path)))], -1)
        self.grid(p, sheet, tint, w, centre=path - out * 0.05, uv=uv, wear=np.repeat([0.5, 0.2, 0.2, 0.5], len(path)))

    def buckle(self, at, out, along, size, tint, w, r=0.0026):
        out, along = unit(out), unit(along)
        up = np.cross(out, along)
        a = np.linspace(0, 2 * PI, 13)
        k = lambda v: np.sign(v) * np.abs(v) ** 0.5
        self.tube(at + along * size[0] / 2 * k(np.cos(a))[:, None] + up * size[1] / 2 * k(np.sin(a))[:, None], r, STEEL, tint, w, 5, out, wear=0.7)
        self.tube(np.array([at - along * size[0] / 2, at + out * 0.004, at + along * size[0] * 0.55 + out * 0.002]), r * 0.8, STEEL, tint, w, 4, out, wear=0.7)

    def rivets(self, at, out, r, tint, w, sheet=STEEL):
        """Domed heads: 12 triangles each."""
        at, out = np.asarray(at, float).reshape(-1, 3), unit(np.broadcast_to(np.asarray(out, float), np.shape(at)).reshape(-1, 3))
        x = unit(np.cross(out, [0.31, 0.87, 0.21]))
        y = np.cross(out, x)
        a = np.linspace(0, 2 * PI, 6, endpoint=False)
        ring = np.cos(a)[None, :, None] * x[:, None] + np.sin(a)[None, :, None] * y[:, None]
        v = np.concatenate([at[:, None] + ring * r, at[:, None] + ring * r * 0.6 + out[:, None] * r * 0.55, at[:, None] + out[:, None] * r * 0.8], 1)
        n = np.concatenate([ring + out[:, None] * 0.2, ring * 0.7 + out[:, None], out[:, None]], 1)
        i = np.arange(6)
        k = (i + 1) % 6
        t = np.concatenate([np.stack([i, k, k + 6], 1), np.stack([i, k + 6, i + 6], 1), np.stack([i + 6, k + 6, np.full(6, 12)], 1)])
        t = np.concatenate([t + 13 * m for m in range(len(at))])
        v, n = v.reshape(-1, 3), n.reshape(-1, 3)
        self.add(v, n, v[:, :2] / 0.1, t, sheet, tint, w, 0.7)

    def leaves(self, at, down, out, wide, long, sheet, tint, w, curl=0.0, ridge=0.15, point=0.8, edge=1.0, shade=None, rows=4):
        """Many small overlapping things: scales, feathers, tufts. One row of 8 triangles each. `at` (n, 3)."""
        at = np.asarray(at, float)
        m = len(at)
        b = lambda a, k=3: np.broadcast_to(np.asarray(a, float), (m, k)) if k else np.broadcast_to(np.asarray(a, float), (m,))
        out, down = unit(b(out)), b(down)
        down = unit(down - out * (down * out).sum(1, keepdims=True))
        side = np.cross(down, out)
        wide, long, curl = b(wide, 0), b(long, 0), b(curl, 0)
        s = np.linspace(0, 1, rows)
        shape = np.interp(s, [0, 0.35, 0.75, 1.0], [0.7, 1.0, 0.9 - 0.25 * point, 1.0 - point])
        v, n, uv = [], [], []
        for k, q in enumerate(s):
            for x in (-1.0, 0.0, 1.0):
                lift = ridge * wide * (1 - abs(x)) + curl * long * q * q
                v.append(at + down * (long * q)[:, None] + side * (x * 0.5 * wide * shape[k])[:, None] + out * lift[:, None])
                n.append(out + side * x * ridge * 2.2 - down * (curl * 1.6 * q)[:, None])
                uv.append(np.tile([0.5 + 0.5 * x * shape[k], q], (m, 1)))
        v, n, uv = np.stack(v, 1), np.stack(n, 1), np.stack(uv, 1)
        if sheet not in (FEATHER,):
            uv = uv * np.stack([wide, long], 1)[:, None] / TILE[sheet] + np.random.default_rng(3).random((m, 1, 2))
        t = []
        for k in range(rows - 1):
            for x in (0, 1):
                a = k * 3 + x
                t += [[a, a + 3, a + 4], [a, a + 4, a + 1]]
        t = np.array(t)
        q = np.cross(v[0][t[0][1]] - v[0][t[0][0]], v[0][t[0][2]] - v[0][t[0][0]])
        if q @ out[0] < 0:
            t = t[:, ::-1]
        t = np.concatenate([t + 3 * rows * k for k in range(m)])
        tone = np.broadcast_to(rgb(tint), (m, 3)) if shade is None else np.clip(rgb(tint) * np.asarray(shade)[:, None], 0, 1)
        self.add(v.reshape(-1, 3), n.reshape(-1, 3), uv.reshape(-1, 2), t, sheet, [1, 1, 1], w, np.tile(np.linspace(0, 0.5, rows).repeat(3), m) * (sheet not in (FEATHER, FUR)), edge)
        self.parts[-1]["tint"] = np.repeat(tone, 3 * rows, 0)

    def cutout(self, outline, place, sheet, tint, w, high=0.004, bevel=0.12, back=False, wear=0.4, edge=1.0):
        """A flat shape laid on something: `outline` (n, 2) counter-clockwise, `place(x, y, h)` -> points in space,
        h metres above the ground it lies on. Its rim falls away to the ground."""
        q = np.asarray(outline, float)
        if area2(q) < 0:
            q = q[::-1]
        t = ears(q)
        top, foot = place(q[:, 0], q[:, 1], np.full(len(q), high)), place(q[:, 0], q[:, 1], np.zeros(len(q)))
        e = 1e-3
        n = unit(place(q[:, 0], q[:, 1], np.full(len(q), high + e)) - top)
        f = np.cross(top[t[:, 1]] - top[t[:, 0]], top[t[:, 2]] - top[t[:, 0]])
        if (f * n[t[:, 0]]).sum() < 0:
            t = t[:, ::-1]
        self.add(top, n, q / TILE[sheet], t, sheet, tint, w, wear, edge)
        k = np.r_[np.arange(len(q)), 0]
        side = np.stack([foot[k], top[k]])
        self.grid(side, sheet, tint, w, centre=top.mean(0) - n.mean(0) * high * 0.5, wear=np.repeat([0.2, 0.9], len(k)), edge=edge)
        if back:
            self.add(foot, -n, q / TILE[sheet], t[:, ::-1], sheet, tint, w, wear, edge)

    def cloth(self, v, n, uv, t, sheet, tint, w, wear=0.0):
        self.add(v, n, uv, t, sheet, tint, w, wear)

    def done(self):
        out = {k: np.concatenate([p[k] for p in self.parts]) for k in ("v", "n", "uv", "t", "sheet", "tint", "wear", "edge", "w")}
        return out

    def count(self):
        return sum(len(p["t"]) for p in self.parts)


def normals(p, wrap):
    if wrap:
        q = np.concatenate([p[:, -2:-1], p, p[:, 1:2]], 1)
        dc = (q[:, 2:] - q[:, :-2])
    else:
        dc = np.gradient(p, axis=1) if p.shape[1] > 1 else np.zeros_like(p)
    dr = np.gradient(p, axis=0)
    n = np.cross(dr, dc)
    ln = np.linalg.norm(n, axis=-1)
    if (ln < 1e-14).any():  # a row drawn together to a point borrows its neighbour's
        good = np.where((ln > 1e-14).all(1))[0]
        for i in np.where((ln < 1e-14).any(1))[0]:
            if len(good):
                m = n[good[np.argmin(np.abs(good - i))]]
                bad = ln[i] < 1e-14
                n[i][bad] = (unit(m).mean(0) if (np.ptp(p[i], 0) < 1e-7).all() else m[bad])
    return unit(n)


def flat(p):
    """Metres along and across a grid, middle column straight."""
    across = np.concatenate([np.zeros((p.shape[0], 1)), np.cumsum(np.linalg.norm(np.diff(p, axis=1), axis=2), 1)], 1)
    across = across - across[:, [p.shape[1] // 2]]
    along = np.concatenate([np.zeros((1, p.shape[1])), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)], 0)
    return np.stack([across, 0.5 * along + 0.5 * along.mean(1, keepdims=True)], -1)


def area2(q):
    x, y = q[:, 0], q[:, 1]
    return (x * np.roll(y, -1) - np.roll(x, -1) * y).sum()


def ears(q):
    """Ear clipping of a simple polygon, counter-clockwise."""
    ix, out = list(range(len(q))), []
    cross = lambda a, b, c: (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
    while len(ix) > 3:
        best = None
        for k in range(len(ix)):
            a, b, c = q[ix[k - 1]], q[ix[k]], q[ix[(k + 1) % len(ix)]]
            s = cross(a, b, c)
            if s <= 1e-14:
                continue
            rest = [q[m] for m in ix if m not in (ix[k - 1], ix[k], ix[(k + 1) % len(ix)])]
            if any(cross(a, b, p) >= 0 and cross(b, c, p) >= 0 and cross(c, a, p) >= 0 for p in rest):
                continue
            g = s / max(((a - b) ** 2).sum(), ((b - c) ** 2).sum(), ((c - a) ** 2).sum())
            if best is None or g > best[0]:
                best = (g, k)
        k = best[1] if best else 0
        out.append([ix[k - 1], ix[k], ix[(k + 1) % len(ix)]])
        del ix[k]
    out.append(ix)
    return np.array(out)


# ---- tubes of the body

class Round:
    """How far a body reaches round an axis: `at(s, th, lift)` is a point `lift` metres off it, s metres along."""

    def __init__(self, points, origin, end=None, span=(0.0, 1.0), rows=16, slab=0.025, rounds=4, ahead=(0, 0, 1.0), cols=48):
        self.o = np.asarray(origin, float)
        ax = np.array([0, 1.0, 0]) if end is None else unit(np.asarray(end, float) - self.o)
        self.long = 1.0 if end is None else np.linalg.norm(np.asarray(end, float) - self.o)
        self.ax = ax
        f = np.asarray(ahead, float)
        self.fwd = unit(f - ax * (f @ ax))
        self.side = np.cross(ax, self.fwd)  # +x when the axis is up
        if end is not None:
            self.side = self.side if self.side[0] > 0 or abs(self.side[0]) < 0.3 else -self.side
        q = np.asarray(points, float) - self.o
        q = np.stack([q @ self.side, q @ ax, q @ self.fwd], 1)
        self.ys = np.linspace(span[0], span[1], rows)
        self.th = np.linspace(-PI, PI, cols + 1)
        mids, tab = [], []
        for y in self.ys:
            k = np.abs(q[:, 1] - y) < slab
            if k.sum() < 8:
                k = np.argsort(np.abs(q[:, 1] - y))[:24]
            c = (q[k][:, [0, 2]].max(0) + q[k][:, [0, 2]].min(0)) / 2
            mids.append(c)
            tab.append(old.reach(q[k][:, [0, 2]], c, self.th))
        self.mid = np.array(mids)
        for _ in range(rounds):
            self.mid[1:-1] = 0.5 * self.mid[1:-1] + 0.25 * (self.mid[:-2] + self.mid[2:])
        # measured again from the calmed middle
        tab = []
        for y, c in zip(self.ys, self.mid):
            k = np.abs(q[:, 1] - y) < slab
            if k.sum() < 8:
                k = np.argsort(np.abs(q[:, 1] - y))[:24]
            tab.append(old.reach(q[k][:, [0, 2]], c, self.th))
        t = np.array(tab)
        big = t.copy()
        for _ in range(rounds):
            inner = t[:, :-1]
            side = (np.roll(inner, 1, 1) + np.roll(inner, -1, 1)) / 2
            side = np.concatenate([side, side[:, :1]], 1)
            up = np.vstack([t[:1], (t[:-2] + t[2:]) / 2, t[-1:]])
            t = 0.4 * t + 0.3 * side + 0.3 * up
        self.tab = np.maximum(t, big * 0.985)

    def radius(self, s, th):
        s, th = np.broadcast_arrays(np.asarray(s, float), np.asarray(th, float))
        i = np.clip((s - self.ys[0]) / (self.ys[-1] - self.ys[0]) * (len(self.ys) - 1), 0, len(self.ys) - 1.0001)
        a = ((th + PI) % (2 * PI)) / (2 * PI) * (len(self.th) - 1)
        i0, a0 = i.astype(int), np.minimum(a.astype(int), len(self.th) - 2)
        f, g = i - i0, a - a0
        t = self.tab
        return (t[i0, a0] * (1 - g) + t[i0, a0 + 1] * g) * (1 - f) + (t[i0 + 1, a0] * (1 - g) + t[i0 + 1, a0 + 1] * g) * f

    def middle(self, s):
        s = np.asarray(s, float)
        return np.stack([np.interp(s, self.ys, self.mid[:, 0]), np.interp(s, self.ys, self.mid[:, 1])], -1)

    def at(self, s, th, lift=0.0, scale=1.0):
        s, th = np.broadcast_arrays(np.asarray(s, float), np.asarray(th, float))
        r = self.radius(s, th) * scale + lift
        m = self.middle(s)
        x, z = m[..., 0] + r * np.sin(th), m[..., 1] + r * np.cos(th)
        return self.o + x[..., None] * self.side + s[..., None] * self.ax + z[..., None] * self.fwd

    def axis(self, s):
        s = np.asarray(s, float)
        m = self.middle(s)
        return self.o + m[..., :1] * self.side + s[..., None] * self.ax + m[..., 1:] * self.fwd


def near(verts, weights, k=6):
    """Points -> the weights of the ground they lie on."""
    tree = cKDTree(verts)
    return lambda p: (lambda w: w / w.sum(1, keepdims=True))(weights[tree.query(p, k=k)[1]].mean(1))


def lerp(a, b, t):
    return a + (b - a) * t


def star(n, r, inner, turn=0.0):
    a = np.linspace(0, 2 * PI, 2 * n, endpoint=False) + PI / 2 + turn
    q = np.where(np.arange(2 * n) % 2 == 0, r, r * inner)
    return np.stack([q * np.cos(a), q * np.sin(a)], 1)
