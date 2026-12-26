"""Retargets clips of the Universal Animation Library 1 and 2 (Quaternius, CC0, opengameart.org) onto the
62-joint CharacterArmature family (wick.glb and its cousins), for C-CAST. Needs numpy only; Blender's bundled
python has it:
  blender/4.5/python/bin/python.exe -I tools/retarget_ual.py .cache/ual/UAL1.glb .cache/ual/UAL2.glb
Writes .cache/ual/ual_<group>.json (git-ignored); tools/build_anim.gd turns those into AnimationLibrary files.

Method, per frame and in model space: target rotation = (source pose * source rest^-1) * align * target bind,
where align is the shortest arc laying the target's bind bone direction on the source's rest direction (the
library rests in a T-pose, this family in an A-pose). Feet hang off Root in this rig, not off the shin, so
their position is baked from the shin every frame. The hips are then lowered or raised so the lower foot
stands where the source's lower foot stands."""
import json, os, site, struct, sys
sys.path.append(site.getusersitepackages())  # python -I leaves it out
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ual_grace, ual_hands, ual_walk

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CHARS = os.path.join(ROOT, "assets", "models", "characters")
# one library per bind group (docs/reports/G-ASSETS-CHARS.md)
GROUPS = {"a": "wick.glb", "b": "man_tunic.glb", "c": "traveller_pack.glb"}
# the textured people (tools/build_folk.py) have a library each; `--only a,folk_man` retargets just those
FOLK = ("man", "lad", "broad", "elder", "woman", "crone", "youth", "dead", "bones", "unlaid")
GROUPS |= {f"folk_{n}": f"folk_{n}.glb" for n in FOLK if os.path.exists(os.path.join(CHARS, f"folk_{n}.glb"))}
# the women of the Vale (tools/build_women.py); they have the clips of WOMEN besides, and none of the walking dead's
GROUPS |= {f[:-4]: f for f in sorted(os.listdir(CHARS)) if f.startswith("folk_w_") and f.endswith(".glb")}
# the player's own body; it alone also gets the clips of PLAYER
GROUPS["wanderer"] = "wanderer.glb"
if "--only" in sys.argv:
    GROUPS = {g: f for g, f in GROUPS.items() if g in sys.argv[sys.argv.index("--only") + 1].split(",")}
# `--clips Walk_Slow,Walk_Formal` does those alone and leaves the others in the files as they are
SOME = sys.argv[sys.argv.index("--clips") + 1].split(",") if "--clips" in sys.argv else None
FPS = 30
# out name: (library, [source clips joined end to end], loops)
CLIPS = {
    "Sword_A": (2, ["Sword_Regular_A", "Sword_Regular_A_Rec"], 0), "Sword_B": (2, ["Sword_Regular_B", "Sword_Regular_B_Rec"], 0),
    "Sword_C": (2, ["Sword_Regular_C"], 0), "Sword_Combo": (2, ["Sword_Regular_Combo"], 0), "Sword_Block": (2, ["Sword_Block"], 0),
    "Shield_Idle": (2, ["Idle_Shield_Loop"], 1), "Shield_Break": (2, ["Idle_Shield_Break"], 0), "Shield_Bash": (2, ["Shield_OneShot"], 0),
    "Knockback": (2, ["Hit_Knockback"], 0), "Chop": (2, ["TreeChopping_Loop"], 1), "Throw": (2, ["OverhandThrow"], 0),
    "Zombie_Idle": (2, ["Zombie_Idle_Loop"], 1), "Zombie_Walk": (2, ["Zombie_Walk_Fwd_Loop"], 1), "Zombie_Scratch": (2, ["Zombie_Scratch"], 0),
    "Idle_Lantern": (2, ["Idle_Lantern_Loop"], 1), "Fold_Arms": (2, ["Idle_FoldArms_Loop"], 1), "Lean_Rail": (2, ["Idle_Rail_Loop"], 1),
    "Shake_Head": (2, ["Idle_No_Loop"], 1), "Nod": (2, ["Yes"], 0), "Harvest": (2, ["Farm_Harvest"], 1), "Plant": (2, ["Farm_PlantSeed"], 1),
    "Carry_Walk": (2, ["Walk_Carry_Loop"], 1), "Drink": (2, ["Consume"], 0), "Rise": (2, ["LayToIdle"], 0),
    "Sword_Over": (1, ["Sword_Attack"], 0), "Sword_Idle": (1, ["Sword_Idle"], 1), "Stand": (1, ["Idle_Loop"], 1),
    "Talk": (1, ["Idle_Talking_Loop"], 1), "Idle_Torch": (1, ["Idle_Torch_Loop"], 1), "Sit": (1, ["Sitting_Idle_Loop"], 1),
    "Sit_Talk": (1, ["Sitting_Talking_Loop"], 1), "Walk_Slow": (1, ["Walk_Loop"], 1), "Walk_Formal": (1, ["Walk_Formal_Loop"], 1),
    "Jog": (1, ["Jog_Fwd_Loop"], 1), "Sprint": (1, ["Sprint_Loop"], 1), "Swim": (1, ["Swim_Fwd_Loop"], 1), "Swim_Idle": (1, ["Swim_Idle_Loop"], 1),
    "Fall_Dead": (1, ["Death01"], 0), "Crouch": (1, ["Crouch_Idle_Loop"], 1), "Kneel_Work": (1, ["Fixing_Kneeling"], 1),
    "Push": (1, ["Push_Loop"], 1), "Hit_Chest": (1, ["Hit_Chest"], 0), "Hit_Head": (1, ["Hit_Head"], 0),
}
PLAYER = {
    "Roll": (1, ["Roll"], 0), "Jump_Start": (1, ["Jump_Start"], 0), "Jump_Air": (1, ["Jump_Loop"], 1), "Jump_Land": (1, ["Jump_Land"], 0),
    "Jab": (1, ["Punch_Jab"], 0), "Cross": (1, ["Punch_Cross"], 0), "Take": (1, ["PickUp_Table"], 0), "Use": (1, ["Interact"], 0),
}
WOMEN = {
    "Dance": (1, ["Dance_Loop"], 1), "Sit_Down": (1, ["Sitting_Enter"], 0), "Sit_Up": (1, ["Sitting_Exit"], 0), "Take": (1, ["PickUp_Table"], 0),
    "Use": (1, ["Interact"], 0), "Water": (2, ["Farm_Watering"], 0), "Call": (2, ["Idle_Rail_Call"], 0),
    **{n: (1, ["Idle_Loop"], 1) for n in ual_grace.MORE},
}
FINGERS = {"Index": "index", "Middle": "middle", "Ring": "ring", "Pinky": "pinky"}
LIMP = (*FINGERS, "Thumb")


def clips_of(group):
    if group.startswith("folk_w_"):
        return {n: c for n, c in CLIPS.items() if not n.startswith("Zombie")} | WOMEN
    return CLIPS | (PLAYER if group == "wanderer" else {})


def bone_map(lib):
    one = lib == 1
    m = {"Body": "DEF-hips" if one else "pelvis", "Hips": "DEF-hips" if one else "pelvis",
         "Abdomen": "DEF-spine.001" if one else "spine_01", "Torso": "DEF-spine.002" if one else "spine_02",
         "Chest": "DEF-spine.003" if one else "spine_03", "Neck": "DEF-neck" if one else "neck_01", "Head": "DEF-head" if one else "Head"}
    for s in "LR":
        l = s.lower()
        limb = {"Shoulder": ("shoulder", "clavicle"), "UpperArm": ("upper_arm", "upperarm"), "LowerArm": ("forearm", "lowerarm"),
                "Wrist": ("hand", "hand"), "UpperLeg": ("thigh", "thigh"), "LowerLeg": ("shin", "calf"), "Foot": ("foot", "foot")}
        for t, (a, b) in limb.items():
            m[f"{t}.{s}"] = f"DEF-{a}.{s}" if one else f"{b}_{l}"
        for t, f in FINGERS.items():
            for k in (1, 2, 3):
                m[f"{t}{k + 1}.{s}"] = f"DEF-f_{f}.0{k}.{s}" if one else f"{f}_0{k}_{l}"
        for k in (1, 2, 3):
            m[f"Thumb{k}.{s}"] = f"DEF-thumb.0{k}.{s}" if one else f"thumb_0{k}_{l}"
    return m


# Bone directions used by the alignment: bone -> the joint it points at (target names, source by the map).
AIM = {"UpperArm": "LowerArm", "LowerArm": "Wrist", "Wrist": "Middle2", "UpperLeg": "LowerLeg", "LowerLeg": "Foot"}


class Glb:
    def __init__(self, path):
        b = open(path, "rb").read()
        n = struct.unpack("<I", b[12:16])[0]
        self.j, self.b, self.cache = json.loads(b[20:20 + n]), b[28 + n:], {}
        self.names = {x.get("name"): i for i, x in enumerate(self.j["nodes"])}
        self.parent = {c: i for i, x in enumerate(self.j["nodes"]) for c in x.get("children", [])}
        self.order, todo = [], list(self.j["scenes"][0]["nodes"])
        while todo:
            i = todo.pop(0)
            self.order.append(i)
            todo += self.j["nodes"][i].get("children", [])

    def acc(self, i):
        if i not in self.cache:
            a = self.j["accessors"][i]
            v = self.j["bufferViews"][a["bufferView"]]
            c = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
            assert a["componentType"] == 5126 and v.get("byteStride", 4 * c) == 4 * c
            self.cache[i] = np.frombuffer(self.b, "<f4", a["count"] * c, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, c).astype(float)
        return self.cache[i]

    def rest(self):
        return {i: [np.array(n.get("translation", [0, 0, 0]), float), np.array(n.get("rotation", [0, 0, 0, 1]), float), np.array(n.get("scale", [1, 1, 1]), float)]
                for i, n in enumerate(self.j["nodes"])}

    def globals(self, trs):
        g = {}
        for i in self.order:
            m = mat(*trs[i])
            g[i] = g[self.parent[i]] @ m if i in self.parent else m
        return g

    def clip(self, name):
        return next(a for a in self.j["animations"] if a["name"] == name)

    def length(self, clip):
        return max(self.acc(s["input"])[-1, 0] for s in clip["samplers"])

    def sample(self, clip, t):
        trs = self.rest()
        for c in clip["channels"]:
            s = clip["samplers"][c["sampler"]]
            k_in, v = self.acc(s["input"])[:, 0], self.acc(s["output"])
            if len(k_in) == 1:
                out = v[0]
            else:
                k = min(max(int(np.searchsorted(k_in, t)), 1), len(k_in) - 1)
                f = float(np.clip((t - k_in[k - 1]) / max(k_in[k] - k_in[k - 1], 1e-9), 0, 1))
                a, b = v[k - 1], v[k]
                if c["target"]["path"] == "rotation" and a @ b < 0:
                    b = -b
                out = a * (1 - f) + b * f
            trs[c["target"]["node"]][{"translation": 0, "rotation": 1, "scale": 2}[c["target"]["path"]]] = out
        return trs


def mat(t, q, s):
    x, y, z, w = q / np.linalg.norm(q)
    m = np.eye(4)
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * s
    m[:3, 3] = t
    return m


def rot(m):
    return m[:3, :3] / np.linalg.norm(m[:3, :3], axis=0)


def quat(r):
    k = np.array([[r[0, 0] - r[1, 1] - r[2, 2], 0, 0, 0], [r[0, 1] + r[1, 0], r[1, 1] - r[0, 0] - r[2, 2], 0, 0],
                  [r[0, 2] + r[2, 0], r[1, 2] + r[2, 1], r[2, 2] - r[0, 0] - r[1, 1], 0],
                  [r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1], r[0, 0] + r[1, 1] + r[2, 2]]]) / 3
    w, v = np.linalg.eigh(k)
    return v[:, -1]


def arc(a, b):
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    v, c = np.cross(a, b), a @ b
    k = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def retarget(group, lib_id, lib, tgt, bind, joints):
    names = {v: k for k, v in tgt.names.items()}
    m = {t: s for t, s in bone_map(lib_id).items() if t in tgt.names and s in lib.names}
    src = lib.globals(lib.rest())
    pos_t, pos_s = lambda n: bind[tgt.names[n]][:3, 3], lambda n: src[lib.names[m[n]]][:3, 3]
    offset = {}
    for t, s in m.items():
        base, _, side = t.partition(".")
        aim = AIM.get(base)
        a = np.eye(3)
        if aim and f"{aim}.{side}" in m:
            to = f"{aim}.{side}"
            a = arc(pos_t(to) - pos_t(t), pos_s(to) - pos_s(t))
        elif base[:-1] in FINGERS or base in ("Thumb1", "Thumb2", "Thumb3"):
            a = arc(pos_t(f"Middle2.{side}") - pos_t(f"Wrist.{side}"), pos_s(f"Middle2.{side}") - pos_s(f"Wrist.{side}"))
        offset[t] = rot(src[lib.names[s]]).T @ a @ rot(bind[tgt.names[t]])
    foot_t = {s: np.linalg.inv(bind[tgt.names[f"LowerLeg.{s}"]]) @ bind[tgt.names[f"Foot.{s}"]] for s in "LR"}
    leg = lambda g, h, f: abs(g[h][1, 3] - g[f][1, 3])
    ratio = leg(bind, tgt.names["UpperLeg.L"], tgt.names["Foot.L"]) / leg(src, lib.names[m["UpperLeg.L"]], lib.names[m["Foot.L"]])
    woman = ual_grace.Rig(tgt, bind, foot_t) if group.startswith("folk_w_") else None
    if woman:
        woman.tips = ual_hands.tips(tgt, bind)
        woman.open = ual_hands.OPEN.get(group, {})
    out = {}
    for name, (which, parts, loop) in clips_of(group).items():
        if which != lib_id or (SOME and name not in SOME):
            continue
        frames = []
        for part in parts:
            clip = lib.clip(part)
            n = max(2, int(round(lib.length(clip) * FPS)) + 1)
            frames += [(clip, lib.length(clip) * k / (n - 1)) for k in range(1 if frames else 0, n)]
        tracks = {names[i]: [] for i in joints}
        spots = {names[i]: [] for i in joints}
        poses = []
        for clip, t in frames:
            gs = lib.globals(lib.sample(clip, t))
            drift = gs[lib.names["root"]][:3, 3] * np.array([1, 0, 1])
            for settle in (0, 1):
                g = {}
                for i in tgt.order:
                    if i not in bind_all[group]:
                        g[i] = bind_nodes[group][i]
                        continue
                    n = names[i]
                    p = tgt.parent[i]
                    local = np.linalg.inv(bind[p] if p in bind else bind_nodes[group][p]) @ bind[i]
                    x = g[p] @ local
                    if n in m:
                        scale = np.linalg.norm(x[:3, :3], axis=0)
                        x[:3, :3] = rot(gs[lib.names[m[n]]]) @ offset[n] * scale
                    if n == "Body":
                        d = (gs[lib.names[m[n]]][:3, 3] - drift - src[lib.names[m[n]]][:3, 3]) * ratio
                        # a clip that walks away from its root is held near it: the game moves the body
                        d[0], d[2] = np.tanh(d[0] / 0.2) * 0.2, np.tanh(d[2] / 0.2) * 0.2
                        x[:3, 3] = bind[i][:3, 3] + d + (np.array([0, lift, 0]) if settle else 0)
                    g[i] = x
                for s in "LR":
                    i = tgt.names[f"Foot.{s}"]
                    g[i][:3, 3] = (g[tgt.names[f"LowerLeg.{s}"]] @ foot_t[s])[:3, 3]
                if not settle:
                    want = {s: (gs[lib.names[m[f"Foot.{s}"]]][1, 3] - src[lib.names[m[f"Foot.{s}"]]][1, 3]) * ratio + bind[tgt.names[f"Foot.{s}"]][1, 3] for s in "LR"}
                    low = min("LR", key=lambda s: want[s])
                    lift = want[low] - g[tgt.names[f"Foot.{low}"]][1, 3]
            if woman:
                woman.pose(g, name, t)
            poses.append(g)
        speed = None
        if woman and name in ual_walk.WALKS:  # a walk is set right as a whole; it ends as it began
            speed = ual_walk.upright(woman, bind, poses[:-1], name, FPS)
            poses[-1] = poses[0]
        if woman:
            ual_hands.finish(woman, poses[:-1] if poses[-1] is poses[0] else poses, name)
        for g in poses:
            for i in joints:
                local = np.linalg.inv(g[tgt.parent[i]]) @ g[i]
                q = quat(rot(local))
                if woman and name in ual_grace.OPEN and name not in ual_hands.SHAPE and names[i][:-3] in LIMP:  # a hand at rest, not a fist
                    flat = quat(rot(np.linalg.inv(bind[tgt.parent[i]]) @ bind[i]))
                    q = q * 0.22 + flat * (0.78 if flat @ q > 0 else -0.78)
                    q /= np.linalg.norm(q)
                hist = tracks[names[i]]
                if hist and np.dot(hist[-1], q) < 0:
                    q = -q
                hist.append([round(float(v), 5) for v in q])
                spots[names[i]].append([round(float(v), 7) for v in local[:3, 3]])
        moving = {n: p for n, p in spots.items() if n in ("Body", "Foot.L", "Foot.R")}
        out[name] = {"fps": FPS, "loop": loop, "length": round((len(frames) - 1) / FPS, 4), "rot": tracks, "pos": moving}
        if speed:
            out[name]["mps"] = round(speed, 3)  # metres a second at which her feet stand still
    return out


if __name__ == "__main__":
    libs = {1: Glb(sys.argv[1]), 2: Glb(sys.argv[2])}
    os.makedirs(os.path.join(ROOT, ".cache", "ual"), exist_ok=True)
    bind_all, bind_nodes = {}, {}
    for group, file in GROUPS.items():
        tgt = Glb(os.path.join(CHARS, file))
        skin = tgt.j["skins"][0]
        bind_nodes[group] = tgt.globals(tgt.rest())
        mesh_node = next(i for i, n in enumerate(tgt.j["nodes"]) if n.get("skin") == 0)
        arm = bind_nodes[group][tgt.names["CharacterArmature"]]
        ibm = tgt.acc(skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1)
        # every mesh node carries the armature's own transform, so mesh space times it is model space
        bind = {j: arm @ np.linalg.inv(ibm[k]) for k, j in enumerate(skin["joints"])}
        bind_all[group] = bind
        path = os.path.join(ROOT, ".cache", "ual", f"ual_{group}.json")
        data = json.load(open(path)) if SOME else {}
        for lib_id, lib in libs.items():
            data.update(retarget(group, lib_id, lib, tgt, bind, [j for j in skin["joints"]]))
        json.dump(data, open(path, "w"), separators=(",", ":"))
        print(group, file, len(data), "clips", os.path.getsize(path) // 1024, "KB", {n: bind[tgt.names[n]][:3, 3].round(2).tolist() for n in ("UpperArm.L", "Wrist.L", "Foot.L", "Head")})
