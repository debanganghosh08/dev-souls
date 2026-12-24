"""The dead of tools/build_folk.py who have nothing left on them: a human skeleton made in code, no model is read.

Every bone is a solid of its own (a distance field, meshed with surface nets and thinned, or a turned tube) and moves
with one joint; a joint of the rig always lies inside the knuckle that turns on it, so bones hinge and do not part.
Only the vertebrae between two joints share them, each as a whole. Over the joints go dried sinew and strips of linen
that do bend. Metres, y up, facing +z, in the wanderer's frame like everything the tailor cuts."""
import numpy as np

import gear
import geom
import plate
from tailor import ease

GRAIN = 0.34  # metres of bone to one repeat of the sheet
FINGERS = ("Index", "Middle", "Ring", "Pinky")
SOLID = ("Skull", "Spine", "Cage", "Limbs")
SOFT = ("Sinew", "Hidebits", "Grip", "Linen")


def vec(*x):
    return np.array(x, float)


def unit(v):
    return v / np.linalg.norm(v)


# ---- solids: functions of points (n, 3) -> distance, negative inside

def egg(c, r):
    c, r = np.asarray(c, float), np.broadcast_to(np.asarray(r, float), 3)

    def f(p):
        q = (p - c) / r
        a, b = np.linalg.norm(q, axis=1), np.linalg.norm(q / r, axis=1)
        return a * (a - 1) / np.maximum(b, 1e-9)
    return f


def rod(a, b, ra, rb=None):
    a, b, rb = np.asarray(a, float), np.asarray(b, float), ra if rb is None else rb

    def f(p):
        d = b - a
        t = np.clip((p - a) @ d / (d @ d), 0, 1)
        return np.linalg.norm(p - a - t[:, None] * d, axis=1) - (ra + (rb - ra) * t)
    return f


def path(points, radii):
    return blend(0.0, *[rod(points[k], points[k + 1], radii[k], radii[k + 1]) for k in range(len(points) - 1)])


def blade(a, b, c, thick):
    """A thin triangle."""
    a, b, c = (np.asarray(x, float) for x in (a, b, c))

    def f(p):
        n = unit(np.cross(b - a, c - a))
        best = np.min([rod(x, y, 0.0)(p) for x, y in ((a, b), (b, c), (c, a))], 0)
        inside = np.all([np.cross(y - x, p - x) @ n >= 0 for x, y in ((a, b), (b, c), (c, a))], 0)
        return np.where(inside, np.abs((p - a) @ n), best) - thick
    return f


def blend(k, *fs):
    """All of them, run together over k metres."""
    def f(p):
        d = fs[0](p)
        for g in fs[1:]:
            e = g(p)
            h = np.maximum(k - np.abs(d - e), 0) / k if k else 0.0
            d = np.minimum(d, e) - h * h * k / 4
        return d
    return f


def less(k, f, *gs):
    """f with the others taken out of it."""
    def out(p):
        d = f(p)
        for g in gs:
            e = -g(p)
            h = np.maximum(k - np.abs(d - e), 0) / k if k else 0.0
            d = np.maximum(d, e) + h * h * k / 4
        return d
    return out


def both(f):
    """The same on the other side."""
    return lambda p: f(np.stack([np.abs(p[:, 0]), p[:, 1], p[:, 2]], 1))


def worn(f, deep, fine=1.0, seed=0.0):
    """Weathered: a surface that is nowhere quite even."""
    def g(p):
        q = p * 90.0 * fine + seed
        return f(p) + deep * (np.sin(q[:, 0] + 1.7 * np.sin(q[:, 1] * 0.7)) * np.sin(q[:, 1] * 1.1 + 0.6) + 0.6 * np.sin(q[:, 2] * 1.9 + q[:, 0] * 0.8) * np.sin(q[:, 1] * 2.3))
    return g


def mesh(f, lo, hi, step):
    """Surface nets -> verts, normals, tris facing outwards."""
    lo, hi = np.asarray(lo, float), np.asarray(hi, float)
    n = np.ceil((hi - lo) / step).astype(int) + 1
    ax = [lo[k] + np.arange(n[k]) * step for k in range(3)]
    grid = np.stack(np.meshgrid(*ax, indexing="ij"), -1)
    d = f(grid.reshape(-1, 3)).reshape(n)
    total, count = np.zeros((*(n - 1), 3)), np.zeros(n - 1)
    corners = [(i, j, k) for i in (0, 1) for j in (0, 1) for k in (0, 1)]
    cut = lambda c: d[tuple(slice(c[a], n[a] - 1 + c[a]) for a in range(3))]
    for a in corners:
        for x in range(3):
            if a[x]:
                continue
            b = tuple(v + (m == x) for m, v in enumerate(a))
            u, v = cut(a), cut(b)
            hit = (u < 0) != (v < 0)
            t = np.where(hit, u / np.where(hit, u - v, 1), 0)
            at = np.zeros((*(n - 1), 3)) + a
            at[..., x] += t
            total += at * hit[..., None]
            count += hit
    cells = np.argwhere(count > 0)
    name = np.full(n - 1, -1)
    name[tuple(cells.T)] = np.arange(len(cells))
    verts = lo + (cells + total[tuple(cells.T)] / count[tuple(cells.T)][:, None]) * step
    tris = []
    for x in range(3):
        y, z = (x + 1) % 3, (x + 2) % 3
        s = [slice(1, n[k] - 1) for k in range(3)]
        s[x] = slice(0, n[x] - 1)
        t = list(s)
        t[x] = slice(1, n[x])
        u, v = d[tuple(s)] < 0, d[tuple(t)] < 0
        for flip, where in ((False, u & ~v), (True, ~u & v)):
            c = np.argwhere(where) + [0 if k == x else 1 for k in range(3)]
            ey, ez = np.eye(3, dtype=int)[y], np.eye(3, dtype=int)[z]
            q = [name[tuple((c - o).T)] for o in (ey + ez, ez, 0 * ey, ey)]
            q = q[::-1] if flip else q
            tris += [np.stack([q[0], q[1], q[2]], 1), np.stack([q[0], q[2], q[3]], 1)]
    tris = np.concatenate(tris)
    e = step * 0.25
    slope = lambda p: np.stack([f(p + e * o) - f(p - e * o) for o in np.eye(3)], 1) / (2 * e)
    for _ in range(2):
        g = slope(verts)
        verts = verts - np.clip(f(verts), -step, step)[:, None] * g / np.maximum((g * g).sum(1, keepdims=True), 0.2)
    g = slope(verts)
    return verts, g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9), tris


def solid(f, lo, hi, step, few, guard=None):
    v, n, t = mesh(f, lo, hi, step)
    if len(t) > few:
        t = geom.thin_out(v, n, np.zeros((len(v), 2)), t, few, np.arange(len(v)), None if guard is None else guard(v))
        keep, t = geom.compact(t, len(v))
        v, n = v[keep], n[keep]
    return v, n, t


def hollow(f, v, n):
    """How open the place is, 0 to 1: a socket is dark, a brow is not."""
    return np.clip(np.mean([np.clip(f(v + n * d) / d, 0, 1) for d in (0.006, 0.014, 0.028)], 0) * 1.15, 0.06, 1)


def turned(points, wide, deep, side, sides=5):
    """A tube through `points` (rows, 3), closed at both ends: half widths along `side` and across it."""
    p, k = np.asarray(points, float), len(points)
    d = np.gradient(p, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    s = np.broadcast_to(np.asarray(side, float), p.shape)
    s = s - d * (s * d).sum(1, keepdims=True)
    s = s / np.linalg.norm(s, axis=1, keepdims=True)
    o = np.cross(d, s)
    a = np.arange(sides) * 2 * np.pi / sides + 0.3
    wide, deep = np.asarray(wide, float)[:, None, None], np.asarray(deep, float)[:, None, None]
    ring = p[:, None] + wide * np.cos(a)[None, :, None] * s[:, None] + deep * np.sin(a)[None, :, None] * o[:, None]
    v = np.concatenate([ring.reshape(-1, 3), [p[0] - d[0] * wide[0, 0] * 0.6, p[-1] + d[-1] * wide[-1, 0] * 0.6]])
    t = []
    for r in range(k - 1):
        for c in range(sides):
            e = (c + 1) % sides
            t += [(r * sides + c, r * sides + e, (r + 1) * sides + c), (r * sides + e, (r + 1) * sides + e, (r + 1) * sides + c)]
    for c in range(sides):
        e = (c + 1) % sides
        t += [(k * sides, e, c), (k * sides + 1, (k - 1) * sides + c, (k - 1) * sides + e)]
    t = np.array(t)
    c = v[t].mean(1) - p[np.linalg.norm(v[t].mean(1)[:, None] - p[None], axis=2).argmin(1)]
    if (np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]) * c).sum() < 0:
        t = t[:, ::-1]
    return v, geom.smooth_normals(v, t), t


# ---- the heap everything lands on

class Pile:
    def __init__(self, bones):
        self.bones, self.v, self.n, self.t, self.w, self.u, self.tu, self.at, self.ut, self.open = bones, [], [], [], [], [], [], 0, 0, []

    def row(self, joints):
        w = np.zeros(len(self.bones))
        for n, x in ({joints: 1.0} if isinstance(joints, str) else joints).items():
            w[self.bones.index(n)] = x
        return w

    def put(self, piece, joints, along=(0, 1, 0), dim=None):
        """`along`: which way the grain runs. `dim`: hollow()."""
        v, n, t = piece
        w = np.tile(self.row(joints), (len(v), 1)) if not isinstance(joints, np.ndarray) else joints
        y = unit(np.asarray(along, float))
        x = unit(np.cross(y, vec(0.31, 0.12, 0.94)))
        z = np.cross(x, y)
        local, face = v @ np.stack([x, y, z], 1), np.abs(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]) @ np.stack([x, y, z], 1))
        face[:, 1] *= 0.6
        way = face.argmax(1)
        u, tu, at = [], np.zeros_like(t), 0
        shift = np.array([self.at * 0.137, self.at * 0.071]) % 1.0
        for k, (a, b) in enumerate(((2, 1), (0, 2), (0, 1))):
            used, ix = np.unique(t[way == k], return_inverse=True)
            u.append(local[used][:, [a, b]] / GRAIN + shift + 0.31 * k)
            tu[way == k] = ix.reshape(-1, 3) + at
            at += len(used)
        self.v.append(v), self.n.append(n), self.t.append(t + self.at), self.w.append(w), self.u.append(np.concatenate(u)), self.tu.append(tu + self.ut)
        self.open.append(np.ones(len(v)) if dim is None else dim)
        self.at += len(v)
        self.ut += at

    def pair(self, piece, joints, along=(0, 1, 0)):
        """Of the left side; the right one is its mirror."""
        v, n, t = piece
        self.put(piece, joints, along)
        flip = np.array([-1.0, 1, 1])
        other = {k.replace(".L", ".R"): x for k, x in ({joints: 1.0} if isinstance(joints, str) else joints).items()}
        self.put((v * flip, n * flip, t[:, ::-1]), other, np.asarray(along) * flip)

    def out(self):
        c = np.concatenate
        return c(self.v), c(self.t), c(self.u), c(self.tu), c(self.w), c(self.n), c(self.open)


# ---- the head: metres from a point between the eyes, on the brow

def skull():
    dome = blend(0.030, egg((0, 0.043, -0.092), (0.069, 0.065, 0.088)), egg((0, 0.020, -0.128), (0.056, 0.050, 0.052)), egg((0, 0.040, -0.046), (0.055, 0.050, 0.046)))
    dome = blend(0.020, dome, both(egg((0.052, 0.030, -0.105), (0.020, 0.030, 0.034))), egg((0, -0.012, -0.075), (0.040, 0.022, 0.050)))
    dome = less(0.016, dome, both(egg((0.081, -0.004, -0.046), (0.029, 0.036, 0.028))))
    brow = both(path([(0.007, 0.0155, -0.001), (0.024, 0.021, 0.000), (0.042, 0.016, -0.010), (0.050, 0.004, -0.020)], [0.0055, 0.0075, 0.0065, 0.0055]))
    cheek = both(blend(0.010, path([(0.050, 0.004, -0.020), (0.051, -0.020, -0.020)], [0.0055, 0.008]), egg((0.047, -0.026, -0.018), (0.013, 0.012, 0.012)),
                      path([(0.047, -0.022, -0.014), (0.030, -0.021, -0.005), (0.013, -0.012, 0.001)], [0.008, 0.0065, 0.006])))
    arch = both(path([(0.051, -0.024, -0.024), (0.0635, -0.021, -0.046), (0.0655, -0.017, -0.066), (0.060, -0.012, -0.088)], [0.0060, 0.0038, 0.0036, 0.006]))
    jaw = blend(0.014, egg((0, -0.040, -0.026), (0.030, 0.028, 0.030)), egg((0, -0.054, -0.026), (0.027, 0.012, 0.027)), both(egg((0.020, -0.030, -0.014), (0.014, 0.018, 0.012))))
    nose = path([(0, 0.013, -0.001), (0, 0.000, 0.004), (0, -0.0125, 0.0105)], [0.0065, 0.0055, 0.0042])
    f = blend(0.012, dome, brow, jaw, nose)
    f = blend(0.009, f, cheek)
    socket = both(blend(0.010, egg((0.0305, -0.001, -0.012), (0.0185, 0.0165, 0.024)), egg((0.024, -0.001, -0.034), (0.013, 0.011, 0.020))))
    hole = blend(0.006, both(egg((0.0066, -0.0345, -0.004), (0.0078, 0.0095, 0.026))), egg((0, -0.024, -0.002), (0.0072, 0.0135, 0.026)))
    mouth = egg((0, -0.072, -0.034), (0.019, 0.016, 0.030))
    f = less(0.005, f, socket, hole, mouth)
    f = blend(0.006, f, arch, both(path([(0.050, -0.012, -0.096), (0.047, -0.034, -0.088)], [0.012, 0.007])))
    return worn(f, 0.00045, seed=1.0)


def arcade(half, front, deep, y):
    """Where teeth stand: a horseshoe. t 0 at the middle, 1 at the last."""
    def at(t):
        a = t * 1.42
        return vec(half * np.sin(a), y, front - deep * (1 - np.cos(a)) * 1.0)
    return at


def teeth(upper, low=False):
    """Sixteen less the ones that are gone, each a small block with a rounded crown."""
    at = arcade(0.0275, -0.0015, 0.040, 0.0) if upper else arcade(0.0255, -0.0045, 0.039, 0.0)
    wide = [0.0084, 0.0066, 0.0074, 0.0068, 0.0068, 0.0096, 0.0094] if upper else [0.0054, 0.0058, 0.0068, 0.0068, 0.0070, 0.0104, 0.0100]
    gone = {(1, 4), (-1, 2)} if upper else {(1, 1), (-1, 4)}
    total, run, out = sum(wide), 0.0, []
    for k, w in enumerate(wide[:5] if low else wide):
        t = (run + w / 2) / total
        run += w
        p, q = at(t), at(t + 0.02)
        for s in (1, -1):
            if (s, k) in gone:
                continue
            x, along = p * [s, 1, 1], unit((q - p) * [s, 1, 1]) * s
            thick, tall = (0.0030, 0.0098) if k < 3 else (0.0044, 0.0080)
            top, end = vec(0, 0.006, 0), vec(0, -tall - 0.0007 * np.sin(k * 5 + s), 0)
            if not upper:
                top, end = -top, -end * 0.92
            out.append((x, turned([x + top, x + end * 0.45, x + end * 0.95], [w * 0.36, w * 0.52, w * 0.45], [thick * 0.8, thick, thick * (0.45 if k < 3 else 0.8)], along, 4 if low else 5)))
    return [m for _, m in out]


def mandible():
    """The lower jaw, before it drops open; it hangs at (0.050, -0.026, -0.078)."""
    low = both(path([(0.0, -0.1075, -0.0055), (0.014, -0.1070, -0.0085), (0.031, -0.1005, -0.030), (0.0435, -0.0900, -0.060)], [0.0075, 0.0080, 0.0068, 0.0066]))
    high = both(path([(0.0, -0.0890, -0.0070), (0.016, -0.0885, -0.0125), (0.027, -0.0865, -0.031), (0.036, -0.0830, -0.050)], [0.0062, 0.0062, 0.0060, 0.0060]))
    chin = egg((0, -0.1085, -0.0025), (0.013, 0.0075, 0.0075))
    ramus = both(blend(0.006, blade((0.0435, -0.088, -0.066), (0.0420, -0.075, -0.044), (0.0480, -0.036, -0.079), 0.0032), blade((0.0420, -0.075, -0.044), (0.0475, -0.030, -0.052), (0.0480, -0.036, -0.079), 0.0028),
                       path([(0.0440, -0.090, -0.064), (0.0480, -0.045, -0.080), (0.0505, -0.027, -0.079)], [0.0055, 0.0045, 0.0060])))
    return worn(blend(0.012, blend(0.018, low, high), chin, ramus), 0.0004, seed=4.0)


def head(pile, eyes, spec, few, low):
    """`eyes`: the middle of the left eye."""
    size = vec(1.03, 1.02, 1.09)
    seat = lambda v: v * size + vec(0, eyes[1] + 0.001, eyes[2] + 0.006)
    fix = lambda m: (seat(m[0]), m[1] / size / np.linalg.norm(m[1] / size, axis=1, keepdims=True), m[2])
    bone_, jaw_ = skull(), mandible()
    m = solid(bone_, (-0.082, -0.078, -0.190), (0.082, 0.118, 0.020), 0.0027, few[0], lambda v: ease(-0.045, -0.015, v[:, 2]) * ease(0.045, 0.030, v[:, 1]))
    pile.put(fix(m), "Head", dim=hollow(bone_, m[0], m[1]))
    a, hinge = spec.get("gape", 0.11), vec(0, -0.027, -0.078)
    turn = np.array([[1, 0, 0], [0, np.cos(a), -np.sin(a)], [0, np.sin(a), np.cos(a)]])
    drop = lambda m: ((m[0] - hinge) @ turn.T + hinge, m[1] @ turn.T, m[2])
    m = solid(jaw_, (-0.062, -0.122, -0.094), (0.062, -0.014, 0.010), 0.0026, few[1])
    pile.put(fix(drop(m)), "Head", (0, 0.3, 1), hollow(jaw_, m[0], m[1]))
    for m in teeth(True, low):
        pile.put(fix((m[0] + [0, -0.0605, 0], m[1], m[2])), "Head")
    for m in teeth(False, low):
        pile.put(fix(drop((m[0] + [0, -0.0835, -0.001], m[1], m[2]))), "Head")


# ---- the trunk

SPINE = ([1.040, 1.080, 1.142, 1.220, 1.296, 1.360, 1.433, 1.490, 1.536, 1.580, 1.617, 1.660, 1.705], [-0.026, -0.020, -0.020, -0.030, -0.042, -0.046, -0.040, -0.027, -0.012, -0.001, 0.008, 0.024, 0.042])
# half a rib cage at each pair: how wide, how deep, where its middle lies (z), how far the rib falls on its way round
CAGE = {1: (0.052, 0.040, 0.012, 0.030), 2: (0.079, 0.056, 0.010, 0.046), 3: (0.099, 0.068, 0.010, 0.058), 4: (0.113, 0.077, 0.012, 0.068), 5: (0.122, 0.083, 0.015, 0.076), 6: (0.129, 0.086, 0.018, 0.084),
        7: (0.133, 0.088, 0.020, 0.090), 8: (0.134, 0.087, 0.020, 0.092), 9: (0.132, 0.084, 0.018, 0.088), 10: (0.127, 0.079, 0.014, 0.078), 11: (0.117, 0.072, 0.008, 0.058), 12: (0.103, 0.066, 0.002, 0.036)}


def spine_z(y):
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(*SPINE)(y)


def vertebra(kind, few):
    r, h, back, wing = {"L": (0.0235, 0.0160, 0.040, 0.036), "T": (0.0165, 0.0126, 0.042, 0.030), "C": (0.0120, 0.0120, 0.026, 0.024)}[kind]

    def drum(p):
        q = np.hypot(p[:, 0] / 1.22, p[:, 2])
        waist = r * (0.90 + 0.10 * np.clip(np.abs(p[:, 1]) / h, 0, 1) ** 2)
        a, b = q - waist, np.abs(p[:, 1]) - h
        return np.minimum(np.maximum(a, b), 0) + np.hypot(np.maximum(a, 0), np.maximum(b, 0)) - 0.0012
    fall = {"L": 0.004, "T": 0.022, "C": 0.007}[kind]
    ring = both(path([(r * 0.7, 0.002, -r * 0.7), (0.012, 0.002, -r - 0.010), (0.0, 0.0, -r - 0.014)], [0.0055, 0.0050, 0.0050]))
    spike = blade((0, 0.006, -r - 0.010), (0, -fall - 0.005, -r - back * 0.62), (0, -0.012, -r - 0.008), 0.0030)
    arms = both(path([(0.010, 0.001, -r - 0.004), (wing, 0.004, -r - 0.010)], [0.0050, 0.0042]))
    f = worn(blend(0.006, drum, ring, spike, arms), 0.0003, 2.0)
    return solid(f, (-0.045, -0.045, -0.080), (0.045, 0.030, 0.032), 0.0030, few)


def column(pile, weights_at, few, stop=1.712):
    spans = [("L", 5, 1.066, 1.232), ("T", 12, 1.232, 1.530), ("C", 6, 1.530, stop)]
    seats = {}
    for kind, count, lo, hi in spans:
        v, n, t = vertebra(kind, few[kind])
        for k in range(count):
            y = lo + (hi - lo) * (k + 0.5) / count
            z = spine_z(y)
            lean = np.arctan2(spine_z(y + 0.02) - spine_z(y - 0.02), 0.04)
            m = np.array([[1, 0, 0], [0, np.cos(lean), -np.sin(lean)], [0, np.sin(lean), np.cos(lean)]])
            grow = {"L": 1.06 - 0.03 * k, "T": 1.12 - 0.026 * k, "C": 1.06 - 0.02 * k}[kind]
            tall = (hi - lo) / count / {"L": 0.0335, "T": 0.0265, "C": 0.0255}[kind] * 1.03
            m2 = m @ np.diag([grow, tall, grow])
            nn = n @ np.linalg.inv(m2)
            at = vec(0, y, z)
            pile.put((v @ m2.T + at, nn / np.linalg.norm(nn, axis=1, keepdims=True), t), weights_at(y))
            seats[f"{kind}{count - k}"] = at
    return seats


def breastbone():
    """Handle, blade and point, following the front of the cage."""
    f = blend(0.010, egg((0, 1.497, 0.060), (0.027, 0.022, 0.0085)), path([(0, 1.475, 0.069), (0, 1.420, 0.088), (0, 1.372, 0.0985)], [0.0085, 0.0085, 0.0095]),
              both(path([(0.009, 1.462, 0.0735), (0.010, 1.415, 0.0885), (0.010, 1.376, 0.097)], [0.0070, 0.0078, 0.0078])), path([(0, 1.362, 0.099), (0, 1.337, 0.0985)], [0.0065, 0.0030]))
    return worn(f, 0.0005, 1.3)


def rib(k, seat, high, sides, steps, stop=1.0):
    """The left one of pair k, from its vertebra to the breastbone (or as far as `stop`)."""
    a, b, mid, fall = CAGE[k]
    a *= 1.13
    reach = 1.0 if k <= 10 else (0.62 if k == 11 else 0.46)
    s = np.linspace(0, 1, steps) ** 0.92 * reach
    s = s[s <= stop] if stop < 1 else s
    phi = np.pi - 0.20 - s * (np.pi - 0.20 - 0.50)
    p = np.stack([a * np.sin(phi) ** 0.86, seat[1] + 0.006 - fall * ease(0.02, 0.92, s), mid + b * np.sign(np.cos(phi)) * np.abs(np.cos(phi)) ** 0.9], 1)
    p[0] = seat + vec(0.017, 0.002, -0.016)
    if len(p) > 1:
        p[1] = p[1] * 0.7 + (seat + vec(0.036, 0.0, -0.030)) * 0.3
    if k <= 10 and stop >= 1:  # gristle to the breastbone, or to the rib above
        y = high[k]
        end = vec(0.013, y, np.interp(y, [1.34, 1.372, 1.42, 1.475, 1.51], [0.095, 0.0985, 0.088, 0.069, 0.058])) if k <= 7 else vec(0.018 + 0.021 * (k - 7), 1.366 - 0.030 * (k - 7), 0.098 - 0.005 * (k - 7))
        p = np.concatenate([p, [p[-1] * 0.45 + end * 0.55 + vec(0.004, -0.006 if k > 3 else 0, 0.004)], [end]])
    q = np.linspace(0, 1, len(p))
    out = p - vec(0, 0, mid)
    out[:, 1] = 0
    tall = np.interp(q, [0, 0.12, 0.3, 0.8, 1], [0.0052, 0.0050, 0.0072, 0.0070, 0.0058])
    if stop < 1:
        tall[-1] = 0.003
    return turned(p, np.full(len(p), 0.0042), tall, out + 1e-6, sides)


def cage(pile, seats, joint, spec, low):
    high = {k: 1.492 - 0.0205 * (k - 1) for k in range(1, 11)}
    missing = {tuple(x[:2]): x[2] for x in spec.get("broken", [])}
    for k in range(1, 13):
        seat = seats[f"T{k}"]
        for s in (1, -1):
            stop = missing.get((k, s), 1.0)
            if stop <= 0:
                continue
            v, n, t = rib(k, seat, high, 3 if low else 4, 8 if low else 10, stop)
            flip = vec(s, 1, 1)
            pile.put((v * flip, n * flip, t if s > 0 else t[:, ::-1]), joint, (0, 0.2, 1))
    pile.put(solid(breastbone(), (-0.036, 1.325, 0.040), (0.036, 1.528, 0.116), 0.0030, 110 if low else 170), joint)


def girdle(pile, j, low):
    up = j["UpperArm.L"]
    tip = up + vec(-0.002, 0.034, -0.012)  # the roof of the shoulder
    a = j["Shoulder.L"] + vec(-0.004, -0.018, 0.026)
    line = [a, a + (tip - a) * 0.30 + vec(0, 0.010, 0.014), a + (tip - a) * 0.68 + vec(0, 0.009, -0.006), tip + vec(-0.004, 0.002, 0.004)]
    s = np.linspace(0, 3, 6 if low else 9)
    p = np.stack([np.interp(s, range(4), [q[c] for q in line]) for c in range(3)], 1)
    pile.pair(turned(p, np.interp(s, [0, 0.5, 2, 3], [0.0095, 0.0062, 0.0062, 0.0095]), np.interp(s, [0, 0.5, 2, 3], [0.0085, 0.0056, 0.0050, 0.0055]), (0, 0, 1), 5 if low else 7), "Shoulder.L", tip - a)
    cup, top, end, inner = up + vec(-0.024, -0.004, -0.010), vec(0.078, 1.512, -0.060), vec(0.092, 1.345, -0.084), vec(0.066, 1.462, -0.076)
    f = blend(0.010, blade(cup + vec(-0.012, 0, -0.008), top, inner, 0.0040), blade(cup + vec(-0.012, 0, -0.008), inner, end, 0.0040),
              path([cup + vec(-0.012, -0.010, -0.010), end], [0.0062, 0.0055]), path([inner, end], [0.0035, 0.0050]), egg(cup, (0.011, 0.020, 0.016)),
              path([inner + vec(0.004, 0.010, -0.004), (0.130, 1.512, -0.062), tip + vec(0.004, 0, -0.012), tip], [0.0030, 0.0068, 0.0085, 0.0080]),
              path([cup + vec(-0.004, 0.018, 0.006), cup + vec(0.002, 0.026, 0.026), cup + vec(0.014, 0.016, 0.034)], [0.0070, 0.0060, 0.0050]))
    pile.pair(solid(worn(f, 0.0004), (0.050, 1.320, -0.110), (0.245, 1.565, 0.055), 0.0030, 140 if low else 180), "Shoulder.L")


def pelvis(j):
    hip = j["UpperLeg.L"]
    a = hip + vec(-0.010, 0.012, -0.006)
    front, top, back, joint = vec(0.150, 1.080, 0.058), vec(0.156, 1.116, 0.000), vec(0.050, 1.092, -0.062), vec(0.040, 1.036, -0.050)
    wing = blend(0.022, blade(a, front, top, 0.0038), blade(a, top, back, 0.0038), blade(a, back, joint, 0.0060))
    crest = path([front + vec(0, -0.014, 0.004), front, (0.160, 1.106, 0.032), top, (0.128, 1.121, -0.038), back], [0.0062, 0.0082, 0.0076, 0.0078, 0.0078, 0.0095])
    cup = less(0.004, egg(hip + vec(-0.006, 0, 0), 0.0355), egg(hip + vec(0.010, -0.002, 0.002), 0.0290))
    seat = vec(0.082, 0.902, -0.030)
    front_bone = path([hip + vec(-0.026, 0.004, 0.012), (0.060, 0.978, 0.058), (0.012, 0.962, 0.066)], [0.0110, 0.0085, 0.0120])
    low = path([(0.012, 0.950, 0.063), (0.040, 0.918, 0.034), seat], [0.0095, 0.0070, 0.0120])
    sit = path([hip + vec(-0.018, -0.012, -0.016), (0.098, 0.945, -0.036), seat], [0.0150, 0.0115, 0.0160])
    half = blend(0.010, blend(0.012, wing, crest), cup, front_bone, low, sit)
    half = less(0.004, half, egg(hip + vec(0.012, -0.002, 0.002), 0.0290))
    tail = blend(0.014, path([(0, 1.052, -0.030), (0, 1.010, -0.056), (0, 0.965, -0.068), (0, 0.935, -0.056)], [0.0240, 0.0190, 0.0120, 0.0055]), both(path([(0.010, 1.052, -0.036), (0.040, 1.044, -0.050)], [0.0190, 0.0165])),
                 both(path([(0.016, 1.020, -0.056), (0.030, 1.012, -0.054)], [0.0130, 0.0100])))
    pits = [both(egg((0.0125 - 0.0015 * k, 1.030 - 0.022 * k, -0.034 - 0.012 * k), (0.0036, 0.0034, 0.012))) for k in range(4)]
    return worn(blend(0.006, both(half), less(0.002, tail, *pits)), 0.0005)


# ---- arms and legs

def frame_of(a, b, side):
    """-> a function from (across, along 0..1, outwards) near the bone a-b to space."""
    y = unit(b - a)
    x = unit(side - y * (side @ y))
    z = np.cross(x, y)
    long = np.linalg.norm(b - a)
    return lambda q, s, o=0.0: a + x * q + y * (s * long) + z * o


def box_of(points, room):
    p = np.array(points)
    return p.min(0) - room, p.max(0) + room


def limbs(pile, j, low):
    f = 1.0 if low else 1.4
    up, el, wr = j["UpperArm.L"], j["LowerArm.L"], j["Wrist.L"]
    hinge = unit(np.cross(el - up, wr - el))
    hinge = hinge if hinge[0] > 0 else -hinge
    # humerus
    at = frame_of(up, el, hinge)
    f1 = blend(0.012, egg(up + vec(-0.003, 0.002, 0), 0.0230), path([up + vec(0.010, -0.002, 0.004), at(0.004, 0.16), at(0, 0.45), at(0, 0.80), at(0, 0.93)], [0.0190, 0.0130, 0.0108, 0.0100, 0.0110]))
    f1 = blend(0.008, f1, path([at(-0.026, 0.955), at(-0.014, 1.0), at(0.012, 1.0), at(0.024, 0.965)], [0.0070, 0.0125, 0.0115, 0.0065]))
    pile.pair(solid(worn(f1, 0.0005), *box_of([up, el], 0.045), 0.0034, int(150 * f)), "UpperArm.L", el - up)
    # ulna and radius
    knuckle = j["Pinky2.L"] - j["Index2.L"]
    ends = frame_of(el, wr, knuckle)
    at = frame_of(el, wr, hinge)
    # the elbow's own back: away from the bend
    back = -unit((unit(up - el) + unit(wr - el)))
    ulna = blend(0.008, path([el + back * 0.017 + unit(up - el) * 0.010, el + back * 0.015, at(0, 0.10), ends(0.006, 0.40), ends(0.011, 0.75), ends(0.013, 0.965)], [0.0105, 0.0120, 0.0118, 0.0080, 0.0064, 0.0078]), egg(at(0, 0.075), 0.0135))
    ulna = less(0.003, ulna, egg(el, 0.0120))
    pile.pair(solid(worn(ulna, 0.0004), *box_of([el, wr, up * 0.1 + el * 0.9], 0.036), 0.0032, int(104 * f)), "LowerArm.L", wr - el)
    s = -1.0 if (at(-0.016, 0.09) - ends(-0.02, 0.09)) @ unit(knuckle) < 0 else 1.0
    radius = blend(0.008, path([at(0.017 * s, 0.055), at(0.016 * s, 0.13), ends(-0.010, 0.42, 0.003), ends(-0.012, 0.75, 0.002), ends(-0.007, 0.97)], [0.0100, 0.0066, 0.0072, 0.0082, 0.0125]), path([ends(-0.013, 0.975), ends(0.002, 0.985)], [0.0110, 0.0100]))
    pile.pair(solid(worn(radius, 0.0004), *box_of([el, wr], 0.036), 0.0032, int(104 * f)), "LowerArm.L", wr - el)
    hand(pile, j, 4 if low else 5)
    # femur
    hip, knee, ankle, toe = j["UpperLeg.L"], j["LowerLeg.L"], j["Foot.L"], j["Toe.L"]
    at = frame_of(hip, knee, vec(1, 0, 0))
    f2 = blend(0.014, path([hip, hip + vec(0.030, -0.026, 0)], [0.0245, 0.0150]), path([hip + vec(0.046, 0.004, -0.008), at(0.036, 0.12), at(0.026, 0.40), at(0.010, 0.75), at(0.0, 0.93)], [0.0155, 0.0180, 0.0142, 0.0145, 0.0210]), egg(hip + vec(0.012, -0.062, -0.018), 0.0100))
    f2 = blend(0.010, f2, path([knee + vec(-0.021, 0.004, -0.010), knee + vec(-0.019, 0.004, 0.010)], [0.0205, 0.0185]), path([knee + vec(0.021, 0.004, -0.010), knee + vec(0.019, 0.004, 0.010)], [0.0195, 0.0185]))
    pile.pair(solid(worn(f2, 0.0006), *box_of([hip, knee, hip + vec(0.03, 0.02, 0)], 0.050), 0.0040, int(180 * f)), "UpperLeg.L", knee - hip)
    pile.pair(solid(worn(egg(knee + vec(0, 0.002, 0.040), (0.0190, 0.0215, 0.0105)), 0.0004), *box_of([knee + vec(0, 0, 0.04)], 0.032), 0.0040, int(26 * f)), "LowerLeg.L")
    # shin
    at = frame_of(knee, ankle, vec(1, 0, 0))
    f3 = blend(0.014, path([knee + vec(-0.017, -0.030, 0), knee + vec(0.017, -0.030, 0)], [0.0180, 0.0180]), path([at(0, 0.09, 0.0), at(-0.004, 0.20, 0.004), at(-0.006, 0.55, 0.004), at(-0.004, 0.86), at(-0.002, 0.965)], [0.0230, 0.0160, 0.0122, 0.0120, 0.0180]), egg(at(-0.002, 0.135, 0.020), (0.0085, 0.0150, 0.0085)),
               path([at(-0.018, 0.955), at(-0.022, 1.0)], [0.0105, 0.0085]))
    front = at(0, 0.5, 1.0) - at(0, 0.5, 0.0)
    if front[2] < 0:  # the crest of the shin is in front
        g = f3
        f3 = lambda p, g=g: g(np.stack([p[:, 0], p[:, 1], 2 * np.interp(p[:, 1], [ankle[1], knee[1]], [ankle[2], knee[2]]) - p[:, 2]], 1))
    pile.pair(solid(worn(f3, 0.0005), *box_of([knee, ankle], 0.046), 0.0040, int(154 * f)), "LowerLeg.L", ankle - knee)
    s = np.array([0.085, 0.13, 0.45, 0.85, 0.97, 1.03])
    pile.pair(turned([at(0.036, 0.085), at(0.034, 0.13), at(0.026, 0.45, -0.004), at(0.022, 0.85, -0.002), at(0.024, 0.97), at(0.024, 1.03)], [0.0100, 0.0065, 0.0056, 0.0056, 0.0096, 0.0070], [0.0100, 0.0065, 0.0060, 0.0056, 0.0105, 0.0080], (1, 0, 0), 4 if low else 6), "LowerLeg.L", ankle - knee)
    foot(pile, ankle, toe, low)


def bone(a, b, thick, side, sides, flat=0.85, base=1.25, end=1.12):
    """One of the small ones: a waist between two knuckles."""
    d = b - a
    s = np.array([-0.02, 0.10, 0.36, 0.72, 0.94])
    w = thick * np.array([base * 0.80, base, 0.66, 0.62, end])
    if sides < 6:
        s, w = s[[0, 2, 3, 4]], w[[1, 2, 3, 4]]
    return turned(a + s[:, None] * d, w, w * flat, side, sides)


def hand(pile, j, sides):
    wr = j["Wrist.L"]
    across = unit(j["Pinky2.L"] - j["Index2.L"])
    reach = j["Middle2.L"] - wr
    out = unit(np.cross(across, reach))
    lumps = [egg(wr + reach * s + across * q + out * o, r) for s, q, o, r in ((0.08, -0.013, 0, 0.0100), (0.07, 0.001, 0.001, 0.0100), (0.10, 0.014, 0, 0.0085), (0.23, -0.020, -0.002, 0.0085), (0.25, -0.009, 0.001, 0.0082), (0.25, 0.003, 0.001, 0.0095), (0.24, 0.015, 0, 0.0092))]
    pile.pair(solid(blend(0.0025, *lumps), *box_of([wr, wr + reach * 0.3], 0.040), 0.0030, 64 if sides < 5 else 140), "Wrist.L", reach)
    for k, n in enumerate(FINGERS):
        two, three, four = (j[f"{n}{i}.L"] for i in (2, 3, 4))
        root = wr + reach * 0.31 + across * (-0.0165 + 0.0112 * k)
        r = 0.0068 - 0.0005 * k
        pile.pair(bone(root, two, r, across, sides), "Wrist.L", two - root)
        pile.pair(bone(two, three, r * 0.94, across, sides), f"{n}2.L", three - two)
        pile.pair(bone(three, four, r * 0.84, across, sides), f"{n}3.L", four - three)
        tip = four + unit(four - three) * 0.021
        pile.pair(bone(four, tip, r * 0.76, across, sides, 0.75, 1.2, 0.6), f"{n}4.L", tip - four)
    one, two, three = (j[f"Thumb{i}.L"] for i in (1, 2, 3))
    side = np.cross(two - one, out)
    pile.pair(bone(one, two, 0.0074, side, sides), "Thumb1.L", two - one)
    pile.pair(bone(two, three, 0.0068, side, sides), "Thumb2.L", three - two)
    tip = three + unit(three - two) * 0.026
    pile.pair(bone(three, tip, 0.0060, side, sides, 0.75, 1.2, 0.65), "Thumb3.L", tip - three)


def foot(pile, ankle, toe, low):
    x, z = ankle[0], ankle[2]
    heel = blend(0.010, egg((x, ankle[1] - 0.012, z + 0.004), (0.0200, 0.0190, 0.0260)), path([(x, 0.050, z + 0.012), (x + 0.004, 0.036, z - 0.020), (x + 0.004, 0.030, z - 0.046)], [0.0170, 0.0185, 0.0190]),
                 egg((x - 0.010, 0.066, z + 0.034), (0.0170, 0.0150, 0.0130)), egg((x + 0.012, 0.048, z + 0.038), (0.0145, 0.0130, 0.0190)), egg((x - 0.012, 0.058, z + 0.054), (0.0190, 0.0125, 0.0120)))
    pile.pair(solid(worn(heel, 0.0006), *box_of([(x, 0.05, z - 0.05), (x, 0.08, z + 0.055)], 0.042), 0.0036, 96 if low else 180), "Foot.L", (0, 0, 1))
    sides = 4 if low else 5
    for k in range(5):  # from the great toe outwards
        a = vec(x - 0.022 + 0.0118 * k, 0.056 - 0.0055 * k, z + 0.064 - 0.004 * k)
        b = vec(x - 0.034 + 0.0175 * k, 0.0125, z + 0.136 - 0.0075 * k - (0.004 if k == 0 else 0))
        r = 0.0098 if k == 0 else 0.0064
        pile.pair(bone(a, b, r, (1, 0, 0), sides, 1.0), "Foot.L", b - a)
        long = (0.026, 0.022) if k == 0 else (0.034 - 0.0024 * k, 0.0) if low else (0.026, 0.022) if k == 0 else (0.020 - 0.0015 * k, 0.016 - 0.0012 * k)
        d = unit(vec(0.10 * (k - 1.0) * 0.6, -0.02, 1))
        c = b + d * long[0]
        pile.pair(bone(b, c, r * 0.86, (1, 0, 0), sides, 0.8), "Foot.L", d)
        if low and k:
            continue
        e = c + unit(d + vec(0, -0.25, 0)) * long[1]
        pile.pair(bone(c, e, r * 0.74, (1, 0, 0), sides, 0.7, 1.2, 0.8), "Foot.L", d)


# ---- what still holds them together

def strand(heap, w, rows, a, b, wide, turn, joints, sag=0.0, thick=0.0016, steps=4):
    """A dried cord from a to b, flat, narrow in the middle; `joints`: what its two ends hang on."""
    s = np.linspace(0, 1, steps)
    d = b - a
    side = unit(np.cross(d, turn))
    out = np.cross(unit(d), side)
    p = a + s[:, None] * d + (np.sin(np.pi * s) * sag)[:, None] * out
    half = wide * (0.36 + 0.34 * np.abs(2 * s - 1) ** 1.4)
    th = np.linspace(0, 2 * np.pi, 4) + 0.5
    ring = p[None] + half[None, :, None] * np.cos(th)[:, None, None] * side + ((thick + half * 0.25) * np.where((s == 0) | (s == 1), 0.12, 1.0))[None, :, None] * np.sin(th)[:, None, None] * out
    heap.grid(ring, np.stack([np.tile(th[:, None] * 0.02, (1, steps)), np.tile(s * np.linalg.norm(d) * 3, (4, 1))], -1))
    k = ease(0.15, 0.85, s)[:, None]
    row = rows(joints[0]) * (1 - k) + rows(joints[1]) * k
    w.append(np.tile(row, (4, 1)))


def sinew(j, bones, weights_at, cage_joint, seats):
    """-> verts, tris, uvs, weights: at every joint something runs across."""
    heap, w = gear.Heap(), []
    rows = Pile(bones).row
    def pair(a, b, wide, turn, joints, **k):
        for s in (1, -1):
            m = vec(s, 1, 1)
            strand(heap, w, rows, np.asarray(a) * m, np.asarray(b) * m, wide, np.asarray(turn, float) * m, [{(n if s > 0 else n.replace(".L", ".R")): x for n, x in ({q: 1.0} if isinstance(q, str) else q).items()} for q in joints], **k)
    up, el, wr, hip, knee, ankle = (j[n + ".L"] for n in ("UpperArm", "LowerArm", "Wrist", "UpperLeg", "LowerLeg", "Foot"))
    h = j["Head"]
    pair((0.036, h[1] - 0.006, h[2] - 0.022), (0.016, 1.545, -0.030), 0.011, (1, 0, 0), ["Head", cage_joint])
    pair((0.050, h[1] - 0.012, h[2] + 0.000), (0.026, 1.512, 0.062), 0.010, (0, 0, 1), ["Head", cage_joint])
    pair((0.014, h[1] - 0.010, h[2] + 0.010), (0.012, 1.560, 0.022), 0.012, (0, 0, 1), ["Head", cage_joint])
    arm = unit(el - up)
    for o, tw in ((vec(0.022, 0.018, 0.012), (0, 0, 1)), (vec(-0.004, 0.012, 0.030), (0, 0, 1)), (vec(-0.006, 0.010, -0.030), (1, 0, 0))):
        pair(up + o * 0.95, up + arm * 0.085 + o * 0.42, 0.013, tw, ["Shoulder.L", "UpperArm.L"], sag=0.006)
    pair((0.150, 1.470, -0.045), up + arm * 0.06 + vec(-0.012, -0.004, -0.008), 0.014, (0, 0, 1), ["Shoulder.L", "UpperArm.L"])
    pair((0.105, 1.462, 0.062), up + arm * 0.05 + vec(-0.006, 0, 0.012), 0.013, (0, 1, 0.3), [cage_joint, "UpperArm.L"])
    fore = unit(wr - el)
    bend = unit(np.cross(el - up, wr - el))
    for s in (1, -1):
        pair(el - arm * 0.034 + bend * 0.021 * s, el + fore * 0.040 + bend * 0.015 * s, 0.011, unit(arm + fore), ["UpperArm.L", "LowerArm.L"], sag=0.003)
        q = unit(j["Pinky2.L"] - j["Index2.L"])
        pair(wr - fore * 0.030 + q * 0.012 * s, wr + unit(j["Middle2.L"] - wr) * 0.036 + q * 0.014 * s, 0.009, np.cross(q, fore), ["LowerArm.L", "Wrist.L"], sag=0.003 * s)
    for o, e in (((0.026, 0.046, 0.022), (0.030, -0.060, 0.012)), ((0.006, 0.040, 0.034), (0.020, -0.070, 0.016)), ((0.010, 0.030, -0.036), (0.040, -0.020, -0.022)), ((-0.020, -0.030, 0.026), (0.016, -0.085, 0.010))):
        pair(hip + vec(*o), hip + vec(*e), 0.014, (0, 0, 1) if o[2] > 0 else (1, 0, 0.2), ["Body", "UpperLeg.L"])
    pair(knee + vec(0, 0.085, 0.024), knee + vec(0, 0.018, 0.047), 0.013, (0, 0, 1), ["UpperLeg.L", "LowerLeg.L"])
    pair(knee + vec(0, -0.012, 0.046), knee + vec(0, -0.075, 0.030), 0.010, (0, 0, 1), ["LowerLeg.L", "LowerLeg.L"])
    for s in (1, -1):
        pair(knee + vec(0.040 * s, 0.030, 0.000), knee + vec(0.030 * s, -0.052, 0.002), 0.012, (s, 0, 0), ["UpperLeg.L", "LowerLeg.L"])
        pair(knee + vec(0.018 * s, 0.050, -0.022), knee + vec(0.016 * s, -0.056, -0.018), 0.012, (0, 0, -1), ["UpperLeg.L", "LowerLeg.L"], sag=0.004)
        pair(ankle + vec(0.024 * s, 0.030, 0), ankle + vec(0.018 * s, -0.030, 0.010), 0.011, (s, 0, 0), ["LowerLeg.L", "Foot.L"])
    pair(ankle + vec(0, 0.110, -0.014), ankle + vec(0.004, -0.045, -0.058), 0.010, (0, 0, -1), ["LowerLeg.L", "Foot.L"])
    pair(ankle + vec(-0.004, 0.036, 0.018), ankle + vec(-0.010, -0.024, 0.052), 0.012, (0, 0, 1), ["LowerLeg.L", "Foot.L"])
    # along the back, and the belly's last cords
    ys = np.linspace(1.045, 1.30, 6)
    for s in (1, -1):
        for x, o, wide in ((0.022, -0.032, 0.0075), (0.017, 0.017, 0.0065)):
            p = np.stack([np.full(6, x * s), ys, spine_z(ys) + o], 1)
            th = np.linspace(0, 2 * np.pi, 4) + 0.5
            half = wide * (0.8 + 0.25 * np.sin(np.arange(6) * 2.1 + s))
            ring = p[None] + half[None, :, None] * np.cos(th)[:, None, None] * vec(1, 0, 0) + 0.0035 * np.sin(th)[:, None, None] * vec(0, 0, 1)
            heap.grid(ring, np.stack([np.tile(th[:, None] * 0.02, (1, 6)), np.tile(ys * 3, (4, 1))], -1))
            w.append(np.tile(np.stack([weights_at(y) if isinstance(weights_at(y), np.ndarray) else rows(weights_at(y)) for y in ys]), (4, 1)))
    v, t, u, x = plate.finish(heap, np.concatenate(w))
    return v, t, u, x, np.ones(len(v))


def skins(seats, joint, bones, patches, seed=3):
    """Shreds of dry hide left between the ribs. The edge distance lets the shader tear them."""
    heap, edges, rng = gear.Heap(), [], np.random.default_rng(seed)
    high = {k: 1.492 - 0.0205 * (k - 1) for k in range(1, 11)}
    for k, side, a0, a1 in patches:
        rims = []
        for q in (k, k + 1):
            a, b, mid, fall = CAGE[q]
            s = np.linspace(a0, a1, 8)
            phi = np.pi - 0.20 - s * (np.pi - 0.70)
            rims.append(np.stack([side * a * 1.13 * np.sin(phi) ** 0.86, seats[f"T{q}"][1] + 0.006 - fall * ease(0.02, 0.92, s), mid + b * np.sign(np.cos(phi)) * np.abs(np.cos(phi)) ** 0.9], 1))
        f = np.linspace(0, 1, 4)
        grid = np.stack([rims[0] * (1 - x) + rims[1] * x for x in f])
        inwards = grid * [1, 0, 1]
        grid = grid - inwards / np.linalg.norm(inwards, axis=2, keepdims=True) * (0.010 * np.sin(np.pi * f))[:, None, None]
        heap.grid(grid, np.stack([grid[..., 2] * 4 + grid[..., 0] * 4, grid[..., 1] * 4], -1))
        run = np.linspace(0, 1, 8)
        edges.append(np.tile(np.minimum(run, 1 - run) * 0.12 + rng.random(8) * 0.004, (4, 1)).ravel())
    row = Pile(bones).row(joint)
    v, t, u, w = plate.finish(heap, np.tile(row, (heap.n, 1)))
    return v, t, u, w, np.concatenate(edges)


def bound(heap, w, edges, rows, a, b, radius, turns, wide, joints, seed, fine):
    """A strip of linen wound round a limb, its turns not quite even; `joints`: at a, at b."""
    rng = np.random.default_rng(int(seed * 10))
    n = int(turns * (11 if fine else 7)) + 1
    s = np.linspace(0, 1, n)
    y = unit(b - a)
    x = unit(np.cross(y, vec(0.2, 0.1, 1)))
    z = np.cross(x, y)
    th = s * turns * 2 * np.pi + seed
    long = np.linalg.norm(b - a)
    r = np.interp(s, np.linspace(0, 1, len(radius)), radius) + 0.0018 * np.sin(th * 0.37 + seed) + rng.normal(0, 0.0007, n)
    ring = np.cos(th)[:, None] * x + np.sin(th)[:, None] * z
    mid = a + (s * long)[:, None] * y + r[:, None] * ring
    m = 5 if fine else 3
    lift = np.array([-0.0008, 0.0016, 0.0020, 0.0016, -0.0008] if fine else [0.0, 0.0024, 0.0])
    across = np.linspace(-0.5, 0.5, m)
    half = wide * (1 + 0.18 * np.sin(th * 0.61 + 2 * seed))
    grid = mid[None] + (across[:, None] * half[None])[..., None] * y + lift[:, None, None] * ring[None]
    run = s * turns * 2 * np.pi * np.mean(radius)
    heap.grid(grid, np.stack([np.tile(run * 6, (m, 1)), np.tile(across[:, None] * wide * 6, (1, n))], -1))
    k = ease(0.25, 0.75, s)[:, None]
    w.append(np.tile(rows(joints[0]) * (1 - k) + rows(joints[1]) * k, (m, 1)))
    edges.append(np.tile(np.minimum(np.minimum(run, run[-1] - run) + 0.003, 0.05)[None], (m, 1)).ravel() * np.repeat([0.25] + [1] * (m - 2) + [0.25], n))


def linen(j, bones, where, fine):
    """Strips wound over the joints that show most. `where`: names of WINDS."""
    heap, w, edges, rows = gear.Heap(), [], [], Pile(bones).row
    for k, (limb, side) in enumerate(where):
        q = lambda n: j[f"{n}.{side}"]
        up, el, wr, hip, knee, ankle = (q(n) for n in ("UpperArm", "LowerArm", "Wrist", "UpperLeg", "LowerLeg", "Foot"))
        i = lambda a, b, s: a + (b - a) * s
        a, b, r, turns, wide, on = {
            "elbow": (i(up, el, 0.80), i(el, wr, 0.20), [0.019, 0.031, 0.026], 4, 0.026, ("UpperArm", "LowerArm")),
            "fore": (i(el, wr, 0.42), i(el, wr, 0.97), [0.022, 0.021, 0.026], 6, 0.024, ("LowerArm", "LowerArm")),
            "upper": (i(up, el, 0.30), i(up, el, 0.62), [0.018, 0.016], 4, 0.024, ("UpperArm", "UpperArm")),
            "knee": (i(hip, knee, 0.86), i(knee, ankle, 0.17), [0.030, 0.054, 0.044], 4, 0.034, ("UpperLeg", "LowerLeg")),
            "shin": (i(knee, ankle, 0.30), i(knee, ankle, 0.80), [0.034, 0.030, 0.029], 6, 0.034, ("LowerLeg", "LowerLeg")),
            "ankle": (i(knee, ankle, 0.90), ankle + vec(0, -0.020, 0.012), [0.034, 0.036], 3, 0.026, ("LowerLeg", "Foot")),
            "thigh": (i(hip, knee, 0.30) + vec(0.024 * np.sign(hip[0]), 0, 0), i(hip, knee, 0.62) + vec(0.014 * np.sign(hip[0]), 0, 0), [0.026, 0.022], 4, 0.036, ("UpperLeg", "UpperLeg")),
        }[limb]
        bound(heap, w, edges, rows, a, b, r, turns, wide, [f"{n}.{side}" for n in on], k * 1.7 + 0.4, fine)
    v, t, u, x = plate.finish(heap, np.concatenate(w))
    return v, t, u, x, np.concatenate(edges)


def grip(j, bones):
    """Leather wound round the palms: it fills the fist where flesh would have been."""
    heap, w, edges, rows = gear.Heap(), [], [], Pile(bones).row
    for side in "LR":
        wr, reach = j[f"Wrist.{side}"], j[f"Middle2.{side}"] - j[f"Wrist.{side}"]
        across = unit(j[f"Pinky2.{side}"] - j[f"Index2.{side}"])
        out = unit(np.cross(across, reach))
        for k in range(2):
            at = wr + reach * (0.48 + 0.24 * k) + across * 0.001
            th = np.linspace(0, 2 * np.pi, 9)
            ring = (np.sign(np.cos(th)) * np.abs(np.cos(th)) ** 0.7)[:, None] * across * (0.0285 + 0.002 * k) + (np.sign(np.sin(th)) * np.abs(np.sin(th)) ** 0.8)[:, None] * out * 0.0105
            tilt = reach * 0.07 * np.cos(th + k)[:, None]
            grid = np.stack([at + tilt + unit(reach) * o + ring * g for o, g in ((-0.0135, 0.93), (-0.010, 1.05), (0.010, 1.05), (0.0135, 0.93))])
            heap.grid(grid, np.stack([np.tile(th * 0.06, (4, 1)), np.tile(np.array([[-0.02], [-0.015], [0.015], [0.02]]), (1, 9))], -1))
            w.append(np.tile(rows(f"Wrist.{side}"), (4 * 9, 1)))
    v, t, u, x = plate.finish(heap, np.concatenate(w))
    return v, t, u, x, np.ones(len(v))


def crown(points, y, bones, seed=2):
    """A band of beaten metal with worn leaves standing on it, some of them gone."""
    p = points[np.abs(points[:, 1] - y) < 0.012]
    mid = vec(0.0, (p[:, 2].max() + p[:, 2].min()) / 2)
    count = 40
    th = np.linspace(-np.pi, np.pi, count + 1)
    r = plate.reach(p[:, [0, 2]], mid, th) + 0.004
    r = np.maximum(r, 0.5 * (np.roll(r, 1) + np.roll(r, -1)))
    lean = 0.010 * np.cos(th)
    leaf = np.abs((th / (2 * np.pi) * 8 + 0.5) % 1.0 - 0.5) * 2  # 0 at the point of a leaf
    tall = np.array([0.050, 0.030, 0.044, 0.012, 0.047, 0.040, 0.016, 0.046])[(np.floor(th / (2 * np.pi) * 8 + 0.5).astype(int)) % 8]
    top = 0.020 + tall * np.clip(1 - leaf * 1.35, 0, 1) ** 0.8
    heap = gear.Heap()
    rowsets = [(-0.002, 0.0 * top - 0.009), (0.0022, 0 * top - 0.010), (0.0034, 0 * top - 0.006), (0.0016, 0 * top - 0.002), (0.0034, 0 * top + 0.011), (0.004, 0.016 + (top - 0.016) * 0.55), (0.009, top), (0.0, 0.016 + (top - 0.016) * 0.5), (-0.002, 0 * top + 0.010), (-0.002, 0 * top - 0.009)]
    grid = np.stack([np.stack([mid[0] + (r + o) * np.sin(th), y + h + lean, mid[1] + (r + o) * np.cos(th)], 1) for o, h in rowsets])
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(grid, axis=0), axis=2).mean(1))])
    heap.grid(grid, np.stack([np.tile(th * 0.1 / plate.TILE, (len(grid), 1)), np.tile(run[:, None] / plate.TILE, (1, count + 1))], -1))
    w = np.zeros((heap.n, len(bones)))
    w[:, bones.index("Head")] = 1
    return plate.finish(heap, w)


def make(body, bones, eyes, spec):
    """-> bones {node: (verts, tris, uvs, tri_uvs, weights, normals, how open)}, the rest {node: (verts, tris, uvs, weights, edge)}"""
    low, joint, j = spec.get("low", True), "Torso", body.joints
    pile = lambda: Pile(bones)
    marks = [(1.045, {"Body": 1.0}), (1.125, {"Abdomen": 1.0}), (1.215, {"Abdomen": 1.0}), (1.245, {"Torso": 1.0}), (1.535, {"Torso": 1.0}), (1.56, {"Torso": 0.45, "Chest": 0.55}), (1.605, {"Neck": 1.0}), (1.66, {"Neck": 1.0}), (1.70, {"Neck": 0.5, "Head": 0.5})]
    if "marks" in spec:
        marks = [(y, w) for y, w in spec["marks"]]
        joint = spec["cage"]
    table = np.stack([pile().row(w) for _, w in marks])

    def weights_at(y):
        return np.stack([np.interp(y, [m[0] for m in marks], table[:, k]) for k in range(table.shape[1])])

    class Blocks(Pile):
        def put(self, piece, joints, along=(0, 1, 0), dim=None):
            if isinstance(joints, np.ndarray) and joints.ndim == 1:
                joints = np.tile(joints, (len(piece[0]), 1))
            super().put(piece, joints, along, dim)

    out = {}
    a = Blocks(bones)
    head(a, eyes, spec, (1000, 280) if low else (1500, 440), low)
    out["Skull"] = a.out()
    b = Blocks(bones)
    seats = column(b, weights_at, {"L": 70, "T": 38, "C": 44} if low else {"L": 110, "T": 50, "C": 60})
    girdle(b, j, low)
    out["Spine"] = b.out()
    b = Blocks(bones)
    cage(b, seats, joint, spec, low)
    out["Cage"] = b.out()
    c = Blocks(bones)
    basin = pelvis(j)
    m = solid(basin, (-0.185, 0.870, -0.095), (0.185, 1.140, 0.095), 0.0040, 400 if low else 750)
    c.put(m, "Body", dim=hollow(basin, m[0], m[1]))
    limbs(c, j, low)
    out["Limbs"] = c.out()
    ends = {"Sinew": sinew(j, bones, weights_at, joint, seats), "Hidebits": skins(seats, joint, bones, spec.get("patches", [])) if spec.get("patches") else None,
            "Linen": linen(j, bones, [tuple(x) for x in spec.get("linen", [])], False) if spec.get("linen") else None, "Grip": grip(j, bones)}
    return out, ends


# ---- the look of old bone

def sheet(size=1024):
    """-> colour, height, roughness: stained, long-grained, crazed, pitted."""
    n = lambda f, s: gear.noise(size, f, s)
    grain = np.zeros((size, size))
    for k, (f, amp) in enumerate(((50, 0.5), (110, 0.3), (200, 0.15))):  # drawn out along v
        a = n(f, 20 + k)
        from scipy.ndimage import uniform_filter1d
        grain += amp * uniform_filter1d(a, size // 14, axis=0, mode="wrap") * 3
    broad, mid, fine = n(4, 1) * 0.7 + n(9, 2) * 0.5, n(26, 3), n(120, 4)
    lines = np.minimum(np.abs(n(11, 5) + 0.35 * n(40, 6) + 0.5 * grain * 0.3), np.abs(n(7, 7) + 0.3 * n(50, 8)) * 1.4)
    crack = np.exp(-(lines / 0.020) ** 2) * np.clip(0.4 + n(5, 9) * 1.6, 0, 1)
    pits = np.clip((n(95, 10) - 0.62) * 4, 0, 1) * np.clip(0.3 + n(8, 11) * 1.5, 0, 1)
    stain = np.clip(0.45 + broad * 0.42 + mid * 0.14, 0, 1)[..., None]
    pale, brown = np.array([0.66, 0.59, 0.46]), np.array([0.36, 0.27, 0.165])
    col = pale * (1 - stain) + brown * stain
    green = np.clip(n(6, 12) * 1.4 - 0.55, 0, 1)[..., None]
    col = col * (1 - green * 0.45) + np.array([0.27, 0.27, 0.17]) * green * 0.45
    col = col * (1 + 0.075 * grain + 0.035 * fine + 0.09 * mid)[..., None]
    col = col * (1 - 0.55 * crack - 0.40 * pits)[..., None]
    height = 0.07 * grain + 0.03 * fine + 0.07 * mid - 0.40 * crack - 0.22 * pits
    rough = np.clip(0.74 + 0.12 * stain[..., 0] - 0.10 * grain * 0.5 + 0.15 * crack, 0.55, 0.96)
    return np.clip(col, 0, 1), height, rough
