"""The modern wardrobe of the women of the Vale (W25-M, tools/build_modern.py): skirts, shorts, trousers, tops, jackets,
dresses, socks and swimwear, cut on the dummy of cuts.py with the same hands as the old dresses, so that every piece sits
on every body. Three rules are built in and checked on every build:
  * a chest piece is laid on the dummy's smoothed table (Form.draped) and passes Form.bumps like W23-A's;
  * every mini skirt and short dress has shorts sewn into it, in its own cloth and its own surface: no extra draw;
  * bare skin is the body's own Legs, Waist and Arms (women.free): breast and lap are in none of them.
Metres, y up, facing +z, on the wanderer's heights."""
import cuts
import extras
import lined
import modern_shoes as shoes
import copy
import types
import os

import numpy as np
import plate
import skirts
from cuts import TILE, Piece, clip, sew
from scipy import ndimage
from tailor import ease

SMOOTH = 45.0
PEAK = 1.0  # mm the side profile of a chest piece may leave one broad curve
EDGE = 0.0009
FALL = 0.5  # how much the cloth may come in under the breast, metres a metre
LAST = 8
FAN = 0.062  # metres the folds of a gathered top run out from the bow: they end before the breast begins
ROUND = 40  # how often fit_table() evens the breast: more is rounder and stands further off
BUDGET = 70000  # triangles a body
HERO = ("M_Crop", "M_Halter", "M_Tube", "M_Strappy", "M_Tiefront", "M_Rufflebow", "M_Gymshorts", "M_Minidress", "M_Pleated", "M_Denimmini", "M_Skater")
# under the seat (crotch()), in metres: where bare legs are cut off, where swimwear and the shorts under a skirt end
SWIM, SHORTS = 0.058, 0.080
CHEST = ("M_Crop", "M_Halter", "M_Tube", "M_Strappy", "M_Tiefront", "M_Minidress", "M_Tee", "M_Tank", "M_Ribbed", "M_Blouse", "M_Jumper", "M_Hoodie", "M_Offshoulder", "M_Sundress", "M_Shirtdress", "M_Knitdress",
         "M_Swim_one", "M_Swim_top")
OVER = ("M_Leatherjacket", "M_Cardigan", "M_Openshirt")
SEAT = ("M_Rufflebow", "M_Gymshorts", "M_Kneeskirt", "M_Minidress", "M_Pleated", "M_Denimmini", "M_Skater", "M_Denimshorts", "M_Leggings", "M_Jeans", "M_Wide", "M_Sundress",
        "M_Shirtdress", "M_Knitdress", "M_Swim_one", "M_Swim_bottom")

SHORTED = ("M_Rufflebow", "M_Minidress", "M_Pleated", "M_Denimmini", "M_Skater", "M_Sundress", "M_Shirtdress", "M_Knitdress")


def outward(p):
    n = np.cross(p.verts[p.tris[:, 1]] - p.verts[p.tris[:, 0]], p.verts[p.tris[:, 2]] - p.verts[p.tris[:, 0]])
    c = p.verts[p.tris].mean(1)
    if (n * (c - [0, c[:, 1].mean(), 0]) * [1, 0, 1]).sum() < 0:
        p.tris = p.tris[:, ::-1]
        p.smooth()
    return p


def crotch(form):
    """The height at which the legs part: on a full figure that is lower than where the bones do."""
    v = form.v
    return float(v[(np.abs(v[:, 0]) < 0.01) & (v[:, 1] < 1.1) & (v[:, 1] > 0.6)][:, 1].min())


def leg_angle(form, v):
    th = np.zeros(len(v))
    for side, sign in (("L", 1), ("R", -1)):
        j = [form.joints[f"{b}.{side}"] for b in ("UpperLeg", "LowerLeg", "Foot")]
        y = np.array([q[1] for q in j])[::-1]
        cx, cz = (np.interp(v[:, 1], y, np.array([q[k] for q in j])[::-1]) for k in (0, 2))
        th = np.where(v[:, 0] * sign >= 0, np.arctan2((v[:, 0] - cx) * sign, v[:, 2] - cz), th)
    return th


def lower(form, off, high, low, few, rounds=8, turn=0.08, hem=0.0028, plug=True):
    """Whatever has two legs: from `high` down to `low`. `off`: metres off the body, a number or off(y)."""
    v = form.v
    room = off(v[:, 1]) if callable(off) else np.full(len(v), off, float)
    p = form.draped(room, rounds)
    apart = (v[:, 1] < crotch(form) - 0.004) & (form.arm < 0.02)  # full thighs touch: there the two legs of the cloth meet, neither goes through the other
    p[:, 0] = np.where(apart, np.sign(v[:, 0]) * np.maximum(np.abs(p[:, 0]) * (np.sign(p[:, 0]) == np.sign(v[:, 0])), 0.0012), p[:, 0])
    a = {"verts": p, "weights": form.w, "f0": high - p[:, 1], "f1": p[:, 1] - low, "f2": np.where(form.arm > 0.02, -1.0, 1.0), "th": leg_angle(form, v)}
    tris = form.tris
    for k in ("f2", "f0", "f1"):
        a, tris = clip(a, tris, a[k])
    keep, tris, uv = cuts.wrapped({k: a[k] for k in ("verts", "weights", "f0", "f1")}, tris, a["th"], turn / TILE, a["verts"][:, 1] / TILE)
    dist = np.clip(np.minimum(keep["f0"], keep["f1"]), 0, 1)
    piece = finish(Piece(keep["verts"], tris, uv, keep["weights"], uv[:, 0] * TILE, dist), few, hem)
    c = crotch(form)
    if plug and high > c + 0.03 and low < c - 0.05:
        piece = sew(piece, gusset(form, p, c))
    return piece


# Pattern_stripe along u: where the cloth's own colour lies and where its second one, as (middle, width) of uv.x.
# A piece laid into one of the two is of one colour; so one material and one draw carry two (sole, stripes, laces).
GROUND, SECOND = (0.0792, 0.020), (0.0390, 0.016)


def toned(piece, second=False):
    """All of this piece in the cloth's first colour or its second (the outfit asks for pattern stripe)."""
    mid, wide = SECOND if second else GROUND
    u = piece.uvs[:, 0]
    piece.uvs[:, 0] = mid + ((u - u.min()) / max(np.ptp(u), 1e-9) - 0.5) * wide
    return piece


def rim(piece):
    """-> which vertices lie on an open edge, and those edges as their triangles run."""
    t = piece.tris
    edges = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    _, inv, count = np.unique(np.sort(piece.place[edges], 1), axis=0, return_inverse=True, return_counts=True)
    # cuts.finer leaves seams inside the cloth that are open only by the count: a hem is where the cut says dist 0
    open_ = edges[(count[inv.reshape(-1)] == 1) & (piece.dist[edges] < EDGE).all(1)]
    on = np.zeros(len(piece.verts), bool)
    on[np.isin(piece.place, piece.place[open_.reshape(-1)])] = True
    return on, open_


def held(piece, step=0.018):
    """What thinning is to leave alone: the edges of the cloth, with their hems, or they come out ragged."""
    on = rim(piece)[0] | (piece.dist < EDGE)
    return np.maximum(0.8 * np.isin(piece.place, piece.place[on]), cuts.kept(piece, step))


def hemmed(piece, deep=0.0032):
    """Cloth has a thickness: every open edge is turned in towards the body, so no edge is a sheet of paper."""
    _, open_ = rim(piece)
    if len(open_) == 0:
        return piece
    ids = np.unique(open_)
    new = np.full(len(piece.verts), -1)
    new[ids] = len(piece.verts) + np.arange(len(ids))
    normals, dense = piece.normals[ids], piece.normals
    piece.dist[np.isin(piece.place, piece.place[ids])] = 0.0  # an edge is a hem, whichever it is
    top_place = piece.place.max() + 1
    turned = {"verts": piece.verts[ids] - normals * deep, "place": top_place + np.unique(piece.place[ids], return_inverse=True)[1]}
    for k in Piece.KEYS:
        setattr(piece, k, np.concatenate([getattr(piece, k), turned.get(k, getattr(piece, k)[ids])]))
    a, b = open_[:, 0], open_[:, 1]
    piece.tris = np.concatenate([piece.tris, np.stack([b, a, new[a]], 1), np.stack([b, new[a], new[b]], 1)])
    piece.smooth()
    # over the breast it keeps the shading of the fine net it was thinned from; that of the few triangles left has flats in it
    n = len(dense)
    k = (cuts.over_breast(piece)[:n] * ease(0.006, 0.018, piece.dist[:n]))[:, None]
    own = piece.normals[:n] * (1 - k) + dense * k
    piece.normals[:n] = own / np.maximum(np.linalg.norm(own, axis=1, keepdims=True), 1e-9)
    return piece


def finish(piece, few, hem=0.0032, ask=None):
    """Thinned out with its edges kept on their curves, then hemmed."""
    piece = lined.thinned(piece, int(few * (0.82 if hem else 1.0)), held, ask=ask)  # the hem brings the rest
    return hemmed(piece, hem) if hem else piece


def shape(form, p, fields, along, few, hems):
    """The draped body cut by every field (kept where > 0); the first `hems` of them are edges of the cloth. The cut
    runs straight through the body's own small triangles, so an edge is the curve it was drawn as."""
    a = {"verts": p, "weights": one_chest(form), "along": along, **{f"f{k}": f for k, f in enumerate(fields)}}
    tris = form.tris
    for k in range(len(fields)):
        a, tris = clip(a, tris, a[f"f{k}"])
    dist = np.min([a[f"f{k}"] for k in range(hems)], 0)
    keep = {"verts": a["verts"], "weights": a["weights"], "along": a["along"], "dist": dist}
    keep, tris, uv = cuts.wrapped(keep, tris, form.polar(a["verts"])[0], 0.17 / TILE, a["verts"][:, 1] / TILE)
    return finish(Piece(keep["verts"], tris, uv, keep["weights"], keep["along"], np.clip(keep["dist"], 0, 1)), few)


def fit_table(form, snug=False):
    """The dummy's table for cloth that fits. W23-A's stands some 5 cm before the breast, a sack on a short top; the
    body's own surface is not to be seen in cloth at all. So the chest is a padded shape of its own: the hull of the
    trunk (which spans between and beside), evened far up, down and round until it is one broad curve, then lifted
    as a whole until nothing of the body reaches it. Never outside W23-A's."""
    name = "_snug" if snug else "_fit"
    if not hasattr(form, name):
        away = form.ys - form.bust - 0.01
        zone = np.where(away > 0, ease(0.17, 0.11, away), ease(-0.30, -0.10, away))[:, None]  # down to the waist it comes in slowly
        front = (np.abs(cuts.TH) < 1.7)[None, :]
        # evened again and again, and never let nearer than the hull: what is flat stays where it is, the breast
        # becomes one round shape and every hollow is spanned
        if snug:
            least = form.hull + 0.004
            t = least.copy()
            for _ in range(ROUND):
                t = np.maximum(least, t + (plate.calm(t, 1) - t) * zone)
            t = plate.calm(t, LAST)  # that leaves a tent where the hull touches it: evened freely once more, then lifted off it
            t = t + zone * max(0.0, float(((least - t) * (zone > 0.3) * front).max()))
            t = np.minimum(form.cloth + 0.004, t)
        else:  # the pieces still cut from the draped body: one soft shape lifted as a whole, further off
            soft = plate.calm(form.hull, 16)
            lift = float(((form.hull - soft) * zone * front).max()) + 0.007
            t = np.minimum(form.cloth, form.hull + 0.004 + (soft + lift - form.hull - 0.004) * zone)
            t = plate.calm(t, 9)
            t = t + zone * max(0.0, float(((form.hull + 0.010 - t) * (zone > 0.5) * front).max()))
        # under the breast the cloth falls from it, a little inwards, and goes to the waist in one line: it does not
        # turn in under the breast, or the side view is a wedge with a point
        ys = form.ys
        top_ = int(np.argmin(np.abs(ys - form.bust)))
        low = int(np.argmin(np.abs(ys - (form.bust - 0.14))))
        foot = int(np.argmin(np.abs(ys - (form.waist - 0.02))))
        step = abs(float(ys[1] - ys[0])) * (1 if ys[1] < ys[0] else -1)
        way = 1 if low > top_ else -1
        for i in range(top_ + way, low + way, way):
            t[i] = np.where(front[0], np.maximum(t[i], t[i - way] - (FALL if snug else 0.2) * abs(step)), t[i])
        if (foot - low) * way > 1:
            for i in range(low + way, foot, way):
                k = (i - low) / (foot - low)
                t[i] = np.where(front[0], np.maximum(t[i], t[low] + (t[foot] - t[low]) * k), t[i])
        t = plate.calm(t, 2)
        t[:, -1] = t[:, 0]
        setattr(form, name, t)
    return getattr(form, name)


def poses(form):
    """{name: what every bone does to the rest shape, (bones, 3, 4)}: standing at ease, two steps of a walk and
    sitting as the game plays them (tools/look/modern.gd writes them), and both arms raised."""
    if not hasattr(form, "_poses"):
        import json
        got = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "modern_poses.json")))
        same = [1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0, 0]
        form._poses = {name: np.array([m.get(b, same) for b in form.bones], float).reshape(-1, 3, 4) for name, m in got.items()}
        up = np.array([same] * len(form.bones), float).reshape(-1, 3, 4)
        for side, sign in (("L", 1), ("R", -1)):
            a = sign * np.radians(65)
            turn = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1.0]])
            at = np.asarray(form.joints[f"UpperArm.{side}"], float)
            for b in form.bones:
                if b.endswith("." + side) and not any(k in b for k in ("Leg", "Foot", "PT", "Shoulder")):
                    up[form.ix[b]] = np.concatenate([turn, (at - turn @ at)[:, None]], 1)
        form._poses["Arms up"] = up
    return form._poses


def posed(form, piece, pose):
    """The vertices of a piece as the game skins them in a pose (four bones a vertex), seen from her own trunk."""
    w = piece.weights.copy()
    w[w < np.sort(w, 1)[:, -4][:, None]] = 0
    w = w / w.sum(1, keepdims=True)
    v = np.einsum("nb,bij,nj->ni", w, pose, np.concatenate([piece.verts, np.ones((len(w), 1))], 1))
    trunk = pose[form.ix["Torso"]]
    return (v - trunk[:, 3]) @ trunk[:, :3]


def peaks(form, piece, v=None):
    """How far, in metres, the side profile of a finished piece over the breast leaves what 4 cm of it are on the
    whole: a small peak or dent in that outline is body showing in the cloth. The outline is the foremost of all
    its edges at each height, as a camera at the side sees it."""
    v, t = (piece.verts if v is None else v), piece.tris
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]])
    a, b = v[e[:, 0]], v[e[:, 1]]
    lo, hi = np.minimum(a[:, 1], b[:, 1]), np.maximum(a[:, 1], b[:, 1])
    ys = np.arange(max(form.bust - 0.135, v[:, 1].min() + 0.022), form.bust + 0.0851, 0.004)  # down to the seam of a short top's hem
    line = []
    for y in ys:
        k = (lo <= y) & (hi >= y)
        if not k.any():
            return 0.0  # it does not span the breast: an open jacket, a strap
        s_ = (y - a[k, 1]) / np.where(b[k, 1] == a[k, 1], 1.0, b[k, 1] - a[k, 1])
        line.append(float((a[k, 2] + (b[k, 2] - a[k, 2]) * s_).max()))
    line = np.array(line)
    form.profile = line
    # against the one curve (a parabola) that 4 cm of it make: the round of the breast itself is no peak
    x = np.stack([np.ones(11), np.arange(-5.0, 6.0), np.arange(-5.0, 6.0) ** 2], 1)
    even = np.correlate(line, (x @ np.linalg.inv(x.T @ x) @ x.T)[5], "valid")
    return float(np.abs(line[5:-5] - even).max())


def laid(form, p, off, table, sides=(1.50, 1.00)):
    """What is left of the net a piece was draped on goes: over the breast it is laid on the evened, lined shape alone."""
    th, r = form.polar(p)
    y = p[:, 1]
    on = lined_zone(form, y, th) * ease(*sides, np.abs(th)) * (1 - ease(0.20, 0.50, form.arm))  # her sides stay as they were draped
    for _ in range(6):
        on = cuts.average(on[:, None], form.e, form.count)[:, 0]
    r = r + (smooth_look(form, table, y, th) + off - r) * on
    return np.stack([r * np.sin(th), y, form.middle(y) + r * np.cos(th)], 1)


def capped(form, p, off, table):
    """Over the breast the cloth is the round shape of the table and no more: what the body has there beyond it
    (Form.draped never goes under the skin) is not drawn in the cloth. The skin of the chest is not worn under a top."""
    th, r = form.polar(p)
    y = p[:, 1]
    most = form.look(table, y, th) + off + 0.002
    k = ease(0.11, 0.07, np.abs(y - form.bust)) * ease(1.25, 0.95, np.abs(th)) * (1 - ease(0.05, 0.3, form.arm))
    less = np.clip(r - most, 0, None) * k
    for _ in range(8):  # taken off evenly round about, so that no edge is left where the taking ends
        less = np.maximum(less, cuts.average(less[:, None], form.e, form.count)[:, 0])
    for _ in range(6):
        less = cuts.average(less[:, None], form.e, form.count)[:, 0]
    r = r - less
    return laid(form, np.stack([r * np.sin(th), y, form.middle(y) + r * np.cos(th)], 1), off, lined_tables(form, False)[0])


def folds(form, p, low, high, deep=0.0020):
    """A few soft folds between the breast and the hem; over the breast the cloth stays as smooth as it was laid."""
    th, _ = form.polar(form.v)
    y = form.v[:, 1]
    m = ease(high, high - 0.05, y) * ease(low - 0.03, low + 0.03, y) * (1 - ease(0.05, 0.3, form.arm))
    wave = 0.6 * np.sin(th * 7 + 31 * y + 1.3 * np.sin(3 * th)) + 0.4 * np.sin(th * 13 - 17 * y)
    return p + form.n * (deep * m * (wave + 0.6))[:, None]


def behind(form, foot):
    """Where a hem is laid on the skin: all round when it is well under the breast, else only at the back and the
    sides. In front a short top falls straight from the breast and spans; it does not turn in under it."""
    if foot < form.bust - 0.17:
        return 1.0
    return ease(1.25, 1.9, np.abs(form.polar(form.v)[0]))


def neck(form, kind):
    """cuts.neckline with a plain round neck behind: the opening does not dip between the shoulder blades.
    "halter": a band round the neck, the front narrowing up to it, shoulders and upper back bare."""
    f, along = cuts.neckline(form, "round" if kind == "halter" else kind)
    v = form.laid
    d = v - np.array([0.0, 1.585, form.joints["Neck"][2] + 0.012])
    if kind in ("round", "vee", "square", "halter"):
        back = np.linalg.norm(d * [0.95, 1.7, 1.0], axis=1) - 0.096
        k = ease(-0.035, 0.020, d[:, 2])
        f = f * k + np.maximum(f, back) * (1 - k)
        f = np.minimum(f, 1.595 + 0.055 * ease(0.070, 0.088, np.abs(v[:, 0])) - v[:, 1])
    if kind == "halter":
        low = form.bust + 0.045  # under this it is a whole top, sides and back
        wide = 0.050 + 0.170 * ease(1.560, low, v[:, 1])
        body = np.where(v[:, 2] > form.middle(v[:, 1]), wide - np.abs(v[:, 0]), low - v[:, 1])
        f = np.minimum(f, np.maximum(np.maximum(body, low - v[:, 1]), 0.036 - f))
    return f, along


def top(form, kind, off, foot, few, sleeve=None, armhole=0.52, stiff=0, fit=True, lay=True, tuck=False):
    """A top with or without sleeves, shaped at the waist, its edges lying on the skin and hemmed.
    `sleeve`: (off, end, triangles, {more for cuts.sleeve})."""
    p = form.draped(off, 16 + stiff, fit_table(form) if fit else None)
    f, along = neck(form, kind)
    arm_f = (armhole - form.armhole) * 0.1
    if fit:
        p = capped(form, p, off, fit_table(form))
    p = form.hug(p, f, 0.0065)
    y = form.v[:, 1]
    if fit:
        p = folds(form, p, foot, form.bust - 0.10)
    if lay:
        near = ease(0.030, 0.004, p[:, 1] - foot) * (1 - ease(0.05, 0.3, form.arm)) * behind(form, foot)
        if sleeve is None:
            near = np.maximum(near, ease(0.0045, 0.0005, arm_f) * ease(form.bust + 0.04, form.bust + 0.10, y))
            # a strap lies on the shoulder: it is no board standing off it
            near = np.maximum(near, 0.9 * ease(form.bust + 0.10, form.bust + 0.15, y) * (1 - ease(0.3, 0.6, form.arm)))
        p = p + (form.v + form.n * 0.0042 - p) * near[:, None]
    p = tucked(form, p) if tuck else p
    piece = shape(form, p, [f, arm_f, p[:, 1] - foot], along, few, 3)
    if sleeve is not None:
        more = sleeve[3] if len(sleeve) > 3 else {}
        piece = sew(piece, cuts.sleeve(form, sleeve[0], sleeve[1], sleeve[2], **more))
    return piece


def tucked(form, p):
    """Worn inside skirt or trousers: from a finger above their band down it lies close, so that the band covers it."""
    y = form.v[:, 1]
    # on a short waist that begins right under the breast: there it goes in to the lined shape, never to the fold beneath a
    # breast, and in one long round fall, not in a step
    high, low = form.waist + 0.055, form.waist + 0.018
    short = float(ease(-0.115, -0.065, high - form.bust))
    m = ease(high, low, y) * (1 - short) + np.clip((form.bust - 0.050 - y) / (form.bust - 0.050 - low), 0, 1) ** 3 * short
    m = m * (1 - ease(0.05 + 0.10 * short, 0.3 + 0.25 * short, form.arm))
    if short > 0:
        for _ in range(3):
            m = np.where(y > low + 0.012, cuts.average(m[:, None], form.e, form.count)[:, 0], m)
    th, r = form.polar(form.v + form.n * 0.0028)
    r = r + (smooth_look(form, lined_tables(form)[1], y, th) + 0.0045 - r) * ease(form.bust - 0.150, form.bust - 0.105, y)
    close = np.stack([r * np.sin(th), y, form.middle(y) + r * np.cos(th)], 1)
    return p + (close - p) * m[:, None]


def gusset(form, p, c, drop=0.036):
    """What closes a pair of shorts or trousers between the legs: from the lap in front, under, and up behind."""
    v = form.v
    at = (np.abs(v[:, 1] - (c - drop)) < 0.016) & (v[:, 0] > 0) & (form.arm < 0.02)
    inner = p[at]
    inner = inner[inner[:, 0] < inner[:, 0].min() + 0.030]
    z0, z1 = np.quantile(inner[:, 2], 0.08), np.quantile(inner[:, 2], 0.92)
    half = lambda z: float(inner[np.argsort(np.abs(inner[:, 2] - z))[:6], 0].min()) + 0.006
    z0, z1 = z0 + 0.012, z1 - 0.012  # behind the cloth of lap and seat, so it is not seen as a patch
    path = [(z1, c - 0.012), (z1 - 0.012, c - drop)]
    path += [(z, c - drop) for z in np.linspace(z1 - 0.03, z0 + 0.03, 4)]
    path += [(z0 + 0.012, c - drop), (z0, c - 0.012)]
    s = np.linspace(-1, 1, 5)
    g = np.array([[(x * half(z), y, z) for x in s] for z, y in path])
    uv = np.stack([np.tile(s * 0.03 / TILE, (len(path), 1)), np.tile((np.arange(len(path)) * 0.02 / TILE)[:, None], (1, 5))], -1)
    return extras.grid(g, uv, form.nearest(g.reshape(-1, 3), True, 8))


OPEN = (1.75, 1.25)  # laid(), of what is worn open: it hangs from the shoulder and does not follow her side


def open_top(form, off, foot, few, gap, kind="round", rounds=14, sleeve=None):
    """A jacket, cardigan or shirt worn open: `gap(y)` is half the opening in front, in metres."""
    p = laid(form, form.draped(off, rounds), off, cuts.evened(form, form.cloth, form.cloth - 0.003), OPEN)
    f, along = cuts.neckline(form, kind)
    v = form.laid
    front = v[:, 2] > form.middle(v[:, 1])
    opening = np.where(front, np.abs(p[:, 0]) - gap(p[:, 1]), 9.0)  # cut where the cloth hangs, so its edge is one line
    a = {"verts": p, "weights": form.on, "along": np.where(opening < f, v[:, 1], along), "f0": f, "f1": (0.52 - form.armhole) * 0.1, "f2": p[:, 1] - foot, "f3": opening}
    tris = form.tris
    for k in ("f0", "f1", "f2", "f3"):
        a, tris = clip(a, tris, a[k])
    dist = np.minimum(np.minimum(np.clip(a["f0"], 0, 9), np.clip(a["f3"], 0, 9)), np.clip(a["f2"], 0, 9))
    keep, tris, uv = cuts.wrapped({"verts": a["verts"], "weights": a["weights"], "along": a["along"], "dist": dist}, tris, form.polar(a["verts"])[0], 0.17 / TILE, a["verts"][:, 1] / TILE)
    piece = Piece(keep["verts"], tris, uv, keep["weights"], keep["along"], np.clip(keep["dist"], 0, 1))
    piece = finish(piece, few, ask=lined.asked(form))
    if sleeve is None:
        return piece
    more = sleeve[3] if len(sleeve) > 3 else {}
    return sew(piece, cuts.sleeve(form, sleeve[0], sleeve[1], sleeve[2], **more))


def tube_top(form, off, high, foot, few):
    """Straight across over the breast and round the back, the shoulders bare: its edge is never under Form.modest."""
    high = max(high, form.modest)
    p = folds(form, capped(form, form.draped(off, 16, fit_table(form)), off, fit_table(form)), foot, form.bust - 0.10)
    side = np.abs(form.polar(form.laid)[0])
    f = high - 0.034 * ease(0.85, 1.5, side) * ease(2.5, 1.95, side) - form.laid[:, 1]  # under the arm it follows the armpit
    lie = np.maximum(ease(0.030, 0.004, p[:, 1] - foot) * behind(form, foot) * (1 - ease(0.3, 0.6, form.arm)), np.clip(1 - f / 0.075, 0, 1) ** 2)  # in one even curve: a step there creases as she moves
    p = p + (form.v + form.n * 0.0042 - p) * lie[:, None]
    p = tucked(form, p) if foot < form.waist - 0.04 else p
    return shape(form, p, [f, p[:, 1] - foot, (0.52 - form.armhole) * 0.1], form.polar(form.laid)[0] * 0.13, few, 2)


# ---- cut as a tailor cuts: a piece is a net of its own, rows from edge to edge, so that an edge is one row and one curve

def near_w(form, p, w=None):
    """Weights `w` (a row for every vertex of the body; its own if None) of the body next to these points."""
    form.nearest(p[:1])
    tree, pick = form._near[0]
    return (form.w if w is None else w)[pick[tree.query(p, k=6)[1]]].mean(1)


def worn_skin(form):
    """Points all over the bare skin as the game draws it (Skin, Arms and Waist of the body's own .glb, in their rest
    shape). That skin is thinned out and so not quite the body cloth is cut on: where it is hollow it stands before
    it, and an edge laid on the body would sink into it. () if that body is not built yet."""
    import json
    import struct
    path = getattr(form, "glb", "")
    if not os.path.exists(path):
        return np.zeros((0, 3))
    with open(path, "rb") as f:
        f.read(12)
        n = struct.unpack("<I", f.read(4))[0]
        f.read(4)
        doc = json.loads(f.read(n))
        m = struct.unpack("<I", f.read(4))[0]
        f.read(4)
        blob = f.read(m)

    def get(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        size = {"VEC2": 2, "VEC3": 3, "VEC4": 4, "SCALAR": 1}[a["type"]]
        kind = np.dtype({5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1"}[a["componentType"]])
        at, step = view.get("byteOffset", 0) + a.get("byteOffset", 0), view.get("byteStride", 0) or kind.itemsize * size
        raw = np.frombuffer(blob, np.uint8, step * (a["count"] - 1) + kind.itemsize * size, at)
        rows = np.lib.stride_tricks.as_strided(raw, (a["count"], kind.itemsize * size), (step, 1))
        return np.ascontiguousarray(rows).view(kind).reshape(a["count"], size)
    u, v = np.meshgrid(np.linspace(0, 1, 9), np.linspace(0, 1, 9))
    keep = (u + v) <= 1.0001
    u, v = u[keep], v[keep]
    out = []
    for mesh in doc["meshes"]:
        if mesh["name"] in ("Skin", "Arms", "Waist"):
            for part in mesh["primitives"]:
                at = part["attributes"]
                p = np.concatenate([get(at["TEXCOORD_2"])[:, :2], get(at["TEXCOORD_3"])[:, :1]], 1).astype(float)
                t = get(part["indices"]).reshape(-1, 3)
                a, b, c = p[t[:, 0]], p[t[:, 1]], p[t[:, 2]]
                out.append((a[:, None] + (b - a)[:, None] * u[None, :, None] + (c - a)[:, None] * v[None, :, None]).reshape(-1, 3))
    return np.concatenate(out) if out else np.zeros((0, 3))


def skin_table(form):
    """The body itself as a table like Form.hull, never inside it: what an edge of cloth lies on."""
    if not hasattr(form, "_skin"):
        k = (form.arm < 0.5) & (form.v[:, 1] > form.ys[0]) & (form.v[:, 1] < form.ys[-1])
        worn = worn_skin(form)
        form.worn = len(worn)
        form._drawn = worn
        worn = worn[(worn[:, 1] > form.modest - 0.035) | (worn[:, 1] < form.bust - 0.085)]  # over the breast cloth stands on its own shape
        worn = worn[(worn[:, 1] > form.ys[0]) & (worn[:, 1] < form.ys[-1]) & (np.abs(worn[:, 0]) < 0.19 - 0.05 * np.clip((worn[:, 1] - 1.40) / 0.1, 0, 1))]  # not the arms
        at = np.concatenate([form.v[k], worn])
        th, r = form.polar(at)
        i = np.round((at[:, 1] - form.ys[0]) / 0.01).astype(int)
        j = np.round((th + np.pi) / (2 * np.pi) * (len(cuts.TH) - 1)).astype(int)
        t = np.zeros_like(form.hull)
        np.maximum.at(t, (i, j), r)
        t[:, 0] = t[:, -1] = np.maximum(t[:, 0], t[:, -1])
        wide = np.maximum(t, np.maximum(np.roll(t, 1, 1), np.roll(t, -1, 1)))
        wide[1:-1] = np.maximum(wide[1:-1], np.maximum(wide[:-2], wide[2:]))
        form._skin = np.maximum(form.hull, wide)
    return form._skin


lined_zone, let_out, smooth_look, one_chest = cuts.lined_zone, cuts.let_out, cuts.smooth_look, cuts.one_chest


def lined_tables(form, snug=True):
    """-> (what fitted cloth stands on, what its edges lie on), tables like Form.hull. Cloth over the breast is lined: the body
    under it is evened out first and only then is the cloth laid on it. Where her skin still stood out it is not let through
    at that place (a point in the cloth), but the whole round about is let out softly."""
    name = "_lined" if snug else "_lined_loose"
    if not hasattr(form, name):
        y, th = np.meshgrid(form.ys, cuts.TH, indexing="ij")
        zone, skin = lined_zone(form, y, th), skin_table(form)
        # that table takes the furthest of each three rows and columns, which on a slope is much too far: back to the skin
        skin = np.maximum(form.hull, ndimage.minimum_filter(skin[:, :-1], 3, mode=("nearest", "wrap"))[:, np.r_[0:skin.shape[1] - 1, 0]])
        turn = lambda a, s: np.concatenate([a := ndimage.gaussian_filter(a[:, :-1], s, mode=("nearest", "wrap")), a[:, :1]], 1)
        wide = max(int(round(0.26 / (cuts.TH[1] - cuts.TH[0]))), 2)  # 3 cm of her round
        cloth = fit_table(form, snug)
        cloth = cloth + (turn(cloth, (1.5, wide / 2)) - cloth) * zone
        cloth = cloth + let_out((skin - 0.0018 - cloth) * zone, 3, wide)
        close = skin + (turn(skin, (2.0, wide / 1.5)) - skin) * zone
        setattr(form, name, (cloth, close + let_out((skin - close - 0.0025) * zone, 3, wide)))
    return getattr(form, name)


def bodice(form, hi, lo, off, cols=73, inner=8, gather=None, hug=False):
    """The body of a fitted top, without straps or sleeves: rows from its upper edge hi(th) to its hem lo(th). It
    stands on the padded shape of fit_table(), lies on the body at its upper edge and (at the sides and behind, or
    all round when it is long) at its hem, and has a stitched welt a finger from either edge."""
    th = np.linspace(-np.pi, np.pi, cols)
    top_y, low_y = hi(th), (lo(th) if callable(lo) else np.full(cols, float(lo)))
    tall = float((top_y - low_y).mean())
    d, b = np.array([0.0, 0.0055, 0.0085, 0.0115]), np.array([0.0, 0.007, 0.0185, 0.0215])  # welt above, a band of 2 cm below
    s = np.concatenate([d / tall, np.linspace(0.0115 / tall, 1 - 0.0215 / tall, inner + 2)[1:-1], 1 - b[::-1] / tall])[:, None]
    y = top_y[None] * (1 - s) + low_y[None] * s
    t = np.tile(th, (len(s), 1))
    cloth_, close_ = lined_tables(form)
    fit = smooth_look(form, cloth_, y, t) + off
    skin = form.look(skin_table(form), y, t) + 0.0050
    for _ in range(4):  # an edge is one curve: it does not go into every hollow of the skin
        skin[:, :-1] = np.maximum(skin[:, :-1], (np.roll(skin[:, :-1], 1, 1) + 2 * skin[:, :-1] + np.roll(skin[:, :-1], -1, 1)) / 4)
        skin[:, -1] = skin[:, 0]
    skin = skin + (smooth_look(form, close_, y, t) + 0.0050 - skin) * lined_zone(form, y, t)  # nor into any shape of the breast
    fit = np.maximum(fit, skin)
    up, down = top_y[None] - y, y - low_y[None]
    # behind and at the sides a hem lies on the skin; in front a short top is drawn in under the breast, not glued to it
    round_ = 1.0 if hug or float(low_y.mean()) < form.bust - 0.17 else 0.72 + 0.28 * ease(1.25, 1.9, np.abs(t))
    lie = np.maximum(ease(0.044, 0.003, up), ease(0.055, 0.004, down) * round_)
    r = fit + (skin - fit) * lie
    edge = np.minimum(up, down)
    r = r + 0.0011 * np.exp(-((up - 0.0085) / 0.0022) ** 2) + 0.0012 * (down < 0.0195)  # the welt of the seam, the hem band
    if gather is not None:  # gathered at one point in front: soft folds run out from it to the sides
        run, rise = t * form.look(form.hull, y, t), y - gather
        far = np.hypot(run, rise)
        fan = np.sin(11 * np.arctan2(rise, np.abs(run) + 1e-6) + 0.8 * np.sign(run))
        r = r + 0.0030 * fan * ease(0.010, 0.024, far) * ease(FAN, 0.028, far) * ease(0.003, 0.02, np.abs(run)) * ease(0.012, 0.030, up) * ease(0.022, 0.040, down)
    if float(low_y.mean()) < form.bust - 0.20:  # a few soft folds over the waist, none over the breast
        m = ease(form.bust - 0.10, form.bust - 0.16, y) * ease(0.010, 0.040, down)
        r = r + 0.0016 * m * (0.6 * np.sin(t * 7 + 31 * y + 1.3 * np.sin(3 * t)) + 0.4 * np.sin(t * 13 - 17 * y) + 0.6)
    p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
    q = p.reshape(-1, 3)
    # its upper edge goes with the skin it lies on: as she stands that is a centimetre further in than the cup, and the cloth
    # takes it up in one even curve from the breast on, not in a crease under the edge
    own = 0.85 * np.clip(1 - up / 0.085, 0, 1).reshape(-1, 1) ** 2
    w = near_w(form, q, one_chest(form)) * (1 - own) + near_w(form, q, cuts.evened_w(form)) * own
    return hemmed(extras.grid(p, np.stack([t * 0.17 / TILE, y / TILE], -1), w, t * 0.17, np.clip(edge, 0, 1)))


def tube_edge(form, high=None):
    """The upper edge of a tube top: level over the breast and behind, a little lower under the arm."""
    high = max(form.modest + 0.014 if high is None else high, form.modest)
    return lambda th: high - 0.034 * ease(0.85, 1.5, np.abs(th)) * ease(2.5, 1.95, np.abs(th))


def ribbon(form, path, wide, off=0.0052, flat=None):
    """A flat band lying on the skin along `path` (n, 3), which is taken to the body: a strap."""
    form.nearest(path[:1])
    tree, pick = form._near[0]
    skin_table(form)
    drawn = form._drawn if len(form._drawn) else form.v
    if not hasattr(form, "_drawn_tree"):
        from scipy.spatial import cKDTree
        form._drawn_tree = cKDTree(drawn)
    for _ in range(2):
        at = pick[tree.query(path, k=1)[1]]
        on = drawn[form._drawn_tree.query(path, k=1)[1]] + form.n[at] * (off + 0.0015)  # on the skin as it is drawn
        path = np.concatenate([path[:1], (path[:-2] + 2 * on[1:-1] + path[2:]) / 4, path[-1:]])
        path[1:-1] = (path[:-2] + 2 * path[1:-1] + path[2:]) / 4
    at = pick[tree.query(path, k=4)[1]]
    n = form.n[at].mean(1)
    n = n / np.linalg.norm(n, axis=1, keepdims=True)
    along = np.gradient(path, axis=0)
    side = np.cross(along, n)
    side = side / np.linalg.norm(side, axis=1, keepdims=True)
    u = np.array([-0.5, -0.18, 0.18, 0.5])
    lift = np.array([-0.0012, 0.0010, 0.0010, -0.0012])
    p = path[:, None] + side[:, None] * (u * wide)[None, :, None] + n[:, None] * lift[None, :, None]
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    uv = np.stack([np.tile(u * wide / TILE, (len(path), 1)), np.tile((run / TILE)[:, None], (1, 4))], -1)
    dist = np.tile(np.array([0.0, 0.004, 0.004, 0.0]), (len(path), 1))
    piece = extras.grid(p, uv, near_w(form, p.reshape(-1, 3)), np.tile(run[:, None], (1, 4)), dist)
    if (piece.normals * np.repeat(n, 4, 0)).sum() < 0:
        piece = extras.grid(p, uv, near_w(form, p.reshape(-1, 3)), np.tile(run[:, None], (1, 4)), dist, flip=True)
    return hemmed(piece, 0.0024)


def strap(form, x, front, back, wide=0.020, n=19):
    """A shoulder strap at `x` from the height `front` on the breast over the shoulder to `back` behind."""
    v = form.v
    y0 = form.bust + 0.04
    z0 = float(form.middle(y0))
    k = (np.abs(v[:, 0] - x) < 0.014) & (v[:, 1] > y0) & (v[:, 1] < form.joints["Neck"][1] - 0.010) & (form.arm < 0.35)
    a, r = np.arctan2(v[k, 1] - y0, v[k, 2] - z0), np.hypot(v[k, 1] - y0, v[k, 2] - z0)
    q = np.linspace(0.05, 3.09, 77)
    far = np.array([r[np.abs(a - b) < 0.06].max(initial=-1.0) for b in q])
    ok = far > 0
    far = np.interp(q, q[ok], far[ok])
    for _ in range(3):
        far[1:-1] = (far[:-2] + 2 * far[1:-1] + far[2:]) / 4
    yy, zz = y0 + far * np.sin(q), z0 + far * np.cos(q)
    i0 = int(np.argmax((yy >= front - 0.014) & (zz > z0)))
    i1 = len(q) - 1 - int(np.argmax(((yy >= back - 0.014) & (zz < z0))[::-1]))
    pick_ = np.linspace(i0, i1, n)
    path = np.stack([np.full(n, float(x)), np.interp(pick_, np.arange(len(q)), yy), np.interp(pick_, np.arange(len(q)), zz)], 1)
    return ribbon(form, path, wide)


def cami(form, off, foot):
    """Two slim straps and a straight edge: over the breast between them, lower under the arm, lower still behind."""
    front, arm, back = form.modest + 0.030, form.modest - 0.022, form.bust + 0.070
    hi = lambda th: front + (arm - front) * ease(0.72, 1.30, np.abs(th)) + (back - arm) * ease(1.9, 2.5, np.abs(th))
    return sew(bodice(form, hi, foot, off), strap(form, 0.086, front, back), strap(form, -0.086, front, back))


def halter(form, off, foot, wide=0.018, **more):
    """The front narrows up to the neck and is held by a band round it; shoulders and upper back are bare."""
    apex, low = 1.546, form.bust + 0.045
    under = tube_edge(form)

    def hi(th):
        x = form.look(form.hull, np.full(th.shape, 1.49), th) * np.where(np.abs(th) < np.pi / 2, np.abs(np.sin(th)), 1.0)
        y = apex - (apex - low) * np.clip((x - 0.046) / 0.19, 0, 1)
        y = np.where(np.abs(th) < 1.6, 0.010 * np.logaddexp(y / 0.010, under(th) / 0.010), y)  # the two lines run into each other
        y = np.minimum(y, apex)
        return y + (low - y) * ease(1.6, 2.3, np.abs(th))
    q = np.linspace(0.62, 2 * np.pi - 0.62, 25)
    zc = form.joints["Neck"][2] + 0.004
    path = np.stack([0.062 * np.sin(q), 1.578 - 0.036 * np.cos(q), zc + 0.062 * np.cos(q)], 1)
    for i in (0, 1, 2, -3, -2, -1):  # in front it starts on the edge of the top, on her skin and not inside it
        x, y = path[i, 0], np.array([min(path[i, 1], 1.545)])
        reach = form.look(skin_table(form), y, np.array([np.arcsin(np.clip(x / 0.125, -1, 1))]))[0]
        front = float(form.middle(y)[0] + np.sqrt(max(reach ** 2 - x * x, 0.0))) + 0.006
        k = (1.0, 0.75, 0.35)[i if i >= 0 else -1 - i]
        path[i, 2] += (front - path[i, 2]) * k
    return sew(bodice(form, hi, foot, off, **more), ribbon(form, path, wide))


def skirt_w(form):
    """-> weights(th, y) of a short skirt: hips above and thighs below as the body under it has them, but evened
    round the ring and shared between both thighs before and behind, so that the cloth spans from thigh to thigh
    and every flounce at the same place moves the same way."""
    if not hasattr(form, "_skirt"):
        ys = np.arange(0.60, 1.32, 0.01)
        y, t = np.meshgrid(ys, cuts.TH, indexing="ij")
        r = form.look(form.hull, y, t)
        p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1).reshape(-1, 3)
        form.nearest(p[:1], False)
        tree, pick = form._near[1]
        w = form.w[pick[tree.query(p, k=8)[1]]].mean(1).reshape(len(ys), len(cuts.TH), -1)
        legs = [form.ix[f"{b}.{s}"] for b in ("UpperLeg", "LowerLeg") for s in "LR"]
        leg = w[:, :, legs].sum(2)
        for _ in range(10):
            leg[:, :-1] = (np.roll(leg[:, :-1], 1, 1) + 2 * leg[:, :-1] + np.roll(leg[:, :-1], -1, 1)) / 4
            leg[:, -1] = leg[:, 0]
        leg = 0.5 * leg + 0.5 * leg[:, :-1].mean(1, keepdims=True)
        leg = np.maximum(leg, ease(0.99, 0.90, y))
        leg = np.maximum.accumulate(leg[::-1], 0)[::-1]  # downwards never less
        rest = w.copy()
        rest[:, :, legs] = 0
        rest = rest.mean(1)
        rest = rest / np.maximum(rest.sum(1, keepdims=True), 1e-9)
        left = ease(-0.11, 0.11, r * np.sin(t))  # wide: in her lap the front lies from thigh to thigh
        out = (1 - leg)[..., None] * rest[:, None, :]
        out[:, :, form.ix["UpperLeg.L"]] += leg * left
        out[:, :, form.ix["UpperLeg.R"]] += leg * (1 - left)
        form._skirt = ys, out
    ys, table = form._skirt

    def at(th, y):
        i = np.clip((np.asarray(y, float) - ys[0]) / 0.01, 0, len(ys) - 1.001)
        j = np.clip(np.mod(np.asarray(th, float) + np.pi, 2 * np.pi) / (2 * np.pi) * (len(cuts.TH) - 1), 0, len(cuts.TH) - 1.001)
        a, b, f, g = i.astype(int), j.astype(int), (i % 1)[..., None], (j % 1)[..., None]
        return (table[a, b] * (1 - f) + table[a + 1, b] * f) * (1 - g) + (table[a, b + 1] * (1 - f) + table[a + 1, b + 1] * f) * g
    return at


def hip_line(form, top):
    """radius(y, th) a short skirt falls on: the hull of hips and seat, never coming back in below."""
    return skirts.bell(form, top, 0.004, 0.0, 1.0, 1.0, table=form.hull)


def flounce(form, base, top, hem, lift, out, count, deep, cols, seed, rows=6, gather=0.0015, sharp=0.9):
    """One tier of a skirt as a net of its own: `lift` off the hip line where it begins, `out` more at its hem,
    in small soft folds that grow downwards. Its hem is one level row, turned in."""
    th = np.linspace(-np.pi, np.pi, cols)
    k = np.linspace(0, 1, rows + 1)[:, None]
    y = (top + (hem - top) * k) * np.ones((1, cols))
    t = np.tile(th, (rows + 1, 1))
    r = base(y, t) + lift + out * k ** 1.5 + (gather + deep * k ** 0.9) * (skirts.folds(t, count, seed, sharp) + 0.3)
    p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
    down = np.concatenate([np.zeros((1, cols)), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    girth = max(1.0, round(2 * np.pi * float(np.median(r[-1])) / TILE))
    uv = np.stack([t / (2 * np.pi) * girth, top / TILE - down / TILE], -1)
    w = skirt_w(form)(t, y).reshape((rows + 1) * cols, -1)
    return hemmed(outward(extras.grid(p, uv, w, t / (2 * np.pi) * girth * TILE, np.clip(down[-1:] - down, 0, 1))), 0.0028)


def hip_band(form, base, top):
    """The smooth band a short skirt hangs from, outside its gathers all round."""
    th = np.linspace(-np.pi, np.pi, 73)
    s = np.array([0.0, 0.004, 0.5, 0.996, 1.0])[:, None] * np.ones((1, 73))
    y = top + 0.008 - 0.046 * s  # a yoke of a good 4 cm; what hangs from it begins under it
    t = np.tile(th, (5, 1))
    r = base(y, t) + 0.0155 + np.array([-0.0035, 0.0, 0.0012, 0.0, -0.0035])[:, None]
    p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
    return outward(extras.grid(p, np.stack([t * 0.17 / TILE, y / TILE], -1), skirt_w(form)(t, y).reshape(5 * 73, -1), t * 0.17, np.minimum(s, 1 - s) * 0.046))


def short_skirt(form, top, hem, out, count, deep, cols, seed, sharp=0.9, rows=6):
    """A mini skirt of one piece of cloth under its band."""
    base = hip_line(form, top)
    return sew(flounce(form, base, top - 0.006, hem, 0.0075, out, count, deep, cols, seed, rows, 0.0012, sharp), hip_band(form, base, top))


def ruffled(form, top, hem, tiers=3, cols=109, seed=34):
    """Aurora's skirt: tiers of gathered ruffles to mid-thigh on one hip line, each lying a fixed gap outside the
    next and overlapping it, under a yoke band with belt loops."""
    base = hip_line(form, top)
    first = top - 0.026  # under the yoke
    tall = (first - hem) / tiers
    parts = []
    for k in range(tiers):
        a = first - 0.006 if k == 0 else first - k * tall + 0.026
        parts.append(flounce(form, base, a, first - (k + 1) * tall, 0.0045 + 0.0036 * (tiers - 1 - k), 0.013 + 0.002 * k, 19 + 2 * k, 0.0105, cols, seed + k, rows=5))
    parts.append(hip_band(form, base, top))
    for th in np.linspace(-np.pi, np.pi, 7)[:-1] + 0.52:  # belt loops
        t = th + np.array([-0.045, 0.045])[None, :] * np.ones((4, 1))
        y = (top + 0.008 - np.array([-0.003, 0.004, 0.042, 0.049]))[:, None] * np.ones((1, 2))
        r = base(y, t) + 0.0155 + np.array([-0.002, 0.0035, 0.0035, -0.002])[:, None]
        p = np.stack([r * np.sin(t), y, form.middle(y) + r * np.cos(t)], -1)
        parts.append(outward(extras.grid(p, np.stack([t * 0.17 / TILE, y / TILE], -1), skirt_w(form)(t, y).reshape(8, -1), t * 0.17, np.full((4, 2), 0.01))))
    return sew(*parts)


def stuck(piece, on):
    """What is sewn on to a piece moves with the cloth it is sewn to, not with the body under it."""
    from scipy.spatial import cKDTree
    piece.weights = on.weights[cKDTree(on.verts).query(piece.verts.mean(0))[1]][None].repeat(len(piece.verts), 0)
    return piece


def small(piece, k):
    """A sewn-on shape made smaller about its own middle."""
    c = piece.verts.mean(0)
    piece.verts = c + (piece.verts - c) * k
    return piece


def armband(form, off, s0, s1, few, puff=0.012):
    """The sleeve of an off-shoulder top: round the upper arm only."""
    s, th = form.limb(form.v)
    room = off + puff * np.sin(np.pi * np.clip((s - s0) / (s1 - s0), 0, 1)) ** 0.7
    p = form.draped(room, 6)
    a = {"verts": p, "weights": form.w, "s": s, "th": th, "f0": (s1 - s) * 0.27, "f1": (s - s0) * 0.27, "f2": (form.armhole - 0.42) * 0.1}
    tris = form.tris
    for k in ("f2", "f1", "f0"):
        a, tris = clip(a, tris, a[k])
    keep, tris, uv = cuts.wrapped({k: a[k] for k in ("verts", "weights", "f0", "f1")}, tris, a["th"], 0.05 / TILE, -a["s"] * 0.25 / TILE)
    return Piece(keep["verts"], tris, uv, keep["weights"], uv[:, 0] * TILE, np.clip(np.minimum(keep["f0"], keep["f1"]), 0, 1)).thin(few)


def bow(form, th, y, out=0.016, size=0.050, at=None):
    """A ribbon bow tied at angle `th` round the waist at height `y`: two wings, a knot, two ends hanging."""
    c = extras.girth(form, y, np.array([th]), out)[0] if at is None else at
    side, away, up = np.array([np.cos(th), 0, -np.sin(th)]), np.array([np.sin(th), 0, np.cos(th)]), np.array([0, 1.0, 0])
    parts = []
    u, v = np.linspace(0, 1, 7), np.linspace(-1, 1, 5)
    for sign in (1, -1):
        half = 0.007 + 0.020 * np.sin(np.pi * u ** 0.8) ** 0.8
        p = c + side * (sign * size * u)[None, :, None] + up * (v[:, None] * half[None] + 0.012 * np.sin(np.pi * u)[None] * 0.6)[..., None] \
            + away * (0.011 * np.sin(np.pi * u)[None] * (1 - 0.5 * v[:, None] ** 2))[..., None]
        uv = np.stack([np.tile(u * size / TILE, (5, 1)), np.tile((v * 0.02 / TILE)[:, None], (1, 7))], -1)
        parts.append(extras.grid(p, uv, form.nearest(p.reshape(-1, 3)), flip=sign < 0))
        t = np.linspace(0, 1, 6)
        q = c + side * (sign * (0.010 + 0.034 * t))[None, :, None] - up * (1.45 * size * t)[None, :, None] + side * (np.linspace(-1, 1, 3)[:, None] * (0.008 + 0.005 * t[None]))[..., None] \
            + away * (0.004 + 0.004 * np.sin(3 * t))[None, :, None]
        uv = np.stack([np.tile(t * size / TILE, (3, 1)), np.tile((np.linspace(-1, 1, 3) * 0.01 / TILE)[:, None], (1, 6))], -1)
        parts.append(extras.grid(q, uv, form.nearest(q.reshape(-1, 3)), flip=sign > 0))
    a, b = np.linspace(-np.pi / 2, np.pi / 2, 5), np.linspace(-np.pi, np.pi, 9)
    k = c + away * 0.004 + 0.011 * (np.cos(a)[:, None, None] * (np.cos(b)[None, :, None] * away + np.sin(b)[None, :, None] * side) + np.sin(a)[:, None, None] * up * 1.25)
    uv = np.stack([np.tile(b * 0.01 / TILE, (5, 1)), np.tile((a * 0.01 / TILE)[:, None], (1, 9))], -1)
    parts.append(extras.grid(k, uv, form.nearest(k.reshape(-1, 3))))
    return sew(*parts)


def bow_at(form, radius, th, y, out, size=0.050):
    """bow() tied on a cloth of radius(y, th), `out` before it."""
    r = float(radius(np.array([y]), np.array([th]))[0]) + out
    return bow(form, th, y, out, size, np.array([r * np.sin(th), y, float(form.middle(y)) + r * np.cos(th)]))


def stripes(form, off, high, low):
    """Two narrow stripes down the outside of each leg of a pair of shorts."""
    v = form.v
    p = form.draped(off, 8)
    th, _ = form.polar(v)
    d = (np.abs(th) - np.pi / 2) * 0.17  # metres round the hip from the side seam, forward negative
    out = []
    for lo, hi in ((-0.030, -0.012), (0.004, 0.022)):
        a = {"verts": p, "weights": form.w, "f0": high - v[:, 1], "f1": v[:, 1] - low, "f2": np.where(form.arm > 0.02, -1.0, 1.0), "f3": d - lo, "f4": hi - d, "f5": np.abs(v[:, 0]) - 0.07}
        tris = form.tris
        for k in ("f2", "f5", "f0", "f1", "f3", "f4"):
            a, tris = clip(a, tris, a[k])
        if len(tris):
            uv = np.stack([a["verts"][:, 2] / TILE, a["verts"][:, 1] / TILE], 1)
            keep, tris, uv = cuts.wrapped({k: a[k] for k in ("verts", "weights")}, tris, uv[:, 0], 1.0, uv[:, 1])
            out.append(Piece(keep["verts"], tris, uv, keep["weights"]))
    return sew(*out)


def hoop(form, at, axis, out, thick, bone_of, sides=5, n=17):
    """A ring round a limb at `at`, standing `out` off its skin."""
    axis = axis / np.linalg.norm(axis)
    near = form.v[np.abs((form.v - at) @ axis) < 0.012]
    near = near[np.linalg.norm(near - at, axis=1) < 0.09]
    d = near - at
    d = d - axis * (d @ axis)[:, None]
    e1 = np.cross(axis, [0, 0, 1.0])
    e1 /= np.linalg.norm(e1)
    e2 = np.cross(axis, e1)
    q = np.linspace(0, 2 * np.pi, n)
    r = plate_reach(np.stack([d @ e1, d @ e2], 1), q) + out
    path = at + r[:, None] * (np.sin(q)[:, None] * e1 + np.cos(q)[:, None] * e2)
    return extras.cord(form, path, thick, sides, form.nearest(path, False, 4))


def plate_reach(s, q):
    import plate
    return plate.reach(s[:, [0, 1]], np.zeros(2), q)


def trinkets(form):
    """Two bangles on the left wrist and a fine chain round the right ankle."""
    a, b = form.joints["LowerArm.L"], form.joints["Wrist.L"]
    out = [hoop(form, a + (b - a) * t, b - a, 0.004 + 0.002 * k, 0.0028, "LowerArm.L") for k, t in enumerate((0.86, 0.80))]
    a, b = form.joints["LowerLeg.R"], form.joints["Foot.R"]
    out.append(hoop(form, a + (b - a) * 0.90, b - a, 0.004, 0.0020, "LowerLeg.R"))
    return sew(*out)


def waist_chain(form, y):
    """A thin chain lying round the waist, a little lower in front, with one short end hanging."""
    th = np.linspace(-np.pi, np.pi, 61)
    loop = extras.girth(form, y, th, 0.0)
    loop[:, 1] -= 0.022 * np.exp(-(th / 0.8) ** 2)
    r = form.look(form.cloth, loop[:, 1], th) + 0.0165
    loop[:, 0], loop[:, 2] = r * np.sin(th), form.middle(loop[:, 1]) + r * np.cos(th)
    size = 0.0030 + 0.0011 * np.cos(np.arange(61) * np.pi)
    drop = np.linspace(0, 1, 9)
    end = loop[36] + np.stack([0.004 * drop, -0.075 * drop, 0.006 * np.sin(np.pi * drop)], 1)
    return sew(extras.cord(form, loop, size, 5), extras.cord(form, end, 0.0028 + 0.0011 * np.cos(np.arange(9) * np.pi), 5))


def mini(form, hem, flare, count, deep, cols, seed, **more):
    """A short skirt; -> (skirt, radius). Its shorts are sewn in by chest()."""
    p, r = skirts.skirt(form, hem, flare, count, deep, cols, seed, **more)
    return outward(p), r


def tier(form, top, hem, out, count, deep, cols, seed):
    """One flounce: on the hull of the hips where it begins, standing `out` off it at its hem, gathered small."""
    base = skirts.bell(form, top, 0.005, 0.0, 1.0, 1.0)
    body = lambda y, t: base(y, t) + out * np.clip((top - y) / (top - hem), 0, 1) ** 1.6
    return outward(skirts.skirt(form, hem, 0.0, count, deep, cols, seed, top=top, body=body, sharp=0.9, gather=0.003)[0])


def ruffle(form, hem, cols, seed):
    """Two soft flounces to mid-thigh: snug over the hip, the lower one coming from under the upper."""
    top = form.waist + 0.012
    mid = (top + hem) / 2 - 0.01
    return sew(tier(form, top, mid, 0.030, 15, 0.075, cols, seed), tier(form, mid + 0.035, hem, 0.036, 17, 0.085, cols, seed + 1))


def waistband(form, top, high=0.034, out=0.017):
    return extras.band(form, top - high, top, out, cols=49, rows=3, puff=0.002)


def calmed(form, piece):
    """At the corner of an armhole one short edge may turn its shading too sharply: there the normals are drawn together
    until the piece keeps to SMOOTH. The shape stays."""
    for _ in range(12):
        if form.bumps(piece) <= SMOOTH:
            return
        count = piece.place.max() + 1
        at, n = np.zeros((count, 3)), np.zeros((count, 3))
        at[piece.place], n[piece.place] = piece.verts, piece.normals
        t = piece.place[piece.tris]
        e = np.unique(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]], t[:, [1, 0]], t[:, [2, 1]], t[:, [0, 2]]]), axis=0)
        k = 0.5 * ease(0.045, 0.015, np.linalg.norm(at - form.worst, axis=1))[:, None]
        n = n + (cuts.average(n, e, np.maximum(np.bincount(e[:, 0], minlength=count), 1)) - n) * k
        n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        piece.normals = n[piece.place]


def chest(form, bones):
    """-> {piece: [(Piece, sheet)]}: every piece of data/dresses_modern.json for one body."""
    got, plain = {}, {}  # plain: a chest piece before what is sewn on to it, for the check of its profile
    add = lambda name, sheet, piece: got.__setitem__(name, [(piece, sheet)])
    w, bust = form.waist, form.bust
    c = crotch(form)
    under = lambda top=w + 0.012: lower(form, 0.0045, top, c - SHORTS, 350)
    rise = w - 0.035  # where shorts and leggings end: on the hip
    hip = copy.copy(form)  # a mini skirt sits on the hip, so a cropped top shows a hand of midriff over it
    hip.waist = w - 0.020
    band = lambda f=hip, high=0.044: waistband(f, f.waist + 0.016, high)
    # ---- bottoms
    top_ = hip.waist + 0.004
    for name, more in (("M_Pleated", (0.030, 24, 0.0100, 97, 21, 0.45, 6)), ("M_Denimmini", (0.008, 3, 0.0020, 61, 22)), ("M_Skater", (0.042, 9, 0.0160, 85, 23))):
        got[name] = [(sew(short_skirt(form, top_, c - 0.13, *more), under(hip.waist - 0.040)), "Wool")]
    got["M_Rufflebow"] = [(sew(ruffled(form, hip.waist + 0.004, c - 0.13), under(hip.waist - 0.040), small(bow_at(form, hip_line(form, hip.waist + 0.004), 0.0, hip.waist - 0.008, 0.024, 0.046), 0.8)), "Linen")]
    knee, _ = skirts.skirt(form, 0.50, 0.24, 9, 0.030, 61, 31, slack=0.006, back=1.1)
    add("M_Kneeskirt", "Wool", sew(outward(knee), waistband(form, w + 0.014)))
    add("M_Gymshorts", "Linen", sew(toned(lower(form, 0.0055, rise, c - 0.070, 1000, plug=False)), toned(stripes(form, 0.0074, rise - 0.034, c - 0.066), True), toned(extras.band(form, rise - 0.032, rise + 0.003, 0.0085, cols=49, rows=3, puff=0.001))))
    add("M_Denimshorts", "Wool", lower(form, lambda y: 0.012 + 0.006 * ease(0.95, 0.84, y), rise, c - 0.09, 800, plug=False))
    add("M_Leggings", "Linen", lower(form, 0.0052, rise + 0.02, 0.105, 1700, plug=False))
    add("M_Jeans", "Wool", lower(form, lambda y: 0.0085 + 0.004 * ease(1.0, 1.2, y) - 0.0050 * ease(0.36, 0.27, y), w + 0.02, 0.085, 1500, plug=False))
    add("M_Wide", "Linen", lower(form, lambda y: 0.012 + 0.040 * ease(0.92, 0.35, y), w + 0.02, 0.095, 1500, rounds=12))
    add("M_Tights", "Yarn", lower(form, 0.0026, w - 0.030, 0.045, 1300, rounds=4, plug=False))
    # ---- tops
    tuck = rise - 0.06
    add("M_Tee", "Linen", top(form, "round", 0.0095, tuck, 1300, (0.0105, 0.68, 600, {"puff": lambda s: 0.010 * ease(0.2, 0.68, s)}), tuck=True))
    add("M_Tank", "Linen", top(form, "square", 0.0085, tuck, 1300, armhole=0.34, tuck=True))
    add("M_Ribbed", "Yarn", top(form, "round", 0.0085, tuck, 1300, (0.0065, 1.97, 900), tuck=True))
    add("M_Blouse", "Linen", top(form, "vee", 0.0125, tuck, 1300, (0.014, 1.22, 800, {"puff": lambda s: 0.014 * ease(0.85, 1.2, s), "crumple": 0.003}), stiff=2, tuck=True))
    add("M_Jumper", "Yarn", top(form, "round", 0.0175, tuck, 1300, (0.0150, 1.95, 900, {"crumple": 0.003, "rounds": 8}), stiff=4, tuck=True))
    add("M_Hoodie", "Yarn", rolled(form, top(form, "round", 0.0215, w - 0.115, 1300, (0.0175, 1.95, 900, {"crumple": 0.004, "rounds": 8}), stiff=5)))
    add("M_Offshoulder", "Linen", sew(tube_top(form, 0.0105, form.modest + 0.014, tuck, 1200), armband(form, 0.0105, 0.20, 0.66, 600)))
    crop = min(w + 0.058, bust - 0.118)  # a cropped top ends here: the midriff below it is the body's Waist, never more
    cap = lambda end: (0.0100, end, 450, {"puff": lambda s: 0.009 * ease(0.2, end, s)})
    add("M_Crop", "Linen", top(form, "round", 0.0090, crop, 1400, cap(0.62)))
    add("M_Halter", "Linen", halter(form, 0.0088, crop))
    for rows in (15, 14, 16, 13):  # where its rows cross the fold at the armpit is another matter on each body: the first net that lies smooth
        plain["M_Tube"] = bodice(form, tube_edge(form), crop, 0.0095, inner=rows, gather=form.modest - 0.022)
        on, over = lined.everywhere(form, plain["M_Tube"], lined.shapes(form), gathered(form)["M_Tube"])
        if (on is None or on[0] <= lined.LIMIT) and (over is None or over[0] <= lined.BEND):
            break
    add("M_Tube", "Linen", sew(plain["M_Tube"], small(bow_at(form, lambda y, t: form.look(fit_table(form, True), y, t), 0.0, form.modest - 0.022, 0.0220, 0.040), 0.62)))
    add("M_Strappy", "Linen", cami(form, 0.0085, crop))
    plain["M_Tiefront"] = top(form, "vee", 0.0110, crop, 1100, cap(0.66))  # the knot is a shape of its own
    add("M_Tiefront", "Linen", sew(plain["M_Tiefront"], bow(form, 0.0, crop - 0.004, 0.022, 0.046)))
    add("M_Leatherjacket", "Hide", open_top(form, 0.0245, w - 0.035, 1200, lambda y: 0.022 + 0.070 * ease(bust - 0.05, bust + 0.13, y), sleeve=(0.0205, 1.96, 900, {"crumple": 0.0035, "rounds": 8})))
    add("M_Cardigan", "Yarn", open_top(form, 0.0235, w - 0.21, 1300, lambda y: 0.050 + 0.035 * ease(bust - 0.05, bust + 0.13, y), sleeve=(0.0195, 1.97, 900, {"crumple": 0.003, "rounds": 8})))
    add("M_Openshirt", "Linen", open_top(form, 0.0200, w - 0.19, 1200, lambda y: 0.060 + 0.030 * ease(bust - 0.05, bust + 0.13, y), sleeve=(0.0170, 1.15, 800, {"crumple": 0.003, "puff": lambda s: 0.010 * ease(0.7, 1.15, s)})))
    # ---- whole
    def dress(name, kind, off, hem, flare, count, deep, seed, sleeve=None, **more):
        """A top and a skirt sewn at the waist under a narrow band: one piece of one cloth, with its shorts."""
        skirt, _r = mini(form, hem, flare, count, deep, 61 if count > 4 else 41, seed, slack=0.009, top=w - 0.012, **more)
        bodice = top(form, kind, off, w - 0.047, 1150, sleeve, armhole=0.52 if sleeve else 0.34)
        plain[name] = bodice
        return sew(bodice, skirt, under())
    got["M_Sundress"] = [(dress("M_Sundress", "square", 0.0090, c - 0.13, 0.24, 9, 0.050, 26, upper=6, sharp=0.9), "Linen")]
    got["M_Shirtdress"] = [(dress("M_Shirtdress", "vee", 0.0115, c - 0.24, 0.17, 5, 0.014, 27, (0.014, 1.18, 700, {"puff": lambda s: 0.012 * ease(0.8, 1.18, s), "crumple": 0.003}), back=1.1), "Linen")]
    got["M_Knitdress"] = [(dress("M_Knitdress", "round", 0.0125, c - 0.21, 0.09, 3, 0.004, 28, (0.0125, 1.96, 800, {"crumple": 0.0025, "rounds": 8}), gather=0.0), "Yarn")]
    got["M_Minidress"] = [(dress("M_Minidress", "square", 0.0085, c - 0.13, 0.05, 3, 0.003, 30, gather=0.0), "Linen")]
    # ---- small things
    add("M_Chain", "Gold", waist_chain(form, w - 0.050))
    over, cloth = form.over.copy(), form.cloth
    form.cloth = form.hull  # close to her, not at the distance of a gown
    jeans = got["M_Jeans"][0][0]
    corners, spread = jeans.verts[jeans.tris], np.random.default_rng(5).dirichlet((1, 1, 1), 24)
    form.lay_over([types.SimpleNamespace(verts=np.einsum("kc,tcx->tkx", spread, corners).reshape(-1, 3))])  # a belt lies over the jeans it holds
    add("M_Belt", "Hide", extras.band(form, rise - 0.040, rise - 0.004, 0.0060, cols=49, rows=3, puff=0.002))
    form.over, form.cloth = over, cloth
    add("M_Trinkets", "Gold", trinkets(form))
    # ---- swimwear: all of it covers breast and seat fully, nothing is cut high or low
    add("M_Swim_one", "Linen", top(form, "round", 0.0048, c - SWIM, 1900, lay=False))
    add("M_Swim_top", "Linen", top(form, "round", 0.0050, bust - 0.118, 1000))
    add("M_Swim_bottom", "Linen", lower(form, 0.0048, w - 0.085, c - SWIM, 700))
    # ---- feet
    add("M_Anklesocks", "Yarn", cuts.hose(form, 0.0042, 0.205, 0.085, 420))
    got.update(shoes.all_of(form, bones))
    count = lambda names: sum(len(p.tris) for n in names for p, _ in got[n])
    lean = [n for n in got if n not in HERO and count([n]) > 700 and not n.startswith(("M_Trainers", "M_Ankleboots", "M_Chunky", "M_Sandals"))]
    k = min(1.0, (BUDGET - count(got) + count(lean)) / count(lean))  # the whole wardrobe of ten bodies stays under 40 MB
    for n in lean:
        ask = lined.asked(form, gathered(form).get(n, ())) if n in CHEST + OVER else None
        got[n] = [(lined.thinned(p, int(len(p.tris) * k), held, ask=ask), sheet) for p, sheet in got[n]]
    for n in CHEST + OVER:
        for p, _ in got[n]:
            if n != "M_Tube":
                calmed(form, p)
        uneven = form.bumps(plain[n]) if n == "M_Tube" else max(form.bumps(p) for p, _ in got[n])  # (the bow sewn on it is no shape of hers)
        if uneven > SMOOTH:
            raise SystemExit(f"{n}: small shapes over the breast, {uneven:.0f} radians a metre at {form.worst}, {SMOOTH:.0f} allowed")
    lined.prove(form, {n: [plain[n]] if n in plain else [p for p, _ in got[n]] for n in CHEST + OVER}, gathered(form))
    form.peaks = {n: round(max(peaks(form, plain.get(n, p)) for p, _ in got[n]) * 1000, 1) for n in CHEST}
    for name, pose in poses(form).items():  # and as she stands, walks, sits and raises her arms
        for n in CHEST:
            form.peaks[n] = max(form.peaks[n], round(max(peaks(form, q, posed(form, q, pose)) for q in [plain.get(n)] or [p for p, _ in got[n]] if q is not None) * 1000, 1)) if plain.get(n) is not None else max(form.peaks[n], round(max(peaks(form, p, posed(form, p, pose)) for p, _ in got[n]) * 1000, 1))
    bad = {n: k for n, k in form.peaks.items() if k > PEAK}
    if os.environ.get("MODERN_PEAKS_ONLY_SAY"):
        print("side profile, mm off one curve in the worst pose:", form.peaks, flush=True)
    if bad and not os.environ.get("MODERN_PEAKS_ONLY_SAY"):
        raise SystemExit(f"the side profile over the breast is not one curve (mm off it, {PEAK} allowed): {bad}")
    return got


def gathered(form):
    """{piece: [(point, radius)]}: where a piece is meant to have folds, between the breasts and never on them."""
    y = np.array([form.modest - 0.022])
    front = np.array([0.0, y[0], float(form.middle(y)[0] + form.look(form.hull, y, np.zeros(1))[0])])
    return {"M_Tube": [(front, FAN + 0.0245)]}


def rolled(form, jumper):
    """A hooded jumper: the thick rolled collar lies on the very edge of its neck, so that no gap is left under it."""
    c = np.array([0.0, form.joints["Neck"][1], form.joints["Neck"][2] + 0.012])
    _, first, back = np.unique(np.round(jumper.verts, 5), axis=0, return_index=True, return_inverse=True)
    t = back.ravel()[jumper.tris]
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
    e, many = np.unique(e, axis=0, return_counts=True)
    p = jumper.verts[first[np.unique(e[many == 1])]]
    p = p[(np.hypot(p[:, 0], p[:, 2] - c[2]) < 0.17) & (p[:, 1] > c[1] - 0.16)]
    q = np.linspace(-np.pi, np.pi, 25)
    th = np.arctan2(p[:, 0], p[:, 2] - c[2])
    near = np.exp(-((np.angle(np.exp(1j * (q[:, None] - th[None]))) / 0.16) ** 2)) + 1e-9
    near /= near.sum(1, keepdims=True)
    r, y = near @ np.hypot(p[:, 0], p[:, 2] - c[2]), near @ p[:, 1]
    path = np.stack([r * np.sin(q), y + 0.006, c[2] + r * np.cos(q)], 1)
    return sew(jumper, extras.cord(form, path, 0.019, 7, form.nearest(path, True, 8), 0.0, 2.0))


# ---- a heroine: her own figure (W23-A's tools/build_heroes.py leaves her dummy in .cache/heroes), her own pieces

def hero_form(form, dummy):
    """cuts.Form of a heroine: the dummy of her own surface in the rest space of the folk body she is rigged as."""
    import geom
    her = copy.copy(form)
    for k in [k for k in vars(her) if k.startswith("_")]:
        delattr(her, k)
    names = [str(b) for b in dummy["bones"]]
    her.v, her.tris = np.asarray(dummy["v"], float), np.asarray(dummy["tris"], int)
    her.w = np.zeros((len(her.v), len(form.bones)))
    her.w[:, [form.ix[b] for b in names]] = dummy["w"]
    her.n = geom.smooth_normals(her.v, her.tris)
    edges = np.concatenate([her.tris[:, [0, 1]], her.tris[:, [1, 2]], her.tris[:, [2, 0]]])
    her.e, her.count = cuts.ring(edges, len(her.v))
    her.arm = her.w[:, [k for n, k in her.ix.items() if n.startswith(cuts.ARM)]].sum(1)
    a = her.arm.copy()
    for _ in range(12):
        a = 0.4 * a + 0.6 * cuts.average(a, her.e, her.count)[:, 0]
    her.armhole = a
    her.side = np.where(her.v[:, 0] >= 0, 1.0, -1.0)
    her.table()
    blank = her.v[~np.asarray(dummy["drawn"], bool) & (her.arm < 0.3)][:, 1]
    her.blank = (float(blank[blank > 1.2].min()), float(blank[blank > 1.2].max()), float(blank[blank < 1.2].min()), float(blank[blank < 1.2].max()))  # breast and lap: never drawn, always under cloth
    return her


def hero_chest(form, bones, who):
    """-> {piece: [(Piece, sheet)]} of one heroine: her own outfits only, under the names the book knows."""
    got, plain = {}, {}
    add = lambda name, sheet, piece: got.__setitem__(name, [(piece, sheet)])
    w, bust, c = form.waist, form.bust, crotch(form)
    hip = w - 0.020
    crop = min(w + 0.058, bust - 0.118)
    plain["M_Tube"] = bodice(form, tube_edge(form), crop, 0.0080, inner=15, gather=form.modest - 0.022)
    add("M_Tube", "Linen", sew(plain["M_Tube"], stuck(small(bow_at(form, lambda y, t: form.look(fit_table(form, True), y, t), 0.0, form.modest - 0.024, 0.0170, 0.040), 0.62), plain["M_Tube"])))
    add("M_Halter", "Linen", halter(form, 0.0075, crop))
    under = lower(form, 0.0045, hip - 0.040, c - SHORTS, 1200)
    skirt = ruffled(form, hip + 0.004, c - 0.13)
    add("M_Rufflebow", "Linen", sew(skirt, under, stuck(small(bow_at(form, hip_line(form, hip + 0.004), 0.0, hip - 0.012, 0.026, 0.046), 0.8), skirt)))
    rise = w - 0.035
    add("M_Gymshorts", "Linen", sew(toned(lower(form, 0.0055, rise, c - 0.070, 3200)), toned(stripes(form, 0.0074, rise - 0.034, c - 0.066), True), toned(extras.band(form, rise - 0.032, rise + 0.003, 0.0085, cols=49, rows=3, puff=0.001))))
    add("M_Anklesocks", "Yarn", cuts.hose(form, 0.0042, 0.205, 0.085, 420))
    # by the water: all of breast, lap and seat under lined cloth, the edges bound in the second colour
    low = min(bust - 0.105, getattr(form, "blank", (bust - 0.09,))[0] - 0.014)
    plain["M_Bikini_top"] = toned(halter(form, 0.0068, low, 0.026, inner=10, hug=True))
    add("M_Bikini_top", "Linen", sew(plain["M_Bikini_top"], stuck(toned(small(bow_at(form, lambda y, t: form.look(fit_table(form, True), y, t), 0.0, low + 0.016, 0.0170, 0.040), 0.6), True), plain["M_Bikini_top"])))
    high = w - 0.030
    add("M_Bikini_bottom", "Linen", sew(toned(lower(form, 0.0048, high, c - SWIM, 3200)), toned(flounce(form, hip_line(form, high), high - 0.060, high - 0.112, 0.0075, 0.010, 17, 0.0060, 97, 51, rows=3)),
                                       toned(extras.band(form, high - 0.026, high + 0.003, 0.0078, cols=49, rows=3, puff=0.001), True)))
    add("M_Wrapskirt", "Linen", sew(short_skirt(form, high - 0.010, c - 0.17, 0.016, 7, 0.0070, 85, 61), small(bow_at(form, hip_line(form, high - 0.010), 1.25, high - 0.03, 0.024, 0.046), 0.8)))
    shod = shoes.all_of(form, bones)
    for n in ("M_Trainers", "M_Sandals"):
        got[n] = shod[n]
    lined.prove(form, {n: [plain.get(n, got[n][0][0])] for n in ("M_Tube", "M_Halter", "M_Bikini_top")}, gathered(form))
    form.peaks = {n: round(max([peaks(form, plain.get(n, got[n][0][0]))] + [peaks(form, plain.get(n, got[n][0][0]), posed(form, plain.get(n, got[n][0][0]), pose)) for pose in poses(form).values()]) * 1000, 1) for n in ("M_Tube", "M_Halter", "M_Bikini_top")}
    form.bumpy = {n: round(form.bumps(plain.get(n, got[n][0][0]))) for n in ("M_Tube", "M_Halter", "M_Bikini_top")}
    print(who, "side profile, mm off one curve in the worst pose (%.1f allowed):" % PEAK, form.peaks, "bumps", form.bumpy, flush=True)
    if max(form.peaks.values()) > PEAK and not os.environ.get("MODERN_PEAKS_ONLY_SAY"):
        raise SystemExit(f"{who}: the side profile over the breast is not one curve")
    return got
