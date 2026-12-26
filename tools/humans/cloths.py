"""Cloth, woven patterns and embroidered borders for the women's dresses (tools/build_women.py), all drawn in code and all
of them tiles: fabric(name) -> albedo, height, roughness; PATTERNS: a mask the second colour is woven by; trims(): one
sheet with a border in every row (red the motif, green its ground, blue how high the thread lies)."""
import numpy as np
from gear import noise

PI2 = 2 * np.pi
N = 512
# metres one tile of the sheet covers
FABRICS = {"Linen": 0.17, "Wool": 0.20, "Velvet": 0.34, "Silk": 0.30, "Suede": 0.30, "Yarn": 0.21, "Fur": 0.24}
TRIMS = ("braid", "stitch", "vine", "lace", "leaf", "gold", "pearl", "key")
TRIM_LONG = 0.32  # metres of border in the width of the sheet


def ease(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(a):
    return (a - a.mean()) / (a.std() + 1e-9)


def fabric(name, n=N):
    y, x = np.mgrid[0:n, 0:n] / n
    soft = unit(noise(n, 5, 11)) * 0.5 + unit(noise(n, 14, 12)) * 0.35
    fine = unit(noise(n, 150, 13))
    slubx, sluby = unit(noise(n, 9, 21)), unit(noise(n, 9, 22))
    if name == "Linen":
        k = 72
        wob = 0.10 * slubx
        warp, weft = np.sin(PI2 * k * x + wob * 3), np.sin(PI2 * k * y + 0.3 * sluby)
        # plain weave: warp over weft and the other way round, square by square
        over = np.sign(np.sin(np.pi * k * x) * np.sin(np.pi * k * y))
        a, b = np.abs(np.sin(np.pi * k * x + wob)), np.abs(np.sin(np.pi * k * y + 0.12 * sluby))
        h = np.where(over > 0, a * (0.75 + 0.25 * b), b * (0.75 + 0.25 * a))
        thread = np.repeat(np.random.default_rng(3).normal(0, 1, (1, k)), n, 0)[:, (x[0] * k).astype(int)] * 0.5
        thread2 = np.random.default_rng(4).normal(0, 1, (k, 1))[(y[:, 0] * k).astype(int)] * 0.5
        lum = 0.70 + 0.16 * (h - 0.7) + 0.030 * (thread + thread2) + 0.012 * soft + 0.012 * fine
        return lum, h + 0.12 * (thread + thread2) + 0.05 * fine, np.full((n, n), 0.86) - 0.05 * h, 1.0
    if name == "Wool":
        k = 64
        s = np.abs(np.sin(np.pi * (x * k + y * k) + 0.45 * slubx * 0.4))
        cut = np.abs(np.sin(np.pi * (y * k * 1.0)))
        h = s * (0.65 + 0.35 * cut)
        lum = 0.66 + 0.050 * (h - 0.6) + 0.030 * soft + 0.030 * fine
        return lum, h * 0.6 + 0.30 * fine * 0.4 + 0.1 * soft * 0.3, np.full((n, n), 0.92), 0.9
    if name == "Velvet":
        nap = unit(noise(n, 220, 31))
        crush = unit(noise(n, 4, 32)) * 0.6 + unit(noise(n, 9, 33)) * 0.4
        lum = 0.60 + 0.016 * crush + 0.030 * nap
        return lum, 0.10 * nap + 0.10 * crush, np.clip(0.74 - 0.03 * crush, 0, 1), 0.7
    if name == "Silk":
        streak = np.random.default_rng(5).normal(0, 1, n)
        streak = np.real(np.fft.ifft(np.fft.fft(streak) * np.exp(-(np.fft.fftfreq(n) * 5) ** 2)))
        streak = unit(streak)[:, None].repeat(n, 1) + 0.5 * slubx
        w = np.sin(PI2 * (x * 128 + y * 32))
        lum = 0.72 + 0.008 * streak + 0.010 * w + 0.010 * soft
        return lum, 0.035 * streak + 0.06 * w + 0.12 * soft, np.clip(0.40 + 0.03 * streak, 0.3, 0.6), 0.5
    if name == "Suede":
        g = unit(noise(n, 60, 41)) * 0.5 + unit(noise(n, 190, 42)) * 0.6
        lum = 0.62 + 0.055 * unit(noise(n, 7, 43)) + 0.035 * g
        return lum, 0.35 * g + 0.2 * soft, np.full((n, n), 0.88), 0.8
    if name == "Yarn":
        k, r = 22, 30
        u, v = (x * k) % 1.0, (y * r)
        side = np.abs(u - 0.5) * 2
        lean = (v + side * 0.62) % 1.0
        strand = np.sin(np.pi * lean) ** 0.6 * np.clip(np.sin(np.pi * side) * 1.35, 0, 1) ** 0.7
        twist = np.sin(PI2 * (lean * 2.0 + side * 3.0))
        lum = 0.42 + 0.30 * strand + 0.03 * twist * strand + 0.025 * soft + 0.02 * fine
        return lum, strand * 1.5 + 0.08 * twist * strand + 0.06 * fine, np.full((n, n), 0.93), 1.6
    # Fur: hairs in tufts, all lying the same way
    rng = np.random.default_rng(8)
    acc = np.zeros((n, n))
    field = unit(noise(n, 3, 51))
    for layer in range(5):
        white = rng.normal(0, 1, (n, n))
        ky, kx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, indexing="ij")
        streaks = np.real(np.fft.ifft2(np.fft.fft2(white) * np.exp(-(kx / 95) ** 2 - (ky / 7) ** 2)))
        acc += unit(streaks) / (1 + layer * 0.3)
    sway = (9 * field).astype(int)
    iy, ix = np.mgrid[0:n, 0:n]
    acc = unit(acc)[iy, (ix + sway) % n]
    tuft = unit(noise(n, 16, 52))
    h = 0.6 * acc + 0.6 * tuft
    lum = np.clip(0.56 + 0.035 * acc + 0.055 * tuft, 0.12, 1)
    return lum, h, np.full((n, n), 0.90), 1.6


# ---- patterns: 0..1, wrapping round in both directions

def spin(x, y, a):
    return x * np.cos(a) - y * np.sin(a), x * np.sin(a) + y * np.cos(a)


def near(x, y, cx, cy):
    """Offsets to a place, over the border of the tile if that is shorter."""
    return (x - cx + 0.5) % 1.0 - 0.5, (y - cy + 0.5) % 1.0 - 0.5


def drop(x, y, long, wide):
    """A leaf from the origin along +y: > 0 inside."""
    t = y / long
    half = wide * np.sin(np.pi * np.clip(t, 0, 1)) ** 0.8 * (1 - 0.35 * np.clip(t, 0, 1))
    return np.where((t > 0) & (t < 1), half - np.abs(x), -np.hypot(x, np.minimum(np.abs(y), np.abs(y - long))))


def ink(d, soft=0.0035):
    return ease(-soft, soft, d)


def flower(x, y, r, petals=5, turn=0.0, hole=0.24):
    q, a = np.hypot(x, y), np.arctan2(y, x) + turn
    edge = r * (0.62 + 0.38 * np.abs(np.cos(a * petals / 2)) ** 0.7)
    vein = 0.012 * r / 0.1 * (np.abs(np.sin(a * petals / 2)) < 0.10)
    return np.maximum(ink(edge - q) * ink(q - r * hole) * (1 - 0.7 * (np.abs(np.cos(a * petals / 2)) < 0.12)), ink(r * hole * 0.62 - q))


def stripe(x, y):
    u = (x * 6) % 1.0
    return np.maximum(ink(0.17 - np.abs(u - 0.5), 0.02), 0.85 * ink(0.030 - np.abs(np.abs(u - 0.5) - 0.27), 0.015))


def check(x, y):
    line = lambda t: 0.55 * ink(0.17 - np.abs(t - 0.5), 0.004) + 0.45 * ink(0.013 - np.abs(np.abs(t - 0.5) - 0.24), 0.004) + 0.35 * ink(0.010 - np.abs(t - 0.02), 0.004)
    twill = 0.5 + 0.5 * np.sin(PI2 * (x + y) * 90)
    u, v = (x * 2) % 1.0, (y * 2) % 1.0
    a, b = line(u), line(v)
    return np.clip(a * (0.55 + 0.45 * twill) + b * (1 - 0.45 * twill), 0, 1) * 0.85


def dots(x, y):
    out = 0
    for cx, cy in ((0.125, 0.125), (0.375, 0.375)):
        u, v = (x * 1 - cx + 0.25) % 0.5 - 0.25, (y - cy + 0.25) % 0.5 - 0.25
        out = np.maximum(out, flower(u, v, 0.050, 4, 0, 0.2))
    return out


def blossom(x, y):
    out = np.zeros_like(x)
    for cx, cy, r, t in ((0.20, 0.22, 0.095, 0.3), (0.70, 0.72, 0.095, 1.1), (0.72, 0.20, 0.060, 0.8), (0.22, 0.70, 0.060, 0.1), (0.46, 0.47, 0.034, 0.0), (0.96, 0.96, 0.034, 0.5)):
        u, v = near(x, y, cx, cy)
        out = np.maximum(out, flower(u, v, r, 5, t))
        for k in range(3):
            a = t + 0.9 + k * PI2 / 3
            p, q = spin(u, v, a)
            out = np.maximum(out, 0.80 * ink(drop(p, q - r * 1.12, r * 0.85, r * 0.24)))
            out = np.maximum(out, 0.0)
    return out


def damask(x, y):
    """Ogee lattice with a palmette in every field, half dropped."""
    out = np.zeros_like(x)
    for cx, cy in ((0.0, 0.0), (0.5, 0.5)):
        u, v = near(x, y, cx, cy)
        m, v = np.abs(u), v + 0.03
        for a, ln, wd in ((0.0, 0.27, 0.050), (0.46, 0.25, 0.042), (0.94, 0.22, 0.038), (1.48, 0.18, 0.033), (2.10, 0.15, 0.029)):
            p, q = spin(m, v, a)
            out = np.maximum(out, ink(drop(p, q - 0.036, ln, wd)) * (1 - 0.9 * ink(0.0045 - np.abs(p), 0.002) * (q > 0.08)))
        out = np.maximum(out, ink(0.026 - np.hypot(u, v)))
        for a, ln, wd in ((0.55, 0.15, 0.026), (0.0, 0.11, 0.018)):
            p, q = spin(m, -(v + 0.07), a)
            out = np.maximum(out, ink(drop(p, q, ln, wd)))
    for c in (0.25 + 0.25 * np.cos(PI2 * y), 0.75 - 0.25 * np.cos(PI2 * y)):
        d = np.abs((x - c - 0.25 + 0.5) % 1.0 - 0.5) / np.sqrt(1 + (0.25 * PI2 * np.sin(PI2 * y)) ** 2)
        band = np.where(np.sin(PI2 * 22 * y) > -0.3, 0.012, 0.006)
        out = np.maximum(out, 0.9 * ink(band - d))
        out = np.maximum(out, 0.7 * ink(0.0025 - np.abs(d - 0.021)))
    return out


def diaper(x, y):
    a, b = (x + y) * 4, (x - y) * 4
    d = np.minimum(np.abs((a + 0.5) % 1.0 - 0.5), np.abs((b + 0.5) % 1.0 - 0.5))
    out = 0.9 * ink(0.045 - d, 0.02)
    u, v = (a + 0.0) % 1.0 - 0.5, (b + 0.0) % 1.0 - 0.5
    return np.maximum(out, flower(u, v, 0.20, 4, np.pi / 4, 0.26))


def star(x, y):
    out = np.zeros_like(x)
    rng = np.random.default_rng(12)
    spots = [(0.2, 0.2, 0.085), (0.7, 0.68, 0.085), (0.68, 0.18, 0.05), (0.22, 0.66, 0.05)] + [(rng.random(), rng.random(), 0.010) for _ in range(34)]
    for cx, cy, r in spots:
        u, v = near(x, y, cx, cy)
        q, a = np.hypot(u, v), np.arctan2(v, u)
        ray = r * (0.24 + 0.76 * np.abs(np.cos(a * 4)) ** 6 * (1.0 if r < 0.04 else (0.62 + 0.38 * (np.abs(np.cos(a * 2)) ** 8))))
        out = np.maximum(out, ink(ray - q, 0.003))
    return out


PATTERNS = {"blossom": blossom, "stripe": stripe, "check": check, "dots": dots, "damask": damask, "diaper": diaper, "star": star}


def pattern(name, n=N):
    s = 2
    y, x = (np.mgrid[0:n * s, 0:n * s] + 0.5) / (n * s)
    a = np.clip(PATTERNS[name](x, y), 0, 1)
    return a.reshape(n, s, n, s).mean((1, 3))


# ---- borders

def trims(w=1024, h=64, s=3):
    """(8 h, w, 3)."""
    out = []
    v, u = (np.mgrid[0:h * s, 0:w * s] + 0.5) / (h * s)
    v = 1 - v  # 0 at the hem
    long = w / h
    lines = lambda *ys: np.max([ink(t - np.abs(v - y), 0.012) for y, t in ys], 0)
    beat = lambda k: (u * k / long) % 1.0
    for name in TRIMS:
        ground = ink(np.minimum(v - 0.03, 0.97 - v), 0.012)
        lift = None
        if name == "braid":
            m, lift = np.zeros_like(u), np.zeros_like(u)
            for k in range(3):
                ph = PI2 * (u * 16 / long + k / 3)
                c = 0.5 + 0.23 * np.sin(ph)
                up = np.cos(ph) * (1 if k != 9 else 1)
                d = 0.095 - np.abs(v - c)
                here = ink(d, 0.012) * (0.55 + 0.45 * up)
                top = here > lift
                m = np.where(top, ink(d, 0.012), m)
                lift = np.maximum(lift, here)
            m = np.maximum(m * (0.55 + 0.45 * lift), lines((0.10, 0.035), (0.90, 0.035)))
        elif name == "stitch":
            a = beat(40)
            cross = np.minimum(np.abs((a - 0.5) * 0.4 - (v - 0.52)), np.abs((a - 0.5) * 0.4 + (v - 0.52)))
            m = ink(0.035 - cross, 0.012) * (np.abs(v - 0.52) < 0.17)
            dash = (beat(32) < 0.62)
            m = np.maximum(m, dash * lines((0.17, 0.035), (0.86, 0.035)))
            ground = ground * 0.0
        elif name == "vine":
            ph = PI2 * u * 8 / long
            c = 0.5 + 0.17 * np.sin(ph)
            m = ink(0.030 - np.abs(v - c) / np.sqrt(1 + (0.17 * PI2 * 8 / long * np.cos(ph)) ** 2), 0.012)
            for k in range(2):
                t = ((u * 8 / long + 0.25 + 0.5 * k) % 1.0 - 0.5) * long / 8
                side = 1 if k else -1
                for a, ln in ((0.75, 0.40), (-0.75, 0.40), (0.0, 0.34)):
                    p, q = spin(t, (v - (0.5 - 0.17 * side)) * side, a)
                    m = np.maximum(m, ink(drop(p, q - 0.02, ln, 0.085), 0.012))
            m = np.maximum(m, lines((0.045, 0.022), (0.955, 0.022)))
        elif name == "lace":
            a = beat(22) - 0.5
            arc = np.hypot(a * long / 22, v - 0.36)
            r = long / 22 * 0.5
            shell = ink(r - arc, 0.012) * (v < 0.40) + (v >= 0.38)
            holes = ink(0.050 - np.hypot(((a * 3 + 0.5) % 1.0 - 0.5) * long / 66, v - 0.52), 0.012)
            holes = np.maximum(holes, ink(0.09 - np.hypot(a * long / 22, v - 0.30), 0.012))
            holes = np.maximum(holes, ink(0.035 - np.hypot((((a + 0.5) * 2) % 1.0 - 0.5) * long / 44, v - 0.72), 0.012))
            m = np.clip(shell, 0, 1) * (1 - 0.85 * holes)
            ground = ground * 0
        elif name == "leaf":
            m = np.zeros_like(u)
            t = ((u * 16 / long) % 1.0 - 0.5) * long / 16
            for a in (0.62, -0.62):
                p, q = spin(t, v - 0.16, a)
                m = np.maximum(m, ink(drop(p, q, 0.62, 0.105), 0.012) * (1 - 0.8 * ink(0.016 - np.abs(p), 0.008)))
            t2 = ((u * 16 / long + 0.5) % 1.0 - 0.5) * long / 16
            m = np.maximum(m, ink(0.060 - np.hypot(t2, v - 0.72), 0.012))
            m = np.maximum(m, lines((0.10, 0.030), (0.94, 0.022)))
        elif name == "gold":
            t = ((u * 8 / long) % 1.0 - 0.5) * long / 8
            m = np.zeros_like(u)
            q = np.hypot(t, v - 0.5)
            m = np.maximum(m, flower(t * 0.5, (v - 0.5) * 0.5, 0.115, 8, 0, 0.26))
            for sx in (1, -1):
                for sy in (1, -1):
                    c = np.hypot(t * sx - 0.62, (v - 0.5) * sy - 0.10)
                    a = np.arctan2((v - 0.5) * sy - 0.10, t * sx - 0.62)
                    m = np.maximum(m, ink(0.030 - np.abs(c - (0.10 + 0.028 * a)), 0.012))
                    p, r = spin(t * sx - 0.30, (v - 0.5) * sy - 0.02, -1.0)
                    m = np.maximum(m, ink(drop(p, r, 0.26, 0.050), 0.012))
            m = np.maximum(m, lines((0.055, 0.030), (0.135, 0.018), (0.865, 0.018), (0.945, 0.030)))
        elif name == "pearl":
            t = ((u * 28 / long) % 1.0 - 0.5) * long / 28
            q = np.hypot(t, v - 0.5)
            m = ink(0.21 - q, 0.012)
            lift = np.sqrt(np.clip(1 - (q / 0.21) ** 2, 0, 1))
            m = np.maximum(m, lines((0.10, 0.040), (0.90, 0.040)))
            lift = np.maximum(lift, 0.4 * m)
        else:  # key
            a, b = beat(16) * 8, v * 8
            on = lambda x0, x1, y0, y1: (a >= x0) & (a < x1) & (b >= y0) & (b < y1)
            m = (on(0, 8, 1.0, 1.9) | on(0, 0.9, 1, 6.9) | on(0, 5.9, 6.0, 6.9) | on(5, 5.9, 3.2, 6.9) | on(2.5, 5.9, 3.2, 4.1)).astype(float)
            m = np.maximum(m, lines((0.04, 0.02), (0.96, 0.02)))
        m = np.clip(m, 0, 1)
        lift = m if lift is None else lift
        thread = 0.80 + 0.20 * np.sin(PI2 * (u * 90 / long * 2 + v * 9))
        row = np.stack([m, ground, np.clip(lift * thread, 0, 1)], -1)
        out.append(row.reshape(h, s, w, s, 3).mean((1, 3)))
    return np.concatenate(out)


def show(path):
    """All of it on one picture, to look at."""
    import paint
    tiles = []
    for n in FABRICS:
        lum, h, r, deep = fabric(n)
        tiles.append(np.repeat(np.clip(lum, 0, 1)[..., None], 3, 2))
    for n in PATTERNS:
        tiles.append(np.repeat(pattern(n)[..., None], 3, 2))
    rows = [np.concatenate(tiles[:7], 1), np.concatenate(tiles[7:], 1)]
    t = trims()
    t = np.concatenate([t, np.zeros((512, rows[0].shape[1] - 1024, 3))], 1)
    paint.img(np.concatenate(rows + [t])).save(path)
