"""Long loose hair with a side part, down to the waist (tools/build_women.py): wide springy curls ("Curls"), looser ones
("Curlsoft") and long soft waves ("Waves"). A closed cap of strands runs from the parting over the skull and hangs down
dark behind the neck; over it lie some two hundred and fifty narrow cards in layers, each the picture of a few clumps of
single strands with broken tips, and thin stray ones at the outline. Every card follows a strand: from the parting, past
the ear and down before or behind the shoulder. All of it is one surface of one sheet (Hair_w_tress), one draw."""
import cuts
import extras
import numpy as np
from cuts import sew
from scipy.spatial import cKDTree
from tailor import ease

# part: metres to her left; foot: where it ends; swell: how far it stands off the head, `crown`: how much of that above
# the brow; cards: the columns of the sheet its cards are cut from; layers: for either side (how many cards, how wide,
# how far out, where on the way to the ear they begin, how much shorter, how far they turn from side to side)
KINDS = {
    "Curls": {"part": 0.026, "foot": 1.235, "swell": 0.046, "crown": 0.60, "sway": 0.005, "beat": 0.21, "steps": 9, "cards": (1, 2), "seed": 5,
              "layers": [(36, 0.080, 0.004, (0.00, 0.80), (0.0, 0.06), 0.25), (40, 0.074, 0.024, (0.00, 0.75), (0.0, 0.14), 0.5), (36, 0.066, 0.046, (0.10, 0.90), (0.0, 0.26), 0.8), (14, 0.060, 0.062, (0.10, 0.90), (0.02, 0.30), 0.9)]},
    "Curlsoft": {"part": -0.022, "foot": 1.245, "swell": 0.036, "crown": 0.55, "sway": 0.005, "beat": 0.24, "steps": 9, "cards": (3, 4), "seed": 7,
                 "layers": [(36, 0.080, 0.004, (0.00, 0.80), (0.0, 0.06), 0.25), (38, 0.074, 0.018, (0.00, 0.75), (0.0, 0.13), 0.4), (32, 0.064, 0.034, (0.10, 0.90), (0.0, 0.24), 0.7), (12, 0.060, 0.046, (0.10, 0.90), (0.02, 0.28), 0.9)]},
    "Waves": {"part": -0.028, "foot": 1.250, "swell": 0.028, "crown": 0.50, "sway": 0.005, "beat": 0.30, "steps": 9, "cards": (5, 6), "seed": 9,
              "layers": [(36, 0.082, 0.003, (0.00, 0.80), (0.0, 0.05), 0.2), (34, 0.076, 0.012, (0.00, 0.70), (0.0, 0.11), 0.3), (28, 0.066, 0.023, (0.05, 0.85), (0.0, 0.20), 0.5), (12, 0.060, 0.032, (0.10, 0.90), (0.02, 0.26), 0.8)]},
}
STRAY, COLUMNS = 7, 8
FRONT = 0.25  # this share of either side falls before the shoulder
BLOCKS, ACROSS, OVER, DOWN = 4, 4, 13, 10  # the sheet of either side: BLOCKS times ACROSS strands, OVER points on the head, DOWN below
AT = np.r_[0:14, np.linspace(15, 47, 10).round().astype(int)]


class Flow:
    """Where a strand lies: `a` 0..1 from the brow round to the nape on side `s`, `f` 0..1 from the root to its end."""

    def __init__(self, form, head, part, swell, foot, crown):
        self.form, self.head, self.h = form, head, form.joints["Head"]
        self.mid = self.h + np.array([0.0, 0.075, 0.022])
        v = form.v[form.w[:, form.ix["Head"]] > 0.9]
        v = v[v[:, 1] > self.h[1] + 0.015]
        d = v - self.mid
        self.far = np.linalg.norm(d, axis=1)
        self.tree = cKDTree(d / self.far[:, None])
        self.part, self.swell, self.foot, self.crown = part, swell, foot, crown

    def on_skull(self, d):
        return self.far[self.tree.query(d, k=10)[1]].mean(-1)

    def strand(self, s, a, foot=None, out=0.0, front=None):
        """-> 14 points over the head and 34 below it, the way along them, the way to the ear."""
        h, form, foot = self.h, self.form, self.foot if foot is None else foot
        front = a < FRONT if front is None else front
        k = np.clip(a / 0.55, 0, 1)
        brow, crown = np.array([self.part, 0.040, 0.092]), np.array([self.part * 0.55, 0.095, -0.040])
        d0 = brow * (1 - k) + crown * k + np.array([0.0, 0.030 * np.sin(np.pi * k), 0.0]) + np.array([s * 0.0015, 0, 0])
        d0 = d0 / np.linalg.norm(d0)
        th = s * (1.05 + (np.pi - 1.05) * a ** 0.85)
        low = h[1] + 0.032
        end = np.array([np.sin(th) * 0.095, low - self.mid[1], np.cos(th) * 0.095 + self.head.c - self.mid[2]])
        d1 = end / np.linalg.norm(end)
        t = np.linspace(0, 1, 14)[:, None]
        w = np.arccos(np.clip(d0 @ d1, -1, 1))
        d = (np.sin((1 - t) * w) * d0 + np.sin(t * w) * d1) / np.sin(w)
        d = d + np.array([0, 0.13 * (1 - a), 0.0]) * np.sin(np.pi * t)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        t = t[:, 0]
        close = 0.45 + 0.55 * ease(0.0, 0.16, a)  # the first strands lie over the temple and the top of the ear
        stand = 0.0050 + (self.swell * close + out) * (self.crown * ease(0.0, 0.20, t) + (1 - self.crown) * ease(0.20, 0.85, t))
        over = self.mid + d * (self.on_skull(d) + stand)[:, None]
        # from the ear down it hangs, before the shoulder or behind it
        y = np.linspace(over[-1, 1], foot, 35)[1:]
        axis = lambda q: np.interp(q, [1.56, h[1] + 0.02], [form.middle(1.545), self.head.c])
        away = over[-1] - [0, 0, axis(over[-1, 1])]
        th0, r0 = np.arctan2(away[0], away[2]), np.hypot(away[0], away[2])
        to = s * (0.40 + 0.56 * a / FRONT) if front else s * (2.22 + (np.pi - 2.22) * (a - FRONT) / (1 - FRONT))
        by = s * max(abs(th0), 1.30) if front else th0  # behind the lobe, so that an earring is seen, and forward again
        turn = th0 + (by - th0) * ease(h[1] + 0.030, h[1] - 0.012, y) + (to - by) * ease(h[1] - 0.02, 1.575, y)
        body = np.maximum(form.look(form.cloth, y, turn) + 0.024, 0.098)
        body = np.where(y > 1.60, np.minimum(body, 0.118), body) + out * 0.8
        r = np.empty(len(y))
        last = r0
        for i in range(len(y)):  # it falls plumb and comes in again only slowly
            last = r[i] = max(body[i], last - 0.10 * (y[0] - y[1]))
        for _ in range(5):
            r[1:-1] = np.maximum((r[:-2] + 2 * r[1:-1] + r[2:]) / 4, body[1:-1])
        z = np.where(y < 1.56, form.middle(y), axis(y))
        path = np.concatenate([over, np.stack([r * np.sin(turn), y, z + r * np.cos(turn)], 1)])
        for _ in range(3):
            path[12:-1] = (path[11:-2] + 2 * path[12:-1] + path[13:]) / 4
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
        return path, run, run[13]

    def held(self, p):
        """By the head down to the jaw; what lies on breast and back goes with those."""
        up = ease(1.56, self.h[1] - 0.015, p[:, 1])[:, None]
        return self.form.nearest(p, True, 24) * (1 - up) + extras.one(self.form, "Head", len(p)) * up


def tresses(form, head, kind):
    spec = KINDS[kind]
    flow, rng = Flow(form, head, spec["part"], spec["swell"], spec["foot"], spec["crown"]), np.random.default_rng(spec["seed"])
    parts, body = [], []
    h = form.joints["Head"]
    centre = lambda p: np.stack([p[..., 0] * 0, np.minimum(p[..., 1], h[1] + 0.05), np.interp(p[..., 1], [1.56, h[1]], [form.middle(1.545), head.c])], -1)

    def outward(p):
        o = p - centre(p)
        return o / np.maximum(np.linalg.norm(o, axis=-1, keepdims=True), 1e-6)

    def lock(c, way, half, at, u0, u1, thick, shade):
        """A strip along `c`, `half` wide to `way` on either side, lit as the round lock it is the picture of."""
        m, out = len(c), outward(c)
        rim = np.stack([c - way * half[:, None], c + way * half[:, None]])
        uv = np.stack([np.tile([[u0], [u1]], (1, m)), np.tile(at, (2, 1))], -1)
        strip = extras.grid(rim, uv, flow.held(rim.reshape(-1, 3)), np.tile(thick, (2, 1)), np.tile(shade, (2, 1)))
        if (strip.normals * np.tile(out, (2, 1))).sum() < 0:
            strip.tris = strip.tris[:, ::-1]
        lit = np.concatenate([out - way * 0.55, out + way * 0.55])
        strip.normals = lit / np.linalg.norm(lit, axis=1, keepdims=True)
        parts.append(strip)

    for s in (1, -1):
        for b in range(BLOCKS):
            cols = np.linspace(b / BLOCKS, (b + 1) / BLOCKS, ACROSS + 1)
            lines, runs = [], []
            for a in cols:
                foot = spec["foot"] + 0.040 + 0.016 * np.sin(a * 23 + s) + 0.030 * (b == 0)
                p, q, ear = flow.strand(s, a, foot, front=b == 0)
                swing = ease(ear * 0.7, ear * 1.6, q)
                p = p + outward(p) * [1, 0, 1] * (0.0045 * swing * (1 + np.sin(2 * np.pi * q / 0.17 + 3.0 * a + s)))[:, None]
                lines.append(p[AT])
                runs.append(q[AT])
            g, run = np.stack(lines), np.stack(runs)
            n = g.shape[1]
            f = run / run[:, -1:]
            # the hair at the very edge of the brow is thin; everywhere else the sheet is closed
            thick = np.interp(f, [0, 0.03, 0.70, 0.90, 1.0], [1.1, 2.2, 2.0, 1.1, 0.40]) * np.where(cols[:, None] < 0.01, 0.42, 1.0)
            tone = np.interp(f, [0, 0.10, 0.40, 1], [0.66, 0.92, 0.62, 0.60]) * (1 + 0.06 * np.sin(cols * 41 + 2 * s))[:, None]
            uv = np.stack([np.broadcast_to(np.linspace(0.002, 0.123, ACROSS + 1)[:, None], run.shape), run * 1.6 + 0.37 * b], -1)
            piece = extras.grid(g, uv, flow.held(g.reshape(-1, 3)), thick, tone)
            if (piece.normals * outward(piece.verts)).sum() < 0:
                piece.tris = piece.tris[:, ::-1]
                piece.smooth()
            body.append(piece)
        for layer, (count, wide, out, begin, less, turned) in enumerate(spec["layers"]):
            for k in range(count):
                a = np.clip(((k + 0.1 + 0.8 * rng.random()) / count) ** 1.1, 0.004, 0.99)
                foot = spec["foot"] + rng.uniform(*less) + 0.03 * (a < FRONT) - 0.012 * rng.random()
                p, q, ear = flow.strand(s, a, foot, out * rng.uniform(0.6, 1.25))
                start = ear * rng.uniform(*begin)
                m = spec["steps"]
                at = start + (q[-1] - start) * np.linspace(0, 1, m) ** (0.92 if start > ear * 0.4 else 0.80)
                c = np.stack([np.interp(at, q, p[:, j]) for j in range(3)], 1)
                e = (at - start) / (q[-1] - start)
                o = outward(c)
                tan = np.gradient(c, axis=0)
                tan /= np.linalg.norm(tan, axis=1, keepdims=True)
                side = np.cross(tan, o)
                side /= np.linalg.norm(side, axis=1, keepdims=True)
                o2 = np.cross(side, tan)
                ph = 2 * np.pi * at / spec["beat"] + rng.uniform(0, 6.3)
                big = spec["sway"] * rng.uniform(0.6, 1.3) * ease(0.0, 0.35, e)
                sunk = (out + 0.012) * (1 - ease(0.0, 0.20, e)) * (start > ear * 0.05)  # it comes out of the hair below it
                c = c + side * (big * np.sin(ph))[:, None] + o2 * (big * 0.5 * np.cos(ph) - sunk)[:, None]
                stray = layer == len(spec["layers"]) - 1
                half = wide * rng.uniform(0.70, 1.20) / 2 * np.interp(e, [0, 0.25, 0.8, 1], [0.55, 1, 1.0, 0.75]) * ease(-0.10, 0.12, at / ear)
                thick = np.interp(e, [0, 0.06, 0.80, 1], [0.8, 1.15, 1.1, 0.9])
                shade = rng.uniform(0.84, 1.18) * (0.84 + 0.07 * layer) * np.ones(m)
                lean = turned * np.sin(ph * 0.5 + rng.uniform(0, 6.3)) * ease(0.1, 0.5, e)
                way = side * np.cos(lean)[:, None] + o2 * np.sin(lean)[:, None]
                u = STRAY if stray else spec["cards"][rng.integers(len(spec["cards"]))]
                u0, u1 = (u + 0.01) / COLUMNS, (u + 0.99) / COLUMNS
                if rng.random() < 0.5:
                    u0, u1 = u1, u0
                lock(c, way, half, 0.004 + 0.992 * e, u0, u1, thick, shade)
    whole = sew(*body)
    whole.place = np.unique(np.round(whole.verts / 1e-5).astype(int), axis=0, return_inverse=True)[1].reshape(-1)
    whole.smooth()
    return sew(whole, *parts)


def sheet(n=1024, w=256):
    """-> rgba, eight columns: strands lying close that repeat (the cap), two of springy curls, two of loose ones, two of
    waves, stray hairs. Down the picture is from the root to the tip."""
    rng = np.random.default_rng(33)
    v = (np.arange(n) + 0.5) / n

    def noise(across, along):
        ky, kx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(w) * w, indexing="ij")
        x = np.real(np.fft.ifft2(np.fft.fft2(rng.normal(0, 1, (n, w))) * np.exp(-(kx / across) ** 2 - (ky / along) ** 2)))
        return (x - x.mean()) / x.std()

    def drawn(clumps, strands, waves, big, loose, thin=1.0, broken=0.35):
        """Every strand for itself, drawn at twice the width, the nearer over the farther."""
        wide = 2 * w
        lum, alpha, near = np.zeros((n, wide)), np.zeros((n, wide)), np.full((n, wide), -9.0)
        for c in range(clumps):
            x0 = wide * (0.5 + (c + 0.5 - clumps / 2) / clumps * 0.62) + rng.normal(0, 8)
            f, ph, far = waves * rng.uniform(0.85, 1.15), rng.uniform(0, 6.28), rng.uniform(-0.3, 0.3)
            drift = 26 * np.sin(2 * np.pi * (0.7 * v + rng.random())) * v
            for _k in range(strands):
                own, lag = rng.normal(0, 1), rng.normal(0, 0.22) * loose
                a = big * wide * rng.uniform(0.8, 1.2) * (0.25 + 0.75 * ease(0.02, 0.30, v)) * (1 - 0.25 * v)
                turn = 2 * np.pi * f * v ** 0.92 + ph + lag + 0.5 * np.sin(2 * np.pi * (1.3 * v + rng.random())) * 0.35 * loose
                x = x0 + drift + a * np.sin(turn) + own * wide * 0.045 * loose * (1.25 - 0.75 * v + 0.25 * np.sin(turn * 0.5 + own))
                z = np.cos(turn) + 0.35 * own + far
                end = 1 - broken * rng.random() ** 2.2
                thick = thin * rng.uniform(1.5, 3.4) * ease(end, end - 0.16, v) * ease(-0.02, 0.03, v - 0.03 * rng.random())
                slope = np.sqrt(1 + (np.gradient(x) ** 2)) / np.sqrt(1 + 0.6 * np.gradient(x) ** 2)
                tone = (0.40 + 0.17 * np.cos(turn) + 0.085 * rng.normal()) * np.interp(v, [0, 0.10, 0.35, 1], [0.60, 0.82, 1.0, 1.08])
                i0 = np.floor(x).astype(int)
                for d in range(-5, 6):
                    i = i0 + d
                    cover = np.clip(thick * slope + 0.5 - np.abs(i + 0.5 - x), 0, 1)
                    ok = (i >= 0) & (i < wide) & (cover > 0.02)
                    r, i, cover = np.nonzero(ok)[0], i[ok], cover[ok]
                    over = (cover > 0.45) & (z[r] > near[r, i])
                    first = alpha[r, i] < 0.05
                    lum[r, i] = np.where(over | first, tone[r] * (1 - 0.18 * np.abs(d) / np.maximum(thick[r], 1)), lum[r, i])
                    near[r, i] = np.where(over, z[r], near[r, i])
                    alpha[r, i] = np.maximum(alpha[r, i], cover)
        a2 = alpha.reshape(n, w, 2)
        l2 = (lum.reshape(n, w, 2) * a2).sum(2) / np.maximum(a2.sum(2), 1e-3)
        a2 = a2.mean(2)
        a2[:, :3] = a2[:, -3:] = 0
        # the colour goes on under the gaps, or every edge would have a dark rim
        full, sums = l2 * a2, a2.copy()
        for s in (2, 6, 20):
            g, k = blur(l2 * a2, s), blur(a2, s)
            full, sums = np.where(sums > 0.3, full, g), np.where(sums > 0.3, sums, k)
        under = full / np.maximum(sums, 1e-3)
        return np.dstack([np.where(a2 > 0.3, l2, under)] * 3 + [np.clip(a2 * 1.15, 0, 1)])
    fine, mid, broad = noise(70, 2.0), noise(24, 1.4), noise(6, 1.1)
    x = 0.8 * fine + mid + 0.5 * broad
    rank = np.argsort(np.argsort(x.ravel())).reshape(x.shape) / x.size
    out = [np.dstack([0.44 + 0.050 * fine + 0.045 * mid + 0.030 * broad] * 3 + [0.34 + 0.66 * rank])]
    out += [drawn(4, 26, 5.2, 0.115, 1.0), drawn(3, 34, 4.6, 0.135, 1.1)]
    out += [drawn(4, 26, 3.4, 0.090, 1.0), drawn(3, 34, 3.9, 0.105, 1.1)]
    out += [drawn(4, 28, 1.9, 0.055, 1.1), drawn(3, 36, 2.3, 0.065, 1.2)]
    out += [drawn(9, 2, 3.3, 0.080, 3.0, 0.55, 0.6)]
    pic = np.concatenate(out, 1)
    pic[..., :3] = np.clip(pic[..., :3], 0.05, 1)
    return np.clip(pic, 0.0, 1)


def blur(a, s):
    from scipy import ndimage
    return ndimage.gaussian_filter(a, s)
