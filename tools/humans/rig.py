"""The 62-joint CharacterArmature family on a MakeHuman body, for tools/build_humans.py.

What stays wick's: every bone name, the hierarchy, the x100 armature, the node paths, the clips and the rest
ROTATIONS. What comes from MakeHuman: where the joints are. The mesh is never re-posed: each bone's bind matrix is
turned instead, by the least rotation that lays the family's T-pose bone along the MakeHuman bone, so a clip's
rotation does to this arm what it did to wick's.
"""
import numpy as np

SIDES = "LR"
FINGERS = {"Index": "index", "Middle": "middle", "Ring": "ring", "Pinky": "pinky"}
# where the spine's joints sit between the pelvis joint and the neck joint
SPINE = {"Hips": 0.035, "Abdomen": 0.20, "Torso": 0.46, "Chest": 0.69}


def bone_names(mh_bone):
    """MakeHuman game-engine bone -> ours. The spine is shared out by height, see spread()."""
    base, _, side = mh_bone.rpartition("_")
    s = "." + side.upper() if side in ("l", "r") else ""
    plain = {"thigh": "UpperLeg", "calf": "LowerLeg", "foot": "Foot", "ball": "Foot", "clavicle": "Shoulder",
             "upperarm": "UpperArm", "lowerarm": "LowerArm", "hand": "Wrist"}
    if s and base in plain:
        return plain[base] + s
    for ours, theirs in FINGERS.items():
        if base.startswith(theirs + "_"):
            return f"{ours}{int(base[-1]) + 1}{s}"
    if base.startswith("thumb_"):
        return f"Thumb{int(base[-1])}{s}"
    return {"neck_01": "Neck", "head": "Head", "pelvis": "Body", "Root": "Body"}.get(mh_bone, "spine")


def joints(base, verts, floor):
    """Our joint -> position in metres, standing on y = 0."""
    at = {b: base.head_of(verts, b) - [0, floor, 0] for b in base.bones}
    j = {"Body": at["pelvis"], "Neck": at["neck_01"], "Head": at["head"], "Root": np.zeros(3)}
    for n, f in SPINE.items():
        y = at["pelvis"][1] + f * (at["neck_01"][1] - at["pelvis"][1])
        spine = np.array([at[b] for b in ("pelvis", "spine_01", "spine_02", "spine_03", "neck_01")])
        j[n] = np.array([0.0, y, np.interp(y, spine[:, 1], spine[:, 2])])
    for b in base.bones:
        n = bone_names(b)
        if "." in n and not b.startswith("ball"):
            j[n] = at[b]
    for s in SIDES:
        for f in FINGERS:
            j[f"{f}1.{s}"] = j[f"Wrist.{s}"] + 0.19 * (j[f"Middle2.{s}"] - j[f"Wrist.{s}"])
        j[f"Toe.{s}"] = at["ball_" + s.lower()]
    for n in j:
        if n in ("Body", "Hips", "Abdomen", "Torso", "Chest", "Neck", "Head"):
            j[n] = j[n] * [0, 1, 1]
    return j


def spread(base, bones, joint, base_weights, heights):
    """Base-mesh weights on our bones. The four spine bones are shared out by height so the back bends where
    the clips expect it to."""
    ix = {n: k for k, n in enumerate(bones)}
    out = np.zeros((len(base_weights), len(bones)))
    spine = np.zeros(len(base_weights))
    for k, b in enumerate(base.bones):
        n = bone_names(b)
        if n == "spine":
            spine += base_weights[:, k]
        else:
            out[:, ix[n]] += base_weights[:, k]
    ease = lambda y, w: np.clip((heights - y) / w + 0.5, 0, 1) ** 2 * (3 - 2 * np.clip((heights - y) / w + 0.5, 0, 1))
    torso, chest = ease(joint["Torso"][1], 0.13), ease(joint["Chest"][1], 0.13)
    out[:, ix["Abdomen"]] += spine * (1 - torso)
    out[:, ix["Torso"]] += spine * torso * (1 - chest)
    out[:, ix["Chest"]] += spine * chest
    return out


def unit(v):
    return v / np.linalg.norm(v)


def frame(along, across):
    x = unit(along)
    y = unit(across - x * (across @ x))
    return np.stack([x, y, np.cross(x, y)], 1)


def turns(ru, wick, j):
    """Bone -> the rotation from wick's bind to this body's bind."""
    d = lambda src, a, b: unit(src(b) - src(a))
    w, m = (lambda n: wick[n][:3, 3]), (lambda n: j[n])
    q = {n: np.eye(3) for n in wick}
    for s in SIDES:
        up, low, wr = f"UpperArm.{s}", f"LowerArm.{s}", f"Wrist.{s}"
        q[up] = ru.arc(d(w, up, low), d(m, up, low))
        q[low] = ru.arc(q[up] @ d(w, low, wr), d(m, low, wr)) @ q[up]
        palm = lambda src: frame(src(f"Middle2.{s}") - src(wr), src(f"Index2.{s}") - src(f"Pinky2.{s}"))
        q[wr] = palm(m) @ palm(w).T
        # the turn of the palm against the forearm is shared, or the wrist wrings like a cloth
        axis = d(m, low, wr)
        t = q[wr] @ q[low].T
        ang = np.arctan2(axis @ np.array([t[2, 1] - t[1, 2], t[0, 2] - t[2, 0], t[1, 0] - t[0, 1]]) / 2, (np.trace(t) - 1) / 2)
        q["twist" + s] = ang
        q[low] = about(axis, ang * 0.5) @ q[low]
        for f in list(FINGERS) + ["Thumb"]:
            last = q[wr]
            chain = [f"{f}{k}.{s}" for k in ((1, 2, 3) if f == "Thumb" else (2, 3, 4))]
            if f != "Thumb":
                q[f"{f}1.{s}"] = q[wr]
            for a, b in zip(chain, chain[1:]):
                q[a] = last = ru.arc(last @ d(w, a, b), d(m, a, b)) @ last
            q[chain[-1]] = last
        ul, ll, ft = f"UpperLeg.{s}", f"LowerLeg.{s}", f"Foot.{s}"
        q[ul] = ru.arc(d(w, ul, ll), d(m, ul, ll))
        shin = np.array([w(ft)[0], w(ft)[1], w(ft)[2]]) - w(ll)
        q[ll] = ru.arc(q[ul] @ unit(shin), d(m, ll, ft)) @ q[ul]
        flat = unit((j[f"Toe.{s}"] - j[ft]) * [1, 0, 1])
        q[ft] = ru.arc(unit(wick[ft][:3, 1] * [1, 0, 1]), flat)
    return q


def about(axis, angle):
    x, y, z = axis
    k = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]])
    return np.eye(3) + np.sin(angle) * k + (1 - np.cos(angle)) * k @ k


class Rig:
    """wick.glb read as a container, given new joints."""

    def __init__(self, ru, path):
        self.ru = ru
        g = self.g = ru.Glb(path)
        skin = g.j["skins"][0]
        self.joint_nodes = skin["joints"]
        self.bones = [g.j["nodes"][i]["name"] for i in self.joint_nodes]
        self.node = g.names
        self.rest = g.globals(g.rest())
        self.arm = self.rest[self.node["CharacterArmature"]]
        ibm = g.acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        self.wick = {n: self.arm @ np.linalg.inv(ibm[k]) for k, n in enumerate(self.bones)}

    def wear(self, j):
        """Takes the joints of a body: bind matrices, inverse binds and the new local offsets."""
        ru = self.ru
        self.j = j
        self.q = turns(ru, self.wick, j)
        self.bind = {}
        for n in self.bones:
            m = np.eye(4)
            m[:3, :3] = self.q[n] @ ru.rot(self.wick[n]) * 100.0
            m[:3, 3] = j[n] if n in j else self.wick[n][:3, 3]
            self.bind[n] = m
        self.ibm = np.stack([np.linalg.inv(self.bind[n]) @ self.arm for n in self.bones])
        self.local = {}
        for i, n in zip(self.joint_nodes, self.bones):
            p = self.g.parent[i]
            pn = self.g.j["nodes"][p]["name"]
            self.local[n] = (np.linalg.inv(self.bind[pn] if pn in self.bind else self.rest[p]) @ self.bind[n])[:3, 3]
        self.leg = {}
        hip_w, hip_n = self.wick["UpperLeg.L"][1, 3], j["UpperLeg.L"][1]
        self.k = hip_n / hip_w
        self.reached = []

    def trs(self, source):
        """Node transforms of one source frame -> ours: same rotations, our offsets, feet back on the ground the
        source's feet stood on (two-bone solve), feet hung from the shin instead of trailing behind it."""
        ru, g, node = self.ru, self.g, self.node
        src = g.globals(source)
        out = {i: [v.copy() for v in t] for i, t in source.items()}
        for i, n in zip(self.joint_nodes, self.bones):
            if n in ("Body", "PT.L", "PT.R", "Root"):
                continue
            out[i][0] = self.local[n].copy()
        root_inv = np.linalg.inv(src[node["Root"]])
        was = src[node["Body"]][:3, 3] - self.wick["Body"][:3, 3]
        body = self.j["Body"] + was * self.k
        out[node["Body"]][0] = (root_inv @ np.append(body, 1))[:3]
        for s in SIDES:
            ul, ll, ft = (node[f"{b}.{s}"] for b in ("UpperLeg", "LowerLeg", "Foot"))
            now = g.globals(out)
            foot_turn = ru.rot(src[ft]) @ ru.rot(self.wick[f"Foot.{s}"]).T @ self.q[f"Foot.{s}"].T
            sole_src = src[ft][:3, 3]
            mid = np.array([0.0, 0.0, self.wick["UpperLeg.L"][2, 3]])
            sole = (sole_src - mid) * self.k + mid
            rise = self.j[f"Foot.{s}"] * [0, 1, 0] - [0, 0.023 * self.k, 0]
            ankle = sole + foot_turn @ rise
            hip = now[ul][:3, 3]
            a = np.linalg.norm(self.j[f"LowerLeg.{s}"] - self.j[f"UpperLeg.{s}"])
            b = np.linalg.norm(self.j[f"Foot.{s}"] - self.j[f"LowerLeg.{s}"])
            along = ankle - hip
            reach = np.linalg.norm(along)
            self.reached.append(reach / (a + b))
            reach = min(max(reach, abs(a - b) + 1e-3), (a + b) * 0.9995)
            along = unit(along)
            knee_src = src[ll][:3, 3] - src[ul][:3, 3]
            pole = knee_src - along * (knee_src @ along)
            ahead = ru.rot(src[ul]) @ ru.rot(self.wick[f"UpperLeg.{s}"]).T @ np.array([0, 0, 1.0])
            ahead = unit(ahead - along * (ahead @ along))
            pole = unit(pole + ahead * 0.03) if pole @ ahead > -0.02 else unit(pole)
            c = (a * a + reach * reach - b * b) / (2 * a * reach)
            knee = hip + along * a * c + pole * a * np.sqrt(max(0.0, 1 - c * c))
            ankle = hip + along * reach
            r_up = ru.rot(now[ul])
            r_up = ru.arc(unit(now[ll][:3, 3] - hip), unit(knee - hip)) @ r_up
            r_low = ru.rot(src[ll])
            shin = unit(np.linalg.inv(self.bind[f"LowerLeg.{s}"])[:3, :3] @ (self.j[f"Foot.{s}"] - self.j[f"LowerLeg.{s}"]))
            r_low = ru.arc(r_low @ shin, unit(ankle - knee)) @ r_low
            out[ul][1] = ru.quat(ru.rot(src[node["Body"]]).T @ r_up)
            out[ll][1] = ru.quat(r_up.T @ r_low)
            out[ft][0] = (root_inv @ np.append(ankle, 1))[:3]
        return out

    def skin(self, trs, verts, weights):
        """Linear blend skinning in numpy, for the checks."""
        g = self.g.globals(trs)
        m = np.stack([g[i] @ np.linalg.inv(self.bind[n]) for i, n in zip(self.joint_nodes, self.bones)])
        h = np.concatenate([verts, np.ones((len(verts), 1))], 1)
        return np.einsum("vb,bij,vj->vi", weights, m, h)[:, :3]
