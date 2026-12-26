"""The halter top of the draped swimwear and gym wear (W28): lined cups in one broad shape over the whole chest, an under-band,
wide straps tied behind the neck. Its front is drape_tops.shell's one rounded curve, checked by drape_check.outline."""
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree
from scipy.interpolate import PchipInterpolator, splev, splprep

import drape_bows as bows
from drape_body import ease
from drape_bows import facing, few
from drape_net import Patch, noise, print_map, ridge, stitches, turned, unit
from drape_swim import BIND
from drape_tops import chest_w, pick, shell

OUT = 0.0045  # metres


SCOOP = [-0.016, -0.010, 0.016, 0.026, 0.012]  # the neckline over the top of what is never drawn, at NECK degrees from the middle
SQUARE = [0.022, 0.022, 0.023, 0.026, 0.014]
NECK = [0, 13, 27, 37, 60]


def clear_of(D, p, n, least=0.0040):
    """The ring of cloth `p` let out, softly, wherever her skin comes nearer to it than `least` or stands before it: the fold in front
    of her armpit does, which no even shape follows."""
    skin = D.v[D.drawn & (D.arm < 0.5) & (D.v[:, 1] > p[..., 1].min()) & (D.v[:, 1] < p[..., 1].max())]
    skin = np.concatenate([skin, *(skin + d for d in np.random.default_rng(1).normal(0, 0.002, (3, 3)) * [1, 1, 0])])
    p = p.copy()
    for _ in range(3):
        far, k = cKDTree(p.reshape(-1, 3)).query(skin)
        way = ((skin - p.reshape(-1, 3)[k]) * n.reshape(-1, 3)[k]).sum(1)
        lack = np.zeros(p[..., 0].size)
        on = far ** 2 - way ** 2 < 0.0045 ** 2
        np.maximum.at(lack, k[on], np.clip(way[on] + least, 0, 0.015))
        lack = ndimage.maximum_filter(lack.reshape(p.shape[:2]), (5, 7), mode=("nearest", "wrap"))
        p = p + n * ndimage.gaussian_filter(lack, (2.5, 3.5), mode=("nearest", "wrap"))[..., None]
    return p


def halter(D, cols=361, coarse=60, neck=SCOOP):
    """The top: lined cups in one broad shape over the whole chest, an under-band, a band behind, white binding."""
    th = np.linspace(-np.pi, np.pi, cols)
    lo_, hi_ = D.blank["chest"]
    way = PchipInterpolator(np.radians([*NECK, 80, 100, 112, 128, 146, 180]), [*(hi_ + k for k in neck), hi_ - 0.014, hi_ - 0.034, hi_ - 0.052, lo_ + 0.066, lo_ + 0.036, lo_ + 0.032])
    line = way(np.abs(th))
    line[:-1] = ndimage.gaussian_filter1d(line[:-1], 5, mode="wrap")
    line[-1] = line[0]
    foot = min(lo_ - 0.016, D.waist + 0.028)
    p, s, tall = shell(D, th, lambda q: np.interp(q, th, line), lambda q: np.full(len(q), foot), 0.0040, marks=(0.0035, BIND, 0.0115), foot=0.026, up=0.030)
    n = Patch("x", p, None, [0], [0], True).n  # the shell is flatter than she is at the sides of the breast: there it is let out a little, still inside her own shape
    p = p + n * (OUT * np.exp(-((np.abs(th) - 0.72) / 0.40) ** 2)[None] * np.exp(-((p[..., 1] - D.bust - 0.022) / 0.045) ** 2))[..., None]
    n = Patch("x", p, None, [0], [0], True).n
    p = clear_of(D, p, n)
    n = Patch("x", p, None, [0], [0], True).n
    whole = turned(p, n, 0.0030, 0.006, True, True)
    R = len(s)
    wanted = np.concatenate([[0, 0.0035, 0.0115], np.linspace(0.026, tall - 0.045, 9), [tall - 0.030, tall - 0.026, tall - 0.012, tall]])
    r_ = np.r_[0, 2, 3 + pick(s, wanted), R + 3, R + 5]
    x = np.linspace(-1, 1, coarse + 1)
    c_ = np.unique(np.r_[0, cols - 1, cols // 2, pick(th, np.sign(x) * np.pi * np.abs(x) ** 1.25)])
    su = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[R // 2], axis=0), axis=1))])
    sv = np.concatenate([[0], np.cumsum(np.median(np.linalg.norm(np.diff(whole, axis=0), axis=2), 1))])
    t0, t1 = sv[3], sv[3 + R - 1]
    side_ = lambda a: np.abs(np.abs(np.interp(a, su, th)) - 1.62) * 0.135

    def second(a, t):
        return np.maximum(ease(BIND + 0.0004, BIND - 0.0004, t - t0), ease(0.0052, 0.0044, t1 - t))

    def detail(a, t):
        d, e = t - t0, t1 - t
        out = 0.0005 * ease(BIND + 0.0006, BIND - 0.0010, d) + 0.00022 * stitches(a, d, BIND - 0.0016) - 0.0003 * ridge(d, BIND + 0.0008, 0.0007)
        out = out + 0.0006 * ease(0.0262, 0.0246, e) + 0.00024 * stitches(a, e, 0.0225) - 0.0004 * ridge(e, 0.0268, 0.0008) + 0.0004 * ease(0.0056, 0.0042, e)
        return out + 0.0004 * np.exp(-(side_(a) / 0.0018) ** 2) * np.where(side_(a) < 0.0005, -0.6, 1) * (d > BIND) + 0.00010 * noise(a, t, 0.05, 4)

    def ink(a, t):
        d, e = t - t0, t1 - t
        return 0.35 * ridge(d, BIND + 0.0008, 0.0006) + 0.45 * ridge(e, 0.0268, 0.0007) + 0.5 * ridge(side_(a), 0, 0.0006) + 0.2 * (stitches(a, d, BIND - 0.0016) + stitches(a, e, 0.0225))
    q = Patch("halter", whole, chest_w(D, whole), r_, c_, True, detail, second, ink, su=su, sv=sv)
    q.plain, q.fold = p, (3, 3)
    q.print_at = print_map(whole, cols // 2, (0, cols - 1), len(whole) - 4)
    return q, th, p, n


def strap(D, name, line, wide, level=0.0026, cols=9, across=17, w_of=None, soft=3):
    """A flat strap along `line` (points, metres), laid on her: `wide` metres by the way along it, `soft`: how far its bends are evened."""
    k = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))])
    pts = np.stack(splev(np.linspace(0, 1, 121), splprep(line.T, s=0, k=3, u=k / k[-1])[0]), 1)
    f = D.closed(0.05, 10)
    for _ in range(3):
        pts = ndimage.gaussian_filter1d(f.onto(pts, level, 3), soft, axis=0, mode="nearest")
    along, n = unit(np.gradient(pts, axis=0)), f.normal(pts)
    side = unit(ndimage.gaussian_filter1d(unit(np.cross(along, n)), 5, axis=0, mode="nearest"))
    b = np.linspace(-1, 1, across)
    half = np.interp(np.linspace(0, 1, 121), np.linspace(0, 1, len(wide)), wide) / 2
    p = pts[None] + side[None] * (b[:, None] * half[None])[..., None]
    p = p + (f.onto(p, level, 3) - p) * 0.85
    n2 = unit(ndimage.gaussian_filter(f.normal(p), (2, 3, 0)))
    p = p - n2 * (0.0010 * np.abs(b) ** 6)[:, None, None]
    W = float(np.median(half) * 2)
    edge = lambda t: np.minimum(t, W - t)
    return facing(name, p, w_of(D, p) if w_of else D.skin(p, 40).reshape(across, 121, -1), few(across, 5), few(121, cols), n2,
                  detail=lambda s, t: 0.0004 * ease(0.0052, 0.0040, edge(t)) + 0.0002 * stitches(s, edge(t), 0.0036), second=lambda s, t: ease(0.0050, 0.0043, edge(t)), ink=lambda s, t: 0.3 * ridge(edge(t), 0.0054, 0.0005))


def shoulder_straps(D, p, wide=(0.044, 0.038, 0.036, 0.036, 0.038, 0.044)):
    """Two broad straps from a top's front edge over the shoulders to its edge behind; `p` the top, unturned."""
    th, parts = np.arctan2(p[0, :, 0], p[0, :, 2] - D.middle(p[0, :, 1])), []
    trunk = D.arm < 0.3
    for sign in (1, -1):
        front, back = (p[4, int(np.argmin(np.abs(p[4, :, 0] - sign * x) + 9 * (np.cos(th) * s < 0)))] for x, s in ((0.088, 1), (0.080, -1)))
        near = lambda x, y, s: float((D.v[trunk & (np.abs(D.v[:, 0] - sign * x) < 0.012) & (np.abs(D.v[:, 1] - y) < 0.012)][:, 2] * s).max() * s)
        over = trunk & (np.abs(D.v[:, 0] - sign * 0.092) < 0.010)
        high = D.v[over][np.argmax(D.v[over][:, 1])]
        c = int(np.argmin(np.linalg.norm(p[4] - back, axis=1)))
        under = p[int(np.argmin(np.abs(p[:, c, 1] - (back[1] - 0.024)))), c]  # behind, the edge falls away to the middle: the strap goes on down inside the band
        way = [front]
        for k in (0.35, 0.70):
            y = front[1] + (high[1] - front[1]) * k
            way.append([sign * 0.090, y, near(0.090, y, 1)])
        way.append(high)
        for k in (0.70, 0.35):
            y = back[1] + (high[1] - back[1]) * k
            way.append([sign * 0.086, y, near(0.086, y, -1)])
        def goes(D, p):  # with the top where it is sewn on, over the shoulder as her skin does
            edge = np.where(p[..., 2] > high[2], front[1], back[1])
            k = ease(edge - 0.012, edge + 0.022, p[..., 1])[..., None]
            return chest_w(D, p) * (1 - k) + D.skin(p, 24).reshape(*p.shape[:2], -1) * k
        s = strap(D, f"strap{sign}", np.array([*way, back, under]), wide, level=0.0032, cols=17, w_of=goes)
        s.ahead = -0.2
        parts.append(s)
    return parts


def shoulder_top(D, neck):
    """The swim top for whoever has not her neck: the same lined cups on two broad straps over the shoulders."""
    cups, _, p, _ = halter(D, neck=neck)
    return [cups] + shoulder_straps(D, p)


def halter_top(D, band=0.030):
    """-> patches: the cups, two straps over the shoulders to the nape, the bow they are tied in, a small white bow in front."""
    cups, th, p, n = halter(D)
    parts = [cups]
    j = pick(th, [np.radians(35)])[0]
    i = 8
    base = p[i, j]
    nape = D.v[(np.abs(D.v[:, 0]) < 0.012) & (D.arm < 0.1) & (D.v[:, 1] > 1.44) & (D.v[:, 1] < 1.50)]
    back = float(nape[:, 2].min())
    front = lambda x, y: float(D.v[(np.abs(D.v[:, 0] - x) < 0.012) & (np.abs(D.v[:, 1] - y) < 0.010)][:, 2].max())
    way = np.array([base, [0.068, 1.425, front(0.068, 1.425)], [0.060, 1.455, front(0.060, 1.455)], [0.058, 1.478, 0.5 * (front(0.058, 1.47) + back) - 0.012], [0.036, 1.488, back + 0.012], [0.0, 1.490, back]])

    def goes(D, p):  # with the cups where it is sewn on, over her collarbone as her skin does
        k = ease(base[1] + 0.004, base[1] + 0.045, p[..., 1])[..., None]
        return chest_w(D, p) * (1 - k) + D.skin(p, 40).reshape(*p.shape[:2], -1) * k
    for sign in (1, -1):
        s = strap(D, f"strap{sign}", way * [sign, 1, 1], [band * 1.15, band, band * 0.86, band * 0.72, band * 0.62], level=0.0032, cols=27, soft=7, w_of=goes)
        under = ease(base[1] + 0.026, base[1] + 0.008, s.p[..., 1])[..., None]  # sewn on behind the cups' edge
        s.p = s.p - n[i, j] * [sign, 1, 1] * 0.0022 * under
        s.ahead = -0.2
        parts.append(s)
    at = np.array([0, 1.490, back - 0.004])
    w = D.skin(at[None], 40)[0]
    skin = D.v[(D.arm < 0.3) & (D.v[:, 1] > 1.30) & (D.v[:, 2] < at[2] + 0.06)]
    d = skin - at

    def over(x, y):  # its tails lie on her neck and back
        x, y = np.broadcast_arrays(x, y)
        far = np.hypot(-x.ravel()[:, None] - d[None, :, 0], y.ravel()[:, None] - d[None, :, 1])
        z = np.where(far < 0.016, -d[None, :, 2], -9).max(1).reshape(x.shape)
        return ndimage.gaussian_filter(np.maximum(z + 0.006, 0), 1.5, mode="nearest")
    tied = bows.bow("nbow", at, np.array([0, 0.1, -1.0]), w, 0.036, 0.022, 0.085, over, droop=0.30, seed=5, light=0.8)
    for b in tied:
        if "tail" in b.name:  # they lie on her back and go with the skin there: bound to the knot they sank in when she bent her neck
            k = ease(0.004, 0.024, at[1] - b.p[..., 1])[..., None]
            b.w = b.w * (1 - k) + D.skin(b.p.reshape(-1, 3), 40).reshape(*b.p.shape[:2], -1) * k
    q = cups.p.shape[1] // 2
    small = bows.bow("fbow", p[3, q] + n[3, q] * 0.001, n[3, q], cups.w[len(cups.w) // 6, q], 0.024, 0.016, 0.026, None, droop=0.10, seed=3, light=1.2)
    for b in small:
        b.second, b.ahead = (lambda s, t: np.ones(np.broadcast(s, t).shape)), 0.3
    return parts + tied + small
