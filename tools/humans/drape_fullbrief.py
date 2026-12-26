"""The lined full brief of the draped swimwear (W28). One closed cut: the leg line falls in one curve from the
side of the hip to the inner leg, and between the legs a flat gusset spans from line to line. It is cut as an even net held by its
waist and its two leg lines and drawn taut between them over her padded shape (drape_body), at rest and again in each pose it has a
shape for: so it cannot fold in on itself in the lap, and its edges lie on her skin wherever she goes. Only then the rows for
the binding are put in, which is so as wide in the seat as when she stands."""
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import ndimage, sparse
from scipy.interpolate import CubicSpline, PchipInterpolator
from scipy.sparse.linalg import splu
from scipy.spatial import cKDTree

import drape_check as dc
from drape_body import Dummy, ease
from drape_bottoms import half_pair, weld
from drape_brief import K, L, MARGIN, joined, pieces, sewing
from drape_ease import Posed, Skin
from drape_net import print_map, turned, unit
from drape_seat import spanned, straightened
from drape_skirts import steps
from drape_swim import MARKS
from drape_tops import close
from drape_verdict import HANDS

DROP = 0.039  # metres the middle of the gusset lies under the body's crotch
LOW = 0.053  # metres its leg line does, where it passes between the legs
SIDE = 0.858  # metres over the ground: no point of the leg line comes higher
LINE = np.array([[0, 0], [14, 0.004], [30, 0.018], [44, 0.036], [58, 0.054], [72, 0.069], [86, 0.074], [98, 0.068], [110, 0.053], [122, 0.036], [136, 0.020], [150, 0.009], [180, 0.002]])  # degrees round her from the front, metres over LOW: a diagonal from the inner leg to the side, and down again under the seat
LEVEL = 0.0034
UP, LAP = 0.015, 0.004  # metres: how far, seated, the front edge is pushed up by her thighs, and how far over them the front stays
EDGE = 0.123  # metres under her waist its upper edge lies: just under the navel, over the hip bones; behind it rises a little, well over the fold of the seat


def leg_line(D, th):
    """The height of the leg line at the angles `th` (0 in front .. pi behind), never nearer than MARGIN to what is undrawn."""
    q = D.v[~D.drawn & (D.arm < 0.25) & (D.v[:, 1] < 1.1)]
    q = q[np.hypot(q[:, 0], q[:, 2] - D.middle(q[:, 1])) > 0.03]  # (a place in the very middle under her lies at no angle)
    at = np.abs(np.arctan2(q[:, 0], q[:, 2] - D.middle(q[:, 1])))
    a = np.linspace(0, np.pi, 61)
    rim = np.array([min(q[np.abs(at - x) < 0.09][:, 1], default=9.0) for x in a]) - MARGIN
    want = D.crotch - LOW + PchipInterpolator(np.radians(LINE[:, 0]), LINE[:, 1])(a)
    y = np.minimum(want, SIDE)
    for _ in range(40):  # one clean curve under the rim, not a curve cut off by it
        y = ndimage.gaussian_filter1d(np.minimum(y, rim), 0.6, mode="nearest")
    y -= max(0.0, float((y - rim).max()))
    return PchipInterpolator(a, y)(th)


class Net:
    """The two halves, each with its half of the gusset, as one even net: rows from the waist, columns from the middle in front
    round the side to the middle behind (`o`), and under her from the middle line to the leg line (`i`)."""

    def __init__(self, D, top, outer=145, inner=41):
        self.D, self.R, self.outer, self.inner = D, K + L + 1, outer, inner
        seam, foot = D.crotch - DROP, D.crotch - LOW
        ys = np.unique(np.r_[np.linspace(top - 0.02, top + 0.012, 9), np.linspace(top - 0.02, seam, 95), np.linspace(seam, foot - 0.004, 13)])[::-1]
        grids = []
        for sign in (1, -1):
            out, inn = half_pair(D, sign, ys, seam, LEVEL, outer, inner, part=0.024)
            r = int(np.argmin(np.abs(ys - (D.crotch + 0.01))))
            th = np.abs(np.arctan2(out[r, :, 0], out[r, :, 2] - D.middle(ys[r])))
            th[0], th[-1] = 0, np.pi
            low, head = leg_line(D, th), top - 0.003 * ((1 + np.cos(th)) / 2) ** 2 + 0.006 * ((1 - np.cos(th)) / 2) ** 2
            share = [np.interp(-seam, -ys, self.run(out[:, j])) for j in (0, outer - 1)]
            share = [(s - np.interp(-head[j], -ys, self.run(out[:, j]))) / (np.interp(-low[j], -ys, self.run(out[:, j])) - np.interp(-head[j], -ys, self.run(out[:, j]))) for s, j in zip(share, (0, outer - 1))]
            share = share[0] + (share[1] - share[0]) * ease(0.25, 0.75, np.linspace(0, 1, outer))
            o = np.stack([self.even(out[:, j], -ys, -head[j], -low[j], share[j]) for j in range(outer)], 1)
            i = np.stack([self.even(inn[:, j], -ys[-len(inn):], None, -foot) for j in range(inner)], 1)
            i[:, -1], i[:, 0] = o[K:, 0], o[K:, -1]
            grids += [o, i]
        a, ai, b, bi = grids
        for c in (0, -1):
            a[:K + 1, c] = b[:K + 1, c] = (a[:K + 1, c] + b[:K + 1, c]) / 2
            a[:K + 1, c, 0] = b[:K + 1, c, 0] = 0
        both = (ai[0] + bi[0]) / 2  # one row for both, or the halves part there in her stride
        both[:, 0] = 0
        for g in (ai, bi):
            g[0] = both
            g[0, -1], g[0, 0] = a[K, 0], a[K, -1]
        self.grids = grids
        v = np.concatenate([g.reshape(-1, 3) for g in grids])
        first = np.array([min(k) for k in cKDTree(v).query_ball_point(v, 1e-6)])
        self.used, self.to = np.unique(first, return_inverse=True)
        self.x = v[self.used]
        edges, at, ids = [], 0, []
        for g in grids:
            k = self.to[np.arange(g.shape[0] * g.shape[1]) + at].reshape(g.shape[:2])
            edges += [np.stack([k[1:].ravel(), k[:-1].ravel()], 1), np.stack([k[:, 1:].ravel(), k[:, :-1].ravel()], 1)]
            ids.append(k)
            at += k.size
        e = np.unique(np.sort(np.concatenate(edges), 1), axis=0)
        e = e[e[:, 0] != e[:, 1]]
        n = len(self.x)
        A = sparse.coo_matrix((np.ones(2 * len(e)), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
        self.mean, self.field = sparse.diags(1 / np.asarray(A.sum(1)).ravel()) @ A, D.closed(0.10, 15)
        self.lap = sparse.diags(np.asarray(A.sum(1)).ravel()) - A
        self.legs = [np.r_[ids[0][-1], ids[1][-1][1:-1]], np.r_[ids[2][-1], ids[3][-1][1:-1]]]  # each leg line once round
        self.belt = np.r_[ids[0][0], ids[2][0][::-1][1:-1]]
        self.held = np.zeros(n, bool)
        self.held[np.r_[self.legs[0], self.legs[1], self.belt]] = True

    @staticmethod
    def run(q):
        return np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])

    def even(self, q, h, top, low, share=0.0):
        """One column with evenly spaced rows: K of them to the seam at `share` of it, L more to its lower end."""
        run = self.run(q)
        end = np.interp(low, h, run)
        if top is None:
            return CubicSpline(run, q, axis=0)(np.linspace(0, end, L + 1))
        a = np.interp(top, h, run)
        s = a + (end - a) * share
        return CubicSpline(run, q, axis=0)(np.r_[np.linspace(a, s, K + 1), np.linspace(s, end, L + 1)[1:]])

    def around(self, x, ring, wide, fix=None):
        """A closed line of the net made one soft curve."""
        x[ring] = ndimage.gaussian_filter1d(x[ring], wide, axis=0, mode="wrap") if fix is None else x[ring] + (ndimage.gaussian_filter1d(x[ring], wide, axis=0, mode="wrap") - x[ring]) * fix[ring, None]
        return x

    def taut(self, x, onto, much, clear, rounds=14, firm=0.02):
        """The net drawn taut between its held lines and laid on her: `onto(x)` where it ought to lie, `much` 0..1 how firmly. It
        slides along her freely and only gives way outwards, so no fold can stay in it."""
        free = ~self.held
        w = much * firm + 1e-9
        solve = splu((self.lap + sparse.diags(w))[free][:, free].tocsc())
        pull = self.lap[free][:, self.held] @ x[self.held]
        for k in range(rounds):
            y = onto(x)
            d = np.zeros_like(x)
            d[free] = solve.solve(w[free, None] * y[free] - pull) - x[free]
            out = self.field.normal(x)
            x = x + 0.8 * (d - out * ((d * out).sum(1) * much)[:, None])
            x[free] += ((onto(x) - x) * much[:, None])[free]
        lack = np.clip(LEVEL * 0.6 - clear.at(x), 0, 0.006) * np.maximum(much > 0.5, self.open_) * free  # let out where she is rounder, softly
        for _ in range(8):
            lack = np.maximum(lack, self.mean @ lack)
        for _ in range(150):
            lack = lack + (self.mean @ lack - lack) * 0.7
        out = self.field.normal(x) * much[:, None] + clear.normal(x) * (1 - much)[:, None]
        x = x + out * (lack * free)[:, None]
        for _ in range(50):  # where the gusset begins to span there is no edge, only one round
            x = x + (self.mean @ x - x) * (0.5 * self.round * free)[:, None]
        return x

    def mean_as(self, x):
        """The mean of each point's neighbours as they lie now, the near ones counting for more: with it `fair` bends the cloth
        itself, and not a net whose rows lie closer here than there."""
        A = sparse.tril(self.mean).tocoo()
        i, j = A.row, A.col
        w = 1 / np.maximum(np.linalg.norm(x[i] - x[j], axis=1), 0.0012)
        W = sparse.coo_matrix((np.r_[w, w], (np.r_[i, j], np.r_[j, i])), self.mean.shape).tocsr()
        return sparse.diags(1 / np.asarray(W.sum(1)).ravel()) @ W

    def fair(self, x, clear, zone, much, soft=1e-6, rounds=10, mean=None, lift=0.0):
        """The part `zone` (0..1) of the net bent as a thin even panel bends: no crease and no dent in it, only that it keeps clear
        of her. Everywhere else it stays as it lies."""
        free = ~self.held
        n = len(x)
        M = (sparse.identity(n) - (self.mean if mean is None else mean)).tocsr()
        B, y = (M.T @ M).tocsr(), x.copy()
        keep = soft ** zone
        push = np.zeros(n)  # how firmly each point is held off her
        goal = x.copy()
        for _ in range(rounds):
            w = keep + push
            to = (keep[:, None] * y + push[:, None] * goal) / w[:, None]
            x = x.copy()
            x[free] = splu((B + sparse.diags(w))[free][:, free].tocsc()).solve(w[free, None] * to[free] - B[free][:, self.held] @ x[self.held])
            lack = np.minimum(LEVEL * 0.7 + lift - clear.at(x), 0.004)
            near = (lack > -0.0004) & (zone > 0.02) & (much > 0.5)
            goal = np.where(near[:, None], x + clear.normal(x) * np.maximum(lack, 0)[:, None], x)
            push = np.where(near, np.minimum(np.maximum(push * 1.6, 3e-3), 0.1), push * 0.3)
        return x

    def split(self, x):
        """The four grids again, with the rows of the binding put in by the metre."""
        v, at, got = x[self.to], 0, []
        m = np.array(MARKS)
        for g in self.grids:
            q = v[at:at + g.shape[0] * g.shape[1]].reshape(g.shape)
            at += g.shape[0] * g.shape[1]
            outer, cols = g.shape[0] == self.R, []
            for j in range(g.shape[1]):
                run = self.run(q[:, j])
                s, e = run[K if outer else 0], run[-1]
                n = m * min(1, 0.8 * (e - s) / m[-1])
                rows = np.r_[np.linspace(s, e - n[-1], L + 1), e - n[-2::-1]]
                k = K if outer else 0
                col = CubicSpline(run[k:], q[k:, j], axis=0)(rows)
                if outer:  # each side of the seam by itself: what the halves share comes out the same in both
                    col = np.r_[CubicSpline(run[:K + 1], q[:K + 1, j], axis=0)(np.r_[m, np.linspace(m[-1], s, K + 1)[1:]]), col[1:]]
                cols.append(col)
            got.append(np.stack(cols, 1))
        for o, i in (got[:2], got[2:]):  # where the gusset is sewn on both have the very same points: no hole between them
            o[-len(i):, 0], o[-len(i):, -1] = i[:, -1], i[:, 0]
        return got


AIR = 0.0022  # metres the leg line lies off her very skin when she sits (its outer side; the hem under it is 1.8 mm thick)
BEHIND = 0.0020  # metres more in the small of her back, where the binding would lie in the hollow and the cloth below it stand before it
TIP = 0.034  # metres the hollow between her thighs is wide where, seated, the front ends in it
CORNER = 16  # columns next to the front corner whose hem is held back when she sits


def measured(told):
    """One padded shape of her in a pose, made and put by."""
    who, m, name, sizes = told
    her = Posed(Dummy(*who), m, name)
    for ball, even in sizes:
        her.closed(ball, even)


def ways(D, poses, shapes):
    """{shape: the bones in the steps from rest to its pose}, all the padded shapes they need made beforehand, HANDS at a time."""
    got, asked = {}, []
    for n, p in shapes.items():
        got[n] = steps(D, poses[p], 5 if n == "Sit" else 2 if n.startswith("Step") else 3)[1:]
        sizes = [(0.07 if n == "Sit" else 0.10, 14), (0.03, 6), (0.05, 8)]
        asked += [((D.path, D.bones, D.joints), m, p, sizes) for m in got[n]]
    if HANDS == 1:
        for a in asked:
            measured(a)
        return got
    with ProcessPoolExecutor(HANDS) as pool:
        list(pool.map(measured, asked))
    return got


def weights(D, net, x, seam, hem, from_top):
    """What the net goes with: her hips, before her and below half with both thighs, and between them so evenly that it neither folds nor
    draws when they come together; but its edges are bound to her: they go just as the skin does they lie on (`hem`, `from_top`: metres from
    the leg line and the waist). -> the weights, how firmly each point is bound"""
    q, free = x, ease(0.004, 0.026, hem)
    leg = ease(seam + 0.175, seam - 0.055, q[:, 1]) * (0.96 - 0.38 * free * np.exp(-(q[:, 0] / 0.045) ** 2))
    left = ease(-0.110, 0.110, q[:, 0]) * free + ease(-0.030, 0.030, q[:, 0]) * (1 - free)
    both = D.mix({"Hips": 1 - leg, "UpperLeg.L": leg * left, "UpperLeg.R": leg * (1 - left)})
    k = ease(0.17, 0.10, np.abs(q[:, 0])) * ease(D.middle(q[:, 1]) - 0.02, D.middle(q[:, 1]) + 0.05, q[:, 2])
    k = np.maximum(k, ease(seam + 0.03, seam, q[:, 1]) * ease(0.09, 0.04, np.abs(q[:, 0])))
    w = D.skin(q, 60)
    w = w + (both - w) * k[:, None]
    zone = (ease(0.080, 0.045, np.abs(q[:, 0])) * ease(-0.02, 0.02, q[:, 2]) * ease(seam + 0.130, seam + 0.080, q[:, 1]) * (0.15 + 0.85 * free))[:, None]
    for _ in range(1500):
        w = w + (net.mean @ w - w) * zone
    bound = np.maximum(ease(0.034, 0.012, hem) * ease(0.020, 0.045, np.abs(q[:, 0])), ease(0.030, 0.010, from_top))
    own = D.skin(q, 6)
    for _ in range(30):  # evened, or every fold of her skin shows along the binding
        own = own + (net.mean @ own - own) * bound[:, None]
    w = w + (own - w) * bound[:, None]
    w[w < 0.004] = 0
    return w / w.sum(1, keepdims=True), bound


class Hollow:
    """`near`, but round `at` her very skin: into the hollow of her lap the cloth may go, though the closed shape has none."""

    def __init__(self, near, skin, at):
        self.near, self.skin, self.mid = near, skin, at

    def both(self, q):
        k = ease(0.180, 0.050, np.linalg.norm(q - self.mid, axis=1))
        a, n = self.near.at(q), self.near.normal(q)
        b, o = self.skin.look(q)
        n = n + (o - n) * k[:, None]
        return a + (b - a) * k, n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)

    def at(self, q):
        return self.both(q)[0]

    def normal(self, q):
        return self.both(q)[1]

    def onto(self, q, level, rounds=6):
        for _ in range(rounds):
            d, n = self.both(q)
            q = q - n * (d - level)[:, None]
        return q


def hidden(q, y, least=0.0020):
    """The rows turned under at both edges of `q`, lying as `y`, stay behind the cloth they are turned from, or they show through it as a dark slit."""
    a, b = (getattr(q, "turn", None) or q.fold)[:2]
    b = len(y) - b
    out, n = y[a:b], q.normals(y)[a:b]
    if a == 0 and b == len(y):
        return y
    tree, y, n = cKDTree(out.reshape(-1, 3)), y.copy(), n.reshape(-1, 3)
    for part in ([slice(0, a - 1)] if a else []) + ([slice(b + 1, len(y))] if b < len(y) else []):  # not the very fold
        for _ in range(3):
            d, i = tree.query(y[part], k=4)
            h = ((y[part][..., None, :] - out.reshape(-1, 3)[i]) * n[i]).sum(-1).max(-1)
            y[part] -= unit(n[i].mean(-2)) * np.clip(h + least, 0, 0.006)[..., None]
    return y


def on_bench(D, m, y, under=0.0045, level=False, high=0.055):
    """Seated, the cloth `y` under her follows the line of her seat and her thighs as the bench holds it there; nothing hangs down between them."""
    v = dc.pose(D.v, D.w, m)
    v = v[(D.arm < 0.25) & (D.v[:, 1] < 1.0) & (D.v[:, 1] > D.crotch - 0.22)]  # her seat and thighs, not what hangs from the knee
    seat = v
    ahead = m[D.ix["Hips"]][:, :3] @ np.array([0, 0, 1.0])
    ahead = unit(np.array([ahead[0], 0, ahead[2]])[None])[0]
    run, bins = seat @ ahead, np.arange((seat @ ahead).min(), (seat @ ahead).max(), 0.008)
    low = np.array([seat[np.abs(run - z) < 0.012][:, 1].min() for z in bins])
    low = ndimage.gaussian_filter1d(low, 2.0, mode="nearest")
    over, soft = y[..., 1] - np.interp(y @ ahead, bins, low) + under, 0.014
    t = np.clip(over / soft, 0, 1)
    y = y.copy()
    y[..., 1] += np.where(over < soft, t ** 2 * (2 - t) * soft - over, 0)  # pressed level, the last centimetre softly
    if level:  # and between her thighs, where nothing holds it up, it lies as low as beside them
        over = y[..., 1] - np.interp(y @ ahead, bins, low) + under
        mid = v[:, [0, 2]].mean(0)
        side = np.abs((y[..., [0, 2]] - mid) @ np.array([ahead[2], -ahead[0]]))
        y[..., 1] -= np.maximum(over, 0) * ease(0.125, 0.045, side) * ease(high, 0.008, over)
    return y


def full_brief(D, poses, shapes, top=None, name="brief", sew=None):
    """-> its four patches (left half, its gusset, right half, its gusset) with the shapes of `shapes`, and the row of the seam."""
    top = top or D.waist - EDGE
    net, seam = Net(D, top), D.crotch - DROP
    x, rest = net.x, net.x.copy()
    wide, near = D.closed(0.10, 15), D.closed(0.03, 6)
    legs = [D.closed(0.03, 6, sign) for sign in (1, -1)]
    for _ in range(4):
        for leg, ring in zip(legs, net.legs):
            high = ndimage.gaussian_filter1d(rest[ring, 1], 4.0, mode="wrap")
            x[ring] = leg.onto(x[ring], 0.0022, 3)
            net.around(x, ring, 3.0)
            x[ring, 1] = np.minimum(high, SIDE)  # the line keeps the height it is drawn at
        x[net.belt] = close(D).onto(x[net.belt], 0.0020, 3)
        high = x[net.belt, 1].copy()
        net.around(x, net.belt, 5.0)
    hem = cKDTree(np.concatenate([rest[r] for r in net.legs])).query(rest)[0]
    from_top = top - rest[:, 1]
    span = ease(seam + 0.002, seam + 0.026, rest[:, 1])  # the gusset spans freely from leg line to leg line
    net.open_ = ease(0.022, 0.036, np.abs(rest[:, 0]))  # past the inner side of her thighs, where it can be seen
    net.round = ease(0.070, 0.045, np.abs(rest[:, 0])) * ease(seam + 0.060, seam + 0.030, rest[:, 1])
    at_hem, at_top = (ease(0.045, 0.006, hem) * ease(0.045, 0.080, np.abs(rest[:, 0])))[:, None], ease(0.045, 0.004, from_top)[:, None]  # in the middle it spans to the very edge

    def lay(wide, near, belt, not_at=0):
        def onto(x):
            y = wide.onto(x, LEVEL, 2)
            y = y + (near.onto(x, LEVEL, 2) - y) * at_hem * (1 - not_at)
            return y + (belt.onto(x, 0.0020, 2) - y) * at_top
        return onto
    x = net.taut(x, lay(wide, near, close(D)), span, near)
    panel = ease(0.230, 0.190, np.abs(rest[:, 0])) * ease(-0.030, 0.010, rest[:, 2] - D.middle(rest[:, 1])) * ease(0.002, 0.020, from_top) * ease(seam - 0.010, seam + 0.004, rest[:, 1])
    outer = np.zeros(len(rest), bool)
    outer[np.unique(np.concatenate([net.to[at_:at_ + net.R * net.outer] for at_ in (0, len(net.to) // 2)]))] = True
    x = net.fair(x, near, panel, span)
    standing = panel
    panel = np.maximum(panel, ease(0.075, 0.055, np.abs(rest[:, 0])) * ease(0.060, 0.075, rest[:, 2]) * outer)  # down to the very edge in front
    taut_seat = lambda y: spanned(net, y, rest, seam, D.crotch, top)  # over the middle of her seat the cloth goes straight, in every shape
    x = taut_seat(x)
    x[(np.abs(rest[:, 0]) < 1e-7), 0] = 0
    w, bound = weights(D, net, x, seam, hem, from_top)
    fixed = bound * ease(0.016, 0.006, np.minimum(hem, from_top))
    m = poses["Stand"]  # as she stands, not with her legs apart as she was made, the front is to be even
    her = Posed(D, m, "Stand")
    y = dc.pose(x, w, m)
    net.field, near = her.closed(0.10, 14), her.closed(0.03, 6)
    ahead = ease(0.040, 0.080, rest[:, 2]) * ease(0.075, 0.040, np.abs(rest[:, 0])) * ease(seam + 0.060, seam + 0.010, rest[:, 1])
    lack = np.clip(-0.005 - net.field.at(y), 0, 0.03) * ahead  # with her legs together the front's lower edge is not drawn in between them
    for _ in range(60):
        lack += (net.mean @ lack - lack) * 0.7 * ahead
    y = y + net.field.normal(y) * lack[:, None]
    front = ease(0.040, 0.080, rest[:, 2]) * ease(0.130, 0.090, np.abs(rest[:, 0]))
    was = y.copy()
    for ring in net.legs:
        net.around(y, ring, 4.0, front)
    way = y - was
    for _ in range(60):  # and the rows next to it go with it
        way = np.where(net.held[:, None], y - was, (net.mean @ way) * 0.97)
    y = was + way
    middles = [net.to[a:a + net.R * net.outer].reshape(net.R, net.outer)[K:, 0] for a in (0, len(net.to) // 2)]  # the short edges from the seam to the two leg lines in front
    held = net.held.copy()

    def straight(y, mid, up=0.0):
        """In front the cloth goes straight over from the one leg line to the other, by `mid`, and nothing of it is drawn in between them."""
        for k in middles:
            t = np.linspace(0, 1, len(k))[:, None]
            y[k] = mid + (y[k[-1]] - mid) * t + up * (1 - t ** 2)  # `up`: rounded over by that much
        net.held[np.concatenate(middles)] = True
    for _ in range(3):  # each time from where it lay before, so that it finds its way
        y = net.fair(y, near, standing * (1 - fixed), span)
    y = taut_seat(y)

    def snug(y, skin, ring, air, much=1.0):
        """An edge brought to her very skin, and the cloth next to it with it, as softly as it takes."""
        want, p = air(ring), y[ring].copy()
        off, out = skin.look(p)
        for k in range(8):
            to = p - out * np.clip(off - want, -0.004, 0.006)[:, None]
            if k < 5:  # one curve, in which no single point goes its own way
                way_, at = to - y[ring], 0
                for size in ([len(leg) for leg in net.legs] if len(ring) == len(hems) else [len(ring)]):
                    way_[at:at + size] = ndimage.gaussian_filter1d(ndimage.median_filter(way_[at:at + size], (5, 1), mode="wrap"), 0.8, axis=0, mode="wrap")
                    at += size
                to = y[ring] + way_
            new, way_out = skin.look(to)
            good = np.abs(new - want) <= np.abs(off - want) + 0.0004  # where two sides of her meet it may not wander off
            p, off, out = np.where(good[:, None], to, p), np.where(good, new, off), np.where(good[:, None], way_out, out)
        home, move = (p - y[ring]) * np.broadcast_to(much, len(ring))[:, None], np.zeros_like(y)
        for _ in range(160):
            move[ring] = home
            move = (net.mean @ move) * 0.985
        move[ring] = home
        y += move
    hems = np.concatenate(net.legs)
    belt_air = lambda k: AIR + BEHIND * np.exp(-(rest[k, 0] / 0.040) ** 2) * (rest[k, 2] < 0)
    outside = ease(0.060, 0.100, np.abs(rest[hems, 0]))  # between her legs the cloth spans, and its edge with it
    snug(y, Skin(D, m), net.belt, belt_air)
    snug(y, Skin(D, m), hems, lambda k: 0.0030, outside)
    base = dc.unpose(y, w, m)
    grids = net.split(base)
    got = []
    for k, sign in enumerate((1, -1)):
        got += pieces(D, grids[2 * k], grids[2 * k + 1], sign, len(MARKS) + K - 1, seam, D.crotch - LOW, name, sew or sewing)
    at = len(MARKS) + K + 2
    for q in got:
        q.p = hidden(q, q.p)
    weld(got, at)
    tree = cKDTree(base)
    for q in got:  # each point of the turned cloth goes as the net it was turned from
        far, k = tree.query(q.p.reshape(-1, 3), k=4)
        far = 1 / np.maximum(far, 1e-5) ** 2
        q.w = ((w[k] * far[..., None]).sum(1) / far.sum(1, keepdims=True)).reshape(*q.p.shape[:2], -1)
    fronts = [ring[rest[ring, 2] > 0.088] for ring in net.legs]  # the leg lines over her thighs, from the left side to the middle and on to the right side
    fronts = [k[np.argsort(sign * np.abs(rest[k, 0]))] for k, sign in zip(fronts, (-1, 1))]
    dive = ease(0.010, 0.080, rest[:, 2]) * (rest[:, 2] <= 0.088) * ease(0.055, 0.040, np.abs(rest[:, 0]))
    ahead = ease(0.060, 0.085, rest[:, 2]) * ease(0.110, 0.080, np.abs(rest[:, 0])) * outer  # not the gusset behind the line
    bend = ease(-0.010, 0.040, rest[:, 2]) * (rest[:, 1] < D.waist - 0.100) * ease(0.012, 0.030, from_top)  # where her hip bends when she sits
    corner = rest[[k[-1] for k in middles]].mean(0)
    tip = ease(0.150, 0.040, np.linalg.norm(rest - corner, axis=1))  # seated, the front spans down into the hollow of her lap here
    crease = ease(0.110, 0.150, np.abs(rest[:, 0])) * ease(0.008, 0.022, hem) * ease(0.080, 0.050, hem) * ease(0.045, 0.020, rest[:, 2])  # beside her seat
    ahead_of = lambda m: unit(sum(m[D.ix[f"UpperLeg.{a}"]][:, :3] @ (D.joints[f"LowerLeg.{a}"] - D.joints[f"UpperLeg.{a}"]) for a in "LR"))
    way = ways(D, poses, shapes)
    for n, p in shapes.items():
        y = x.copy()
        for m in way[n]:
            her = Posed(D, m, p)
            wide, near, belt = her.closed(0.07 if n == "Sit" else 0.10, 14), her.closed(0.03, 6), her.closed(0.05, 8)
            skin_ = Skin(D, m)
            if n == "Sit":
                own_skin = [Skin(D, m, sign) for sign in (1, -1)]

            def across(y):
                """Each leg line lies on its own thigh the whole way: over the lap and on down the inner side of the thigh, until the
                two meet deep in the hollow of her lap. The front closes that hollow, and nobody looks in under its edge."""
                ends = [y[k[np.argmin(np.abs(np.abs(rest[k, 0]) - 0.092))]] for k in fronts]
                lap = unit(belt.normal(ends[0][None])[0] + belt.normal(ends[1][None])[0])
                tips, c = own_skin, sum(ends) / 2
                for _ in range(45):  # down the middle of the hollow to where it is nearly shut
                    p = [skin.onto(c[None], 0.0, 2)[0] for skin in tips]
                    if np.linalg.norm(p[0] - p[1]) < TIP:
                        break
                    c = (p[0] + p[1]) / 2 * 0.7 + c * 0.3 - lap * 0.002
                for skin, k, end, foot in zip(own_skin, fronts, ends, [skin.onto(c[None], AIR)[0] for skin in own_skin]):
                    on = k[np.abs(rest[k, 0]) < 0.092]  # from her side to the corner in the middle
                    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(rest[on], axis=0), axis=1))]
                    on, run = (on, run) if abs(rest[on[0], 0]) > abs(rest[on[-1], 0]) else (on[::-1], run[-1] - run[::-1])
                    t = (run / run[-1])[:, None]
                    before = y[k[np.argmin(np.abs(np.abs(rest[k, 0]) - 0.112))]]  # it goes on the way it comes
                    way_ = unit(end - before) * np.linalg.norm(foot - end) * 0.45
                    bent = (end + way_) * 0.55 + (foot + lap * np.linalg.norm(foot - end) * 0.45) * 0.45
                    q = (1 - t) ** 2 * end + 2 * t * (1 - t) * bent + t ** 2 * foot
                    for _ in range(6):
                        q = skin.onto(q, AIR, 1)
                        q[1:-1] += (ndimage.gaussian_filter1d(q, 4, axis=0, mode="nearest") - q)[1:-1] * 0.7
                        far = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
                        q = np.stack([np.interp(t[:, 0] * far[-1], far, q[:, i]) for i in range(3)], 1)
                    y[on] = skin.onto(q, AIR, 2)
                for skin, ring, k in zip(own_skin, net.legs, fronts):
                    k = k[np.argmin(np.abs(rest[k, 0]))]
                    far = np.linalg.norm(rest[ring] - rest[k], axis=1)[:, None]  # first straight down the hollow like a wall, to where her thighs meet, and only then back under her
                    wall = 0.040
                    down = y[k] + unit(-lap - ahead_of(m) * 0.25) * np.minimum(far, wall) + unit(-ahead_of(m) * 0.9 - lap * 0.4) * np.maximum(far - wall, 0)
                    down = np.where(far < wall, skin.onto(down, AIR, 3), down)
                    y[ring] += (down - y[ring]) * (dive[ring] * (np.abs(rest[ring, 0]) < abs(rest[k, 0]) + 1e-6))[:, None]
                straight(y, sum(y[k[-1]] for k in middles) / 2, lap * 0.010)  # rounded over, not drawn down between the two lines

            def out_of_bend(y):
                """Where her skin takes the line into the bend of her hip it goes on along her thigh to where the cloth over the bend comes down on it."""
                for side, ring in zip("LR", net.legs):
                    knee = unit(m[D.ix[f"UpperLeg.{side}"]][:, :3] @ (D.joints[f"LowerLeg.{side}"] - D.joints[f"UpperLeg.{side}"]))
                    was, on = y[ring].copy(), np.zeros(len(ring))
                    for _ in range(40):  # the whole line moves as one curve: each place no further than its neighbours let it
                        on += 0.002 * ease(0.0010, 0.0050, LEVEL - wide.at(y[ring])) * bend[ring] * ease(0.055, 0.085, np.abs(rest[ring, 0]))
                        on = ndimage.gaussian_filter1d(on, 2.0, mode="wrap")
                        y[ring] = was + (near.onto(was + knee * on[:, None], 0.0026, 3) - was) * bend[ring, None]
                    net.around(y, ring, 3.0, bend)

            y, net.held = dc.pose(y, w, m), held.copy()
            if n == "Sit":  # her thighs push its upper edge in front up a little, out of the fold of her lap, where it would be nipped
                rise = ease(0.150, 0.080, np.abs(rest[:, 0])) * ease(0.0, 0.050, rest[:, 2]) * ease(0.085, 0.010, from_top)
                y = y + unit(m[D.ix["Hips"]][:, :3] @ np.array([0, 1.0, 0])) * (UP / len(way[n]) * rise)[:, None]
                y[net.belt] += (skin_.onto(y[net.belt], AIR, 3) - y[net.belt]) * ease(0.1, 0.4, rise[net.belt])[:, None]
                net.around(y, net.belt, 5.0, ease(0.0, 0.3, rise))  # and stays one curve
            if n == "Sit":  # everywhere else the edges stay where her skin takes them
                out_of_bend(y)
                across(y)
                for side, ring in zip("LR", net.legs):  # and under her it lies a little further along the thigh, so that its edge shows no skin it covers when she stands
                    knee = unit(m[D.ix[f"UpperLeg.{side}"]][:, :3] @ (D.joints[f"LowerLeg.{side}"] - D.joints[f"UpperLeg.{side}"]))
                    on = 0.0035 * ndimage.gaussian_filter1d(ease(-0.25, -0.60, skin_.look(y[ring])[1][:, 1]) * ease(0.050, 0.075, np.abs(rest[ring, 0])), 2.0, mode="wrap")
                    y[ring] += knee * on[:, None]
                near = Hollow(near, skin_, y[[k[-1] for k in middles]].mean(0))
            else:
                for ring in net.legs:
                    net.around(y, ring, 2.0, ease(0.035, 0.050, np.abs(rest[:, 0])))
                    net.around(y, ring, 6.0, ease(0.080, 0.050, np.abs(rest[:, 0])))  # where it passes from the one thigh to the gusset it is one line too
            net.field = wide
            much = np.maximum(span, ahead) * (1 - tip) if n == "Sit" else span
            home, stay = y.copy(), (bound * (1 - bend) if n == "Sit" else fixed)[:, None]
            on = lay(wide, near, near, bend[:, None] if n == "Sit" else 0)
            y = net.taut(y, lambda q: (g := on(q)) + (home - g) * stay, much, near)
            over = LAP * ease(0.130, 0.090, np.abs(rest[:, 0])) * ease(0.010, 0.055, from_top) * ease(0.012, 0.045, hem) * ease(0.020, 0.060, rest[:, 2]) if n == "Sit" else 0.0  # seated, the front goes over from thigh to thigh a little above them and does not follow the hollow between
            y = net.fair(y + (home - y) * stay, near, panel * (1 - stay[:, 0]), much, lift=over)
            if n == "Sit":
                for _ in range(2):  # and as the rows lie now, or it bends where they lie close
                    y = net.fair(y, near, panel * (1 - stay[:, 0]), much, mean=net.mean_as(y), lift=over)
            if n == "Sit":  # just under the upper edge, over the bend of each hip, the cloth lies down on her instead of standing up there
                bent = ease(0.075, 0.115, np.abs(rest[:, 0])) * ease(0.0, 0.030, rest[:, 2]) * ease(0.085, 0.050, from_top) * ease(0.004, 0.016, from_top) * ease(0.010, 0.030, hem) * ~net.held
                for _ in range(24):
                    y = y - near.normal(y) * (np.clip(near.at(y) - 0.0045, 0, 0.004) * 0.5 * bent)[:, None]
                    y = y + (net.mean @ y - y) * (0.30 * bent)[:, None]
            if n == "Sit":  # last of all the edge comes in to her very skin, and the cloth over it with it, as softly as it takes
                loose = crease[:, None] * ~net.held[:, None]
                for _ in range(16):  # the fold of her seat over the thigh is not drawn into the cloth over it
                    y = y + (net.mean @ y - y) * 0.6 * loose
                    off, out = skin_.look(y)
                    y = y + out * (np.maximum(LEVEL - off, 0) * loose[:, 0])[:, None]
                for i in range(14):  # under her, where the two halves of her seat meet on the bench, the padded shapes run inside her
                    off, out = skin_.look(y)
                    under = ease(-0.45, -0.65, out[:, 1]) * (off > -0.014) * ~net.held
                    y = y + out * (np.maximum(0.0018 - off, 0) * under)[:, None]
                    if i < 12:
                        y = y + (net.mean @ y - y) * (0.35 * ease(0.0, 0.004, net.mean @ (np.maximum(0.0040 - off, 0) * under)))[:, None]
                y = taut_seat(y)
                snug(y, skin_, hems, lambda k: AIR - 0.0020 * ease(0.052, 0.040, np.abs(rest[k, 0])))
            else:
                y = taut_seat(y)
                snug(y, skin_, hems, lambda k: 0.0030, outside)
                soft = (ease(0.030, 0.050, np.abs(rest[:, 0])) * ease(0.100, 0.080, np.abs(rest[:, 0])) * ease(0.040, 0.070, rest[:, 2]) * ease(0.060, 0.030, hem) * ~net.held)[:, None]
                for _ in range(20):  # over the crease of her thigh the cloth beside the line is drawn even again
                    y = y + (net.mean @ y - y) * 0.5 * soft
            snug(y, skin_, net.belt, lambda k: AIR) if n == "Sit" else snug(y, skin_, net.belt, belt_air)
            last, y = y, dc.unpose(y, w, m)
        laid_ = []
        for q, g in zip(got, net.split(last)):
            head, tail, thick, deep = q.turn
            whole = turned(g, q.normals(g), thick, deep, tail > 0, head > 0)
            if n == "Sit":  # at the corner in front, where the line turns under, the hem has no room: there it goes as the hem beside it, and thinner
                c = np.arange(CORNER) if head > 0 else np.arange(whole.shape[1] - CORNER, whole.shape[1])
                far = c[-1] if head > 0 else c[0]
                hem_ = whole[-tail:] - whole[-tail - 1]
                k = np.abs(c - far)[None, :, None] / (CORNER - 1)
                whole[-tail:, c] = whole[-tail - 1, c] + hem_[:, [far]] * (1 - k * 0.85)
            laid_.append(whole)
        if n == "Sit":  # what lies on the bench lies level, and between her thighs as low as beside them; only her leg line stays on her
            for j, q in enumerate(got):
                air = 0.0045 if "_out" in q.name else 0.0030
                flat, down = on_bench(D, poses[p], laid_[j], air), on_bench(D, poses[p], laid_[j], air, True)
                run = np.linalg.norm(np.diff(q.p[:len(q.p) - q.turn[1]], axis=0), axis=2)[::-1].cumsum(0)[::-1]
                laid_[j] = flat + (down - flat) * ease(0.006, 0.035, np.concatenate([run, np.zeros((q.turn[1] + 1, run.shape[1]))]))[..., None]
        k = [k for k, q in enumerate(got) if q.name.startswith(name + "_out")]
        for j, y in zip(k, straightened([got[j] for j in k], [laid_[j] for j in k], lambda q, p: q.normals(p), seam + 0.018 if n == "Sit" else D.crotch, seam, 0.0 if n == "Sit" else 0.0020, rounds=7 if n == "Sit" else 3)):
            laid_[j] = y
        for q, whole in zip(got, laid_):
            whole = hidden(q, whole)
            q.shapes[n] = dc.unpose(whole.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), poses[p]).reshape(q.p.shape)
    for n in [n for n in shapes if n == "Sit"]:  # asked once more of the finished patches, as they lie in the game
        outer_ = [q for q in got if q.name.startswith(name + "_out")]
        lie = [dc.pose(q.shapes[n].reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), poses[shapes[n]]).reshape(q.p.shape) for q in outer_]
        for q, y in zip(outer_, straightened(outer_, lie, lambda q, p: q.normals(p), seam + 0.018, seam, 0.0015, rounds=6)):
            q.shapes[n] = dc.unpose(hidden(q, y).reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), poses[shapes[n]]).reshape(q.p.shape)
    for q in got:
        if "_out" in q.name:
            q.print_at = print_map(q.p, 0, (q.p.shape[1] - 1,), q.turn[0], 5.0)
    return joined(got, at, shapes), at
