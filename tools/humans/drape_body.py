"""The dressmaker's dummy for the draped wardrobe (W28): a woman on her own figure in metres, and round her padded
shapes as distance fields. Cloth is never laid on or draped over the body itself: a field is first closed with a big ball
(it spans every hollow narrower than that: between the breasts, in the lap, between the legs) and then evened, so nothing
of the body under a garment can be read in its shape or in the maps baked from it."""
import hashlib
import os

import numpy as np
from scipy import ndimage
from scipy.spatial import cKDTree

import drape_check
import geom

STEP = 0.004
CACHE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", ".cache", "drape")


def ease(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Field:
    """Signed distance on a grid, positive outside."""

    def __init__(self, low, values):
        self.low, self.values = np.asarray(low, float), values.astype(np.float32)
        self.slope = None

    def at(self, p):
        q = (np.asarray(p, float) - self.low) / STEP
        return ndimage.map_coordinates(self.values, np.moveaxis(q, -1, 0), order=1, mode="nearest")

    def normal(self, p):
        h = STEP * 1.5
        g = np.stack([self.at(p + h * e) - self.at(p - h * e) for e in np.eye(3)], -1)
        return g / np.maximum(np.linalg.norm(g, axis=-1, keepdims=True), 1e-9)

    def onto(self, p, level, rounds=6):
        for _ in range(rounds):
            p = p - self.normal(p) * (self.at(p) - level)[..., None]
        return p

    def ray(self, start, way, level, far=0.34):
        """From far outside in towards `start`: where the field is first at `level`."""
        start, way = np.broadcast_arrays(np.asarray(start, float), np.asarray(way, float))
        got, last, r = np.zeros(start.shape[:-1]), None, np.full(start.shape[:-1], far)
        done = np.zeros(start.shape[:-1], bool)
        for s in np.arange(far, -0.004, -0.004):
            f = self.at(start + way * s) - level
            if last is not None:
                hit = (f <= 0) & ~done
                got[hit] = s + 0.004 * (-f[hit]) / np.maximum(last[hit] - f[hit], 1e-9)
                done |= hit
            last = f
        return got


def evened(field, mm):
    return Field(field.low, ndimage.gaussian_filter(field.values, mm / 1000 / STEP, mode="nearest"))



def packed(field):
    """A field in a third of the room, bit for bit the same: the steps from cell to cell of its half floats."""
    a = np.asarray(field, np.float16).view(np.int16)
    return np.diff(np.diff(a, axis=2, prepend=np.int16(0)), axis=1, prepend=np.int16(0))


def fetched(name):
    """-> where a kept field begins, its values."""
    d = np.load(name)
    if "field" in d:
        return d["low"], d["field"].astype(np.float32)
    whole = np.cumsum(np.cumsum(d["steps"], axis=1, dtype=np.int16), axis=2, dtype=np.int16)
    return d["low"], whole.view(np.float16).astype(np.float32)


def put_by(name, low, field, most=350e6):
    """Keeps a distance field on disk, and of all kept ones only the newest `most` bytes: they are quickly made again."""
    half = f"{name[:-4]}.{os.getpid()}.tmp.npz"
    np.savez_compressed(half, low=low, steps=packed(field))
    try:
        os.replace(half, name)  # whole or not at all: another build may be reading
    except PermissionError:  # another one just put the same field there and it is being read
        os.remove(half)
    kept = sorted((os.path.join(CACHE, n) for n in os.listdir(CACHE) if n.startswith(("closed_", "posed_", "solid_"))), key=os.path.getmtime, reverse=True)
    for n, size in zip(kept, np.cumsum([os.path.getsize(n) for n in kept])):
        if size > most and n != name:
            try:
                os.remove(n)
            except OSError:
                pass


class Dummy:
    def __init__(self, path, bones, joints):
        d = np.load(path, allow_pickle=True)
        self.path, self.bones, self.joints = path, list(bones), {k: np.asarray(v, float) for k, v in joints.items()}
        self.ix = {b: k for k, b in enumerate(self.bones)}
        self.v, self.tris = np.asarray(d["own"], float), np.asarray(d["tris"], int)
        self.rest_v = np.asarray(d["v"], float)
        self.w = np.zeros((len(self.v), len(self.bones)))
        self.w[:, [self.ix[str(b)] for b in d["bones"]]] = d["w"]
        self.n = geom.smooth_normals(self.v, self.tris)
        self.drawn = np.asarray(d["drawn"], bool)
        self.key = hashlib.sha1(open(path, "rb").read()).hexdigest()[:12]
        arm = [k for b, k in self.ix.items() if b.startswith(("UpperArm", "LowerArm", "Wrist", "Index", "Middle", "Ring", "Pinky", "Thumb"))]
        self.arm = self.w[:, arm].sum(1)
        self.tree = cKDTree(self.v)
        self.dots, t = drape_check.scatter(self.v, self.tris, 0.002)
        self.dot_arm = self.arm[self.tris[t, 0]]
        v = self.v
        mid = (np.abs(v[:, 0]) < 0.006) & (v[:, 1] > 0.6) & (v[:, 1] < 1.0)
        self.crotch = float(v[mid][:, 1].min())
        ys = np.arange(self.crotch, 1.42, 0.01)
        trunk = self.arm < 0.3
        wide = np.array([np.ptp(v[trunk & (np.abs(v[:, 1] - y) < 0.008)][:, 0]) for y in ys])
        self.waist = float(ys[(ys > 1.03) & (ys < 1.22)][np.argmin(wide[(ys > 1.03) & (ys < 1.22)])])
        self.hip = float(ys[ys < 1.0][np.argmax(wide[ys < 1.0])])
        front = np.array([v[trunk & (np.abs(v[:, 1] - y) < 0.008)][:, 2].max() for y in ys])
        up = (ys > 1.15) & (ys < 1.36)
        self.bust = float(ys[up][np.argmax(front[up])])
        blank = v[~self.drawn & (self.arm < 0.3)][:, 1]
        self.blank = {"chest": (float(blank[blank > 1.1].min()), float(blank[blank > 1.1].max())), "lap": (float(blank[blank < 1.1].min()), float(blank[blank < 1.1].max()))}
        self.made = {}

    # ---- fields

    def _solid(self):
        """Which cells of the grid are body (arms left out); -> low corner, bool array, distance outside."""
        name = os.path.join(CACHE, f"solid_{self.key}.npz")
        if os.path.exists(name):
            os.utime(name)
            return fetched(name)
        os.makedirs(CACHE, exist_ok=True)
        low, high = np.array([-0.30, 0.44, -0.24]), np.array([0.30, 1.56, 0.32])
        shape = np.round((high - low) / STEP).astype(int) + 1
        shell = np.zeros(shape, bool)
        k = np.round((self.dots - low) / STEP).astype(int)
        ok = ((k >= 0) & (k < shape)).all(1)
        shell[tuple(k[ok].T)] = True
        shell[:, 0] = shell[:, -1] = True  # lids where the grid cuts legs and neck: filled from slices instead
        body = np.zeros(shape, bool)
        for j in range(1, shape[1] - 1):  # ring by ring: every slice of a standing figure is closed curves
            body[:, j] = ndimage.binary_fill_holes(ndimage.binary_dilation(shell[:, j], iterations=1))
            body[:, j] = ndimage.binary_erosion(body[:, j], iterations=1) | shell[:, j]
        body[:, 0], body[:, -1] = body[:, 1], body[:, -2]
        cells = np.stack(np.meshgrid(*[low[a] + STEP * np.arange(shape[a]) for a in range(3)], indexing="ij"), -1)
        near = np.abs(ndimage.distance_transform_edt(~shell) * STEP) < 0.03
        d = np.where(body, -1.0, 1.0) * np.minimum(ndimage.distance_transform_edt(~shell) * STEP, 1.0)
        got, at = cKDTree(self.dots).query(cells[near], workers=4)
        d[near] = np.where(body[near], -1.0, 1.0) * got
        arm = np.zeros(shape, bool)
        inside = np.argwhere(body)
        arm[tuple(inside.T)] = self.dot_arm[cKDTree(self.dots[::4]).query(low + inside * STEP, workers=4)[1] * 4] > 0.5
        d[arm] = 0.004  # cut off at the shoulder
        put_by(name, low, d)
        return low, d.astype(np.float16).astype(np.float32)  # as it is read from the disk, or the next build would hang all anew

    def closed(self, ball, even, only=None):
        """The body closed with a ball of radius `ball`, evened over `even` mm. `only`: 1 or -1, one leg by itself."""
        key = (ball, even, only)
        if key not in self.made:
            name = os.path.join(CACHE, f"closed_{self.key}_{ball}_{even}_{only}.npz")
            low, d = self._solid()
            if os.path.exists(name):
                os.utime(name)
                self.made[key] = Field(low, fetched(name)[1])
            else:
                d = d.copy()
                if only is not None:
                    x = low[0] + STEP * np.arange(d.shape[0])
                    d = np.maximum(d, (-(x * only) - 0.0)[:, None, None])
                out = ndimage.distance_transform_edt(d > 0) * STEP
                out = np.where(d > 0, np.where(d < 0.028, d, out), 0)
                far = out >= ball
                e = ndimage.distance_transform_edt(~far) * STEP
                hull = ball - e  # positive outside of the closed shape, up to the ball
                field = np.where(hull > 0, np.minimum(d, 1), hull)
                field = np.where((hull > 0) & (d > 0), hull, field)
                field = np.where(hull >= ball * 0.98, np.maximum(d, hull), field)
                f = evened(Field(low, field), even)
                put_by(name, low, f.values)
                self.made[key] = Field(low, f.values.astype(np.float16).astype(np.float32))
        return self.made[key]

    def middle(self, y):
        """The axis of the trunk at a height: what angles are counted round."""
        if not hasattr(self, "_mid"):
            ys = np.arange(0.70, 1.52, 0.01)
            k = self.arm < 0.3
            z = np.array([np.mean([self.v[k & (np.abs(self.v[:, 1] - y) < 0.01)][:, 2].min(), self.v[k & (np.abs(self.v[:, 1] - y) < 0.01)][:, 2].max()]) for y in ys])
            self._mid = ys, ndimage.gaussian_filter1d(z, 8, mode="nearest")
        return np.interp(y, *self._mid)

    def round(self, field, th, y, level):
        """Points at angle th (0 in front, her left positive) and height y where the field is at `level`."""
        th, y = np.broadcast_arrays(np.asarray(th, float), np.asarray(y, float))
        way = np.stack([np.sin(th), 0 * th, np.cos(th)], -1)
        at = np.stack([0 * y, y, self.middle(y)], -1)
        return at + way * field.ray(at, way, level)[..., None]

    # ---- weights

    def skin(self, p, k=8, trunk=True):
        """The body's own weights next to these points."""
        if not hasattr(self, "_pick"):
            self._pick = np.flatnonzero(self.arm < 0.3)
            self._near = cKDTree(self.v[self._pick])
        q = p.reshape(-1, 3)
        w = self.w[self._pick[self._near.query(q, k=k)[1]]].mean(1) if trunk else self.w[self.tree.query(q, k=k)[1]].mean(1)
        return w / w.sum(1, keepdims=True)

    def mix(self, said):
        """Weights from {bone: array}."""
        n = len(next(iter(said.values())))
        w = np.zeros((n, len(self.bones)))
        for b, x in said.items():
            w[:, self.ix[b]] += x
        return w / np.maximum(w.sum(1, keepdims=True), 1e-9)
