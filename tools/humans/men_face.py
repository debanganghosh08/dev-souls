"""The heads of the men (tools/build_men.py): the realistic man's head set on a body of build_folk.py where its own was, his eyes
in the old eyes' place, his neck running out into the body's own. Millimetres of the face as heroine.py has them: from a point
between the eyes, x left, y up, z ahead; men.json draws every face with a few touches (heroine.field)."""
import json
import os
from types import SimpleNamespace as Bag

import geom
import heroine
import men_real
import numpy as np
from cuts import clip
from realistic import unit
from scipy import ndimage as nd
from scipy.spatial import cKDTree
from tailor import ease

BOOK = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "men.json"), encoding="utf8"))
TALL = 1.02
TH = np.linspace(-np.pi, np.pi, 97)
WAYS = ("lean", "heavy", "shut")  # two ways a face can differ, and its eyes closed
PARTS = ("face", "ear", "lids", "mouth_low", "mouth_up")
_plain = {}


def plain(level=1):
    """The sculpt as it is, and what is where on it."""
    if level not in _plain:
        m = men_real.mesh(level)
        part = m.islands()
        _plain[level] = Bag(m=m, part=part, head=heroine.Head(m, part, level))
    return _plain[level]


def touched(spec, p):
    return heroine.field({"field": [], "sculpt": spec.get("sculpt", []), "strength": spec.get("strength", 1.0)}, p)


def ring(p, axis, ys):
    """How far a neck reaches round `axis` (z by height), by height and angle."""
    z = p[:, 2] - np.interp(p[:, 1], ys, axis)
    th, r = np.arctan2(p[:, 0], z), np.hypot(p[:, 0], z)
    out = np.empty((len(ys), len(TH)))
    for i, y in enumerate(ys):
        k = np.abs(p[:, 1] - y) < 0.011
        t, q = th[k], r[k]
        w = np.exp(-(((np.angle(np.exp(1j * (TH[:, None] - t[None])))) / 0.11) ** 2 + ((p[k, 1] - y)[None] / 0.005) ** 2) / 2) + 1e-12
        out[i] = (w * q).sum(1) / w.sum(1)
    return nd.gaussian_filter(out, (1.0, 1.5), mode=("nearest", "wrap"))


class Face:
    """`b`: the body: v, tris, w, bones, eye (middle of its left eye), in its own metres."""

    def __init__(self, b, spec):
        self.b, self.spec = b, spec
        it = plain()
        self.m, self.part, self.head = it.m, it.part, it.head
        q = self.head.p + touched(spec, self.head.p)
        q = heroine.gentle(self.head, self.part, q, spec.get("ears", 0.72), 0.5)
        self.eye = heroine.balls(self.head, q)
        q = heroine.clear(self.head, q, self.eye)
        if spec.get("lids"):  # how heavy his lids hang
            q = heroine.clear(self.head, q + heroine.moods(self.head, q, self.eye)["look_down"] * spec["lids"], self.eye)
        self.q = q
        self.ways = {n: touched(BOOK["ways"][n], q) for n in BOOK["ways"]} | {"shut": heroine.moods(self.head, q, self.eye)["blink"]}
        self.origin = np.array([0.0, b["eye"][1], b["eye"][2]]) - np.array([0, self.eye[1], self.eye[2]]) * 1e-3 * TALL
        self.v = self.place(q)
        self.neck()
        self.weigh()

    def place(self, p):
        return np.asarray(p) * 1e-3 * TALL + self.origin

    def neck(self):
        """Below the jaw he becomes the body he stands on; `cut` > 0 is his, the rest the body's own."""
        v, old, ix = self.v, self.b["v"], {n: k for k, n in enumerate(self.b["bones"])}
        arm = self.b["w"][:, [k for n, k in ix.items() if n.startswith(("UpperArm", "LowerArm", "Wrist"))]].sum(1)
        ys = np.arange(self.origin[1] - 0.30, self.origin[1] - 0.05, 0.005)
        near = (arm < 0.2) & (old[:, 1] > ys[0] - 0.02) & (old[:, 1] < ys[-1] + 0.02)
        self.axis = np.array([(lambda s: (s.min() + s.max()) / 2)(old[near & (np.abs(old[:, 1] - y) < 0.012) & (np.abs(old[:, 0]) < 0.075), 2]) for y in ys])
        self.axis = nd.gaussian_filter1d(self.axis, 3)
        self.ys, self.table = ys, ring(old[near], self.axis, ys)
        y = v[:, 1] - self.origin[1]
        z = v[:, 2] - np.interp(v[:, 1], ys, self.axis)
        th, r = np.arctan2(v[:, 0], z), np.hypot(v[:, 0], z)
        behind = ease(0.035, 0.0, z)  # his jaw lies in front, the nape is all neck
        k = ease(-0.128, -0.185, y) * (1 - behind) + ease(-0.055, -0.134, y) * behind
        want = nd.map_coordinates(self.table, [np.clip((v[:, 1] - ys[0]) / 0.005, 0, len(ys) - 1), (th + np.pi) / (2 * np.pi) * (len(TH) - 1)], order=1, mode="nearest")
        skin = np.isin(np.arange(len(v)), np.unique(self.m.tris[self.part[self.m.face_of] == "face"]))
        k = np.where(skin, k, 0)
        r = r + (want - r) * k
        self.v = np.stack([np.where(k > 0, r * np.sin(th), v[:, 0]), v[:, 1], np.where(k > 0, np.interp(v[:, 1], ys, self.axis) + r * np.cos(th), v[:, 2])], 1)
        self.k = k

    def cut(self, v):
        """Metres above the line round the root of the neck where the two meet: lower before, higher behind."""
        return v[:, 1] - (self.origin[1] - 0.137) + 1.1 * np.clip(v[:, 2] - np.interp(v[:, 1], self.ys, self.axis), 0, 0.05)

    def weigh(self):
        b = self.b
        d, near = cKDTree(b["v"]).query(self.v, k=8)
        w = b["w"][near] * (1 / (d + 0.004) ** 2)[..., None]
        w = w.sum(1)
        w /= w.sum(1, keepdims=True)
        head = np.zeros(w.shape[1])
        head[b["bones"].index("Head")] = 1
        y = self.v[:, 1] - self.origin[1]
        ahead = ease(-0.03, 0.02, self.v[:, 2] - np.interp(self.v[:, 1], self.ys, self.axis))
        k = ease(-0.140, -0.112, y) * ahead + ease(-0.10, -0.055, y) * (1 - ahead)
        self.w = w * (1 - k)[:, None] + head * k[:, None]

    def skin(self, plan, laid, few):
        """His head as one surface with a place in the sheet for every corner: -> bag, and what of the body stays."""
        m = self.m
        uv, on = laid(m, self.part, plan)
        shown = self.cut(self.v) + 0.004
        n = m.normals(self.v)
        t = np.nonzero(on[m.face_of])[0]
        corner = m.corners[t].ravel()
        key = np.round(np.concatenate([m.vi[corner][:, None], uv[corner] * 16384], 1)).astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        at = corner[first]
        k = m.vi[at]
        a = {"verts": self.v[k], "normals": n[k], "uvs": uv[at], "weights": self.w[k], "p": self.head.p[k], "q": self.q[k], "of": k.astype(float), "lids": (np.repeat(self.part, m.total)[at] == "lids") * 1.0,
             "face": (np.repeat(self.part, m.total)[at] == "face") * 1.0, "ear": (np.repeat(self.part, m.total)[at] == "ear") * 1.0}
        for name in WAYS:
            go = self.ways[name]
            a[name], a[name + "_n"] = go[k] * 1e-3 * TALL, (m.normals(self.v + go * 1e-3 * TALL) - n)[k]
        a, tris = clip(a, inv.reshape(-1, 3), shown[k])
        p = a["p"]
        fine = 0.15 + ease(-75, -45, p[:, 2]) * ease(-130, -110, p[:, 1]) * ease(70, 50, p[:, 1])
        near = lambda at, wide: np.exp(-((((np.abs(p[:, :1]) - at[0]) / wide[0]) ** 2).ravel() + (((p[:, 1:] - at[1:]) / wide[1:]) ** 2).sum(1)))
        eye = near(np.array([self.eye[0], self.eye[1], self.eye[2] + 10]), np.array([19.0, 11, 22]))  # what one looks at keeps its points
        fine = fine * (1 + 160 * eye + 5 * near(np.array([0, -72.0, 14]), np.array([26.0, 11, 18])) + 3 * near(np.array([8.0, -36, 18]), np.array([14.0, 14, 16]))) * np.where(a["lids"] > 0.5, 0.25, 1)
        fine[np.abs(self.head.lid[a["of"].round().astype(int)] - 1) < 0.01] = 1e5  # the rim of a lid is never opened
        place = np.unique(np.round(a["verts"] * 1e6).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
        tris = geom.thin_out(a["verts"], a["normals"], a["uvs"], tris, few, place, fine)
        kept, inv = np.unique(tris, return_inverse=True)
        return Bag(tris=inv.reshape(-1, 3), **{n: x[kept] for n, x in a.items()})

    def eyes(self):
        """Both balls: -> verts, normals, uvs, tris, light (the shade of the lids)."""
        v, tris, uv = heroine.ball(11, 18)
        n = geom.smooth_normals(v, tris)
        rim = self.q[(np.abs(self.head.lid - 1) < 0.01) & (self.q[:, 0] > 0)] - self.eye
        d = np.linalg.norm(v[:, None] - rim[None], axis=2)
        x0, x1 = rim[np.argmin(rim[:, 0])], rim[np.argmax(rim[:, 0])]
        above = rim[None, :, 1] > np.interp(v[:, None, 0], [x0[0], x1[0]], [x0[1], x1[1]])
        top, low = np.where(above, d, 99).min(1), np.where(~above, d, 99).min(1)
        light = (1 - 0.74 * np.exp(-(top / 3.1) ** 2) - 0.28 * np.exp(-(low / 1.3) ** 2)) * (1 - 0.8 * np.exp(-(np.linalg.norm(v - x1, axis=1) / 6.0) ** 2))
        both = np.concatenate([v + self.eye, (v + self.eye) * [-1, 1, 1]])
        return Bag(verts=self.place(both), normals=np.concatenate([n, n * [-1, 1, 1]]), uvs=np.concatenate([uv, uv * [-1, 1]]), tris=np.concatenate([tris, tris[:, ::-1] + len(v)]), light=np.tile(light, 2))

    def lashes(self):
        """Short and straight, upper and lower lid: uv in the sheet of hero_skin.lash_sheet."""
        out, at = Bag(verts=[], normals=[], uvs=[], tris=[], shut=[]), 0
        for upper in (True, False):
            v, t, uv, _ = heroine.lashes(self.head, self.q, self.eye, upper)
            root = np.tile(v[:29], (5, 1))
            v = root + (v - root) * (0.62 if upper else 0.55)
            uv = np.stack([uv[:, 0], (0.5 - 0.49 * uv[:, 1]) + (0 if upper else 0.5)], 1)
            k = np.arange(5 * 29).reshape(5, 29)[::2, ::2]  # a third of the points: nobody counts his lashes
            v, uv = v[k.ravel()], uv[k.ravel()]
            on = np.nonzero((np.abs(self.head.lid - 1.06) < 0.2) & (self.q[:, 0] > 0))[0]  # every lash goes with the rim it stands on
            go = nd.gaussian_filter1d(self.ways["shut"][on[cKDTree(self.q[on]).query(v[:15], k=3)[1]]].mean(1), 1.0, axis=0)
            go = np.tile(go, (3, 1)) * 1e-3 * TALL
            k = np.arange(45).reshape(3, 15)
            q = [x.ravel() for x in (k[:-1, :-1], k[:-1, 1:], k[1:, :-1], k[1:, 1:])]
            t = np.concatenate([np.stack([q[0], q[1], q[3]], 1), np.stack([q[0], q[3], q[2]], 1)])
            for s in (1, -1):
                out.verts.append(self.place(v * [s, 1, 1]))
                out.shut.append(go * [s, 1, 1])
                out.normals.append(unit((v - self.eye) * [s, 1, 1]))
                out.uvs.append(uv)
                out.tris.append((t if s > 0 else t[:, ::-1]) + at)
                at += len(v)
        return Bag(**{k: np.concatenate(x) for k, x in vars(out).items()})
