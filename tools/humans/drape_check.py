"""Checks of the women's modern clothes that every build runs (W28), in every pose of modern_poses.json:
  * front_panel(): the front of every bottom, from the lap to between the legs, is one smooth closed panel. Over each
    of its points one even bowl (a quadric over 3 cm) is laid; a crease, ring, fold or dent is what leaves it;
  * hem_level(): a leg hem is one clean curve: its height round the leg against the same curve evened over 4 cm;
  * covered(): the zones of the body that are never drawn (breast, lap, seat) have cloth before them, whichever way
    one looks out from them;
  * worn(): no drawn skin stands before the cloth (a slit, a thigh through a tier).
Metres, on the woman's own figure, y up, facing +z."""
import json
import os

import numpy as np
from scipy.spatial import cKDTree

PANEL = 1.2  # mm the panel may leave one even bowl, in the worst pose
HEM = 1.5  # mm a leg hem may leave its own evened curve


ROUND = 5.0  # cm: the tightest bend the side line of a top may have


def outline(p):
    """The tightest bend, in cm, of the line a top (rows, cols, 3) shows from the side: one broad curve, never a point."""
    from scipy.ndimage import gaussian_filter1d
    q = p[4:-4].reshape(-1, 3)
    q = q[(np.abs(q[:, 0]) < 0.17) & (q[:, 2] > 0.02)]
    y = np.arange(q[:, 1].min() + 0.006, q[:, 1].max() - 0.030, 0.004)
    z = gaussian_filter1d(np.array([q[np.abs(q[:, 1] - h) < 0.0035][:, 2].max() for h in y]), 2.0)
    a = np.gradient(z, y)
    bend = -np.gradient(a, y) / (1 + a * a) ** 1.5
    return round(float(100 / max(bend[4:-4].max(), 1e-3)), 1)


def poses(bones, path=None):
    """{name: (bones, 3, 4)}: what every bone does to the rest shape."""
    path = path or os.path.join(os.path.dirname(os.path.abspath(__file__)), "modern_poses.json")
    same = [1.0, 0, 0, 0, 0, 1.0, 0, 0, 0, 0, 1.0, 0]
    return {n: np.array([m.get(b, same) for b in bones], float).reshape(-1, 3, 4) for n, m in json.load(open(path)).items()}


def four(w):
    w = np.where(w < np.sort(w, 1)[:, -4][:, None], 0, w)
    return w / w.sum(1, keepdims=True)


def pose(v, w, m):
    """Linear skinning as the game does it, four bones a vertex."""
    blend = np.einsum("nb,bij->nij", four(w), m)
    return np.einsum("nij,nj->ni", blend[:, :, :3], v) + blend[:, :, 3]


def unpose(p, w, m):
    blend = np.einsum("nb,bij->nij", four(w), m)
    return np.linalg.solve(blend[:, :, :3], (p - blend[:, :, 3])[..., None])[..., 0]


def scatter(v, tris, step=0.003):
    """Points all over a mesh, and for each its triangle."""
    a, b, c = v[tris[:, 0]], v[tris[:, 1]], v[tris[:, 2]]
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    many = np.maximum(np.ceil(area / step ** 2).astype(int), 1)
    t = np.repeat(np.arange(len(tris)), many)
    r = np.random.default_rng(3).random((len(t), 2))
    r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
    return a[t] + (b - a)[t] * r[:, :1] + (c - a)[t] * r[:, 1:], t


def outer(points, normals, reach=0.006):
    """Which points are the outside of the cloth: nothing of the same piece lies a little further out over them."""
    tree = cKDTree(points)
    near = tree.query_ball_point(points + normals * reach, reach * 0.8)
    return np.array([len(n) == 0 or ((points[n] - points[i]) @ normals[i]).max() < 0.0025 for i, n in enumerate(near)])


def front_panel(v, tris, w, all_poses, crotch, half=0.060, up=0.110, down=0.030, radius=0.030, posed=None, where=None):
    """`posed`: {pose: points} where shapes are mixed in. -> {pose: mm}. The zone is said on the rest shape: `half` to either side, `up` over the crotch, `down` under it.
    `where`: a dict that is given the worst places, as points on the rest shape."""
    share = np.linalg.lstsq
    mid_z = float(np.median(v[np.abs(v[:, 1] - crotch) < 0.05][:, 2]))
    out = {}
    for name, how in {"Rest": None, **all_poses}.items():
        q = v if how is None else posed[name] if posed else pose(v, w, how)
        x, t = scatter(q, tris, 0.004)  # strewn over the cloth as it lies in this pose: a row stretched wide is looked at as closely
        a, b, c = (q[tris[t, k]] for k in range(3))
        uv = np.einsum("nij,nj->ni", np.linalg.pinv(np.stack([b - a, c - a], -1)), x - a)
        bary = np.stack([1 - uv.sum(1), uv[:, 0], uv[:, 1]], 1)
        p = (v[tris[t]] * bary[..., None]).sum(1)  # the same points on the rest shape say which are in the zone
        zone = (np.abs(p[:, 0]) < half + radius) & (p[:, 1] > crotch - down) & (p[:, 1] < crotch + up + radius) & (p[:, 2] > mid_z - 0.03)
        ahead = np.cross(v[tris[t, 1]] - v[tris[t, 0]], v[tris[t, 2]] - v[tris[t, 0]])
        ahead = ahead[:, 2] / np.maximum(np.linalg.norm(ahead, axis=1), 1e-12)
        core = (np.abs(p[:, 0]) < half) & (p[:, 1] < crotch + up) & zone & (ahead > 0.35)  # what looks ahead; under her the cloth has to turn
        n = np.cross(b - a, c - a)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        ids = np.flatnonzero(zone)
        tree = cKDTree(x[ids])
        worst = [0.0]
        spots = np.flatnonzero(core)
        for i in spots[::max(3, len(spots) // 1500)]:
            near = ids[tree.query_ball_point(x[i], radius)]
            near = near[n[near] @ n[i] > 0.2]  # not the cloth's own other side
            if len(near) < 12:
                continue
            d = x[near] - x[near].mean(0)
            _, _, axes = np.linalg.svd(d, full_matrices=False)
            s, r, h = d @ axes[0] / radius, d @ axes[1] / radius, d @ axes[2]
            k = np.stack([np.ones(len(s)), s, r, s * s, s * r, r * r], 1)
            worst.append(np.quantile(np.abs(h - k @ share(k, h, rcond=None)[0]), 0.98))
            if where is not None and worst[-1] > PANEL / 1000:
                where.setdefault(name, []).append((round(worst[-1] * 1000, 2), *np.round(p[i], 3)))
        out[name] = round(float(np.quantile(worst, 0.99)) * 1000, 2)
    return out


def hem_level(loop, wide=0.04):
    """mm a closed line of points (n, 3), in order, leaves itself evened over `wide` metres."""
    q = np.vstack([loop, loop[:1]])
    run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))])
    s = np.arange(0, run[-1], 0.002)
    p = np.stack([np.interp(s, run, q[:, k]) for k in range(3)], 1)
    f = np.fft.rfftfreq(len(s), 0.002)
    soft = np.fft.irfft(np.fft.rfft(p, axis=0) * np.exp(-2 * (np.pi * f * wide / 2.6) ** 2)[:, None], len(s), axis=0)
    return round(float(np.abs(p - soft)[:, 1].max()) * 1000, 2)


def pokes(points, normals, cloth, tris, deep=0.080, alike=False):
    """For each point of drawn skin: does it stand before a cloth that ought to lie over it (cloth just behind it, none ahead)?
    Asked of the plane of every bit of cloth its normal goes through, so that a hair's breadth counts.
    `alike`: only cloth that looks the same way counts as lying behind (the skirt over her lap is behind nothing that looks down between her thighs)."""
    dots, t = scatter(cloth, tris, 0.002)
    a, b, c = (cloth[tris[:, k]] for k in range(3))
    n = np.cross(b - a, c - a)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    tree = cKDTree(dots)
    behind, ahead = np.zeros(len(points), bool), np.zeros(len(points), bool)
    for s in np.arange(-deep, 0.047, 0.003):
        for i, near in enumerate(tree.query_ball_point(points + normals * s, 0.0032)):
            if not near or ahead[i]:
                continue
            d, m = dots[near] - points[i], n[t[near]]
            along = d @ normals[i]
            side = np.linalg.norm(d - along[:, None] * normals[i], axis=1)
            slant = m @ normals[i]
            ok = (side < 0.0022) & (np.abs(slant) > 0.25)
            if ok.any():
                hit = np.einsum("ij,ij->i", d, m)[ok] / slant[ok]
                ahead[i] |= bool((hit > 0).any())
                behind[i] |= bool(((hit < -0.0002) & ((slant[ok] > 0) | (not alike))).any())
    return behind & ~ahead


def seen(points, normals, cloth, tris, far=0.10, near=-0.004):
    """For each point the distance out along its normal to the cloth (inf: none): cover, asked on dense points of it."""
    dots, _ = scatter(cloth, tris, 0.003)
    tree = cKDTree(dots)
    got = np.full(len(points), np.inf)
    for step in np.arange(near, far, 0.0025):
        left = np.isinf(got)
        if not left.any():
            break
        d, _ = tree.query(points[left] + normals[left] * step, distance_upper_bound=0.0042)
        got[np.flatnonzero(left)[np.isfinite(d)]] = step
    return got
