"""Armour shaped for one dressed figure, for tools/build_humans.py: a cuirass, gauntlets, greaves, a kettle helm and
a second hood, laid over the clothes that are really there. They travel hidden in the glb (nodes Fit_*) and
ArmourKit puts them on. Metres, y up, facing +z; angles are measured from the front."""
import numpy as np
from scipy.spatial import ConvexHull, cKDTree

import gear
import geom

TILE = 0.5  # metres of armour to one repeat of a sheet


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def reach(points, mid, th):
    """How far the hull of flat points (x, z) reaches from `mid` in each direction."""
    p = points - mid
    ring = p[ConvexHull(p).vertices]
    a, e = ring, np.roll(ring, -1, 0) - ring
    out = np.zeros(len(th))
    for k, t in enumerate(th):
        u = np.array([np.sin(t), np.cos(t)])
        den = e[:, 1] * u[0] - e[:, 0] * u[1]
        den = np.where(np.abs(den) < 1e-9, 1e-9, den)
        far = (a[:, 0] * e[:, 1] - a[:, 1] * e[:, 0]) / den
        on = (a[:, 0] * u[1] - a[:, 1] * u[0]) / den
        out[k] = max(far[(far > 0) & (on > -1e-6) & (on < 1 + 1e-6)], default=0.0)
    return out


def calm(r, rounds, wrap=True):
    for _ in range(rounds):
        side = (np.roll(r, 1, 1) + np.roll(r, -1, 1)) / 2 if wrap else r
        up = np.vstack([r[:1], (r[:-2] + r[2:]) / 2, r[-1:]])
        r = 0.4 * r + 0.3 * side + 0.3 * up
    return r


def shell(heap, table, ys, th, mids, low, high, rows, lip=0.007, frame=None):
    """A sheet round an axis: `table` (heights, angles) of radii; it runs from low(angle) to high(angle), and both
    edges turn in, so it has a thickness to show."""
    s = np.linspace(0, 1, rows)
    s = np.concatenate([[0], s, [1]])
    dent = np.concatenate([[-lip], [0.002], np.zeros(rows - 2), [0.002], [-lip]])
    y = low[None] + s[:, None] * (high - low)[None]
    pos = np.clip((y - ys[0]) / (ys[-1] - ys[0]) * (len(ys) - 1), 0, len(ys) - 1.001)
    i, f = pos.astype(int), pos % 1
    col = np.arange(len(th))[None]
    r = table[i, col] * (1 - f) + table[i + 1, col] * f + dent[:, None]
    m = mids[i] * (1 - f[..., None]) + mids[i + 1] * f[..., None]
    p = np.stack([m[..., 0] + r * np.sin(th), y, m[..., 1] + r * np.cos(th)], -1)
    if frame is not None:
        p = frame(p)
    heap.grid(p, np.stack([np.tile(th * table.mean() / TILE, (len(s), 1)), y / TILE], -1))


def table_of(points, ys, th, mids, slab, margin):
    rows = []
    for y, m in zip(ys, mids):
        k = np.abs(points[:, 1] - y) < slab
        rows.append(reach(points[k][:, [0, 2]], m, th))
    return np.array(rows) + margin


def cuirass(robe, straps, spec):
    heap = gear.Heap()
    main = np.argsort(-np.bincount(robe.piece[robe.tris[:, 0]]))
    used = np.zeros(len(robe.verts), bool)
    used[robe.tris] = True
    trunk = used & (robe.piece == main[0])
    cape = used & (np.abs(robe.verts[:, 0]) < 0.17) & (robe.verts[:, 1] > 1.36) & ((robe.piece == main[0]) | (robe.verts[:, 1] > 1.385))
    strap = straps[(np.abs(straps[:, 0]) < 0.19) & (straps[:, 1] > spec["low"])]
    pts = np.concatenate([robe.verts[trunk & (robe.verts[:, 1] < 1.37)], robe.verts[cape], strap])
    th = np.linspace(-np.pi, np.pi, 49)
    ys = np.linspace(spec["low"] - 0.01, spec["top"] + 0.02, 20)
    mids = np.array([[0.0, pts[np.abs(pts[:, 1] - y) < 0.02][:, 2].mean()] for y in ys])
    mids[:, 1] = np.polyval(np.polyfit(ys, mids[:, 1], 2), ys)
    t = calm(table_of(pts, ys, th, mids, 0.022, 0.015), 5)
    a = np.abs(th)
    high = 1.355 + (spec["top"] - 1.355) * np.maximum(ease(1.25, 0.60, a), ease(2.0, 2.55, a))
    high -= 0.028 * ease(0.42, 0.0, a)  # the neck
    low = spec["low"] + 0.018 * np.cos(2 * th)
    t[:3] += np.array([0.012, 0.006, 0.002])[:, None]
    # a ridge down the breast, which is what tells plate from a barrel
    t += 0.010 * np.exp(-(th / 0.16) ** 2)[None] * ease(1.10, 1.30, ys)[:, None]
    shell(heap, t, ys, th, mids, low, high, 15)
    for x in (-0.118, 0.118):  # over the shoulders
        near = np.concatenate([robe.verts[used & (np.abs(robe.verts[:, 0] - x) < 0.03) & (robe.verts[:, 1] > 1.40)], straps[np.abs(straps[:, 0] - x) < 0.03]])
        mid = np.array([1.44, near[:, 2].mean()])
        ang = np.linspace(-1.42, 1.42, 15)
        rel = near[:, 1:] - mid
        far, at = np.hypot(rel[:, 0], rel[:, 1]), np.arctan2(rel[:, 1], rel[:, 0])
        r = np.array([far[np.abs(at - q) < 0.2].max(initial=0.05) for q in ang])
        for _ in range(4):
            r = np.maximum(r, np.convolve(np.pad(r, 1, "edge"), [0.25, 0.5, 0.25], "valid"))
        r += 0.006
        path = np.stack([np.full(15, x), mid[0] + r * np.cos(ang), mid[1] + r * np.sin(ang)], 1)
        out = np.stack([np.zeros(15), np.cos(ang), np.sin(ang)], 1)
        w = np.array([0.027, 0, 0])
        rows = np.stack([path + w * k + out * h for k, h in ((-1, -0.004), (-0.94, 0.003), (0, 0.005), (0.94, 0.003), (1, -0.004))])
        heap.grid(rows, np.stack([np.tile(ang * 0.12 / TILE, (5, 1)), np.tile(np.linspace(0, 0.1, 5)[:, None], (1, 15))], -1))
    pick = np.nonzero(used & (trunk | cape))[0]
    p = np.concatenate(heap.v)
    return heap, robe.weights[pick[cKDTree(robe.verts[pick]).query(p, k=6)[1]]].mean(1)


def limb(el, wr):
    ln = np.linalg.norm(wr - el)
    ax = (wr - el) / ln
    ahead = np.array([0.0, 0.0, 1.0]) - ax * ax[2]
    ahead /= np.linalg.norm(ahead)
    side = np.cross(ax, ahead)
    into = lambda v: np.stack([(v - el) @ side, (v - el) @ ax, (v - el) @ ahead], -1)
    back = lambda p: el + p[..., :1] * side + p[..., 1:2] * ax + p[..., 2:] * ahead
    return ln, into, back


def gauntlets(body, robe, straps, hand, weights_of, spec):
    heap, w = gear.Heap(), []
    v, n, t, hw = hand  # the bare hand, cut out of the skin: a glove is that, a little bigger
    heap.v.append(v + n * 0.0028)
    heap.u.append(np.stack([v[:, 0] + v[:, 2], v[:, 1]], 1) / TILE)
    heap.t.append(t)
    heap.n = len(v)
    w.append(hw)
    th = np.linspace(-np.pi, np.pi, 25)
    for s, sign in (("L", 1), ("R", -1)):
        ln, into, back = limb(body.joints[f"LowerArm.{s}"], body.joints[f"Wrist.{s}"])
        near = np.concatenate([robe.verts, straps])
        p = into(near[(near[:, 0] * sign > 0.25) & (near[:, 1] > 1.0)])
        p = p[np.hypot(p[:, 0], p[:, 2]) < 0.09]
        ys = np.linspace(0.36, 0.97, 9) * ln
        mids = np.array([p[np.abs(p[:, 1] - y) < 0.03][:, [0, 2]].mean(0) for y in ys])
        tb = calm(table_of(p, ys, th, mids, 0.03, 0.004), 4)
        tb += (0.020 * ease(0.62, 0.36, ys / ln))[:, None]
        k = heap.n
        shell(heap, tb, ys, th, mids, np.full(25, ys[0]), np.full(25, ys[-1]), 9, frame=back)
        w.append(weights_of(np.concatenate(heap.v)[k:]))
    return heap, np.concatenate(w)


def greaves(body, parts, bones, spec):
    heap, w = gear.Heap(), []
    th = np.linspace(-np.pi, np.pi, 29)
    for s, sign in (("L", 1), ("R", -1)):
        ln, into, back = limb(body.joints[f"LowerLeg.{s}"], body.joints[f"Foot.{s}"])
        p = into(parts[parts[:, 0] * sign > 0.0])
        ys = np.linspace(0.0, 0.80, 12) * ln
        mids = np.array([p[np.abs(p[:, 1] - y) < 0.03][:, [0, 2]].mean(0) for y in ys])
        tb = calm(table_of(p, ys, th, mids, 0.03, 0.007), 5)
        tb += 0.007 * np.exp(-(th / 0.22) ** 2)[None]
        a = np.abs(th)
        low = (0.10 + 0.13 * ease(0.5, 1.5, a)) * ln  # higher over the knee in front
        k = heap.n
        shell(heap, tb, ys, th, mids, low, np.full(29, 0.78 * ln), 10, frame=back)
        x = np.zeros((heap.n - k, len(bones)))
        x[:, bones.index(f"LowerLeg.{s}")] = 1
        w.append(x)
    return heap, np.concatenate(w)


def helm(hood, bones):
    """A kettle hat over the hood."""
    heap = gear.Heap()
    v = hood.verts[np.unique(hood.tris)]
    top = v[:, 1].max()
    rim = top - 0.105
    k = v[:, 1] > rim - 0.01
    mid = np.array([0.0, (v[k][:, 2].max() + v[k][:, 2].min()) / 2])
    th = np.linspace(-np.pi, np.pi, 41)
    base = reach(v[k][:, [0, 2]], mid, th) + 0.013
    for _ in range(6):
        base = 0.5 * base + 0.25 * (np.roll(base[:-1], 1)[np.r_[0:40, 0]] + np.roll(base[:-1], -1)[np.r_[0:40, 0]])
    a = np.linspace(0, np.pi / 2, 11)
    ring = [(1.0 + 0.36, -0.020), (1.0 + 0.40, -0.016), (1.0 + 0.36, -0.011), (1.17, 0.0), (1.03, 0.008)]
    ring += [(max(np.cos(q), 0.0) ** 0.62, 0.012 + np.sin(q) * (top + 0.016 - rim - 0.012)) for q in a]
    rows, u = [], []
    for f, y in ring:
        r = base * f
        rows.append(np.stack([mid[0] + r * np.sin(th), np.full(41, rim + y), mid[1] + r * np.cos(th)], 1))
        u.append(np.stack([th * 0.12 / TILE, np.full(41, (y - f * 0.1) / TILE)], 1))
    heap.grid(np.stack(rows), np.stack(u))
    w = np.zeros((heap.n, len(bones)))
    w[:, bones.index("Head")] = 1
    return heap, w


def finish(heap, w):
    """-> verts, tris, uvs, weights with the faces turned outwards."""
    v, u, out = np.concatenate(heap.v), np.concatenate(heap.u), []
    at = 0
    for p, t in zip(heap.v, heap.t):
        c = v[t].mean(1)
        n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        axis = p.mean(0)
        flip = (n * (c - axis)).sum() < 0
        out.append(t[:, ::-1] if flip else t)
        at += len(p)
    return v, np.concatenate(out), u, w


def make(body, cloth, chunks, bones, spec):
    """name -> (verts, tris, uvs, weights)"""
    robe, straps, skin = cloth["Robe"], chunks["Straps"], chunks["Skin"]
    sv = straps.verts[straps.weights[:, bones.index("Body")] < 0.99]
    tree = cKDTree(np.concatenate([robe.verts[np.unique(robe.tris)]]))
    rw = robe.weights[np.unique(robe.tris)]
    nearest = lambda p: rw[tree.query(p)[1]]
    hand = np.zeros(len(skin.verts), bool)
    fingers = [k for k, n in enumerate(bones) if n[:-2].rstrip("1234") in ("Index", "Middle", "Ring", "Pinky", "Thumb", "Wrist")]
    hand[skin.weights[:, fingers].sum(1) > 0.3] = True
    keep = hand[skin.tris].all(1)
    ix, t = geom.compact(skin.tris[keep], len(skin.verts))
    legs = np.concatenate([cloth["Boots"].verts, cloth["Trousers"].verts[np.unique(cloth["Trousers"].tris)]])
    hood = chunks["Hood"]
    out = {
        "Fit_chest": finish(*cuirass(robe, sv, spec)),
        "Fit_hands": finish(*gauntlets(body, robe, sv, (skin.verts[ix], skin.normals[ix], t, skin.weights[ix]), nearest, spec)),
        "Fit_legs": finish(*greaves(body, legs, bones, spec)),
        "Fit_head_iron": finish(*helm(hood, bones)),
        "Fit_head": (hood.verts + hood.normals * 0.0045, hood.tris, np.stack([hood.verts[:, 0] + hood.verts[:, 2], hood.verts[:, 1]], 1) / TILE, hood.weights),
    }
    return out


# ---- the sheets: grey, so that the item's own colour decides

def plate(n=512):
    broad, mid, fine = gear.noise(n, 4, 11), gear.noise(n, 14, 12), gear.noise(n, 130, 13)
    dents = gear.noise(n, 9, 14)
    scratch = np.zeros((n, n))
    rng = np.random.default_rng(6)
    for _ in range(150):
        x, y, a, ln = rng.random() * n, rng.random() * n, rng.random() * np.pi, rng.integers(12, 90)
        q = np.arange(ln)
        scratch[(y + np.sin(a) * q).astype(int) % n, (x + np.cos(a) * q).astype(int) % n] = rng.random()
    rust = np.clip((broad * 0.6 + mid * 0.7 + fine * 0.25 - 0.75) * 1.2, 0, 1)
    tone = 0.62 + 0.05 * broad + 0.05 * mid + 0.03 * fine + 0.14 * scratch
    col = tone[..., None] * np.array([1.0, 0.985, 0.95])
    col = col * (1 - rust[..., None]) + rust[..., None] * np.array([0.42, 0.27, 0.17]) * (1 + 0.2 * fine)[..., None]
    return np.clip(col, 0, 1), dents * 0.9 + rust * 0.4 - scratch * 0.5 + fine * 0.06, np.clip(0.40 + 0.35 * rust + 0.05 * mid - 0.05 * scratch, 0.25, 0.95), 0.92 * (1 - rust)


def hide(n=512):
    big = gear.noise(n, 5, 21)
    grain = gear.noise(n, 60, 22) * 0.25 + gear.noise(n, 26, 23) * 0.4
    crease = np.exp(-(gear.noise(n, 10, 24) / 0.09) ** 2)
    tone = np.clip(0.66 * (1 + 0.14 * big + 0.10 * grain - 0.25 * crease), 0, 1)
    return tone[..., None] * np.array([1.0, 0.97, 0.93]), grain - crease * 0.8, np.clip(0.60 + 0.08 * big + 0.1 * crease, 0.3, 0.95), np.zeros((n, n))


def weave(n=512):
    yy, xx = np.mgrid[0:n, 0:n]
    k = 2 * np.pi * 64 / n
    over = np.sin(xx * k) * np.sin(yy * k)
    yarn = np.where(over > 0, np.abs(np.sin(xx * k)), np.abs(np.sin(yy * k)))
    slub = gear.noise(n, 40, 31)
    tone = 0.60 * (0.72 + 0.34 * yarn + 0.07 * slub + 0.06 * gear.noise(n, 5, 32))
    return np.clip(tone, 0, 1)[..., None] * np.ones(3), yarn * 0.9 + slub * 0.15, np.full((n, n), 0.94), np.zeros((n, n))


SHEETS = {"Fit_chest": ("Hide", hide, 0.7), "Fit_hands": ("Plate", plate, 1.0), "Fit_legs": ("Weave", weave, 1.2), "Fit_head": ("Weave", weave, 1.2),
          "Fit_head_iron": ("Plate", plate, 1.0), "Fit_cloak": ("Weave", weave, 1.2)}
