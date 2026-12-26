"""Hair of the women of the villages (tools/build_women.py): combed by hero_hair.py like that of the main women, with a quarter of
the cards. One spec a way of wearing it; the heads of folk_face.py are all of one form, only shoulders, breast and back differ.
Millimetres of the face, as in hero_hair.py."""
import copy
from types import SimpleNamespace as Bag

import hero_hair as hh
import numpy as np
from realistic import unit
from scipy.spatial import cKDTree
from tailor import ease

MASS, LOCK, FINE, LOOSE = [0, 1, 2], [3, 4, 5, 6, 7, 8], [10, 10, 5, 7], [9, 9, 11]
# a wide cloud of hair, from the lock beside the face to the crown; `far` says how much of it a way of wearing it has
CLOUD = [
    [[3, 59, 8], [9, 78, 13], [28, 90, 10], [56, 84, 1], [80, 56, -10], [96, 18, -26], [108, -22, -40], [114, -62, -50], [112, -104, -54]],
    [[3, 88, -6], [10, 108, -6], [32, 117, -11], [62, 104, -20], [90, 68, -32], [112, 22, -46], [128, -26, -58], [136, -70, -66], [134, -114, -66]],
    [[-8, 106, -38], [8, 131, -38], [36, 136, -43], [70, 118, -52], [100, 78, -62], [124, 28, -72], [140, -26, -80], [149, -76, -86], [147, -122, -86]],
    [[-30, 102, -64], [-10, 136, -68], [20, 145, -74], [60, 133, -84], [96, 94, -95], [124, 38, -104], [142, -20, -110], [150, -74, -114], [148, -124, -114]],
    [[-36, 98, -98], [-10, 134, -104], [24, 140, -113], [62, 124, -126], [96, 82, -140], [118, 28, -150], [130, -26, -154], [134, -78, -154], [132, -126, -150]],
]
SIDE, BACK = [52, 68, 84, 92, 88, 72, 48, 27, 22], [40, 50, 60, 70, 74, 66, 48, 30, 24]
OPEN = hh.BOOK["women"]["aurora"]["open"]
#        far: -480  -330 -240 -150  -70    0   60  105  140; long: longest and shortest lock; rows: a card
WAYS = {
    "Waves": {"far": [0.9, 0.9, 0.92, 0.95, 0.95, 0.92, 0.88, 0.92, 0.94], "part": 15, "beat": [100, 140], "size": [11, 17], "from": 45, "long": [500, 690], "rows": 24, "seed": 11},
    "Curls": {"far": [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 0.98, 0.98, 1.0], "part": 14, "beat": [80, 112], "size": [13, 19], "from": 60, "long": [480, 650], "rows": 28, "seed": 12},
    "Curlsoft": {"far": [0.95, 1.0, 1.06, 1.12, 1.1, 1.05, 0.98, 0.98, 0.98], "part": -20, "beat": [100, 138], "size": [14, 21], "from": 62, "long": [500, 700], "rows": 26, "seed": 13},
    "Long": {"far": [0.6, 0.6, 0.62, 0.66, 0.68, 0.68, 0.7, 0.78, 0.8], "part": 6, "beat": [180, 240], "size": [6, 11], "from": -60, "long": [540, 740], "rows": 18, "seed": 14},
    "Wavy": {"far": [0.66, 0.66, 0.7, 0.74, 0.76, 0.76, 0.78, 0.86, 0.88], "part": -14, "beat": [135, 180], "size": [9, 14], "from": -5, "long": [380, 500], "rows": 20, "seed": 15},
    "Curly": {"far": [1.0, 1.0, 1.0, 1.06, 1.08, 1.06, 1.0, 1.0, 1.0], "part": 10, "beat": [56, 84], "size": [11, 17], "from": 70, "long": [310, 410], "rows": 28, "seed": 16, "level": -150, "ragged": 24},
    "Bob": {"far": [0.6, 0.6, 0.6, 0.62, 0.7, 0.72, 0.72, 0.8, 0.84], "part": 12, "beat": [190, 260], "size": [4, 8], "from": -40, "long": [420, 440], "rows": 14, "seed": 17, "level": -108, "ragged": 7},
    "Page": {"far": [0.6, 0.6, 0.6, 0.7, 0.78, 0.76, 0.72, 0.78, 0.8], "part": 5, "beat": [200, 260], "size": [3, 6], "from": -30, "long": [420, 440], "rows": 13, "seed": 18, "level": -66, "ragged": 5},
}


# locks led by hand: over the corner of the forehead and along the cheek, and one before the ear
BROW = [[9, 60, 6], [20, 68, 14], [36, 63, 18], [50, 45, 14], [58, 18, 8], [63, -14, 0], [65, -50, -8], [64, -92, -14]]
CHEEK = [[6, 64, 3], [30, 78, 10], [56, 66, 2], [74, 36, -12], [82, -4, -26], [82, -46, -34], [78, -92, -34], [76, -150, -30]]


def guides(far):
    out = []
    for g in CLOUD:
        q = np.array(g, float)
        off, way = hh.Comb.hull(None, q)
        k = 1 + (np.interp(q[:, 1], hh.LEVELS, far) - 1) * np.clip(q[:, 0] / 30, 0.35, 1)
        out.append(q + way * (np.maximum(off, 0) * (k - 1))[:, None])
    return out


def spec(name):
    """What hero_hair.py reads of a woman, for a way of wearing it."""
    s = WAYS[name]
    f, long, rows, high = s["far"], s["long"], s["rows"], s["far"][7]
    top = {"each": 1, "lay": 0.86, "wide": [30, 42], "steps": int(rows * 0.6), "cols": MASS, "shortest": 0.8, "dim": 0.92, "reach": 24, "spread": 12, "cross": 0.3, "thick": [1.7, 1.6, 1.2], "roll": 0.5, "swing": 0.9}
    lock = {"each": 2, "wide": [16, 26], "steps": rows, "cols": LOCK, "spread": 15, "cross": 0.35, "reach": 26}
    loose = {"each": 0.5, "even": 0.14, "wide": [13, 22], "steps": int(rows * 0.8), "cols": LOOSE, "spread": 22, "cross": 0.8, "over": 0.6, "swing": 1.2, "thick": [1.5, 1.5, 1.2]}
    only = lambda *cards, **more: [{**c, **more, "levels": [1, 0, 0]} for c in cards]
    wide = np.interp(f[3], [0.62, 1.1], [0, 1])
    near = -1 if s["part"] > 0 else 1  # the side her hair falls to
    crown = {"wave": s["size"][0] * 0.2, "beat": s["beat"][0], "thick": [1.6, 1.25, 0.55], "even": 0.012, "levels": [1, 0, 0]}
    if "level" in s:
        top["shortest"] = lock["shortest"] = 0.97
        top["thick"] = lock["thick"] = [1.7, 1.7, 1.5]
    return copy.deepcopy({
        **{k: s[k] for k in ("level", "ragged") if k in s},
        "seed": s["seed"], "part": s["part"], "mess": 1.2, "crosses": 24, "arch": [-34, -60], "roof": [14.0 * high, 0.9, 0.0, 37.0 * high], "peak": [20 * high, 0.0, 16], "calm": 0.8,
        "beat": s["beat"], "size": s["size"], "wave_from": s["from"], "ease": 80, "ends": 1.0, "own": 1.0, "against": 0.25, "start": 18, "flat": 0.6, "soon": [12, 64],
        "side": [a * b for a, b in zip(SIDE, f)], "back": [a * b for a, b in zip(BACK, f)], "close": 0.52, "under": 0.55, "flat_for": 10, "lifts_in": 54, "taper": 0.12, "clear": 13, "cloth": 12,
        "over_front": 118, "over_back": 132 + 22 * wide, "back_x": 122 + 20 * wide, "loose": 6, "back_from": -18, "rounds": 2, "open": OPEN, "behind": hh.BOOK["women"]["aurora"].get("behind", [-20, -30, -34, -20]), "valley": 0.5, "gaps": 0.75,
        "shell": {"lines": 16, "rows": 18, "crown": 13, "back_off": 0, "front": -2.0, "layer": 0.55, "round": [100, 180], "high": 24 * high, "striped": [-190, 60], "length": [long[1] * k for k in ((0.62, 0.72, 0.78) if "level" not in s else (0.46, 0.46, 0.40))]},
        "sweep": {"guides": [g.tolist() for g in guides(f)], "join": 34, "before": 0.48, "front_x": [78 + 8 * wide, 100 + 14 * wide], "back_x": [114 + 18 * wide, 86 + 10 * wide]},
        "clumps": [{"count": 13, "layer": [0.62, 0.8], "length": long, "first": [96, 178], "cards": only({**top, "swing": 0.5}, {**lock, "each": 1, "wide": [28, 40]})},
                   {"count": 14 if rows > 20 else 20, "layer": [0.86, 1.02], "length": long, "grow": "crown", "first": [104, 178], "cards": only(top, lock, {**loose, "over": 0.7})}],
        "swept": [{"count": 22, "length": long, "cards": only(top, lock, loose)},
                  {"count": 50, "rim": [0.5, 15], "only": [0, 0.5], "layer": [0.35, 0.95], "length": [130, 260], "jitter": 0.03, "join": 30, "cards": only({"each": 1, "wide": [11, 19], "steps": 9, "cols": FINE, "reach": 4, "shortest": 0.7, "cross": 0.1, "swing": 0.3, "dim": 0.9, "thick": [1.6, 1.5, 1.1]})}],
        "swoop": 0.62, "round": [77, 178],
        "cap": [{"count": 22, "wide": [24, 34], "cols": MASS, "lift": [2, 4], "steps": 6, "length": [170, 300], "dim": 0.84, "back": [-70, 30], "start": 4.0, **crown},  # over the parting and the round of the head
                {"count": 34, "wide": [16, 26], "lift": [2, 4.5], "steps": 7, "length": [130, 260], "lines": [0, 0.5], "back": [-6, 14], "start": 2.5, "dim": 0.93, **crown}],
        "cards": [{"count": 24 if rows > 20 else 34, "layer": [0.05, 0.85], "length": [150, 260], "wide": [15, 26], "steps": 6, "cols": [0, 1, 2, 5, 7], "grow": "part", "hue": [0, 0.4], "levels": [0, 0]},
                  {"count": 44, "layer": [0.06, 0.42], "length": [70, 200], "wide": [13, 24], "steps": 5, "cols": [10], "grow": "edge", "levels": [0, 0], "hue": [0, 0.25], "lean": 0.28, "thick": [0.8, 0.8, 0.65], "swoop": 1.0, "dim": 0.75},
                  {"count": 60, "layer": [0.02, 0.1], "length": [14, 70], "wide": [14, 24], "steps": 4, "cols": [10], "grow": "edge", "levels": [0, 0], "hue": [0, 0.1], "lean": 0.28, "thick": [0.65, 0.58, 0.44], "swoop": 1.0, "dim": 0.7}],
        "frame": [{"path": path, "hand": [hand], "each": each, "length": min(300, long[1] * 0.75), "size": s["size"][0] * 0.6, "beat": s["beat"][0] * 0.75, "wave_from": 50, "spread": 8, "wide": [11, 17],
                   "steps": int(rows * 0.7), "levels": [1, 0, 0]} for path, hand, each in ((BROW, near, 5), (BROW, -near, 3), (CHEEK, 1, 2), (CHEEK, -1, 2))],
    })


class Wearer:
    """What hero_hair.Comb asks of a woman, from a head of folk_face.py on a body of build_folk.py."""

    def __init__(self, head):
        self.mesh, self.part, self.head, self.face = head.m, head.part, head.head, head.q
        self.place = head.place
        mm = lambda v: (v - head.origin) / head.tall * 1e3
        q, old = mm(head.v), mm(head.b["v"])
        own = np.zeros(len(q), bool)
        own[np.unique(head.m.tris[head.part[head.m.face_of] == "face"])] = True
        x, y, z = head.head.p.T
        own &= (((np.abs(x) - 74) / 14) ** 2 + ((y + 26) / 36) ** 2 + ((z + 78) / 24) ** 2 > 1) & (head.cut(head.v) > 0)
        low = (head.cut(head.b["v"]) < 0) & (old[:, 1] > -640) & (old[:, 1] < -90)
        import geom
        flat = geom.smooth_normals(head.b["v"], head.b["tris"])
        self.body = np.concatenate([q[own], old[low]]), np.concatenate([head.m.normals(head.v)[own], flat[low]]), np.concatenate([head.w[own], head.b["w"][low]])


def bound(comb, s, gen, goal, near, count, rows):
    """All hair combed back to one place: locks from the whole scalp close over the head to `goal`."""
    e1 = unit((goal - hh.SKULL) / hh.AXES)
    where = lambda r: ease(1, 6, r.edge) * ease(60, 30, r.edge)
    p0, _, _ = comb.pick(gen, count, where, 4)
    pool = comb.pick(gen, 3000, where)[0]
    side = np.where(p0[:, 0] > s["part"], 1.0, -1.0)
    pool = pool, np.where(pool[:, 0] > s["part"], 1.0, -1.0)

    def way(root, deep):
        n, t = len(root), np.linspace(0, 1, hh.M)[None]
        d0 = unit((root - hh.SKULL) / hh.AXES)
        ahead = ease(-0.4, 0.5, d0[:, 2:])  # what grows in front goes over the side of the head, never the short way
        m = unit(np.concatenate([d0[:, :1] * (1 + 0.5 * ahead), 0.25 + 0.75 * np.maximum(d0[:, 1:2], 0), -0.45 * np.ones((n, 1))], 1))[:, None]
        across = np.arccos(np.clip((d0 * e1).sum(1), -1, 1))[:, None]
        u = t[..., None]
        d = unit((1 - u) ** 2 * d0[:, None] + 2 * u * (1 - u) * m * 1.15 + u ** 2 * e1)
        base = hh.SKULL + d * hh.AXES
        out = unit(d / hh.AXES)
        off = comb.hull(root)[0][:, None] * (1 - ease(0, 0.2, t)) + s["lift"] * (0.75 + 0.25 * deep[:, None]) * np.sin(np.pi * t ** 0.75) ** 1.1 * ease(-0.1, 0.5, across)
        far, o = comb.hull(base.reshape(-1, 3))  # as high over the real head as `off` says, wherever it runs
        g = base + (o * (off.ravel() - far)[:, None]).reshape(base.shape)
        end = goal + gen.normal(0, near, (n, 3)) * [1, 1, 0.5]
        return hh.smooth(g + (end - g[:, -1])[:, None] * (t ** 5)[..., None], 6)

    into = [drawn(comb, s, goal, way)]
    c = hh.waves(s, gen, count, side * 0.5, None, None)
    lay, long = gen.uniform(0.85, 1.0, count), np.full(count, 3000.0)
    for card in ({"each": 2, "wide": [12, 20], "steps": rows + 2, "cols": LOCK, "shortest": 1.0, "reach": 18, "spread": 9, "rise": 0.06, "roll": 0.1, "cross": 0.06, "swing": 0.2, "thick": [1.4, 1.5, 1.5], "slim": 1.0},):
        i = hh.chosen(gen, count, card["each"])
        hh.follow(comb, s, gen, into, c, i, p0, pool, side, lay, long, None, None, None, 0, {"led": True, **card}, way)
    # and the fine ones along the whole hairline, which close it
    p0 = comb.pick(gen, 90, lambda r: (r.edge > 0.3) * (r.edge < 9) * 1.0, 6)[0]
    n = len(p0)
    side = np.where(p0[:, 0] > s["part"], 1.0, -1.0)
    hh.follow(comb, s, gen, into, hh.waves(s, gen, n, side * 0.5, None, None), np.arange(n), p0, (p0, side), side, gen.uniform(-1.6, -0.8, n), gen.uniform(50, 110, n), None, None, None, 0,
              {"led": True, "each": 1, "wide": [12, 20], "steps": 6, "cols": [10], "reach": 1, "spread": 1, "rise": 0.06, "roll": 0.1, "cross": 0.1, "swing": 0.2, "thick": [1.7, 1.4, 0.4], "slim": 0.0, "dim": 0.9}, way)  # their ends go under the others
    return into


def drawn(comb, s, goal, way, lines=84, rows=13):
    """The hair itself, as one combed cloth: from the whole hairline back to where it is bound. The locks only lie on it."""
    r = comb.roots
    p = r.a[(r.edge > 1.0) & (r.edge < 5.0)]
    axis = unit(np.array([0, 0.28, -1.0]))  # the middle of the hairline, seen from the front
    x = unit(np.cross([0, 1.0, 0], axis))
    y = np.cross(axis, x)
    d = (p - hh.SKULL) / hh.AXES
    round_ = np.arctan2(d @ y, d @ x)
    a = np.linspace(-np.pi, np.pi, lines)
    far = (a[:, None] - round_[None] + np.pi) % (2 * np.pi) - np.pi
    w = np.exp(-(far / 0.045) ** 2) + 1e-9
    root = (w[..., None] * p[None]).sum(1) / w.sum(1)[:, None]
    g = way(root, np.full(lines, 0.55))
    for _ in range(2):
        g[1:-1] = (g[:-2] + 2 * g[1:-1] + g[2:]) / 4
        g[0] = g[-1] = (g[1] + g[-2]) / 2
    f = np.linspace(0, 1, rows) ** 1.25
    g = np.stack([[np.interp(f, np.linspace(0, 1, hh.M), one[:, k]) for k in range(3)] for one in g], 0).transpose(0, 2, 1)
    q = g.reshape(-1, 3)
    n = unit(np.cross(np.gradient(g, axis=0), np.gradient(g, axis=1))).reshape(-1, 3)
    out = comb.outward(q[None])[0]
    n = unit(np.where((n * out).sum(1, keepdims=True) < 0, -n, n) + 0.6 * out)
    k = (np.arange(lines - 1)[:, None] * rows + np.arange(rows - 1)[None]).ravel()
    tris = np.concatenate([np.stack([k, k + 1, k + rows + 1], 1), np.stack([k, k + rows + 1, k + rows], 1)])
    turned = (np.cross(q[tris[:, 1]] - q[tris[:, 0]], q[tris[:, 2]] - q[tris[:, 0]]) * n[tris[:, 0]]).sum(1) < 0
    tris[turned] = tris[turned][:, ::-1]
    u = np.repeat(np.abs(np.arange(lines) * 0.42 % 4 - 2) * 0.95 + 0.05, rows) / hh.COLUMNS
    zero = np.zeros(len(q))
    light = 0.62 + 0.16 * np.sin(np.arange(lines) * 1.9) * np.sin(np.arange(lines) * 0.7)
    return Bag(v=q, n=n, t=unit(np.cross(n, unit(np.gradient(g, axis=1)).reshape(-1, 3))), uv=np.stack([u, np.tile(0.10 + 0.7 * f, lines)], 1), tris=tris, light=np.repeat(light, rows) * np.tile(np.interp(f, [0, 0.1, 0.8, 1], [0.9, 1, 1, 0.7]), lines),
               dense=np.tile(np.interp(f, [0, 0.03, 0.08, 1], [0.6, 1.4, 2.9, 2.9]), lines), hue=zero + 0.3, low=zero, odd=zero, arc=zero)


def rope(comb, path, wide, flat=0.8, sides=6, col=1, light=1.0, bright=None):
    """A round lock along `path`, its hairs running with it. `wide`: its half width, for every point."""
    n = len(path)
    t = unit(np.gradient(path, axis=0))
    out = comb.outward(path[None])[0]
    x = unit(np.cross(t, out))
    y = np.cross(x, t)
    a = np.linspace(0, 2 * np.pi, sides + 1)
    ring = np.cos(a)[None, :, None] * x[:, None] + np.sin(a)[None, :, None] * y[:, None] * flat
    nor = unit(np.cos(a)[None, :, None] * x[:, None] * flat + np.sin(a)[None, :, None] * y[:, None])
    v = path[:, None] + ring * np.asarray(wide).reshape(-1, 1, 1)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    u = (col + 0.06 + 0.88 * np.abs(np.linspace(-1, 1, sides + 1))) / hh.COLUMNS
    f = 0.25 + 0.5 * np.abs((run / 260.0) % 2 - 1)
    k = (np.arange(n - 1)[:, None] * (sides + 1) + np.arange(sides)[None]).ravel()
    many = n * (sides + 1)
    lit = (0.45 + 0.55 * ease(-0.7, 0.6, np.sin(a)))[None] * (1.0 if bright is None else bright[:, None]) * light * np.ones((n, 1))
    zero = np.zeros(many)
    return Bag(v=v.reshape(-1, 3), n=nor.reshape(-1, 3), t=np.repeat(x[:, None], sides + 1, 1).reshape(-1, 3), uv=np.stack([np.tile(u, n), np.repeat(f, sides + 1)], 1),
               tris=np.concatenate([np.stack([k, k + 1, k + sides + 2], 1), np.stack([k, k + sides + 2, k + sides + 1], 1)]), light=lit.ravel(), dense=np.full(many, 2.9), hue=zero + 0.2, low=zero, odd=zero, arc=zero)


def plait(comb, path, wide, turn=58.0, rows=5, taper=0.6, sides=6):
    """Three locks laid over each other. `path`: its middle, `wide`: half its width, `turn`: mm for one round."""
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    n = int(run[-1] / turn * rows * 2) + 2
    s = np.linspace(0, run[-1], n)
    p = np.stack([np.interp(s, run, path[:, k]) for k in range(3)], 1)
    t = unit(np.gradient(p, axis=0))
    out = comb.outward(p[None])[0]
    x = unit(np.cross(t, out))
    y = np.cross(x, t)
    w = wide * np.interp(s / run[-1], [0, 0.75, 1], [1, 0.5 + 0.5 * taper, taper])
    parts = []
    for k in range(3):
        a = 2 * np.pi * (s / turn + k / 3)
        over = np.sin(2 * a)
        parts.append(rope(comb, p + x * (np.sin(a) * w * 0.55)[:, None] + y * (over * w * 0.32)[:, None], w * 0.56, 0.78, sides, k, bright=0.72 + 0.28 * over))
    return parts


def tuft(comb, s, gen, at, way, count, long, wide):
    """What hangs loose from one place on: the end of a plait, a tail. `way`: its middle line."""
    c = hh.waves(s, gen, count, gen.uniform(-1, 1, count), None, None)
    fan, into = gen.normal(0, 1, (count, 2)).clip(-1.6, 1.6), []
    run = hh.length_along(way[None])[0]
    grown = ease(0, 130, run) * 0.75 + 0.25
    lines = way[None] + fan[:, :1, None] * [1, 0, 0] * (grown * wide)[None, :, None] + fan[:, 1:, None] * [0, 0, 1] * (grown * wide * 0.5)[None, :, None]
    for card in ({"each": 1, "lay": 0.9, "wide": [20, 30], "steps": s["rows"], "cols": MASS, "shortest": 0.85, "spread": 6, "cross": 0.2, "thick": [1.7, 1.6, 1.2]},
                 {"each": 2, "wide": [12, 20], "steps": s["rows"] + 4, "cols": LOCK, "shortest": 0.8, "spread": 12, "cross": 0.35}):
        i = hh.chosen(gen, count, card["each"])
        hh.follow(comb, s, gen, into, c, i, np.repeat(at[None], count, 0), (np.repeat(at[None], 9, 0), np.ones(9)), np.ones(count), np.full(count, 0.95), np.full(count, float(long)), None, None, None, 0, card, lambda root, deep, i=i: lines[i].copy())
    return into


def clear_of(comb, path, by):
    """A line led by hand, pushed out of neck, shoulder and breast."""
    from scipy.interpolate import PchipInterpolator
    p = np.array(path, float)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))])
    q = PchipInterpolator(run, p, axis=0)(np.linspace(0, run[-1], 160))
    for _ in range(6):
        i = comb.tree.query(q)[1]
        gap = ((q - comb.v[i]) * comb.n[i]).sum(1)
        q = hh.smooth((q + comb.n[i] * np.clip(by - gap, 0, 25)[:, None])[None], 5)[0]
    return q


UP = {  # hair that is put up: where it comes together, and what becomes of it there
    "Bun": {"goal": [0, 26, -180], "lift": 12, "part": 4},
    "Tail": {"goal": [0, 62, -172], "lift": 12, "part": 4},
    "Braid": {"goal": [12, -26, -172], "lift": 12, "part": -8},
    "Crownbraid": {"goal": [0, 34, -178], "lift": 11, "part": 5},
}


def put_up(name, comb, s):
    gen, goal = np.random.default_rng(len(name)), np.array(UP[name]["goal"], float)
    out = bound(comb, s, gen, goal, 7, 52 if name == "Crownbraid" else 68, 11)
    for k, card in enumerate(spec("Bob")["cards"][1:]):
        hh.short(comb, s, np.random.default_rng(5 + k), (out, [], []), **{**card, "swoop": 0.8, "layer": [0.1, 0.4]})
    cloth, high = cKDTree(out[0].v), comb.hull(out[0].v)[0]
    for p in out:  # none of them stands off the combed cloth, and none crosses the skin before the ear
        far, way = comb.hull(p.v)
        gap, near = cloth.query(p.v, k=4)
        most = (high[near] / (gap + 0.5)).sum(1) / (1 / (gap + 0.5)).sum(1) + 0.6
        p.v = p.v - way * (np.maximum(far - most, 0) * ease(0, 30, p.v[:, 1]))[:, None]
        q = p.v[p.tris].mean(1)
        p.tris = p.tris[~((np.abs(q[:, 0]) > 48) & (q[:, 1] < 6) & (q[:, 2] > -84))]
    if name == "Bun":  # a coil of three locks, each a little round the other
        a = np.linspace(0, 2 * np.pi * 1.08, 30)
        back = unit((goal - hh.SKULL) / hh.AXES)
        side = np.array([1.0, 0, 0])
        up = np.cross(back, side)
        for k, (r, deep, thick) in enumerate(((27, 12, 15), (19, 24, 14), (8, 33, 13))):
            twist = 2.2 * np.sin(3 * a + k * 2)
            out.append(rope(comb, goal + side * (np.cos(a + k * 2) * (r + twist))[:, None] + up * (np.sin(a + k * 2) * (r + twist))[:, None] + back * (deep + 2 * np.cos(2 * a))[:, None], np.interp(a, [0, 0.6, 6.0, 6.8], [0.6, 1, 1, 0.5]) * thick, 0.95, 7, k))
            q = out[-1]  # its light comes from behind and above, not from the round of the head
            q.n = unit(q.v - goal - back * (deep - 8))
            q.light = 0.55 + 0.45 * ease(-0.2, 0.7, q.n @ back)
    elif name == "Tail":
        ring = np.linspace(0, 2 * np.pi, 16)
        out.append(rope(comb, goal + np.stack([np.cos(ring) * 13, np.sin(ring) * 13, np.full(16, -12.0)], 1), np.full(16, 7.0), 1.0, 5, 1, 0.8))
        way = clear_of(comb, [goal, goal + [0, 12, -34], goal + [0, -22, -66], [0, -60, -224], [0, -180, -216], [0, -330, -200], [0, -470, -190]], 24)
        out += tuft(comb, {**s, "rows": 20}, gen, goal, way, 15, 500, 19)
    elif name == "Braid":
        way = clear_of(comb, [goal, [34, -96, -146], [66, -140, -112], [84, -182, -62], [88, -236, -14], [84, -310, 20], [80, -400, 26]], 24)
        run = hh.length_along(way[None])[0]
        n = min(int(np.searchsorted(run, 330)), int(np.searchsorted(run, run[-1] - 80)))
        out += plait(comb, way[:n], 21)
        out.append(rope(comb, way[n - 6:n + 6], np.full(12, 13.0), 0.9, 6, 0, 0.6))
        out += tuft(comb, {**s, "rows": 9}, gen, way[n], way[n:], 9, 95, 7)
    else:
        a = np.linspace(-np.pi, np.pi, 90)
        d = np.stack([np.sin(a), 0.62 + 0.10 * np.cos(a), np.cos(a) * 0.92 - 0.12], 1)
        base = hh.SKULL + unit(d) * hh.AXES
        out += plait(comb, base + unit(unit(d) / hh.AXES) * 12.0, 17, 52, 4, 1.0, 5)
    return out


CROP = {  # short all over: how long above and behind, how far it stands off
    "Pixie": {"top": [62, 118], "back": [34, 60], "layer": [0.15, 0.62], "part": 18},
    "Short": {"top": [85, 150], "back": [60, 95], "layer": [0.2, 0.75], "part": -14},
}
NAMES = [*WAYS, *UP, *CROP, "Afro"]


def crop(name, comb, s):
    c, parts, none = CROP[name], [], []
    lay = lambda k, count, long, grow, **more: hh.short(comb, s, np.random.default_rng(k), (parts, none, none), count, c["layer"], long, [17, 28], 6, [*MASS, *LOCK], grow, (0, 0), thick=(1.7, 1.6, 1.2), lean=0.12, **more)
    lay(1, 170, c["top"], "top")
    lay(2, 110, c["back"], "back")
    lay(3, 46, c["top"], "crown")
    lay(4, 46, c["top"], "front")
    for k, card in enumerate(spec("Bob")["cards"][1:]):
        hh.short(comb, s, np.random.default_rng(5 + k), (parts, none, none), **{**card, "swoop": 0.5})
    return parts


def puff(comb, s):
    """Tight curls that stand away from the head all round, over a dark round of themselves."""
    gen, parts = np.random.default_rng(3), []
    out = lambda p: unit((p - hh.SKULL - [0, 14, 0]) / hh.AXES ** 1.4)
    p, _, _ = comb.pick(gen, 300, lambda r: ease(2, 8, r.edge), 5)
    t = np.linspace(0, 1, hh.M)[None, :, None]
    long = gen.uniform(62, 80, len(p))[:, None, None] * (0.6 + 0.4 * ease(-60, 20, p[:, 1]))[:, None, None]
    way = unit(out(p) + gen.normal(0, 0.16, p.shape))
    v = p[:, None] + way[:, None] * long * t
    x = unit(np.cross(way, unit(gen.normal(0, 1, p.shape))))
    y = np.cross(way, x)
    a = t[..., 0] * gen.uniform(2.2, 3.4, (len(p), 1)) * 2 * np.pi + gen.uniform(0, 6.3, (len(p), 1))
    v = v + (x[:, None] * np.cos(a)[..., None] + y[:, None] * np.sin(a)[..., None]) * 8.0 * ease(0.1, 0.5, t)
    n = len(p)
    parts += hh.lay_cards(comb, s, gen, Bag(v=v, face=unit(x[:, None] + 0.5 * way[:, None] * np.ones_like(v)), mid=p[:, None] + way[:, None] * long * t, out=way[:, None] * np.ones_like(v), lay=np.full(n, 0.9), aside=np.zeros((n, 1)), reach=np.full(hh.M, 1e3), raised=np.zeros(n), slim=0.0, tone=gen.random(n), edge=np.full(n, 99.0)),
                          [24, 38], 10, [3, 4, 5, 6, 7, 8, 9], thick=(2.2, 2.4, 2.0), bends=True, free=True)
    m = 18  # the round under them
    th, ph = np.meshgrid(np.linspace(0, 2 * np.pi, 2 * m + 1), np.linspace(0.02, 2.05, m), indexing="ij")
    d = np.stack([np.sin(ph) * np.sin(th), np.cos(ph), np.sin(ph) * np.cos(th)], 2).reshape(-1, 3)
    q = hh.SKULL + d * hh.AXES
    r = hh.folk_line(q)
    q = q + unit(d / hh.AXES) * (40 * ease(4, 44, r))[:, None]
    k = (np.arange(2 * m)[:, None] * m + np.arange(m - 1)[None]).ravel()
    tris = np.concatenate([np.stack([k, k + 1, k + m + 1], 1), np.stack([k, k + m + 1, k + m], 1)])
    tris = tris[(r[tris] > 5).all(1)]
    zero = np.zeros(len(q))
    parts.append(Bag(v=q, n=unit(d / hh.AXES), t=unit(np.cross([0, 1, 0.01], d)), uv=np.stack([(0.1 + 0.8 * np.abs((th.ravel() * 2.5) % 2 - 1)) / hh.COLUMNS, np.tile(np.linspace(0.3, 0.9, m), 2 * m + 1)], 1), tris=tris, light=zero + 0.6, dense=zero + 2.9, hue=zero, low=zero, odd=zero, arc=zero))
    return parts


def up_spec(name):
    """The numbers follow() and lay_cards() ask for, for hair that lies close."""
    s = spec("Wavy")
    s.pop("shell")
    own = UP.get(name) or CROP.get(name) or {"part": 0}
    s.update(part=own["part"], lift=own.get("lift", 0), beat=[170, 240], size=[2, 4], wave_from=80, calm=0.0, own=1.6, roof=[16.0, 0.6, 6.0, 26.0], arch=[-20, -50], soon=[8, 40], ends=1.0, gaps=0.6)
    if name == "Tail":
        s.update(size=[7, 13], beat=[120, 170])
    return s


def joined(comb, spec, parts, bones, place):
    bag = Bag(**{k: [] for k in ("v", "n", "t", "uv", "tris", "light", "dense", "hue", "low", "odd", "arc")})
    at = 0
    for p in parts:
        for k, x in vars(bag).items():
            x.append(getattr(p, k) + (at if k == "tris" else 0))
        at += len(p.v)
    return hh.hung(comb, spec, {k: np.concatenate(x) for k, x in vars(bag).items()}, bones, place)


def grow(name, wearer, bones):
    """-> one bag: her hair, and for hair that falls the closed dark one under it."""
    if name not in WAYS:
        s = up_spec(name)
        comb = hh.Comb(wearer, s)
        return joined(comb, s, put_up(name, comb, s) if name in UP else crop(name, comb, s) if name in CROP else puff(comb, s), bones, wearer.place)
    got = hh.grow(name, wearer, None, bones, spec(name))
    parts = [got[k] for k in ("H_Hair", "H_HairIn")]
    at = len(parts[0].verts)
    out = Bag(**{k: np.concatenate([getattr(p, k) for p in parts]) for k in ("verts", "normals", "tangents", "uvs", "weights", "uv2", "light", "bent")})
    out.tris = np.concatenate([parts[0].tris, parts[1].tris + at])
    return out
