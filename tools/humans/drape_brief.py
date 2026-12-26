"""Close shorts of the draped wardrobe (W28), and what they share with the full brief of the swimwear (drape_fullbrief.py): the
rows of the net, the binding, the seams. They are cut like the shorts under a skirt (drape_bottoms: the front one closed panel
over a ball of 10 cm, held to that in every pose by drape_check.front_panel); `leg` says how the leg line runs."""
import numpy as np
from scipy import ndimage
from scipy.interpolate import CubicSpline, PchipInterpolator

from drape_body import ease
from drape_bottoms import DROP, half_pair, leg_line, short_w, weld
from drape_ease import even_front
from drape_net import Patch, ridge, stitches, turned, unit
from drape_swim import BIND, MARKS
from drape_tops import close, pick

LOW = 0.087  # metres under the crotch that the leg reaches between the legs
LEG = np.array([[0, 0], [30, 0.002], [46, 0.014], [62, 0.050], [78, 0.090], [94, 0.106], [110, 0.092], [126, 0.052], [142, 0.014], [158, 0.002], [180, 0]])  # degrees round her from the front, metres over LOW
MARGIN = 0.012  # metres of cloth below the lowest undrawn place
K, L = 34, 9  # rows from the waist's binding to the seam, and on to the leg's


def edge(D, th, low=LOW, leg=LEG):
    """The height of the leg line at the angles `th` (0 in front .. pi behind): `leg`, lowered where the body begins to be undrawn."""
    q = D.v[~D.drawn & (D.arm < 0.25) & (D.v[:, 1] < 1.1)]
    at = np.abs(np.arctan2(q[:, 0], q[:, 2] - D.middle(q[:, 1])))
    a = np.linspace(0, np.pi, 37)
    rim = np.array([min(q[np.abs(at - x) < 0.16][:, 1], default=9.0) for x in a]) - MARGIN
    y = np.minimum(D.crotch - low + PchipInterpolator(np.radians(leg[:, 0]), leg[:, 1])(a), rim)
    return PchipInterpolator(a, ndimage.gaussian_filter1d(y, 1.0, mode="nearest"))(th)


def rows_of(q, top, low, share=0.0):
    """One column again: MARKS at its upper end, K rows to the seam at `share` of it, L more and MARKS at its lower end
    (`top` None: it begins at the seam)."""
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    end = np.interp(-low, -q[:, 1], run)
    m = np.array(MARKS)
    if top is None:
        at = np.r_[np.linspace(0, end - m[-1], L + 1), end - m[-2::-1]]
    else:
        a = np.interp(-top, -q[:, 1], run)
        seam = a + (end - a) * share
        at = np.r_[a + m, np.linspace(a + m[-1], seam, K + 1)[1:], np.linspace(seam, end - m[-1], L + 1)[1:], end - m[-2::-1]]
    return CubicSpline(run, q, axis=0)(at)


def brief(D, top=None, level=0.0034, outer=145, inner=41, low=LOW, leg=LEG, name="brief", sew=None, room=0.0):
    """Also any other pair of close shorts: `low` metres under the crotch, `leg` its leg line, `sew` its seams, `room` metres
    it stands wider at the hem. -> four patches (left and right half from the middle in front round to the middle behind, each with the inside of its
    leg), and the row of the seam between the legs."""
    top, seam, foot_ = top or D.waist - 0.050, D.crotch - DROP, D.crotch - low
    ys = np.unique(np.r_[np.linspace(top + 0.010, seam, 95), np.linspace(seam, foot_ - 0.004, 16 + int(200 * (low - LOW)))])[::-1]
    at = len(MARKS) + K - 1
    skin, got = close(D), []
    for sign in (1, -1):
        out, inn = half_pair(D, sign, ys, seam, level, outer, inner, room)
        r = int(np.argmin(np.abs(ys - (D.crotch + 0.01))))
        th = np.abs(np.arctan2(out[r, :, 0], out[r, :, 2] - D.middle(ys[r])))
        th[0], th[-1] = 0, np.pi
        foot, head = edge(D, th, low, leg), top - 0.010 * np.exp(-(th / 0.8) ** 2) + 0.004 * ease(1.2, 2.6, th)
        head = ndimage.gaussian_filter1d(head, 5, mode="mirror")  # it comes to no point in front
        part = []
        for j in (0, outer - 1):  # which share of the way the seam lies at, in front and behind
            run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(out[:, j], axis=0), axis=1))])
            a, s, e = np.interp([-head[j], -seam, -foot[j]], -ys, run)
            part.append((s - a) / (e - a))
        part = part[0] + (part[1] - part[0]) * ease(0.25, 0.75, np.linspace(0, 1, outer))
        o = np.stack([rows_of(out[:, j], head[j], foot[j], part[j]) for j in range(outer)], 1)
        i = np.stack([rows_of(inn[:, j], None, foot_) for j in range(inner)], 1)
        s = np.concatenate([np.zeros((1, outer)), np.cumsum(np.linalg.norm(np.diff(o, axis=0), axis=2), 0)])
        o += (skin.onto(o, 0.0026, 3) - o) * ease(0.045, 0.0, s)[..., None]  # the waist lies on her
        o[:at + 1, [0, -1], 0] = 0
        got += pieces(D, o, i, sign, at, seam, foot_, name, sew or sewing)
    return weld(got, at + 3), at + 3


def pieces(D, o, i, sign, at, seam, low, title, sew):
    fine, M, R = [], len(MARKS), len(o)
    rows = np.unique(np.r_[0, 2, 3, M, 3 + pick(np.arange(R), np.linspace(M + 1, at - 3, 11 if title == "brief" else 8)), 3 + at, 6 + at, 9 + at, 3 + R - M, 5 + R - M, R + 2, R + 3, R + 5])
    for name, p, r_, cols in (("out", o, rows, 49 if title == "brief" else 33), ("in", i, rows[rows >= 3 + at] - 3 - at, 15 if title == "brief" else 11)):
        head = 3 if name == "out" else 0
        n = Patch("x", p, None, [0], [0]).n
        mid = np.array([0, 1, 0]) * p.mean((0, 1)) if head else leg_line(D, low, "L" if sign > 0 else "R")
        flip = bool((n * (p - mid) * [1, 0, 1]).sum(-1).mean() < 0)
        whole = turned(p, -n if flip else n, 0.0018, 0.008, True, head > 0)
        sv = np.concatenate([[0], np.cumsum(np.median(np.linalg.norm(np.diff(whole, axis=0), axis=2), 1))])
        su = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[len(p) // 3], axis=0), axis=1))])
        q = Patch(f"{title}_{name}{sign}", whole, short_w(D, whole, seam), r_, pick(np.arange(p.shape[1]), np.linspace(0, p.shape[1] - 1, cols)), flip=flip, su=su, sv=sv,
                  **sew(sv[head], sv[head + len(p) - 1], su[-1] / 2, head > 0))
        q.turn, q.seams, q.even_seam = (head, 3, 0.0018, 0.008), [0, -1], 0.05
        fine.append(q)
    return fine


def sewing(t0, t1, side, outside):
    """The white binding at waist and leg with its stitches, and the seam at the side of the hip."""
    waist = (lambda t: t - t0) if outside else (lambda t: 9.0 + 0 * t)
    leg = lambda t: t1 - t - 0.0045  # at the leg it is that much wider: from the side it draws the slant of the cut
    by = (lambda s: np.abs(s - side)) if outside else (lambda s: 9.0 + 0 * s)

    def detail(s, t):
        bound = lambda x: 0.0005 * ease(BIND + 0.0006, BIND - 0.0010, x) + 0.00022 * stitches(s, x, BIND - 0.0016) - 0.0003 * ridge(x, BIND + 0.0008, 0.0007)
        d, e, b = waist(t), leg(t), by(s)
        return bound(d) + bound(e) + 0.0004 * np.exp(-(b / 0.0018) ** 2) * np.where(b < 0.0005, -0.6, 1) * (d > BIND) * (e > BIND)

    def ink(s, t):
        d, e = waist(t), leg(t)
        return 0.35 * (ridge(d, BIND + 0.0008, 0.0006) + ridge(e, BIND + 0.0008, 0.0006)) + 0.55 * ridge(by(s), 0, 0.0006) + 0.2 * (stitches(s, d, BIND - 0.0016) + stitches(s, e, BIND - 0.0016))
    return {"detail": detail, "ink": ink, "second": lambda s, t: np.maximum(ease(BIND + 0.0004, BIND - 0.0004, waist(t)), ease(BIND + 0.0004, BIND - 0.0004, leg(t)))}


def shaped(D, got, at, poses, shapes, level=0.0034, **how):
    """The shapes for seat and stride; along the seams the halves share their normals in each of them, or a line would be seen."""
    even_front(D, got, poses, D.crotch - DROP, level, shapes, between=True, **how)
    return joined(got, at, shapes)


def joined(got, at, shapes):
    """Along the seams the pieces share their normals in each of `shapes`."""
    for q in got:
        q.shape_n = {n: q.normals(p) for n, p in q.shapes.items()}
    a, ai, b, bi = got
    for n in shapes:
        def join(*ends):
            m = unit(sum(q.shape_n[n][k] for q, k in ends))
            for q, k in ends:
                q.shape_n[n][k] = m
        for c in (0, -1):
            join((a, (slice(0, at + 1), c)), (b, (slice(0, at + 1), c)))
        for o, i in ((a, ai), (b, bi)):
            for c, d in ((0, -1), (-1, 0)):
                join((o, (slice(at + 1, None), c)), (i, (slice(1, None), d)))
        join((ai, (0, slice(1, -1))), (bi, (0, slice(1, -1))))
    return got
