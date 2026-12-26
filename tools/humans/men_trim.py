"""What is laid on the clothes of men_cloth.py: the belt with its buckle, the edge of a coat with its buttons, a working apron."""
import cuts
import numpy as np
from cuts import TILE, Piece, sew
from scipy import ndimage as nd
from scipy.interpolate import LinearNDInterpolator
from scipy.spatial import cKDTree

BELT = 1.105


class Front:
    """The outside of a dressed trunk by angle and height, for whatever is laid on it."""

    def __init__(self, form, *pieces):
        self.form = form
        v, w, h = (np.concatenate([getattr(p, k) for p in pieces]) for k in ("verts", "weights", "hang"))
        th, r = form.polar(v)
        arm = w[:, [k for n, k in form.ix.items() if n.startswith(cuts.ARM)]].sum(1) < 0.3
        k = arm & (v[:, 1] < 1.56)
        self.tree, self.w, self.h = cKDTree(v[k]), w[k], h[k]
        t = np.concatenate([th[k], th[k] + 2 * np.pi, th[k] - 2 * np.pi])
        self.r = LinearNDInterpolator(np.stack([t * 0.17, np.tile(v[k, 1], 3)], 1), np.tile(r[k], 3))

    def at(self, th, y, lift):
        """-> points `lift` off the cloth"""
        r = self.r(np.stack([np.asarray(th) * 0.17, y], -1)) + lift
        return np.stack([r * np.sin(th), y, self.form.middle(y) + r * np.cos(th)], -1)

    def goes(self, p):
        """How the cloth under these points moves."""
        d, i = self.tree.query(p.reshape(-1, 3), k=4)
        k = (1 / (d + 1e-3))[..., None]
        return (self.w[i] * k).sum(1) / k.sum(1), (self.h[i] * k).sum(1) / k.sum(1)


def quads(r, c):
    i = np.arange(r * c).reshape(r, c)
    a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
    return np.concatenate([np.stack([a, d, b], 1), np.stack([b, d, e], 1)])


def belt(form, front, y=BELT, wide=0.040):
    """A strap round the waist with a buckle, its end hanging down before."""
    th = np.linspace(-np.pi, np.pi, 57)
    r = np.array([front.r(np.stack([th * 0.17, np.full(57, y + d)], 1)) for d in (-0.6 * wide, -0.3 * wide, 0, 0.3 * wide, 0.6 * wide)])
    r = np.nanmax(r, 0)
    for _ in range(5):
        r[1:-1] = np.maximum((r[:-2] + 2 * r[1:-1] + r[2:]) / 4, r[1:-1] - 0.0015)
        r[0] = r[-1] = (r[1] + r[-2]) / 2
    tilt = -0.010 * np.cos(th)
    rows = [(-0.5, -0.004), (-0.5, 0.0035), (-0.32, 0.0045), (0.32, 0.0045), (0.5, 0.0035), (0.5, -0.004)]
    p = np.stack([np.stack([(r + o) * np.sin(th), y + tilt + h * wide, form.middle(y) + (r + o) * np.cos(th)], 1) for h, o in rows[::-1]])
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[2], axis=0), axis=1))]
    down = np.array([0, 0.004, 0.012, 0.030, 0.038, 0.046])
    uv = np.stack(np.broadcast_arrays(run[None] / TILE, down[:, None] / TILE), -1)
    flat = p.reshape(-1, 3)
    strap = Piece(flat, quads(6, 57), uv.reshape(-1, 2), form.nearest(flat), np.tile(run, 6), np.repeat(np.minimum(down, 0.046 - down) + 0.001, 57))
    # the end of it, through the buckle and down
    s = np.linspace(0, 1, 9)
    mid = np.interp(s, [0, 0.12, 0.25, 1], [0.030, 0.048, 0.052, 0.050])
    drop = y - 0.010 - np.interp(s, [0, 0.12, 1], [0.0, 0.010, 0.190])
    grid = []
    for a, h in zip(mid, drop):
        half = 0.0165 * (1 if h > drop[-1] + 0.01 else 0.55)
        x = a + np.linspace(-half, half, 3)
        rr = np.maximum(front.r(np.array([[a * 1.1, h]]))[0], 0.05)
        grid.append(front.at(np.arcsin(np.clip(x / rr, -0.9, 0.9)), np.full(3, h), np.where(h > y - 0.045, 0.0105, 0.006)))
    grid = np.array(grid)
    w, hang = front.goes(grid)
    q = np.stack([np.broadcast_to(np.linspace(-0.017, 0.017, 3)[None], (9, 3)), np.broadcast_to(s[:, None] * 0.2, (9, 3))], -1) / TILE
    end = Piece(grid.reshape(-1, 3), quads(9, 3), q.reshape(-1, 2), w, np.tile(np.linspace(0, 0.03, 3), 9), np.tile([0.002, 0.018, 0.002], 9), hang)
    # a round buckle of iron
    a = np.linspace(0, 2 * np.pi, 17)
    b = np.linspace(0, 2 * np.pi, 7)
    c = front.at(np.array([0.0]), np.array([y - 0.010]), 0.0125)[0]
    ring = np.stack([c + np.stack([(0.0235 + 0.0036 * np.cos(q_)) * np.cos(a), (0.0265 + 0.0036 * np.cos(q_)) * np.sin(a), np.full(17, 0.0036 * np.sin(q_))], 1) for q_ in b])
    pin = c + np.stack([np.linspace(-0.022, 0.024, 4)[:, None] * [1, 0, 0] + [0, k * 0.0022, 0.0045 - 0.002 * abs(k)] for k in (-1, 0, 1)])
    metal = [Piece(g.reshape(-1, 3), quads(*g.shape[:2]), np.zeros((g.shape[0] * g.shape[1], 2)) + g.reshape(-1, 3)[:, :2] / TILE, form.nearest(g.reshape(-1, 3))) for g in (ring, pin)]
    return [(sew(outward(strap), outward(end)), "Hide"), (sew(*(outward(m, c - [0, 0, 0.0]) for m in metal)), "Steel")]


def outward(p, centre=None):
    n = np.cross(p.verts[p.tris[:, 1]] - p.verts[p.tris[:, 0]], p.verts[p.tris[:, 2]] - p.verts[p.tris[:, 0]])
    c = p.verts[p.tris].mean(1)
    if centre is not None and len(p.tris) > 60:
        flat = c - centre
        flat[:, 2] = 0
        c = c - centre - flat / np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-9) * 0.025
    else:
        c = (c - [0, c[:, 1].mean(), 0]) * [1, 0, 1]
    if (n * c).sum() < 0:
        p.tris = p.tris[:, ::-1]
        p.smooth()
    return p


def placket(form, front, top, foot, buttons):
    """The edge of a coat laid over in front, and its buttons."""
    ys = np.linspace(top, foot, 22)
    x = np.array([-0.020, -0.0185, 0.0, 0.0185, 0.020])
    g = np.array([front.at(np.arcsin(np.clip(x / np.maximum(front.r(np.array([[0.0, y]]))[0], 0.05), -0.9, 0.9)), np.full(5, y), np.array([0.0002, 0.0032, 0.0040, 0.0032, 0.0002])) for y in ys])
    g[..., 2] = np.where(np.isfinite(g[..., 2]), g[..., 2], np.nanmax(g[..., 2]))
    w, hang = front.goes(g)
    uv = np.stack(np.broadcast_arrays(x[None] / TILE, (top - ys)[:, None] / TILE), -1)
    band = outward(Piece(g.reshape(-1, 3), quads(22, 5), uv.reshape(-1, 2), w, np.repeat(top - ys, 5), np.tile([0.0, 0.0015, 0.02, 0.0015, 0.0], 22), hang))
    knobs = []
    for y in np.linspace(top - 0.020, BELT + 0.065, buttons):  # none below the belt, where he has a lap
        c = front.at(np.array([0.0]), np.array([y]), 0.0040)[0]
        a = np.linspace(0, 2 * np.pi, 9)
        rows = np.stack([c + np.stack([r * np.cos(a), r * np.sin(a), np.full(9, z)], 1) for r, z in ((0.0088, 0.0), (0.0086, 0.0030), (0.0055, 0.0052), (0.0004, 0.0056))])
        k = Piece(rows.reshape(-1, 3), quads(4, 9), rows.reshape(-1, 3)[:, :2] / TILE, *front.goes(rows)[:1])
        k.hang = front.goes(rows)[1]
        n = np.cross(k.verts[k.tris[:, 1]] - k.verts[k.tris[:, 0]], k.verts[k.tris[:, 2]] - k.verts[k.tris[:, 0]])
        if n[:, 2].sum() < 0:
            k.tris = k.tris[:, ::-1]
            k.smooth()
        knobs.append(k)
    return band, sew(*knobs)


def apron(form, front, top=1.36, foot=0.665, lift=0.0075):
    """A working apron over the tunic: a bib (none if `top` is None) on a strap round the neck, a skirt to the knee, tied behind."""
    waist = BELT + 0.045
    ys = np.r_[np.linspace(top, waist, 9)[:-1] if top else [], np.linspace(waist, foot, 13)]
    wide = np.interp(ys, [waist - 0.03, waist + 0.03, 1.36], [1.32, 0.80, 0.62])  # in angles round him
    s = np.array([-1, -0.985, -0.80, -0.6, -0.4, -0.2, 0, 0.2, 0.4, 0.6, 0.80, 0.985, 1])
    th = wide[:, None] * s
    r = np.nanmax([front.r(np.stack([(th + d) * 0.17, np.broadcast_to(ys[:, None] + e, th.shape)], -1)) for d in (-0.07, 0, 0.07) for e in (-0.012, 0, 0.012)], 0)
    r = np.where(np.isfinite(r), r, np.nanmax(r))
    r = np.maximum(r, nd.gaussian_filter(r, (0.8, 1.0), mode="nearest")) + lift
    r[:, [0, -1]] -= 0.0045  # its thickness turns under
    y = np.broadcast_to(ys[:, None], th.shape)
    g = np.stack([r * np.sin(th), y, form.middle(y) + r * np.cos(th)], -1)
    w, hang = front.goes(g)
    along = np.linalg.norm(np.diff(g, axis=1), axis=2)
    run = np.concatenate([np.zeros((len(ys), 1)), np.cumsum(along, 1)], 1)
    run = run - run[:, 6:7]
    edge = np.minimum(np.minimum(run - run[:, :1], run[:, -1:] - run), np.minimum(ys[0] - y, y - foot)) + 0.001
    out = [outward(Piece(g.reshape(-1, 3), quads(*y.shape), np.stack([run, -y], -1).reshape(-1, 2) / TILE, w, -y.ravel(), edge.ravel(), hang))]
    t = np.linspace(1.24, 2 * np.pi - 1.24, 29)  # the band behind
    rb = np.nanmax([front.r(np.stack([np.angle(np.exp(1j * t)) * 0.17, np.full(29, waist + d)], 1)) for d in (-0.014, 0, 0.014)], 0) + 0.004
    out.append(strip(form, np.stack([rb * np.sin(t), np.full(29, waist), form.middle(waist) + rb * np.cos(t)], 1), np.tile([0, 1.0, 0], (29, 1)), 0.026))
    if top:
        z0 = form.joints["Neck"][2] + 0.012
        a = np.linspace(0.95, np.pi, 9)
        v = form.v[(form.v[:, 1] > 1.47) & (form.v[:, 1] < 1.70)]
        neck = v[np.hypot(v[:, 0], v[:, 2] - z0) < 0.10]
        far = np.array([np.quantile(np.hypot(neck[k, 0], neck[k, 2] - z0), 0.5) for k in (np.abs(np.angle(np.exp(1j * (np.arctan2(neck[:, 0], neck[:, 2] - z0) - b)))) < 0.25 for b in a)]) + 0.024
        nape = np.stack([far * np.sin(a), np.interp(a, [0.95, 1.6, np.pi], [1.560, 1.592, 1.612]), z0 + far * np.cos(a)], 1)
        u = np.linspace(0, 1, 9)[:-1]
        x, h = g[0, -2, 0] * 0.86 * (1 - u) + nape[0, 0] * u, (top - 0.012) * (1 - u) + nape[0, 1] * u
        up = []
        for x_, h_ in zip(x, h):
            rr = front.r(np.array([[0.4 * 0.17, min(h_, 1.50)]]))[0]
            for _ in range(4):
                rr = np.nanmax([front.r(np.array([[np.arcsin(np.clip(x_ / rr, -0.95, 0.95)) * 0.17, min(h_, 1.50)]]))[0], 0.05])
            up.append([x_, h_, form.middle(h_) + np.sqrt(max(rr * rr - x_ * x_, 0)) + 0.006])
        up = np.array(up)
        k = h > 1.47  # over the collar bone the way is straight
        up[k, 2] = np.interp(h[k], [1.47, nape[0, 1]], [np.interp(1.47, h, up[:, 2]), nape[0, 2]])
        up[:, 2] += 0.016 * np.sin(np.pi * np.clip((h - 1.45) / (nape[0, 1] - 1.45), 0, 1))
        half = np.concatenate([up, nape])
        out.append(strip(form, np.concatenate([half, half[-2::-1] * [-1, 1, 1]]), None, 0.022, z0))
    return sew(*out)


def strip(form, p, across, wide, z0=None):
    """A band along `p`; `across`: which way its width lies (None: flat on whom it lies)."""
    t = np.gradient(p, axis=0)
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    if across is None:
        out = p - [0, 1.42, form.middle(1.42) - 0.02]
        out[:, 1] *= 0.8
        across = np.cross(t, out / np.linalg.norm(out, axis=1, keepdims=True))
        across /= np.linalg.norm(across, axis=1, keepdims=True)
    n = np.cross(t, across)
    n *= np.where((n * (p - [0, 1.40, form.middle(1.40)])).sum(1, keepdims=True) < 0, -1, 1)
    o, h = np.array([-0.5, -0.42, 0.42, 0.5]) * wide, np.array([-0.001, 0.0022, 0.0022, -0.001])
    g = p[:, None] + across[:, None] * o[None, :, None] + n[:, None] * h[None, :, None]
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))]
    uv = np.stack(np.broadcast_arrays(o[None], run[:, None]), -1).reshape(-1, 2) / TILE
    out = Piece(g.reshape(-1, 3), quads(len(p), 4), uv, form.nearest(g.reshape(-1, 3)), np.repeat(run, 4), np.tile([0.001, 0.003, 0.003, 0.001], len(p)))
    m = np.cross(out.verts[out.tris[:, 1]] - out.verts[out.tris[:, 0]], out.verts[out.tris[:, 2]] - out.verts[out.tris[:, 0]])
    if (m * np.repeat(n, 4, 0)[out.tris[:, 0]]).sum() < 0:
        out.tris = out.tris[:, ::-1]
        out.smooth()
    return out
