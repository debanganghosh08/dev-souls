"""How the five faces were measured: turns the marks read by hand off each drawn picture (face_marks.json, in its own pixels) into
the turn of the head there and the shift of the plain face (face_forms.json, which face_fit.py reads).
    python -I tools/humans/face_solve.py diya riya      about a minute each; numbers set by hand in face_forms.json are kept
A Gaussian process over the points of the plain head, mirror-true, laid by Gauss-Newton steps on what the picture shows (lids, lips,
nose, outline) and held where it shows nothing (the depth of the bones, the edge of the lids on the ball)."""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import face_fit as ff  # noqa: E402
import heroine  # noqa: E402
import numpy as np  # noqa: E402
import realistic  # noqa: E402
from scipy.optimize import least_squares  # noqa: E402
from scipy.spatial import cKDTree  # noqa: E402
from tailor import ease  # noqa: E402

START = dict(diya=(20, 6), riya=(23, 3), sophie=(25, -7), maya=(28, 4), elara=(28, 1))  # turn and nod to begin with, degrees
BIG = dict(maya=3.45, elara=3.06)  # pixels a mm, where the picture alone would make her larger than the others
TIP = dict(diya=42.0, riya=43.0, sophie=41.0, maya=42.5, elara=41.0)  # how far the tip of the nose stands out
ROUNDS = 18

M = realistic.Mesh("body_female_realistic", 1)
PART = M.islands()
H = heroine.Head(M, PART, 1)
P, L, FOLD = H.p, ff.lines(H), ff.fold(H)
near_ = (P[M.tris][:, :, 1].min(1) > -175) & (P[M.tris][:, :, 2].min(1) > -260)
EDGE = np.concatenate([M.tris[near_][:, [a, b]] for a, b in ((0, 1), (1, 2), (2, 0))])
FACE, EAR = np.zeros(len(P), bool), np.zeros(len(P), bool)
FACE[np.unique(M.tris[PART[M.face_of] == "face"])] = True
EAR[np.unique(M.tris[PART[M.face_of] == "ear"])] = True
E0 = heroine.mm(realistic.EYE)
RIM = np.nonzero((np.abs(H.lid - 1) < 0.01) & (P[:, 0] > 0))[0][::2]
n_ = M.normals()
hole = np.nonzero((np.abs(P[:, 0] - 8) < 4) & (P[:, 1] < -37) & (P[:, 1] > -46) & (P[:, 2] > 24) & (n_[:, 1] < -0.35))[0]
HOLE = P[hole].mean(0)  # of the nose
J = ff.jaw_way(H, P, ~H.upper & (P[:, 1] < -20))
TREE = cKDTree(P)
UP4 = np.c_[P, ff.lift(H, P, H.upper)]


def held(tip):
    """The bones: place, and how many mm (height, depth) it may give."""
    return [((32.0, 0, 10), 4.0, 1.5), ((0, 8.0, 19.5), 5.0, 1.5), ((22, 24, 14), 6.0, 2.0), ((0, -31, tip), 6.0, 0.8), ((0, -14, 32.3), 6.0, 1.2),
            ((0, -57, 34.6), 7.0, 2.2), ((0, -79, 30.5), 7.0, 2.5), ((0, -108, 16), 9.0, 3.0), ((52, -20, -8), 9.0, 4.0), ((40, -60, -5), 9.0, 4.0),
            ((60, -50, -30), 9.0, 4.0)]


def four(p, up):
    return np.c_[p, ff.lift(H, p, np.broadcast_to(up, len(p)))]


def across(line):
    g = np.gradient(line, axis=0)
    g /= np.linalg.norm(g, axis=1)[:, None]
    return np.stack([-g[:, 1], g[:, 0]], 1)


def length(line):
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1))]
    return s / s[-1]


class Solve:
    def __init__(self, who, marks):
        self.who, self.t = who, {k: np.array(v, float) for k, v in marks.items()}
        self.yaw, self.nod = np.radians(START[who])
        self.pose, self.jaw = np.array([self.yaw, self.nod, 0, 1, 0, 0]), 0.0
        self.at, self.push, self.q = np.zeros((0, 4)), np.zeros((0, 3)), P.copy()

    def go(self, x):
        """Where the points x (with their fourth coordinate) lie now."""
        out = x[:, :3] + self.jaw * J[TREE.query(x[:, :3])[1]]
        if len(self.at):
            out = out + (ff.waves(x, self.at) @ self.push + (ff.waves(x, self.at * [-1, 1, 1, 1]) @ self.push) * ff.S) * ff.hold(x)[:, None]
        return out

    def add(self, x, t, sn, st=None, n=None):
        """x is seen at t: to `sn` pixels (along n, and `st` across it)."""
        x, t = np.atleast_2d(x), np.atleast_2d(t)
        sn = np.broadcast_to(sn, len(t))
        for k in range(len(t)):
            w = np.eye(2) / sn[k] if n is None else np.stack([n[k] / sn[k], np.array([-n[k][1], n[k][0]]) / st])
            self.obs.append((x[k], t[k], w))

    def curve(self, line, up, t, sn, st, ends=True):
        x = four(line, up) if up is not None else np.c_[line, np.zeros(len(line))]
        s = ff.seen_at(self.pose, self.go(x))
        a, b = length(s), length(t)
        if self.turn < 3:
            i = np.abs(a[None] - b[:, None]).argmin(1)
        else:
            i = (((s[None] - t[:, None]) ** 2).sum(-1) + (120 * (a[None] - b[:, None])) ** 2 * 0.15).argmin(1)
            if ends:
                i[0], i[-1] = 0, len(s) - 1
        self.add(x[i], t, sn, st, across(t))
        if ends:
            self.add(x[[0, -1]], t[[0, -1]], sn * 1.4)

    def contour(self, t, ok, middle, sn, st, reach):
        """The edge of what is seen, on the triangles that turn away there."""
        nq = M.normals(self.q)
        r = ff.rot(*self.pose[:3])
        vis = (nq * (np.array([0, 0, ff.FAR]) @ r + ff.MID - self.q)).sum(1)
        a, b = EDGE.T
        on = ok[a] & ok[b] & (vis[a] * vis[b] <= 0) & (a < b)
        a, b = a[on], b[on]
        f = (vis[a] / (vis[a] - vis[b] + 1e-9))[:, None]
        seen = ff.seen_at(self.pose, self.q)
        x, s, n = (k[a] * (1 - f) + k[b] * f for k in (P, seen, nq))
        if len(x) < 2:
            return
        nt = across(t)
        side = np.sign((nt * (t - middle)).sum(1))
        nt = nt * np.where(side == 0, 1, side)[:, None]
        n2 = (n @ r.T)[:, :2] * [1, -1]
        n2 /= np.linalg.norm(n2, axis=1)[:, None] + 1e-9
        far = np.linalg.norm(s[None] - t[:, None], axis=-1) / max(self.pose[3], 0.5) + np.where(nt @ n2.T > 0.6, 0, 1e3)
        i = far.argmin(1)
        far = far[np.arange(len(t)), i]
        on = far < reach
        self.add(np.c_[x[i][on], np.zeros(on.sum())], t[on], np.broadcast_to(sn, len(on))[on] * np.maximum(1, far[on] / 5) ** 0.5, st, nt[on])

    def start(self):
        """A rough pose from the irises and the corners of the mouth."""
        c = heroine.balls(H, P)
        a = np.array([self.t["iris_r"][:2], self.t["iris_l"][:2], self.t["lip_up"][[0, -1]].mean(0)])
        x = np.array([c * [-1, 1, 1], c, [0, -68, 25]])
        miss = lambda v: np.r_[(ff.seen_at(np.r_[v[0], self.nod, v[1:]], x) - a).ravel(), (v[0] - self.yaw) * 200]
        v = least_squares(miss, [self.yaw, 0, 2.5, 400, 350], x_scale=[0.1, 0.1, 0.3, 30, 30]).x
        self.pose = np.r_[v[0], self.nod, v[1:]]

    def look(self):
        """Everything the picture says, for the pose and the shape of now."""
        t, self.obs = self.t, []
        px = lambda much: much * max(self.pose[3], 0.5)
        for s, nm in ((-1, "r"), (1, "l")):
            way = 1 if s > 0 else -1
            for a in ("up", "lo"):
                self.curve(L["eye_" + a] * [s, 1, 1], None, t[f"eye_{nm}_{a}"][::way], px(0.3), px(2.5))
            if "crease_" + nm in t:
                self.curve(FOLD * [s, 1, 1], None, t["crease_" + nm][::way], px(0.5), px(6), ends=False)
        for nm, up in (("lip_up", True), ("lip_lo", False), ("in_up", True), ("in_lo", False)):
            self.curve(np.r_[(L[nm] * [-1, 1, 1])[::-1], L[nm][1:]], up, t[nm], px(0.35), px(1.5) if nm[0] == "l" else px(4))
        top = L["lip_up"]
        k = np.argmin(abs(top[:, 0] - 6.2))
        self.add(np.r_[four(top[[k]] * [-1, 1, 1], True), four(top[[0]] * [0, 1, 1], True), four(top[[k]], True)], t["bow"], px(0.6))
        seen = ff.seen_at(self.pose, self.q)
        right = np.array([np.cos(self.pose[2]), -np.sin(self.pose[2])])  # the picture's right along the face
        wing = np.nonzero((abs(P[:, 1] + 36) < 9) & (P[:, 2] > 12) & (abs(P[:, 0]) > 12) & (abs(P[:, 0]) < 21) & FACE)[0]
        i = wing[(P[wing, 0] < 0) & (P[wing, 2] > 17)]
        self.add(UP4[[i[np.argmin(seen[i] @ right)]]] * [1, 1, 1, 0], t["wing_r"], px(0.5), px(3), right[None])
        i = wing[P[wing, 0] > 0]
        self.add(UP4[[i[np.argmax(seen[i] @ right)]]] * [1, 1, 1, 0], t["wing_far"], px(0.5), px(3), right[None])
        self.add(np.array([[0, -31.0, 45.6, 0]]), t["tip"], px(1.8))
        self.add(four(np.array([[0, -44.5, 32.5]]), True), t["subnasale"], px(1.0))
        if "ridge" in t:
            self.curve(L["ridge"], None, t["ridge"], px(0.9), px(9), ends=False)
        if self.turn >= 2:
            middle = ff.seen_at(self.pose, np.array([[0, -30.0, 0]]))[0]
            ok = FACE & ~EAR & (H.lid > 20) & (ff.hold(P) > 0.25) & ((P[:, 1] < -55) | (abs(P[:, 0]) > 42)) & (P[:, 1] > -140)
            sn = np.where(((t["outline"] - middle) @ right) < -25 * max(self.pose[3], 0.5), px(2.2), px(0.8))
            self.contour(t["outline"], ok, middle, sn, px(40), 40 if self.turn < 4 else 14)
            if "ridge_edge" in t:
                ok = FACE & (abs(P[:, 0]) < 16) & (P[:, 1] < 8) & (P[:, 1] > -42) & (P[:, 2] > 17)
                self.contour(t["ridge_edge"], ok, ff.seen_at(self.pose, np.array([[-15, -25.0, 10]]))[0], px(0.5), px(20), 20)
        self.add(np.c_[[HOLE * [-1, 1, 1], HOLE], [0, 0]], t["nostrils"], px(0.8))
        tip = TIP[self.who]
        for at, sy, sz in held(tip):
            more = 45.6 - tip if at[1] == -31 else 1.2 if at[1] == -14 else 0
            self.obs.append((np.r_[at, 0.0] + [0, 0, more, 0], np.array(at[1:], float), np.diag([1 / sy, 1 / sz])))
        rim = (self.q - P)[RIM]
        c = np.array([(rim[:, 0].max() + rim[:, 0].min()) / 2, rim[:, 1].mean(), 0]) if self.turn else np.zeros(3)
        self.ball = E0 + np.clip(c, [-5, -4, 0], [5, 4, 1])
        for k in RIM:  # the edge of the lids keeps its distance from the middle of the ball
            give = (0.4 if self.turn > 3 else 1.0) * (1 + 1.5 * (abs(P[k, 0] - 32.8) / 13.4) ** 4)
            self.obs.append((np.r_[P[k], 0], np.zeros(2), np.diag([1 / give, 1e-6])))

    def step(self):
        self.look()
        x, t, w = (np.array([o[k] for o in self.obs]) for k in range(3))
        n, nr, nd = len(x), len(RIM), len(held(0))
        jx, y = J[TREE.query(x[:, :3])[1]], self.go(x)
        see = lambda pose, y: ff.seen_at(pose, y)
        f0 = see(self.pose, y)
        a = np.stack([(see(self.pose, y + e * 0.05) - see(self.pose, y - e * 0.05)) / 0.1 for e in np.eye(3)], -1)
        bones, rim = slice(n - nd - nr, n - nr), slice(n - nr, n)
        f0[bones], a[bones] = y[bones, 1:], [[0, 1, 0], [0, 0, 1]]
        d = y[rim] - self.ball
        ln = np.linalg.norm(d, axis=1)
        f0[rim] = np.c_[ln - np.linalg.norm(P[RIM] - E0, axis=1), 0 * ln]
        a[rim] = 0
        a[rim, 0] = d / ln[:, None]
        h = ff.hold(x)
        k, km = ff.waves(x, x) * np.outer(h, h), ff.waves(x, x * [-1, 1, 1, 1]) * np.outer(h, h)
        kk = np.zeros((n, 3, n, 3))
        for i in range(3):
            kk[:, i, :, i] = ff.WAY[i] * (k + km * ff.S[i])
        wa = np.einsum("nij,njk->nik", w, a)
        c = np.einsum("nimb,mjb->nimj", np.einsum("nia,namb->nimb", wa, kk), wa).reshape(2 * n, 2 * n)
        jv = np.einsum("nij,nj->ni", wa, jx).ravel() * 3.5  # the jaw opens by some 3.5 degrees
        c += np.outer(jv, jv)
        c[np.diag_indices(2 * n)] += 1
        r = (np.einsum("nij,nj->ni", w, t - f0) + np.einsum("nij,nj->ni", wa, y - x[:, :3])).ravel()
        ci = np.linalg.inv(c)
        # the pose, with the shape summed out
        lead = np.ones((n, 1))
        lead[n - nd - nr:] = 0
        tiny = np.diag([1e-3, 1e-3, 1e-3, 1e-3, 0.1, 0.1])
        jp = np.stack([(np.einsum("nij,nj->ni", w, see(self.pose + e, y) - see(self.pose - e, y)) * lead).ravel() / (2 * e.max()) for e in tiny], 1)
        big = BIG.get(self.who)
        pri = np.diag([1 / 0.04 ** 2, 1 / 0.012 ** 2, 1 / 0.5 ** 2, 1 / 0.004 ** 2 if big else 0, 0, 0])
        want = pri @ (np.array([self.yaw, self.nod, 0, big or 0, 0, 0]) - self.pose * [1, 1, 1, 1 if big else 0, 0, 0])
        st = np.linalg.solve(jp.T @ ci @ jp + pri, jp.T @ ci @ r + want) if self.turn else np.zeros(6)
        st[:3] = np.clip(st[:3], -0.08, 0.08)
        v = ci @ (r - jp @ st)
        self.pose = self.pose + st
        self.at, self.push, self.jaw = x, np.einsum("nia,ni->na", wa, v.reshape(n, 2)) * ff.WAY * h[:, None], float(3.5 * jv @ v)
        self.q = self.go(UP4)
        e = np.einsum("nij,nj->ni", w, see(self.pose, self.go(x)) - t)[:n - nd - nr]
        return float(np.sqrt((e ** 2).mean()))

    def run(self):
        self.start()
        for self.turn in range(ROUNDS):
            miss = self.step()
        print(self.who, "degrees", np.degrees(self.pose[:3]).round(1), "pixels a mm", self.pose[3].round(2), "jaw", round(self.jaw, 2),
              "miss (1: as sure as the marks)", round(miss, 2), "furthest", np.linalg.norm(self.q - P, axis=1).max().round(1), "mm", flush=True)
        return dict(pose=self.pose.round(5).tolist(), jaw=round(self.jaw, 3), at=self.at.round(2).tolist(), push=self.push.round(4).tolist())


if __name__ == "__main__":
    marks = json.load(open(os.path.join(HERE, "face_marks.json"), encoding="utf8"))
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else ff.FILE
    for who in [w for w in sys.argv[1:] if w in marks]:
        form = Solve(who, marks[who]).run()
        book = json.load(open(ff.FILE, encoding="utf8"))
        book[who] = {**book.get(who, {}), **form}
        json.dump(book, open(out, "w", encoding="utf8", newline="\n"))
