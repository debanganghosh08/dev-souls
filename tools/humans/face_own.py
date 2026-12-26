"""What tells one woman from the next: her own measures (face_forms.json, "own"), set as they are said, over the face found from
her picture. A picture taken from the side does not show them, and all five came out short below the eyes. Millimetres, coordinates as in heroine.py:
  sub seam chin   how high the foot of the nose, the meeting of the lips and the chin lie       sides   half widths of the face: at the
  cheekbones, the mouth, a third and two thirds down to the chin, just over it     hollow bone full   how far the cheek goes in, the bone over it out, the cheek beside the nose out
  apart eye tilt deep inner   middle to middle of the eyes, their width, degrees the outer end is up, how deep they lie, mm the inner corner is raised       cover   share of
  the iris under the upper lid      wing tip bridge hump turn   nose: width at the wings, scale of the tip, how far the bridge stands out, a
  bow in it, the tip up, round: how often its tip is smoothed, ridge: the same for the bridge, arch: its wings higher than its foot, lash: where the upper lashes begin      mouth lips bow taper pout drop   half width, height of upper and lower red, dip in its middle, how fast it thins outward, out, corners under the seam
  fold   the soft line from nose to mouth       chin_z square   the chin forward, and broad      again   hollows filled once more at the end      neck   half widths 3, 11, 19, 27, 36 mm below the chin"""
import numpy as np
from scipy.interpolate import LinearNDInterpolator, NearestNDInterpolator, PchipInterpolator, RegularGridInterpolator
from scipy.ndimage import gaussian_filter
from scipy.spatial import cKDTree
from tailor import ease

IRIS = 5.95


def bell(d, r):
    return np.exp(-(d / r) ** 2 / 2)


def marks(head, q):
    """Where the plain face's own places have come to lie."""
    p, x, y = head.p, np.abs(head.p[:, 0]), q[:, 1]
    mid, slit = x < 1.6, (head.lip < 0.01) & ~head.inside
    foot = np.nonzero(mid & (p[:, 1] > -52) & (p[:, 1] < -34) & (p[:, 2] > 0))[0]
    chin = np.nonzero(mid & (p[:, 2] > -30) & (p[:, 1] < -85) & (p[:, 1] > -130))[0]
    chin = chin[q[chin, 2] > q[chin, 2].max() - 12]
    red = np.abs(head.lip - 1) < 0.12
    seam = q[slit & (x < 5), 1].mean()
    out = dict(sub=y[foot[q[foot, 2].argmin()]], seam=seam, chin=y[chin].min(), wing=np.ptp(q[(p[:, 2] > 14) & (np.abs(p[:, 1] + 34) < 5) & (x < 19), 0]))
    end = np.argmin(np.linalg.norm(p - head.corner, axis=1))
    out["mouth"], out["corner"] = q[end, 0], y[end]
    out["lips"] = [y[red & mid & head.upper].mean() - q[slit & (x < 5) & head.upper, 1].mean(), q[slit & (x < 5) & ~head.upper, 1].mean() - y[red & mid & ~head.upper].mean()]
    return out


def levels(m):
    seam, tall = m["seam"], m["seam"] - m["chin"]
    return np.array([-18.0, seam, seam - 0.35 * tall, seam - 0.62 * tall, m["chin"] + 7])


def sides(head, q, m):
    """Half widths of the face as its outline shows from ahead."""
    on = (head.p[:, 1] < 40) & (head.p[:, 1] > -116)
    return np.array([np.abs(q[on & (np.abs(q[:, 1] - h) < 3) & (head.p[:, 2] > z), 0]).max() for h, z in zip(levels(m), (-62, -72, -90, -80, -35))])


def lengthen(head, q, s):
    p, m, x, y = head.p, marks(head, q), np.abs(head.p[:, 0]), q[:, 1]
    d = {k: s[k] - m[k] for k in ("sub", "seam", "chin")}
    top = -9 + 17 * ease(17, 8, x)
    over = ease(0, 1, (top - y) / (top - m["sub"])) * d["sub"]
    low = PchipInterpolator([m["chin"], m["seam"], m["sub"]], [d["chin"], d["seam"], d["sub"]])
    way = np.where(y > m["sub"], over, low(np.clip(y, m["chin"], m["sub"])))
    q = q.copy()
    q[:, 1] += way * ease(-112, -34, p[:, 2]) * ease(-172, -128, p[:, 1])
    return q


def widen(head, q, s):
    p = head.p
    for _ in range(4):
        m = marks(head, q)
        at, now = levels(m), sides(head, q, m)
        k, w = (PchipInterpolator(at[::-1], v[::-1]) for v in (np.array(s["sides"]) / now - 1, now))
        y = np.clip(q[:, 1], at[-1], at[0])
        x = np.abs(q[:, 0]) / w(y)
        inner = np.interp(y, [at[-1], at[-2], at[0]], [0.0, 0.2, 0.45])
        g = ease(0, 1, np.clip((x - inner) / (0.95 - inner), 0, 1))
        back = ease(-112, -62, p[:, 2]) + (ease(-150, -100, p[:, 2]) - ease(-112, -62, p[:, 2])) * ease(at[0] - 14, at[1], y)  # the angle of the jaw goes with it, the ear stays
        q = q.copy()
        q[:, 0] *= 1 + k(y) * g * back * ease(26, -14, q[:, 1]) * ease(-142, -112, p[:, 1])
    return q


def eyes(head, q, s):
    p, q = head.p, q.copy()
    for e in (1, -1):
        rim = np.nonzero((np.abs(head.lid - 1) < 0.01) & (p[:, 0] * e > 0))[0]
        r = q[rim] * [e, 1, 1]
        a, b = r[r[:, 0].argmin()], r[r[:, 0].argmax()]
        c = (a + b) / 2
        turn = np.radians(s["tilt"]) - np.arctan2(b[1] - a[1], b[0] - a[0])
        wide = s["eye"] / (b[0] - a[0]) - 1
        d = q * [e, 1, 1] - c
        k = ease(32, 16, np.hypot(d[:, 0] * 0.85, d[:, 1] * 1.1)) * (q[:, 0] * e > 0) * ease(6, 14, np.abs(q[:, 0])) * ease(-60, -25, p[:, 2])
        go = np.stack([d[:, 0] * wide - np.sin(turn) * d[:, 1] + s["apart"] / 2 - c[0], np.sin(turn) * d[:, 0], 0 * k - s.get("deep", 0)], 1)
        go[:, 2] = 0
        q += go * k[:, None] * [e, 1, 1]
        far = np.hypot(q[:, 0] * e - s["apart"] / 2, (q[:, 1] - c[1]) * 1.1)  # deeper in a wide bowl: a narrow one left the nose standing like a plank
        q[:, 2] -= s.get("deep", 0) * bell(far, 15) * ease(3, 24, q[:, 0] * e) * ease(-60, -25, p[:, 2])
        q[:, 1] += s.get("inner", 0) * bell(q[:, 0] * e - (s["apart"] - s["eye"]) / 2, 5) * bell(q[:, 1] - c[1], 6) * ease(-10, 5, p[:, 2])
    return q


def nose(head, q, s):
    p, m, q = head.p, marks(head, q), q.copy()
    x, y, z = np.abs(q[:, 0]), q[:, 1], p[:, 2]
    on = ease(4, 18, z)
    foot = m["sub"]
    k = np.where(y > foot + 5, bell(y - foot - 5, 8), bell(y - foot - 5, 5)) * ease(27, 17, x) * ease(0, 14, z)
    q[:, 0] *= 1 + (s["wing"] / m["wing"] - 1) * k
    k = bell(y - foot - 7, 6) * bell(x, 8) * ease(26, 36, z)
    q[:, 0] *= 1 + (s.get("tip", 1) - 1) * k
    q[:, 1] += s.get("turn", 0) * k
    line = bell(x, 7.5) * on
    q[:, 2] += line * (s.get("bridge", 0) * ease(foot + 6, foot + 20, y) * ease(20, 4, y) + s.get("hump", 0) * bell(y - foot * 0.42, 6.5))
    q[:, 0] *= 1 + (s.get("slim", 1) - 1) * ease(foot + 6, foot + 18, y) * ease(12, 0, y) * ease(20, 10, x) * on
    q[:, 1] += s.get("arch", 0) * (bell(np.abs(q[:, 0]) - 11.5, 4.5) - 0.5 * bell(q[:, 0], 5)) * bell(q[:, 1] - foot - 2, 6) * ease(6, 16, z)
    near, n = head.m.near, np.maximum(np.asarray(head.m.near.sum(1)).ravel(), 1)[:, None]
    k = 0.5 * bell(y - foot - 6, 6) * bell(x, 9) * ease(20, 30, z)
    for _ in range(s.get("round", 0)):
        q = q + (np.asarray(near @ q) / n - q) * k[:, None]
    k = 0.5 * ease(foot + 4, foot + 12, y) * ease(6, -4, y) * bell(x, 8) * ease(8, 18, z)  # a bridge round across, no plank
    for _ in range(s.get("ridge", 0)):
        q = q + (np.asarray(near @ q) / n - q) * k[:, None]
    return q


def lips(head, q, s):
    p, q = head.p, q.copy()
    front = ease(-4, 12, p[:, 2])
    m = marks(head, q)
    k = bell(q[:, 1] - m["seam"], 13) * ease(2.3, 1.05, np.abs(q[:, 0]) / m["mouth"]) * front
    q[:, 0] *= 1 + (s["mouth"] / m["mouth"] - 1) * k
    slit = np.nonzero((head.lip < 0.01) & ~head.inside)[0]
    for up, want, now in ((True, s["lips"][0], m["lips"][0]), (False, s["lips"][1], m["lips"][1])):
        i = slit[head.upper[slit] == up]
        i = i[np.argsort(q[i, 0])]
        seam = np.interp(q[:, 0], q[i, 0], q[i, 1])
        far = q[:, 1] - seam
        red = np.interp(np.abs(q[:, 0]) / s["mouth"], [0, 0.5, 0.95, 1.2], [1, 0.85, 0.12, 0.0]) * now * (1 if up else -1)
        way = np.where(np.abs(far) < np.abs(red), far, red * bell(np.abs(far) - np.abs(red), 7)) * (want / now - 1)
        mine = (head.upper == up) & (far * (1 if up else -1) > -0.5) & (np.abs(far) < 40) & (p[:, 1] < -40) & ~head.inside
        q[:, 1] += np.where(mine, way, 0) * front
    m = marks(head, q)
    x, edge = np.abs(q[:, 0]), bell(head.lip - 1, 0.45) * head.upper * (head.lip < 3) * front
    q[:, 1] += edge * s.get("bow", 0) * (0.8 * bell(x - 5.0, 2.4) - bell(x, 2.2))
    q[:, 1] -= edge * s.get("taper", 0) * bell(x / s["mouth"] - 0.72, 0.17)
    q[:, 2] += s.get("pout", 0) * ease(2.2, 0.9, head.lip) * ease(1.05, 0.3, x / s["mouth"]) * front
    d = np.stack([(x - s["mouth"]) / 8, (q[:, 1] - m["corner"]) / 8], 1)
    q[:, 1] += (m["seam"] - s.get("drop", 0.4) - m["corner"]) * np.exp(-(d ** 2).sum(1) / 2) * front
    return q


def flesh(head, q, s):
    """Cheek, bone, chin, and the soft line that comes with thirty."""
    p, m, q = head.p, marks(head, q), q.copy()
    for e in (1, -1):
        d = q * [e, 1, 1]
        at = lambda c, r: np.exp(-(((d - c) / r) ** 2).sum(1) / 2)[:, None] * (d[:, :1] > 0)
        half = (m["sub"] + m["seam"]) / 2
        q += at([47, half - 3, 2], [12, 13, 20]) * s.get("hollow", 0) * [-0.75 * e, 0, -0.75]
        q += at([34, m["sub"] - 3, 20], [13, 13, 18]) * s.get("full", 0) * [0.55 * e, 0, 0.85]
        q += at([51, -21, 2], [13, 8, 20]) * s.get("bone", 0) * [0.7 * e, 0.25, 0.7]
        q += at([17, m["chin"] + 9, 8], [9, 9, 14]) * s.get("square", 0) * [e, -0.45, 0.5]
        a, b = np.array([s["wing"] / 2 + 3.5, m["sub"] + 6]), np.array([s["mouth"] + 7.5, m["seam"] + 3])
        t = np.clip(((d[:, :2] - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
        off = d[:, :2] - a - t[:, None] * (b - a)
        side = off @ np.array([a[1] - b[1], b[0] - a[0]]) / np.linalg.norm(b - a)
        r = np.linalg.norm(off, axis=1)
        line = np.exp(-(r / 2.6) ** 2 / 2) * np.interp(t, [0, 0.25, 0.7, 1], [0.7, 1, 0.8, 0.2])
        fat = np.exp(-((r - 6.5) / 4) ** 2 / 2) * (side > 0) * np.interp(t, [0, 0.4, 1], [0.6, 1, 0.3])
        q[:, 2] += (0.7 * fat - line) * s.get("fold", 0) * (d[:, 0] > 5) * (p[:, 2] > -10) * (head.lip > 1.3)
    q[:, 2] += s.get("chin_z", 0) * bell(q[:, 1] - m["chin"] - 10, 11) * bell(q[:, 0], 17) * ease(-30, 5, p[:, 2])
    return q


def smooth(head, q, s, rounds=60):
    """One line from the ear down to the chin."""
    near, p, y = head.m.near, head.p, q[:, 1]
    n = np.maximum(np.asarray(near.sum(1)).ravel(), 1)[:, None]
    k = 0.5 * ease(34, 48, np.abs(q[:, 0])) * np.where(p[:, 2] < -62, ease(73, 68, np.abs(p[:, 0])), 1) * ease(-4, -30, y) * ease(-125, -105, p[:, 1]) * ease(-118, -92, p[:, 2]) * ease(12, -12, p[:, 2])
    for _ in range(rounds):
        q = q + (np.asarray(near @ q) / n - q) * k[:, None]
    return q


def outer(x, z):
    """How far from the axis the tightest curve without a hollow lies, on the same rays as the points (x, z) round it."""
    n, best = len(x), np.hypot(x, z)
    i, j = np.triu_indices(n, 2)
    for k in range(1, n - 1):
        a, b = i[(i < k) & (j > k)], j[(i < k) & (j > k)]
        c, d = np.array([x[k], z[k]]) / np.hypot(x[k], z[k]), np.stack([x[b] - x[a], z[b] - z[a]])
        best[k] = max(best[k], ((x[a] * d[1] - z[a] * d[0]) / (c[0] * d[1] - c[1] * d[0] + 1e-9)).max())
    return best


def fill(head, q, s, much=0.9):
    """No hollow and no dent between cheekbone, corner of the jaw and chin: only ever outwards."""
    p, m = head.p, marks(head, q)
    out = head.m.normals(q)
    out = (out[:, [0, 2]] * (q[:, [0, 2]] + [0, 55])).sum(1) / np.maximum(np.hypot(q[:, 0], q[:, 2] + 55) * np.linalg.norm(out, axis=1), 1e-9)
    on = (out > 0.35) & ~head.inside & ~head.lids_in & (p[:, 2] > -95) & (np.abs(p[:, 0]) < 72) & (q[:, 1] < 2) & (q[:, 1] > m["chin"] - 14)
    at = lambda v: (np.degrees(np.arctan2(np.abs(v[:, 0]), v[:, 2] + 55)), np.hypot(v[:, 0], v[:, 2] + 55))
    t, far = at(q[on])
    ts, ys = np.arange(0, 101, 2.5), np.arange(m["chin"] + 1, -13, 2.0)
    grid = LinearNDInterpolator(np.stack([t, q[on, 1]], 1), far)(*np.meshgrid(ts, ys))
    bad = np.isnan(grid)
    grid[bad] = NearestNDInterpolator(np.stack([t, q[on, 1]], 1), far)(*np.meshgrid(ts, ys))[bad]
    full, a = grid.copy(), np.radians(ts)
    lips_ = ease(s["mouth"] + 5, s["mouth"] + 15, np.sin(a) * grid) * np.ones_like(grid)
    free = np.maximum(lips_, ease(m["seam"] - 17, m["seam"] - 25, ys)[:, None] * ease(6, 16, np.sin(a) * grid))
    for _ in range(2):
        for k in range(len(ys)):
            row = full[k] * np.sin(a), full[k] * np.cos(a)
            full[k] += (outer(*row) - full[k]) * free[k]
        for k in range(4, len(ts)):
            full[:, k] += (envelope(ys, full[:, k]) - full[:, k]) * free[:, k]
    more = gaussian_filter((full - grid) * much, 1.2)
    t, far = at(q)
    d = RegularGridInterpolator((ys, ts), more, bounds_error=False, fill_value=None)(np.stack([np.clip(q[:, 1], ys[0], ys[-1]), np.clip(t, 0, 100)], 1))
    d *= ease(-120, -80, p[:, 2]) * ease(-14, -24, q[:, 1]) * ease(76, 70, np.abs(p[:, 0])) * ease(125, 88, t) * ease(0.2, 0.7, out) * ease(m["chin"] + 1, m["chin"] + 12, q[:, 1]) * ~head.inside
    q = q.copy()
    q[:, [0, 2]] += (q[:, [0, 2]] + [0, 55]) / np.maximum(far, 1)[:, None] * d[:, None]
    return q


def envelope(y, r):
    """The tightest line without a hollow over r(y)."""
    i, j = np.triu_indices(len(y), 2)
    best = r.copy()
    for k in range(1, len(y) - 1):
        a, b = i[(i < k) & (j > k)], j[(i < k) & (j > k)]
        best[k] = max(best[k], (r[a] + (r[b] - r[a]) * (y[k] - y[a]) / (y[b] - y[a])).max())
    return best


def lining(head, q):
    """The skin inside the mouth goes with the lip it belongs to, and back out of the way of the teeth."""
    q = q.copy()
    for up in (True, False):
        i = np.nonzero(head.inside & (head.upper == up))[0]
        rim = np.nonzero((head.lip < 0.01) & ~head.inside & (head.upper == up))[0]
        d, k = cKDTree(head.p[rim]).query(head.p[i], k=6)
        w = 1 / (d + 0.3) ** 2
        q[i] = head.p[i] + ((q - head.p)[rim[k]] * w[..., None]).sum(1) / w.sum(1)[:, None]
        off = ease(0.3, 5, d[:, 0])
        q[i, 2] -= 1.6 * off
        q[i, 1] += (1.8 if up else -1.4) * off * ease(head.corner[0], head.corner[0] - 9, np.abs(head.p[i, 0]))
    return q


def shape(head, q, s):
    again = (fill,) * s.get("again", 0)
    for step in (lengthen, eyes, widen, smooth, widen, smooth, fill, widen, fill, smooth, *again, flesh, nose, lips, lengthen):
        q = step(head, q, s)
    if s.get("neck"):
        q = neck(head, q, s)
    return lining(head, q)


def neck(head, q, s):
    """A narrow jaw draws the neck in with it: from the chin down it widens again in one calm line to the half widths asked for."""
    low, seen = marks(head, q)["chin"], ~head.inside & ~head.lids_in & (q[:, 2] > -95)
    at = low + np.array([10, 4, -3, -11, -19, -27, -36.0])
    now = np.array([np.abs(q[seen & (np.abs(q[:, 1] - y) < 2.5), 0]).max() for y in at])
    more = PchipInterpolator(at[::-1], np.r_[0, 0, np.array(s["neck"]) / now[2:] - 1][::-1])(np.clip(q[:, 1], at[-1], at[0]))
    k = np.maximum(ease(-15, -40, head.p[:, 2]), ease(low - 1, low - 10, q[:, 1])) * ease(-175, -145, head.p[:, 1]) * ~head.inside
    q = q.copy()
    q[:, 0] *= 1 + more * k
    return q


def open_by(head, q, c):
    """How high over the middle of the iris the upper lid stands, and the lower."""
    rim = np.nonzero((np.abs(head.lid - 1) < 0.01) & (head.p[:, 0] > 0))[0]
    r = q[rim][np.abs(q[rim, 0] - c[0] - 0.6) < 1.6, 1] - c[1]
    return r.max(), r.min()


def rested(head, q, c, cover, moods, clear):
    """The upper lid comes down over `cover` of the iris."""
    want = IRIS * (1 - 2 * cover)
    for _ in range(4):
        up = open_by(head, q, c)[0]
        if abs(up - want) < 0.05:
            break
        way = moods(head, q, c)["look_down"]
        went = max(up - open_by(head, q + way, c)[0], 0.5)
        q = clear(head, q + way * np.clip((up - want) / went, -0.6, 0.8), c, -0.3)
    return q
