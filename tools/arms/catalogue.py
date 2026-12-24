"""Every arm of the game, for tools/build_arms.py: one function each, returning its parts. The numbers of a blade or a
haft follow `look` in data/items_gear.json, so what the hand shows is as long as it ever was."""
import numpy as np

from skins import fbm, noise, rgb
from smithy import (beam, blade, board, cross, grip, haft, hoop, knob, outline, plate, ring, rivet, smooth, spike, strap, tube, wheel)
from solid import Part, block, bump, ease, oval, sweep, turned, upright

ARMS = {}


def arm(size, **more):
    def keep(f):
        ARMS[f.__name__] = {"make": f, "size": size, **more}
        return f
    return keep


BROWN, BLACK, RED, TAN = (0.66, 0.60, 0.56), (0.30, 0.29, 0.29), (0.62, 0.34, 0.30), (0.95, 0.86, 0.76)
OLD = {"tone": 0.62, "rust": 0.40, "wear": 1.1}


def strokes(s, lines, width=0.0006):
    """Cut lines on the front of a piece: [(x0, y0, x1, y1)]."""
    out = np.zeros(len(s.p))
    q = s.p[:, :2]
    for x0, y0, x1, y1 in lines:
        a, d = np.array([x0, y0]), np.array([x1 - x0, y1 - y0])
        t = np.clip((q - a) @ d / (d @ d), 0, 1)
        out = np.maximum(out, np.exp(-(np.linalg.norm(q - a - t[:, None] * d, axis=1) / width) ** 2 * 0.7))
    return out * (s.n[:, 2] > 0.4)


# ---- swords and knives

@arm((512, 1024))
def sword():
    """Notched and honest: an arming sword of about 1200, straight guard, wheel pommel."""
    return [blade(-0.062 + 0.118, 0.80, [(0, 0.050), (0.5, 0.043), (0.85, 0.034), (1, 0.028)], [(0, 0.0056), (0.6, 0.0044), (1, 0.0030)], fuller=(0.36, 0.0013, 0.66),
                  tip=0.11, nicks=((0.37, 1, 0.0030), (0.405, 1, 0.0014), (0.58, -1, 0.0022), (0.71, 1, 0.0018)), look={"ground": 0.0055, "rust": 0.34, "tone": 0.60}),
            cross(0.0575, 0.097, 0.0135, 0.0165, ends=1.45, droop=0.007, look={"rust": 0.42, "wear": 1.2}),
            grip(-0.058, 0.052, 0.0158, 0.0122, look={"tint": BROWN, "pitch": 0.0125}, risers=(-0.024, 0.018)),
            ring(-0.0600, -0.0555, 0.0165, 0.0130, 0.0016), ring(0.0480, 0.0525, 0.0165, 0.0130, 0.0016),
            wheel(-0.0835, 0.0245, 0.021, look={"rust": 0.36, "wear": 1.2}), beam([(-0.005, 0.006, 0.008), (0.005, 0.006, 0.008)], y=-0.1095, cut=0.002)]


@arm((512, 512))
def levy_shortsword():
    """Struck out by the dozen: broad, plain, a wooden hilt with two rivets, and the tally on the guard."""
    tally = lambda s: strokes(s, [(-0.030, 0.052, -0.029, 0.068), (-0.024, 0.052, -0.024, 0.068), (-0.018, 0.052, -0.0175, 0.068), (-0.012, 0.052, -0.012, 0.068), (-0.035, 0.0565, -0.007, 0.0635)], 0.0009)
    parts = [blade(0.056, 0.52, [(0, 0.050), (0.35, 0.047), (0.75, 0.050), (1, 0.036)], [(0, 0.0052), (1, 0.0034)], fuller=(0.52, 0.0, 0.0), tip=0.17, tip_power=1.5,
                   nicks=((0.52, 1, 0.0022), (0.66, -1, 0.0016)), look={"ground": 0.0075, "rust": 0.52, "tone": 0.56}),
             cross(0.0600, 0.050, 0.019, 0.017, ends=0.95, mid=1.0, end_len=0.3, look={"etch": tally, "rust": 0.45, "dents": 1.6}, skin="steel"),
             grip(-0.062, 0.052, 0.0172, 0.0125, "wood", {"scan": "Wood049", "tint": (0.72, 0.62, 0.55), "grip": (-0.06, 0.05, 0.8)}, swell=-0.0015, power=2.8),
             knob([(0, -0.092), (0.010, -0.092), (0.0215, -0.086), (0.0235, -0.076), (0.019, -0.065), (0.016, -0.061), (0, -0.061)], 0.72, creases=(1,), look={"dents": 1.5})]
    for y in (-0.030, 0.022):
        parts += [rivet((0, y, 0.0128), (0, 0, 1), 0.0042, 0.0016, "brass"), rivet((0, y, -0.0128), (0, 0, -1), 0.0042, 0.0016, "brass")]
    return parts


@arm((512, 1024))
def keel_longsword():
    """A hand-and-a-half blade eaten by salt: long waisted grip, guard bent to the point, pear pommel."""
    return [blade(0.066, 0.88, [(0, 0.049), (0.4, 0.040), (0.8, 0.028), (1, 0.018)], [(0, 0.0062), (0.6, 0.0052), (1, 0.0034)], hollow=0.10, tip=0.09, tip_power=1.4,
                  nicks=((0.30, -1, 0.0018), (0.63, 1, 0.0020)), look={"ground": 0.0045, "rust": 0.66, "tone": 0.54, "film": 1.25}),
            cross(0.066, 0.115, 0.0125, 0.0155, ends=1.15, droop=0.026, end_len=0.10, look={"rust": 0.60}),
            grip(-0.048, 0.061, 0.0152, 0.0120, look={"tint": BLACK, "pitch": 0.0115}, risers=(0.008,)),
            ring(-0.0535, -0.0465, 0.0162, 0.0128, 0.0022), grip(-0.140, -0.052, 0.0135, 0.0112, look={"tint": BLACK, "pitch": 0.0115}, swell=0.0004),
            ring(0.0575, 0.0625, 0.0160, 0.0126, 0.0016),
            knob([(0, -0.199), (0.006, -0.199), (0.0085, -0.194), (0.0170, -0.186), (0.0200, -0.176), (0.0175, -0.163), (0.0135, -0.148), (0.0130, -0.139), (0, -0.139)], 0.86, 12, creases=(1, 2),
                 look={"rust": 0.55})]


@arm((512, 1024))
def reapers_falchion():
    """Heavy toward the end: one edge, a back that is clipped to a point, an S for a guard."""
    return [blade(0.056, 0.68, [(0, 0.041), (0.35, 0.046), (0.72, 0.070), (0.86, 0.066), (1, 0.045)], [(0, 0.0058), (0.6, 0.0040), (1, 0.0026)], fuller=(0.34, 0.0010, 0.60), single=True, tip=0.17, tip_power=1.7,
                  bend=[(0, 0.0), (0.4, -0.004), (0.75, -0.012), (1, -0.040)], nicks=((0.55, 1, 0.0025), (0.68, 1, 0.0016)), look={"ground": 0.012, "rust": 0.42, "tone": 0.58}),
            cross(0.0585, 0.080, 0.0135, 0.0160, ends=1.55, twist=0.017, look={"rust": 0.45}),
            grip(-0.060, 0.052, 0.0162, 0.0126, look={"tint": RED, "pitch": 0.0150}, risers=(-0.032, 0.026)),
            ring(-0.0635, -0.0580, 0.0170, 0.0135, 0.0018),
            beam([(-0.018, 0.016, 0.020), (-0.006, 0.025, 0.024), (0.012, 0.028, 0.024), (0.030, 0.018, 0.018), (0.036, 0.010, 0.012)], y=-0.075, cut=0.005, name="pommel", look={"rust": 0.4, "wear": 1.2})]


@arm((512, 1024))
def harvest_crescent():
    """A sickle with ambitions: the edge is inside the curve; a straight tang, bound in tarred twine."""
    return [blade(0.052, 0.62, [(0, 0.030), (0.25, 0.034), (0.6, 0.043), (0.85, 0.034), (1, 0.020)], [(0, 0.0062), (0.5, 0.0044), (1, 0.0026)], fuller=(0.34, 0.0, 0.0), single=True, tip=0.30, tip_power=1.25,
                  bend=[(0, 0.0), (0.16, -0.012), (0.40, -0.052), (0.66, -0.040), (0.86, 0.030), (1, 0.105)], rows=36, look={"ground": 0.0095, "rust": 0.55, "tone": 0.55, "wear": 1.2}),
            beam([(-0.020, 0.012, 0.015), (-0.010, 0.016, 0.018), (0.014, 0.016, 0.018), (0.042, 0.010, 0.011)], y=0.0535, cut=0.003, name="guard"),
            grip(-0.075, 0.050, 0.0155, 0.0135, "cord", {"pitch": 0.0034, "tint": (0.30, 0.24, 0.17)}, swell=0.0014),
            ring(0.0420, 0.0500, 0.0158, 0.0138, 0.0022), ring(-0.0800, -0.0700, 0.0158, 0.0138, 0.0030),
            tube([(0.013 * np.cos(a), -0.092 + 0.013 * np.sin(a), 0) for a in np.linspace(np.pi / 2, np.pi / 2 + 2 * np.pi, 17)], 0.0028, 6, name="loop", cap=(False, False))]


def _headstone(s):
    """A cross and five lines nobody can read now, scratched on the flat."""
    lines = [(0, 0.60, 0, 0.72), (-0.017, 0.685, 0.017, 0.688)]
    rng = np.random.default_rng(4)
    for k in range(5):
        y, x = 0.565 - 0.017 * k, -0.026
        while x < 0.024:
            w = rng.uniform(0.003, 0.007)
            lines += [(x, y + rng.uniform(-0.004, 0.005), x + w * 0.6, y + rng.uniform(-0.005, 0.004))] if rng.random() < 0.85 else []
            x += w + 0.0015
    return strokes(s, lines, 0.0008) * 0.9


@arm((512, 1024))
def headstone_greatsword():
    """A slab: hardly tapering, a blunt round end, side-lugs above a leather-bound ricasso, a guard with rings."""
    parts = [blade(0.090, 1.23, [(0, 0.052), (0.105, 0.052), (0.135, 0.090), (0.6, 0.092), (0.88, 0.097), (1, 0.092)], [(0, 0.0090), (0.14, 0.0072), (1, 0.0050)], fuller=(0.50, 0.0, 0.0), tip=0.045, tip_power=2.6,
                   nicks=((0.40, 1, 0.0045), (0.43, 1, 0.0025), (0.62, -1, 0.0040), (0.80, 1, 0.0035)), rows=34, look={"ground": 0.011, "rust": 0.56, "tone": 0.55, "etch": _headstone}),
             upright([0.100, 0.103, 0.205, 0.208], np.stack([oval(0.0275 + a, 0.0060 + a, 16, 3.4) for a in (-0.001, 0.0012, 0.0012, -0.001)]), skin="leather", look={"tint": BLACK, "pitch": 0.016}, name="ricasso"),
             cross(0.088, 0.150, 0.0165, 0.021, ends=1.5, droop=0.014, end_len=0.10, look={"rust": 0.52, "wear": 1.1}),
             grip(-0.050, 0.079, 0.0172, 0.0140, look={"tint": BROWN, "pitch": 0.0145}, risers=(0.045,)), ring(-0.058, -0.049, 0.0180, 0.0148, 0.0026),
             grip(-0.250, -0.056, 0.0158, 0.0134, look={"tint": BROWN, "pitch": 0.0145}, risers=(-0.15,)), ring(-0.254, -0.246, 0.0170, 0.0145, 0.0022),
             wheel(-0.278, 0.030, 0.027, look={"rust": 0.5}), beam([(-0.006, 0.007, 0.009), (0.006, 0.007, 0.009)], y=-0.310, cut=0.002)]
    for x in (-1, 1):
        parts.append(spike((x * 0.022, 0.222, 0), (x * 0.078, 0.258, 0), 0.0115, 0.0008, 4, bow=(0, -0.007, 0), skin="steel", look={"rust": 0.5}, name="lug"))
        c = np.linspace(-0.35 * np.pi, 1.35 * np.pi, 15)
        parts.append(tube([(0.045 * x * 0 + 0.030 * np.cos(a), 0.100 + 0.006 * np.sin(a), x * (0.010 + 0.024 * (0.5 + 0.5 * np.sin(a)))) for a in c], 0.0040, 6, name="ring"))
    return parts


def _tally(s):
    """What he counted while he waited: strokes in fives down one side of the bar."""
    rng, lines = np.random.default_rng(11), []
    for k in range(9):
        y = 0.30 + 0.034 * k
        lines += [(-0.030 + 0.006 * i + rng.uniform(-0.001, 0.001), y, -0.030 + 0.006 * i + rng.uniform(-0.001, 0.001), y + 0.020) for i in range(4)]
        lines += [(-0.034, y + 0.004, -0.007, y + 0.017)] if k < 8 else []
    return strokes(s, lines, 0.0010)


@arm((512, 1024))
def gate_bolt():
    """The Last Bolt: the bar of a castle gate drawn out to an edge; its two staples are the guard, its end is square."""
    parts = [blade(0.100, 1.30, [(0, 0.062), (0.12, 0.062), (0.15, 0.106), (0.55, 0.102), (0.93, 0.108), (1, 0.104)], [(0, 0.0125), (0.16, 0.0105), (0.6, 0.0080), (1, 0.0062)], fuller=(0.42, 0.0, 0.0), tip=0.030, tip_power=3.4,
                   nicks=((0.33, -1, 0.0040), (0.52, 1, 0.0055), (0.70, -1, 0.0030), (0.86, 1, 0.0035)), rows=36, look={"ground": 0.014, "rust": 0.50, "tone": 0.46, "etch": _tally}),
             cross(0.092, 0.118, 0.026, 0.026, ends=1.0, droop=-0.004, end_len=0.12, look={"rust": 0.55, "dents": 1.4}, skin="steel"),
             grip(-0.056, 0.078, 0.0180, 0.0150, look={"tint": BLACK, "pitch": 0.0150}, risers=(0.04,)), ring(-0.066, -0.055, 0.0190, 0.0160, 0.0030),
             grip(-0.275, -0.063, 0.0168, 0.0146, look={"tint": BLACK, "pitch": 0.0150}, risers=(-0.17,)), ring(-0.281, -0.271, 0.0180, 0.0156, 0.0026),
             beam([(-0.021, 0.022, 0.021), (0.021, 0.022, 0.021)], y=-0.303, cut=0.005)]
    for y in (0.165, 0.245):
        parts += [rivet((x, y, 0.0125 * s), (0, 0, s), 0.0075, 0.0040) for x in (-0.018, 0.018) for s in (-1, 1)]
    return parts


@arm((256, 512))
def candle_knife():
    """A trimming knife: straight back, belly to the edge, a horn handle; the wax never came off."""
    def wax(scan, s):
        import skins
        out = skins.steel(scan, s)
        k = ease(0.05, 0.40, fbm(s.grit * [1, 0.45, 1], 60, 3) + 1.2 * ease(0.125, 0.075, s.p[:, 1]) - 0.75)
        c = rgb(0.74, 0.66, 0.50) * (1 - 0.3 * s.dark[:, None])
        return skins.lay(out, (np.tile(c, (1, 1)), out[1] + 0.0007, np.full(len(k), 0.42), np.zeros(len(k))), k)
    b = blade(0.050, 0.20, [(0, 0.024), (0.6, 0.028), (1, 0.020)], [(0, 0.0030), (1, 0.0018)], single=True, tip=0.42, tip_power=2.0, bend=[(0, 0), (0.6, 0.0), (1, -0.006)], rows=16, look={"ground": 0.009, "rust": 0.3})
    b.skin = wax
    return [b, ring(0.0405, 0.0515, 0.0118, 0.0095, 0.0022, "brass"), grip(-0.052, 0.043, 0.0128, 0.0108, "bone", swell=0.0012, power=2.1, n=12),
            knob([(0, -0.062), (0.008, -0.061), (0.0128, -0.056), (0.0128, -0.050), (0, -0.050)], 0.85, 12, "brass")]


@arm((256, 512))
def grey_bodkin():
    """A narrow answer to mail: a needle of four faces, two discs to hold it by."""
    disc = lambda y, r: turned([(0, y - 0.003), (r - 0.002, y - 0.003), (r, y - 0.001), (r, y + 0.001), (r - 0.002, y + 0.003), (0, y + 0.003)], 18, creases=(1, 2, 3, 4), skin="iron", look={"rust": 0.35}, name="guard")
    return [blade(0.055, 0.30, [(0, 0.0135), (0.7, 0.0085), (1, 0.005)], [(0, 0.0120), (0.7, 0.0076), (1, 0.0045)], hollow=0.0, fuller=(0.02, 0.0, 0.0), tip=0.10, tip_power=1.2, rows=12, look={"rust": 0.30, "tone": 0.52, "ground": 0.0}),
            disc(0.0535, 0.0220), grip(-0.052, 0.0505, 0.0118, 0.0108, "leather", {"tint": (0.42, 0.42, 0.44), "pitch": 0.009}, swell=0.0020, n=12), disc(-0.0545, 0.0205),
            knob([(0, -0.064), (0.004, -0.0635), (0.006, -0.058), (0, -0.0575)], 1.0, 10)]


@arm((256, 256))
def throwing_knife():
    """One piece of steel: a leaf, a waist, a hole."""
    return [blade(0.0, 0.15, [(0, 0.012), (0.35, 0.024), (0.7, 0.020), (1, 0.010)], [(0, 0.0038), (1, 0.0022)], fuller=(0.30, 0, 0), tip=0.45, tip_power=1.25, rows=14, look={"ground": 0.005, "rust": 0.35}),
            grip(-0.075, 0.004, 0.0070, 0.0036, "cord", {"pitch": 0.0026, "tint": (0.20, 0.17, 0.14)}, swell=0.0004, power=3, n=10),
            tube([(0.0085 * np.cos(a), -0.084 + 0.0085 * np.sin(a), 0) for a in np.linspace(np.pi / 2, 2.5 * np.pi, 13)], 0.0022, 6, cap=(False, False), name="loop")]


@arm((512, 1024))
def reef_fang():
    """Something's tooth on a drowned man's hilt: pale, hooked back, saw-backed, bound in net twine."""
    look = {"ground": 0.010, "rust": 0.16, "tone": 0.56, "film": 1.8, "wear": 1.3}
    wide, bend = [(0, 0.034), (0.3, 0.046), (0.62, 0.050), (0.85, 0.036), (1, 0.016)], [(0, 0.0), (0.25, 0.018), (0.5, 0.020), (0.75, -0.020), (1, -0.125)]
    parts = [blade(0.055, 0.72, wide, [(0, 0.0085), (0.5, 0.0066), (1, 0.0030)], fuller=(0.34, 0.0016, 0.72), single=True, tip=0.36, tip_power=1.2,
                   bend=bend, rows=36, look=look)]
    for y, r in ((0.215, 0.034), (0.285, 0.031), (0.350, 0.028), (0.410, 0.025), (0.465, 0.022)):
        t = (y - 0.055) / 0.72
        x = float(smooth(bend)(t) - smooth(wide)(t) / 2) + 0.010
        parts.append(plate([(0, -0.012, 0.012, 0.0056), (r * 0.6, -0.003, 0.010, 0.0036), (r, 0.006, 0.0085, 0.0008)], m=4, stations=5, look=look, name="tooth").move([[-1, 0, 0], [0, 1, 0], [0, 0, -1]], (x, y, 0)))
    parts += [beam([(-0.030, 0.010, 0.012), (-0.018, 0.017, 0.019), (0.016, 0.018, 0.020), (0.040, 0.013, 0.014), (0.050, 0.007, 0.008)], y=0.055, cut=0.004, skin="brass", name="guard", look={"rust": 0.1, "film": 1.6}),
              grip(-0.062, 0.049, 0.0162, 0.0132, "cord", {"pitch": 0.0040, "tint": (0.33, 0.35, 0.30)}, swell=0.0012), ring(-0.066, -0.058, 0.0168, 0.0138, 0.0024, "brass"),
              spike((0, -0.062, 0), (0.026, -0.112, 0), 0.0135, 0.0015, 8, bow=(-0.008, 0, 0), skin="bone", cols=(), name="pommel")]
    return parts


# ---- axes

def eye(y, high, rx, rz, thick=0.0075, look=None):
    return ring(y - high / 2, y + high / 2, rx, rz, thick, look=look, power=2.6, name="eye")


@arm((512, 1024))
def bearded_axe():
    """The hooked lower edge was for pulling shields down."""
    y, look = 0.50, {"ground": 0.017, "rust": 0.46, "tone": 0.50, "wear": 1.2}
    parts = [haft(-0.20, 0.545, 0.0158, 0.0175, 0.0145, lean=0.006, knob=0.0045, look={"grip": (-0.10, 0.10, 0.9), "tint": (0.92, 0.88, 0.84)}, flat=0.80),
             eye(y, 0.066, 0.0165, 0.0135),
             plate([(0.016, -0.028, 0.030, 0.022), (0.050, -0.020, 0.032, 0.0120), (0.085, -0.026, 0.040, 0.0085), (0.112, -0.080, 0.051, 0.0070), (0.150, -0.112, 0.062, 0.0050), (0.188, -0.116, 0.068, 0.0004)], y, bulge=0.012,
                   sharp=0.166, m=11, look=look),
             beam([(-0.038, 0.034, 0.024), (-0.034, 0.040, 0.030), (-0.016, 0.044, 0.034)], y=y, cut=0.005, name="poll", look={"dents": 1.6}),
             ring(-0.055, -0.045, 0.0165, 0.0133, 0.0016, "leather", {"pitch": 0}), grip(-0.045, 0.075, 0.0176, 0.0144, look={"tint": BROWN, "pitch": 0.016}, swell=0.0)]
    for s in (-1, 1):
        parts.append(rivet((0, y, s * 0.021), (0, 0, s), 0.005, 0.0022))
    return parts


@arm((512, 1024))
def fellers_great_axe():
    """A felling axe grown past all use: a crescent as long as a forearm on an ash pole."""
    y, look = 0.86, {"ground": 0.022, "rust": 0.44, "tone": 0.52, "wear": 1.2}
    parts = [haft(-0.34, 0.925, 0.0168, 0.0190, 0.0165, lean=0.010, knob=0.006, rows=24, look={"grip": (-0.28, 0.32, 0.8), "scan": "Wood049", "tint": (0.80, 0.72, 0.62)}, flat=0.82),
             eye(y, 0.092, 0.0175, 0.0145, 0.009),
             plate([(0.018, -0.040, 0.040, 0.028), (0.060, -0.030, 0.034, 0.0150), (0.115, -0.044, 0.052, 0.0100), (0.165, -0.104, 0.108, 0.0075), (0.215, -0.166, 0.150, 0.0055), (0.250, -0.196, 0.172, 0.0004)], y, bulge=0.036, sharp=0.222, m=13, stations=17,
                   look=look),
             beam([(-0.062, 0.046, 0.034), (-0.056, 0.056, 0.042), (-0.020, 0.058, 0.042)], y=y, cut=0.007, name="poll", look={"dents": 1.8}),
             ring(0.760, 0.785, 0.0172, 0.0140, 0.0030), ring(-0.315, -0.300, 0.0190, 0.0157, 0.0028)]
    for h in (0.62, 0.66, 0.70):
        parts.append(ring(h, h + 0.008, 0.0170, 0.0140, 0.0018, "cord", {"pitch": 0.003}))
    for s in (-1, 1):  # iron let into the wood under the head
        parts.append(beam([(-0.052, 0.018, 0.0035), (0.05, 0.018, 0.0035)], cut=0.001, name="langet").move([[0, 1, 0], [1, 0, 0], [0, 0, -1]], (0, 0.762, s * 0.0148)))
        parts += [rivet((0, h, s * 0.0162), (0, 0, s), 0.0045, 0.002) for h in (0.728, 0.748)] + [rivet((0, y, s * 0.0235), (0, 0, s), 0.007, 0.003)]
    return parts


@arm((512, 1024))
def unlaid_axe():
    """The Tenth Spade: a grave-digger's iron, sharpened along the wrong side and hung sideways on its pole."""
    y, look = 0.76, {"ground": 0.016, "rust": 0.74, "tone": 0.46, "wear": 1.3, "film": 1.3}
    parts = [haft(-0.30, 0.90, 0.0172, 0.0180, 0.0170, lean=-0.012, wobble=0.0012, rows=22, look={"grip": (-0.25, 0.22, 0.7), "scan": "Wood062", "tint": (0.70, 0.66, 0.62), "cracks": 1.4}, flat=0.9),
             plate([(0.012, -0.050, 0.050, 0.026), (0.045, -0.078, 0.062, 0.0110), (0.060, -0.118, 0.090, 0.0085), (0.120, -0.150, 0.106, 0.0072), (0.200, -0.158, 0.104, 0.0062), (0.262, -0.140, 0.086, 0.0004)], y, bulge=0.030, skew=-0.006, sharp=0.236,
                   m=11, stations=16, look=look, name="spade"),
             eye(y, 0.150, 0.0185, 0.0165, 0.006, {"rust": 0.6}), beam([(-0.070, 0.026, 0.012), (-0.060, 0.034, 0.018), (-0.018, 0.050, 0.030)], y=y, cut=0.004, name="poll", look={"rust": 0.6}),
             sweep([(0.024, y, 0), (0.090, y - 0.004, 0), (0.170, y - 0.010, 0)], np.stack([block(0.026, 0.020, 0.006), block(0.018, 0.015, 0.005), block(0.0075, 0.007, 0.002)]), side=(0, 0, 1), cols=range(8), skin="iron", look={"rust": 0.65}, name="rib")]
    for h in np.arange(9) * 0.0155 + 0.36:  # nine graves
        parts.append(ring(h, h + 0.0045, 0.0172, 0.0155, 0.0012, "cord", {"pitch": 0.0022, "tint": (0.42, 0.36, 0.27)}))
    parts += [rivet((0, y + d, s * 0.0222), (0, 0, s), 0.005, 0.0025) for d in (-0.045, 0.045) for s in (-1, 1)]
    return parts


# ---- hammers and clubs

@arm((512, 512))
def hammer():
    """A one-hand sledge: a cube of pitted iron on a short thick haft."""
    y = 0.445
    parts = [haft(-0.150, 0.505, 0.0165, 0.0190, 0.0155, knob=0.003, look={"grip": (-0.09, 0.09, 0.9), "tint": (0.85, 0.80, 0.76)}, flat=0.84),
             beam([(-0.098, 0.078, 0.070), (-0.092, 0.092, 0.084), (-0.062, 0.092, 0.084), (-0.050, 0.076, 0.070), (0.050, 0.076, 0.070), (0.062, 0.092, 0.084), (0.092, 0.092, 0.084), (0.098, 0.078, 0.070)], y=y, cut=0.012,
                  look={"dents": 2.6, "rust": 0.55, "wear": 1.3}),
             ring(0.376, 0.408, 0.0168, 0.0140, 0.0050), ring(0.482, 0.492, 0.0160, 0.0134, 0.0022), ring(-0.128, -0.112, 0.0190, 0.0160, 0.0028), grip(-0.060, 0.062, 0.0178, 0.0150, look={"tint": (0.50, 0.46, 0.44), "pitch": 0.018}, swell=0.0)]
    for s in (-1, 1):
        parts += [beam([(-0.05, 0.017, 0.0036), (0.05, 0.017, 0.0036)], cut=0.001, name="langet").move([[0, 1, 0], [1, 0, 0], [0, 0, -1]], (0, 0.358, s * 0.0148)), rivet((0, 0.325, s * 0.0165), (0, 0, s), 0.0045, 0.002)]
    return parts


@arm((512, 1024))
def quarry_maul():
    """It broke the stone the castle is made of: a long block with mushroomed faces, wedged on an oak pole."""
    y = 0.735
    parts = [haft(-0.300, 0.825, 0.0178, 0.0200, 0.0185, knob=0.004, rows=22, look={"grip": (-0.24, 0.26, 0.8), "scan": "Wood049", "tint": (0.72, 0.64, 0.56)}, flat=0.88),
             beam([(-0.152, 0.112, 0.100), (-0.143, 0.134, 0.120), (-0.118, 0.130, 0.116), (-0.085, 0.108, 0.098), (0.085, 0.108, 0.098), (0.118, 0.130, 0.116), (0.143, 0.134, 0.120), (0.152, 0.112, 0.100)], y=y, cut=0.016, soft=(2, 5),
                  look={"dents": 3.4, "rust": 0.66, "wear": 1.4, "tone": 0.9}),
             ring(0.655, 0.680, 0.0182, 0.0162, 0.0045), ring(-0.275, -0.255, 0.0200, 0.0177, 0.0030), beam([(-0.012, 0.012, 0.006), (0.012, 0.012, 0.006)], y=0.828, cut=0.001, name="wedge"),
             grip(-0.065, 0.075, 0.0186, 0.0164, look={"tint": (0.55, 0.50, 0.47), "pitch": 0.020}, swell=0.0)]
    return parts


@arm((512, 1024))
def keel_hammer():
    """Hadrec's Relief: a ship's timber bound in castle iron, on a pole as thick as a wrist will close on."""
    y = 0.815
    wooden = {"scan": "Wood062", "tint": (0.62, 0.58, 0.54), "cracks": 1.8, "tile": 0.35}
    head = beam([(-0.168, 0.150, 0.150), (-0.160, 0.158, 0.158), (0.160, 0.158, 0.158), (0.168, 0.150, 0.150)], y=y, cut=0.022, skin="wood", look=wooden, soft=())
    parts = [haft(-0.320, 0.925, 0.0185, 0.0205, 0.0215, knob=0.006, rows=22, look={"grip": (-0.26, 0.28, 0.8), "tint": (0.66, 0.62, 0.60)}, flat=0.92), head]
    band = lambda a, b, up: beam([(a, 0.158 + up, 0.158 + up), (a + 0.003, 0.164 + up, 0.164 + up), (b - 0.003, 0.164 + up, 0.164 + up), (b, 0.158 + up, 0.158 + up)], y=y, cut=0.024, name="hoop", look={"rust": 0.55, "dents": 1.8, "wear": 1.3})
    parts += [band(-0.172, -0.112, 0.006), band(0.112, 0.172, 0.006), band(-0.036, 0.036, 0.002)]
    for x in (-0.142, 0.142):
        for s in (-1, 1):
            parts += [rivet((x, y + d, s * 0.0850), (0, 0, s), 0.0085, 0.005) for d in (-0.045, 0.0, 0.045)]
            parts += [rivet((x, y + s * 0.0850, d), (0, s, 0), 0.0085, 0.005) for d in (-0.040, 0.040)]
    for s in (-1, 1):  # four pyramids a face
        parts += [spike((s * 0.168, y + a * 0.036, b * 0.036), (s * 0.200, y + a * 0.036, b * 0.036), 0.032, 0.002, 4, rows=3, look={"rust": 0.4, "wear": 1.4}, name="stud") for a in (-1, 1) for b in (-1, 1)]
    parts += [ring(0.690, 0.726, 0.0215, 0.0200, 0.0060), ring(-0.296, -0.270, 0.0205, 0.0190, 0.0036), grip(-0.070, 0.080, 0.0195, 0.0180, look={"tint": BLACK, "pitch": 0.020}, swell=0.0)]
    # what is left of a ship's name-board: a strip of lead with its nails
    return parts


@arm((512, 512))
def bog_oak_club():
    """Four thousand years under the peat. Nobody has yet found what it was a branch of."""
    ys = np.unique(np.concatenate([np.linspace(-0.12, 0.60, 40), [0.612, 0.622]]))
    a = np.linspace(0, 2 * np.pi, 18, endpoint=False)
    r = np.interp(ys, [-0.12, -0.105, -0.08, 0.0, 0.15, 0.32, 0.46, 0.55, 0.60, 0.612, 0.622], [0.018, 0.0225, 0.0185, 0.0165, 0.0190, 0.0290, 0.0420, 0.0480, 0.0400, 0.030, 0.012])
    path = np.stack([0.010 * np.sin(ys * 8.0) * ease(0.05, 0.3, ys) + 0.020 * ease(0.2, 0.6, ys), ys, 0.009 * np.sin(ys * 11 + 1) * ease(0.05, 0.3, ys)], 1)
    rr = r[:, None] * (1 + 0.10 * np.sin(2 * a[None] + 9 * ys[:, None]) + 0.07 * np.sin(5 * a[None] - 7 * ys[:, None]) * ease(0.05, 0.3, ys)[:, None])
    for y, at, high, wide in ((0.44, 0.6, 0.026, 0.030), (0.52, 3.4, 0.028, 0.026), (0.36, 4.6, 0.020, 0.024), (0.555, 1.9, 0.020, 0.022), (0.27, 2.2, 0.012, 0.020)):
        turn = np.angle(np.exp(1j * (a[None] - at)))
        rr = rr + high * np.exp(-((ys[:, None] - y) / wide) ** 2 - (turn / 0.48) ** 2)
    cuts = np.stack([rr * np.cos(a), rr * np.sin(a)], -1)
    look = {"scan": "Wood060", "tint": (0.34, 0.32, 0.32), "tile": 0.16, "cracks": 2.0, "grain": 2.6, "grip": (-0.09, 0.09, 0.8), "wear": 1.5, "colour": 0.6}
    parts = [sweep(path, cuts, skin="wood", look=look, name="club"), grip(-0.056, 0.058, 0.0186, 0.0186, look={"tint": (0.60, 0.55, 0.52), "pitch": 0.017}, swell=0.0, power=2.0)]
    return parts


# ---- poles

@arm((512, 1024))
def spear():
    """A boar spear: a broad leaf on a long socket, lugs that stop what it stops."""
    y, look = 0.60, {"ground": 0.010, "rust": 0.42, "tone": 0.56}
    parts = [haft(-0.72, y + 0.02, 0.0150, 0.0165, 0.0135, rows=26, look={"grip": (-0.22, 0.22, 0.9), "scan": "Wood049", "tint": (0.82, 0.74, 0.64)}, flat=0.96),
             turned([(0, y - 0.052), (0.0165, y - 0.052), (0.0185, y - 0.046), (0.0172, y - 0.030), (0.0140, y + 0.030), (0.0110, y + 0.075), (0.0070, y + 0.100), (0, y + 0.115)], 14, creases=(1, 2), skin="iron", look={"rust": 0.45}, name="socket"),
             blade(y + 0.062, 0.265, [(0, 0.016), (0.10, 0.030), (0.30, 0.058), (0.55, 0.048), (1, 0.014)], [(0, 0.0120), (0.3, 0.0085), (1, 0.0034)], hollow=0.16, tip=0.36, tip_power=1.2, rows=18, look=look),
             turned([(0, -0.772), (0.004, -0.770), (0.0115, -0.735), (0.0172, -0.690), (0.0172, -0.684), (0, -0.684)], 12, creases=(4,), skin="iron", look={"rust": 0.55}, name="butt"),
             ring(0.40, 0.408, 0.0142, 0.0137, 0.0018, "cord", {"pitch": 0.0026}), ring(0.424, 0.432, 0.0142, 0.0137, 0.0018, "cord", {"pitch": 0.0026}),
             grip(-0.070, 0.080, 0.0166, 0.0160, look={"tint": BROWN, "pitch": 0.018}, swell=0.0, power=2.0)]
    for s in (-1, 1):
        parts.append(sweep([(s * 0.010, y + 0.004, 0), (s * 0.045, y + 0.010, 0), (s * 0.078, y + 0.022, 0), (s * 0.090, y + 0.030, 0)], np.stack([block(0.0100, 0.024, 0.002), block(0.0085, 0.017, 0.002), block(0.0070, 0.013, 0.002), block(0.003, 0.004, 0.001)]),
                           side=(0, 0, 1), cols=range(8), skin="iron", look={"rust": 0.45, "wear": 1.2}, name="lug"))
        parts.append(rivet((0, y - 0.028, s * 0.0168), (0, 0, s), 0.0035, 0.0018))
    return parts


@arm((512, 1024))
def wall_pike():
    """Two metres and more: a slim four-sided spike, long cheeks of iron riveted down the pole, a rag for the wet."""
    y = 1.16
    parts = [haft(-0.83, y + 0.02, 0.0160, 0.0175, 0.0138, rows=30, look={"grip": (-0.25, 0.25, 0.9), "scan": "Wood062", "tint": (0.98, 0.88, 0.76)}, flat=1.0),
             turned([(0, y - 0.040), (0.0165, y - 0.040), (0.0180, y - 0.034), (0.0150, y + 0.020), (0.0100, y + 0.052), (0.0090, y + 0.056), (0, y + 0.075)], 12, creases=(1, 2), skin="iron", name="socket"),
             blade(y + 0.044, 0.225, [(0, 0.014), (0.18, 0.024), (0.45, 0.018), (1, 0.006)], [(0, 0.0125), (0.18, 0.0185), (0.45, 0.0140), (1, 0.005)], fuller=(0.03, 0.0, 0.0), tip=0.30, tip_power=1.1, rows=12, look={"rust": 0.40, "tone": 0.55}),
             turned([(0, -0.880), (0.005, -0.878), (0.0180, -0.830), (0.0180, -0.800), (0, -0.800)], 12, creases=(3,), skin="iron", look={"rust": 0.55}, name="butt"),
             grip(-0.075, 0.085, 0.0176, 0.0176, look={"tint": BLACK, "pitch": 0.019}, swell=0.0, power=2.0),
             grip(0.96, 1.035, 0.0168, 0.0164, "rag", {"pitch": 0.020, "tint": (0.42, 0.15, 0.11)}, swell=0.0035, power=2.0)]
    for s in (-1, 1):
        parts.append(beam([(-0.19, 0.006, 0.002), (-0.18, 0.014, 0.0034), (0.17, 0.018, 0.0034)], cut=0.001, name="langet").move([[0, 1, 0], [1, 0, 0], [0, 0, -1]], (0, 0.96, s * 0.0150)))
        parts += [rivet((0, h, s * 0.0167), (0, 0, s), 0.0042, 0.002) for h in (0.80, 0.92, 1.08)]
    return parts


@arm((512, 1024))
def eel_spear():
    """Three barbed tines on a bridge, lashed to a pole that has been wet since it was cut."""
    y = 0.63
    parts = [haft(-0.76, y + 0.03, 0.0152, 0.0165, 0.0140, rows=26, wobble=0.0010, look={"grip": (-0.22, 0.22, 0.6), "scan": "Wood062", "tint": (0.74, 0.76, 0.70), "cracks": 1.5}, flat=0.96),
             turned([(0, y - 0.050), (0.0165, y - 0.050), (0.0180, y - 0.044), (0.0150, y + 0.02), (0.0120, y + 0.040), (0, y + 0.050)], 12, creases=(1, 2), skin="iron", look={"rust": 0.7}, name="socket"),
             grip(y - 0.150, y - 0.052, 0.0150, 0.0146, "cord", {"pitch": 0.0042, "tint": (0.34, 0.33, 0.26)}, swell=0.0010, power=2.0, risers=()),
             grip(-0.075, 0.085, 0.0168, 0.0162, "cord", {"pitch": 0.0050, "tint": (0.30, 0.28, 0.21)}, swell=0.0, power=2.0)]
    bow = [(s * 0.072, y + 0.036 + 0.040 * (1 - np.cos(a)) , 0) for a in np.linspace(-np.pi / 2, np.pi / 2, 15) for s in (np.sin(a),)]
    parts.append(tube(bow, 0.0085, 8, look={"rust": 0.7}, flat=0.75, name="bridge"))
    for x, up, long in ((-0.072, y + 0.068, 0.205), (0.0, y + 0.034, 0.275), (0.072, y + 0.068, 0.205)):
        lean = 0.10 * x
        parts.append(spike((x, up, 0), (x + lean * 0.6, up + long, 0), 0.0072, 0.0010, 6, skin="iron", look={"rust": 0.62, "wear": 1.4}, cols=(), power=2.2, name="tine"))
        for k, h in enumerate((0.50, 0.68, 0.84)):
            for s in ((-1, 1) if x == 0 else (-np.sign(x),)):
                at = np.array([x + lean * 0.6 * h, up + long * h, 0])
                parts.append(spike(at + [0, 0.004, 0], at + [s * 0.0165, -0.017, 0], 0.0042, 0.0006, 4, rows=4, look={"rust": 0.5, "wear": 1.5}, name="barb"))
    return parts


@arm((512, 1024))
def staff():
    """A road-worn stick, forked at the top, with a thong, a ferrule and a strip of someone's shirt."""
    look = {"grip": (-0.10, 0.12, 0.9), "scan": "Wood062", "tint": (0.86, 0.72, 0.60), "cracks": 1.6, "grain": 1.8, "tile": 0.18, "wear": 1.3}
    parts = [haft(-0.67, 0.98, 0.0165, 0.0135, 0.0190, wobble=0.0055, rows=44, n=12, look=look, flat=0.95, seed=5),
             turned([(0, -0.700), (0.009, -0.698), (0.0155, -0.690), (0.0165, -0.640), (0.0160, -0.636), (0, -0.636)], 12, creases=(4,), skin="iron", look={"rust": 0.6}, name="butt").move(None, (0.004, 0, 0.002)),
             grip(0.20, 0.30, 0.0190, 0.0185, look={"tint": BROWN, "pitch": 0.015}, swell=0.001, power=2.0).move(None, (0.003, 0, 0.002))]
    for (dx, dz), long, thick in (((0.060, 0.018), 0.155, 0.0160), ((-0.055, -0.020), 0.110, 0.0150)):
        s = np.linspace(0, 1, 9)
        path = np.stack([0.006 + dx * s ** 0.8, 0.955 + long * s, dz * s + 0.004 * np.sin(s * 7)], 1)
        parts.append(tube(path, thick * (1 - 0.62 * s ** 1.6), 9, "wood", {**look, "grip": (0, 0, 0)}, name="fork"))
    parts.append(grip(0.905, 0.972, 0.0212, 0.0205, "rag", {"pitch": 0.018, "tint": (0.33, 0.20, 0.16)}, swell=0.004, power=2.0).move(None, (0.004, 0, 0)))
    return parts


@arm((512, 1024))
def bow():
    """A yew stave with horn tips; the string stands on the side of the archer, -x."""
    s = np.linspace(-1, 1, 41)
    a = np.abs(s)
    curve = lambda k: 0.030 - 0.150 * np.abs(k) ** 2.1
    path = np.stack([curve(s) - 0.030, s * 0.80, 0 * s], 1)
    wide = 0.0150 * (1 - 0.52 * a ** 1.5)
    deep = 0.0130 * (1 - 0.50 * a ** 1.5)
    ang = np.linspace(0, 2 * np.pi, 12, endpoint=False)
    c, q = np.cos(ang), np.sin(ang)
    cuts = np.stack([np.stack([np.where(c > 0, 0.62, 1.05) * c * d, q * w], 1) for w, d in zip(wide, deep)])  # flat back, round belly
    look = {"scan": "Wood049", "tint": (0.98, 0.72, 0.50), "grip": (0, 0, 0), "cracks": 0.4, "wear": 1.2, "tile": 0.3}
    nock = lambda k: np.array([curve(k) - 0.030, k * 0.80, 0])
    parts = [sweep(path, cuts, skin="wood", look=look, name="stave"), grip(-0.052, 0.058, 0.0148, 0.0166, look={"tint": BROWN, "pitch": 0.014}, swell=0.0008, power=2.0).move(None, (-0.003, 0, 0))]
    for k in (-1, 1):
        parts.append(spike(nock(k * 0.965), nock(k) + [-0.030, k * 0.036, 0], 0.0088, 0.0030, 8, bow=(0.005, 0, 0), skin="bone", cols=(), name="nock"))
        parts += [ring(k * h - 0.006, k * h + 0.006, 0.0118, 0.0136, 0.0012, "cord", {"pitch": 0.0021, "tint": (0.45, 0.38, 0.28)}, x=curve(h / 0.8) - 0.0315) for h in (0.30, 0.55)]
    top, low = nock(1) + [-0.008, 0.010, 0], nock(-1) + [-0.008, -0.010, 0]
    parts.append(tube([low, low * 0.5 + top * 0.5 + [0, -0.06, 0], low * 0.5 + top * 0.5, low * 0.5 + top * 0.5 + [0, 0.06, 0], top], [0.0014, 0.0014, 0.0021, 0.0014, 0.0014], 5, "cord", {"pitch": 0.0022, "tint": (0.62, 0.55, 0.42)}, name="string"))
    return parts


@arm((256, 512))
def arrow():
    """An ash shaft, a swallow-tailed head, three goose feathers bound on. Stands on its tail, middle at the origin."""
    parts = [tube([(0, y, 0) for y in np.linspace(-0.400, 0.345, 9)], [0.0042] * 9, 8, "wood", {"scan": "Wood049", "tint": (0.95, 0.86, 0.72), "cracks": 0.0}, name="shaft"),
             turned([(0, 0.318), (0.0058, 0.318), (0.0062, 0.324), (0.0045, 0.365), (0, 0.380)], 8, creases=(1,), skin="iron", name="socket"),
             plate([(0.0, -0.010, 0.010, 0.0036), (0.022, -0.017, 0.017, 0.0032), (0.045, -0.010, 0.010, 0.0024), (0.064, -0.0010, 0.0010, 0.0006)], m=5, stations=9, look={"ground": 0.003, "rust": 0.42}).move([[0, -1, 0], [1, 0, 0], [0, 0, 1]], (0, 0.352, 0)),
             ring(-0.262, -0.250, 0.0042, 0.0042, 0.0007, "cord", {"pitch": 0.0012, "tint": (0.42, 0.12, 0.09)}, n=8, power=2.0), ring(-0.386, -0.376, 0.0042, 0.0042, 0.0007, "cord", {"pitch": 0.0012, "tint": (0.42, 0.12, 0.09)}, n=8, power=2.0)]
    for k in range(3):
        a = 2 * np.pi * k / 3 + 0.5
        f = plate([(0.0035, -0.060, 0.058, 0.0009), (0.010, -0.062, 0.040, 0.0007), (0.0165, -0.060, 0.008, 0.0005)], m=5, stations=4, skin="feather", name="feather")
        parts.append(f.move([[np.cos(a), 0, np.sin(a)], [0, 1, 0], [-np.sin(a), 0, np.cos(a)]], (0, -0.318, 0)))
    return parts


# ---- light

@arm((512, 512), glow=True)
def hand_torch():
    """Split pine, a head of pitch-soaked sacking under two iron hoops, burnt through at the top."""
    parts = [haft(-0.185, 0.400, 0.0150, 0.0165, 0.0170, wobble=0.0012, rows=22, n=10, look={"scan": "Wood060", "tint": (0.90, 0.84, 0.78), "burnt": 0.33, "grip": (-0.07, 0.07, 0.7), "cracks": 1.6, "grain": 1.8, "wear": 1.3}, flat=0.92, seed=8),
             knob([(0, 0.325), (0.0170, 0.326), (0.0235, 0.336), (0.0280, 0.352), (0.0320, 0.375), (0.0350, 0.400), (0.0375, 0.425), (0.0385, 0.445), (0.0365, 0.458), (0.028, 0.462), (0, 0.462)], 0.97, 18, "rag",
                  {"pitch": 0.024, "soot": (0.345, 0.430)}, name="head"),
             knob([(0, 0.440), (0.0300, 0.446), (0.0335, 0.460), (0.0300, 0.480), (0.0235, 0.496), (0.0130, 0.507), (0, 0.510)], 0.95, 16, "coal", {}, name="coal")]
    for y, r in ((0.350, 0.0285), (0.436, 0.0392)):
        parts.append(ring(y - 0.0055, y + 0.0055, r, r * 0.97, 0.0022, look={"rust": 0.6, "tone": 0.7}, power=2.0, n=18))
    for k in range(4):  # a cage of four straps that holds the rag on the wood
        a = k * np.pi / 2 + 0.4
        way = np.array([np.cos(a), 0, np.sin(a)])
        path = [way * r + [0, y, 0] for r, y in ((0.0170, 0.300), (0.0200, 0.322), (0.0300, 0.350), (0.0365, 0.395), (0.0408, 0.436), (0.0395, 0.462), (0.0300, 0.484))]
        parts.append(sweep(path, block(0.0024, 0.0085, 0.0007), side=way, cols=range(8), skin="iron", look={"rust": 0.6, "tone": 0.7}, name="strap"))
    return parts


@arm((512, 512), glow=True)
def lantern():
    """An iron lantern of four panes, hung by its ring from the hand: the ring is at the origin."""
    top, low, r = -0.105, -0.285, 0.058
    parts = [tube([(0.026 * np.cos(a), -0.018 + 0.026 * np.sin(a), 0) for a in np.linspace(-np.pi / 2, 1.5 * np.pi, 17)], 0.0030, 6, cap=(False, False), name="ring"),
             turned([(0, -0.036), (0.007, -0.037), (0.010, -0.044), (0.007, -0.051), (0.012, -0.056), (0.030, -0.068), (0.052, -0.088), (0.076, top + 0.004), (0.078, top), (0.070, top - 0.003), (0, top - 0.003)], 16, creases=(4, 7, 8, 9), skin="iron", look={"rust": 0.5, "dents": 1.4}, name="roof"),
             turned([(0, low + 0.006), (0.060, low + 0.006), (0.070, low), (0.072, low - 0.008), (0.068, low - 0.016), (0.052, low - 0.022), (0, low - 0.022)], 16, creases=(1, 2, 4, 5), skin="iron", look={"rust": 0.55, "dents": 1.2}, name="base"),
             turned([(0.047, low + 0.004), (0.050, low + 0.040), (0.050, top - 0.040), (0.047, top)], 14, skin="glass", look={"mid": -0.215}, name="glass"),
             turned([(0, low + 0.006), (0.017, low + 0.007), (0.016, low + 0.045), (0.012, low + 0.052), (0, low + 0.053)], 10, skin="bone", name="candle")]
    for k in range(6):
        a = k * np.pi / 3
        parts.append(tube([(r * np.cos(a), y, r * np.sin(a)) for y in (low - 0.004, -0.195, top)], 0.0036, 6, look={"rust": 0.5}, name="bar"))
    for y in (-0.165, -0.232):
        parts.append(tube([(0.0585 * np.cos(a), y, 0.0585 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 21)], 0.0024, 5, side=(0, 1, 0), look={"rust": 0.5}, cap=(False, False), name="hoop"))
    return parts


# ---- shields: they face +z, the arm lies behind them, top at +y

def disc(r):
    return lambda a: np.stack([r * np.sin(a), r * np.cos(a)], 1)


def dome(depth, r):
    return lambda x, y: depth * (1 - (x * x + y * y) / (r * r))


def straps_for(z, wide=0.036, at=(0.0, 0.0), turn=0.0):
    """An arm loop and a hand grip, laid out along the forearm: elbow end first, `turn` from +x."""
    c, s = np.cos(turn), np.sin(turn)
    spot = lambda u, v: (at[0] + c * u - s * v, at[1] + s * u + c * v, z)
    parts = [strap(spot(0.150, -0.066), spot(0.150, 0.066), 0.094, wide), strap(spot(-0.02, -0.070), spot(-0.02, 0.070), 0.055, 0.030, 0.006)]
    for u in (0.150, -0.02):
        for v in (-0.074, 0.074):
            parts.append(rivet(spot(u, v), (0, 0, -1), 0.0062, 0.0045))
    return parts


def ring_of(r, n, z, size=0.0055, high=0.0032, turn=0.0, skin="iron"):
    return [rivet((r * np.sin(a), r * np.cos(a), z(r)), (0, 0, 1), size, high, skin) for a in np.arange(n) * 2 * np.pi / n + turn]


BACK = {"board": 0.085, "scan": "Wood062", "tint": (0.92, 0.80, 0.70), "scars": 0.2}


@arm((1024, 1024))
def barrel_lid():
    """It kept the herring in: five staves, two battens, a cooper's hoop, the brand still on it."""
    def brand(s):
        x, y = s.p[:, 0], s.p[:, 1] - 0.0
        r = np.hypot(x, y)
        k = bump(r, 0.150, 0.0045) + bump(r, 0.136, 0.0022)
        a = np.arctan2(y + 0.4 * np.abs(x), x * 1.0)
        fish = np.abs(np.abs(x) - 0) * 0
        body = ease(1.10, 0.92, (x / 0.070) ** 2 + ((y - 0.185 + 0.0) / 0.020) ** 2) + ease(0.0, 0.004, 0.016 - np.abs(np.abs(x + 0.083) * 0.9 - np.abs(y - 0.185))) * (np.abs(x + 0.083) < 0.018)
        return np.tile(rgb(0.075, 0.055, 0.045), (len(x), 1)), np.clip(k + body, 0, 1) * 0.9
    r = 0.310
    bend = lambda x, y: 0 * x
    parts, _, _ = board(disc(r), bend, 0.020, {"board": 0.104, "scan": "Wood060", "tint": (1.05, 1.0, 0.94), "paint": brand, "age": -0.15, "scars": 1.2}, {**BACK, "board": 0.104, "scan": "Wood060"},
                        rim=(0.012, 0.0022, {"rust": 0.66, "dents": 1.4}), n=44)
    for y in (-0.170, 0.170):
        half = np.sqrt(r * r - y * y) - 0.020
        parts.append(beam([(-half, 0.034, 0.006), (-half + 0.006, 0.040, 0.010), (half - 0.006, 0.040, 0.010), (half, 0.034, 0.006)], y=y, z=0.0145, cut=0.003, skin="wood", look={"scan": "Wood060", "tint": (0.80, 0.74, 0.70), "cracks": 1.5}, name="batten"))
        parts += [rivet((x, y, 0.0190), (0, 0, 1), 0.0052, 0.0030) for x in (-0.208, -0.104, 0.0, 0.104, 0.208) if abs(x) < half - 0.01]
    # a pot-lid of a boss, beaten out of something else
    parts.append(turned([(0.074, 0.0095), (0.074, 0.0118), (0.060, 0.0130), (0.052, 0.0170), (0.046, 0.0330), (0.030, 0.0480), (0.012, 0.0530), (0, 0.0535)], 24, axis="z", creases=(1, 3), skin="iron", look={"dents": 2.6, "rust": 0.55, "wear": 1.3}, name="boss"))
    parts += ring_of(0.066, 6, lambda _: 0.0125, 0.0045, 0.0028)
    return parts + straps_for(-0.0100, turn=-0.6)


@arm((1024, 1024))
def round_shield():
    """A raider's shield: lime boards under red and bone paint in quarters, an iron boss, a hide-bound rim with clips."""
    def quarters(s):
        a = np.arctan2(s.p[:, 1], s.p[:, 0]) + 0.9 * np.hypot(s.p[:, 0], s.p[:, 1]) / 0.42
        k = ease(-0.02, 0.02, np.sin(4 * a) * np.hypot(s.p[:, 0], s.p[:, 1]))[:, None]
        return rgb(0.34, 0.075, 0.055) * k + rgb(0.56, 0.51, 0.40) * (1 - k), np.ones(len(a))
    r = 0.420
    bend = dome(0.030, r)
    parts, line, way = board(disc(r), bend, 0.012, {"board": 0.095, "paint": quarters, "age": 0.02, "scars": 1.3, "tint": (0.95, 0.86, 0.78)}, BACK, rim=(0.016, 0.0014, {"tint": (0.62, 0.54, 0.48), "pitch": 0}), rim_skin="leather", n=52)
    top = lambda q: 0.030 * (1 - q * q / (r * r)) + 0.006
    parts.append(turned([(0.096, top(0.096) - 0.004), (0.096, top(0.096) + 0.0014), (0.080, top(0.08) + 0.0030), (0.070, 0.0440), (0.066, 0.0600), (0.050, 0.0810), (0.026, 0.0930), (0.008, 0.0965), (0, 0.0970)], 26, axis="z", creases=(1, 3), skin="iron",
                        look={"dents": 2.0, "rust": 0.45, "wear": 1.3}, name="boss"))
    parts += ring_of(0.087, 8, lambda q: top(q) + 0.0022, 0.0055, 0.0036)
    for a in np.arange(8) * np.pi / 4 + 0.2:  # iron clips over the rim
        c, s = np.sin(a), np.cos(a)
        path = [np.array([c * q, s * q, z]) for q, z in ((r - 0.040, 0.0135), (r - 0.010, 0.0100), (r + 0.0052, 0.0070), (r + 0.0066, 0.0), (r + 0.0052, -0.0070), (r - 0.010, -0.0085), (r - 0.034, -0.0060))]
        parts.append(sweep(path, block(0.030, 0.0022, 0.0006), side=(s, -c, 0), cols=range(8), skin="iron", look={"rust": 0.5}, name="clip"))
        parts.append(rivet((c * (r - 0.028), s * (r - 0.028), 0.0142), (0, 0, 1), 0.0045, 0.0028))
    # the grip behind the boss runs right across
    parts.append(beam([(-0.36, 0.020, 0.010), (-0.34, 0.026, 0.014), (0.34, 0.026, 0.014), (0.36, 0.020, 0.010)], z=-0.008 + 0.012, cut=0.004, skin="wood", look={"scan": "Wood060"}, name="bar"))
    return parts + straps_for(0.012, turn=-0.6)


def heater_line(a):
    """Flat top, straight shoulders, a point: half width 0.31, 0.80 high."""
    t = a / (2 * np.pi)
    y = np.interp(np.abs(((t + 0.5) % 1) - 0.5) * 2, [0, 0.27, 0.30, 0.45, 0.62, 0.80, 0.93, 1.0], [0.345, 0.345, 0.325, 0.20, 0.03, -0.20, -0.375, -0.455])
    half = np.interp(np.abs(((t + 0.5) % 1) - 0.5) * 2, [0, 0.27, 0.30, 0.45, 0.62, 0.80, 0.93, 1.0], [0, 0.285, 0.300, 0.302, 0.285, 0.200, 0.080, 0.0])
    return np.stack([half * np.where(t < 0.5, 1, -1), y], 1)


@arm((1024, 1024))
def shield():
    """A castle heater: linen and gesso over boards, the tower of the Morrow half scraped away, a riveted iron rim."""
    def arms(s):
        x, y = s.p[:, 0], s.p[:, 1]
        field, white = rgb(0.115, 0.145, 0.165), rgb(0.60, 0.57, 0.49)
        box = lambda cx, cy, w, h: np.minimum(ease(0.0015, -0.0015, np.abs(x - cx) - w), ease(0.0015, -0.0015, np.abs(y - cy) - h))
        k = np.maximum.reduce([box(0, -0.010, 0.066, 0.120), box(0, 0.125, 0.088, 0.024), *(box(c, 0.166, 0.016, 0.022) for c in (-0.072, -0.024, 0.024, 0.072)), box(0, -0.140, 0.090, 0.018)])
        k = k * (1 - np.maximum(box(0, -0.098, 0.024, 0.034), ease(0.0015, -0.0015, np.hypot(x, y + 0.064) - 0.024))) * (1 - box(0, 0.045, 0.008, 0.032))
        bar = np.maximum(box(0, 0.272, 0.4, 0.010), 0)
        k = np.maximum(k, bar)[:, None]
        return field * (1 - k) + white * k, np.ones(len(x))
    bend = lambda x, y: 0.050 * (1 - (x / 0.302) ** 2) + 0.010 * (1 - ((y + 0.03) / 0.42) ** 2)
    nails = [(x, y) for x, y in ((-0.24, 0.317), (-0.12, 0.317), (0.0, 0.317), (0.12, 0.317), (0.24, 0.317))]
    parts, line, way = board(heater_line, bend, 0.013, {"board": 0.121, "shift": 0.5, "paint": arms, "age": -0.05, "scars": 1.3, "seams": 0.45, "weep": nails}, {**BACK, "board": 0.121, "shift": 0.5},
                             rim=(0.018, 0.0020, {"rust": 0.55, "dents": 1.6, "wear": 1.2}), n=56)
    for k in range(0, 56, 3):
        q = line[k] - way[k] * 0.009
        parts.append(rivet(q + [0, 0, 0.0088], (0, 0, 1), 0.0042, 0.0028))
    return parts + straps_for(0.036, at=(0, 0.04), turn=-0.6)


@arm((1024, 1024))
def sluice_door():
    """A door off the water-works: five oak planks swollen black below, strap hinges, and the wheel's old plate."""
    W, H = 0.285, 0.50
    def tide(s):
        y = s.p[:, 1]
        k = ease(0.05, -0.18, y + 0.05 * noise(s.grit, 14, 3) + 0.02 * noise(s.grit, 60, 4))
        green = ease(0.055, 0.0, np.abs(y + 0.03 + 0.05 * noise(s.grit, 14, 3)))
        return rgb(0.075, 0.068, 0.055) * np.ones((len(y), 1)) + green[:, None] * rgb(0.05, 0.075, 0.03), 0.80 * k + 0.55 * green * (1 - k)
    def line(a):
        t = (a / (2 * np.pi)) * 4
        c = np.array([(0, H), (W, H), (W, -H), (-W, -H), (-W, H), (0, H)])
        d = np.array([0, W, W + 2 * H, 3 * W + 2 * H, 3 * W + 4 * H, 4 * W + 4 * H]) / (4 * W + 4 * H)
        q = np.stack([np.interp(t / 4, d, c[:, k]) for k in (0, 1)], 1)
        return np.sign(q) * np.minimum(np.abs(q), [W, H]) - np.sign(q) * 0.012 * ((np.abs(q[:, :1]) > W - 1e-6) & (np.abs(q[:, 1:]) > H - 0.012))
    bend = lambda x, y: -0.028 * (x / W) ** 2
    look = {"board": 0.114, "scan": "Wood060", "tint": (0.86, 0.84, 0.80), "paint": tide, "age": -0.35, "scars": 1.0, "seams": 1.6}
    parts, _, _ = board(line, bend, 0.026, look, {**look, "tint": (0.90, 0.86, 0.80)}, n=64, rings=(0.0, 0.25, 0.5, 0.72, 0.88, 1.0))
    for y in (-0.340, 0.330):
        x = np.array([-0.284, -0.270, -0.19, -0.095, 0.0, 0.095, 0.17, 0.205, 0.228])
        h = np.array([0.044, 0.050, 0.048, 0.045, 0.042, 0.040, 0.036, 0.052, 0.012])
        parts.append(sweep(np.stack([x, np.full(9, y), bend(x, 0) + 0.0160], 1), np.stack([block(0.0070, q, 0.0014) for q in h]), side=(0, 0, 1), cols=range(8), skin="iron", look={"rust": 0.72, "dents": 1.4}, name="hinge"))
        parts += [rivet((q, y, bend(q, 0) + 0.0195), (0, 0, 1), 0.0080, 0.0050, look={"rust": 0.5}) for q in (-0.235, -0.118, 0.0, 0.118, 0.198)]
        parts.append(tube([(-0.290, y - 0.036, -0.008), (-0.290, y + 0.036, -0.008)], 0.0125, 10, look={"rust": 0.7}, name="knuckle"))
    # the plate the sluice wheel turned in, and the grille over it
    parts.append(turned([(0.086, 0.012), (0.086, 0.0165), (0.080, 0.0185), (0.060, 0.0185), (0.055, 0.0300), (0.040, 0.0330), (0.026, 0.0330), (0.022, 0.0250), (0, 0.0250)], 24, axis="z", at=(0, 0.02, 0), creases=(1, 2, 3, 4, 5, 6, 7), skin="iron", look={"rust": 0.68, "dents": 1.4}, name="plate"))
    parts += [rivet((0.071 * np.cos(a), 0.02 + 0.071 * np.sin(a), 0.0185), (0, 0, 1), 0.0055, 0.0034) for a in np.arange(6) * np.pi / 3]
    parts.append(beam([(-0.255, 0.040, 0.016), (-0.250, 0.046, 0.020), (0.250, 0.046, 0.020), (0.255, 0.040, 0.016)], y=0.20, z=-0.030, cut=0.004, skin="wood", look={"scan": "Wood060", "tint": (0.8, 0.76, 0.7)}, name="brace"))
    parts.append(beam([(-0.255, 0.040, 0.016), (-0.250, 0.046, 0.020), (0.250, 0.046, 0.020), (0.255, 0.040, 0.016)], y=-0.24, z=-0.030, cut=0.004, skin="wood", look={"scan": "Wood060", "tint": (0.8, 0.76, 0.7)}, name="brace"))
    return parts + straps_for(-0.018, turn=-0.6)
