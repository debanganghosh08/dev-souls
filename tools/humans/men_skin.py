"""The skin of the men, one set of sheets for all of them (tools/build_men.py --sheets), painted from the place it has on the plain
head, as hero_skin.py does for the women. assets/textures/men/:
    Men_paint    R uneven tone (0.5: none), G lips, B redness, A freckles and small marks
    Men_form     R the dark of lids, G free, B hollows (ambient light), A roughness
    Men_hairs    R how far inside the hair (0.5: its edge, 1: 40 mm in), G how thick a beard grows, B single short hairs, A folds of age
    Men_normal   the finest level of the sculpt, and pores    Men_old: the same with the folds of an old face
    Men_brows    one brow a row (hero_skin.BOX)"""
import men_tangents
import hero_skin as hs
import men_face
import men_real
import numpy as np
from heroine import mm
from PIL import Image
from scipy import ndimage as nd
from scipy.spatial import cKDTree
from tailor import ease

SIZE = (2048, 1600)
# the lines age draws: points (x to either side, y) in mm of the face, how wide and how deep in mm
FOLDS = [([(0, 26), (18, 28), (34, 25), (46, 19)], 1.5, 0.34), ([(0, 34.5), (18, 37), (36, 33), (50, 26)], 1.6, 0.40), ([(0, 43), (20, 45.5), (38, 41), (50, 35)], 1.6, 0.30),
         ([(5.5, 7), (6.5, 14), (6, 23)], 1.4, 0.42), ([(47, 2), (55, 8), (62, 12)], 1.1, 0.30), ([(48, -1), (57, 1), (65, 2)], 1.1, 0.32), ([(47, -5), (56, -8), (63, -13)], 1.1, 0.28),
         ([(16, -9), (24, -14.5), (33, -15.5), (42, -11)], 1.5, 0.34), ([(18, -15), (27, -21), (38, -22), (46, -17)], 2.1, 0.30),
         ([(17, -32), (23, -42), (29, -54), (32, -66)], 2.0, 0.75), ([(30, -77), (32, -87), (30, -98)], 1.6, 0.42), ([(38, -42), (45, -55), (48, -70), (45, -84)], 2.2, 0.26),
         ([(0, -91), (9, -92), (17, -96)], 1.8, 0.35), ([(0, -146), (22, -143), (44, -134)], 1.8, 0.40), ([(0, -160), (22, -157), (46, -148)], 1.8, 0.36)]


def scalp(p):
    """How far inside the hair a point of the head lies, in mm: a man's own line, higher at the temples, down before the ear."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    front = y - (57 + 9.0 * np.exp(-((x - 37) / 12) ** 2) - 0.0075 * np.clip(x - 40, 0, 99) ** 2 * 1.6)
    side = np.minimum(-37 - z - 0.15 * np.clip(y - 25, 0, 40) - 0.38 * np.clip(20 - y, 0, 60), (y + 22) * 0.9 + 0.5 * np.clip(-62 - z, 0, 40))  # the temple, and the lock before the ear
    nape = y + 66 + 0.10 * (z + 150)
    ear = (np.sqrt(((x - 76) / 16) ** 2 + ((y + 28) / 40) ** 2 + ((z + 84) / 25) ** 2) - 1.0) * 24
    behind = np.where(z < -84, nape, 99)
    return np.minimum(np.minimum(np.maximum(front, side), behind), ear)


def beard(p, lip, name):
    """0..1 how thick a beard grows: over the lip, round the mouth, along the jaw to the ear; never on lips or nose, thin at its edges."""
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    a = np.degrees(np.arctan2(x, z + 72))  # round the face: 0 the middle, 90 before the ear
    top = np.interp(a, [0, 18, 26, 34, 50, 68, 84, 94], [-45, -47, -56, -62, -57, -44, -12, 14])
    low = np.interp(a, [0, 25, 50, 75, 95], [-142, -140, -128, -106, -88])
    cheek = ease(-9, 8, top - y) * ease(-8, 9, y - low)
    ear = np.sqrt(((x - 76) / 14) ** 2 + ((y + 28) / 38) ** 2 + ((z + 84) / 22) ** 2)
    out = cheek * ease(-88, -78, z) * ease(1.0, 1.25, ear)
    bare = np.where(lip < 2.5, ease(1.02, 1.16, lip), 1)  # the red, and a breath about it
    corner = np.exp(-(((x - 29) / 5) ** 2 + ((y + 74) / 7) ** 2))
    chin = 1 - 0.55 * np.exp(-(((x - 15) / 7) ** 2 + ((y + 89) / 6) ** 2))  # thin beside the tuft under the lip
    ditch = 1 - 0.45 * np.exp(-(x / 2.5) ** 2) * ease(-62, -56, y)
    return np.clip(out * bare * chin * ditch * (1 - 0.35 * corner), 0, 1) * (name == "face")


def folds(p):
    """Depth in mm of the lines of an old face at every point (0: none)."""
    x, y = np.abs(p[:, 0]), p[:, 1]
    out = np.zeros(len(p))
    wave = 1.3 * hs.noise(p, 17, 71)
    q = np.stack([x, y + wave * ease(20, 26, y)], 1)
    for line, wide, deep in FOLDS:
        a = np.array(line, float)
        s = np.linspace(0, len(a) - 1, 120)
        c = np.stack([np.interp(s, np.arange(len(a)), a[:, k]) for k in (0, 1)], 1)
        d, k = cKDTree(c).query(q, distance_upper_bound=9)
        ok = np.isfinite(d)
        end = np.sin(np.pi * np.clip(0.12 + 0.80 * s[k[ok]] / s[-1], 0, 1)) if line[0][0] > 1 else np.cos(0.5 * np.pi * np.clip(s[k[ok]] / s[-1] * 1.02, 0, 1)) ** 0.5
        out[ok] = np.maximum(out[ok], deep * end * (np.exp(-(d[ok] / wide) ** 2) - 0.25 * np.exp(-((d[ok] - 2.2 * wide) / wide) ** 2)))
    return out * ease(-62, -50, p[:, 2])


def draw():
    """-> {name: picture}, and the plan by which every head finds its place on them."""
    was, hs.SIZE["head"] = hs.SIZE["head"], SIZE
    try:
        it = men_face.plain()
        m, part = it.m, it.part
        plan = hs.plan_of(m, part)
        fine = men_real.mesh(3)
        show = np.ones(len(m.tris), bool)
        there, normal, place, t, b = hs.bake("head", plan, m, part, fine, fine.islands(), show, men_tangents.of(m, hs.laid(m, part, plan)[0]))
        paint, form, rise = hs.head_paint(m, part, plan, show, (there, t, b))
    finally:
        hs.SIZE["head"] = was
    p = mm(place[there])
    at = lambda a: (a[m.tris[t, 0]] * (1 - b.sum(1)) + a[m.tris[t, 1]] * b[:, 0] + a[m.tris[t, 2]] * b[:, 1]).astype("f4")
    name = part[m.face_of[t]]
    lip = at(np.minimum(it.head.lip, 3.0))
    small = hs.noise(p, 3.1, 81)
    hair = np.clip(0.5 + (scalp(p) + 2.0 * hs.noise(p, 8, 82) + 1.2 * small) / 80, 0, 1) * (name != "ear")
    grows = beard(p, lip, name)
    grows = np.clip(grows * (1 + 0.25 * hs.noise(p, 9, 83) * (grows < 0.95)), 0, 1)
    old = folds(p) * (name == "face")
    full = lambda a: hs.spread(np.where(there, 0, 0).astype("f4")[:, None] if a is None else put(a, there), there, SIZE)[..., 0]
    hairs = short_hairs((hair > 0.47) | (grows > 0.02), there)
    out = {"Men_hairs": Image.fromarray((np.clip(np.dstack([full(hair), full(grows), hairs, full(np.clip(old * 1.6, 0, 1))]), 0, 1) * 255 + 0.5).astype("u1"), "RGBA")}
    form = np.asarray(form).copy()
    form[..., 1] = 0
    out["Men_form"], out["Men_paint"] = Image.fromarray(form, "RGBA"), paint
    calm = 1 - 0.95 * ease(-118, -140, p[:, 1])
    normal[..., :2] *= hs.spread(put(calm, there), there, SIZE)
    per_mm = plan[0][2] * density(m, part)
    print("  points a millimetre of the face:", round(per_mm, 2))
    for tag, more in (("Men_normal", 0), ("Men_old", 1)):
        n = normal.copy()
        dy, dx = np.gradient(rise)
        n[..., 0] -= dx * 5.0
        n[..., 1] += dy * 5.0
        if more:
            dy, dx = np.gradient(nd.gaussian_filter(-full(old), 0.8))
            n[..., 0] -= dx * per_mm * 1.25
            n[..., 1] += dy * per_mm * 1.25
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        out[tag] = Image.fromarray(((n * 0.5 + 0.5) * 255 + 0.5).clip(0, 255).astype("u1"), "RGB")
    out["Men_brows"] = brows()
    return out, plan


def put(a, there):
    out = np.zeros((len(there), 1), "f4")
    out[there, 0] = a
    return out


def density(m, part):
    """uv a millimetre, on the face."""
    k = np.nonzero(part[m.face_of] == "face")[0]
    uv, v = m.uv[m.corners[k]], m.v[m.tris[k]] * 1e3
    e, f = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    flat = np.abs(e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0])
    return float(np.sqrt(np.median(flat / np.linalg.norm(np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]), axis=1))))


def short_hairs(where, there, count=90000, seed=9):
    """Hairs of two or three millimetres lying down the skin, wherever hair or beard may grow."""
    rng = np.random.default_rng(seed)
    w, h = SIZE
    spots = np.nonzero(there)[0][where]
    pick = rng.choice(spots, count)
    x, y = pick % w + rng.random(count), pick // w + rng.random(count)
    turn, much, long = rng.normal(0, 0.38, count), rng.uniform(0.35, 1.0, count), rng.uniform(4, 9, count)
    out = np.zeros((h, w), "f4")
    for s in np.linspace(0, 1, 14):
        px, py = x + np.sin(turn) * long * s, y - np.cos(turn) * long * s  # the face stands on its head in the sheet
        i, j = np.floor(px - 0.5).astype(int), np.floor(py - 0.5).astype(int)
        for di in (0, 1):
            cover = (1 - np.abs(px - 0.5 - i - di)) * much * (1 - 0.5 * s)
            ok = (i + di >= 0) & (i + di < w) & (j >= 0) & (j < h)
            np.maximum.at(out, (j[ok], i[ok] + di), cover[ok])
    return out


def brows():
    """Straighter, lower and thicker than hers: worn, heavy, thin, bushy."""
    was = dict(hs.BROWS)
    hs.BROWS.clear()
    hs.BROWS.update({"worn": ([11, 19, 28, 37, 46, 55], [14.2, 14.8, 15.6, 16.4, 15.0, 10.8], [4.2, 5.2, 5.0, 4.2, 3.0, 1.2], 900),
                     "heavy": ([9.5, 18, 28, 38, 47, 56.5], [13.4, 14.2, 15.2, 16.2, 14.8, 10.2], [5.0, 6.2, 6.2, 5.2, 3.8, 1.5], 1350),
                     "thin": ([12.5, 20, 28, 37, 45, 53], [14.8, 15.4, 16.2, 16.8, 15.2, 11.4], [3.4, 4.2, 4.0, 3.4, 2.4, 1.0], 640),
                     "bushy": ([10, 18, 28, 38, 47, 56], [14.0, 14.8, 15.8, 16.8, 14.8, 10.0], [5.0, 6.6, 6.6, 5.6, 4.2, 1.8], 760)})
    try:
        return hs.brows(1024, 512)
    finally:
        hs.BROWS.clear()
        hs.BROWS.update(was)
