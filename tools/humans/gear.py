"""Belt, strap, satchel and bracers for tools/build_humans.py: made here, laid on the cloth that is really there,
with a leather sheet painted here too. No source files. Metres, y up, facing +z."""
import numpy as np
from scipy.spatial import ConvexHull, cKDTree

# the sheet, 1024 square: v ranges from the top of the picture
STRAP, HIDE, METAL = (0.0, 0.155), (0.17, 0.90), (0.92, 1.0)


class Heap:
    def __init__(self):
        self.v, self.u, self.t, self.n = [], [], [], 0

    def grid(self, points, uvs, wrap=False, flip=False):
        """points (rows, cols, 3) -> two triangles a cell."""
        r, c, _ = points.shape
        i = np.arange(r * c).reshape(r, c) + self.n
        a, b, d, e = i[:-1, :-1], i[:-1, 1:], i[1:, :-1], i[1:, 1:]
        t = np.concatenate([np.stack([a, d, b], -1).reshape(-1, 3), np.stack([b, d, e], -1).reshape(-1, 3)])
        self.v.append(points.reshape(-1, 3))
        self.u.append(np.asarray(uvs, float).reshape(-1, 2))
        self.t.append(t[:, ::-1] if flip else t)
        self.n += r * c


def slice_points(verts, tris, n, d):
    """Where the plane n.x = d meets the triangles."""
    s = verts @ n - d
    out = []
    for a, b in ((0, 1), (1, 2), (2, 0)):
        p, q = tris[:, a], tris[:, b]
        k = (s[p] > 0) != (s[q] > 0)
        f = (s[p] / np.where(k, s[p] - s[q], 1))[k, None]
        out.append(verts[p[k]] * (1 - f) + verts[q[k]] * f)
    return np.concatenate(out)


def taut(verts, tris, n, d, e1, e2, mid, count):
    """The loop a strap pulled tight would follow round the body in one plane."""
    p = slice_points(verts, tris, n, d) - mid
    flat = np.stack([p @ e1, p @ e2], 1)
    ring = flat[ConvexHull(flat).vertices]
    ang = np.linspace(0, 2 * np.pi, count, endpoint=False)
    dirs = np.stack([np.cos(ang), np.sin(ang)], 1)
    a, b = ring, np.roll(ring, -1, 0)
    ed = b - a
    r = np.zeros(count)
    for k, u in enumerate(dirs):
        den = ed[:, 1] * u[0] - ed[:, 0] * u[1]
        t = (a[:, 0] * ed[:, 1] - a[:, 1] * ed[:, 0]) / np.where(np.abs(den) < 1e-9, 1e-9, den)
        s = np.where(np.abs(ed[:, 0]) > np.abs(ed[:, 1]), (t * u[0] - a[:, 0]) / np.where(np.abs(ed[:, 0]) < 1e-12, 1e-12, ed[:, 0]),
                     (t * u[1] - a[:, 1]) / np.where(np.abs(ed[:, 1]) < 1e-12, 1e-12, ed[:, 1]))
        r[k] = max(t[(t > 0) & (s > -1e-6) & (s < 1 + 1e-6)], default=0)
    for _ in range(2):
        r = np.maximum(r, (np.roll(r, 1) + np.roll(r, -1) + r) / 3)
    n = n / np.linalg.norm(n)
    return mid + n * (d - mid @ n) + r[:, None] * (dirs[:, :1] * e1 + dirs[:, 1:] * e2), dirs[:, :1] * e1 + dirs[:, 1:] * e2


def loop(heap, verts, tris, through, normal, width, thick, count=72):
    n = normal / np.linalg.norm(normal)
    e1 = np.cross(n, [0.0, 0.0, 1.0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(n, e1)
    mid = slice_points(verts, tris, n, through @ n).mean(0)
    rims = [taut(verts, tris, n, through @ n + s * width / 2, e1, e2, mid, count) for s in (-1, 1)]
    (low, out), (high, _) = rims
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.roll(low, -1, 0) - low, axis=1))])
    return band(heap, np.vstack([low, low[:1]]), np.vstack([high, high[:1]]), np.vstack([out, out[:1]]), run, thick)


def band(heap, low, high, out, run, thick):
    """A strap with a little body to it: rounded edges, a thickness."""
    rows, vs = [], []
    for across, up, v in ((0, -0.002, 0.0), (0, 0.65, 0.05), (0.07, 1.0, 0.12), (0.5, 1.12, 0.5), (0.93, 1.0, 0.88), (1, 0.65, 0.95), (1, -0.002, 1.0)):
        rows.append(low * (1 - across) + high * across + out * thick * up)
        vs.append(v)
    p = np.stack(rows)
    u = np.tile(run / 0.55, (len(rows), 1))
    v = np.tile(np.array(vs)[:, None] * (STRAP[1] - STRAP[0] - 0.01) + STRAP[0] + 0.005, (1, p.shape[1]))
    heap.grid(p, np.stack([u, v], -1))
    return p


def frame_buckle(heap, at, out, along, up, size):
    """A plain iron frame with a tongue."""
    out, along, up = (x / np.linalg.norm(x) for x in (out, along, up))
    w, h, r = size[0] / 2, size[1] / 2, 0.0035
    path = []
    for a in np.linspace(0, 2 * np.pi, 25):
        c, s = np.cos(a), np.sin(a)
        path.append(at + along * w * np.sign(c) * abs(c) ** 0.45 + up * h * np.sign(s) * abs(s) ** 0.45)
    tube(heap, np.array(path), r, out)
    tube(heap, np.array([at - along * w + out * 0.002, at + out * 0.006, at + along * w * 1.05 + out * 0.004]), r * 0.8, out)


def tube(heap, path, r, out, sides=7):
    d = np.gradient(path, axis=0)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    a = np.cross(d, out)
    a /= np.linalg.norm(a, axis=1, keepdims=True)
    b = np.cross(a, d)
    th = np.linspace(0, 2 * np.pi, sides)
    p = path[None] + r * (np.cos(th)[:, None, None] * a[None] + np.sin(th)[:, None, None] * b[None])
    uv = np.stack(np.meshgrid(np.linspace(0.05, 0.6, len(path)), np.linspace(METAL[0] + 0.015, METAL[1] - 0.015, sides)), -1)
    heap.grid(p, uv)


def satchel(heap, at, out, size):
    """A soft bag with a flap, standing on `at` (its middle), its face towards `out`."""
    up = np.array([0.0, 1.0, 0.0])
    out = out * [1, 0, 1] / np.linalg.norm(out * [1, 0, 1])
    side = np.cross(up, out)
    w, h, d = np.array(size) / 2
    power = lambda x, e: np.sign(x) * np.abs(x) ** e
    lat, lon = np.linspace(-np.pi / 2, np.pi / 2, 13), np.linspace(-np.pi, np.pi, 29)
    cy, sy = power(np.cos(lat), 0.42)[:, None], power(np.sin(lat), 0.55)[:, None]
    sag = 1 + 0.10 * (1 - sy) / 2
    x, z = cy * power(np.sin(lon), 0.5)[None] * w * sag, cy * power(np.cos(lon), 0.6)[None] * d * (0.8 + 0.35 * (1 - sy) / 2)
    y = np.repeat(sy * h, len(lon), 1) - 0.012 * np.cos(x / w * 1.5)
    p = at + x[..., None] * side + y[..., None] * up + z[..., None] * out
    uv = np.stack([np.tile(np.linspace(0.0, 1.0, len(lon)), (len(lat), 1)), np.tile(np.linspace(HIDE[1] - 0.02, 0.56, len(lat))[:, None], (1, len(lon)))], -1)
    heap.grid(p, uv, flip=True)
    # the flap: from the top at the back, over, and down two thirds of the face
    t = np.linspace(0, 1, 15)
    prof_z = np.interp(t, [0, 0.12, 0.30, 0.42, 1], [-d * 0.75, -d * 0.55, d * 0.5, d * 0.98, d * 1.22]) + 0.004
    prof_y = np.interp(t, [0, 0.12, 0.30, 0.42, 1], [h * 0.75, h * 1.03, h * 1.03, h * 0.80, -h * 0.34]) + 0.002
    s = np.linspace(-1, 1, 15)
    half = w * 1.02 * (1 - 0.30 * np.clip((t - 0.82) / 0.18, 0, 1) ** 2.2)
    x = s[None] * half[:, None]
    bow = 1 - 0.10 * np.abs(s) ** 3
    p = at + x[..., None] * side + (prof_y[:, None] - 0.012 * np.cos(x / w * 1.5) - 0.02 * np.abs(s[None]) ** 4 * (t[:, None] > 0.1))[..., None] * up + (prof_z[:, None] * bow[None])[..., None] * out
    uv = np.stack([np.tile(s * 0.24 + 0.25, (15, 1)), np.tile((0.18 + t * 0.36)[:, None], (1, 15))], -1)
    heap.grid(p, uv, flip=True)
    # two little closing straps
    for k in (-0.45, 0.45):
        ys, zs = np.linspace(h * 0.45, -h * 0.62, 7), np.interp(np.linspace(h * 0.45, -h * 0.62, 7), [-h * 0.62, -h * 0.34, h * 0.45], [d * 1.17, d * 1.24, d * 1.10]) + 0.007
        mid = at + side * w * k + ys[:, None] * up + zs[:, None] * out
        band(heap, mid - side * 0.009, mid + side * 0.009, np.tile(out, (7, 1)), np.linspace(0, 0.1, 7), 0.003)
        frame_buckle(heap, mid[4] + out * 0.005, out, up, side, (0.020, 0.026))


def bracer(heap, el, wr, verts, span, thick):
    """A leather cuff over the bound sleeve."""
    ln = np.linalg.norm(wr - el)
    ax = (wr - el) / ln
    a = np.cross(ax, [0.0, 0.0, 1.0])
    a /= np.linalg.norm(a)
    b = np.cross(ax, a)
    rel = verts - el
    along, x, y = rel @ ax / ln, rel @ a, rel @ b
    th = np.linspace(0, 2 * np.pi, 25)
    rows, us = [], np.linspace(span[0], span[1], 9)
    mids = np.interp(us, [0, 1], [0, 1])
    for f in us:
        k = np.abs(along - f) < 0.07
        c = np.array([np.mean([x[k].min(), x[k].max()]), np.mean([y[k].min(), y[k].max()])])
        r = np.hypot(x[k] - c[0], y[k] - c[1])
        rr = np.percentile(r, 88)
        rows.append((c, rr))
    cs = np.array([r[0] for r in rows])
    rs = np.polyval(np.polyfit(us, [r[1] for r in rows], 1), us) + thick
    cs = np.stack([np.polyval(np.polyfit(us, cs[:, k], 1), us) for k in (0, 1)], 1)
    lip = [(us[0], cs[0], rs[0] - 0.008)] + [(us[k], cs[k], rs[k] + (0.0025 if k in (0, 8) else 0)) for k in range(9)] + [(us[-1], cs[-1], rs[-1] - 0.008)]
    p = np.stack([el + ax * ln * f + (c[0] + r * np.cos(th))[:, None] * a + (c[1] + r * np.sin(th))[:, None] * b for f, c, r in lip])
    vv = np.concatenate([[0], np.linspace(0.02, 0.98, 9), [1]]) * 0.36 + 0.18
    uv = np.stack([np.tile(np.linspace(0.52, 0.98, 25), (len(lip), 1)), np.tile(vv[:, None], (1, 25))], -1)
    heap.grid(p, uv, flip=True)


def make(body, robe, over, spec):
    """-> verts, tris, uvs (v up), weights. `robe` is the altered cloth, `over` more cloth a strap must go over."""
    big = np.argsort(-np.bincount(robe.piece[robe.tris[:, 0]]))[:3]
    big = [p for p in big if abs(robe.verts[robe.piece == p][:, 0].mean()) < 0.1][:2]  # a sleeve is not the trunk
    trunk = np.isin(robe.piece, big)
    k = trunk[robe.tris].all(1)
    v, t = robe.verts, robe.tris[k]
    heap, j = Heap(), body.joints
    y = spec.get("belt", 1.105)
    if "belt" in spec:
        belt = loop(heap, v, t, np.array([0, y, 0.0]), np.array([0.05, 1.0, 0.10]), 0.046, 0.0045, spec.get("count", 72))
        front = np.argmax(belt[3][:, 2] - 3 * np.abs(belt[3][:, 0] - 0.02))
        at, out = belt[3][front], belt[3][front] - belt[3].mean(0)
        out = out * [1, 0, 1] / np.linalg.norm(out * [1, 0, 1])
        frame_buckle(heap, at + out * 0.003, out, np.cross([0, 1, 0], out), np.array([0.0, 1, 0]), (0.046, 0.058))
        ys = np.linspace(y - 0.01, y - 0.20, 9)  # the end of the belt hangs
        front_z = [v[(np.abs(v[:, 0] + 0.045) < 0.02) & (np.abs(v[:, 1] - q) < 0.02) & trunk][:, 2].max(initial=at[2] - 0.01) for q in ys]
        z = np.maximum.accumulate(np.array(front_z)) + 0.006
        tail = np.stack([-0.045 + 0.012 * np.linspace(0, 1, 9) ** 2, ys, z], 1)
        band(heap, tail - [0.018, 0, 0], tail + [0.018, 0, 0], np.tile([0.0, 0, 1.0], (9, 1)), np.linspace(0, 0.2, 9), 0.004)
    bag_at = None
    if "strap" in spec:
        a, b, c = (np.array(p) for p in spec["strap"])
        n = np.cross(b - a, c - a)
        k = len(heap.t)
        loop(heap, np.vstack([v, over[0]]) if over else v, np.vstack([t, over[1] + len(v)]) if over else t, a, n if n[1] > 0 else -n, 0.036, 0.004, spec.get("count", 72))
        low = heap.v[k][:, 1] < y - 0.01  # it ends under the belt, where the bag hangs
        heap.t[k] = heap.t[k][~low[heap.t[k] - (heap.n - len(heap.v[k]))].all(1)]
        side = np.array(spec["bag"]["out"], float)
        side /= np.linalg.norm(side)
        ring = slice_points(v, t, np.array([0, 1.0, 0]), spec["bag"]["y"] + 0.05)
        deep = (ring @ side).max()
        size = spec["bag"]["size"]
        satchel(heap, side * (deep + size[2] / 2 + 0.002) + [0, spec["bag"]["y"], 0], side, size)
        bag_at = side * (deep + size[2] / 2) + [0, spec["bag"]["y"], 0]
    for s in "LR" if "bracer" in spec else "":
        arm = (robe.piece != robe.piece[t[0, 0]]) & (robe.verts[:, 0] * (1 if s == "L" else -1) > 0.25)
        bracer(heap, j[f"LowerArm.{s}"], j[f"Wrist.{s}"], robe.verts[arm & (robe.verts[:, 1] > 1.0)], spec["bracer"], 0.004)
    p, u, tri = np.concatenate(heap.v), np.concatenate(heap.u), np.concatenate(heap.t)
    used = np.unique(robe.tris)
    w = robe.weights[used[cKDTree(robe.verts[used]).query(p)[1]]]
    if bag_at is not None:  # the bag is one stiff thing
        bag = np.linalg.norm((p - bag_at) @ np.stack([np.cross([0, 1, 0], side), [0, 1, 0], side], 1) / (np.array(size) * 0.62), axis=1, ord=np.inf) < 1
        w[bag] = 0
        w[bag, spec["bones"].index("Body")] = 1
    u[:, 1] = 1 - u[:, 1]
    return p, tri, u, w


# ---- the leather sheet

def noise(n, cut, seed):
    """Smooth noise that repeats: white noise with its fine half taken out."""
    r = np.random.default_rng(seed).standard_normal((n, n))
    f = np.hypot(np.fft.fftfreq(n)[:, None], np.fft.fftfreq(n)[None]) * n
    x = np.fft.ifft2(np.fft.fft2(r) * np.exp(-(f / cut) ** 2)).real
    return x / x.std()


def leather(n=1024):
    """-> albedo, height, roughness, metal; all repeat across."""
    rng = np.random.default_rng(3)
    cells = cKDTree(rng.random((26000, 2)) * n, boxsize=n)
    yy, xx = np.mgrid[0:n, 0:n]
    d = cells.query(np.stack([yy.ravel(), xx.ravel()], 1) + 0.0, k=2)[0]
    grain = np.clip((d[:, 1] - d[:, 0]).reshape(n, n) / 3.0, 0, 1)
    broad, mid, fine = noise(n, 5, 1), noise(n, 24, 2), noise(n, 160, 4)
    crease = np.exp(-(noise(n, 14, 8) / 0.10) ** 2)
    v = (yy + 0.5) / n
    tone = np.clip(1 + 0.16 * broad + 0.09 * mid + 0.05 * fine + 0.10 * (grain - 0.6) - 0.22 * crease, 0.3, 1.9)
    height = 0.5 * grain - 0.6 * crease + 0.15 * mid
    col = np.array([0.47, 0.345, 0.24]) * tone[..., None]
    rough = 0.62 + 0.10 * broad + 0.06 * mid - 0.10 * grain
    # straps: a pressed line and stitches along both edges, worn pale where they rub
    s = (v - STRAP[0]) / (STRAP[1] - STRAP[0])
    strap = v < STRAP[1]
    lip = np.minimum(s, 1 - s)
    rub = np.exp(-((lip - 0.05) / 0.035) ** 2) * strap
    col *= (1 + rub * np.clip(0.5 + 0.5 * mid, 0, 1.4))[..., None]
    line = np.exp(-((lip - 0.17) / 0.018) ** 2) * strap
    stitch = line * (((xx * 40 // n) % 2) == 0) * (np.abs((xx * 40 / n) % 1 - 0.5) < 0.42)
    height += stitch * 1.6 - line * 0.7
    col = col * (1 - 0.45 * line[..., None]) + stitch[..., None] * np.array([0.46, 0.40, 0.31])
    # the flap (left) and the bracers (right): a stitched border, and a laced seam on the bracer
    for x0, x1, y0, y1 in ((0.012, 0.488, 0.17, 0.54), (0.522, 0.978, 0.185, 0.535)):
        x, y = xx / n, v
        box = np.minimum(np.minimum(x - x0, x1 - x), np.minimum(y - y0, y1 - y))
        line = np.exp(-((box - 0.014) / 0.0022) ** 2) * (box > 0)
        stitch = line * ((((xx + yy) // 11) % 2) == 0)
        height += stitch * 1.6 - line * 0.7
        col = col * (1 - 0.4 * line[..., None]) + stitch[..., None] * np.array([0.46, 0.40, 0.31])
        col *= (1 + 0.5 * np.exp(-(box / 0.006) ** 2))[..., None]
    x, y = (xx / n - 0.75) / 0.03, ((v - 0.185) / 0.35 * 7) % 1
    lace = np.exp(-((np.abs(x) - np.abs(y * 2 - 1)) / 0.16) ** 2) * (np.abs(x) < 1.05) * (v > 0.2) * (v < 0.52)
    col = col * (1 - 0.6 * np.exp(-(x / 0.25) ** 2) * (v > 0.19) * (v < 0.53))[..., None]
    col = col * (1 - lace[..., None]) + lace[..., None] * np.array([0.40, 0.33, 0.24])
    height += lace * 2.0
    iron = v > METAL[0] - 0.01
    col[iron] = (np.array([0.36, 0.34, 0.31]) * (1 + 0.15 * mid + 0.10 * fine)[..., None])[iron]
    rough = np.where(iron, 0.52 + 0.08 * mid, rough)
    return np.clip(col, 0, 1), height, np.clip(rough, 0.32, 0.95), np.where(iron, 0.85, 0.0)
