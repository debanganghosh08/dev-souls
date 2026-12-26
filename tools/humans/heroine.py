"""The nearest women of the Vale, seen close (tools/build_heroes.py): a face of her own laid over the realistic head (a smooth
field and a few touches of the thumb, heroes.json), eyeballs that touch their lids, the shapes a face takes (blink, smile, ...),
and what is ever seen of the figure. Face coordinates are millimetres from a point between the eyes: x left, y up, z ahead."""
import json
import os
import types

import face_fit
import face_own
import geom
import numpy as np
import realistic
from realistic import unit
from scipy.optimize import least_squares
from scipy.spatial import cKDTree
from tailor import ease

BOOK = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "heroes.json"), encoding="utf8"))
O = np.array([0, 1.5344, 0.1220])
BALL = 12.42
GIVES = 4.5  # mm the eyeball draws back while a measured face blinks


def mm(p):
    return (p - O) * 1e3


def field(spec, p, much=1.0):
    """How far her face lies from the plain one, at the points p."""
    out = np.zeros_like(p)
    hold = ease(-62, -28, p[:, 2]) * ease(-135, -108, p[:, 1]) * ease(70, 40, p[:, 1])
    for x, y, z, r, a, b, c in spec["field"]:
        g, m = (np.exp(-((p - [s * x, y, z]) ** 2).sum(1) / (2 * (r * 0.75) ** 2)) * hold for s in (1, -1))
        out += np.stack([(g - m) * a, (g + m) * b, (g + m) * c], 1)
    out *= spec.get("strength", 1.0) * much
    for kind, at, wide, go in spec["sculpt"]:
        for s in (1,) if abs(at[0]) < 0.01 else (1, -1):
            k = np.array(at, float) * [s, 1, 1]
            g = np.exp(-(((p - k) / np.array(wide, float)) ** 2).sum(1) / 2) * hold * much
            if kind == "turn":  # degrees round the way she looks: the outer end goes up
                t, d = np.radians(go) * s * g, p + out - k
                out += np.stack([d[:, 0] * np.cos(t) - d[:, 1] * np.sin(t) - d[:, 0], d[:, 0] * np.sin(t) + d[:, 1] * np.cos(t) - d[:, 1], d[:, 2] * 0], 1)
                continue
            out += g[:, None] * ((p + out - k) * (np.array(go, float) - 1) if kind == "scale" else np.array(go, float) * [s, 1, 1])
    return out


def rings(m, seam, inside, most):
    """Steps from a seam into an island, for every vertex; 99 where it does not reach."""
    far = np.full(len(m.v), 99.0)
    cur = seam
    far[seam] = 0
    allowed = np.zeros(len(m.v), bool)
    allowed[inside] = True
    e = np.stack([m.vi, np.roll(m.vi, -1)], 1)
    e[m.start + m.total - 1, 1] = m.vi[m.start]
    e = np.concatenate([e, e[:, ::-1]])
    for k in range(1, most + 1):
        on = np.zeros(len(m.v), bool)
        on[cur] = True
        new = np.unique(e[on[e[:, 0]], 1])
        cur = new[(far[new] > 90) & allowed[new]]
        far[cur] = k
    return far


class Head:
    """What is where on the plain head, at one level of the sculpt: lids, lips."""

    def __init__(self, m, part, level):
        self.m, self.p = m, mm(m.v)
        k = 2 ** level
        of = lambda *names: np.unique(m.tris[np.isin(part[m.face_of], names)])
        face, lids, mouth = of("face"), of("lids"), of("mouth_low", "mouth_up")
        p = self.p
        self.lid = rings(m, np.intersect1d(face, lids), face, 9 * k) / (2 * k)  # 1: the rim
        self.sack = rings(m, np.intersect1d(face, lids), lids, 9 * k) / (2 * k)
        seam = np.intersect1d(face, mouth)
        lip = rings(m, seam, face, 7 * k)
        slit = np.nonzero(lip == k)[0]
        s = slit[np.argsort(p[slit, 0])]
        xs = np.linspace(-27, 27, 55)
        ys = np.array([np.mean(p[s][np.abs(p[s, 0] - x) < 1.6, 1]) if (np.abs(p[s, 0] - x) < 1.6).any() else np.nan for x in xs])
        ok = ~np.isnan(ys)
        self.gape = lambda x: np.interp(x, xs[ok], ys[ok])
        nor = m.normals()
        above = p[:, 1] - self.gape(p[:, 0])
        near = np.abs(above) < 1.6
        self.upper = np.where(near & (lip < 1.6 * k), nor[:, 1] < 0, above > 0)
        self.upper[of("mouth_up")] = True
        self.upper[of("mouth_low")] = False
        self.lip = np.where(lip > 90, 9.0, np.where(self.upper, lip / (2 * k), lip / (3 * k)))  # 1: where the red ends
        self.corner = np.array([max(abs(p[slit, 0])), self.gape(26.0), p[slit[np.argmax(p[slit, 0])], 2]])
        self.inside = np.zeros(len(m.v), bool)
        self.inside[np.setdiff1d(of("mouth_low", "mouth_up"), face)] = True
        self.lids_in = np.zeros(len(m.v), bool)
        self.lids_in[np.setdiff1d(lids, face)] = True


def balls(head, q):
    """Middle of the left eyeball for the face q (mm): as the plain one touches its lids, so does hers."""
    rim = np.nonzero((np.abs(head.lid - 1) < 0.01) & (head.p[:, 0] > 0))[0]
    was = np.linalg.norm(head.p[rim] - mm(realistic.EYE), axis=1)
    fit = least_squares(lambda c: np.concatenate([np.linalg.norm(q[rim] - c, axis=1) - was, (c - mm(realistic.EYE)) * 0.05]), mm(realistic.EYE))
    return fit.x


def clear(head, q, c, more=0.0):
    """No lid cuts into the ball."""
    q = q.copy()
    for s in (1, -1):
        k = c * [s, 1, 1]
        d = q - k
        r = np.linalg.norm(d, axis=1)
        near = (head.lid < 4) | (head.sack < 2.5)
        want = BALL + 0.35 + more + 0.5 * np.clip(head.lid - 1, 0, 1) + 1.75 * np.clip(1 - (d[:, 0] ** 2 + d[:, 1] ** 2) / 7.5 ** 2, 0, 1)  # the clear part stands out
        on = near & (r < want) & (d[:, 2] > -2) & (np.sign(q[:, 0]) == s)
        q[on] = k + d[on] * (want[on] / np.maximum(r[on], 1e-6))[:, None]
    return q


def settle(head, q, c, rounds=14):
    """The fold above a lid that has come down lies smooth again (not Aurora's: her face is approved)."""
    if not getattr(head, "soft", False):
        return q
    rim = np.nonzero(np.abs(head.lid - 1) < 0.01)[0]
    off = cKDTree(q[rim]).query(q)[0]
    k = ease(0.8, 2.5, off) * ease(17, 11, off) * (head.lid < 90) * ~head.lids_in
    n = np.maximum(np.asarray(head.m.near.sum(1)).ravel(), 1)
    q = q.copy()
    for _ in range(rounds):
        q += (np.asarray(head.m.near @ q) / n[:, None] - q) * 0.5 * k[:, None]
    return clear(head, q, c)


def meet(head, q, down, c, over=0.35):
    """A closed lid ends on the lower one, `over` mm past its edge, all along the eye."""
    down = down.copy()
    rim = np.nonzero((np.abs(head.lid - 1) < 0.01) & (q[:, 0] > 0))[0]
    x = q[rim, 0]
    ends = np.interp(x, [x.min(), x.max()], [q[rim[np.argmin(x)], 1], q[rim[np.argmax(x)], 1]])
    up, low = rim[q[rim, 1] > ends + 0.2], rim[q[rim, 1] <= ends + 0.2]
    line = lambda k, x, y: np.interp(x, np.sort(down[k, 0]), geom_blur(y[k][np.argsort(down[k, 0])]))
    for _ in range(4):
        ax = np.abs(down[:, 0])
        far = line(low, ax, down[:, 1]) - line(up, ax, down[:, 1]) - over
        went = np.clip((q[:, 1] - down[:, 1]) / np.maximum(line(up, ax, q[:, 1] - down[:, 1]), 0.5), 0, 1)
        way = far * went * (head.lid < 90) * ease(x.min() - 1, x.min() + 2, ax) * ease(x.max() + 1, x.max() - 2, ax)
        down[:, 1] += np.where((down[:, 1] < q[:, 1]) & (np.abs(q[:, 1]) < 25), way, 0)
        down = clear(head, down, c, 0.3)
    return down


def lash_shut(her, v, turned):
    """How a ribbon of lashes goes with a closing lid: its roots stay on the edge, its tips sink."""
    rim = np.nonzero((np.abs(her.head.lid - 1.06) < 0.2) & (her.face[:, 0] > 0))[0]
    r, k = cKDTree(her.face[rim]).query(v[:29], k=4)
    w = 1 / (r + 0.2)
    root = (her.moods["blink"][rim[k]] / (1e-3 * realistic.HEAD) * w[..., None]).sum(1) / w.sum(1)[:, None]
    row = np.repeat(np.arange(5) / 4, 29)[:, None]
    fell = np.tile(np.clip(-root[:, 1] / 8, 0, 1), 5)[:, None]
    return turned - np.tile(turned[:29], (5, 1)) + np.tile(root, (5, 1)) + unit(v - her.eye) * 0.25 + fell * row * [0, -3.2, 0.8]


def gentle(head, part, q, ears=0.62, cords=0.95):
    """Ears that lie closer, and a neck whose cords do not show while she looks ahead."""
    m, q = head.m, q.copy()
    on = np.zeros(len(q))
    on[np.unique(m.tris[part[m.face_of] == "ear"])] = 1
    n = np.maximum(np.asarray(m.near.sum(1)).ravel(), 1)
    for _ in range(6):
        on = np.maximum(on * (on > 0.999), np.asarray(m.near @ on) / n)
    x = np.abs(q[:, 0])
    q[:, 0] -= np.sign(q[:, 0]) * np.clip(x - 69, 0, None) * (1 - ears) * on
    p = head.p
    neck = ease(-112, -138, p[:, 1]) * ease(-268, -232, p[:, 1]) * ease(-150, -120, p[:, 2]) * cords
    for _ in range(44):
        for k in (0.5, -0.505):
            q += (np.asarray(m.near @ q) / n[:, None] - q) * k * neck[:, None]
    return q


def calm_neck(w, head, rounds=700):
    """Where head and body meet the sculpt is drawn out to nearly twice its length, and every small cord with it: smoothed on the
    finished figure, without making her thinner."""
    m, p, v = w.m, head.p, w.v
    n = np.maximum(np.asarray(m.near.sum(1)).ravel(), 1)[:, None]
    k = (ease(-108, -126, p[:, 1]) * ease(-232, -196, p[:, 1]) * ease(-135, -105, p[:, 2]) * ease(95, 70, np.abs(p[:, 0])))[:, None]
    on = np.nonzero(k[:, 0] > 0.001)[0]
    near, k = m.near.tocsr()[on], k[on]
    for _ in range(rounds):
        for step in (0.5, -0.5006):
            v[on] += (np.asarray(near @ v) / n[on] - v[on]) * step * k


def moods(head, q, c, pts=None):
    """The shapes her face takes, as ways of its points in mm (or of `pts`, which stand on the lids): names hold what drives them."""
    p, out = q if pts is None else pts, {}
    b = head.p if getattr(head, "fitted", False) and pts is None else p  # where things are on the plain face: hers has moved far
    gauss = lambda at, wide: np.exp(-(((b - at) / np.asarray(wide, float)) ** 2).sum(1) / 2)
    both = lambda at, wide, go: sum(gauss(np.array(at) * [s, 1, 1], wide)[:, None] * np.array(go, float) * [s, 1, 1] for s in (1, -1))

    def lids(down, up):
        """Turns the lids about the ball: the upper by `down` of the open gap, the lower by `up`."""
        go = np.zeros_like(p)
        for s in (1, -1):
            k = c * [s, 1, 1]
            d = p - k
            mine = (np.sign(p[:, 0]) == s) & (np.linalg.norm(d, axis=1) < 34) & (d[:, 2] > -6)
            if getattr(head, "soft", False):  # eyes that reach further round her head
                mine = (np.sign(p[:, 0]) == s) * ease(34, 25, np.linalg.norm(d, axis=1)) * ease(-15, -5, d[:, 2])
            r = np.linalg.norm(d[:, 1:], axis=1)
            high = np.degrees(np.arctan2(d[:, 1], d[:, 2]))
            rim = np.nonzero((q[:, 0] * s > 0) & (np.abs(head.lid - 1) < 0.01))[0]
            edge = np.degrees(np.arctan2(q[rim, 1] - c[1], q[rim, 2] - c[2]))
            x = q[rim, 0] * s
            grid = np.linspace(x.min(), x.max(), 40)
            lim = lambda pick: np.array([pick(edge[np.argsort(np.abs(x - g))[:6]]) for g in grid])
            hi, lo = lim(np.max), lim(np.min)
            for _ in range(3):
                hi[1:-1], lo[1:-1] = (hi[:-2] + 2 * hi[1:-1] + hi[2:]) / 4, (lo[:-2] + 2 * lo[1:-1] + lo[2:]) / 4
            xx = p[:, 0] * s
            h, l = np.interp(xx, grid, hi), np.interp(xx, grid, lo)
            gap = np.clip(h - l, 0, 75) * ease(grid[0] - 5, grid[0] + 1, xx) * ease(grid[-1] + 5, grid[-1] - 1, xx)
            above = high > l + 0.6 * (h - l)
            wu = np.where(above, ease(h + 21, h + 2, high), 0) * ease(23, 16, d[:, 1])  # never the brow
            wl = np.where(~above, ease(l - 26, l - 2, high), 0)
            if getattr(head, "soft", False):
                off = cKDTree(q[rim]).query(p)[0]
                wu, wl = wu * ease(15, 6, off), wl * ease(11, 2, off)
            wide = np.hypot(q[rim, 1] - c[1], q[rim, 2] - c[2])  # at the corners the rim lies near the axis: skin further out goes no further than the rim
            far_ = np.interp(xx, grid, [wide[np.argsort(np.abs(x - g))[:6]].mean() for g in grid])
            turn = np.radians(-wu * gap * down + wl * gap * up) * mine * np.where(head.lid[: len(p)] < 1.3 if pts is None else True, 1, np.clip((far_ + 3) / np.maximum(r, 1), 0, 1))
            y, z = d[:, 1], d[:, 2]
            out_ = np.stack([d[:, 0], y * np.cos(turn) + z * np.sin(turn), z * np.cos(turn) - y * np.sin(turn)], 1)
            thick = 0.9 * np.sin(np.pi * np.clip(np.abs(wu * down), 0, 1)) * (r > 0)
            out_ += unit(out_) * (thick * mine)[:, None] * 0.6
            go += out_ - d
        return go

    low = ~head.upper & (b[:, 1] < -20) if pts is None else np.zeros(len(p), bool)
    jaw = np.where(low, ease(-60, -8, b[:, 2]) * ease(-150, -112, b[:, 1]), 0) * ease(48, 20, np.abs(b[:, 0]))
    x, y, z = head.corner
    lip = np.exp(-((b[:, 1] - head.gape(b[:, 0])) / 13) ** 2)  # the corners of the mouth stay closed
    jaw *= 1 - lip * (1 - ease(x + 1, x * 0.30, np.abs(b[:, 0])))
    drop = lambda deg: (lambda a, z, y: np.stack([p[:, 0] * 0, y * np.cos(a) - z * np.sin(a) - y, y * np.sin(a) + z * np.cos(a) - z], 1))(np.radians(deg) * jaw, p[:, 2] + 70, p[:, 1] + 30)
    shut = lids(0.95, 0.10)
    down = p + shut
    if getattr(head, "fitted", False) and pts is None:
        out["blink"] = meet(head, q, settle(head, down, c - [0, 0, GIVES], 70), c - [0, 0, GIVES]) - p
    else:
        out["blink"] = shut if pts is not None else clear(head, down, c, 0.9) - p
    smile = both([x, y, z - 1], [11, 12, 14], [6.0, 5.4, -4.2]) + both([34, -37, 4], [15, 13, 18], [1.6, 5.2, 3.4]) + both([27, -57, 8], [9, 12, 12], [1.2, 1.6, -0.6]) + both([44, -14, 0], [10, 7, 14], [0.4, 1.6, 0.6])
    if getattr(head, "fitted", False):  # the line of the lips bends up towards its ends, the cheeks lift, no V
        far = np.minimum(np.abs(b[:, 0]) / x, 1.25)
        near_ = np.exp(-((b[:, 1] - head.gape(b[:, 0])) / 13) ** 2 / 2) * ease(-12, 6, b[:, 2]) * ease(1.75, 1.0, np.abs(b[:, 0]) / x)
        way = np.stack([np.sign(b[:, 0]) * 3.6 * far ** 1.5, 3.9 * far ** 2.6 - 0.5 * (1 - far) * (far < 1), -2.8 * far ** 2], 1) * near_[:, None]
        smile = way + both([36, -35, 4], [15, 12, 18], [1.8, 4.2, 3.0]) + both([44, -14, 0], [10, 7, 14], [0.4, 1.4, 0.6])
    out["smile"] = smile + lids(0.10, 0.30)
    out["surprise"] = both([26, 17, 6], [19, 9, 22], [0, 4.6, 0.4]) + lids(-0.14, -0.03) + drop(3.5)
    out["sad"] = both([12, 16, 14], [9, 8, 16], [-1.4, 3.4, 0.3]) + both([42, 15, -4], [12, 9, 18], [0, -1.6, 0]) + both([x, y, z - 1], [9, 10, 12], [-0.3, -2.8, -0.4]) + lids(0.12, 0.02)
    out["talk"] = drop(5.0) + both([x, y, z], [8, 9, 10], [-1.4, 0, 0.8])
    out["breath"] = both([13, -37, 18], [6, 6, 9], [0.7, 0.35, 0]) + drop(0.7)
    out["look_up"] = lids(-0.17, -0.10)  # the lids go with the eyes
    out["look_down"] = lids(0.40, -0.10)
    return out


def ball(rows=19, cols=32):
    """An eye, its axis along z, in mm: white, and a cornea that stands out over the iris. uv: from its middle, 1 = rim of the iris."""
    IRIS = 5.95
    th = np.concatenate([np.linspace(0, 0.62, rows - 8), np.linspace(0.62, 1.75, 9)[1:]])
    a = np.arange(cols) * 2 * np.pi / cols
    r = BALL * np.sin(th)
    z = BALL * np.cos(th) + 1.05 * np.clip(1 - (r / 6.3) ** 2, 0, None) ** 1.0 * (th < 1)
    v = np.concatenate([[[0, 0, z[0]]], np.stack([np.outer(r[1:], np.cos(a)), np.outer(r[1:], np.sin(a)), np.outer(z[1:], np.ones(cols))], -1).reshape(-1, 3)])
    idx = 1 + np.arange((len(th) - 1) * cols).reshape(-1, cols)
    n = np.roll(idx, -1, 1)
    tris = np.concatenate([np.stack([np.zeros(cols, int), idx[0], n[0]], 1), np.stack([idx[:-1], idx[1:], n[1:]], -1).reshape(-1, 3), np.stack([idx[:-1], n[1:], n[:-1]], -1).reshape(-1, 3)])
    flat = np.concatenate([[[0, 0]], np.stack([np.outer(BALL * th[1:], np.cos(a)), np.outer(BALL * th[1:], np.sin(a))], -1).reshape(-1, 2)])
    return v, tris, flat / IRIS


def lashes(head, q, c, upper, seed=0):
    """A ribbon of lashes along one lid of the left eye, curling out: uv.x along the lid, uv.y from root to tip."""
    rim = np.nonzero((np.abs(head.lid - (1.12 if upper else 1.0)) < 0.13) & (q[:, 0] > 0))[0]
    p = q[rim]
    a = np.arctan2(p[:, 1] - c[1], p[:, 0] - c[0])
    left, right = p[:, 0].min(), p[:, 0].max()
    lid = np.interp(p[:, 0], [left, right], [p[np.argmin(p[:, 0]), 1], p[np.argmax(p[:, 0]), 1]])
    keep = p[:, 1] >= lid - 0.3 if upper else p[:, 1] <= lid + 0.3
    p = p[keep][np.argsort(p[keep, 0])]
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    t = np.linspace(getattr(head, "lash_from", 0.07) if upper else 0.25, 1.0, 29) * s[-1]
    p = np.stack([np.interp(t, s, geom_blur(p[:, k])) for k in range(3)], 1)
    u = np.linspace(0, 1, 29)
    o = unit(p - c)
    long = (np.interp(u, [0, 0.25, 0.75, 0.93, 1], [3.4 - 8 * (getattr(head, "lash_from", 0.07) - 0.07), 5.6, 7.6, 7.6, 5.4]) if upper else np.interp(u, [0, 0.4, 0.85, 1], [1.6, 2.4, 3.0, 2.2]))
    fan = np.stack([(u - 0.38) * 0.9, np.zeros(29), np.zeros(29)], 1)
    rows = []
    for k, f in enumerate(np.linspace(0, 1, 5)):
        lift = np.array([0, 1.0, 0]) * (-0.05 + 1.25 * f) if upper else np.array([0, -1.0, 0]) * (0.75 - 0.15 * f)
        way = unit(o * (1.0 if upper else 0.75) + fan * (0.4 + 0.6 * f) + lift)
        rows.append(p + o * 0.15 if k == 0 else rows[-1] + way * (long / 4)[:, None])
    v = np.stack(rows)
    uv = np.stack([np.broadcast_to(u, (5, 29)), np.broadcast_to(np.linspace(0, 1, 5)[:, None], (5, 29))], -1)
    i = np.arange(4 * 29).reshape(4, 29)[:, :-1]
    tris = np.concatenate([np.stack([i, i + 1, i + 30], -1).reshape(-1, 3), np.stack([i, i + 30, i + 29], -1).reshape(-1, 3)])
    return v.reshape(-1, 3), tris, uv.reshape(-1, 2), np.tile(np.arange(29), 5)


def geom_blur(a):
    a = a.copy()
    for _ in range(4):
        a[1:-1] = (a[:-2] + 2 * a[1:-1] + a[2:]) / 4
    return a


# Degrees round the trunk from straight ahead, and how high (her own metres) the outer thigh is drawn there, for a swimsuit's leg line:
# the side only and never above 0.86; lap, seat and what lies between the legs are drawn nowhere (the lead's word).
LEG_LINE = ([0, 25, 50, 65, 80, 95, 110, 120, 180], [0.0, 0.0, 0.842, 0.852, 0.860, 0.860, 0.846, 0.0, 0.0])


def outer_thigh(woman):
    v, ix = woman.v, woman.ix
    limb = woman.w[:, [k for n, k in ix.items() if n.startswith(("UpperArm", "LowerArm", "Wrist"))]].sum(1)
    level = (np.abs(v[:, 1] - 0.85) < 0.03) & (limb < 0.1)
    middle = (v[level, 2].min() + v[level, 2].max()) / 2
    round_ = np.degrees(np.arctan2(np.abs(v[:, 0]), v[:, 2] - middle))
    out = (v[:, 1] <= np.interp(round_, *LEG_LINE)) & (v[:, 1] > 0.70) & (limb < 0.1) & (round_ > 40) & (round_ < 118)
    out[woman.verts_of("lap", "breast")] = False
    return out


def seen(woman, form, target):
    """-> {"Skin", "Arms", "Legs", "Waist"}: masks over her triangles, as the body she lies on is cut (women.skin, women.free).
    Breast and lap are in none of them: no such mesh is made."""
    s, _ = form.limb(form.v)
    n = len(form.v)
    of = woman.t["w"]
    ix = form.ix
    head = form.w[:, ix["Head"]] + form.w[:, ix["Neck"]]
    skin = (head > 0.12) | ((form.v[:, 1] > np.where(form.v[:, 2] > 0.02, 1.352 + 0.9 * np.clip(np.abs(form.v[:, 0]) - 0.03, 0, 0.12), 1.44)) & (form.armhole < 0.62)) | ((form.armhole > 0.5) & (s > 0.42))
    import women
    legs, waist, arms = women.free(form)
    t = woman.m.tris
    near = cKDTree(target["v"][:n]).query(woman.v)[1]
    heads = np.zeros(len(woman.v), bool)
    heads[woman.verts_of("ear", "lids", "mouth_low", "mouth_up")] = True
    hand = np.zeros(len(woman.v), bool)
    hand[woman.verts_of("palm", "back_hand", "wrist")] = True
    heads |= hand | (woman.w[:, ix["Head"]] > 0.3)
    got = {}
    for name, show in (("Skin", skin), ("Arms", arms), ("Legs", legs), ("Waist", waist)):
        there = show[near]
        if name == "Skin":
            there = there | heads
        elif name != "Arms":
            there = there & ~heads
        got[name] = there[t].all(1)
    side = outer_thigh(woman)
    got["Legs"] |= (side | (legs[near] & ~heads))[t].all(1) & side[t].any(1)
    # the back above a band or a tube is bare to the waist: hers alone, the plain bodies end lower
    back = (unit(woman.m.normals(woman.v))[:, 2] < -0.15) & (form.v[near, 1] > form.bust - 0.10) & (form.v[near, 1] < 1.45) & (form.arm[near] < 0.5)
    got["Arms"] = (got["Arms"] | (arms[near] | back)[t].all(1)) & ~got["Skin"]
    got["Waist"] &= ~got["Arms"] & ~got["Legs"]
    return got


def dummy(her, frame):
    """Her whole surface as a tailor's dummy: what W25-M's pieces are cut on. Never drawn, so breast and lap are smoothed blank."""
    w, near = her.woman, her.mesh.near
    v, n = w.v.copy(), np.maximum(np.asarray(her.mesh.near.sum(1)).ravel(), 1)[:, None]
    blank = np.zeros(len(v))
    blank[w.verts_of("breast", "lap")] = 1
    for _ in range(3):
        blank = np.minimum(blank, np.asarray(near @ blank) / n[:, 0])
    for _ in range(40):
        for k in (0.5, -0.52):
            v += (np.asarray(near @ v) / n - v) * k * blank[:, None]
    drawn = np.zeros(len(v), bool)
    for show in her.show.values():
        drawn[her.mesh.tris[show]] = True
    return {"v": frame.bend(v), "own": v, "tris": her.mesh.tris, "w": w.w, "bones": np.array(w.t["bones"]), "island": her.part[her.mesh.face_of], "drawn": drawn}


def slimmer(w, much):
    """Draws limbs and waist in towards their bones: under the clothes there is only more room. A limb is one length from its root
    to wrist or ankle, bent at the elbow or knee, so nothing steps there."""
    own, v = w.t["own"], w.v
    for side in "LR":
        for up, low, end, a, b, start, stop in (("UpperArm", "LowerArm", "Wrist", much.get("arm", 1.0), much.get("arm", 1.0), (0.10, 0.42), (1.72, 1.98)),
                                                ("UpperLeg", "LowerLeg", "Foot", much.get("thigh", 1.0), much.get("calf", 1.0), (0.25, 0.62), (1.74, 1.98))):
            p, q, r = (own[f"{n}.{side}"] for n in (up, low, end))
            one, two = ((v - p) @ (q - p)) / ((q - p) @ (q - p)), ((v - q) @ (r - q)) / ((r - q) @ (r - q))
            limb = w.w[:, [w.ix[f"{n}.{side}"] for n in (up, low, end)]].sum(1)
            past = ease(-0.12, 0.12, (one - 1 + two) / 2)
            t = np.clip(one, 0, 1) * (1 - past) + (1 + np.clip(two, 0, 1)) * past
            axis = (p + np.clip(one, 0, 1.05)[:, None] * (q - p)) * (1 - past)[:, None] + (q + np.clip(two, -0.05, 1)[:, None] * (r - q)) * past[:, None]
            draw = ((1 - a) * (1 - ease(0.8, 1.35, t)) + (1 - b) * ease(0.8, 1.35, t)) * ease(*start, t) * ease(stop[1], stop[0], t)
            v += (axis - v) * (draw * ease(0.35, 0.8, limb))[:, None]
    if "waist" in much:
        top, low = own["UpperArm.L"][1], own["UpperLeg.L"][1]
        f = (v[:, 1] - low) / (top - low)
        trunk = w.w[:, [w.ix[n] for n in ("Abdomen", "Torso", "Hips", "Chest", "Body") if n in w.ix]].sum(1)
        v[:, 0] *= 1 - (1 - much["waist"]) * np.exp(-((f - 0.42) / 0.16) ** 2) * ease(0.5, 0.9, trunk)


def relax(w, curl=(-7, -8, -5), close=0.55):
    """Fingers near each other, and straighter than they were: the clips bend them again."""
    v, j = w.v, w.joint
    nor = w.m.normals(v)
    palm = w.verts_of("palm")

    def spin(axis, deg):
        x, y, z = unit(axis)
        a = np.radians(deg)
        k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
        return np.eye(3) + np.sin(a) * k + (1 - np.cos(a)) * k @ k
    for side, s in (("L", 1), ("R", -1)):
        down = unit(nor[palm[v[palm, 0] * s > 0]].mean(0))  # out of the palm
        heads = {f: [j[f"{f}{k}.{side}"] for k in ((2, 3) if f == "Thumb" else (2, 3, 4))] for f in ("Thumb", "Index", "Middle", "Ring", "Pinky")}
        flat = lambda d: unit(d - (d @ down) * down)
        mid = flat(heads["Middle"][1] - heads["Middle"][0])
        for n, (f, at) in enumerate(heads.items()):
            way = unit(at[1] - at[0])
            mine = flat(way)
            turn = np.degrees(np.arcsin(np.clip(np.cross(mine, mid) @ down, -1, 1))) * (0.30 if f == "Thumb" else close)
            more = 0.2 if f == "Thumb" else [0, 0.75, 0.95, 1.15, 1.3][n]
            m, o = np.eye(3), np.zeros(3)
            new = np.zeros_like(v)
            total = np.zeros(len(v))
            for q, pivot in enumerate(at):
                r = spin(np.cross(way, down), curl[q] * more)
                if q == 0:
                    r = r @ spin(down, turn)
                o = m @ (pivot - r @ pivot) + o  # what lies beyond this joint turns about it, then with all before it
                m = m @ r
                names = [q + 2] + ([5] if q == len(at) - 1 else [])
                k = sum(w.w[:, w.ix[f"{f}{b}.{side}"]] for b in names if f"{f}{b}.{side}" in w.ix)
                new += (v @ m.T + o) * k[:, None]
                total += k
            v[:] = v * (1 - total)[:, None] + new


def limbs(w, much, deep=0.0):
    """Arms from the shoulder down and legs from the middle of the thigh: `much` of the sculpted woman's own muscles and bones in
    place of the plain body's; and `deep` of her own depth at the waist."""
    own, v = w.t["own"], w.v
    keep = np.zeros(len(v))
    for side in "LR":
        for a, b, k0, k1 in (("UpperArm", "LowerArm", 0.25, 0.65), ("LowerArm", "Wrist", -0.2, 0.0), ("UpperLeg", "LowerLeg", 0.45, 0.85), ("LowerLeg", "Foot", -0.1, 0.05)):
            p, q = own[f"{a}.{side}"], own[f"{b}.{side}"]
            along = ((v - p) @ (q - p)) / ((q - p) @ (q - p))
            keep = np.maximum(keep, ease(k0, k1, along) * ease(0.35, 0.8, w.w[:, [w.ix[f"{n}.{side}"] for n in (a, b)]].sum(1)))
    v += (w.posed - v) * (keep * much)[:, None]
    top, low = own["UpperArm.L"][1], own["UpperLeg.L"][1]
    f = (v[:, 1] - low) / (top - low)
    arm = w.w[:, [k for n, k in w.ix.items() if n.startswith(("UpperArm", "LowerArm", "Wrist"))]].sum(1)
    v[:, 2] += (w.posed[:, 2] - v[:, 2]) * deep * np.exp(-((f - 0.45) / 0.17) ** 2) * ease(0.3, 0.05, arm)


def make(who, form, target, level=1):
    """Everything of her that is a surface of skin, or stands on it: a bag of arrays in the metres of her own proportions."""
    spec = BOOK["women"][who]
    m = realistic.Mesh("body_female_realistic", level)
    part = m.islands()
    head = Head(m, part, level)
    head.soft = who != "aurora"  # her face is approved as it is
    form_ = face_fit.FORMS.get(who)
    head.fitted = form_ is not None
    head.lash_from = (form_ or {}).get("own", {}).get("lash", 0.07)  # where the upper lashes begin, from the inner corner
    if form_:  # a face measured from her picture (face_solve.py)
        q, c = face_fit.face(head, form_, BALL)
        q = clear(head, gentle(head, part, q, spec.get("ears", 0.62)), c, -0.3)
        if form_.get("own"):  # heavier lids: they lie over the rim of the iris
            q = face_own.rested(head, q, c, form_["own"]["cover"], moods, clear)
        elif form_.get("rest"):  # in her picture she looks down at us: at rest her lids stand higher
            ways = moods(head, q, c)
            q = clear(head, q + sum(ways[n] * k for n, k in form_["rest"].items()), c, -0.3)
    else:
        q = head.p + field(spec, head.p)
        q = gentle(head, part, q, spec.get("ears", 0.62))
        c = balls(head, q)
        q = clear(head, q, c)
    ways = moods(head, q, c)
    if spec.get("rest") and not form_:  # how she looks when nothing moves her
        q = clear(head, q + sum(ways[n] * k for n, k in spec["rest"].items()), c)
        q = settle(head, q, c)
        ways = moods(head, q, c)
    w = realistic.Woman(target, level, q * 1e-3 + O)
    limbs(w, *spec.get("sculpted", (0.85, 0.35)))
    slimmer(w, spec.get("slim", {}))
    relax(w)
    calm_neck(w, head)
    out = types.SimpleNamespace(woman=w, head=head, part=part, mesh=m, face=q, eye=c, moods={n: d * 1e-3 * realistic.HEAD for n, d in ways.items()})
    out.place = lambda p: w.seat(np.asarray(p) * 1e-3 + O)
    out.show = seen(w, form, target)
    return out


def mouth(head, q):
    """Teeth, gums and tongue, in mm: -> points, triangles, uv (x: 0 tooth, 1 gum, 2 tongue; y: from the biting edge, or the way in),
    and which of them go with the jaw."""
    x0, _, _ = head.corner
    slit = np.nonzero(np.abs(head.lip - 0.4) < 0.25)[0]
    mid = slit[np.abs(head.p[slit, 0]) < 3]
    y0, front = q[mid, 1].mean(), q[mid, 2].min() - 7.0
    verts, tris, uvs, jaw, at = [], [], [], [], 0
    low_edge = 2.2 if getattr(head, "fitted", False) else 0.0  # so the upper teeth show when she talks

    def patch(g, u, v, low):
        nonlocal at
        r, c = g.shape[:2]
        i = (np.arange((r - 1) * c).reshape(r - 1, c)[:, :-1] + at).ravel()
        verts.append(g.reshape(-1, 3)), uvs.append(np.stack([np.full(r * c, u), np.broadcast_to(v, (r, c)).ravel()], 1)), jaw.append(np.full(r * c, float(low)))
        tris.append(np.concatenate([np.stack([i, i + 1, i + c + 1], 1), np.stack([i, i + c + 1, i + c], 1)]))
        at += r * c

    for low, half, sizes, tall, y, back in ((False, x0 * 0.92, [8.6, 6.8, 7.6, 7.0, 6.8, 9.6], 9.6, y0 + 0.6 - low_edge, 0.0), (True, x0 * 0.84, [5.3, 5.9, 6.8, 7.0, 7.0, 10.0], 8.4, y0 - 0.9 - low_edge, 2.2)):
        arch = lambda s: np.stack([half * np.sin(s), np.zeros_like(s), front - back - 34 * (1 - np.cos(s))], -1)
        s = np.linspace(0, 1.45, 400)
        way = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(arch(s), axis=0), axis=1))])
        k = way[-1] / sum(sizes)
        run = 0.0
        up = -1.0 if low else 1.0
        for n, w in enumerate(sizes):
            a, b = run * k, (run + w) * k
            run += w
            f = np.linspace(-1, 1, 7)
            high = tall * [1, 0.93, 1.03, 0.9, 0.85, 0.8][n]
            v = np.array([0.0, 0.05, 0.3, 0.65, 1.0])
            for side in (1, -1):
                along = np.interp((a + b) / 2 + f * (b - a) / 2 * 0.97, way, s)
                base = arch(along)
                out = unit(np.stack([np.sin(along), 0 * along, np.cos(along)], -1))
                rows = []
                for t in v:
                    narrow = 1 - 0.16 * t - 0.05 * (t < 0.01)
                    centre = base.mean(0)
                    bulge = 1.0 - 1.3 * np.abs(f) ** 2.6 - 0.7 * (1 - t) ** 2 - (1.6 if t < 0.01 else 0)
                    p = centre + (base - centre) * narrow + out * bulge[:, None]
                    p[:, 1] = y + up * (high * t + (0.5 * np.abs(f) ** 3 if t < 0.1 else 0) + (0.5 if n == 1 else 0) * (t < 0.1))
                    rows.append(p)
                g = np.stack(rows) * [side, 1, 1]
                patch(g if (side > 0) != low else g[:, ::-1], 0.0, v[:, None], low)
        s2 = np.linspace(-1.45, 1.45, 41)
        g = np.stack([arch(s2) + unit(np.stack([np.sin(s2), 0 * s2, np.cos(s2)], -1)) * o + [0, y + up * h, 0] for h, o in ((tall * 0.80, 0.3), (tall * 0.92, 1.4), (tall * 1.35, 1.2), (tall * 1.8, -1.0))])
        patch(g if not low else g[:, ::-1], 1.0, np.array([0.8, 0.9, 1.0, 1.0])[:, None], low)
    a, b = np.linspace(-1, 1, 13), np.linspace(0, 1, 12)
    g = np.stack([np.stack([a * (15 + 3 * f) * np.sqrt(1 - (1 - min(f * 4, 1)) ** 2 + 0.02), y0 - 5 + 3.5 * np.sin(np.pi * min(f + 0.2, 1)) - 4 * a ** 2 + 1.2 * (np.abs(a) - 0) ** 0.5 * (a != 0), np.full(13, front - 8 - 44 * f)], -1) for f in b])
    patch(g[:, ::-1] if False else g, 2.0, b[:, None], True)
    return np.concatenate(verts), np.concatenate(tris), np.concatenate(uvs), np.concatenate(jaw)


def jaw_drop(p, deg):
    a, y, z = np.radians(deg), p[:, 1] + 30, p[:, 2] + 70
    return np.stack([0 * y, y * np.cos(a) - z * np.sin(a) - y, y * np.sin(a) + z * np.cos(a) - z], 1)
