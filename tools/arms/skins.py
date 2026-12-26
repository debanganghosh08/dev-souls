"""What the arms are made of, for tools/build_arms.py: every skin takes the pixels of its parts (place, distance to
an edge, light) and gives colour, height in metres, roughness and metal. The grain comes from CC0 scans by ambientCG
(tools/fetch_arms.py); where it is worn, rusty, greasy or cut is worked out here."""
import io
import os
import zipfile

import numpy as np
from PIL import Image
from scipy import ndimage

from solid import bump, ease


class Scans:
    def __init__(self, store):
        self.store, self.kept = store, {}

    def map(self, name, kind):
        if (name, kind) not in self.kept:
            with zipfile.ZipFile(os.path.join(self.store, "acg-" + name, name + ".zip")) as z:
                im = Image.open(io.BytesIO(z.read(f"{name}_1K-JPG_{kind}.jpg")))
            self.kept[name, kind] = np.asarray(im.convert("RGB" if kind == "Color" else "L")).astype(np.float32) / 255
        return self.kept[name, kind]

    def __call__(self, name, kind, u, v, tile):
        """The scan at (u, v) metres, `tile` metres to the picture."""
        m = self.map(name, kind)
        at = np.stack([v / tile * m.shape[0], u / tile * m.shape[0]])
        if m.ndim == 2:
            return ndimage.map_coordinates(m, at, order=1, mode="grid-wrap")
        return np.stack([ndimage.map_coordinates(m[..., k], at, order=1, mode="grid-wrap") for k in range(3)], -1)


_cube = np.random.default_rng(11).random((48, 48, 48)).astype(np.float32)


def noise(p, freq, seed=0):
    """Smooth value noise, mean 0, about -1..1."""
    q = np.asarray(p) * freq + np.array([seed * 7.31, seed * 3.17, seed * 5.73])
    f = np.floor(q)
    r = q - f
    return ndimage.map_coordinates(_cube, (f + r * r * (3 - 2 * r)).T, order=1, mode="grid-wrap") * 2 - 1


def fbm(p, freq, seed=0, octaves=4):
    out, k, s = 0, 1.0, 0
    for o in range(octaves):
        out = out + noise(p, freq * 2.03 ** o, seed + o) * k
        s, k = s + k, k * 0.55
    return out / s * 1.7


def _strokes(seed, count, spread, length, lean):
    n, out = 1024, np.zeros((1024, 1024), np.float32)
    rng = np.random.default_rng(seed)
    for _ in range(count):
        x, y, a = rng.random() * n, rng.random() * n, lean + rng.normal() * spread
        ln = int(rng.exponential(length)) + 8
        q = np.arange(ln)
        fade = np.minimum(q, ln - q) / (ln / 2)
        yy, xx = (y + np.sin(a) * q).astype(int) % n, (x + np.cos(a) * q + 0.0004 * q * q * rng.normal()).astype(int) % n
        out[yy, xx] = np.maximum(out[yy, xx], fade ** 0.5 * rng.uniform(0.3, 1.0))
    return ndimage.gaussian_filter(out, 0.55, mode="wrap") * 1.6


_lines = {}


def scratches(a, b, tile, kind, seed=1):
    """Fine lines: `cross` as a whetstone leaves them, `wild` as use does, `long` along the blade."""
    if (kind, seed) not in _lines:
        _lines[kind, seed] = _strokes(seed, *{"cross": (2600, 0.16, 90, 0.15), "wild": (420, 0.9, 150, 0.4), "long": (900, 0.05, 260, np.pi / 2),
                                              "cuts": (34, 0.55, 170, 0.5)}[kind])
    m = _lines[kind, seed]
    return ndimage.map_coordinates(m, np.stack([b / tile * 1024, a / tile * 1024]), order=1, mode="grid-wrap")


class Spot:
    """The pixels of one part."""

    def __init__(self, sheet, k, on, near, light, seed):
        part = sheet.parts[k]
        self.p, self.n = sheet.place[on], sheet.normal[on]
        self.a, self.b = (sheet.ab[on] + part.from_).T
        self.size, self.look, self.seed = getattr(part, "whole", part.size), part.look, seed
        self.sharp, self.soft, self.hollow = (near[n] for n in ("sharp", "soft", "hollow"))
        self.light = light
        self.dark = np.clip(1.0 - light, 0, 1)
        self.grit = self.p + np.array([seed * 0.77, seed * 0.31, seed * 0.13])

    def get(self, key, fallback):
        return self.look.get(key, fallback)


def lay(under, over, k):
    """over upon under where k; each is (colour, height, roughness, metal)."""
    k = np.clip(k, 0, 1)
    return (under[0] * (1 - k[:, None]) + over[0] * k[:, None],) + tuple(u * (1 - k) + o * k for u, o in zip(under[1:], over[1:]))


def rgb(*c):
    return np.array(c, float)


def rusty(scan, s, tint=1.0):
    c = scan("Rust007", "Color", s.a, s.b, 0.21) * 0.42 + scan("Metal025", "Color", s.a, s.b, 0.17) * 0.40
    c = c * rgb(0.80, 0.86, 0.94) * tint
    c = c.mean(1, keepdims=True) * 0.25 + c * 0.75
    h = (scan("Rust007", "Displacement", s.a, s.b, 0.11) - 0.6) * 0.00035 + fbm(s.grit, 900, 5, 2) * 0.00005
    return c, h, 0.80 + 0.14 * fbm(s.grit, 300, 6, 2), np.full(len(s.a), 0.12)


def steel(scan, s):
    """A blade: kept, but not lately. look: tone, rust, ground (how wide the whetted band is), wear, etch."""
    broad, mid, fine = fbm(s.grit, 14, 1), fbm(s.grit, 60, 2), fbm(s.grit, 420, 3, 3)
    pits = 1 - scan("Metal062C", "Color", s.a, s.b, 0.13).mean(1)
    cloud = scan("Metal052C", "Roughness", s.a, s.b, 0.19)
    tone = s.get("tone", 0.60) * 0.98
    v = tone * (0.93 + 0.10 * broad + 0.05 * mid + 0.03 * fine) - 0.22 * np.clip(pits - 0.33, 0, 1) - 0.10 * np.clip(cloud - 0.4, 0, 1)
    rough = 0.36 + 0.30 * np.clip(cloud - 0.32, 0, 1) + 0.10 * broad + 0.05 * mid
    h = -0.00016 * np.clip(pits - 0.33, 0, 1) - 0.00005 * np.clip(mid, 0, 1)
    grind = scratches(s.a, s.b, 0.16, "cross")
    v, rough, h = v + 0.05 * grind, rough + 0.05 * grind, h - 0.000012 * grind
    # the band the stone keeps bright, and the edge itself
    wide = s.get("ground", 0.0)
    if wide > 0:
        k = ease(wide * 1.15, wide * 0.75, s.sharp + 0.0009 * mid) * (s.look["keen"](s) if "keen" in s.look else 1)
        v = v * (1 - k) + k * (tone * 1.48 + 0.10 * grind - 0.10 * np.clip(pits - 0.45, 0, 1))
        rough = rough * (1 - k) + k * (0.30 + 0.08 * grind + 0.05 * mid)
    rub = np.exp(-s.sharp / 0.0011) + 0.6 * np.exp(-s.soft / 0.0010)
    rub = np.clip(rub * (0.75 + 0.6 * mid), 0, 1) * s.get("wear", 1.0)
    v, rough = v + 0.20 * rub, rough - 0.10 * rub
    wild = scratches(s.a, s.b, 0.24, "wild", 2) * (0.5 + 0.5 * broad > 0.35)
    v, rough, h = v + 0.12 * wild, rough - 0.05 * wild, h - 0.00004 * wild
    col = np.clip(v, 0.05, 0.95)[:, None] * rgb(1.0, 0.985, 0.955)
    # heat, oil and old damp: brown-grey film before it is rust
    film = np.clip(0.35 + 0.8 * fbm(s.grit, 22, 7) + 0.5 * fine, 0, 1)
    col = col * (1 - 0.21 * film[:, None] * (1 - rub[:, None]) * rgb(0.75, 0.95, 1.15) * s.get("film", 1.0))
    much = s.get("rust", 0.35)
    where = 0.75 * s.dark + 0.55 * np.exp(-s.hollow / 0.006) + 0.50 * fbm(s.grit, 26, 8) + 0.30 * fine + 0.6 * np.clip(pits - 0.35, 0, 1)
    rust = ease(1.12 - 0.85 * much, 1.42 - 0.75 * much, where - 0.5 * rub)
    out = lay((col, h, rough, np.full(len(v), 0.97)), rusty(scan, s), rust * 0.92)
    stain = ease(0.75 - 0.6 * much, 1.5 - 0.6 * much, where) * 0.34
    out = (out[0] * (1 - stain[:, None] * rgb(0.35, 0.52, 0.66)), out[1], out[2] + 0.12 * stain, out[3] * (1 - 0.15 * stain))
    if "etch" in s.look:
        k = s.look["etch"](s)
        out = (out[0] * (1 - 0.62 * k[:, None]), out[1] - 0.00045 * k, out[2] + 0.2 * k, out[3] * (1 - 0.3 * k))
    return out


def iron(scan, s):
    """Black from the forge: hammer marks, scale, bright only where it is rubbed. look: tone, rust, dents, wear."""
    broad, mid, fine = fbm(s.grit, 16, 21), fbm(s.grit, 75, 22), fbm(s.grit, 420, 23, 3)
    c = scan("Metal046B", "Color", s.a, s.b, 0.16)
    scale = scan("Metal046B", "Displacement", s.a, s.b, 0.12)
    v = c.mean(1) * s.get("tone", 1.0) * 1.45 * (1 + 0.16 * broad + 0.12 * mid + 0.10 * fine) + 0.10 * (scale - 0.5)
    dent = np.abs(noise(s.grit, 62, 24)) ** 0.7 + 0.5 * np.abs(noise(s.grit, 120, 25))
    h = -0.00042 * dent * s.get("dents", 1.0) + 0.00010 * (scale - 0.5) + 0.00003 * fine
    rough = 0.54 + 0.10 * mid + 0.12 * broad - 0.10 * dent * 0.4
    rub = 0.9 * np.exp(-s.sharp / 0.0020) + 0.85 * np.exp(-s.soft / 0.0018)
    rub = np.clip(rub * (0.70 + 0.55 * mid + 0.5 * fine) + 0.20 * ease(0.2, 0.9, broad), 0, 1) * s.get("wear", 1.0)
    wild = scratches(s.a, s.b, 0.20, "wild", 5)
    v = v + 0.30 * rub + 0.10 * wild
    rough = rough - 0.20 * rub - 0.05 * wild
    col = np.clip(v, 0.03, 0.9)[:, None] * rgb(1.0, 0.98, 0.95)
    much = s.get("rust", 0.45)
    where = 0.70 * s.dark + 0.6 * np.exp(-s.hollow / 0.007) + 0.55 * fbm(s.grit, 24, 28) + 0.35 * fine
    rust = ease(1.05 - 0.85 * much, 1.45 - 0.75 * much, where - 0.7 * rub)
    return lay((col, h, rough, np.full(len(v), 0.95)), rusty(scan, s, 0.9), rust * 0.9)


def brass(scan, s):
    out = steel(scan, s)
    grey = out[0].mean(1, keepdims=True) / 0.55
    old = np.clip(0.55 * s.dark + 0.3 * fbm(s.grit, 40, 31) + 0.25, 0, 1)[:, None]
    col = grey * (rgb(0.66, 0.50, 0.25) * (1 - old) + rgb(0.27, 0.22, 0.13) * old)
    return np.clip(col, 0, 1), out[1], out[2] + 0.08, out[3]


def wood(scan, s):
    """A haft. look: scan, tint, tone, grip=(from, to, strength) along y where hands have polished it, cracks."""
    name, tile = s.get("scan", "Wood060"), s.get("tile", 0.22)
    c = scan(name, "Color", s.b, s.a, tile) * rgb(*s.get("tint", (1.0, 1.0, 1.0)))
    grain = scan(name, "Displacement", s.b, s.a, tile)
    broad, mid, fine = fbm(s.grit, 9, 41), fbm(s.grit * [1, 0.2, 1], 90, 42), fbm(s.grit, 500, 43, 2)
    c = c * (1 + 0.16 * broad + 0.10 * mid)[:, None]
    grey = c.mean(1, keepdims=True)
    c = grey + (c - grey) * s.get("colour", 0.58)
    h = (grain - 0.57) * 0.0011 * s.get("grain", 1.0)
    rough = 0.74 - 0.10 * grain + 0.06 * mid
    pale = np.clip(np.exp(-s.sharp / 0.0022) + 0.7 * np.exp(-s.soft / 0.0022), 0, 1) * (0.6 + 0.5 * mid) * s.get("wear", 1.0)
    c = c * (1 + 0.45 * np.clip(pale, 0, 1)[:, None])
    crack = np.exp(-(noise(s.grit * [1, 0.045, 1], 95, 44) / 0.045) ** 2) * ease(0.05, 0.5, fbm(s.grit * [1, 0.3, 1], 12, 45)) * s.get("cracks", 1.0)
    c, h = c * (1 - 0.72 * crack[:, None]), h - 0.0010 * crack
    dirt = np.clip(0.95 * s.dark + 0.35 * np.exp(-s.hollow / 0.008) + 0.22 * broad + 0.12 * fine, 0, 1)
    c = c * (1 - 0.62 * dirt[:, None] * rgb(0.92, 1.0, 1.05))
    if "grip" in s.look:  # sweat and grease, darker and shining
        lo, hi, k = s.look["grip"]
        k = k * ease(lo - 0.05, lo + 0.04, s.p[:, 1]) * ease(hi + 0.05, hi - 0.04, s.p[:, 1]) * (0.8 + 0.3 * mid)
        c, rough, h = c * (1 - 0.40 * k[:, None] * rgb(0.85, 1.0, 1.1)), rough - 0.26 * k, h * (1 - 0.6 * k)
    c = c * s.get("tone", 1.0)
    if "burnt" in s.look:  # charred from this height up
        k = ease(s.look["burnt"] - 0.05, s.look["burnt"] + 0.02, s.p[:, 1] + 0.02 * broad + 0.012 * mid)
        c, rough = c * (1 - 0.88 * k[:, None]), rough + 0.15 * k
    return np.clip(c, 0, 1), h, np.clip(rough, 0.2, 0.98), np.zeros(len(h))


def _hide(scan, s, tint):
    c = scan("Leather033C", "Color", s.a, s.b, 0.085)
    grey = c.mean(1, keepdims=True)
    grey = 0.22 + (grey - 0.22) * 0.55
    c = grey * (0.62 + 0.38 * c / np.maximum(c.mean(1, keepdims=True), 1e-3)) * rgb(*tint)
    return c, (scan("Leather033C", "Displacement", s.a, s.b, 0.045) - 0.6) * 0.00022


def leather(scan, s):
    """Wrapped in a strap (look: pitch, metres a turn; 0 for a plain sleeve), greasy where the hand goes."""
    c, h = _hide(scan, s, s.get("tint", (0.62, 0.60, 0.58)))
    broad, mid, fine = fbm(s.grit, 30, 51), fbm(s.grit, 130, 52), fbm(s.grit, 600, 53, 2)
    pitch, rough = s.get("pitch", 0.013), 0.60 + 0.08 * mid
    if pitch > 0:
        turn = s.b / pitch + s.a / s.size[0] * s.get("way", 1) + 0.03 * mid
        f = turn % 1.0
        c = c * (1 + 0.12 * noise(np.stack([np.floor(turn)] * 3, 1), 3.7, 54))[:, None]
        over = ease(0.0, 0.10, f) * (1 - 0.55 * ease(0.82, 1.0, f))  # each turn lies on the one before
        h = h + 0.00085 * over
        gap = np.exp(-(np.minimum(f, 1 - f) / 0.055) ** 2)
        lip = np.exp(-((f - 0.13) / 0.05) ** 2)
        c = c * (1 - 0.68 * gap[:, None]) * (1 + 0.40 * np.clip(lip * (0.7 + 0.6 * mid), 0, 1)[:, None])
        rough = rough - 0.08 * lip + 0.2 * gap
    rub = np.clip((np.exp(-s.sharp / 0.0025) + 0.8 * np.exp(-s.soft / 0.002)) * (0.7 + 0.5 * mid), 0, 1)
    c = c * (1 + 0.5 * rub[:, None])
    grease = np.clip(0.55 + 0.5 * broad, 0, 1)
    c, rough = c * (1 - 0.25 * grease[:, None]), rough - 0.17 * grease
    dirt = np.clip(1.0 * s.dark + 0.4 * np.exp(-s.hollow / 0.006) + 0.12 * fine, 0, 1)
    c = c * (1 - 0.6 * dirt[:, None])
    if s.get("stitch", 0):  # two rows of thread along the edges of a flat strap
        d = np.minimum(s.a - s.a.min(), s.a.max() - s.a)
    return np.clip(c, 0, 1), h, np.clip(rough, 0.25, 0.95), np.zeros(len(h))


def cord(scan, s):
    """Bound with twine or wire. look: pitch, tint, metal."""
    pitch = s.get("pitch", 0.0032)
    turn = s.b / pitch + s.a / s.size[0] + 0.05 * fbm(s.grit, 60, 61)
    f = turn % 1.0
    round_ = np.sqrt(np.clip(1 - (2 * f - 1) ** 2, 0, 1))
    twist = 0.5 + 0.5 * np.sin((s.a / (pitch * 0.55) + f * 1.4) * 2 * np.pi)
    c = rgb(*s.get("tint", (0.36, 0.30, 0.21))) * (0.45 + 0.55 * round_ + 0.18 * twist * round_)[:, None]
    c = c * (1 + 0.18 * fbm(s.grit, 45, 62) + 0.12 * noise(s.grit, 700, 63))[:, None]
    c = c * (1 - 0.6 * np.clip(s.dark + 0.15, 0, 1)[:, None])
    metal = s.get("metal", 0.0)
    return np.clip(c, 0, 1), pitch * 0.30 * round_ + 0.00012 * twist * round_, np.full(len(c), 0.88) - 0.42 * metal, np.full(len(c), metal * 0.95)


def rag(scan, s):
    """Strips of sacking, soaked in pitch. look: pitch, soot, tint."""
    pitch = s.get("pitch", 0.027)
    wander = 0.10 * fbm(s.grit, 28, 71)
    turn = s.b / pitch + s.a / s.size[0] + wander
    f, one = turn % 1.0, np.floor(turn)
    weave = np.sin(s.a * 2 * np.pi / 0.0021 + one) * np.sin(s.b * 2 * np.pi / 0.0021)
    c = rgb(*s.get("tint", (0.34, 0.28, 0.20))) * (1 + 0.22 * weave + 0.25 * noise(np.stack([one] * 3, 1), 2.9, 72) + 0.2 * fbm(s.grit, 60, 73))[:, None]
    over = ease(0.0, 0.10, f) * (1 - 0.35 * ease(0.7, 1.0, f))
    gap = np.exp(-(np.minimum(f, 1 - f) / 0.05) ** 2)
    fold = fbm(s.grit * [1, 2.2, 1], 85, 74)
    c = c * (1 - 0.7 * gap[:, None]) * (1 + 0.2 * fold[:, None]) * (1 - 0.6 * s.dark[:, None])
    h = 0.0016 * over + 0.0006 * fold + 0.00013 * weave
    rough = np.full(len(f), 0.95)
    if "soot" in s.look:
        lo, hi = s.look["soot"]
        k = np.clip(ease(lo, hi, s.p[:, 1] + 0.02 * fold + 0.02 * fbm(s.grit, 25, 75)), 0, 1)
        c, rough = c * (1 - 0.93 * k[:, None]), rough - 0.35 * k * (0.5 + 0.5 * noise(s.grit, 90, 76))
    return np.clip(c, 0, 1), h, np.clip(rough, 0.3, 1), np.zeros(len(h))


def coal(scan, s):
    """Burnt through: a net of cracks. The glow mask is left in `s.glow`."""
    cell = 1.0 / 0.0105
    q = s.grit * cell + 0.35 * np.stack([noise(s.grit, 160, k) for k in (81, 82, 83)], -1)
    base, best, second = np.floor(q), np.full(len(q), 9.0), np.full(len(q), 9.0)
    for d in np.ndindex(3, 3, 3):
        g = base + np.array(d) - 1
        spot = g + np.stack([_cube[tuple(((g[:, i] * m + k) % 48).astype(int) for i, m in enumerate((1, 1, 1)))] if k == 0 else
                             _cube[tuple(((g[:, (i + k) % 3] + 17 * k) % 48).astype(int) for i in range(3))] for k in range(3)], -1)
        r = np.linalg.norm(q - spot, axis=1)
        second = np.where(r < best, best, np.minimum(second, r))
        best = np.minimum(best, r)
    crack = np.exp(-((second - best) / 0.13) ** 2)
    broad = fbm(s.grit, 40, 84)
    ash = ease(0.15, 0.7, broad) * (1 - crack)
    c = (0.055 + 0.03 * broad)[:, None] * np.ones(3) * (1 - ash[:, None]) + ash[:, None] * rgb(0.30, 0.285, 0.27) * 0.8
    c = c * (1 - 0.5 * crack[:, None])
    s.glow = np.clip(crack * (0.65 + 0.7 * broad) + 0.10 * np.clip(-broad, 0, 1), 0, 1) * s.get("hot", 1.0)
    return np.clip(c, 0, 1), -0.0022 * crack + 0.0004 * broad, np.full(len(c), 0.93), np.zeros(len(c))


def bone(scan, s):
    broad, mid = fbm(s.grit * [1, 0.3, 1], 40, 91), fbm(s.grit * [1, 0.12, 1], 300, 92)
    c = rgb(0.60, 0.52, 0.39) * rgb(*s.get("tint", (1, 1, 1))) * (1 + 0.18 * broad + 0.10 * mid)[:, None] * (1 - 0.75 * np.clip(s.dark + 0.12, 0, 1)[:, None])
    groove = np.exp(-(noise(s.grit * [1, 0.10, 1], 130, 93) / 0.10) ** 2)
    c = c * (1 - 0.5 * groove[:, None] * rgb(0.8, 1.0, 1.2))
    return np.clip(c, 0, 1), -0.00035 * groove, 0.46 + 0.14 * broad, np.zeros(len(c))


def feather(scan, s):
    barb = np.sin((s.b + 1.4 * np.abs(s.p[:, 0]) + 1.4 * np.abs(s.p[:, 2])) * 2 * np.pi / 0.0016)
    c = rgb(0.46, 0.43, 0.38) * (1 + 0.18 * barb + 0.35 * fbm(s.grit, 45, 95))[:, None]
    return np.clip(c, 0, 1), 0.00006 * barb, np.full(len(c), 0.85), np.zeros(len(c))


def glass(scan, s):
    broad = fbm(s.grit, 25, 97)
    soot = ease(0.1, 0.9, 0.5 + 0.5 * broad + 6.0 * (s.p[:, 1] - s.get("mid", 0.0)))
    c = rgb(0.62, 0.47, 0.25) * (1 - 0.7 * soot[:, None])
    s.glow = (1 - 0.8 * soot) * np.exp(-((s.p[:, 1] - s.get("mid", 0.0) + 0.015) / 0.045) ** 2)
    return np.clip(c, 0, 1), 0.0002 * broad, 0.16 + 0.3 * soot, np.zeros(len(c))


def boards(scan, s):
    """The face or back of a shield. look: board (width), across (the boards lie level), paint(s) -> (colour, where),
    scan, tint, bent (scars), age (how much of the paint is gone)."""
    x, y = s.p[:, 0], s.p[:, 1]
    u, v = (y, x) if s.get("across", False) else (x, y)
    wide = s.get("board", 0.085)
    k = np.floor(u / wide + 0.5 + s.get("shift", 0.0))
    f = u / wide + 0.5 + s.get("shift", 0.0) - k
    own = noise(np.stack([k] * 3, 1), 3.3, 101)
    name = s.get("scan", "Wood062")
    c = scan(name, "Color", v + k * 0.377, u + k * 0.13, 0.42) * rgb(*s.get("tint", (1, 1, 1)))
    grain = scan(name, "Displacement", v + k * 0.377, u + k * 0.13, 0.42)
    grey = c.mean(1, keepdims=True)
    c = (grey + (c - grey) * s.get("colour", 0.55)) * (1.0 + 0.22 * own)[:, None]
    broad, mid, fine = fbm(s.grit, 7, 102), fbm(s.grit, 45, 103), fbm(s.grit, 210, 104, 2)
    h = (grain - 0.57) * 0.0022
    seam = np.exp(-(np.minimum(f, 1 - f) * wide / 0.0016) ** 2) * s.get("seams", 1.0)
    round_ = np.exp(-np.minimum(f, 1 - f) * wide / 0.004)
    rough = 0.80 - 0.08 * grain + 0.05 * mid
    thick = np.zeros(len(x))
    if "paint" in s.look:
        paint, there = s.look["paint"](s)
        gone = 0.55 * broad + 0.45 * mid + 0.30 * fine + 0.8 * round_ + 1.2 * (0.52 - grain) + s.get("age", 0.0)
        gone = gone + 1.1 * np.exp(-s.sharp / 0.012) + 0.9 * np.exp(-s.hollow / 0.004) * 0
        cuts = scratches(x, y, 0.55, "cuts", 7) + 0.8 * scratches(x, y, 0.42, "wild", 8)
        gone = gone + 1.3 * cuts
        stay = there * ease(0.78, 0.52, gone)
        lip = there * bump(gone, 0.62, 0.07)
        paint = paint * (1 + 0.10 * broad + 0.08 * mid + 0.05 * fine)[:, None]
        paint = paint.mean(1, keepdims=True) * 0.28 + paint * 0.72
        c = c * (1 - stay[:, None]) + paint * stay[:, None]
        c = c * (1 - 0.35 * lip[:, None])
        rough = rough * (1 - stay) + stay * (0.62 + 0.10 * mid)
        thick = 0.00035 * stay
    scar = scratches(x, y, 0.62, "cuts", 9) * s.get("scars", 1.0)
    h = h - 0.0035 * seam - 0.0012 * round_ - 0.0016 * np.clip(scar, 0, 1) + thick
    c = c * (1 - 0.85 * seam[:, None]) * (1 + 0.35 * np.clip(scar, 0, 1)[:, None])
    dirt = np.clip(1.1 * s.dark + 0.35 * ease(0.1, 0.8, broad) + 0.10 * fine + 0.35 * np.exp(-s.hollow / 0.012), 0, 1)
    c = c * (1 - 0.55 * dirt[:, None] * rgb(0.9, 1.0, 1.08))
    # rust that has run from the nails
    if "weep" in s.look:
        run = np.zeros(len(x))
        for nx, ny in s.look["weep"]:
            down = ny - y
            run += np.exp(-((x - nx + 0.004 * noise(s.grit, 30, 105)) / (0.004 + 0.03 * np.clip(down, 0, 1))) ** 2) * ease(-0.004, 0.006, down) * np.exp(-np.clip(down, 0, 9) / 0.05)
        c = c * (1 - 0.6 * np.clip(run, 0, 1)[:, None] * rgb(0.35, 0.72, 0.95))
    return np.clip(c, 0, 1), h, np.clip(rough + 0.1 * dirt, 0.3, 0.98), np.zeros(len(h))


SKINS = {f.__name__: f for f in (steel, iron, brass, wood, leather, cord, rag, coal, bone, feather, glass, boards)}
