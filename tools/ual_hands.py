"""The hands of the women at rest, and the turn of chest and head as they walk (W35). tools/retarget_ual.py calls finish() on the
finished frames of a clip; each is {joint: 4x4 in model space}. Legs, hips and waist are left as they are."""
import numpy as np
from ual_grace import about, arc, rot

WALKS = ("Walk_Slow", "Walk_Formal")
HANG = (*WALKS, "Stand")  # the arms hang: hand and forearm in one line, the palm to the thigh
SHAPE = (*HANG, "Talk", "Nod", "Shake_Head", "Stand_Hands", "Stand_Hip", "Stand_Basket")
# bend of the three joints of each finger from the line of the palm, degrees; and where each lies across the hand, + = to the thumb
CURL = {"Index": (16, 26, 15), "Middle": (20, 29, 17), "Ring": (23, 31, 18), "Pinky": (25, 32, 18)}
LIE = {"Index": -6.0, "Middle": -2.0, "Ring": 3.0, "Pinky": 9.0}
# the thumb's three bones: along the fingers, across to the thumb's side, to the palm
THUMB = ((0.80, 0.42, 0.42), (0.93, 0.14, 0.34), (0.95, -0.05, 0.31))
LINE = 6          # degrees the hand stays ahead of the line of the forearm
TURN, LOOK = 4.0, 1.5   # degrees the chest turns more to either side; what of the head follows
# degrees an arm is opened from the shoulder, left and right, so that the hand hangs beside her hip and not in it: measured on
# the bare mesh of each body, to 4 mm of air at the nearest moment of the clip
OPEN = {
    "folk_w_elder": {"Stand": (4.5, 0.0), "Walk_Slow": (1.0, 1.0), "Stand_Hip": (6.5, 0.0)},
    "folk_w_hourglass": {"Stand": (3.5, 0.0), "Stand_Hip": (5.5, 0.0)},
    "folk_w_hunter": {"Stand": (1.0, 0.0), "Stand_Hip": (2.5, 0.0)},
    "folk_w_matron": {"Stand": (6.0, 1.0), "Walk_Slow": (2.0, 2.0), "Stand_Hip": (7.0, 0.0), "Stand_Basket": (0.0, 1.0)},
    "folk_w_middle": {"Stand": (4.0, 0.0), "Stand_Hip": (6.0, 0.0)},
    "folk_w_petite": {"Stand": (2.5, 0.0), "Stand_Hip": (4.5, 0.0)},
    "folk_w_round": {"Stand": (5.0, 0.5), "Walk_Slow": (0.5, 0.5), "Stand_Hip": (6.0, 0.0), "Stand_Basket": (0.0, 0.5)},
    "folk_w_slim": {"Stand": (2.0, 0.0), "Stand_Hip": (3.5, 0.0)},
    "folk_w_smith": {"Stand_Hip": (2.5, 0.0)},
    "folk_w_tall": {"Stand": (2.0, 0.0), "Stand_Hip": (3.5, 0.0)},
}
Y = np.array([0, 1.0, 0])


def unit(v):
    return v / np.linalg.norm(v)


def frame(ix, g, s):
    """Along the fingers, to the palm's side (the way they close), to the thumb's side."""
    at = lambda n: g[ix[f"{n}.{s}"]][:3, 3]
    along = unit(at("Middle2") - at("Wrist"))
    palm = unit(np.cross(along, at("Index2") - at("Pinky2"))) * (1 if s == "L" else -1)
    side = np.cross(palm, along) * (1 if s == "L" else -1)
    return along, palm, side


def fingers(rig, g, s, share=1.0):
    """Lays the fingers together, softly bent, and the thumb beside the first of them. Only bones of the fingers move."""
    ix = rig.ix
    along, palm, side = frame(ix, g, s)

    def lay(bone, now, want):
        r = arc(now, want)
        a = np.arccos(np.clip((np.trace(r) - 1) / 2, -1, 1))
        if a > 1e-5:
            rig.move(g, bone, g[ix[bone]][:3, 3].copy(), about(np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]]), a * share))

    ends = lambda b: g[ix[b]] @ np.append(rig.tips[b], 1)
    for f, bends in CURL.items():
        lie = np.radians(LIE[f])
        flat, a = along * np.cos(lie) + side * np.sin(lie), 0
        for k, bend in zip((2, 3, 4), bends):
            a += np.radians(bend)
            bone = f"{f}{k}.{s}"
            lay(bone, ends(bone)[:3] - g[ix[bone]][:3, 3], flat * np.cos(a) + palm * np.sin(a))
    for k, (x, y, z) in enumerate(THUMB, 1):
        bone = f"Thumb{k}.{s}"
        lay(bone, ends(bone)[:3] - g[ix[bone]][:3, 3], along * x + side * y + palm * z)


def tips(tgt, bind):
    """Where each bone of a finger ends, in its own space: at the next joint, or at the node <bone>_end."""
    ix, rest, out = tgt.names, tgt.globals(tgt.rest()), {}
    for s in "LR":
        for f, last in (("Index", 4), ("Middle", 4), ("Ring", 4), ("Pinky", 4), ("Thumb", 3)):
            for k in range(1, last + 1):
                b = f"{f}{k}.{s}"
                if k < last:
                    out[b] = (np.linalg.inv(bind[ix[b]]) @ bind[ix[f"{f}{k + 1}.{s}"]])[:3, 3]
                else:
                    out[b] = (np.linalg.inv(rest[ix[b]]) @ rest[ix[b + "_end"]])[:3, 3]
    return out


def wrist(rig, g, s):
    """The hand hangs in the line of the forearm, a little ahead of it, the palm to the thigh."""
    ix, sign = rig.ix, 1 if s == "L" else -1
    w = g[ix[f"Wrist.{s}"]][:3, 3].copy()
    fore = unit(w - g[ix[f"LowerArm.{s}"]][:3, 3])
    along = frame(ix, g, s)[0]
    want = about(np.array([1.0, 0, 0]), -np.radians(LINE)) @ fore
    rig.move(g, f"Wrist.{s}", w, arc(along, want))
    along, palm, _ = frame(ix, g, s)
    to = np.array([-sign, 0, -0.15])
    to = unit(to - along * (to @ along))
    a = np.arctan2(np.cross(palm, to) @ along, palm @ to)
    rig.move(g, f"Wrist.{s}", w, about(along, a))
    e, h = twist(rig, g, "UpperArm", "LowerArm", "Wrist", s), twist(rig, g, "LowerArm", "Wrist", "Middle2", s)
    j = ix[f"LowerArm.{s}"]  # elbow and wrist share the turn; the hand stays where it is
    g[j][:3, :3] = about(fore, (h - e) / 2) @ g[j][:3, :3]


def twist(rig, g, up, low, tip, s):
    """How far the joint `low` is turned about its own length against the way she was made, radians."""
    i, j, k = (rig.ix[f"{x}.{s}"] for x in (up, low, tip))
    b = rig.made
    own = unit(rot(b[j]).T @ (b[k][:3, 3] - b[j][:3, 3]))
    r = (rot(b[i]).T @ rot(b[j])).T @ rot(g[i]).T @ rot(g[j])
    v = np.array([r[2, 1] - r[1, 2], r[0, 2] - r[2, 0], r[1, 0] - r[0, 1]])  # 2 sin(angle) * axis
    return 2 * np.arctan2(v @ own, 1 + np.trace(r))


def turn(rig, frames):
    """The chest goes with the arms, against the leading foot; arms and shoulders ride on it. After ual_walk.arms()."""
    ix = rig.ix
    ahead = np.array([g[ix["Foot.L"]][2, 3] - g[ix["Foot.R"]][2, 3] for g in frames])
    n = len(frames)
    k = np.arange(n) * 2 * np.pi / n  # its first wave alone: one even turn a round
    c, d = 2 * (ahead @ np.cos(k)) / n, 2 * (ahead @ np.sin(k)) / n
    way = (c * np.cos(k) + d * np.sin(k)) / np.hypot(c, d)
    for g, w in zip(frames, way):
        for bone in ("Torso", "Chest"):
            rig.move(g, bone, g[ix[bone]][:3, 3].copy(), about(Y, np.radians(TURN * w / 2)))
        rig.move(g, "Neck", g[ix["Neck"]][:3, 3].copy(), about(Y, np.radians((LOOK - TURN) * w)))


def finish(rig, frames, name):
    """`frames`: each moment once, so a round without its end."""
    if name in WALKS:
        turn(rig, frames)
    if name in SHAPE:
        by = rig.open.get(name, (0, 0))
        for g in frames:
            for s, wide in zip("LR", by):
                if wide:
                    rig.move(g, f"UpperArm.{s}", g[rig.ix[f"UpperArm.{s}"]][:3, 3].copy(), about(np.array([0, 0, 1.0]), np.radians(wide if s == "L" else -wide)))
                if name in HANG:
                    wrist(rig, g, s)
                fingers(rig, g, s)
