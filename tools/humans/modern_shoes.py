"""Modern shoes for tools/humans/modern.py: trainers, ankle boots, chunky boots and sandals. A shoe is the foot in slices
from heel to toe, as cuts.slippers makes it, but closed over the instep and standing on a sole (a surface of its own,
"Sole"); a shaft is a tube round the ankle that takes the weights of the leg, so that it bends where the leg does."""
import extras
import numpy as np
import plate
from cuts import TILE, sew

SLICES = (0.0, 0.012, 0.05, 0.13, 0.22, 0.31, 0.40, 0.50, 0.60, 0.70, 0.79, 0.87, 0.93, 0.972, 0.992, 1.0)


def _faces_out(p, mid):
    if (p.normals * (p.verts - mid)).sum() < 0:
        p.tris = p.tris[:, ::-1]
        p.smooth()
    return p


ARC = np.radians(np.linspace(112, -112, 15))  # over the foot from one side to the other, 0 = straight up


def low(form, bones, side, sign, grow, sole, heel=0.0, welt=0.004, keep=None, cap=False, counter=False, laces=False, top=0.098):
    """-> one shoe as (cloth in the first colour, in the second): a flat sole with its edge, an upper over it, and on a
    trainer a toe cap, a heel counter, a tongue and laces. `keep(t, up)`: which cells of the upper stay (sandal straps)."""
    foot = form.v[(form.v[:, 1] < top) & (form.v[:, 0] * sign > 0) & (form.arm < 0.02)]
    ankle, toe = form.joints[f"Foot.{side}"], form.joints[f"Toe.{side}"]
    f = (toe - ankle) * [1, 0, 1]
    f = f / np.linalg.norm(f)
    x = np.cross([0, 1.0, 0], f)
    run, over = foot @ f, foot @ x
    a, b = run.min() - 0.004, run.max() + 0.006
    floor = foot[:, 1].min()
    mids, radii = [], []
    for t in SLICES:
        near = np.abs(run - (a + (b - a) * t)) < 0.018
        s = np.stack([over[near], foot[near, 1]], 1)
        mids.append(np.array([(s[:, 0].max() + s[:, 0].min()) / 2, floor + 0.030]))
        radii.append(plate.reach(s, mids[-1], ARC))
    mids, radii = np.array(mids), np.array(radii)
    if keep is None:  # a closed shoe is no glove: one even shape over the toes, rounded along and across
        for _ in range(4):
            radii[1:-1] = np.maximum(radii[1:-1], (radii[:-2] + radii[2:]) / 2)
            radii[:, 1:-1] = np.maximum(radii[:, 1:-1], (radii[:, :-2] + radii[:, 2:]) / 2)
        for _ in range(3):
            mids[1:-1] = (mids[:-2] + 2 * mids[1:-1] + mids[2:]) / 4
    rows, n = [], len(ARC) + 8
    for t, mid, r in zip(SLICES, mids, radii):
        at = a + (b - a) * t
        tuck = min(t / 0.05, 1.0) ** 0.5 if t < 0.05 else (max(1 - ((t - 0.90) / 0.10) ** 2, 0.0) ** 0.5 if t > 0.90 else 1.0)
        tuck = 0.03 + 0.97 * tuck
        r = r + grow
        if laces:  # the tongue stands a little proud under them
            r = r + 0.004 * np.exp(-(ARC / 0.42) ** 2) * (0.34 < t < 0.72)
        high = sole + heel * (1.0 if t < 0.30 else 0.0)
        base = floor + 0.007 * max(t - 0.80, 0.0) / 0.20  # the toe springs up a little
        arc = mid[None] + (r * tuck)[:, None] * np.stack([np.sin(ARC), np.cos(ARC)], 1)
        half = max(np.abs(arc[:, 0] - mid[0]).max(), 0.012 * tuck)
        arc[:, 1] = np.maximum(arc[:, 1], base + high + 0.003)
        edge = half + welt * tuck
        ring = [(0.0, base), (edge, base), (edge, base + high), (half, base + high)] + [(q[0] - mid[0], q[1]) for q in arc] \
            + [(-half, base + high), (-edge, base + high), (-edge, base), (0.0, base)]
        ring = np.array(ring)
        nudge = 0.004 if t == 1 else -0.004 if t == 0 else 0.0
        rows.append((at + nudge) * f[None] + (mid[0] + ring[:, :1]) * x[None] + np.stack([np.zeros(n), ring[:, 1], np.zeros(n)], 1))
    g = np.array(rows)
    uv = np.stack([np.tile(np.linspace(0, 0.3, n) / TILE, (len(rows), 1)), np.tile((np.linspace(a, b, len(rows)) / TILE)[:, None], (1, n))], -1)
    w = extras.one(form, f"Foot.{side}", g.shape[0] * g.shape[1])
    whole = _faces_out(extras.grid(g, uv, w, dist=np.ones(g.shape[:2])), g.reshape(-1, 3).mean(0))
    row, col = whole.tris.min(1) // n, (whole.tris % n).min(1)
    t_of = (np.array(SLICES)[row] + np.array(SLICES)[np.minimum(row + 1, len(SLICES) - 1)]) / 2
    is_sole = (col < 3) | (col >= n - 4)
    up = whole.verts[whole.tris][..., 1].mean(1) - floor
    second = is_sole | (cap & (t_of > 0.80)) | (counter & (t_of < 0.10))
    there = np.ones(len(whole.tris), bool) if keep is None else (is_sole | keep(t_of, up))
    first = [_part(whole, there & ~second)]
    other = [_part(whole, there & second)]
    if laces:
        for t in (0.42, 0.50, 0.58, 0.66):
            k = int(np.argmin(np.abs(np.array(SLICES) - t)))
            q = np.radians(np.linspace(-40, 40, 5))
            path = (a + (b - a) * SLICES[k]) * f[None] + (mids[k][0] + (radii[k][7] + grow + 0.0062) * np.sin(q))[:, None] * x[None] \
                + np.stack([np.zeros(5), mids[k][1] + (radii[k][7] + grow + 0.0062) * np.cos(q), np.zeros(5)], 1)
            other.append(extras.cord(form, path, 0.0024, 4, extras.one(form, f"Foot.{side}", 5)))
    return [toned(q) for q in first if len(q.tris)], [toned(q, True) for q in other if len(q.tris)]


def toned(piece, second=False):
    import modern
    return modern.toned(piece, second)


def _part(p, mask):
    import geom
    from cuts import Piece
    used, t = geom.compact(p.tris[mask], len(p.verts))
    q = Piece(p.verts[used], t, p.uvs[used], p.weights[used], p.along[used], p.dist[used])
    q.normals = p.normals[used]
    return q


def shaft(form, side, sign, y0, y1, grow, rows=5, cols=17, flare=0.0):
    """A tube round ankle and calf from y0 up to y1; its top edge is a hem."""
    leg = form.v[(form.v[:, 0] * sign > 0) & (form.arm < 0.02) & (form.v[:, 1] < y1 + 0.06)]
    th = np.linspace(-np.pi, np.pi, cols)
    ys = np.linspace(y0, y1, rows)
    rings = []
    for y in ys:
        off = np.abs(leg[:, 1] - y)  # the body's mesh is coarse on the shin
        s = leg[off < max(0.014, np.partition(off, 28)[28])][:, [0, 2]]
        mid = (s.max(0) + s.min(0)) / 2
        r = plate.reach(s, mid, th) + grow + flare * (y - y0) / max(y1 - y0, 1e-6)
        rings.append(np.stack([mid[0] + r * np.sin(th), np.full(cols, y), mid[1] + r * np.cos(th)], 1))
    g = np.array(rings)
    uv = np.stack([np.tile(th * 0.05 / TILE, (rows, 1)), np.tile((ys / TILE)[:, None], (1, cols))], -1)
    w = form.nearest(g.reshape(-1, 3), False, 8)
    dist = np.tile((y1 - ys)[:, None], (1, cols))
    return _faces_out(extras.grid(g, uv, w, np.tile(th * 0.05, (rows, 1)), np.clip(dist, 0, 1)), g.reshape(-1, 3).mean(0))


def all_of(form, bones):
    """Every shoe is one surface in two colours (modern.toned): the outfit says pattern stripe and names the second."""
    got = {}
    kinds = {
        "M_Trainers": dict(grow=0.0100, sole=0.034, cap=True, counter=True, laces=True, shaft=(0.066, 0.112, 0.0100, 3, 0.003)),
        "M_Ankleboots": dict(grow=0.0075, sole=0.011, heel=0.022, shaft=(0.060, 0.185, 0.0095, 5, 0.004)),
        "M_Chunky": dict(grow=0.0105, sole=0.030, heel=0.010, laces=True, shaft=(0.060, 0.245, 0.0125, 6, 0.004)),
        "M_Sandals": dict(grow=0.0050, sole=0.014, heel=0.008, shaft=(0.100, 0.118, 0.0055, 2, 0.0), keep=lambda t, up: ((t > 0.64) & (t < 0.80)) | ((t > 0.36) & (t < 0.47) & (up > 0.03))),
    }
    for name, k in kinds.items():
        parts = []
        for side, sign in (("L", 1), ("R", -1)):
            first, second = low(form, bones, side, sign, **{q: v for q, v in k.items() if q != "shaft"})
            y0, y1, grow, rows, flare = k["shaft"]
            parts += first + second + [toned(shaft(form, side, sign, y0, y1, grow, rows, flare=flare))]
        got[name] = [(sew(*parts), "Hide")]
    return got
