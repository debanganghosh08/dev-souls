"""Bows, belt loops and strings of the draped wardrobe (W28): small ribbons shaped by hand, each a dense net of its own."""
import numpy as np
from scipy.spatial import cKDTree

from drape_body import ease
from drape_net import Patch, noise, stitches, unit


def facing(name, p, w, rows, cols, out, **more):
    """A patch whose outside looks along `out` (a vector, or one for every point)."""
    q = Patch(name, p, w, rows, cols, **more)
    if (q.n * out).sum(-1).mean() < 0:
        q = Patch(name, p, w, rows, cols, flip=True, **more)
    return q


def few(n, k):
    return np.unique(np.round(np.linspace(0, n - 1, k)).astype(int))


def hemmed_ribbon(wide, long_=None):
    """The narrow stitched hem of a ribbon, `wide` metres across (rows)."""
    def detail(s, t):
        e = np.minimum(t, wide - t)
        return 0.00030 * ease(0.0036, 0.0028, e) + 0.00016 * stitches(s, e, 0.0022) + 0.00012 * noise(s, t, 0.011, 9)

    def ink(s, t):
        e = np.minimum(t, wide - t)
        return 0.45 * np.exp(-((e - 0.0036) / 0.0005) ** 2) + 0.2 * stitches(s, e, 0.0022)
    return detail, ink


def bow(name, at, ahead, w, size=0.060, tall=0.036, tail=0.105, lay=None, droop=0.10, seed=1, light=1.0):
    """A flat bow tied at `at`, looking along `ahead`: two loops, a knot, two tails. `lay(x, y)` how far ahead of `at` the
    cloth under it stands there (metres along `ahead`). `w` its weights: it goes with the cloth it is sewn to."""
    up = np.array([0, 1.0, 0])
    ahead = unit(np.asarray(ahead, float) * [1, 0.2, 1])
    side = unit(np.cross(up, ahead))
    up = np.cross(ahead, side)
    lay = lay or (lambda x, y: np.zeros(np.broadcast(x, y).shape))
    place = lambda x, y, z: at + side * x[..., None] + up * y[..., None] + ahead * z[..., None]
    of = lambda p: np.broadcast_to(w, (*p.shape[:2], len(w)))
    rng = np.random.default_rng(seed)
    parts = []
    v = np.linspace(-1, 1, 21)[:, None]
    high = 0.0062 * (tall / 0.036) ** 0.7  # a flat bow: its loops stand no further off the cloth
    for sign in (1, -1):
        # a loop: out in front, round the end, and back behind
        u = np.linspace(0, 1, 61)[None]
        out_ = np.where(u < 0.5, u * 2, 2 - u * 2)
        turn = np.clip((u - 0.44) / 0.12, 0, 1)
        x = size * (0.06 + 0.94 * np.sin(np.pi / 2 * np.minimum(out_ * 1.04, 1.0)) ** 0.92)
        z = high * (np.sin(np.pi * np.clip(out_, 0, 1) ** 0.8) * np.where(u < 0.5, 1, -0.10) + 0.32 * np.where(u < 0.5, 1, -1) * np.cos(np.pi * turn / 2) + 0.42)
        half = tall / 2 * (0.24 + 0.76 * np.clip(out_, 0, 1) ** 0.62)
        fold = np.exp(-out_ / 0.33)
        z = z + high * (0.36 * fold * np.sin(v * 7.0 + sign * 0.7 + rng.uniform(0, 1)) + 0.25 * (1 - v ** 2) * out_)
        y = v * half + 0.004 * np.sin(np.pi * out_) - droop * x * (0.35 + 0.65 * out_) + 0.0015 * np.sin(5 * out_ + v)
        x = np.broadcast_to(x, y.shape) - 0.0035 * v ** 2 * out_
        z = np.broadcast_to(z, y.shape) + lay(sign * x, y)
        p = place(sign * x, y, z)
        detail, ink = hemmed_ribbon(tall)
        parts.append(facing(f"{name}_loop{sign}", p, of(p), few(21, 7), np.unique(np.r_[few(61, 13), 28, 30, 32]), ahead * 0 + np.where(u[..., None] < 0.5, 1, -1) * ahead, detail=detail, ink=ink, dense=light))
        # a tail, its end cut aslant
        k = np.linspace(0, 1, 41)[None]
        q = np.linspace(-1, 1, 13)[:, None]
        wide = (0.0060 + 0.0052 * k ** 0.7) * (tall / 0.036)
        x = sign * (0.006 + 0.032 * k + 0.004 * np.sin(4 * k + seed)) * (tail / 0.105) ** 0.8 + q * wide
        y = -0.004 - tail * k * (1 + 0.05 * sign) - 0.006 * q * sign * ease(0.9, 1.0, k)
        z = 0.0022 + 0.0012 * np.sin(3.2 * k + sign) * k + 0.0009 * np.sin(q * 2.6 + 3 * k + sign) + lay(np.broadcast_to(x, y.shape), y)
        p = place(np.broadcast_to(x, y.shape), y, z)
        detail, ink = hemmed_ribbon(float(wide.max() * 2))
        parts.append(facing(f"{name}_tail{sign}", p, of(p), few(13, 5), few(41, 9), ahead, detail=detail, ink=ink, dense=light))
    # the knot: a short band drawn round the middle
    a, b = np.linspace(-1.25, 1.25, 25)[:, None], np.linspace(-1, 1, 21)[None]
    r = tall * 0.27
    x = r * 0.95 * b * (1 - 0.14 * np.cos(a) ** 2)
    y = r * 1.12 * np.sin(a) * (1 + 0.06 * b)
    z = 0.0015 + r * 0.95 * np.cos(a) * np.sqrt(np.maximum(1 - (b * 0.93) ** 4, 0.02)) + 0.0006 * np.sin(b * 8 + 1.5 * a) * np.cos(a)
    p = place(np.broadcast_to(x, z.shape), np.broadcast_to(y, z.shape), z)
    parts.append(facing(f"{name}_knot", p, of(p), few(25, 7), few(21, 7), ahead, detail=lambda s, t: 0.0004 * np.sin(s * 2 * np.pi / 0.0045 + 30 * t) + 0.0002 * noise(s, t, 0.006, 4), dense=light))
    return parts


def stick(parts, shapes_of):
    """Parts sewn on to a cloth take over how that cloth moves: `shapes_of` = [(rest points, {shape: points})]."""
    rest = np.concatenate([r.reshape(-1, 3) for r, _ in shapes_of])
    names = shapes_of[0][1].keys()
    tree = cKDTree(rest)
    for q in parts:
        _, i = tree.query(q.p.reshape(-1, 3), k=24)
        for n in names:
            d = np.concatenate([s[n].reshape(-1, 3) for _, s in shapes_of]) - rest
            q.shapes[n] = q.p + d[i].mean(1).reshape(q.p.shape)
    return parts
