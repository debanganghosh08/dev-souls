"""The hair of the women (tools/build_women.py) as far as the packs do not have it: a fringe swept out of the eyes, a bun
and a crown braid over the scalp of the pony tail, a cloud of curls out of thin skins, brows that match."""
import cuts
import extras
import geom
import gear
import numpy as np
import plate
from cuts import Piece, sew
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree
from tailor import ease


class Round:
    """How far the head reaches in every direction at every height."""

    def __init__(self, skull, h):
        self.h, self.c = h, h[2] + 0.035
        self.ys = np.arange(h[1] - 0.03, skull[:, 1].max() - 0.004, 0.006)
        rows = []
        for y in self.ys:
            off = np.abs(skull[:, 1] - y)
            near = skull[off < max(0.007, np.partition(off, 30)[30])]
            rows.append(plate.reach(near[:, [0, 2]], np.array([0.0, self.c]), cuts.TH))
        self.r = plate.calm(np.array(rows), 2)

    def __call__(self, y, th):
        i = np.clip((np.asarray(y, float) - self.ys[0]) / 0.006, 0, len(self.ys) - 1.001)
        j = np.clip((np.mod(np.asarray(th, float) + np.pi, 2 * np.pi)) / (2 * np.pi) * (len(cuts.TH) - 1), 0, len(cuts.TH) - 1.001)
        a, b, f, g = i.astype(int), j.astype(int), i % 1, j % 1
        return (self.r[a, b] * (1 - f) + self.r[a + 1, b] * f) * (1 - g) + (self.r[a, b + 1] * (1 - f) + self.r[a + 1, b + 1] * f) * g


def swept(p, head, clear=44.0, part=20.0):
    """A long fringe that hangs over the right eye is drawn aside, to frame the face instead."""
    y, z = p.verts[:, 1], p.verts[:, 2] - head.c
    a, r = np.degrees(np.arctan2(p.verts[:, 0], z)), np.hypot(p.verts[:, 0], z)
    down = ease(head.h[1] + 0.112, head.h[1] + 0.052, y)
    left = a < part
    to = np.where(left, -90 + (a + 90) * (90 - clear) / (90 + part), np.where(a < clear + 8, clear - 6 + (a - part) * 14 / (clear + 8 - part), a))
    to = np.where(a < -90, a, to)
    b = a + down * (to - a)
    k = np.where(b != a, head(y, np.radians(b)) / np.maximum(head(y, np.radians(a)), 0.02), 1.0)
    r = r * k + 0.004 * down * (np.abs(b - a) > 3)
    p.verts = np.stack([r * np.sin(np.radians(b)), y, head.c + r * np.cos(np.radians(b))], 1)
    # it parts there, like a curtain
    split = (np.ptp(left[p.tris].astype(int), axis=1) > 0) & (z[p.tris].mean(1) > 0) & (np.ptp(b[p.tris], axis=1) > np.ptp(a[p.tris], axis=1) + 9)
    p.tris = p.tris[~split]
    p.smooth()
    return p


def lashes(p, eyes):
    """Those of the lower lid look like thorns from near by: the painted line does for them."""
    mid = np.median(eyes[:, 1])
    used, t = geom.compact(p.tris[p.verts[p.tris][..., 1].mean(1) > mid - 0.0015], len(p.verts))
    return Piece(p.verts[used], t, p.uvs[used], p.weights[used])


_ARCH = (lambda x: (x, CubicSpline([0.0, 0.30, 0.66, 0.86, 1.0], [-0.0012, 0.0016, 0.0052, 0.0034, -0.0004])(x)))(np.linspace(0, 1, 40))


def brows(p, wide=0.0):
    """One brow of the pack is thinner than the other: both are made of the better one, `wide` as much again in height."""
    tris = p.tris[p.verts[p.tris][..., 0].mean(1) > 0]
    used, t = geom.compact(tris, len(p.verts))
    v = p.verts[used].copy()
    mid = np.polyval(np.polyfit(v[:, 0], v[:, 1], 3), v[:, 0])
    s = np.clip((v[:, 0] - v[:, 0].min()) / np.ptp(v[:, 0]), 0, 1)
    # groomed: nearly level from the nose, a soft arch at two thirds, then a tail that falls and thins out
    line = np.interp(s, *_ARCH) + np.median(mid) - 0.0005
    v[:, 1] = line + (v[:, 1] - mid) * (0.86 + wide) * np.interp(s, [0.0, 0.14, 0.55, 0.80, 1.0], [0.66, 0.96, 0.92, 0.66, 0.42])
    left = Piece(v, t, p.uvs[used], p.weights[used])
    right = Piece(v * [-1, 1, 1], t[:, ::-1], p.uvs[used], p.weights[used])
    return sew(left, right)


def put_up(form, tail, skull, head):
    """Bun and crown braid, over the scalp of the pony tail."""
    base, sheet = tail
    h = form.joints["Head"]
    far = cKDTree(skull).query(base.verts)[0]
    nape = h[1] - 0.012 + 0.03 * ease(0.03, 0.07, np.abs(base.verts[:, 0]))
    d = np.minimum(0.030 - far, np.where(base.verts[:, 2] < head.c, base.verts[:, 1] - nape, 1.0))
    a, t = cuts.clip({"v": base.verts, "u": base.uvs, "w": base.weights}, base.tris, d)
    scalp = Piece(a["v"], t, a["u"], a["w"])
    back = skull[:, 2].min()
    # the bun: a rope of hair wound into a knot on the back of the crown, high enough to be seen from in front
    mid = np.array([0.0, h[1] + 0.158, back + 0.030])
    lean = np.array([0.0, 0.78, -0.62])
    a, b = np.array([1.0, 0, 0]), np.cross(lean, [1.0, 0, 0])
    q, r = np.linspace(0, 2 * np.pi * 2.6, 60), np.linspace(0.037, 0.007, 60)
    line = mid + r[:, None] * (np.cos(q)[:, None] * a + np.sin(q)[:, None] * b) + lean * (np.linspace(-0.004, 0.026, 60))[:, None]
    coil = extras.cord(form, line, np.linspace(0.019, 0.014, 60), 8, extras.one(form, "Head", 60), twist=22.0)
    # the braid: three strands really plaited, lying round the head like a wreath a little behind the hairline
    n, tau = 89, 2 * np.pi
    th = np.linspace(-np.pi, np.pi, n)
    y = h[1] + 0.104 + 0.058 * np.cos(th)
    r = head(y, th) + 0.0075
    lean = np.arctan2(head(y + 0.012, th) - head(y - 0.012, th), 0.024)  # it lies on the slope of the skull
    strands = []
    for k in range(3):
        a = th * 11 + k * tau / 3
        up, out = 0.0088 * np.sin(a), 0.0042 * np.sin(2 * a)
        u2, o2 = up * np.cos(lean) - out * np.sin(lean), up * np.sin(lean) + out * np.cos(lean)
        line = np.stack([(r + o2) * np.sin(th), y + u2, head.c + (r + o2) * np.cos(th)], 1)
        strands.append(extras.cord(form, line, np.full(n, 0.0072), 5, extras.one(form, "Head", n), twist=9.0))
    cord = sew(*strands)
    soft = locks(form, head)
    return [(scalp, sheet), (sew(coil, soft), "Hair_coil")], [(scalp, sheet), (sew(cord, soft), "Hair_coil")], [(scalp, sheet), (sew(over_shoulder(form, back), soft), "Hair_coil")], soft


def locks(form, head):
    """What has slipped out of hair that is put up: a few thin locks before the ears, down to the chin."""
    h, out = form.joints["Head"], []
    for s in (1, -1):
        for k, (a, low, wide) in enumerate(((1.24, -0.034, 0.0030), (1.36, 0.004, 0.0022))):
            y = np.linspace(h[1] + 0.094 - 0.005 * k, h[1] + low, 11)
            f = np.linspace(0, 1, 11)
            th = s * (a + 0.16 * f - 0.10 * np.sin(np.pi * f))
            r = np.maximum(head(np.maximum(y, h[1] + 0.012), th), 0.070) + 0.0025 - 0.008 * ease(0.10, 0.0, f) + 0.010 * np.sin(np.pi * np.minimum(f * 1.1, 1)) + 0.0022 * np.sin(9 * f + k + s)
            line = np.stack([r * np.sin(th), y, head.c + r * np.cos(th)], 1)
            out.append(extras.cord(form, line, wide * np.interp(f, [0, 0.15, 0.6, 1], [0.6, 1, 0.8, 0.15]), 4, extras.one(form, "Head", 11), twist=14.0))
    return sew(*out)


def over_shoulder(form, back):
    """A thick braid from the nape over the left shoulder down upon the breast, three strands plaited."""
    h, v = form.joints["Head"], form.v
    trunk = v[(form.arm < 0.6) & (v[:, 1] < h[1] - 0.05)]
    near = lambda x: trunk[np.abs(trunk[:, 0] - x) < 0.016]
    crest = near(0.098)[np.argmax(near(0.098)[:, 1])]

    def at(x, y):
        t = np.arcsin(x / 0.20)
        return np.array([x, y, form.middle(y) + form.look(form.cloth, np.array([y]), np.array([t]))[0] * np.cos(t) + 0.026])
    knots = np.array([[0.012, h[1] + 0.045, back + 0.006], [0.050, h[1] - 0.020, back + 0.020], [0.086, crest[1] + 0.045, crest[2] - 0.040], [0.100, crest[1] + 0.024, crest[2] + 0.018],
                      at(0.102, 1.50), at(0.098, 1.42), at(0.092, 1.34), at(0.088, 1.26)])
    front = near(0.102)
    knots[4, 2] = max(front[np.abs(front[:, 1] - 1.50) < 0.02][:, 2].max() + 0.024, (knots[3, 2] + knots[5, 2]) / 2)
    n = 85
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(knots, axis=0), axis=1))])
    s = np.linspace(0, run[-1], n)
    line = CubicSpline(run, knots)(s)
    tan = np.gradient(line, axis=0)
    tan /= np.linalg.norm(tan, axis=1, keepdims=True)
    out = line - np.stack([np.zeros(n), line[:, 1] - 0.03 * (line[:, 1] > 1.56), np.full(n, 0.035)], 1)
    out -= tan * (out * tan).sum(1, keepdims=True)
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    side = np.cross(tan, out)
    f = s / run[-1]
    size = np.interp(f, [0, 0.08, 0.5, 0.90, 0.94, 0.97, 1.0], [0.8, 1.0, 1.0, 0.72, 0.42, 0.60, 0.12])
    up = ease(1.56, 1.665, line[:, 1])[:, None]
    w = form.nearest(line, True, 24) * (1 - up) + extras.one(form, "Head", n) * up
    strands = []
    for k in range(3):
        a = f * 2 * np.pi * 10 + k * 2 * np.pi / 3
        p = line + (side * (0.0118 * np.sin(a))[:, None] + out * (0.0055 * np.sin(2 * a))[:, None]) * size[:, None]
        strands.append(extras.cord(form, p, 0.0098 * size, 4, w, twist=8.0))
    return sew(*strands)


def plait(n=256):
    """Three strands plaited, seen from outside where u runs from 0 to a half; it repeats along v."""
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    s = (x * 2) % 1 - 0.5  # over the outside from edge to edge
    side = s > 0
    f = (y + np.abs(s) * 0.95 + 0.5 * side) % 1  # each lobe runs down to the middle
    lobe = np.sqrt(np.clip(1 - ((f - 0.5) / 0.5) ** 2, 0, 1))
    rim = np.sqrt(np.clip(1 - (np.abs(s) / 0.5) ** 4, 0, 1))
    strand = gear.noise(n, 9, 31) * 0.0
    for k, w in ((11, 0.5), (19, 0.3), (31, 0.2)):
        strand = strand + w * np.sin(2 * np.pi * (f * k + 1.3 * np.sin(2 * np.pi * (np.abs(s) + 0.1 * k))))
    lum = np.clip((0.20 + 0.52 * lobe) * (0.55 + 0.45 * rim) + 0.055 * strand * lobe, 0.05, 1)
    return np.dstack([lum, lum, lum, np.ones((n, n))])


def cloud(form, tail, skull, head, skins=7, few=250, high=0.058):
    """Close curls as a cloud: skins one over the other, each keeping less of the sheet than the one below it."""
    h, v = form.joints["Head"], form.v
    base = tail[0].verts[tail[0].verts[:, 1] > h[1] + 0.03]
    near = cKDTree(base).query(v)[0]
    ear = ease(0.030, 0.012, np.hypot(v[:, 1] - h[1] - 0.045, v[:, 2] - head.c + 0.012)) * (np.abs(v[:, 0]) > 0.06)
    d = np.where((form.w[:, form.ix["Head"]] > 0.5) & (v[:, 1] > h[1] - 0.005), 0.016 - near, -1.0) - ear * 0.05
    a, tris = {"v": v, "w": form.w, "n": form.n, "d": d}, form.tris
    a, tris = cuts.clip(a, tris, d)
    edge = cKDTree(v[(d < 0) & (form.w[:, form.ix["Head"]] > 0.5)])
    inner = edge.query(a["v"])[0]
    mid = np.array([0.0, h[1] + 0.085, head.c - 0.02])
    out = a["v"] - mid
    out /= np.linalg.norm(out, axis=1, keepdims=True)
    way = out * 0.8 + a["n"] * 0.2
    crown = np.arccos(np.clip(out[:, 1] * 0.94 + out[:, 2] * -0.34, -1, 1))
    turn = np.arctan2(out[:, 0], out[:, 2] * 0.94 + out[:, 1] * 0.34)
    uv = np.stack([crown * np.cos(turn), crown * np.sin(turn)], 1) * 0.62
    first = Piece(a["v"], tris, uv, a["w"], inner, np.ones(len(uv)))
    first.hang = way
    first.thin(few)
    layers = []
    q = first.verts
    lumps = 1 + 0.10 * np.sin(q[:, 0] * 95 + 1.0) * np.sin(q[:, 1] * 88) + 0.07 * np.sin(q[:, 2] * 120 + q[:, 0] * 60)
    for k in range(skins):
        f = k / (skins - 1)
        round_ = ease(-0.006, 0.052, first.along)
        p = Piece(first.verts + first.hang * (0.003 + high * f * lumps * round_ ** 0.6)[:, None], first.tris, first.uvs, first.weights)
        p.along = np.clip((1.9 if k == 0 else 1.05 - 0.40 * f) * (0.26 + 0.74 * ease(0.0, 0.017, first.along)), 0.05, 2)
        p.dist = np.full(len(p.verts), 0.34 + 0.66 * f)  # it is dark at the roots
        layers.append(p)
    return sew(*layers)


def wavy(p, head, few):
    """The long hair in waves: they begin under the crown and grow to the ends."""
    v, y = p.verts, p.verts[:, 1]
    a = np.arctan2(v[:, 0], v[:, 2] - head.c)
    k = ease(head.h[1] + 0.130, head.h[1] - 0.02, y) * (1 - 0.7 * ease(0.03, 0.09, v[:, 2] - head.c - 0.03) * (np.abs(v[:, 0]) < 0.07))
    w = 2 * np.pi * y / 0.088 + 1.4 * np.sin(2.0 * a) + 0.8 * np.sin(5.0 * a + 1.0)
    out = 0.0085 * k * np.sin(w) + 0.010 * k * ease(head.h[1] + 0.05, head.h[1] - 0.10, y)
    side = 0.0070 * k * np.sin(w + 1.2 + a)
    r = np.array([np.sin(a), 0 * a, np.cos(a)]).T
    t = np.array([np.cos(a), 0 * a, -np.sin(a)]).T
    p.verts = v + r * np.maximum(out, -0.004)[:, None] + t * side[:, None]
    p.smooth()
    return p.thin(few)


def curly(form, tail, skull, head):
    """Curls to the shoulder: the cloud on the crown, drawn in, and skins of the same coils hanging round the neck."""
    top = cloud(form, tail, skull, head, 5, 210, 0.026)
    h = form.joints["Head"]
    th = np.concatenate([np.linspace(-np.pi, np.pi, 37)])
    ys = np.linspace(h[1] + 0.105, h[1] - 0.150, 10)
    layers = []
    for k in range(5):
        f = k / 4
        y, t = np.meshgrid(ys, th, indexing="ij")
        near = head(np.maximum(y, h[1] + 0.02), t)
        fall = ease(h[1] + 0.105, h[1] - 0.03, y)
        lump = 0.006 * np.sin(7 * t + 40 * y) + 0.005 * np.sin(11 * t - 55 * y + 1.0)
        r = np.maximum(near, 0.088 * fall) + 0.004 + (0.004 + 0.024 * f) * (0.35 + 0.65 * fall) + 0.016 * fall + lump * fall
        # it frames the face: nothing hangs before the cheeks
        open_ = 1.02 + 0.30 * ease(h[1] + 0.10, h[1] + 0.03, y) - 0.12 * ease(h[1] - 0.02, h[1] - 0.12, y)
        d = (np.abs(t) - open_) * 0.10
        ear = 0.012 * np.exp(-((np.abs(t) - 1.62) / 0.3) ** 2 - ((y - h[1] - 0.045) / 0.035) ** 2)
        g = np.stack([(r + ear) * np.sin(t), y, head.c + (r + ear) * np.cos(t)], -1)
        uv = np.stack([t * 4 / (2 * np.pi), y * 5.6], -1)
        w = extras.one(form, "Head", t.size)
        low = (0.45 * ease(h[1] - 0.05, h[1] - 0.15, y)).reshape(-1)
        w[:, form.ix["Head"]] -= low
        w[:, form.ix["Neck"]] += low
        ends = ease(h[1] - 0.150, h[1] - 0.105, y)
        thick = np.clip((1.9 if k == 0 else 1.05 - 0.42 * f) * (0.45 + 0.55 * ends) * (0.6 + 0.4 * ease(0.0, 0.03, d)), 0.05, 2)
        p = extras.grid(g, uv, w, thick, np.full(t.shape, 0.36 + 0.64 * f))
        arr, tris = cuts.clip({"v": p.verts, "u": p.uvs, "w": p.weights, "l": p.along, "s": p.dist}, p.tris, d.reshape(-1))
        q = Piece(arr["v"], tris, arr["u"], arr["w"], arr["l"], arr["s"])
        out = q.verts - [0, 0, head.c]
        if (q.normals * out * [1, 0, 1]).sum() < 0:
            q.tris = q.tris[:, ::-1]
            q.smooth()
        layers.append(q)
    return sew(top, *layers)


def curls(n=1024):
    """-> rgba: small coils of hair, repeating both ways; alpha is how far out a coil reaches."""
    rng = np.random.default_rng(21)
    k = np.hypot(np.fft.fftfreq(n)[:, None] * n, np.fft.fftfreq(n)[None] * n)

    def ridge(wave, wide):
        x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) * np.exp(-((k - wave) / wide) ** 2)).real
        return np.exp(-(x / x.std() / 0.38) ** 2)
    x = np.maximum(ridge(62, 14), 0.9 * ridge(84, 18)) + 0.35 * gear.noise(n, 26, 22)
    order = np.argsort(np.argsort(x.ravel())).reshape(n, n) / (n * n)
    tone = np.clip(0.42 + 0.30 * order + 0.05 * gear.noise(n, 60, 23), 0.1, 1)
    return np.dstack([tone, tone, tone, 0.15 + 0.85 * order])
