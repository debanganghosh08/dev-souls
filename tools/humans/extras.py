"""What is tied, pinned and laid over the women's dresses (tools/build_women.py): laced bodices, girdles, sashes, cords and
chains, shawls and capelets, fur, ribbons, circlet, veil, and hair that is put up. Metres, y up, facing +z."""
import cuts
import lined
import numpy as np
import plate
import skirts
from cuts import TILE, Piece, sew
from tailor import ease

PI2 = 2 * np.pi


def one(form, bone, n):
    w = np.zeros((n, len(form.bones)))
    w[:, form.ix[bone]] = 1
    return w


def grid(p, uv, w, along=None, dist=None, hang=None, flip=False):
    n, c = p.shape[:2]
    i = np.arange(n * c).reshape(n, c)
    q, b, d, e = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]
    t = np.concatenate([np.stack([q, d, b], -1).reshape(-1, 3), np.stack([b, d, e], -1).reshape(-1, 3)])
    f = lambda a: None if a is None else np.asarray(a, float).reshape(n * c, *np.shape(a)[2:])
    return Piece(p.reshape(-1, 3), t[:, ::-1] if flip else t, np.asarray(uv, float).reshape(-1, 2), w, f(along), f(dist), f(hang))


def cord(form, path, radius, sides=6, weights=None, twist=0.0, tile=1.0):
    """A tube along a path; `radius` a number or one for each point."""
    path = np.asarray(path, float)
    r = np.broadcast_to(np.asarray(radius, float), len(path))
    tan = np.gradient(path, axis=0)
    tan /= np.maximum(np.linalg.norm(tan, axis=1, keepdims=True), 1e-9)
    ref = np.array([0.0, 1.0, 0.0]) if np.abs(tan[:, 1]).mean() < 0.7 else np.array([0.0, 0.0, 1.0])
    a = np.cross(tan, ref)
    a /= np.maximum(np.linalg.norm(a, axis=1, keepdims=True), 1e-9)
    b = np.cross(tan, a)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    q = np.linspace(0, PI2, sides + 1)
    ang = q[None] + twist * run[:, None]
    p = path[:, None] + r[:, None, None] * (np.cos(ang)[..., None] * a[:, None] + np.sin(ang)[..., None] * b[:, None])
    uv = np.stack([np.tile(q / PI2 * 0.12 * tile, (len(path), 1)), np.tile(run[:, None] / TILE * tile, (1, sides + 1))], -1)
    w = form.nearest(p.reshape(-1, 3)) if weights is None else np.repeat(weights, sides + 1, 0)
    tube = grid(p, uv, w)
    if (tube.normals * (p - path[:, None]).reshape(-1, 3)).sum() < 0:  # its outside is out, whichever way the path runs
        tube.tris = tube.tris[:, ::-1]
        tube.smooth()
    return tube


def lying(form, piece, radius):
    """A whole piece that goes with the skirt under it."""
    piece.weights, piece.hang = skirts.follow(form, piece.verts, radius)
    return piece


def girth(form, y, th, out):
    r = form.look(form.cloth, np.full_like(th, y), th) + out
    return np.stack([r * np.sin(th), np.full_like(th, y), form.middle(y) + r * np.cos(th)], 1)


def bodice(form, few):
    """Boned, laced in front over a hand's breadth of linen."""
    p = form.draped(0.012, 14)
    th, r = form.polar(p)  # below the waist it lies over the pleats, not among them
    r = r + np.clip(form.look(form.over, p[:, 1], th) + 0.005 - r, 0, None) * ease(form.waist + 0.03, form.waist, p[:, 1])
    p = np.stack([r * np.sin(th), p[:, 1], form.middle(p[:, 1]) + r * np.cos(th)], 1)
    f, along = cuts.neckline(form, "bodice")
    p = form.hug(p, f, 0.0090)
    v = form.v
    y = p[:, 1]
    front = v[:, 2] > form.middle(v[:, 1])
    gap = 0.013 + 0.030 * ease(form.waist + 0.02, form.bust + 0.06, y)
    slit = np.where(front, np.abs(p[:, 0]) - gap, 9.0)
    foot = form.waist - 0.058 - 0.045 * ease(0.09, 0.0, np.abs(v[:, 0])) * front
    a = {"verts": p, "weights": form.on, "along": np.where(slit < f, y, along), "f0": f, "f1": slit, "f2": (0.50 - form.armhole) * 0.1, "f3": y - foot}
    a["dist"] = np.minimum(np.minimum(f, slit), np.where(np.abs(a["f2"]) < 9, a["f2"] * 2.5, 9))
    tris = form.tris
    for k in ("f0", "f1", "f2", "f3"):
        a, tris = cuts.clip(a, tris, a[k])
    a["dist"] = np.minimum(a["dist"], a["f3"])
    th = form.polar(a["verts"])[0]
    keep, tris, uv = cuts.wrapped({k: a[k] for k in ("verts", "weights", "along", "dist")}, tris, th, 0.17 / TILE, a["verts"][:, 1] / TILE)
    cloth = lined.thinned(Piece(keep["verts"], tris, uv, keep["weights"], keep["along"], np.clip(keep["dist"], 0, 1)), few, cuts.lip, (1.0,), lined.asked(form))
    # the lace, crossing from hole to hole
    ys = np.linspace(form.waist - 0.03, 1.40, 7)
    front_z = lambda x, q: form.middle(q) + max(form.look(form.cloth, np.array([q]), np.array([np.arcsin(np.clip(x / 0.16, -1, 1))]))[0], form.look(form.over, np.array([q]), np.array([0.0]))[0] - 0.006) * np.cos(np.arcsin(np.clip(x / 0.16, -1, 1))) + 0.016
    half = lambda q: 0.024 + 0.030 * ease(form.waist + 0.02, form.bust + 0.06, q)
    laces = []
    for k in range(len(ys) - 1):
        for s in (1, -1):
            a0, b0 = np.array([s * half(ys[k]), ys[k], 0]), np.array([-s * half(ys[k + 1]), ys[k + 1], 0])
            line = a0[None] * (1 - np.linspace(0, 1, 5))[:, None] + b0[None] * np.linspace(0, 1, 5)[:, None]
            line[:, 2] = [front_z(x, q) for x, q in line[:, :2]]
            line[2, 2] += 0.002 * s
            laces.append(cord(form, line, 0.0026, 4))
            laces[-1].dist = laces[-1].dist * 0 + 0.022  # a lace is all edge
    return sew(cloth, *laces)


def band(form, low, high, out, cols=61, rows=5, wave=None, puff=0.004, gap=0.0, open_=0.0):
    """Cloth or leather bound round the waist."""
    th = np.linspace(-np.pi + open_, np.pi - open_, cols)
    s = np.linspace(0, 1, rows)
    lo, hi = (low(th) if callable(low) else np.full(cols, low)), (high(th) if callable(high) else np.full(cols, high))
    s = np.concatenate([[0], s, [1]])
    dent = np.concatenate([[-0.007], np.sin(np.linspace(0.25, np.pi - 0.25, rows)) * puff, [-0.007]])
    y = hi[None] + (lo - hi)[None] * s[:, None]
    t = np.tile(th, (len(s), 1))
    r = np.maximum(form.look(form.cloth, y, t) + out, form.look(form.over, y, t) + 0.006) + dent[:, None]
    if wave is not None:
        r = r + wave(t, s[:, None])
    r[1:-1] = np.maximum(r[1:-1], (np.roll(r[1:-1], 1, 1) + np.roll(r[1:-1], -1, 1)) / 2 * (open_ == 0) + r[1:-1] * (open_ != 0))
    p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
    dist = np.minimum(hi - y, y - lo)
    return grid(p, np.stack([t * 0.17 / TILE, y / TILE], -1), form.nearest(p.reshape(-1, 3)), t * 0.17, np.clip(dist, 0, 1))


def girdle(form):
    """A wide leather waist, laced in front."""
    w = form.waist
    body = band(form, lambda t: w - 0.050 - 0.030 * np.exp(-(t / 0.35) ** 2), lambda t: w + 0.055 + 0.030 * np.exp(-(t / 0.30) ** 2), 0.021, puff=0.002)
    laces = []
    ys = np.linspace(w - 0.055, w + 0.065, 6)
    z = lambda x, q: form.middle(q) + max(form.look(form.cloth, np.array([q]), np.array([x / 0.13]))[0] + 0.027, form.look(form.over, np.array([q]), np.array([x / 0.13]))[0] + 0.012)
    for k in range(5):
        for s in (1, -1):
            line = np.array([[s * 0.020 * (1 - 2 * f), ys[k] + (ys[k + 1] - ys[k]) * f, 0] for f in np.linspace(0, 1, 4)])
            line[:, 2] = [z(x, q) + 0.0012 * s for x, q in line[:, :2]]
            laces.append(cord(form, line, 0.0024, 4))
    return sew(body, *laces)


def tail(form, x, top, length, wide, z_out, radius, seed=0, cols=7, rows=8, spread=0.25):
    """The hanging end of a sash or a ribbon."""
    th = np.arcsin(np.clip(x / 0.17, -1, 1))
    s = np.linspace(-1, 1, cols)
    y = np.linspace(top, top - length, rows)
    p = np.zeros((rows, cols, 3))
    for i, q in enumerate(y):
        f = i / (rows - 1)
        r = max(radius(np.array([q]), np.array([th]))[0], 0.05) + z_out
        half = wide * (0.62 + 0.38 * ease(0, 0.3, f)) * (1 + spread * f)
        c = np.array([r * np.sin(th), q, form.middle(q) + r * np.cos(th)])
        side = np.array([np.cos(th), 0, -np.sin(th)])
        out = np.array([np.sin(th), 0, np.cos(th)])
        p[i] = c + side * (s * half)[:, None] + out * (0.006 * np.sin(s * 4.2 + seed + 2.2 * f))[:, None]
    p[-1, :, 1] -= 0.02 * np.abs(s)
    uv = np.stack([np.tile(s * wide / TILE, (rows, 1)), np.tile(y[:, None] / TILE, (1, cols))], -1)
    piece = grid(p, uv, one(form, "Body", rows * cols), np.tile(s * wide, (rows, 1)), np.tile((y - y[-1])[:, None], (1, cols)))
    return lying(form, piece, radius)


def sash(form, radius):
    w = form.waist
    wrap = band(form, lambda t: w - 0.030 - 0.010 * np.sin(t + 0.6), lambda t: w + 0.040 - 0.010 * np.sin(t + 0.6), 0.021, rows=8, puff=0.007,
                wave=lambda t, s: 0.0032 * np.sin(s * 19 + 1.3 * np.sin(t * 2)))
    knot_at = np.array([0.085, w - 0.004, 0.0])
    th = np.arcsin(0.085 / 0.17)
    knot_at[2] = form.middle(w) + form.look(form.cloth, np.array([w]), np.array([th]))[0] * np.cos(th) + 0.034
    q = np.linspace(0, PI2, 9)
    ring = np.linspace(0, np.pi, 7)
    ball = knot_at + np.stack([0.026 * np.sin(ring)[:, None] * np.cos(q)[None], np.tile(0.030 * np.cos(ring)[:, None], (1, 9)), 0.018 * np.sin(ring)[:, None] * np.sin(q)[None]], -1)
    knot = grid(ball, np.stack([np.tile(q * 0.02, (7, 1)), np.tile(ring[:, None] * 0.03, (1, 9))], -1), form.nearest(ball.reshape(-1, 3)), flip=True)
    return sew(wrap, knot, tail(form, 0.075, w - 0.010, 0.56, 0.036, 0.022, radius, 1), tail(form, 0.105, w - 0.012, 0.44, 0.032, 0.026, radius, 3))


def rope(form, radius):
    """A monk's cord, knotted, with two ends."""
    w = form.waist
    th = np.linspace(-np.pi, np.pi, 49)
    loop = girth(form, w, th, 0.024)
    loop[:, 1] += -0.012 * np.cos(th)
    parts = [cord(form, loop, 0.0085, 6)]
    for x, ln, seed in ((0.030, 0.58, 0), (0.058, 0.48, 1)):
        y = np.linspace(w - 0.012, w - ln, 12)
        r = np.array([radius(np.array([q]), np.array([x / 0.17]))[0] for q in y]) + 0.018
        path = np.stack([x + 0.010 * np.sin(np.linspace(0, 2 + seed, 12)), y, form.middle(y) + r * np.cos(x / 0.17)], 1)
        thick = np.full(12, 0.0075)
        thick[-3:] = [0.013, 0.012, 0.015]
        parts.append(lying(form, cord(form, path, thick, 6), radius))
    return sew(*parts)


def chain(form, radius):
    """A girdle of links low on the hips, one end hanging in front to the knee."""
    w = form.waist - 0.045
    th = np.linspace(-np.pi, np.pi, 53)
    loop = np.array([[*q] for q in girth(form, w, th, 0.026)])
    drop = 0.075 * np.exp(-(th / 0.9) ** 2)
    loop[:, 1] -= drop
    r = np.array([radius(np.array([y]), np.array([t]))[0] for y, t in zip(loop[:, 1], th)]) + 0.010
    loop[:, 0], loop[:, 2] = r * np.sin(th), form.middle(loop[:, 1]) + r * np.cos(th)
    size = 0.0085 + 0.0035 * np.cos(np.arange(53) * np.pi)
    parts = [cord(form, loop, size, 5)]
    top = loop[26]
    y = np.linspace(top[1], top[1] - 0.44, 25)
    z = np.maximum.accumulate(form.middle(y) + np.array([radius(np.array([q]), np.array([0.0]))[0] for q in y]) + 0.010)
    size = 0.0075 + 0.0035 * np.cos(np.arange(25) * np.pi)
    size[-3:] = [0.010, 0.017, 0.004]
    parts.append(lying(form, cord(form, np.stack([np.zeros(25), y, z], 1), size, 5), radius))
    return sew(*parts)


def shoulders(form, out, hem, neck=0.092, rows=9, cols=73, front_gap=0.0, folds_=0.004, count=11, seed=3, arms=1.0, over=None):
    """Cloth laid over neck, shoulders and upper arms. `hem(th)`: how low it reaches at each side."""
    v = form.v if over is None else np.concatenate([form.v, over])
    k = (v[:, 1] > 1.0) & (v[:, 1] < 1.62) & (np.abs(v[:, 0]) < 0.335 * arms)
    pts = v[k]
    th = np.linspace(-np.pi, np.pi, cols)
    c = np.array([0.0, form.joints["Neck"][2] + 0.005])
    ys = np.arange(1.02, 1.60, 0.015)
    table = np.array([plate.reach(pts[np.abs(pts[:, 1] - y) < 0.016][:, [0, 2]], c, th) for y in ys])
    table = plate.calm(np.maximum.accumulate(table[::-1], 0)[::-1], 5) + out
    # over the shoulders the height is what the angle leaves open: walk down each column by length
    neck_y = 1.592
    lines = []
    # behind, a flat back lies nearer than the opening is wide: there the opening is drawn in to it
    ring = plate.calm(np.clip(table[np.abs(ys - 1.44).argmin()] - 0.014, 0.066, neck)[None].repeat(3, 0), 4)[1]
    for j, t in enumerate(th):
        q = np.concatenate([[[ring[j], neck_y + 0.008]], [[table[i, j], ys[i]] for i in range(len(ys) - 1, -1, -1) if table[i, j] > ring[j] + 0.004]])
        lines.append(q)
    h = np.array([hem(t) for t in th])
    p = np.zeros((rows, cols, 3))
    for j, q in enumerate(lines):
        q = q[q[:, 1] >= h[j] - 0.02]
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
        s = np.linspace(0, run[-1], rows)
        rad, y = np.interp(s, run, q[:, 0]), np.interp(s, run, q[:, 1])
        f = np.linspace(0, 1, rows)
        rad = rad + folds_ * f * (1 + np.sin(count * th[j] + seed + 0.8 * np.sin(2 * th[j]))) + 0.006 * f
        p[:, j] = np.stack([c[0] + rad * np.sin(th[j]), y, c[1] + rad * np.cos(th[j])], 1)
    for _ in range(2):  # all the way round: the two ends meet behind
        q = p[:, :-1]
        q[1:-1] = 0.5 * q[1:-1] + 0.125 * (q[:-2] + q[2:] + np.roll(q, 1, 1)[1:-1] + np.roll(q, -1, 1)[1:-1])
        q[[0, -1]] = 0.5 * q[[0, -1]] + 0.25 * (np.roll(q, 1, 1) + np.roll(q, -1, 1))[[0, -1]]
        p[:, -1] = p[:, 0]
    down = np.concatenate([np.zeros((1, cols)), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    uv = np.stack([np.tile(th / PI2 * 3, (rows, 1)), -down / TILE], -1)
    flat = p.reshape(-1, 3)
    w = form.nearest(flat, False, 10)
    # cloth over an arm goes half with it
    arm = [form.ix[f"{b}.{s}"] for b in ("UpperArm", "LowerArm") for s in "LR"]
    share = w[:, arm].sum(1, keepdims=True)
    chest = np.zeros_like(w)
    chest[:, form.ix["Chest"]] = 1
    w = w * (1 - 0.45 * share) + chest * 0.45 * share
    piece = grid(p, uv, w, np.tile(th * 0.24, (rows, 1)), np.clip(down[-1:] - down, 0, 1))
    if front_gap:
        t = np.abs(np.tile(th, rows))
        d = (t - front_gap) * 0.2
        a, tris = cuts.clip({"verts": piece.verts, "uvs": piece.uvs, "weights": piece.weights, "along": piece.along, "dist": np.minimum(piece.dist, np.clip(d, 0, 1)), "d": d}, piece.tris, d)
        piece = Piece(a["verts"], tris, a["uvs"], a["weights"], a["along"], a["dist"])
    return piece


def shawl(form, over=None):
    """A knitted triangle: its point behind, its ends crossed on the breast."""
    low = lambda t: 1.36 - 0.26 * np.exp(-((np.abs(t) - np.pi) / 0.95) ** 2) - 0.10 * np.exp(-(t / 0.42) ** 2) + 0.015 * np.sin(9 * t)
    return shoulders(form, 0.016, low, 0.105, 11, 73, 0.0, 0.004, 7, 5, over=over)


def capelet(form, over=None):
    return shoulders(form, 0.019, lambda t: 1.262 - 0.035 * np.cos(t) + 0.01 * np.sin(4 * t), 0.090, 10, 73, 0.10, 0.005, 13, 2, over=over)


def roll(form, path, radius, seed, weights=None, sides=9):
    """A roll of fur: lumpy, never the same twice round."""
    rng = np.random.default_rng(seed)
    piece = cord(form, path, radius, sides, weights, 0.0, 2.0)
    m = piece.place.max() + 1
    bump = rng.normal(0, 1, m)[piece.place]
    piece.verts = piece.verts + piece.normals * (bump * 0.0035 + 0.001)[:, None]
    piece.smooth()
    return piece


def fur(form):
    """Collar, cuffs and hem line of a winter dress."""
    th = np.linspace(-np.pi - 0.16, np.pi + 0.16, 47)  # its ends lie in each other behind
    c = np.array([0.0, form.joints["Neck"][2] + 0.004])
    neck = form.v[(np.abs(form.v[:, 1] - 1.612) < 0.012) & (np.abs(form.v[:, 0]) < 0.10) & (form.v[:, 2] < 0.10)]
    r = plate.calm(plate.reach(neck[:, [0, 2]], c, th)[None].repeat(3, 0), 6)[1] + 0.036
    r = np.clip(r, 0.085, 0.130)
    y = 1.604 - 0.072 * np.exp(-(th / 0.75) ** 2) - 0.008 * np.sin(th) ** 2
    path = np.stack([r * np.sin(th), y, c[1] + (r + 0.034 * np.exp(-(th / 0.7) ** 2)) * np.cos(th)], 1)
    parts = [roll(form, path, 0.030, 1, sides=10)]
    for side in "LR":
        el, wr = form.joints[f"LowerArm.{side}"], form.joints[f"Wrist.{side}"]
        ln, into, back = plate.limb(el, wr)
        near = into(form.v[np.linalg.norm(form.v - (el + (wr - el) * 0.93), axis=1) < 0.06])
        mid = near[:, [0, 2]].mean(0)
        q = np.linspace(-np.pi, np.pi, 19)
        rr = plate.reach(near[:, [0, 2]], mid, q).mean() + 0.013
        loop = back(np.stack([mid[0] + rr * np.sin(q), np.full(19, ln * 0.93), mid[1] + rr * np.cos(q)], 1))
        parts.append(roll(form, loop, 0.021, 5, np.repeat(form.nearest((el + (wr - el) * 0.9)[None], False, 12), 19, 0), 8))
    return sew(*parts)


def ribbons(form, radius):
    """Narrow ribbons from the girdle, all round."""
    out = []
    for k, x in enumerate((-0.155, -0.12, -0.085, 0.10, 0.135, 0.16)):
        out.append(tail(form, x, form.waist - 0.004, 0.46 + 0.10 * ((k * 7) % 3) / 2, 0.0125, 0.027, radius, k * 1.7, 3, 9, 0.0))
    return sew(*out)


def circlet(form, head, brow):
    """A thin ring of metal over the hair, a point over the brow with a stone in it."""
    p = head[np.abs(head[:, 1] - brow) < 0.02]
    mid = np.array([0.0, (p[:, 2].max() + p[:, 2].min()) / 2])
    th = np.linspace(-np.pi, np.pi, 57)
    r = plate.calm(plate.reach(p[:, [0, 2]], mid, th)[None].repeat(3, 0), 3)[1] + 0.0035
    up = 0.012 * np.exp(-(th / 0.16) ** 2) + 0.004 * np.abs(np.sin(6 * th)) + 0.010 * ease(1.2, 2.8, np.abs(th))
    rows = []
    for q, y in ((-0.003, -0.0045), (0.0012, -0.0045), (0.0024, 0.0), (0.0012, 0.0050), (-0.003, 0.0050)):
        h = np.where(y > 0, y + up, y + 0.010 * ease(1.2, 2.8, np.abs(th)))
        rows.append(np.stack([mid[0] + (r + q) * np.sin(th), brow + h, mid[1] + (r + q) * np.cos(th)], 1))
    g = np.stack(rows)
    ring = grid(g, np.stack([np.tile(th * 0.1 / TILE, (5, 1)), np.tile(np.linspace(0, 0.02, 5)[:, None], (1, 57))], -1), one(form, "Head", 5 * 57), flip=True)
    q, a = np.linspace(0, PI2, 9), np.linspace(0, np.pi, 5)
    at = np.array([0.0, brow + 0.004, mid[1] + r[28] + 0.003])
    ball = at + np.stack([0.0065 * np.sin(a)[:, None] * np.cos(q), np.tile(0.0085 * np.cos(a)[:, None], (1, 9)), 0.005 * np.sin(a)[:, None] * np.sin(q)], -1)
    stone = grid(ball, np.zeros((5, 9, 2)) + 0.4, one(form, "Head", 45), dist=np.zeros((5, 9)), flip=True)
    return sew(ring, stone)


def veil(form, head, brow, over=None):
    """Fine cloth from the crown down over hair and shoulders (`over`: what is worn there), open round the face."""
    h = form.joints["Head"]
    top = head[:, 1].max()
    mid = np.array([0.0, (head[:, 2].max() + head[:, 2].min()) / 2])
    gap = lambda y: 0.86 + 0.16 * ease(brow, h[1] - 0.06, y) + 0.35 * ease(h[1] - 0.08, 1.40, y)
    cols, s = 45, np.linspace(-1, 1, 45)
    body = form.v if over is None else np.concatenate([form.v, over])
    body = body[(body[:, 1] > 1.15) & (np.abs(body[:, 0]) < 0.24)]
    every = np.concatenate([head, body])
    ys = np.concatenate([np.linspace(top - 0.045, h[1] - 0.02, 7), np.linspace(h[1] - 0.07, 1.20, 9)])
    th = np.linspace(-np.pi, np.pi, 73)
    back = th * 1.0
    tab, last = [], None
    for y in ys:
        near = every[np.abs(every[:, 1] - y) < 0.022][:, [0, 2]]
        r = plate.reach(near, mid, th) if len(near) > 6 else last
        last = r if last is None else np.maximum(r, last * 0.985)
        tab.append(last)
    tab = plate.calm(np.array(tab), 3) + 0.012
    rows = []
    for q in np.linspace(0, np.pi / 2, 6)[:-1]:  # the crown
        rows.append((top + 0.013 - (0.058) * (1 - np.cos(q)), np.sin(q)))
    p, uv, run = [], [], 0.0
    for y, f in rows:
        t = np.pi + s * (np.pi - gap(brow) * (0.4 + 0.6 * f))
        r = np.interp(np.mod(t + np.pi, PI2) - np.pi, th, tab[0]) * f
        p.append(np.stack([r * np.sin(t), np.full(cols, y), mid[1] + r * np.cos(t)], 1))
    for i, y in enumerate(ys):
        t = np.pi + s * (np.pi - gap(y))
        r = np.interp(np.mod(t + np.pi, PI2) - np.pi, th, tab[i])
        k = ease(h[1], 1.25, y)
        r = r + 0.013 * k * (np.sin(s * 15 + 0.7) * 0.6 + np.sin(s * 26) * 0.3 + 0.4)
        p.append(np.stack([r * np.sin(t), np.full(cols, y), mid[1] + r * np.cos(t)], 1))
    p = np.array(p)
    down = np.concatenate([np.zeros((1, cols)), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    flat = p.reshape(-1, 3)
    w = np.zeros((len(flat), len(form.bones)))
    k = ease(h[1] - 0.02, 1.42, flat[:, 1])
    w[:, form.ix["Head"]], w[:, form.ix["Chest"]] = 1 - k, k
    edge = np.minimum(down[-1:] - down, (1 - np.abs(s))[None] * 0.45)
    return grid(p, np.stack([np.tile(s * 0.45 / TILE, (len(p), 1)), -down / TILE], -1), w, np.where(edge < (1 - np.abs(s))[None] * 0.45, s[None] * 0.4, down), np.clip(edge, 0, 1))
