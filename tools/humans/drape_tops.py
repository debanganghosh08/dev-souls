"""Fitted tops of the draped wardrobe (W28). Each stands on a padded shape of the chest (Dummy.closed with a ball of 11 cm,
evened): one broad curve, nothing of the body in it. Folds are drawn on as relief that fades out before the breast's own
outline, so the side view stays that one curve (checked in every pose by drape_check.profile)."""
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import drape_check as dc
import drape_net as net
from drape_body import ease
from drape_net import Patch, noise, ridge, stitches, turned, unit


OVER = 0.16, 0.07  # metres over her breast where a top goes with the skin under it, and up to where with her trunk


def chest(D):
    return D.closed(0.11, 18)


def close(D):
    """What an edge of cloth lies on: near the skin, without its smallest shapes."""
    return D.closed(0.05, 8)


def chest_w(D, p):
    """Weights of cloth over the breast: her trunk's are one and the same from under it to over it, eased into the body's own
    above and below; the pad stands off the bones, so where the body's weights change it would crease as she moves. What her
    shoulders and arms draw along of the skin over it they draw along of the cloth too, or it would come through as they swing."""
    q = p.reshape(-1, 3)
    w, mid = D.skin(q, 60), D.middle(q[:, 1])
    back = ease(mid + 0.020, mid - 0.010, q[:, 2])[:, None]  # behind it lies on her skin and goes just as that does
    w = w + (D.skin(q, 14) - w) * back
    near = (np.abs(D.v[:, 1] - D.bust) < 0.06) & (D.arm < 0.02)
    mean = D.w[near].mean(0)
    mean *= [b in ("Torso", "Chest") for b in D.bones]  # not her belly's share: running she leans over it
    m = ease(D.bust - 0.15, D.bust - 0.08, q[:, 1]) * ease(D.bust + OVER[0], D.bust + OVER[1], q[:, 1])
    m = m * ease(mid - 0.035, mid + 0.035, q[:, 2])  # her back keeps its own
    limb = np.array([b.startswith(("Shoulder", "UpperArm")) for b in D.bones])
    drawn = w * limb * (ease(D.bust, D.bust + 0.05, q[:, 1]) * m)[:, None]
    w = w + (mean / mean.sum() - w) * m[:, None]
    w = w * (1 - drawn.sum(1, keepdims=True)) + drawn
    w[w < 0.004] = 0
    return (w / w.sum(1, keepdims=True)).reshape(*p.shape[:-1], -1)


def spaced(marks, total, step):
    """Rows of a dense net: `marks` (metres from the edge) exactly, `step` between them. -> metres, and where the marks lie."""
    out = [0.0]
    for a, b in zip([0.0] + list(marks), list(marks) + [total]):
        if b > a:
            out += list(np.linspace(a, b, max(int(round((b - a) / step)), 1) + 1)[1:])
    return np.array(out)


def pick(values, wanted):
    return np.unique([int(np.argmin(np.abs(values - w))) for w in wanted])


def let_out(lack, step, turn=0.0025):
    """Room to add so that nothing lacks: the lack spread over 3 cm each way and evened over as much, no local bump."""
    r, c = int(0.030 / step), int(0.030 / turn)
    x = ndimage.maximum_filter(np.maximum(lack, 0), (2 * r + 1, 2 * c + 1), mode=("nearest", "wrap"))
    return ndimage.gaussian_filter(x, (r * 0.5, c * 0.5), mode=("nearest", "wrap"))


def tight(r, s):
    """Every column of a ring as a rope drawn tight over it from edge to edge: r (rows, cols) at the ways s."""
    out = r.copy()
    for j in range(r.shape[1]):
        got = []
        for i in range(len(s)):
            while len(got) > 1 and (r[got[-1], j] - r[got[-2], j]) * (s[i] - s[got[-2]]) <= (r[i, j] - r[got[-2], j]) * (s[got[-1]] - s[got[-2]]):
                got.pop()
            got.append(i)
        out[:, j] = np.interp(s, s[got], r[got, j])
    return out


def rounded(D, r, s, y, th, high=0.030, wide=0.21, rope=0.72):
    """The front of a top as one broad soft curve: the hollow under its fullest place partly spanned, then all of it evened
    over `high` metres and `wide` radians, so nothing comes to a point. Where the body is drawn it stays outside of it."""
    step = float(np.median(np.diff(s)))
    turn = float(th[1] - th[0])
    x = r + (tight(r, s) - r) * rope
    x = np.concatenate([ndimage.gaussian_filter(x[:, :-1], (high / step, wide / turn), mode=("nearest", "wrap")), 0 * x[:, :1]], 1)
    x[:, -1] = x[:, 0]
    k = ease(1.95, 1.35, np.abs(th))[None]
    lo, hi = D.blank["chest"]
    must = np.maximum(ease(lo + 0.020, lo - 0.005, y), ease(hi - 0.030, hi - 0.004, y))
    x = r + (x - r) * k
    return x + np.maximum(r - x, 0) * must


def flank(D, th, y):
    """How far her own skin lies from the axis of her trunk under the arm and beside the shoulder blade, asked of the trunk and the
    flesh that runs from it into the arm: in a field the arm fills the hollow there, and an edge laid on that stands off like a wing."""
    level = (D.dots[:, 1] > 1.10) & (D.dots[:, 1] < 1.42)
    r = trunk(D, D.dots[level & (D.dot_arm < 0.35)], th, y, 0.8)
    more = D.dots[level & (D.dot_arm < 0.95)]
    far = np.hypot(more[:, 0], more[:, 2] - D.middle(more[:, 1]))
    at = trunk(D, D.dots[level & (D.dot_arm < 0.35)], np.arctan2(more[:, 0], more[:, 2] - D.middle(more[:, 1])), more[:, 1], 0.8, False)
    more = np.maximum(r, trunk(D, more[far < at + 0.022], th, y, 0.9))
    return ndimage.gaussian_filter(more, (2, 4), mode="nearest")


def trunk(D, p, th, y, share, soft=True):
    """How far the spots `p` lie from her axis at the angles th and heights y."""
    d = p - np.stack([0 * p[:, 1], p[:, 1], D.middle(p[:, 1])], 1)
    tree = cKDTree(np.stack([np.arctan2(d[:, 0], d[:, 2]) * 0.15, p[:, 1]], 1))
    way = (th + np.pi) % (2 * np.pi) - np.pi
    near = tree.query(np.stack([way * 0.15, y], -1).reshape(-1, 2), k=24)[1]
    r = np.quantile(np.hypot(d[:, 0], d[:, 2])[near], share, axis=1).reshape(th.shape)
    return ndimage.gaussian_filter(r, (2, 4), mode="nearest") if soft else r


def shell(D, th, hi, lo, level, edge_level=0.0036, step=0.003, up=0.040, down=0.045, marks=(0.012,), foot=0.020):
    """A ring of cloth from the height hi(th) to lo(th): on the padded shape, its edges lying on the skin.
    -> points, metres from the upper edge by row (mean), metres to the lower one."""
    top, low = hi(th), lo(th)
    tall = float((top - low).mean())
    s = spaced(list(marks) + [tall - foot], tall, step)
    y = top[None] + (low - top)[None] * (s / tall)[:, None]
    t = np.tile(th, (len(s), 1))
    a, b = D.round(chest(D), t, y, level), D.round(close(D), t, y, edge_level)
    behind = ease(0.95, 1.30, np.abs(t))[..., None]  # under her arm and over the hollow beside her shoulder blade the edge goes in with the skin
    raw = D.round(D.closed(0.11, 4), t, y, 0.0034)  # evening drew the fullest places in: let out there again, broadly
    mid = np.stack([0 * y, y, D.middle(y)], -1)
    ra, rb = np.linalg.norm(a - mid, axis=-1), np.linalg.norm(b - mid, axis=-1)
    ra = ra + let_out(np.linalg.norm(raw - mid, axis=-1) - ra, step)
    ra = rounded(D, ra, s, y, t[0])
    rb = rb + (flank(D, t, y) + 0.0034 - rb) * behind[..., 0]
    far = up + (max(up, 0.085) - up) * behind[0, :, 0]  # and further down with it
    k = np.maximum(ease(far[None], 0.002, s[:, None]), ease(down, 0.004, tall - s)[:, None])
    r = ra + (np.minimum(rb, ra) - ra) * k
    r[:, :-1] = ndimage.gaussian_filter(r[:, :-1], (0, 3), mode=("nearest", "wrap"))
    r[:, -1] = r[:, 0]
    return mid + np.stack([np.sin(t), 0 * t, np.cos(t)], -1) * r[..., None], s, tall


def raised(D, stand):
    """Poses no everyday clip of hers has, asked of a strapless top: her arms up, out to the sides, and round somebody. -> {name: pose}"""
    from scipy.spatial.transform import Rotation
    limb = ("UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb")
    out = {}
    for name, way in (("Arms_up", (0.26, 0.97, 0.05)), ("Arms_out", (1.0, 0.05, 0.05)), ("Arms_round", (-0.25, 0.15, 1.0))):
        m = stand.copy()
        for side, sign in (("L", 1), ("R", -1)):
            a, arm = D.ix[f"UpperArm.{side}"], D.joints[f"UpperArm.{side}"]
            now = m[a][:, :3] @ (D.joints[f"LowerArm.{side}"] - arm)
            turn = Rotation.align_vectors([unit(np.array(way) * [sign, 1, 1])], [unit(now)])[0]
            part = Rotation.from_rotvec(turn.as_rotvec() * 0.25).as_matrix()  # the shoulder goes a quarter of the way
            s = D.ix[f"Shoulder.{side}"]
            at = m[s][:, :3] @ D.joints[f"Shoulder.{side}"] + m[s][:, 3]
            was = m[a][:, :3] @ arm + m[a][:, 3]
            new = part @ (was - at) + at
            m[s] = np.c_[part @ m[s][:, :3], part @ (m[s][:, 3] - at) + at]
            for k in [k for b, k in D.ix.items() if b.endswith("." + side) and b.startswith(limb)]:
                m[k] = np.c_[turn.as_matrix() @ m[k][:, :3], turn.as_matrix() @ (m[k][:, 3] - was) + new]
        out[name] = m
    return out


def own_w(D, p):
    """The weights of a strapless ring: evened along it, or the single points of her skin print through it when her shoulder blades come out."""
    w = chest_w(D, p)
    much = ease(1.2, 1.6, np.abs(np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1]))))[..., None]  # in front it is even as it is
    soft = ndimage.gaussian_filter(w, (4, 7, 0), mode=("nearest", "wrap", "nearest"))
    w = w + (soft - w) * much
    w[:, -1] = w[:, 0]
    w = w * ease(0.001, 0.010, w)  # cut off softly: a step in it draws a line across her back when her arms go far
    return w / w.sum(-1, keepdims=True)


def over_blades(D, p, n, poses, least=0.0024, most=0.008):
    """The ring `p` let out, softly, by what her side and her shoulder blades come out further than it goes along in any of `poses`."""
    w, trunk_ = own_w(D, p).reshape(-1, len(D.bones)), D.drawn & (D.arm < 0.55) & (D.v[:, 1] > p[..., 1].min() - 0.02) & (D.v[:, 1] < p[..., 1].max() + 0.02)
    tris = D.tris[trunk_[D.tris].all(1)]
    want, least_ = np.zeros(p.shape[:2]), np.full(p.shape[:2], 9.0)
    inner = np.zeros(p.shape[:2])
    inner[4:-4] = 1
    inner = inner * ease(1.45, 1.75, np.abs(np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1]))))  # never in front: there it is the one round shape
    for m in poses.values():
        v = dc.pose(D.v, D.w, m)
        s, k = dc.scatter(v, tris, 0.0025)
        ns = np.cross(v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]])
        ns = unit(ns)[k]
        x = dc.pose(p.reshape(-1, 3), w, m)
        far, i = cKDTree(s).query(x, k=8)
        off = np.where(far < 0.030, ((x[:, None] - s[i]) * ns[i]).sum(-1), 9.0).min(1)
        least_ = np.minimum(least_, off.reshape(want.shape))
        want = np.maximum(want, np.clip(least - off, 0, most).reshape(want.shape) * inner)
    want = ndimage.maximum_filter(want, (7, 9), mode=("nearest", "wrap"))
    want = ndimage.gaussian_filter(want, (3.0, 4.5), mode=("nearest", "wrap"))
    want *= ease(1.35, 1.65, np.abs(np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1]))))
    # and where even with her arms up it stands off her, its upper edge comes in, the cloth under it with it
    down = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=2).mean(1))])
    come = np.clip(np.where(least_ < 1, least_, 0)[:3].mean(0) - 0.0040, 0, 0.012) * ease(0.95, 1.30, np.abs(np.arctan2(p[0, :, 0], p[0, :, 2] - D.middle(p[0, :, 1]))))
    come[:-1] = ndimage.gaussian_filter1d(ndimage.minimum_filter1d(come[:-1], 7, mode="wrap"), 5, mode="wrap")
    want -= come[None] * ease(0.060, 0.004, down)[:, None]
    want[:, -1] = want[:, 0]
    return p + n * want[..., None], float(want.max())


def on_flank(D, p, most=0.24):
    """Where the upper rows `p` of a strapless ring lie on her very skin beside the arm, fold of the armpit and shoulder blade included, and the
    weights of that skin: bound to it the edge neither stands off nor cuts in, wherever her arms go. `most`: the share of her arm in them.
    -> metres from her axis and weights by row and column, and how much of it holds there."""
    v, t = D.v, D.tris[(D.arm < 0.60)[D.tris].all(1)]
    x, k = dc.scatter(v, t, 0.002)
    n = unit(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]))[k]
    out = x - np.stack([0 * x[:, 1], x[:, 1], D.middle(x[:, 1])], 1)
    far = np.hypot(out[:, 0], out[:, 2])
    ok = (x[:, 1] > p[..., 1].min() - 0.03) & (x[:, 1] < p[..., 1].max() + 0.03) & ((n * out).sum(1) / np.maximum(far, 1e-6) > 0.30)
    x, far, own, out = x[ok], far[ok], D.w[t[k[ok], 0]], out[ok]
    th = np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1]))
    near = cKDTree(np.stack([np.arctan2(out[:, 0], out[:, 2]) * 0.15, x[:, 1]], 1)).query(np.stack([th * 0.15, p[..., 1] - 0.003], -1), k=30)[1]
    r = np.median(far[near], -1)
    w = own[near].mean(-2)
    limb = np.array([b.startswith(("UpperArm", "LowerArm")) for b in D.bones])
    share = w[..., limb].sum(-1)
    w[..., limb] *= np.minimum(1, most / np.maximum(share, 1e-9))[..., None]
    r[:, :-1] = ndimage.gaussian_filter(r[:, :-1], (2, 5), mode=("nearest", "wrap"))
    w[:, :-1] = ndimage.gaussian_filter(w[:, :-1], (3, 6, 0), mode=("nearest", "wrap", "nearest"))
    r[:, -1], w[:, -1] = r[:, 0], w[:, 0]
    return r, w / w.sum(-1, keepdims=True), ease(0.80, 1.05, np.abs(th[0])) * ease(2.75, 2.35, np.abs(th[0]))


def tube(D, cols=361, coarse=92, gathered=1.0, over=0.034, under=0.034, turn=(0.78, 1.40), poses=None):
    """The jersey tube top: a level edge over the whole chest, gathered at the middle under its bow (`gathered` 0: plain), a hem band. `over`, `under`: metres its edge lies over the top
    of what is never drawn in front, and under it below her arms."""
    th = np.linspace(-np.pi, np.pi, cols)
    front, side, back = D.blank["chest"][1] + over, D.blank["chest"][1] - under, D.blank["chest"][1] - under - 0.002
    a = np.abs(th)
    hi = lambda q: front + (side - front) * ease(*turn, np.abs(q)) + (back - side) * ease(1.75, 2.5, np.abs(q)) - 0.0045 * gathered * np.exp(-(q / 0.10) ** 2)  # drawn down where the bow gathers it
    foot = min(D.blank["chest"][0] - 0.020, D.waist + 0.022)
    p, s, tall = shell(D, th, hi, lambda q: np.full(len(q), foot), 0.0042)
    n = Patch("x", p, None, [0], [0], True).n
    if poses:  # strapless, it has to clear her in every pose of her arms
        from drape_halter import clear_of
        p = clear_of(D, p, n, 0.0046)
        n = Patch("x", p, None, [0], [0], True).n
        for _ in range(2):
            p, let = over_blades(D, p, n, poses)
            n = Patch("x", p, None, [0], [0], True).n
            print(f"   tube: let out by {let * 1000:.1f} mm for her arms", flush=True)
        high = s < 0.085
        skin_r, skin_w, held = on_flank(D, p[high])
        mid = np.stack([0 * p[..., 1], p[..., 1], D.middle(p[..., 1])], -1)
        r = np.linalg.norm(p - mid, axis=-1)
        go = np.zeros_like(r)
        beside = np.maximum(ease(1.25, 1.60, a)[None], ease(0.030, 0.012, s[high])[:, None])  # over her breast the cloth keeps its own round shape: only its edge asks the skin there
        go[high] = np.maximum((skin_r[0] + 0.0035 - 0.0015 * ease(1.00, 1.15, a) * ease(1.90, 1.65, a) - r[0]) * ease(0.055, 0.004, s[high])[:, None], (skin_r + 0.0035 + (0.0028 + 0.0030 * ease(1.45, 1.75, a) * ease(2.45, 2.15, a))[None] * ease(0.004, 0.016, s[high])[:, None] - r[high]) * beside) * held * ease(0.085, 0.060, s[high])[:, None]
        print(f"   tube: its edge goes in by {-go.min() * 1000:.1f}, out by {go.max() * 1000:.1f} mm to lie on her skin", flush=True)
        go += np.clip(skin_r[0] + 0.0030 - r[0] - go[0], -0.004, 0.0) * np.maximum(ease(1.10, 0.90, a), ease(2.30, 2.65, a)) * ease(0.022, 0.004, s)[:, None]  # in front and behind too the edge itself lies on her, or it stands off as a corner from the side
        p = mid + (p - mid) * ((r + go) / r)[..., None]
        n = Patch("x", p, None, [0], [0], True).n
        wall = beside
        # beside and behind her it is drawn taut from edge to edge: it spans the hollows between arm, breast and ribs
        beside = ease(1.15, 1.50, a) * ease(0.010, 0.045, s)[:, None] * ease(0.004, 0.030, tall - s)[:, None]
        mid = np.stack([0 * p[..., 1], p[..., 1], D.middle(p[..., 1])], -1)
        r = r0 = np.linalg.norm(p - mid, axis=-1)
        for _ in range(60):
            even = ndimage.gaussian_filter(r, (3, 5), mode=("nearest", "wrap"))
            r = r + np.maximum(even - r, 0) * beside
        r = r0 + 0.012 * np.tanh((ndimage.gaussian_filter(r, (2, 3), mode=("nearest", "wrap")) - r0) / 0.012) * beside * ease(2.60, 2.10, a)
        even = ndimage.gaussian_filter(r, (4, 9), mode=("nearest", "wrap"))  # and in one even curve
        even[high] += np.maximum(np.minimum(r[high], skin_r + 0.0050) - even[high], 0) * wall
        r = r + (even - r) * ease(0.80, 1.10, a) * ease(0.006, 0.030, s)[:, None] * ease(0.004, 0.025, tall - s)[:, None]
        r[:, -1] = r[:, 0]
        print(f"   tube: spans hollows of up to {(r - r0).max() * 1000:.1f} mm at her sides", flush=True)
        p = mid + (p - mid) * (r / r0)[..., None]
        n = Patch("x", p, None, [0], [0], True).n
    run = a * 0.15 * np.sign(th)
    x, y = p[..., 0], p[..., 1]
    y_ = y
    # gathered along a short seam under the bow: folds run out from it to both sides, deep at the seam and gone at the breast
    g = float(front) - 0.022
    far = np.abs(x)
    spread_ = (y - g) / (0.020 + 0.55 * far)
    wander = 0.5 * noise(x, y, 0.06, 3)
    fold = np.sin(9.5 * np.arctan(spread_ * 1.25) + wander + 0.6 * np.sign(x)) + 0.45 * np.sin(17 * np.arctan(spread_ * 1.1) + 2.1 * wander + 1.0)
    fall = ease(0.004, 0.016, far) * ease(0.112, 0.022, far) * (np.cos(np.minimum(np.abs(th), np.pi / 2)) > 0.2)
    edge = ease(0.006, 0.022, np.minimum(s, tall - s))[:, None]
    lift = 0.0046 * fold * fall * edge * ease(0.105, 0.06, np.abs(y - g))
    lift = lift - 0.0040 * np.exp(-(far / 0.0065) ** 2) * ease(0.060, 0.045, np.abs(y - g)) * edge * (np.cos(th) > 0)  # the seam draws it in
    lift = lift * gathered
    # the hem band is a double layer
    lift = lift + 0.0007 * (tall - s < 0.0195)[:, None]
    lift = lift + 0.0008 * (s < 0.0125)[:, None]  # and so is the band along the upper edge
    lift = lift + (0.0006 if poses else 0.0012) * np.exp(-((s - 0.0040) / 0.0032) ** 2)[:, None]  # the upper edge rolls
    # cloth drawn from the bow to the side seams lies in long shallow folds there
    q_ = (np.abs(th) - 1.15) / 0.42
    lift = lift + (0.0004 if poses else 0.0010 + 0.0016 * gathered) * np.exp(-q_ ** 2) * np.sin((s[:, None] * 0.95 + np.abs(th) * 0.060) * 2 * np.pi / 0.030 + 1.1 * noise(p[..., 0] + p[..., 2], y_, 0.09, 8)) * edge * ease(0.150, 0.070, s)[:, None]
    p = p + n * lift[..., None]
    n = Patch("x", p, None, [0], [0], True).n
    whole = turned(p, n, 0.0018 if poses else 0.0030, 0.014 if poses else 0.006, True, True)  # (folded in deeper it lies in her skin, where the edge clings)
    S = np.concatenate([[-3, -2, -1], np.arange(len(s)), len(s) + np.arange(3)])
    wanted = np.concatenate([[0, 0.0045, 0.012, 0.022, 0.034], np.linspace(0.05, tall - 0.045, 10), [tall - 0.030, tall - 0.0205, tall - 0.0185, tall - 0.008, tall]])
    rows = np.concatenate([[0, 2], 3 + pick(s, wanted), [3 + len(s) + 0, 3 + len(s) + 2]])
    # columns lie closer in front, where the folds are
    q = np.linspace(-1, 1, coarse + 1)
    where = np.sign(q) * np.pi * np.abs(q) ** 1.12
    c = np.unique(np.concatenate([pick(th, where), pick(th, [-0.05, 0.05, -0.02, 0.02, 0.0])]))
    c = np.unique(np.concatenate([[0], c, [cols - 1]]))
    girth = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(p[len(s) // 2], axis=0), axis=1))])
    half = girth[-1] / 2
    dt = np.linalg.norm(np.diff(whole, axis=0), axis=2)
    sv = np.concatenate([[0], np.cumsum(np.median(dt, 1))])
    t0, t1 = sv[3], sv[3 + len(s) - 1]

    def detail(u, v):
        d, e = v - t0, t1 - v
        x_ = u - half
        out = 0.00050 * (ridge(d, 0.0105, 0.0013) - 0.9 * ridge(d, 0.0130, 0.0009)) + 0.00045 * (ridge(e, 0.0212, 0.0010) * -1 + 0.5 * ridge(e, 0.0175, 0.0016))
        for at in (0.0165, 0.0135):  # a twin needle
            out = out + 0.00028 * stitches(u, e, at)
        out = out + 0.00028 * stitches(u, d, 0.0078)
        side_ = np.abs(np.abs(x_) - half / 2)
        out = out + 0.00045 * np.exp(-(side_ / 0.0022) ** 2) * np.where(side_ < 0.0006, -0.6, 1.0) * (d > 0.0) * (e > 0)
        # small folds of jersey: under the arm, and lying across under the breast
        arm = np.exp(-((np.abs(x_) - half * 0.46) / 0.050) ** 2) * ease(0.012, 0.03, d) * ease(0.12, 0.05, d)
        low = ease(0.085, 0.050, e) * ease(0.022, 0.034, e)
        out = out + 0.0010 * arm * np.sin((d * 0.9 + (np.abs(x_) - half * 0.46) * 0.75) * 2 * np.pi / 0.021 + 1.2 * noise(u, v, 0.07, 5))
        out = out + 0.00025 * low * noise(u * 0.25, v, 0.022, 6)
        return out

    def ink(u, v):
        d, e = v - t0, t1 - v
        side_ = np.abs(np.abs(u - half) - half / 2)
        return 0.65 * ridge(d, 0.0130, 0.0009) + 0.6 * ridge(e, 0.0212, 0.0009) + 0.7 * ridge(side_, 0, 0.0007) + 0.22 * (stitches(u, e, 0.0165) + stitches(u, e, 0.0135) + stitches(u, d, 0.0078))
    w_ = own_w(D, whole) if poses else chest_w(D, whole)
    if poses:
        at = np.concatenate([[0] * 3, np.arange(len(s)), [len(s) - 1] * 3])
        w_ = w_ + (skin_w[np.minimum(at, len(skin_w) - 1)] - w_) * (held * ease(0.080, 0.030, s[at])[:, None])[..., None]
        w_ = w_ / w_.sum(-1, keepdims=True)
    top = Patch("tube", whole, w_, rows, c, True, detail, None, ink)
    top.fold = (3, 3)
    top.plain = p  # for the check of its outline
    where = p[pick(s, [0.020])[0], cols // 2]
    return top, where, n[pick(s, [0.020])[0], cols // 2]
