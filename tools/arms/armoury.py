"""The knights' arms (W23-D): sixteen weapons and four shields that go with the suits of tools/build_armour.py. Same
tools and same frame as catalogue.py; they are written to assets/models/armoury/ and have a budget of their own.
`fire` in a piece's look is a mask of what glows (arms_look.gd says how bright and in what colour)."""
import numpy as np

import skins
from catalogue import BACK, BLACK, BROWN, RED, arm, disc, heater_line, straps_for
from skins import fbm, rgb
from smithy import beam, blade, board, cross, grip, haft, knob, plate, ring, rivet, spike, tube, wheel
from smithy import smooth
from solid import Part, block, ease, oval, sweep, turned, upright

NEW = {"to": "armoury"}
FLIP = [[-1, 0, 0], [0, 1, 0], [0, 0, -1]]  # half a turn about the haft
KEPT = {"rust": 0.12, "tone": 0.66, "wear": 1.0, "film": 0.7}
PI = np.pi


# ---- metals and cuts

def dyed(skin, colour, rough=0.0, metal=1.0):
    """The same metal with another colour in it: gilding, blueing, black oil."""
    base = skins.SKINS[skin]

    def f(scan, s):
        c, h, r, m = base(scan, s)
        return np.clip(c * rgb(*colour), 0, 1), h, np.clip(r + rough, 0.16, 1), m * metal
    return f


GOLD = dyed("steel", (1.22, 0.90, 0.42), 0.03)
COPPER = dyed("steel", (1.12, 0.70, 0.46), 0.05)
BLUED = dyed("steel", (0.40, 0.50, 0.68), 0.0)
SOOT = dyed("iron", (0.62, 0.58, 0.56), 0.08)
PALE = dyed("steel", (1.02, 1.10, 1.20), -0.04)
GILT = {"rust": 0.0, "tone": 0.62, "film": 0.8, "wear": 1.2}


def gem(scan, s):
    """Clear stone; what light is in it is the look's `fire`."""
    broad = fbm(s.grit, 40, 97)
    return np.clip(rgb(*s.get("tint", (1, 1, 1))) * (0.50 + 0.12 * broad)[:, None], 0, 1), 0.0001 * broad, np.full(len(s.p), 0.16), np.zeros(len(s.p))


def faceted(part):
    part.cols = set(range(part.p.shape[1]))
    return part


def lines_of(s, lines, width, both=True):
    out = np.zeros(len(s.p))
    q = s.p[:, :2]
    for x0, y0, x1, y1 in lines:
        a, d = np.array([x0, y0]), np.array([x1 - x0, y1 - y0])
        near = np.abs(q[:, 1] - (y0 + y1) / 2) < abs(y1 - y0) / 2 + 5 * width + 0.002
        if near.any():
            t = np.clip((q[near] - a) @ d / max(d @ d, 1e-12), 0, 1)
            out[near] = np.maximum(out[near], np.exp(-(np.linalg.norm(q[near] - a - t[:, None] * d, axis=1) / width) ** 2 * 0.7))
    return out * ((np.abs(s.n[:, 2]) if both else s.n[:, 2]) > 0.4)


def runes(lo, hi, seed, wide=0.010, step=0.034, x=None, tall=0.024):
    """Letters nobody taught anybody: straight cuts on a small lattice, one under the other along a blade."""
    rng, out = np.random.default_rng(seed), []
    x = x or (lambda y: 0.0)
    for y in np.arange(lo, hi - tall, step):
        c = x(y + tall / 2)
        node = lambda i, j: (c + (i - 1) * wide / 2, y + j * tall / 3)
        stem = rng.integers(0, 3)
        out.append((*node(stem, 0), *node(stem, 3)))
        for _ in range(rng.integers(2, 4)):
            i, j = rng.integers(0, 3), rng.integers(0, 3)
            i2, j2 = np.clip(i + rng.choice([-1, 1]), 0, 2), j + 1
            out.append((*node(i, j), *node(i2, j2)))
    return out


def cut(lines, width=0.0011, fire=0.0):
    look = {"etch": lambda s: lines_of(s, lines, width)}
    if fire:
        look["fire"] = lambda s: np.clip(lines_of(s, lines, width * 0.9) * fire + 0.22 * fire * lines_of(s, lines, width * 4.0), 0, 1)
    return look


def scroll(lo, hi, wide, turns=6):
    """A vine up a blade: a wave and its leaves."""
    y = np.linspace(lo, hi, turns * 14)
    a = (y - lo) / (hi - lo) * turns * 2 * PI
    x = wide * np.sin(a)
    out = [(x[k], y[k], x[k + 1], y[k + 1]) for k in range(len(y) - 1)]
    for k in range(7, len(y) - 7, 14):
        for t in (0, 7):
            c, sgn = (0.0, y[min(k + t, len(y) - 1)]), (1 if t else -1)
            b = np.linspace(0, 1.5 * PI, 9)
            r = wide * 0.75 * (1 - 0.09 * np.arange(9))
            px, py = c[0] + sgn * (wide * 0.2 + r * np.sin(b) * 0.8), c[1] + r * (1 - np.cos(b)) * 0.9 - wide * 0.4
            out += [(px[q], py[q], px[q + 1], py[q + 1]) for q in range(8)]
    return out


def star_boss(y, z, r, points=8, skin=GOLD, high=0.006):
    """A star in relief on both faces."""
    out = []
    a = np.linspace(0, 2 * PI, 2 * points, endpoint=False)
    q = np.where(np.arange(2 * points) % 2 == 0, r, r * 0.45)
    edge = np.stack([q * np.sin(a), q * np.cos(a)], 1)
    for s in (-1, 1):
        rows = np.stack([np.c_[edge, np.full(len(a), -0.002)], np.c_[edge, np.full(len(a), 0.0)], np.c_[edge * 0.02, np.full(len(a), high)]])
        p = Part(rows * [1, 1, 1], skin, rows=[1], cols=range(2 * points), look=GILT, name="star")
        out.append(p.move(None if s > 0 else FLIP, (0, y, s * z)))
    return out


def arc(cx, cy, r, a0, a1, thick, n=17, z=None, skin="steel", look=None, sides=8, taper=0.0, name="ring"):
    a = np.linspace(np.radians(a0), np.radians(a1), n)
    r = np.broadcast_to(r, (n,))
    t = np.linspace(-1, 1, n)
    return tube(np.stack([cx + r * np.cos(a), cy + r * np.sin(a), np.zeros(n) if z is None else z(t)], 1), thick * (1 - taper * np.abs(t) ** 2), sides, skin, look or KEPT, name=name)


def bound(lo, hi, rx, rz, tint, rings="steel", look=None, risers=(), pitch=0.0125, swell=0.0010, wire=None):
    """A grip of leather between two collars, with a turn of wire round it."""
    out = [grip(lo + 0.003, hi - 0.003, rx, rz, look={"tint": tint, "pitch": pitch}, risers=risers, swell=swell)]
    for y in (lo, hi - 0.006):
        out.append(ring(y, y + 0.006, rx, rz, 0.0022, rings, look or KEPT))
    if wire is not None:
        n = int((hi - lo) / 0.0125)
        a = np.linspace(0, 2 * PI * n / 2, n * 6)
        y = np.linspace(lo + 0.008, hi - 0.008, len(a))
        out.append(tube(np.stack([(rx + 0.0012) * np.cos(a), y, (rz + 0.0012) * np.sin(a)], 1), 0.0010, 4, wire, GILT, name="wire"))
    return out


# ---- swords

@arm((512, 1024), **NEW)
def wayfarer_longsword():
    """What every road-knight was given with his spurs: a long tapering blade, a star on the hilt, a guard bent to the point."""
    return [blade(0.066, 0.86, [(0, 0.056), (0.25, 0.049), (0.7, 0.036), (1, 0.026)], [(0, 0.0066), (0.6, 0.0050), (1, 0.0032)], fuller=(0.30, 0.0016, 0.58), tip=0.13, tip_power=1.7, rows=34,
                  look={"ground": 0.0060, **KEPT, "etch": lambda s: lines_of(s, scroll(0.115, 0.36, 0.0055, 5), 0.0007)}),
            beam([(-0.026, 0.030, 0.013), (-0.020, 0.040, 0.017), (0.020, 0.040, 0.017), (0.026, 0.030, 0.013)], y=0.0790, cut=0.003, skin=GOLD, look=GILT, name="rain"),
            cross(0.0650, 0.120, 0.0125, 0.0165, ends=1.75, droop=0.030, end_len=0.13, skin="steel", look=KEPT),
            *star_boss(0.066, 0.0100, 0.019), *[turned([(0, -0.009), (0.006, -0.009), (0.0098, 0), (0.006, 0.009), (0, 0.009)], 10, at=(x * 0.121, 0.0965, 0), creases=(2,), skin=GOLD, look=GILT, name="end") for x in (-1, 1)],
            *bound(-0.112, 0.056, 0.0152, 0.0120, RED, GOLD, GILT, risers=(-0.030,), wire=GOLD),
            wheel(-0.1385, 0.0265, 0.021, look=KEPT, skin="steel"), *star_boss(-0.1385, 0.0120, 0.0150, 8, high=0.004), beam([(-0.006, 0.007, 0.009), (0.006, 0.007, 0.009)], y=-0.1665, cut=0.002, skin=GOLD, look=GILT)]


@arm((512, 1024), **NEW)
def hoar_longsword():
    """Pale steel with a deep hollow, frost cut into it; the guard is two antler tines, the pommel a lump of clear ice."""
    mark = cut(runes(0.17, 0.56, 7, 0.011), 0.0011, 1.0)
    parts = [blade(0.070, 0.92, [(0, 0.044), (0.06, 0.062), (0.3, 0.054), (0.75, 0.047), (1, 0.034)], [(0, 0.0072), (0.6, 0.0052), (1, 0.0034)], fuller=(0.34, 0.0017, 0.66), tip=0.16, tip_power=1.35, rows=36,
                   nicks=((0.44, 1, 0.0018), (0.71, -1, 0.0022)), look={"ground": 0.0065, **KEPT, "tone": 0.72, **mark})]
    parts[0].skin = PALE
    bone = (0.86, 0.84, 0.76)
    for x in (-1, 1):
        parts += [spike((x * 0.010, 0.064, 0), (x * 0.142, 0.118, 0), 0.0110, 0.0016, 9, bow=(0, -0.022, 0), skin="bone", look={"tint": bone}, rows=10, name="tine", cols=()),
                  spike((x * 0.080, 0.074, 0), (x * 0.098, 0.128, 0), 0.0062, 0.0010, 7, bow=(x * 0.010, 0, 0), skin="bone", look={"tint": bone}, name="tine", cols=()),
                  spike((x * 0.050, 0.066, 0), (x * 0.066, 0.026, 0), 0.0050, 0.0010, 7, bow=(x * 0.008, 0, 0), skin="bone", look={"tint": bone}, name="tine", cols=())]
    ice = lambda s: 0.55 + 0.35 * np.clip(fbm(s.grit, 60, 3), 0, 1)
    parts += [beam([(-0.028, 0.022, 0.018), (-0.020, 0.032, 0.024), (0.020, 0.032, 0.024), (0.028, 0.022, 0.018)], y=0.064, cut=0.004, skin="steel", look=KEPT, name="block"),
              *bound(-0.128, 0.050, 0.0150, 0.0122, (0.50, 0.56, 0.62), "steel", risers=(-0.038,)),
              faceted(turned([(0, -0.186), (0.011, -0.180), (0.0225, -0.158), (0.0170, -0.138), (0, -0.132)], 7, 0.9, creases=(1, 2, 3), skin=PALE, look={**KEPT, "tone": 0.8, "fire": ice}, name="ice")),
              ring(-0.137, -0.128, 0.0152, 0.0130, 0.003, "steel", KEPT)]
    return parts


@arm((512, 1024), **NEW)
def morrow_claymore():
    """The guard's own two-hander: a broad blade, arms that slope to the point and end in rings of four."""
    parts = [blade(0.100, 1.22, [(0, 0.064), (0.3, 0.061), (0.75, 0.053), (1, 0.040)], [(0, 0.0085), (0.6, 0.0062), (1, 0.0040)], fuller=(0.24, 0.0020, 0.42), tip=0.10, tip_power=1.6, rows=36,
                   look={"ground": 0.0075, **KEPT, "etch": lambda s: lines_of(s, scroll(0.17, 0.50, 0.0060, 6), 0.0008)}),
             beam([(-0.034, 0.090, 0.012), (-0.030, 0.100, 0.016), (0.030, 0.100, 0.016), (0.034, 0.090, 0.012)], y=0.128, cut=0.004, skin=BLUED, look=KEPT, name="rain")]
    for x in (-1, 1):
        path = np.array([(x * 0.004, 0.086, 0), (x * 0.05, 0.096, 0), (x * 0.10, 0.116, 0), (x * 0.148, 0.140, 0)])
        parts.append(sweep(path, np.stack([block(0.024, 0.024, 0.004), block(0.019, 0.019, 0.004), block(0.015, 0.016, 0.003), block(0.013, 0.016, 0.003)]), side=(0, 0, 1), cols=range(8), skin="steel", look=KEPT, name="arm"))
        c = np.array([x * 0.163, 0.147])
        for k in range(4):
            d = 0.0165 * np.array([np.cos(k * PI / 2 + 0.45), np.sin(k * PI / 2 + 0.45)])
            parts.append(arc(c[0] + d[0], c[1] + d[1], 0.0105, 0, 360, 0.0034, 13, skin=GOLD, look=GILT, sides=6))
    parts += [*star_boss(0.092, 0.0125, 0.021, 12), *bound(-0.070, 0.074, 0.0172, 0.0140, (0.30, 0.38, 0.62), GOLD, GILT), *bound(-0.262, -0.072, 0.0160, 0.0134, (0.30, 0.38, 0.62), GOLD, GILT, risers=(-0.165,)),
              knob([(0, -0.330), (0.010, -0.330), (0.0190, -0.318), (0.0310, -0.296), (0.0280, -0.276), (0.0165, -0.264), (0, -0.262)], 0.80, 8, skin="steel", creases=(1, 2, 3, 4, 5), look=KEPT)]
    return parts


@arm((512, 1024), **NEW)
def lamplighters_sabre():
    """A long single edge that swings up at the end, a brass bow over the knuckles, a tassel for the lamp that is out."""
    parts = [blade(0.056, 0.84, [(0, 0.034), (0.4, 0.033), (0.72, 0.040), (0.86, 0.037), (1, 0.018)], [(0, 0.0064), (0.6, 0.0046), (1, 0.0026)], fuller=(0.34, 0.0012, 0.66), single=True, tip=0.16, tip_power=1.5, rows=36,
                   bend=[(0, 0.0), (0.30, 0.012), (0.62, -0.006), (1, -0.150)], look={"ground": 0.0085, **KEPT}),
             cross(0.0560, 0.062, 0.0105, 0.0150, ends=1.5, twist=-0.004, end_len=0.2, skin="brass", look=GILT),
             tube([(0.050, 0.054, 0), (0.064, 0.030, 0), (0.068, -0.010, 0), (0.060, -0.054, 0), (0.036, -0.086, 0), (0.010, -0.094, 0)], [0.0052, 0.0058, 0.0058, 0.0054, 0.0048, 0.0042], 8, "brass", GILT, flat=1.5, name="bow"),
             *bound(-0.078, 0.050, 0.0150, 0.0122, BLACK, "brass", GILT, wire="brass"),
             beam([(-0.020, 0.012, 0.016), (-0.012, 0.022, 0.022), (0.010, 0.026, 0.024), (0.024, 0.018, 0.018), (0.030, 0.010, 0.012)], y=-0.091, cut=0.005, skin="brass", look=GILT, name="beak"),
             tube([(0.004, -0.098, 0.002), (0.012, -0.116, 0.006), (0.010, -0.138, 0.004)], 0.0022, 6, "cord", {"pitch": 0.003, "tint": (0.55, 0.12, 0.08)}, name="cord"),
             turned([(0, -0.196), (0.0115, -0.194), (0.0095, -0.160), (0.0060, -0.144), (0.0068, -0.138), (0, -0.134)], 12, at=(0.010, 0, 0.004), creases=(1,), skin="cord", look={"pitch": 0.0026, "tint": (0.58, 0.12, 0.08)}, name="tassel")]
    parts += star_boss(0.0565, 0.0090, 0.0125, 6, "brass", 0.004)
    return parts


@arm((512, 1024), **NEW)
def twin_vigil():
    """Two edges that never meet until the point, and a light kept between them. Made to be carried in front of somebody."""
    parts, fire = [], lambda s: 0.55 + 0.45 * ease(-0.2, 0.5, fbm(s.grit * [1, 0.35, 1], 60, 5))
    for turn in (None, FLIP):
        parts.append(blade(0.092, 0.76, [(0, 0.024), (0.3, 0.030), (0.65, 0.030), (1, 0.024)], [(0, 0.0072), (0.6, 0.0056), (1, 0.0034)], fuller=(0.34, 0.0, 0.0), single=True, tip=0.22, tip_power=1.4, rows=30,
                           bend=[(0, 0.022), (0.35, 0.027), (0.70, 0.024), (1, 0.010)], look={"ground": 0.0065, **KEPT, **cut(scroll(0.13, 0.62, 0.0030, 9), 0.0006)}).move(turn))
    parts += [upright([0.095, 0.100, 0.40, 0.70, 0.806], np.stack([oval(q, q * 0.7, 8, 2.0) for q in (0.0044, 0.0050, 0.0046, 0.0034, 0.0006)]), skin=gem, look={"tint": (1.0, 0.8, 0.45), "fire": fire}, name="light")]
    for y, w in ((0.26, 0.022), (0.44, 0.022), (0.62, 0.017)):
        parts.append(beam([(-w, 0.007, 0.007), (0, 0.013, 0.013), (w, 0.007, 0.007)], y=y, cut=0.002, skin=GOLD, look=GILT, name="tie"))
    parts += [beam([(-0.042, 0.036, 0.016), (-0.034, 0.050, 0.022), (0.034, 0.050, 0.022), (0.042, 0.036, 0.016)], y=0.080, cut=0.004, skin=GOLD, look=GILT, name="block"), *star_boss(0.080, 0.0105, 0.023, 12, GOLD, 0.007)]
    for x in (-1, 1):  # folded wings for a guard
        for k in range(4):
            parts.append(spike((x * 0.036, 0.070 + 0.006 * k, 0), (x * (0.128 - 0.016 * k), 0.082 + 0.026 * k, 0), 0.0072, 0.0014, 6, bow=(0, -0.014, 0), skin=GOLD, look=GILT, name="wing", cols=()))
    parts += [*bound(-0.120, 0.058, 0.0150, 0.0124, (0.86, 0.82, 0.72), GOLD, GILT, risers=(-0.032,), wire=GOLD),
              turned([(0, -0.176), (0.005, -0.174), (0.0065, -0.166), (0.0195, -0.156), (0.0225, -0.146), (0.0195, -0.136), (0.0110, -0.126), (0, -0.122)], 14, creases=(2, 3, 5), skin=GOLD, look=GILT, name="pommel")]
    return parts


@arm((512, 1024), **NEW)
def kiln_tongue():
    """A blade beaten into flames, and the forge still in it. Two hands, and gloves."""
    y0, long = 0.150, 1.16
    k = np.linspace(0, 1, 27)
    wave = [(q, 0.0125 * np.sin(q * 7.5 * 2 * PI) * ease(0.0, 0.10, q) * (1 - 0.55 * q)) for q in k]
    way = lambda y: np.interp((y - y0) / long, k, [w[1] for w in wave])

    def fire(s):
        x = np.abs(s.p[:, 0] - way(s.p[:, 1]))
        y = s.p[:, 1]
        vein = np.exp(-(fbm(s.grit * [1, 0.45, 1], 55, 12) / 0.085) ** 2)
        inner = ease(0.020, 0.004, x) * ease(1.10, 0.5, y)
        return np.clip(vein * (0.25 + inner) * ease(1.25, 0.75, y) + 0.8 * np.exp(-(x / 0.0032) ** 2) * ease(1.12, 0.9, y), 0, 1) * (np.abs(s.n[:, 2]) > 0.3)
    parts = [blade(y0, long, [(0, 0.056), (0.08, 0.060), (0.6, 0.056), (1, 0.036)], [(0, 0.0088), (0.6, 0.0064), (1, 0.0040)], fuller=(0.20, 0.0012, 0.72), tip=0.10, tip_power=1.25, rows=70, bend=wave,
                   look={"ground": 0.0070, "rust": 0.10, "tone": 0.42, "wear": 1.3, "fire": fire, "etch": lambda s: 0.7 * fire(s)}),
             beam([(-0.030, 0.072, 0.014), (-0.026, 0.080, 0.018), (0.026, 0.080, 0.018), (0.030, 0.072, 0.014)], y=0.122, cut=0.004, skin=SOOT, look={"rust": 0.2}, name="ricasso")]
    for x in (-1, 1):
        parts += [spike((x * 0.014, 0.090, 0), (x * 0.158, 0.122, 0), 0.0125, 0.0012, 6, bow=(0, -0.030, 0), skin=SOOT, look={"rust": 0.2, "wear": 1.4}, rows=9, name="horn"),
                  spike((x * 0.022, 0.152, 0), (x * 0.072, 0.196, 0), 0.0090, 0.0008, 5, bow=(x * 0.010, -0.006, 0), skin=SOOT, look={"rust": 0.2, "wear": 1.4}, name="lug"),
                  spike((x * 0.070, 0.086, 0), (x * 0.088, 0.046, 0), 0.0066, 0.0008, 5, bow=(x * 0.008, 0, 0), skin=SOOT, look={"rust": 0.2, "wear": 1.4}, name="barb")]
    parts += [beam([(-0.028, 0.026, 0.024), (-0.018, 0.034, 0.030), (0.018, 0.034, 0.030), (0.028, 0.026, 0.024)], y=0.086, cut=0.006, skin=SOOT, look={"rust": 0.2}, name="block"),
              *bound(-0.070, 0.068, 0.0172, 0.0142, BLACK, SOOT, {"rust": 0.2}, pitch=0.015), *bound(-0.260, -0.072, 0.0160, 0.0136, BLACK, SOOT, {"rust": 0.2}, risers=(-0.165,), pitch=0.015),
              turned([(0, -0.326), (0.004, -0.324), (0.0130, -0.306), (0.0260, -0.292), (0.0230, -0.274), (0.0165, -0.262), (0, -0.260)], 6, creases=(1, 2, 3, 4, 5), skin=SOOT, look={"rust": 0.2, "wear": 1.4}, name="pommel")]
    for a in np.arange(3) * 2 * PI / 3:
        parts.append(spike((0.018 * np.cos(a), -0.286, 0.018 * np.sin(a)), (0.040 * np.cos(a), -0.312, 0.040 * np.sin(a)), 0.0060, 0.0008, 4, skin=SOOT, look={"wear": 1.4}, name="claw"))
    return parts


@arm((512, 1024), **NEW)
def court_rapier():
    """All point and manners. The hilt is a cage of bright bars, and it has kept its owner's fingers."""
    parts = [blade(0.066, 1.00, [(0, 0.0215), (0.3, 0.0180), (0.8, 0.0125), (1, 0.0085)], [(0, 0.0068), (0.6, 0.0054), (1, 0.0034)], fuller=(0.30, 0.0011, 0.30), hollow=0.0, tip=0.08, tip_power=1.2, rows=30, look={"ground": 0.0028, **KEPT, "tone": 0.72}),
             cross(0.0560, 0.112, 0.0085, 0.0100, ends=1.7, twist=0.0, end_len=0.10, skin=BLUED, look=KEPT)]
    sw = lambda pts, r=0.0036, skin=BLUED: tube(pts, r, 7, skin, KEPT, name="bar")
    for z in (-1, 1):
        parts += [sw([(0.006, 0.058, z * 0.007), (0.034, 0.074, z * 0.024), (0.040, 0.096, z * 0.030), (0.022, 0.116, z * 0.026), (0, 0.122, z * 0.021), (-0.022, 0.114, z * 0.026), (-0.038, 0.094, z * 0.028), (-0.032, 0.074, z * 0.022), (-0.006, 0.058, z * 0.007)]),
                  sw([(0.060, 0.056, z * 0.002), (0.058, 0.080, z * 0.018), (0.036, 0.100, z * 0.029), (0.0, 0.122, z * 0.022)], 0.0030)]
    parts += [sw([(0.052, 0.054, 0), (0.064, 0.026, 0), (0.064, -0.020, 0), (0.050, -0.062, 0), (0.022, -0.088, 0), (0.006, -0.094, 0)], 0.0040), sw([(0.063, 0.016, 0.0), (0.054, 0.040, 0.022), (0.030, 0.070, 0.028)], 0.0030),
              *star_boss(0.0565, 0.0070, 0.0110, 6, GOLD, 0.004), *bound(-0.078, 0.048, 0.0128, 0.0112, (0.26, 0.24, 0.30), GOLD, GILT, wire=GOLD),
              turned([(0, -0.136), (0.0036, -0.135), (0.0050, -0.128), (0.0125, -0.121), (0.0172, -0.108), (0.0135, -0.094), (0.0080, -0.084), (0, -0.080)], 14, creases=(2,), skin=BLUED, look=KEPT, name="pommel")]
    return parts


@arm((512, 1024), **NEW)
def crescent_hymn():
    """An edge that leans forward into the cut and a hollow moon for a guard. The song on it is in no tongue of the Vale."""
    y0, long = 0.078, 0.90
    pts = [(0, 0.0), (0.22, -0.020), (0.48, -0.024), (0.74, 0.012), (1, 0.098)]
    way = smooth(pts)
    mark = cut(runes(0.20, 0.76, 21, 0.0095, 0.036, lambda y: float(way((y - y0) / long)) - 0.0065), 0.0010, 1.0)
    parts = [blade(y0, long, [(0, 0.030), (0.12, 0.036), (0.45, 0.044), (0.72, 0.056), (0.88, 0.046), (1, 0.026)], [(0, 0.0072), (0.6, 0.0052), (1, 0.0028)], fuller=(0.34, 0.0, 0.0), single=True, tip=0.20, tip_power=1.35, rows=40, bend=pts,
                   look={"ground": 0.0105, **KEPT, "tone": 0.60, **mark}),
             spike((-0.026, 0.52, 0), (-0.070, 0.585, 0), 0.0080, 0.0006, 4, bow=(-0.004, -0.010, 0), skin="steel", look=KEPT, name="thorn")]
    a = np.linspace(np.radians(-28), np.radians(208), 25)
    t = np.linspace(-1, 1, 25)
    moon = np.stack([0.060 * np.cos(a), 0.116 - 0.052 * np.sin(a) * 1.0, 0 * a], 1)
    parts.append(sweep(moon, np.stack([block(0.0100 * (1 - 0.7 * q ** 2), 0.020 * (1 - 0.86 * q ** 2) + 0.001, 0.0018) for q in t]), side=(0, 0, 1), cols=range(8), skin=GOLD, look=GILT, name="moon"))
    parts += [beam([(-0.020, 0.020, 0.016), (-0.013, 0.036, 0.022), (0.013, 0.036, 0.022), (0.020, 0.020, 0.016)], y=0.070, cut=0.004, skin=GOLD, look=GILT, name="collar"),
              *bound(-0.128, 0.042, 0.0146, 0.0124, (0.34, 0.42, 0.46), GOLD, GILT, risers=(-0.040,), wire=GOLD),
              turned([(0, -0.170), (0.0062, -0.168), (0.0150, -0.156), (0.0165, -0.146), (0.0130, -0.134), (0, -0.128)], 12, creases=(1,), skin=GOLD, look=GILT, name="pommel"),
              arc(0, -0.180, 0.0125, 0, 360, 0.0026, 15, skin=GOLD, look=GILT, sides=6)]
    return parts


@arm((256, 512), **NEW)
def cinder_fang():
    """A three-cornered spike of a dagger, black, with a seam of fire that has not found out it is over."""
    seam = lambda s: np.clip(np.exp(-((s.p[:, 0] - 0.0016 * np.sin(s.p[:, 1] * 95)) / 0.0017) ** 2) * ease(0.34, 0.20, s.p[:, 1]) + 0.35 * np.exp(-(fbm(s.grit, 90, 4) / 0.07) ** 2) * ease(0.26, 0.10, s.p[:, 1]), 0, 1) * (np.abs(s.n[:, 2]) > 0.3)
    parts = [blade(0.062, 0.30, [(0, 0.046), (0.2, 0.040), (0.6, 0.026), (1, 0.012)], [(0, 0.0100), (0.5, 0.0076), (1, 0.0036)], hollow=0.22, tip=0.12, tip_power=1.1, rows=18, look={"ground": 0.0036, "rust": 0.06, "tone": 0.34, "wear": 1.5, "fire": seam, "etch": lambda s: 0.6 * seam(s)})]
    for x in (-1, 1):
        parts += [spike((x * 0.008, 0.061, 0), (x * 0.070, 0.090, 0), 0.0085, 0.0008, 5, bow=(0, -0.016, 0), skin=SOOT, look={"wear": 1.5}, name="horn")]
    parts += [beam([(-0.020, 0.018, 0.016), (-0.012, 0.024, 0.021), (0.012, 0.024, 0.021), (0.020, 0.018, 0.016)], y=0.059, cut=0.004, skin=SOOT, look={"wear": 1.4}, name="block"), *bound(-0.056, 0.050, 0.0136, 0.0116, BLACK, SOOT, {"wear": 1.4}, pitch=0.010),
              turned([(0, -0.098), (0.0022, -0.096), (0.0110, -0.080), (0.0185, -0.070), (0.0130, -0.058), (0, -0.054)], 6, creases=(1, 2, 3, 4), skin=SOOT, look={"wear": 1.5}, name="pommel")]
    return parts


# ---- axes and long hafts

def crescent(reach, up, down, y, bulge=0.030, thick=0.026, look=None, skew=0.0, skin="steel", neck=0.022, m=13):
    """An axe bit drawn out like a moon: `up` and `down` are how far the horns of the edge stand from the middle."""
    r = reach
    p = [(0.012, -neck - 0.006, neck + 0.006, thick), (0.24 * r, -neck, neck, thick * 0.62), (0.45 * r, -neck * 1.25, neck * 1.25, thick * 0.42), (0.68 * r, -0.52 * down, 0.52 * up, thick * 0.32), (0.86 * r, -0.86 * down, 0.86 * up, thick * 0.23), (r, -down, up, 0.0004)]
    return plate(p, y, bulge=bulge, skew=skew, m=m, stations=17, sharp=r * 0.86, look={"ground": 0.018, **KEPT, **(look or {})}, skin=skin)


def langets(lo, hi, r, skin="steel", look=None, wide=0.016):
    out = []
    mid, half = (lo + hi) / 2, (hi - lo) / 2
    for s in (-1, 1):
        out.append(beam([(-half, 0.005, 0.002), (-half + 0.012, wide, 0.0034), (half, wide, 0.0034)], cut=0.001, skin=skin, look=look or KEPT, name="langet").move([[0, 1, 0], [1, 0, 0], [0, 0, -1]], (0, mid, s * r)))
        out += [rivet((0, h, s * (r + 0.0016)), (0, 0, s), 0.0042, 0.002, "brass") for h in np.linspace(lo + 0.03, hi - 0.03, 3)]
    return out


def socket(lo, hi, r, skin="steel", look=None):
    return turned([(0, lo), (r * 1.10, lo), (r * 1.28, lo + 0.006), (r * 1.12, lo + 0.014), (r * 1.06, hi - 0.014), (r * 1.24, hi - 0.006), (r * 1.10, hi), (0, hi)], 12, 0.9, creases=(1, 2, 3, 4, 5, 6), skin=skin, look=look or KEPT, name="socket")


@arm((512, 1024), **NEW)
def morrow_battle_axe():
    """A horseman's axe: a moon in front, a beak behind, a spike on top, the king's sun let into the steel in brass."""
    y = 0.52
    parts = [haft(-0.205, y + 0.03, 0.0150, 0.0165, 0.0138, knob=0.004, look={"grip": (-0.12, 0.10, 0.9), "tint": (0.62, 0.50, 0.44)}, flat=0.86), socket(y - 0.060, y + 0.050, 0.0165),
             crescent(0.150, 0.118, 0.128, y, look={"etch": lambda s: lines_of(s, [(0.050 + 0.030 * np.cos(a), y + 0.030 * np.sin(a), 0.050 + 0.030 * np.cos(a + 0.35), y + 0.030 * np.sin(a + 0.35)) for a in np.arange(18) * 0.35], 0.0012)}),
             spike((-0.012, y, 0), (-0.128, y - 0.034, 0), 0.0150, 0.0008, 4, bow=(0, 0.012, 0), skin="steel", look=KEPT, rows=9, name="beak"), spike((0, y + 0.045, 0), (0, y + 0.165, 0), 0.0110, 0.0008, 4, skin="steel", look=KEPT, name="spike"),
             *langets(y - 0.215, y - 0.055, 0.0135), *bound(-0.120, 0.095, 0.0168, 0.0146, (0.30, 0.38, 0.62), "brass", GILT, pitch=0.016), wheel(-0.212, 0.0215, 0.020, look=GILT, skin="brass")]
    for turn, by in ((None, (0.050, y, 0.0035)), ([[1, 0, 0], [0, -1, 0], [0, 0, -1]], (0.050, y, -0.0035))):
        parts.append(turned([(0, 0.0065), (0.012, 0.0062), (0.0165, 0.0040), (0.0165, 0.0)], 18, axis="z", creases=(2,), skin="brass", look=GILT, name="sun").move(turn, by))
    return parts


@arm((512, 1024), **NEW)
def twin_moon_axe():
    """Two moons back to back on a pole as long as a leg is and a half. There is no wrong way round."""
    y = 0.86
    ringed = lambda s: lines_of(s, [(sx * (0.150 + 0.0 * q), y + 0.16 * (q - 0.5), sx * (0.150), y + 0.16 * (q - 0.42)) for sx in (1, -1) for q in np.linspace(0, 1, 12)] + [(sx * 0.13, y + k * 0.03, sx * 0.17, y + k * 0.036) for sx in (1, -1) for k in (-3, -2, -1, 0, 1, 2, 3)], 0.0013)
    look = {"etch": ringed, "tone": 0.56}
    parts = [haft(-0.44, y + 0.05, 0.0172, 0.0185, 0.0160, rows=24, knob=0.005, look={"tint": (0.42, 0.36, 0.34)}, flat=0.92), socket(y - 0.095, y + 0.085, 0.0190, SOOT, {"wear": 1.3}),
             crescent(0.225, 0.190, 0.205, y, 0.040, 0.030, look, neck=0.032), crescent(0.225, 0.190, 0.205, y, 0.040, 0.030, look, neck=0.032).move(FLIP),
             spike((0, y + 0.080, 0), (0, y + 0.205, 0), 0.0135, 0.0008, 4, skin="steel", look=KEPT, name="spike"), *langets(y - 0.33, y - 0.09, 0.0160, SOOT, {"wear": 1.3}, 0.018),
             *bound(-0.110, 0.110, 0.0188, 0.0172, BROWN, SOOT, {"wear": 1.3}, pitch=0.019), *bound(-0.400, -0.180, 0.0194, 0.0178, BROWN, SOOT, {"wear": 1.3}, pitch=0.019),
             spike((0, -0.440, 0), (0, -0.505, 0), 0.0150, 0.0010, 6, skin=SOOT, look={"wear": 1.4}, name="foot")]
    return parts


@arm((512, 1024), **NEW)
def tidebeard_axe():
    """A long beard on a short haft, green where the sea has been at the copper. The cuts along it shine when it rains."""
    y = 0.50
    mark = [(0.075 + 0.017 * k + dx * 0.004, y - 0.030 - 0.017 * k + dy, 0.075 + 0.017 * k + ex * 0.004, y - 0.030 - 0.017 * k + ey) for k in range(5) for dx, dy, ex, ey in ((0, -0.011, 0, 0.011), (0, 0.004, 1.4, 0.010), (0, -0.002, 1.4, 0.004 - 0.008))]
    parts = [haft(-0.225, y + 0.045, 0.0156, 0.0175, 0.0145, lean=0.010, knob=0.005, look={"scan": "Wood060", "tint": (0.66, 0.62, 0.56), "grip": (-0.12, 0.10, 0.8)}, flat=0.82), socket(y - 0.045, y + 0.040, 0.0175, COPPER, GILT),
             plate([(0.012, -0.030, 0.034, 0.026), (0.050, -0.026, 0.040, 0.0140), (0.082, -0.050, 0.054, 0.0100), (0.108, -0.150, 0.066, 0.0084), (0.150, -0.196, 0.082, 0.0060), (0.192, -0.200, 0.096, 0.0004)], y, bulge=0.016, skew=0.010, sharp=0.166, m=13, stations=18,
                   look={"ground": 0.018, **KEPT, "tone": 0.54, **cut(mark, 0.0012, 1.0)}),
             spike((-0.012, y, 0), (-0.066, y + 0.004, 0), 0.0180, 0.0100, 6, skin="steel", look={**KEPT, "dents": 1.4}, name="poll"),
             *bound(-0.120, 0.085, 0.0172, 0.0144, (0.36, 0.46, 0.44), COPPER, GILT, pitch=0.015)]
    for h in (0.20, 0.225, 0.25, 0.36, 0.385):
        parts.append(ring(h, h + 0.007, 0.0152, 0.0126, 0.0018, "cord", {"pitch": 0.0026, "tint": (0.62, 0.55, 0.40)}))
    a = np.linspace(0, 2 * PI, 17)
    parts.append(tube(np.stack([0.014 * np.cos(a), -0.232 + 0.014 * np.sin(a), 0 * a], 1), 0.0028, 6, COPPER, GILT, name="loop", cap=(False, False)))
    return parts


@arm((512, 1024), **NEW)
def gatewardens_halberd():
    """Axe, hook and point on one pole, for keeping people where the gate wants them."""
    y = 1.12
    hole = [(0.088 + 0.012 * np.cos(a), y + 0.012 * np.sin(a), 0.088 + 0.012 * np.cos(a + 0.8), y + 0.012 * np.sin(a + 0.8)) for a in np.arange(8) * 0.785]
    parts = [haft(-0.72, y + 0.05, 0.0160, 0.0172, 0.0150, rows=30, look={"scan": "Wood062", "tint": (0.52, 0.42, 0.36), "grip": (-0.25, 0.25, 0.8)}, flat=1.0), socket(y - 0.090, y + 0.075, 0.0178),
             crescent(0.170, 0.098, 0.150, y, 0.004, 0.024, {"etch": lambda s: lines_of(s, hole, 0.0020)}, skew=-0.022), blade(y + 0.070, 0.36, [(0, 0.020), (0.12, 0.036), (0.5, 0.027), (1, 0.012)], [(0, 0.0130), (0.15, 0.0120), (0.6, 0.0090), (1, 0.0040)], hollow=0.12, tip=0.20, tip_power=1.15, rows=16, look={"ground": 0.005, **KEPT}),
             spike((-0.012, y + 0.010, 0), (-0.150, y - 0.050, 0), 0.0165, 0.0008, 4, bow=(0, 0.026, 0), skin="steel", look=KEPT, rows=10, name="hook"), *langets(y - 0.42, y - 0.085, 0.0150),
             turned([(0, -0.790), (0.004, -0.788), (0.0170, -0.745), (0.0190, -0.715), (0, -0.715)], 10, creases=(3,), skin="steel", look=KEPT, name="butt"), *bound(-0.120, 0.120, 0.0178, 0.0178, (0.30, 0.38, 0.62), "brass", GILT, pitch=0.019),
             grip(0.60, 0.70, 0.0170, 0.0168, "rag", {"pitch": 0.022, "tint": (0.10, 0.15, 0.36)}, swell=0.0045, power=2.0)]
    return parts


@arm((512, 1024), **NEW)
def mourners_glaive():
    """A scythe that was straightened, or a sword that was given a longer arm. Both edges of the story are sharp."""
    y0, long = 0.98, 0.68
    parts = [haft(-0.72, y0 + 0.02, 0.0152, 0.0165, 0.0142, rows=30, look={"tint": (0.26, 0.23, 0.24), "grip": (-0.25, 0.25, 0.5)}, flat=0.92),
             blade(y0 + 0.030, long, [(0, 0.030), (0.10, 0.046), (0.45, 0.060), (0.72, 0.068), (0.88, 0.054), (1, 0.030)], [(0, 0.0105), (0.4, 0.0072), (1, 0.0030)], fuller=(0.34, 0.0014, 0.60), single=True, tip=0.22, tip_power=1.45, rows=34, bend=[(0, 0.0), (0.35, 0.010), (0.7, -0.006), (1, -0.115)],
                   look={"ground": 0.0125, **KEPT, "tone": 0.58}),
             spike((-0.018, y0 + 0.22, 0), (-0.086, y0 + 0.315, 0), 0.0115, 0.0008, 4, bow=(-0.012, -0.016, 0), skin="steel", look=KEPT, name="hook"), socket(y0 - 0.085, y0 + 0.055, 0.0168, SOOT, {"wear": 1.2}),
             arc(0, y0 + 0.052, 0.034, 200, 340, 0.0052, 13, skin=SOOT, look={"wear": 1.3}, taper=0.7), *bound(-0.110, 0.110, 0.0168, 0.0156, BLACK, SOOT, {"wear": 1.2}, pitch=0.018),
             spike((0, -0.720, 0), (0, -0.805, 0), 0.0155, 0.0010, 6, skin=SOOT, look={"wear": 1.3}, name="foot"), ring(-0.730, -0.690, 0.0168, 0.0155, 0.003, SOOT, {"wear": 1.2}),
             grip(0.80, 0.875, 0.0160, 0.0150, "rag", {"pitch": 0.020, "tint": (0.10, 0.10, 0.12)}, swell=0.004, power=2.0)]
    # ribbons of mourning, tied under the socket
    for k, (x, z, ln) in enumerate(((-0.020, 0.012, 0.20), (-0.028, -0.010, 0.15))):
        u = np.linspace(0, 1, 9)
        path = np.stack([-0.014 + x * np.sin(u * 2.4) * 1.4, 0.845 - ln * u, z * (1 + 0.8 * np.sin(u * 5 + k))], 1)
        parts.append(sweep(path, np.stack([block(0.017 * (1 - 0.3 * q), 0.0012, 0.0004) for q in u]), side=(1, 0, 0.3), cols=range(8), skin="rag", look={"pitch": 0.02, "tint": (0.09, 0.09, 0.11)}, name="ribbon"))
    return parts


@arm((512, 512), **NEW)
def morning_star():
    """Twenty-two reasons to stay at arm's length, on an arm's length of iron-shod ash."""
    y, r = 0.53, 0.054
    parts = [haft(-0.185, y - 0.03, 0.0148, 0.0162, 0.0135, knob=0.004, look={"tint": (0.70, 0.62, 0.55)}, flat=0.9), socket(y - 0.150, y - 0.040, 0.0160, "iron", {"wear": 1.2}), turned([(0, y - r), (r * 0.5, y - r * 0.87), (r * 0.87, y - r * 0.5), (r, y), (r * 0.87, y + r * 0.5), (r * 0.5, y + r * 0.87), (0, y + r)], 18, skin="iron", look={"dents": 1.5, "wear": 1.3, "rust": 0.3}, name="ball"),
             *langets(y - 0.33, y - 0.145, 0.0132, "iron", {"wear": 1.2}), *bound(-0.110, 0.090, 0.0165, 0.0148, BROWN, "iron", {"wear": 1.2}, pitch=0.015), knob([(0, -0.212), (0.010, -0.212), (0.0205, -0.200), (0.0180, -0.186), (0, -0.182)], 0.95, 10, creases=(1,), look={"wear": 1.3})]
    n = 24
    for k in range(n):
        h = 1 - 2 * (k + 0.5) / n
        a = k * PI * (3 - 5 ** 0.5)
        d = np.array([np.sqrt(1 - h * h) * np.cos(a), h, np.sqrt(1 - h * h) * np.sin(a)])
        if d[1] > -0.80:
            c = np.array([0, y, 0])
            parts.append(spike(c + d * (r - 0.004), c + d * (r + 0.040), 0.0095, 0.0008, 4, skin="steel", look={**KEPT, "wear": 1.4}, rows=3, name="thorn"))
    return parts


@arm((512, 512), **NEW)
def ravens_beak():
    """A pick that comes down like its name. The hammer on the other side is for the tidy."""
    y = 0.52
    parts = [haft(-0.200, y + 0.02, 0.0145, 0.0160, 0.0135, knob=0.004, look={"tint": (0.24, 0.21, 0.21)}, flat=0.88), socket(y - 0.050, y + 0.045, 0.0165, SOOT, {"wear": 1.3})]
    s = np.linspace(0, 1, 11)
    path = np.stack([0.010 + 0.190 * s, y + 0.016 * np.sin(s * PI) - 0.060 * s ** 2.2, 0 * s], 1)
    w = 0.040 * (1 - s) ** 0.75 + 0.0012
    parts.append(sweep(path, np.stack([block(q * 0.62, q, q * 0.16) for q in w]), side=(0, 0, 1), cols=range(8), skin="steel", look={**KEPT, "tone": 0.42, "wear": 1.4}, name="beak"))
    parts += [beam([(-0.092, 0.034, 0.034), (-0.088, 0.044, 0.044), (-0.066, 0.044, 0.044), (-0.054, 0.026, 0.026), (-0.012, 0.032, 0.028)], y=y, cut=0.006, skin="steel", look={**KEPT, "tone": 0.42, "wear": 1.4}, name="hammer")]
    for k in range(5):  # feathers folded back along the head
        for z in (-1, 1):
            parts.append(spike((0.052 - 0.006 * k, y + 0.012 + 0.004 * k, z * 0.012), (-0.050 - 0.010 * k, y + 0.034 + 0.017 * k, z * (0.010 - 0.001 * k)), 0.0066, 0.0008, 4, bow=(0, 0.010, 0), skin=SOOT, look={"wear": 1.5}, rows=5, name="feather"))
    for z in (-1, 1):
        parts.append(rivet((0.030, y + 0.004, z * 0.0125), (0, 0, z), 0.0050, 0.0036, gem, {"tint": (0.9, 0.1, 0.05), "fire": lambda s: np.full(len(s.p), 0.9)}, 10))
    parts += [*langets(y - 0.215, y - 0.050, 0.0132, SOOT, {"wear": 1.3}), *bound(-0.120, 0.090, 0.0162, 0.0142, BLACK, SOOT, {"wear": 1.2}, pitch=0.015), knob([(0, -0.228), (0.008, -0.228), (0.0190, -0.212), (0.0165, -0.198), (0, -0.194)], 0.95, 8, creases=(1, 2, 3), skin=SOOT, look={"wear": 1.4})]
    return parts


# ---- shields

def inside(d, w=0.0014):
    return ease(w, -w, d)


def star_field(x, y, n, r, inner, turn=0.0):
    """1 inside a star of n points."""
    a = np.arctan2(x, y) + turn
    k = np.abs(((a * n / (2 * PI)) + 0.5) % 1 - 0.5) * 2  # 0 on a point, 1 between
    q = np.hypot(x, y)
    A, B = np.array([r, 0.0]), r * inner * np.array([np.cos(PI / n), np.sin(PI / n)])
    b = k * PI / n
    p = np.stack([q * np.cos(b), q * np.sin(b)], -1)
    d = B - A
    side = (d[0] * (p[:, 1] - A[1]) - d[1] * (p[:, 0] - A[0])) / np.linalg.norm(d)
    return inside(-side)


@arm((1024, 1024), **NEW)
def wayfarer_shield():
    """The road's own arms: a white star over a white road, on red that has seen weather."""
    def arms(s):
        x, y = s.p[:, 0], s.p[:, 1]
        red, bone, dark = rgb(0.300, 0.040, 0.030), rgb(0.64, 0.58, 0.46), rgb(0.090, 0.030, 0.026)
        star = star_field(x, y - 0.130, 8, 0.112, 0.40)
        road = inside(np.abs(x - 0.030 * np.sin((y + 0.05) * 9)) - (0.016 + 0.060 * np.clip(0.02 - y, 0, 1))) * inside(y + 0.030)
        k = np.maximum(star, road)[:, None]
        edge = np.exp(-(np.abs(np.abs(x) / 0.302 + np.clip(-y - 0.02, 0, 1) * 1.25 - 0.86) / 0.016) ** 2)[:, None]
        c = red * (1 - k) + bone * k
        half = star_field(x, y - 0.130, 8, 0.112, 0.40) * (np.sin(np.arctan2(x, y - 0.130) * 8) > 0)
        c = c * (1 - 0.40 * half[:, None])
        return c * (1 - edge) + dark * edge, np.ones(len(x))
    bend = lambda x, y: 0.056 * (1 - (x / 0.302) ** 2) + 0.012 * (1 - ((y + 0.03) / 0.42) ** 2)
    parts, line, way = board(heater_line, bend, 0.013, {"board": 0.121, "shift": 0.5, "paint": arms, "age": -0.24, "scars": 1.0, "seams": 0.25}, {**BACK, "board": 0.121, "shift": 0.5}, rim=(0.020, 0.0026, {**KEPT}), rim_skin="steel", n=60)
    for k in range(0, 60, 4):
        parts.append(rivet(line[k] - way[k] * 0.010 + [0, 0, 0.0094], (0, 0, 1), 0.0046, 0.0032, GOLD, GILT))
    parts.append(turned([(0.030, bend(0.03, 0.13) + 0.004), (0.030, bend(0.03, 0.13) + 0.009), (0.024, bend(0, 0.13) + 0.014), (0.010, bend(0, 0.13) + 0.022), (0, bend(0, 0.13) + 0.023)], 20, axis="z", at=(0, 0.130, 0), creases=(1,), skin=GOLD, look=GILT, name="boss"))
    return parts + straps_for(0.040, at=(0, 0.04), turn=-0.6)


def kite_line(a):
    t = np.abs(((a / (2 * PI) + 0.5) % 1) - 0.5) * 2
    k = [0, 0.10, 0.20, 0.30, 0.45, 0.65, 0.85, 1.0]
    y = np.interp(t, k, [0.440, 0.425, 0.375, 0.290, 0.100, -0.180, -0.440, -0.600])
    half = np.interp(t, k, [0, 0.110, 0.200, 0.250, 0.268, 0.200, 0.092, 0.0])
    return np.stack([half * np.where((a / (2 * PI)) % 1 < 0.5, 1, -1), y], 1)


@arm((1024, 1024), **NEW)
def morrow_sunshield():
    """The guard's long shield: blue enamel over steel, and the sun that did not come up, in gold."""
    def arms(s):
        x, y = s.p[:, 0], s.p[:, 1]
        blue, deep, gold = rgb(0.040, 0.070, 0.220), rgb(0.022, 0.036, 0.115), rgb(0.62, 0.43, 0.14)
        c = blue * np.where((np.floor(x / 0.268 + 1) + (y > 0.02)) % 2 == 0, 1, 0)[:, None] + deep * np.where((np.floor(x / 0.268 + 1) + (y > 0.02)) % 2 == 0, 0, 1)[:, None]
        q = np.hypot(x, y - 0.02)
        ray = star_field(x, y - 0.02, 16, 0.205, 0.44) * inside(0.02 - y)
        sun = np.maximum.reduce([ray, inside(q - 0.075) * inside(0.02 - y), inside(np.abs(y + 0.002) - 0.010) * inside(np.abs(x) - 0.215), inside(np.abs(y + 0.034) - 0.005) * inside(np.abs(x) - 0.150), inside(np.abs(y + 0.058) - 0.004) * inside(np.abs(x) - 0.095)])
        ringed = inside(np.abs(q - 0.083) - 0.004) * inside(0.02 - y)
        k = (sun * (1 - ringed))[:, None]
        return c * (1 - k) + gold * k, np.ones(len(x))
    bend = lambda x, y: 0.062 * (1 - (x / 0.268) ** 2) + 0.004 * np.exp(-(x / 0.010) ** 2)
    parts, line, way = board(kite_line, bend, 0.012, {"board": 0.30, "shift": 0.5, "paint": arms, "age": -0.36, "scars": 0.8, "seams": 0.0}, {**BACK, "board": 0.107, "shift": 0.5}, rim=(0.020, 0.0028, GILT), rim_skin=GOLD, n=64)
    for k in range(0, 64, 4):
        parts.append(rivet(line[k] - way[k] * 0.010 + [0, 0, 0.0092], (0, 0, 1), 0.0044, 0.0030, "steel", KEPT))
    parts.append(turned([(0.052, bend(0.052, 0) + 0.004), (0.052, bend(0.052, 0) + 0.010), (0.044, bend(0, 0.02) + 0.013), (0.030, bend(0, 0.02) + 0.030), (0.008, bend(0, 0.02) + 0.044), (0, bend(0, 0.02) + 0.050)], 24, axis="z", at=(0, 0.02, 0), creases=(1, 2), skin=GOLD, look=GILT, name="boss"))
    return parts + straps_for(0.046, at=(0, 0.02), turn=-0.6)


@arm((1024, 1024), **NEW)
def scallop_shield():
    """Beaten to the shape of a shell by somebody who missed the sea."""
    n, foot = 11, np.array([0.0, -0.250])
    top = np.radians(74)

    def shape(a):
        t = ((a / (2 * PI) + 0.5) % 1) * 2 - 1  # -1..1, 0 at the top
        f = np.clip(t / 0.86, -1, 1)
        th = f * top
        r = 0.540 * (1 - 0.10 * np.abs(f) ** 2.5) + 0.016 * np.abs(np.cos(f * n * PI / 2))
        p = np.stack([r * np.sin(th) * 0.74, foot[1] + r * np.cos(th)], 1)
        end = np.abs(t) > 0.86
        q = np.clip((np.abs(t) - 0.86) / 0.14, 0, 1)
        last = np.stack([np.sign(t) * 0.540 * 0.90 * np.sin(top) * 0.74 * np.ones(len(t)), np.full(len(t), foot[1] + 0.540 * 0.90 * np.cos(top))], 1)
        root = np.array([0.0, foot[1] - 0.036])
        side = last * (1 - q[:, None]) + root * q[:, None] + np.stack([0 * q, -0.030 * np.sin(q * PI)], 1)
        return np.where(end[:, None], side, p)

    def fan(x, y):
        th = np.arctan2(x / 0.74, y - foot[1])
        r = np.hypot(x / 0.74, y - foot[1])
        return th, r

    def bend(x, y):
        x, y = np.asarray(x, float), np.asarray(y, float)
        th, r = fan(x, y)
        rib = np.abs(np.cos(th / top * n * PI / 2)) ** 0.7
        return 0.070 * (1 - (x / 0.40) ** 2) * ease(-0.30, 0.02, y) + 0.016 * (rib - 0.5) * ease(0.05, 0.30, r) - 0.030 * ease(0.38, 0.58, r)

    def cuts(s):
        th, r = fan(s.p[:, 0], s.p[:, 1])
        return 0.5 * np.exp(-((r % 0.075 - 0.037) / 0.0022) ** 2) * ease(0.12, 0.2, r)
    parts, line, way = board(shape, bend, 0.008, {}, {**BACK, "board": 0.09}, rim=(0.014, 0.0026, GILT), rim_skin=COPPER, n=88, rings=(0.0, 0.14, 0.28, 0.42, 0.56, 0.70, 0.84, 0.95, 1.0))
    parts[0].skin, parts[0].look = dyed("steel", (0.50, 0.80, 0.74), 0.06), {**KEPT, "rust": 0.22, "tone": 0.58, "etch": cuts, "front": True}
    parts.append(turned([(0.050, 0.004), (0.050, 0.016), (0.040, 0.024), (0.020, 0.030), (0, 0.032)], 18, axis="z", at=(0, foot[1] + 0.024, 0), creases=(1, 2), skin=COPPER, look=GILT, name="hinge"))
    parts += [rivet((x, foot[1] + 0.024 + yy, 0.026), (0, 0, 1), 0.0050, 0.0036, COPPER, GILT) for x, yy in ((0.030, 0), (-0.030, 0), (0, 0.030), (0, -0.030))]
    return parts + straps_for(0.044, at=(0, 0.03), turn=-0.6)


@arm((1024, 1024), glow=True, **NEW)
def saints_mirror():
    """A round of gold with rays beaten up in it, and in the middle something that was looked into too long."""
    r, n = 0.335, 16

    def bend(x, y):
        a, q = np.arctan2(np.asarray(x, float), np.asarray(y, float)), np.hypot(x, y)
        ray = np.clip(1 - np.abs(((a * n / (2 * PI)) + 0.5) % 1 - 0.5) * 2 * 1.35, 0, 1)
        return 0.046 * (1 - (q / r) ** 2) + 0.013 * ray * ease(0.09, 0.13, q) * ease(0.275, 0.20, q)

    def ringed(s):
        q, a = np.hypot(s.p[:, 0], s.p[:, 1]), np.arctan2(s.p[:, 0], s.p[:, 1])
        dots = np.exp(-((q - 0.292) / 0.0050) ** 2) * (np.cos(a * 60) > 0.1)
        return np.clip(np.exp(-((q - 0.278) / 0.0014) ** 2) + np.exp(-((q - 0.306) / 0.0014) ** 2) + dots, 0, 1)
    parts, line, way = board(disc(r), bend, 0.009, {}, {**BACK, "board": 0.09}, rim=(0.016, 0.0034, GILT), rim_skin=GOLD, n=80, rings=(0.0, 0.27, 0.36, 0.46, 0.58, 0.70, 0.82, 0.93, 1.0))
    parts[0].skin, parts[0].look = GOLD, {**GILT, "tone": 0.64, "etch": ringed, "front": True}
    z = 0.046
    eye_ = lambda s: np.clip(1.0 - np.hypot(s.p[:, 0], s.p[:, 1]) / 0.060 + 0.25 * fbm(s.grit, 50, 9), 0.05, 1)
    parts += [turned([(0.082, z - 0.004), (0.082, z + 0.010), (0.074, z + 0.017), (0.064, z + 0.014), (0.062, z + 0.006)], 28, axis="z", creases=(1, 2, 3), skin=GOLD, look=GILT, name="bezel"),
              turned([(0.063, z + 0.006), (0.050, z + 0.017), (0.028, z + 0.024), (0, z + 0.026)], 24, axis="z", skin=gem, look={"tint": (1.0, 0.92, 0.70), "fire": eye_}, name="mirror")]
    for a in np.arange(8) * PI / 4 + PI / 8:
        q = np.array([np.sin(a), np.cos(a), 0.0])
        parts.append(spike(q * (r - 0.006), q * (r + 0.052), 0.0135, 0.0010, 4, skin=GOLD, look=GILT, rows=4, name="ray"))
    return parts + straps_for(0.030, turn=-0.6)
