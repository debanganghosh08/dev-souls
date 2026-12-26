"""How the women of tools/build_women.py walk (W35). The library's walk is a crouching one: knees bent under the weight, chest
bowed, arms bent and swung before her only. tools/retarget_ual.py hands the frames of a whole walk to upright(), which sets the
trunk up, lets the arms swing past the thighs, sets the feet down so that they neither slide nor sink into the ground, and
carries the hips over the straightened leg. Lengths are in lengths of her leg where nothing else is said, angles in degrees."""
import numpy as np
from ual_grace import about, arc, rot

WALKS = {"Walk_Slow": (True, 0.035), "Walk_Formal": (True, 0.035), "Carry_Walk": (False, 0.050)}  # do the arms swing; how far the hips go up and down
KNEE, LEAST = 11, 4         # bend of the leg that carries her, and what it never goes under (the bind itself has 8.7)
PELVIS, CHEST = -3, 7       # mean lean of the two, + is forward
SHORT = 0.88                # her step against the source's
ROLL, EARLY = 20, 3         # her heel comes up so much more as she leaves the foot, and the foot is off so many frames sooner
KICK, KEEP = 0.35, 0.115    # of the ankle's lift over KEEP so much is left
EASE = 2.0                  # frames that is eased over
CLEAR = 0.012               # metres between the sole and the ground in the middle of the swing
SWING, AHEAD = 14, 4        # the arms swing so far to either side of a line so far before the shoulder
BEND, CLOSE = 0.45, 4       # what is left of the elbow's bend; the arms hang so much closer
# the sole: metres before the ankle, and over the ground, of a foot whose ankle is 0.0888 up (her trainers, W35)
SOLE = np.array([(-0.080, 0.003), (-0.065, 0.0), (0.0, 0.0), (0.06, 0.0), (0.10, 0.0), (0.14, 0.001), (0.17, 0.003), (0.20, 0.006)])
X, Z = np.array([1.0, 0, 0]), np.array([0, 0, 1.0])


def smooth(v, w):
    """A loop eased by a bell of w frames."""
    n = len(v)
    k = np.arange(-n, n + 1)
    bell = np.exp(-0.5 * (k / w) ** 2)
    return np.array([bell @ v[(i + k) % n] for i in range(n)]) / bell.sum()


def pitch(m, rest):
    up = rot(m) @ rot(rest).T @ np.array([0, 1.0, 0])
    return np.degrees(np.arctan2(up[2], up[1]))


def trunk(rig, bind, frames):
    ix = rig.ix
    lean = {b: np.mean([pitch(g[ix[b]], bind[ix[b]]) for g in frames]) for b in ("Hips", "Chest")}
    back = PELVIS - lean["Hips"]
    rest = CHEST - lean["Chest"] - back
    for g in frames:  # the head keeps its way of looking
        neck = rot(g[ix["Neck"]])
        rig.move(g, "Hips", (g[ix["UpperLeg.L"]][:3, 3] + g[ix["UpperLeg.R"]][:3, 3]) / 2, about(X, np.radians(back)))
        for bone in ("Abdomen", "Torso", "Chest"):
            rig.move(g, bone, g[ix[bone]][:3, 3].copy(), about(X, np.radians(rest / 3)))
        rig.move(g, "Neck", g[ix["Neck"]][:3, 3].copy(), neck @ rot(g[ix["Neck"]]).T)


def arms(rig, frames, feet):
    """Each arm goes with the foot of the other side."""
    ix = rig.ix
    for s, o, sign in (("L", "R", 1), ("R", "L", -1)):
        way = smooth(np.array([f[o][2, 3] for f in feet]), 2.0)
        way = (way - way.min()) / np.ptp(way) * 2 - 1
        for g, w in zip(frames, way):
            upper, lower, hand = ix[f"UpperArm.{s}"], ix[f"LowerArm.{s}"], ix[f"Wrist.{s}"]
            rig.move(g, f"UpperArm.{s}", g[upper][:3, 3].copy(), about(Z, np.radians(-sign * CLOSE)))
            elbow = g[lower][:3, 3].copy()
            r = arc(g[hand][:3, 3] - elbow, elbow - g[upper][:3, 3])
            turn = np.arccos(np.clip((np.trace(r) - 1) / 2, -1, 1))
            rig.move(g, f"LowerArm.{s}", elbow, about(np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]), turn * BEND))
            d = g[hand][:3, 3] - g[upper][:3, 3]
            rig.move(g, f"UpperArm.{s}", g[upper][:3, 3].copy(), about(X, np.arctan2(d[2], -d[1]) - np.radians(AHEAD + SWING * w)))


def sole(rig, bind, f, s):
    """The points of her sole, in the pose f of the foot."""
    b = bind[rig.ix[f"Foot.{s}"]]
    size = b[1, 3] / 0.0888
    at = np.stack([np.zeros(len(SOLE)), SOLE[:, 1] * size - b[1, 3], SOLE[:, 0] * size], 1)
    return f[:3, 3] + at @ (rot(f) @ rot(b).T).T


def plant(rig, bind, feet, middle, leg, fps):
    """Shortens the step, rolls the foot from the heel over the ball to the toe, and has the point it stands on go back at one
    even speed, the same for both feet. Returns that speed, in metres a second."""
    n, spans, speeds = len(feet), {}, []
    ground = min(f[s][1, 3] for f in feet for s in "LR")
    for s in "LR":
        for f in feet:
            f[s][2, 3] = middle + (f[s][2, 3] - middle) * SHORT
            up = f[s][1, 3] - ground
            f[s][1, 3] = ground + min(up, KEEP * leg) + max(up - KEEP * leg, 0) * KICK
        off = (min(range(n), key=lambda i: feet[i][s][2, 3]) - EARLY) % n
        down = max(range(n), key=lambda i: feet[i][s][2, 3])
        spans[s] = stand = [(down + k) % n for k in range((off - down) % n + 1)]
        for i in range(n):
            t = (i - off - 1 + n // 2) % n - n // 2
            if -10 < t < 7:
                f = feet[i][s]
                f[:3, :3] = about(X, np.radians(ROLL * np.cos(np.pi * t / (20 if t < 0 else 14)) ** 2)) @ f[:3, :3]
        need = np.zeros(n)
        for i in range(n):
            u = ((i - off) % n) / (n - len(stand) + 1)
            low = sole(rig, bind, feet[i][s], s)[:, 1].min()
            need[i] = -low if i in stand else max(CLEAR * np.sin(np.pi * u) - low, 0)
        eased = smooth(need, 1.0)
        for i in range(n):
            feet[i][s][1, 3] += need[i] if i in stand else max(eased[i], need[i])
        steps = []
        for i, j in zip(stand, stand[1:]):
            a, b = sole(rig, bind, feet[i][s], s), sole(rig, bind, feet[j][s], s)
            k = int(np.argmin(a[:, 1] + b[:, 1]))  # the point that stays on the ground between the two frames
            steps.append(a[k, 2] - b[k, 2])
        speeds.append((stand, off, down, steps))
    even = sum(sum(x[3]) for x in speeds) / sum(len(x[3]) for x in speeds)
    for s, (stand, off, down, steps) in zip("LR", speeds):
        add = np.zeros(n)
        for k, (j, went) in enumerate(zip(stand[1:], steps)):
            add[j] = add[stand[k]] + went - even
        add[stand] -= add[min(stand, key=lambda i: abs(feet[i][s][2, 3] - middle))]
        for i in range(n):
            if i not in stand:
                u = ((i - off) % n) / (n - len(stand) + 1)
                u = u * u * (3 - 2 * u)
                add[i] = add[off] * (1 - u) + add[down] * u
        for i in range(n):
            feet[i][s][2, 3] += add[i]
    return float(even * fps)


def upright(rig, bind, frames, name, fps=30):
    """Changes the frames of one round of the walk `name`; each is {joint: 4x4 in model space}. Returns the metres a second at
    which her feet stand still on the ground."""
    ix = rig.ix
    at = lambda g, b: g[ix[b]][:3, 3]
    knee = bind[ix["LowerLeg.L"]][:3, 3]
    a, b = np.linalg.norm(knee - rig.hip), np.linalg.norm(rig.ankle - knee)
    leg = a + b
    far = lambda bend: np.sqrt(a * a + b * b + 2 * a * b * np.cos(np.radians(bend)))
    feet = [{s: g[ix[f"Foot.{s}"]].copy() for s in "LR"} for g in frames]
    middle = np.mean([(at(g, "UpperLeg.L") + at(g, "UpperLeg.R"))[2] / 2 for g in frames])
    trunk(rig, bind, frames)
    speed = plant(rig, bind, feet, middle, leg, fps)
    swings, rise = WALKS[name]
    if swings:
        arms(rig, frames, feet)
    own = np.array([(at(g, "UpperLeg.L") + at(g, "UpperLeg.R"))[1] / 2 for g in frames])
    tops = {}
    for bend in (KNEE, LEAST):  # how high the hips may be until a leg is as straight as that
        tops[bend] = np.array([h + min(f[s][1, 3] + np.sqrt(far(bend) ** 2 - (at(g, "UpperLeg." + s)[0] - f[s][0, 3]) ** 2
                - (at(g, "UpperLeg." + s)[2] - f[s][2, 3]) ** 2) - at(g, "UpperLeg." + s)[1] for s in "LR") for g, f, h in zip(frames, feet, own)])
    way = smooth(np.minimum(tops[KNEE], tops[LEAST].min() + rise * leg), EASE)  # neither high nor quick: that reads as a spring
    for _ in range(60):
        way -= smooth(np.maximum(way - tops[LEAST], 0), EASE)
    way -= np.maximum(way - tops[LEAST], 0).max()
    for g, f, up in zip(frames, feet, way - own):
        for j in rig.below[ix["Body"]]:
            g[j][1, 3] += up
        for s in "LR":
            end = lambda g, s=s: (g[ix[f"LowerLeg.{s}"]] @ rig.foot[s])[:3, 3]
            rig.reach(g, f"UpperLeg.{s}", f"LowerLeg.{s}", end, f[s][:3, 3], at(g, f"LowerLeg.{s}") - at(g, f"UpperLeg.{s}") + Z * 0.2)
            f[s][:3, 3] = end(g)
            g[ix[f"Foot.{s}"]] = f[s]
    return speed
