"""What the men of the village wear, cut on the body itself with the tools of cuts.py and skirts.py: tunic, coat, shirt, breeches,
belt, habit, gown, rags. Hems are even, sleeves are sewn in, a skirt goes with the thighs (skirts.pin), so that it lies on the lap of
somebody who sits. The wanderer's heights, metres; {name: [(Piece, sheet)]}."""
import cuts
import numpy as np
import skirts
from cuts import TILE, Piece, sew
from men_trim import BELT, Front, apron, belt, placket, quads
from scipy import ndimage as nd
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
from tailor import ease


def metric(p):
    """The uv of a garment that came with its own map, in repeats of cloth: every island by its own size."""
    u = np.unique(np.round(p.uvs * 4e4).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    n = u.max() + 1
    t = u[p.tris]
    e = np.concatenate([t[:, [0, 1]], t[:, [1, 2]]])
    of = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False)[1][t[:, 0]]
    v, q = p.verts[p.tris], p.uvs[p.tris]
    room = np.linalg.norm(np.cross(v[:, 1] - v[:, 0], v[:, 2] - v[:, 0]), axis=1)
    a, b = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]
    flat = np.abs(a[:, 0] * b[:, 1] - a[:, 1] * b[:, 0])
    out = p.uvs.copy()
    for k in range(of.max() + 1):
        mine = of == k
        if mine.any() and flat[mine].sum() > 1e-12:
            out[np.unique(p.tris[mine])] = p.uvs[np.unique(p.tris[mine])] * np.sqrt(room[mine].sum() / flat[mine].sum()) / TILE
    p.uvs = out
    return p


def ready(chunk, woven=True):
    """A piece of build_folk.py as it came."""
    p = Piece(chunk.verts, chunk.tris, chunk.uvs, chunk.weights, chunk.verts[:, 1] + np.arctan2(chunk.verts[:, 0], chunk.verts[:, 2]) * 0.25, np.clip(chunk.edge, 0, 1))
    if chunk.normals is not None:
        p.normals = chunk.normals
    return metric(p) if woven else p


def move(form, p, go, at):
    """Moves points out from the trunk's axis by `go` metres where `at` says."""
    th, r = form.polar(p.verts)
    r = r + go * at
    p.verts = np.stack([r * np.sin(th), p.verts[:, 1], form.middle(p.verts[:, 1]) + r * np.cos(th)], 1)
    return p


def belted(form, p, y=BELT, tight=1.0, seed=3):
    """Drawn in under a belt: it lies close there, puffs a little above and falls in small folds above and below."""
    v = p.verts
    th, r = form.polar(v)
    trunk = np.where(p.weights[:, [k for n, k in form.ix.items() if n.startswith(cuts.ARM)]].sum(1) < 0.3, 1.0, 0.0)
    d = v[:, 1] - y
    body = form.look(form.cloth, np.full(len(v), y), th) + 0.009
    close = np.exp(-(d / 0.036) ** 4) * tight * trunk
    f = skirts.folds(th, 15, seed, 1.0)
    go = (body - r) * close + trunk * (0.006 * np.exp(-((d - 0.066) / 0.036) ** 2) + 0.0045 * f * np.exp(-(np.abs(d) / 0.085) ** 1.4))
    move(form, p, go, 1.0)
    p.smooth()
    return settle(p)


def neck_of(form):
    """Where the neck stands and how far it reaches, by angle: -> z of its axis, reach(angle)."""
    z0 = form.joints["Neck"][2] + 0.012
    v = form.v[np.abs(form.v[:, 1] - 1.615) < 0.012]
    q, r = np.arctan2(v[:, 0], v[:, 2] - z0), np.hypot(v[:, 0], v[:, 2] - z0)
    q, r = q[r < 0.11], r[r < 0.11]

    def reach(a):
        k = np.exp(-(np.angle(np.exp(1j * (np.asarray(a)[..., None] - q))) / 0.25) ** 2)
        return (k * r).sum(-1) / k.sum(-1)
    return z0, reach


def barrel(form, low=1.10, high=1.46):
    """The dummy's table for a man: cloth hangs from the fullest place of his chest straight down to the belt, in one round front."""
    if not hasattr(form, "_barrel"):
        ys, t = form.ys, form.cloth.copy()
        k = np.nonzero((ys > low) & (ys < high))[0]
        for c in range(t.shape[1]):
            up = []
            for i in k:  # the upper hull of the outline
                while len(up) > 1 and (t[up[-1], c] - t[up[-2], c]) * (i - up[-1]) <= (t[i, c] - t[up[-1], c]) * (up[-1] - up[-2]):
                    up.pop()
                up.append(i)
            t[k, c] = np.interp(k, up, t[up, c])
            full = t[k, c].max()  # and blouses over the belt, so that no breast is drawn in it
            t[k, c] += 0.45 * (full - t[k, c]) * ease(low + 0.03, low + 0.12, ys[k]) * (ys[k] < ys[k][np.argmax(t[k, c])])
        ring = nd.gaussian_filter(nd.maximum_filter(t[:, :-1], (3, 5), mode=("nearest", "wrap")), (6, 6), mode=("nearest", "wrap"))
        at = ease(low - 0.02, low + 0.10, ys)[:, None] * ease(1.52, 1.44, ys)[:, None] * ease(1.9, 1.3, np.abs(cuts.TH[:-1]))[None]
        t[:, :-1] += (ring - t[:, :-1]) * at
        t[:, -1] = t[:, 0]
        form._barrel = t
    return form._barrel


def standing(form, off, foot, front, back, few, armhole=0.58):
    """A top with a round neck: it ends at the height `front` before, and `back` from the neck behind and at the sides."""
    p = form.draped(off, 10, barrel(form))
    z0, reach = neck_of(form)
    v = form.v
    q = np.arctan2(v[:, 0], v[:, 2] - z0)
    side = np.hypot(v[:, 0], v[:, 2] - z0) - reach(q) - back  # on the shoulders and the nape: so far from the neck
    side = np.where(v[:, 1] > 1.44, np.where(v[:, 1] > 1.625, -0.2, side), 0.2)
    side = side - 0.12 * ease(0.80, 0.97, np.cos(q))  # under the chin the height alone decides
    before = np.maximum(front - 0.10 * ease(0.75, 0.0, np.cos(q)), 1.612 - back - 0.10 * ease(-0.75, -0.2, np.cos(q))) - 0.009 * np.exp(-(q / 0.36) ** 2) - v[:, 1]  # before: so low, deepest in the middle
    away = 0.012 * np.logaddexp(side / 0.012, before / 0.012)
    piece = cuts.torso_piece(form, p, form.tris, [away, (armhole - form.armhole) * 0.1, p[:, 1] - foot], q * 0.13)
    return piece.thin(few, cuts.lip(piece))


def rim(form, piece):
    """The edge of a garment round the neck as a smooth ring of 48 angles: (angle, distance, height) round the neck's axis."""
    _, first, one = np.unique(np.round(piece.verts * 2e4).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    t = one.ravel()[piece.tris]  # a seam of the uv is no edge
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
    e, n = np.unique(e, axis=0, return_counts=True)
    p = piece.verts[first[np.unique(e[n == 1])]]
    z0 = form.joints["Neck"][2] + 0.012
    p = p[(p[:, 1] > 1.44) & (np.hypot(p[:, 0], p[:, 2] - z0) < 0.145)]
    q = np.arctan2(p[:, 0], p[:, 2] - z0)
    a = np.linspace(-np.pi, np.pi, 37)
    k = np.exp(-((np.angle(np.exp(1j * (a[:, None] - q[None])))) / 0.17) ** 2) + 1e-12
    k /= k.sum(1, keepdims=True)
    return a, k @ np.hypot(p[:, 0], p[:, 2] - z0), k @ p[:, 1], z0


def ringed(form, p, across):
    """Rows of a ring round the neck as a piece; `across`: metres along the section."""
    run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(p[1], axis=0), axis=1))]
    uv = np.stack(np.broadcast_arrays(run[None] / TILE, across[:, None] / TILE), -1)
    c, h = len(across), p.reshape(-1, 3)
    out = Piece(h, quads(c, p.shape[1]), uv.reshape(-1, 2), form.nearest(h), np.tile(run, c), np.repeat(np.minimum(across, across[-1] - across) + 0.002, p.shape[1]))
    mid = p.mean(0)[None]  # the cloth of a ring looks away from its own middle line
    n = np.cross(out.verts[out.tris[:, 1]] - out.verts[out.tris[:, 0]], out.verts[out.tris[:, 2]] - out.verts[out.tris[:, 0]])
    if (n * (h - np.broadcast_to(mid, p.shape).reshape(-1, 3))[out.tris].mean(1)).sum() < 0:
        out.tris = out.tris[:, ::-1]
        out.smooth()
    return out


def binding(form, piece, wide=0.0105, thick=0.0022):
    """A narrow band folded over the edge at the neck, so that no edge is raw."""
    a, r, y, z0 = rim(form, piece)
    p = np.stack([r * np.sin(a), y, z0 + r * np.cos(a)], 1)
    t = np.gradient(np.concatenate([p[-2:-1], p, p[1:2]]), axis=0)[1:-1]
    t /= np.linalg.norm(t, axis=1, keepdims=True)
    k = np.exp(-(np.linalg.norm(p[:, None] - piece.verts[None], axis=2) / 0.016) ** 2)
    n = k @ piece.normals
    n = n - t * (n * t).sum(1, keepdims=True)
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    u = np.cross(t, n)
    u *= np.sign((u * [1, 0, 1] * -(p - [0, 0, z0])).sum(1, keepdims=True))  # towards the neck
    across = np.array([-0.62, -0.5, 0.0, 0.40, 0.5, 0.40, 0.0]) * wide
    o = np.array([0.0, 0.9, 1.25, 0.95, 0.0, -0.8, -1.0]) * thick
    g = p[None] + u[None] * across[:, None, None] + n[None] * o[:, None, None]
    return ringed(form, g, np.r_[0, np.cumsum(np.hypot(np.diff(across), np.diff(o)))])


def collar(form, piece, tall=0.036):
    """A collar that stands round the neck, open before."""
    a, r, y, z0 = rim(form, piece)
    gap = 0.085
    b = np.linspace(gap, 2 * np.pi - gap, 37)
    at = lambda x: np.interp(np.angle(np.exp(1j * b)), a, x)
    r, y = at(r), at(y)
    v = form.v
    near = (v[:, 1] > 1.46) & (v[:, 1] < 1.70) & (np.hypot(v[:, 0], v[:, 2] - z0) < 0.12)
    q, d, h = np.arctan2(v[near, 0], v[near, 2] - z0), np.hypot(v[near, 0], v[near, 2] - z0), v[near, 1]

    def neck(bb, yy):
        k = np.exp(-(np.angle(np.exp(1j * (bb[:, None] - q[None]))) / 0.16) ** 2 - ((yy[:, None] - h[None]) / 0.010) ** 2) + 1e-12
        return (k * d[None]).sum(1) / k.sum(1)
    up = np.array([-0.35, 0.0, 0.33, 0.68, 0.96, 1.0, 0.96, 0.5, 0.0])
    out = np.array([0.0020, 0.0034, 0.0034, 0.0034, 0.0030, 0.0, -0.0024, -0.0024, -0.0024])
    front = 1 - 0.18 * np.exp(-((np.pi - np.abs(b - np.pi)) / 0.5) ** 2)
    rows = []
    for u, o in zip(up, out):
        yy = y + u * tall * front
        lean = r - 0.30 * max(u, 0) * tall
        rows.append((np.maximum(lean, neck(b, yy) + 0.0065) + o, yy))
    across = np.r_[0, np.cumsum(np.hypot(np.diff(up * tall), np.diff(out)))]
    rr, yy = (np.array([x[k] for x in rows]) for k in (0, 1))
    return ringed(form, np.stack([rr * np.sin(b), yy, z0 + rr * np.cos(b)], -1), across)


def settle(p, low=1.08, high=1.32, near=0.045):
    """Cloth sewn of two nets has one shading where they meet."""
    k = np.nonzero((p.verts[:, 1] > low) & (p.verts[:, 1] < high))[0]
    tree = cKDTree(p.verts[k])
    n = p.normals.copy()
    for i, js in zip(k, tree.query_ball_point(p.verts[k], near)):
        js = k[js]
        g = np.exp(-(np.linalg.norm(p.verts[js] - p.verts[i], axis=1) / (near * 0.5)) ** 2) * (p.normals[js] @ p.normals[i] > 0.3)
        m = (p.normals[js] * g[:, None]).sum(0)
        n[i] = m / max(np.linalg.norm(m), 1e-9)
    t = ease(low, low + 0.03, p.verts[:, 1]) * ease(high, high - 0.03, p.verts[:, 1])
    n = p.normals * (1 - t[:, None]) + n * t[:, None]
    p.normals = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    return p


def arms(form, off, end, few, wide=0.012, mouth=0.0, crumple=0.0045, start=0.22):
    puff = lambda s: wide * ease(0.15, 0.55, s) * ease(end + 0.05, end - 0.45, s) + mouth * ease(0.95, end, s)
    return cuts.sleeve(form, off, end, few, start=start, puff=puff, crumple=crumple)


def frock(form, off, hem, flare, count, deep, cols, seed, neck, start=1.20, few=1000, back=1.15):
    """Shoulders to hem without a seam at the waist; `neck`: how high it ends before, how far from the neck behind."""
    top = standing(form, off, start - 0.05, *neck, few)
    base = skirts.bell(form, start, 0.004, flare, back=back, power=1.25)
    front = Front(form, top)

    def radius(y, t):
        s = np.clip((start - y) / (start - 0.05), 0, 1)
        r = base(y, t) + off + 0.0035 + (deep * s ** 0.8) * (skirts.folds(t, count, seed) + 0.2)
        r = np.maximum(r, form.look(form.cloth, y, t) + 0.030 * ease(1.08, 0.98, y))
        above = front.r(np.stack([t * 0.17, np.maximum(y, start - 0.04)], -1)) + 0.0003
        k = ease(start - 0.13, start, y)
        return np.where(np.isfinite(above), r * (1 - k) + above * k, r)
    th = np.linspace(-np.pi, np.pi, cols)
    waist = np.repeat(np.array([start, 1.172, 1.145, 1.125, 1.088])[:, None], cols, 1)  # rows enough to draw it in there
    net = skirts.net(form, th, np.concatenate([waist, skirts.heights(form, 1.055, hem, th, 6, 5)]), radius)
    net.weights, net.hang = lap(form, net.verts, np.tile(th, len(net.verts) // cols), radius, hem)
    return sew(top, net)


def lap(form, p, t, radius, hem):
    """How a skirt goes with the legs of a man: before and beside it is fast to the thighs, so that it lies on them when he sits;
    behind it stays under him. What is lower than the knee hangs from there. -> weights, hang"""
    y = p[:, 1]
    behind = ease(1.75, 2.35, np.abs(t))
    ring = 0.585 + 0.03 * behind
    low = (y < ring - 1e-4) & (hem < ring - 0.03)
    h = np.where(low, ring, y)
    r = np.where(low, radius(h, t), np.hypot(p[:, 0], p[:, 2] - form.middle(y)))
    near = r - np.clip(r - form.look(form.cloth, h, t) - 0.014, 0, None) * ease(1.04, 0.86, h) * 0.95
    at = np.stack([near * np.sin(t), h, form.middle(h) + near * np.cos(t)], 1)
    skin = form.nearest(at)
    legs = [form.ix[n + s] for n in ("UpperLeg", "LowerLeg", "Foot", "PT") for s in (".L", ".R") if n + s in form.ix]
    much = skin[:, legs].sum(1)
    left = ease(-0.075, 0.075, at[:, 0])
    w = skin.copy()
    w[:, legs] = 0
    w[:, form.ix["UpperLeg.L"]], w[:, form.ix["UpperLeg.R"]] = much * left, much * (1 - left)
    return w, p - at


def breeches(form, few):
    """Loose at the thigh, wrinkled at the knee, into the boots."""
    v = form.v
    y = v[:, 1]
    th = np.arctan2(np.abs(v[:, 0]) - 0.10, v[:, 2])
    room = 0.010 + 0.010 * ease(0.95, 0.75, y) * ease(0.45, 0.60, y)
    fold = np.sin(y * 95 + 1.8 * np.sin(th)) * 0.6 + np.sin(y * 150 + 2 * th + 1) * 0.4
    at = np.exp(-((y - 0.50) / 0.085) ** 2) + 0.8 * np.exp(-((y - 0.335) / 0.05) ** 2) + 0.5 * np.exp(-((y - 0.84) / 0.06) ** 2)
    return cuts.hose(form, room + 0.0042 * fold * at + 0.003 * at, 1.04, 0.25, few)


def wardrobe(form, got):
    """Everything in the chest of one man; `got`: the pieces of build_folk.tailored."""
    out = {}
    def one(body, limbs, neck=binding):
        return sew(belted(form, sew(body, limbs)), neck(form, body))

    tunic = one(frock(form, 0.012, 0.615, 0.24, 10, 0.017, 45, 4, (1.522, 0.020), few=760), arms(form, 0.010, 1.90, 620))
    out["Tunic"] = [(tunic, "Wool")]
    coat = one(frock(form, 0.014, 0.50, 0.27, 9, 0.020, 47, 8, (1.552, 0.013), few=760), arms(form, 0.012, 1.86, 620, 0.013), collar)
    band, knobs = placket(form, Front(form, coat), 1.545, 0.56, 5)
    out["Coat"] = [(sew(coat, band, knobs), "Wool")]
    top = standing(form, 0.0035, 1.28, 1.548, 0.007, 380, 0.52)
    out["Shirt"] = [(sew(top, arms(form, 0.005, 1.975, 420, 0.004, crumple=0.003, start=0.36), binding(form, top, 0.011, 0.0016)), "Linen")]
    out["Trousers"] = [(breeches(form, 820), "Wool")]
    out["Habit"] = [(one(frock(form, 0.015, 0.13, 0.20, 11, 0.026, 47, 5, (1.530, 0.016), few=760), arms(form, 0.012, 1.92, 700, 0.014, 0.034)), "Wool")]
    out["Gown"] = [(one(frock(form, 0.016, 0.13, 0.22, 12, 0.028, 47, 6, (1.535, 0.016), few=760), arms(form, 0.014, 1.88, 640, 0.013, 0.010)), "Wool")]
    out["Rags"] = [(one(frock(form, 0.012, 0.47, 0.22, 9, 0.022, 45, 7, (1.500, 0.024), few=760), arms(form, 0.012, 1.72, 640, 0.012, 0.012)), "Linen")]
    worn = Front(form, tunic)
    out["Bib"] = [(apron(form, worn), "Hide")]
    out["Pinny"] = [(apron(form, worn), "Linen")]
    out["Apron"] = [(apron(form, worn, None), "Linen")]
    out["Belt"] = belt(form, Front(form, tunic, out["Coat"][0][0], out["Habit"][0][0], out["Gown"][0][0], out["Rags"][0][0]))
    for n, sheet in (("Smock", "Linen"), ("Jersey", "Yarn"), ("Cape", "Wool"), ("Hood", "Wool"), ("Scarf", "Linen"), ("Cap", "Wool"), ("Wide", "Suede"), ("Straw", "Yarn"), ("Cloak", "Wool"),
                     ("Mantle", "Wool"), ("Bundle", "Hide"), ("Boots", "Hide"), ("Bracers", "Hide"), ("Bag", "Hide"), ("Skirt", "Linen"), ("Blindfold", "Linen")):
        if n in got:
            out[n] = [(ready(got[n]), sheet)]
    for n, sheet in (("Mail", "Mail"), ("Kettle", "Plate"), ("Helm", "Plate"), ("Halfplate", "Plate"), ("Harness", "Plate")):
        out[n] = [(ready(got[n], False), sheet)]
    return out
