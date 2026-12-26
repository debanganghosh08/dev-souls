"""Bottoms of the draped wardrobe (W28): the yoke of a skirt with its belt loops, and shorts. Their front is one closed
panel: above the legs the cloth lies on her shape closed with a ball of 10 cm and evened, so it spans the lap and the
place between the legs; the legs part from it only under the crotch seam, over 5 cm. drape_check.front_panel holds it to that."""
import numpy as np
from scipy import ndimage

from drape_body import ease
from drape_net import Patch, noise, ridge, stitches, turned, unit
from drape_tops import close, pick, spaced

DROP = 0.044  # metres the crotch seam lies under the body's


def lap(D):
    return D.closed(0.10, 15)


def ring(D, th, y, level, field=None):
    return D.round(field or close(D), th, y, level)


def smooth_ring(p, wide=2.0):
    q = p.copy()
    q[:, :-1] = ndimage.gaussian_filter(p[:, :-1], (0, wide, 0), mode=("nearest", "wrap", "nearest"))
    q[:, -1] = q[:, 0]
    return q


def yoke(D, top, tall=0.040, level=0.0062, cols=241, coarse=48, w=None):
    """The smooth band a skirt hangs from: top(th) its upper edge. Two layers, sewn along both edges, seams at the sides."""
    th = np.linspace(-np.pi, np.pi, cols)
    s = np.linspace(0, tall, 15)
    y = top(th)[None] - s[:, None]
    t = np.tile(th, (len(s), 1))
    p = smooth_ring(ring(D, t, y, 0.0))
    p = p + (smooth_ring(ring(D, t, y, 0.0, D.closed(0.03, 6)), 3.0) - p) * ease(0.024, 0.006, s)[:, None, None]  # in the hollow of her back too
    out = Patch("x", p, None, [0], [0], True).n
    p = p + out * (0.0026 + (level - 0.0026) * ease(0.004, tall, s))[:, None, None]  # the upper edge lies on her
    n = Patch("x", p, None, [0], [0], True).n
    p = p + n * (0.0009 * np.sin(np.pi * s / tall))[:, None, None]
    whole = turned(p, n, 0.0024, 0.008, True, True)
    c = np.unique(np.r_[pick(th, np.linspace(-np.pi, np.pi, coarse + 1)), 0, cols - 1])
    rows = [0, 2, 3, 5, 10, 15, 17, 18, 20]
    girth = np.linalg.norm(np.diff(p[7], axis=0), axis=1).sum()
    dt = np.concatenate([[0], np.cumsum(np.median(np.linalg.norm(np.diff(whole, axis=0), axis=2), 1))])
    t0, t1 = dt[3], dt[17]

    def detail(u, v):
        d, e = v - t0, t1 - v
        side_ = np.abs(np.abs(u - girth / 2) - girth / 4)
        return 0.00036 * (stitches(u, d, 0.0034) + stitches(u, e, 0.0034)) - 0.00025 * (ridge(d, 0.0055, 0.0012) + ridge(e, 0.0055, 0.0012)) + 0.0005 * np.exp(-(side_ / 0.002) ** 2) * np.where(side_ < 0.0005, -0.6, 1) \
            + 0.00016 * noise(u * 0.7, v, 0.030, 2) * ease(0, 0.008, d) * ease(0, 0.008, e)
    ink = lambda u, v: 0.30 * (stitches(u, v - t0, 0.0034) + stitches(u, t1 - v, 0.0034)) + 0.7 * ridge(np.abs(np.abs(u - girth / 2) - girth / 4), 0, 0.0007)
    q = Patch("yoke", whole, (w or (lambda q: D.skin(q, 40).reshape(*q.shape[:2], -1)))(whole), rows, c, True, detail, None, ink)
    q.fold = (3, 3)
    return q, p, n


def belt_loops(D, band, n, th_of, tall, w_of, out=0.0024):
    """Narrow loops sewn over the yoke at the angles `th_of`."""
    th = np.linspace(-np.pi, np.pi, band.shape[1])
    got = []
    for k, a in enumerate(th_of):
        j = pick(th, a + np.linspace(-0.040, 0.040, 9))
        i = np.arange(band.shape[0])
        base, nn = band[np.ix_(i, j)], n[np.ix_(i, j)]
        rise = 0.0006 + out * np.sin(np.pi * np.linspace(0, 1, len(i))) ** 0.35
        q = base + nn * rise[:, None, None]
        q = np.concatenate([q[:1] + [0, 0.0012, 0] - nn[:1] * 0.002, q, q[-1:] - [0, 0.005, 0] - nn[-1:] * 0.0005])
        edge = np.linspace(-1, 1, len(j))[None, :, None]
        q = q - np.concatenate([nn[:1], nn, nn[-1:]]) * (0.0016 * edge ** 6)
        wide = np.linalg.norm(q[4, -1] - q[4, 0])
        got.append(Patch(f"loop{k}", q, w_of(q), [0, 1, 4, 8, 12, len(q) - 2, len(q) - 1], [0, 1, len(j) // 2, len(j) - 2, len(j) - 1],
                         detail=lambda s, t, wide=wide: 0.0003 * (stitches(t, s, 0.002) + stitches(t, wide - s, 0.002)) + 0.0002 * noise(s, t, 0.008, 3), ink=lambda s, t, wide=wide: 0.3 * (stitches(t, s, 0.002) + stitches(t, wide - s, 0.002))))
    return got


def even(points, n):
    """A line of points again with n of them, evenly spaced along it."""
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(points, axis=0), axis=1))])
    return np.stack([np.interp(np.linspace(0, run[-1], n), run, points[:, k]) for k in range(3)], 1)


def leg_line(D, y, side):
    a, b = D.joints[f"UpperLeg.{side}"], D.joints[f"LowerLeg.{side}"]
    return a + (b - a) * ((a[1] - y) / (a[1] - b[1]))


def half_pair(D, sign, ys, seam, level, outer=121, inner=41, ease_out=0.0, part=0.055):
    """One leg of a pair of shorts, row by row: -> (rows, outer, 3) from the middle in front round the outside to the middle
    behind, and for the rows under the seam (rows, inner, 3) back between the legs. `ease_out`: metres it stands wider at the hem,
    `part`: metres under the seam over which the legs part."""
    side = "L" if sign > 0 else "R"
    trunk, leg = lap(D), D.closed(0.05, 10, sign)
    out, inn = [], []
    q = np.linspace(0, np.pi, 181) * sign
    f_ = lambda y: ring(D, q, np.full(181, y), level, trunk)
    seam_loop = f_(seam)
    z0, z1 = seam_loop[0, 2], seam_loop[-1, 2]
    for y in ys:
        a = f_(max(y, seam - part))
        a[:, 1] = y
        a[0, 0] = a[-1, 0] = 0
        chord = np.stack([np.zeros(inner), np.full(inner, y), np.linspace(a[-1, 2], a[0, 2], inner)], 1)
        b = float(ease(seam, seam - part, y))
        A, C = even(a, outer), chord
        if b > 0:
            c = leg_line(D, y, side)
            start = np.arctan2((0.0 - c[0]) * sign, z0 - 0.012 - c[2])
            stop = np.arctan2((0.0 - c[0]) * sign, z1 + 0.012 - c[2]) + 2 * np.pi
            stop = stop if stop > start else stop + 2 * np.pi
            loose = level + ease_out * float(ease(seam, ys[-1], y))
            go = lambda t: (lambda way: c + way * leg.ray(np.broadcast_to(c, way.shape), way, loose)[:, None])(np.stack([np.sin(t) * sign, 0 * t, np.cos(t)], 1))
            B, I = even(go(np.linspace(start, stop, 241)), outer), even(go(np.linspace(stop, start + 2 * np.pi, 121)), inner)
            A, C = A + (B - A) * b, C + (I - C) * b
            C[0], C[-1] = A[-1], A[0]
        out.append(A)
        if y <= seam + 1e-9:
            inn.append(C)
    out, inn = np.array(out), np.array(inn)
    at = len(out) - len(inn)
    flip = np.array([-1.0, 1, 1])
    near = np.concatenate([out[:at + 1, 5:0:-1] * flip, inn[1:, -6:-1]]), np.concatenate([out[:at + 1, -2:-7:-1] * flip, inn[1:, 1:6]])
    wide = np.concatenate([near[0], out, near[1]], 1)  # over the middle lies the other half, under the seam the inside of the leg
    y_out, y_in = out[..., 1].copy(), inn[..., 1].copy()
    out2 = ndimage.gaussian_filter(wide, (1.2, 1.2, 0), mode="nearest")[:, 5:-5]
    inn = ndimage.gaussian_filter(np.concatenate([out[at:, -6:-1], inn, out[at:, 1:6]], 1), (1.2, 1.2, 0), mode="nearest")[:, 5:-5]
    out2[:, :, 1], inn[:, :, 1] = y_out, y_in
    out2[:at + 1, [0, -1], 0] = 0
    inn[0, :, 0] = 0
    inn[:, 0], inn[:, -1] = out2[at:, -1], out2[at:, 0]
    return out2, inn


def weld(got, at):
    """The four pieces of a pair of shorts meet without a crease: along a seam they share points and normals.
    got: [out left, in left, out right, in right]; `at`: the row of the crotch seam."""
    a, ai, b, bi = got

    def join(*ends):
        for name in ("p", "n"):
            m = np.mean([getattr(q, name)[k] for q, k in ends], 0)
            for q, k in ends:
                getattr(q, name)[k] = m if name == "p" else unit(m)
    for c in (0, -1):
        join((a, (slice(0, at + 1), c)), (b, (slice(0, at + 1), c)))
    for o, i in ((a, ai), (b, bi)):
        for c, d in ((0, -1), (-1, 0)):
            join((o, (slice(at + 1, None), c)), (i, (slice(1, None), d)))
    join((ai, (0, slice(1, -1))), (bi, (0, slice(1, -1))))
    for o, i in ((a, ai), (b, bi)):
        for c, d in ((0, -1), (-1, 0)):
            i.p[0, d], i.n[0, d] = o.p[at, c], o.n[at, c]
    return got


def short_w(D, p, seam):
    """Weights of shorts: her own, evened; over the lap the thighs take over slowly, or the front would crease when she sits."""
    q = p.reshape(-1, 3)
    w = D.skin(q, 60)
    leg, left = ease(seam + 0.175, seam - 0.055, q[:, 1]) * 0.96, ease(-0.100, 0.100, q[:, 0])
    lap_ = D.mix({"Hips": 1 - leg, "UpperLeg.L": leg * left, "UpperLeg.R": leg * (1 - left)})
    k = ease(0.17, 0.10, np.abs(q[:, 0])) * ease(D.middle(q[:, 1]) - 0.02, D.middle(q[:, 1]) + 0.05, q[:, 2])
    k = np.maximum(k, ease(seam + 0.03, seam, q[:, 1]) * ease(0.09, 0.04, np.abs(q[:, 0])))
    w = w + (lap_ - w) * k[:, None]
    w[w < 0.01] = 0
    return (w / w.sum(1, keepdims=True)).reshape(*p.shape[:-1], -1)


def under_shorts(D, top, hem, level=0.0035, outer=81, inner=25):
    """The plain opaque shorts sewn into a short skirt."""
    seam = D.crotch - DROP
    ys = np.unique(np.concatenate([np.linspace(top, seam, 25), np.linspace(seam, hem, 19)]))[::-1]
    got = []
    for sign in (1, -1):
        out, inn = half_pair(D, sign, ys, seam, level, outer, inner)
        at = len(ys) - len(inn)
        for name, p, rows, cols in (("out", out, np.r_[np.arange(0, at, 6), np.arange(at, len(ys), 4)], np.arange(0, outer, 4)), ("in", inn, np.arange(0, len(inn), 3), np.arange(0, inner, 4))):
            q = Patch(f"shorts_{name}{sign}", p, None, [0], [0])
            flip = (q.n * (p - (leg_line(D, hem, "L" if sign > 0 else "R") if name == "in" else np.array([0, 1, 0]) * p.mean((0, 1))) * [1, 0, 1])).sum(-1).mean() < 0
            q = Patch("x", p, None, [0], [0], flip=flip)
            whole = turned(p, q.n, 0.0016, 0.007)
            last = len(p) - 1
            tall = np.linalg.norm(np.diff(p, axis=0), axis=2).mean(1).sum()
            got.append(Patch(f"shorts_{name}{sign}", whole, short_w(D, whole, seam), np.unique(np.r_[rows, last - 1, last, last + 1, last + 3]), np.unique(np.r_[cols, p.shape[1] - 1]), flip=flip,
                             detail=lambda s, t, tall=tall: 0.0003 * stitches(s, tall - t, 0.015) - 0.0003 * ridge(tall - t, 0.017, 0.001), ink=lambda s, t, tall=tall: 0.3 * ridge(tall - t, 0.017, 0.0008), dense=0.45))
            got[-1].turn = (0, 3, 0.0016, 0.007)
    return weld(got, at)
