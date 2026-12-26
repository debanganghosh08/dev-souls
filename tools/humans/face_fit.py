"""Finds a woman's own face from points marked by hand on her drawn picture (face_marks.json): how the head is turned there, and
the smooth, mirror-true shift of the plain face that lays every marked line where it belongs. The shift is a sum of soft kernels
(face_forms.json), so any point of any level of the head can be asked. Coordinates as in heroine.py: mm, x her left, y up, z ahead."""
import json
import os

import face_own
import numpy as np
from realistic import unit
from tailor import ease

HERE = os.path.dirname(os.path.abspath(__file__))
S = np.array([-1.0, 1, 1])
WAVES = ((60, 4.5), (26, 3.4), (11, 1.9))  # how far a push reaches, and how much it may be (mm)
WAY = np.array([1.0, 1.0, 0.55]) ** 2
APART = 12.0  # upper and lower lip lie this far apart for the kernels
FAR = 1300.0  # how far the painter stood


FILE = os.path.join(HERE, "face_forms.json")
FORMS = json.load(open(FILE, encoding="utf8")) if os.path.exists(FILE) else {}
EYE = np.array([32.86, 0, -0.05])  # middle of the plain left eyeball


def hold(p):
    """Nothing moves on the scalp, at the ears, on the neck."""
    return ease(-92, -48, p[:, 2]) * ease(-152, -116, p[:, 1] + 0.35 * np.minimum(p[:, 2], 0)) * ease(74, 44, p[:, 1])


def lift(head, p, upper):
    """The fourth coordinate: tells the lips from each other, dying out at the corners and away from the mouth."""
    g = (p[:, 1] - head.gape(p[:, 0])) / 13
    return np.where(upper, 0.5, -0.5) * APART * np.exp(-g ** 2) * ease(25.5, 15, np.abs(p[:, 0])) * ease(0, 14, p[:, 2])


def waves(a, b):
    d = ((a[:, None] - b[None]) ** 2).sum(-1)
    return sum(s ** 2 * np.exp(-d / (2 * r * r)) for r, s in WAVES)


def shift(form, head, p, upper):
    """How far her face lies from the plain one at p."""
    x, a = np.array(form["at"], float), np.array(form["push"], float)
    q = np.c_[p, lift(head, p, upper)]
    out = np.zeros_like(p)
    for i in range(0, len(p), 4000):
        k = slice(i, i + 4000)
        out[k] = waves(q[k], x) @ a + (waves(q[k], x * [-1, 1, 1, 1]) @ a) * S
    return out * hold(p)[:, None]


def rot(y, p, r):
    cy, sy, cp, sp, cr, sr = np.cos(y), np.sin(y), np.cos(p), np.sin(p), np.cos(r), np.sin(r)
    return np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]]) @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])


MID = np.array([0, -35.0, 0])


def seen_at(pose, p):
    """Picture place (x right, y down) of points: the pose is yaw, pitch, roll, pixels a mm, middle."""
    q = (p - MID) @ rot(*pose[:3]).T
    w = FAR / (FAR - q[:, 2])
    return np.stack([pose[4] + pose[3] * q[:, 0] * w, pose[5] - pose[3] * q[:, 1] * w], 1)


def slope(f, x, h):
    return np.stack([(f(x + e) - f(x - e)) / (2 * h) for e in np.eye(len(x)) * h], -1)


def line_of(p, idx, by, n=120):
    """An even line through points of the mesh, in the order of `by`."""
    q = p[idx][np.argsort(by)]
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]
    return np.stack([np.interp(np.linspace(0, s[-1], n), s, q[:, k]) for k in range(q.shape[1])], 1)


def lines(head):
    """The plain face's own lines, for the left side: lids from the inner corner out, lips from the middle out."""
    p, lid, lip = head.p, head.lid, head.lip
    left = p[:, 0] > 0
    rim = np.nonzero((np.abs(lid - 1) < 0.01) & left)[0]
    a, b = p[rim[np.argmin(p[rim, 0])]], p[rim[np.argmax(p[rim, 0])]]
    over = p[rim, 1] > np.interp(p[rim, 0], [a[0], b[0]], [a[1], b[1]])
    ends = np.isin(rim, [rim[np.argmin(p[rim, 0])], rim[np.argmax(p[rim, 0])]])
    out = {"eye_up": line_of(p, rim[over | ends], p[rim[over | ends], 0]), "eye_lo": line_of(p, rim[~over | ends], p[rim[~over | ends], 0])}
    red = np.nonzero((np.abs(lip - 1) < 0.01) & (p[:, 0] > -0.6))[0]
    c = head.corner
    for name, up in (("lip_up", True), ("lip_lo", False)):
        i = red[(head.upper[red] == up) & (p[red, 0] < c[0] + 1.4)]
        out[name] = np.r_[line_of(p, i, p[i, 0]), [c + [1.6, 0.4, -0.6]]]
    slit = np.nonzero((lip < 0.01) & (p[:, 0] > -0.6) & ~head.inside)[0]
    for name, up in (("in_up", True), ("in_lo", False)):
        i = slit[head.upper[slit] == up]
        out[name] = np.r_[line_of(p, i, p[i, 0]), [c + [1.6, 0.4, -0.6]]]
    mid = np.nonzero((np.abs(p[:, 0]) < 0.5) & (p[:, 1] > -30) & (p[:, 1] < 6) & (p[:, 2] > 18))[0]
    out["ridge"] = line_of(p, mid, -p[mid, 1]) * [0, 1, 1]
    return out


def fold(head):
    """The lid's own fold on the plain face (left eye): where the skin over the rim turns in."""
    p, n, out = head.p, head.m.normals()[:, 1], []
    for x in np.arange(21.5, 45, 1.2):
        i = np.nonzero((np.abs(p[:, 0] - x) < 1.3) & (head.lid > 1.05) & (head.lid < 4) & (p[:, 1] > 1))[0]
        if len(i) >= 3:
            out.append(p[i[np.argmax(n[i])]])
    q = np.unique(np.array(out), axis=0)
    for _ in range(2):
        q[1:-1] = (q[:-2] + 2 * q[1:-1] + q[2:]) / 4
    return line_of(q, np.arange(len(q)), q[:, 0], 40)


def way_to(line, p):
    """How far points lie from a line of points, and what the line's own nearest place is."""
    a, d = line[:-1], np.diff(line, axis=0)
    t = np.clip(((p[:, None] - a) * d).sum(-1) / (d * d).sum(-1), 0, 1)
    q = a + d * t[..., None]
    r = np.linalg.norm(p[:, None] - q, axis=-1)
    k = r.argmin(1)
    i = np.arange(len(p))
    return r[i, k], q[i, k], (k + t[i, k]) / len(d)


def lids(head, q, c, ball, much=1.0):
    """Lids that lie on the ball without opening any further: they come forward, the way she looks, and the skin about them follows.
    Then the fold is drawn in, and the skin above it hangs over a little."""
    q = q.copy()
    left = q[:, 0] > 0
    for s in (1, -1):
        mine = np.nonzero((left if s > 0 else ~left) & (head.lid < 9) & (np.linalg.norm(q - c * [s, 1, 1], axis=1) < 40))[0]
        rim = mine[(np.abs(head.lid[mine] - 1) < 0.3)]
        d = q[rim] - c * [s, 1, 1]
        flat = (d[:, :2] ** 2).sum(1)
        want = ball + 0.45 + 1.5 * np.clip(1 - flat / 7.3 ** 2, 0, 1)
        push = np.where(flat < (ball + 0.3) ** 2, np.sqrt(np.maximum(want ** 2 - flat, 0)) - d[:, 2], 0)
        push = np.clip(push, 0, 6)
        r = np.linalg.norm(q[mine][:, None] - q[rim][None], axis=-1)
        w = np.exp(-(r / 1.6) ** 2 / 2) + 1e-9
        soft = (w * push).sum(1) / w.sum(1)
        q[mine, 2] += soft * ease(9.5, 1.0, r.min(1))
    line = fold(head)
    for s in (1, -1):
        mine = np.nonzero((np.sign(head.p[:, 0]) == s) & (head.lid < 9) & (head.p[:, 1] > -3))[0]
        r, near, along = way_to(line * [s, 1, 1], head.p[mine])
        up = np.where(head.p[mine, 1] > near[:, 1], r, -r)
        go = unit(q[mine] - c * [s, 1, 1])
        end = ease(0, 0.18, along) * ease(1.0, 0.8, along)
        deep = -1.9 * np.exp(-(up / 0.8) ** 2 / 2) + 1.5 * np.exp(-((up - 2.6) / 1.5) ** 2 / 2)
        q[mine] += go * (deep * end * much)[:, None]
        q[mine, 1] -= 1.1 * much * end * np.exp(-((up - 1.5) / 1.1) ** 2 / 2)
    return q


def jaw_way(head, p, low):
    """mm for each degree the jaw opens: the chin goes, the corners of the mouth stay."""
    jaw = np.where(low, ease(-60, -8, p[:, 2]) * ease(-150, -112, p[:, 1]), 0) * ease(48, 20, np.abs(p[:, 0]))
    x = head.corner[0]
    jaw *= 1 - np.exp(-((p[:, 1] - head.gape(p[:, 0])) / 13) ** 2) * (1 - ease(x + 1, x * 0.30, np.abs(p[:, 0])))
    return np.stack([0 * jaw, -(p[:, 2] + 70) * jaw, (p[:, 1] + 30) * jaw], 1) * np.pi / 180


def close(head, q, form, gap):
    """The picture's mouth stands open: at rest hers is parted by `gap` mm. Half of it the jaw does, half the upper lip, and the
    corners come up to where the lips now meet."""
    p, low = head.p, ~head.upper & (head.p[:, 1] < -20)
    q = q + jaw_way(head, p, low) * form["jaw"]
    mid = np.abs(p[:, 0]) < 4
    edge = lambda up: q[mid & (head.upper == up) & (head.lip < 0.01) & ~head.inside, 1].mean()
    more = max(edge(True) - edge(False) - gap, -2.5)
    q = q - jaw_way(head, p, low) * (0.5 * more / 1.75)
    far = p[:, 1] - head.gape(p[:, 0])
    q[:, 1] -= np.where(head.upper, 0.5 * more * np.exp(-(far / 9) ** 2 / 2), 0) * ease(24, 8, np.abs(p[:, 0])) * ease(0, 14, p[:, 2])
    x, y, z = head.corner
    at = np.abs(p) * [1, 0, 0] + p * [0, 1, 1]
    end = np.argmin(np.linalg.norm(p - head.corner, axis=1))
    lift = np.clip((edge(True) + edge(False)) / 2 - 0.4 - q[end, 1], 0, 3.5)
    q[:, 1] += lift * np.exp(-(((at - head.corner) / [8, 9, 12]) ** 2).sum(1) / 2)
    return q, float(more), float(lift)


def slim(p, q, much, wing=0.0, jowl=0.0):
    """A finer nose: bridge and tip drawn in towards the middle by `much`; `wing`: the wings too.
    `jowl`: mm the angle of the jaw goes in, where the picture does not show it."""
    k = np.exp(-(np.maximum(np.abs(p[:, 1] + 16) - 14, 0) / 5) ** 2 / 2) * np.exp(-(p[:, 0] / 9.0) ** 4) * ease(12, 20, p[:, 2])
    out = q.copy()
    out[:, 0] *= 1 - much * k
    out[:, 0] *= 1 - wing * np.exp(-((p[:, 1] + 38) / 9) ** 2 / 2) * ease(26, 14, np.abs(p[:, 0])) * ease(0, 12, p[:, 2])
    out[:, 0] -= np.sign(p[:, 0]) * jowl * np.exp(-(((np.abs(p[:, 0]) - 58) / 16) ** 2 + ((p[:, 1] + 78) / 22) ** 2 + ((p[:, 2] + 34) / 20) ** 2) / 2)
    return out


def trim(p, q, narrow, long, eyes, touch):
    """What a picture taken from the side leaves open: mm the sides of the face go in, mm the chin goes down, and how much wider
    and higher the eyes are cut than measured (the painter's dark lash line reads as part of the eye). touch: a few touches of the
    thumb, as in heroes.json: place, reach, way (mm)."""
    x, out = np.abs(p[:, 0]), q.copy()
    out[:, 0] -= np.sign(p[:, 0]) * narrow * ease(38, 66, x) * ease(-88, -40, p[:, 2]) * ease(-125, -95, p[:, 1]) * ease(62, 34, p[:, 1])
    out[:, 1] -= long * ease(-52, -96, p[:, 1]) * ease(-75, -25, p[:, 2]) * ease(-165, -128, p[:, 1])
    for s in (1, -1):
        far = np.linalg.norm(p - EYE * [s, 1, 1], axis=1)
        near = (far < 19) & (p[:, 0] * s > 0)
        mid = q[near].mean(0)
        k = ease(29, 17, far) * (p[:, 0] * s > 0) * ease(8, 17, x)
        out[:, :2] += (q[:, :2] - mid[:2]) * k[:, None] * eyes
        for x_, y_, z_, r, *way in touch:
            if x_ or s > 0:
                out += np.exp(-((p - [x_ * s, y_, z_]) ** 2).sum(1) / (2 * r * r))[:, None] * way * [s, 1, 1]
    return out


def level(head, q, rounds=36):
    """The forehead gives the brows room without a dent, the cheek the corner of the mouth without a fold."""
    p, near = head.p, head.m.near
    k = (0.5 * ease(20, 34, p[:, 1]) * ease(96, 76, p[:, 1]) * ease(-75, -50, p[:, 2]))[:, None]
    n = np.maximum(np.asarray(near.sum(1)).ravel(), 1)[:, None]
    for _ in range(rounds):
        q = q + (np.asarray(near @ q) / n - q) * k
    x, corner = np.abs(p[:, 0]), p[np.abs(head.lip - 1) < 0.05]
    corner = corner[corner[:, 0].argmax()]
    k = (0.5 * ease(1.05, 1.35, np.minimum(head.lip, 2)) * np.exp(-(((x - corner[0] - 8) / 11) ** 2 + ((p[:, 1] - corner[1]) / 11) ** 2)))[:, None]
    for _ in range(rounds):
        q = q + (np.asarray(near @ q) / n - q) * k
    return q


def face(head, form, ball):
    """-> her face (mm) at rest, before the ears are laid back, and the middle of her left eyeball."""
    q = head.p + shift(form, head, head.p, head.upper)
    q, _, _ = close(head, q, form, form["gap"])
    q = slim(head.p, q, form.get("nose", 0), form.get("wing", 0), form.get("jowl", 0))
    q = trim(head.p, q, form.get("narrow", 0), form.get("long", 0), form.get("eyes", (0, 0)), form.get("touch", ()))
    q = level(head, q)
    if form.get("own"):
        q = face_own.shape(head, q, form["own"])
    rim = np.nonzero((np.abs(head.lid - 1) < 0.01) & (head.p[:, 0] > 0))[0]
    d = (q - head.p)[rim]
    c = EYE + [(d[:, 0].max() + d[:, 0].min()) / 2, d[:, 1].mean() + form["eye_up"], np.median(d[:, 2]) * 0.5 - 1.2]
    return lids(head, q, c, ball, form.get("fold", 1.0)), c
