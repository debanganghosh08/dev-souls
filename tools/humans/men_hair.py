"""Hair and beards of the men (tools/build_men.py): short cards with some twenty hairs on each, rooted where men_skin.py paints the
roots, combed, lifted to the height a cut has there and laid down again by their own weight, never into the head. Millimetres of the
face (men_face.py). The cuts themselves: "cuts" and "beards" in men.json."""
from types import SimpleNamespace as Bag

import men_face
import men_skin
import numpy as np
from realistic import unit
from scipy.spatial import cKDTree
from tailor import ease

COLUMNS = 8
M = 14
MID = np.array([0, 22.0, -76.0])


class Head:
    """One man's head to grow on: triangles with a density for hair and one for a beard."""

    def __init__(self, face):
        m, self.face = face.m, face
        self.v, self.n = face.q, m.normals(face.q)
        k = np.isin(face.part[m.face_of], ("face", "ear"))
        self.t = m.tris[face.part[m.face_of] == "face"]
        self.p = face.head.p
        lip = np.minimum(face.head.lip, 9.0)
        self.inside = men_skin.scalp(self.p)
        self.grows = men_skin.beard(self.p, lip, np.full(len(self.p), "face"))
        solid = np.unique(m.tris[k])
        body = face.b["v"]
        low = (np.abs(body[:, 0]) < 0.24) & (body[:, 1] < face.origin[1] - 0.14) & (body[:, 1] > face.origin[1] - 0.50)
        out = (body[low] - face.origin) / men_face.TALL * 1e3
        import geom
        self.sv = np.concatenate([self.v[solid], out])
        self.sn = np.concatenate([self.n[solid], geom.smooth_normals(body, face.b["tris"])[low]])
        self.tree = cKDTree(self.sv)
        self.lips = np.nonzero(lip < 1.05)[0]
        rim = self.v[self.lips]
        self.mouth = (rim[:, 0].max(), rim[:, 1].min(), rim[:, 1].max(), rim[:, 2].min())

    def gap(self, p):
        """How far a point is from the head, and the way out of it there."""
        d, i = self.tree.query(p.reshape(-1, 3), k=3)
        w = 1 / (d + 0.5) ** 2
        w /= w.sum(1, keepdims=True)
        n = unit((self.sn[i] * w[..., None]).sum(1))
        far = (((p.reshape(-1, 3)[:, None] - self.sv[i]) * n[:, None]).sum(2) * w).sum(1)
        return far.reshape(p.shape[:-1]), n.reshape(p.shape)

    def roots(self, rng, count, weight):
        """The best spaced of three times as many, where `weight` (by vertex) says."""
        a, b, c = (self.v[self.t[:, k]] for k in range(3))
        area = np.linalg.norm(np.cross(b - a, c - a), axis=1) * np.clip(weight[self.t].mean(1), 0, None)
        k = rng.choice(len(area), count * 3, p=area / area.sum())
        u = rng.random((count * 3, 2))
        u[u.sum(1) > 1] = 1 - u[u.sum(1) > 1]
        w = np.stack([1 - u.sum(1), u[:, 0], u[:, 1]], 1)[..., None]
        p = (self.v[self.t[k]] * w).sum(1)
        room = weight[self.t[k]].mean(1) ** 0.5
        took, far = [0], np.linalg.norm(p - p[0], axis=1)
        for _ in range(count - 1):
            took.append(int(np.argmax(far * room)))
            far = np.minimum(far, np.linalg.norm(p - p[took[-1]], axis=1))
        took = np.array(took)
        mix = lambda x: (x[self.t[k[took]]] * w[took].reshape(-1, 3, *[1] * (x.ndim - 1))).sum(1)
        return Bag(p=p[took], n=unit(mix(self.n)), plain=mix(self.p), inside=mix(self.inside), grows=mix(self.grows), vertex=self.t[k[took], 0])


def tops(p):
    """1 on the top of the head, 0 at its sides and back."""
    return ease(30, 62, p[..., 1] + 0.16 * np.clip(-p[..., 2] - 60, 0, 99) * -1)


def comb(cut, r, rng):
    """Which way every root is combed."""
    x, y, z = r.p.T
    top, part = tops(r.p)[:, None], cut.get("part", 0.0)
    s = np.where(x > part + rng.normal(0, 16, len(x)), 1.0, -1.0) if cut["way"] != "over" else np.where(part < 0, 1.0, -1.0) * np.where(x * np.sign(-part) + rng.normal(0, 9, len(x)) > -abs(part), 1, -1)
    side = np.stack([0 * x, -np.ones_like(x), -np.full_like(x, cut.get("side_back", 0.45))], 1)
    side = side + np.stack([0 * x, 0 * x, 0.5 * ease(-120, -160, z)], 1)
    if cut.get("round_ear"):  # from the temple it goes back over the ear, not across it
        k = (ease(-92, -70, z) * ease(-20, 4, y))[:, None]
        side = side * (1 - k) + np.array([0, 0.10, -1.0]) * k
    ways = {"back": np.stack([0.10 * s, 0.25 + 0 * x, -1.0 + 0 * x], 1), "forward": np.stack([0.25 * np.sign(x) + 0.35, 0 * x, 1.0 + 0 * x], 1),
            "over": np.stack([s, 0.1 + 0 * x, np.interp(z, [-150, -90, -30, 10], [-0.9, -0.35, -0.05, 0.25])], 1), "parted": np.stack([s, -0.2 + 0 * x, np.interp(z, [-150, -60, 10], [-0.9, -0.5, -0.35])], 1)}
    d = ways[cut["way"]] * top + side * (1 - top)
    if cut.get("tied"):  # everything goes to the knot
        d = np.array(cut["tied"]) - r.p
        d = unit(d) + r.n * 0.2
    return unit(d + rng.normal(0, cut.get("mess", 0.12), d.shape))


def lay(head, r, way, long, high, rng, fall=0.02, stiff=0.12, pull=None, hang=0.0):
    """Grows every hair card's middle line. `high`: how far off the head it runs; -> (n, M, 3)"""
    ds = (long / (M - 1))[:, None]
    p = r.p - r.n * 1.0
    way = unit(way - r.n * (way * r.n).sum(1, keepdims=True) * 0.9)
    lift = np.clip(high / np.maximum(long * 0.42, 6), 0.10, 1.6)[:, None]
    d = unit(way + r.n * lift)
    out = [p]
    want = way
    for k in range(1, M):
        p = p + d * ds
        far, nor = head.gap(p)
        run = k / (M - 1)
        goal = high * ease(0.0, 0.42, run)
        along = unit(want - nor * (want * nor).sum(1, keepdims=True))
        if pull is not None:
            along = unit(pull - p)
        d = unit(d + along * stiff * 2 + nor * np.clip((goal - far) / 10, -0.55, 0.55)[:, None] * 0.55 * (1 - hang * ease(0.15, 0.6, run)) + np.array([0, -1.0, 0]) * fall * ds)
        low = np.clip(np.minimum(goal * 0.5, 2.0) + 0.6 - far, 0, None)[:, None]
        p = p + nor * low
        out.append(p)
        want = unit(want * 0.9 + d * 0.1 + np.array([0, -1.0, 0]) * fall * ds * 0.8)
    out = np.stack(out, 1)
    for _ in range(2):
        out[:, 1:-1] = (out[:, :-2] + 2 * out[:, 1:-1] + out[:, 2:]) / 4
    return out


def cards(head, r, g, wide, cols, rows, high, rng, dense=1.0, soft_root=0.55, flat=0.62, tone=1.0, clump=0.0):
    """Flat strips along the lines g: verts, normals, tangents, uvs, tris, light, dense, hue, root vertex."""
    n = len(g)
    if clump:  # the ends of neighbours lean together
        end = g[:, -1]
        near = cKDTree(end[::5]).query(end)[1]
        g = g + (end[::5][near] - end)[:, None] * (clump * np.linspace(0, 1, M) ** 1.6)[None, :, None]
    at = np.linspace(0, M - 1, rows)
    i = np.minimum(at.astype(int), M - 2)
    f = (at - i)[None, :, None]
    v = g[:, i] * (1 - f) + g[:, i + 1] * f
    t = unit(np.gradient(v, axis=1))
    far, out = head.gap(v)
    turn = rng.normal(0, 0.38, n)[:, None, None]
    side = unit(np.cross(t, out))
    side = unit(side * np.cos(turn) + np.cross(t, side) * np.sin(turn))
    face = unit(np.cross(side, t))
    face *= np.where((face * out).sum(2, keepdims=True) < 0, -1.0, 1.0)
    q = np.linspace(0, 1, rows)
    half = (np.asarray(wide) / 2)[:, None] * np.interp(q, [0, 0.12, 0.7, 1], [0.75, 1, 0.95, 0.62])[None]
    both = np.stack([v - side * half[..., None], v + side * half[..., None]], 2)
    _, there = head.gap(both)
    nor = unit(there * (1 - flat * 0.5) + face[:, :, None] * flat * 0.5 + np.stack([-side, side], 2) * 0.25)
    u = np.asarray(cols)[rng.integers(len(cols), size=n)]
    flip = rng.random(n) < 0.5
    a, b = (u + 0.01) / COLUMNS, (u + 0.99) / COLUMNS
    a, b = np.where(flip, b, a), np.where(flip, a, b)
    uv = np.stack([np.stack([np.repeat(a[:, None], rows, 1), np.repeat(b[:, None], rows, 1)], 2), np.repeat(np.repeat((0.004 + 0.992 * q)[None], n, 0)[..., None], 2, 2)], -1)
    deep = np.clip(far / np.maximum(high[:, None], 3.0), 0, 1.15)
    own = rng.uniform(0, 1, n)
    light = np.clip((0.40 + 0.60 * deep) * np.interp(q, [0, 0.2, 0.5], [0.72, 0.92, 1.0])[None] * (0.86 + 0.24 * own)[:, None] * tone, 0.12, 1.2)
    k = (np.arange(n * rows).reshape(n, rows)[:, :-1] * 2).ravel()
    tris = np.concatenate([np.stack([k, k + 1, k + 3], 1), np.stack([k, k + 3, k + 2], 1)])
    rep = lambda x: np.repeat(np.broadcast_to(x, (n, rows)).reshape(-1), 2)
    solid = np.interp(q, [0, 0.10, 0.75, 1], [soft_root, 1.35, 1.3, 1.0])[None] * np.broadcast_to(np.asarray(dense, float), n)[:, None]
    return Bag(v=both.reshape(-1, 3), n=nor.reshape(-1, 3), t=np.repeat(side.reshape(-1, 3), 2, 0), uv=uv.reshape(-1, 2), tris=tris, light=rep(light), dense=rep(solid), hue=rep(np.repeat(own[:, None], rows, 1)), root=np.repeat(r.vertex, rows * 2), card=np.repeat(np.arange(n), rows * 2))


def pick(r, k):
    return Bag(**{n: x[k] for n, x in vars(r).items()})


def heap(parts):
    out, at = {k: [] for k in vars(parts[0])}, 0
    cards_ = 0
    for p in parts:
        for k, x in vars(p).items():
            out[k].append(x + (at if k == "tris" else cards_ if k == "card" else 0))
        at, cards_ = at + len(p.v), cards_ + p.card.max() + 1
    return Bag(**{k: np.concatenate(x) for k, x in out.items()})


def haircut(head, cut, recede=0.0, seed=5):
    rng = np.random.default_rng(seed)
    edge = head.inside - recede * ease(-70, -20, head.p[:, 2]) * ease(20, 45, head.p[:, 1])
    out = []
    for coat in cut["coats"]:
        weight = ease(0.5, coat.get("in", 6.0), edge) * (1.0 + coat.get("top", 0.0) * tops(head.v))
        if coat.get("edge"):
            weight = weight * ease(coat["edge"] * 1.6, coat["edge"], edge)
        if coat.get("only") == "top":
            weight = weight * tops(head.v)
        r = head.roots(rng, coat["count"], weight)
        r = pick(r, r.inside - recede > 0)  # a large triangle reaches out over the brow
        top = tops(r.p)
        by = lambda a: a[0] * (1 - top) + a[1] * top
        front = ease(26, 8, r.inside) * top
        long = (by(coat["long"]) * (1 + front * coat.get("fringe", 0.0))) * rng.uniform(0.78, 1.12, len(r.p))
        layer = rng.uniform(*coat.get("layer", (0.35, 1.0)), len(r.p))
        thin = np.interp(r.inside - recede, [0, 9, 22], [0.35, 0.75, 1.0])  # it rises from its edge, it does not start with a step
        high = by(cut["high"]) * layer * thin
        burn = ease(-2, -12, r.p[:, 1]) * ease(-88, -76, r.p[:, 2])  # the lock before the ear stays short
        long = long * (1 - burn) + np.minimum(long, 13) * burn
        g = lay(head, r, comb(cut, r, rng), long, high, rng, cut.get("fall", 0.012), cut.get("stiff", 0.12), np.array(cut["tied"]) if cut.get("tied") else None)
        if cut.get("wave"):
            q = np.linspace(0, 1, M)[None]
            side = unit(np.cross(np.gradient(g, axis=1), head.gap(g)[1]))
            g = g + side * (cut["wave"] * np.sin(q * long[:, None] / 13 + r.p[:, 1:2] / 9 + r.p[:, 0:1] / 11) * ease(0.1, 0.5, q))[..., None]
        far, nor = head.gap(g)  # over the bare forehead a lock hangs free: it never dips into the skin
        clear = 2.8 * ease(0.0, 0.35, np.linspace(0, 1, M))[None] * ease(-66, -50, g[..., 2])
        g = g + nor * np.clip(clear - far, 0, None)[..., None]
        if cut.get("clean"):  # so far at most a lock reaches over his brow, in mm
            over = (head.inside[cKDTree(head.v).query(g.reshape(-1, 3))[1]].reshape(g.shape[:2]) < -cut["clean"]) & (g[..., 2] > -60) & (g[..., 1] > 10)
            for q in np.nonzero(over.any(1))[0]:
                at = np.linspace(0, max(np.argmax(over[q]) - 1, 1), M)
                g[q] = np.stack([np.interp(at, np.arange(M), g[q, :, c]) for c in range(3)], 1)
        if not cut.get("covers"):  # an ear is never crossed
            ear = ((np.abs(g[..., 0]) - 78) / 13) ** 2 + ((g[..., 1] + 26) / 33) ** 2 + ((g[..., 2] + 84) / 19) ** 2 < 1
            keep = ~ear.any(1)
            r, g, top = pick(r, keep), g[keep], top[keep]
        out.append(cards(head, r, g, coat["wide"] * rng.uniform(0.8, 1.2, len(r.p)), coat["cols"], coat["rows"], by(cut["high"]), rng, coat.get("dense", 1.0), coat.get("root", 0.55), clump=coat.get("clump", 0.0)))
    if cut.get("tail"):
        out.append(tail(head, cut, rng))
    whole = heap(out)
    whole.light = np.maximum(whole.light, 0.75 * ease(40, 90, whole.v[:, 1]))
    return whole


def tail(head, cut, rng):
    """What hangs from the knot behind."""
    knot, long, n = np.array(cut["tied"], float), cut["tail"], 46
    a = rng.uniform(0, 2 * np.pi, n)
    q = np.linspace(0, 1, M)
    fat = np.interp(q, [0, 0.08, 0.3, 0.8, 1], [5, 8, 13, 9, 3])
    ln = long * rng.uniform(0.7, 1.05, n)
    r_ = np.sqrt(rng.uniform(0.2, 1, n))
    g = knot + np.stack([np.cos(a)[:, None] * r_[:, None] * fat[None], -np.outer(ln, q), np.sin(a)[:, None] * r_[:, None] * fat[None] * 0.7 - 10 * np.sin(np.pi * np.minimum(q * 1.6, 1))[None] - 4], 2)
    far, nor = head.gap(g)
    g = g + nor * np.clip(8 - far, 0, None)[..., None]
    near = np.full(n, head.tree.query(knot)[1] * 0 + np.argmin(np.linalg.norm(head.v - knot, axis=1)))
    r = Bag(p=g[:, 0], n=head.n[near], vertex=near)
    return cards(head, r, g, np.full(n, 15.0), [2, 3], 7, np.full(n, 26.0), rng, 1.1, 1.0)


def whiskers(head, kind, seed=11):
    """A beard: `long` in mm on the cheek, at the chin and over the lip."""
    rng = np.random.default_rng(seed)
    out = []
    x0, y0, y1, _ = head.mouth
    for coat in kind["coats"]:
        weight = np.where(head.grows > 0.03, ease(*coat.get("in", (0.05, 0.6)), head.grows), 0)
        weight = weight * (1 - kind.get("shaven_neck", 0.0) * ease(-118, -130, head.p[:, 1]))
        if coat.get("edge"):
            weight = weight * ease(0.95, 0.4, head.grows)
        r = head.roots(rng, coat["count"], weight)
        x, y, z = r.plain.T
        lip = ease(-68, -62, y) * ease(38, 30, np.abs(x))
        chin = ease(-78, -100, y) * ease(-55, -15, z)
        long = (kind["long"][0] * (1 - chin) + kind["long"][1] * chin) * (1 - lip) + kind["long"][2] * lip
        long = long * rng.uniform(0.7, 1.1, len(x)) * np.interp(r.grows, [0, 0.5, 1], [0.45, 0.85, 1.0]) * coat.get("size", 1.0)
        s = np.where(x + rng.normal(0, 4, len(x)) > 0, 1.0, -1.0)
        way = np.stack([0.20 * s, -np.ones_like(x), 0.10 + 0 * x], 1) * (1 - lip)[:, None] + np.stack([s * np.interp(np.abs(x), [0, 8, 26], [0.35, 0.9, 0.55]), -np.interp(np.abs(x), [0, 26], [0.75, 1.0]), 0 * x], 1) * lip[:, None]
        under = ease(-20, -60, z) * ease(-95, -115, y)
        way = way + np.array([0, 0, 0.9]) * under[:, None]
        way = unit(way + rng.normal(0, kind.get("mess", 0.16), way.shape))
        high = (kind["high"][0] * (1 - chin) + kind["high"][1] * chin) * (1 - lip) + kind["high"][2] * lip
        high = high * rng.uniform(0.3, 1.0, len(x)) * np.interp(r.grows, [0, 0.6, 1], [0.35, 0.8, 1.0])
        g = lay(head, r, way, long, high, rng, kind.get("fall", 0.01), 0.10, hang=kind.get("hang", 0.0))
        if kind.get("wave"):
            q = np.linspace(0, 1, M)[None]
            g[..., 0] += kind["wave"] * np.sin(q * 7 + g[:, :1, 1] / 5 + g[:, :1, 0] / 7) * ease(0.2, 0.7, q)
        # nothing lies on the lips: a hair over them ends at their edge
        ax, on = np.abs(g[..., 0]), np.zeros(g.shape[:2], bool)
        roof = np.interp(ax, [0, x0 * 0.55, x0 * 1.02], [y1 + 0.5, y1 + 0.2, (y0 + y1) / 2 + 1.5])
        floor = np.interp(ax, [0, x0 * 0.5, x0 * 1.02], [y0 - 0.5, y0 + 0.5, (y0 + y1) / 2 - 1.5])
        on = (ax < x0 * 1.02) & (g[..., 1] < roof) & (g[..., 1] > floor)
        first = np.where(on.any(1), np.argmax(on, 1), M)
        keep = first > 4
        r, g, first, high = pick(r, keep), g[keep], first[keep], high[keep]
        for k in np.nonzero(first < M)[0]:
            at = np.linspace(0, first[k] - 1, M)
            g[k] = np.stack([np.interp(at, np.arange(M), g[k, :, c]) for c in range(3)], 1)
        out.append(cards(head, r, g, coat["wide"] * rng.uniform(0.8, 1.2, len(g)), coat["cols"], coat["rows"], np.maximum(high, 4), rng, coat.get("dense", 1.0) * np.interp(r.grows, [0, 0.35, 0.8], [0.55, 0.85, 1.0]), coat.get("root", 0.5), clump=coat.get("clump", 0.0)))
    out = heap(out)
    x, y = np.abs(out.v[:, 0]), out.v[:, 1]  # and no end of a tuft is left across them
    roof = np.interp(x, [0, x0 * 0.55, x0], [y1 + 0.3, y1, (y0 + y1) / 2 + 1])
    floor = np.interp(x, [0, x0 * 0.5, x0], [y0 - 0.3, y0 + 0.5, (y0 + y1) / 2 - 1])
    on = (x < x0) & (y < roof) & (y > floor)
    out.v[on, 1] = np.where(y > (roof + floor) / 2, roof, floor)[on]
    return out


def under_hat(whole, rim):
    """Of a cut, the cards that lie below the rim of a hat."""
    high = np.full(whole.card.max() + 1, -1e9)
    np.maximum.at(high, whole.card, whole.v[:, 1])
    keep = high[whole.card] < rim + 9  # a hat stands off the head
    if not keep.any():
        keep = whole.card == np.argmin(high)
    to = np.cumsum(keep) - 1
    t = to[whole.tris[keep[whole.tris].all(1)]]
    out = Bag(**{k: x[keep] for k, x in vars(whole).items() if k != "tris"}, tris=t)
    return out
