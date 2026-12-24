"""The pieces arms are put together from, for tools/build_arms.py. Point up, grip centre at the origin, metres."""
import numpy as np
from scipy.interpolate import CubicSpline, PchipInterpolator

from solid import Part, block, bump, ease, oval, sheet, sweep, turned, upright


def through(points, x):
    p = np.asarray(points, float)
    return PchipInterpolator(p[:, 0], p[:, 1:], axis=0)(np.clip(x, p[0, 0], p[-1, 0]))


def smooth(points):
    """The line of a curved blade through [(where, how far aside)]: no corner anywhere."""
    q = np.asarray(points, float)
    return CubicSpline(q[:, 0], q[:, 1], bc_type="natural")


def blade(base, length, wide, thick, fuller=None, single=False, tip=0.10, tip_power=2.0, bend=None, rows=30, nicks=(), look=None, hollow=0.0, notch=None, name="blade"):
    """`wide`, `thick`: [(share of the length, metres)]. `fuller`: (half width as a share, depth, ends at). `single`:
    one edge, towards +x, and a back. `bend`: [(share, metres sideways)]. `nicks`: [(share, side, depth)]."""
    t = np.concatenate([np.linspace(0, 1 - tip, rows), 1 - tip * (1 - np.sin(np.linspace(0, np.pi / 2, 12)[1:-1])), [1.0]])
    for at, _, d in nicks:
        t = np.concatenate([t, [at - 1.6 * d / length, at, at + 1.3 * d / length]])
    if fuller:
        t = np.concatenate([t, fuller[2] + np.array([-0.045, -0.02, -0.008, 0.0])])
    t = np.unique(np.round(np.clip(t, 0, 1), 6))
    w = through(wide, t)[:, 0] / 2
    way = smooth(bend) if bend else lambda q: 0 * q
    past = np.clip((t - (1 - tip)) / tip, 0, 1)
    w = w * np.maximum(1 - past ** tip_power, 0) ** (1 / tip_power if tip_power > 1.4 else 1.0)
    z = through(thick, t)[:, 0] / 2 * (1 - 0.55 * past ** 2)
    z[-1], w[-1] = 0, 0
    f, depth, ends = fuller or (0.34, 0.0, 0.0)
    sink = depth * np.sqrt(np.clip((ends - t) / 0.045, 0, 1))
    left, right = -w.copy(), w.copy()
    for at, side, d in nicks:
        k = int(np.argmin(np.abs(t - at)))
        if side > 0:
            right[k] -= d
        else:
            left[k] += d
    if single:
        # back, back corner, fuller under the back, the long bevel, edge
        xs = np.array([-1.0, -0.78, -0.62, -0.46, -0.30, 0.42, 1.0])
        lens = np.array([0.92, 1.0, 1.0, 1.0, 1.0, 0.80, 0.0])
        cut = np.array([0, 0, 0.8, 1.0, 0, 0, 0.0])
        creases = [0, 4 if depth else 5, 5, 6]
    else:
        xs = np.array([-1.0, -f, -0.74 * f, -0.4 * f, 0, 0.4 * f, 0.74 * f, f, 1.0])
        lens = (1 - np.abs(xs)) / (1 - f)
        lens = np.where(np.abs(xs) <= f, 1.0, lens)
        if not depth:
            lens = np.where(np.abs(xs) <= f, 1.0 + 0.0 * xs, lens)
        if hollow:  # diamond, ground hollow: a ridge down the middle
            lens = 1 - np.abs(xs) ** (1 - hollow)
        cut = np.array([0, 0, 0.78, 1.0, 1.0, 1.0, 0.78, 0, 0])
        creases = [0, 1, 7, 8] if not hollow else [0, 4, 8]
    n = len(xs)
    x = np.where(xs[None] < 0, -left[:, None] * xs[None], right[:, None] * xs[None])
    d = z[:, None] * lens - sink[:, None] * cut
    front, back = np.stack([x, d], -1), np.stack([x, -d], -1)[:, ::-1]
    if single:
        ring = np.concatenate([front, back[:, 1:]], 1)  # the back is flat, the edge is one line
        creases = creases + [2 * (n - 1) - c for c in creases if c < n - 1]
    else:
        ring = np.concatenate([front, back[:, 1:-1]], 1)
        creases = creases + [2 * (n - 1) - c for c in creases if 0 < c < n - 1]
    path = np.stack([way(t), base + t * length, t * 0], 1)
    look = dict(look or {})
    if single:  # only the one edge knows the whetstone
        look["keen"] = lambda s: ease(-0.002, 0.003, s.p[:, 0] - way(np.clip((s.p[:, 1] - base) / length, 0, 1)))
    p = sweep(path, ring, cap=(True, False), skin="steel", cols=creases, look=look, dense=(2.3, 1.0), name=name)
    return p


def grip(lo, hi, rx, rz, skin="leather", look=None, swell=0.0008, waist=0.0, risers=(), power=2.3, n=16, name="grip", dense=(1.35, 1.35)):
    ys = [lo, hi] + list(np.linspace(lo, hi, 9)[1:-1])
    for r in risers:
        ys += [r - 0.0042, r - 0.0016, r + 0.0016, r + 0.0042]
    ys = np.unique(np.round(ys, 5))
    s = (ys - lo) / (hi - lo)
    k = 1 + swell / rx * np.sin(s * np.pi) - waist * bump(s, 0.62, 0.3)
    k = k + sum(0.10 * bump(ys, r, 0.0024) for r in risers)
    cuts = np.stack([oval(rx * q, rz * q, n, power) for q in k])
    return upright(ys, cuts, skin=skin, look=look or {}, name=name, dense=dense)


def haft(lo, hi, r, foot=None, head=None, lean=0.0, knob=0.0, wobble=0.0, look=None, rows=18, n=12, flat=0.86, skin="wood", seed=1, name="haft"):
    """A stick: `r` at the hand, `foot` and `head` at its ends, `lean` bows it, `knob` keeps it from slipping out."""
    foot, head = foot or r, head or r
    ys = np.concatenate([np.linspace(lo, hi, rows), lo + np.array([0.008, 0.02, 0.035]) if knob else []])
    ys = np.unique(np.round(ys, 5))
    s = (ys - lo) / (hi - lo)
    rr = np.interp(ys, [lo, 0.0, hi] if lo < 0 < hi else [lo, (lo + hi) / 2, hi], [foot, r, head])
    rr = rr + knob * bump(ys, lo + 0.008, 0.016)
    rng = np.random.default_rng(seed)
    a = rng.random(6) * 6.28
    x = lean * (4 * s * (1 - s)) + wobble * (np.sin(ys * 9 + a[0]) + 0.5 * np.sin(ys * 23 + a[1])) * ease(0, 0.12, np.abs(ys))
    z = wobble * (np.sin(ys * 11 + a[2]) + 0.5 * np.sin(ys * 19 + a[3])) * ease(0, 0.12, np.abs(ys))
    cuts = np.stack([oval(q, q * flat, n, 2.2) for q in rr])
    if wobble:
        ang = np.linspace(0, 2 * np.pi, n, endpoint=False)
        cuts = cuts * (1 + 0.07 * np.sin(ang[None] * 2 + ys[:, None] * 14 + a[4]) + 0.05 * np.sin(ang[None] * 3 - ys[:, None] * 31))[..., None]
    x0 = np.interp(0, ys, x)
    return sweep(np.stack([x - x0, ys, z - np.interp(0, ys, z)], 1), cuts, skin=skin, look=look or {}, name=name, dense=(1.2, 1.0))


def cross(y, reach, tall, deep, ends=1.25, droop=0.0, twist=0.0, cut=0.0022, end_len=0.16, skin="iron", look=None, mid=1.25, name="guard"):
    """A cross guard along x: thicker at the blade, `ends` flared, `droop` towards the point."""
    x = np.array([-1, -1 + end_len * 0.5, -1 + end_len, -0.55, -0.22, -0.10, 0, 0.10, 0.22, 0.55, 1 - end_len, 1 - end_len * 0.5, 1.0])
    a = np.abs(x)
    k = 0.82 + (mid - 0.82) * ease(0.30, 0.06, a) + (ends - 0.82) * ease(1 - end_len * 1.3, 1.0, a)
    cuts = np.stack([block(deep * (0.9 * q + 0.1) if False else deep * min(q, 1.12), tall * q, cut) for q in k])
    path = np.stack([x * reach, y + droop * a ** 2.2 + twist * x, 0 * x], 1)
    return sweep(path, cuts, side=(0, 0, 1), skin=skin, look=look or {}, cols=range(8), name=name, dense=(1.3, 1.3))


def wheel(y, r, t, look=None, skin="iron", name="pommel"):
    """A wheel pommel: a disc on edge with a raised face."""
    p = [(0, -t * 0.62), (r * 0.50, -t * 0.62), (r * 0.60, -t * 0.50), (r * 0.72, -t * 0.50), (r * 0.94, -t * 0.34), (r, -t * 0.18), (r, t * 0.18),
         (r * 0.94, t * 0.34), (r * 0.72, t * 0.50), (r * 0.60, t * 0.50), (r * 0.50, t * 0.62), (0, t * 0.62)]
    return turned(p, 22, axis="z", at=(0, y, 0), creases=(1, 2, 3, 4, 7, 8, 9, 10), skin=skin, look=look or {}, name=name, dense=(1.2, 1.2))


def knob(profile, squash=0.85, n=16, skin="iron", look=None, creases=(), name="pommel"):
    return turned(profile, n, squash, creases=creases, skin=skin, look=look or {}, name=name, dense=(1.2, 1.2))


def ring(lo, hi, rx, rz, thick=0.003, skin="iron", look=None, n=16, power=2.2, x=0.0, z=0.0, name="band"):
    """A band round a stick."""
    c = min(thick * 0.6, (hi - lo) * 0.3)
    ys = [lo, lo, lo + c, hi - c, hi, hi]
    add = [-0.0005, thick - c, thick, thick, thick - c, -0.0005]
    p = sweep(np.stack([np.full(6, x), np.array(ys), np.full(6, z)], 1) + np.array([[0, 1e-6 * k, 0] for k in range(6)]),
              np.stack([oval(rx + a, rz + a, n, power) for a in add]), cap=(False, False), creases=(1, 2, 3, 4), skin=skin, look=look or {}, name=name)
    return p


def rivet(at, way, r=0.004, high=0.0022, skin="iron", look=None, n=8):
    prof = [(r * 1.0, -0.001), (r, high * 0.25), (r * 0.72, high * 0.8), (0, high)]
    p = turned(prof, n, skin=skin, look=look or {"wear": 1.2}, name="rivet")
    w = np.asarray(way, float) / np.linalg.norm(way)
    s = np.cross(w, [0.0, 0.2, 1.0] if abs(w[2]) < 0.9 else [1.0, 0, 0])
    s /= np.linalg.norm(s)
    return p.move(np.stack([s, w, np.cross(s, w)], 1), at)


def plate(profile, y=0.0, bulge=0.0, skew=0.0, m=9, stations=15, creases=(), look=None, skin="steel", name="bit", z=0.0, sharp=None):
    """An axe bit drawn out along x: `profile` [(x, low, high, thickness)]. The far end bows out by `bulge`; `sharp`
    is where the ground bevel begins."""
    p, look = np.asarray(profile, float), dict(look or {})
    if sharp is not None:
        look["keen"] = lambda s: ease(sharp - 0.030, sharp - 0.004, s.p[:, 0])
    xs = np.linspace(p[0, 0], p[-1, 0], stations)
    if sharp is not None:
        xs = np.unique(np.concatenate([xs[np.abs(xs - sharp) > 0.004], [sharp]]))
    v = through(p, xs)
    q = np.linspace(-1, 1, m)
    far = ((xs - xs[0]) / (xs[-1] - xs[0]))[:, None]
    mid, half = (v[:, 0] + v[:, 1])[:, None] / 2, (v[:, 1] - v[:, 0])[:, None] / 2
    yy = mid + half * q[None]
    xx = xs[:, None] + bulge * far ** 1.6 * (1 - q[None] ** 2) + skew * far * q[None]
    zz = v[:, 2:3] / 2 * (1 - 0.35 * np.abs(q[None]) ** 6)
    front, back = np.stack([xx, yy + y, zz + z], -1), np.stack([xx, yy + y, -zz + z], -1)[:, ::-1]
    pts = np.concatenate([front, back], 1)
    first = np.repeat(pts[:1].mean(1, keepdims=True), 2 * m, 1)
    last = pts[-1:].copy()
    last[..., 2] = z
    hard = [1] + ([int(np.argmin(np.abs(xs - sharp))) + 1] if sharp is not None else []) + list(creases)
    return Part(np.concatenate([first, pts, last]), skin, rows=hard + [len(pts) + 1], cols=[0, m - 1, m, 2 * m - 1], look=look, name=name, dense=(1.0, 1.0))


def beam(stations, y=0.0, z=0.0, cut=0.006, skin="iron", look=None, name="head", soft=(), dense=(1, 1), at=None):
    """A forged block along x: [(x, height, depth)] with its corners taken off; crisp at every station but `soft`."""
    s = np.asarray(stations, float)
    cuts = np.stack([block(d, h, min(cut, 0.3 * min(h, d))) for _, h, d in s])
    path = np.stack([s[:, 0], np.full(len(s), y), np.full(len(s), z)], 1)
    if at is not None:
        path[:, 1] += at
    return sweep(path, cuts, side=(0, 0, 1), creases=[k for k in range(len(s)) if k not in soft], cols=range(8), skin=skin, look=look or {}, name=name, dense=dense)


def spike(root, tip, r0, r1=0.0008, sides=4, bow=(0, 0, 0), skin="iron", look=None, rows=7, name="spike", cols=None, power=1.0):
    root, tip, bow = (np.asarray(v, float) for v in (root, tip, bow))
    s = np.linspace(0, 1, rows)
    path = root + (tip - root) * s[:, None] + bow * (4 * s * (1 - s))[:, None]
    r = r0 + (r1 - r0) * s ** power
    a = np.linspace(0, 2 * np.pi, sides, endpoint=False)
    cuts = np.stack([np.stack([np.cos(a), np.sin(a)], 1) * q for q in r])
    way = tip - root
    side = np.array([0, 0, 1.0]) if abs(way[2]) < 0.9 * np.linalg.norm(way) else np.array([1.0, 0, 0])
    return sweep(path, cuts, side=side, skin=skin, look=look or {}, cols=range(sides) if cols is None else cols, name=name)


def tube(path, r, n=8, skin="iron", look=None, flat=1.0, side=(0, 0, 1), cols=(), name="tube", power=2.0, cap=(True, True), dense=(1, 1)):
    path = np.asarray(path, float)
    r = np.broadcast_to(np.asarray(r, float), (len(path),))
    return sweep(path, np.stack([oval(q, q * flat, n, power) for q in r]), side=side, skin=skin, look=look or {}, cols=cols, name=name, cap=cap, dense=dense)


def hoop(line, cut, out, skin="iron", look=None, cols=(), name="rim", dense=(1, 1)):
    """A band run round a closed line: cut x points along `out` (one direction a point), cut y along the board's z."""
    line, out = np.asarray(line, float), np.asarray(out, float)
    p = line[:, None] + cut[None, :, :1] * out[:, None] + cut[None, :, 1:] * np.array([0, 0, 1.0])
    return Part(np.concatenate([p, p[:1]]), skin, cols=cols, look=look or {}, name=name, dense=dense)


def outline(shape, n):
    """Points round a shield, evenly spaced, from the top, with the outward direction at each."""
    a = np.linspace(0, 2 * np.pi, 720, endpoint=False)
    q = shape(a)
    seg = np.linalg.norm(np.roll(q, -1, 0) - q, axis=1)
    run = np.concatenate([[0], np.cumsum(seg)])
    s = np.linspace(0, run[-1], n, endpoint=False)
    q = np.stack([np.interp(s, run, np.append(q[:, k], q[0, k])) for k in (0, 1)], 1)
    way = np.roll(q, -1, 0) - np.roll(q, 1, 0)
    out = np.stack([way[:, 1], -way[:, 0]], 1)
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    if (out * q).sum() < 0:
        out = -out
    return q, out


def board(shape, bend, thick, front, back, rim=None, n=48, rings=(0.0, 0.18, 0.36, 0.54, 0.72, 0.88, 0.97, 1.0), rim_skin="iron", hole=0.0):
    """A shield: two faces and what holds the edge. `rim`: (width, stands proud)."""
    q, out = outline(shape, n)
    f = np.array(rings)[:, None, None]
    if hole:
        f = np.maximum(f, hole)
    flat = q[None] * f
    parts = [sheet(flat, bend, thick / 2, "boards", {**front, "front": True}, name="face"),
             sheet(flat, bend, -thick / 2, "boards", {**back, "front": False}, flip=True, name="back")]
    zed = bend(q[:, 0], q[:, 1])
    line = np.stack([q[:, 0], q[:, 1], zed], 1)
    way = np.concatenate([out, np.zeros((n, 1))], 1)
    if rim:
        w, up = rim[0], thick / 2 + rim[1]
        cut = np.array([(-w, up - 0.0012), (-w * 0.9, up), (0.0005, up), (0.0032, up * 0.55), (0.0032, -up * 0.55), (0.0005, -up), (-w * 0.9, -up), (-w, -up + 0.0012)])
        parts.append(hoop(line, cut, way, rim_skin, rim[2] if len(rim) > 2 else {}, cols=(1, 2, 5, 6), name="rim", dense=(1.2, 0.7)))
    else:
        cut = np.array([(0.0, thick / 2), (0.0012, thick / 4), (0.0012, -thick / 4), (0.0, -thick / 2)])
        parts.append(hoop(line, cut, way, "wood", {**back.get("edge", {})}, cols=(0, 3), name="edge"))
    return parts, line, way


def strap(a, b, high, wide, thick=0.0035, look=None, skin="leather", rows=9, lift=0.0):
    """A loop of leather standing off the back of a board from a to b (points on it), `high` behind it."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    s = np.linspace(0, 1, rows)
    path = a + (b - a) * s[:, None]
    path[:, 2] -= high * np.sin(np.pi * np.clip((s - 0.06) / 0.88, 0, 1)) ** 0.55 + lift
    way = b - a
    side = np.array([-way[1], way[0], 0.0])
    return sweep(path, block(wide, thick, thick * 0.3), side=side, skin=skin, look={"pitch": 0, "stitch": 1, **(look or {})}, cols=range(8), name="strap")
