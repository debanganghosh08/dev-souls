"""The pictures of tools/build_women.py: skins, hair, eyes, cloth, patterns, borders. Loose files in assets/textures/people,
named in data/people_sheets.json as those of tools/build_folk.py are. A skin is given its colour outright (`colour`, sRGB, that
of the cheek): the photographs of the pack bring only what makes it skin."""
import glob
import hashlib
import json
import os
import re
import time

import build_folk as bf
import build_humans as bh
import cloths
import gear
import hairs
import mh
import numpy as np
import paint
import rig as rigs
import tresses
import women
from scipy import ndimage
from paint import arr, blur, img, luma
from tailor import ease

BOOK = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "women.json"), encoding="utf8"))
OURS = bf.WOMEN
# the mouth in the women's sheet: its slit, the middle, half its width, how high the upper and the lower lip are, in pixels
LIPS = (554, 691.5, 48, 29, 33)
DRAWN = ("Hair_plait", "Steel", "Hair_coil", "Pattern_", "Trims", "Gold") + tuple(n + "_" for n in cloths.FABRICS)


def disk(res):
    return os.path.join(bh.ROOT, res[6:])


def keep(im, name, quality=0):
    path = os.path.join(bf.PEOPLE, name + (".jpg" if quality else ".png"))
    for _ in range(20):  # Godot may be reading it just now
        try:
            im.convert("RGB").save(path, "JPEG", quality=quality, subsampling=0) if quality else im.save(path, "PNG", optimize=True)
            break
        except PermissionError:
            time.sleep(1)
    return "res://" + os.path.relpath(path, bh.ROOT).replace("\\", "/")


class Model:
    """The body the skins are painted on; every body has the same map."""

    def __init__(self, store, base):
        rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
        self.store, self.base = store, base
        self.body, _, _, self.cloth, self.form = women.figure(base, rig.bones, BOOK["bodies"]["folk_w_slim"], bh.Body(base, bh.RECIPES["wanderer"]))
        parts = [women.skin(self.form, None)] + [women.bared(self.form, show, None) for show in women.free(self.form)]
        self.skin = women.together([paint.Painter.tuck(p) for p in parts])
        self.at, self.there = paint.where(self.skin, paint.SHEET)
        self.known = blur(self.there.astype(float), 8) > 0.02
        eyes = self.cloth["Eyes"].verts
        self.eyes = {s: eyes[eyes[:, 0] * s > 0].mean(0) for s in (1, -1)}
        self.chin = self.body.joints["Head"][1] - 0.02

    def spot(self, x, y, wide, high, both=True):
        """A soft patch on the face, measured from between the eyes; `x` to either side."""
        c = (self.eyes[1] + self.eyes[-1]) / 2
        px = np.abs(self.at[..., 0]) if both else self.at[..., 0]
        front = self.there & (self.at[..., 2] > self.body.joints["Head"][2] + 0.02)
        return np.exp(-(((px - x) / wide) ** 2 + ((self.at[..., 1] - c[1] - y) / high) ** 2)) * front


def assemble(store, name, size=2048):
    src = arr(mh.image(store, name, size).convert("RGB"))
    sheet = np.tile(src[int(0.45 * size), int(0.7 * size)], (paint.SHEET[1], paint.SHEET[0], 1))
    for (u0, v0, u1, v1), (x, y), f in paint.ISLANDS:
        x0, x1, y0, y1 = int(u0 * size), int(u1 * size), int((1 - v1) * size), int((1 - v0) * size)
        cut = arr(img(src[y0:y1, x0:x1]).resize((round((x1 - x0) * f), round((y1 - y0) * f)), paint.Image.LANCZOS))
        cut = cut[:paint.SHEET[1] - y, :paint.SHEET[0] - x]
        sheet[y:y + len(cut), x:x + cut.shape[1]] = cut
    # round the mouth no photograph is even: one half of the face is made like the other there
    y, x = np.mgrid[0:sheet.shape[0], 0:sheet.shape[1]]
    k = (ease(150, 90, np.abs(y - 691.5)) * ease(120, 80, np.abs(x - LIPS[0])))[..., None]
    other = sheet.copy()
    other[552:832] = sheet[552:832][::-1]
    return sheet * (1 - 0.5 * k) + other * 0.5 * k


def skin(m, name, spec):
    a = assemble(m.store, spec["from"])
    for other, share in spec.get("with", []):
        b = assemble(m.store, other)
        a = a * (1 - share) + b * share
    cheek = m.spot(0.036, -0.036, 0.012, 0.012) > 0.5
    a = np.clip(a, 0.004, 1)
    mean = np.median(a[cheek], 0)
    want = np.array(spec["colour"])
    soft = spec.get("soft", 0.85)
    grey, mid = luma(a) / luma(mean), (a / mean) / (luma(a) / luma(mean))[..., None]
    a = want * (grey ** soft)[..., None] * mid ** spec.get("hue", 0.75)
    # clear, even skin: of the photograph's grain and blotches only as much is left as goes with the age
    left = {"young": 0.30, "middle": 0.55, "old": 0.85}[spec["age"]]
    sound = m.known[..., None]
    near, far = blur(a, 5), blur(a, 30)
    a = np.where(sound, a * (np.maximum(near, 0.004) / np.maximum(a, 0.004)) ** (1 - left) * (np.maximum(far, 0.004) / np.maximum(near, 0.004)) ** (0.55 * (1 - left)), a)
    # the photographs have shadows of their own under brow and nose; the game brings its own
    low = blur(luma(a), 26) / luma(want)
    face = blur((m.there & (m.at[..., 2] > m.body.joints["Head"][2] + 0.01) & (m.at[..., 1] > m.chin - 0.01) & (m.at[..., 1] < m.eyes[1][1] + 0.06)).astype(float), 18)
    lift = np.clip(low, 0.45, 1.3) ** (-0.55)
    a = a * (1 + (lift - 1) * face)[..., None]
    # neck, breast and hands of one colour with the face
    rest = m.there & ~(m.at[..., 1] > m.chin - 0.02)
    k = blur(rest.astype(float), 20)[..., None]
    broad = blur(a, 60)
    a = a * (1 + (np.clip(want * 0.93 / np.maximum(broad, 0.02), 0.6, 1.7) - 1) * 0.70 * k)
    # colour where blood is near: lips, cheeks, tip of the nose
    lips = (m.lips * spec.get("lips", 0.85))[..., None]
    calm = a / np.maximum(blur(a, 9), 0.02)  # what the photograph has of light and shade about the mouth goes
    a = a * (1 - m.mouth[..., None]) + (want * 0.97) * np.clip(calm, 0.85, 1.15) * m.mouth[..., None]
    red = want * np.array(spec.get("lip", [0.88, 0.50, 0.53])) * np.clip(calm, 0.88, 1.12) * (1 - 0.35 * m.slit[..., None] + 0.10 * m.full[..., None])
    a = a * (1 - lips) + red * lips
    blush = (0.75 * m.spot(0.040, -0.034, 0.018, 0.014) + 0.70 * m.spot(0.0, -0.036, 0.016, 0.014) + 0.25 * m.spot(0.0, -0.100, 0.014, 0.010)) * spec.get("blush", 0.42)
    a = a * (1 - blur(blush, 6)[..., None] * np.array([0.02, 0.26, 0.24]))
    # the lash line and a shade in the crease
    a[~m.known] = want * 0.93  # what lies under a dress is not in the picture either
    # legs, feet and waist lie close by strange islands: beyond their own edge the sheet goes on as they end
    sound = ndimage.binary_erosion(m.there, iterations=2)
    fill = blur(a * sound[..., None], 5) / np.maximum(blur(sound.astype(float), 5), 1e-3)[..., None]
    rim = ~sound & (blur(sound.astype(float), 5) > 0.01)
    rim[:, :742] = rim[:610] = rim[1390:] = False
    a[rim] = fill[rim]
    a = a * (1 - np.clip(m.shadow, 0, 1)[..., None] * {"young": 1.0, "middle": 0.7, "old": 0.3}[spec["age"]] * np.array([0.26, 0.40, 0.42]))
    a = a * (1 - np.clip(m.line, 0, 1)[..., None] * spec.get("line", 0.80 if spec["age"] == "young" else 0.62) * np.array([0.92, 1.0, 1.0]))
    return a


def lines_of(m):
    """Where the lids meet the eye, and the lips, read off mesh and pictures once."""
    from scipy.spatial import cKDTree
    lids = m.skin.uvs[:, 0] > 742 / 1024
    lids &= (1 - m.skin.uvs[:, 1]) * 2048 > 425
    lids &= (1 - m.skin.uvs[:, 1]) * 2048 < 630
    rim = np.intersect1d(m.skin.place[lids], m.skin.place[~lids])  # where the skin turns in under the lid
    on = np.isin(m.skin.place, rim)
    e = np.concatenate([m.skin.tris[:, [0, 1]], m.skin.tris[:, [1, 2]], m.skin.tris[:, [2, 0]]])
    e = e[on[e].all(1)]
    f = np.linspace(0, 1, 9)[:, None, None]
    edge = (m.skin.verts[e[:, 0]] * (1 - f) + m.skin.verts[e[:, 1]] * f).reshape(-1, 3)
    out = np.zeros(m.there.shape)
    p = m.at[m.there]
    d, k = cKDTree(edge).query(p, distance_upper_bound=0.01)
    middle = np.where(p[:, 0] > 0, m.eyes[1][1], m.eyes[-1][1])
    upper = ease(-0.002, 0.004, p[:, 1] - middle)
    out[m.there] = ease(0.0022 + 0.0022 * upper, 0.0004, np.where(np.isfinite(d), d, 1.0)) * (0.35 + 0.65 * upper)
    # an upper lash line with a small wing at the outer corner, and a soft shade over the lid
    shadow = np.zeros(m.there.shape)
    shadow[m.there] = np.exp(-(np.where(np.isfinite(d), d, 1.0) / 0.0050) ** 2) * upper
    for s in (1, -1):
        mine = edge[(edge[:, 0] * s > 0) & (edge[:, 2] > np.median(edge[:, 2]) - 0.03)]
        a = mine[np.argmax(mine[:, 0] * s)]
        b = a + [s * 0.0100, 0.0052, -0.0060]
        f2 = np.clip(((p - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
        off = np.linalg.norm(p - (a + f2[:, None] * (b - a)), axis=1)
        out[m.there] = np.maximum(out[m.there], ease(0.0020, 0.0006, off / np.maximum(1 - 0.75 * f2, 0.1)))
    far = cKDTree(edge).query(p)[0]
    shadow[m.there] = np.maximum(shadow[m.there], np.exp(-((far - 0.002) / 0.0085) ** 2) * ease(0.001, 0.006, p[:, 1] - middle))
    m.line, m.shadow = blur(out, 1.0), blur(shadow, 3.0)
    # the lips: every photograph of the packs has them in the same place, but none has a clean edge
    y, x = np.mgrid[0:paint.SHEET[1], 0:paint.SHEET[0]].astype(float)
    t = np.clip(np.abs(y - LIPS[1]) / LIPS[2], 0, 1)
    upper = LIPS[3] * (1 - t ** 2.0) ** 0.85 * (1 - 0.30 * np.exp(-(t / 0.13) ** 2))
    lower = LIPS[4] * (1 - t ** 2.4) ** 0.80
    d = x - LIPS[0]
    inside = np.where(d < 0, upper + d, lower - d)
    near = (np.abs(d) < 70) & (np.abs(y - LIPS[1]) < 75)
    m.lips = blur(ease(-1.5, 2.5, inside) * near * (t < 1), 2.3)
    m.mouth = blur(ease(-26, -8, inside - 14 * ease(0.8, 1.4, np.abs(y - LIPS[1]) / LIPS[2])) * near, 5)
    m.slit = np.exp(-(d / 3.0) ** 2) * m.lips
    m.full = np.exp(-((d - 0.45 * LIPS[4]) / 8.0) ** 2) * np.exp(-(t / 0.55) ** 2) * m.lips


def grain(m, age, source, bump):
    """Normal and roughness that all skins of an age share."""
    a = assemble(m.store, source)
    g = luma(a) / np.median(luma(a)[m.there])
    fine, mid = g - blur(g, 3), blur(g, 3) - blur(g, 22)
    pores = np.tile(gear.noise(1024, 260, 61), (2, 1)) * 0.010 + np.tile(gear.noise(1024, 120, 62), (2, 1)) * 0.006
    scalp = blur((m.there & (m.at[..., 1] > m.eyes[1][1] + 0.075)).astype(float), 8)
    nor = paint.bumps((blur(g, 1.2) + mid * 1.2) * {"young": 0.45, "middle": 0.7, "old": 1.0}[age] * (1 - 0.8 * scalp) + pores * 0.7, bump)
    oil = m.spot(0.0, 0.050, 0.045, 0.022) * 0.7 + m.spot(0.0, -0.030, 0.012, 0.030) + 0.4 * m.spot(0.038, -0.022, 0.018, 0.012) + 0.3 * m.spot(0, -0.1, 0.015, 0.010)
    rough = np.clip(0.55 - 0.10 * oil - 0.23 * m.lips - fine * 0.6 + pores * 2.0, 0.30, 0.8)
    orm = np.stack([np.clip(1 + mid * 1.6, 0.6, 1), rough, np.zeros_like(rough)], -1)
    half = (paint.SHEET[0] // 2, paint.SHEET[1] // 2)
    return {"normal": keep(img(nor).resize((768, 1536), paint.Image.LANCZOS), f"Grain_w_{age}_normal"), "orm": keep(img(orm).resize(half, paint.Image.LANCZOS), f"Grain_w_{age}_orm", 92)}


def eye(store, spec, n=512):
    """A clean eye: a pale ball a little shaded to the rim, an iris with a dark ring and light in its lower half."""
    a = arr(mh.image(store, "eyes/materials/grey_eye.png", n).convert("RGB"))
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n
    fibre = luma(a)
    wide = 1.13  # a broad iris looks calm; with white all round it stares
    out = np.ones((n, n, 3)) * np.array([0.70, 0.675, 0.655])
    for cx, cy in ((0.2935, 0.7035), (0.7045, 0.2965)):
        dx, dy = x - cx, y - cy
        q, t = np.hypot(dx, dy), np.arctan2(dy, dx)
        ball = q < 0.31
        white = np.array([0.69, 0.665, 0.645]) * (1 - 0.24 * ease(0.13, 0.30, q))[..., None]
        white = white * (1 - np.array([0.0, 0.05, 0.05]) * ease(0.17, 0.30, q)[..., None])
        f = np.clip(fibre / 0.62, 0.35, 1.5)
        ring = ease(0.127 * wide, 0.110 * wide, q)
        inner, outer = np.array(spec["inner"]), np.array(spec["outer"])
        k = ease(0.048 * wide, 0.099 * wide, q)[..., None]
        iris = (inner * (1 - k) + outer * k) * (0.45 + 0.60 * f)[..., None]
        iris = iris * (0.72 + 0.50 * ease(-0.08, 0.09, dy))[..., None]  # light falls in from above and gathers below
        iris = iris * (1 - 0.72 * ease(0.095 * wide, 0.121 * wide, q))[..., None]
        pupil = ease(0.050, 0.041, q)[..., None]
        iris = iris * (1 - pupil) + 0.012 * pupil
        ink = ring[..., None]
        out = np.where(ball[..., None], white * (1 - ink) + iris * ink, out)
    return out


def brow(store, source, n=512):
    """The hairs of a brow, grey, for the shader to give the colour of the head's; soft where they thin out."""
    a = arr(mh.image(store, f"eyebrows/{source}/{source}.png", n).convert("RGBA"))[..., 3]
    a[:8] = a[-8:] = a[:, :8] = a[:, -8:] = 0
    a = a * ease(0.05, 0.16, blur(a, 9))  # single hairs that stray from the line are plucked
    strand = np.clip((a - blur(a, 4)) * 1.5, -0.3, 0.3)
    lum = np.clip(0.55 - strand, 0.2, 0.9)[..., None] * np.ones(3)
    return np.dstack([lum, np.clip(blur(a, 0.8) * 0.90 + blur(a, 3) * 0.28, 0, 1)])


def coil(n=512):
    """Strands lying along v, for what is braided or wound."""
    rng = np.random.default_rng(9)
    ky, kx = np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n, indexing="ij")
    f = lambda wx, wy: (lambda w: (w - w.mean()) / w.std())(np.real(np.fft.ifft2(np.fft.fft2(rng.normal(0, 1, (n, n))) * np.exp(-(kx / wx) ** 2 - (ky / wy) ** 2))))
    h = 0.6 * f(110, 3) + 0.5 * f(40, 2) + 0.3 * f(14, 2)
    lum = np.clip(0.56 + 0.085 * h, 0.12, 1)
    return np.dstack([np.repeat(lum[..., None], 3, 2), np.ones((n, n))])


def draw(store, base, only=None):
    os.makedirs(bf.PEOPLE, exist_ok=True)
    whole = json.load(open(bf.SHEETS, encoding="utf8"))
    out = whole["sheets"]
    wanted = lambda n: not only or n in only or any(o.endswith("*") and n.startswith(o[:-1]) for o in only)
    skins = [n for n in BOOK["skins"] if wanted("Skin_" + n)]
    ages = [n for n in BOOK["grain"] if wanted("Grain_w_" + n)]
    hair = [n for n in BOOK["hair"] if wanted(n)]
    m = Model(store, base) if skins or ages or hair else None
    if skins or ages:
        lines_of(m)
    for n in ages:
        spec = BOOK["grain"][n]
        out["Grain_w_" + n] = {**grain(m, n, spec["from"], spec["bump"]), "kind": "grain"}
    for n in skins:
        spec = BOOK["skins"][n]
        out["Skin_" + n] = {"albedo": keep(img(skin(m, n, spec)), f"Skin_{n}_albedo", 94), **{k: v for k, v in out["Grain_w_" + spec["age"]].items() if k != "kind"}, "kind": "skin"}
    for n in hair:
        spec, files = BOOK["hair"][n], bf.Files(n)
        p = paint.Painter(store, base, m.body, None, {"parts": {}, "skin": {}}, {}, files)
        p._hair(spec["of"], {k: v for k, v in spec.items() if k not in ("of", "wave")}, None)
        if spec.get("wave"):  # strands that run in waves
            path = disk(files.made["albedo"])
            pic = np.asarray(paint.Image.open(path))
            y = np.arange(len(pic))[:, None]
            x = np.arange(pic.shape[1])[None] + np.round(spec["wave"] * np.sin(2 * np.pi * y / 96 + 0.6 * np.sin(2 * np.pi * y / 410))).astype(int)
            paint.Image.fromarray(pic[y, np.clip(x, 0, pic.shape[1] - 1)]).save(path, optimize=True)
        out[n] = {**files.made, "kind": "hair", "mean": bf.mean(disk(files.made["albedo"]), True)}
    for n, source in (("brows", "eyebrow009"), ("brows_thin", "eyebrow012"), ("brows_old", "eyebrow010")):
        if wanted("Hair_w_" + n):
            out["Hair_w_" + n] = {"albedo": keep(img(brow(store, source)), f"Hair_w_{n}_albedo"), "kind": "brow"}
            out["Hair_w_" + n]["mean"] = bf.mean(disk(out["Hair_w_" + n]["albedo"]), True)
    if wanted("Hair_coil"):
        out["Hair_coil"] = {"albedo": keep(img(coil()), "Hair_coil_albedo"), "kind": "hair"}
        out["Hair_coil"]["mean"] = bf.mean(disk(out["Hair_coil"]["albedo"]))
    if wanted("Hair_plait"):
        out["Hair_plait"] = {"albedo": keep(img(hairs.plait()), "Hair_plait_albedo"), "kind": "hair"}
        out["Hair_plait"]["mean"] = bf.mean(disk(out["Hair_plait"]["albedo"]))
    if wanted("Steel"):
        n = 512
        t, mid, dent = gear.noise(n, 120, 81), gear.noise(n, 24, 82), gear.noise(n, 7, 83)
        brushed = np.tile(gear.noise(n, 200, 84)[:, :1], (1, n))
        a = np.clip(0.70 + 0.03 * t + 0.03 * mid + 0.02 * brushed, 0, 1)[..., None] * np.ones(3)
        orm = np.stack([np.ones((n, n)), np.clip(0.33 + 0.05 * mid + 0.04 * t + 0.05 * np.clip(dent, 0, 2), 0.2, 0.7), np.ones((n, n))], -1)
        out["Steel"] = {"albedo": keep(img(a), "Steel_albedo", 92), "normal": keep(img(paint.bumps(0.35 * dent + 0.05 * mid, 0.5)), "Steel_normal"), "orm": keep(img(orm), "Steel_orm", 92), "kind": "cloth"}
        out["Steel"]["mean"] = bf.mean(disk(out["Steel"]["albedo"]))
    for n, spec in BOOK["eyes"].items():
        if wanted("Eyes_" + n):
            out["Eyes_" + n] = {"albedo": keep(img(eye(store, spec)), f"Eyes_{n}_albedo", 95), "kind": "eyes"}
    for n, metres in cloths.FABRICS.items():
        if wanted(n):
            lum, h, rough, deep = cloths.fabric(n)
            a = np.clip(lum, 0, 1)[..., None] * np.ones(3)
            orm = np.stack([np.clip(0.80 + 0.18 * (h - h.mean()) / (h.std() + 1e-6), 0.45, 1), rough, np.zeros_like(rough)], -1)
            out[n] = {"albedo": keep(img(a), n + "_albedo", 92), "normal": keep(img(paint.bumps(h, deep)), n + "_normal"),
                      "orm": keep(img(orm).resize((256, 256), paint.Image.LANCZOS), n + "_orm", 92), "kind": "cloth", "metres": metres}
            out[n]["mean"] = bf.mean(disk(out[n]["albedo"]))
    if wanted("Gold"):
        n = 256
        t, mid = gear.noise(n, 40, 71), gear.noise(n, 9, 72)
        a = np.clip(0.72 + 0.04 * t + 0.05 * mid, 0, 1)[..., None] * np.ones(3)
        orm = np.stack([np.ones((n, n)), np.clip(0.36 + 0.06 * mid + 0.05 * t, 0.2, 0.7), np.ones((n, n))], -1)
        out["Gold"] = {"albedo": keep(img(a), "Gold_albedo", 92), "normal": keep(img(paint.bumps(mid + 0.3 * t, 0.7)), "Gold_normal"), "orm": keep(img(orm), "Gold_orm", 92), "kind": "cloth"}
        out["Gold"]["mean"] = bf.mean(disk(out["Gold"]["albedo"]))
    for n in cloths.PATTERNS:
        if wanted("Pattern_" + n):
            out["Pattern_" + n] = {"albedo": keep(img(cloths.pattern(n)), f"Pattern_{n}"), "kind": "pattern", "metres": BOOK["patterns"][n]}
    if wanted("Trims"):
        out["Trims"] = {"albedo": keep(img(cloths.trims()), "Trims"), "kind": "pattern"}
    whole["sheets"] = out
    with open(bf.SHEETS, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(whole, indent="\t") + "\n")
    print(len(out), "sheets;", round(sum(os.path.getsize(p) for p in mine()) / 1e6, 1), "MB of the women's on disk")


def mine():
    return sorted(p for p in glob.glob(os.path.join(bf.PEOPLE, "*.*g")) if os.path.basename(p).startswith(OURS))


def credit(store, base):
    """One row a figure, a sheet and a library of clips in tools/assets-manifest.json."""
    import folk
    authors = {}
    parts = [(n, folk.CUTS[n][0]) for n in women.PACK] + [(n, h[0]) for n, h in women.HAIR.items()] + [(n, f[0] % "eyebrow009" if "%s" in f[0] else f[0]) for n, f in folk.FACE.items()]
    for n, source in parts:
        authors.setdefault(mh.Garment(base, source).author, set()).add(n.lower())
    who = "MakeHuman team (bodies, shapes, skins, hair, brows, eyes); " + "; ".join(sorted(f"{a} ({', '.join(sorted(p))})" for a, p in authors.items() if not a.startswith("MakeHuman")))
    code = "dresses, cloth, patterns and borders made in code for this game (tools/humans)"
    rows = [(f"assets/models/characters/{n}.glb", f"{n} (figure built from MakeHuman data, head from Human Base Meshes)", f"{who}; Blender Studio and the Blender community, Human Base Meshes v1.4.1 (head); hair, {code}; skeleton and clips Quaternius") for n in BOOK["bodies"]]
    for p in mine():
        n = os.path.basename(p)
        rows.append(("assets/textures/people/" + n, n + (" (drawn in code)" if n.startswith(DRAWN) else " (sheet made from MakeHuman data)"), code if n.startswith(DRAWN) else who))
    path = os.path.join(bf.HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    fresh = []
    for dest, name, author in rows:
        if os.path.exists(os.path.join(bh.ROOT, dest)):
            blob = open(os.path.join(bh.ROOT, dest), "rb").read()
            fresh.append({"id": "makehuman-" + os.path.basename(dest).split(".")[0].lower(), "source": "makehuman", "name": name, "author": author,
                          "source_url": "https://files.makehumancommunity.org/asset_packs/ and https://github.com/makehumancommunity/mpfb2" + (" and https://www.blender.org/download/demo-files/ (Human Base Meshes)" if dest.endswith(".glb") else ""), "licence": "CC0 1.0",
                          "file_url": "built by tools/build_women.py", "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": dest})
    like = next((f for f in book["files"] if f["dest"] == "assets/anim/ual_a.res"), None)
    for n in BOOK["bodies"]:
        clips = os.path.join(bh.ROOT, "assets", "anim", f"ual_{n}.res")
        if like and os.path.exists(clips):
            blob = open(clips, "rb").read()
            fresh.append({**like, "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": f"assets/anim/ual_{n}.res"})
    ours = lambda d: d.startswith(("assets/models/characters/folk_w_", "assets/anim/ual_folk_w_")) or (d.startswith("assets/textures/people/") and os.path.basename(d).startswith(OURS))
    files = [f for f in book["files"] if not ours(f["dest"])]
    for row in fresh:
        files.insert(next((k for k, f in enumerate(files) if f["dest"].lower() > row["dest"].lower()), len(files)), row)
    book["files"] = files
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")


def pack():
    changed = 0
    for path in (p + ".import" for p in mine()):
        if not os.path.exists(path):
            continue
        text = fresh = open(path, encoding="utf8").read()
        for key, value in (("compress/mode", 2), ("compress/normal_map", 1 if "_normal." in path else 2), ("mipmaps/generate", "true"), ("detect_3d/compress_to", 0)):
            fresh = re.sub(rf"(?m)^{key}=.*$", f"{key}={value}", fresh)
        if fresh != text:
            open(path, "w", encoding="utf8", newline="\n").write(fresh)
            changed += 1
    print(f"{changed} import files changed")
