"""The front and the top of a head of hair, led by hand: a few guide lines from the parting over the temple and the upper ear down
to the breast, and between them as many clumps as are wanted. A hair that grows beside its guide rises from the skin and joins it,
which is what gives the front its height. Millimetres of the face (heroine.O), her left side; the other side is the mirror."""
from types import SimpleNamespace as Bag

import hero_hair as hh
import numpy as np
from scipy.interpolate import PchipInterpolator
from tailor import ease

M = hh.M
# from the lock beside the face (0) to the crown (1); the first places are counted from the parting
GUIDES = [
    [[3, 58, 8], [13, 76, 12], [32, 86, 9], [55, 77, 1], [73, 50, -8], [83, 14, -22], [90, -22, -42], [95, -58, -62], [98, -100, -62]],
    [[3, 87, -8], [14, 100, -6], [36, 102, -11], [62, 86, -19], [83, 55, -30], [95, 18, -44], [103, -22, -60], [107, -65, -72], [108, -110, -70]],
    [[2, 101, -36], [14, 114, -35], [38, 114, -39], [66, 99, -47], [89, 66, -57], [104, 24, -68], [112, -24, -80], [117, -72, -88], [118, -120, -88]],
    [[-16, 107, -66], [6, 121, -68], [34, 122, -74], [65, 107, -84], [92, 72, -94], [109, 26, -102], [117, -28, -110], [121, -78, -116], [122, -126, -116]],
    [[-26, 104, -98], [0, 121, -101], [30, 121, -111], [62, 105, -124], [88, 71, -138], [102, 26, -148], [108, -28, -152], [110, -78, -152], [110, -126, -148]],
]


def length(q):
    return np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])


class Led:
    """All the guides of one head of hair, and the lines between them."""

    def __init__(self, comb, spec, s):
        self.comb, self.part, self.s = comb, spec["part"], s
        g = np.array(s.get("guides", GUIDES), float)
        lines = np.array([PchipInterpolator(length(p) / length(p)[-1], p, axis=0)(np.linspace(0, 1, M)) for p in g])
        self.lay = PchipInterpolator(np.linspace(0, 1, len(g)), lines, axis=0)

    def at(self, u, hand):
        """-> (n, M, 3) on her left, the parting of that side counted in"""
        p = self.lay(np.clip(u, 0, 1))
        far, out = self.comb.hull(p.reshape(-1, 3))
        far, out = far.reshape(p.shape[:2]), out.reshape(p.shape)
        more = np.interp(p[..., 1], hh.LEVELS, self.s.get("more", [0] * 9)) * ease(0.02, 0.14, np.linspace(0, 1, M))  # how much fuller than the guides
        more = more * (0.25 + 0.75 * ease(0.0, 0.40, u))[:, None]  # over the forehead it does not come forward
        p = p + out * more[..., None]
        off = self.comb.hull(p.reshape(-1, 3))[0].reshape(p.shape[:2])
        p[..., 0] += (hand[:, None] * self.part) * np.clip(1 - p[..., 0] / 62.0, 0, 1)
        far, out = self.comb.hull(p.reshape(-1, 3))  # as close to the head on the narrow side of the parting as on the wide one
        lift = 0.45 * np.maximum(hand * self.part, 0)[:, None] * ease(0.03, 0.16, np.linspace(0, 1, M)) * ease(0, 60, p[..., 1])  # and as high
        p -= (out * (far - off.ravel() - lift.ravel())[:, None]).reshape(p.shape)
        return p

    def ways(self, root, hand, u, deep):
        """Lines from roots on the scalp into the guides: `deep` 1 on them, less: under them."""
        g, mirror = self.at(u, hand), np.stack([hand, hand * 0 + 1, hand * 0 + 1], 1)
        r, n = root * mirror, len(root)
        far, out = self.comb.hull(g.reshape(-1, 3))
        g = g - (out * (np.maximum(far, 0) * (1 - np.repeat(deep, M)))[:, None]).reshape(g.shape)
        res = np.empty((n, M, 3))
        for i in range(n):
            d = np.linalg.norm(g[i] - r[i], axis=1) + 0.35 * np.arange(M)  # where it joins: the nearest place, rather early than late
            q = g[i, int(np.argmin(d[: M * 2 // 3])):]
            f = np.clip(length(q) / (self.s.get("join", 46.0) + 0.5 * np.linalg.norm(r[i] - q[0])), 0, 1)
            q = q + (r[i] - q[0]) * ((1 - f) ** 2 * (1 + 1.2 * f))[:, None]  # it leaves the skin at once and comes in flat
            run = length(q)
            res[i] = np.stack([np.interp(np.linspace(0, run[-1], M), run, q[:, c]) for c in range(3)], 1)
        return self.on(hh.smooth(res, 6) * mirror[:, None], hand, u)

    def on(self, g, hand, u):
        """Below the last place of a guide it hangs on: before the shoulder down on the breast, or behind it on the back."""
        end, s = g[:, -1], self.s
        y = np.linspace(end[:, 1], -640, 90, axis=1)[:, 1:]
        cut_ = s.get("before", 0.42)
        front = u < cut_
        u = np.where(front, u, np.maximum(u, cut_ + 0.10))  # and none outward over the shoulder
        lie = np.where(front, np.interp(u, [0, cut_], s.get("front_x", [66, 88])), np.interp(u, [cut_, 1], s.get("back_x", [128, 88]))) * hand
        lie = lie[:, None] * (1 - 0.10 * ease(-260, -540, y))
        coat = self.comb.coat(lie.ravel(), y.ravel(), np.repeat(front, y.shape[1])).reshape(y.shape)
        rest = coat + np.where(front, self.comb.s.get("cloth", 9) + 7, -s.get("clear", 13) - 14)[:, None]
        if "behind_at" in s:  # what falls on the back is there before it comes down to the shoulder: it does not break over its edge
            g = g.copy()
            g[..., 2] += np.where(front, 0.0, np.minimum(s["behind_at"] - end[:, 2], 0))[:, None] * ease(0, end[:, 1:2], g[..., 1])
            end = g[:, -1]
        k = np.where(front[:, None], ease(end[:, 1:2], -290, y), ease(end[:, 1:2], -238, y))
        return hh.smooth(hh.even(np.concatenate([g, np.stack([end[:, :1] * (1 - k) + lie * k, y, end[:, 2:] * (1 - k) + rest * k], 2)], 1), 220), 14)


def outline(comb, spec):
    """-> (heights, how far from the head the guides reach there, with their waves)"""
    led = Led(comb, spec, spec.get("sweep", {}))
    p = np.concatenate([led.at(np.linspace(0, 1, 24), np.full(24, k)) for k in (1.0, -1.0)]).reshape(-1, 3)
    far, y = comb.hull(p)[0], np.arange(-120, 125, 20.0)
    most = np.array([np.percentile(far[np.abs(p[:, 1] - h) < 12], 75) for h in y]) + 0.55 * max(spec["size"]) + spec.get("loose", 2)
    return y, most


def depth(p):
    """From the face (0) to the crown (1), by where a hair grows."""
    return np.interp(p[:, 2], [-112, -72, -38, -8, 6], [1.0, 0.72, 0.46, 0.18, 0.0]) + 0.10 * ease(40, 66, np.abs(p[:, 0]))


def grows(r, s):
    beside = np.exp(-((r.a[:, 0] - s["part"]) / 34.0) ** 2)
    rim = np.exp(-((r.edge - 10) / 9.0) ** 2) * (r.a[:, 2] > -45)
    return ease(4, 11, r.edge) * (r.a[:, 1] > 8) * ease(-125, -105, r.a[:, 2]) * (0.35 + 0.65 * beside + 0.8 * rim)


def sides(comb, p, rng):
    """Before, the parting is a line; behind the top of the head hairs from both sides cross it, and no valley is left."""
    return np.where(p[:, 0] > comb.s["part"] * ease(-100, -60, p[:, 2]) + rng.normal(0, 1, len(p)) * (comb.s.get("mess", 3.0) + 20 * ease(-42, -80, p[:, 2]) + comb.s.get("crosses", 0.0) * ease(-26, -50, p[:, 2])), 1.0, -1.0)


def swept(comb, spec, rng, into, count, cards, layer=(0.8, 1.0), length=(420, 640), jitter=0.05, beat=None, size=None, only=(0.0, 1.0), rim=None, **more):
    """`count` clumps over the front and the top, as many on either side, their hairs gathered from the scalp beside them; `cards` as in
    hero_hair.clumps. `rim`: they grow only so far inside the hairline (from, to)."""
    led = Led(comb, spec, {**spec.get("sweep", {}), **more})
    on = lambda r: (np.abs(depth(r.a) - np.mean(only)) <= np.ptp(only) / 2 + 0.01) * (1.0 if rim is None else (r.edge > rim[0]) * (r.edge < rim[1]))
    where = lambda r: (grows(r, spec) if rim is None else (r.a[:, 1] > 8) * (r.a[:, 2] > -50) * 1.0) * on(r)
    p0 = np.concatenate([comb.pick(rng, count // 2, lambda r, k=k: where(r) * ((r.a[:, 0] - spec["part"] * ease(-100, -60, r.a[:, 2])) * k > 0), 6)[0] for k in (1, -1)])
    count = len(p0)
    hand = sides(comb, p0, rng)
    u = np.clip(depth(p0) + rng.normal(0, jitter, count), 0, 1)
    c = hh.waves(spec, rng, count, (0.2 + u * 1.5) * hand, size, beat)
    lay, long = rng.uniform(*layer, count), rng.uniform(*length, count)
    pool, _, _ = comb.pick(rng, 5000, where)
    pool = pool, sides(comb, pool, rng)
    for number, q in enumerate(cards):
        for level, k in enumerate(q.get("levels", [1, 0.5, 0.25])):
            gen = np.random.default_rng([spec.get("seed", 7), count, 50 + number, level])
            i = hh.chosen(gen, count, q["each"] * k)
            if len(i):
                way = lambda root, deep, i=i, gen=gen: led.ways(root, hand[i], np.clip(u[i] + gen.normal(0, 0.012, len(i)), 0, 1), deep)
                hh.follow(comb, spec, gen, into[level], c, i, p0, pool, hand, lay, long, None, None, None, level, {"led": True, **q}, way)
