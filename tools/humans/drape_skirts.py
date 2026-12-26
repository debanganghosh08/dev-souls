"""Loose cloth of the draped wardrobe (W28): tiers of ruffles and wrap skirts. Each is a flounce, wider at its hem than
where it is sewn on, hung by Blender's cloth simulation over her padded shape as she stands. For the seat and either
stride the hung folds are carried on a smooth coat posed by itself (Carried); the game mixes them in (neat_legs.gd)."""
import numpy as np
from scipy import ndimage
from scipy.interpolate import griddata
from scipy.special import j0
from scipy.spatial.transform import Rotation, Slerp

import drape_check as dc
import drape_run
from drape_body import ease
from drape_net import Patch, turned, unit

ALSO = {"Walk_Slow 20": ("Walk_Slow 19", "Walk_Slow 21", "Walk_Slow 22", "Walk_Slow 1"), "Walk_Slow 8": ("Walk_Slow 7", "Walk_Slow 9", "Walk_Slow 10", "Walk_Slow 13"), "Walk_Slow 16.5": ("Walk_Slow 15.5", "Walk_Slow 16", "Walk_Slow 17"), "Walk_Slow 4.5": ("Walk_Slow 3.5", "Walk_Slow 4", "Walk_Slow 5"),
        "Run_Jog 9": ("Run_Jog 8", "Run_Jog 10", "Run_Sprint 9"), "Run_Jog 3": ("Run_Jog 2", "Run_Jog 4", "Run_Sprint 4"),
        "Run_Sprint 8": ("Run_Sprint 2", "Run_Jog 7"), "Run_Sprint 9": ("Run_Jog 8",), "Run_Sprint 4": ("Run_Jog 2",)}  # a stride's bell goes round these too; a step is hung where the thigh is furthest ahead, or past that the hem would fly up with it
POSES = {"Sit": "Sit_Talk 2", "StepL": "Walk_Slow 20", "StepR": "Walk_Slow 8", "HalfL": "Walk_Slow 16.5", "HalfR": "Walk_Slow 4.5", "RunL": "Run_Jog 9", "RunR": "Run_Jog 3",
         "Both": "Run_Sprint 8", "HighL": "Run_Sprint 9", "HighR": "Run_Sprint 4"}
SEATED = 0.60  # of the thigh, from the hip joint, that a mini's hem reaches when she sits (its tiers' own hem lies a little higher)
HEM = 0.165  # metres under the crotch: the hem of a mini, mid-thigh
SWAY = 0.055  # radians a fold may lean to either side
BAND = 0.090  # metres under the top of the coat (4 cm under the waist) that the foot of a skirt's band lies
GAP = 0.0035  # metres a tier is kept before the one under it, in every shape: the hem's own thickness and what a net cuts off
CLOSE_IN = 0.0012  # metres in 6 mm of height that a skirt comes in again under the hip, following the thighs


def quads(rows, cols, at=0):
    i = at + np.arange(rows * cols).reshape(rows, cols)
    return np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)


def steps(D, how, n):
    """The bones from the rest shape to a pose in n steps, each joint on a straight way."""
    out = []
    for f in np.linspace(0, 1, n):
        m = np.zeros((len(D.bones), 3, 4))
        for b, name in enumerate(D.bones):
            r = Slerp([0, 1], Rotation.from_matrix([np.eye(3), how[b][:, :3]]))(f).as_matrix()
            j = D.joints.get(name, np.zeros(3))
            m[b, :, :3] = r
            m[b, :, 3] = j + (how[b][:, :3] @ j + how[b][:, 3] - j) * f - r @ j
        out.append(m)
    return out


def reach_round(D, dots, evenly=(1.5, 2.0)):
    """How far a skirt stands out at every height and angle over a cloud of points of her: the tight line round all."""
    ways, ys = np.linspace(-np.pi, np.pi, 181), np.arange(D.waist, D.crotch - 0.24, -0.006)
    r = np.zeros((len(ys), 181))
    u = np.stack([np.sin(ways), np.cos(ways)], 1)
    open_ = u @ u.T
    for i, h in enumerate(ys):
        d = dots[np.abs(dots[:, 1] - h) < 0.006][:, [0, 2]] - [0, D.middle(h)]
        far = (d @ u.T).max(0) if len(d) else r[i - 1]  # the tight line is where the planes that touch her meet
        r[i] = np.where(open_ > 0.05, far[None] / np.maximum(open_, 0.05), 9).min(1)
    for i in range(1, len(ys)):
        if ys[i] < D.hip + 0.03:
            r[i] = np.maximum(r[i], r[i - 1] - CLOSE_IN)
    r[:, :-1] = ndimage.gaussian_filter(r[:, :-1], evenly, mode=("nearest", "wrap"))
    r[:, -1] = r[:, 0]
    return ys, r


def read_round(table, th, y):
    ys, r = table
    return ndimage.map_coordinates(r, np.stack(np.broadcast_arrays((ys[0] - y) / 0.006, (th + np.pi) / (2 * np.pi) * 180)), order=1, mode="nearest")


def coat(D, th, y, level):
    """The shape a skirt falls over: at every height the tight line round trunk and both legs together (it spans the gap
    between the legs and the hollow of the back), and below the hip it never comes in again. Points at angle and height."""
    if not hasattr(D, "_coat"):
        D._coat = reach_round(D, D.dots[D.dot_arm < 0.25])
    th, y = np.broadcast_arrays(np.asarray(th, float), np.asarray(y, float))
    far = read_round(D._coat, th, y) + level
    return np.stack([far * np.sin(th), y, D.middle(y) + far * np.cos(th)], -1)


class Carried:
    """A hung skirt taken into a pose. Its folds are kept as they hang, measured from the smooth coat under them, and the
    coat alone is posed: striding it is one bell closed round both legs, every line down it keeping its length, so the hem
    never opens; seated it is laid over both thighs together."""

    def __init__(self, D, all_poses, shapes):
        self.D, self.poses, self.shapes = D, all_poses, shapes
        self.th, self.y = np.linspace(-np.pi, np.pi, 145), np.linspace(D.waist - 0.04, D.crotch - 0.235, 66)
        self.rest = coat(D, self.th[None], self.y[:, None], 0.0)
        self.posed = {n: self.seated(p) if n == "Sit" else self.striding(p) for n, p in shapes.items()}
        self.tops = {}  # {shape: how far the cloth hung last stands off the coat}, for what lies over it

    def striding(self, p):
        from drape_ease import Posed
        D = self.D
        dots = []
        for n in (p, *ALSO.get(p, ())):
            hip = self.poses[n][D.ix["Hips"]]
            dots.append((Posed(D, self.poses[n], n).body()[0] - hip[:, 3]) @ hip[:, :3])  # as the hips see it
        dots, hip = np.concatenate(dots), self.poses[p][D.ix["Hips"]]
        table = reach_round(D, dots, (3.0, 5.0))
        run = np.linalg.norm(np.diff(self.rest, axis=0), axis=2)
        out = self.rest.copy()
        y = np.full(145, self.y[0])
        out[0] = self.rest[0]
        for i in range(len(run)):  # down every line by its own length
            down = run[i].copy()
            for _ in range(6):
                q = y - down
                far = np.maximum(read_round(table, self.th, q), 0)
                new = np.stack([far * np.sin(self.th), q, D.middle(q) + far * np.cos(self.th)], -1)
                down = down * np.clip(run[i] / np.maximum(np.linalg.norm(new - out[i], axis=1), 1e-9), 0.3, 1.2)
            y = y - ndimage.gaussian_filter1d(down[:-1], 2, mode="wrap")[np.r_[0:144, 0]]
            far = read_round(table, self.th, y)
            out[i + 1] = np.stack([far * np.sin(self.th), y, D.middle(y) + far * np.cos(self.th)], -1)
        rise = out[..., 1] - self.rest[..., 1]  # it lifts in one soft curve all round, a little less than the thigh would have it
        wide, much = (6, 1.2) if p.startswith("Run") else (9, 0.9)
        soft = ndimage.gaussian_filter(rise[:, :-1], (2, wide), mode=("nearest", "wrap"))[:, np.r_[0:144, 0]] * much
        y = self.rest[..., 1] + soft
        far = read_round(table, self.th[None], y) + (0.0190 * ease(D.hip + 0.08, D.hip - 0.03, y) if p.startswith("Run") else 0.0105 * ease(D.hip, D.crotch, y))  # room for the moments between two shapes
        out = np.stack([far * np.sin(self.th), y, D.middle(y) + far * np.cos(self.th)], -1)
        out = self.shared(out, 0.75)
        top = ease(self.y[0] - 0.01, self.y[0] - 0.06, self.y)[:, None, None]  # at the yoke nothing changes
        return (self.rest + (out - self.rest) * top) @ hip[:, :3].T + hip[:, 3]

    def shared(self, x, much):
        """Where a thigh pushes the cloth out it draws some in from beside it: the lines down it part evenly round her, or two
        folds would have to do for a hand's breadth there. From the middle behind, where nothing moves."""
        part = lambda a: (lambda d: np.concatenate([0 * d[:, :1], np.cumsum(d, 1)], 1) / d.sum(1, keepdims=True))(np.linalg.norm(np.diff(a, axis=1), axis=2))
        was, now, i = part(self.rest), part(x), np.arange(145.0)
        go = np.stack([np.interp(a, b, i) for a, b in zip(was, now)]) - i
        go = go - (go[:, 72:73] * np.interp(i, [0, 72, 144], [0, 1, 0]))[:] * 0.5  # and the middle in front half stays
        go = ndimage.gaussian_filter(go[:, :-1] * much, (3, 5), mode=("nearest", "wrap"))[:, np.r_[0:144, 0]]
        go = go - go[:, :1] * np.exp(-(np.minimum(i, 144 - i) / 24) ** 2)  # (a shorter way to nought folded it over there)
        r = np.repeat(np.arange(len(x))[:, None], 145, 1)
        return np.stack([ndimage.map_coordinates(x[..., k], [r, i + go], order=1, mode="nearest") for k in range(3)], -1)

    def seated(self, p):
        """Seated the cloth is a tube bent once round her lap. Every height of it lies in a plane; the planes fan out about
        one line over her thighs, from the yoke's to the hem's, which stands across both thighs at SEATED of their length:
        so the hem is level all round, short of way over the lap and long under her. What she sits on is pressed flat."""
        from drape_ease import Posed
        D, m = self.D, self.poses[p]
        sat = Posed(D, m, p)
        lies, near = sat.closed(0.10, 14), sat.closed(0.03, 6)
        w = skirt_w(D, self.rest).reshape(-1, len(D.bones))
        r, c = self.rest.shape[:2]
        x = dc.pose(self.rest.reshape(-1, 3), w, m)
        first = int(np.argmax(self.y < self.y[0] - BAND))  # over it the yoke: it stays upright on her belly, and the cloth goes forward from its foot
        x = np.concatenate([near.onto(x[:first * c], 0.002, 3), lies.onto(x[first * c:], 0.002, 3)]).reshape(r, c, 3)
        at = lambda j, k: m[D.ix[f"UpperLeg.{k}"]][:, :3] @ D.joints[f"{j}.{k}"] + m[D.ix[f"UpperLeg.{k}"]][:, 3]
        hip, knee = (np.mean([at(j, k) for k in "LR"], 0) for j in ("UpperLeg", "LowerLeg"))
        side = unit(at("UpperLeg", "L") - at("UpperLeg", "R"))
        ring_ = x[first, :-1]
        c0, c1 = ring_.mean(0), hip + (knee - hip) * SEATED
        n0 = -np.linalg.svd(ring_ - c0)[2][2]
        n0 *= -np.sign(n0[1])  # down, the way the cloth goes on
        n1 = unit(knee - hip)
        wide = np.arccos(np.clip(n0 @ n1, -1, 1))
        done = np.clip((self.y[first] - self.y[first:]) / (self.y[first] - (D.crotch - HEM)), 0, 1.25)
        far = np.arange(0, 0.34, 0.002)
        out = [x[first]]
        for s_ in done[1:]:
            a, b = np.sin((1 - s_) * wide) / np.sin(wide), np.sin(s_ * wide) / np.sin(wide)
            n, d = a * n0 + b * n1, a * (n0 @ c0) + b * (n1 @ c1)
            size = np.linalg.norm(n)
            n, d = n / size, d / size
            t = min(s_, 1.0)
            mid = c0 * (1 - t) ** 2 + 2 * t * (1 - t) * (hip - [0, 0.01, 0]) + c1 * t ** 2 + n1 * 0.24 * max(s_ - 1, 0)
            mid = mid + n * (d - n @ mid)
            across = unit(side - n * (n @ side))
            ahead = np.cross(across, n)
            ahead *= np.sign(ahead @ (n1 * (1 - t) + np.array([0, 1.0, 0]) * (t + 0.05)))  # to the belly, later up to her lap
            go = np.sin(self.th)[:, None] * across + np.cos(self.th)[:, None] * ahead
            v = lies.at((mid + go[:, None] * far[None, :, None]).reshape(-1, 3)).reshape(c, -1)
            last = v.shape[1] - 1 - np.argmax((v < 0.002)[:, ::-1], axis=1)  # the outermost of her in this plane
            out.append(mid + go * far[last][:, None])
        x[first + 1:] = np.array(out)[1:]
        soft = ndimage.gaussian_filter(x[:, :-1], (1.5, 2.0, 0), mode=("nearest", "wrap", "nearest"))[:, np.r_[0:c - 1, 0]]
        k = ease(first, first + 4, np.arange(r))[:, None, None]
        x = x + (soft - x) * k
        x[first + 2:] = lies.onto(x[first + 2:].reshape(-1, 3), 0.002, 2).reshape(-1, c, 3)
        body = dc.pose(D.v, D.w, m)[(D.arm < 0.25) & (D.v[:, 1] > D.crotch - 0.15) & (D.v[:, 1] < D.waist)]
        self.seat = float(np.quantile(body[:, 1], 0.002)) - 0.002
        return self.pressed(x)

    def pressed(self, x):
        """The underside of what she sits on lies flat on the seat."""
        t = x[..., 1] - self.seat
        out = x.copy()
        out[..., 1] = self.seat + np.maximum(t - 0.014 * ease(0.045, 0.0, t), 0.05 * np.minimum(t, 0))
        return out

    def frames(self, base):
        a = np.concatenate([base[:, -2:-1], base, base[:, 1:2]], 1)
        a, b = unit(a[:, 2:] - a[:, :-2]), np.gradient(base, axis=0)
        n = unit(np.cross(b, a))
        return np.stack([a, np.cross(a, n), n], -1)

    def record(self, name, at, off):
        """Keeps how far cloth stands off the coat, over the coat's own net: nothing where there is none, and running out softly over its top."""
        r, c = np.meshgrid(np.arange(len(self.y)), np.linspace(0, 144, 433), indexing="ij")
        a = np.concatenate([np.stack([at[0], at[1] + k], 1) for k in (-144, 0, 144)])
        keep = (a[:, 1] > -9) & (a[:, 1] < 153)
        a, o = a[keep], np.tile(off, 3)[keep]
        f = griddata(a, o, (r, c), method="linear")
        first = np.argmax(np.isfinite(f), axis=0)
        j = np.arange(433)
        f = np.where(np.isfinite(f), f, np.where(r < first, f[first, j] - 0.0035 * (first - r), -1.0))
        self.tops[name] = ndimage.maximum_filter(f, (1, 5), mode=("nearest", "wrap"))

    def clear(self, name, at, off, gap):
        """`off` with the cloth under it kept `gap` metres behind, wherever there is any."""
        if gap is None or name not in self.tops:
            return off
        least = gap + ndimage.map_coordinates(self.tops[name], [at[0], np.mod(at[1], 144) * 3], order=1, mode="nearest")
        return least + np.logaddexp(0, np.clip((off - least) / 0.0010, -50, 50)) * 0.0010 + np.maximum(off - least - 0.05, 0)

    def off(self, q):
        th = np.arctan2(q[:, 0], q[:, 2] - self.D.middle(q[:, 1]))
        at = np.stack([(self.y[0] - q[:, 1]) / (self.y[0] - self.y[1]), (th + np.pi) / (2 * np.pi) * 144])
        read = lambda f: np.stack([ndimage.map_coordinates(f[..., k], at, order=1, mode="nearest") for k in range(f.shape[-1])], -1)
        fr = read(self.frames(self.rest).reshape(*self.rest.shape[:2], -1)).reshape(-1, 3, 3)
        return at, fr, np.einsum("nji,nj->ni", fr, q - read(self.rest))

    def over(self, p, gap):
        """Hung cloth lifted over what hangs under it."""
        at, fr, o = self.off(p.reshape(-1, 3))
        return p + (fr[:, :, 2] * (self.clear("rest", at, o[:, 2], gap) - o[:, 2])[:, None]).reshape(p.shape)

    def take(self, p, gap=None, keep=False, run=0.0):
        """{shape: points brought back to the rest shape} for points of cloth that hangs at rest, `gap` metres clear of what
        was kept before it; `keep`: it is itself kept for the next;
        `run`: metres its hem stands further off when she runs."""
        D = self.D
        q = p.reshape(-1, 3)
        th = np.arctan2(q[:, 0], q[:, 2] - D.middle(q[:, 1]))
        at = np.stack([(self.y[0] - q[:, 1]) / (self.y[0] - self.y[1]), (th + np.pi) / (2 * np.pi) * 144])
        read = lambda f: np.stack([ndimage.map_coordinates(f[..., k], at, order=1, mode="nearest") for k in range(f.shape[-1])], -1)
        flat = lambda f: f.reshape(*f.shape[:2], -1)
        off = np.einsum("nji,nj->ni", read(flat(self.frames(self.rest))).reshape(-1, 3, 3), q - read(self.rest))
        tops = {"rest": off[:, 2]}
        w = skirt_w(D, q)
        out = {}
        for n, base in self.posed.items():
            fr = self.frames(base)
            ahead = read(flat(fr)).reshape(-1, 3, 3)
            o = off.copy()
            if p.ndim == 3 and n != "Sit":  # where a stride draws the coat wide the folds stand out as much more, or they would look ironed
                wide = lambda b: np.linalg.norm(np.roll(b[:, :-1], -1, 1) - np.roll(b[:, :-1], 1, 1), axis=-1)[:, np.r_[0:144, 0]]
                more = read(np.clip(ndimage.gaussian_filter(wide(base) / wide(self.rest), (2, 4), mode=("nearest", "wrap")), 1.0, 1.7)[..., None])[:, 0].reshape(p.shape[:2])
                lift = o[:, 2].reshape(p.shape[:2])
                mean = lift.mean(1, keepdims=True)
                o[:, 2] = (mean + 0.009 * (more - 1) + (lift - mean) * more ** 1.3).ravel()
                if run and n.startswith(("Run", "Half")):  # (a passing leg lifted high belongs to a run as much as to a walk: there half of it)
                    o[:, 2] += np.repeat(np.linspace(0, run if n[0] == "R" else run * 0.6, p.shape[0]), p.shape[1])
            if n == "Sit":  # she sits on what is behind; on her thighs the folds lie down
                up = ahead[:, 1, 2]
                if p.ndim == 3:  # sat on, a fold lies flat beside the next and not over itself
                    each = np.unwrap(th.reshape(p.shape[:2]), axis=1)
                    lean = np.linspace(0, 1, p.shape[1]) * (each[:, -1:] - each[:, :1])
                    even = ndimage.gaussian_filter1d((each - lean)[:, :-1], p.shape[1] / 24, axis=1, mode="wrap")
                    even = (np.concatenate([even, even[:, :1]], 1) + lean).ravel()
                    flat_ = ndimage.gaussian_filter(ease(-0.10, -0.60, up).reshape(p.shape[:2]), (1, 4), mode=("nearest", "wrap")).ravel()
                    at_ = np.stack([at[0], np.mod(at[1] + (even - np.unwrap(th.reshape(p.shape[:2]), axis=1).ravel()) * flat_ / (2 * np.pi) * 144, 144)])
                    seen = lambda f: np.stack([ndimage.map_coordinates(f[..., k], at_, order=1, mode="nearest") for k in range(f.shape[-1])], -1)
                    ahead, base_ = seen(flat(fr)).reshape(-1, 3, 3), seen(base)
                    o[:, 0] *= 1 - flat_
                else:
                    base_ = read(base)
                o[:, 2] *= 0.15 + 0.75 * ease(-0.80, -0.35, up) - 0.25 * ease(0.15, 0.8, up)  # but on her seat and lap no fold is lost
                least = 0.0080 * ease(-0.80, -0.35, up)  # and room is left for the shorts under it
                o[:, 2] = least + np.logaddexp(0, (o[:, 2] - least) / 0.0010) * 0.0010
            o[:, 2] = tops[n] = self.clear(n, at, o[:, 2], gap if n != "Sit" or gap is None else 0.5 * gap)
            x = (base_ if n == "Sit" else read(base)) + np.einsum("nij,nj->ni", ahead, o)
            if n == "Sit":
                x[:, 1] = np.maximum(x[:, 1], self.seat - 0.004 + 0.10 * (x[:, 1] - self.seat))
            out[n] = dc.unpose(x, w, self.poses[self.shapes[n]]).reshape(p.shape)
        if keep:
            for n, o in tops.items():
                self.record(n, at, o)
        return out


def under(D):
    """What a skirt hangs over: her trunk and legs, the lap closed."""
    if not hasattr(D, "_under"):
        keep = (D.arm < 0.25) & (D.v[:, 1] > 0.40) & (D.v[:, 1] < 1.25)
        t = D.tris[keep[D.tris].all(1)]
        used = np.unique(t)
        to = np.full(len(D.v), -1)
        to[used] = np.arange(len(used))
        v = D.v[used].copy()
        lap = D.closed(0.05, 8)
        near = v[:, 1] > D.crotch - 0.03
        f = lap.at(v)
        push = near & (f < 0)
        v[push] = lap.onto(v[push], 0.0)
        # a petticoat: between the legs loose cloth is held as by a lining and does not fall in
        th, y = np.linspace(-np.pi, np.pi, 73), np.linspace(D.hip + 0.02, D.crotch - 0.195, 26)
        p = coat(D, th[None], y[:, None], 0.0015)
        q = quads(*p.shape[:2], len(v))
        D._under = np.concatenate([v, p.reshape(-1, 3)]), np.concatenate([to[t], q[:, [0, 1, 2]], q[:, [0, 2, 3]]]), np.concatenate([D.w[used], skirt_w(D, p).reshape(-1, len(D.bones))])
        D._bare = len(v)
    return D._under


def skirt_w(D, p, soft=0.10):
    """Weights of a short skirt: the hips above, both thighs below, shared over the middle so that it never splits."""
    q = p.reshape(-1, 3)
    leg = ease(D.hip + 0.075, D.crotch - 0.02, q[:, 1])
    left = ease(-soft, soft, q[:, 0])
    return D.mix({"Hips": 1 - leg, "UpperLeg.L": leg * left, "UpperLeg.R": leg * (1 - left)}).reshape(*p.shape[:-1], -1)


def swing(full):
    """The widest angle of an even S-fold (elastica: angle = a cos(way)) that makes cloth `full` times its line long."""
    a = np.linspace(0, 2.2, 400)
    return np.interp(np.asarray(full, float), 1 / np.maximum(j0(a), 0.05), a)


class Flounce:
    """One tier before it is hung: `line(th)` the points it is sewn to, `long` metres to its hem, `full` how much wider
    than that line it is at the top and at the hem, `waves` folds round her. Its folds are S-curves of the cloth's own
    length, so the simulation has nothing to squeeze. It begins held out like a dancer's skirt, clear of all that is
    under it, and falls."""

    def __init__(self, line, long, full, waves, seed, cols=320, rows=16, slope=1.15, even=0.30, flutes=None, stand={}):
        self.flutes, self.seed, self.stand = flutes, seed, stand  # (`stand`: how far off her, fluted())
        rng = np.random.default_rng(seed)
        fine = line(np.linspace(-np.pi, np.pi, 2001))
        run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
        girth = run[-1]
        s = np.linspace(0, 1, cols + 1)
        way = 2 * np.pi * waves * s
        size = np.ones(cols + 1)
        for k in (1, 2, 3, 5):  # no two folds alike, and it closes behind
            way = way + even * 2.2 / k ** 0.5 * np.sin(2 * np.pi * k * s + rng.uniform(0, 6.3))
            size = size + even * 0.30 * np.sin(2 * np.pi * (k + 1) * s + rng.uniform(0, 6.3))
        rows_, flat = [], []
        t = np.gradient(fine, axis=0)
        t[0] = t[-1] = fine[1] - fine[-2]
        o = unit(np.cross(t, [0, 1.0, 0]))
        o = unit(ndimage.gaussian_filter1d(o[:-1], 60, axis=0, mode="wrap")[np.r_[0:2000, 0]])
        up = np.array([0, 1.0, 0])
        ways, norm = o * np.sin(slope) - up * np.cos(slope), o * np.cos(slope) + up * np.sin(slope)
        for k in np.linspace(0, 1, rows):
            line_k = fine + ways * long * k
            run_k = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(line_k, axis=0), axis=1))])
            own = girth * (full[0] + (full[1] - full[0]) * k ** 0.9)  # the cloth's own length in this row
            ang = swing(max(own / run_k[-1], 1.0)) * size * np.cos(way)
            step = lambda x: np.concatenate([[0], np.cumsum((x[1:] + x[:-1]) / 2)]) / cols
            along, off = step(np.cos(ang)), step(np.sin(ang))
            off = off * run_k[-1] / along[-1]
            along = along * run_k[-1] / along[-1]
            off = off - s * off[-1]
            off = off - ndimage.uniform_filter1d(off[:-1], 2 * cols // waves + 1, mode="wrap")[np.r_[0:cols, 0]]
            pick = lambda a: np.stack([np.interp(along, run_k, a[:, c]) for c in range(3)], 1)
            rows_.append(pick(line_k) + pick(norm) * (off * min(1.0, 0.25 + 1.5 * k))[:, None] + pick(o) * 0.0015)
            r = own / (2 * np.pi)
            flat.append(np.stack([r * np.sin(2 * np.pi * s), 0 * s, r * np.cos(2 * np.pi * s)], 1))
        self.v, self.rest = np.array(rows_), np.array(flat)
        widths = self.rest[:, 0, 2]
        drop = np.sqrt(np.maximum((long / (rows - 1)) ** 2 - np.diff(widths) ** 2, 1e-8))
        self.rest[1:, :, 1] -= np.cumsum(drop)[:, None]
        self.shape = (rows, cols + 1)
        self.pin = np.zeros(self.shape)
        self.pin[0], self.pin[1] = 1.0, 0.5
        self.way, self.girth, self.full, self.long = way, girth, full, long


def folds(s, t, many, seed, deep=0.0092, head=0.0011):
    """The fold map of a tier: `many` broad flutes round her (s 0..1), from the seam (t 0) growing to the hem (t 1), no two of
    one width or height, and at the seam three times as many small gathers that run together into them.
    -> metres outward, metres along, metres up"""
    rng = np.random.default_rng(seed + 100)
    slow = lambda k, much: much * np.sin(2 * np.pi * k * s + rng.uniform(0, 6.3))
    way = 2 * np.pi * many * s + slow(1, 0.9) + slow(2, 0.8) + slow(3, 0.7) + slow(5, 0.45) + slow(4, 0.35) * t
    size = np.clip(1 + slow(2, 0.18) + slow(5, 0.20) + slow(7, 0.16), 0.62, 1.4)
    high = (0.0010 + (deep - 0.0010) * t ** 1.15) * size
    second = 0.22 * np.cos(2 * way + slow(3, 1.5) + slow(4, 1.0)) * ease(0.35, 1.0, t)
    small = head * np.cos(3 * way + slow(4, 1.2)) * ease(0.60, 0.02, t)
    return high * (np.cos(way) + second) + small, 0.42 * high * np.sin(way), 0.42 * high * np.cos(way) * t


def fluted(D, p, f, near=0.0084, foot=0.0215, least=(0.0066, 0.0135)):
    """A hung tier brought in to her with its cloth spread evenly: hanging, it had slid from front and seat to her sides, bare
    here and bunched there. Every line of it goes straight down from where it is sewn on, the hem lies at one height, and
    its folds are the fold map's with a little of what the hanging made. Only this is measured from the coat, so every pose
    of the coat carries the same folds."""
    r, c = p.shape[:2]
    wrap = np.r_[0:c - 1, 0]
    s, t = np.linspace(0, 1, c)[None], np.linspace(0, 1, r)[:, None]
    out, along, up = folds(s, t, *f.flutes[:1], f.seed, *f.flutes[1:])
    th = np.unwrap(np.arctan2(p[0, :, 0], p[0, :, 2] - D.middle(p[0, :, 1])))
    y = p[0, :, 1][None] - np.mean(p[0, :, 1][None] - p[..., 1], axis=1, keepdims=True)
    d = np.hypot(p[..., 0], p[..., 2] - D.middle(p[..., 1]))
    own = d - np.linalg.norm((coat(D, np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1])), p[..., 1], 0.0) - np.stack([0 * d, p[..., 1], D.middle(p[..., 1])], -1)), axis=-1)
    own = own - ndimage.gaussian_filter(own[:, :-1], (1.0, c / 26), mode=("nearest", "wrap"))[:, wrap]
    own = ndimage.gaussian_filter(0.0016 * np.tanh(own / 0.006), (1.0, c / 220), mode=("nearest", "wrap"))
    y = y + up
    inside = lambda a: np.mod(a + np.pi, 2 * np.pi) - np.pi
    base = coat(D, inside(th[None]), y, 0.0)
    far = np.linalg.norm(base - np.stack([0 * y, y, D.middle(y)], -1), axis=-1)
    thigh = 0.004 * np.exp(-((np.abs(inside(th[None])) - 1.1) / 0.35) ** 2) * t  # striding she fills it out most there
    new = near + (foot - near) * t ** 1.2 + out + own * t
    low = least[0] + (least[1] - least[0]) * t
    new = thigh + low + np.logaddexp(0, (new - low) / 0.0020) * 0.0020  # clear of what lies under it
    th = inside(th[None] + along / far)
    new = new[:, np.r_[0:c - 1, 0]]
    q = coat(D, th, y, 0.0)
    q = q + np.stack([np.sin(th), 0 * th, np.cos(th)], -1) * new[..., None]
    return q[:, wrap]


def hug(D, p, near=0.0070, foot=0.0200, least=(0.0056, 0.0140)):
    """Hung cloth brought in to her: of how far it stands off the coat only the folds are kept, not the flare. `near`, `foot`:
    metres it stands off on the whole where it is sewn on and at its hem; `least`: what it keeps clear there, so that a tier
    lies over the head of the next."""
    r, c = p.shape[:2]
    # no fold lies down on its neighbour and none lifts the hem: what the hanging crumpled is drawn out again
    soft = lambda x, k: ndimage.gaussian_filter1d(x[:, :-1], k, axis=1, mode="wrap")[:, np.r_[0:c - 1, 0]]
    th = np.unwrap(np.arctan2(p[..., 0], p[..., 2] - D.middle(p[..., 1])), axis=1)
    line = np.linspace(0, 1, c) * (th[:, -1:] - th[:, :1])
    slow, slow_y = soft(th - line, c / 26), soft(p[..., 1], c / 16)
    th = np.mod(slow + line + SWAY * np.tanh((th - line - slow) / SWAY) + np.pi, 2 * np.pi) - np.pi
    y = slow_y + 0.004 * np.tanh((p[..., 1] - slow_y) / 0.004)
    y[0] = p[0, :, 1]
    d = np.hypot(p[..., 0], p[..., 2] - D.middle(p[..., 1]))
    p = np.stack([d * np.sin(th), y, D.middle(y) + d * np.cos(th)], -1)
    base = coat(D, th, p[..., 1], 0.0)
    out = np.stack([np.sin(th), 0 * th, np.cos(th)], -1)
    off = ((p - base) * out).sum(-1)
    flare = ndimage.gaussian_filter(off[:, :-1], (1.0, c / 26), mode=("nearest", "wrap"))
    flare = np.concatenate([flare, flare[:, :1]], 1)
    way = np.linspace(0, 1, r)[:, None]
    want, least = near + (foot - near) * way ** 1.3, least[0] + (least[1] - least[0]) * way ** 1.3
    new = want + (off - flare) * (0.35 + 0.75 * ease(0.15, 0.75, way))
    most = want + 0.010  # and none stands out far beyond the others
    new = np.where(new > most, most + 0.004 * np.tanh((new - most) / 0.004), new)
    new = least + np.logaddexp(0, (new - least) / 0.002) * 0.002  # never nearer, and without an edge
    return p + out * (new - off)[..., None]


def hang_all(D, name, flounces, all_poses, shapes=POSES, **say):
    """Hangs flounces one after the other, the innermost first, each over her and over what hangs already.
    -> [{"rest": p, "Sit": p, ...}] one for each, the seated and striding ones brought back to the rest shape."""
    bv, bt, _ = under(D)
    carried = D._carried = Carried(D, all_poses, shapes)
    got = []
    for number, f in enumerate(flounces):  # rings are closed: the last column is the first
        r, c = f.shape
        i = np.arange(r * (c - 1)).reshape(r, c - 1)
        i = np.concatenate([i, i[:, :1]], 1)
        q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
        v, rest, pin = f.v[:, :-1].reshape(-1, 3), f.rest[:, :-1].reshape(-1, 3), f.pin[:, :-1].ravel()
        pins = np.flatnonzero(pin > 0)
        done = drape_run.hang(f"{name}{number}", v, q, rest, pin, bv[None], bt, v[None][:, pins], pins, (0, 1, 40), **say)[-1]
        stand = {k: x for k, x in f.stand.items() if k != "run"}
        done = carried.over(fluted(D, done[i], f, **stand) if f.flutes else hug(D, done[i]), GAP)[:, :-1].reshape(-1, 3)
        got.append({"rest": done[i], **carried.take(done[i], GAP, True, f.stand.get("run", 0.0))})
        bt = np.concatenate([bt, np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]) + len(bv)])
        bv = np.concatenate([bv, done])
    return got
