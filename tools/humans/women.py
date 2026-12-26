"""The chest of the women of tools/build_women.py: every piece of data/dresses.json, cut on one body. A piece is a list of
(Piece, sheet), nearly always one. What the packs have sewn well is taken from them (trousers, boots, mail, hood, hair),
the rest comes from cuts.py, skirts.py and extras.py. Metres, y up, facing +z, on the wanderer's heights."""
import copy
import json
import os
import types

import build_folk as bf
import build_humans as bh
import cuts
import extras
import folk
import gear
import geom
import hairs
import jewels
import lined
import mantle
import mh
import numpy as np
import paint
import plate
import rig as rigs
import skirts
import tresses
import tailor
from cuts import Piece, sew
from scipy.spatial import cKDTree
from tailor import ease

PACK = ("Trousers", "Boots", "Mail", "Hood")
HAIR = {"Long": ("hair/long01", 1900), "Braid": ("hair/braid01", 1900), "Tail": ("hair/ponytail01", 1700), "Bob": ("hair/bob02", 1500), "Page": ("hair/bob01", 1500),
        "Pixie": ("hair/short04", 1200), "Short": ("hair/short02", 1500)}
CODE = ["Bun", "Crownbraid", "Afro", "Wavy", "Curly", "Curls", "Curlsoft", "Waves"]  # hair made by hairs.py
CHEST = ("Chemise", "Top_round", "Top_square", "Top_high", "Top_wrap", "Bodice", "Vestment", "Shift", "Pinafore", "Smithbib", "Tabard", "Mail", "Shawl", "Capelet")
SMOOTH = 45.0  # radians a metre; see Form.bumps
LOOKS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "women.json"), encoding="utf8"))
HEM = 0.045  # a long skirt clears the ground by this much


class Worn:
    """Pieces as plate, gear and mantle want a garment: one trunk, two sleeves."""

    def __init__(self, trunk, sleeves=()):
        every = list(trunk) + list(sleeves)
        at = np.cumsum([0] + [len(p.verts) for p in every])
        self.verts = self.skin = np.concatenate([p.verts for p in every])
        self.tris = np.concatenate([p.tris + a for p, a in zip(every, at)])
        self.weights, self.edge = np.concatenate([p.weights for p in every]), np.ones(at[-1])
        arm = np.arange(at[-1]) >= at[len(trunk)]
        self.piece = np.where(arm, np.where(self.verts[:, 0] > 0, 1, 2), 0)


def of_chunk(c):
    p = Piece(c.verts, c.tris, c.uvs, c.weights, None, np.clip(c.edge, 0, 1))
    p.normals = c.normals
    return p


def of_mesh(mesh, few=None):
    v, t, u, w, *edge = mesh
    along = v[:, 1] + np.arctan2(v[:, 0], v[:, 2]) * 0.25
    return Piece(v, t, u, w, along, np.clip(edge[0], 0, 1) if edge else None).thin(few)


def lined_mail(form, p, few):
    """Mail over a padded coat: its net made finer over the chest, laid on the evened shape there, and only then thinned."""
    p = cuts.halved(cuts.halved(p, 0.012), 0.012)
    arm = p.weights[:, [k for n, k in form.ix.items() if n.startswith(cuts.ARM)]].sum(1)
    p.verts = form.calm_chest(p.verts, 0.012, arm, sides=(2.00, 1.55))  # over a padded coat: it does not follow her side
    p.smooth()
    p.normals = form.calm_normals(p.verts, p.normals, 0.012, arm, sides=(2.00, 1.55))
    y = p.verts[:, 1] - form.bust  # the pack's own go over into the arm in steps
    on = (ease(0.22, 0.12, y) * ease(-0.24, -0.15, y) * (1 - ease(0.45, 0.85, arm)))[:, None]
    p.weights = p.weights * (1 - on) + form.nearest(p.verts) * on
    def points(q, step=0.018):  # and a hand above the breast too, where its collar bends as she sits: harness and hair leave no triangle to spare
        up = copy.copy(q)
        up.verts = q.verts - [0, 0.05, 0]
        return np.maximum(cuts.kept(q, step * 0.8), cuts.kept(up, step * 0.9))
    return lined.thinned(p, few, points, (1.0, 1.04, 1.08), lined.asked(form))


def opened(mesh, few):
    """A kerchief knows how far it is to the oval of the face: the cut is made here, for the dresses' shader makes none."""
    p = of_mesh(mesh)
    # both sides of the line are measured alike: with one fixed number inside it, the cut ran in steps from cell to cell
    a, tris = cuts.clip({"v": p.verts, "u": p.uvs, "w": p.weights, "l": p.along, "d": p.dist}, p.tris, np.clip(p.dist - 0.0005, -0.02, 0.02))
    a["d"] = np.maximum(a["d"], 0.0005)
    return Piece(a["v"], tris, a["u"], a["w"], a["l"], a["d"]).thin(few)


def hung_cloak(mesh, few):
    """mantle.make() knows how far its open sides are; its hem is where it ends."""
    p = of_mesh(mesh)
    p.dist = np.clip(np.minimum(np.where(p.dist < 0.99, p.dist - 0.03, 1.0), p.verts[:, 1] - p.verts[:, 1].min()), 0, 1)
    return p.thin(few)


def figure(base, bones, spec, model):
    """The body bent to the wanderer's heights, its garments from the packs, and the dummy to cut on."""
    detail = dict(spec["shape"].get("detail", {}))
    for t, much in LOOKS["model"].items():
        detail[t] = detail.get(t, 0.0) + much
    spec = {**spec, "shape": {**spec["shape"], "detail": detail}}
    parts = {n: {"from": folk.CUTS[n][0], **folk.CUTS[n][1]} for n in PACK}
    parts |= {n: {"from": h[0]} for n, h in HAIR.items()}
    parts |= {n: {"from": f[0] % spec["brows"] if "%s" in f[0] else f[0]} for n, f in folk.FACE.items()}
    body = bh.Body(base, {"shape": spec["shape"], "stature": spec["stature"], "keep": {}, "parts": parts})
    own = dict(body.joints)
    frame = folk.Frame(own, body.verts[:13380, 1].max(), model.joints, model.verts[:13380, 1].max())
    body.verts = frame.bend(body.verts)
    body.fits = {n: frame.bend(v) for n, v in body.fits.items()}
    body.joints = {n: frame.bend(p[None])[0] for n, p in own.items()}
    body.weights = rigs.spread(base, bones, body.joints, base.weights, body.verts[:, 1])
    cloth = {n: tailor.alter(tailor.Cloth(g, body.fits[n], body.verts, body.weights), parts[n], body.joints, bones) for n, g in body.clothes.items()}
    body.faces = faces(base, body, frame)
    form = cuts.Form(base, body, body.weights, bones)
    form.lined_chest = True  # cloth over her breast goes along as one stiff cup (cuts.one_chest)
    form.frame = frame  # her own metres, in which the game draws and moves her (lined.moved)
    return body, own, frame, cloth, form


def faces(base, body, frame):
    """The shapes of face this body can take on: {name: (points, how far each goes, how its normal turns)}, for whatever
    lies on the head. Ears, hairline and neck stay, so that hair, hats and earrings fit them all."""
    out, h = {}, body.joints["Head"]
    old = frame.back(body.verts, np.zeros_like(body.verts))[0]
    tris = mh.fan(base.body)[0]
    flat = geom.smooth_normals(body.verts, tris)
    x, y, z = body.verts.T
    stay = ease(h[2] + 0.022, h[2] + 0.058, z) * ease(h[1] + 0.128, h[1] + 0.085, y) * ease(h[1] - 0.085, h[1] - 0.060, y)
    near = np.nonzero((stay > 0) & (np.abs(x) < 0.12) & (y > h[1] - 0.1))[0]
    for name, detail in LOOKS["faces"].items():
        d = np.zeros_like(old)
        for t, much in mh.both(detail).items():
            d += base.target(t) * much * body.scale
        way = (frame.bend(old + d) - body.verts) * stay[:, None]
        turn = geom.smooth_normals(body.verts + way, tris) - flat
        fits = {n: body.clothes[n].fit(old + d * stay[:, None]) - body.clothes[n].fit(old) for n in ("Eyes", "Lashes", "Brows")}
        out[name] = (body.verts[near], way[near], turn[near], {n: (body.fits[n], frame.bend(frame.back(body.fits[n], body.fits[n] * 0)[0] + f) - body.fits[n]) for n, f in fits.items()})
    return out


def on_face(shape, name, p):
    """-> how far the points of a piece go, how its normals turn."""
    at, way, turn, fits = shape
    at, way, turn = (*fits[name], None) if name in fits else (at, way, turn)
    far, k = cKDTree(at).query(p.verts, k=4)
    w = 1 / (far + 1e-5) ** 2
    w /= w.sum(1, keepdims=True)
    go = (way[k] * w[..., None]).sum(1) * ease(0.030, 0.012, far[:, 0])[:, None]
    return go, go * 0 if turn is None else (turn[k] * w[..., None]).sum(1) * ease(0.030, 0.012, far[:, 0])[:, None]


def skin(form, few):
    """Head, neck and what a neckline shows below it, the arms from under a short sleeve down, the hands."""
    body, base = form.body, form.base
    s, _ = form.limb(form.v)
    head = form.w[:, form.ix["Head"]] + form.w[:, form.ix["Neck"]]
    show = (head > 0.12) | ((form.v[:, 1] > np.where(form.v[:, 2] > 0.02, 1.352 + 0.9 * np.clip(np.abs(form.v[:, 0]) - 0.03, 0, 0.12), 1.44)) & (form.armhole < 0.62)) | ((form.armhole > 0.5) & (s > 0.42))
    show = np.concatenate([show, np.zeros(len(body.verts) - len(show), bool)])
    mouth = lambda f: (lambda uv: uv[0] > 0.75 and uv[1] < 0.14)(base.uvs[f[2]].mean(0))
    tris, tuv = mh.fan([f for f in base.body if all(show[i] for i in f[1]) and not mouth(f)])
    face = np.clip(body.weights[:, form.ix["Head"]], 0, 1) * (body.verts[:, 2] > body.joints["Head"][2] + 0.02) * 2
    normals = geom.smooth_normals(body.verts, mh.fan(base.body)[0])
    return bh.Chunk(body.verts, tris, base.uvs, tuv, body.weights, normals).thin_out(few, face)


def folded(uvs, tuv):
    """Left leg, left foot and the left half of the waist are painted once, with the right ones."""
    uvs, mid = uvs.copy(), np.zeros((len(uvs), 2))
    mid[tuv.ravel()] = np.repeat(uvs[tuv].mean(1), 3, 0)
    leg = (mid[:, 0] > 0.3805) & (mid[:, 0] < 0.65) & (mid[:, 1] < 0.655)
    foot = (mid[:, 0] > 0.198) & (mid[:, 0] < 0.37) & (mid[:, 1] < 0.178)
    uvs[leg, 0], uvs[foot, 0] = 0.761 - uvs[leg, 0], 0.389 - uvs[foot, 0]
    return uvs


def free(form):
    """What short sleeves, short skirts and a short top leave free, for clothes that ask for it: Legs, Waist, Arms.
    Breast and lap are never among it: no such mesh is made, so nobody can be undressed."""
    v, (s, _) = form.v, form.limb(form.v)
    share = lambda *names: form.w[:, [k for n, k in form.ix.items() if n.startswith(names)]].sum(1)
    legs = (share("UpperLeg", "LowerLeg", "Foot", "PT") > 0.4) & (v[:, 1] < 0.905)
    waist = (v[:, 1] > 0.975) & (v[:, 1] < form.bust - 0.085) & (form.arm < 0.3) & (share("LowerArm", "Wrist") < 0.1)
    arms = ((v[:, 1] > np.where(v[:, 2] > 0.03, 1.475, 1.40)) & (v[:, 1] < 1.66) & (form.armhole < 0.7)) | ((form.armhole > 0.30) & (s < 0.62))
    return legs, waist, arms


def bared(form, show, few):
    base = form.base
    tris, tuv = mh.fan([f for f in base.body if all(i < len(show) and show[i] for i in f[1])])
    uvs = folded(base.uvs, tuv) if form.v[show, 1].min() < 1.2 else base.uvs
    return bh.Chunk(form.body.verts, tris, uvs, tuv, form.body.weights, geom.smooth_normals(form.body.verts, mh.fan(base.body)[0])).thin_out(few)


def together(chunks):
    """Tucked pieces of skin as the one the sheets are painted on."""
    out, at, places = types.SimpleNamespace(tucked=True), 0, 0
    tris, place = [], []
    for c in chunks:
        tris.append(c.tris + at), place.append(c.place + places)
        at, places = at + len(c.verts), places + c.place.max() + 1
    out.tris, out.place = np.concatenate(tris), np.concatenate(place)
    for k in ("verts", "normals", "uvs", "weights"):
        setattr(out, k, np.concatenate([getattr(c, k) for c in chunks]))
    return out


def hung_sleeve(form, start, drop, few_rows=9, out=0.022, close=1.93):
    """A bell or trailing sleeve: a tube to the elbow whose under side then falls away. `drop(s)`: how far, in metres."""
    pieces = []
    for side, sign in (("L", 1), ("R", -1)):
        a, b, c = (form.joints[f"{n}.{side}"] for n in ("UpperArm", "LowerArm", "Wrist"))
        at = lambda s: a + (b - a) * s if s <= 1 else b + (c - b) * (s - 1)
        here = form.v[(form.v[:, 0] * sign > 0) & (form.arm > 0.3)]
        s_of, _ = form.limb(here)
        ss = np.concatenate([np.linspace(start, 1.0, 3), np.linspace(1.0, close, few_rows)[1:]])
        q = np.concatenate([np.linspace(-0.5, 0.5, 11) * np.pi, np.array([0.60, 0.72, 0.86, 1.0, 1.14, 1.28, 1.40]) * np.pi])
        q = np.concatenate([q, [1.5 * np.pi]])
        grid, hang, anchor, run = [], [], [], 0.0
        for s in ss:
            axis = (b - a) if s < 1 else (c - b)
            axis = axis / np.linalg.norm(axis)
            if 0.8 < s < 1.2:
                axis = (b - a) / np.linalg.norm(b - a) * (1.2 - s) / 0.4 + (c - b) / np.linalg.norm(c - b) * (s - 0.8) / 0.4
                axis /= np.linalg.norm(axis)
            up = np.array([0, 1.0, 0]) - axis * axis[1]
            up /= np.linalg.norm(up)
            across = np.cross(axis, up)
            mid = at(s)
            near = here[np.abs(s_of - s) < 0.09] - mid
            r = np.percentile(np.hypot(near @ up, near @ across), 85) + out + 0.012 * ease(0.9, 1.9, s) - 0.020 * ease(0.98, start, s)
            ring = mid + r * (np.cos(q)[:, None] * up + np.sin(q)[:, None] * across)
            d = drop(s)
            deep = np.where(np.cos(q) < 0, np.clip(-np.cos(q), 0, 1) ** 0.8, 0.0) * d
            narrow = 1 - 0.45 * np.clip(-np.cos(q), 0, 1) * ease(0.02, 0.15, d)
            flat = mid + r * (np.cos(q)[:, None] * up + (np.sin(q) * narrow)[:, None] * across)
            flat = np.where((np.cos(q) < 0)[:, None], flat, ring)
            wave = 0.010 * ease(0.05, 0.4, d) * np.sin(s * 21 + q * 2)
            p = flat - np.array([0, 1.0, 0]) * deep[:, None] + across * (wave * (deep > 0))[:, None]
            grid.append(p), hang.append(p - flat), anchor.append(np.repeat(mid[None], len(q), 0))
        g, h = np.array(grid), np.array(hang)
        along = np.concatenate([np.zeros((1, len(q))), np.cumsum(np.linalg.norm(np.diff(g, axis=0), axis=2), 0)])
        girth = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(g[-1], axis=0), axis=1))])
        w = form.nearest(np.array(anchor).reshape(-1, 3), False, 24)
        p = extras.grid(g, np.stack([np.tile(girth * 0.8, (len(ss), 1)), -along], -1) / cuts.TILE, w, np.tile(girth, (len(ss), 1)), along[-1:] - along, h, flip=True)
        pieces.append(p)
    return sew(*pieces)


def outward(p):
    """Turns a piece inside out if it is."""
    n = np.cross(p.verts[p.tris[:, 1]] - p.verts[p.tris[:, 0]], p.verts[p.tris[:, 2]] - p.verts[p.tris[:, 0]])
    c = p.verts[p.tris].mean(1)
    if (n * (c - [0, c[:, 1].mean(), 0]) * [1, 0, 1]).sum() < 0:
        p.tris = p.tris[:, ::-1]
        p.smooth()
    return p


def apron(form, radius, hem, half, bib, few=700, lift=0.010):
    """In front of a skirt, with a bib up to `bib` and two bands over the shoulders."""
    w = form.waist
    low = skirts.panel(form, radius, half, w + 0.004, hem, 17, 7, 3, lift, round_=0.0)
    parts = [low, extras.band(form, w - 0.016, w + 0.016, 0.026, rows=3)]
    if bib:
        p = form.draped(0.021, 14)
        wide = lambda y: 0.131
        d = np.minimum(bib - p[:, 1], wide(p[:, 1]) - np.abs(p[:, 0]))
        d = np.where(form.v[:, 2] > form.middle(form.v[:, 1]), d, -1)
        front = cuts.torso_piece(form, p, form.tris, [d, p[:, 1] - w], p[:, 1] + p[:, 0])
        arm = front.weights[:, [k for n, k in form.ix.items() if n.startswith(cuts.ARM)]].sum(1)
        front.normals = form.calm_normals(front.verts, front.normals, 0.021, arm, sides=(1.80, 1.30))  # its net is too wide to be round by itself
        parts.append(front)
        for s in (1, -1):
            mid = np.array([1.40, form.middle(1.40)])
            q = np.linspace(np.arctan2(0.09, bib - 0.02 - mid[0]), -2.45, 19)
            g = []
            for x in (s * 0.118 - 0.013, s * 0.118 + 0.013):  # either edge lies on the shoulder where it is: that slopes
                v = form.v[(np.abs(form.v[:, 0] - x) < 0.009) & (form.v[:, 1] < 1.64) & (form.v[:, 1] > 1.2)]
                rel = v[:, 1:] - mid
                at, far = np.arctan2(rel[:, 1], rel[:, 0]), np.hypot(rel[:, 0], rel[:, 1])
                r = np.array([far[np.abs(at - a) < 0.13].max(initial=0.10) for a in q])
                r = np.maximum(r, np.convolve(np.pad(r, 2, "edge"), np.ones(5) / 5, "valid")) + 0.0125 - 0.0045 * np.exp(-((q - 0.0) / 0.35) ** 2)
                g.append(np.stack([np.full(19, x), mid[0] + r * np.cos(q), mid[1] + r * np.sin(q)], 1))
            g = np.stack(g)
            parts.append(extras.grid(g, np.stack([np.tile([[0.0], [0.05]], (1, 19)), np.tile(np.linspace(0, 0.8, 19), (2, 1))], -1), form.nearest(g.reshape(-1, 3), False, 8), dist=np.ones((2, 19)), flip=True))
            if (parts[-1].normals * (parts[-1].verts - [s * 0.118, 1.40, mid[1]])).sum() < 0:
                parts[-1].tris = parts[-1].tris[:, ::-1]
                parts[-1].smooth()
    return sew(*parts)


def tabard(form, radius, few=1100):
    """Front and back of a surcoat, open at the sides, belted by nothing."""
    p = form.draped(0.024, 16)
    f, along = cuts.neckline(form, "boat")
    side = 0.150 - np.abs(p[:, 0])
    foot = form.waist - 0.02
    top = cuts.torso_piece(form, p, form.tris, [f, side, p[:, 1] - foot], np.where(side < f, p[:, 1], along), dist_to=1)
    top = lined.thinned(top, few, cuts.kept, (1.0,), lined.asked(form))
    half = lambda y: 0.150 + 0.045 * ease(form.waist, 0.6, y)
    front = skirts.panel(form, radius, half, form.waist, 0.42, 15, 8, 2, 0.012, round_=0.0)
    return sew(top, front, skirts.panel(form, radius, half, form.waist, 0.42, 15, 8, 2, 0.012, True, 0.0))


def chest(base, bones, body, cloth, form, brows, few_skin=3700):
    """-> {piece: [(Piece, sheet)]} and the bare Chunk of the skin."""
    got = {}
    add = lambda name, sheet, piece: got.__setitem__(name, [(piece, sheet)])
    bare = skin(form, few_skin)
    add("Skin", "Skin", of_chunk(bare))
    pack = {}
    for n, c in cloth.items():
        few = HAIR[n][1] if n in HAIR else folk.CUTS[n][2] if n in PACK else None
        c = bh.Chunk(c.verts, c.tris, c.uvs * folk.TILES.get(n, 1.0), c.tri_uvs, c.weights, edge=c.edge)
        pack[n] = lined_mail(form, of_chunk(c), few) if n == "Mail" else of_chunk(c.thin_out(few))
        add(n, "Hair_w_" + n.lower() if n in HAIR else folk.CUTS[n][3] if n in PACK else n, pack[n])
    skull = bare.verts[(bare.weights[:, form.ix["Head"]] > 0.9)]
    head = hairs.Round(form.v[form.w[:, form.ix["Head"]] > 0.9], body.joints["Head"])
    add("Brows", "Hair_w_" + bf.BROWS[brows].lower(), hairs.brows(got["Brows"][0][0], {"Brows": 0.0, "Brows_thin": 0.30, "Brows_old": 0.18}[bf.BROWS[brows]]))
    add("Lashes", "Lashes", hairs.lashes(got["Lashes"][0][0], got["Eyes"][0][0].verts))
    c = cloth["Long"]
    add("Wavy", "Hair_w_wavy", hairs.wavy(of_chunk(bh.Chunk(c.verts, c.tris, c.uvs, c.tri_uvs, c.weights, edge=c.edge)), head, 2100))
    for n in ("Bob", "Page"):
        hairs.swept(got[n][0][0], head)
    got["Bun"], got["Crownbraid"], got["Braid"], soft = hairs.put_up(form, got["Tail"][0], skull, head)
    got["Tail"].append((soft, "Hair_coil"))
    for n, show, most in zip(("Legs", "Waist", "Arms"), free(form), (2600, 420, 620)):
        add(n, "Skin", of_chunk(bared(form, show, most)))
    add("Afro", "Hair_w_afro", hairs.cloud(form, got["Tail"][0], skull, head))
    add("Curly", "Hair_w_afro", hairs.curly(form, got["Tail"][0], skull, head))
    for n in tresses.KINDS:
        add(n, "Hair_w_tress", tresses.tresses(form, head, n))
    w = form.waist
    # skirts
    line, r_line = skirts.skirt(form, HEM + 0.01, 0.215, 13, 0.017, 73, 1)
    full, r_full = skirts.skirt(form, HEM, 0.34, 19, 0.030, 97, 2)
    knee, r_knee = skirts.skirt(form, 0.43, 0.34, 19, 0.030, 89, 2, upper=8)
    short, r_short = skirts.skirt(form, 0.62, 0.36, 15, 0.028, 73, 3, upper=7)
    train, r_train = skirts.skirt(form, HEM - 0.008, 0.33, 17, 0.030, 97, 4, back=1.75)
    parted = skirts.open_front(form, HEM, 0.36, 17, 0.030, 81, 5, r_full, lift=0.010)
    wrapped = skirts.wrap(form, 0.23, 13, 0.018, 97, 6)
    petal = skirts.petals(form, 97, 7)
    for n, p in (("Skirt_line", line), ("Skirt_full", full), ("Skirt_knee", knee), ("Skirt_short", short), ("Skirt_train", train), ("Skirt_open", parted),
                 ("Skirt_wrap", wrapped), ("Skirt_petal", petal), ("Skirt_tier", skirts.tiers(form, HEM + 0.005, (0.86, 0.47), 97, 8))):
        add(n, "Wool", p)
    form.lay_over([line, full, knee, short, train, parted, wrapped, petal, got["Skirt_tier"][0][0]])
    # tops
    add("Chemise", "Linen", cuts.chemise(form, 2500))
    for n, kind in (("Top_round", "round"), ("Top_square", "square"), ("Top_high", "collar")):
        add(n, "Wool", cuts.top(form, kind, 0.0095, w - 0.035, 1500))
    add("Top_wrap", "Wool", cuts.wrap_top(form, 0.0095, w - 0.035, 1500))
    add("Bodice", "Suede", extras.bodice(form, 1500))
    add("Sleeve_long", "Wool", cuts.sleeve(form, 0.0068, 1.97, 1500, crumple=0.0022))
    add("Sleeve_short", "Wool", cuts.sleeve(form, 0.010, 0.66, 700, puff=lambda s: 0.014 * ease(0.2, 0.66, s)))
    add("Sleeve_puff", "Wool", cuts.sleeve(form, 0.010, 0.72, 1100, start=0.20, puff=lambda s: 0.036 * np.sin(np.pi * np.clip(s / 0.72, 0, 1)) ** 0.7, rounds=3, crumple=0.004))
    upper = lambda: cuts.sleeve(form, 0.015, 0.90, 500, cuff=False)
    add("Sleeve_bell", "Wool", sew(upper(), hung_sleeve(form, 0.74, lambda s: 0.17 * ease(1.0, 1.95, s))))
    add("Sleeve_trail", "Wool", sew(upper(), hung_sleeve(form, 0.74, lambda s: 0.56 * ease(0.95, 1.95, s), 11)))
    robe = skirts.robe(form, 0.012, HEM, 0.24, 15, 0.024, 81, 9, "vee")
    add("Vestment", "Wool", robe)
    shift = skirts.robe(form, 0.007, 0.20, 0.17, 17, 0.016, 73, 10, "scoop", few=1100, back=1.15)
    add("Shift", "Linen", sew(shift, cuts.sleeve(form, 0.010, 0.80, 700, puff=lambda s: 0.012 * ease(0.2, 0.8, s))))
    r_robe = lambda y, t: np.maximum(form.look(form.cloth, y, t) + 0.03, r_line(y, t) + 0.012)
    r_wide = lambda y, t: np.maximum(r_full(y, t), r_train(y, t))
    # legs
    add("Hose", "Yarn", cuts.hose(form, 0.0030, 1.02, 0.05, 1300))
    shoe, stocking = cuts.slippers(form, bones, 500)
    got["Slippers"] = [(shoe, "Hide"), (stocking, "Yarn")]
    # over it
    add("Pinafore", "Linen", apron(form, r_full, 0.50, lambda y: 0.155 + 0.05 * ease(w, 0.7, y), 1.385))
    add("Smithbib", "Hide", apron(form, lambda y, t: form.look(form.cloth, y, t) + 0.030, 0.52, lambda y: 0.165 + 0.02 * ease(w, 0.7, y), 1.40))
    r_mail = lambda y, t: np.maximum(form.look(form.cloth, y, t) + 0.034, np.where(y > 0.6, r_line(np.maximum(y, 0.75), t), r_line(np.full_like(y, 0.75), t)))
    add("Tabard", "Wool", tabard(form, r_mail))
    add("Girdle", "Hide", extras.girdle(form))
    add("Sash", "Silk", extras.sash(form, r_full))
    add("Cord", "Yarn", extras.rope(form, r_robe))
    add("Chain", "Gold", extras.chain(form, r_wide))
    add("Ribbons", "Silk", extras.ribbons(form, r_wide))
    add("Shawl", "Yarn", extras.shawl(form, got["Top_round"][0][0].verts))
    add("Capelet", "Wool", extras.capelet(form, got["Top_round"][0][0].verts))
    add("Fur", "Fur", extras.fur(form))
    over_hair = np.concatenate([skull, *[got[n + ""][0][0].verts[got[n][0][0].verts[:, 1] > body.joints["Head"][1] + 0.06] for n in ("Tail",)]])
    brow = body.joints["Head"][1] + 0.128
    add("Circlet", "Gold", extras.circlet(form, over_hair, brow))
    add("Veil", "Linen", extras.veil(form, over_hair, brow))
    for n, p in jewels.all_of(form, got["Top_round"][0][0], got["Brows"][0][0].verts).items():
        add(n, "Gold", p)
    # what is buckled, hung and forged
    tops, arms = got["Top_round"][0][0], got["Sleeve_long"][0][0]
    dressed = Worn([tops, line], [arms])
    strap = lambda *keys: of_mesh(gear.make(body, dressed, (), {"bones": bones, "count": 40, **{k: (w - 0.012) if k == "belt" else folk.STRAPS[k] for k in keys}}))
    add("Belt", "Straps", strap("belt").thin(600))
    add("Bracers", "Straps", strap("bracer").thin(600))
    add("Bag", "Straps", strap("strap", "bag").thin(1000))
    add("Scarf", "Linen", opened(folk.kerchief(body, bones, body.weights), 1500))
    wide = Worn([tops, full], [arms])
    hood = pack["Hood"]
    add("Cloak", "Wool", hung_cloak(mantle.make(body, wide, got["Belt"][0][0].verts, hood, bones, 0.006), 1700))
    armour(got, base, body, bones, form, pack, bare, tops, full, hood)
    ends = body.joints["Head"][1] + 0.112 + 0.012
    for n in list(HAIR) + CODE:  # hair as a hat leaves it
        out = []
        for c, sheet in got[n]:
            t = c.tris[(c.verts[c.tris][..., 1] < ends).all(1)]
            if len(t):
                used, t = geom.compact(t, len(c.verts))
                q = Piece(c.verts[used], t, c.uvs[used], c.weights[used], c.along[used], c.dist[used])
                q.normals = c.normals[used]
                out.append((q, sheet))
        got[n + "_low"] = out
    for n in ("Skirt_line", "Skirt_full", "Skirt_knee", "Skirt_short", "Skirt_train", "Skirt_open", "Skirt_wrap", "Skirt_petal", "Skirt_tier"):
        outward(got[n][0][0])
    for n in CHEST:  # nothing of the body may be read through what is worn over it
        uneven = max(form.bumps(p) for p, _ in got[n])
        if uneven > SMOOTH:
            raise SystemExit(f"{n}: small shapes over the breast, {uneven:.0f} radians a metre at {form.worst}, {SMOOTH:.0f} allowed")
    lined.prove(form, {n: [p for p, _ in got[n]] for n in CHEST})
    return got, bare


def armour(got, base, body, bones, form, pack, bare, tops, full, hood):
    mail, coat = pack["Mail"], got["Tabard"][0][0]
    trunk = bf.Trunk([mail, tops])
    breast = plate.finish(*plate.cuirass(trunk, np.array([[0.118, 1.50, 0.0], [-0.118, 1.50, 0.0]]), {"low": 1.105, "top": 1.505}))
    legs = np.concatenate([pack[n].verts for n in ("Boots", "Trousers")])
    greaves = plate.finish(*plate.greaves(body, legs, bones, {}))
    pads, arms, j = [], [], body.joints
    for s, side in (("L", 1), ("R", -1)):
        up, el = j[f"UpperArm.{s}"], j[f"LowerArm.{s}"]
        pads.append(folk.cup(up + [0.012 * side, 0.012, 0], el - up, np.array([side * 0.6, 1.0, 0.0]), 0.094, bones, {f"UpperArm.{s}": 0.55, f"Shoulder.{s}": 0.25, "Chest": 0.2}))
        arms.append(folk.tube_on(mail.verts[mail.verts[:, 0] * side > 0.1], up, el, (0.30, 0.86), 0.007, bones, f"UpperArm.{s}"))
    collar = folk.gorget(np.concatenate([trunk.verts, bare.verts[bare.verts[:, 1] > 1.42]]), bones)
    half = of_mesh(folk.join(breast, *pads, collar, greaves), 2400)
    got["Halfplate"] = [(half, "Steel")]
    fingers = [k for k, n in enumerate(bones) if n[:-2].rstrip("1234") in ("Index", "Middle", "Ring", "Pinky", "Thumb", "Wrist")]
    keep = (bare.weights[:, fingers].sum(1) > 0.3)[bare.tris].all(1)
    used, t = geom.compact(bare.tris[keep], len(bare.verts))
    robe = Worn([tops], [got["Sleeve_long"][0][0]])
    tree = cKDTree(robe.verts)
    glove = plate.finish(*plate.gauntlets(body, robe, np.zeros((0, 3)), (bare.verts[used], bare.normals[used], t, bare.weights[used]), lambda p: robe.weights[tree.query(p)[1]], {}))
    hips = Worn([mail, tops])
    got["Harness"] = [(of_mesh(folk.join(breast, *pads, collar, *arms, glove, folk.faulds(hips, bones), greaves), 3480), "Steel")]
    straps = np.concatenate([got["Belt"][0][0].verts, half.verts])
    got["Mantle"] = [(hung_cloak(mantle.make(body, Worn([tops, full, coat]), straps, hood, bones, 0.012), 1700), "Wool")]


def shades(got):
    """The baked light of every piece as it is likeliest worn, and what a hood leaves of it on the face."""
    one = lambda n: got[n][0][0]
    flat, light = lambda *names: [p for n in names for p, _ in (got[n] if n == "Skin" else got[n][:1])], {}
    trunk = flat("Skin", "Top_round", "Sleeve_long")

    def cast(names, sheds):
        jobs = {(n, k): (("Hair" if n in folk.FACE or got[n][k][1].startswith(("Hair", "Brows")) else "x"), got[n][k][0]) for n in names for k in range(len(got[n]))}
        for kind in ("Hair", "x"):
            mine = {q: p for q, (s, p) in jobs.items() if s == kind}
            if not mine:
                continue
            if kind == "Hair":
                for q, p in mine.items():
                    light[q] = paint.shade({"Hair": p}, sheds, 48)["Hair"]
            else:
                light.update(paint.shade(mine, sheds, 64))
    for n in ("Skin", "Legs", "Waist", "Arms"):  # by itself alone: no two dresses leave the same of it free
        cast([n], flat("Skin", "Legs", "Waist", "Arms"))
    cast(["Hose", "Slippers", "Boots", "Trousers"], trunk + flat("Skirt_short", "Boots"))
    long = [n for n in got if n.startswith("Skirt_")]
    for n in long + ["Vestment", "Shift", "Cloak", "Mantle", "Tabard", "Veil", "Hood", "Mail", "Halfplate", "Harness", "Chemise", "Sleeve_bell", "Sleeve_trail"]:
        cast([n], flat("Skin", "Top_round") + [one(n)])
    cast(["Bodice"], flat("Skin", "Chemise", "Bodice", "Skirt_line"))
    rest = [n for n in got if (n, 0) not in light]
    cast([n for n in rest if n in folk.FACE or n.split("_")[0] in list(HAIR) + CODE], trunk)
    cast([n for n in rest if (n, 0) not in light], trunk + flat("Skirt_line"))
    return light
