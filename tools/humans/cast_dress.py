"""W28's draped clothes cut for the ten bodies of the cast (W23-A): each body as the dressmaker's dummy those clothes are cut
on (drape_body.Dummy), and what is cut on it. Nothing of W28's is changed here: their code cuts, this only hands it a body.
A dummy stands in metres in which her shoulders are as high as those of the woman the code was written on (`scale`), for
it looks for waist and breast at her heights; what is cut goes back into the body's own metres at the end."""
import contextlib
import copy
import io
import itertools
import json
import os
import types

import numpy as np
from scipy import ndimage
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components

import cuts
import drape_body
import drape_net as net
import drape_check as dc
import drape_ease
import drape_levels as levels
import drape_spots as spots
import drape_verdict as verdict
import drape_skirts as skirts
import drape_tops as tops
import drape_write
import geom
import lined
import paint
from drape_body import ease

HERE = os.path.dirname(os.path.abspath(__file__))
CACHE = os.path.normpath(os.path.join(HERE, "..", "..", ".cache", "cast"))  # not W28's: only so much is kept there, and theirs would be made over and over
SHOULDER = 1.400  # metres: how high her upper arm begins on whom drape_*.py was written
PRESS = 0.004  # metres the band top may lie inside the evened round of her chest
SHEET, SIZE = "cast_tubes", (2048, 1024)  # one for all ten: baked from the body REF, whose measures are in cast_band.json
REF = "middle"
BOOK = os.path.join(HERE, "cast_band.json")
HEM_OFF = verdict.FRONT  # mm the front hem may stand off her thighs, W28's own limit
SHARES = (1.0, 0.70, 0.42, 0.135)  # of the band top's triangles in each level (its own: with drape_write.SHARES the wide nets stood up in points)
FINGERS = ("Index", "Middle", "Ring", "Pinky", "Thumb")
UP = {"Body": "", "Hips": "Body", "Abdomen": "Body", "Torso": "Abdomen", "Chest": "Torso", "Neck": "Chest", "Head": "Neck", "Shoulder": "Chest",
      "UpperArm": "Shoulder", "LowerArm": "UpperArm", "Wrist": "LowerArm", "UpperLeg": "Hips", "LowerLeg": "UpperLeg", "Foot": "LowerLeg"}


def drawn(form):
    """Which points of the body are ever drawn as skin: what women.skin() and women.free() show. Breast and lap are not."""
    import women
    s, _ = form.limb(form.v)
    v, ix = form.v, form.ix
    head = form.w[:, ix["Head"]] + form.w[:, ix["Neck"]]
    show = (head > 0.12) | ((v[:, 1] > np.where(v[:, 2] > 0.02, 1.352 + 0.9 * np.clip(np.abs(v[:, 0]) - 0.03, 0, 0.12), 1.44)) & (form.armhole < 0.62)) | ((form.armhole > 0.5) & (s > 0.42))
    legs, waist, arms = women.free(form)
    return show | legs | waist | arms


def dummy(form, name):
    """-> drape_body.Dummy of one body of the cast."""
    drape_body.CACHE = drape_ease.CACHE = CACHE
    os.makedirs(CACHE, exist_ok=True)
    named = list(form.joints)
    joints = form.frame.back(np.array([form.joints[j] for j in named], float), np.zeros((len(named), 3)))[0]
    k = SHOULDER / joints[named.index("UpperArm.L"), 1]
    own = form.frame.back(form.v, np.zeros_like(form.v))[0] * k
    shown, soft = drawn(form), own.copy()
    for _ in range(16):  # what is never drawn has no shape of its own to be cut after, only the figure
        soft = 0.5 * soft + 0.5 * cuts.average(soft, form.e, form.count)
    much = (~shown).astype(float)
    for _ in range(3):  # and none at its rim, where it meets what is drawn
        much = np.minimum(much, cuts.average(much, form.e, form.count)[:, 0])
    own += (soft - own) * (much * (form.v[:, 1] > form.waist) * (form.arm < 0.3))[:, None]
    path = os.path.join(CACHE, name + "_dummy.npz")
    np.savez(path, own=own, v=form.v, tris=form.tris, w=form.w, bones=np.array(form.bones), drawn=shown)
    D = drape_body.Dummy(path, form.bones, dict(zip(named, joints * k)))
    D.scale = k
    return D


def poses(D, names=None):
    """{name: (bones, 3, 4)} of modern_poses.json for this body: the turns of the book, each bone about its own joint of hers."""
    with open(os.path.join(HERE, "modern_poses.json"), encoding="utf8") as f:
        book = json.load(f)
    out = {}
    for name in names or book:
        got = {"": np.eye(3, 4), "Root": np.eye(3, 4)}

        def of(b):
            if b not in got:
                kind, side = (b[:-2], b[-2:]) if b[-2:] in (".L", ".R") else (b, "")
                if kind.startswith(FINGERS) or kind == "PT":
                    got[b] = of(("Foot" if kind == "PT" else "Wrist") + side)  # fingers and toes go with hand and foot
                else:
                    up = UP[kind] + (side if UP[kind] + side in D.ix else "")
                    m, j = of(up), D.joints[b]
                    turn = np.array(book[name][b], float).reshape(3, 4)[:, :3]
                    got[b] = np.concatenate([turn, (m[:, :3] @ j + m[:, 3] - turn @ j)[:, None]], 1)
            return got[b]
        out[name] = np.array([of(b) for b in D.bones])
    return out


def band(D, form):
    """W28's band top for one body: strapless, wide, plain and lined. Its edge lies as high over the whole chest as on Aurora: at
    Form.modest, under which no neckline of the cast goes, and 48 mm lower under the arms. -> the patch, as drape_looks._tubes() cuts it"""
    modest = form.frame.back(np.array([[0, form.modest, 0.0]]), np.zeros((1, 3)))[0][0, 1] * D.scale
    over = max(0.027, modest - D.blank["chest"][1])
    book = poses(D)
    asked = {n: book[n] for n in ("Stand", "Sit", "Walk_Slow 8", "Walk_Slow 20", *[k for k in book if k.startswith(("Dance_reel", "Dance_candle", "Dance_two"))][::8])}
    q = tops.tube(D, gathered=0.0, over=over, under=0.048 - over, turn=(0.98, 1.50), poses=tops.raised(D, book["Stand"]) | asked)[0]
    return calmed(D, q)


def calmed(D, q, wide=6.5):
    """The ring before her in one even round from arm to arm, points and weights: on these bodies the fold in front of the armpit lies
    nearer to the breast than on Aurora, and where the cloth begins to follow it, it bent. `wide`: cells of 3 mm it is evened over."""
    p, w, (a, b) = q.p.copy(), q.w, (q.fold[0], len(q.p) - q.fold[1])
    main = p[a:b]
    mid = np.stack([0 * main[..., 1], main[..., 1], D.middle(main[..., 1])], -1)
    far = np.linalg.norm(main - mid, axis=-1)
    even = lambda x, *more: ndimage.gaussian_filter(x, (wide, wide, *more), mode=("nearest", "wrap", "nearest")[:x.ndim])
    ring = lambda x: np.concatenate([x[:, :-1], x[:, :1]], 1)
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(main, axis=0), axis=2).mean(1))])
    k = ease(1.85, 1.45, np.abs(np.arctan2(main[..., 0], main[..., 2] - mid[..., 2]))) * (ease(0.004, 0.030, run) * ease(0.002, 0.020, run[-1] - run))[:, None]
    x = far
    for _ in range(3):
        soft = even(x[:, :-1])
        soft = soft + even(x[:, :-1] - soft)  # the great round stays as it is
        x = x + (ring(np.concatenate([soft, soft[:, :1]], 1)) - x) * k
    lack = np.maximum(far - 0.0015 - x, 0)  # what is evened comes in on her nowhere by more than that
    x = x + tops.let_out(lack, 0.003) * k
    # nor does it press her flatter than she is: these figures are fuller there than the one it was written on
    th = np.arctan2(main[..., 0], main[..., 2] - mid[..., 2])
    her = np.linalg.norm(D.round(D.closed(0.11, 4), th, main[..., 1], 0.0) - mid, axis=-1)
    for _ in range(6):
        lack = np.maximum(her - PRESS - x, 0) * k
        if lack.max() < 0.0005:
            break
        more = tops.let_out(lack, 0.003)
        for _ in range(2):
            more = np.concatenate([(m := even(more[:, :-1])), m[:, :1]], 1)
        x = x + more * k
    p[a:b] = mid + (main - mid) * (x / far)[..., None]
    p[:a] += p[a] - q.p[a]
    p[b:] += p[b - 1] - q.p[b - 1]
    at = np.clip(np.arange(len(p)), a, b - 1) - a
    v = w.copy()
    for _ in range(2):
        soft = even(v[:, :-1], 0)
        v = v + (np.concatenate([soft, soft[:, :1]], 1) - v) * k[at][..., None]
    # the file keeps four bones a point: what the pelvis and the neck have of it goes to the bones next to them, and a fifth fades out
    for a_, b_ in (("Body", "Abdomen"), ("Neck", "Chest")):
        v[..., D.ix[b_]] += v[..., D.ix[a_]]
        v[..., D.ix[a_]] = 0
    v = np.maximum(v - np.sort(v, -1)[..., -5][..., None], 0)
    q.p, q.w, q.plain = p, v / v.sum(-1, keepdims=True), p[a:b]
    q.n = q.normals(p)
    return q


def net_of(q, share, wide=2.4, behind=0.0015, all_=0.0):
    """One level of the band top as drape_write.garment() wants it. A wide net is lifted off what it cuts short; W28 lifts each
    point by its own need, which on a chest makes points: here the lift is one soft field. `wide`: cells its lift is evened over; `behind`: metres more behind her arms, where each point keeps its own lift; `all_`: metres more everywhere."""
    own = levels.lifts

    def soft(patches, *a, **k):
        got = own(patches, *a, **k)
        for (i, name), go in got.items():
            size = len(q.rows), len(q.cols)
            far = np.linalg.norm(go, axis=1).reshape(size)[:, :-1]
            far = ndimage.gaussian_filter(ndimage.maximum_filter(far, 3, mode=("nearest", "wrap")), wide, mode=("nearest", "wrap"))
            way = levels.outward(q, q.n, drape_write.edges(q))[np.ix_(q.rows, q.cols)]
            x = q.p[np.ix_(q.rows, q.cols)]
            k = ease(1.75, 1.35, np.abs(np.arctan2(x[..., 0], x[..., 2])))[..., None]
            go = go.reshape(*size, 3) + way * behind
            got[i, name] = (go + (way * np.concatenate([far, far[:, :1]], 1)[..., None] - go) * k + way * all_).reshape(-1, 3)
        return got
    levels.lifts = soft
    try:
        return drape_write.joined([q], share, {})
    finally:
        levels.lifts = own


TRIED = [(1.0, 2.4, 0.0015), (1.0, 2.4, 0.0030), (1.0, 2.4, 0.0015, 0.0008), (1.0, 2.4, 0.0015, 0.0016), (0.90, 2.4, 0.0015), (1.0, 3.2, 0.0015), (1.10, 1.6, 0.0015), (0.90, 3.2, 0.0030), (1.06, 2.4, 0.0008),
         (1.06, 2.0, 0.0030), (0.95, 2.8, 0.0022), (1.0, 1.2, 0.0022), (1.15, 2.4, 0.0030), (0.85, 2.0, 0.0030), (1.2, 1.6, 0.0030), (1.3, 2.4, 0.0015)]


def smoothest(D, form, q, share, posed, when, level):
    """A wide net cuts the round of the chest into flats, and where the cuts fall is another matter on each body: the first of a few
    that keeps lined.py's limits and lets no skin through, else the best of them. -> (net, faults, over the breast, above it)"""
    best = None
    for much, *more in TRIED:
        if level == 0 and much != 1.0:
            continue
        g = net_of(q, min(share * much, 1.0), *more)
        on, over = lined.everywhere(form, in_cut(D, form, g), posed)
        on, over = (on[0] if on else 0.0), (over[0] if over else 0.0)
        with contextlib.redirect_stdout(io.StringIO()):
            bad = levels.judge(D, "D_Bandtop", {"D_Bandtop": g}, level, when)
        worst = max(on / lined.LIMIT, over / lined.BEND) + 10 * len(bad)
        if best is None or worst < best[0]:
            best = worst, g, bad, on, over
        if worst <= 0.94 or worst <= 1.0 and level > 1:
            break
    return best[1:]


# ---- a seated shape for the skirts of modern.py that reach the knee

SEAT = {"M_Kneeskirt": 0.88, "M_Knitdress": 0.78, "M_Shirtdress": 0.84}  # of her thigh from the hip joint that the front hem reaches when she sits
FALLS = 0.13  # metres under her waist where the cloth leaves the belly and goes out over her thighs
ROOM = 0.010  # metres of air under a seated skirt: the shorts are 4.5 mm thick, and its net is wide
LAP = 0.009  # metres the folds stand off her lap at most


class Lap(skirts.Carried):
    """W28's seated coat for a longer skirt: from `top` to `hem` (metres as she stands), the hem over her thighs at `share` of them."""

    def __init__(self, D, m, top, hem, share):
        self.D, self.poses, self.shapes, self.tops = D, {"Sit": m}, {"Sit": "Sit"}, {}
        self.th, self.y = np.linspace(-np.pi, np.pi, 145), np.linspace(top, hem - 0.015, 90)
        longer = copy.copy(D)
        longer.waist, longer.crotch = top + 0.02, hem + 0.20
        far = skirts.reach_round(longer, D.dots[D.dot_arm < 0.25])
        self.rest = np.stack([(f := skirts.read_round(far, self.th[None], self.y[:, None])) * np.sin(self.th), np.repeat(self.y[:, None], 145, 1), D.middle(self.y)[:, None] + f * np.cos(self.th)], -1)
        was = skirts.SEATED, skirts.HEM, skirts.BAND
        skirts.SEATED, skirts.HEM, skirts.BAND = share, D.crotch - hem, top - (D.waist - FALLS)
        try:
            self.posed = {"Sit": self.seated("Sit")}
        finally:
            skirts.SEATED, skirts.HEM, skirts.BAND = was


def parts(piece):
    """Which of a piece's sewn parts every point belongs to; points in one place are one point."""
    n, place = len(piece.verts), piece.place
    t = place[piece.tris]
    a, b = np.concatenate([t[:, 0], t[:, 1]]), np.concatenate([t[:, 1], t[:, 2]])
    k = connected_components(coo_matrix((np.ones(len(a)), (a, b)), (place.max() + 1,) * 2), False)[1]
    return k[place]


def seated(D, form, share, piece, m):
    """The shape "Sit" of a skirt: -> (points, normals) as they lie in the rest shape of her own metres, as build_modern.write() has them.
    Its folds are kept over W28's seated coat; what hangs from the ring at her knee (Piece.hang) is hung in the shader, and that is
    reckoned with here: there a point is shown at the pose of (point - hang) and the hang straight down from it."""
    k = D.scale
    v, n = form.frame.back(piece.verts, piece.normals)
    v = v * k
    down = v - form.frame.back(piece.verts - piece.hang, piece.normals)[0] * k
    down[np.abs(piece.hang).sum(1) == 0] = 0
    kind = np.unique(parts(piece), return_inverse=True)[1]
    low = [v[kind == c][:, 1].min() for c in range(kind.max() + 1)]
    skirt = kind == int(np.argmin(low))  # not the shorts sewn in, nor the bodice
    top, hem = float(v[skirt][:, 1].max()) - 0.004, float(v[skirt][:, 1].min())
    lap = Lap(D, m, min(top, D.waist - 0.02), hem, share)
    q = v[skirt]
    th = np.arctan2(q[:, 0], q[:, 2] - D.middle(q[:, 1]))
    at = np.stack([(lap.y[0] - q[:, 1]) / (lap.y[0] - lap.y[1]), (th + np.pi) / (2 * np.pi) * 144])
    read = lambda f: np.stack([ndimage.map_coordinates(f[..., j], at, order=1, mode="nearest") for j in range(f.shape[-1])], -1)
    flat = lambda f: f.reshape(*f.shape[:2], -1)
    base = lap.posed["Sit"]
    off = np.einsum("nji,nj->ni", read(flat(lap.frames(lap.rest))).reshape(-1, 3, 3), q - read(lap.rest))
    ahead = read(flat(lap.frames(base))).reshape(-1, 3, 3)
    up = ahead[:, 1, 2]
    most = LAP + (0.060 - LAP) * ease(0.60, 0.10, np.abs(up))  # at her sides the folds may stand; on her lap and under her they lie
    least = 0.007 - 0.005 * ease(-0.5, -0.9, up)
    o = off[:, 2] * (0.75 - 0.60 * ease(-0.35, -0.80, up))
    o = least + (most - least) * np.tanh(np.maximum(o - least, 0) / (most - least))
    x = read(base) + ahead[:, :, 0] * off[:, :1] * 0.5 + ahead[:, :, 2] * o[:, None]
    her, mine = drape_ease.Skin(D, m), np.cumsum(skirt) - 1
    tris = mine[piece.tris[skirt[piece.tris].all(1)]]
    share = np.array([(i, j, 5 - i - j) for i in range(6) for j in range(6 - i)]) / 5.0
    for _ in range(6):  # and clear of her and of the shorts under it, over the whole of each wide triangle: at the back above all, where she comes out as she bends
        spot = np.einsum("sk,tkx->tsx", share, x[tris]).reshape(-1, 3)
        near, way = her.look(spot)
        lack = np.clip(ROOM - near, 0, 0.03) * (np.abs(near) < 0.03) * np.repeat(ease(-0.95, -0.75, up[tris].min(1)), len(share))
        if lack.max() < 0.001:
            break
        push, much = np.zeros_like(x), np.zeros(len(x))
        for j in range(3):
            i, k_ = np.repeat(tris[:, j], len(share)), np.tile(share[:, j], len(tris))
            np.maximum.at(much, i, lack * np.minimum(1, 1.6 * k_))
            np.add.at(push, i, way * (lack * k_)[:, None])
        n_ = push / np.maximum(np.linalg.norm(push, axis=1, keepdims=True), 1e-9)
        same = np.zeros(piece.place.max() + 1)
        np.maximum.at(same, piece.place[skirt], much)  # points in one place go together
        ways = np.zeros((len(same), 3))
        np.add.at(ways, piece.place[skirt], n_)
        ways /= np.maximum(np.linalg.norm(ways, axis=1, keepdims=True), 1e-9)
        x = x + (ways * same[:, None])[piece.place[skirt]]
    x[:, 1] = np.maximum(x[:, 1], lap.seat - 0.002)
    w = piece.weights[skirt]
    here = dc.pose(q - down[skirt], w, m) + down[skirt]  # as the game shows it without the shape
    go = ease(top - 0.015, top - 0.075, q[:, 1])[:, None]
    x = here + (x - here) * go
    out, turned = v.copy(), n.copy()
    out[skirt] = dc.unpose(x - down[skirt], w, m) + down[skirt]
    whole = dc.pose(v - down, piece.weights, m) + down
    whole[skirt] = x
    new = _normals(whole, piece)
    turn = np.einsum("nb,bij->nij", dc.four(piece.weights), m)[:, :, :3]
    new = np.linalg.solve(turn, new[..., None])[..., 0]
    new /= np.maximum(np.linalg.norm(new, axis=1, keepdims=True), 1e-9)
    new *= np.where((_normals(v, piece) * n).sum(1) < 0, -1.0, 1.0)[:, None]
    free = skirt & (np.abs(down).sum(1) == 0)  # (the shader hangs the others by their normal: that one stays)
    turned[free] = n[free] + (new[free] - n[free]) * go[free[skirt]]
    return out / k, turned / np.maximum(np.linalg.norm(turned, axis=1, keepdims=True), 1e-9), whole, skirt


def _normals(v, piece):
    """The normals of a piece in some shape, points in one place sharing theirs."""
    t = piece.tris
    f = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    n = np.zeros((piece.place.max() + 1, 3))
    for j in range(3):
        np.add.at(n, piece.place[t[:, j]], f)
    return (n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12))[piece.place]


# ---- what the build calls (tools/build_modern.py)

def asked_of(D):
    """The poses both are judged in."""
    book = poses(D)
    book |= tops.raised(D, book["Stand"])
    few = ["Walk_Slow %d" % k for k in range(0, 24, 4)] + ["Walk_Slow 4.5", "Walk_Slow 16.5", "Dance_reel 3.3", "Dance_candle 5.3", "Dance_two 3.8", "Run_Jog 3"]
    return {n: book[n] for n in book if n.startswith(("Stand", "Sit", "Arms")) or n in few}


def in_cut(D, form, g):
    """A net of the band in the metres of the cut, as lined.py measures cloth."""
    v, n = lined.to_cut(form, g["v"] / D.scale, g["n"])
    return types.SimpleNamespace(verts=v, normals=n, weights=g["w"], tris=g["tris"], least=0.0)


def side_line(p, hem=0.045):
    """drape_check.outline for the part more than `hem` over the lower edge. -> its tightest bend in cm"""
    u = p[4:-4].reshape(-1, 3)
    u = u[(np.abs(u[:, 0]) < 0.17) & (u[:, 2] > 0.02)]
    y = np.arange(u[:, 1].min() + 0.006, u[:, 1].max() - 0.030, 0.004)
    z = ndimage.gaussian_filter1d(np.array([u[np.abs(u[:, 1] - h) < 0.0035][:, 2].max() for h in y]), 2.0)
    a = np.gradient(z, y)
    bend = (-np.gradient(a, y) / (1 + a * a) ** 1.5)[4:-4][y[4:-4] > y[0] + hem]
    return round(float(100 / max(bend.max(), 1e-3)), 1)


def proved(D, form, q):
    """W28's verdict on the band and lined.py's: 0.5 mm on the breast in every shape, for all four nets. -> (the four nets, faults)"""
    when = asked_of(D)
    bad = verdict.look(D, "band", {"D_Bandtop": [q]}, when)[0]
    # her hem is no side line: leaning, its double edge read as a point there. The line is asked from 45 mm over the hem
    bad = [b for b in bad if "side line" not in b]
    bone = D.ix["Torso"]
    for n, m in when.items():
        p = (dc.pose(q.plain.reshape(-1, 3), q.w[q.fold[0]:q.fold[0] + len(q.plain)].reshape(-1, q.w.shape[-1]), m).reshape(q.plain.shape) - m[bone][:, 3]) @ m[bone][:, :3]
        if side_line(p) < dc.ROUND:
            bad.append(f"the side line of the band comes to a point in {n} ({side_line(p)} cm)")
    posed, said, made = lined.shapes(form), [], []
    for k, share in enumerate(SHARES):
        g, wrong, on, over = smoothest(D, form, q, share, posed, when, k)
        made.append(g)
        said.append((round(on, 2), round(over, 2), len(g["tris"])))
        bad += wrong
        if on > lined.LIMIT or over > lined.BEND:
            bad.append(f"level {k} of the band stands up {on:.2f} mm over the breast, {over:.2f} above it")
    print("  band top, mm it stands up over the breast, above it, and triangles, by level:", said, flush=True)
    return made, bad


def shared(D, q, book):
    """Every body's band takes its folds and seams from one sheet: seams at an edge lie as far from it as on REF, the middle is stretched."""
    long, wide, rect = q.sv[-1] / D.scale, q.su[-1], book["rect"]
    ends = 0.075

    def uv_of(s, t):
        t = t / D.scale
        t = np.interp(t, [0, ends, long - ends, long], [0, ends, book["long"] - ends, book["long"]])
        return np.stack([(rect[0] + net.PAD + 0.5 + s / wide * (rect[2] - 2 * net.PAD - 1)) / SIZE[0], (rect[1] + net.PAD + 0.5 + t / book["long"] * (rect[3] - 2 * net.PAD - 1)) / SIZE[1]], -1)
    q.uv_of = uv_of


def sheet(D, q):
    """Bakes the one sheet from the band of REF. -> its measures"""
    net.shade([q], [])
    net.pack([q], SIZE)
    maps = net.bake([q], SIZE)
    return maps, {"of": REF, "long": round(float(q.sv[-1] / D.scale), 6), "rect": [int(x) for x in q.rect]}


@contextlib.contextmanager
def every_share():
    """paint.four() without its lower limit: a hundredth of the arm moves the cloth beside it by a millimetre, dropped it would be a step."""
    own = paint.four

    def four(w):
        j = np.argsort(-w, axis=1)[:, :4]
        x = np.take_along_axis(w, j, 1)
        return np.where(x > 0, j, 0), x / x.sum(1, keepdims=True)
    paint.four = four
    try:
        yield
    finally:
        paint.four = own


def wear_band(form, name, rig):
    """Cuts the band top for one body and writes assets/models/modern/drape_<body>.glb; REF writes the sheet too. `rig`: with her joints."""
    D = dummy(form, name)
    q = band(D, form)
    if name == REF:
        maps, book = sheet(D, q)
        wrong = spots.judge({"D_Bandtop": [q]}, maps[1])
        if wrong:
            raise SystemExit(f"the sheet of the band tops: {wrong}")
        folder = os.path.normpath(os.path.join(HERE, "..", "..", "assets", "textures", "modern"))
        net.save_sheet(folder, SHEET, *maps)
        with open(BOOK, "w", encoding="utf8", newline="\n") as f:
            f.write(json.dumps(book) + "\n")
    if not os.path.exists(BOOK):
        raise SystemExit(f"the sheet of the band tops is baked with the body {REF}: build that one first")
    with open(BOOK, encoding="utf8") as f:
        shared(D, q, json.load(f))
    made, bad = proved(D, form, q)
    if bad:
        raise SystemExit(f"{name}: the band top is refused:\n  " + "\n  ".join(bad))
    for g in made:
        g["v"], g["cloth"] = g["v"] / D.scale, g["cloth"] / D.scale
    with every_share():
        return drape_write.write("drape_" + name, rig, {"D_Bandtop" + (f"_L{k}" if k else ""): (SHEET, g) for k, g in enumerate(made)})


def sit_down(form, name, got):
    """Gives the skirts of SEAT their seated shape, and asks it in every seated pose: no skin through, the front hem on her thighs."""
    D = dummy(form, name)
    book = poses(D, [n for n in ("Sit", "Sit_Talk 0", "Sit_Talk 1", "Sit_Talk 2")])
    for n in SEAT:
        (p, _), = got[n]
        tried = []
        for less, held in itertools.product((-0.04, -0.06, -0.02, 0.0, 0.02, 0.04, 0.06, 0.08, 0.10, 0.12), ("Sit", "Sit_Talk 2", "Sit_Talk 0")):  # as near her knee as it lies well: that place is another one on each body
            points, normals, _, skirt = seated(D, form, SEAT[n] - less, p, book[held])
            say = [sat(D, form, p, points, skirt, m) for m in book.values()]
            tried.append((round(max(x[0] for x in say), 1), round(max(x[2] for x in say), 4), say[0][1]))
            if tried[-1][0] <= HEM_OFF and tried[-1][1] <= 0.005:
                p.sit = points, normals
                break
        else:
            raise SystemExit(f"{name}: {n} does not lie on her when she sits (mm the front hem stands off, skin through, where it ends): {tried}")
        gap, through, ends = tried[-1]
        print(f"  {n} seated: front hem {gap:.0f} mm off her thighs at most, at {ends[0]:.2f} to {ends[1]:.2f} of them; skin through it {through:.1%}; {len(tried)} tried", flush=True)


def sat(D, form, p, points, skirt, m):
    """One seated pose of a skirt, as the game shows it. -> (mm its front hem stands off her, the shares of the thigh it ends at, the share of
    her skin under it that comes before it)"""
    k = D.scale
    v = form.frame.back(p.verts, p.normals)[0] * k
    down = np.where(np.abs(p.hang).sum(1)[:, None] > 0, v - form.frame.back(p.verts - p.hang, p.normals)[0] * k, 0)
    x = dc.pose(points * k - down, p.weights, m) + down
    tris = p.tris[skirt[p.tris].all(1)]
    e, many = np.unique(np.sort(np.concatenate([p.place[tris[:, a]] for a in ([0, 1], [1, 2], [2, 0])]), 1), axis=0, return_counts=True)
    first = np.zeros(p.place.max() + 1, int)
    first[p.place] = np.arange(len(p.place))
    rim = first[np.unique(e[many == 1])]
    rim = rim[v[rim, 1] < v[skirt][:, 1].min() + 0.05]
    gap, share = verdict.front_hem(D, m, [x[rim]])
    legs = np.flatnonzero((D.arm < 0.25) & (D.v[:, 1] < D.waist) & (D.v[:, 1] > v[skirt][:, 1].min() + 0.02))
    legs = legs[np.isfinite(dc.seen(D.v[legs], D.n[legs], v, tris, 0.16))]
    body = dc.pose(D.v, D.w, m)
    n = geom.smooth_normals(body, D.tris)
    legs = legs[n[legs, 1] > -0.2]  # what she sits on is pressed to the seat
    # its upper edge lies under the bodice or the waistband: these are cloth over her too (the shorts sewn in are not asked)
    kind, top = parts(p), v[skirt][:, 1].max()
    over = np.isin(kind, [c for c in np.unique(kind) if v[kind == c][:, 1].min() > top - 0.07]) | skirt
    return gap, share, float(dc.pokes(body[legs], n[legs], x, p.tris[over[p.tris].all(1)], 0.05).mean())
