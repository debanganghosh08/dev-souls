"""The levels of a draped garment for further off (W28). A net with wide cells cuts the corner over everything round, and
her skin came through it from 4 m on. `lifts` gives every point of such a net what it must stand further out for the net to
lie over the dense cloth it stands for; `judge` asks each level, as it goes into the file, whether it covers her."""
import numpy as np
from scipy.spatial import cKDTree

import drape_check as dc
import drape_verdict as verdict
import geom
from drape_ease import drive, mixed
from drape_net import unit

CLOSE = ("tube", "halter", "brief", "shorts", "gym", "crop", "yoke", "tank", "strap")  # patches that lie on her
MOST = 0.009  # metres a point is lifted at most
OVER = 0.30  # centimetres the loose pieces are drawn further before the close ones, which are lifted under them
ASKED = ("Stand", "Walk_Slow 0", "Walk_Slow 4", "Walk_Slow 6", "Walk_Slow 8", "Walk_Slow 10", "Walk_Slow 13", "Walk_Slow 17", "Walk_Slow 18", "Walk_Slow 20", "Walk_Slow 22", "Sit", "Sit_Talk 1", "Arms_up", "Arms_out", "Arms_round")
BRIEF = 0.002  # of the area of a brief under a wrap that may stand before it
LEFT = 0.003  # of the skin points under a garment that may stand before a level


def lack(q, p, n, edges, f, room=0.0004):
    """For each point of the thinned net `f` of `q` (its rows and cols), how far the net lies inside the dense cloth `p` about it."""
    r, c = q.rows, q.cols
    i, j = np.arange(len(p)), np.arange(p.shape[1])
    a, b = np.clip(np.searchsorted(r, i, "right") - 1, 0, len(r) - 2), np.clip(np.searchsorted(c, j, "right") - 1, 0, len(c) - 2)
    u, v = ((i - r[a]) / (r[a + 1] - r[a]))[:, None, None], ((j - c[b]) / (c[b + 1] - c[b]))[None, :, None]
    A, B = np.meshgrid(a, b, indexing="ij")
    f00, f01, f10, f11 = f[A, B], f[A, B + 1], f[A + 1, B], f[A + 1, B + 1]
    low = np.where(u >= v, f00 + (f10 - f00) * u + (f11 - f10) * v, f00 + (f01 - f00) * v + (f11 - f01) * u)  # the diagonal as in Patch.faces
    short = np.clip(((p - low) * n).sum(-1) + room, 0, MOST)
    seen = (i >= edges[0]) & (i <= edges[1])
    cell = np.zeros((len(r) + 1, len(c) + 1))
    np.maximum.at(cell, (A[seen] + 1, B[seen] + 1), short[seen])
    if q.ring:
        cell[:, 0], cell[:, -1] = cell[:, -2], cell[:, 1]
    out = np.max([cell[:-1, :-1], cell[1:, :-1], cell[:-1, 1:], cell[1:, 1:]], 0)
    for k in range(len(r)):  # what is folded in behind a hem goes with it
        if r[k] < edges[0] or r[k] > edges[1]:
            out[k] = out[np.argmin(np.abs(r - np.clip(r[k], *edges)))]
    return out


def outward(q, n, edges):
    """Normals `n` of a patch for lifting it: its edge and what is folded in behind it go out with the cloth next to them. By their own, which
    look down or back at her, a hem was pushed under her skin and stood in teeth."""
    a, b = edges
    n = n.copy()
    if b - a > 6:
        if a:
            n[:a + 2] = n[a + 2]
        if b < len(n) - 1:
            n[b - 1:] = n[b - 2]
    return n


def lifts(patches, edges, far=False, at={}, wrap=0.0004, lined=False):
    """`lined`: the lining of a skirt too (every thinned level: it is what covers her there). `wrap`: metres a wrap is to lie over its dense cloth (0.4 mm the rest). `at`: {shape: the pose it was made in}, for how far a wide cell cuts in is a matter of the pose. `far`: the tiers of a skirt too, whose folds nobody sees from there. {(patch, shape or None): metres each point of its thinned net moves}; points sewn together move together."""
    got = {}
    close = [q for q in patches if q.name.startswith((*CLOSE, "wrap", *(["tier"] if far else []), *(["lining"] if lined else [])))]
    for name in [None, *sorted({n for q in close for n in q.shapes})]:
        each = []
        for q in close:
            p = q.p if name is None else q.shapes.get(name, q.p)
            if name in at:
                p = dc.pose(p.reshape(-1, 3), q.w.reshape(-1, q.w.shape[-1]), at[name]).reshape(q.p.shape)
            n = outward(q, q.normals(p), edges(q))
            each.append((q, p[np.ix_(q.rows, q.cols)].reshape(-1, 3), n[np.ix_(q.rows, q.cols)].reshape(-1, 3), p, n))
        if not each:
            break
        x, n = (np.concatenate([e[k] for e in each]) for k in (1, 2))
        h, sewn = np.zeros(len(x)), [g for g in cKDTree(x).query_ball_point(x, 2e-5) if len(g) > 1]
        for g in sewn:
            n[g] = unit(n[g].sum(0))
        for _ in range(5 if far else 3):  # what one lift leaves open the next one closes
            f, more, first = x + n * h[:, None], [], 0
            for q, y, _, p, m in each:
                more.append(lack(q, p, m, edges(q), f[first:first + len(y)].reshape(len(q.rows), len(q.cols), 3), wrap if q.name.startswith("wrap") else 0.0004).ravel())
                first += len(y)
            more = np.concatenate(more)
            for g in sewn:
                more[g] = more[g].max()
            h = np.minimum(h + more, 0.022 if far else 1.5 * MOST)
        first = 0
        for q, y, *_ in each:
            go = (n * h[:, None])[first:first + len(y)]
            if name in at:
                w = q.w[np.ix_(q.rows, q.cols)].reshape(len(y), -1)
                go = dc.unpose(y + go, w, at[name]) - dc.unpose(y, w, at[name])
            got[id(q), name] = go
            first += len(y)
    return got


def judge(D, name, worn, level, poses):
    """`worn`: {piece: joined patches of one level}, worn together. -> faults"""
    v, at, tris = [], 0, []
    for g in worn.values():
        tris.append(g["tris"] + at)
        at += len(g["v"])
    tris = np.concatenate(tris)
    rest = np.concatenate([g["v"] for g in worn.values()])
    skin = np.flatnonzero(D.drawn & (D.arm < 0.25) & (D.v[:, 1] > rest[:, 1].min() + 0.015) & (D.v[:, 1] < rest[:, 1].max() - 0.015))
    # a margin at every edge: only what has cloth on all sides is asked for
    round_ = [unit(D.n[skin] + 0.45 * t) for t in np.array([[0, 0, 0], [0, 1, 0], [0, -1, 0], [1, 0, 0], [-1, 0, 0], [0, 0, 1], [0, 0, -1]], float)]
    skin = skin[np.all([np.isfinite(dc.seen(D.v[skin], d, rest, tris, 0.09, -MOST)) for d in round_], 0)]
    # and so between two pieces: a bottom ends at her bare waist, what is within 12 mm of its UPPER edge is not asked (how far the edge stands off is its own check).
    # Only there, where bare waist lies anyway: never at a leg edge or a hem (the coordinator, 26 December)
    waists = [y for y in (float(g["v"][:, 1].max()) for g in worn.values()) if y < D.waist]
    inside = lambda y: np.all([np.abs(y - w) > 0.012 for w in waists], 0) if waists else np.ones(len(y), bool)
    skin = skin[inside(D.v[skin, 1])]
    asked = np.zeros(len(D.v), bool)
    asked[skin] = True
    seat = D.tris[(asked & (D.v[:, 1] > D.crotch - 0.03) & (D.v[:, 1] < D.waist))[D.tris].all(1)]  # hip and seat, by their whole area
    spot, of = dc.scatter(D.v, seat, 0.006) if len(seat) else (np.zeros((0, 3)), np.zeros(0, int))
    if len(seat):
        a, b, c = (D.v[seat[of, k]] for k in range(3))
        uv = np.einsum("nij,nj->ni", np.linalg.pinv(np.stack([b - a, c - a], -1)), spot - a)
        share = np.stack([1 - uv.sum(1), uv[:, 0], uv[:, 1]], 1)
    through = (0, "")
    bad, worst, limbs = [], (0, ""), D.tris[(D.drawn & (D.arm < 0.25))[D.tris].all(1)]
    for n in [None, *[k for k in ASKED if k in poses]]:
        if n is None:
            body, cloth = D.v, rest
        else:
            m = poses[n]
            much, parts = drive(D, m), []
            for g in worn.values():
                own = mixed(much, {k: a for k, (a, _) in g["shapes"].items()})
                parts.append(dc.pose(g["v"] + sum(own[k] * a for k, (a, _) in g["shapes"].items()), g["w"], m))
            body, cloth = dc.pose(D.v, D.w, m), np.concatenate(parts)
        nn = geom.smooth_normals(body, D.tris)
        x = dc.pokes(body[skin], nn[skin], cloth, tris, 0.030)
        k = np.flatnonzero(x)
        if len(k):  # between her thighs and in the crease of her lap it counts only if anybody could see it
            x[k] = verdict.looked_at(body[skin[k]], nn[skin[k]], cloth, tris, body, limbs)
        worst = max(worst, (int(x.sum()), n or "rest"))
        if len(seat) and (n is None or n.startswith(("Stand", "Walk"))):  # there none at all may
            p, m_ = (body[seat[of]] * share[..., None]).sum(1), unit((nn[seat[of]] * share[..., None]).sum(1))
            y = dc.pokes(p, m_, cloth, tris, 0.030)
            k = np.flatnonzero(y)
            if len(k):
                y[k] = verdict.looked_at(p[k], m_[k], cloth, tris, body, limbs)
            through = max(through, (int(y.sum()), n or "rest"))
            if y.any():
                bad.append(f"{name}: level {level} lets skin through over hip or seat at {y.sum()} of {len(y)} spots in {n or 'rest'}, about {np.round(np.median(spot[y], 0), 2).tolist()}")
        if x.sum() > LEFT * len(skin):
            k = skin[x]
            bad.append(f"{name}: level {level} leaves {len(k)} of {len(skin)} skin points before the cloth in {n or 'rest'}, about {np.round(np.median(D.v[k], 0), 2).tolist()}")
    if "D_Wrap" in worn and "D_Brief" in worn:
        over, under = worn["D_Wrap"], worn["D_Brief"]
        room = 0.01 * (np.median(over["ahead"]) - np.median(under["ahead"]))
        for n in [None, *[k for k in ASKED if k in poses]]:
            at = {k: v for k, v in (("over", over), ("under", under))}
            if n is not None:
                much = drive(D, poses[n])
                for k, g in at.items():
                    own = mixed(much, {s: a for s, (a, _) in g["shapes"].items()})
                    at[k] = g | {"v": dc.pose(g["v"] + sum(own[s] * a for s, (a, _) in g["shapes"].items()), g["w"], poses[n])}
            p, nn = at["under"]["v"], geom.smooth_normals(at["under"]["v"], under["tris"])
            t = under["tris"][((under["v"][:, 1] < over["v"][:, 1].max() - 0.03) & (under["ahead"] > np.median(under["ahead"]) - 0.1))[under["tris"]].all(1)]  # without what is folded in at its hems
            p, of = dc.scatter(p, t, 0.006)  # asked of its whole area: a wide triangle can come through between its corners
            nn, k = unit(nn[t[of]].mean(1)), np.arange(len(p))
            x = dc.pokes(p[k] - nn[k] * room, nn[k], at["over"]["v"], over["tris"], 0.020, True)
            j = np.flatnonzero(x)
            if len(j):
                m = poses.get(n)
                x[j] = verdict.looked_at(p[k[j]] - nn[k[j]] * room, nn[k[j]], at["over"]["v"], over["tris"], D.v if m is None else dc.pose(D.v, D.w, m), limbs)
            if x.sum() > BRIEF * len(k):
                bad.append(f"{name}: level {level} leaves {x.sum()} of {len(k)} points of the brief before the wrap in {n or 'rest'}")
    print(f"  {name} level {level}: at most {worst[0]} of {len(skin)} skin points before the cloth ({worst[1]}), {through[0]} of {len(spot)} spots over hip and seat", flush=True)
    return bad
