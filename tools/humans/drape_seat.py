"""The seat of a close bottom is one smooth surface from side to side, in every pose (W28): the cloth spans the middle and
never follows her into it. `groove` measures how deep it lies under a straight span across the seat; `spanned` lifts it there."""
import numpy as np
from scipy import ndimage

WIDE = 0.115  # metres to either side of the middle, on the rest shape, that belong to the seat


def unit_(v):
    return v / max(np.linalg.norm(v), 1e-9)


def under_span(s, h):
    """How far each point of a line of heights `h` over `s` lies under a thread drawn taut over it."""
    k = np.argsort(s, kind="stable")
    s, h = s[k], h[k]
    top = []
    for i in range(len(s)):
        while len(top) > 1 and (h[top[-1]] - h[top[-2]]) * (s[i] - s[top[-2]]) <= (h[i] - h[top[-2]]) * (s[top[-1]] - s[top[-2]]):
            top.pop()
        top.append(i)
    out = np.empty(len(s))
    out[k] = np.maximum(np.interp(s, s[top], h[top]) - h, 0)
    return out


def across(row, n, down):
    """A line of points over the seat, from one side to the other, the ways out there, and the way
    `down` along the middle -> how far each lies under the
    straight span, and which way is out."""
    side = row[-1] - row[0]
    side = side / max(np.linalg.norm(side), 1e-9)
    mean = n.sum(0)
    out = np.cross(side, down)  # square to the cloth in the middle: a row that hangs lower there is no groove
    out = out if out @ mean > 0 else -out
    out /= max(np.linalg.norm(out), 1e-9)
    return under_span((row - row[0]) @ side, (row - row[0]) @ out), out


def groove(patches, points, normals, low, where=None, folds=0.0):
    """mm the cloth lies under a straight span across the seat, at its deepest, from 4 cm under its top down to `low` on the rest shape.
    `patches`: the outer ones, which share their rows; `points`, `normals`: theirs in a pose. `folds`: hung cloth (metres it is evened by), whose own folds
    are evened out first, so that only what it follows of her is left."""
    first = patches[0]
    head = max(float(q.p[..., 1].max()) for q in patches) - 0.040
    a, b = getattr(first, "turn", None) and first.turn[:2] or getattr(first, "fold", None) or (0, 0)
    worst = 0.0
    for r, k, mid, d, _, _ in _rows(patches, points, normals, a, b, low, head, folds):
        if where is not None:
            where.append((r, round(float(mid), 3), round(float(d.max()) * 1000, 1)))
        worst = max(worst, float(d.max()) * 1000)
    return worst


def straightened(patches, points, normals, low, seam, crown, rounds=3, deep=0.0):
    """`points` of the finished patches in a pose, with every line over the seat brought to its straight span and `crown` metres of
    a round over that, for the poses in between; under `low` that runs out to nothing at the `seam`. `deep`: metres more
    of it low down, where a leg put out to the side draws it in. `normals`: a function of a patch and its points."""
    from drape_body import ease
    first = patches[0]
    a, b = first.turn[:2]
    head = max(float(q.p[..., 1].max()) for q in patches) - 0.026  # (over the band it ends)
    at = np.cumsum([0] + [q.p.shape[1] for q in patches])
    points = [p.copy() for p in points]
    for turn in range(rounds):
        for r, k, mid, d, out, s in list(_rows(patches, points, [normals(q, p) for q, p in zip(patches, points)], a, b, seam + 0.003, head, False)):
            much = float(ease(seam + 0.004, low - 0.004, mid) * ease(head, head - 0.014, mid))
            round_ = (crown + deep * float(ease(low + 0.040, low + 0.010, mid))) * np.clip(1 - (2 * (s - s.min()) / max(s.max() - s.min(), 1e-9) - 1) ** 2, 0, 1) if turn == 0 else 0.0
            for j, p in enumerate(points):
                own = (k >= at[j]) & (k < at[j + 1])
                p[r, k[own] - at[j]] += out * ((d + round_) * much)[own, None]
    return points


def carried_over(q, y, rounds=4, crown=0.0, soft=0.022):
    """`y`, a ring of hung cloth `q` in a pose, with what follows her seat taken out of it down to the hem; its own folds stay as they are.
    `soft`: metres the line over the seat is evened by before it is asked. `crown`: metres of a round over the straight span, for the poses in between."""
    a, b = (getattr(q, "turn", None) or getattr(q, "fold", None) or (0, 0))[:2]
    top = float(q.p[..., 1].max()) - 0.040
    for turn in range(rounds):
        go = np.zeros_like(y)
        for r, k, mid, d, out, s in _rows([q], [y], [q.normals(y)], a, b, -np.inf, top, soft, True):
            edge = np.clip(np.minimum(s - s.min(), s.max() - s) / 0.012, 0, 1)
            go[r, k] = out * (d * edge + (crown * np.clip(1 - (2 * (s - s.min()) / max(s.max() - s.min(), 1e-9) - 1) ** 2, 0, 1) if turn == 0 else 0))[:, None]
        last = len(y) - b
        go[last:] = go[last - 1]  # the hem turned under goes with its edge
        go[a:last] = ndimage.gaussian_filter1d(go[a:last], 0.8, axis=0, mode="nearest")
        go[:, -1] = go[:, 0]
        y = y + go
    return y


def _rows(patches, points, normals, a, b, low, head, folds, each=False):
    """Line by line over the seat: row, columns, height at rest, depths under the span, way out, metres across. `each`: depths by column of hung cloth."""
    first, rows = patches[0], range(a, len(patches[0].p) - b)
    home = np.concatenate([q.p[a] for q in patches])
    centre = int(np.argmin(np.abs(home[:, 0]) + 9 * (home[:, 2] > 0)))
    line_ = np.stack([np.concatenate([x[r] for x in points])[centre] for r in rows])  # down the middle
    fall = np.gradient(ndimage.gaussian_filter1d(line_, 1.0, axis=0, mode="nearest"), axis=0)
    for r in rows:
        home = np.concatenate([q.p[r] for q in patches])
        k = np.flatnonzero((np.abs(home[:, 0]) < WIDE) & (home[:, 2] < 0))
        if len(k) < 6:
            continue
        k = k[np.argsort(home[k, 0], kind="stable")]
        mid = home[k[np.argmin(np.abs(home[k, 0]))], 1]
        if mid < low or mid > head:
            continue
        line, way = (np.concatenate([x[r] for x in g])[k] for g in (points, normals))
        run = u = None
        wide = (line - line[0]) @ unit_(line[-1] - line[0])
        if folds:
            t = np.linspace(line[0], line[-1], 61)
            run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
            u = np.linspace(0, run[-1], 61)
            t = np.stack([np.interp(u, run, line[:, i]) for i in range(3)], 1)
            n = np.stack([np.interp(u, run, way[:, i]) for i in range(3)], 1)
            line, way = ndimage.gaussian_filter1d(t, float(folds) / u[1], axis=0, mode="nearest"), n
        d, out = across(line, way, fall[r - a])
        yield r, k, mid, d if u is None or not each else np.interp(run, u, d), out, wide


def spanned(net, y, rest, seam, crotch, top, rounds=8):
    """The points `y` of a full brief's net (drape_fullbrief.Net) with the seat drawn taut from side to side: every row of it lifted to
    its straight span, the cloth next to it going along softly; between the legs, under `crotch`, that runs out to nothing at the seam."""
    from drape_body import ease
    size = net.R * net.outer
    halves = [net.to[a:a + size].reshape(net.R, net.outer) for a in (0, len(net.to) // 2)]
    behind = net.outer // 2
    rows = []
    for r in range(1, net.R):
        left, right = (h[r, behind:] for h in halves)
        row = np.r_[left, right[::-1][1:]] if left[-1] == right[-1] else np.r_[left, right[::-1]]
        row = row[(np.abs(rest[row, 0]) < WIDE + 0.02) & (rest[row, 2] < 0)]
        mid = rest[row[np.argmin(np.abs(rest[row, 0]))], 1]
        much = float(ease(seam + 0.004, crotch - 0.004, mid) * ease(top - 0.010, top - 0.036, mid))
        if len(row) > 5 and much > 0:
            rows.append((row, much, r))
    for k in range(rounds):
        n = net.field.normal(y)
        move, many = np.zeros_like(y), np.zeros(len(y))
        middle = halves[0][:, -1]
        fall = np.gradient(ndimage.gaussian_filter1d(y[middle], 1.0, axis=0, mode="nearest"), axis=0)
        for row, much, r in rows:
            d, out = across(y[row], n[row], fall[r])
            move[row] += out * (d * much)[:, None]
            many[row] += 1
        move /= np.maximum(many, 1)[:, None]
        want, soft = move.copy(), move.copy()
        deep = np.linalg.norm(want, axis=1)
        for _ in range((60, 60, 60, 30, 8, 3, 0, 0)[k]):  # what is lifted takes the cloth round it along; but that lifts her sides too, so at last the middle alone
            soft = net.mean @ soft
            soft = np.where((np.linalg.norm(soft, axis=1) < deep)[:, None], want, soft)
            soft[net.held] = 0
        soft[net.held] = 0
        y = y + soft
    return y
