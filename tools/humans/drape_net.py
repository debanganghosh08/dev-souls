"""Nets of cloth for the draped wardrobe (W28). A patch is a dense grid of points, rows from hem to hem, columns along
them: the garment with all its folds. The game gets the same grid with fewer rows and columns; since both have the very
same picture coordinates, what the coarse one lacks is worked out point for point (no rays, so nothing of a body or of a
neighbouring layer can get into it) and written into one sheet for the outfit:
    <name>_normal.png   what bends the light: folds, gathers, seams, stitches (x along the columns, y along the rows)
    <name>_mask.png     red the light that reaches it, green where its second colour lies, blue seams and stitches (darker)"""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage, sparse
from scipy.sparse.linalg import splu

import geom

PAD = 10  # pixels of its own edge about every patch, so no neighbour shows in it from far off


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


EVEN = 1.0  # how much it counts in print_map that dots are of one size, against that they are round
PRINT = 0.0125  # metres from dot to dot in the finest print (scripts/systems/garment.gdshader)


def print_map(p, front, backs, row=0, hold=None):
    """Where every point of a garment `p` lies in the print, in metres, aside from the column `front` and down from the row `row`.
    The way there keeps angles first (least squares conformal map) and sizes second (`EVEN`), so a dot is near to round
    everywhere, if a little larger over the hip than at the waist; both middles are straight in it, a whole number of dots apart, so that no seam cuts one.
    `hold`: the middles are only drawn to that with so much weight a metre, where a curved seam would else squeeze the print beside it."""
    out, R = np.zeros((*p.shape[:2], 2)), len(p)
    for back in backs:
        cols = np.arange(front, back + 1) if back > front else np.arange(front, back - 1, -1)
        q, C = p[:, cols], len(cols)
        i = np.arange(R * C).reshape(R, C)
        x, tris = q.reshape(-1, 3), np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
        a, b, c = x[tris[:, 0]], x[tris[:, 1]], x[tris[:, 2]]
        n = np.cross(b - a, c - a)
        twice = np.linalg.norm(n, axis=1)
        good = twice > 1e-10
        aside = np.tile((q[:-1, 1:] + q[1:, 1:] - q[:-1, :-1] - q[1:, :-1]).reshape(-1, 3), (2, 1))[good]  # the way the rows run
        a, b, c, tris, n, twice = a[good], b[good], c[good], tris[good], n[good], twice[good]
        ax = unit(b - a)
        ay = np.cross(n / twice[:, None], ax)
        flat = np.stack([np.zeros((len(a), 2)), np.stack([((b - a) * ax).sum(1), ((b - a) * ay).sum(1)], 1), np.stack([((c - a) * ax).sum(1), ((c - a) * ay).sum(1)], 1)], 1)
        k, of = np.repeat(np.arange(len(a))[:, None], 3, 1).ravel(), tris.ravel()
        far = flat[:, [2, 0, 1]] - flat[:, [1, 2, 0]]  # the side over against each corner
        root = np.sqrt(twice)[:, None]
        gx, gy = (-far[..., 1] / root).ravel(), (far[..., 0] / root).ravel()  # of what lies at the corners: how it grows along both axes
        N, F = R * C, len(a)
        A = sparse.csr_matrix((np.r_[gx, -gy, gy, gx], (np.r_[k, k, k + F, k + F], np.r_[of, of + N, of, of + N])), (2 * F, 2 * N))
        to = unit(np.stack([(aside * ax).sum(1), (aside * ay).sum(1)], 1)) * EVEN * root / 2 ** 0.5
        one = EVEN / 2 ** 0.5
        A = sparse.vstack([A, sparse.csr_matrix((one * np.r_[gx, gy, gx, gy], (np.r_[k, k + F, k + 2 * F, k + 3 * F], np.r_[of, of, of + N, of + N])), (4 * F, 2 * N))]).tocsr()
        goal = np.r_[np.zeros(2 * F), to[:, 0], to[:, 1], -to[:, 1], to[:, 0]]
        long = np.linalg.norm(np.diff(q, axis=1), axis=2).sum(1)
        whole = np.round(long.mean() / PRINT) * PRINT
        held = np.r_[i[:, 0], i[:, -1], N + i[row, 0]] if hold is None else np.r_[i[row, 0], N + i[row, 0]]
        at = np.zeros(2 * N)
        at[i[:, -1]] = whole
        if hold is not None:
            ends = np.r_[i[1:, 0], i[1:, -1]]
            weigh = hold * np.sqrt(np.r_[np.linalg.norm(np.diff(q[:, 0], axis=0), axis=1), np.linalg.norm(np.diff(q[:, -1], axis=0), axis=1)])
            A = sparse.vstack([A, sparse.csr_matrix((weigh, (np.arange(len(ends)), ends)), (len(ends), 2 * N))]).tocsr()
            goal, at = np.r_[goal, weigh * at[ends]], np.zeros(2 * N)
        free = np.setdiff1d(np.arange(2 * N), held)
        B = A[:, free]
        at[free] = splu((B.T @ B + 1e-9 * sparse.identity(len(free))).tocsc()).solve(B.T @ (goal - A @ at))
        out[:, cols, 0], out[:, cols, 1] = at[:N].reshape(R, C) * (1 if back > front else -1), at[N:].reshape(R, C)
    return out


class Patch:
    """p: (rows, cols, 3). `ring`: the last column is the first again. `w`: (rows, cols, bones). `rows`, `cols`: which of
    them the game gets. `detail(s, t)`: height in metres of what is finer than the net, s and t metres along and down;
    `second(s, t)`: 0..1, where the second colour lies; `ink(s, t)`: 0..1, dark lines of seams. `shapes`: {name: (rows, cols, 3)}."""

    def __init__(self, name, p, w, rows, cols, ring=False, detail=None, second=None, ink=None, flip=False, dense=1.0, shapes=None, su=None, sv=None):
        self.name, self.p, self.w, self.ring = name, np.asarray(p, float), w, ring
        self.rows, self.cols = np.unique(rows), np.unique(cols)
        self.detail, self.second, self.ink, self.flip, self.dense, self.shapes = detail, second, ink, flip, dense, shapes or {}
        dc, dr = np.linalg.norm(np.diff(self.p, axis=1), axis=2), np.linalg.norm(np.diff(self.p, axis=0), axis=2)
        self.su = np.concatenate([[0], np.cumsum(np.maximum(np.median(dc, 0), 1e-5))]) if su is None else np.asarray(su, float)
        self.sv = np.concatenate([[0], np.cumsum(np.maximum(np.median(dr, 1), 1e-5))]) if sv is None else np.asarray(sv, float)
        self.n = self.normals(self.p)
        self.light = None

    def normals(self, p):
        q = p
        if self.ring:
            q = np.concatenate([p[:, -2:-1], p, p[:, 1:2]], 1)
            a = (q[:, 2:] - q[:, :-2])
        else:
            a = np.gradient(p, axis=1)
        b = np.gradient(p, axis=0)
        n = np.cross(b, a)
        thin = np.linalg.norm(n, axis=-1) < 1e-14
        if thin.any():  # where rows run together (a tip) the next row's stands in
            for i in range(1, len(n)):
                n[i][thin[i]] = n[i - 1][thin[i]]
            for i in range(len(n) - 2, -1, -1):
                n[i][thin[i] & (np.linalg.norm(n[i], axis=-1) < 1e-14)] = n[i + 1][thin[i] & (np.linalg.norm(n[i], axis=-1) < 1e-14)]
        return unit(n) * (-1 if self.flip else 1)

    def tangents(self, n, p):
        a = np.gradient(p, axis=1) if not self.ring else (lambda q: q[:, 2:] - q[:, :-2])(np.concatenate([p[:, -2:-1], p, p[:, 1:2]], 1))
        return unit(a - n * (a * n).sum(-1, keepdims=True))

    def faces(self):
        """Triangles over the coarse net, facing along its normals."""
        r, c = len(self.rows), len(self.cols)
        i = np.arange(r * c).reshape(r, c)
        a, b, d, e = i[:-1, :-1].ravel(), i[:-1, 1:].ravel(), i[1:, :-1].ravel(), i[1:, 1:].ravel()
        t = np.concatenate([np.stack([a, d, e], 1), np.stack([a, e, b], 1)])
        return t[:, ::-1] if self.flip else t

    def coarse(self, x):
        return x[np.ix_(self.rows, self.cols)].reshape(len(self.rows) * len(self.cols), *x.shape[2:])


def cut_up(q, n):
    """A long strip in n pieces beside each other, for the sheet's sake: they share the points and normals where they meet."""
    at = [q.cols[np.argmin(np.abs(q.cols - k))] for k in np.linspace(0, q.p.shape[1] - 1, n + 1)]
    out = []
    for k, (a, b) in enumerate(zip(at, at[1:])):
        off = q.su[a]
        of = lambda f: None if f is None else (lambda s, t, f=f, off=off: f(s + off, t))
        c = Patch(f"{q.name}_{k}", q.p[:, a:b + 1], q.w[:, a:b + 1], q.rows, q.cols[(q.cols >= a) & (q.cols <= b)] - a, False, of(q.detail), of(q.second), of(q.ink), q.flip, q.dense,
                  {name: p[:, a:b + 1] for name, p in q.shapes.items()}, q.su[a:b + 1] - off, q.sv)
        c.n = q.n[:, a:b + 1]
        c.whole, c.part, c.ahead, c.fold = q, (a, b + 1), getattr(q, "ahead", 0.0), getattr(q, "fold", None) or (getattr(q, "turn", None) or (0, 0))[:2]
        out.append(c)
    return out


def turned(p, n, thick=0.0016, deep=0.008, last=True, first=False):
    """Cloth has a thickness: the edge is folded in behind itself. Adds three rows after the last (before the first)."""
    def fold(edge, nn, inner):
        up = unit(inner - edge)
        return np.stack([edge - up * thick * 0.35 - nn * thick * 0.5, edge - nn * thick, edge - nn * thick + up * deep])
    head = [fold(p[0], n[0], p[1])[::-1]] if first else []
    tail = [fold(p[-1], n[-1], p[-2])] if last else []
    return np.concatenate(head + [p] + tail)


# ---- finer than the net: heights in metres

def ridge(x, at, wide):
    return np.exp(-((x - at) / wide) ** 2)


def stitches(along, across, at, length=0.0032, gap=0.0011, wide=0.00055):
    """A row of thread lying along `along` at `across` == at. -> 0..1"""
    k = np.mod(along, length)
    bead = np.clip(np.sin(np.pi * np.clip(k / (length - gap), 0, 1)), 0, 1) ** 0.5
    return bead * np.exp(-((across - at) / wide) ** 2)


def noise(s, t, wide, seed):
    """Smooth noise over metres, about -1..1."""
    r = np.random.default_rng(seed)
    out = np.zeros(np.broadcast(s, t).shape)
    for _ in range(14):
        a, f, q = r.uniform(0, 2 * np.pi), r.uniform(0.6, 1.5) * 2 * np.pi / wide, r.uniform(0, 6.3)
        out += np.sin((np.cos(a) * s + np.sin(a) * t) * f + q)
    return out / 3.8


# ---- the sheet

def pack(patches, size):
    """Places every patch on a sheet (wide, high) at one scale (times its `dense`). -> pixels a metre."""
    all_ = patches
    patches = [q for q in patches if not getattr(q, "twin", None)]  # the other foot lies on the same place

    def lay(scale):
        items = sorted(patches, key=lambda q: -q.sv[-1] * q.dense)
        shelves, out, y = [], {}, 0
        for q in items:
            w, h = int(np.ceil(q.su[-1] * scale * q.dense)) + 2 * PAD, int(np.ceil(q.sv[-1] * scale * q.dense)) + 2 * PAD
            if w > size[0]:
                return None
            for s in shelves:
                if s[2] + w <= size[0] and h <= s[1]:
                    out[q.name] = (s[2], s[0], w, h)
                    s[2] += w
                    break
            else:
                if y + h > size[1]:
                    return None
                shelves.append([y, h, w])
                out[q.name] = (0, y, w, h)
                y += h
        return out
    lo, hi = 50.0, 6000.0
    for _ in range(24):
        mid = (lo + hi) / 2
        lo, hi = (mid, hi) if lay(mid) else (lo, mid)
    got = lay(lo)
    for q in patches:
        q.rect = got[q.name]
        x, y, w, h = q.rect
        q.scale = (np.array([w, h]) - 2 * PAD - 1) / np.array([q.su[-1], q.sv[-1]])
        q.uv_of = lambda s, t, q=q: np.stack([(q.rect[0] + PAD + 0.5 + s * q.scale[0]) / size[0], (q.rect[1] + PAD + 0.5 + t * q.scale[1]) / size[1]], -1)
    for q in all_:
        if getattr(q, "twin", None):
            q.rect, q.scale, q.uv_of = q.twin.rect, q.twin.scale, q.twin.uv_of
    return lo


def bake(patches, size):
    """-> (normal, mask) as uint8 arrays. The coarse net's own shading is taken triangle by triangle, as the game does it."""
    normal, mask = np.zeros((size[1], size[0], 3)), np.zeros((size[1], size[0], 3))
    normal[:] = (0.5, 0.5, 1.0)
    mask[:] = (1.0, 0.0, 0.0)
    for q in patches:
        if getattr(q, "twin", None):
            continue
        x0, y0, w, h = q.rect
        s = np.clip((np.arange(w) - PAD) / q.scale[0], 0, q.su[-1])
        t = np.clip((np.arange(h) - PAD) / q.scale[1], 0, q.sv[-1])
        ci, ri = np.interp(s, q.su, np.arange(len(q.su))), np.interp(t, q.sv, np.arange(len(q.sv)))
        at = np.stack(np.meshgrid(ri, ci, indexing="ij"))
        get = lambda f: np.stack([ndimage.map_coordinates(f[..., k], at, order=1, mode="nearest") for k in range(f.shape[-1])], -1)
        fine, ts = unit(get(q.n)), unit(get(q.tangents(q.n, q.p)))
        S, T_ = np.meshgrid(s, t)
        if q.detail is not None:
            step = 0.5 / q.scale.mean()
            dh_s = (q.detail(S + step, T_) - q.detail(S - step, T_)) / (2 * step)
            dh_t = (q.detail(S, T_ + step) - q.detail(S, T_ - step)) / (2 * step)
            down = np.cross(ts, fine) * (-1 if q.flip else 1)
            fine = unit(fine - ts * dh_s[..., None] - down * dh_t[..., None])
        # the coarse net under it
        n0, t0, b0 = shading(q)
        a, b = np.searchsorted(q.sv[q.rows], t, "right") - 1, np.searchsorted(q.su[q.cols], s, "right") - 1
        a, b = np.clip(a, 0, len(q.rows) - 2), np.clip(b, 0, len(q.cols) - 2)
        fv = (t - q.sv[q.rows][a]) / np.maximum(np.diff(q.sv[q.rows])[a], 1e-9)
        fu = (s - q.su[q.cols][b]) / np.maximum(np.diff(q.su[q.cols])[b], 1e-9)
        fv, fu = np.clip(fv, 0, 1)[:, None, None], np.clip(fu, 0, 1)[None, :, None]
        A, B = np.meshgrid(a, b, indexing="ij")

        def low(f):
            f00, f01, f10, f11 = f[A, B], f[A, B + 1], f[A + 1, B], f[A + 1, B + 1]
            one = f00 + (f10 - f00) * fv + (f11 - f10) * fu  # triangle a d e: under the diagonal
            two = f00 + (f01 - f00) * fu + (f11 - f01) * fv
            return np.where(fv >= fu, one, two)
        N, T0, B0 = unit(low(n0)), unit(low(t0)), unit(low(b0))
        x = np.stack([(fine * T0).sum(-1), (fine * B0).sum(-1), (fine * N).sum(-1)], -1)
        x[..., 2] = np.maximum(x[..., 2], 0.12)
        normal[y0:y0 + h, x0:x0 + w] = unit(x) * 0.5 + 0.5
        light = np.ones(S.shape) if q.light is None else np.clip(ndimage.map_coordinates(q.light, at, order=1, mode="nearest"), 0, 1)
        mask[y0:y0 + h, x0:x0 + w] = np.stack([light, np.zeros_like(S) if q.second is None else np.clip(q.second(S, T_), 0, 1), np.zeros_like(S) if q.ink is None else np.clip(q.ink(S, T_), 0, 1)], -1)
    return [np.round(np.clip(k, 0, 1) * 255).astype(np.uint8) for k in (normal, mask)]


def shading(q):
    """Normal, tangent and binormal of the coarse net's points, as they go into the file (binormal = n x t * side)."""
    pick = np.ix_(q.rows, q.cols)
    n, t = q.n[pick], unit(q.tangents(q.n, q.p)[pick])
    t = unit(t - n * (t * n).sum(-1, keepdims=True))
    return n, t, np.cross(n, t)


def shade(patches, sheds, rays=110, cell=0.0022, reach=0.004):
    """Light from all round that reaches every point of the dense nets, past everything in `sheds` (point clouds)."""
    dots = np.concatenate([p.p.reshape(-1, 3) for p in patches] + list(sheds))
    lo, hi = dots.min(0) - 0.02, dots.max(0) + 0.02
    mid, span = (lo + hi) / 2, float(np.linalg.norm(hi - lo))
    size = int(span / cell) + 2
    k = np.arange(rays) + 0.5
    y = 1 - 1.65 * k / rays
    a = np.pi * (1 + 5 ** 0.5) * k
    dirs = np.stack([np.cos(a) * np.sqrt(np.maximum(1 - y * y, 0)), y, np.sin(a) * np.sqrt(np.maximum(1 - y * y, 0))], 1)
    got = [[np.zeros(p.p.shape[:2]), np.zeros(p.p.shape[:2])] for p in patches]
    for d in dirs:
        s = unit(np.cross(d, [0.31, 0.2, 0.93]))
        t = np.cross(d, s)
        cells = lambda p: tuple(np.clip((((p - mid) @ ax) / cell + size / 2), 0, size - 1).astype(int) for ax in (s, t))
        deep = np.full((size, size), -9.0, np.float32)
        np.maximum.at(deep, cells(dots), ((dots - mid) @ d).astype(np.float32))
        deep = ndimage.grey_closing(deep, 3)
        for p, g in zip(patches, got):
            x = np.clip(p.n @ d, 0, 1)
            q = p.p + p.n * reach
            g[0] += x * ((q - mid) @ d > deep[cells(q)] - 0.0015)
            g[1] += x
    for p, g in zip(patches, got):
        light = np.clip(0.10 + 0.95 * g[0] / np.maximum(g[1], 1e-6), getattr(p, "least", 0), 1)
        p.light = ndimage.gaussian_filter(light, 0.8, mode=["nearest", "wrap" if p.ring else "nearest"])
        if getattr(p, "even_seam", 0):  # metres: a narrow shade along the seam in her middle is filled up to the light beside it
            p.light = ndimage.grey_closing(p.light, (1, 2 * int(p.even_seam / 2 / (p.su[-1] / len(p.su))) + 1), mode="reflect")
        if getattr(p, "even_light", 0):  # metres along it: the scallops of a flounce over it leave no spots
            p.light = ndimage.gaussian_filter1d(p.light, p.even_light / (p.su[-1] / len(p.su)), axis=1, mode="wrap" if p.ring else "nearest")


IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
process/fix_alpha_border=false
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
"""


def save_sheet(folder, name, normal, mask):
    os.makedirs(folder, exist_ok=True)
    for kind, a, is_normal in (("normal", normal, 1), ("mask", mask, 2)):
        path = os.path.join(folder, f"{name}_{kind}.png")
        Image.fromarray(a).save(path, optimize=True)
        if not os.path.exists(path + ".import") or "valid=false" in open(path + ".import", encoding="utf8").read():  # once failed, Godot never tries again
            open(path + ".import", "w", encoding="utf8", newline="\n").write(IMPORT % is_normal)
