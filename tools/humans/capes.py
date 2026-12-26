"""The capes of tools/build_armour.py: one for each suit, hung from the collar down the back, between the shoulder
plates. The cloth moves in scripts/systems/cape.gdshader, which reads how far below the collar a point rests, so
nothing here has to be cut into bones. `edge` is the distance to the torn hem and `wear` the distance to the side
(0..1 over SIDE metres): the shader draws the border and the tears by them. Metres, y up, facing +z."""
import numpy as np
from scipy.interpolate import RegularGridInterpolator

import plate as old
from forge import FEATHER, FUR, GILT, HIDE, PI, STEEL, TILE, WOOL, Forge, ease, lerp, rgb, unit
from knights import crest, disc, mat, near_one

SIDE = 0.25
TOP = 1.47  # below this the cloth hangs free


class Back:
    """How far the armoured back reaches, never coming in again on the way down. Angles from behind, + to the left."""

    def __init__(self, m, low=0.12):
        self.ys = np.linspace(TOP + 0.03, low, 48)
        self.th = np.linspace(-PI, PI, 73)
        r = []
        for y in self.ys:
            rings = []
            if y > 0.95:
                rings.append(m.chest.at(min(y, 1.50), PI - self.th, 0.052))
            if y < 1.13:
                rings.append(m.hips.at(max(y, 0.42), PI - self.th, 0.062))
            p = np.concatenate(rings)
            r.append(old.reach(p[:, [0, 2]] * [1, -1], np.array([0.0, 0.0]), self.th))
        r = np.maximum.accumulate(np.array(r), 0)
        self.r = old.calm(r, 8)

    def radius(self, y, th):
        i = np.clip((self.ys[0] - y) / (self.ys[0] - self.ys[-1]) * (len(self.ys) - 1), 0, len(self.ys) - 1.001)
        a = (np.asarray(th) + PI) / (2 * PI) * (len(self.th) - 1)
        i0, a0 = i.astype(int), np.clip(a.astype(int), 0, len(self.th) - 2)
        f, g = i - i0, a - a0
        return (self.r[i0, a0] * (1 - g) + self.r[i0, a0 + 1] * g) * (1 - f) + (self.r[i0 + 1, a0] * (1 - g) + self.r[i0 + 1, a0 + 1] * g) * f


def hang(m):
    """Weights: the chest, then the hips, then a little of each thigh so that a stride does not walk through it."""
    def f(p):
        w = np.zeros((len(p), len(m.bones)))
        down = ease(1.44, 1.0, p[:, 1])
        leg = 0.42 * ease(0.95, 0.5, p[:, 1])
        left = ease(-0.22, 0.22, p[:, 0])
        w[:, m.ix["Chest"]] = 1 - down
        w[:, m.ix["Body"]] = down * (1 - leg)
        w[:, m.ix["UpperLeg.L"]], w[:, m.ix["UpperLeg.R"]] = down * leg * left, down * leg * (1 - left)
        return w
    return f


def cape(m, s):
    f = Forge(m.bones)
    q = s["cape"]
    sheet, tint = mat(q["cloth"])
    trim = mat(s["trim"])
    back = Back(m)
    half = q.get("half", False)
    n = 49
    a = np.linspace(-1, 1, n)
    long = q["length"]
    low = 1.52 - long
    folds = q["folds"]
    # ---- the line it hangs from: from one collarbone behind the neck to the other
    keys = np.array([[-0.118, 1.497, 0.098], [-0.142, 1.552, 0.046], [-0.122, 1.578, -0.018], [-0.066, 1.582, -0.066], [0, 1.580, -0.082]])
    keys = np.concatenate([keys, keys[-2::-1] * [-1, 1, 1]])
    if half:  # from the right collarbone behind the neck over the left shoulder
        keys[0], keys[1] = [-0.050, 1.500, 0.128], [-0.112, 1.560, 0.050]
    t = np.linspace(-1, 1, 9)
    top = np.stack([np.interp(a, t, keys[:, k]) for k in range(3)], 1)
    for _ in range(3):
        top[1:-1] = 0.5 * top[1:-1] + 0.25 * (top[:-2] + top[2:])
    # ---- how wide it is at each height, as an angle from behind
    turn = np.radians(26 if half else 0)
    spread = lambda y: np.radians(np.interp(y, [low, 1.0, 1.25, 1.42, TOP], [66, 56, 55, 62, 70])) * q["wide"] / 0.50 * (0.80 if half else 1.0)
    fold = lambda th, y: np.sin(a * folds * 1.7 + 0.8 * np.sin(a * 2.3 + 1) + 0.3 * y) * 0.62 + np.sin(a * folds * 3.1 + 2.0) * 0.26 + np.sin(a * folds * 0.7 + 0.5) * 0.4
    tail = q.get("tail")
    dip = 0.05 * (1 - a ** 2)
    if tail == "swallow":
        dip = 0.17 * np.exp(-((np.abs(a) - 0.52) / 0.24) ** 2) - 0.03
    if q.get("torn", 0) > 0.12:
        dip = dip + 0.035 * np.sin(a * 6 + 1) + 0.022 * np.sin(a * 13)
    hem = low + 0.05 - dip

    def sheet_at(y):
        th = a * spread(y) + turn
        deep = ease(TOP, 0.75, y)
        r = back.radius(y, np.clip(th, -PI, PI)) + 0.012 + 0.115 * ease(1.30, low, y) ** 1.25 + fold(th, y) * (0.004 + 0.020 * deep)
        r = r - 0.010 * np.abs(a) ** 6 * deep
        return np.stack([r * np.sin(th), y, -r * np.cos(th)], 1)

    rows = []
    drop_to = sheet_at(np.full(n, TOP - 0.03))
    for u in np.linspace(0, 1, 7)[:-1]:  # from the collar out over the shoulder blades
        e = u ** 1.15
        p = lerp(top, drop_to, e)
        bow = 0.028 * np.sin(u * PI)
        p = p + np.stack([a * 0, bow * 0.7 + 0 * a, -bow * 0.6 * (1 - np.abs(a) ** 2)], 1)
        p = p + unit(p - [0, 1.40, 0.0]) * (fold(a, 1.5) * 0.004 * u)[:, None]
        rows.append(p)
    first = len(rows)
    for u in np.linspace(0, 1, 23):
        rows.append(sheet_at(TOP - 0.03 + (hem - TOP + 0.03) * u))
    p = np.stack(rows)
    run = np.linalg.norm(np.diff(p, axis=1), axis=2)
    across = np.concatenate([np.zeros((len(p), 1)), np.cumsum(run, 1)], 1)
    side = np.minimum(across, across[:, -1:] - across)
    down = np.concatenate([np.zeros((1, n)), np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2), 0)])
    hemd = down[-1:] - down
    w = hang(m)
    uv = np.stack([(across - across[:, [n // 2]]).mean(0)[None] * 0 + (across - across[:, [n // 2]]), down], -1) / TILE[sheet]
    f.grid(p, sheet, tint, w, centre=[0, 1.2, 0.10], wear=np.clip(side / SIDE, 0, 1).ravel(), edge=np.clip(hemd, 0, 1).ravel(), uv=uv)
    if q.get("sign"):
        ii = np.arange(len(p))
        grid = RegularGridInterpolator((ii, np.arange(n)), p, bounds_error=False, fill_value=None)
        mid_y = p[:, n // 2, 1]

        def place(x, y, h):
            row = np.interp(-(1.20 + y), -mid_y, ii)
            wide = np.array([np.interp(r0, ii, across[:, -1]) for r0 in row])
            col = (n - 1) / 2 - x / wide * (n - 1)
            g = lambda r_, c_: grid(np.stack([r_, c_], 1))
            o = g(row, col)
            nn = unit(np.cross(g(row + 0.2, col) - g(row - 0.2, col), g(row, col + 0.2) - g(row, col - 0.2)))
            nn = np.where((nn[:, 2:] < 0), nn, -nn)
            return o + nn * (h + 0.0015)[:, None]
        crest(f, m, {"crest": {**s["crest"], "stuff": "wool " + q.get("sign_colour", "#c99a3f")}}, place, 0.115, w, 0.0025)
        f.parts[-1]["wear"][:] = 1.0
    getattr(__import__("capes"), "collar_" + q["collar"])(f, m, s, q, top, a)
    clasp(f, m, s, q, top, trim)
    if q.get("hem_fur"):
        k = np.linspace(0, n - 1, 74)
        g = np.stack([np.interp(k, np.arange(n), p[-1][:, c]) for c in range(3)], 1)
        up = np.stack([np.interp(k, np.arange(n), p[-2][:, c]) for c in range(3)], 1)
        out = unit((g - [0, 0, 0.05]) * [1, 0, 1])
        rng = np.random.default_rng(2)
        for r in range(2):
            f.leaves(lerp(g, up, 0.25 + 0.35 * r) + out * 0.004, np.array([0, -1.0, 0]) + out * 0.3 + (rng.random((74, 3)) - 0.5) * 0.4, out, 0.034, 0.050 + 0.02 * rng.random(74), FUR, q["fur"], w, curl=-0.2, ridge=0.4,
                     point=0.9, shade=0.8 + 0.3 * rng.random(74), rows=3)
            f.parts[-1]["wear"][:] = 1.0
    return f


def clasp(f, m, s, q, top, trim):
    w = {"Chest": 1.0}
    for k in (0, -1):
        o = top[k]
        out = unit(o - [0, 1.46, 0.0])
        disc(f, o + out * 0.004, out, 0.026, trim, w, 0.010)
    if q.get("clasp") == "chain" or q.get("half"):
        for sag in ((0.045, 0.075) if q.get("clasp") == "chain" else (0.030,)):
            x = np.linspace(0, 1, 15)
            path = top[0] * (1 - x)[:, None] + top[-1] * x[:, None] + np.stack([0 * x, -sag * 4 * x * (1 - x), 0.090 * np.sin(x * PI) ** 0.7], 1)
            f.tube(path, 0.0050, 3, trim[1], w, 5, (0, 0, 1.0), wear=0.4)


def collar_rolled(f, m, s, q, top, a):
    sheet, tint = mat(q["cloth"])
    r = 0.016 + 0.004 * np.sin(a * 9) + 0.006 * (1 - np.abs(a))
    f.tube(top + [0, 0.006, 0], r, sheet, tint, {"Chest": 1.0}, 8, (0, 1.0, 0), wear=1.0)


def collar_high(f, m, s, q, top, a):
    """It stands up behind the neck."""
    sheet, tint = mat(q["cloth"])
    collar_rolled(f, m, s, q, top, a)
    k = np.abs(a) < 0.86
    base = top[k]
    b = a[k] / 0.86
    out = unit((base - [0, 0, 0.03]) * [1, 0, 1])
    high = 0.092 * (1 - np.abs(b) ** 4) + 0.012
    u = np.linspace(0, 1, 6)[:, None]
    p = base[None] + np.array([0, 1.0, 0]) * (high * u)[..., None] + out[None] * (0.004 + 0.034 * u ** 1.6)[..., None]
    f.plate(p, sheet, tint, {"Chest": 0.85, "Neck": 0.15}, mat(s["trim"]) if not q.get("embers") else mat("stitch #1a1512"), 0.003, 0.005, centre=[0, 1.6, 0.03])


def collar_cowl(f, m, s, q, top, a):
    """A hood thrown back: a thick ring of cloth round the neck, heavier behind."""
    sheet, tint = mat(q["cloth"])
    th = np.linspace(-PI, PI, 49)  # from the front
    c = np.linspace(0, 2 * PI, 13)
    behind = 0.5 - 0.5 * np.cos(th)
    front = 1 - behind  # over the bib of the breastplate, not under it
    rx, rz = 0.112 + 0.012 * behind + 0.020 * np.sin(th) ** 2 * front, 0.112 + 0.022 * behind + 0.036 * front
    fat = 0.024 + 0.026 * behind + 0.005 * front + 0.004 * np.sin(th * 5 + 1) + 0.003 * np.sin(th * 11)
    y = 1.548 + 0.030 * behind + 0.012 * front - 0.038 * (0.5 + 0.5 * np.cos(th)) ** 3 + 0.004 * np.sin(th * 3)
    lump = 1 + 0.16 * np.sin(c[:, None] * 3 + th[None] * 4) + 0.07 * np.sin(c[:, None] * 5 - th[None] * 7)
    out = np.cos(c)[:, None] * fat[None] * lump * 1.15
    up = np.sin(c)[:, None] * fat[None] * lump * 0.80
    p = np.stack([(rx + out) * np.sin(th), y + up - 0.45 * np.maximum(out, 0) * 0.8, 0.020 + (rz + out) * np.cos(th) + 0.010 * np.cos(th)], -1)
    ring = np.stack([rx * np.sin(th), y, 0.020 + rz * np.cos(th)], -1)
    f.grid(p, sheet, tint, {"Chest": 0.9, "Neck": 0.1}, centre=ring[None], wear=1.0)
    # the empty hood on the back
    b = np.linspace(-1, 1, 17)
    u = np.linspace(0, 1, 9)[:, None]
    wide = 0.115 * (1 - 0.55 * u ** 2.2)
    sag = 0.044 * np.sin(np.clip(u * 1.08, 0, 1) * PI) ** 0.7
    q3 = np.stack([b * wide, 1.565 - 0.205 * u + 0.02 * np.abs(b) ** 2 * u, -0.100 - sag * (1 - 0.7 * np.abs(b) ** 3) - 0.045 * u + 0.030 * np.abs(b) ** 2 + 0.006 * np.sin(b * 7 + u * 5) * u], -1)
    f.grid(q3, sheet, tint, {"Chest": 1.0}, centre=[0, 1.46, 0.10], wear=1.0)


def shoulders(th, v, grow=0.0):
    """The ground a mantle lies on: v 0 at the neck, 1 at its rim."""
    rx = lerp(0.098, 0.205, v) + grow
    behind = 0.5 - 0.5 * np.cos(th)
    rz = lerp(0.100, 0.150, v) + 0.035 * behind * v + grow
    y = 1.592 - 0.030 * v - (0.115 + 0.075 * behind) * v ** 1.7 * np.cos(th) ** 2 - 0.045 * v ** 2 * np.sin(th) ** 2
    return np.stack([rx * np.sin(th), y + grow * 0.6, 0.018 + rz * np.cos(th)], -1)


def mantle(f, q, tint, sheet, rows, count, long, wide, open_=0.30, point=0.9, curl=-0.2, ridge=0.35, wild=0.4, seed=7, leaf_rows=4, tone=(0.75, 0.4)):
    rng = np.random.default_rng(seed)
    w = {"Chest": 0.88, "Shoulder.L": 0.06, "Shoulder.R": 0.06}
    for r in range(rows - 1, -1, -1):
        v = (r + 0.35) / rows
        n = int(count * lerp(0.62, 1.0, v))
        th = np.linspace(open_, 2 * PI - open_, n) + (0.5 * (r % 2)) * (2 * PI - 2 * open_) / n + (rng.random(n) - 0.5) * 0.06
        at = shoulders(th, np.full(n, v)) + (rng.random((n, 1)) - 0.5) * 0.006 * np.array([0, 1.0, 0])
        d = shoulders(th, np.full(n, v + 0.06)) - at
        out = unit(np.cross(d, shoulders(th + 0.03, np.full(n, v)) - at))
        out = np.where(out[:, 1:2] < 0, -out, out)
        f.leaves(at + out * 0.010, unit(d) + (rng.random((n, 3)) - 0.5) * wild, out, wide * (0.85 + 0.3 * rng.random(n)), long * (0.8 + 0.45 * rng.random(n)) * lerp(0.75, 1.15, v), sheet, tint, w, curl=curl, ridge=ridge, point=point,
                 shade=tone[0] + tone[1] * rng.random(n), rows=leaf_rows)
        f.parts[-1]["wear"][:] = 1.0
    th = np.linspace(open_ * 0.6, 2 * PI - open_ * 0.6, 33)
    f.grid(np.stack([shoulders(th, np.full(33, v), 0.004) for v in np.linspace(0, 0.92, 6)]), HIDE if sheet == FEATHER else FUR, np.asarray(rgb(tint)) * 0.6, w, centre=[0, 1.35, 0.0], wear=1.0)


def collar_fur(f, m, s, q, top, a):
    mantle(f, q, q["fur"], FUR, 5, 40, 0.066, 0.046, open_=0.34, curl=-0.30, ridge=0.42, wild=0.55)


def collar_feathers(f, m, s, q, top, a):
    mantle(f, q, q["feathers"], FEATHER, 6, 34, 0.105, 0.044, open_=0.36, curl=0.10, ridge=0.10, wild=0.25, point=0.75, tone=(0.7, 0.75))
    # a ruff that stands round the neck
    th = np.linspace(0.75, 2 * PI - 0.75, 26)
    at = shoulders(th, np.full(26, 0.06))
    out = unit((at - [0, 0, 0.02]) * [1, 0, 1])
    f.leaves(at, np.array([0, 1.0, 0]) + out * 0.75, out - [0, 0.4, 0], 0.040, 0.085, FEATHER, q["feathers"], {"Chest": 0.9, "Neck": 0.1}, curl=0.35, ridge=0.1, point=0.8, shade=0.8 + 0.5 * np.random.default_rng(1).random(26))
    f.parts[-1]["wear"][:] = 1.0
