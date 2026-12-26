"""The heads of the village women (tools/build_women.py): the realistic woman's head of the main women, at a low level, set on a
body where its own was. Six base heads (the five of face_forms.json and the plain sculpt) are mixed into the ten faces of
folk_faces.json; every body carries all ten as blend shapes, and over them what goes with a skin, age, and closed eyes.
How a head is joined to a body is men_face.py's. Millimetres as in heroine.py: from a point between the eyes, x left, y up, z ahead."""
import json
import os
from types import SimpleNamespace as Bag

import face_fit
import folk_hair
import geom
import hero_skin as hs
import heroine
import jewels
import men_face
import numpy as np
import realistic
from cuts import Piece
from realistic import unit
from scipy.optimize import least_squares
from scipy.spatial import cKDTree
from tailor import ease

BOOK = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "folk_faces.json"), encoding="utf8"))
BASES = ("plain", "diya", "riya", "sophie", "maya", "elara")
WAYS = (*BOOK["faces"], *BOOK["ways"], "shut")
HANG = 0.28  # the same of the middle face, by heroine's look_down
SMILE = 0.28  # of heroine's smile: how friendly they look at rest
OPEN = 0.30  # how far the lids of a base head hang at rest
_kept = {}


def plain():
    if "plain" not in _kept:
        m = realistic.Mesh("body_female_realistic", 1)
        part = m.islands()
        head = heroine.Head(m, part, 1)
        head.soft = head.fitted = True
        _kept["plain"] = Bag(m=m, part=part, head=head)
    return _kept["plain"]


def base(name):
    """One of the base heads, lips closed: there are no teeth behind them."""
    it = plain()
    head, form = it.head, face_fit.FORMS.get(name)
    if form:
        q, c = face_fit.face(head, {**form, "gap": 0.0}, heroine.BALL)
        rest = form.get("rest") or {}
    else:
        q, rest = head.p.copy(), {"blink": OPEN}
        c = heroine.balls(head, q)
    q = heroine.clear(head, heroine.gentle(head, it.part, q, 0.62, 0.5), c, -0.3)
    if rest:
        ways = heroine.moods(head, q, c)
        q = heroine.clear(head, q + sum(ways[n] * k for n, k in rest.items()), c, -0.3)
    return q


def touch(spec, q):
    return heroine.field({"field": [], "sculpt": spec.get("sculpt", [])}, q)


def slim(q, much=1.0):
    """The corners of the jaw draw in towards the chin, `much` of BOOK["jaw"]; ears, cheekbones and the neck stay."""
    x, y, z = q.T
    k = BOOK["jaw"] * much * ease(-42, -92, y) * ease(-150, -122, y) * ease(-112, -84, z)
    return q * np.stack([1 - k, 1 + 0 * k, 1 + 0 * k], 1)


def lobes(q):
    """The lower third of the ear lies closer to the cheek and ends a little higher. The jaw under it is so much narrower than the
    sculpt's that the lobe alone was left standing out, and between two locks of hair it read as a point of the jaw."""
    it = plain()
    of, p, x = it.part[it.m.face_of], it.head.p, np.abs(q[:, 0])
    ear, face = (np.isin(np.arange(len(q)), np.unique(it.m.tris[of == n])) for n in ("ear", "face"))
    side = face & ~ear & (p[:, 2] > -110) & (p[:, 2] < -20)
    ys = np.arange(-84.0, 1.0, 6.0)
    cheek = np.array([x[side & (np.abs(q[:, 1] - y) < 5)].max() for y in ys])
    over = np.maximum(x - np.interp(q[:, 1], ys, cheek), 0) * ear
    k = ease(-14, -44, p[:, 1])
    return q + np.stack([-np.sign(q[:, 0]) * over * 0.66 * k, 6.0 * ease(-34, -54, p[:, 1]) * ease(0, 5, over), 0 * x], 1)


def tidy(q, hang=0.0):
    """-> the face with lids that lie on the ball and hang a little, and the ball's middle."""
    head = plain().head
    c = heroine.balls(head, q)
    q = heroine.clear(head, q, c, -0.2)
    if hang:
        moods = heroine.moods(head, q, c)
        q = heroine.clear(head, q + moods["look_down"] * hang + moods["smile"] * SMILE, c, -0.2)
    return q, c


def faces():
    """The middle face, and {name: (face, middle of its left eye)} of the ten and of the ways as they lie over the middle one."""
    if "faces" not in _kept:
        heads = {n: base(n) for n in BASES}
        middle = sum(heads.values()) / len(heads)
        q0, c0 = tidy(lobes(slim(middle)), HANG)
        out = {}
        for name, spec in BOOK["faces"].items():
            q = middle + sum((heads[n] - middle) * k for n, k in spec["mix"].items())
            out[name] = tidy(lobes(slim(q + touch(spec, q), spec.get("jaw", 1.0))), spec["lids"])
        for name, spec in BOOK["ways"].items():
            out[name] = tidy(q0 + touch(spec, q0))
        _kept["faces"] = (q0, c0, out)
    return _kept["faces"]


class Head(men_face.Face):
    """`b`: the body in its own metres: v, tris, w, bones, eye (middle of its left eye). Under the hair the new skull is the old
    one, so every cut, hat and circlet of the chest fits it."""

    def __init__(self, b):
        self.b = b
        it = plain()
        self.m, self.part, self.head = it.m, it.part, it.head
        self.q, self.eye, self.all = faces()
        self.names = np.repeat(self.part, self.m.total)
        self.line = hero_hair_line(self.head.p)
        self.sit()
        men_face.TALL, men_face.WAYS = self.tall, WAYS  # what men_face reads while it cuts and lays out this head
        self.ways = {n: q - self.q for n, (q, _) in self.all.items()} | {"shut": heroine.moods(self.head, self.q, self.eye)["blink"]}
        self.v = self.place(self.q)
        self.skull()
        self.neck()
        self.weigh()

    def sit(self):
        """How large the head is and where it sits, so that its skull lies in the old one."""
        old, w = self.b["v"], self.b["w"][:, self.b["bones"].index("Head")]
        nor = geom.smooth_normals(old, self.b["tris"])[w > 0.6]
        self.old = Bag(v=old[w > 0.6], n=nor, tree=cKDTree(old[w > 0.6]))
        p = self.head.p
        skin = np.isin(np.arange(len(p)), np.unique(self.m.tris[self.part[self.m.face_of] == "face"]))
        on = skin & (p[:, 1] > -10) & ((p[:, 2] < -50) | (p[:, 1] > 50)) & ~((np.abs(p[:, 0]) > 62) & (p[:, 1] < 25) & (p[:, 2] > -120))
        at = lambda a: p[on] * 1e-3 * a[0] + [0, self.b["eye"][1] + a[1], self.b["eye"][2] + a[2]]
        fit = least_squares(lambda a: self.gap(at(a))[0], [1.0, 0, 0], x_scale=[1, 0.05, 0.05])
        self.tall = fit.x[0]
        self.origin = np.array([0.0, self.b["eye"][1] + fit.x[1], self.b["eye"][2] + fit.x[2]])
        self.off = float(np.sqrt((fit.fun ** 2).mean()) * 1e3)

    def gap(self, q):
        i = self.old.tree.query(q)[1]
        return ((q - self.old.v[i]) * self.old.n[i]).sum(1), self.old.n[i]

    def place(self, p):
        return np.asarray(p) * 1e-3 * self.tall + self.origin

    def skull(self):
        """Where hair grows her skin lies half a millimetre under the old one."""
        ear = np.zeros(len(self.v), bool)
        ear[np.unique(self.m.tris[self.part[self.m.face_of] == "ear"])] = True
        k = ease(-6, 14, self.line) * ease(-60, -30, self.head.p[:, 1]) * ~ear
        far, way = self.gap(self.v)
        push = -(np.clip(far, -0.012, 0.012) + 0.0005) * k
        near = self.m.near
        n = np.maximum(np.asarray(near.sum(1)).ravel(), 1)
        for _ in range(6):
            push = np.where(k > 0, np.asarray(near @ push) / n, 0)
        self.v = self.v + way * push[:, None]

    def neck(self):
        """As his, and round the collarbones, where the ring he is measured by is too plain, it lies on the body itself."""
        super().neck()
        y = self.v[:, 1] - self.origin[1]  # and under the jaw it is a little narrower than the body's, so that the jaw stands before it
        thin = 0.115 * ease(-0.100, -0.128, y) * ease(-0.205, -0.158, y) * self.k
        self.v = self.v * np.stack([1 - thin, 1 + 0 * y, 1 + 0 * y], 1)
        self.under = Bag(v=self.b["v"], n=geom.smooth_normals(self.b["v"], self.b["tris"]), tree=cKDTree(self.b["v"]))
        k = ease(0.035, 0.012, self.cut(self.v)) * (self.k > 0)
        for _ in range(4):
            off, n = self.over(self.v)
            self.v = self.v - n * (np.clip(off - 0.0004, -0.012, 0.012) * k)[:, None]

    def over(self, v):
        """How far a point stands off the body below, and the body's own way out there."""
        far, i = self.under.tree.query(v, k=6)
        w = 1 / (far + 5e-4) ** 2
        w /= w.sum(1, keepdims=True)
        return (((v[:, None] - self.under.v[i]) * self.under.n[i]).sum(2) * w).sum(1), unit((self.under.n[i] * w[..., None]).sum(1))

    def skin(self, plan, laid, few):
        """His, but where it lies on the body it is lit as the body is: no edge shows."""
        s = super().skin(plan, laid, few)
        k = ease(0.035, 0.010, self.cut(s.verts))[:, None] * (s.face > 0.5)[:, None]
        s.normals = unit(s.normals * (1 - k) + self.over(s.verts)[1] * k)
        return s

    def lobe(self):
        """Where an earring hangs on her left ear."""
        ear = self.v[np.unique(self.m.tris[self.part[self.m.face_of] == "ear"])]
        ear = ear[ear[:, 0] > 0]
        return ear[np.argsort(ear[:, 1])[:12]].mean(0) + [0.001, 0.0042, 0]

    def moved(self, v):
        """What stands on her face goes with it: -> the ways of points in her own metres."""
        far, k = cKDTree(self.v).query(v, k=3)
        w = 1 / (far + 1e-4)
        w /= w.sum(1, keepdims=True)
        return [((self.ways[n][k] * 1e-3 * self.tall) * w[..., None]).sum(1) for n in WAYS]

    def eye_ways(self, v):
        """The balls go with their lids; behind closed ones they shrink a little, so that they never stand through."""
        s = np.sign(v[:, :1]) * [1, 0, 0] + [0, 1, 1]
        out = [np.broadcast_to((self.all[n][1] - self.eye) * 1e-3 * self.tall, v.shape) * s for n in WAYS[:-1]]
        return out + [(self.place(self.eye * [1, 1, 1]) * s + 0 * v - v) * 0.10]

    def lashes(self):
        """Upper and lower lid; for every way of the face they are led along the lid it has."""
        q0, c0 = self.q, self.eye
        v, uv, tris, nor = self.lash(q0, c0)
        ways = [self.place(self.lash(*self.all[n])[0]) - self.place(v) for n in WAYS[:-1]]
        on = np.nonzero((np.abs(self.head.lid - 1.06) < 0.2) & (q0[:, 0] > 0))[0]  # every lash goes with the rim it stands on
        side = np.sign(v[:, :1]) * [1, 0, 0] + [0, 1, 1]
        roots = v.reshape(-1, 3, 15, 3)[:, :1].repeat(3, 1).reshape(-1, 3) * side
        go = self.ways["shut"][on[cKDTree(q0[on]).query(roots, k=3)[1]]].mean(1)
        fall = np.tile(np.repeat([0, 0.5, 1.0], 15), len(v) // 45)[:, None] * np.clip(-go[:, 1:2] / 8, 0, 1) * [0, -3.0, 0.8]
        return Bag(verts=self.place(v), normals=nor, uvs=uv, tris=tris, ways=ways + [(go + fall) * side * 1e-3 * self.tall])

    def lash(self, q, c):
        out, at = Bag(v=[], uv=[], t=[], n=[]), 0
        for upper in (True, False):
            v, _, uv, _ = heroine.lashes(self.head, q, c, upper)
            root = np.tile(v[:29], (5, 1))
            v = root + (v - root) * (0.74 if upper else 0.55)
            uv = np.stack([uv[:, 0], (0.5 - 0.49 * uv[:, 1]) + (0 if upper else 0.5)], 1)
            k = np.arange(5 * 29).reshape(5, 29)[::2, ::2].ravel()
            v, uv = v[k], uv[k]
            k = np.arange(45).reshape(3, 15)
            a, b, d, e = (x.ravel() for x in (k[:-1, :-1], k[:-1, 1:], k[1:, :-1], k[1:, 1:]))
            t = np.concatenate([np.stack([a, b, e], 1), np.stack([a, e, d], 1)])
            for s in (1, -1):
                out.v.append(v * [s, 1, 1])
                out.n.append(unit((v - c) * [s, 1, 1]))
                out.uv.append(uv)
                out.t.append((t if s > 0 else t[:, ::-1]) + at)
                at += len(v)
        return tuple(np.concatenate(x) for x in (out.v, out.uv, out.t, out.n))


class Slender:
    """The neck of the finished figure is narrower than the body's and a little shorter. It is one smooth bend of the space round it,
    so skin, collar, necklace and hair go together and nothing that lay over something else comes to lie under it."""
    DROP, WIDE, DEEP = 0.010, 0.17, 0.11  # metres the head comes down; how much narrower and less deep the neck is

    def __init__(self, head):
        self.y0, self.ys, self.axis = head.origin[1], head.ys, head.axis

    def __call__(self, v):
        x, y, mid = v[:, 0], v[:, 1] - self.y0, np.interp(v[:, 1], self.ys, self.axis)
        z = v[:, 2] - mid
        ahead = ease(-0.005, 0.035, z)  # the jaw stays; behind it the neck begins right under the ear
        k = (ease(-0.110, -0.138, y) * ahead + ease(-0.066, -0.108, y) * (1 - ahead)) * ease(-0.222, -0.160, y) * ease(0.135, 0.058, np.hypot(x, z))
        return np.stack([x * (1 - self.WIDE * k), v[:, 1] - self.DROP * ease(-0.245, -0.105, y), mid + z * (1 - self.DEEP * k)], 1)

    def turned(self, v, n, e=1e-4):
        j = np.stack([(self(v + d) - self(v - d)) / (2 * e) for d in np.eye(3) * e], 2)
        return unit(np.einsum("nji,nj->ni", np.linalg.inv(j), n))


def hero_hair_line(p):
    from hero_hair import folk_line
    return folk_line(p)


def surface(frame, bones, kind, v, n, uv, tris, w=None, uv2=None, light=None, ways=None, lids=None):
    """A Piece for build_women.write, which finds what is already in her own metres in `own`."""
    p = Piece(frame.bend(v), tris, uv, w, None, None)
    if w is None:
        p.weights = np.zeros((len(v), len(bones)))
        p.weights[:, bones.index("Head")] = 1
    p.normals = n
    p.own = Bag(v=v, n=n, uv2=np.full((len(v), 2), -1.0) if uv2 is None else uv2, light=light, ways=ways or [], lids=lids)
    return p, kind


def head_of(form, frame, body, bones):
    old = body.fits["Eyes"]
    eye = frame.back(old, old * 0)[0]
    return Head({"v": frame.back(form.v, form.v * 0)[0], "w": form.w[:len(form.v)], "tris": form.tris, "bones": bones, "eye": eye[eye[:, 0] > 0].mean(0)})


def wear(got, form, body, bones, frame, full, few=4600):
    """Puts the new head into a finished chest: skin, eyes and lashes, and what hangs on ear and brow. `full`: all of the old skin."""
    head = head_of(form, frame, body, bones)
    s = head.skin(hs.plan_of(head.m, head.part), hs.laid, few)
    uv2, tris, all_ = brow_places(s)
    ways = [(getattr(s, w)[all_], getattr(s, w + "_n")[all_]) for w in WAYS]
    skin = [surface(frame, bones, "Folk_head", s.verts[all_], s.normals[all_], s.uvs[all_], tris, s.weights[all_], uv2, None, ways, s.lids[all_] > 0.5)]
    # what the new head leaves of the old skin; it is the first surface, for modern_wear.gd takes the skin of a limb from there
    v, nor = frame.back(full.verts, full.normals)
    keep = (head.cut(v)[full.tris] < 0.015).all(1) & (v[full.tris][:, :, 1] < head.origin[1] - 0.09).all(1)
    hand = np.clip(1.6 - 6 * np.abs(np.abs(v[:, 0]) - np.abs(v[:, 0]).max() + 0.08), 0.35, 1)
    hand = np.where(np.abs(head.cut(v)) < 0.03, 12.0, hand)  # and round the neck, where the two lie over each other
    t = geom.thin_out(v, nor, full.uvs, full.tris[keep], 2050, np.unique(np.round(v * 1e6).astype(np.int64), axis=0, return_inverse=True)[1].ravel(), hand)
    k, inv = np.unique(t, return_inverse=True)
    still = [(v[k] * 0, v[k] * 0)] * len(WAYS)
    skin.insert(0, surface(frame, bones, "Skin", v[k], nor[k], np.stack([full.uvs[k, 0], 1 - full.uvs[k, 1]], 1), inv.reshape(-1, 3), full.weights[k], ways=still))
    low = frame.back(np.array(jewels.lobes(form)[:1]), np.zeros((1, 3)))[0][0]
    for name in ("Hoops", "Drops", "Jhumkas"):
        for p, _ in got[name]:
            p.verts = p.verts + (frame.bend(head.lobe()[None]) - frame.bend(low[None])) * (np.sign(p.verts[:, :1]) * [1, 0, 0] + [0, 1, 1])
    got["Skin"] = skin
    collared(got, head, frame)
    wimpled(got, head, frame)
    comb_all(got, head, bones, frame)
    e, l = head.eyes(), head.lashes()
    got["Eyes"] = [surface(frame, bones, "Eyes", e.verts, e.normals, e.uvs, e.tris, uv2=np.zeros((len(e.verts), 2)), light=e.light, ways=[(d, d * 0) for d in head.eye_ways(e.verts)])]
    got["Lashes"] = [surface(frame, bones, "Lashes", l.verts, l.normals, l.uvs, l.tris, uv2=np.ones((len(l.verts), 2)), light=np.ones(len(l.verts)), ways=[(d, d * 0) for d in l.ways])]
    dot, sheet = got["Bindi"][0]
    b = frame.back(dot.verts, dot.normals)[0]
    mid = head.v[np.argsort(np.linalg.norm((head.q - [0, 15.5, 0])[:, :2], axis=1) + 99 * (head.q[:, 2] < 0))[:4]].mean(0)
    b = b - [0, b[:, 1].mean(), b[:, 2].min()] + [0, mid[1], mid[2] - 0.0004]
    got["Bindi"] = [surface(frame, bones, sheet, b, dot.normals, np.stack([dot.uvs[:, 0], 1 - dot.uvs[:, 1]], 1), dot.tris, uv2=np.ones((len(b), 2)), ways=[(d, d * 0) for d in head.moved(b)])]
    return head


def collared(got, head, frame, gap=0.0065):
    """A high collar stands so many metres off the neck of the new head, all round: measured in a grid of turns and heights."""
    from scipy import ndimage as nd
    low = lambda v: v[:, 1] - head.origin[1]
    neck = head.v[(low(head.v) < -0.118) & (low(head.v) > -0.215)]
    mid = np.array([0, 0, (neck[:, 2].min() + np.percentile(neck[low(neck) > -0.16][:, 2], 98)) / 2])
    turn = lambda v: np.arctan2(v[:, 0], v[:, 2] - mid[2])
    far = lambda v: np.hypot(v[:, 0], v[:, 2] - mid[2])
    a, y = np.radians(np.arange(-180, 180, 10.0)), np.arange(-0.200, -0.118, 0.008)
    off = np.abs((turn(neck)[None] - a[:, None] + np.pi) % (2 * np.pi) - np.pi) / np.radians(9)
    grid = np.empty((len(a), len(y)))
    for k, h in enumerate(y):
        w = np.exp(-off ** 2 - ((low(neck)[None] - h) / 0.007) ** 2) + 1e-12
        grid[:, k] = (w * far(neck)[None]).sum(1) / w.sum(1)
    grid = np.minimum(grid, grid[:, [-3]] * 1.03 + 9.0 * (y < y[-3]))  # under the chin it follows the neck, not the chin
    grid = nd.gaussian_filter(grid, [1.0, 0.8], mode=["wrap", "nearest"])
    for p, _ in got["Top_high"]:
        v = frame.back(p.verts, p.normals)[0]
        r = nd.map_coordinates(grid, [((np.degrees(turn(v)) + 180) / 10) % len(a), np.clip((low(v) - y[0]) / 0.008, 0, len(y) - 1)], order=1, mode="grid-wrap") + gap
        k = ease(-0.195, -0.165, low(v)) * (r / np.maximum(far(v), 1e-4) - 1)
        to = v + (v - mid) * [1, 0, 1] * k[:, None]
        rim = (p.dist < 0.0012) & (low(v) > -0.170)  # and its edge is one even line
        if rim.any():
            w = np.exp(-(((turn(v)[:, None] - turn(v[rim])[None] + np.pi) % (2 * np.pi) - np.pi) / 0.40) ** 2)
            line = (w * v[rim, 1]).sum(1) / w.sum(1)
            to[:, 1] = np.where(rim, line, np.minimum(v[:, 1], line - 0.0015))
        p.verts = p.verts + (frame.bend(to) - frame.bend(v))


def wimpled(got, head, frame, off=0.0025, wide=0.050):
    """The edge of a kerchief round the face is one even oval and lies on her: brow, cheek and under the chin. It was cut for the
    wider face of the old heads, so that beside the narrower jaw one looked into the dark behind it."""
    for p, _ in got.get("Scarf", []):
        v = frame.back(p.verts, p.normals)[0]
        to = v + drawn_in(v, p.tris, p.place, head.v, head.m.normals(head.v), head.origin[1], off, wide)
        p.verts = p.verts + (frame.bend(to) - frame.bend(v))
        p.smooth()


def drawn_in(v, tris, place, skin, out, eye, off, wide):
    """How far every point of the kerchief `v` goes; `skin`, `out`: the head and its ways out; `eye`: the height of her eyes."""
    a = place[tris]
    e = np.sort(np.concatenate([a[:, [0, 1]], a[:, [1, 2]], a[:, [2, 0]]]), 1)
    e, many = np.unique(e, axis=0, return_counts=True)
    at = np.zeros((place.max() + 1, 3))
    at[place] = v
    rim = np.unique(e[many == 1])
    rim = rim[(at[rim, 1] > eye - 0.155) & (at[rim, 2] > np.median(at[:, 2])) & (np.abs(at[rim, 0]) < 0.085)]
    x, y = at[rim, 0], at[rim, 1]
    mid = (y.max() + y.min()) / 2
    turn, high = np.arctan2(x, y - mid), np.linspace(-0.13, 0.08, 43) + eye
    front = out[:, 2] > 0.10
    side = np.array([np.abs(skin[front & (np.abs(skin[:, 1] - h) < 0.006), 0]).max() for h in high])  # how wide she is there, seen from the front
    round_ = np.linspace(-np.pi, np.pi, 181)
    top, low = eye + 0.057, eye - 0.120
    line = np.stack([0.058 * np.sin(round_), (top + low) / 2 + (top - low) / 2 * np.cos(round_)], 1)
    line[:, 0] = np.clip(line[:, 0], -1, 1) * np.minimum(1, (np.interp(line[:, 1], high, side) - 0.004) / 0.058)
    for _ in range(12):
        line[1:-1] = (line[:-2] + 2 * line[1:-1] + line[2:]) / 4
        line[0] = line[-1] = (line[1] + line[-2]) / 2
    goal = np.stack([np.interp(turn, round_, line[:, 0]), np.interp(turn, round_, line[:, 1])], 1)
    seen = np.nonzero(front & (skin[:, 1] > eye - 0.14) & (skin[:, 1] < eye + 0.09))[0]
    far, i = cKDTree(skin[seen][:, :2]).query(goal, k=6)
    w = 1 / (far + 1e-3) ** 2
    w /= w.sum(1, keepdims=True)
    on = ((skin[seen][i] + out[seen][i] * off) * w[..., None]).sum(1)
    order = np.argsort(turn)  # and no step in depth either
    deep = on[order, 2]
    for _ in range(4):
        deep = (np.roll(deep, 1) + 2 * deep + np.roll(deep, -1)) / 4
    on[order, 2] = np.maximum(deep, on[order, 2])
    on[:, :2] = goal
    far, i = cKDTree(at[rim]).query(at, k=min(6, len(rim)))  # the cloth beside it comes along
    w = 1 / (far + 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    go = ((on - at[rim])[i] * w[..., None]).sum(1) * ease(wide, 0.0, far[:, 0])[:, None]
    now = at + go
    i = cKDTree(skin).query(now)[1]  # and nowhere into her
    into = off - ((now - skin[i]) * out[i]).sum(1)
    return (go + out[i] * np.clip(into, 0, 0.012)[:, None])[place]


def comb_all(got, head, bones, frame):
    """All ways of wearing her hair, in place of the old ones."""
    comb = folk_hair.Wearer(head)
    for name in folk_hair.NAMES:
        h = folk_hair.grow(name, comb, bones)
        q = surface(frame, bones, "Folk_hair", h.verts, h.normals, h.uvs, h.tris, h.weights, h.uv2, h.light)
        q[0].own.tangents, q[0].own.bent = h.tangents, h.bent
        got[name] = [q]
        got.pop(name + "_low", None)  # a hat cuts it in the shader


def brow_places(s):
    """Where every point lies in the sheet of brows (-1: nowhere, -2: inside the lids). Where the sheet ends the corners are
    doubled: a triangle from inside to outside would show all of it as a line."""
    x0, x1, y0, y1 = hs.BOX
    uv2 = np.stack([(np.abs(s.p[:, 0]) - x0) / (x1 - x0), (y1 - s.p[:, 1]) / (y1 - y0)], 1)
    uv2[(s.face < 0.5) | (s.p[:, 2] < -45)] = -1
    uv2[s.lids > 0.5] = -2
    out = uv2[:, 0] == -1
    mixed = out[s.tris].any(1) & ~out[s.tris].all(1)
    twice = np.unique(s.tris[mixed][~out[s.tris[mixed]]])
    all_ = np.r_[np.arange(len(out)), twice]
    other = np.arange(len(out))
    other[twice] = len(out) + np.arange(len(twice))
    tris = np.where(mixed[:, None], other[s.tris], s.tris)
    return np.concatenate([uv2, np.full((len(twice), 2), -1.0)]), tris, all_


def folds_sheet(size=(2048, 1024)):
    """The lines of age where they lie in the sheets of the head (hero_skin.py); folk_skin.gdshader makes light and shade of them."""
    from men_skin import folds
    from PIL import Image
    it = plain()
    uv, on = hs.laid(it.m, it.part, hs.plan_of(it.m, it.part))
    pick = np.nonzero(on[it.m.face_of] & (it.part[it.m.face_of] == "face"))[0]
    of, b = hs.raster(uv[it.m.corners[pick]].reshape(-1, 2) * size, np.arange(len(pick) * 3).reshape(-1, 3), size)
    there = of >= 0
    p, b = it.head.p[it.m.tris[pick[of[there]]]], b[there]
    p = p[:, 0] * (1 - b.sum(1))[:, None] + p[:, 1] * b[:, :1] + p[:, 2] * b[:, 1:]
    out = np.zeros((size[0] * size[1], 1), "f4")
    out[there, 0] = np.clip(folds(p) * 1.6, 0, 1)
    return Image.fromarray((hs.spread(out, there, size)[..., 0] * 255 + 0.5).astype("u1"), "L")
