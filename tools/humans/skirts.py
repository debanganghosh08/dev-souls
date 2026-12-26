"""Skirts, robes, aprons and everything else that hangs, for the women of tools/build_women.py. A skirt is a net round the
hips: columns are its folds, rows its height. Down to about the knee it goes with the thighs; what is lower is not skinned
at all but hung, by the shader, from the knee-high ring it is sewn to (`hang`, human_dress.gdshader), so that a stride does
not turn it inside out and somebody who sits has a lap and not a bell (pin()). Front and back share their weights by x alone, so
the front can never overtake the back."""
import cuts
import numpy as np
from cuts import TILE, Piece, sew
from tailor import ease

KNEE = 0.567


def folds(th, count, seed=0, sharp=0.75):
    """How far the cloth stands out or in, -1..1, round the hips. It repeats, so the seam closes."""
    rng = np.random.default_rng(seed)
    warp = sum(rng.uniform(0.10, 0.32) / k * np.sin(k * th + rng.uniform(0, 6.28)) for k in (1, 2, 3))
    w = np.sin(count * th + count * warp * 0.35 + rng.uniform(0, 6.28))
    w = np.sign(w) * np.abs(w) ** sharp
    slow = 0.75 + 0.25 * np.sin(3 * th + rng.uniform(0, 6.28)) * np.sin(2 * th + 1.0)
    return w * slow


def leg_weights(form, p):
    """Hips above, thighs below; left and right by x alone."""
    y = p[:, 1]
    w = np.zeros((len(p), len(form.bones)))
    leg = ease(1.05, 0.70, y)
    left = ease(-0.16, 0.16, p[:, 0])
    w[:, form.ix["UpperLeg.L"]], w[:, form.ix["UpperLeg.R"]], w[:, form.ix["Body"]] = leg * left, leg * (1 - left), 1 - leg
    k = ease(1.02, 1.13, y)[:, None]
    return w * (1 - k) + (form.nearest(p) * k if k.max() > 0 else 0)


def held(th):
    """The height of the ring a skirt hangs from: under the kneecap in front, above the hollow of the knee behind."""
    return KNEE + 0.035 - 0.095 * np.cos(th)


def pin(form, p, a):
    """`a`: the point of the skirt that p hangs from (p itself above the ring). It is held further in, at the thigh, so that
    the lap of somebody sitting is no higher than her legs. -> weights, hang"""
    shape, p, a = np.shape(p), np.reshape(p, (-1, 3)), np.reshape(a, (-1, 3))
    c = form.middle(a[:, 1])
    t, far = np.arctan2(a[:, 0], a[:, 2] - c), np.hypot(a[:, 0], a[:, 2] - c)
    k = ease(1.04, 0.86, a[:, 1]) * 0.92
    near = far - np.clip(far - form.look(form.cloth, a[:, 1], t) - 0.018, 0, None) * k
    at = np.stack([near * np.sin(t), a[:, 1], c + near * np.cos(t)], 1)
    return leg_weights(form, at), (p - at).reshape(shape)


def net(form, th, rows, radius, hem_dist=None, turns=None):
    """`rows`: heights (R, C). `radius(y, th)` -> r. Hangs what is below the ring of held()."""
    y = np.asarray(rows, float)
    t = np.broadcast_to(th, y.shape)
    r = radius(y, t)
    p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
    ring = np.minimum(held(t), y.max(0))
    rr = radius(ring, t)
    a = np.stack([rr * np.sin(t), ring, form.middle(ring) + rr * np.cos(t)], -1)
    low = (y < ring - 1e-4) & (y.min(0) < ring - 0.05)
    w, hang = pin(form, p, np.where(low[..., None], a, p))
    girth = turns if turns is not None else max(1.0, round(2 * np.pi * float(np.median(r[-1])) / TILE))
    down = np.concatenate([np.zeros((1, y.shape[1])), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    top_v = y[0].mean() / TILE
    uv = np.stack([t / (2 * np.pi) * girth, top_v - down / TILE], -1)
    dist = down[-1:] - down if hem_dist is None else hem_dist(y, t, down)
    along = t / (2 * np.pi) * girth * TILE
    n, c = y.shape
    i = np.arange(n * c).reshape(n, c)
    q, b, d, e = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]
    tris = np.concatenate([np.stack([q, d, b], -1).reshape(-1, 3), np.stack([b, d, e], -1).reshape(-1, 3)])
    return Piece(p.reshape(-1, 3), tris, uv.reshape(-1, 2), w, along.reshape(-1), np.clip(dist, 0, 1).reshape(-1), hang.reshape(-1, 3))


def bell(form, top, slack, flare, sides=1.0, back=1.25, power=1.15, start=None, table=None, lift=0.0):
    """radius(y, th) of a skirt without its folds: on the hull of hips and thighs, then out by `flare` metres a metre."""
    table = form.cloth if table is None else table
    ys = np.arange(0.10, 1.50, 0.01)
    grid = np.array([form.look(table, y, cuts.TH) for y in ys])
    k = ys <= top + 0.005
    r = grid.copy()
    # downwards it never comes back in
    r[k] = np.maximum.accumulate(r[k][::-1], 0)[::-1]
    start = top if start is None else start
    waist = r[np.searchsorted(ys, top) - 1]
    way = 1 + (back - 1) * ease(0.9, 2.6, np.abs(cuts.TH)) + (sides - 1) * np.sin(cuts.TH) ** 2
    way = way * (0.52 + 0.40 * np.sin(cuts.TH) ** 2)  # it falls from the hip: less before and behind than to the sides
    out = np.array([waist + flare * way * np.maximum(start - y, 0) ** (power + 0.25) for y in ys])
    r = np.where(k[:, None], np.maximum(r, out), r)
    for _ in range(6):
        r[1:-1] = (r[:-2] + 2 * r[1:-1] + r[2:]) / 4
        r[:, 1:-1] = (r[:, :-2] + 2 * r[:, 1:-1] + r[:, 2:]) / 4
        r[:, 0] = r[:, -1] = (r[:, 1] + r[:, -2]) / 2

    def at(y, th):
        i = np.clip((y - ys[0]) / 0.01, 0, len(ys) - 1.001)
        j = np.clip(np.mod(th + np.pi, 2 * np.pi) / (2 * np.pi) * (len(cuts.TH) - 1), 0, len(cuts.TH) - 1.001)
        a, b, f, g = i.astype(int), j.astype(int), i % 1, j % 1
        return (r[a, b] * (1 - f) + r[a + 1, b] * f) * (1 - g) + (r[a, b + 1] * (1 - f) + r[a + 1, b + 1] * f) * g + slack * ease(top, top - 0.05, y) + lift
    return at


def heights(form, top, hem, th, upper=7, lower=5):
    """Rows from the waist to the ring and on to the hem (a number or a height for every column)."""
    hem = np.broadcast_to(np.asarray(hem, float), th.shape)
    ring = held(th)
    if (hem > ring - 0.06).all():
        s = np.linspace(0, 1, upper + 1)[:, None] ** 1.15
        return top + (hem - top)[None] * s
    ring = np.maximum(ring, hem + 0.02)
    s, q = np.linspace(0, 1, upper + 1)[:, None] ** 1.1, np.linspace(0, 1, lower + 1)[1:, None]
    return np.concatenate([top + (ring - top)[None] * s, ring + (hem - ring)[None] * q])


def skirt(form, hem, flare, count, deep, cols, seed=1, top=None, slack=0.010, back=1.25, sides=1.0, th=None, lift=0.0, upper=7, lower=5, power=1.15, body=None, sharp=0.75, gather=0.0025, dist=None, soft=None, turns=None):
    top = form.waist + 0.012 if top is None else top
    th = np.linspace(-np.pi, np.pi, cols) if th is None else th
    base = body or bell(form, top, slack, flare, sides, back, power)

    def radius(y, t):
        k = np.clip((top - y) / (top - 0.05), 0, 1)
        amp = gather + deep * k ** 0.85
        if soft is not None:
            amp = amp * soft(t)
        return base(y, t) + amp * (folds(t, count, seed, sharp) + 0.25) + lift
    rows = heights(form, top, hem(th) if callable(hem) else hem, th, upper, lower)
    return net(form, th, rows, radius, hem_dist=dist, turns=turns), radius


def follow(form, p, radius):
    """What lies on a skirt goes with it: -> weights and hang for points that belong to the skirt under them."""
    th = np.arctan2(p[:, 0], p[:, 2] - form.middle(p[:, 1]))
    ring = held(th)
    out = np.hypot(p[:, 0], p[:, 2] - form.middle(p[:, 1])) - radius(p[:, 1], th)
    r = radius(ring, th) + out
    a = np.stack([r * np.sin(th), ring, form.middle(ring) + r * np.cos(th)], 1)
    low = p[:, 1] < ring - 1e-4
    return pin(form, p, np.where(low[:, None], a, p))


def tiers(form, hem, steps, cols, seed):
    """Three flounces, each gathered to the one above it."""
    top = form.waist + 0.012
    base = bell(form, top, 0.012, 0.30, back=1.15)
    marks = [top] + list(steps) + [hem]
    th = np.linspace(-np.pi, np.pi, cols)
    out = []
    for k in range(len(marks) - 1):
        a, b = marks[k] + (0.012 if k else 0.0), marks[k + 1]

        def radius(y, t, k=k, a=a, b=b):
            s = np.clip((a - y) / (a - b), 0, 1)
            lo = base(np.full_like(y, a), t) * (1 - s) + base(np.full_like(y, b), t) * s
            w = folds(t, 13 + 5 * k, seed + k, 0.8)
            return lo + 0.006 * (k > 0) + (0.030 + 0.006 * k) * s ** 0.7 + (0.003 + (0.010 + 0.005 * k) * s ** 0.8) * (w + 0.3)
        ring = held(th)
        inside = (ring < a - 0.03) & (ring > b + 0.03)
        if inside.all():
            rows = np.concatenate([a + (ring - a)[None] * np.linspace(0, 1, 4)[:, None], ring + (b - ring)[None] * np.linspace(0, 1, 4)[1:, None]])
        else:
            rows = np.repeat(np.linspace(a, b, 6)[:, None], cols, 1)
        piece = net_from(form, th, rows, radius, base, top)
        out.append(piece)
    return sew(*out)


def net_from(form, th, rows, radius, base, top):
    """net(), but a flounce below the knee hangs from the ring of the whole skirt, not from its own top."""
    y = np.asarray(rows, float)
    piece = net(form, th, y, radius)
    t = np.broadcast_to(th, y.shape).reshape(-1)
    ring = held(t)
    p = piece.verts
    rr = base(ring, t) + 0.03
    a = np.stack([rr * np.sin(t), ring, form.middle(ring) + rr * np.cos(t)], 1)
    low = p[:, 1] < ring - 1e-4
    piece.weights, piece.hang = pin(form, p, np.where(low[:, None], a, p))
    return piece


def open_front(form, hem, flare, count, deep, cols, seed, under, gap=(0.10, 0.62), lift=0.012, back=1.35, train=0.0, slack=0.014):
    """An overskirt that parts in front and shows what is under it."""
    top = form.waist + 0.014
    base = bell(form, top, slack, flare, back=back)
    s = np.linspace(-1, 1, cols)
    wide = lambda y: gap[0] + (gap[1] - gap[0]) * np.clip((top - y) / (top - hem), 0, 1) ** 0.9

    def make(y, u):
        return np.pi + u * (np.pi - wide(y))  # u = -1..1 runs from the left edge round the back to the right
    hems = np.full(cols, hem)
    th0 = np.pi + s * (np.pi - wide(np.full(cols, (top + hem) / 2)))
    rows = heights(form, top, hems, np.where(th0 > np.pi, th0 - 2 * np.pi, th0))
    t = make(rows, np.broadcast_to(s, rows.shape))

    def radius(y, q):
        k = np.clip((top - y) / (top - 0.05), 0, 1)
        own = base(y, q) + (0.0025 + deep * k ** 0.85) * (folds(q, count, seed) + 0.25)
        if under is not None:
            own = np.maximum(own, under(y, q) + 0.004)
        return own + lift * ease(top, top - 0.08, y)
    edge = lambda y, q, down: np.minimum(down[-1:] - down, (1 - np.abs(np.broadcast_to(s, y.shape))) * (np.pi - wide(y)) * 0.30)
    return net(form, t, rows, radius, hem_dist=edge)


def wrap(form, flare, count, deep, cols, seed):
    """Laid round and over itself; the free edge falls slantwise across the front."""
    top = form.waist + 0.014
    base = bell(form, top, 0.012, flare, back=1.15)
    s = np.linspace(0, 1, cols)
    start, end = -0.75, 2 * np.pi + 0.55
    hem = lambda q: 0.30 + 0.05 * np.cos(q) + 0.30 * ease(end - 1.5, end, q) ** 1.4
    th = start + s * (end - start)
    folded = np.mod(th + np.pi, 2 * np.pi) - np.pi
    rows = heights(form, top, hem(th), folded, 7, 4)
    t = np.broadcast_to(th[None], rows.shape)

    def radius(y, q):
        k = np.clip((top - y) / (top - 0.05), 0, 1)
        lay = (np.clip((q - start) / (end - start), 0, 1)) * 0.016
        return base(y, q) + lay + (0.002 + deep * k ** 0.85) * (folds(q, count, seed) * ease(end, end - 0.5, q) + 0.25)
    edge = lambda y, q, down: np.minimum(down[-1:] - down, (end - q) * 0.27)
    return net(form, t, rows, radius, hem_dist=edge, turns=4.0)


def petals(form, cols, seed):
    """Two layers of points, the lower showing between the points of the upper."""
    one, r1 = skirt(form, lambda t: 0.40 - 0.115 * np.abs(np.sin(2.5 * t + 0.4)) ** 0.8 * 1.0 - 0.02, 0.36, 12, 0.026, cols, seed, back=1.1)
    two, r2 = skirt(form, lambda t: 0.62 - 0.17 * np.abs(np.cos(2.5 * t + 0.4)) ** 0.8, 0.44, 12, 0.026, cols, seed, back=1.1, lift=0.018, lower=3, upper=6)
    return sew(one, two)


def robe(form, off, hem, flare, count, deep, cols, seed, kind="vee", armhole=0.55, start=1.31, few=1300, back=1.35):
    """From the shoulders to the floor without a seam at the waist."""
    table = form.cloth.copy()
    k = form.ys <= start + 0.06
    table[k] = np.maximum.accumulate(table[k][::-1], 0)[::-1]
    table = cuts.evened(form, table, form.cloth)  # where it begins to hang it does not turn sharply: that is right under the breast
    start = min(start, form.bust - 0.095)  # and the seam to its skirt lies clear of it
    upper = cuts.top(form, kind, off, start - 0.02, few, armhole, table, 4)
    base = bell(form, start, 0.004, flare, back=back, table=table, power=1.25)

    def radius(y, t):
        s = np.clip((start - y) / (start - 0.05), 0, 1)
        return base(y, t) + off + 0.0035 + (deep * s ** 0.8) * (folds(t, count, seed) + 0.2)
    th = np.linspace(-np.pi, np.pi, cols)
    low = net(form, th, heights(form, start, hem, th, 9, 5), radius)
    k = ease(1.10, 1.25, low.verts[:, 1])[:, None]
    low.weights = low.weights * (1 - k) + form.nearest(low.verts) * k
    return sew(upper, low)


def panel(form, radius, half, top, hem, cols, rows_up, rows_down, lift, behind=False, round_=0.10):
    """A flat piece in front (or behind), lying on a skirt: an apron, half a tabard. `half(y)`: half its width in metres."""
    s = np.linspace(-1, 1, cols)
    middle = np.pi if behind else 0.0
    th0 = middle + s * 0.5
    folded = np.mod(th0 + np.pi, 2 * np.pi) - np.pi
    hems = hem + round_ * np.maximum(np.abs(s) - 0.7, 0) ** 1.5
    ring = held(folded)
    ring = np.full(cols, ring.mean())
    if hem < ring[0] - 0.05:
        rows = np.concatenate([top + (ring - top)[None] * np.linspace(0, 1, rows_up + 1)[:, None], ring + (hems - ring)[None] * np.linspace(0, 1, rows_down + 1)[1:, None]])
    else:
        rows = top + (hems - top)[None] * np.linspace(0, 1, rows_up + 1)[:, None]
    # the angle that gives the wanted width where the cloth is
    t = np.zeros_like(rows)
    for i in range(len(rows)):
        r = radius(rows[i], np.full(cols, middle))
        t[i] = middle + s * np.arcsin(np.clip(half(rows[i]) / np.maximum(r, 0.05), 0, 0.97))
    smooth = np.array([radius(rows[i], t[i]) for i in range(len(rows))])
    for _ in range(3):  # stiffer than what it lies on
        smooth[:, 1:-1] = np.maximum(smooth[:, 1:-1], (smooth[:, :-2] + smooth[:, 2:]) / 2)
    grid = smooth + lift
    edge = lambda y, q, down: np.minimum(down[-1:] - down, (1 - np.abs(np.broadcast_to(s, y.shape))) * np.array([half(v[0]) for v in y])[:, None])
    p = np.stack([grid * np.sin(t), rows, form.middle(rows) + grid * np.cos(t)], -1)
    low = np.arange(len(rows))[:, None] > (rows_up if hem < ring[0] - 0.05 else 10 ** 6)
    low = np.broadcast_to(low, rows.shape)
    a = np.broadcast_to(p[min(rows_up, len(rows) - 1)][None], p.shape)
    w, hang = pin(form, p, np.where(low[..., None], a, p))
    down = np.concatenate([np.zeros((1, cols)), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    n = len(rows)
    i = np.arange(n * cols).reshape(n, cols)
    q, b, d, e = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]
    tris = np.concatenate([np.stack([q, d, b], -1).reshape(-1, 3), np.stack([b, d, e], -1).reshape(-1, 3)])
    x = np.broadcast_to(s, rows.shape) * np.array([half(v[0]) for v in rows])[:, None]
    return Piece(p.reshape(-1, 3), tris, np.stack([x, rows], -1).reshape(-1, 2) / TILE, w, (x + rows).reshape(-1), np.clip(edge(rows, t, down), 0, 1).reshape(-1), hang.reshape(-1, 3))
