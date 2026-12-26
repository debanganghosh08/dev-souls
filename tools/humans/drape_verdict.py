"""What a draped garment must pass before it is written (W28): run by tools/build_drape.py over every pose of the book of
poses, with the shapes mixed in as the game does it. Each rule names the pieces it is for; -> the faults as sentences."""
import os
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy.spatial import cKDTree

import drape_check as dc
import geom
from drape_body import ease
from drape_ease import Posed, Skin, gather, in_pose
from drape_net import Patch, unit
from drape_seat import groove

SHORTS = ("shorts", "brief", "gym")  # patches that are the closed front of a bottom
THROUGH = 0.001  # of the points of a tier's covered head that may come before the tier over it: not one
FOLD = 0.0  # cosine: a close brief may nowhere turn back on itself more sharply over a centimetre
OFF = 6.4  # mm the leg line and the waist of a close brief may stand off her in any pose
HANDS = int(os.environ.get("DRAPE_HANDS", 4))  # processes at work at a time; 1: none beside this one
OPEN = 3.0  # mm of air there may be under the leg line of a full brief anywhere along it when she sits
FRONT = 35  # mm the front hem of a loose skirt may stand off her thighs, seated (17 in the middle of it is what its flutes need)
LEFT = {"lining": 0.0020, "shorts": 0.0050}  # metres the game draws a layer behind the tiers whatever its net does (Patch.ahead), a little less


def panel_limit(front, pose, hidden=False):
    """mm the closed front of a bottom may leave its even curve in a pose. Shorts: dc.PANEL. The full brief is bound to her skin at waist
    and leg, so it is drawn a little by a wide step and by the lap: 2.2 walking, 1.5 seated, 1.4 standing (the coordinator's limits, 25
    December); the shape it was made in, legs apart, is never shown."""
    if not any(q.name.startswith("brief") for q in front):
        return 1.4 if hidden and pose.startswith("Dance") else dc.PANEL  # (a skirt covers these; shorts worn by themselves keep to the one limit)
    return {"Rest": np.inf, "Stand": 1.4}.get(pose, 1.5 if pose.startswith("Sit") else 2.2)


def seat_limit(pose):
    """mm the seat of a close bottom, or of the wrap over it, may lie under a straight span from side to side (the coordinator, 25 December)."""
    return 1.4 if pose == "Stand" else 1.5 if pose.startswith("Sit") else 2.2


def bare_before(D, body, nn, under, cloth, tris, where=None):
    """Which spots of her skin (corners and middles of its triangles that have cloth over them as she stands) come before the cloth."""
    t = D.tris[under[D.tris].all(1)]
    p, n = np.concatenate([body[under], body[t].mean(1)]), np.concatenate([nn[under], nn[t].mean(1)])
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    left = np.concatenate([D.v[under], D.v[t].mean(1)])[:, 0] > 0
    x = dc.pokes(p, n, cloth, tris)
    k = np.flatnonzero(x)
    if len(k):  # where the skirt spans further off (between her legs) it is asked straight out, not up along a lifted thigh
        flat = n[k] * [1, 0, 1]
        flat /= np.maximum(np.linalg.norm(flat, axis=1, keepdims=True), 1e-9)
        x[k] = ~np.isfinite(dc.seen(p[k], flat, cloth, tris, 0.150, 0.003))
    for own in (True, False):  # where her thighs lie against each other nobody sees the cloth between them
        k = np.flatnonzero(x & (left == own))
        if len(k):
            other = D.tris[((D.arm < 0.25) & (D.v[:, 1] < D.crotch) & ((D.v[:, 0] > 0) != own))[D.tris].all(1)]
            x[k] = ~np.isfinite(dc.seen(p[k], n[k], body, other, 0.040, -0.006))
    if where is not None:
        where += np.round(np.concatenate([D.v[under], D.v[t].mean(1)])[x], 3).tolist()
    return x


ROUND = [np.array([np.sin(a) * np.cos(e), np.sin(e), np.cos(a) * np.cos(e)]) for e in (-0.2, 0.15, 0.5, 0.9, 1.3) for a in np.arange(0, 6.28, np.pi / 6)]


def looked_at(p, n, cloth, tris, body, limbs, sheets=None):
    """Which of the points `p` anybody could see: from some side, before their face, neither cloth nor she stands in the way.
    `sheets`: dots of more cloth that may (hidden_by)."""
    open_ = np.zeros(len(p), bool)
    for d in ROUND:
        k = np.flatnonzero(~open_ & (n @ d > 0.17))
        if len(k):
            way = np.repeat(d[None], len(k), 0)
            free = ~np.isfinite(dc.seen(p[k], way, cloth, tris, 0.30, 0.006))  # (nearer would find the cloth behind it)
            free[free] = ~np.isfinite(dc.seen(p[k][free], way[free], body, limbs, 0.45, 0.012))
            if sheets is not None and free.any():
                free[free] = ~hidden_by(p[k][free], n[k][free], d, sheets)
            open_[k[free]] = True
    return open_


class Cloth:
    """What the checks need of a patch, and what can be handed to another process."""

    def __init__(self, q):
        for k in ("name", "p", "w", "shapes", "flip", "ring", "turn", "fold", "rows", "cols"):
            if hasattr(q, k):
                setattr(self, k, getattr(q, k))

    def normals(self, x):
        return Patch.normals(self, x)


def share(told):
    who, name, parts, poses = told
    from drape_body import Dummy
    return look(Dummy(*who), name, parts, poses)


def judge(D, name, parts, poses, hands=HANDS):
    """The checks over all poses, on `hands` processes. -> the faults"""
    parts, names = {p: [Cloth(q) for q in g] for p, g in parts.items()}, list(poses)
    os.environ["OMP_NUM_THREADS"] = os.environ["OPENBLAS_NUM_THREADS"] = "1"
    asked = [((D.path, D.bones, D.joints), name, parts, {n: poses[n] for n in names[k::hands]}) for k in range(hands)]
    if hands == 1:
        got = [share(asked[0])]
    else:
        with ProcessPoolExecutor(hands) as pool:
            got = list(pool.map(share, asked))
    said = []
    for key, how, text in (("panel", max, "front panel at most {} mm ({})"), ("line", min, "side line bends no tighter than {:.1f} cm ({})"), ("skin", max, "skin before cloth {} points ({})"),
                           ("lining", max, "lining before the tiers {:.1%} ({})"), ("through", max, "tier through tier {:.1%} ({})"), ("hem", min, "hem at {:.2f} of the thigh ({})"), ("fold", min, "sharpest bend {:.2f} ({})"), ("air", max, "leg line {} mm off her skin, seated ({})"), ("edge", max, "edges {:.1f} mm off her ({})"), ("front", max, "seated, the front hem {:.0f} mm off her thighs ({})"), ("seat", max, "seat {:.1f} mm under a straight span ({})"), ("over", max, "skirt over it {:.1f} ({})")):
        each = [n[key] for _, n in got if key in n]
        if each:
            said.append(text.format(*how(each)))
    print(f"  {name}: {len(poses)} poses; " + "; ".join(said), flush=True)
    return list(dict.fromkeys(b for bad, _ in got for b in bad)) + blind(D, name, [q for g in parts.values() for q in g], poses)


def nets(grids, flips):
    """Grids of points as one mesh."""
    tris, at = [], 0
    for g, flip in zip(grids, flips):
        i = np.arange(g.shape[0] * g.shape[1]).reshape(g.shape[:2]) + at
        f = np.concatenate([np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 3)])
        tris.append(f[:, ::-1] if flip else f)
        at += g.shape[0] * g.shape[1]
    return np.concatenate([g.reshape(-1, 3) for g in grids]), np.concatenate(tris)


def through(D, every, points, poses, tell=None):
    """The worst share of a tier's covered head, or of a bow's tails, that shows in some pose through what ought to lie over it (or
    for the tails under them)."""
    of = lambda *names: [k for k, q in enumerate(every) if q.name.startswith(names)]
    pairs = [(of(f"tier{k}"), of(f"tier{k + 1}"), 0.0020) for k in range(3) if of(f"tier{k + 1}")]
    drawn = lambda q, p: p[np.ix_(q.rows, q.cols)]
    most = (0.0, "")
    for upper, lower, slack in pairs:
        hem = np.concatenate([every[k].p[len(every[k].p) - 1 - (getattr(every[k], "fold", None) or (0, 3))[1]] for k in upper])
        tree = cKDTree(hem[:, [0, 2]])
        for n in ("rest", *poses):
            at = [q.p for q in every] if n == "rest" else points[n]
            cloth, tris = nets([drawn(every[k], at[k]) for k in upper], [every[k].flip for k in upper])
            a, b = [], []
            for k in lower:
                q = every[k]
                home = drawn(q, q.p).reshape(-1, 3)
                keep = home[:, 1] > hem[tree.query(home[:, [0, 2]])[1], 1] + 0.006
                a.append(drawn(q, at[k]).reshape(-1, 3)[keep]), b.append(drawn(q, q.normals(at[k])).reshape(-1, 3)[keep])
            a, b = np.concatenate(a), np.concatenate(b)
            x = dc.pokes(a - b * slack, b, cloth, tris, 0.020)
            if tell is not None and x.any():
                tell.append((n, every[lower[0]].name, int(x.sum()), np.round(a[x][::max(1, int(x.sum()) // 4)], 3).tolist()))
            most = max(most, (float(x.mean()), n + " " + every[lower[0]].name))
    tails, tier = of("bow_tail"), of("tier0")
    if tails and tier:
        for n in poses:
            a, tris = nets([drawn(every[k], points[n][k]) for k in tails], [every[k].flip for k in tails])
            p = np.concatenate([drawn(every[k], points[n][k])[:-4].reshape(-1, 3) for k in tier])
            b = np.concatenate([drawn(every[k], every[k].normals(points[n][k]))[:-4].reshape(-1, 3) for k in tier])
            near = cKDTree(a).query(p, distance_upper_bound=0.025)[0] < 0.025
            if near.any():
                x = dc.pokes(p[near] - b[near] * 0.0080, b[near], a, tris, 0.012)
                most = max(most, (float(x.sum()) / 400, n + " tail"))
    return most


def hidden_by(p, n, d, dots, lift=0.003, far=0.30):
    """Which of the points `p` other cloth beneath the tiers covers, looked at from the side `d`. A sheet never hides itself: what covers
    a point stands `lift` metres before the plane the point lies in."""
    got, tree = np.zeros(len(p), bool), cKDTree(dots)
    for step in np.arange(0.003, far, 0.0025):
        left = np.flatnonzero(~got)
        for i, near in zip(left, tree.query_ball_point(p[left] + d * step, 0.0042)):
            got[i] = bool(near) and bool(((dots[near] - p[i]) @ n[i] > lift).any())
    return got


def under_tiers(D, every, at_poses, poses, tell=None):
    """The worst share of the lining's or of a piece of shorts' points that anybody could see before the tiers, and where.
    Lining and shorts themselves count as cloth in the way, but only what is itself asked here: the same rows of the same nets, drawn as
    far back as the game draws them, and of the lining only what lies behind the tiers. Skin is asked elsewhere, of all cloth."""
    drawn = lambda q, p: p[np.ix_(q.rows, q.cols)]
    mid = lambda x: (x[1:, 1:] + x[:-1, :-1]) / 2  # the middles of its quads as well
    over = [k for k, q in enumerate(every) if q.name.startswith("tier") or q.name == "yoke"]
    most = (0.0, "")
    for n, at_ in {"rest": [q.p for q in every], **at_poses}.items():
        cloth, tris = nets([drawn(every[k], at_[k]) for k in over], [every[k].flip for k in over])
        v, t = nets([at_[k][np.ix_(every[k].rows[every[k].rows < len(every[k].p) - 3], every[k].cols)] for k in over], [every[k].flip for k in over])  # (without their turned hems, which face her)
        dots, of_ = dc.scatter(v, t, 0.002)
        face = unit(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]))[of_]
        tree = cKDTree(dots)
        asked, sheets = [], []
        for k, q in enumerate(every):
            if not q.name.startswith(("lining", "shorts")):  # (the piece between her thighs as well: it hides others)
                continue
            pick = np.ix_(q.rows[(q.rows >= 2) & (q.rows < len(q.p) - (4 if q.name == "lining" else 6))], q.cols)  # (the lining down to its hem; the edge itself turns round and faces down)
            a, b = at_[k][pick], unit(q.normals(at_[k])[pick])
            net = a - b * LEFT[q.name[:6]]
            a, b = np.concatenate([a.reshape(-1, 3), mid(a).reshape(-1, 3)]), unit(np.concatenate([b.reshape(-1, 3), mid(b).reshape(-1, 3)]))
            a = a - b * LEFT[q.name[:6]]
            x = dc.pokes(a, b, cloth, tris, 0.020, True)  # (what looks down between her thighs is not before the skirt on her lap)
            far = np.flatnonzero(x)
            if len(far):  # over the lap the skirt spans further off
                x[far] = ~np.isfinite(dc.seen(a[far], b[far], cloth, tris, 0.150, 0.0))
            d, i = tree.query(a, distance_upper_bound=0.030)  # cloth that lies in folds may face anywhere: it is asked as well which way the tier beside it faces
            other = np.flatnonzero(~x & np.isfinite(d))
            other = other[dc.pokes(a[other], face[i[other]], cloth, tris, 0.020, True)]
            x[other], b[other] = True, face[i[other]]
            v, t = nets([net], [q.flip])
            if q.name == "lining":
                t = t[~x[:len(v)][t].any(1)]
            asked.append((q, a, b, x)), sheets.append(dc.scatter(v, t, 0.002)[0])
        sheets = np.concatenate(sheets)
        for q, a, b, x in asked:
            far = np.flatnonzero(x)
            if len(far):  # pressed together in the lap a fold of it faces down or aside: it counts if it can be seen at all
                m = poses.get(n)
                x[far] = looked_at(a[far], b[far], cloth, tris, D.v if m is None else dc.pose(D.v, D.w, m), D.tris[(D.drawn & (D.arm < 0.25))[D.tris].all(1)], sheets)
            if tell is not None and x.any():
                tell.append((n, q.name, int(x.sum()), np.round(a[x], 4).tolist()))
            most = max(most, (float(x.mean()), n + " " + q.name))
    return most


def blind(D, name, every, poses, places=((0.0, 0.35), (0.7, 0.35), (1.5, 0.4), (3.1, 0.35)), say=False):
    """The two trials of the question above: a hand's breadth of the shorts, then of the lining, pushed 5 mm out through the tiers, in front,
    beside and behind, standing and seated. -> what it did not refuse (there must be nothing)."""
    if not (any(q.name.startswith("tier") for q in every) and any(q.name == "lining" for q in every)):
        return []
    over = [k for k, q in enumerate(every) if q.name.startswith("tier") or q.name == "yoke"]
    missed = []
    for n in ("Stand", "Sit"):
        at_ = in_pose(D, every, poses[n])
        v, t = nets([at_[k][np.ix_(every[k].rows, every[k].cols)] for k in over], [every[k].flip for k in over])
        dots, of_ = dc.scatter(v, t, 0.002)
        face = unit(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]))[of_]
        tree = cKDTree(dots)
        under_tiers(D, every, {n: at_}, poses, before := [])
        for what in ("shorts_out", "lining"):
            own = {tuple(p) for t in before if t[0] == n and t[1].startswith(what) for p in t[3]}
            of = [k for k, q in enumerate(every) if q.name.startswith(what)]
            home = np.concatenate([every[k].p[2:-6].reshape(-1, 3) for k in of])
            low, high, middle = home[:, 1].min(), home[:, 1].max(), home.mean(0)
            for turn, up in places if n == "Stand" else places[:3]:  # (on the chair nobody sees what lies behind and under her)
                way = np.arctan2(home[:, 0] - middle[0], home[:, 2] - middle[2])
                spot = home[np.argmin(np.abs(np.angle(np.exp(1j * (way - turn)))) + np.abs(home[:, 1] - (high - up * (high - low))) * 20)]
                moved, flat = list(at_), [(k, np.linalg.norm(every[k].p - spot, axis=-1)) for k in of]
                patch = np.concatenate([at_[k][d < 0.045] for k, d in flat])
                g = unit(face[tree.query(patch)[1]].mean(0))  # out through the skirt there, however the cloth under it is folded
                for k, d in flat:
                    near, p = d < 0.060, at_[k].copy()
                    if near.any():
                        out = []
                        for x in p[near]:
                            s = (dots - x) @ g
                            hit = s[np.linalg.norm(dots - x - s[:, None] * g, axis=1) < 0.004]
                            hit = hit[(hit > -0.03) & (hit < 0.10)]
                            out.append(hit.max() if len(hit) else np.nan)
                        out = np.array(out)
                        out = np.where(np.isnan(out), np.nanmedian(out) if np.isfinite(out).any() else 0.0, out) + 0.005 + LEFT[every[k].name[:6]]
                        p[near] += g * (np.maximum(out, 0) * ease(0.060, 0.045, d[near]))[:, None]
                        moved[k] = p
                under_tiers(D, every, {n: moved}, poses, told := [])
                got = sum(tuple(p) not in own for t in told if t[0] == n and t[1].startswith(what) for p in t[3])
                if say:
                    print(f"  {name} {n}: {what} pushed out at {np.round(spot, 2).tolist()}: {got} points refused that were not before", flush=True)
                if not got:
                    missed.append(f"{name}: the question what lies under the tiers is blind to the {what} at {np.round(spot, 2).tolist()} in {n}")
    return missed


def close_by(D, q, p, dots, spanned):
    """Of half a close brief in a pose: whether it lies folded over itself anywhere (the sharpest bend along its columns, 1 straight on
    .. -1 back over itself), and how many mm its leg line and its waist stand off her. Between her legs, where they press on it, no edge
    is asked. Next to them, |x| under 0.10, cloth goes straight over the crease of her thigh (and, seated, over the hollow between her
    thighs): there the edge is measured to `spanned`, her shape with its creases closed, and not down to the bottom of them."""
    main = p[q.turn[0]:len(p) - q.turn[1]]
    way = []
    for j in range(0, main.shape[1], 4):
        c = main[:, j]
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
        c = np.stack([np.interp(np.arange(0, run[-1], 0.012), run, c[:, k]) for k in range(3)], 1)
        d = np.diff(c, axis=0)
        d /= np.linalg.norm(d, axis=1, keepdims=True)
        way.append((d[1:] * d[:-1]).sum(1).min())
    out = np.abs(q.p[len(q.p) - 1 - q.turn[1], :, 0])
    off = dots.query(main[-1])[0]
    off = np.where(out < 0.10, np.minimum(off, np.maximum(spanned.at(main[-1]), 0)), off)[out > 0.050]
    return float(min(way)), float(off.max() * 1000), float(dots.query(main[0])[0].max() * 1000)


def open_edge(q, p, legs):
    """mm of air under the leg line of a piece of a full brief in a pose, for every column: from the turned-in edge to her very skin,
    whatever the cloth spans. An edge that stands open lets one look in under it. `legs`: her two halves (drape_ease.Skin). An edge
    held between her thighs, where they are pressed into each other, has no air under it."""
    tail = q.turn[1]
    fold, hem = p[len(p) - 1 - tail], p[len(p) - 3 - tail:]
    near = np.linalg.norm(hem - fold[None], axis=-1) < 0.0045
    off = []
    for skin in legs:
        d, k = skin.tree.query(hem)
        off.append(np.where(((hem - skin.p[k]) * skin.n[k]).sum(-1) < 0, 0.0, d))
    return np.where(near, np.minimum(*off), 9.0).min(0) * 1000


def front_hem(D, m, hems):
    """Seated: how many mm the front hem of a skirt stands off the top of her thighs at most, and between which shares of the thigh it ends."""
    legs, gap, share_ = [Skin(D, m, sign, 0.001) for sign in (1, -1)], [], []
    for hem in hems:
        near, up = np.full(len(hem), 9.0), np.zeros(len(hem))
        for skin in legs:
            d, k = skin.tree.query(hem)
            up, near = np.where(d < near, skin.n[k][:, 1], up), np.minimum(d, near)
        for s in "LR":
            at = lambda p: m[D.ix[f"UpperLeg.{s}"]][:, :3] @ D.joints[p] + m[D.ix[f"UpperLeg.{s}"]][:, 3]
            hip, knee = at(f"UpperLeg.{s}"), at(f"LowerLeg.{s}")
            long = np.linalg.norm(knee - hip)
            along = (hem - hip) @ (knee - hip) / long
            on = (up > 0.5) & (np.linalg.norm(hem - hip - along[:, None] * (knee - hip) / long, axis=1) < 0.12)
            gap, share_ = gap + near[on].tolist(), share_ + (along[on] / long).tolist()
    return (max(gap) * 1000, (min(share_), max(share_))) if gap else (99.0, (0.0, 0.0))


def look(D, name, parts, poses, tell=None):
    bad, said = [], {}
    every = [q for g in parts.values() for q in g]
    hidden = any(q.name.startswith("lining") for q in every)
    front = [q for q in every if q.name.startswith(SHORTS)]
    points = {n: in_pose(D, every, m) for n, m in poses.items()}
    if front:
        v, tris, w = gather(front)
        posed = {n: np.concatenate([p.reshape(-1, 3) for q, p in zip(every, points[n]) if q in front]) for n in poses}
        seen = {n: m for n, m in poses.items() if not (hidden and n.startswith(("Run", "Sit_Talk")))}  # (shorts behind a full lining are looked at in the main poses only)
        mm = dc.front_panel(v, tris, w, seen, D.crotch, posed=posed)
        ahead = [q for q in front if not q.name.startswith("brief_in")]
        if len(ahead) < len(front):  # seated, the gusset stands on edge between her closed thighs, where nobody sees it: there the cloth before it is asked
            v, tris, w = gather(ahead)
            sat = {n: m for n, m in seen.items() if n.startswith("Sit")}
            mm |= {n: x for n, x in dc.front_panel(v, tris, w, sat, D.crotch, posed={n: np.concatenate([p.reshape(-1, 3) for q, p in zip(every, points[n]) if q in ahead]) for n in sat}).items() if n in sat}
        said["panel"] = max((x, n) for n, x in mm.items() if np.isfinite(panel_limit(front, n, hidden)))
        bad += [f"{name}: the front panel leaves its even curve by {x} mm in {n}" for n, x in mm.items() if x > panel_limit(front, n, hidden)]
    for q, own in ((q, [p[k] for p in points.values()]) for k, q in enumerate(every) if q.name in ("tube", "halter")):
        near = (np.abs(D.v[:, 1] - D.bust) < 0.06) & (D.arm < 0.02)
        bone = int(D.w[near].mean(0).argmax())  # each pose seen as that bone sees it
        got = [dc.outline((p - m[bone][:, 3]) @ m[bone][:, :3]) for p, m in zip(own, poses.values())]
        said["line"] = (min(got), q.name)
        if min(got) < dc.ROUND:
            bad.append(f"{name}: the side line of the {q.name} comes to a point ({min(got):.1f} cm)")
    halves = [k for k, q in enumerate(every) if q.name.startswith("brief_out")]
    for n, m in poses.items() if halves else ():
        dots = cKDTree(dc.scatter(dc.pose(D.v, D.w, m), D.tris[(D.arm < 0.25)[D.tris].all(1)], 0.002)[0])
        spanned = Posed(D, m, n).closed(0.10 if n.startswith("Sit") else 0.05, 10)  # one pose at a time: a field is 40 MB
        for k in halves:
            bend, leg, belt = close_by(D, every[k], points[n][k], dots, spanned)
            said["fold"], said["edge"] = min(said.get("fold", (9, "")), (bend, n)), max(said.get("edge", (0, "")), (leg, n), (belt, n))
            if bend < FOLD:
                bad.append(f"{name}: the {every[k].name} lies folded over itself in {n} ({bend:.2f})")
            if round(max(leg, belt), 1) > OFF:
                bad.append(f"{name}: the edges of the {every[k].name} stand off her in {n}: leg line {leg:.1f}, waist {belt:.1f} mm")
    lines = [k for k, q in enumerate(every) if q.name.startswith("brief")]
    for n in [n for n in poses if n.startswith("Sit")] if lines else ():
        legs = [Skin(D, poses[n], sign, 0.001) for sign in (1, -1)]
        air = max((round(float(open_edge(every[k], points[n][k], legs).max()), 1), n + " " + every[k].name) for k in lines)
        said["air"] = max(said.get("air", (0.0, "")), air)
        if air[0] > OPEN:
            bad.append(f"{name}: the leg line stands open in {air[1]}: {air[0]} mm of air under it")
    for key, names in (("seat", ("brief_out", "gym_out")), ("over", "wrap")):  # nothing of her is drawn on her seat: the cloth goes straight over the middle
        k = [k for k, q in enumerate(every) if q.name.startswith(names)]
        for n in poses if k else ():
            deep = groove([every[j] for j in k], [points[n][j] for j in k], [every[j].normals(points[n][j]) for j in k], D.crotch - (0.022 if n.startswith("Sit") else 0), folds=(0.012 if n.startswith("Sit") else 0.022) if key == "over" else 0.0)  # seated, the lowest part of the seat is seen from behind as well
            said[key] = max(said.get(key, (0.0, "")), (deep, n))
            if deep > seat_limit(n):
                bad.append(f"{name}: the {every[k[0]].name.rstrip('-01')} follows her into the middle of her seat by {deep:.1f} mm in {n}, limit {seat_limit(n)}")
    v, tris, w = gather(every)
    skin = D.drawn & (D.arm < 0.25)
    # skin that has cloth over it as she stands must have it in every pose, and none may stand before it
    under = np.zeros(len(D.v), bool)
    tops, lows = v[:, 1].max(), v[:, 1].min()
    zone = skin & (D.v[:, 1] < tops - 0.015) & (D.v[:, 1] > lows + 0.015)
    under[zone] = np.isfinite(dc.seen(D.v[zone], D.n[zone], v, tris, 0.09))
    worst = (0, "")
    belt = min([D.waist, *(q.p[..., 1].max() - 0.012 for q in every if q.name == "yoke")])  # under the very edge of its band
    for n, m in poses.items():
        body = dc.pose(D.v, D.w, m)
        nn = geom.smooth_normals(body, D.tris)
        limbs = D.tris[(D.drawn & (D.arm < 0.25))[D.tris].all(1)]
        x = bare_before(D, body, nn, under, np.concatenate([p.reshape(-1, 3) for p in points[n]]), tris, where := [])
        low = sum(q[1] < belt for q in where)
        if hidden and low and n.startswith(("Stand", "Walk")):  # under a skirt none at all may
            bad.append(f"{name}: skin stands before the skirt at {low} points in {n}, {next(q for q in where if q[1] < belt)}")
        worst = max(worst, (int(x.sum()), n))
        # what is never drawn must have cloth before it
        for zone_, (lo, hi) in D.blank.items():
            if hi > tops or lo < lows:
                continue
            k = ~D.drawn & (D.arm < 0.25) & (D.v[:, 1] >= lo) & (D.v[:, 1] <= hi)
            open_ = ~np.isfinite(dc.seen(body[k], nn[k], np.concatenate([p.reshape(-1, 3) for p in points[n]]), tris, 0.50, -0.012))  # (a top is rounder than what is never drawn under it, a crotch seam flatter)
            open_[open_] = ~np.isfinite(dc.seen(body[k][open_], nn[k][open_], body, limbs, 0.50, 0.012))  # looked at along her own thigh it is that which covers
            if open_.any() and "-v" in __import__("sys").argv:
                print(n, zone_, np.round(D.v[k][open_][:6], 3).tolist(), np.round(D.n[k][open_][:6], 2).tolist())
            if open_.mean() > 0.01:
                bad.append(f"{name}: {open_.sum()} of {k.sum()} points of the undrawn {zone_} have no cloth before them in {n}")
    said["skin"] = worst
    if worst[0] > 0.02 * max(under.sum(), 1):
        bad.append(f"{name}: skin stands before the cloth at {worst[0]} points in {worst[1]}")
    tiers = [k for k, q in enumerate(every) if q.name.startswith("tier")]
    slip = next((k for k, q in enumerate(every) if q.name == "lining"), None)
    if tiers and slip is not None:  # what lies under the tiers never comes before them, asked of the net the game draws
        said["lining"] = most = under_tiers(D, every, {n: points[n] for n in poses if n.startswith(("Stand", "Sit", "Walk"))}, poses, tell)
        if most[0] > 0.0:
            bad.append(f"{name}: what lies under the tiers stands before them at {most[0]:.1%} of its points in {most[1]}")
    if tiers and not any(q.name.startswith("wrap") for q in every):
        said["through"] = through(D, every, points, poses, tell)
        if said["through"][0] > THROUGH:
            bad.append(f"{name}: a tier comes through the hem over it at {said['through'][0]:.1%} of its points in {said['through'][1]}")
    if tiers:  # the hem hangs at mid-thigh, measured along the thigh in every pose
        last = [k for k in tiers if every[k].name.startswith(max(every[k].name[:5] for k in tiers))]
        for n, m in poses.items():
            low = np.concatenate([points[n][k][-4] for k in last])
            for s in "LR":
                at = lambda b, p: m[D.ix[b]][:, :3] @ D.joints[p] + m[D.ix[b]][:, 3]
                hip, knee = at(f"UpperLeg.{s}", f"UpperLeg.{s}"), at(f"UpperLeg.{s}", f"LowerLeg.{s}")
                axis = (knee - hip) / np.linalg.norm(knee - hip)
                near = np.linalg.norm((low - hip) - ((low - hip) @ axis)[:, None] * axis, axis=1) < 0.13
                if near.any():
                    share = float(((low[near] - hip) @ axis).min() / np.linalg.norm(knee - hip))
                    worst_hem = min(locals().get("worst_hem", (9, "")), (share, n + " " + s))
        said["hem"] = worst_hem
        if worst_hem[0] < 0.36:
            bad.append(f"{name}: the hem comes up to {worst_hem[0]:.2f} of the thigh in {worst_hem[1]}")
    if last_ := [k for k, q in enumerate(every) if q.name.startswith(("tier", "wrap"))]:  # seated, the front of a skirt lies on her thighs and ends at mid-thigh
        low = max(every[k].name[:5] for k in last_)
        for n in [n for n in poses if n.startswith("Sit")]:
            gap, share_ = front_hem(D, poses[n], [points[n][k][-4] for k in last_ if every[k].name.startswith(low)])
            said["front"] = max(said.get("front", (0.0, "")), (gap, n))
            if gap > FRONT or share_[0] < 0.42 or share_[1] > 0.72:
                bad.append(f"{name}: seated, the front hem stands {gap:.0f} mm off her thighs and ends at {share_[0]:.2f} to {share_[1]:.2f} of them in {n}")
    return bad, said
