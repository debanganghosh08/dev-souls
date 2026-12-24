"""The crowd of tools/build_folk.py: one body with a chest of clothes that all fit it. A person of data/npcs.json or a
kind of data/enemies.json then names the pieces it wears (scripts/systems/human_look.gd). Metres, y up, facing +z.

Everything is cut on the wanderer's figure: Frame bends a body until its joints stand at the wanderer's heights, the
tailoring of tailor/gear/plate/mantle is done there, and the finished pieces are bent back."""
import copy

import numpy as np
from scipy.interpolate import PchipInterpolator

import beard
import gear
import geom
import mantle
import plate
import tailor
from tailor import ease

ROBE = "clothes/donitz_monk_robe"
# name -> (garment, how it is altered, triangles, sheet)
CUTS = {
    "Coat": (ROBE, {"unrope": True, "uncape": True, "sleeveless": True, "skirt": {"top": 0.98, "front": 0.80, "back": 0.70, "hem": 0.47}}, 2200, "Robe"),
    "Tunic": (ROBE, {"unrope": True, "uncape": True, "sleeveless": True, "skirt": {"top": 0.98, "front": 0.61, "back": 0.61, "hem": 0.66, "rides": 0.70}}, 1700, "Robe"),
    "Gown": (ROBE, {"unrope": True, "uncape": True, "sleeveless": True, "skirt": {"top": 0.98, "front": 0.05, "back": 0.05, "hem": 0.13, "rides": 0.42}}, 2200, "Robe"),
    "Habit": (ROBE, {"unrope": True, "uncape": True, "sleeve": {"share": 0.85}, "skirt": {"top": 0.98, "front": 0.05, "back": 0.05, "hem": 0.13, "rides": 0.42}}, 2900, "Robe"),
    "Rags": (ROBE, {"unrope": True, "uncape": True, "sleeve": {"share": 0.6, "end": 0.62}, "skirt": {"top": 0.98, "front": 0.88, "back": 0.76, "hem": 0.36}}, 2800, "Robe"),
    "Cape": (ROBE, {"cape": True}, 1200, "Robe"),
    "Mail": ("clothes/rehmanpolanski_viking_tunic", {"hug": [0.5, 1.26]}, 2400, "Mail"),
    "Jersey": ("clothes/toigo_fisherman_sweater", {}, 1900, "Knit"),
    "Smock": ("clothes/toigo_fisherman_sweater", {"hang": 0.9}, 1900, "Weave"),
    "Shirt": ("clothes/toigo_fisherman_sweater", {"hug": [0.5, 1.0], "hollow": [0.17, 1.40]}, 1500, "Weave"),
    "Skirt": ("clothes/toigo_long_full_skirt", {"skirt": {"top": 0.98, "front": 0.05, "back": 0.05, "hem": 0.16, "rides": 0.42, "room": 0.0}}, 2200, "Weave"),
    "Trousers": ("clothes/toigo_wool_pants", {"hug": [0.42, 0.2], "above": 0.29}, 900, "Trousers"),
    "Boots": ("clothes/rehmanpolanski_viking_boots", {"least": 400}, 1200, "Boots"),
    "Hood": ("clothes/donitz_monk_robe_hood", {"droop": {"near": 0.03, "share": 0.35}}, 1400, "Robe"),
    "Crop": ("hair/short02", {}, 1300, "Hair_crop"),
    "Swept": ("hair/short03", {}, 1000, "Hair_swept"),
    "Short": ("hair/short04", {}, 1050, "Hair_short"),
    "Bob": ("hair/bob02", {}, 1200, "Hair_bob"),
    "Long": ("hair/long01", {}, 1700, "Hair_long"),
    "Braid": ("hair/braid01", {}, 1800, "Hair_braid"),
}
TILES = {"Cap": 3.0, "Wide": 3.0, "Scarf": 3.0, "Skirt": 4.0, "Shirt": 3.0, "Smock": 3.0}  # what these are painted with repeats
FACE = {"Brows": ("eyebrows/%s", None, "Brows"), "Lashes": ("eyelashes/eyelashes01", None, "Lashes"), "Eyes": ("eyes/low-poly", None, "Eyes")}
STRAPS = {"belt": 1.105, "bracer": [0.40, 0.90], "strap": [[-0.115, 1.56, 0.0], [0.04, 1.33, 0.17], [0.13, 1.04, -0.14]],
          "bag": {"y": 0.99, "out": [0.42, 0, -0.91], "size": [0.25, 0.20, 0.085]}}
MARKS = ("Foot.L", "LowerLeg.L", "UpperLeg.L", "Chest", "Neck", "Head")


def sewn(robe, shirt, sleeves=True):
    """A sleeveless robe and the shirt under it as one garment, for what is strapped over both. `sleeves` apart, for
    whoever asks after the trunk alone."""
    out = copy.copy(robe)
    out.verts, out.weights = np.concatenate([robe.verts, shirt.verts]), np.concatenate([robe.weights, shirt.weights])
    out.skin, out.edge = np.concatenate([robe.skin, shirt.skin]), np.concatenate([robe.edge, shirt.edge])
    out.tris = np.concatenate([robe.tris, shirt.tris + len(robe.verts)])
    out.piece = np.concatenate([robe.piece, np.full(len(shirt.verts), robe.piece.max() + 1)])
    arm = np.arange(len(out.verts)) >= len(robe.verts)
    if sleeves:
        out.piece[arm & (np.abs(out.verts[:, 0]) > 0.25)] = out.piece.max() + 1
    return out


class Frame:
    """The bend between a body's own shape and the wanderer's."""

    def __init__(self, own, top, model, model_top):
        a = np.array([-0.2, 0.0] + [own[m][1] for m in MARKS] + [top, top + 0.4])
        b = np.array([-0.2, 0.0] + [model[m][1] for m in MARKS] + [model_top, model_top + 0.4])
        self.y = np.linspace(a[0], a[-1], 6000)
        self.to = PchipInterpolator(a, b)(self.y)
        self.wide = model["UpperArm.L"][0] / own["UpperArm.L"][0]

    def bend(self, v):
        return np.stack([v[:, 0] * self.wide, np.interp(v[:, 1], self.y, self.to), v[:, 2] * self.wide], 1)

    def back(self, v, n):
        y = np.interp(v[:, 1], self.to, self.y)
        steep = np.interp(y, self.y, np.gradient(self.to, self.y))
        m = np.stack([n[:, 0] * self.wide, n[:, 1] * steep, n[:, 2] * self.wide], 1)
        return np.stack([v[:, 0] / self.wide, y, v[:, 2] / self.wide], 1), m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)


def dome(points, rim, rings, height, bones, waves=(0.0, 0.0), out=0.012, cols=33, tip=0.0, soft=0.0):
    """A hat: turned on the outline the head has at `rim`, with a brim of `rings` (times the outline, height)."""
    k = points[:, 1] > rim - 0.012
    top = points[:, 1].max()
    mid = np.array([0.0, (points[k][:, 2].max() + points[k][:, 2].min()) / 2])
    th = np.linspace(-np.pi, np.pi, cols)
    base = plate.reach(points[k][:, [0, 2]], mid, th) + out
    for _ in range(6):
        side = (np.roll(base[:-1], 1) + np.roll(base[:-1], -1))
        base = 0.5 * base + 0.25 * side[np.r_[0:cols - 1, 0]]
    crown = top + height - rim
    all_rings = list(rings) + [(max(np.cos(q), 0.0) ** (0.62 + 0.2 * (soft > 0)), 0.012 + np.sin(q) * (crown - 0.012)) for q in np.linspace(0, np.pi / 2, 8)]
    rows, uv, run, last = [], [], 0.0, None
    for f, y in all_rings:
        over = max(f - 1.0, 0.0)
        r = base * f * (1 + 0.02 * np.sin(3 * th + 1))
        r = r * (1 + soft * np.sin(np.pi * np.clip(y / crown, 0, 1)) * (0.9 + 0.5 * np.sin(7 * th + 9 * y / crown) + 0.4 * np.sin(4 * th + 2)))
        sag = over * (waves[0] * np.sin(2 * th + 0.7) + waves[1] * np.sin(5 * th))
        lean = tip * max(y, 0.0)
        p = np.stack([mid[0] + r * np.sin(th) + lean * 0.4, rim + y + sag, mid[1] + r * np.cos(th) - lean], 1)
        run += 0.0 if last is None else np.linalg.norm(p - last, axis=1).mean()
        last = p
        rows.append(p)
        uv.append(np.stack([th * 0.12 / plate.TILE, np.full(cols, run / plate.TILE)], 1))
    heap = gear.Heap()
    heap.grid(np.stack(rows), np.stack(uv))
    w = np.zeros((heap.n, len(bones)))
    w[:, bones.index("Head")] = 1
    return plate.finish(heap, w)


def kerchief(body, bones, weights):
    """A cloth tied round head and neck, gathered at the nape. The face is cut out of it by the distance to an oval."""
    h = body.joints["Head"]
    v = body.verts[:13380]
    keep = (weights[:13380][:, [bones.index("Head"), bones.index("Neck")]].sum(1) > 0.2) & (np.abs(v[:, 0]) < 0.13)
    p, w = v[keep], weights[:13380][keep]
    top = p[:, 1].max()
    skull = p[p[:, 1] > h[1] + 0.05]
    mid = np.array([0.0, (skull[:, 2].max() + skull[:, 2].min()) / 2 - 0.008])
    th = np.linspace(-np.pi, np.pi, 53)
    ys = np.linspace(h[1] - 0.115, top - 0.034, 19)
    r = plate.table_of(p, ys, th, np.tile(mid, (19, 1)), 0.011, 0.0)
    r = np.maximum(plate.calm(r, 5), r * 0.985) + 0.010
    behind = np.exp(-((np.abs(th) - np.pi) / 0.7) ** 2)[None] * ease(h[1] + 0.05, h[1] - 0.06, ys)[:, None]
    r = r + 0.016 * behind + 0.0028 * np.sin(11 * th + 1)[None] * ease(h[1] + 0.09, h[1] - 0.02, ys)[:, None]
    rows, high = [r[k] for k in range(19)], list(ys)
    for q in np.linspace(0, np.pi / 2, 7)[1:]:  # over the crown
        rows.append(r[-1] * np.cos(q) ** 0.9 if q < 1.57 else r[-1] * 0)
        high.append(ys[-1] + np.sin(q) * 0.044)
    rows, high = np.array(rows), np.array(high)
    grid = np.stack([mid[0] + rows * np.sin(th), np.tile(high[:, None], (1, 53)), mid[1] + rows * np.cos(th)], -1)
    heap = gear.Heap()
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(grid, axis=0), axis=2).mean(1))])
    heap.grid(grid, np.stack([np.tile(th * 0.1 / plate.TILE, (len(rows), 1)), np.tile(run[:, None] / plate.TILE, (1, 53))], -1))
    from scipy.spatial import cKDTree
    q = np.concatenate(heap.v)
    x = w[cKDTree(p).query(q, k=8)[1]].mean(1)
    out = plate.finish(heap, x)
    q = out[0]
    oval = (np.hypot(q[:, 0] / 0.065, (q[:, 1] - h[1] - 0.021) / 0.090) - 1) * 0.075
    return (*out, np.where(q[:, 2] > h[2] + 0.01, oval, 1.0))


def band(points, y, half, bones):
    """A strip of cloth bound round the head at a height."""
    p = points[np.abs(points[:, 1] - y) < half + 0.01]
    mid = np.array([0.0, (p[:, 2].max() + p[:, 2].min()) / 2])
    th = np.linspace(-np.pi, np.pi, 41)
    ys = y + half * np.array([-1.0, -0.85, -0.3, 0.3, 0.85, 1.0])
    rows = np.array([plate.reach(p[np.abs(p[:, 1] - q) < 0.012][:, [0, 2]], mid, th) for q in ys])
    rows = plate.calm(rows, 3) + np.array([0.001, 0.005, 0.006, 0.006, 0.005, 0.001])[:, None]
    lean = 0.004 * np.cos(th)[None]
    heap = gear.Heap()
    heap.grid(np.stack([mid[0] + rows * np.sin(th), ys[:, None] + lean, mid[1] + rows * np.cos(th)], -1),
              np.stack([np.tile(th * 0.1 / plate.TILE * 3, (6, 1)), np.tile(ys[:, None] / plate.TILE * 3, (1, 41))], -1))
    return plate.finish(heap, np.eye(len(bones))[[bones.index("Head")] * heap.n])


def great_helm(points, joint, bones):
    """A closed helm: walls down to the collar, a slit to see through, breaths punched below it."""
    y = joint["Head"][1]
    rim = y - 0.055
    k = (points[:, 1] > y - 0.03) & (np.abs(points[:, 0]) < 0.12)
    top = points[:, 1].max() + 0.018
    p = points[k][:, [0, 2]]
    mid = np.array([0.0, (p[:, 1].max() + p[:, 1].min()) / 2])
    th = np.linspace(-np.pi, np.pi, 49)
    r = plate.reach(p, mid, th) + 0.016
    r = np.maximum(r, 0.094)
    for _ in range(5):
        r = 0.5 * r + 0.25 * (np.roll(r[:-1], 1) + np.roll(r[:-1], -1))[np.r_[0:48, 0]]
    r += 0.012 * np.exp(-(th / 0.12) ** 2)  # the keel down the face
    eyes = y + 0.083
    ys = [rim - 0.004, rim, rim + 0.008, rim + 0.012, eyes - 0.052, eyes - 0.046, eyes - 0.0065, eyes + 0.0065, eyes + 0.040, eyes + 0.046, top - 0.022, top - 0.008, top, top + 0.006, top + 0.009]
    f = [0.97, 1.05, 1.06, 1.02, 1.0, 1.025, 1.025, 1.025, 1.025, 1.0, 0.975, 0.95, 0.90, 0.5, 0.0]
    heap = gear.Heap()
    grid = np.stack([np.stack([mid[0] + r * k * np.sin(th), np.full(49, q), mid[1] + r * k * np.cos(th)], 1) for q, k in zip(ys, f)])
    heap.grid(grid, np.stack([np.tile(th * 0.12 / plate.TILE, (len(ys), 1)), np.tile(np.array(ys)[:, None] / plate.TILE, (1, 49))], -1))
    v, t, u, w = plate.finish(heap, np.eye(len(bones))[[bones.index("Head")] * heap.n])
    c = v[t].mean(1)
    a = np.arctan2(c[:, 0], c[:, 2] - mid[1])
    slit = (np.abs(c[:, 1] - eyes) < 0.0065) & (np.abs(a) < 1.0) & (np.abs(a) > 0.10)
    return v, t[~slit], u, w


def cup(at, axis, out, size, bones, weights, lames=3):
    """A pauldron or an elbow: overlapping half shells round a joint, open towards the body."""
    heap = gear.Heap()
    axis, out = axis / np.linalg.norm(axis), out - axis * (out @ axis / (axis @ axis))
    out = out / np.linalg.norm(out)
    side = np.cross(axis, out)
    for k in range(lames):
        a = np.linspace(-1.75, 1.75, 17)
        s = np.linspace(0, 1, 7)
        grow = size * (1 + 0.05 * (lames - 1 - k))
        start, reach = -0.55 * size + k * size * 0.62, size * 0.95
        prof = np.sin(np.clip(0.25 + s * 1.35, 0, np.pi / 2)) if k == 0 else 1 - 0.10 * s
        r = np.concatenate([[grow * prof[0] - 0.006], grow * prof, [grow * prof[-1] - 0.006]])
        d = start + reach * np.concatenate([[0], s, [1]])
        p = at + d[:, None, None] * axis + r[:, None, None] * (np.cos(a)[None, :, None] * out + np.sin(a)[None, :, None] * side)
        heap.grid(p, np.stack([np.tile(a * size / plate.TILE, (len(d), 1)), np.tile(d[:, None] / plate.TILE, (1, len(a)))], -1))
    w = np.zeros((heap.n, len(bones)))
    for n, x in weights.items():
        w[:, bones.index(n)] = x
    return plate.finish(heap, w)


def join(*parts):
    v, t, u, w, at = [], [], [], [], 0
    for a, b, c, d in parts:
        v.append(a), t.append(b + at), u.append(c), w.append(d)
        at += len(a)
    return np.concatenate(v), np.concatenate(t), np.concatenate(u), np.concatenate(w)


def tube_on(limb_points, a, b, span, margin, bones, bone, rows=7, flare=0.0):
    """Plate round a limb from a to b."""
    ln, into, back = plate.limb(a, b)
    p = into(limb_points)
    p = p[(np.hypot(p[:, 0], p[:, 2]) < 0.16) & (p[:, 1] > -0.05) & (p[:, 1] < ln + 0.05)]
    th = np.linspace(-np.pi, np.pi, 21)
    ys = np.linspace(span[0], span[1], rows) * ln
    mids = np.array([p[np.abs(p[:, 1] - y) < 0.035][:, [0, 2]].mean(0) for y in ys])
    tb = plate.calm(plate.table_of(p, ys, th, mids, 0.035, margin), 4) + (flare * np.linspace(1, 0, rows))[:, None]
    heap = gear.Heap()
    plate.shell(heap, tb, ys, th, mids, np.full(21, ys[0]), np.full(21, ys[-1]), rows, frame=back)
    return plate.finish(heap, np.eye(len(bones))[[bones.index(bone)] * heap.n])


def gorget(points, bones):
    """The collar between helm and breast."""
    p = points[(np.abs(points[:, 0]) < 0.15) & (points[:, 1] > 1.42)]
    th = np.linspace(-np.pi, np.pi, 33)
    ys = np.linspace(1.46, 1.63, 9)
    mid = np.array([0.0, p[np.abs(p[:, 1] - 1.56) < 0.03][:, 2].mean()])
    tb, last = [], None
    for y in ys:
        k = np.abs(p[:, 1] - y) < 0.02
        last = plate.reach(p[k][:, [0, 2]], mid, th) if k.sum() > 6 else last
        tb.append(last)
    tb = plate.calm(np.maximum.accumulate(np.array(tb)[::-1], 0)[::-1], 5) + 0.020 + 0.012 * np.linspace(0, 1, 9)[:, None] ** 3
    heap = gear.Heap()
    plate.shell(heap, tb, ys, th, np.tile(mid, (9, 1)), np.full(33, 1.465) + 0.02 * np.cos(2 * th), np.full(33, 1.625), 8)
    w = np.zeros((heap.n, len(bones)))
    w[:, bones.index("Chest")], w[:, bones.index("Neck")] = 0.7, 0.3
    return plate.finish(heap, w)


def faulds(cloth, bones):
    """Hoops of plate over the hips."""
    used = np.unique(cloth.tris)
    p = cloth.verts[used]
    p = p[(np.abs(p[:, 0]) < 0.24) & (p[:, 1] < 1.2)]
    th = np.linspace(-np.pi, np.pi, 37)
    out = []
    for k in range(4):
        hi, lo = 1.13 - 0.062 * k, 1.13 - 0.062 * k - 0.085
        ys = np.linspace(lo - 0.01, hi + 0.01, 5)
        mids = np.array([[0.0, p[np.abs(p[:, 1] - 1.02) < 0.03][:, 2].mean()]] * 5)
        tb = np.maximum.accumulate(plate.calm(plate.table_of(p, ys, th, mids, 0.03, 0.016 + 0.006 * k), 6)[::-1], 0)[::-1]
        tb += np.linspace(0.010, 0.0, 5)[:, None]
        heap = gear.Heap()
        dip = 0.012 * np.cos(2 * th)
        plate.shell(heap, tb, ys, th, mids, lo + dip, hi + dip * 0.3, 4)
        w = np.zeros((heap.n, len(bones)))
        v = np.concatenate(heap.v)
        leg = 0.10 * k
        left = np.clip(v[:, 0] / 0.2 * 0.5 + 0.5, 0, 1)
        w[:, bones.index("Body")], w[:, bones.index("UpperLeg.L")], w[:, bones.index("UpperLeg.R")] = 1 - leg, leg * left, leg * (1 - left)
        out.append(plate.finish(heap, w))
    return join(*out)


def apron(gown, bib=False):
    """Cut from the front of the gown it is worn over, and lifted off it."""
    v, tris, weights = gown.verts, gown.tris, gown.weights
    a = np.abs(np.arctan2(v[:, 0], v[:, 2]))
    piece = gown.piece
    main = piece == np.bincount(piece[tris[:, 0]]).argmax()
    y = v[:, 1]
    n = geom.smooth_normals(v, tris)
    wide = 0.20 + 0.03 * ease(1.0, 0.4, y)
    inside = main & (np.abs(v[:, 0]) < wide) & (n[:, 2] > -0.05) & (y > (0.40 if bib else 0.24)) & (y < (1.36 if bib else 1.10)) & ((y < 1.10) | (np.abs(v[:, 0]) < 0.115)) & (a < 1.7)
    used, t = geom.compact(tris[inside[tris].all(1)], len(v))
    p = v[used] + n[used] * (0.026 + 0.006 * ease(1.05, 0.5, v[used][:, 1]))[:, None]
    under, out = v[used], n[used]
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    e = np.unique(np.concatenate([e, e[:, ::-1]]), axis=0)
    count = np.maximum(np.bincount(e[:, 0], minlength=len(p)), 1)[:, None]
    for _ in range(8):  # stiffer than what it hangs over
        p = 0.5 * p + 0.5 * np.stack([np.bincount(e[:, 0], p[e[:, 1], c], len(p)) for c in range(3)], 1) / count
        p = p + out * np.clip(0.021 - ((p - under) * out).sum(1), 0, None)[:, None]
    # how far from the cut edge, for the fray
    from scipy.spatial import cKDTree
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
    pair, count = np.unique(e, axis=0, return_counts=True)
    rim = np.unique(pair[count == 1])
    edge = cKDTree(p[rim]).query(p)[0]
    return p, t, np.stack([p[:, 0], p[:, 1]], 1) / plate.TILE, weights[used], np.maximum(edge, 0.004)


def bundle(top, bones):
    """A load of sticks across the shoulders, corded."""
    heap, rng = gear.Heap(), np.random.default_rng(4)
    back = top.verts[(np.abs(top.verts[:, 0]) < 0.12) & (np.abs(top.verts[:, 1] - 1.34) < 0.05)][:, 2].min()
    for k in range(17):
        a, r = k * 2.399, 0.026 * np.sqrt(k)
        mid = np.array([rng.normal(0, 0.03), 1.36 + r * np.sin(a) * 1.05, back - 0.125 + r * np.cos(a)])
        half = np.array([0.36 + rng.random() * 0.12, rng.normal(0, 0.03), rng.normal(0, 0.02)])
        path = np.array([mid - half, mid - half * 0.3 + rng.normal(0, 0.006, 3), mid + half * 0.3 + rng.normal(0, 0.006, 3), mid + half])
        thick = 0.011 + 0.007 * rng.random()
        th = np.linspace(0, 2 * np.pi, 7)
        ring = np.stack([path + thick * (np.cos(q) * np.array([0, 1, 0]) + np.sin(q) * np.array([0, 0, 1])) for q in th])
        heap.grid(ring, np.stack(np.meshgrid(np.linspace(0, 1.5, 4), th * 0.05 + k * 0.13), -1))
        for end, s in ((path[0], -1), (path[-1], 1)):
            cap = np.stack([np.repeat((end + [0.004 * s, 0, 0])[None], 7, 0), ring[:, 0 if s < 0 else -1]])
            heap.grid(cap, np.zeros((2, 7, 2)) + 0.3)
    w = np.eye(len(bones))[[bones.index("Chest")] * heap.n]
    return plate.finish(heap, w)
