"""What the women of the Vale wear in gold (tools/build_women.py): small pieces of one sheet that any of them may put on
through `parts` of her look: Hoops, Drops, Jhumkas, Bangle, Bangles, Anklet, Necklace, Bindi."""
import extras
import numpy as np
from cuts import Piece, sew

PI2 = 2 * np.pi


def lathe(form, at, rows, w, sides=9):
    """`rows` of (radius, height) turned about the plumb line through `at`."""
    q = np.linspace(0, PI2, sides + 1)
    rows = np.array(rows, float)
    p = at + np.stack([rows[:, :1] * np.cos(q), np.repeat(rows[:, 1:], sides + 1, 1), rows[:, :1] * np.sin(q)], -1)
    uv = np.stack(np.broadcast_arrays(q[None] * 0.02, rows[:, 1:] * 2), -1)
    out = extras.grid(p, uv, np.repeat(w[:1], p.shape[0] * (sides + 1), 0))
    if (out.normals * (out.verts - at) * [1, 0, 1]).sum() < 0:
        out.tris = out.tris[:, ::-1]
        out.smooth()
    return out


def ring(form, centre, a, b, radius, tube, w, n=22, sides=4, bead=0.0):
    """A closed ring in the plane of `a` and `b`; `radius` a number or one for every point of it."""
    q = np.linspace(0, PI2, n + 1)
    r = np.broadcast_to(np.asarray(radius, float), n + 1)[:, None]
    line = centre + r * (np.cos(q)[:, None] * a + np.sin(q)[:, None] * b)
    weights = np.repeat(w[:1], n + 1, 0) if len(w) == 1 else w
    return extras.cord(form, line, tube * (1 + bead * np.cos(np.arange(n + 1) * np.pi)), sides, weights)


def lobes(form):
    h, v = form.joints["Head"], form.v
    ear = v[(form.w[:, form.ix["Head"]] > 0.9) & (v[:, 0] > 0.087) & (v[:, 1] > h[1] - 0.03) & (v[:, 1] < h[1] + 0.03)]
    low = ear[np.argsort(ear[:, 1])[:5]].mean(0) + [0.0015, 0.001, 0.0]
    return [low, low * [-1, 1, 1]]


def earrings(form):
    w, out = extras.one(form, "Head", 1), {"Hoops": [], "Drops": [], "Jhumkas": []}
    for low in lobes(form):
        s = np.sign(low[0])
        stud = lathe(form, low, [(0.0004, 0.0024), (0.0024, 0.0012), (0.0024, -0.0012), (0.0004, -0.0024)], w, 6)
        a, b = np.array([s * 0.42, 0, 0.91]), np.array([0, 1.0, 0])
        out["Hoops"].append(ring(form, low - [0, 0.0165, 0], a, b, 0.0165, 0.0011, w, 24))
        out["Drops"] += [stud, lathe(form, low - [0, 0.017, 0], [(0.0004, 0.015), (0.0009, 0.009), (0.0030, 0.000), (0.0046, -0.0055), (0.0034, -0.0100), (0.0004, -0.0118)], w, 8)]
        bell = low - [0, 0.017, 0]
        out["Jhumkas"] += [lathe(form, low + [s * 0.0008, 0, 0], [(0.0004, 0.0046), (0.0046, 0.0024), (0.0046, -0.0024), (0.0004, -0.0046)], w, 8),
                           lathe(form, bell, [(0.0006, 0.013), (0.0010, 0.0085), (0.0050, 0.0062), (0.0088, 0.0008), (0.0102, -0.0052), (0.0112, -0.0060), (0.0100, -0.0070)], w, 12),
                           *[lathe(form, bell + [0.0092 * np.cos(q), -0.0092, 0.0092 * np.sin(q)], [(0.0002, 0.0020), (0.0015, 0.0), (0.0002, -0.0020)], w, 4) for q in np.arange(6) * PI2 / 6]]
    return {n: sew(*p) for n, p in out.items()}


def around(form, bone, low, at, off, tube, tilt=0.0, bead=0.0, n=16):
    """A ring round a limb: `at` 0..1 on the way from `bone` to `low`, `off` metres clear of the skin."""
    a, b = form.joints[bone], form.joints[low]
    axis = (b - a) / np.linalg.norm(b - a)
    mid = a + (b - a) * at
    v = form.v[(np.abs((form.v - mid) @ axis) < 0.016) & (np.linalg.norm(form.v - mid, axis=1) < 0.09)]
    mid = mid + (np.median(v - mid, 0) - axis * (np.median(v - mid, 0) @ axis))
    u = np.cross(axis, [0, 0, 1.0])
    u /= np.linalg.norm(u)
    t = np.cross(axis, u)
    d = v - mid
    ang, far = np.arctan2(d @ t, d @ u), np.hypot(d @ t, d @ u)
    q = np.linspace(0, PI2, n + 1)
    near = np.array([far[np.abs((ang - x + np.pi) % PI2 - np.pi) < 0.6].max(initial=far.mean()) for x in q])
    r = np.maximum((np.roll(near[:-1], 1) + near[:-1] + np.roll(near[:-1], -1)) / 3, near[:-1])
    r = np.append(r, r[0]) + off
    w = form.nearest(mid[None] + u * r[0], False, 20)
    return ring(form, mid, u + axis * tilt, t, r, tube, w, n, 3, bead)


def bangles(form, few):
    out = []
    for side in "LR":
        for k in range(few):
            out.append(around(form, f"LowerArm.{side}", f"Wrist.{side}", 0.985 - 0.036 * k, 0.0048 + 0.0010 * (k % 2), 0.0016 if few > 1 else 0.0021, 0.10 * (-1) ** k))
    return sew(*out)


def anklet(form):
    return around(form, "LowerLeg.L", "Foot.L", 0.93, 0.0052, 0.0015, 0.16, 0.45, 30)


def necklace(form, tops):
    """A fine chain on the collarbones with a drop in front; it lies on the skin above every neckline."""
    v = form.v[form.arm < 0.3]
    th = np.linspace(-np.pi, np.pi, 45)
    mid = np.array([0.0, form.joints["Neck"][1] - 0.020, form.joints["Neck"][2] + 0.012])
    y = mid[1] + 0.012 - 0.052 * (0.5 + 0.5 * np.cos(th)) ** 1.4 + 0.016 * (0.5 - 0.5 * np.cos(th))
    line = []
    for t, h in zip(th, y):
        d = np.array([np.sin(t), 0.0, np.cos(t)])
        q = v - np.array([0.0, h, mid[2]])
        near = q[(np.abs(q[:, 1]) < 0.012) & (np.abs(q @ np.array([np.cos(t), 0, -np.sin(t)])) < 0.014) & (q @ d > 0)]
        line.append(np.array([0.0, h, mid[2]]) + d * ((near @ d).max(initial=0.062) + 0.0026))
    line = np.array(line)
    for _ in range(2):
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
    w = form.nearest(line, False, 16)
    chain = extras.cord(form, line, 0.0013 * (1 + 0.35 * np.cos(np.arange(45) * np.pi)), 4, w)
    at = line[22] + [0, -0.006, 0.0030]
    return sew(chain, lathe(form, at, [(0.0004, 0.006), (0.0030, 0.001), (0.0044, -0.0045), (0.0030, -0.0085), (0.0003, -0.0100)], w[22:23], 7))


def bindi(form, brows):
    near = brows[np.abs(brows[:, 0]) < 0.016]
    y = near[:, 1].mean() + 0.007
    v = form.v[(form.w[:, form.ix["Head"]] > 0.9) & (form.v[:, 2] > 0.12)]
    k = np.argsort(np.hypot(v[:, 0], v[:, 1] - y))[:6]
    z = v[k, 2].max() + 0.0006
    q = np.linspace(0, PI2, 11)
    p = np.stack([np.stack([r * np.cos(q), y + r * np.sin(q), np.full(11, z + up)], -1) for r, up in ((0.0001, 0.0009), (0.0024, 0.0007), (0.0034, -0.0004))])
    out = extras.grid(p, np.zeros((3, 11, 2)) + 0.4, extras.one(form, "Head", 33))
    if out.normals[:, 2].sum() < 0:
        out.tris = out.tris[:, ::-1]
        out.smooth()
    return out


def all_of(form, tops, brows):
    return earrings(form) | {"Bangle": bangles(form, 1), "Bangles": bangles(form, 3), "Anklet": anklet(form), "Necklace": necklace(form, tops), "Bindi": bindi(form, brows)}
