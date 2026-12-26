"""The outfits of the draped wardrobe (W28): which garments, from which cut, on which sheet. A garment is a list of patches."""
import numpy as np
from scipy import ndimage, sparse
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation

import drape_bottoms as bottoms
import drape_bows as bows
import drape_check as dc
import drape_gym as gym
import drape_halter as halter
import drape_shoes as shoes
import drape_skirts as skirts
import drape_tops as tops
from drape_body import ease
from drape_ease import Posed, even_front, gather, sat_band
from drape_fullbrief import EDGE, full_brief
from drape_seat import carried_over
from drape_net import Patch, cut_up, noise, ridge, stitches, turned, unit

ROWS = 16
FIRST = {"foot": 0.0125, "least": (0.0070, 0.0092), "run": 0.0090}  # the first tier of a skirt falls close over her hip, and stands off when she runs


def tier_patch(D, name, hung, f, number):
    """A hung flounce with its hem turned and stitched, gathered where it is sewn on."""
    p = hung["rest"]
    fine = lambda a: smooth(finer(a))
    whole = {k: fine(a) for k, a in hung.items()}
    n = Patch("x", whole["rest"], None, [0], [0], True).n
    shut = {k: turned(a, Patch("x", a, None, [0], [0], True).n, 0.0015, 0.006) for k, a in whole.items()}
    r, c = whole["rest"].shape[:2]
    rows = np.unique(np.r_[0, 2, 6, np.arange(6, 32 if name == "wrap" else 6), np.arange(12, r - 6, 2 if name == "wrap" else 7), r - 3, r - 1, r, r + 2])
    cols = np.unique(np.r_[np.arange(0, c, 3 if f.flutes else 2), c - 1])
    full = f.girth * (f.full[0] + f.full[1]) / 2
    su = np.linspace(0, full, c)
    dt = np.concatenate([[0], np.cumsum(np.median(np.linalg.norm(np.diff(shut["rest"], axis=0), axis=2), 1))])
    end = dt[r - 1]

    def detail(s, t):
        e = end - t
        up = ease(0.050, 0.003, t)
        gather = up * (0.0011 * np.sin(s * 2 * np.pi / 0.0105 + 1.6 * noise(s, t * 0.25, 0.05, number) * 2) + 0.0006 * np.sin(s * 2 * np.pi / 0.0063 + 2.5 * noise(s, t * 0.2, 0.04, number + 5)))
        return gather + 0.00026 * stitches(s, e, 0.0062) - 0.00022 * ridge(e, 0.0078, 0.0009) + 0.00016 * noise(s, t * 0.3, 0.030, number + 9) + 0.0002 * ridge(e, 0.0035, 0.002)
    ink = lambda s, t: 0.26 * stitches(s, end - t, 0.0062) + 0.35 * ridge(end - t, 0.0080, 0.0006) + 0.30 * ease(0.006, 0.0, t)
    q = Patch(name, shut["rest"], skirts.skirt_w(D, shut["rest"]), rows, cols, True, detail, None, ink, shapes={k: a for k, a in shut.items() if k != "rest"}, su=su)
    q.fold = (0, 3)
    return q


def finer(a, k=3):
    """More rows between the simulated ones, on smooth curves."""
    from scipy.interpolate import CubicSpline
    r = np.arange(len(a))
    return CubicSpline(r, a, axis=0)(np.linspace(0, len(a) - 1, (len(a) - 1) * k + 1))


def smooth(a):
    b = a.copy()
    b[:, :-1] = ndimage.gaussian_filter(a[:, :-1], (1.2, 0.8, 0), mode=("nearest", "wrap", "nearest"))
    b[0], b[-1] = a[0], ndimage.gaussian_filter1d(a[-1], 0.8, axis=0, mode="nearest")
    b[:, -1] = b[:, 0]
    return b


def lying(cloths, at, ahead):
    """-> lay(x, y) for bows.bow: how far ahead of `at` the cloth under a bow and its tails stands there."""
    d = np.concatenate([c.reshape(-1, 3) for c in cloths]) - at
    ahead = ahead * [1, 0.2, 1] / np.linalg.norm(ahead * [1, 0.2, 1])
    side = np.cross([0, 1.0, 0], ahead)
    side /= np.linalg.norm(side)
    q = np.stack([d @ side, d @ np.cross(ahead, side), d @ ahead], 1)
    q = q[(np.abs(q[:, 0]) < 0.10) & (np.abs(q[:, 1]) < 0.16) & (np.abs(q[:, 2]) < 0.06)]

    def lay(x, y):  # it goes back with her round the waist; where there is no cloth close by, as the nearest does
        x, y = np.broadcast_arrays(x, y)
        far = np.hypot(x.ravel()[:, None] - q[None, :, 0], y.ravel()[:, None] - q[None, :, 1])
        z = np.where(far < np.maximum(far.min(1, keepdims=True) + 0.001, 0.005), q[None, :, 2], -9).max(1).reshape(x.shape)
        return ndimage.gaussian_filter(z, (min(3, x.shape[0] / 6), 3), mode="nearest") + 0.0006
    return lay


def lining(D, top, hem, dip, level=0.0048, cols=145, rows=34):
    """The skirt's own opaque lining, from the yoke to a finger over the hem: a plain closed tube behind the tiers that goes
    with her thighs as they do, so that between two tiers there is always cloth, in every step."""
    th = np.linspace(-np.pi, np.pi, cols)
    s = np.linspace(0, 1, rows)[:, None]
    p = skirts.coat(D, th[None], top + (hem - top) * s + dip(th)[None] * (1 - s), level)
    n = Patch("x", p, None, [0], [0], True).n
    whole = turned(p, n, 0.0012, 0.006)
    went = D._carried.take(p) | {"Sit": D._carried.take(p - n * 0.0035)["Sit"]}  # sat on, it lies closest of all
    shapes = {k: turned(a, Patch("x", a, None, [0], [0], True).n, 0.0012, 0.006) for k, a in went.items()}
    end = float(np.linalg.norm(np.diff(p[:, 0], axis=0), axis=1).sum())
    q = Patch("lining", whole, skirts.skirt_w(D, whole), np.unique(np.r_[np.arange(0, rows, 4), rows - 2, rows - 1, rows, rows + 2]), np.arange(0, cols, 4), True,
              lambda u, v: 0.00025 * stitches(u, end - v, 0.008), None, lambda u, v: 0.25 * stitches(u, end - v, 0.008), shapes=shapes, dense=0.4)
    q.turn = (0, 3, 0.0012, 0.006)
    return q


def keep_behind(D, slip, layers, poses, gap=0.0016, skin=0.0009, free=1.0):
    """Draws `slip` in wherever, seated or striding, it would come through the cloth of `layers`: `gap` metres behind it, never into her. `free` 0..1 a column: how far it may be moved there."""
    main = slice(0, -3)
    w = lambda q: q.w.reshape(-1, q.w.shape[-1])
    for n, p in [("rest", "Stand"), *skirts.POSES.items(), ("Sit", "Sit"), ("Sit", "Sit_Talk 1")]:
        if n != "rest" and n not in slip.shapes:
            continue
        m = poses[p]
        dots = np.concatenate([dc.pose(q.shapes.get(n, q.p).reshape(-1, 3), w(q), m).reshape(q.p.shape)[main].reshape(-1, 3) for q in layers])
        x = dc.pose(slip.shapes.get(n, slip.p).reshape(-1, 3), w(slip), m).reshape(slip.p.shape)
        nn, round_ = slip.normals(x), "wrap" if slip.ring else "nearest"
        a, b = x[main].reshape(-1, 3), nn[main].reshape(-1, 3)
        near = cKDTree(dots).query_ball_point(a, 0.020)
        move = np.zeros(len(a))
        for i, k in enumerate(near):
            d = dots[k] - a[i]
            s = d @ b[i]
            s = s[(np.linalg.norm(d - s[:, None] * b[i], axis=1) < 0.0035) & (s > -0.018)]
            if len(s) and s.max() < 0.010:  # nothing over it but what it has come through, or nearly
                move[i] = min(s.min() - gap, 0)
        r, c = x[main].shape[:2]
        k = c - 1 if slip.ring else c
        move = ndimage.gaussian_filter(ndimage.minimum_filter(move.reshape(r, c)[:, :k], 5, mode=("nearest", round_)), 1.2, mode=("nearest", round_))[:, np.arange(c) % k]
        off = Posed(D, m, p).closed(0.03, 6).at(a).reshape(r, c)
        move = -np.minimum(-move, np.maximum(off - skin, 0))
        x += nn * (move * free)[np.r_[0:r, [r - 1] * 3]][..., None]
        x = dc.unpose(x.reshape(-1, 3), w(slip), m).reshape(slip.p.shape)
        if n == "rest":
            slip.p, slip.n = x, slip.normals(x)
        else:
            slip.shapes[n] = x


def even_head(t, m, wide=0.055, rounds=25):
    """Seated, the cloth just under the band is drawn smooth: folded over her side it lay in a crumple there."""
    w = t.w.reshape(-1, t.w.shape[-1])
    x = dc.pose(t.shapes["Sit"].reshape(-1, 3), w, m).reshape(t.p.shape)
    much = (ease(wide, wide * 0.6, t.sv) * ease(0.004, 0.014, t.sv))[:-3, None, None] * ease(-0.05, -0.01, t.p[0, :-1, 2])[None, :, None]  # (not behind her, where it lies close)
    y = x[:-3, :-1]
    for _ in range(rounds):
        y = y + (ndimage.gaussian_filter(y, (1.0, 1.0, 0), mode=("nearest", "wrap", "nearest")) - y) * much
    x[:-3] = np.concatenate([y, y[:, :1]], 1)
    t.shapes["Sit"] = dc.unpose(x.reshape(-1, 3), w, m).reshape(t.p.shape)


def lift_over(D, sheet, below, m, gap=0.0034, wide=0.014):
    """What she sits on is pressed flat: there `sheet` lies `gap` metres before the cloth `below` it."""
    main, w = slice(0, -3), lambda q: q.w.reshape(-1, q.w.shape[-1])
    at = lambda q: dc.pose(q.shapes["Sit"].reshape(-1, 3), w(q), m).reshape(q.p.shape)
    x = at(sheet)
    n = sheet.normals(x)
    v, t = [], []
    for q in below:
        y = at(q)[main]
        i = np.arange(y.shape[0] * y.shape[1]).reshape(y.shape[:2]) + sum(map(len, v))
        v.append(y.reshape(-1, 3)), t.append(np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)]))
    dots = dc.scatter(np.concatenate(v), np.concatenate(t), 0.002)[0]
    rows = sheet.rows[sheet.rows < len(x) - 3]  # asked of the net the game draws: between two of its rows it goes straight
    k = np.clip(np.searchsorted(rows, np.arange(len(x) - 3), "right") - 1, 0, len(rows) - 2)
    f = ((np.arange(len(x) - 3) - rows[k]) / (rows[k + 1] - rows[k]))[:, None, None]
    a, b = (x[rows[k]] * (1 - f) + x[rows[k + 1]] * f).reshape(-1, 3), n[main].reshape(-1, 3)
    out = np.zeros(len(a))
    for i, k in enumerate(cKDTree(dots).query_ball_point(a, wide + 0.003)):
        d = dots[k] - a[i]
        s = d @ b[i]
        s = s[(np.linalg.norm(d - s[:, None] * b[i], axis=1) < 0.004) & (np.abs(s) < wide)]
        out[i] = max(s.max() + gap, 0) if len(s) else 0
    r, c = x[main].shape[:2]
    k = c - 1
    out = ndimage.maximum_filter((out * ease(-0.45, -0.75, b[:, 1]) * ease(0.075, 0.050, a[:, 1] - a[:, 1].min())).reshape(r, c)[:, :k], 7, mode=("nearest", "wrap"))
    out = ndimage.gaussian_filter(out, 1.5, mode=("nearest", "wrap"))[:, np.arange(c) % k]
    x += n[np.r_[0:r, [r - 1] * 3]] * out[np.r_[0:r, [r - 1] * 3]][..., None]
    sheet.shapes["Sit"] = dc.unpose(x.reshape(-1, 3), w(sheet), m).reshape(sheet.p.shape)
    return float(out.max())


def lay_lining(D, slip, m, level=0.0045, short=0.10):
    """Seated, the end of the lining lies down on her lap, a finger's breadth behind the hem before it: it closes the skirt there, and
    nobody looks in under it from in front."""
    w = slip.w.reshape(-1, slip.w.shape[-1])
    x = dc.pose(slip.shapes["Sit"].reshape(-1, 3), w, m).reshape(slip.p.shape)
    main = x[:-3]
    r, c = main.shape[:2]
    front = ease(0.02, 0.09, slip.p[r - 1, :, 2])
    s = np.arange(r)[:, None] * (1 - short * (0.6 + 0.4 * front[None]))  # drawn up
    k = np.minimum(s.astype(int), r - 2)
    f, j = (s - k)[..., None], np.arange(c)[None]
    y = main[k, j] * (1 - f) + main[k + 1, j] * f
    her = Posed(D, m, "Sit").closed(0.05, 8)
    much = ease(0.55, 0.97, np.arange(r) / (r - 1))[:, None] * front[None] * ease(0.2, 0.6, slip.normals(x)[:-3, :, 1])
    down = np.maximum(her.at(y.reshape(-1, 3)).reshape(r, c) - level, 0) * much
    down = ndimage.gaussian_filter(down[:, :-1], (1.0, 2.5), mode=("nearest", "wrap"))[:, np.r_[0:c - 1, 0]]
    step = np.linalg.norm(np.diff(y, axis=0), axis=-1)  # it slopes, it never hangs over the edge
    y[1:, :, 1] -= np.cumsum(np.clip(np.diff(down, axis=0), 0, 0.6 * step), 0)
    slip.shapes["Sit"] = dc.unpose(turned(y, slip.normals(y), slip.turn[2], slip.turn[3]).reshape(-1, 3), w, m).reshape(slip.p.shape)


def under_lap(D, shorts, slip, m, gap=0.0040, skin=0.0006, rounds=30):
    """Seated, the shorts under a skirt lie `gap` metres under its lining wherever they would come up to it: in the crease of her lap
    they stood 2 cm over it. There they are drawn even at the same time, as one cloth, so that they lie in one curve and in no folds."""
    pose = lambda q: dc.pose(q.shapes["Sit"].reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
    y = pose(slip)[:-3]
    n, y = slip.normals(pose(slip))[:-3].reshape(-1, 3), y.reshape(-1, 3)
    tree, her = cKDTree(y), Posed(D, m, "Sit").closed(0.03, 6)

    def lower(a):
        d, i = tree.query(a, k=8)
        k = 1 / np.maximum(d, 0.002) ** 2
        k /= k.sum(1, keepdims=True)
        out = unit((n[i] * k[..., None]).sum(1))
        high = (((a[:, None] - y[i]) * n[i]).sum(-1) * k).sum(1) + gap
        side = np.sqrt(np.maximum(d[:, 0] ** 2 - (high - gap) ** 2, 0))
        go = np.where(d[:, 0] < 0.045, 0.0015 * np.logaddexp(0, np.clip(high / 0.0015, -40, 40)), 0) * ease(0.020, 0.007, side)
        return out * np.minimum(go, np.maximum(her.at(a) - skin, 0))[:, None]

    home, tris, _ = gather(shorts, True)
    used, to = np.unique([min(k) for k in cKDTree(home).query_ball_point(home, 2e-5)], return_inverse=True)  # points shared along seams are one
    t = to[tris]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    edges = np.unique(np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1), axis=0)
    A = sparse.coo_matrix((np.ones(2 * len(edges)), (np.r_[edges[:, 0], edges[:, 1]], np.r_[edges[:, 1], edges[:, 0]])), (len(used),) * 2).tocsr()
    A = sparse.diags(1 / np.asarray(A.sum(1)).ravel()) @ A
    main = [slice(q.turn[0], len(q.p) - q.turn[1]) for q in shorts]
    x = np.concatenate([pose(q)[r].reshape(-1, 3) for q, r in zip(shorts, main)])[used]
    much = ease(0.0005, 0.0040, np.linalg.norm(lower(x), axis=1))
    for _ in range(25):  # and a hand's breadth around
        much = np.maximum(much, A @ much)
    top = home[used][:, 1]
    much = (much * ease(top.max(), top.max() - 0.015, top) * ease(top.min(), top.min() + 0.015, top))[:, None]
    for _ in range(rounds):
        x = x + ((A @ x) - x) * 0.6 * much
        x = x - lower(x)
        x = x + (her.onto(x, 0.0020, 1) - x) * (much * (her.at(x) < 0.0020)[:, None])
    x, at = x[to], 0
    for q, r in zip(shorts, main):
        k = (r.stop - r.start) * q.p.shape[1]
        a = x[at:at + k].reshape(-1, q.p.shape[1], 3)
        whole = turned(a, q.normals(a), q.turn[2], q.turn[3], True, False)
        q.shapes["Sit"] = dc.unpose(whole.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
        at += k


def sat_bow(D, knot, yoke, tier, poses, at, ahead):
    """A bow is one stiff thing on the band: loops and knot go with her hips alone, moved in a shape only as a whole, to where
    the band lies there (seated it turns with the band, never past it). The tails hang from it, and seated lie on the lap."""
    w = lambda q: q.w.reshape(-1, q.w.shape[-1])
    ahead = ahead / np.linalg.norm(ahead)
    here = yoke.p.reshape(-1, 3)
    near = np.linalg.norm(here - at, axis=1) < 0.022
    a = here[near].mean(0)
    stiff = [q for q in knot if "tail" not in q.name]
    body = np.concatenate([q.p.reshape(-1, 3) for q in stiff])
    ways = {}
    for n, p in skirts.POSES.items():
        m = poses[p]
        hips = m[D.ix["Hips"]]
        back = lambda x: (x - hips[:, 3]) @ hips[:, :3]  # as she stands, seen from her hips
        go = lambda q: back(dc.pose(q.shapes.get(n, q.p).reshape(-1, 3), w(q), m))
        band = go(yoke)[near]
        b = band.mean(0)
        turn = np.eye(3)
        if n == "Sit":
            u, _, vt = np.linalg.svd((here[near] - a).T @ (band - b))
            turn = vt.T @ np.diag([1, 1, np.sign(np.linalg.det(vt.T @ u.T))]) @ u.T
        out = turn @ ahead
        side = np.cross([0, 1.0, 0], out)
        side /= np.linalg.norm(side)
        see = np.stack([side, np.cross(out, side), out])
        cloth = (np.concatenate([go(yoke), go(tier)]) - b) @ see.T
        cloth = cloth[(np.abs(cloth[:, 0]) < 0.09) & (np.abs(cloth[:, 1]) < 0.05) & (np.abs(cloth[:, 2]) < 0.05)]
        tree = cKDTree(cloth[:, :2])
        x = (body - a) @ turn.T @ see.T
        under = np.array([cloth[i, 2].max() if i else -0.05 for i in tree.query_ball_point(x[:, :2], 0.006)])
        lift = min(max(float(np.quantile(under + 0.0015 - x[:, 2], 0.95)), 0.0), 0.007)
        ways[n] = (turn, b + out * lift)
        print(f"   bow in {n}: turns {np.degrees(np.arccos(np.clip((np.trace(turn) - 1) / 2, -1, 1))):.0f} degrees with the band, stands {lift * 1000:.1f} mm further off", flush=True)
    hip = np.zeros(len(D.bones))
    hip[D.ix["Hips"]] = 1.0
    for q in stiff:
        q.w = np.broadcast_to(hip, q.w.shape).copy()
        q.shapes = {n: (q.p - a) @ turn.T + b for n, (turn, b) in ways.items()}
    m = poses[skirts.POSES["Sit"]]
    hips = m[D.ix["Hips"]]
    turn, b = ways["Sit"]
    top = np.concatenate([dc.pose(c.shapes["Sit"].reshape(-1, 3), w(c), m) for c in (yoke, tier)])
    flat = cKDTree(top[:, [0, 2]])
    for q in knot:
        if q in stiff:
            continue
        x = q.p.reshape(-1, 3)
        way = ease(0.006, 0.040, a[1] - x[:, 1])
        y = ((x - a) @ turn.T + b) @ hips[:, :3].T + hips[:, 3]  # from the knot on it lies as the cloth under it does
        y = y + (dc.pose(D._carried.take(x)["Sit"], skirts.skirt_w(D, x), m) - y) * way[:, None]
        high = [max((a_ for a_ in top[i, 1] - h if a_ < 0.035), default=0) for i, h in zip(flat.query_ball_point(y[:, [0, 2]], 0.006), y[:, 1])]
        y[:, 1] += (0.0025 + np.maximum(high, 0)) * ease(-0.004, 0.014, a[1] - x[:, 1])  # over all that lies there, however deep under it the tail had come
        q.shapes["Sit"] = dc.unpose(y, w(q), m).reshape(q.p.shape)


def ruffle_mini(D, poses, tiers=3, tied=True):
    """The ruffle mini: a 4 cm yoke with belt loops and (`tied`) a flat bow, tiers of gathered ruffles to mid-thigh, shorts beneath."""
    knee, hip = D.joints["LowerLeg.L"][1], D.joints["UpperLeg.L"][1]
    dip = lambda th: 0.014 * np.exp(-(np.asarray(th) / 0.85) ** 2)
    top = D.waist - 0.074
    yoke, band, bn = bottoms.yoke(D, lambda th: top - dip(th))
    foot = top - 0.040
    hem = D.crotch - skirts.HEM
    over = 0.030
    each = (foot - hem + over * (tiers - 1)) / tiers
    lines = []
    for k in range(tiers):
        y = foot + (0.012 if k == 0 else 0.004) - k * (each - over)  # the first reaches well up under the band, or the lining shows there as pale slits
        lines.append(lambda th, y=y, k=k: skirts.coat(D, th, y - dip(th) * (k == 0), 0.0068 - 0.0006 * k))
    cut = [skirts.Flounce(lines[k], each + 0.004 * (k < tiers - 1) + (0.012 if k == 0 else 0.004), (1.22, 1.85), 23 + 2 * k, 11 + k, cols=450, even=0.14, flutes=(14 + k,), stand=FIRST if k == 0 else {}) for k in range(tiers)]  # the first falls close over her hip
    hung = skirts.hang_all(D, "ruffle", cut[::-1], poses, bending=1.5)[::-1]
    layers = [tier_patch(D, f"tier{k}", hung[k], cut[k], k) for k in range(tiers)]
    slip = lining(D, foot + 0.003, hem + 0.020, lambda th: -dip(th))
    sat_band(D, yoke, [layers[0], slip], poses[skirts.POSES["Sit"]])
    keep_behind(D, slip, layers, poses)
    lay_lining(D, slip, poses[skirts.POSES["Sit"]])
    for k in range(tiers)[::-1]:
        far = 0 if k == tiers - 1 else lift_over(D, layers[k], [slip] + layers[k + 1:], poses[skirts.POSES["Sit"]])
        print(f"   tier{k} seated: laid up to {far * 1000:.1f} mm further out", flush=True)
    slip.least = 0.62  # seen between two tiers it is the skirt's own colour, not a dark hole
    shorts = even_front(D, bottoms.under_shorts(D, top - 0.036, D.crotch - 0.085), poses, D.crotch - bottoms.DROP, shapes=skirts.POSES)
    for q in shorts:
        if q.name.startswith("shorts_out"):
            keep_behind(D, q, [slip], poses, 0.0046, 0.0002, ease(0.34, 0.50, np.linspace(0, 1, q.p.shape[1])))  # the front panel stays one curve
        q.least, q.ahead = 0.62, -0.55  # just before her skin, behind all else
    pin(layers[0], yoke, "Sit", poses[skirts.POSES["Sit"]], 0.45, 0.0016, 0.022)  # and there the tier's head had come out before its band
    even_head(layers[0], poses[skirts.POSES["Sit"]])
    under_lap(D, shorts, slip, poses[skirts.POSES["Sit"]])
    on = [(yoke.p, {n: yoke.shapes.get(n, yoke.p) for n in skirts.POSES})]
    parts = [yoke] + layers + [slip]
    cloth = [(q.p, q.shapes) for q in layers]
    parts += bows.stick(bottoms.belt_loops(D, band, bn, [-2.55, -1.55, -0.72, 0.72, 1.55, 2.55], 0.040, lambda q: D.skin(q, 40).reshape(*q.shape[:2], -1)), on)
    mid = band.shape[1] // 2
    at, ahead = band[8, mid] + bn[8, mid] * 0.0015, bn[8, mid]
    lay = lying([q.p for q in layers[:2]] + [band], at, ahead)
    knot = [] if not tied else bows.bow("bow", at, ahead, D.skin(at[None], 40)[0], 0.062, 0.036, 0.115, lay)
    parts += bows.stick(knot, on + cloth[:2])
    for q in knot:
        if "tail" in q.name:  # it lies on the ruffle and goes with it, never into it
            q.w = skirts.skirt_w(D, q.p)
            q.shapes |= {n: a.reshape(q.p.shape) for n, a in D._carried.take(q.p.reshape(-1, 3), 0.0020).items() if n != "Sit"}
    if knot:
        sat_bow(D, knot, yoke, layers[0], poses, at, ahead)
    for q in parts:  # where layers touch, the outer one is seen
        q.ahead = next(a for n, a in (("lining", -0.3), ("tier2", 0), ("tier1", 0.3), ("tier0", 0.55), ("yoke", 0.7), ("loop", 0.8), ("bow", 1.6)) if q.name.startswith(n))
    cut = {q.name: cut_up(q, 3) for q in layers}
    return [c for q in parts for c in cut.get(q.name, [q])] + shorts, shorts


def tank_top(D):
    """Diya's: a plain cropped tank of ribbed jersey, level and high in front, on two broad straps over the shoulders."""
    top, _, _ = tops.tube(D, gathered=0.0)
    return [top] + halter.shoulder_straps(D, top.plain)


CLOSE = skirts.POSES  # the shapes of what closes the lap by itself
WATER = {n: CLOSE[n] for n in ("Sit", "StepL", "StepR", "HalfL", "HalfR")}  # in swimwear she stands, sits and walks, never runs
AT_WATER = ("Stand", "Sit", "Walk", "Dance_two")  # what a woman does in it, and what it is judged in: no run, and of the dances the turn arm in arm (the three she dances alone bend her waist and hip further than a close brief goes along)


def over_lap(band, below, brief, m, gap=0.0040, wide=0.20):
    """Seated, a brief lies straight across the hollow over her lap: a skirt worn over it lies on the brief there, not on her.
    Its band keeps its cut and lies flat on the slope of the brief, up from where the skirt is sewn on. `m`: the seat."""
    sat = lambda q: dc.pose(q.shapes["Sit"].reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
    back = lambda q, y: dc.unpose(y.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
    under, look = [], []
    for q in brief:
        if not q.name.startswith("brief_in"):
            y = sat(q)
            seen = slice(q.turn[0], len(y) - q.turn[1])
            under.append(y[seen].reshape(-1, 3)), look.append(q.normals(y)[seen].reshape(-1, 3))
    under, look = np.concatenate(under), np.concatenate(look)
    tree = cKDTree(under)

    def behind(y, room):
        d, i = tree.query(y)
        return look[i] * np.where(d < 0.045, np.clip(room - ((y - under[i]) * look[i]).sum(-1), 0, 0.045), 0)[..., None]

    def round_(a, much):  # along a ring whose last column is the first
        a = ndimage.gaussian_filter1d(a[:-1], much, axis=0, mode="wrap")
        return np.concatenate([a, a[:1]])

    def frame(foot, top):
        up, side = unit(top - foot), np.gradient(foot, axis=0)
        side[0] = side[-1] = foot[1] - foot[-2]
        side = unit(side - up * (side * up).sum(-1, keepdims=True))
        return np.stack([side, up, np.cross(up, side)], 1)

    x, front = sat(band), ease(0.0, 0.03, band.p[-4, :, 2])
    much = round_(ease(0.0005, 0.0050, np.linalg.norm(behind(x[3:-3], gap), axis=-1).max(0)) * front, 5)[:, None]
    foot = x[-4].copy()
    for _ in range(4):
        foot += round_(behind(foot, gap) * much, 3)
    top = foot + x[3] - x[-4]
    for _ in range(6):  # its upper edge comes to lie on the brief as well, its height away
        d, i = tree.query(top)
        top += look[i] * np.where(d < 0.045, 0.6 * gap - ((top - under[i]) * look[i]).sum(-1), 0)[:, None]
        top = round_(foot + unit(top - foot) * np.linalg.norm(band.p[3] - band.p[-4], axis=1)[:, None], 3)
    was, now = frame(band.p[-4], band.p[3]), frame(foot, top)
    laid = foot + np.einsum("ckj,rck->rcj", now, np.einsum("ckj,rcj->rck", was, band.p - band.p[-4]))
    y = x + (laid - x) * much
    for _ in range(4):  # and at her sides and back it is let out as a whole, just enough
        go = behind(y[3:-3], 0.0025)
        y += round_(go[np.linalg.norm(go, axis=-1).argmax(0), np.arange(go.shape[1])], 4)
    band.shapes["Sit"] = back(band, y)
    by, edge = y[-4] - x[-4], cKDTree(band.p[-4])
    for q in below:
        y = sat(q)
        y += by[edge.query(q.p)[1]] * ease(wide, 0.25 * wide, q.sv)[:, None, None]
        for _ in range(6):  # what is still behind the brief slides out on it
            go = behind(y, 0.0020) * np.maximum(ease(0.0, 0.03, q.p[..., 2]), ease(0.10, 0.04, q.sv)[:, None])[..., None]
            go[:, :-1] = ndimage.gaussian_filter(go[:, :-1], (2, 3, 0), mode=("nearest", "wrap", "nearest"))
            go[:, -1] = go[:, 0]
            y += go
        q.shapes["Sit"] = back(q, y)


def over_thigh(below, brief, name, m, gap=0.0030, sewn=True):
    """`name` None: as she stands. In a stride the lifted thigh carries the brief forward: the skirt over it slides out on it, softly, all its folds with it. `m`: the pose of the shape `name`."""
    def posed(q):
        return dc.pose(q.shapes.get(name, q.p).reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape) if name else q.p.copy()
    under, look = [], []
    for q in brief:
        if not q.name.startswith(("brief_in", "shorts_in")):
            y = posed(q)
            seen = slice(q.turn[0], len(y) - q.turn[1])
            under.append(y[seen].reshape(-1, 3)), look.append(q.normals(y)[seen].reshape(-1, 3))
    under, look = np.concatenate(under), np.concatenate(look)
    tree = cKDTree(under)
    for q in below:
        y = posed(q)
        for _ in range(8):
            d, i = tree.query(y)
            go = look[i] * np.where(d < 0.045, np.clip(gap - ((y - under[i]) * look[i]).sum(-1), 0, 0.045), 0)[..., None]
            if sewn:  # where it is sewn on it stays
                go *= ease(0.0, 0.012, q.sv)[:, None, None]
            go[:, :-1] = ndimage.gaussian_filter(go[:, :-1], (3, 5, 0), mode=("nearest", "wrap", "nearest"))
            go[:, -1] = go[:, 0]
            y = y + go
        if name:
            q.shapes[name] = dc.unpose(y.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
        else:
            q.p = y
            q.n = q.normals(y)


def lie_on(q, brief, name, m, high=0.0028, low=0.0062):
    """A band sewn along a brief lies on it all the way round, its upper edge `high` over it and its lower one `low`, in the shape `name` (None: as she stands)."""
    posed = lambda c: dc.pose(c.shapes.get(name, c.p).reshape(-1, 3), c.w.reshape(-1, c.w.shape[-1]), m).reshape(c.p.shape) if name else c.p.copy()
    under, look = [], []
    for c in brief:
        if "_out" in c.name:
            y = posed(c)
            seen = slice(c.turn[0], len(y) - c.turn[1])
            under.append(y[seen].reshape(-1, 3)), look.append(c.normals(y)[seen].reshape(-1, 3))
    under, look = np.concatenate(under), np.concatenate(look)
    tree, y = cKDTree(under), posed(q)
    a, b = q.fold[0], len(y) - q.fold[1]
    want = (high + (low - high) * np.linspace(0, 1, b - a))[:, None]
    for _ in range(10):
        d, i = tree.query(y[a:b], k=6)
        k = 1 / np.maximum(d, 1e-4) ** 2
        k = k / k.sum(-1, keepdims=True)
        n = unit((look[i] * k[..., None]).sum(-2))
        off = (((y[a:b, :, None] - under[i]) * look[i]).sum(-1) * k).sum(-1)
        go = n * np.where(d[..., 0] < 0.045, np.clip(want - off, -0.012, 0.012), 0)[..., None] * 0.8
        go[:, :-1] = ndimage.gaussian_filter(go[:, :-1], (0.8, 2.5, 0), mode=("nearest", "wrap", "nearest"))
        go[:, -1] = go[:, 0]
        y = y + np.concatenate([np.repeat(go[:1], a, 0), go, np.repeat(go[-1:], q.fold[1], 0)])
    # a band is one even strip: its two edges in smooth lines, its cloth straight from the one to the other, its height as it was cut
    def line(e):
        e = ndimage.gaussian_filter1d(e[:-1], 4.0, axis=0, mode="wrap")
        return np.concatenate([e, e[:1]])
    head, foot = line(y[a]), line(y[b - 1])
    tall = np.linalg.norm(q.p[a] - q.p[b - 1], axis=1) if name else np.linalg.norm(y[a] - y[b - 1], axis=1)
    head = line(foot + unit(head - foot) * tall[:, None])
    t = np.linspace(0, 1, b - a)[:, None, None]
    strip = head + (foot - head) * t
    n = Patch("x", strip, None, [0], [0], True).n
    n = n * np.sign((n * q.normals(y)[a:b]).sum(-1).mean())
    strip = strip + n * (0.0012 * np.sin(np.pi * t))
    y = turned(strip, n, 0.0024, 0.008, True, True)
    if name:
        q.shapes[name] = dc.unpose(y.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), m).reshape(q.p.shape)
    else:
        q.p = y
        q.n = q.normals(y)


def pin(t, band, name, m, at=0.45, deep=0.0022, soft=0.034):
    """The skirt's upper edge is sewn in behind its band, `at` of the band's height over the band's foot, all the way round, in the shape `name`."""
    posed = lambda c: dc.pose(c.shapes.get(name, c.p).reshape(-1, 3), c.w.reshape(-1, c.w.shape[-1]), m).reshape(c.p.shape) if name else c.p.copy()
    b, y = posed(band), posed(t)
    n = band.normals(b)
    first, last = band.fold[0], len(b) - band.fold[1] - 1
    r = last + (first - last) * at
    i, k = int(r), r - int(r)
    line = (b[i] * (1 - k) + b[i + 1] * k) - unit(n[i] * (1 - k) + n[i + 1] * k) * deep
    round_ = lambda p: np.unwrap(np.arctan2(p[:, 0], p[:, 2] - 0.04))
    a, q = round_(band.rest_ring if hasattr(band, "rest_ring") else band.p[i]), round_(t.p[0])
    q = q - 2 * np.pi * np.round((q.mean() - a.mean()) / (2 * np.pi))
    on = np.stack([np.interp(q, a, line[:, c], period=2 * np.pi) for c in range(3)], 1)
    go = on - y[0]
    go[:-1] = ndimage.gaussian_filter1d(go[:-1], 1.5, axis=0, mode="wrap")
    go[-1] = go[0]
    y = y + go[None] * ease(soft, 0.006, t.sv)[:, None, None]
    if name:
        t.shapes[name] = dc.unpose(y.reshape(-1, 3), t.w.reshape(-1, t.w.shape[-1]), m).reshape(t.p.shape)
    else:
        t.p = y
        t.n = t.normals(y)


def tuck(t, band, name, m, under=0.0018, rise=0.7):
    """The skirt's upper end stays behind its band, and comes out from under the band's lower edge no steeper than `rise`, in the shape `name`."""
    posed = lambda c: dc.pose(c.shapes.get(name, c.p).reshape(-1, 3), c.w.reshape(-1, c.w.shape[-1]), m).reshape(c.p.shape) if name else c.p.copy()
    b = posed(band)
    seen = slice(band.fold[0], len(b) - band.fold[1])
    out, n = b[seen], band.normals(b)[seen]
    tree, y = cKDTree(out.reshape(-1, 3)), posed(t)
    rows = t.sv < 0.060
    x = y[rows]
    for k in range(5):
        d, i = tree.query(x)
        v = x - out.reshape(-1, 3)[i]
        h = (v * n.reshape(-1, 3)[i]).sum(-1)
        along = np.sqrt(np.maximum(d ** 2 - h ** 2, 0))
        go = np.where(d < 0.040, np.clip(h + under - rise * along, 0, 0.020), 0)
        if k < 3:
            go = np.maximum(go, ndimage.gaussian_filter(go, (1.5, 2.5), mode=("nearest", "wrap")))
        go[:, -1] = go[:, 0]
        x = x - n.reshape(-1, 3)[i] * go[..., None]
    y[rows] = x
    if name:
        t.shapes[name] = dc.unpose(y.reshape(-1, 3), t.w.reshape(-1, t.w.shape[-1]), m).reshape(t.p.shape)
    else:
        t.p = y
        t.n = t.normals(y)


def wrap_skirt(D, poses, brief=()):
    """An opaque wrap skirt tied at her left hip. It is one closed ring, its overlap sewn down, so it cannot fall open: seated
    it lies over both thighs (skirts.Carried)."""
    low, knot = D.waist - EDGE - 0.013, 1.50  # its band sits on the edge of the brief, whose binding shows over it
    slope = lambda q: 0.005 * np.exp(-(((np.asarray(q) - knot + np.pi) % (2 * np.pi) - np.pi) / 0.55) ** 2)  # level all round, so that the edge of the brief shows evenly over it; only at the knot it rises
    yoke, band, bn = bottoms.yoke(D, lambda q: low + slope(q), tall=0.024, level=0.0085)
    foot = lambda q: low - 0.022 + slope(q)
    f = skirts.Flounce(lambda q: skirts.coat(D, q, foot(q), 0.0065), low - 0.022 - (D.crotch - 0.125), (1.05, 1.42), 11, 23, even=0.40, cols=390, flutes=(15, 0.0085, 0.0010), stand={"near": 0.0086, "foot": 0.0200, "least": (0.0070, 0.0110)})
    hung = skirts.hang_all(D, "wrap", [f], poses, bending=6.0)[0]
    t = tier_patch(D, "wrap", hung, f, 6)
    t.ahead = 1.9  # pressed on the seat it lies flat on the brief
    half = t.su[-1] / 2
    plain, inked, long = t.detail, t.ink, t.sv[-1]
    edge = lambda s, v: (s - half) - half * knot / np.pi * 0.86 + 0.075 * np.clip(v / long, 0, 1) ** 1.4  # metres past the edge of the overlap
    t.detail = lambda s, v: plain(s, v) * np.where(np.minimum(v, long - v) < 0.011, 1, 0.5) + 0.0009 * ease(0.0008, -0.0008, edge(s, v)) * ease(-0.05, -0.004, edge(s, v)) + 0.00026 * stitches(v, -edge(s, v), 0.0055)
    t.ink = lambda s, v: np.maximum(inked(s, v), 0.55 * ridge(edge(s, v), 0.0006, 0.0008) + 0.25 * stitches(v, -edge(s, v), 0.0055))
    if brief:  # band and skirt lie over the brief as she stands, or its shadow falls through them
        over_thigh([yoke, t], brief, None, None, 0.0026, False)
        band, bn = yoke.p[3:3 + len(band)], yoke.n[3:3 + len(band)]
    sat_band(D, yoke, [t], poses[skirts.POSES["Sit"]])
    if brief:
        over_lap(yoke, [t], brief, poses[skirts.POSES["Sit"]])
        for n in ("StepL", "StepR", "HalfL", "HalfR", "Sit"):  # seated, it lies under her as well
            over_thigh([t] if n == "Sit" else [yoke, t], brief, n, poses[skirts.POSES[n]], 0.0070 if n == "Sit" else 0.0060, n == "Sit")
            m = poses[skirts.POSES[n]]
            y = carried_over(t, dc.pose(t.shapes[n].reshape(-1, 3), t.w.reshape(-1, t.w.shape[-1]), m).reshape(t.p.shape), crown=0.0050 if n == "Sit" else 0.0015, soft=0.010 if n == "Sit" else 0.022)
            t.shapes[n] = dc.unpose(y.reshape(-1, 3), t.w.reshape(-1, t.w.shape[-1]), m).reshape(t.p.shape)
        for n in (*skirts.POSES, None):  # as she stands last: the others look at its cut
            m = poses[skirts.POSES[n]] if n else None
            lie_on(yoke, brief, n, m)
            pin(t, yoke, n, m)
            over_thigh([t], brief, n, m, 0.0030, False)  # and over the brief, whose round it would cut across
            tuck(t, yoke, n, m)
        band, bn = yoke.p[3:3 + len(band)], yoke.n[3:3 + len(band)]
    on = [(yoke.p, {n: yoke.shapes.get(n, yoke.p) for n in skirts.POSES})]
    j = int(np.argmin(np.abs(np.linspace(-np.pi, np.pi, band.shape[1]) - knot)))
    at, ahead = band[7, j] + bn[7, j] * 0.001, bn[7, j]
    tie = bows.stick(bows.bow("bow", at, ahead, D.skin(at[None], 40)[0], 0.050, 0.032, 0.150, lying([t.p, band], at, ahead), droop=0.35, seed=4), on + [(t.p, t.shapes)])
    for q in tie:
        q.ahead = 3.0
        if "tail" in q.name:
            q.w = skirts.skirt_w(D, q.p)
    sat_bow(D, tie, yoke, t, poses, at, ahead)
    yoke.ahead = 2.5  # the gathers under it stand up to 5 mm before it in the drawn net, and came through as dark ticks
    return [yoke] + cut_up(t, 3) + tie


# ---- by name: (dummy, poses, who) -> Look

class Look:
    """`sheet`, its `size`, `parts` {piece: patches}, the `sets` of pieces that are worn together (each is checked in every
    pose), and the `loose` ones: in some sets only, so what lies under them carries no shade of theirs."""

    def __init__(self, sheet, size, parts, sets=None, loose=()):
        self.sheet, self.size, self.parts, self.sets, self.loose = sheet, size, parts, sets or [tuple(parts)], loose


def _ruffle(D, poses, who):
    return Look(f"{who}_ruffle", (2048, 2048), {"D_Ruffle": ruffle_mini(D, poses)[0]})


def _trainers(D, poses, who):
    foot = shoes.Foot(D)
    sock = [shoes.sock(foot, D)]
    left = shoes.trainer(foot, D, sock[0])
    return Look("trainers", (2048, 1024), {"D_Trainers": left + shoes.mirrored(left, D), "D_Socks": sock + shoes.mirrored(sock, D)})


def _swim(D, poses, who):
    brief = full_brief(D, poses, WATER)[0]
    return Look(f"{who}_swim", (2048, 2048), {"D_Brief": brief, "D_Halter": halter.halter_top(D), "D_Wrap": wrap_skirt(D, poses, brief)},
                [("D_Brief", "D_Halter"), ("D_Brief", "D_Halter", "D_Wrap")], ("D_Wrap",))


def _swimtops(D, poses, who):
    """The two tops of the other five, whose necks are their own: a scoop and a straight neckline."""
    return Look(f"{who}_swimtops", (2048, 1024), {"D_Scooptop": halter.shoulder_top(D, halter.SCOOP), "D_Squaretop": halter.shoulder_top(D, halter.SQUARE)},
                [("D_Scooptop",), ("D_Squaretop",)], ("D_Scooptop", "D_Squaretop"))


def _tank(D, poses, who):
    return Look(f"{who}_tank", (2048, 2048), {"D_Twotier": ruffle_mini(D, poses, 2, False)[0], "D_Tank": tank_top(D)})


def _gym(D, poses, who):
    return Look(f"{who}_gym", (2048, 2048), {"D_Crop": gym.crop(D), "D_Runshorts": gym.running_shorts(D, poses, CLOSE), "D_Jerseyshorts": gym.jersey_shorts(D, poses, CLOSE)},
                [("D_Crop", "D_Runshorts"), ("D_Crop", "D_Jerseyshorts")], ("D_Runshorts", "D_Jerseyshorts"))


def _tubes(D, poses, who):
    """The strapless band top (the owner, 26 December), for day and for the water: one high, nearly level edge over the whole chest and under the arms, plain and lined."""
    return Look(f"{who}_tubes", (2048, 1024), {"D_Bandtop": [tops.tube(D, gathered=0.0, over=0.027, under=0.021, turn=(0.98, 1.50), poses=tops.raised(D, poses["Stand"]) | {n: poses[n] for n in ("Stand", "Sit", "Walk 0", "Walk 6", *[k for k in poses if k.startswith(("Dance_reel", "Dance_candle", "Dance_two"))][::8])})[0]]})


LOOKS = {"tubes": _tubes, "ruffle": _ruffle, "tank": _tank, "gym": _gym, "swim": _swim, "swimtops": _swimtops, "trainers": _trainers}
