"""Lays the parts of one arm out on a sheet and works out, for every pixel, where on the arm it is, how far from an
edge or a hollow, and how much light gets there. For tools/build_arms.py."""
import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage
from scipy.spatial import cKDTree

import solid

PAD = 5


def orient(part):
    """Faces outwards: closed shapes by their volume, sheets by which side they are."""
    v, n, uv, t = part.mesh()
    a, b, c = v[t[:, 0]], v[t[:, 1]], v[t[:, 2]]
    if part.ring:
        mid = v.mean(0)
        good = (np.cross(a - mid, b - mid) * (c - mid)).sum() > 0
    else:
        good = (np.cross(b - a, c - a)[:, 2].sum() > 0) == part.look.get("front", True)
    return (v, n, uv, t) if good else (v, -n, uv, t[:, ::-1])


def pack(sizes, width, height):
    """MaxRects, best short side; sizes (w, h) in pixels -> [(x, y, turned)] or None."""
    free, out = [(0, 0, width, height)], [None] * len(sizes)
    for k in sorted(range(len(sizes)), key=lambda k: -max(sizes[k]) * 4 - min(sizes[k])):
        best = None
        for turned in (False, True):
            w, h = sizes[k][::-1] if turned else sizes[k]
            for x, y, fw, fh in free:
                if w <= fw and h <= fh:
                    s = (min(fw - w, fh - h), max(fw - w, fh - h))
                    if best is None or s < best[0]:
                        best = (s, x, y, w, h, turned)
        if best is None:
            return None
        _, x, y, w, h, turned = best
        out[k] = (x, y, turned)
        cut = []
        for fx, fy, fw, fh in free:
            if x >= fx + fw or x + w <= fx or y >= fy + fh or y + h <= fy:
                cut.append((fx, fy, fw, fh))
                continue
            if x > fx:
                cut.append((fx, fy, x - fx, fh))
            if x + w < fx + fw:
                cut.append((x + w, fy, fx + fw - x - w, fh))
            if y > fy:
                cut.append((fx, fy, fw, y - fy))
            if y + h < fy + fh:
                cut.append((fx, y + h, fw, fy + fh - y - h))
        free = [a for i, a in enumerate(cut) if not any((a != b or i > j) and a[0] >= b[0] and a[1] >= b[1] and a[0] + a[2] <= b[0] + b[2]
                                                       and a[1] + a[3] <= b[1] + b[3] for j, b in enumerate(cut) if i != j)]
    return out


class Sheet:
    def __init__(self, parts, width, height):
        self.w, self.h = width, height
        parts, lo = list(parts), self._scale(parts)
        while len(parts) < 90:  # cut the longest piece in two for as long as that lets everything be drawn larger
            k = max((k for k, p in enumerate(parts) if len(p.p) > 4 and p.ring), key=lambda k: parts[k].size[1] * parts[k].dense[1], default=None)
            if k is None or parts[k].size[1] < 0.2:
                break
            fresh = parts[:k] + parts[k].halves() + parts[k + 1:]
            more = self._scale(fresh)
            if more < lo * 1.04:
                fresh = [q for p in parts for q in (p.halves() if p.ring and len(p.p) > 4 and p.size[1] * p.dense[1] > 0.7 * parts[k].size[1] * parts[k].dense[1] else [p])]
                more = self._scale(fresh)
                if more < lo * 1.04:
                    break
            parts, lo = fresh, more
        self.parts, self.per_metre = parts, lo
        spots = pack(self._boxes(parts, lo), width, height)
        self.verts, self.normals, self.px, self.flat, self.tris, self.of, self.tri_of = [], [], [], [], [], [], []
        at = 0
        self.edge_at, self.edge_how = [], []
        for k, (part, (x, y, turned)) in enumerate(zip(parts, spots)):
            v, n, flat, t = orient(part)
            q = flat * np.array(part.dense) * lo
            if turned:
                q = np.stack([q[:, 1], part.size[0] * part.dense[0] * lo - q[:, 0]], 1)
            self.verts.append(v), self.normals.append(n), self.flat.append(flat)
            self.px.append(q + [x + PAD, y + PAD]), self.tris.append(t + at)
            self.of.append(np.full(len(v), k)), self.tri_of.append(np.full(len(t), k))
            at += len(v)
            e = solid.edges(v, t)
            self.edge_at.append(e[0]), self.edge_how.append(e[1])
        for n in ("verts", "normals", "px", "flat", "tris", "of", "tri_of", "edge_at", "edge_how"):
            setattr(self, n, np.concatenate(getattr(self, n)))
        self.uv = self.px / [width, height]
        self._fill()

    @staticmethod
    def _boxes(parts, scale):
        return [tuple(np.ceil(np.maximum(p.size * p.dense, 1e-4) * scale).astype(int) + 2 * PAD) for p in parts]

    def _scale(self, parts):
        """As many pixels to the metre as will fit."""
        lo, hi = 100.0, 9000.0
        for _ in range(12):
            mid = (lo * hi) ** 0.5
            lo, hi = (mid, hi) if pack(self._boxes(parts, mid), self.w, self.h) else (lo, mid)
        return lo

    def _fill(self):
        """Every covered pixel: part, place, normal, flat coordinates."""
        self.part = np.full((self.h, self.w), -1, np.int16)
        self.place = np.zeros((self.h, self.w, 3))
        self.normal = np.zeros((self.h, self.w, 3))
        self.ab = np.zeros((self.h, self.w, 2))
        near = np.full((self.h, self.w), -9.0)
        both = np.concatenate([self.verts, self.normals, self.flat], 1)
        for t, k in zip(self.tris, self.tri_of):
            q = self.px[t]
            x0, y0 = np.maximum(np.floor(q.min(0) - 1.5).astype(int), 0)
            x1, y1 = np.minimum(np.ceil(q.max(0) + 1.5).astype(int), [self.w, self.h])
            d = (q[1, 0] - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[2, 0] - q[0, 0]) * (q[1, 1] - q[0, 1])
            if abs(d) < 1e-9 or x1 <= x0 or y1 <= y0:
                continue
            gy, gx = np.mgrid[y0:y1, x0:x1] + 0.5
            s = ((gx - q[0, 0]) * (q[2, 1] - q[0, 1]) - (q[2, 0] - q[0, 0]) * (gy - q[0, 1])) / d
            r = ((q[1, 0] - q[0, 0]) * (gy - q[0, 1]) - (gx - q[0, 0]) * (q[1, 1] - q[0, 1])) / d
            w = np.stack([1 - s - r, s, r], -1)
            size = np.sqrt(abs(d))
            inside = np.minimum(w.min(-1), 0.0) * size
            here = near[y0:y1, x0:x1]
            take = (inside > here) & (inside > -1.8)
            if not take.any():
                continue
            c = np.clip(w[take], 0, 1)
            val = (c / c.sum(1, keepdims=True)) @ both[t]
            here[take] = inside[take]
            self.part[y0:y1, x0:x1][take] = k
            self.place[y0:y1, x0:x1][take] = val[:, :3]
            self.normal[y0:y1, x0:x1][take] = val[:, 3:6]
            self.ab[y0:y1, x0:x1][take] = val[:, 6:]
        self.on = self.part >= 0
        self.nearest = ndimage.distance_transform_edt(~self.on, return_distances=False, return_indices=True)
        self.normal /= np.maximum(np.linalg.norm(self.normal, axis=2, keepdims=True), 1e-9)

    def spread(self, a):
        """Runs what is painted out over the gaps between the pieces."""
        return a[self.nearest[0], self.nearest[1]]

    def measure(self):
        """Distances in metres to the nearest sharp edge, soft edge and hollow, and the light that gets in (0..1)."""
        p = self.place[self.on]
        near = {}
        for name, k in (("sharp", self.edge_how > 0.6), ("soft", self.edge_how > 0.14), ("hollow", self.edge_how < -0.2)):
            d = np.full(len(p), 1.0)
            if k.any():
                d = cKDTree(self.edge_at[k]).query(p, distance_upper_bound=0.05, workers=4)[0]
            near[name] = np.minimum(d, 0.05)
        return near, self.light()

    def light(self, rays=72, grid=1400):
        rng = np.random.default_rng(3)
        tri = self.verts[self.tris]
        area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
        pick = rng.choice(len(tri), 500000, p=area / area.sum())
        r = rng.random((len(pick), 2))
        r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
        dots = tri[pick, 0] + r[:, :1] * (tri[pick, 1] - tri[pick, 0]) + r[:, 1:] * (tri[pick, 2] - tri[pick, 0])
        small = np.zeros_like(self.on)
        small[::2, ::2] = True
        ask = self.on & small
        p, n = self.place[ask], self.normal[ask]
        lo, hi = self.verts.min(0), self.verts.max(0)
        mid, cell = (lo + hi) / 2, max(np.linalg.norm(hi - lo) / grid, 0.0006)
        k = np.arange(rays) + 0.5
        y, a = 1 - 2 * k / rays, np.pi * (1 + 5 ** 0.5) * k
        dirs = np.stack([np.cos(a) * np.sqrt(1 - y * y), y, np.sin(a) * np.sqrt(1 - y * y)], 1)
        got, all_ = np.zeros(len(p)), np.zeros(len(p))
        start = p + n * 1.6 * cell
        for d in dirs:
            s = np.cross(d, [0.31, 0.2, 0.93])
            s /= np.linalg.norm(s)
            t = np.cross(d, s)
            index = lambda q: (np.clip((q - mid) @ s / cell + grid / 2, 0, grid - 1).astype(int) * grid + np.clip((q - mid) @ t / cell + grid / 2, 0, grid - 1).astype(int))
            deep = np.full(grid * grid, -9.0)
            np.maximum.at(deep, index(dots), (dots - mid) @ d)
            w = np.clip(n @ d, 0, 1)
            k = w > 0
            clear = (start[k] - mid) @ d > deep[index(start[k])] - 1.2 * cell
            got[k] += w[k] * clear
            all_[k] += w[k]
        full = np.ones((self.h, self.w))
        full[ask] = got / np.maximum(all_, 1e-6)
        at = ndimage.distance_transform_edt(~ask, return_distances=False, return_indices=True)
        full = full[at[0], at[1]]
        k = self.on.astype(float)
        blur = lambda q: ndimage.gaussian_filter(q, 2.0)
        return (blur(full * k) / np.maximum(blur(k), 1e-6))[self.on]

    def bumps(self, height, strength=1.0):
        """Height in metres -> a tangent space normal map (GL), true to size whatever the stretch of the sheet."""
        h = self.spread(height)
        p, part = self.spread(self.place), self.spread(self.part)
        out = np.zeros((self.h, self.w, 3))
        out[..., 2] = 1.0
        for axis, k, sign in ((1, 0, -1.0), (0, 1, 1.0)):
            f, b = np.roll(h, -1, axis), np.roll(h, 1, axis)
            pf, pb = np.roll(p, -1, axis), np.roll(p, 1, axis)
            sf, sb = np.roll(part, -1, axis) == part, np.roll(part, 1, axis) == part
            f, b = np.where(sf, f, h), np.where(sb, b, h)
            step = np.linalg.norm(np.where(sf[..., None], pf, p) - np.where(sb[..., None], pb, p), axis=2)
            step = np.where((~self.spread(self.on)) | (step < 1e-6), 1.0, np.maximum(step, 0.35 / self.per_metre))
            out[..., k] = sign * (f - b) / step * strength
        out[..., :2] = np.clip(out[..., :2], -1.6, 1.6)
        n = out / np.linalg.norm(out, axis=2, keepdims=True)
        return self.spread(np.where(self.on[..., None], n, [0, 0, 1])) * 0.5 + 0.5


def picture(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype("u1"))


def crisp(im, amount=60):
    return im.filter(ImageFilter.UnsharpMask(1.2, amount, 0))
