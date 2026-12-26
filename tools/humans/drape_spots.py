"""No mark in a map that could be read as her body (W28): on every close-fitting garment the shade channel of the baked sheet
may darken along edges, seams, folds and under a bow, but never in a closed spot of its own. A build that finds one writes
nothing of that outfit."""
import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

CLOSE = ("tube", "halter", "brief", "shorts", "gym", "crop", "yoke")  # patches that lie on her
WIDE = 0.030  # metres the surroundings are evened over
DARKER = 0.045  # of full light a spot may be darker than them
SMALL = 0.12  # square centimetres that do not count
EDGE = 0.014  # metres along the edges of the cloth, where hem and turning shade it


def spots(light, px, free):
    """light: 0..1 (rows, cols) of one patch; px: pixels a metre (rows, cols); free: where nothing lies over it.
    -> [(darker by, square cm, row, col)]"""
    k = free.astype(float)
    blur = lambda x: ndimage.gaussian_filter(x, (WIDE * px[0], WIDE * px[1]), mode="nearest")
    near = blur(light * k) / np.maximum(blur(k), 1e-3)
    low = (near - ndimage.gaussian_filter(light, 1.0)) * free
    named, n = ndimage.label(low > DARKER)
    out = []
    border = ndimage.binary_dilation(~free, iterations=3)
    border[:3] = border[-3:] = True
    for j in range(1, n + 1):
        at = named == j
        size = at.sum() / (px[0] * px[1]) * 1e4
        if size > SMALL and not (at & border).any():
            r, c = ndimage.center_of_mass(at)
            out.append((round(float(low[at].max()), 3), round(float(size), 2), int(r), int(c)))
    return out


def judge(parts, mask):
    """parts: {piece: patches} already packed; mask: the baked sheet. -> faults as sentences."""
    bad = []
    for piece, group in parts.items():
        for q in group:
            if not q.name.startswith(CLOSE) or getattr(q, "twin", None):
                continue
            x, y, w, h = q.rect
            light = mask[y:y + h, x:x + w, 0] / 255.0
            over = np.concatenate([o.p.reshape(-1, 3) for o in group if o is not q] or [np.full((1, 3), 9.0)])
            seen = cKDTree(over).query(q.p + q.n * 0.006, distance_upper_bound=0.016)[0] > 1  # nothing of the garment lies on it
            pad = [(n - s * a) / 2 for n, s, a in ((h, q.scale[1], q.sv[-1]), (w, q.scale[0], q.su[-1]))]
            t, s = (np.arange(h) - pad[0]) / q.scale[1], (np.arange(w) - pad[1]) / q.scale[0]
            i, j = np.interp(t, q.sv, np.arange(len(q.sv))), np.interp(s, q.su, np.arange(len(q.su)))
            free = ndimage.map_coordinates(seen.astype(float), np.meshgrid(i, j, indexing="ij"), order=1) > 0.99
            turn = getattr(q, "turn", None) or (3, 3)
            top, low = q.sv[turn[0] or 0], q.sv[len(q.sv) - 1 - (turn[1] or 0)]
            free &= ((t > top + EDGE) & (t < low - EDGE))[:, None]
            if getattr(q, "seams", None):  # one half: across the seam in her middle the other one, its mirror, goes on
                a, b = int(np.ceil(max(pad[1], 0))), w - int(np.ceil(max(pad[1], 0)))
                light, free, j = (np.concatenate([k[..., a:b][..., ::-1], k[..., a:b], k[..., a:b][..., ::-1]], -1) for k in (light, free, j))
            for by, size, r, c in spots(light, (q.scale[1], q.scale[0]), free):
                p = q.p[int(round(i[r])), int(round(j[c]))]
                bad.append(f"the map of {piece} has a dark spot on the {q.name} (by {by:.2f}, {size} square cm) at {np.round(p, 2).tolist()}")
    return bad
