"""The sixteen sheets every suit of tools/build_armour.py is made of, drawn here: grey, so that a piece's own colour
decides. Two pictures of 4 x 4 tiles come out, read by Godot as texture arrays: colour + glow, and normal x, normal y,
roughness, metal. Every tile repeats."""
import numpy as np
from scipy.ndimage import gaussian_filter

from gear import noise

N = 512


def yx(n=N):
    return np.mgrid[0:n, 0:n] / n


def soft(a, r):
    return gaussian_filter(a, r, mode="wrap")


def st(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def scratches(count, seed, long=(14, 100)):
    rng, s = np.random.default_rng(seed), np.zeros((N, N))
    for _ in range(count):
        x, y, a, ln = rng.random() * N, rng.random() * N, rng.normal(0.6, 0.7), rng.integers(*long)
        q = np.arange(ln)
        s[(y + np.sin(a) * q).astype(int) % N, (x + np.cos(a) * q + 0.0006 * q ** 2).astype(int) % N] = 0.3 + 0.7 * rng.random()
    return s


def out(tone, height, rough, metal, deep, glow=None, tint=None):
    dx, dy = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * deep, (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * deep
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    n = n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5
    col = np.clip(tone, 0, 1)[..., None] * (np.ones(3) if tint is None else tint)
    f = lambda a: np.broadcast_to(np.asarray(a, float), (N, N))[..., None]
    return np.concatenate([np.clip(col, 0, 1), f(0.0 if glow is None else glow)], -1), np.clip(np.concatenate([n[..., :2], f(rough), f(metal)], -1), 0, 1)


def steel():
    b, m, fine, d = noise(N, 4, 11), noise(N, 14, 12), noise(N, 120, 13), noise(N, 8, 14)
    s = scratches(190, 6)
    stain = np.clip(noise(N, 7, 15) * 0.7 + m * 0.4 - 0.55, 0, 1)
    dings = np.clip(noise(N, 20, 16) - 1.75, 0, 1)
    return out(0.80 + 0.03 * b + 0.025 * m + 0.02 * fine + 0.12 * s - 0.07 * stain, d * 0.11 - s * 0.45 + fine * 0.05 - dings * 0.9, 0.36 + 0.03 * m + 0.08 * stain + 0.10 * s + 0.02 * b, 1 - 0.10 * stain, 1.0)


def vines(u, v, wide):
    """Scrolls that turn into each other, repeating."""
    k = 2 * np.pi
    f = np.sin(k * 2 * u + 1.7 * np.sin(k * 2 * v)) + np.sin(k * 2 * v - 1.7 * np.sin(k * 2 * u))
    g = np.sin(k * 4 * u - 1.3 * np.sin(k * 2 * v + 1)) * np.sin(k * 4 * v + 1.3 * np.sin(k * 2 * u))
    return np.maximum(np.exp(-(f / wide) ** 2), 0.8 * np.exp(-((g - 0.42) / (wide * 0.7)) ** 2))


def engraved():
    v, u = yx()
    line = np.clip(vines(u, v, 0.15) * 1.3, 0, 1)
    dots = np.exp(-(((u * 36) % 1 - 0.5) ** 2 + ((v * 36) % 1 - 0.5) ** 2) / 0.05) * (1 - st(0.02, 0.35, line))
    s = scratches(90, 16)
    dark = np.clip(line * 0.8 + 0.25 * dots, 0, 1)
    return out(0.82 - 0.52 * dark + 0.03 * noise(N, 14, 17) + 0.08 * s, -soft(line, 1.2) * 2.4 - dots * 0.6 + 0.4 * noise(N, 9, 18), 0.30 + 0.35 * dark + 0.05 * s, 1 - 0.35 * dark, 1.3)


def iron():
    b, m, fine = noise(N, 5, 21), noise(N, 20, 22), noise(N, 90, 23)
    pits = np.clip(noise(N, 42, 24) - 0.9, 0, 1.2)
    scale = np.clip(b * 0.6 + m * 0.6 - 0.35, 0, 1)
    s = scratches(120, 25)
    return out(0.66 + 0.06 * b + 0.07 * m + 0.05 * fine - 0.30 * pits - 0.08 * scale + 0.28 * s, m * 0.30 + fine * 0.12 - pits * 1.3 - scale * 0.2 - s * 0.3, 0.50 + 0.08 * m + 0.1 * scale - 0.14 * s, 0.92 - 0.22 * scale, 1.0)


def rope():
    """A rolled rim cut like a rope; across is 0..1."""
    v, u = yx()
    w = (u * 5 + v * 1.6) % 1
    strand = np.sin(w * np.pi) ** 0.6
    return out(0.44 + 0.42 * strand + 0.03 * noise(N, 20, 31), soft(strand, 1.5) * 6.0, 0.34 + 0.35 * (1 - strand), 1 - 0.3 * (1 - strand), 1.2)


def mail():
    """Rings, four in one."""
    v, u = yx()
    n = 8
    h, t = np.zeros((N, N)), np.zeros((N, N))
    for k, (ox, oy) in enumerate(((0, 0), (0.5, 0.5))):
        x, y = (u * n + ox) % 1 - 0.5, (v * n + oy) % 1 - 0.5
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                r = np.hypot((x - dx) * 1.0, (y - dy) * 1.12)
                wire = np.sqrt(np.clip(1 - ((r - 0.44) / 0.115) ** 2, 0, 1))
                lean = wire * (1 + (0.55 if k else -0.55) * (x - dx)) * (r < 0.56)
                h = np.maximum(h, lean)
                t = np.maximum(t, wire * (r < 0.56))
    gap = 1 - st(0.0, 0.5, t)
    return out(0.10 + 0.74 * t ** 0.7 + 0.04 * noise(N, 30, 41) * t - 0.06 * np.clip(noise(N, 5, 42), 0, 2) * t, soft(h, 0.8) * 7.0, 0.36 + 0.5 * gap + 0.08 * noise(N, 6, 43), (1 - gap) * 0.95, 1.3)


def quilt():
    """Diamonds stitched into padded cloth."""
    v, u = yx()
    a, b = (u * 3 + v * 3) % 1, (u * 3 - v * 3) % 1
    seam = np.minimum(np.minimum(a, 1 - a), np.minimum(b, 1 - b))
    puff = 1 - np.exp(-(seam / 0.17) ** 1.5)
    th = np.sin(2 * np.pi * u * 128) * np.sin(2 * np.pi * v * 128)
    stitch = np.exp(-(seam / 0.018) ** 2) * (np.sin(2 * np.pi * (u + v * 0.0) * 48) > -0.2)
    wear = noise(N, 6, 51)
    return out(0.64 + 0.16 * puff + 0.05 * th + 0.07 * wear + 0.05 * noise(N, 60, 52) - 0.14 * stitch, soft(puff, 2) * 13 + th * 0.35 - stitch * 1.6 + noise(N, 10, 53) * 0.7, 0.90 - 0.03 * puff, 0, 1.0)


def hide():
    big, grain, g2 = noise(N, 5, 61), noise(N, 62, 62), noise(N, 28, 63)
    crease = np.exp(-(noise(N, 9, 64) / 0.07) ** 2) + 0.7 * np.exp(-(noise(N, 17, 65) / 0.06) ** 2)
    rub = np.clip(noise(N, 4, 66) - 0.4, 0, 1)
    s = scratches(70, 67)
    return out(0.72 + 0.09 * big + 0.05 * grain - 0.18 * crease + 0.12 * rub + 0.12 * s, grain * 0.5 + g2 * 0.5 - crease * 1.4 - s * 0.7, 0.55 + 0.10 * crease - 0.10 * rub + 0.05 * big, 0, 1.0)


def wool():
    v, u = yx()
    k = 2 * np.pi * 40
    over = np.sin(u * k + v * k) # a twill
    yarn = np.abs(np.sin((u * k + v * k) / 2)) * (0.7 + 0.3 * np.abs(np.sin((u - v) * k)))
    slub = noise(N, 34, 71)
    fuzz = noise(N, 150, 72)
    return out(0.62 + 0.20 * yarn + 0.05 * slub + 0.05 * fuzz + 0.05 * noise(N, 5, 73), yarn * 1.5 + slub * 0.4 + fuzz * 0.3 + 0 * over, 0.93, 0, 1.0)


def scale():
    """Rows of rounded scales, each lying on the next."""
    v, u = yx()
    rows, cols = 6, 6
    h, t = np.zeros((N, N)), np.zeros((N, N))
    rim = np.zeros((N, N))
    for r in range(-1, rows + 2):  # the upper ones last: they lie on top
        r2 = rows - r
        y = v * rows - r2
        x = (u * cols + 0.5 * (r2 % 2)) % 1 - 0.5
        q = np.clip(y / 1.55, 0, 1)
        half = 0.54 * np.sqrt(np.clip(1 - (q ** 2.6), 0, 1))
        inside = (y >= 0) & (y < 1.55) & (np.abs(x) < half)
        edge = np.minimum((half - np.abs(x)) / 0.09, (1.55 - y) / 0.13)
        dome = 0.55 + 0.45 * q - 0.55 * x ** 2 * 2 + 0.05 * np.exp(-(x / 0.05) ** 2)
        h = np.where(inside, dome * np.clip(edge, 0, 1) ** 0.5, h)
        rim = np.where(inside, np.exp(-np.clip(edge, 0, 9) ** 2 / 0.8), rim)
        t = np.where(inside, 0.52 + 0.34 * q + 0.10 * np.exp(-(x / 0.05) ** 2) + 0.05 * np.sin(r2 * 7.1 + np.floor(u * cols + 0.5 * (r2 % 2)) * 3.7), t)
    return out(t + 0.14 * rim - 0.10 * np.clip(noise(N, 7, 81), 0, 2), soft(h, 1.0) * 9.0 + 0.3 * noise(N, 30, 82), 0.36 + 0.14 * noise(N, 8, 83) * 0.5 + 0.2 * (1 - h), 0.88, 1.2)


def strands(seed, along, across, bend=0.02):
    rng = np.random.default_rng(seed)
    v, u = yx()
    x = u + bend * np.sin(2 * np.pi * (v + 0.3)) + 0.5 * bend * np.sin(2 * np.pi * (2 * v + u))
    h = np.zeros((N, N))
    for k in range(1, 5):
        row = soft(rng.standard_normal((N, N)) * np.array([[1.0]]), 0)
        f = gaussian_filter(rng.standard_normal((N, N)), (along / k, across / k ** 0.5), mode="wrap")
        i = (x * N).astype(int) % N
        h += np.take_along_axis(f, i, 1) / f.std() * 0.6 ** k
    return h / h.std()


def fur():
    h = strands(91, 42, 1.6, 0.03)
    big = noise(N, 6, 92)
    return out(0.70 + 0.13 * h + 0.07 * big, h * 1.5 + big, 0.88, 0, 0.9)


def feather():
    """One feather, the quill up the middle; v runs from root to tip."""
    v, u = yx()
    x = (u - 0.5) * 2
    barb = np.sin((v * 46 + np.abs(x) * 11) * 2 * np.pi)
    split = np.clip(noise(N, 12, 101) - 1.1, 0, 1) * np.abs(x)
    quill = np.exp(-(x / 0.045) ** 2)
    return out(0.50 + 0.10 * barb + 0.28 * quill + 0.30 * np.abs(x) ** 2 * (1 - v * 0.2) - 0.35 * split + 0.05 * noise(N, 9, 102), barb * 1.0 + quill * 5 - split * 3, 0.46 + 0.16 * np.abs(x), 0.0, 1.0)


def gilt():
    """Gold with sunbursts and scrolls chased into it."""
    v, u = yx()
    x, y = (u * 2) % 1 - 0.5, (v * 2 + 0.5 * (np.floor(u * 2) % 2)) % 1 - 0.5
    r, a = np.hypot(x, y), np.arctan2(y, x)
    ray = st(0.0, 0.5, np.cos(a * 12)) * st(0.36, 0.30, r) * st(0.10, 0.13, r) + st(0.085, 0.07, r) + np.exp(-((r - 0.40) / 0.016) ** 2)
    line = np.clip(ray + vines(u, v, 0.10) * st(0.42, 0.47, r), 0, 1)
    s = scratches(100, 111)
    worn = np.clip(noise(N, 8, 112) - 0.9, 0, 1)
    return out(0.70 + 0.18 * line + 0.03 * noise(N, 14, 113) + 0.10 * s - 0.35 * worn, soft(line, 1.3) * 4.0 + 0.5 * noise(N, 9, 114) - s * 0.3, 0.42 - 0.16 * line + 0.25 * worn, 1.0 - 0.3 * worn, 1.2)


def damask():
    """Two weaves of one cloth, one of them a pattern of palms."""
    v, u = yx()
    x, y = (u * 2 + 0.5 * (np.floor(v * 2) % 2)) % 1 - 0.5, (v * 2) % 1 - 0.5
    r, a = np.hypot(x * 1.25, y), np.arctan2(y, np.abs(x) * 1.25)
    leaf = st(0.05, -0.05, r - 0.25 - 0.11 * np.cos(a * 5 - 0.6)) - st(0.03, -0.03, r - 0.11 - 0.06 * np.cos(a * 5 - 0.6)) + st(0.02, -0.02, r - 0.05)
    net = np.exp(-((np.abs(x) / 0.5 + np.abs(y) / 0.5 - 1) / 0.05) ** 2)
    pat = np.clip(leaf + net, 0, 1)
    th = np.sin(2 * np.pi * u * 128) * np.sin(2 * np.pi * v * 128)
    rib = np.sin(2 * np.pi * v * 100)
    return out(0.60 + 0.24 * pat + 0.05 * th * (1 - pat) + 0.05 * rib * pat + 0.04 * noise(N, 6, 121), soft(pat, 1.0) * 1.8 + th * 0.5 * (1 - pat) + rib * 0.5 * pat, 0.80 - 0.32 * pat, 0.0, 1.0)


def stitch():
    """A strap: across is v, a seam along each side."""
    v, u = yx()
    grain, big = noise(N, 60, 131), noise(N, 6, 132)
    d = np.minimum(np.abs(v - 0.14), np.abs(v - 0.86))
    s = np.exp(-(d / 0.022) ** 2) * st(-0.3, 0.1, np.sin(2 * np.pi * u * 9))
    groove = np.exp(-(d / 0.05) ** 2)
    rim = st(0.05, 0.0, np.minimum(v, 1 - v))
    crease = np.exp(-(noise(N, 11, 133) / 0.06) ** 2)
    return out(0.66 + 0.05 * grain + 0.08 * big + 0.30 * s - 0.16 * groove * (1 - s) - 0.12 * crease - 0.2 * rim, grain * 0.4 - soft(groove, 2) * 2.0 + soft(s, 1.2) * 4.0 - crease - rim * 4, 0.56 - 0.05 * big + 0.1 * s, 0, 1.0)


def ember():
    """Burnt iron with fire left in its cracks."""
    a, b = noise(N, 6, 141), noise(N, 13, 142)
    crack = np.maximum(np.exp(-(a / 0.045) ** 2), 0.8 * np.exp(-(b / 0.05) ** 2) * st(0.8, 0.0, np.abs(a)))
    halo = soft(crack, 7)
    lit = st(-0.7, 0.9, noise(N, 3, 143))
    glow = np.clip(crack * 1.0 + halo * 0.55, 0, 1) * (0.25 + 0.75 * lit)
    m = noise(N, 24, 144)
    return out(0.55 + 0.10 * m - 0.3 * halo + 0.45 * crack, m * 0.9 - soft(crack, 1.5) * 4.5, 0.62 + 0.10 * m, 0.55 * (1 - crack), 1.0, glow)


def hammered():
    """Flat facets left by a round hammer."""
    rng = np.random.default_rng(151)
    n = 90
    p = rng.random((n, 2))
    v, u = yx()
    best = np.full((N, N), 9.0)
    second = np.full((N, N), 9.0)
    for q in p:
        dx, dy = np.abs(u - q[0]), np.abs(v - q[1])
        d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy))
        second = np.where(d < best, best, np.minimum(second, d))
        best = np.minimum(best, d)
    ridge = np.exp(-((second - best) / 0.012) ** 2)
    s = scratches(110, 152)
    stain = np.clip(noise(N, 6, 153) - 0.7, 0, 1)
    return out(0.78 + 0.07 * ridge + 0.03 * noise(N, 16, 154) + 0.10 * s - 0.12 * stain, best * 27 + soft(ridge, 1.5) * 0.35 - s * 0.4, 0.36 + 0.18 * stain + 0.03 * noise(N, 30, 155), 1 - 0.18 * stain, 1.0)


ORDER = [steel, engraved, iron, rope, mail, quilt, hide, wool, scale, fur, feather, gilt, damask, stitch, ember, hammered]


def sheets():
    """-> two (4N, 4N, 4) pictures in 0..1, tile k at column k % 4, row k // 4."""
    a, b = np.zeros((4 * N, 4 * N, 4)), np.zeros((4 * N, 4 * N, 4))
    for k, draw in enumerate(ORDER):
        i, j = divmod(k, 4)
        x, y = draw()
        a[i * N:(i + 1) * N, j * N:(j + 1) * N], b[i * N:(i + 1) * N, j * N:(j + 1) * N] = x, y
    return a, b
