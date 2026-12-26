"""The skin of the women seen close (tools/build_heroes.py): the finest level of the sculpt baked to a normal map, and what is
where on a face and a body, painted from the place it has on the plain figure. One set of sheets serves every one of them:
    Hero_head_paint / Hero_body_paint   R uneven tone (0.5: none), G lips / nails, B redness, A freckles and small marks
    Hero_head_form / Hero_body_form     R the dark of lids and lash line, G scalp, B hollows (ambient light), A roughness
    Hero_head_normal / Hero_body_normal    Hero_micro_normal: pores and fine lines, tiled    Hero_brows: one brow a row
Her own colours are numbers of scripts/systems/hero_skin.gdshader."""
import geom
import numpy as np
import realistic
from heroine import Head, mm
from PIL import Image
from scipy import ndimage as nd
from tailor import ease

HEAD = ("face", "ear", "lids", "mouth_low", "mouth_up")
SIZE = {"head": (4096, 2048), "body": (2048, 2048)}
WEIGHT = {"face": 1.0, "ear": 0.85, "lids": 0.55, "mouth_low": 0.4, "mouth_up": 0.4, "palm": 0.85, "back_hand": 1.0, "wrist": 0.8, "arm": 0.95, "foot": 0.7, "thigh": 0.8, "thigh_back": 0.7,
          "shin": 0.75, "shin_back": 0.65, "ankle": 0.6, "ankle_back": 0.5, "breast": 0.6, "back": 0.5, "lap": 0.2, "seat": 0.2}
PAD = 10


def charts(m, part):
    """The islands apart, each side for itself: -> chart of every face, [(name, low corner, size)]."""
    side = np.array([1 if m.v[m.vi[s:s + t], 0].mean() > 0 else -1 for s, t in zip(m.start, m.total)])
    of, rows = np.zeros(len(m.start), int), []
    for name in WEIGHT:
        for s in (1, -1):
            k = (part == name) & (side == s)
            uv = m.uv[np.repeat(k, m.total)]
            of[k] = len(rows)
            rows.append((name, uv.min(0), np.ptp(uv, 0)))
    return of, rows


def pack(rows, names, size):
    """Shelves: -> {chart: (x, y, pixels per unit)}; left and right limbs lie on the same place where they are mirror images."""
    todo, twin = [], {}
    for k, (name, low, wide) in enumerate(rows):
        if name in names:
            if k % 2 and name not in ("face",) and np.abs(wide - rows[k - 1][2]).max() < 0.004:
                twin[k] = k - 1
            else:
                todo.append(k)
    todo.sort(key=lambda k: -rows[k][2][1] * WEIGHT[rows[k][0]])
    for much in np.geomspace(6000, 300, 300):
        x = y = high = 0
        out = {}
        for k in todo:
            w, h = (rows[k][2] * WEIGHT[rows[k][0]] * much + 2 * PAD).astype(int) + 1
            if x + w > size[0]:
                x, y, high = 0, y + high, 0
            if x + w > size[0] or y + h > size[1]:
                break
            out[k] = (x + PAD, y + PAD, WEIGHT[rows[k][0]] * much)
            x, high = x + w, max(high, h)
        else:
            return {**out, **{k: out[t] for k, t in twin.items()}}, set(twin)
    raise SystemExit("the skin does not fit its sheet")


def laid(m, part, plan):
    """uv of every corner in its sheet, 0..1, v down; which sheet a face is on."""
    of, rows = charts(m, part)
    uv, on = np.zeros_like(m.uv), np.isin(part, HEAD)
    c = np.repeat(of, m.total)
    for k, (name, low, _wide) in enumerate(rows):
        x, y, s = plan[k]
        here = c == k
        uv[here] = ((m.uv[here] - plan["low"][k]) * s + [x, y]) / SIZE["head" if name in HEAD else "body"]
    return uv, on


def plan_of(m, part):
    _, rows = charts(m, part)
    (a, twins), (b, more) = pack(rows, HEAD, SIZE["head"]), pack(rows, [n for n in WEIGHT if n not in HEAD], SIZE["body"])
    plan = {**a, **b, "twins": twins | more}
    plan["low"] = [r[1] for r in rows]
    return plan


def raster(px, tris, size):
    """-> for every pixel the triangle over it (-1: none) and the weights of its corners."""
    of = np.full(size[0] * size[1], -1, np.int32)
    bary = np.zeros((size[0] * size[1], 2), np.float32)
    q = px[tris]
    lo = np.floor(q.min(1) - 0.5).astype(int)
    span = (np.ceil(q.max(1) + 0.5).astype(int) - lo).max(1) + 1
    e, f = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
    det = e[:, 0] * f[:, 1] - e[:, 1] * f[:, 0]
    ok = np.abs(det) > 1e-9
    was = 0
    for n in (3, 4, 6, 8, 12, 16, 24, 32, 48, 64, 96, 160, 320, 640):
        rows = np.nonzero(ok & (span <= n) & (span > was))[0]
        was = n
        yy, xx = (a.ravel() for a in np.mgrid[0:n, 0:n])
        for at in range(0, len(rows), max(1, 6_000_000 // (n * n))):
            r = rows[at:at + max(1, 6_000_000 // (n * n))]
            x, y = lo[r, 0, None] + xx, lo[r, 1, None] + yy
            dx, dy = x + 0.5 - q[r, 0, 0, None], y + 0.5 - q[r, 0, 1, None]
            a = (dx * f[r, 1, None] - dy * f[r, 0, None]) / det[r, None]
            b = (dy * e[r, 0, None] - dx * e[r, 1, None]) / det[r, None]
            m = (a > -0.02) & (b > -0.02) & (a + b < 1.02) & (x >= 0) & (y >= 0) & (x < size[0]) & (y < size[1])
            i = (y * size[0] + x)[m]
            of[i] = np.broadcast_to(r[:, None], m.shape)[m]
            bary[i, 0], bary[i, 1] = a[m], b[m]
    return of, bary


def spread(a, there, size):
    """Every pixel beside an island takes the nearest one of it."""
    k = nd.distance_transform_edt(~there.reshape(size[1], size[0]), return_distances=False, return_indices=True)
    return a.reshape(size[1], size[0], -1)[k[0], k[1]]


def noise(p, scale, seed):
    """Soft blotches of the size `scale` (mm) in space, about -1..1."""
    rng = np.random.default_rng(seed)
    g = nd.gaussian_filter(rng.normal(0, 1, (48, 48, 48)), 0.8, mode="wrap")
    g /= g.std() * 1.8
    q = (p / scale * 2) % 48
    return nd.map_coordinates(g, q.T, order=1, mode="grid-wrap").astype("f4")


def tangent_frame(v, n, uv, tris):
    e1, e2 = v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]]
    return e1, e2


def bake(sheet, plan, low, low_part, fine, fine_part, show, low_t):
    """Normals of the fine sculpt as the coarse one sees them. low_t: (normals, tangents, side) per corner of `low`'s triangles."""
    size = SIZE[sheet]
    uv, on = laid(low, low_part, plan)
    first = lambda m, part: ~np.isin(charts(m, part)[0], list(plan["twins"]))[m.face_of]  # a mirrored limb is painted once
    pick = np.nonzero((on[low.face_of] == (sheet == "head")) & show & first(low, low_part))[0]
    of, bary = raster(uv[low.corners[pick]].reshape(-1, 2) * size, np.arange(len(pick) * 3).reshape(-1, 3), size)
    there = of >= 0
    t, b = pick[of[there]], bary[there]
    mix = lambda a: a[t, 0] * (1 - b.sum(1))[:, None] + a[t, 1] * b[:, :1] + a[t, 2] * b[:, 1:]
    fuv, fon = laid(fine, fine_part, plan)
    # only what lies under a triangle that is seen
    fpick = np.nonzero((fon[fine.face_of] == (sheet == "head")) & first(fine, fine_part))[0]
    seen = nd.binary_dilation(there.reshape(size[1], size[0]), iterations=3)
    mid = (fuv[fine.corners[fpick]].mean(1) * size).astype(int)
    fpick = fpick[seen[np.clip(mid[:, 1], 0, size[1] - 1), np.clip(mid[:, 0], 0, size[0] - 1)]]
    fof, fb = raster(fuv[fine.corners[fpick]].reshape(-1, 2) * size, np.arange(len(fpick) * 3).reshape(-1, 3), size)
    hit = fof[there] >= 0
    fn = fine.normals()[fine.tris]
    r, fb = fpick[np.maximum(fof[there], 0)], fb[there]
    n = fn[r, 0] * (1 - fb.sum(1))[:, None] + fn[r, 1] * fb[:, :1] + fn[r, 2] * fb[:, 1:]
    nor, tan, side = low_t
    n0, t0 = realistic.unit(mix(nor)), mix(tan)
    bi = np.cross(n0, t0) * mix(side[..., None])
    out = np.stack([(n * t0).sum(1), (n * bi).sum(1), (n * n0).sum(1)], 1)
    out[~hit | (out[:, 2] < 0.2)] = [0, 0, 1]
    full = np.zeros((size[0] * size[1], 3), "f4")
    full[there] = realistic.unit(out)
    place = np.zeros((size[0] * size[1], 3), "f4")
    place[there] = mix(low.plain[low.tris] if hasattr(low, "plain") else low.v[low.tris])
    return there, spread(full, there, size), place, t, b


def head_paint(m, part, plan, show, tb, own=False):
    """Paint and form of the head sheet. own: the sheet of the five whose faces are measured (build_hero_faces.py): made-up eyes,
    lips with an edge, and no painted hollows, for their faces have hollows of their own."""
    size = SIZE["head"]
    there, t, b = tb
    h = Head(m, part, 1)
    at = lambda a: (a[m.tris[t, 0]] * (1 - b.sum(1)) + a[m.tris[t, 1]] * b[:, 0] + a[m.tris[t, 2]] * b[:, 1]).astype("f4")
    p = np.stack([at(h.p[:, k]) for k in range(3)], 1)
    x, y, z = np.abs(p[:, 0]), p[:, 1], p[:, 2]
    lip, lid, sack, up = at(np.minimum(h.lip, 3.0)), at(np.minimum(h.lid, 6.0)), at(np.minimum(h.sack, 6.0)), at(h.upper.astype(float))
    name = part[m.face_of[t]]
    g = lambda c, w: np.exp(-(((x - c[0]) / w[0]) ** 2 + ((y - c[1]) / w[1]) ** 2 + ((z - c[2]) / w[2]) ** 2) / 2)
    coarse, mid, small, tiny = noise(p, 26, 1), noise(p, 9, 2), noise(p, 3.1, 3), noise(p, 1.1, 4)
    mouth = np.isin(name, ("mouth_low", "mouth_up"))
    # lips: full colour to just inside their edge, softly out over it
    lips = np.where(mouth, 1.0, ease(1.20, 0.72, lip + 0.05 * small + 0.04 * tiny) * (lip < 2))
    red = 0.95 * g((44, -30, -6), (15, 11, 26)) + 0.55 * g((0, -34, 24), (11, 8, 14)) + 0.30 * g((17, -36, 10), (6, 7, 10)) + 0.22 * g((0, -96, 10), (12, 8, 20)) + 0.14 * g((16, 24, 12), (30, 12, 30))
    red += np.where(name == "ear", 0.62, 0) + np.where(name == "lids", 0.45, 0) + 0.35 * ease(1.4, 1.0, lip) * (lip < 2) + 0.30 * g((12.5, -3, 0), (3.5, 5, 9)) + 0.16 * g((30, -16, 0), (12, 4, 20))
    if own:
        red += 0.25 * g((40, -36, -2), (15, 11, 26)) - 0.25 * g((0, -34, 24), (11, 8, 14)) - 0.15 * g((17, -36, 10), (6, 7, 10))
        lips = np.where(mouth, 1.0, ease(1.27, 0.76, lip + 0.02 * small + 0.02 * tiny) * (lip < 2))
        corner = x[lip < 1].max()
        lips *= np.where(mouth, 1, 1 - 0.75 * ease(corner - 3.0, corner + 0.3, x))  # they end softly, not in a point
    red = np.clip(red * (1 + 0.16 * coarse + 0.12 * mid) + 0.07 * mid + 0.04 * small, 0, 1)
    tone = 0.5 + 0.06 * coarse + 0.065 * mid + 0.06 * small + 0.04 * tiny
    tone = np.where(name == "lids", 0.62 - 0.22 * ease(34, 42, x), tone)
    # fine lines run over the lips from edge to mouth
    lines = noise(p * [1, 0.10, 0.10], 1.15, 21) + 0.6 * noise(p * [1, 0.14, 0.14], 0.62, 22)
    tone = tone + np.where(mouth | (lip < 1.25), 0.045 * lines, 0)
    # freckles: small round dots, thick over nose and cheeks, a few elsewhere
    rng = np.random.default_rng(12)
    dots = np.zeros(len(p), "f4")
    from scipy.spatial import cKDTree
    face = np.nonzero((name == "face") & (z > -40) & (y < 45) & (y > -112))[0]
    where = 1.0 * g((26, -24, 6), (24, 13, 60)) + 0.7 * g((0, -22, 20), (10, 12, 40)) + 0.10
    pick = rng.choice(face, 2100, p=where[face] / where[face].sum(), replace=False)
    tree = cKDTree(p[pick])
    wide, much = rng.gamma(2.6, 0.105, len(pick)) + 0.13, rng.uniform(0.15, 1.0, len(pick)) ** 1.8
    d, k = tree.query(p[face], distance_upper_bound=2.0)
    ok = np.isfinite(d)
    f = np.zeros(len(face), "f4")
    f[ok] = much[k[ok]] * ease(wide[k[ok]] * 1.25, wide[k[ok]] * 0.55, d[ok] + 0.10 * tiny[face][ok])
    dots[face] = f * ease(1.1, 1.5, np.where(lip[face] < 2, lip[face], 2)) * ease(1.6, 2.4, lid[face])
    # lids: a line where the lashes stand, a soft shade up to the fold
    eye = np.linalg.norm(p * np.sign([1, 1, 1]) - np.stack([np.sign(p[:, 0]) * 32.86, np.zeros(len(p)), np.full(len(p), -0.05)], 1), axis=1) < 30
    high = ease(-2.5, 1.5, y + 0.10 * (32 - x))
    line = np.where(eye, ease(0.90, 1.02, lid) * ease(1.60, 1.10, lid) * (0.45 + 0.65 * high) * ease(17, 24, x), 0)
    shade = np.where(eye, 0.42 * high * ease(3.4, 1.3, lid) + 0.16 * (1 - high) * ease(2.6, 1.1, lid), 0)
    dark = np.clip(np.maximum(line, shade), 0, 1)
    if own:
        dark = np.maximum(dark, made_up(h, p, x, y, lid, eye, high, small))
        inner = ease(0.45, 0.05, lip) * (lip < 2)
        tone = tone + np.where(mouth | (lip < 1.2), 0.05 * g((0, -74, 30), (9, 4, 20)) - 0.13 * inner - 0.05 * ease(0.8, 1.0, lip) * (lip < 1.3), 0)
    dark = np.where((name == "lids") | (eye & (lid < 0.92)), 0.0, dark)
    if own:  # the edge the lashes stand on is dark as well, and the nostrils
        dark = np.maximum(dark, 0.85 * ease(1.0, 0.5, np.linalg.norm((np.stack([x, y, z], 1) - [9.3, -36.8, 34]) / [4.2, 3.0, 6.0], axis=1)))
        dark = np.maximum(dark, 0.70 * ease(1.0, 0.4, np.linalg.norm((np.stack([x, y, z], 1) - [8.4, -37.0, 29.5]) / [4.6, 2.6, 4.2], axis=1)))  # and their floor
        dark = np.where(eye & (lid < 0.98) & (lid > 0.4), np.maximum(dark, (0.72 * high + 0.34 * (1 - high)) * ease(0.45, 0.75, lid) * ease(19, 25, x)), dark)
        seam = ease(0.16, 0.02, lip) * (lip < 2) * (name == "face")  # where the lips meet, darkest in the corners
        dark = np.maximum(dark, seam * (0.30 + 0.45 * ease(corner - 12, corner - 1, x)))
    from hero_hair import hairline
    line = hairline(p)
    before = (name == "face") * (1 - ease(10, -2, y) * ease(-114, -100, z) * ease(52, 58, np.abs(x)))  # none before the ear
    scalp = np.maximum(0.90 * ease(1, 14, line + 1.8 * noise(p, 9, 2) + 1.0 * noise(p, 3.1, 3)), rooted(p, line)) * before
    ao = np.ones(len(p), "f4")
    ao *= 1 - 0.55 * np.where(mouth, ease(-4, -20, z), 0) - np.where(name == "lids", 0.25 + 0.45 * ease(34, 42, x), 0)  # the corner of an eye lies deep
    ao *= 1 - 0.40 * g((8.5, -43, 16), (3.2, 2.4, 6)) - 0.18 * ease(0.42, 0.24, lip) * (lip < 2)
    # soft depth: under the inner end of the brow, below the lower lid, under the cheekbone, beside the nose
    if not own:
        ao *= (1 - 0.20 * g((15, 9, 4), (7, 6, 12))) * (1 - 0.10 * g((30, -15, 4), (13, 4, 14))) * (1 - 0.12 * g((48, -50, -6), (13, 9, 26))) * (1 - 0.10 * g((13, -14, 14), (4, 12, 9)))
    oily = 0.9 * g((0, 34, 10), (26, 16, 40)) + 0.9 * g((0, -25, 24), (9, 22, 20)) + 0.5 * g((0, -92, 14), (13, 9, 20)) + 0.4 * g((40, -20, 0), (14, 10, 24))
    if own:
        oily -= 0.60 * g((0, 34, 10), (26, 16, 40))  # a lamp drew a patch of pits on the brow
    rough = 0.58 - 0.15 * np.clip(oily, 0, 1) + 0.045 * mid + 0.055 * small + 0.03 * tiny
    if own:  # beside the nose, below the inner corner of the eye and over the lip a low lamp drew white streaks
        rough += 0.24 * np.clip(g((14, -14, 12), (8, 15, 16)) + g((12, -43, 18), (9, 6, 14)) + 0.7 * g((22, -14, 6), (9, 8, 14)), 0, 1)
    rough = rough * (1 - lips) + (0.40 + 0.05 * small + 0.03 * lines) * lips
    rough = np.where(eye & (lid < 1.02) & (lid > 0.4) & (name == "face"), 0.22, rough)
    # pores: most and widest on nose, inner cheek and forehead; each a small pit, a little darker and duller than the skin about it
    skin_ = np.nonzero((name == "face") & (z > -45) & (y > -118) & (lid > 1.7) & (lip > 1.35) & (line < 4))[0]
    thick = 0.22 + 1.0 * g((12, -26, 18), (12, 14, 30)) + 0.75 * g((0, -24, 26), (9, 18, 22)) + 0.55 * g((26, -34, 8), (14, 16, 30)) + 0.40 * g((0, 34, 14), (30, 14, 40)) + 0.45 * g((0, -94, 14), (14, 10, 22))
    pick = rng.choice(skin_, 15000, p=thick[skin_] / thick[skin_].sum(), replace=False)
    wide, much = 0.17 + 0.15 * np.clip(thick[pick], 0, 1.2) * rng.uniform(0.5, 1.3, len(pick)), rng.uniform(0.35, 1.0, len(pick))
    d, k = cKDTree(p[pick]).query(p[skin_], distance_upper_bound=0.9)
    ok = np.isfinite(d)
    pit = np.zeros(len(p), "f4")
    pit[skin_[ok]] = much[k[ok]] * np.exp(-(d[ok] / wide[k[ok]]) ** 2)
    tone, rough, red = tone - 0.26 * pit, rough + 0.12 * pit, np.clip(red + 0.10 * pit, 0, 1)
    fold = noise(p * [1, 0.45, 0.45], 0.9, 41) * 0.5 + tiny * 0.4  # and between them the skin is never level
    rise = np.zeros(size[0] * size[1], "f4")
    rise[there] = (-0.24 * pit + 0.016 * fold * (name == "face")) * (1 - lips) + 0.018 * lines * lips
    return sheets(size, there, [tone, lips, red, dots], [dark, scalp, ao, rough]) + [rise.reshape(size[1], size[0])]


def made_up(h, p, x, y, lid, eye, high, small):
    """Liner along the lashes, drawn out in a short wing; smoke on the outer lid; the shadow in the fold."""
    import face_fit
    from scipy.spatial import cKDTree
    rim = np.nonzero(eye & (np.abs(lid - 1) < 0.02))[0]
    off = np.full(len(p), 99.0)  # mm from the edge of the lid: counted in rings of the mesh the make-up ended ragged
    off[eye] = cKDTree(p[rim]).query(p[eye])[0]
    broad = np.interp(x, [22, 30, 45], [0.35, 0.7, 1.2])
    line = ease(0.90, 1.0, lid) * ease(broad + 1.3, broad - 0.1, off) * high * ease(19, 25, x)
    low = 0.78 * ease(0.90, 1.0, lid) * ease(1.85, 1.05, lid) * (1 - high) * ease(27, 43, x)
    t = np.clip((x - 44.5) / 6.0, 0, 1)
    wing = ease(2.1 - 1.4 * t, 1.2 - 0.9 * t, np.abs(y - (0.2 + 2.4 * t))) * ease(43.5, 45.0, x) * ease(50.5, 48.0, x) * (lid > 0.98)
    out = np.where(eye, np.maximum(np.maximum(0.96 * line, low), 0.96 * wing), 0)
    k = np.nonzero(eye & (y > -4) & (lid > 0.95) & (lid < 6))[0]
    f, way = face_fit.fold(h), np.zeros(len(k), "f4")
    for i in range(0, len(k), 100000):
        q = p[k[i:i + 100000]].astype(float)
        q[:, 0] = np.abs(q[:, 0])
        d, near, along = face_fit.way_to(f, q)
        up = np.where(q[:, 1] > near[:, 1], d, -d)
        end = ease(0, 0.15, along) * ease(1.0, 0.9, along)
        over = q[:, 1] - near[:, 1]
        smoke = (0.24 + 0.34 * ease(26, 43, q[:, 0])) * ease(12.0, 0.5, off[k[i:i + 100000]]) * ease(8.0, 0.0, over)
        smoke *= ease(0, 0.15, along) * ease(10, 4, d) * high[k[i:i + 100000]] * ease(54, 44, q[:, 0])
        way[i:i + 100000] = np.maximum(0.30 * np.exp(-(up / np.where(up > 0, 1.3, 0.8)) ** 2) * end, smoke)
    out[k] = np.maximum(out[k], way * (1 + 0.1 * small[k]))
    return np.clip(out, 0, 1)


def rooted(p, line, count=15000, seed=51):
    """Single short hairs where the scalp begins: few, fine and pale at the rim, closer and darker behind, combed back and to the sides."""
    from scipy.spatial import cKDTree
    from hero_hair import hairline
    rng = np.random.default_rng(seed)
    near = np.nonzero((line > -5) & (line < 26) & (p[:, 1] > -20))[0]
    rim = near[line[near] < 17]
    own = line[rim] + 1.6 * noise(p[rim], 7, 52)
    q = ease(-3, 9, own) ** 1.5 + 0.006 * (own > -4)
    root = p[rng.choice(rim, count, p=q / q.sum())]; deep = ease(0, 10, hairline(root))
    far = rng.uniform(5, 12, count) * (0.6 + 0.4 * deep)
    side = np.sign(root[:, 0]) * ease(0, 30, np.abs(root[:, 0]))
    way = np.stack([0.95 * side + rng.normal(0, 0.35, count), np.full(count, 1.0) - 0.9 * ease(25, 62, np.abs(root[:, 0])), -0.45 - 0.5 * ease(25, 62, np.abs(root[:, 0]))], 1)
    way /= np.linalg.norm(way, axis=1, keepdims=True); f = np.linspace(0, 1, 60); bow = rng.normal(0, 0.16, count)
    dots = root[:, None] + (way * far[:, None])[:, None] * f[None, :, None]; dots[..., 0] += (bow * far)[:, None] * f ** 2
    dots = p[near][cKDTree(p[near]).query(dots.reshape(-1, 3))[1]]
    thin = (rng.uniform(0.07, 0.17, count)[:, None] * np.sqrt(np.clip(1 - f, 0, 1))[None] * np.interp(f, [0, 0.12], [0.6, 1])).ravel()
    d, k = cKDTree(dots).query(p[near], distance_upper_bound=0.6); ok = np.isfinite(d); out = np.zeros(len(p), "f4")
    out[near[ok]] = np.clip((thin[k[ok]] + 0.06 - d[ok]) / 0.12, 0, 1) * np.repeat(rng.uniform(0.25, 0.55, count) + 0.35 * deep, 60)[k[ok]]
    return out


def body_paint(m, part, plan, show, tb):
    size = SIZE["body"]
    there, t, b = tb
    v = mm(m.v)
    at = lambda a: (a[m.tris[t, 0]] * (1 - b.sum(1)) + a[m.tris[t, 1]] * b[:, 0] + a[m.tris[t, 2]] * b[:, 1]).astype("f4")
    p = np.stack([at(v[:, k]) for k in range(3)], 1)
    name = part[m.face_of[t]]
    coarse, mid, small, tiny = noise(p, 60, 5), noise(p, 17, 6), noise(p, 5, 7), noise(p, 1.6, 8)
    tone = 0.5 + 0.05 * coarse + 0.05 * mid + 0.035 * small + 0.022 * tiny
    red = 0.10 + 0.05 * mid + 0.05 * coarse
    j = realistic.JOINTS
    a = np.abs(p) * [1, 0, 0] + p * [0, 1, 1]
    near = lambda q, w: np.exp(-((a - mm(np.array(q))) ** 2).sum(1) / (2 * w * w))
    red += 0.20 * near((0.104, 0.485, 0.045), 26) + 0.16 * near((0.252, 1.045, -0.06), 20)
    red += np.where(name == "palm", 0.34, 0) + np.where(name == "back_hand", 0.10, 0) + np.where(name == "foot", 0.14, 0)
    red += 0.26 * near((0.104, 0.500, 0.050), 34) + 0.22 * near((0.252, 1.045, -0.05), 30)
    red += 0.10 * ease(0.2, 1.0, mid) + 0.07 * ease(0.3, 1.0, small)
    hand = np.isin(name, ("back_hand", "palm"))
    if hand.any():  # finger ends and knuckles
        tip = np.linalg.norm(p - mm(np.array(j["Wrist"])) * [1, 1, 1], axis=1)
        red += np.where(hand, 0.16 * ease(135, 175, tip) + 0.14 * np.exp(-((tip - 92) / 9) ** 2), 0)
    # sun has been on shoulders and arms
    from scipy.spatial import cKDTree
    rng = np.random.default_rng(15)
    sun = np.where((p[:, 1] > -560) & ~hand, 0.35 + 0.65 * ease(-330, -190, p[:, 1]), 0.03) * np.where(name == "palm", 0, 1)
    pick = rng.choice(len(p), 3400, p=sun / sun.sum(), replace=False)
    wide, much = rng.gamma(2.6, 0.24, len(pick)) + 0.45, rng.uniform(0.10, 1.0, len(pick)) ** 1.6
    d, k = cKDTree(p[pick]).query(p, distance_upper_bound=4.0)
    ok = np.isfinite(d)
    dots = np.zeros(len(p), "f4")
    dots[ok] = much[k[ok]] * ease(wide[k[ok]] * 1.3, wide[k[ok]] * 0.5, d[ok])
    rough = 0.65 + 0.05 * mid + 0.08 * small + 0.07 * tiny - 0.05 * near((0.13, 1.33, 0.0), 80)
    return sheets(size, there, [tone, np.zeros(len(p)), np.clip(red, 0, 1), dots], [np.zeros(len(p)), np.zeros(len(p)), np.ones(len(p)), rough])


def sheets(size, there, *layers):
    out = []
    for four in layers:
        a = np.zeros((size[0] * size[1], 4), "f4")
        a[there] = np.stack(four, 1)
        out.append(Image.fromarray((np.clip(spread(a, there, size), 0, 1) * 255 + 0.5).astype("u1"), "RGBA"))
    return out


def micro(n=1024, seed=5):
    """Skin from a hand's breadth away: small cells between fine lines, pores where lines meet. Tiles."""
    rng = np.random.default_rng(seed)

    def cells(count):
        g = int(round(count ** 0.5))
        c = (np.stack(np.meshgrid(np.arange(g), np.arange(g)), -1).reshape(-1, 2) + rng.uniform(0.05, 0.95, (g * g, 2))) / g
        from scipy.spatial import cKDTree
        yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / n
        d, _ = cKDTree(c % 1.0, boxsize=1.0).query(np.stack([xx.ravel(), yy.ravel()], 1), k=3)
        return d.reshape(n, n, 3) * g

    a, b = cells(4200), cells(1500)
    plate = ease(0.0, 0.34, a[..., 1] - a[..., 0]) * 0.75 + ease(0.0, 0.25, b[..., 1] - b[..., 0]) * 0.55
    pores = -1.1 * ease(0.24, 0.05, b[..., 0]) * (rng.random((n, n)) * 0 + 1)
    soft = nd.gaussian_filter(rng.normal(0, 1, (n, n)), 9, mode="wrap")
    h = nd.gaussian_filter(plate + pores, 0.9, mode="wrap") + 0.5 * soft / soft.std() * 0.35
    dx, dy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)), (np.roll(h, -1, 0) - np.roll(h, 1, 0))
    k = np.stack([-dx, dy, np.full_like(h, 1.9)], -1)
    k /= np.linalg.norm(k, axis=-1, keepdims=True)
    return Image.fromarray(((k * 0.5 + 0.5) * 255 + 0.5).astype("u1"), "RGB")


# the brows, one a row: [x from the middle, height, half width] in mm on the plain face, inner end to tail, and how thick they grow
BROWS = {"soft": ([12.5, 20, 28, 37, 45, 52.5], [17.0, 16.7, 16.7, 17.0, 15.3, 11.6], [3.3, 4.0, 3.9, 3.3, 2.3, 0.9], 820),
         "arched": ([12.5, 20, 28, 37, 45, 53], [18.8, 19.2, 19.5, 19.0, 16.6, 12.0], [3.6, 4.6, 4.5, 3.7, 2.5, 0.9], 1300),
         "straight": ([12.5, 20, 28, 37, 45, 52.5], [18.2, 18.4, 18.5, 18.0, 16.0, 12.6], [3.6, 4.4, 4.3, 3.6, 2.5, 0.9], 1250),
         "full": ([12.5, 20, 28, 37, 45, 53], [18.2, 19.0, 20.2, 20.4, 17.8, 12.4], [3.7, 4.8, 4.7, 3.9, 2.6, 1.0], 1350)}
BOX = (8.0, 60.0, 0.0, 26.0)  # x and y in mm that a row covers


# those of the five measured faces, laid back from their pictures (sheet Hero_brows_own, a row each)
OWN_BROWS = {"diya": ([14.0, 22.9, 29.7, 35.7, 41.1, 47.6], [16.8, 15.4, 15.5, 15.6, 14.1, 11.0], [3.9, 4.6, 4.4, 3.7, 2.6, 0.9], 1500),
             "riya": ([15.3, 24.1, 31.5, 38.0, 44.4, 52.4], [17.0, 16.3, 16.8, 17.4, 16.6, 15.3], [2.9, 3.5, 3.4, 2.9, 2.0, 0.8], 1250),
             "sophie": ([13.4, 22.4, 31.3, 37.4, 43.2, 49.5], [18.2, 16.3, 14.1, 13.7, 12.8, 11.5], [2.1, 2.5, 2.2, 1.8, 1.4, 0.6], 850),
             "maya": ([14.5, 23.1, 30.7, 37.9, 45.9, 56.4], [12.8, 13.3, 13.9, 14.4, 13.6, 12.8], [1.9, 2.8, 2.7, 2.1, 1.4, 0.5], 1000),
             "elara": ([16.1, 23.6, 30.8, 37.6, 44.3, 51.0], [13.2, 12.5, 12.6, 12.3, 10.9, 9.1], [2.1, 2.5, 2.4, 2.1, 1.6, 0.7], 850)}


def brows(table=None):
    """Hair by hair; a row each, 256 pixels high (512, and half as wide, for a table of one's own). uv over BOX."""
    table = table or BROWS
    w, tall = (2048, 256) if table is BROWS else (1024, 512)
    big = 2
    out = []
    for r, (xs, ys, half, count) in enumerate(table.values()):
        rng = np.random.default_rng(40 + r)
        W, H, slim = w, tall * big, 1.0 if table is BROWS else 0.80
        ink = np.zeros((H, W), "f4")
        sx, sy = W / (BOX[1] - BOX[0]), H / (BOX[3] - BOX[2])
        for _ in range(count):
            u = rng.random() ** 0.95
            x = xs[0] + (xs[-1] - xs[0]) * u
            mid, wide = np.interp(x, xs, ys), np.interp(x, xs, half) * slim
            o = rng.uniform(-1, 1)
            slope = np.interp(x + 2, xs, ys) - np.interp(x - 2, xs, ys)
            along = np.arctan2(slope, 4)
            # the inner ones stand up, further out they lie along the brow, upper ones down and lower ones up to its middle
            turn = np.interp(u, [0, 0.12, 0.35, 1], [1.35, 0.95, 0.42, 0.10]) - 0.34 * o * np.interp(u, [0, 0.3, 1], [0.2, 0.9, 0.8]) + rng.normal(0, 0.10)
            long = np.interp(u, [0, 0.3, 0.8, 1], [5.2, 6.6, 6.0, 4.0]) * rng.uniform(0.7, 1.1)
            s = np.linspace(0, 1, 60)
            bend = along + turn * (1 - 0.45 * s)
            if table is not BROWS:  # and they follow it down to its end
                go = np.clip(x - 0.25 * long + s * long, xs[0], xs[-1])
                bend += (np.arctan(np.interp(go + 1, xs, ys) - np.interp(go - 1, xs, ys)) * 0.5 - along) * u
            px = x - 0.25 * long + np.cumsum(np.cos(bend)) * long / 60
            py = mid + o * wide * 0.80 - 0.35 * long * np.sin(along + turn) + np.cumsum(np.sin(bend)) * long / 60
            fat = 0.105 * (1 - 0.75 * s ** 2) * rng.uniform(0.75, 1.15) * (1 if table is BROWS else np.interp(s, [0, 0.2], [0.45, 1]))
            for q, z, f in zip(px, py, fat):
                cx, cy = (q - BOX[0]) * sx, (BOX[3] - z) * sy
                rx, ry = f * sx, f * sy
                i0, i1, j0, j1 = int(cx - rx - 2), int(cx + rx + 3), int(cy - ry - 2), int(cy + ry + 3)
                if i0 < 0 or j0 < 0 or i1 >= W or j1 >= H:
                    continue
                yy, xx = np.mgrid[j0:j1, i0:i1] + 0.5
                a = np.clip(1.5 - np.hypot((xx - cx) / rx, (yy - cy) / ry), 0, 1) * 0.8
                ink[j0:j1, i0:i1] = np.maximum(ink[j0:j1, i0:i1], a)
        # a breath of colour under the hairs
        xx = BOX[0] + (np.arange(W) + 0.5) / sx
        yy = BOX[3] - (np.arange(H) + 0.5) / sy
        mid, wide = np.interp(xx, xs, ys), np.interp(xx, xs, half) * slim
        under = ease(1.15, 0.45, np.abs(yy[:, None] - mid) / wide) * ease(xs[0] - 1, xs[0] + 9, xx) * ease(xs[-1] + 1, xs[-1] - 3, xx)
        if table is not BROWS:  # they begin softly, a few hairs at a time
            ink = ink * np.interp(xx, [xs[0] - 3, xs[0] + 7], [0.45, 1]).astype("f4")
            out_ = np.abs(yy[:, None] - mid) / wide  # and end in a clean point
            ink *= 1 - ease(1.0, 1.45, out_) * ease(xs[2], xs[4], xx)
        a = np.clip(ink * 0.92 + under * 0.52 * (1 - ink), 0, 1)
        out.append(a.reshape(H // big, big, W).mean(1))
    a = np.concatenate(out)
    return Image.fromarray((a * 255 + 0.5).astype("u1"), "L")


def lash_sheet(w=1024, h=512):
    """Lashes of the upper lid in the upper half, of the lower lid in the lower one, roots down. White, alpha."""
    big = 3
    out = []
    for upper, count, seed in ((True, 190, 3), (False, 70, 4)):
        rng = np.random.default_rng(seed)
        W, H = w * big // 2, h // 2 * big
        a = np.zeros((H, W), "f4")
        for k in range(count):
            u = (k + rng.uniform(0.1, 0.9)) / count
            long = rng.uniform(0.62, 1.0) * (1.0 if k % 3 else 0.75)
            to = (np.floor(u * 27) + 0.5) / 27  # three or four lean together to one tip
            clump = (to - u) * rng.uniform(0.55, 0.9)
            s = np.linspace(0, 1, 260)
            x = (u + clump * s ** 1.4 + rng.normal(0, 0.004) * s ** 2) * W
            y = H * (1 - 0.97 * long * s)
            f = (1.75 if upper else 1.35) * big / 2 * (1 - 0.86 * s ** 1.5) * rng.uniform(0.85, 1.1)
            for q, z, r in zip(x, y, f):
                i0, j0 = int(q - r - 1), int(z - r - 1)
                i1, j1 = int(q + r + 2), int(z + r + 2)
                if i0 < 0 or i1 >= W or j0 < 0 or j1 > H:
                    continue
                yy, xx = np.mgrid[j0:j1, i0:i1] + 0.5
                a[j0:j1, i0:i1] = np.maximum(a[j0:j1, i0:i1], np.clip(r + 0.5 - np.hypot(xx - q, yy - z), 0, 1))
        if upper:  # the dark their roots make together
            a = np.maximum(a, np.linspace(-9, 0.85, H)[:, None].clip(0) * ease(0, 0.06, np.linspace(0, 1, W)) )
        out.append(np.asarray(Image.fromarray((a * 255).astype("u1")).resize((w, h // 2), Image.LANCZOS)))
    a = np.concatenate(out)
    return Image.fromarray(np.dstack([np.full_like(a, 255)] * 3 + [a]), "RGBA")
