"""How the women of tools/build_women.py stand (W23-A). The library's idle is a fighter's: feet apart, knees bent, arms held
off, fists. tools/retarget_ual.py hands every frame of the clips named here to pose(), which brings the feet together,
straightens the leg that bears the weight, lets the arms hang and opens the hands; it also makes three clips of the same
breathing idle that the library has not: hands folded before the girdle, a hand on the hip, a basket on the arm."""
import numpy as np

# clip -> (source clip of the library, what the arms do)
MORE = {"Stand_Hands": "hands", "Stand_Hip": "hip", "Stand_Basket": "basket"}
LEGS = ("Stand", "Talk", "Fold_Arms", "Nod", "Shake_Head", "Idle_Lantern", *MORE)
LEVEL = ("Stand", "Talk", "Fold_Arms", "Shake_Head", "Nod", "Idle_Lantern", "Idle_Torch", "Lean_Rail", "Sit", "Sit_Talk", "Walk_Slow", "Walk_Formal", "Carry_Walk", *MORE)
OPEN = ("Stand", "Talk", "Nod", "Shake_Head", "Call", "Dance", "Walk_Slow", "Walk_Formal", *MORE)

TOES = 0.20   # radians the feet of a standing woman point outward
WRUNG = 0.26  # radians a shin may be turned against its knee; the fighter of the library has the right one turned by 0.75


def rot(m):
    return m[:3, :3] / np.linalg.norm(m[:3, :3], axis=0)


def turned(m, pivot, r):
    out = m.copy()
    out[:3, :3] = r @ m[:3, :3]
    out[:3, 3] = pivot + r @ (m[:3, 3] - pivot)
    return out


def arc(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def about(axis, angle):
    x, y, z = axis / np.linalg.norm(axis)
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + np.sin(angle) * k + (1 - np.cos(angle)) * k @ k


class Rig:
    def __init__(self, tgt, bind, foot):
        self.ix, self.foot, self.below, self.made = tgt.names, foot, {}, bind
        self.rest, self.tilt = bind[tgt.names["Head"]], {}
        for i in bind:
            q = i
            while q in bind:
                self.below.setdefault(q, []).append(i)
                q = tgt.parent[q]
        at = lambda n: bind[self.ix[n]][:3, 3]
        self.hip, self.ankle, self.shoulder = at("UpperLeg.L"), at("Foot.L"), at("UpperArm.L")
        # how far the clothes stand out before the girdle, read off the figure's own gown
        self.front = 0.17
        mesh = next((m for m in tgt.j["meshes"] if m.get("name") == "Top_high"), None)
        if mesh:
            p = mesh["primitives"][0]["attributes"]["POSITION"]
            a, v = tgt.j["accessors"][p], tgt.j["bufferViews"][tgt.j["accessors"][p]["bufferView"]]
            xyz = np.frombuffer(tgt.b, "<f4", a["count"] * 3, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 3) * 100
            self.front = float(-xyz[xyz[:, 2] < xyz[:, 2].min() + 0.10][:, 1].min())

    def move(self, g, name, pivot, r):
        for i in self.below[self.ix[name]]:
            g[i] = turned(g[i], pivot, r)

    def reach(self, g, upper, lower, end, to, pole):
        """Bends a limb so that `end` (a function of g) comes to `to`, its joint towards `pole`."""
        a, b, c = g[self.ix[upper]][:3, 3].copy(), g[self.ix[lower]][:3, 3].copy(), end(g)
        p, q = np.linalg.norm(b - a), np.linalg.norm(c - b)
        d = to - a
        far = np.clip(np.linalg.norm(d), abs(p - q) + 0.01, (p + q) * 0.9985)
        d = d / np.linalg.norm(d)
        along = (p * p - q * q + far * far) / (2 * far)
        side = pole - d * (pole @ d)
        side /= np.linalg.norm(side)
        knee = a + d * along + side * np.sqrt(max(p * p - along * along, 0.0))
        self.move(g, upper, a, arc(b - a, knee - a))
        self.move(g, lower, knee, arc(end(g) - knee, a + d * far - knee))

    def ahead(self, g, name):
        """Where the front of this bone looks: ahead, as the body was made. (An axis of the bone says nothing of that. Until W35
        the one that lay nearest to ahead was taken for the toes, and seven of ten women stood with the right foot sideways.)"""
        return rot(g[self.ix[name]]) @ rot(self.made[self.ix[name]]).T @ np.array([0, 0, 1.0])

    def plumb(self, g, s):
        """Standing: the toes a little outward, the shin not wrung against knee and foot. No joint moves."""
        hip, knee, ankle = (g[self.ix[f"{b}.{s}"]][:3, 3] for b in ("UpperLeg", "LowerLeg", "Foot"))
        shin, leg = (ankle - knee) / np.linalg.norm(ankle - knee), (ankle - hip) / np.linalg.norm(ankle - hip)
        bent = (knee - hip) - leg * ((knee - hip) @ leg)  # the way the knee points
        a, b = (v - shin * (v @ shin) for v in (self.ahead(g, f"LowerLeg.{s}"), bent))
        wrung = np.arctan2(np.cross(a, b) @ shin, a @ b)
        if abs(wrung) > WRUNG:
            i = self.ix[f"LowerLeg.{s}"]
            g[i][:3, :3] = about(shin, wrung) @ g[i][:3, :3]
        toes = self.ahead(g, f"Foot.{s}")
        i = self.ix[f"Foot.{s}"]
        g[i][:3, :3] = about(np.array([0, 1.0, 0]), (TOES if s == "L" else -TOES) - np.arctan2(toes[0], toes[2])) @ g[i][:3, :3]
        self.flat(g, s)

    def flat(self, g, s):
        """The sole level, about the ankle, which stands at its height already."""
        i = self.ix[f"Foot.{s}"]
        up = rot(g[i]) @ rot(self.made[i]).T @ np.array([0, 1.0, 0])
        g[i][:3, :3] = arc(up, np.array([0, 1.0, 0])) @ g[i][:3, :3]

    def level(self, g, name):
        """The library's fighter looks out from under the brows, head to one side. These look ahead and hold it straight,
        chin a little up; what the clip does from its first frame on is kept."""
        head = self.ix["Head"]
        if name not in self.tilt:
            now = rot(g[head]) @ rot(self.rest).T
            ahead = now @ np.array([0, 0, 1.0])
            want = about(np.array([0, 1.0, 0]), np.arctan2(ahead[0], ahead[2]) * 0.35) @ about(np.array([1.0, 0, 0]), -0.035)
            turn = want @ now.T
            angle = np.arccos(np.clip((np.trace(turn) - 1) / 2, -1, 1))
            axis = np.array([turn[2, 1] - turn[1, 2], turn[0, 2] - turn[2, 0], turn[1, 0] - turn[0, 1]])
            self.tilt[name] = about(axis, angle / 2) if angle > 1e-4 else np.eye(3)
        for bone in ("Neck", "Head"):
            self.move(g, bone, g[self.ix[bone]][:3, 3].copy(), self.tilt[name])

    def pose(self, g, name, t):
        ix = self.ix
        if name in LEVEL:
            self.level(g, name)
        if name in LEGS:
            leg = self.hip[1] - self.ankle[1]
            feet = {s: g[ix[f"Foot.{s}"]].copy() for s in "LR"}
            low = min(feet[s][1, 3] for s in "LR")
            hips = (g[ix["UpperLeg.L"]][:3, 3] + g[ix["UpperLeg.R"]][:3, 3]) / 2
            shift = np.array([0.020 - hips[0] * 0.6, low + leg * 0.992 - hips[1], -hips[2] * 0.5 - 0.012])
            for i in self.below[ix["Body"]]:
                g[i][:3, 3] += shift
            wide = max(abs(self.hip[0]) * 0.72, 0.062)
            spot = {"L": np.array([wide, low, -0.015]), "R": np.array([-wide * 1.15, low, 0.055])}
            for s, sign in (("L", 1), ("R", -1)):
                end = lambda g, s=s: (g[ix[f"LowerLeg.{s}"]] @ self.foot[s])[:3, 3]
                self.reach(g, f"UpperLeg.{s}", f"LowerLeg.{s}", end, spot[s], np.array([sign * 0.18, 0, 1.0]))
                g[ix[f"Foot.{s}"]] = feet[s]
                g[ix[f"Foot.{s}"]][:3, 3] = end(g)
                self.plumb(g, s)
        what = MORE.get(name, "hang" if name == "Stand" else "")
        breath = 0.004 * np.sin(2 * np.pi * t / 3.2)
        for s, sign in (("L", 1), ("R", -1)):
            if not what:
                break
            shoulder, belt = g[ix[f"UpperArm.{s}"]][:3, 3], self.hip[1] + 0.115
            arm = lambda g, s=s: g[ix[f"Wrist.{s}"]][:3, 3].copy()
            to, pole = np.array([sign * (abs(self.shoulder[0]) + 0.050), self.hip[1] - 0.045, 0.045]), np.array([sign * 0.22, 0, -1.0])
            if what == "hands":
                to, pole = np.array([sign * 0.062, belt + (0.012 if s == "R" else -0.006) + breath, self.front + (0.062 if s == "R" else 0.034)]), np.array([sign * 1.0, -0.4, -0.45])
            elif what == "hip" and s == "R":
                to, pole = np.array([-(abs(self.shoulder[0]) + 0.012), belt + 0.030, 0.045]), np.array([-1.0, 0, -0.30])
            elif what == "basket" and s == "L":
                to, pole = np.array([0.09, belt + 0.055 + breath, self.front + 0.060]), np.array([1.0, -0.5, -0.3])
            self.reach(g, f"UpperArm.{s}", f"LowerArm.{s}", arm, to, pole)
            if what in ("hands", "hip", "basket") and (what == "hands" or (what == "hip") == (s == "R")):
                wrist, tip = arm(g), g[ix[f"Middle2.{s}"]][:3, 3]
                lay = np.array([-sign * 1.0, -0.42 if what == "hands" else -0.10, 0.02]) if what != "hip" else np.array([0.30, -0.72, 0.62])
                self.move(g, f"Wrist.{s}", wrist, arc(tip - wrist, lay))
