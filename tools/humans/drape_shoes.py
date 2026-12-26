"""Trainers and ribbed ankle socks of the draped wardrobe (W28), built round her own left foot and mirrored for the right.
The upper runs from the outline of the foot up to the opening: a round toe box, a padded collar, an eyestay. Its panels
(toe cap, heel counter, eyestay, side stripe) are heights drawn in the sheet, each with its cut edge and two seams."""
import numpy as np
from scipy import ndimage
from scipy.interpolate import PchipInterpolator
from scipy.spatial import cKDTree

from drape_body import ease
from drape_bows import facing, few
from drape_net import Patch, noise, ridge, stitches, unit
from drape_tops import pick

UP = np.array([0, 1.0, 0])


class Foot:
    def __init__(self, D):
        self.D = D
        k = (D.v[:, 0] > 0) & (D.v[:, 1] < 0.17) & (D.arm < 0.02)
        self.v, self.n = D.v[k], D.n[k]
        f = (D.joints["Toe.L"] - D.joints["Foot.L"]) * [1, 0, 1]
        self.f = f / np.linalg.norm(f)
        self.x = np.cross(UP, self.f)  # to the outside of the left foot
        sole = self.v[self.v[:, 1] < 0.05]
        a = sole @ self.f
        self.a0, self.long = a.min(), np.ptp(a)
        self.size = self.long / 0.223
        run, over = a - self.a0, sole @ self.x
        s = np.linspace(0.02, self.long - 0.012, 14)
        near = [over[np.abs(run - q) < 0.010] for q in s]
        lo, hi = (ndimage.gaussian_filter1d(np.array([g(q) for q in near]), 1.4) for g in (np.min, np.max))
        self.mid, self.half = PchipInterpolator(s, (lo + hi) / 2, extrapolate=False), PchipInterpolator(s, (hi - lo) / 2, extrapolate=False)
        self.ends = s[0], s[-1]
        self.tree = cKDTree(self.v)

    def at(self, a, b, y):
        a, b, y = np.broadcast_arrays(a, b, y)
        return (a + self.a0)[..., None] * self.f + b[..., None] * self.x + y[..., None] * UP

    def outline(self, t, grow=0.004):
        """The sole's outline at t (0 heel, 1 toe), as a, half width and middle."""
        first, last = -0.007 * self.size, self.long + 0.013 * self.size
        a = first + (last - first) * (1 - np.cos(np.pi * t)) / 2
        q = np.clip(a, *self.ends)
        half = ndimage.gaussian_filter1d(self.half(q), 6, mode="wrap") + grow if np.ndim(a) else self.half(q) + grow
        toe, heel = last - 0.074 * self.size, first + 0.046 * self.size
        cap = np.where(a > toe, np.maximum(1 - (np.clip((a - toe) / (last - toe), 0, 1)) ** 2.3, 0) ** (1 / 2.5), 1.0) * np.where(a < heel, np.maximum(1 - (np.clip((heel - a) / (heel - first), 0, 1)) ** 2.3, 0) ** (1 / 2.2), 1.0)
        half = np.maximum(half, 0.034 * self.size) if np.ndim(half) else half
        return a, half * cap, self.mid(q)


def around(cols):
    """A closed way round the foot from the heel by the outside to the toe and back by the inside: t 0..1..0 and side."""
    k = np.linspace(0, 2, cols)
    return np.where(k <= 1, k, 2 - k), np.where(k <= 1, 1.0, -1.0)


def raster(q, height, ink=None, second=None):
    """Pictures over the net (rows, cols, finer) as functions of metres along it."""
    def of(x):
        r, c = x.shape
        def f(s, t):
            ci, ri = np.interp(s, q[0], np.linspace(0, c - 1, len(q[0]))), np.interp(t, q[1], np.linspace(0, r - 1, len(q[1])))
            return ndimage.map_coordinates(x, np.stack(np.broadcast_arrays(ri, ci)), order=1, mode="nearest")
        return f
    return [None if x is None else of(x) for x in (height, ink, second)]


def metres(p):
    su = np.concatenate([[0], np.cumsum(np.maximum(np.median(np.linalg.norm(np.diff(p, axis=1), axis=2), 0), 1e-5))])
    sv = np.concatenate([[0], np.cumsum(np.maximum(np.median(np.linalg.norm(np.diff(p, axis=0), axis=2), 1), 1e-5))])
    return su, sv


def finer(x, k):
    return ndimage.zoom(x, (((x.shape[0] - 1) * k + 1) / x.shape[0], ((x.shape[1] - 1) * k + 1) / x.shape[1]) + (1,) * (x.ndim - 2), order=1, grid_mode=False)


def panels(masks, cell, along):
    """Raised pieces of leather. masks: [(mask, metres high)]; -> height, ink. `cell`: metres of a picture point."""
    height, ink = np.zeros(masks[0][0].shape), np.zeros(masks[0][0].shape)
    for mask, high in masks:
        d = (ndimage.distance_transform_edt(mask) - ndimage.distance_transform_edt(~mask)) * cell
        height = height + high * ease(-0.0004, 0.0007, d)
        for at in (0.0022, 0.0046):
            height = height - 0.00022 * ridge(d, at, 0.0007) + 0.00030 * stitches(along, d, at, 0.0027, 0.0009, 0.0005)
        ink = np.maximum(ink, np.maximum(1.00 * ridge(d, -0.0005, 0.0007), 0.32 * stitches(along, d, 0.0022, 0.0027, 0.0009, 0.0005)))
    return height, ink


SOLE_TOP = PchipInterpolator([0, 0.10, 0.30, 0.6, 0.82, 0.95, 1], [0.0385, 0.0385, 0.036, 0.0305, 0.0300, 0.0330, 0.0332])
SOLE_LOW = PchipInterpolator([0, 0.06, 0.2, 0.3, 0.66, 0.84, 0.96, 1], [0.0030, 0.0026, 0.0, 0.0, 0.0, 0.0036, 0.0062, 0.0064])
OPEN = np.array([  # t, along, half width, height: the edge of the opening on a foot 22.3 cm long
    [0.00, -0.0020, 0.0000, 0.1010], [0.07, 0.0030, 0.0165, 0.0990], [0.15, 0.0150, 0.0290, 0.0920], [0.27, 0.0420, 0.0365, 0.0840], [0.40, 0.0720, 0.0320, 0.0920],
    [0.50, 0.0900, 0.0240, 0.1000], [0.60, 0.1060, 0.0185, 0.0930], [0.74, 0.1290, 0.0145, 0.0815], [0.88, 0.1500, 0.0105, 0.0725], [1.00, 0.1590, 0.0000, 0.0690]])


def trainer(F, D, sock_):
    cols, rows, z = 289, 49, F.size
    t, side = around(cols)

    def of(p):  # the sole and the toes are the foot's; collar, tongue and upper laces give way to the shin
        q = p.reshape(-1, 3)
        a, y = (q @ F.f - F.a0) / z, q[:, 1] / z
        shin = ease(0.074, 0.118, y) * (0.30 + 0.45 * ease(0.03, 0.075, a)) * ease(0.150, 0.115, a)
        return D.mix({"Foot.L": 1 - shin, "LowerLeg.L": shin}).reshape(*p.shape[:2], -1)
    a, half, mid = F.outline(t)
    out = unit(np.gradient(F.at(a, mid + side * half, 0), axis=0))
    out = unit(np.cross(UP, out))
    if (out * (F.at(a, mid + side * half, 0) - F.at(F.long / 2, float(F.mid(F.long / 2)), 0))).sum(1).mean() < 0:
        out = -out
    out = unit(ndimage.gaussian_filter1d(out[:-1], 2, axis=0, mode="wrap")[np.r_[0:cols - 1, 0]])
    top, low = SOLE_TOP(t) * z, SOLE_LOW(t) * z
    O = F.at(a, mid + side * half, top - 0.004)
    q = [PchipInterpolator(OPEN[:, 0], OPEN[:, k])(t) * z for k in (1, 2, 3)]
    leg = float(((F.v[(F.v[:, 1] > 0.09) & (F.v[:, 1] < 0.12)] @ F.x).max() + (F.v[(F.v[:, 1] > 0.09) & (F.v[:, 1] < 0.12)] @ F.x).min()) / 2)
    mid_top = leg + (F.mid(np.clip(q[0], *F.ends)) - leg) * ease(0.045, 0.13, q[0])
    P = F.at(q[0], mid_top + side * q[1], q[2])
    tall = (P - O)[:, 1:2]
    toe = ease(0.55, 0.95, t)[:, None]
    C1 = O + out * (0.0045 - 0.0015 * toe) + UP * (tall * 0.62 + 0.006 * toe)
    C2 = P + (O - P) * [1, 0, 1] * (0.42 + 0.10 * toe) - UP * tall * (0.10 - 0.04 * toe)
    s = np.linspace(0, 1, rows)[::-1, None, None]  # from the opening down
    p = O * (1 - s) ** 3 + C1 * 3 * s * (1 - s) ** 2 + C2 * 3 * s ** 2 * (1 - s) + P * s ** 3
    n = Patch("x", p, None, [0], [0], True)
    way = 1 if (n.n * out).sum(-1).mean() > 0 else -1
    n = n.n * way
    # it holds the foot: room where the foot would touch it
    d, i = F.tree.query(p.reshape(-1, 3))
    lack = np.where(d < 0.030, 0.0030 - ((p.reshape(-1, 3) - F.v[i]) * F.n[i]).sum(1), 0).reshape(rows, cols)
    lack = ndimage.gaussian_filter(ndimage.maximum_filter(np.clip(lack, 0, 0.012), (7, 13), mode=("nearest", "wrap")), (3, 6), mode=("nearest", "wrap"))
    # the padded collar, two soft rolls; the leather creases a little over the toes
    down = np.concatenate([[0 * a], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    pad = ease(0.56, 0.42, t)[None]
    puff = pad * (0.0042 * np.exp(-((down - 0.008) / 0.0062) ** 2) + 0.0028 * np.exp(-((down - 0.022) / 0.0060) ** 2))
    flex = ease(0.60, 0.72, t) * ease(0.93, 0.80, t)
    crease = -0.0010 * flex * np.sin(down / 0.0095 * 2 * np.pi) * ease(0.012, 0.024, down) * ease(0.055, 0.035, down)
    p = p + n * (lack + puff + crease)[..., None]
    p[:, -1] = p[:, 0]
    n = Patch("x", p, None, [0], [0], True).n * way
    thick = (0.0024 + 0.0050 * pad[0])[:, None]
    lip = np.stack([p[0] - n[0] * thick - UP * 0.024 + out * 0.001, p[0] - n[0] * thick - UP * 0.004, p[0] - n[0] * thick * 0.75 + UP * thick * 0.28, p[0] - n[0] * thick * 0.35 + UP * thick * 0.36])
    whole = np.concatenate([lip, p])
    k = 6
    W, dn, tt = finer(whole, k), finer(np.concatenate([np.tile(-0.004, (4, cols)) * np.array([6, 2, 1.0, 0.5])[:, None], down]), k), finer(np.tile(t, (rows + 4, 1)), k)
    al, wide = (W @ F.f - F.a0) / z, finer(np.tile(side, (rows + 4, 1)), k)
    y, body = W[..., 1] / z, dn > 0
    cell = float(np.median(np.linalg.norm(np.diff(W, axis=1), axis=2)) + np.median(np.linalg.norm(np.diff(W, axis=0), axis=2))) / 2
    run = np.concatenate([np.zeros((W.shape[0], 1)), np.cumsum(np.linalg.norm(np.diff(W, axis=1), axis=2), 1)], 1)
    end = finer(np.concatenate([np.zeros((4, cols)), np.tile(down[-1], (rows, 1))]), k)
    up = end - dn  # metres over the sole
    cap = body & (al > 0.150) & (up < 0.017 + 0.010 * ease(0.16, 0.22, al))
    heel = body & (al < 0.052 - 0.30 * (y - 0.05)) & (dn > 0.028)
    stay = body & (dn < 0.0155 + 0.004 * ease(0.62, 0.55, tt)) & (tt > 0.47)
    band = body & (np.abs((al - 0.098) + 0.62 * (y - 0.045)) < 0.0105) & (tt > 0.3) & (dn > 0.013)
    band2 = body & (np.abs((al - 0.072) + 0.62 * (y - 0.045)) < 0.0045) & (tt > 0.25) & (dn > 0.027)
    mud = body & (up < 0.0125) & (al > 0.045) & (al < 0.155)
    height, ink = panels([(band, 0.0013), (band2, 0.0012), (mud, 0.0012), (cap, 0.0014), (heel, 0.0014), (stay, 0.0014)], cell, run + dn)
    over = (tt > 0.80) & (up > 0.034) & (dn > 0.021)  # little holes in the toe box
    hole = np.hypot(np.mod(run + 0.5 * 0.0062 * (np.floor(dn / 0.0054) % 2), 0.0062) - 0.0031, np.mod(dn, 0.0054) - 0.0027)
    height -= 0.0005 * over * ease(0.0012, 0.0006, hole)
    ink = np.maximum(ink, 0.7 * over * ease(0.0012, 0.0007, hole))
    seam = pad_line = np.abs(dn - 0.0150) * (tt < 0.47) + 1 * (tt >= 0.47)
    height -= 0.0007 * np.exp(-(pad_line / 0.0010) ** 2) * body
        # eyelets
    spots = []
    for e in np.linspace(0.555, 0.875, 6):
        for sgn in (1, -1):
            c = int(np.argmin(np.abs(t - e) + 9 * (side != sgn)))
            r = int(np.argmin(np.abs(down[:, c] - 0.0075)))
            spots.append((e, sgn, p[r, c], n[r, c]))
            far = np.linalg.norm(W - p[r, c], axis=2) * body + (~body)
            height += 0.0008 * np.exp(-((far - 0.0027) / 0.0007) ** 2) - 0.0014 * ease(0.0021, 0.0014, far)
            ink = np.maximum(np.where(far < 0.0032, 0, ink), 0.95 * ease(0.0022, 0.0015, far))
    second = np.maximum(ease(0.0002, -0.0012, dn) * (tt < 0.5), 0.0)  # the lining
    second = np.maximum(second, np.maximum(1.0 * band2, 0.0) * 1.0)
    su, sv = metres(whole)
    det, ik, sec = raster((su, sv), height, ink, second)
    c_ = np.unique(np.r_[pick(np.linspace(0, 2, cols), np.linspace(0, 2, 43)), 0, cols - 1])
    r_ = np.unique(np.r_[0, 1, 2, 3, 4, 4 + pick(np.median(down, 1), [0.007, 0.0145, 0.022]), 4 + few(rows, 9)[4:], rows + 3])
    parts = [Patch("tr_upper", whole, of(whole), r_, c_, True, det, sec, ik, flip=way < 0, su=su, sv=sv, dense=1.0)]
    parts += [sole(F, t, side, a, mid, half, out, top, low, of), *tongue(F, P, t, side, spots, of, sock_)]
    return parts


def sole(F, t, side, a, mid, half, out, top, low, of):
    z = F.size
    base = F.at(a, mid + side * half, 0)
    line = F.at(np.clip(a, 0.03 * z, F.long - 0.03 * z), mid, 0)
    tall = top - low
    prof = [(-0.0045, 1.0), (0.0020, 1.0), (0.0052, 0.975), (0.0072, 0.90), (0.0078, 0.72), (0.0070, 0.60), (0.0078, 0.52), (0.0100, 0.38), (0.0100, 0.16), (0.0084, 0.05), (0.0055, 0.0)]
    rows = [base + out * o * z + UP * (low + tall * y)[:, None] for o, y in prof]
    for k in (0.35, 0.92):
        rows.append(line + (base - line) * (1 - k) + UP * (low + 0.0015 * (k > 0.9))[:, None])
    p = np.array(rows)
    from scipy.interpolate import interp1d
    fine = np.array(sorted(set(np.linspace(0, 10, 41)) | {11, 12}))
    keep = p[:, [0]]
    p = interp1d(np.arange(13), p, axis=0)(fine)
    p[:, -1] = p[:, 0]
    su, sv = metres(p)
    k = 6
    W = finer(p, k)
    line_ = finer(np.tile(np.interp(fine, range(13), np.r_[[y for _, y in prof], -0.1, -0.2])[:, None], (1, p.shape[1])), k)
    run = finer(np.tile(su, (len(p), 1)), k)
    y = line_
    cut = np.abs(np.mod(run, 0.0090) - 0.0045)
    h = -0.0011 * ridge(y, 0.60, 0.028) - 0.0008 * ridge(y, 0.44, 0.022)
    h = h - 0.0016 * ease(0.0013, 0.0007, cut) * ease(0.0, 0.03, y) * ease(0.36, 0.32, y)  # blocks of the tread
    h = h + 0.0004 * np.sin(run * 2 * np.pi / 0.0026) * ease(0.64, 0.68, y) * ease(0.86, 0.82, y) * (np.sin(run * 2 * np.pi / 0.12) > 0.2)
    h = h + 0.0004 * stitches(run, y * 0.035, 0.935 * 0.035, 0.0040, 0.0013, 0.0007)
    under = y < 0.0
    h = h - 0.0012 * under * ease(0.0016, 0.0009, np.abs(np.mod(W @ F.f + 0.004 * np.sin((W @ F.x) * 400), 0.0085) - 0.00425))
    ink = np.maximum.reduce([0.45 * ridge(y, 0.60, 0.018), 0.55 * ridge(y, 1.0, 0.012), 0.5 * ease(0.0012, 0.0006, cut) * ease(0.0, 0.03, y) * ease(0.36, 0.32, y), 0.35 * ridge(y, 0.44, 0.014)])
    sec = ease(0.42, 0.38, y) * 0.55
    det, ik, sc = raster((su, sv), h, ink, sec)
    c_ = np.unique(np.r_[pick(np.linspace(0, 2, len(t)), np.linspace(0, 2, 43)), 0, len(t) - 1])
    way = 1 if (Patch("x", p, None, [0], [0], True).n[16] * out).sum(-1).mean() > 0 else -1
    return Patch("tr_sole", p, of(p), pick(fine, [0, 1, 2.5, 4, 5, 7, 8, 9.4, 10, 12]), c_, True, det, sc, ik, flip=way < 0, su=su, sv=sv)


def tape(name, way, up, wide, thick, of, cols=9, **more):
    """A flat lace along the points `way`, its upper side along `up`."""
    t = unit(np.gradient(way, axis=0))
    across = unit(np.cross(up, t))
    up = np.cross(t, across)
    v = np.linspace(-1, 1, 9)[:, None, None]
    p = way[None] + across[None] * v * wide / 2 + up[None] * thick * (np.sqrt(np.maximum(1 - np.abs(v) ** 3, 0)) - 0.4)
    return facing(name, p, of(p), [0, 2, 6, 8], few(len(way), cols), up, detail=lambda s, t: 0.00022 * np.sin((s + t) * 2 * np.pi / 0.0021) * np.sin((s - t) * 2 * np.pi / 0.0021), **more)


def tongue(F, P, t, side, spots, of, sock_):
    z = F.size
    a = np.linspace(0.160, 0.074, 33) * z
    y = np.interp(a / z, [0.074, 0.084, 0.092, 0.106, 0.129, 0.150, 0.160], np.array([0.126, 0.113, 0.1015, 0.0905, 0.0795, 0.0705, 0.0665])) * z
    y = ndimage.gaussian_filter1d(y, 1.5, mode="nearest")
    half = np.interp(a / z, [0.074, 0.085, 0.10, 0.13, 0.160], [0.0255, 0.0275, 0.0250, 0.0200, 0.0130]) * z
    mid = np.array([float(F.mid(np.clip(q, *F.ends))) for q in a])
    leg = float((F.v[(F.v[:, 1] > 0.09) & (F.v[:, 1] < 0.12)] @ F.x).mean())
    mid = leg + (mid - leg) * ease(0.045, 0.13, a)
    v = np.linspace(-1, 1, 25)
    A, V = np.meshgrid(a, v, indexing="ij")
    line = F.at(a, mid, y)
    along = unit(np.gradient(line, axis=0))
    out = unit(np.cross(along, F.x))
    out = out * np.sign(out[:, 1:2])
    end = np.linspace(0, 1, 33)
    soft = 0.0030 * np.exp(-((end - 0.90) / 0.07) ** 2)
    p = line[:, None] + F.x * (V * half[:, None])[..., None] + out[:, None] * (-0.0090 * V ** 2 * z + soft[:, None] * (1 - V ** 4) + 0.0005)[..., None]
    worn, wn = sock_.p[3:].reshape(-1, 3), sock_.n[3:].reshape(-1, 3)
    tree = cKDTree(worn)
    for _ in range(3):  # it lies round the sock, not in it
        d, i = tree.query(p.reshape(-1, 3))
        lack = np.clip(0.0030 - ((p.reshape(-1, 3) - worn[i]) * wn[i]).sum(1), 0, 0.03).reshape(p.shape[:2]) * ease(0.02, 0.20, end)[:, None]
        push = wn[i].reshape(p.shape) * ndimage.maximum_filter(lack, (3, 3))[..., None]
        p = ndimage.gaussian_filter(p + push, (1.2, 1.5, 0), mode="nearest")
    line = p[:, 12].copy()
    p = np.concatenate([p, [p[-1] + along[-1] * 0.0022 - out[-1] * 0.0022, p[-1] - out[-1] * 0.0045, p[-9] - out[-9] * 0.0045]])  # its back follows it
    got = [facing("tr_tongue", p, of(p), np.r_[few(33, 9), 33, 34, 35], few(25, 7), np.concatenate([out, out[[-1] * 3]])[:, None],
                  detail=lambda s, d: 0.0003 * noise(s, d, 0.008, 2) - 0.0008 * ridge(d, 0.082 * z, 0.001) + 0.0003 * stitches(s, d, 0.079 * z), ink=lambda s, d: 0.4 * ridge(d, 0.082 * z, 0.0007))]
    got[0].least = 0.72
    eye = {(round(e, 3), s): (q, n) for e, s, q, n in spots}
    es = sorted({k[0] for k in eye})
    mid_of = lambda q: line[np.argmin(np.linalg.norm(line - q, axis=1))], 
    ways = []
    for k in range(len(es) - 1):
        for s in (1, -1):
            ways.append((eye[es[k + 1], s], eye[es[k], -s], 0.0 if s > 0 else 0.0022))
    ways.append((eye[es[-1], 1], eye[es[-1], -1], 0.0))
    u = np.linspace(0, 1, 25)
    for k, ((p0, n0), (p1, n1), lift) in enumerate(ways):
        up = unit(n0[None] * (1 - u)[:, None] + n1[None] * u[:, None])
        flat = p0 + (p1 - p0) * u[:, None]
        near = np.array([np.argmin(np.linalg.norm(line - q, axis=1)) for q in flat])
        need = np.maximum(((line[near] - flat) * out[near]).sum(1), 0) + 0.0030
        rise = np.sin(np.pi * u) ** 0.55
        w = flat + out[near] * (np.maximum(need, 0.0018) * rise)[:, None] + out[near] * (lift * np.exp(-((u - 0.5) / 0.20) ** 2))[:, None] + up * (0.0010 - 0.0040 * (np.abs(u - 0.5) > 0.49))[:, None]
        w[1:-1] = ndimage.gaussian_filter1d(w, 1.2, axis=0, mode="nearest")[1:-1]
        got.append(tape(f"tr_lace{k}", w, out[near], 0.0072 * z, 0.0019, of, 7))
    # tied in a small bow at the top
    (p0, n0), (p1, n1) = eye[es[0], 1], eye[es[0], -1]
    m = np.argmin(np.linalg.norm(line - (p0 + p1) / 2, axis=1))
    c, o, f_ = line[m] + out[m] * 0.0075, out[m], -along[m]
    for s in (1, -1):
        k = np.linspace(0, 1, 41)
        x, d = 0.034 * np.sin(np.pi * k) ** 0.8, 0.010 * np.sin(np.pi * k) + 0.0075 * np.sin(2 * np.pi * k)
        w = c + F.x * (s * x)[:, None] + f_ * d[:, None] + o * (0.0025 * np.sin(np.pi * k) - 0.35 * x)[:, None]
        got.append(tape(f"tr_loop{s}", w * z + (1 - z) * c, np.tile(o, (41, 1)), 0.0062 * z, 0.0019, of, 11))
        k = np.linspace(0, 1, 25)
        x, d = 0.022 * k + 0.004 * np.sin(3 * k), 0.034 * k
        w = c + F.x * (s * x)[:, None] + f_ * d[:, None] + o * (-0.0010 - 0.30 * x - 0.10 * d + 0.002 * np.sin(4 * k))[:, None]
        got.append(tape(f"tr_end{s}", w, np.tile(o, (25, 1)), 0.0062 * z, 0.0019, of, 6))
    k = np.linspace(-1, 1, 13)
    got.append(tape("tr_knot", c + f_ * (k * 0.0048)[:, None] + o * (0.0028 * np.cos(k * 1.4) + 0.0004)[:, None], np.tile(o, (13, 1)), 0.0085 * z, 0.0022, of, 6))
    return got


def sock(F, D, top=0.150, low=0.066):
    """A ribbed ankle sock with a folded cuff, from inside the shoe to over the ankle bone."""
    cols, rows = 121, 45
    th = np.linspace(-np.pi, np.pi, cols)
    y = np.linspace(top, low, rows)
    a, b = D.joints["Foot.L"], D.joints["LowerLeg.L"]
    axis = a + (b - a) * ((y - a[1]) / (b[1] - a[1]))[:, None]
    u = np.stack([np.sin(th), np.cos(th)], 1)
    r = np.zeros((rows, cols))
    k = (D.v[:, 0] > 0) & (D.v[:, 1] < 0.22) & (D.arm < 0.02)
    from drape_check import scatter
    dots = scatter(D.v, D.tris[k[D.tris].all(1)], 0.002)[0]
    for i, h in enumerate(y):
        d = (dots[np.abs(dots[:, 1] - h) < 0.0035] - axis[i])[:, [0, 2]]
        far, ang = np.hypot(*d.T), np.arctan2(d[:, 0], d[:, 1])
        far = np.where(d[:, 1] > 0.06, 0, far)
        order = np.argsort(ang)
        bins = np.clip(((ang + np.pi) / (2 * np.pi) * 72).astype(int), 0, 71)
        m = np.zeros(72)
        np.maximum.at(m, bins, far)
        r[i] = np.interp((th + np.pi) / (2 * np.pi) * 72 - 0.5, np.arange(72), m, period=72)
    r[:, :-1] = ndimage.gaussian_filter(r[:, :-1], (4.0, 4.0), mode=("nearest", "wrap"))
    r[:, -1] = r[:, 0]
    d = top - y
    r = r + 0.0028 + 0.0014 * ease(0.024, 0.021, d)[:, None] - 0.0006 * np.exp(-(d / 0.003) ** 2)[:, None]
    p = axis[:, None] + np.stack([u[:, 0] * r, np.tile(0 * th, (rows, 1)), u[:, 1] * r], -1)
    from drape_net import turned
    n = Patch("x", p, None, [0], [0], True).n
    whole = turned(p, n, 0.0022, 0.010, False, True)
    w = D.w[D.tree.query(whole.reshape(-1, 3), k=12)[1]].mean(1).reshape(*whole.shape[:2], -1)
    girth = float(np.linalg.norm(np.diff(p[10], axis=0), axis=1).sum())
    ribs = round(girth / 0.0040)
    lead = metres(whole)[1][3]

    def detail(s, t):
        d = t - lead
        fold = 0.0005 * ease(0.026, 0.034, d) * noise(s * 0.35, t, 0.012, 7)
        return 0.00055 * np.abs(np.sin(np.pi * ribs * s / girth)) * ease(-0.001, 0.0015, d) + 0.00008 * np.sin(t * 2 * np.pi / 0.0016) - 0.0006 * ridge(d, 0.0232, 0.0011) + fold
    ink = lambda s, t: 0.18 * (1 - np.abs(np.sin(np.pi * ribs * s / girth))) ** 2 + 0.4 * ridge(t - lead, 0.0232, 0.0009)
    sock = Patch("sock", whole, w, np.r_[0, 2, 3, 5, 3 + pick(d, [0.0205, 0.0245, 0.040, 0.06]), rows + 2], few(cols, 24), True, detail, None, ink)
    sock.fold = (3, 0)
    return sock


def mirrored(parts, D):
    """The other foot: the same pieces turned over, on the same places of the sheet."""
    swap = [D.ix[b[:-2] + {".L": ".R", ".R": ".L"}[b[-2:]]] if b[-2:] in (".L", ".R") else k for k, b in enumerate(D.bones)]
    out = []
    for q in parts:
        m = Patch(q.name + "_r", q.p * [-1, 1, 1], q.w[..., swap], q.rows, q.cols, q.ring, flip=not q.flip, su=q.su, sv=q.sv)
        m.n = q.n * [-1, 1, 1]
        m.twin, m.side, m.fold = q, -1, getattr(q, "fold", None)
        out.append(m)
    return out
