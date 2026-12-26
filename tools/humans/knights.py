"""Seven suits of armour for tools/build_armour.py, each from head to foot, out of the shapes of forge.py: what every
suit has (an arming coat, a cuirass, shoulders, arms, legs, a helm) is measured on the body and shaped by numbers in
knights.json; what only one of them has (wings, horns, a halo, scallop shells) is drawn here."""
import numpy as np
from scipy.interpolate import PchipInterpolator

import geom
import mh
from forge import (DAMASK, EMBER, ENGRAVED, FEATHER, FUR, GILT, HAMMERED, HIDE, IRON, MAIL, PI, QUILT, ROPE, SCALE, STEEL, STITCH, TILE, WOOL, Forge, Round, ease,
                   flat, lerp, near, rgb, star, unit)

SHEETS = {"steel": STEEL, "engraved": ENGRAVED, "iron": IRON, "rope": ROPE, "mail": MAIL, "quilt": QUILT, "hide": HIDE, "wool": WOOL, "scale": SCALE, "fur": FUR,
          "feather": FEATHER, "gilt": GILT, "damask": DAMASK, "stitch": STITCH, "ember": EMBER, "hammered": HAMMERED}
TORSO = ("Body", "Hips", "Abdomen", "Torso", "Chest")


class Man:
    """The body and what it wears under the armour, measured once."""

    def __init__(self, body, weights, bones, boots, trousers, skin):
        self.body, self.w, self.bones, self.boots, self.trousers, self.skin = body, weights, bones, boots, trousers, skin
        self.j = body.joints
        ix = self.ix = {n: k for k, n in enumerate(bones)}
        self.v = body.verts
        real = np.zeros(len(self.v), bool)
        real[mh.fan(body.base.body)[0]] = True
        real &= np.arange(len(self.v)) < 13380
        self.real = real
        v, w = self.v, weights
        trunk = real & (w[:, [ix[n] for n in TORSO] + [ix["Shoulder.L"], ix["Shoulder.R"]]].sum(1) > 0.55) & (np.abs(v[:, 0]) < 0.188)
        self.chest = Round(v[trunk], [0, 0, 0], span=(0.94, 1.52), rows=24, slab=0.03, rounds=6, cols=64)
        neck = real & (w[:, ix["Neck"]] > 0.4)
        self.neck = Round(v[neck], [0, 0, 0], span=(1.585, 1.66), rows=6, slab=0.02)
        cloth = np.concatenate([v[real & (v[:, 1] < 1.15) & (np.abs(v[:, 0]) < 0.26) & (v[:, 1] > 0.4)], trousers[0]])
        self.hips = Round(cloth, [0, 0, 0], span=(0.40, 1.14), rows=20, slab=0.03, rounds=6, cols=64)
        self.arm = Round(v[real & (w[:, ix["UpperArm.L"]] > 0.35)], self.j["UpperArm.L"], self.j["LowerArm.L"], (0.10, 0.30), 9, rounds=3)
        self.fore = Round(v[real & (w[:, ix["LowerArm.L"]] > 0.35)], self.j["LowerArm.L"], self.j["Wrist.L"], (0.0, 0.225), 9, rounds=3)
        left = trousers[0][trousers[0][:, 0] > 0]
        boot = boots[boots[:, 0] > 0]
        self.thigh = Round(left, self.j["UpperLeg.L"], self.j["LowerLeg.L"], (0.10, 0.44), 10, rounds=4)
        self.shin = Round(np.concatenate([left[left[:, 1] < 0.62], boot[boot[:, 1] > 0.12]]), self.j["LowerLeg.L"], self.j["Foot.L"], (0.0, 0.42), 12, rounds=4)
        foot = boot[boot[:, 1] < 0.135]
        self.foot = Round(foot, [0.204, 0.045, -0.06], [0.206, 0.045, 0.24], (0.02, 0.295), 12, slab=0.02, rounds=2, ahead=(0, 1.0, 0))
        self.ground = near(v[real], w[real])
        self.legs = near(trousers[0], trousers[1])
        ys, xs = v[trunk][:, 1], w[trunk][:, [ix[n] for n in TORSO]]
        rows = np.linspace(0.9, 1.56, 34)
        t = np.array([xs[np.abs(ys - y) < 0.03].mean(0) for y in rows])
        self.spine_rows, self.spine_t = rows, t / t.sum(1, keepdims=True)

    def spine(self, stiff=0.0):
        """Weights by height alone, so that a plate stays a plate. `stiff` 0..1 leans on the chest bone."""
        def f(p):
            y = lerp(p[:, 1], np.maximum(p[:, 1], 1.42), stiff)
            out = np.zeros((len(p), len(self.bones)))
            for k, n in enumerate(TORSO):
                out[:, self.ix[n]] = np.interp(y, self.spine_rows, self.spine_t[:, k])
            return out / out.sum(1, keepdims=True)
        return f

    def hang(self, share=0.55, top=0.98, low=0.66):
        """A skirt: the hips above, and lower down more and more of the thigh on that side."""
        def f(p):
            out = np.zeros((len(p), len(self.bones)))
            leg = share * ease(top, low, p[:, 1])
            left = ease(-0.13, 0.13, p[:, 0])
            out[:, self.ix["Body"]] = 1 - leg
            out[:, self.ix["UpperLeg.L"]], out[:, self.ix["UpperLeg.R"]] = leg * left, leg * (1 - left)
            return out
        return f


def mirror(f, start=0):
    """The other side of everything added since `start`."""
    swap = [f.ix.get(n[:-1] + {"L": "R", "R": "L"}[n[-1]], k) if n[-2:] in (".L", ".R") else k for k, n in enumerate(f.bones)]
    for p in list(f.parts[start:]):
        q = {k: x.copy() for k, x in p.items()}
        base = p["t"].min() if len(p["t"]) else 0
        first = sum(len(o["v"]) for o in f.parts[:[o is p for o in f.parts].index(True)])
        q["v"][:, 0] *= -1
        q["n"][:, 0] *= -1
        q["t"] = (p["t"] - first)[:, ::-1] + f.n
        q["w"] = p["w"][:, swap]
        f.parts.append(q)
        f.n += len(q["v"])
    return f


def mat(spec):
    """"steel #aabbcc" -> sheet, colour."""
    a, c = spec.split()
    return SHEETS[a], rgb(c)


# ---- the body

def coat(f, m, s):
    """The arming coat: the body itself, a finger thicker, from the neck to the wrists and the hips."""
    sheet, tint = mat(s["coat"])
    base, v, w, ix = m.body.base, m.v, m.w, m.ix
    hand = w[:, [k for n, k in ix.items() if n.startswith(("Index", "Middle", "Ring", "Pinky", "Thumb", "Wrist"))]].sum(1)
    ok = m.real & (v[:, 1] > 0.90) & (v[:, 1] < 1.632) & (hand < 0.5) & (w[:, ix["Head"]] < 0.3)
    faces = [g for g in base.body if all(ok[i] for i in g[1])]
    tris, tuv = mh.fan(faces)
    use = np.unique(tris)
    p = v.copy()
    n = geom.smooth_normals(v, mh.fan(base.body)[0])
    arm = w[:, [ix["LowerArm.L"], ix["LowerArm.R"], ix["UpperArm.L"], ix["UpperArm.R"]]].sum(1)
    thick = 0.0125 - 0.005 * np.clip(hand * 2, 0, 1) - 0.004 * ease(1.57, 1.61, v[:, 1]) * (1 - arm)
    p = p + n * thick[:, None]
    # wool does not follow the muscles: a few rounds of smoothing, then back out
    hood = [[] for _ in range(len(v))]
    for a, b, c in tris:
        hood[a] += [b, c]; hood[b] += [a, c]; hood[c] += [a, b]
    pairs = np.array([(a, b) for a in use for b in hood[a]])
    deg = np.maximum(np.bincount(pairs[:, 0], minlength=len(v)), 1)[:, None]
    q = p.copy()
    rim = np.bincount(tris.ravel(), minlength=len(v)) < 4
    for _ in range(10):
        mean = np.stack([np.bincount(pairs[:, 0], q[pairs[:, 1], k], minlength=len(v)) for k in range(3)], 1) / deg
        q = np.where((deg > 1) & ~rim[:, None], 0.5 * q + 0.5 * mean, q)
    out = ((q - v) * n).sum(1)
    q = q + n * np.maximum(0.0075 - out, 0)[:, None]
    nn = geom.smooth_normals(q, tris)
    a, b, t = geom.split(tris, tuv)
    t = geom.decimate(q[a], nn[a], t, s.get("coat_tris", 1700), a)
    keep, t = geom.compact(t, len(a))
    a, b = a[keep], b[keep]
    f.cloth(q[a], nn[a], base.uvs[b] * 2.05 / TILE[sheet], t, sheet, tint, w[a])


def pleats(th, y, n, deep, seed=0.0):
    """How far cloth stands out in folds."""
    return deep * (np.sin(th * n + 0.7 * np.sin(th * 2 + seed)) * 0.62 + 0.28 * np.sin(th * (n * 1.7) + 2.0 + seed) + 0.25 * np.sin(th * (n * 0.45) + seed))


def clear(m, p, lift, most=0.06):
    """Points of a skirt pushed off the thigh of their side until a cuisse fits under them."""
    side = np.where(p[..., :1] < 0, -1.0, 1.0)
    q = p * np.concatenate([side, np.ones_like(side), np.ones_like(side)], -1) - m.thigh.o
    a, s, b = q @ m.thigh.side, q @ m.thigh.ax, q @ m.thigh.fwd
    c = m.thigh.middle(np.clip(s, *m.thigh.ys[[0, -1]]))
    a, b = a - c[..., 0], b - c[..., 1]
    r = np.maximum(np.hypot(a, b), 1e-4)
    need = np.clip(m.thigh.radius(np.clip(s, *m.thigh.ys[[0, -1]]), np.arctan2(a, b)) + lift - r, 0, most) * ease(0.02, 0.12, s)
    for _ in range(3):  # no steps in the cloth
        need = np.maximum(need, 0.5 * need + 0.25 * (np.concatenate([need[:, :1], need[:, :-1]], 1) + np.concatenate([need[:, 1:], need[:, -1:]], 1)))
    out = (a / r)[..., None] * m.thigh.side + (b / r)[..., None] * m.thigh.fwd
    return p + out * need[..., None] * np.concatenate([side, np.ones_like(side), np.ones_like(side)], -1)


def skirt(f, m, s, start=1.075):
    """The skirts of the coat, open in front and behind, over the thighs."""
    sheet, tint = mat(s["skirt"])
    trim = mat(s["skirt_trim"]) if "skirt_trim" in s else None
    low = s.get("skirt_low", 0.60)
    flare, folds, deep = s.get("skirt_flare", 0.05), s.get("skirt_folds", 9), s.get("skirt_deep", 0.012)
    k = f_start = len(f.parts)
    gap = s.get("skirt_gap", 4.0)
    th = np.radians(np.linspace(gap, 180 - gap * 0.7, 25))
    y = np.linspace(start, low, 9)[:, None]
    down = ease(start, low, y)
    hem = low + 0.02 * np.cos(2 * th)[None] + s.get("skirt_point", 0.0) * np.cos(th)[None]
    yy = start + (hem - start) * np.linspace(0, 1, 9)[:, None]
    p = m.hips.at(yy, th[None], 0.022 + flare * down ** 1.2 + pleats(th, y, folds, deep)[None] * down)
    p = clear(m, p, 0.036)
    f.plate(p, sheet, tint, m.hang(s.get("skirt_share", 0.94), 1.0, 0.80), trim, 0.003, 0.004 if trim is None else s.get("skirt_roll", 0.007), centre=[0, 0.8, 0], sides="blr", bead=True)
    mirror(f, k)


def tabard(f, m, s):
    """A long cloth before and behind, held by the belt, with the arms of the order on it."""
    t = s["tabard"]
    sheet, tint = mat(t["cloth"])
    trim = mat(t["trim"])
    for back in (False, True):
        if back and t.get("front_only"):
            continue
        wide = t["wide"]
        cols = np.linspace(-1, 1, 11)
        top, low = 1.075, t["low"]
        u = np.linspace(0, 1, 9)
        rows = []
        for q in u:
            y = np.full(11, lerp(top, low, q))
            y = y - t.get("point", 0.06) * (1 - np.abs(cols)) * ease(0.6, 1.0, q)
            half = wide * lerp(0.72, 1.0, ease(0, 0.6, q)) / 2
            th = np.arcsin(np.clip(cols * half / 0.19, -0.98, 0.98)) + (PI if back else 0)
            if back:
                th = PI - np.arcsin(np.clip(cols * half / 0.19, -0.98, 0.98))
            lift = 0.034 + s.get("skirt_flare", 0.05) * ease(0, 1, q) ** 1.2 + 0.012 + 0.006 * np.sin(cols * 5 + 1) * q
            rows.append(m.hips.at(y, th, lift))
        p = clear(m, np.stack(rows), 0.060)
        f.plate(p, sheet, tint, m.hang(0.94, 1.0, 0.80), trim, 0.002, 0.006, centre=[0, 0.8, 0], sides="blr")


def belt(f, m, s, y=1.075, wide=0.046, lift=0.030):
    sheet, tint = mat(s.get("belt", "stitch #3a2618"))
    th = np.linspace(-PI, PI, 41)
    cut = [(-0.5, -0.004), (-0.44, 0.0035), (0.44, 0.0035), (0.5, -0.004)]
    p = np.stack([m.hips.at(y + a * wide, th, lift + h) for a, h in cut])
    uv = np.stack([np.tile(th * 0.17 / TILE[sheet], (4, 1)), np.tile(np.array([0.0, 0.05, 0.95, 1.0])[:, None], (1, 41))], -1)
    w = m.spine()
    f.grid(p, sheet, tint, w, centre=[0, y, 0], wrap=True, uv=uv, wear=np.repeat([0.4, 0.1, 0.1, 0.4], 41))
    metal = mat(s["trim"])[1]
    at = m.hips.at(y, 0.0, lift + 0.006)
    if s.get("belt_boss"):
        disc(f, at, [0, 0, 1], s["belt_boss"], mat(s["trim"]), w, 0.008)
    else:
        f.buckle(at, [0, 0, 1], [1, 0, 0], (0.05, 0.062), metal, w, 0.0032)
    for a in np.radians([28, 52, 76, 104, 128, 152]):
        for sgn in (-1, 1):
            f.rivets(m.hips.at(y, a * sgn, lift + 0.004), unit(m.hips.at(y, a * sgn, 0.1) - m.hips.at(y, a * sgn, 0.0)), 0.0062, metal, w)
    if s.get("pouches"):
        for a in np.radians(s["pouches"]):
            o = m.hips.at(y - 0.055, a, lift + 0.012)
            out = unit(m.hips.at(y - 0.055, a, 0.1) - o) * [1, 0, 1]
            pouch(f, o, unit(out), (0.075, 0.095, 0.034), "#4a3322", metal, {"Body": 0.8, "UpperLeg.L" if a > 0 else "UpperLeg.R": 0.2})


def pouch(f, at, out, size, tint, metal, w):
    side = np.cross([0, 1.0, 0], out)
    up = np.array([0, 1.0, 0])
    a = np.linspace(-PI / 2, PI / 2, 7)
    prof = [(1.0, 0.62), (0.6, 1.0), (-0.5, 1.0), (-1.0, 0.6)]
    p = np.stack([at + side[None] * (np.sin(a) * size[0] / 2 * (0.9 + 0.1 * r))[:, None] + out[None] * (np.sign(np.cos(a)) * np.abs(np.cos(a)) ** 0.5 * size[2] * r)[:, None] + up * h * size[1] / 2 for h, r in prof])
    f.grid(p, HIDE, tint, w, centre=at - out * 0.05)
    flap = np.stack([at + side[None] * (np.sin(a) * size[0] / 2 * 1.04)[:, None] + out[None] * (np.sign(np.cos(a)) * np.abs(np.cos(a)) ** 0.5 * size[2] * r + 0.002)[:, None] + up * h for h, r in
                     ((size[1] * 0.52, 0.2), (size[1] * 0.5, 0.75), (size[1] * 0.3, 1.04), (-size[1] * 0.06, 1.08))])
    f.plate(flap, HIDE, rgb(tint) * 0.8, w, None, 0.003, 0.003, centre=at - out * 0.05, bead=False)
    f.rivets(at + out * (size[2] * 1.1 + 0.002) - up * size[1] * 0.0, out, 0.007, metal, w)


def disc(f, at, out, r, trim, w, high=0.008, rays=0):
    """A boss: a turned plate with a rim."""
    out = unit(out)
    x = unit(np.cross([0.02, 1.0, 0.01], out))
    y = np.cross(out, x)
    a = np.linspace(0, 2 * PI, 17)
    prof = [(1.0, -0.4), (1.0, 0.45), (0.9, 0.6), (0.82, 0.35), (0.5, 0.75), (0.0, 1.0)]
    p = np.stack([at + r * q * (np.cos(a)[:, None] * x + np.sin(a)[:, None] * y) + out * high * h for q, h in prof])
    f.grid(p, trim[0], trim[1], w, centre=at - out * 0.1, wrap=True, wear=np.repeat([0.2, 0.9, 0.8, 0.1, 0.3, 0.3], 17))


def cuirass(f, m, s):
    """Breast and back, the plackart over the belly, lames below. The breast has a ridge or flutes."""
    sheet, tint = mat(s["plate"])
    trim = mat(s["trim"])
    c = s["breast"]
    top, bottom = c.get("top", 1.512), 1.07
    w = m.spine(c.get("stiff", 0.45))
    for back in (False, True):
        a = np.linspace(-1, 1, 25)
        reach = np.radians(99 if not back else 95)
        th = a * reach
        aa = np.abs(th)
        high = 1.375 + (top - 1.375) * ease(1.32, 0.74, aa)
        high = high - (0.030 if not back else 0.0) * ease(0.42, 0.0, aa)
        low = np.full(25, bottom) - (0.035 if not back else 0.0) * ease(0.5, 0.0, aa) * c.get("point", 1.0)
        u = np.linspace(0, 1, 13)[:, None]
        y = low + (high - low) * u
        at_th = th if not back else PI - th
        lift = 0.024 + 0.0 * y
        if not back:
            lift = lift + c.get("belly", 0.016) * np.exp(-((y - 1.30) / 0.12) ** 2) * ease(1.5, 0.3, aa)
            lift = lift + c.get("ridge", 0.010) * np.exp(-(aa / 0.10) ** 2) * ease(1.02, 1.14, y) * ease(1.52, 1.40, y)
        else:
            lift = lift + 0.006 * np.exp(-((aa - 0.42) / 0.22) ** 2) * ease(1.15, 1.35, y) - 0.004 * np.exp(-(aa / 0.12) ** 2)
        n = c.get("flutes", 0)
        if n:
            # they fan out from the waist to the shoulders
            fan = lerp(1.0, 0.72, ease(1.10, 1.45, y))
            lift = lift + 0.0032 * np.cos(th * n * fan * (1.0 if not back else 0.8)) * ease(1.12, 1.20, y) * ease(1.50, 1.40, y) * ease(0.12, 0.3, aa)
        lift = lift - 0.010 * np.exp(-((y - 1.12) / 0.035) ** 2)
        lift = lift + 0.010 * ease(1.10, 1.07, y)
        if back:
            lift = lift - 0.003
        p = m.chest.at(y, at_th, lift)
        f.plate(p, sheet, tint, w, trim, roll=c.get("roll", 0.0048), centre=[0, 1.3, 0.02])
    # straps over the shoulders that hold the two together
    for x in (-1, 1):
        f.strap(np.array([m.chest.at(1.30 + 0 * k, x * k, 0.030) for k in np.radians([84, 92, 99, 106])]), np.array([[x, 0, 0]] * 4), 0.028, "#3a2618", w)
    if "plackart" in c:
        sh2, tint2 = mat(c["plackart"])
        a = np.linspace(-1, 1, 21)
        th = a * np.radians(88)
        aa = np.abs(th)
        high = 1.185 + c.get("rise", 0.13) * np.exp(-(aa / 0.34) ** 1.5) + 0.02 * ease(0.7, 1.5, aa)
        u = np.linspace(0, 1, 7)[:, None]
        y = bottom - 0.012 - 0.035 * ease(0.5, 0, aa) + (high - bottom + 0.012) * u
        lift = 0.030 + c.get("belly", 0.016) * np.exp(-((y - 1.30) / 0.12) ** 2) * ease(1.5, 0.3, aa) + c.get("ridge", 0.010) * np.exp(-(aa / 0.10) ** 2) * ease(1.02, 1.14, y)
        lift = lift - 0.010 * np.exp(-((y - 1.12) / 0.035) ** 2) + 0.012 * ease(1.10, 1.06, y)
        f.plate(m.chest.at(y, th, lift), sh2, tint2, w, trim, centre=[0, 1.2, 0.02])
    if "bands" in c:
        # raised bands across the breast, riveted on
        for k, deg in enumerate(c["bands"]):
            th = np.linspace(-1, 1, 19) * np.radians(80)
            y0 = deg
            y = y0 - 0.02 * np.abs(th)
            lift = 0.031 + c.get("belly", 0.016) * np.exp(-((y - 1.30) / 0.12) ** 2) * ease(1.5, 0.3, np.abs(th)) + c.get("ridge", 0.010) * np.exp(-(np.abs(th) / 0.10) ** 2)
            p = np.stack([m.chest.at(y + d, th, lift + h) for d, h in ((-0.013, -0.006), (-0.012, 0.0), (0.012, 0.0), (0.013, -0.006))])
            f.grid(p, trim[0], trim[1], w, centre=[0, 1.3, 0.02], wear=np.repeat([0.3, 0.6, 0.6, 0.3], 19))
            f.rivets(m.chest.at(y[1::3], th[1::3], lift[1::3] + 0.001), unit(m.chest.at(y[1::3], th[1::3], 0.1) - m.chest.at(y[1::3], th[1::3], 0.0)), 0.0055, trim[1], w)


def faulds(f, m, s):
    """Hoops of plate round the hips, each a little under the one above, and the tassets that hang from the last."""
    q = s["faulds"]
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    n, deep = q.get("hoops", 3), q.get("deep", 0.042)
    y = 1.065
    w = m.hang(0.25, 1.0, 0.8)
    for k in range(n):
        for back in (False, True):
            th = np.linspace(-1, 1, 17) * np.radians(q.get("round", 92))
            th = PI - th if back else th
            u = np.linspace(0, 1, 3)[:, None]
            dip = q.get("arch", 0.012) * np.cos(2 * th)
            yy = y - k * deep * 0.86 - u * deep * 1.25 + dip * u + 0.01 * (n - k) / n * 0
            lift = 0.034 + 0.008 * k + 0.016 * u + q.get("flare", 0.0) * (k + u)
            f.plate(m.hips.at(yy, th, lift), sheet, tint, w, trim if q.get("trimmed", True) else None, roll=0.0036, centre=[0, 1.0, 0], bead=q.get("trimmed", True), sides="b" if back else "tblr" if k == n - 1 else "blr")
    if "tassets" in q:
        start = y - (n - 1) * deep * 0.86 - deep * 0.9
        for t in q["tassets"]:
            k0 = len(f.parts)
            mid, wide, long, kind = np.radians(t["at"]), t["wide"], t["long"], t.get("kind", "round")
            lames = t.get("lames", 1)
            for g in range(lames):
                a = np.linspace(-1, 1, 11)
                part = long / lames
                u = np.linspace(0, 1, 8 if lames == 1 else 4)[:, None]
                last = g == lames - 1
                width = wide * (1 - 0.05 * g)
                shape = np.ones_like(u)
                tip = 0.0
                if last:
                    if kind == "round":
                        tip = -0.45 * part * np.abs(a) ** 3
                    elif kind == "point":
                        tip = 0.35 * part * (1 - np.abs(a)) - 0.2 * part * np.abs(a) ** 2
                    elif kind == "square":
                        tip = -0.12 * part * np.abs(a) ** 6
                yy = start - g * part * 0.9 - u * (part + tip)
                r = 0.20
                th = mid + a * width / r / 2 * lerp(0.82, 1.0, ease(0, 0.5, (g + u) / lames))
                lift = 0.052 + 0.010 * (n - 1) + 0.026 * (g + u) / lames * long / 0.2 + 0.010 * (1 - a ** 2) + 0.004 * (lames - g) + t.get("ridge", 0.005) * np.exp(-(a / 0.16) ** 2)
                f.plate(clear(m, m.hips.at(yy, th, lift), 0.054), sheet, tint, m.hang(0.88, 1.0, 0.80), trim, roll=0.0042, centre=[0, 0.85, 0])
            if t.get("straps", True):
                for e in (-0.55, 0.55):
                    th = mid + e * wide / 0.20 / 2 * 0.85
                    path = np.array([m.hips.at(start + d, th, 0.060 + 0.010 * (n - 1) + h) for d, h in ((0.045, 0.004), (0.015, 0.006), (-0.022, 0.012))])
                    out = unit(m.hips.at(start, th, 0.2) - m.hips.at(start, th, 0.0))
                    f.strap(path, out, 0.017, "#3a2618", m.hang(0.72, 1.0, 0.8))
                    f.rivets(path[2] + out * 0.004, out, 0.005, trim[1], m.hang(0.72, 1.0, 0.8))
            if not t.get("one"):
                mirror(f, k0)


def gorget(f, m, s):
    """The collar: hoops round the neck and a skirt of plate on the breast."""
    g = s["gorget"]
    sheet, tint = mat(g.get("plate", s["plate"]))
    trim = mat(s["trim"])
    w = lambda p: (lambda a: a / a.sum(1, keepdims=True))(m.spine(1.0)(p) * (1 - 0.45 * ease(1.57, 1.63, p[:, 1]))[:, None] + near_one(m, "Neck", len(p)) * (0.45 * ease(1.57, 1.63, p[:, 1]))[:, None])
    th = np.linspace(-PI, PI, 33)
    hoops = g.get("hoops", 2)
    high = g.get("high", 1.632)

    def at(y, th, lift):
        r = m.neck.radius(np.clip(y, 1.59, 1.65), th) + 0.017 + lift + 0.088 * ease(1.598, 1.49, y) ** 1.25 * (1 + 0.15 * np.abs(np.sin(th))) + 0.012 * ease(1.61, 1.64, y)
        mid = m.neck.middle(np.clip(y, 1.60, 1.65))
        z = mid[..., 1] - 0.018 * ease(1.58, 1.50, y)
        return np.stack([r * np.sin(th), y + 0 * th, z + r * np.cos(th)], -1)

    # the skirt lies on breast and shoulders: longer before and behind than at the sides
    low = 1.512 - g.get("dip", 0.035) * np.cos(th) ** 2 + 0.016 * np.sin(th) ** 2
    u = np.linspace(0, 1, 6)[:, None]
    f.plate(at(1.592 + (low - 1.592) * u, th, 0.006), sheet, tint, w, trim, wrap=True, sides="b", centre=[0, 1.50, 0.02])
    for k in range(hoops):
        y0 = 1.578 + k * (high - 1.585) / hoops
        u = np.linspace(0, 1, 3)[:, None]
        f.plate(at(y0 + u * ((high - 1.585) / hoops + 0.010), th, 0.0045 - 0.002 * k + 0.003 * u + g.get("flare", 0.0) * (k + u) ** 2), sheet, tint, w, trim if k == hoops - 1 else None, wrap=True, sides="t" if k < hoops - 1 else "b", roll=0.004, bead=k == hoops - 1, centre=[0, 1.58, 0.02])


def near_one(m, bone, n):
    w = np.zeros((n, len(m.bones)))
    w[:, m.ix[bone]] = 1
    return w


# ---- shoulders and arms

SH = {"keys": [-0.10, -0.075, -0.04, 0.0, 0.05, 0.10, 0.17], "r": [0.052, 0.074, 0.091, 0.097, 0.091, 0.079, 0.069]}


def shoulder_frame(m):
    a, b = m.j["UpperArm.L"], m.j["LowerArm.L"]
    # leaning out: between the arm as it stands and the level
    ax = unit(unit(b - a) + np.array([0.55, 0.10, 0]))
    fwd = np.array([0, 0, 1.0])
    out = unit(np.cross(fwd, ax))
    out = out if out[1] > 0 else -out
    return a + np.array([0.0, 0.004, 0.0]), ax, fwd, out


def hoop(m, s, a, grow=0.0, scale=1.0, high=0.0):
    """A point of the shoulder: s metres down the arm, angle a from the front over the top to the back."""
    o, ax, fwd, up = shoulder_frame(m)
    s, a = np.broadcast_arrays(np.asarray(s, float), np.asarray(a, float))
    r = np.interp(s, SH["keys"], SH["r"]) * scale + grow
    return o + ax * s[..., None] + fwd * (r * 1.04 * np.cos(a))[..., None] + up * (r * np.sin(a) + high * np.maximum(np.sin(a), 0))[..., None]


def pauldron(f, m, s, p):
    """One shoulder: a cop and lames down the arm."""
    sheet, tint = mat(p.get("plate", s["plate"]))
    trim = mat(s["trim"])
    kind, n, size = p.get("kind", "round"), p.get("lames", 4), p.get("size", 1.0)
    lame_w = lambda q: {"Shoulder.L": 1 - q, "UpperArm.L": q}
    o, ax, fwd, up = shoulder_frame(m)
    # the lames first, from the arm upwards
    first, step = 0.052, p.get("step", 0.030)
    for k in range(n - 1, 0, -1):
        s0 = first + (k - 1) * step
        a = np.radians(np.linspace(-18 + 5 * k, 198 - 5 * k, 15))
        u = np.linspace(0, 1, 3)[:, None]
        point = 0.0
        if kind in ("point", "thorn"):
            point = 0.022 * np.exp(-((a - PI / 2) / 0.35) ** 2)
        elif kind == "shell":
            point = 0.006 * np.cos(a * 11)
        ss = s0 - 0.008 + u * (step * 1.35 + point)
        f.plate(hoop(m, ss, a, 0.004 + 0.010 * u ** 2 + 0.0015 * (n - k), lerp(size, 1.0, 0.35)), sheet, tint, lame_w(min(0.62 + 0.12 * k, 1.0)), trim if p.get("trimmed", True) else None,
                roll=0.0036, bead=p.get("trimmed", True), centre=o + ax * s0, sides="blr")
    # the cop
    a = np.radians(np.linspace(p.get("front", -26), p.get("back", 204), 21))
    u = np.linspace(0, 1, 9)[:, None]
    head, foot = p.get("head", -0.092), first + 0.022
    ss = head + (foot - head) * u
    grow = 0.014 + 0.016 * ease(0.72, 1.0, u) + 0.004 * n * 0.5
    extra = np.zeros((9, 21))
    if kind == "flute":
        extra = 0.0036 * np.cos((a - PI / 2) * 9) * ease(0.08, 0.35, u) * ease(1.0, 0.85, u)
    if kind == "shell":  # a scallop: ribs that run out from the neck to a wavy edge
        extra = 0.0065 * np.cos((a - PI / 2) * 11) * ease(0.1, 0.6, u)
        ss = ss + 0.010 * np.cos((a - PI / 2) * 11) * ease(0.6, 1.0, u)
    if kind in ("point", "thorn"):
        ss = ss + 0.030 * np.exp(-((a - PI / 2) / 0.33) ** 2) * ease(0.5, 1.0, u)
        extra = 0.013 * np.exp(-((a - PI / 2) / 0.13) ** 2) * ease(0.0, 0.3, u)
    f.plate(hoop(m, ss, a, grow + extra, size, p.get("high", 0.0)), sheet, tint, lame_w(0.42), trim, roll=0.0052, centre=o)
    if p.get("second"):  # a smaller plate riveted on top of the cop
        sh2, tint2 = mat(p["second"])
        a2 = np.radians(np.linspace(28, 152, 13))
        u = np.linspace(0, 1, 5)[:, None]
        s2 = -0.070 + 0.092 * u * (1 - 0.35 * ((a2 - PI / 2) / 1.08) ** 2)
        f.plate(hoop(m, s2, a2, 0.026 + 0.004 * n * 0.5 + 0.010 * u, size, p.get("high", 0.0)), sh2, tint2, lame_w(0.42), trim, centre=o)
        e = a2[1:-1:3]
        f.rivets(hoop(m, np.full(4, -0.055), e, 0.030 + 0.004 * n * 0.5, size, p.get("high", 0.0)), hoop(m, np.full(4, -0.055), e, 0.2) - hoop(m, np.full(4, -0.055), e, 0.0), 0.0058, trim[1], lame_w(0.42))
    if p.get("guard"):  # stands up beside the neck and turns a blow away from it
        a2 = np.radians(np.linspace(38, 158, 13))
        u = np.linspace(0, 1, 4)[:, None]
        rise = p["guard"] * np.sin(np.linspace(0.12, PI - 0.12, 13)) ** 0.7
        base = hoop(m, -0.046 + 0 * a2, a2, grow=0.018 + 0.002 * n, scale=size, high=p.get("high", 0.0))
        q = base[None] + (np.array([-0.10, 1.0, 0])[None, None] * u[..., None] + np.array([-0.30, 0, 0])[None, None] * u[..., None] ** 2) * rise[None, :, None]
        f.plate(q, sheet, tint, {"Shoulder.L": 0.7, "Chest": 0.3}, trim, roll=0.005, centre=[0.0, 1.50, 0.0], bead=True)
    if p.get("fin"):
        fin(f, m, p, s, size)
    if p.get("spikes"):
        for q in p["spikes"]:
            root = hoop(m, q[0], np.radians(q[1]), grow=0.018, scale=size)
            way = unit(hoop(m, q[0], np.radians(q[1]), grow=0.2) - root + ax * 0.12)
            t = np.linspace(0, 1, 5)
            path = root + way[None] * (t * q[2])[:, None] + up[None] * (0.25 * q[2] * t ** 2)[:, None]
            f.tube(path, np.array([1.0, 0.8, 0.55, 0.3, 0.03]) * q[2] * 0.19, sheet, tint, lame_w(0.42), 6, fwd, wear=np.repeat(np.linspace(0.1, 1.0, 5), 7))


def fin(f, m, p, s, size):
    """A comb of plate over the shoulder, pierced like a fish's fin."""
    sheet, tint = mat(p["fin"])
    a = np.radians(np.linspace(25, 160, 17))
    base = hoop(m, -0.004 + 0 * a, a, 0.020, size)
    o, ax, fwd, up = shoulder_frame(m)
    top = base + unit(base - (o + ax * -0.004)) * (0.020 + 0.036 * np.sin((a - a[0]) / (a[-1] - a[0]) * PI) ** 0.6 * (0.8 + 0.2 * np.cos(np.arange(17) * PI)))[:, None]
    for k in (-1, 1):
        q = np.stack([base + ax * 0.007 * k, (base + top) / 2 + ax * 0.004 * k, top])
        f.grid(q, sheet, tint, {"Shoulder.L": 0.58, "UpperArm.L": 0.42}, centre=(base + top).mean(0) / 2 - ax * 0.05 * k, wear=np.repeat([0.1, 0.3, 1.0], 17))


def sleeve(f, m, s):
    """The plate of the upper arm, or straps where there is none."""
    kind = s.get("sleeve", "plate")
    w = {"UpperArm.L": 1.0}
    if kind == "plate":
        sheet, tint = mat(s["plate"])
        th = np.radians(np.linspace(-62, 212, 17))
        u = np.linspace(0, 1, 5)[:, None]
        f.plate(m.arm.at(0.125 + 0.10 * u, th, 0.017 + 0.003 * ease(0.8, 1, u)), sheet, tint, w, mat(s["trim"]) if s.get("arm_trim", True) else None, roll=0.0035, centre=m.arm.axis(0.18))
    elif kind == "straps":
        for y in (0.15, 0.205):
            th = np.linspace(-PI, PI, 17)
            path = m.arm.at(y, th, 0.0145)
            f.strap(path, path - m.arm.axis(y), 0.024, "#33231a", w, thick=0.003)


def cap(f, at, pole, along, size, angle, sheet, tint, w, trim, ridge=0.0, n=17, rows=6, flutes=0):
    """A cup: over an elbow or a knee. size (along, across, high)."""
    pole = unit(pole)
    x = unit(np.asarray(along) - pole * (np.asarray(along) @ pole))
    y = np.cross(pole, x)
    a = np.linspace(0, 2 * PI, n)
    q = np.linspace(0.0, np.radians(angle), rows)[:, None]
    r = np.sin(q)
    bump = ridge * np.exp(-(np.sin(a) / 0.22) ** 2) * np.sin(np.minimum(q * 1.2, PI / 2))
    if flutes:
        bump = bump + 0.004 * np.cos(a * flutes) * ease(0.3, 1.0, r)
    p = at + x * (r * np.cos(a) * size[0])[..., None] + y * (r * np.sin(a) * size[1])[..., None] + pole * ((np.cos(q) * 1.0 + 0 * a) * size[2] + bump)[..., None]
    f.plate(p, sheet, tint, w, trim, wrap=True, sides="b", centre=at - pole * 0.05)


def fan(f, at, out, up, size, sheet, tint, w, trim, lobes=2, bend=0.35):
    """The wing beside an elbow or a knee: a heart-shaped plate that bends round it."""
    out, up = unit(out), unit(up)
    side = unit(np.cross(up, out))
    a = np.linspace(-PI, PI, 21)
    rim = 1.0 - (0.16 * np.exp(-((np.abs(a) - 0) / 0.32) ** 2) if lobes == 2 else 0.0)
    if lobes > 2:
        rim = 0.88 + 0.12 * np.cos(a * lobes)
    rows = []
    for q, h in ((0.0, 0.16), (0.5, 0.12), (1.0, 0.0)):
        r = rim * q
        rows.append(at + side * (r * np.cos(a) * size[0])[:, None] + up * (r * np.sin(a) * size[1])[:, None] + out * (h * size[0] - bend * size[0] * (r * np.cos(a)) ** 2)[:, None])
    f.plate(np.stack(rows), sheet, tint, w, trim, wrap=True, sides="b", roll=0.0036, centre=at - out * 0.05)


def arms(f, m, s):
    """Left forearm, elbow and hand; the right is their mirror."""
    q = s["arm"]
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    low = {"LowerArm.L": 1.0}
    kind = q.get("vambrace", "plate")
    th = np.linspace(-PI, PI, 25)
    u = np.linspace(0, 1, 7)[:, None]
    ribs = q.get("flutes", 0)
    lift = 0.0155 + 0.007 * ease(0.18, 0.0, u) + (0.0022 * np.cos(th * ribs) if ribs else 0) + q.get("ridge", 0.004) * np.exp(-((np.abs(th) - PI / 2) / 0.16) ** 2) * (th > 0)
    f.plate(m.fore.at(0.045 + 0.125 * u, th, lift), sheet, tint, low, trim, wrap=True, roll=0.0040, centre=m.fore.axis(0.11))
    if kind == "laced":
        for y in (0.065, 0.10, 0.135):
            path = m.fore.at(y, np.linspace(-PI, PI, 17), 0.0185)
            f.strap(path, path - m.fore.axis(y), 0.015, "#2a1c13", low, thick=0.003)
    # the elbow
    if q.get("elbow", True):
        e, a, b = m.j["LowerArm.L"], m.j["UpperArm.L"], m.j["Wrist.L"]
        u1, u2 = unit(e - a), unit(b - e)
        pole = unit(u1 - u2)
        half = {"UpperArm.L": 0.5, "LowerArm.L": 0.5}
        along = unit(u1 + u2)
        cap(f, e + pole * 0.002, pole, along, (0.072, 0.064, 0.064), 84, sheet, tint, half, trim, q.get("cop", 0.010), flutes=q.get("cop_flutes", 0))
        if q.get("fan"):
            out = unit(np.cross(along, pole))
            out = out if out[0] > 0 else -out
            fan(f, e + out * 0.055 - pole * 0.004, out, along, (0.050, 0.060), sheet, tint, half, trim, q.get("lobes", 2))
        elif q.get("spike"):
            t = np.linspace(0, 1, 4)
            f.tube(e + pole * 0.060 + pole[None] * (t * q["spike"])[:, None], np.array([1, 0.7, 0.4, 0.02]) * 0.014, sheet, tint, half, 6, along, wear=0.6)
    glove(f, m, s, q)


def glove(f, m, s, q):
    sheet, tint = mat(q.get("hand", q.get("plate", s["plate"])))
    trim = mat(s["trim"])
    v, w, ix = m.v, m.w, m.ix
    fing = [k for n, k in ix.items() if n.endswith(".L") and n.startswith(("Index", "Middle", "Ring", "Pinky", "Thumb", "Wrist"))]
    ok = m.real & (w[:, fing].sum(1) > 0.32)
    tris, tuv = mh.fan([g for g in m.body.base.body if all(ok[i] for i in g[1])])
    n = geom.smooth_normals(v, mh.fan(m.body.base.body)[0])
    a, b, t = geom.split(tris, tuv)
    t = geom.decimate(v[a], n[a], t, 620, a)
    keep, t = geom.compact(t, len(a))
    a, b = a[keep], b[keep]
    f.cloth(v[a] + n[a] * 0.0032, n[a], m.body.base.uvs[b] * 2.05 / TILE[HIDE], t, HIDE, rgb(q.get("glove", "#3b2a1e")), w[a])
    # the cuff, wide towards the elbow
    j = m.j
    flare = q.get("cuff", 0.034)
    th = np.linspace(-PI, PI, 25)
    u = np.linspace(0, 1, 6)[:, None]
    ss = 0.232 - 0.088 * u + (q.get("cuff_point", 0.0) * np.exp(-((th - PI / 2) / 0.4) ** 2)) * -u
    wrist = {"Wrist.L": 0.35, "LowerArm.L": 0.65}
    f.plate(m.fore.at(ss, th, 0.010 + flare * u ** 1.6 + 0.006 * np.exp(-((u - 0.12) / 0.12) ** 2)), sheet, tint, wrist, trim, wrap=True, sides="b", roll=0.0046, centre=m.fore.axis(0.19))
    if not q.get("plates", True):
        return
    # the back of the hand
    wr, i2, p2, m2 = j["Wrist.L"], j["Index2.L"], j["Pinky2.L"], j["Middle2.L"]
    way = unit(m2 - wr)
    side = unit((p2 - i2) - way * ((p2 - i2) @ way))
    back = np.cross(way, side)
    hand = v[ok]
    back = back if (hand.mean(0) - (j["Index4.L"] + j["Pinky4.L"]) / 2) @ back > 0 else -back
    top = lambda p: near_top(hand, p, back)
    rows = []
    for d in (0.012, 0.035, 0.058, 0.080, 0.094):
        c = wr + way * d
        wide = lerp(0.030, 0.043, ease(0, 0.08, d))
        x = np.linspace(-1, 1, 9)
        pts = c + side * (x * wide)[:, None]
        h = np.array([top(p) for p in pts])
        h = np.convolve(np.pad(h, 1, "edge"), [0.25, 0.5, 0.25], "valid")
        h = np.maximum(h, h.max() - 0.030 * np.abs(x) ** 2.2 - 0.001)
        rows.append(pts + back * (h + 0.0075 + (0.004 if d > 0.09 else 0))[:, None])
    f.plate(np.stack(rows), sheet, tint, {"Wrist.L": 1.0}, trim, roll=0.0028, centre=np.stack(rows).reshape(-1, 3).mean(0) - back * 0.06)
    # a lame on every joint of every finger
    for name in ("Index", "Middle", "Ring", "Pinky", "Thumb"):
        ks = (2, 3, 4) if name != "Thumb" else (2, 3)
        for k in ks:
            a0 = j[f"{name}{k}.L"]
            nxt = j.get(f"{name}{k + 1}.L")
            prev = j[f"{name}{k - 1}.L"] if k > 2 or name == "Thumb" else wr
            d = unit(nxt - a0) if nxt is not None else unit(a0 - prev)
            ln = np.linalg.norm(nxt - a0) if nxt is not None else 0.024
            sd = unit(side - d * (side @ d)) if name != "Thumb" else unit(np.cross(back, d))
            up = np.cross(d, sd)
            up = up if up @ back > 0 else -up
            r = 0.0098 if name != "Thumb" else 0.0118
            a = np.radians(np.linspace(-78, 78, 5))
            q3 = np.stack([a0 + d * (ln * e) + sd * (np.sin(a) * r * g)[:, None] + up * (np.cos(a) * r * g + 0.0022)[:, None] for e, g in ((-0.10, 1.16), (0.45, 1.05), (0.98, 0.98))])
            f.grid(q3, sheet, tint, {f"{name}{k}.L": 1.0}, centre=a0 - up * 0.02 + d * ln * 0.5, wear=np.repeat([0.9, 0.15, 0.5], 5))
    if q.get("knuckles"):
        for name in ("Index", "Middle", "Ring", "Pinky"):
            p = j[f"{name}2.L"] + back * 0.012
            f.tube(p + back[None] * np.array([0, 0.007, 0.015])[:, None], np.array([0.008, 0.005, 0.0005]), sheet, tint, {"Wrist.L": 1.0}, 5, way, wear=0.6)


def near_top(cloud, p, up):
    d = cloud - p
    h = d @ up
    k = np.linalg.norm(d - h[:, None] * up, axis=1) < 0.011
    return h[k].max() if k.any() else -0.012


# ---- legs

def legs(f, m, s):
    q = s["leg"]
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    thigh, shin = {"UpperLeg.L": 1.0}, {"LowerLeg.L": 1.0}
    ribs = q.get("flutes", 0)
    if q.get("cuisse", True):
        th = np.radians(np.linspace(-112, 122, 19))
        u = np.linspace(0, 1, 7)[:, None]
        lift = 0.016 + 0.004 * ease(0.85, 1.0, u) + q.get("ridge", 0.005) * np.exp(-(th / 0.16) ** 2) + (0.0024 * np.cos(th * ribs) * ease(0, 0.2, u) if ribs else 0)
        f.plate(m.thigh.at(0.165 + 0.225 * u + 0.02 * np.sin(th) ** 2 * (1 - u), th, lift), sheet, tint, thigh, trim, centre=m.thigh.axis(0.3))
        for y in (0.22, 0.33):
            path = m.thigh.at(y, np.radians(np.linspace(118, 252, 9)), 0.006)
            f.strap(path, path - m.thigh.axis(y), 0.024, "#33231a", thigh)
    knee = m.j["LowerLeg.L"]
    half = {"UpperLeg.L": 0.5, "LowerLeg.L": 0.5}
    front = m.shin.at(0.0, 0.0, 0.0)
    kn = q.get("knee", {})
    if q.get("lames", True):  # above and below the knee cup
        for y, tube, ww in ((-0.052, m.thigh, {"UpperLeg.L": 0.8, "LowerLeg.L": 0.2}), (0.052, m.shin, {"UpperLeg.L": 0.2, "LowerLeg.L": 0.8})):
            th = np.radians(np.linspace(-98, 108, 13))
            ln = np.linalg.norm(m.j["LowerLeg.L"] - m.j["UpperLeg.L"])
            mid = ln + y if tube is m.thigh else y
            u = np.linspace(-1, 1, 4)[:, None]
            f.plate(tube.at(mid + u * 0.022, th, 0.024 + 0.003 * u * np.sign(y) * -1 + q.get("ridge", 0.005) * np.exp(-(th / 0.16) ** 2)), sheet, tint, ww, None, bead=False, roll=0.004, centre=tube.axis(mid))
    cap(f, np.array([knee[0], knee[1], front[2] - 0.040]), [0.03, 0.02, 1.0], [0, 1.0, 0], (0.080, 0.074, 0.074), 82, sheet, tint, half, trim, kn.get("ridge", 0.010), flutes=kn.get("flutes", 0))
    if kn.get("fan", True):
        fan(f, np.array([knee[0] + 0.083, knee[1], front[2] - 0.050]), [1.0, 0, 0.12], [0, 1.0, 0], (0.052, 0.066), sheet, tint, half, trim, kn.get("lobes", 2))
    if kn.get("spike"):
        t = np.linspace(0, 1, 4)
        f.tube(np.array([knee[0], knee[1], front[2] + 0.030])[None] + np.array([0, 0.25, 1.0])[None] * (t * kn["spike"])[:, None], np.array([1, 0.7, 0.4, 0.02]) * 0.015, sheet, tint, half, 6, wear=0.6)
    # the shin: round the whole calf
    th = np.linspace(-PI, PI, 25)
    u = np.linspace(0, 1, 9)[:, None]
    lift = 0.013 + 0.010 * ease(0.12, 0.0, u) + 0.008 * ease(0.88, 1.0, u) + q.get("ridge", 0.006) * 1.3 * np.exp(-(th / 0.15) ** 2) + (0.0024 * np.cos(th * ribs) * ease(0.1, 0.25, u) * ease(1, 0.8, u) if ribs else 0)
    top = 0.075 + 0.035 * ease(0.6, 2.2, np.abs(th))
    f.plate(m.shin.at(top + (0.405 - top) * u, th, lift), sheet, tint, shin, trim, wrap=True, centre=m.shin.axis(0.25))
    for y in q.get("straps", []):
        path = m.shin.at(y, np.linspace(-PI, PI, 21), 0.019)
        f.strap(path, path - m.shin.axis(y), 0.020, "#33231a", shin)
        f.buckle(m.shin.at(y, np.radians(95), 0.026), [1, 0, 0], [0, 0, 1], (0.022, 0.027), trim[1], shin, 0.0022)
    if q.get("fur"):
        tufts(f, m.shin, 0.085, 0.0, q["fur"], shin, 46, 0.055)
    # the foot
    if q.get("sabaton", True):
        n, foot = 6, {"Foot.L": 1.0}
        edges = np.linspace(0.105, 0.272, n + 1)
        for k in range(n):
            a = np.radians(np.linspace(-96, 96, 11))
            u = np.linspace(0, 1, 3)[:, None]
            ss = edges[k] - 0.004 + u * (edges[k + 1] - edges[k] + 0.010) + 0.012 * np.cos(a) * (0.4 + k / n)
            p = m.foot.at(ss, a, 0.0105 - 0.0010 * k + 0.004 * u)
            p[..., 1] = np.maximum(p[..., 1], 0.012)
            f.plate(p, sheet, tint, foot, trim if k == n - 1 else None, roll=0.0034, thick=0.002, bead=k == n - 1, sides="b", centre=[0.205, 0.0, 0.15])
        a = np.radians(np.linspace(-96, 96, 11))
        toe = q.get("toe", 0.030)
        q2 = np.linspace(0, 1, 5)[:, None]
        c = m.foot.at(0.276 + 0 * a, a, 0.008)
        tip = np.array([0.207, 0.022, 0.24 + toe])
        p = c * (1 - q2[..., None] ** 1.7) + (tip + (c - tip) * [0.25, 0.3, 0.0]) * q2[..., None] ** 1.7 + np.array([0, 0, 1.0]) * (0.018 * np.sin(q2 * PI))[..., None]
        p[..., 1] = np.maximum(p[..., 1], 0.010)
        f.grid(p, sheet, tint, foot, centre=[0.205, 0.0, 0.20], wear=np.repeat([0.5, 0.1, 0.1, 0.3, 0.8], 11))
        heel(f, m, sheet, tint, trim)


def heel(f, m, sheet, tint, trim):
    b = m.boots[(m.boots[:, 0] > 0) & (m.boots[:, 1] < 0.16)]
    b = b[b[:, 2] < np.percentile(b[:, 2], 45)]
    tube = Round(b, [0, 0, 0], span=(0.02, 0.13), rows=8, slab=0.02)
    th = np.radians(np.linspace(78, 282, 15))
    u = np.linspace(0, 1, 4)[:, None]
    y = 0.012 + (0.088 + 0.030 * np.exp(-((np.degrees(th) - 180) / 40) ** 2)) * u
    f.plate(tube.at(y, th, 0.011 + 0.003 * u), sheet, tint, {"Foot.L": 1.0}, trim, roll=0.0034, thick=0.002, sides="b", centre=tube.axis(0.06))


def tufts(f, tube, s, lift, tint, w, count, long, rows=2, wild=0.35, down=None):
    """A collar of fur round a tube."""
    rng = np.random.default_rng(5)
    for r in range(rows):
        th = np.linspace(-PI, PI, count, endpoint=False) + rng.random(count) * 0.1 + r * PI / count
        at = tube.at(s + r * long * 0.35, th, 0.022 + lift + 0.006 * (rows - r))
        out = unit(at - tube.axis(np.full(count, s + r * long * 0.35)))
        way = tube.ax if down is None else np.asarray(down, float)
        d = way + out * 0.35 + (rng.random((count, 3)) - 0.5) * wild
        f.leaves(at, d, out, 0.036, long * (0.8 + 0.5 * rng.random(count)), FUR, tint, w, curl=-0.35, ridge=0.35, point=0.9, shade=0.8 + 0.35 * rng.random(count))


# ---- heads

class Helm:
    """A shell round the head: keys (y, z of the middle, half width, depth before, depth behind, squareness)."""

    def __init__(self, keys):
        k = np.array(keys, float)
        run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(k[:, 0]), np.diff(k[:, 2]) * 1.0))])
        self.s = run / run[-1]
        self.f = PchipInterpolator(self.s, k)
        self.ridge = lambda s, th: 0.0

    def of(self, y):
        q = np.linspace(0, 1, 200)
        return np.interp(y, self.f(q)[:, 0], q)

    def at(self, s, th, lift=0.0):
        s, th = np.broadcast_arrays(np.asarray(s, float), np.asarray(th, float))
        y, z, rx, rf, rb, sq = np.moveaxis(self.f(np.clip(s, 0, 1)), -1, 0)
        a, b = np.sin(th), np.cos(th)
        e = 2 / sq
        k = lambda v: np.sign(v) * np.abs(v) ** e
        grow = lift + self.ridge(s, th)
        rz = np.where(b > 0, rf, rb)
        x, d = rx * k(a), rz * k(b)
        ln = np.maximum(np.hypot(x, d), 1e-6)
        # the crown pushes up instead of out
        up = ease(0.70, 1.0, s)
        p = np.stack([x * (1 + grow * (1 - up) / np.maximum(ln, 0.03)), y + grow * up, z + d * (1 + grow * (1 - up) / np.maximum(ln, 0.03))], -1)
        return p


HEAD = {"Head": 1.0}
C = [0, 1.76, 0.055]


def dark(f, h, lo, hi, a=80, lift=-0.010, tint="#060505"):
    """Behind a slit: nothing to be seen."""
    th = np.radians(np.linspace(-a, a, 13))
    f.grid(h.at(np.linspace(lo, hi, 4)[:, None], th, lift), HIDE, tint, HEAD, centre=C)


def aventail(f, m, spec, top=1.70, low=1.50, front=True, wide=0.0):
    """Mail (or cloth) from the rim of the helm over neck and shoulders."""
    sheet, tint = mat(spec)
    th = np.linspace(-PI, PI, 37) if front else np.linspace(np.radians(48), np.radians(312), 31)
    u = np.linspace(0, 1, 8)[:, None]
    y = top + (low + 0.02 * np.abs(np.sin(th)) - top) * u
    a, b = np.sin(th), np.cos(th)
    out = ease(1.63, 1.50, y)
    rx = 0.098 + (0.100 + wide) * out
    rz = np.where(b > 0, 0.112 + 0.060 * out, 0.098 + 0.060 * out)
    fold = 0.004 * np.sin(th * 13) * out
    p = np.stack([(rx + fold) * a, y, 0.048 - 0.030 * out + (rz + fold) * b], -1)

    def w(q):
        t = ease(1.67, 1.56, q[:, 1])[:, None]
        return near_one(m, "Head", len(q)) * (1 - t) + (0.35 * near_one(m, "Neck", len(q)) + 0.65 * near_one(m, "Chest", len(q))) * t
    f.plate(p, sheet, tint, w, None, wrap=front, sides="b", bead=False, centre=[0, 1.6, 0.03])


def plume(f, root, way, long, tint, droop=0.9, count=26, wide=0.05, spread=0.4, seed=1, back=(0, 0, -1.0)):
    """Feathers or horsehair from a holder, falling backwards."""
    rng = np.random.default_rng(seed)
    root, way, back = np.asarray(root, float), unit(way), np.asarray(back, float)
    t = np.linspace(0, 1, 7)
    for k in range(count):
        jitter = (rng.random(3) - 0.5) * spread
        ln = long * (0.72 + 0.4 * rng.random())
        d = unit(way + jitter * [0.5, 0.4, 0.9])
        path = root + d * (ln * t * (1 - 0.35 * t))[:, None] + (back * 0.62 + np.array([0, -0.75, 0]) * droop) * (ln * t ** 2.1)[:, None]
        out = unit(np.cross(np.gradient(path, axis=0), [rng.random() * 0.4 + 0.8, 0, (rng.random() - 0.5)]))
        ww = wide * np.array([0.25, 0.6, 0.9, 1.0, 0.95, 0.7, 0.1]) * (0.7 + 0.5 * rng.random())
        side = unit(np.cross(np.gradient(path, axis=0), out))
        p = np.stack([path - side * ww[:, None] / 2, path + out * ww[:, None] * 0.12, path + side * ww[:, None] / 2], 1)
        uv = np.stack(np.meshgrid([0, 0.5, 1.0], t), -1)
        tone = 0.75 + 0.45 * rng.random()
        f.grid(p, FEATHER, np.clip(rgb(tint) * tone, 0, 1), HEAD, centre=path[:, None] - out[:, None] * 0.05, uv=uv)


def comb(f, h, spec, high, a0=0.45, a1=1.0, thick=0.006, teeth=0, span=(0.0, PI)):
    """A crest of plate from the brow over the crown to the nape."""
    sheet, tint = mat(spec)
    n = 13
    up = np.concatenate([h.at(np.linspace(a0, 0.995, n), 0.0), h.at(np.linspace(0.985, a0, n), PI)])
    t = np.linspace(0, 1, len(up))
    way = unit(np.gradient(up, axis=0))
    out = unit(np.cross(way, [1.0, 0, 0]))
    out = out if (out * (up - C)).sum() > 0 else -out
    hh = high * np.sin(np.clip(t * 1.06, 0, 1) * PI) ** 0.6
    if teeth:
        hh = hh * (0.72 + 0.28 * np.abs(np.cos(t * PI * teeth)))
    top = up + out * hh[:, None]
    for k in (-1, 1):
        x = np.array([1.0, 0, 0]) * thick * k
        f.grid(np.stack([up - out * 0.004 + x * 1.3, up + out * (hh * 0.55)[:, None] + x * 0.7, top]), sheet, tint, HEAD, centre=np.array(C) - x * 400, flip=None, wear=np.repeat([0.1, 0.2, 1.0], len(up)))


def horn(f, root, path_fn, r, sheet, tint, w=HEAD, sides=8, rings=9):
    t = np.linspace(0, 1, rings)
    path = np.array([root + path_fn(q) for q in t])
    f.tube(path, r * (1 - t) ** 0.8 + 0.0012, sheet, tint, w, sides, (0.1, 0.2, 1.0), wear=np.repeat(np.linspace(0.1, 0.9, rings), sides + 1))


def helm(f, m, s):
    HELMS[s["helm"]["kind"]](f, m, s, s["helm"])


def barbute(f, m, s, q):
    """Wayfarer: a deep open helm, its face a T between two long cheeks, with a brow band and a low comb."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.600, 0.050, 0.108, 0.140, 0.130, 2.1), (1.640, 0.052, 0.104, 0.142, 0.122, 2.1), (1.70, 0.055, 0.105, 0.143, 0.128, 2.1), (1.775, 0.055, 0.109, 0.136, 0.132, 2.1), (1.83, 0.052, 0.103, 0.124, 0.124, 2.1),
              (1.875, 0.050, 0.081, 0.096, 0.098, 2.0), (1.905, 0.047, 0.046, 0.055, 0.058, 2.0), (1.915, 0.046, 0.0, 0.0, 0.0, 2.0)])
    h.ridge = lambda a, th: 0.008 * np.exp(-(th / 0.10) ** 2) * ease(0.5, 0.75, a)
    brow = h.of(1.782)
    th = np.linspace(-PI, PI, 41)
    # the skull, down to the brow in front and to the nape behind
    low = np.where(np.abs(th) < np.radians(74), brow - 0.015 * np.cos(th * 2), h.of(1.612) + 0.02 * ease(2.2, PI, np.abs(th)))
    low = np.interp(np.abs(th), np.radians([0, 55, 66, 78, 180]), [brow + 0.012, brow - 0.004, h.of(1.755), h.of(1.655), h.of(1.640)])
    u = np.linspace(0, 1, 13)[:, None]
    f.plate(h.at(low + (1 - low) * u, th, 0.004), sheet, tint, HEAD, trim, wrap=True, sides="t", centre=C)
    # the cheeks
    k0 = len(f.parts)
    v = np.linspace(0, 1, 9)[:, None]
    lo, hi = h.of(1.618), h.of(1.788)
    ss = lo + (hi - lo) * v
    inner = np.interp(v, [0, 0.12, 0.45, 0.60, 0.72, 1.0], np.radians([8, 9, 13, 24, 50, 62]))
    a = np.linspace(0, 1, 9)
    f.plate(h.at(ss - 0.02 * (a - 0.3) * (1 - v), inner + (np.radians(104) - inner) * a, 0.0075), sheet, tint, HEAD, trim, centre=C)
    f.rivets(h.at(np.linspace(lo + 0.06, hi - 0.03, 4), np.radians(92), 0.012), h.at(np.linspace(lo + 0.06, hi - 0.03, 4), np.radians(92), 0.1) - h.at(np.linspace(lo + 0.06, hi - 0.03, 4), np.radians(92), 0), 0.0055, trim[1], HEAD)
    mirror(f, k0)
    # nose guard
    y = np.linspace(1.800, 1.692, 6)
    wide = np.array([0.020, 0.015, 0.011, 0.011, 0.014, 0.004])
    x = np.array([-1, -0.5, 0, 0.5, 1.0])
    p = np.stack([np.stack([x * w_, np.full(5, yy), h.at(h.of(yy), 0.0, 0.012)[2] + 0.007 * (1 - np.abs(x)) + np.interp(yy, [1.692, 1.74, 1.8], [0.010, 0.006, 0.0])], 1) for yy, w_ in zip(y, wide)])
    f.plate(p, trim[0], trim[1], HEAD, None, roll=0.002, bead=False, centre=C)
    # the brow band
    b = np.stack([h.at(brow + d, th[6:-6] * 0.72, 0.012 + e) for d, e in ((-0.022, -0.006), (-0.018, 0.0), (0.030, 0.0), (0.034, -0.006))])
    f.grid(b, trim[0], trim[1], HEAD, centre=C, wear=np.repeat([0.3, 0.8, 0.8, 0.3], b.shape[1]))
    comb(f, h, q.get("comb", s["plate"]), 0.020, 0.62)
    aventail(f, m, q["neck"], 1.70, 1.515)


def armet(f, m, s, q):
    """Royal guard: a close helm with a keeled visor, one long sight, a crown round the brow, wings and a plume."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.585, 0.045, 0.092, 0.112, 0.104, 2.0), (1.625, 0.050, 0.094, 0.135, 0.108, 2.0), (1.68, 0.055, 0.103, 0.150, 0.122, 2.0), (1.76, 0.055, 0.108, 0.143, 0.132, 2.0), (1.83, 0.052, 0.102, 0.124, 0.124, 2.0),
              (1.875, 0.050, 0.080, 0.096, 0.098, 2.0), (1.907, 0.047, 0.045, 0.055, 0.058, 2.0), (1.918, 0.046, 0.0, 0.0, 0.0, 2.0)])
    sight = h.of(1.762)
    th = np.linspace(-PI, PI, 41)
    front = np.radians(76)
    low = np.interp(np.abs(th), [0, front * 0.9, front * 1.1, PI], [h.of(1.768), h.of(1.766), 0.0, 0.0])
    u = np.linspace(0, 1, 14)[:, None]
    f.plate(h.at(low + (1 - low) * u, th, 0.0), sheet, tint, HEAD, None, wrap=True, sides="t", bead=False, centre=C)
    a = np.linspace(-1, 1, 19) * front
    keel = lambda ss, t: 0.034 * np.exp(-(t / 0.24) ** 2) * ease(h.of(1.60), h.of(1.70), ss)
    v = np.linspace(0, 1, 9)[:, None]
    lo, hi = h.of(1.622), h.of(1.750)
    ss = lo + (hi - lo + 0.010 * np.cos(a)) * v
    f.plate(h.at(ss, a, 0.008 + keel(ss, a)), sheet, tint, HEAD, trim, centre=C)
    ss = 0.0 + (lo + 0.02) * np.linspace(0, 1, 4)[:, None]
    f.plate(h.at(ss, a, 0.003 + keel(ss, a) * 0.8), sheet, tint, HEAD, None, bead=False, sides="b", centre=C)
    dark(f, h, h.of(1.735), h.of(1.785), 74, -0.004)
    # breaths: raised slits
    for sg in (-1, 1):
        for k in range(5):
            t = np.radians(24 + 8 * k) * sg
            yy = np.linspace(1.665, 1.712, 4)
            path = h.at(h.of(yy), t, 0.0085 + keel(h.of(yy), t))
            f.strap(path, path - np.array(C), 0.0042, "#070606", HEAD, sheet=HIDE, thick=0.0012)
        disc(f, h.at(h.of(1.758), np.radians(82) * sg, 0.010), [sg, 0, 0], 0.019, trim, HEAD, 0.007)
    crown(f, h, h.of(1.800), trim, 9, 0.034)
    if q.get("wings"):
        k0 = len(f.parts)
        wing(f, h.at(h.of(1.775), np.radians(100), 0.002), trim if q["wings"] == "trim" else mat(q["wings"]), 0.17)
        mirror(f, k0)
    if q.get("plume"):
        disc(f, h.at(0.93, PI, 0.004), [0, 1.0, -0.5], 0.015, trim, HEAD, 0.02)
        plume(f, h.at(0.93, PI, 0.012), [0, 1.0, -0.35], 0.34, q["plume"], count=20)
    aventail(f, m, q["neck"], 1.63, 1.52)


def crown(f, h, s, trim, points, high, lift=0.007, tall=()):
    """A band round the brow with points that stand up."""
    th = np.linspace(-PI, PI, points * 4 + 1)
    zig = np.abs(((np.arange(len(th)) / 4 + 0.5) % 1) - 0.5) * 2
    zig = 1 - np.interp(zig, [0, 1], [0, 1])
    front = 0.62 + 0.38 * np.cos(th)
    base = h.at(s, th, lift)
    top = h.at(s + 0.05, th, lift + 0.004)
    peak = top + (np.array([0, 1.0, 0]) + 0.18 * unit((top - C) * [1, 0, 1])) * (zig ** 1.5 * high * (0.55 + 0.45 * front))[:, None]
    f.grid(np.stack([base - (top - base) * 0.2, base, top, peak]), trim[0], trim[1], HEAD, centre=C, wrap=True, wear=np.repeat([0.4, 0.5, 0.4, 1.0], len(th)))


def wing(f, root, stuff, long, feathers=6):
    """A small wing of plate standing back from the temple."""
    f.rivets(root[None] + [0.004, 0, 0], np.array([[1.0, 0, 0]]), 0.024, stuff[1], HEAD)
    for k in range(feathers):
        q = k / (feathers - 1)
        ang = np.radians(lerp(78, 12, q))
        ln = long * lerp(1.0, 0.55, q)
        t = np.linspace(0, 1, 6)
        d = np.array([0.03 + 0.05 * q, np.sin(ang), -np.cos(ang)])
        path = root + np.array([0.0015 * (feathers - k), -0.010 * k, -0.004 * k]) + unit(d) * (ln * t)[:, None] + np.array([0.0, 0.05, -0.02]) * (t ** 2)[:, None] * ln
        way = unit(np.gradient(path, axis=0))
        side = unit(np.cross([1.0, 0, 0], way))
        ww = 0.030 * np.array([0.7, 0.95, 1.0, 0.95, 0.7, 0.08])
        p = np.stack([path - side * ww[:, None] / 2, path + np.array([0.006, 0, 0]), path + side * ww[:, None] / 2], 1)
        f.grid(p, stuff[0], stuff[1], HEAD, centre=path[:, None] - np.array([0.05, 0, 0]), wear=np.tile([0.9, 0.3, 0.9], 6))


def ashen(f, m, s, q):
    """Ash Warden: a tall black helm, its face a grille of tongues, embers behind them, a burnt crown on top."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.575, 0.045, 0.098, 0.118, 0.108, 2.2), (1.62, 0.052, 0.100, 0.145, 0.112, 2.2), (1.69, 0.055, 0.106, 0.150, 0.124, 2.2), (1.78, 0.055, 0.108, 0.138, 0.130, 2.2), (1.85, 0.050, 0.098, 0.116, 0.118, 2.1),
              (1.905, 0.045, 0.070, 0.082, 0.086, 2.0), (1.945, 0.040, 0.032, 0.038, 0.042, 2.0), (1.957, 0.038, 0.0, 0.0, 0.0, 2.0)])
    h.ridge = lambda a, th: 0.012 * np.exp(-(th / 0.12) ** 2) * ease(0.0, 0.2, a) + 0.008 * np.exp(-((np.abs(th) - PI) / 0.12) ** 2)
    th = np.linspace(-PI, PI, 41)
    low = np.interp(np.abs(th), np.radians([0, 14, 40, 62, 74, 180]), [h.of(1.735), h.of(1.775), h.of(1.788), h.of(1.760), 0.0, 0.0])
    u = np.linspace(0, 1, 14)[:, None]
    f.plate(h.at(low + (1 - low) * u, th, 0.003), sheet, tint, HEAD, trim, wrap=True, sides="t", centre=C)
    # the grille: seven tongues of iron
    for k, d in enumerate(np.linspace(-54, 54, 7)):
        t = np.linspace(0, 1, 6)
        yy = lerp(1.592 - 0.010 * np.cos(np.radians(d * 1.6)), 1.752 - 0.02 * (abs(d) > 40) - 0.02 * (k == 3), t)
        half = np.radians(np.array([4.0, 6.6, 7.4, 7.0, 5.0, 0.8]))
        x = np.array([-1.0, 0.0, 1.0])
        p = h.at(h.of(yy)[:, None], np.radians(d) + half[:, None] * x, 0.008 + 0.007 * (1 - np.abs(x)))
        f.grid(p, sheet, tint, HEAD, centre=C, wear=np.tile([0.7, 0.5, 0.7], 6))
    a = np.radians(np.linspace(-72, 72, 13))
    f.grid(h.at(np.linspace(0, h.of(1.80), 6)[:, None], a, -0.012), EMBER, q.get("glow", "#ff7a2a"), HEAD, centre=C)
    # the crown: broken and burnt
    rng = np.random.default_rng(4)
    for k in range(9):
        t0 = 2 * PI * k / 9 + 0.35
        hh = (0.055 + 0.055 * rng.random()) * (1.25 if np.cos(t0) > 0.3 else 0.85)
        root = h.at(h.of(1.835), t0, 0.002)
        out = unit((root - C) * [1, 0, 1])
        side = np.cross([0, 1.0, 0], out)
        t = np.linspace(0, 1, 5)
        lean = out * 0.30 + side * (rng.random() - 0.5) * 0.5
        path = root + (np.array([0, 1.0, 0])[None] * t[:, None] + lean[None] * (t ** 1.6)[:, None]) * hh
        ww = np.array([0.026, 0.022, 0.015, 0.008, 0.001])
        for g in (-1, 1):
            p = np.stack([path - side * ww[:, None], path + out * (0.006 * g * (1 - t))[:, None], path + side * ww[:, None]], 1)
            f.grid(p, sheet, tint, HEAD, centre=path[:, None] - out * 0.05 * g, wear=np.tile(np.linspace(0.2, 1.0, 5)[:, None], (1, 3)).ravel())
    b = np.stack([h.at(h.of(1.822) + d, th, 0.007 + e) for d, e in ((-0.03, -0.006), (-0.026, 0.0), (0.026, 0.0), (0.03, -0.006))])
    f.grid(b, trim[0], trim[1], HEAD, centre=C, wrap=True, wear=np.repeat([0.3, 0.8, 0.8, 0.3], 41))
    aventail(f, m, q["neck"], 1.62, 1.50)


def raven(f, m, s, q):
    """Raven order: a leather cowl under a beaked mask of dark steel, feathers from the brow back."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    cowl, ctint = mat(q["cowl"])
    h = Helm([(1.560, 0.035, 0.112, 0.118, 0.120, 2.0), (1.61, 0.045, 0.104, 0.124, 0.116, 2.0), (1.68, 0.053, 0.105, 0.128, 0.128, 2.0), (1.76, 0.052, 0.111, 0.126, 0.138, 2.0), (1.83, 0.046, 0.106, 0.122, 0.134, 2.0),
              (1.88, 0.040, 0.084, 0.102, 0.110, 2.0), (1.915, 0.030, 0.046, 0.062, 0.066, 2.0), (1.925, 0.026, 0.0, 0.0, 0.0, 2.0)])
    th = np.linspace(-PI, PI, 41)
    low = np.interp(np.abs(th), np.radians([0, 40, 62, 74, 180]), [h.of(1.815), h.of(1.80), h.of(1.70), 0.0, 0.0])
    u = np.linspace(0, 1, 13)[:, None]
    f.plate(h.at(low + (1 - low) * u, th, 0.012 + 0.003 * np.sin(th * 7) * (1 - u)), cowl, ctint, HEAD, None, wrap=True, sides="t", centre=C, roll=0.006)
    # the mask with its beak
    a = np.linspace(-1, 1, 21) * np.radians(80)
    lo, hi = h.of(1.605), h.of(1.832)
    v = np.linspace(0, 1, 13)[:, None]
    ss = lo + (hi - lo) * v

    def beak(ss, t):
        y = h.f(np.clip(ss, 0, 1))[..., 0]
        return 0.105 * np.exp(-(np.abs(t) / 0.20) ** 1.35) * ease(1.622, 1.685, y) * ease(1.775, 1.715, y) + 0.030 * np.exp(-(t / 0.16) ** 2) * ease(1.700, 1.76, y) * ease(1.84, 1.78, y)
    p = h.at(ss, a, 0.006 + beak(ss, a))
    p[..., 1] -= 0.40 * beak(ss, a) * ease(1.78, 1.70, p[..., 1])  # it bends down
    f.plate(p, sheet, tint, HEAD, trim, centre=C)
    for sg in (-1, 1):  # eyes: glass in a ring
        t = np.radians(35) * sg
        o = h.at(h.of(1.757), t, 0.013 + 0.004)
        out = unit((o - C) * [1, 0.0, 1])
        disc(f, o - out * 0.002, out, 0.021, trim, HEAD, 0.006)
        x = unit(np.cross([0, 1.0, 0], out))
        b = np.linspace(0, 2 * PI, 11)
        q2 = np.stack([o + out * (0.004 + 0.004 * np.sqrt(1 - r * r)) + (x * np.cos(b)[:, None] + np.array([0, 1.0, 0]) * np.sin(b)[:, None]) * 0.0145 * r for r in (1.0, 0.6, 0.0)])
        f.grid(q2, EMBER if q.get("eyes") else HIDE, q.get("eyes", "#050506"), HEAD, centre=o - out * 0.05, wrap=True)
        # feathers sweeping back from the temple
        rng = np.random.default_rng(8)
        for k in range(9):
            e = k / 8
            root = h.at(h.of(lerp(1.745, 1.862, e)), np.radians(lerp(66, 22, e)) * sg, 0.016)
            d = unit(np.array([sg * lerp(0.55, 0.25, e), lerp(0.18, 0.75, e), -1.0]))
            f.leaves([root, root + [0, 0.008, -0.012]], [d, d + (rng.random(3) - 0.5) * 0.3], unit((root - C)), 0.034, lerp(0.115, 0.17, e), FEATHER, q["feathers"], HEAD, curl=0.18, ridge=0.12, point=0.85, shade=[0.8, 1.2], rows=5)
    f.rivets(h.at(np.linspace(lo + 0.03, hi - 0.02, 6)[:, None], np.radians([-77, 77]), 0.012), h.at(np.linspace(lo + 0.03, hi - 0.02, 6)[:, None], np.radians([-77, 77]), 0.1) - h.at(np.linspace(lo + 0.03, hi - 0.02, 6)[:, None], np.radians([-77, 77]), 0.0), 0.0045, trim[1], HEAD)
    aventail(f, m, q["neck"], 1.63, 1.50, wide=0.02)


def greathelm(f, m, s, q):
    """Hoar knight: a barrel helm with a flat crown, a silver cross for a face, a circlet of fur and two short tines."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.555, 0.045, 0.112, 0.132, 0.118, 2.3), (1.60, 0.050, 0.110, 0.146, 0.120, 2.3), (1.69, 0.055, 0.111, 0.152, 0.128, 2.3), (1.79, 0.055, 0.112, 0.146, 0.130, 2.3), (1.868, 0.053, 0.106, 0.130, 0.122, 2.3),
              (1.893, 0.052, 0.090, 0.110, 0.104, 2.2), (1.904, 0.052, 0.050, 0.060, 0.058, 2.1), (1.907, 0.052, 0.0, 0.0, 0.0, 2.0)])
    h.ridge = lambda a, th: 0.012 * np.exp(-(th / 0.13) ** 2) * ease(1.0, 0.8, a)
    th = np.linspace(-PI, PI, 41)
    # upper and lower half, with the sight between
    sight = np.interp(np.abs(th), np.radians([0, 7, 9, 66, 74, 180]), [0.0, 0.0, 0.0085, 0.0075, 0.0, 0.0])
    mid = np.full(41, 1.765)
    lo = h.of(mid + sight)
    u = np.linspace(0, 1, 11)[:, None]
    f.plate(h.at(lo + (1 - lo) * u, th, 0.004), sheet, tint, HEAD, None, wrap=True, sides="t", bead=False, centre=C)
    hi = h.of(mid - sight)
    dip = 0.030 * np.exp(-(th / 0.45) ** 2)
    u = np.linspace(0, 1, 9)[:, None]
    base = h.of(1.585 - dip + 0.012 * np.abs(np.sin(th)))
    f.plate(h.at(base + (hi - base) * u, th, 0.0), sheet, tint, HEAD, trim, wrap=True, sides="t", centre=C)
    dark(f, h, h.of(1.742), h.of(1.79), 78, -0.006)
    # the cross: a band along the sight and one down the face, flaring at the ends
    for part in ("bar", "post"):
        t = np.linspace(-1, 1, 21)
        rows = []
        if part == "bar":
            for e, d in ((-1, -0.004), (-0.85, 0.0), (-0.36, 0.0)):
                rows.append(h.at(h.of(1.765 + e * (0.021 + 0.012 * np.abs(t) ** 6)), np.radians(72) * t, 0.010 + d))
            f.grid(np.stack(rows), trim[0], trim[1], HEAD, centre=C, wear=np.repeat([0.4, 0.8, 0.7], 21))
            rows = [h.at(h.of(1.765 + e * (0.021 + 0.012 * np.abs(t) ** 6)), np.radians(72) * t, 0.010 + d) for e, d in ((0.36, 0.0), (0.85, 0.0), (1, -0.004))]
            f.grid(np.stack(rows), trim[0], trim[1], HEAD, centre=C, wear=np.repeat([0.7, 0.8, 0.4], 21))
        else:
            yy = np.linspace(1.580, 1.872, 15)
            half = 0.013 + 0.010 * np.abs(np.linspace(-1, 1, 15)) ** 5
            for e, d in ((-1, -0.004), (-0.85, 0.0), (0, 0.002), (0.85, 0.0), (1, -0.004)):
                q0 = h.at(h.of(yy), 0.0, 0.0125 + d)
                q0[:, 0] += e * half
                q0[:, 2] -= np.abs(e) * 0.006
                rows.append(q0)
            f.grid(np.stack(rows), trim[0], trim[1], HEAD, centre=C, wear=np.repeat([0.4, 0.8, 0.6, 0.8, 0.4], 15))
    for sg in (-1, 1):
        for i in range(4):
            for j in range(3):
                o = h.at(h.of(1.625 + 0.024 * i), np.radians(24 + 11 * j) * sg, 0.0022)
                f.rivets(o, o - np.array(C) * [0, 1, 1], 0.0042, "#08090a", HEAD, HIDE)
        if q.get("tines"):
            root = h.at(h.of(1.84), np.radians(82) * sg, 0.0)
            horn(f, root, lambda t: np.array([sg * (0.085 * np.sin(t * 1.5)), 0.17 * t ** 1.3, -0.045 * np.sin(t * 2.2)]), 0.015, HIDE, q["tines"])
            branch = root + np.array([sg * 0.062, 0.075, -0.036])
            horn(f, branch, lambda t: np.array([sg * 0.030 * t, 0.060 * t, 0.045 * t]), 0.008, HIDE, q["tines"], rings=5)
            horn(f, root + np.array([sg * 0.036, 0.022, -0.018]), lambda t: np.array([sg * 0.02 * t, 0.036 * t, 0.055 * t]), 0.007, HIDE, q["tines"], rings=5)
    rng = np.random.default_rng(3)
    for r in range(2):
        n = 40
        t = np.linspace(-PI, PI, n, endpoint=False) + r * PI / n
        at = h.at(h.of(1.858 - 0.006 * r), t, 0.008 + 0.004 * r)
        out = unit((at - C) * [1, 0, 1])
        f.leaves(at, np.array([0, -1.0, 0]) + out * 0.6 + (rng.random((n, 3)) - 0.5) * 0.5, out + [0, 0.4, 0], 0.032, 0.036 + 0.014 * rng.random(n), FUR, q["fur"], HEAD, curl=-0.3, ridge=0.4, point=0.9, shade=0.8 + 0.3 * rng.random(n), rows=3)
    aventail(f, m, q["neck"], 1.60, 1.50, wide=0.01)


def finned(f, m, s, q):
    """Keel reaver: a pointed helm with a sail of a fin, two smaller ones at the ears, horns, mail to the eyes."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.700, 0.055, 0.108, 0.140, 0.130, 2.0), (1.755, 0.055, 0.110, 0.138, 0.133, 2.0), (1.80, 0.054, 0.107, 0.130, 0.129, 2.0), (1.85, 0.050, 0.090, 0.106, 0.110, 2.0),
              (1.895, 0.045, 0.062, 0.072, 0.078, 2.0), (1.945, 0.036, 0.030, 0.034, 0.040, 2.0), (1.985, 0.026, 0.0, 0.0, 0.0, 2.0)])
    ribs = 8
    h.ridge = lambda a, th: 0.004 * np.cos(th * ribs) * ease(1.0, 0.8, a)
    th = np.linspace(-PI, PI, 49)
    low = np.interp(np.abs(th), np.radians([0, 20, 44, 66, 180]), [h.of(1.772), h.of(1.792), h.of(1.786), h.of(1.745), 0.0])
    u = np.linspace(0, 1, 12)[:, None]
    f.plate(h.at(low + (1 - low) * u, th, 0.002), sheet, tint, HEAD, trim, wrap=True, sides="t", centre=C, roll=0.006)
    b = np.stack([h.at(h.of(1.803) + d, th, 0.008 + e) for d, e in ((-0.05, -0.006), (-0.045, 0.0), (0.045, 0.0), (0.05, -0.006))])
    f.grid(b, trim[0], trim[1], HEAD, centre=C, wrap=True, wear=np.repeat([0.3, 0.8, 0.8, 0.3], 49))
    # goggles of bronze round the eyes, and a nose
    for sg in (-1, 1):
        a = np.linspace(0, 2 * PI, 17)
        o = h.at(h.of(1.755), np.radians(25) * sg, 0.016)
        out = unit((o - C) * [1, 0, 1])
        x = np.cross([0, 1.0, 0], out)
        path = o + (x * np.cos(a)[:, None] * 0.034 + np.array([0, 1.0, 0]) * np.sin(a)[:, None] * 0.024) - out * (0.010 * np.cos(a) ** 2)[:, None]
        f.tube(path, 0.0062, trim[0], trim[1], HEAD, 6, out, wear=0.6)
    y = np.linspace(1.80, 1.680, 6)
    x = np.array([-1, -0.5, 0, 0.5, 1.0])
    p = np.stack([np.stack([x * w_, np.full(5, yy), np.interp(yy, [1.68, 1.80], [0.224, 0.200]) + 0.008 * (1 - np.abs(x))], 1) for yy, w_ in zip(y, (0.016, 0.012, 0.010, 0.012, 0.016, 0.003))])
    f.plate(p, trim[0], trim[1], HEAD, None, roll=0.002, bead=False, centre=C)
    # fins: skin between rays
    sail, stint = mat(q["fin"])
    back = np.linspace(0, 1, 13)
    root = np.concatenate([h.at(np.linspace(h.of(1.83), 0.98, 6), 0.0, 0.0), h.at(np.linspace(0.97, h.of(1.76), 7), PI, 0.0)])
    tall = 0.115 * np.sin(np.clip(0.12 + back * 0.93, 0, 1) * PI) ** 0.75
    way = np.array([0, 0.82, -0.57]) + np.outer(back, [0, -0.35, -0.55])
    tip = root + unit(way) * (tall * np.where(np.arange(13) % 2 == 0, 1.0, 0.80))[:, None]
    for k in (-1, 1):
        x0 = np.array([0.0045 * k, 0, 0])
        f.grid(np.stack([root + x0, (root + tip) / 2 + x0 * 0.6, tip]), sail, stint, HEAD, centre=(root + tip)[None] / 2 - np.array([k * 0.2, 0, 0]), wear=np.repeat([0, 0.1, 0.9], 13))
    for i in range(0, 13, 2):
        f.tube(np.stack([root[i], tip[i] + unit(tip[i] - root[i]) * 0.008]), [0.0050, 0.0018], trim[0], trim[1], HEAD, 5, (1, 0, 0.1), wear=0.5)
    k0 = len(f.parts)
    o = h.at(h.of(1.765), np.radians(96), 0.004)
    rays = [unit(np.array([0.62, np.sin(a), -np.cos(a)])) for a in np.radians([72, 48, 24, 0, -24])]
    ln = [0.085, 0.112, 0.118, 0.100, 0.075]
    pts = []
    for i, (d, l_) in enumerate(zip(rays, ln)):
        pts.append(o + d * l_)
        if i < 4:
            pts.append(o + unit(d + rays[i + 1]) * l_ * 0.78)
        f.tube(np.stack([o, o + d * (l_ + 0.008)]), [0.0055, 0.0016], trim[0], trim[1], HEAD, 5, (0.3, 0.9, 0.2), wear=0.5)
    pts = np.array(pts)
    for g in (-1, 1):
        off = np.array([0.4, 0, 0.9]) * 0.0016 * g
        f.grid(np.stack([np.repeat(o[None], 9, 0) + off, (pts + o) / 2 + off, pts]), sail, stint, HEAD, centre=(pts + o)[None] / 2 - np.array([0.4, 0, 0.9]) * 0.2 * g, wear=np.repeat([0, 0.1, 0.9], 9))
    disc(f, o + [0.004, 0, 0], [1.0, 0, 0.1], 0.021, trim, HEAD, 0.010)
    if q.get("horns"):
        horn(f, h.at(h.of(1.825), np.radians(62), 0.0), lambda t: np.array([0.115 * np.sin(t * 1.9), 0.145 * t ** 1.7 - 0.012 * np.sin(t * PI), 0.075 * t]), 0.021, HIDE, q["horns"], rings=11)
    mirror(f, k0)
    aventail(f, m, q["neck"], 1.735, 1.50, wide=0.015)


def saint(f, m, s, q):
    """Golden saint: a calm mask, hair of engraved gold, and behind the head a ring of rays."""
    sheet, tint = mat(q.get("plate", s["plate"]))
    trim = mat(s["trim"])
    h = Helm([(1.575, 0.045, 0.092, 0.108, 0.104, 2.0), (1.622, 0.053, 0.088, 0.128, 0.108, 2.0), (1.68, 0.055, 0.098, 0.142, 0.122, 2.0), (1.76, 0.055, 0.106, 0.138, 0.132, 2.0), (1.83, 0.052, 0.102, 0.126, 0.126, 2.0),
              (1.878, 0.050, 0.080, 0.098, 0.100, 2.0), (1.908, 0.047, 0.045, 0.056, 0.058, 2.0), (1.918, 0.046, 0.0, 0.0, 0.0, 2.0)])
    th = np.linspace(-PI, PI, 45)
    low = np.interp(np.abs(th), np.radians([0, 30, 58, 72, 82, 180]), [h.of(1.838), h.of(1.826), h.of(1.775), h.of(1.66), 0.0, 0.0])
    u = np.linspace(0, 1, 13)[:, None]
    wave = 0.0034 * np.sin(th * 16 + 5 * u) * (1 - u ** 3)  # the hair
    f.plate(h.at(low + (1 - low) * u, th, 0.010 + wave), sheet, tint, HEAD, trim, wrap=True, sides="t", centre=C)
    # the face: brow, nose, cheeks, lips, all quiet
    a = np.linspace(-1, 1, 31) * np.radians(76)
    yy = np.linspace(1.606, 1.850, 27)[:, None]
    g = lambda y0, dy, t0, dt: np.exp(-((yy - y0) / dy) ** 2 - ((np.abs(a) - t0) / dt) ** 2)
    face = 0.030 * np.exp(-(np.abs(a) / 0.115) ** 1.8) * ease(1.700, 1.713, yy) * ease(1.800, 1.725, yy) + 0.008 * g(1.795, 0.012, 0.34, 0.26) + 0.006 * g(1.712, 0.022, 0.55, 0.22) \
        - 0.012 * g(1.766, 0.012, 0.34, 0.15) + 0.0055 * g(1.768, 0.0050, 0.34, 0.14) + 0.009 * g(1.677, 0.0050, 0, 0.17) + 0.010 * g(1.664, 0.006, 0, 0.14) - 0.003 * g(1.6705, 0.0025, 0, 0.18) + 0.010 * g(1.628, 0.016, 0, 0.16)
    f.plate(h.at(h.of(yy), a, 0.005 + face), mat(q["mask"])[0], mat(q["mask"])[1], HEAD, None, bead=False, centre=C)
    for sg in (-1, 1):  # the eyes: two narrow openings
        t = np.linspace(-1, 1, 9)
        rows = [h.at(h.of(1.7605 + e * 0.0046 * (1 - t ** 2) - 0.002 * t ** 2), (0.34 + 0.135 * t) * sg, 0.0035) for e in (-1.0, 1.0)]
        f.grid(np.stack(rows), HIDE, "#050403", HEAD, centre=C)
        # a tear of enamel
    crown(f, h, h.of(1.842), trim, 7, 0.026, 0.016)
    # the glory
    o = np.array([0, 1.775, -0.092])
    r0, r1 = 0.150, 0.172
    b = np.linspace(0, 2 * PI, 49)
    ring = lambda r, z: o + np.stack([r * np.sin(b), r * np.cos(b), np.full(49, z)], 1)
    f.grid(np.stack([ring(r0, 0.0), ring(r0 + 0.002, 0.005), ring(r1 - 0.002, 0.005), ring(r1, 0.0), ring(r1 - 0.002, -0.004), ring(r0 + 0.002, -0.004), ring(r0, 0.0)]), trim[0], trim[1], HEAD, centre=np.stack([ring((r0 + r1) / 2, 0.0)] * 7), wear=np.repeat([0.8, 0.6, 0.6, 0.8, 0.3, 0.3, 0.8], 49))
    for k in range(24):
        t0 = 2 * PI * k / 24
        d, e = np.array([np.sin(t0), np.cos(t0), 0]), np.array([np.cos(t0), -np.sin(t0), 0])
        ln = 0.078 if k % 2 == 0 else 0.044
        low_ = o + d * (r1 - 0.004)
        for g2 in (-1, 1):
            z = np.array([0, 0, 0.0035 * g2])
            f.grid(np.stack([np.stack([low_ - e * 0.010, low_ + z, low_ + e * 0.010]), np.stack([low_ + d * ln - e * 0.0008, low_ + d * ln, low_ + d * ln + e * 0.0008])]), trim[0], trim[1], HEAD, centre=low_ - np.array([0, 0, 0.05 * g2]), wear=[0.5, 0.2, 0.5, 1, 1, 1])
    for t0 in (-0.7, 0.7, 2.4, -2.4):  # what holds it
        d = np.array([np.sin(t0), np.cos(t0), 0])
        f.tube(np.stack([o + d * 0.055 + [0, 0, 0.02], o + d * r0]), 0.004, trim[0], trim[1], HEAD, 5, (0, 0, 1.0))
    aventail(f, m, q["neck"], 1.63, 1.505)


HELMS = {"barbute": barbute, "armet": armet, "ashen": ashen, "raven": raven, "greathelm": greathelm, "finned": finned, "saint": saint}


# ---- signs

def crest(f, m, s, place, size, w, high=0.004, edge=1.0):
    """The device of an order, cut out of plate or cloth."""
    q = s["crest"]
    sheet, tint = mat(q["stuff"])
    for shape in CRESTS[q["kind"]]():
        f.cutout(np.asarray(shape) * size, place, sheet, tint, w, high, edge=edge)


def road_star():
    """Wayfarer: an eight-pointed road star, long below."""
    a = np.linspace(0, 2 * PI, 16, endpoint=False) + PI / 2
    r = np.where(np.arange(16) % 4 == 0, 1.0, np.where(np.arange(16) % 2 == 0, 0.60, 0.24))
    r[8] = 1.45
    return [np.stack([r * np.cos(a), r * np.sin(a)], 1)]


def morrow_sun():
    """Royal: half a sun that rises over two bars."""
    out = []
    a = np.linspace(0, PI, 25)
    r = np.where(np.arange(25) % 2 == 0, 1.0, 0.70)
    r[np.arange(25) % 4 == 2] = 0.84
    out.append(np.concatenate([np.stack([r * np.cos(a), r * np.sin(a)], 1)]))
    for y, x in ((-0.20, 0.95), (-0.48, 0.62)):
        out.append(np.array([[-x, y], [-x + 0.08, y - 0.16], [x - 0.08, y - 0.16], [x, y]]))
    return out


def coal():
    """Ash: a brand burnt down, three tongues over an open hand of coal."""
    t = np.linspace(0, 1, 9)
    flame = lambda x, h, b: np.concatenate([np.stack([x - 0.17 * np.sin(PI * np.minimum(t * 1.5, 1)) * (1 - t) ** 0.6 + b * t ** 2, h * t], 1), np.stack([x + 0.17 * np.sin(PI * np.minimum(t[::-1] * 1.5, 1)) * (1 - t[::-1]) ** 0.6 + b * t[::-1] ** 2, h * t[::-1]], 1)[1:-1]])
    return [flame(0, 1.15, 0.12), flame(-0.36, 0.78, -0.10), flame(0.36, 0.70, 0.16), np.array([[-0.72, -0.10], [-0.42, -0.42], [0.42, -0.42], [0.72, -0.10], [0.36, -0.22], [-0.36, -0.22]])]


def raven_sign():
    """Raven: two wings folded to a point."""
    half = np.array([[0.04, 0.55], [0.34, 0.95], [0.86, 0.80], [0.70, 0.55], [0.80, 0.34], [0.58, 0.18], [0.62, -0.08], [0.40, -0.18], [0.38, -0.50], [0.20, -0.52], [0.05, -1.05]])
    return [half, half[::-1] * [-1, 1]]


def rime():
    """Hoar: a snow crystal."""
    out = []
    for k in range(6):
        a = PI / 3 * k + PI / 2
        c, s_ = np.cos(a), np.sin(a)
        arm = np.array([[0.05, 0.10], [0.05, 0.42], [0.26, 0.62], [0.22, 0.70], [0.05, 0.58], [0.05, 0.86], [0.0, 1.0], [-0.05, 0.86], [-0.05, 0.58], [-0.22, 0.70], [-0.26, 0.62], [-0.05, 0.42], [-0.05, 0.10]])
        out.append(arm @ np.array([[-s_ * -1, c * -1], [c, s_]]).T if False else np.stack([arm[:, 0] * s_ + arm[:, 1] * c, -arm[:, 0] * c + arm[:, 1] * s_], 1))
    return out


def keel_hook():
    """Keel: a fish-hook anchor."""
    a = np.linspace(-0.15, PI + 0.15, 13)
    bow = np.concatenate([np.stack([0.62 * np.cos(-a), -0.30 + 0.62 * np.sin(-a)], 1), np.stack([0.42 * np.cos(-a[::-1]), -0.30 + 0.40 * np.sin(-a[::-1])], 1)])
    post = np.array([[-0.09, -0.86], [0.09, -0.86], [0.09, 0.50], [0.46, 0.50], [0.46, 0.66], [0.09, 0.66], [0.09, 0.98], [-0.09, 0.98], [-0.09, 0.66], [-0.46, 0.66], [-0.46, 0.50], [-0.09, 0.50]])
    return [bow, post]


def glory():
    """Saint: an eye of light, rays round a disc."""
    return [star(12, 1.0, 0.52)]


CRESTS = {"star": road_star, "sun": morrow_sun, "coal": coal, "raven": raven_sign, "rime": rime, "hook": keel_hook, "glory": glory}


def on_breast(m, th0, y0, lift):
    def place(x, y, h):
        th = th0 + x / 0.17
        return m.chest.at(y0 + y, th, lift + h)
    return place


# ---- one function a piece

def chest(m, s):
    f = Forge(m.bones)
    coat(f, m, s)
    skirt(f, m, s)
    if s.get("breast"):
        cuirass(f, m, s)
    if s.get("brigandine"):
        brigandine(f, m, s)
    if s.get("tabard"):
        tabard(f, m, s)
    if s.get("faulds"):
        faulds(f, m, s)
    belt(f, m, s, **s.get("belt_at", {}))
    if s.get("gorget"):
        gorget(f, m, s)
    for side in ("left", "right"):
        p = s.get(side, s.get("shoulder"))
        k = len(f.parts)
        if p:
            pauldron(f, m, s, p)
        sleeve(f, m, s)
        if side == "right":
            made = f.parts[k:]
            mirror(f, k)
            gone = {id(o) for o in made}
            drop(f, gone)
    if s.get("crest"):
        c = s["crest"]
        crest(f, m, s, on_breast(m, 0.0, c.get("y", 1.375), c.get("lift", 0.052)), c.get("size", 0.045), m.spine(0.45))
    for q in s.get("cross_straps", []):
        th = np.linspace(np.radians(q["from"][0]), np.radians(q["to"][0]), 17)
        y = np.linspace(q["from"][1], q["to"][1], 17)
        path = m.chest.at(y, th, q.get("lift", 0.048))
        out = path - np.array([0, 0, 0.02]) - np.stack([0 * y, y, 0 * y], 1)
        f.strap(path, out, q.get("wide", 0.036), q.get("colour", "#3a2618"), m.spine(0.45))
        f.buckle(path[5], out[5], path[6] - path[4], (0.036, 0.046), mat(s["trim"])[1], m.spine(0.45))
    return f


def drop(f, gone):
    keep, n = [], 0
    at = 0
    for p in f.parts:
        ln = len(p["v"])
        if id(p) not in gone:
            p["t"] = p["t"] - at + n
            keep.append(p)
            n += ln
        at += ln
    f.parts, f.n = keep, n


def brigandine(f, m, s):
    """Leather, plates riveted inside it: rows of heads, a laced front."""
    b = s["brigandine"]
    sheet, tint = mat(b["stuff"])
    trim = mat(s["trim"])
    w = m.spine(0.3)
    for back in (False, True):
        a = np.linspace(-1, 1, 23)
        th = a * np.radians(100)
        aa = np.abs(th)
        high = 1.385 + 0.125 * ease(1.32, 0.80, aa) - (0.045 if not back else 0.0) * ease(0.40, 0.0, aa)
        u = np.linspace(0, 1, 12)[:, None]
        y = 1.055 + (high - 1.055) * u
        lift = 0.022 + 0.006 * ease(0.0, 0.3, aa) * np.sin(ease(1.05, 1.5, y) * PI) + 0.008 * np.exp(-((y - 1.33) / 0.10) ** 2)
        p = m.chest.at(y, th if not back else PI - th, lift)
        f.plate(p, sheet, tint, w, (STITCH, rgb(tint) * 0.8), roll=0.006, centre=[0, 1.3, 0.02])
        yy = np.arange(1.10, 1.46, b.get("row", 0.043))
        for k, y0 in enumerate(yy):
            t = np.radians(np.arange(-88, 89, 13.0) + (6.5 if k % 2 else 0))
            t = t[(1.385 + 0.125 * ease(1.32, 0.80, np.abs(t)) - (0.045 if not back else 0.0) * ease(0.40, 0, np.abs(t)) - 0.02 > y0) & (np.abs(t) > 0.10)]
            tt = t if not back else PI - t
            l_ = 0.022 + 0.006 * ease(0.0, 0.3, np.abs(t)) * np.sin(ease(1.05, 1.5, y0) * PI) + 0.008 * np.exp(-((y0 - 1.33) / 0.10) ** 2)
            f.rivets(m.chest.at(y0, tt, l_ + 0.0005), m.chest.at(y0, tt, 0.2) - m.chest.at(y0, tt, 0.0), 0.0050, trim[1], w)
    for y0 in np.arange(1.10, 1.44, 0.055):
        path = m.chest.at(y0, np.radians(np.linspace(-13, 13, 5)), 0.030)
        f.strap(path, [0, 0, 1.0], 0.018, rgb(tint) * 0.55, w)
        f.buckle(path[2] + [0, 0, 0.005], [0, 0, 1.0], [1.0, 0, 0], (0.018, 0.024), trim[1], w, 0.002)


def hands(m, s):
    f = Forge(m.bones)
    arms(f, m, s)
    return mirror(f)


def greaves(m, s):
    f = Forge(m.bones)
    legs(f, m, s)
    return mirror(f)


def head(m, s):
    f = Forge(m.bones)
    helm(f, m, s)
    return f
