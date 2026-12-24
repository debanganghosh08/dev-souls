"""The one cloak of tools/build_humans.py: cloth hung from the shoulders over everything the figure wears, with folds
and a cord across the breast. It is made at full length; the shader cuts it where a garment ends. Metres, y up,
facing +z; angles are measured from the BACK."""
import numpy as np
from scipy.spatial import cKDTree

import gear
import plate
from plate import ease


def make(body, robe, straps, hood, bones, lift=0.0):
    heap = gear.Heap()
    used = np.unique(robe.tris)
    main = np.argsort(-np.bincount(robe.piece[robe.tris[:, 0]]))[:2]
    trunk = used[np.isin(robe.piece[used], main)]
    hv = hood.verts[hood.verts[:, 1] < 1.62]
    pts = np.concatenate([robe.verts[trunk], straps[straps[:, 1] > 0.5], hv])
    pts = pts[np.abs(pts[:, 0]) < 0.235]
    top, foot = 1.585, 0.30
    ys = np.linspace(top, foot, 44)
    mid = np.array([0.0, 0.0])
    th = np.linspace(-np.pi, np.pi, 73)
    flat = pts[:, [0, 2]] * [1, -1]  # behind is ahead for `reach`
    r = []
    for y in ys:
        k = np.abs(pts[:, 1] - y) < 0.022
        r.append(plate.reach(flat[k], mid, th) if k.sum() > 8 else r[-1])
    r = np.maximum.accumulate(np.array(r), 0) + 0.014 + lift  # cloth hangs: it never comes back in under a bulge
    r = plate.calm(r, 7)
    r += 0.10 * ease(1.35, 0.45, ys)[:, None] ** 1.3
    deep = ease(1.48, 0.75, ys)[:, None]
    fold = np.sin(th * 9 + 0.6 * np.sin(th * 2 + 1)) * 0.6 + np.sin(th * 15 + 2.0) * 0.25 + np.sin(th * 4 + 0.5) * 0.4
    r += fold[None] * (0.003 + 0.021 * deep)
    # the open front: wide at the shoulders, drawn back lower down so the arms are free
    cols = np.linspace(-1, 1, 61)
    half = np.radians(118 - 40 * ease(1.50, 1.30, ys))
    rows, uv = [], []

    def put(y, rad, h):
        a = cols * h
        q = np.interp(a, th, rad)
        rows.append(np.stack([q * np.sin(a), np.full(61, y), -q * np.cos(a)], 1))
        uv.append(np.stack([cols * 0.62 / plate.TILE, np.full(61, y / plate.TILE)], 1))

    # from a rolled collar at the neck out over the shoulders, then down
    first = int(np.argmax(ys < 1.49))
    nape = hood.verts[np.abs(hood.verts[:, 1] - 1.60) < 0.025]
    neck = plate.calm(plate.reach(nape[:, [0, 2]] * [1, -1], np.array([0.0, -nape[:, 2].mean()]), th)[None].repeat(3, 0), 4)[1] + 0.012
    neck_mid = nape[:, 2].mean()
    ground = np.concatenate([robe.verts[trunk], straps])
    ground = ground[(ground[:, 1] > 1.40) & (np.abs(ground[:, 0]) < 0.235)]
    slope = []
    for f in np.linspace(0, 1, 8):
        a = cols * half[0]
        q = np.interp(a, th, neck) * (1 - f) + np.interp(a, th, r[first]) * f
        x, z = q * np.sin(a), -q * np.cos(a) + neck_mid * (1 - f)
        d = np.hypot(ground[:, 0][None] - x[:, None], ground[:, 2][None] - z[:, None])
        y = np.where(d < 0.035, ground[:, 1][None], 0).max(1)
        slope.append(np.stack([x, y, z], 1))
    slope = np.array(slope)
    y = slope[..., 1]
    y[y < 1.3] = np.nan
    edge_y = ys[first] + 0.022
    y[-1] = edge_y
    for k in range(6, -1, -1):
        y[k] = np.fmax(y[k], y[k + 1] + 0.002)
    y = np.minimum(y, 1.60)
    for _ in range(5):
        side_y = (np.pad(y, ((0, 0), (1, 0)), "edge")[:, :-1] + np.pad(y, ((0, 0), (0, 1)), "edge")[:, 1:]) / 2
        y = np.maximum(y, 0.5 * y + 0.5 * side_y)
    slope[..., 1] = y + 0.013 + lift
    lip = slope[0].copy()
    away = np.stack([np.sin(cols * half[0]), np.zeros(61), -np.cos(cols * half[0])], 1)
    up = np.array([0.0, 1.0, 0.0])
    ring = [lip - away * 0.004 + up * 0.004, lip + up * 0.026 - away * 0.002, lip + up * 0.032 + away * 0.010, lip + up * 0.022 + away * 0.022, lip + up * 0.004 + away * 0.022]
    collar = ring + list(slope[2:])
    down = np.concatenate([[0], np.cumsum([np.linalg.norm(b - a, axis=1).mean() for a, b in zip(collar, collar[1:])])])
    for q, d in zip(collar, down):
        rows.append(q)
        uv.append(np.stack([cols * 0.62 / plate.TILE, np.full(61, (ys[first] + 0.038 + down[-1] - d) / plate.TILE)], 1))
    head = len(rows)
    for k in range(first, len(ys)):
        put(ys[k], r[k], half[k])
    p = np.stack(rows)
    heap.grid(p, np.stack(uv))
    edge = np.ones(heap.n)
    side = (1 - np.abs(np.tile(cols, len(rows)))) * np.repeat(np.concatenate([np.full(head, half[0]), half[first:]]), 61) * 0.25
    low = heap.v[0][:, 1] < 1.30
    edge[low] = np.minimum(1.0, 0.03 + side[low])
    # the cord that holds it, from one shoulder to the other
    ends = [p[head, 0], p[head, -1]]
    x = np.linspace(ends[0][0], ends[1][0], 17)
    front = pts[pts[:, 2] > 0]
    y = ends[0][1] - 0.075 * (1 - (x / abs(ends[0][0])) ** 2)
    z = np.array([front[(np.abs(front[:, 0] - a) < 0.03) & (np.abs(front[:, 1] - b) < 0.03)][:, 2].max(initial=min(ends[0][2], ends[1][2])) for a, b in zip(x, y)])
    z[0], z[-1] = ends[0][2], ends[1][2]
    for _ in range(3):
        z[1:-1] = np.maximum(z[1:-1], (z[:-2] + z[2:]) / 2)
    n = heap.n
    gear.tube(heap, np.stack([x, y, z + 0.006 + lift * 1.5], 1), 0.005, np.array([0.0, 0.0, 1.0]))
    v = np.concatenate(heap.v)
    edge = np.concatenate([edge, np.ones(len(v) - n)])
    # hung from the chest, then the hips, with a little of each thigh so a stride does not walk through it
    near = robe.weights[trunk[cKDTree(robe.verts[trunk]).query(v, k=6)[1]]].mean(1)
    ix = {b: k for k, b in enumerate(bones)}
    hang = np.zeros_like(near)
    down = ease(1.42, 0.98, v[:, 1])
    leg = 0.55 * ease(0.95, 0.55, v[:, 1])
    left = np.clip(v[:, 0] / 0.22 * 0.5 + 0.5, 0, 1)
    hang[:, ix["Chest"]] = 1 - down
    hang[:, ix["Body"]] = down * (1 - leg)
    hang[:, ix["UpperLeg.L"]], hang[:, ix["UpperLeg.R"]] = down * leg * left, down * leg * (1 - left)
    k = ease(1.50, 1.36, v[:, 1])[:, None]
    v, t, u, w = plate.finish(heap, near * (1 - k) + hang * k)
    return v, t, u, w, edge
