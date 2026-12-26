"""Cloth over the breast is one smooth lined surface (W23-A): how far it stands up anywhere there, in millimetres.

    python tools/humans/lined.py     every upper piece of the installed .glb files, a table; writes cloth_lined.json beside
                                     this file, which tests/test_w23_lined.gd holds against the files and the outfits

heights() asks a piece as it is drawn: between its corners the surface is curved by their normals, only what lies outermost
counts, and each point is compared along the cloth's own normal with the one curved surface (a quadric) that the ring
13 to 24 mm round it makes. The round of a breast leaves 0.1 to 0.3 mm of that; a small shape of the body under the cloth
stands up in it by its own height. Edges and what is sewn on (bows, laces) are not asked. LIMIT is what a build allows."""
import copy
import hashlib
import json
import os
import struct
import sys
import types

import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree

LIMIT = 0.5  # mm, on the breast in every shape and wherever it is asked in the shape it is cut in
BEND = 0.8  # mm, more than NEAR over the breast while she stands, sits or walks: there the chest itself bends, right across
NEAR = 0.05  # metres
IN, OUT = 0.0135, 0.0245  # metres, the ring
STEP = 0.0028
BUST = {"petite": 1.4, "slim": 1.4, "middle": 1.38, "hourglass": 1.38, "tall": 1.4, "round": 1.39, "matron": 1.36, "elder": 1.37, "hunter": 1.4, "smith": 1.4, "hero_aurora": 1.37}  # Form.bust of each body, metres
SHAPES = ("Stand", "Sit", "Sit_Talk 1", "Walk_Slow 1", "Walk_Slow 4.5", "Walk_Slow 8", "Walk_Slow 13", "Walk_Slow 16.5", "Walk_Slow 20")  # of modern_poses.json, asked besides the shape it is cut in: both heels land, both legs pass, both widest steps
JOINTED = {"Body": "", "Abdomen": "Body", "Torso": "Abdomen", "Chest": "Torso", "Neck": "Chest", "Head": "Neck", "Shoulder.L": "Chest", "UpperArm.L": "Shoulder", "LowerArm.L": "UpperArm",
           "Shoulder.R": "Chest", "UpperArm.R": "Shoulder", "LowerArm.R": "UpperArm"}
FOLDS = {"M_Tube": [(np.array([0.0, 1.476, 0.0]), 0.0865)]}  # modern.gathered(): the folds under its bow


def sheet(v, n, t):
    """The cloth itself: corners at one place are one, and small things sewn on are left out."""
    _, first, back = np.unique(np.round(v, 5), axis=0, return_index=True, return_inverse=True)
    q = back.ravel()[t]
    q = q[(q[:, 0] != q[:, 1]) & (q[:, 1] != q[:, 2]) & (q[:, 2] != q[:, 0])]
    p, m = v[first], np.zeros((len(first), 3))
    np.add.at(m, back.ravel(), n)
    m = m / np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)
    whole = connected_components(coo_matrix((np.ones(q.size), (q.ravel(), np.roll(q, 1, 1).ravel())), shape=(len(p),) * 2), directed=False)[1][q[:, 0]]
    c = p[q].mean(1)
    size = np.linalg.norm(np.cross(p[q[:, 1]] - p[q[:, 0]], p[q[:, 2]] - p[q[:, 0]]), axis=1) * (c[:, 2] > 0.02) * (c[:, 1] > 1.2) * (c[:, 1] < 1.52)
    much = np.bincount(whole, size)
    return p, m, q[much[whole] > 0.15 * much.max()]


def fullest(p):
    """The height at which a piece stands out furthest."""
    k = (np.abs(p[:, 0]) > 0.04) & (np.abs(p[:, 0]) < 0.12) & (p[:, 1] > 1.30) & (p[:, 1] < 1.46)
    return float(p[k][np.argmax(p[k, 2]), 1]) if k.any() else None


def heights(v, n, t, bust=None, but=(), deep=0.065):
    """-> rows (mm, x, height over the bust in metres), one for every 4 mm of cloth over the breast. `but`: (point, radius)
    where the cloth is meant to have folds."""
    p, n, t = sheet(np.asarray(v, float), np.asarray(n, float), np.asarray(t))
    bust = fullest(p) if bust is None else bust
    none = np.zeros((0, 3))
    if bust is None:
        return none
    c = p[t]
    k = (c[:, :, 2].max(1) > 0) & (np.abs(c[:, :, 1].mean(1) - bust) < deep + 0.06)
    t, c = t[k], c[k]
    if not len(t):
        return none
    e = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), 1)
    e, many = np.unique(e, axis=0, return_counts=True)
    e = e[many == 1]
    rim = (p[e[:, 0]][:, None] + (p[e[:, 1]] - p[e[:, 0]])[:, None] * np.linspace(0, 1, 9)[None, :, None]).reshape(-1, 3)
    area = np.linalg.norm(np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]), axis=1) / 2
    i = np.repeat(np.arange(len(c)), np.maximum(np.ceil(area / STEP ** 2 * 1.6).astype(int), 1))
    r = np.random.default_rng(1).random((len(i), 2))
    r[:, 0] = np.sqrt(r[:, 0])
    b = np.stack([1 - r[:, 0], r[:, 0] * (1 - r[:, 1]), r[:, 0] * r[:, 1]], 1)
    flat, m = np.einsum("nk,nkj->nj", b, c[i]), n[t[i]]
    s = flat - 0.5 * np.einsum("nk,nkj->nj", b, m * np.einsum("nkj,nkj->nk", flat[:, None] - c[i], m)[..., None])
    m = np.einsum("nk,nkj->nj", b, m)
    m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-9)
    tree = cKDTree(s)
    under = np.zeros(len(s), bool)
    for d in (0.004, 0.007, 0.010, 0.014):  # another layer over it: this one is not seen
        far, j = tree.query(s + m * d, distance_upper_bound=0.0028)
        ok = np.isfinite(far)
        under[ok] |= ((m[ok] * m[j[ok]]).sum(1) > 0.5) & (((s[j[ok]] - s[ok]) * m[ok]).sum(1) > 0.0015)
    s, m = s[~under], m[~under]
    if len(s) < 100:
        return none
    tree = cKDTree(s)
    at = s[np.unique(np.round(s / 0.004).astype(int), axis=0, return_index=True)[1]]
    at = at[(np.abs(at[:, 0]) > 0.03) & (np.abs(at[:, 0]) < 0.140) & (np.abs(at[:, 1] - bust) < deep)]
    if len(rim) and len(at):
        at = at[cKDTree(rim).query(at)[0] > OUT * 0.85]
    for where, wide in but:
        at = at[np.linalg.norm((at - where)[:, :2], axis=1) > wide]
    got = []
    for q, near in zip(at, tree.query_ball_point(at, OUT)):
        near = np.array(near)
        d = s[near] - q
        up = m[near][(d * d).sum(1) < 0.006 ** 2].mean(0)
        long = np.linalg.norm(up)
        if not long > 0.8 or up[2] < 0.45 * long:
            continue  # beside, not before the breast
        up /= long
        a = np.cross([0, 1.0, 0], up)
        a /= np.linalg.norm(a)
        x, y, h = d @ a, d @ np.cross(up, a), d @ up
        ok = (m[near] @ up > 0.2) & (np.abs(h) < 0.02)
        x, y, h = x[ok], y[ok], h[ok]
        far = np.hypot(x, y)
        ring, mid = far > IN, far < 0.004
        if not mid.any() or np.histogram(np.arctan2(y, x)[ring], 12, (-np.pi, np.pi))[0].min() < 3:
            continue
        fit = np.linalg.lstsq(np.stack([np.ones(len(x)), x, y, x * x, x * y, y * y], 1)[ring], h[ring], rcond=None)[0]
        got.append(((h[mid].mean() - fit[0]) * 1000, q[0], q[1] - bust))
    return np.array(got).reshape(-1, 3)


def worst(v, n, t, bust=None, but=()):
    """-> (mm, x, metres over the bust) where it stands up most, or None where nothing of it spans a breast."""
    got = heights(v, n, t, bust, but)
    return tuple(float(a) for a in got[np.argmax(got[:, 0])]) if len(got) else None


def thinned(piece, target, held, more=(1.0, 1.15, 1.35), ask=None):
    """Piece.thin(), but never so far that the lined round over a breast comes out as flats and points: then it keeps more,
    where `more` allows that: the old dresses have no triangle to spare. `ask`: a stricter question than worst(), asked()."""
    ask = ask or (lambda q: (worst(q.verts, q.normals, q.tris) or (0.0,))[0])
    best, least = None, 0.0
    # with other points kept the same number of triangles may lie better: that is tried before more of them are spent
    first = [(more[0], a) for a in (0.018, 0.0155, 0.022, 0.0135, 0.020)] + [(b, 0.018) for b in more[1:]]
    for k, (share, step) in enumerate(first + [(more[0], a) for a in (0.0145, 0.0168, 0.0190, 0.0250, 0.0120)] + [(b, a) for b in more[1:] for a in (0.0155, 0.022, 0.0135, 0.020)]):
        if k >= len(first) and least <= LIMIT:  # the last ones only for a piece that would be refused
            break
        got = copy.copy(piece)
        got.thin(int(target * share), held(got, step))
        high = ask(got)
        if best is None or high < least - 0.05 or high <= LIMIT * 0.95 < least or high <= LIMIT < least:  # more triangles only where they help
            best, least = got, high
        if len(got.tris) == len(piece.tris) or least <= LIMIT * 0.95:
            break
    return best


def shapes(form):
    """{name: (bones, 3, 4)}: how she stands, sits and walks, in her own metres. The turns are those of modern_poses.json,
    which are Aurora's; each bone turns round its own joint of this body here."""
    book = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "modern_poses.json")))
    at_rest = form.frame.back(np.array([form.joints[b] for b in JOINTED], float), np.zeros((len(JOINTED), 3)))[0]
    out = {}
    for name in SHAPES:
        got = {}
        for b, j in zip(JOINTED, at_rest):
            up = JOINTED[b] and JOINTED[b] + (b[-2:] if JOINTED[b] in ("Shoulder", "UpperArm") else "")
            turn = np.array(book[name][b]).reshape(3, 4)[:, :3]
            at = got[up][:, :3] @ j + got[up][:, 3] if up else j
            got[b] = np.concatenate([turn, (at - turn @ j)[:, None]], 1)
        # a hand goes with its arm, hips and legs with the body: none of them has a share in the breast
        out[name] = np.array([got[b] if b in got else got["LowerArm" + b[-2:]] if b[:3] in ("Wri", "Ind", "Mid", "Rin", "Pin", "Thu") else got["Body"] for b in form.bones])
    return out


def moved(form, v, n, t, w, m, least=0.01):
    """A piece as the game skins it (four bones a corner) in one of shapes(), seen from her own trunk and in the metres it was
    cut in, without its sleeves: what hangs beside the breast is not on it."""
    w = w.copy()
    w[w < np.sort(w, 1)[:, -4][:, None]] = 0
    w[w < least] = 0  # as paint.four() writes them
    w = w / w.sum(1, keepdims=True)
    v, n = form.frame.back(v, n)
    trunk = m[form.ix["Torso"]]
    p = (np.einsum("nb,bij,nj->ni", w, m, np.concatenate([v, np.ones((len(v), 1))], 1)) - trunk[:, 3]) @ trunk[:, :3]
    q = np.einsum("nb,bij,nj->ni", w, m[:, :, :3], n) @ trunk[:, :3]
    f = form.frame
    q = q / np.stack([np.full(len(p), f.wide), np.interp(p[:, 1], f.y, np.gradient(f.to, f.y)), np.full(len(p), f.wide)], 1)
    arm = w[:, [i for i, b in enumerate(form.bones) if b.startswith(("UpperArm", "LowerArm", "Wrist"))]].sum(1)
    return f.bend(p), q / np.maximum(np.linalg.norm(q, axis=1, keepdims=True), 1e-9), t[arm[t].max(1) < 0.45]


def everywhere(form, p, posed, but=()):
    """-> where a Piece stands up most in the shape it is cut in or on the breast in any of `posed` (shapes()), and where it does
    over the breast in those: (mm, x, metres over the bust, shape) each, or None."""
    on, over = [], []
    cut = worst(p.verts, p.normals, p.tris, form.bust, but)
    if cut:
        on.append((*cut, "cut"))
    for name, m in posed.items():
        got = heights(*moved(form, p.verts, p.normals, p.tris, p.weights, m, getattr(p, "least", 0.01)), form.bust, but)
        for rows, to in ((got[got[:, 2] <= NEAR], on), (got[got[:, 2] > NEAR], over)):
            if len(rows):
                to.append((*(float(a) for a in rows[np.argmax(rows[:, 0])]), name))
    return max(on) if on else None, max(over) if over else None


def asked(form, but=()):
    """For thinned(), of a woman's form: how much of what prove() allows a piece uses up, as millimetres of LIMIT, in the shape it is cut in and in
    all of SHAPES."""
    if not hasattr(form, "frame"):
        return None  # a man, a child
    if not hasattr(form, "_hard"):
        form._hard = shapes(form)

    def ask(p):
        on, over = everywhere(form, p, form._hard, but)
        return max(on[0] if on else 0.0, over[0] * LIMIT / BEND if over else 0.0)
    return ask


def prove(form, pieces, folds={}):
    """Stops a build whose cloth shows anything of the breast under it: {piece: [Piece]}, folds {piece: [(point, radius)]}.
    No switch turns this off. What it found is left in form.lined and, over the breast while she moves, in form.bent."""
    form.lined, form.bent = {}, {}
    if min(abs(form.bust - y) for y in BUST.values()) > 0.004:
        raise SystemExit(f"a body with its breast at {form.bust:.3f} m: put it in lined.BUST, or its file is asked in the wrong place")
    posed = shapes(form)
    for n, many in pieces.items():
        got = [everywhere(form, p, posed, folds.get(n, ())) for p in many]
        for k, to in enumerate((form.lined, form.bent)):
            some = [g[k] for g in got if g[k]]
            if some:
                to[n] = tuple(round(x, 3) if not isinstance(x, str) else x for x in max(some))
    bad = {n: g for n, g in form.lined.items() if g[0] > LIMIT} | {n + " above": g for n, g in form.bent.items() if g[0] > BEND}
    print("cloth over the breast, mm it stands up anywhere (%.1f allowed):" % LIMIT, {n: g[0] for n, g in form.lined.items()}, "above it as she moves (%.1f):" % BEND, {n: g[0] for n, g in form.bent.items()}, flush=True)
    if bad:
        raise SystemExit(f"cloth is not smooth over the breast (mm, x, metres over the bust, shape; {LIMIT} allowed, above it {BEND}): {bad}")


def glb(path):
    """-> the document of a .glb and a function that gives an accessor of it as an array."""
    blob = open(path, "rb").read()
    n = struct.unpack("<I", blob[12:16])[0]
    doc, at0 = json.loads(blob[20:20 + n]), 28 + n

    def get(i):
        a = doc["accessors"][i]
        view = doc["bufferViews"][a["bufferView"]]
        size = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}[a["type"]]
        kind = np.dtype({5126: "<f4", 5123: "<u2", 5125: "<u4", 5121: "u1", 5122: "<i2", 5120: "i1"}[a["componentType"]])
        wide = kind.itemsize * size
        step = view.get("byteStride", 0) or wide
        raw = np.frombuffer(blob, np.uint8, step * (a["count"] - 1) + wide, at0 + view.get("byteOffset", 0) + a.get("byteOffset", 0))
        return np.ascontiguousarray(np.lib.stride_tricks.as_strided(raw, (a["count"], wide), (step, 1))).view(kind).reshape(a["count"], size)
    return doc, get


BANDS = ("D_Bandtop", "D_Bandtop_L1", "D_Bandtop_L2", "D_Bandtop_L3")  # cast_dress.py: the band top and its nets for further off


def to_cut(form, v, n):
    """Points and normals in her own metres -> in the metres cloth is cut in."""
    f = form.frame
    n = n / np.stack([np.full(len(v), f.wide), np.interp(v[:, 1], f.y, np.gradient(f.to, f.y)), np.full(len(v), f.wide)], 1)
    return f.bend(v), n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def installed(path, names, form):
    """{piece: everywhere()} of the pieces `names` of a .glb, as they are cut and in every shape of shapes(), as the build asks them."""
    doc, get = glb(path)
    joints = [form.ix.get(doc["nodes"][j]["name"], form.ix["Body"]) for j in doc["skins"][0]["joints"]]
    posed = shapes(form)
    out = {}
    for mesh in doc["meshes"]:
        parts = [q for q in mesh["primitives"] if "TEXCOORD_3" in q["attributes"]]
        if mesh["name"] not in names or not parts:
            continue
        v, n, t, w, o = [], [], [], [], 0
        for part in parts:
            a = part["attributes"]
            v.append(np.concatenate([get(a["TEXCOORD_2"])[:, :2], get(a["TEXCOORD_3"])[:, :1]], 1).astype(float))
            k = get(a["NORMAL"])[:, :3].astype(float)
            t.append(get(part["indices"]).astype(int).reshape(-1, 3) + o)
            n.append(k / np.maximum(np.linalg.norm(k, axis=1, keepdims=True), 1e-9))
            o += len(k)
            to, much = np.array(joints)[get(a["JOINTS_0"]).astype(int)], get(a["WEIGHTS_0"]).astype(float)
            m = np.zeros((len(k), len(form.bones)))
            for c in range(4):
                np.add.at(m, (np.arange(len(k)), to[:, c]), much[:, c])
            w.append(m / m.sum(1, keepdims=True))
        v, n, t, w = (np.concatenate(x) for x in (v, n, t, w))
        # the normals are written in the space of the mesh: turned to the rest shape as its faces are
        face = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
        a, _, b = np.linalg.svd(face.T @ n[t].mean(1))
        n = n @ (a @ np.diag([1, 1, np.linalg.det(a @ b)]) @ b).T
        if os.path.basename(path).startswith("drape_"):  # these are kept in her own metres
            v, n = to_cut(form, v, n)
        got = everywhere(form, types.SimpleNamespace(verts=v, normals=n, tris=t, weights=w, least=0.0), posed, FOLDS.get(mesh["name"], ()))
        if got[0]:
            out[mesh["name"]] = got
    return out


def forms():
    """(name, cuts.Form) of the ten bodies and of the heroine with tops of her own, as their builds make them. Writes nothing."""
    here = os.path.dirname(os.path.abspath(__file__))
    sys.path[:0] = [here, os.path.dirname(here)]
    import build_modern as bm
    import modern
    base = bm.mh.Base(bm.mh.Store(os.path.join(bm.bh.ROOT, ".cache", "dl")))
    model = bm.bh.Body(base, bm.bh.RECIPES["wanderer"])
    bones = bm.rigs.Rig(bm.bh.ru, os.path.join(bm.bh.CHARS, "wick.glb")).bones
    folk = {"hero_aurora": json.load(open(os.path.join(here, "heroes.json"), encoding="utf8"))["women"]["aurora"]["body"]}
    for b in BUST:
        form = bm.women.figure(base, bones, bm.bw.BOOK["bodies"]["folk_w_" + folk.get(b, b)], model)[-1]
        if b in folk:
            form = modern.hero_form(form, np.load(os.path.join(bm.bh.ROOT, ".cache", "heroes", b[5:] + "_body.npz"), allow_pickle=True))
        yield b, form


def main():
    root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
    models = os.path.join(root, "assets", "models")
    got, said, names = {}, {}, ()
    only = sys.argv[1].split(",") if len(sys.argv) > 1 else BUST  # some bodies alone: a look, nothing is written
    for b, form in forms():
        import modern
        import women
        names = modern.CHEST + ("M_Bikini_top",) + BANDS + women.CHEST
        if b not in only:
            continue
        got[b] = {}
        for path in (os.path.join(models, "modern", b + ".glb"), os.path.join(models, "modern", f"drape_{b}.glb"), os.path.join(models, "characters", f"folk_w_{b}.glb")):
            if os.path.exists(path):
                got[b].update(installed(path, names, form))
                said[os.path.relpath(path, root).replace(os.sep, "/")] = hashlib.md5(open(path, "rb").read()).hexdigest()
        print(b, file=sys.stderr, flush=True)
    for k, title in enumerate(("on the breast", "above it as she moves")):
        print("%-14s" % "mm" + "".join("%10s" % b[:9] for b in got), "", title)
        for n in names:
            print("%-14s" % n + "".join("%10s" % ("%.2f" % got[b][n][k][0] if n in got[b] and got[b][n][k] else "-") for b in got))
    if len(got) < len(BUST):
        return
    book = {"_comment": "Written by tools/humans/lined.py: how far the cloth of every upper piece stands up over the breast in one spot, in mm, on every body: [on the breast in any shape, above it as she moves], and the .glb files that was measured on.",
            "limit": LIMIT, "bend": BEND, "files": said, "bodies": {b: {n: [round(g[k][0], 2) if g[k] else 0.0 for k in (0, 1)] for n, g in got[b].items()} for b in got}}
    path = os.path.join(root, "tools", "humans", "cloth_lined.json")
    with open(path, "w", encoding="utf8", newline="\n") as f:
        f.write(json.dumps(book, indent="\t") + "\n")


if __name__ == "__main__":
    main()
