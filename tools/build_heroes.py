"""Builds the women who are seen close (W23-A, docs/BRIEF_W26.md): the realistic woman of Blender's Human Base Meshes (CC0) with a
face of her own, laid over one of the ten bodies of build_women.py, so that its skeleton, its clips and every piece of the
wardrobes fit her. scripts/systems/hero.gd puts her in place of the plain skin, face and hair when somebody stands near.

    python -I tools/fetch_humans.py                       the data, once (and tools/humans/read_base_mesh.py inside Blender)
    python -I tools/build_heroes.py [--only aurora,...]   assets/models/heroes/<id>.glb
        --part face    <id>.glb alone (skin, face, eyes, jewels), --part hair    <id>_hair.glb alone
    python -I tools/build_heroes.py --sheets              assets/textures/heroes/*: one set for all of them
    python -I tools/build_heroes.py --credit              their rows in the asset manifest

What is written: H_Head (blend shapes blink, smile, surprise, sad, talk), H_Skin, H_Arms, H_Legs, H_Waist, H_Eyes, H_Lashes, H_Hair*.
    UV2      H_Head: place in the sheet of brows      H_Hair: x how dense, y which layer
    CUSTOM0  the resting place in metres as the clothes have it, and the baked light; of an eye the shade of its lids
"""
import hashlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import build_women as bw  # noqa: E402  (first: it finds tools/humans)
import build_humans as bh  # noqa: E402
import build_modern as bm  # noqa: E402
import numpy as np  # noqa: E402

import geom  # noqa: E402
import heroine  # noqa: E402
import hero_skin as skin  # noqa: E402
import mh  # noqa: E402
import paint  # noqa: E402
import realistic  # noqa: E402
import rig as rigs  # noqa: E402
import women  # noqa: E402
from types import SimpleNamespace as Bag  # noqa: E402

DEST = os.path.join(bh.ROOT, "assets", "models", "heroes")
SHEETS = os.path.join(bh.ROOT, "assets", "textures", "heroes")
DUMMIES = os.path.join(bh.ROOT, ".cache", "heroes")  # her surface for whoever cuts cloth on it
TEXTURE = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode=2
compress/high_quality=true
compress/normal_map=%d
mipmaps/generate=true
process/fix_alpha_border=false
detect_3d/compress_to=0
"""
MOODS = ("blink", "smile", "surprise", "sad", "talk", "breath", "look_up", "look_down")
FEW = {"H_Head": 21500, "H_Legs": 8600, "H_Skin": 9800}
# the same skin from 4 to 12 m (it blinks, smiles and talks) and beyond (it does not)
LEVELS = {"B": ({"H_Head": 6200, "H_Skin": 3300, "H_Arms": 800, "H_Legs": 3000, "H_Waist": 800}, ("blink", "smile", "talk")),
          "C": ({"H_Head": 1300, "H_Skin": 900, "H_Arms": 260, "H_Legs": 640, "H_Waist": 200, "H_Eyes": 220}, ())}
GAZE = {"look_up": (-13, 0), "look_down": (15, 0), "look_left": (0, 17), "look_right": (0, -17)}  # degrees an eyeball turns


class Writer(bw.Writer):
    def mesh(self, name, surfaces):
        k = super().mesh(name, surfaces)
        if surfaces[0]["faces"]:
            self.meshes[k]["extras"]["targetNames"] = list(surfaces[0].get("names") or MOODS)
        return k


def figure(base, model, rig, name):
    body, own, frame, _cloth, form = women.figure(base, rig.bones, bw.BOOK["bodies"]["folk_w_" + name], model)
    v, _ = frame.back(body.verts[:13380], np.zeros((13380, 3)))
    tris = mh.fan(base.body)[0]
    return Bag(own=own, frame=frame, form=form, target={"v": v, "tris": tris, "w": body.weights[:13380], "bones": list(rig.bones), "own": own})


def pieces(her, plan, bones):
    """Her skin as the glb wants it: one vertex for every place and point of a sheet. -> {name: bag}"""
    w, m, head = her.woman, her.mesh, her.head
    uv, on = skin.laid(m, her.part, plan)
    normals = m.normals(w.v)
    face_ways = {n: d for n, d in her.moods.items()}
    turned = {n: m.normals(w.v + d) - normals for n, d in face_ways.items()}
    out = {}
    for name, sheet, show in (("H_Head", "head", her.show["Skin"]), ("H_Skin", "body", her.show["Skin"]), ("H_Arms", "body", her.show["Arms"]), ("H_Legs", "body", her.show["Legs"]), ("H_Waist", "body", her.show["Waist"])):
        t = np.nonzero(show & (on[m.face_of] == (sheet == "head")))[0]
        c = m.corners[t]
        key = np.round(np.concatenate([m.vi[c.ravel()][:, None], uv[c.ravel()] * 16384], 1)).astype(np.int64)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        at = c.ravel()[first]
        k = m.vi[at]
        p = Bag(verts=w.v[k], normals=normals[k], uvs=uv[at], tris=inv.reshape(-1, 3), weights=w.w[k], uv2=np.zeros((len(k), 2)), faces=[], kind="Hero_" + sheet, place=k)
        if sheet == "head":
            x0, x1, y0, y1 = skin.BOX
            q = head.p[k]
            p.uv2 = np.stack([(np.abs(q[:, 0]) - x0) / (x1 - x0), (y1 - q[:, 1]) / (y1 - y0)], 1)
            other = np.ones(len(m.v), bool)
            of_face = np.zeros(len(at), bool)
            of_face[:] = np.repeat(her.part, m.total)[at] == "face"
            p.uv2[q[:, 2] < -45] = [2, 5]  # on both ways out of the sheet, so that no triangle runs across it
            p.uv2[~of_face] = [-1, 5]
            p.near = q
            p.lids = np.repeat(her.part, m.total)[at] == "lids"
            p.uv2[p.lids] = [-2, 5]
            p.faces = [(face_ways[n][k], turned[n][k]) for n in MOODS]
        if name in FEW:  # feet, hands and the head under the hair are finer than anybody can see
            fine = np.ones(len(k)) if sheet == "body" else skin.ease(-75, -45, head.p[k, 2]) * skin.ease(-125, -108, head.p[k, 1]) * skin.ease(66, 50, head.p[k, 1])
            foot = w.w[k][:, [w.ix[n] for n in ("Foot.L", "Foot.R", "PT.L", "PT.R")]].sum(1)
            side = np.sort(k[p.tris[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)], axis=1)
            pair, often = np.unique(side, axis=0, return_counts=True)
            guard = np.where(np.isin(k, pair[often == 1]), 1e9, fine * (1 - foot))  # where it meets the next piece both keep every point, or a slit opens between them
            tris = geom.thin_out(p.verts, p.normals, p.uvs, p.tris, FEW[name], k, guard)
            kept, inv = np.unique(tris, return_inverse=True)
            p.tris = inv.reshape(-1, 3)
            for x in ("verts", "normals", "uvs", "weights", "uv2", "place"):
                setattr(p, x, getattr(p, x)[kept])
            p.faces = [(a[kept], b[kept]) for a, b in p.faces]
            if sheet == "head":
                p.lids, p.near = p.lids[kept], p.near[kept]
        out[name] = p
    return out


def lighter(got, lit):
    """Fewer triangles for further off: vertices of the near ones, so sheets, weights, shapes and baked light stay true."""
    out = {}
    for name, p in list(got.items()):
        for level, (few, moods) in LEVELS.items():
            if name not in few:
                continue
            place = np.unique(p.place if hasattr(p, "place") else p.verts.round(6), axis=0, return_inverse=True)[1].ravel()
            side = np.sort(place[p.tris[:, [0, 1, 1, 2, 2, 0]].reshape(-1, 2)], axis=1)
            pair, often = np.unique(side, axis=0, return_counts=True)
            rim = np.isin(place, pair[often == 1])  # where one piece meets the next neither gives way
            guard = np.zeros(len(place))
            if name == "H_Head":  # eyes, nose and mouth hold their lines longest
                near = np.stack([np.linalg.norm(p.near - k, axis=1) for k in ([32, 0, 0], [-32, 0, 0], [0, -66, 14], [0, -32, 20])], 1).min(1)
                guard = np.exp(-(near / 26.0) ** 2) * (0.5 if level == "B" else 0.15)
            guard[rim] = 1e9 if name in ("H_Head", "H_Skin") else guard[rim]
            tris = geom.thin_out(p.verts, p.normals, p.uvs, p.tris, few[name], place, guard)
            kept, inv = np.unique(tris, return_inverse=True)
            faces = [p.faces[MOODS.index(m)] for m in moods] if p.faces else []
            out[name + level] = Bag(verts=p.verts[kept], normals=p.normals[kept], uvs=p.uvs[kept], tris=inv.reshape(-1, 3), weights=p.weights[kept], uv2=p.uv2[kept],
                                    faces=[(a[kept], b[kept]) for a, b in faces], names=moods, kind=p.kind, light=(p.light if hasattr(p, "light") else lit[name])[kept])
    return out


def eyes(her, bones, centred=False):
    v, tris, uv = heroine.ball(17, 32)
    if centred:  # the iris stands in the middle of the open lids, not of the ball
        x = her.face[(np.abs(her.head.lid - 1) < 0.01) & (her.face[:, 0] > 0), 0]
        a = np.arcsin(np.clip(((x.min() + x.max()) / 2 - her.eye[0]) / heroine.BALL, -0.2, 0.2)) * 0.85 + np.radians(3)  # the inner corner is not white
        v = v @ np.array([[np.cos(a), 0, -np.sin(a)], [0, 1, 0], [np.sin(a), 0, np.cos(a)]])
        print("  eyes turned outward by", np.degrees(a).round(1), "degrees")
    n = geom.smooth_normals(v, tris)
    rim = her.face[(np.abs(her.head.lid - 1) < 0.01) & (her.face[:, 0] > 0)] - her.eye
    d = np.linalg.norm(v[:, None] - rim[None], axis=2)
    above = rim[None, :, 1] > np.interp(v[:, None, 0], [rim[:, 0].min(), rim[:, 0].max()], [rim[np.argmin(rim[:, 0]), 1], rim[np.argmax(rim[:, 0]), 1]])
    top, low = np.where(above, d, 99).min(1), np.where(~above, d, 99).min(1)
    light = 1 - 0.78 * np.exp(-(top / 3.1) ** 2) - 0.30 * np.exp(-(low / 1.3) ** 2)
    end = rim[np.argmax(rim[:, 0])]  # the outer corner lies deep under the lids
    light = light * (1 - 0.82 * np.exp(-(np.linalg.norm(v - end, axis=1) / 6.0) ** 2))
    heads = np.zeros((2 * len(v), len(bones)))
    heads[:, bones.index("Head")] = 1
    # the corners look a little outward, as eyes at rest do
    place = lambda s: her.place(v * [s, 1, 1] + her.eye * [s, 1, 1])
    p = Bag(verts=np.concatenate([place(1), place(-1)]), normals=np.concatenate([n, n * [-1, 1, 1]]), uvs=np.concatenate([uv, uv * [-1, 1]]),
            tris=np.concatenate([tris, tris[:, ::-1] + len(v)]), weights=heads, uv2=np.zeros((2 * len(v), 2)), faces=[], kind="Hero_eye", light=np.concatenate([light, light]))
    p.uv2[len(v):, 0] = 1
    p.names, both = list(GAZE), np.concatenate([v, v * [-1, 1, 1]])
    for pitch, yaw in np.radians(list(GAZE.values())):
        turn = np.array([[np.cos(yaw), 0, np.sin(yaw)], [0, 1, 0], [-np.sin(yaw), 0, np.cos(yaw)]]) @ np.array([[1, 0, 0], [0, np.cos(pitch), -np.sin(pitch)], [0, np.sin(pitch), np.cos(pitch)]])
        p.faces.append(((both @ turn.T - both) * 1e-3 * realistic.HEAD, p.normals @ turn.T - p.normals))
    if her.who in heroine.face_fit.FORMS:  # a lid goes its way in a straight line: half closed it would cut into the ball, so that gives way
        p.names.append("blink")
        p.faces.append((np.tile([0, 0, -heroine.GIVES * 1e-3 * realistic.HEAD], (len(both), 1)), p.normals * 0))
    return p


def teeth(her, bones):
    v, tris, uv, jaw = heroine.mouth(her.head, her.face)
    n = geom.smooth_normals(v, tris)
    heads = np.zeros((len(v), len(bones)))
    heads[:, bones.index("Head")] = 1
    front = v[:, 2].max()
    light = np.clip(1.0 - (front - v[:, 2]) / 34, 0.10, 1) * np.where(uv[:, 0] > 0.5, 0.7, 1.0)
    way = {"surprise": 3.5, "talk": 5.0, "breath": 0.7}
    faces = [(heroine.jaw_drop(v, way.get(m, 0.0)) * jaw[:, None] * 1e-3 * realistic.HEAD, n * 0) for m in MOODS]
    return Bag(verts=her.place(v), normals=n, uvs=uv, tris=tris, weights=heads, uv2=np.zeros((len(v), 2)), faces=faces, kind="Hero_mouth", light=light)


def spun(profile, at, sides=12):
    """A shape turned about its upright axis: profile rows of (radius, height) in mm, from top to bottom. -> points, normals, uv, triangles"""
    p = np.asarray(profile, float)
    a = np.linspace(0, 2 * np.pi, sides + 1)
    v = np.stack([p[:, :1] * np.cos(a), np.repeat(p[:, 1:], sides + 1, 1), p[:, :1] * np.sin(a)], -1)
    slope = np.gradient(p, axis=0)
    n = realistic.unit(np.stack([-slope[:, 1:] * np.cos(a), np.repeat(slope[:, :1], sides + 1, 1), -slope[:, 1:] * np.sin(a)], -1) + 1e-9)
    i = (np.arange(len(p) - 1)[:, None] * (sides + 1) + np.arange(sides)[None]).ravel()
    tris = np.concatenate([np.stack([i, i + 1, i + sides + 2], 1), np.stack([i, i + sides + 2, i + sides + 1], 1)])
    uv = np.stack(np.broadcast_arrays(a[None] / 6.283, np.linspace(0, 1, len(p))[:, None]), -1)
    return v.reshape(-1, 3) + at, n.reshape(-1, 3), uv.reshape(-1, 2), tris


def pearl(r, at, sides=6, rows=4):
    a = np.linspace(0, np.pi, rows)
    return spun(np.stack([r * np.sin(a), r * np.cos(a)], 1), at, sides)


def joined(her, bones, parts, kind, light=1.0):
    at, got = 0, [[], [], [], []]
    for v, n, uv, tris in parts:
        for k, x in enumerate((v, n, uv, tris + at)):
            got[k].append(x)
        at += len(v)
    v, n, uv, tris = (np.concatenate(x) for x in got)
    c = v[tris]
    turn = (np.cross(c[:, 1] - c[:, 0], c[:, 2] - c[:, 0]) * n[tris].sum(1)).sum(1) < 0
    tris[turn] = tris[turn, ::-1]
    heads = np.zeros((len(v), len(bones)))
    heads[:, bones.index("Head")] = 1
    return Bag(verts=her.place(v), normals=n, uvs=uv, tris=tris, weights=heads, uv2=np.zeros((len(v), 2)), faces=[], kind=kind, light=np.full(len(v), light))


def pendants(her, bones, spec):
    """Earrings that hang from a stud in the lobe: "jhumkas", a bell with a row of beads at its rim, or "drops", a slim tear on a wire."""
    ear = her.face[np.unique(her.mesh.tris[her.part[her.mesh.face_of] == "ear"])]
    k, parts = spec.get("size", 1.0), []
    for s in (1, -1):
        p = ear[ear[:, 0] * s > 0]
        low = p[np.argsort(p[:, 1])[:12]].mean(0) + [s * 1.6, 3.6, 0]
        parts.append(pearl(2.1 * k, low, 12, 7))
        if spec["kind"] == "jhumkas":
            parts.append(spun(np.array([[0.7, -1.5], [0.7, -5.0]]) * k, low, 8))
            top = low - [0, 5.0 * k, 0]
            bell = [[0.6, 0.6], [1.7, 0.0], [1.7, -1.2], [1.1, -1.8], [3.6, -2.8], [5.8, -4.6], [7.2, -7.2], [7.8, -10.2], [8.5, -10.7], [8.5, -11.9], [7.7, -12.3], [7.0, -11.6], [5.6, -7.0], [0.2, -4.0]]
            parts.append(spun(np.array(bell) * k, top, 14))
            for a in np.arange(16) * np.pi / 8:
                parts.append(pearl(1.15 * k, top + np.array([7.9 * np.cos(a), -13.4, 7.9 * np.sin(a)]) * k, 5, 3))
            parts.append(pearl(1.8 * k, top - [0, 14.2 * k, 0], 8, 5))
        else:
            parts.append(spun(np.array([[0.45, -1.5], [0.45, -7.0]]) * k, low, 6))
            tear = [[0.3, 0], [0.8, -2.0], [1.7, -5.0], [2.9, -8.6], [3.4, -11.0], [3.0, -13.0], [1.8, -14.5], [0.1, -15.1]]
            parts.append(spun(np.array(tear) * k * [1, spec.get("long", 1.0)], low - [0, 6.6 * k, 0], 14))
    return joined(her, bones, parts, "Hero_gold")


def bindi(her, bones, r, high=15.5):
    """A small round of colour between the brows."""
    p = her.face[(np.abs(her.face[:, 0]) < 12) & (np.abs(her.face[:, 1] - high) < 14) & (her.face[:, 2] > 0)]
    q = p[np.argsort(np.linalg.norm(p[:, :2] - [0, high], axis=1))[:8]]
    slope = np.polyfit(q[:, 1], q[:, 2], 1)
    out = realistic.unit(np.array([0, -slope[0], 1.0]))
    v, n, uv, tris = spun([[0.01, 0.42], [0.55 * r, 0.36], [0.9 * r, 0.16], [r, -0.25]], np.zeros(3), 18)
    up = np.array([0, out[2], -out[1]])
    turn = np.stack([[1.0, 0, 0], out, -up])
    return joined(her, bones, [(v @ turn + [0, high, np.polyval(slope, high) + 0.12], n @ turn, uv, tris)], "Hero_dot")


def rings(her, bones, radius, thick=1.05):
    """Thin gold hoops through the lobes of her ears; `radius` in mm."""
    if isinstance(radius, dict) and radius["kind"] != "hoops":
        return pendants(her, bones, radius)
    if isinstance(radius, dict):
        radius, thick = radius["size"], radius.get("thick", thick)
    ear = her.face[np.unique(her.mesh.tris[her.part[her.mesh.face_of] == "ear"])]
    out, at = [[], [], [], []], 0
    for s in (1, -1):
        p = ear[ear[:, 0] * s > 0]
        low = p[np.argsort(p[:, 1])[:12]].mean(0) + [0, 4.2, 0]
        # it hangs from the lobe and stands a little open to the front
        a, b = np.array([s * 0.35, 0, 0.937]), np.array([0.0, 1.0, 0.0])
        q, r = np.linspace(0, 2 * np.pi, 41), np.linspace(0, 2 * np.pi, 7)
        way = np.cos(q)[:, None] * b + np.sin(q)[:, None] * a
        side = np.cross(a, b)
        nor = np.cos(r)[None, :, None] * way[:, None] + np.sin(r)[None, :, None] * side
        v = low - b * radius + way[:, None] * radius + nor * thick
        i = np.arange(40 * 7).reshape(40, 7)[:, :-1].ravel()
        for k, x in enumerate((v.reshape(-1, 3), nor.reshape(-1, 3), np.stack(np.broadcast_arrays(q[:, None] / 6.283, r[None] / 6.283), -1).reshape(-1, 2), np.concatenate([np.stack([i, i + 7, i + 8], 1), np.stack([i, i + 8, i + 1], 1)]) + at)):
            out[k].append(x)
        at += 41 * 7
    v, n, uv, tris = (np.concatenate(x) for x in out)
    if (np.cross(v[tris[0, 1]] - v[tris[0, 0]], v[tris[0, 2]] - v[tris[0, 0]]) @ n[tris[0, 0]]) < 0:
        tris = tris[:, ::-1]
    heads = np.zeros((len(v), len(bones)))
    heads[:, bones.index("Head")] = 1
    return Bag(verts=her.place(v), normals=n, uvs=uv, tris=tris, weights=heads, uv2=np.zeros((len(v), 2)), faces=[], kind="Hero_gold", light=np.ones(len(v)))


def lashes(her, bones):
    got = []
    for upper, again in ((True, False), (False, False)) + (((True, True),) if her.head.fitted else ()):
        v, tris, uv, _ = heroine.lashes(her.head, her.face, her.eye, upper)
        if again:  # a second, shorter row between the first: a thick lash line
            v, uv = np.tile(v[:29], (5, 1)) * 0.28 + v * 0.72 + [0.35, 0, 0.1], np.stack([0.03 + 0.94 * (1 - uv[:, 0]), uv[:, 1]], 1)
        ways = heroine.moods(her.head, her.face, her.eye, v)
        if her.head.fitted:
            ways["blink"] = heroine.lash_shut(her, v, ways["blink"])
        else:
            ways["blink"] = ways["blink"] + realistic.unit(v + ways["blink"] - her.eye) * 2.4  # the closed lid lies over the clear part of the eye
        uv = np.stack([uv[:, 0], (0.5 if upper else 1.0) - 0.5 * uv[:, 1]], 1)
        for s in (1, -1):
            got.append((her.place(v * [s, 1, 1]), tris if s > 0 else tris[:, ::-1], uv, [ways[n] * [s, 1, 1] * 1e-3 * realistic.HEAD for n in MOODS]))
    at, verts, tris, uvs, ways = 0, [], [], [], [[] for _ in MOODS]
    for v, t, uv, w in got:
        verts.append(v), tris.append(t + at), uvs.append(uv)
        at += len(v)
        for k in range(len(MOODS)):
            ways[k].append(w[k])
    v, t = np.concatenate(verts), np.concatenate(tris)
    heads = np.zeros((len(v), len(bones)))
    heads[:, bones.index("Head")] = 1
    n = realistic.unit(v - her.place(her.eye * [1, 1, 1]) * np.stack([np.sign(v[:, 0]), np.ones(len(v)), np.ones(len(v))], 1))
    return Bag(verts=v, normals=n, uvs=np.concatenate(uvs), tris=t, weights=heads, uv2=np.ones((len(v), 2)), kind="Hero_lash", faces=[(np.concatenate(w), n * 0) for w in ways])


def write(who, fig, rig, got, levels=True):
    w = Writer()
    to_mesh = np.linalg.inv(rig.arm)
    turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
    go = lambda d: (to_mesh[:3, :3] @ d.T).T
    solid = {n: Bag(verts=fig.frame.bend(p.verts), normals=p.normals, tris=p.tris) for n, p in got.items() if not hasattr(p, "light")}
    lit = {} if not solid else paint.shade(solid, [q for n, q in solid.items() if n.startswith(("H_Head", "H_Skin", "H_Arms", "H_Legs", "H_Waist"))], 40)
    if "H_Head" in lit:  # the wet corners of the eyes are never black
        lit["H_Head"] = np.where(got["H_Head"].lids, 1.0, lit["H_Head"])
    got |= lighter(got, lit)
    mats = {}
    for n, p in got.items():
        if p.kind not in mats:
            mats[p.kind] = w.material(p.kind, double=p.kind in ("Hero_lash", "Hero_hair"))
        t, side = bw.tangents(p.verts, p.normals, p.uvs, p.tris)
        if hasattr(p, "tangents"):
            t = p.tangents
            side = bw.strands(p, t)
        j, x = paint.four(p.weights)
        rest = fig.frame.bend(p.verts)
        if hasattr(p, "bent"):  # see hero_hair.gdshader
            rest = np.stack([p.bent[:, 0], p.bent[:, 1], rest[:, 1]], 1)
        w.mesh(n, [{"v": go(p.verts) + to_mesh[:3, 3], "n": (turn @ p.normals.T).T, "t": np.concatenate([(turn @ t.T).T, side[:, None]], 1), "uv": p.uvs, "j": j, "w": x, "tris": p.tris, "mat": mats[p.kind],
                    "rest": rest, "light": p.light if hasattr(p, "light") else lit[n], "along": p.uv2[:, 0], "dist": p.uv2[:, 1], "held": None, "names": getattr(p, "names", None), "faces": [(go(a), (turn @ b.T).T) for a, b in p.faces]}])
    path = os.path.join(DEST, who + ".glb")
    os.makedirs(DEST, exist_ok=True)
    nest(w, rig, path, levels)
    return path


def nest(w, rig, path, levels=True):
    """The meshes under the skeleton of the body, without its clips."""
    g = rig.g
    nodes = json.loads(json.dumps(g.j["nodes"]))
    old = [i for i, n in enumerate(nodes) if "skin" in n]
    stand = rig.trs(g.rest())
    for i in rig.joint_nodes:
        nodes[i]["translation"], nodes[i]["rotation"] = [float(a) for a in stand[i][0]], [float(a) for a in stand[i][1]]
    seat = {k: nodes[old[0]][k] for k in ("rotation", "scale", "translation", "matrix") if k in nodes[old[0]]}
    live = [i for i in range(len(nodes)) if i not in old and i != rig.node["Sword"]]
    to = {o: k for k, o in enumerate(live)}
    top, out = g.j["scenes"][0]["nodes"], []
    for i in live:
        n = nodes[i]
        n.pop("mesh", None)
        kids = [to[c] for c in n.pop("children", []) if c in to]
        out.append({**n, "children": kids} if kids else n)
    fresh = [{"name": m["name"], "mesh": k, "skin": 0, **seat} for k, m in enumerate(w.meshes)]
    out[to[top[0]]].setdefault("children", []).extend(range(len(out), len(out) + len(fresh)))
    skin_ = {"joints": [to[i] for i in rig.joint_nodes], "inverseBindMatrices": w.accessor(rig.ibm.transpose(0, 2, 1).reshape(-1, 16).astype("<f4"), "MAT4")}
    if "skeleton" in g.j["skins"][0]:
        skin_["skeleton"] = to[g.j["skins"][0]["skeleton"]]
    w.save(path, out + fresh, [to[t] for t in top], [skin_], [])
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w", encoding="utf8", newline="\n").write(bm.IMPORT if levels else bm.IMPORT.replace("generate_lods=true", "generate_lods=false"))


def sheets(base, model):
    """What every one of them shares. The normals are the sculpt's own, so one woman stands for all."""
    os.makedirs(SHEETS, exist_ok=True)

    def save(im, name):
        path = os.path.join(SHEETS, name + ".png")
        im.save(path)
        if not os.path.exists(path + ".import"):
            open(path + ".import", "w", encoding="utf8", newline="\n").write(TEXTURE % (1 if name.endswith("_normal") else 2))
        say(name, im.size)
    import folk_face
    import hero_strands
    # those that need no baking first; --only-sheet names stop there
    quick = {"Hero_hair": hero_strands.sheet, "Hero_micro_normal": skin.micro, "Hero_brows": skin.brows, "Hero_lashes": skin.lash_sheet, "Hero_folds": folk_face.folds_sheet}
    asked = bw.said("--only-sheet")
    for name, draw in quick.items():
        if asked is None or name[5:] in asked:
            save(draw(), name)
    if asked is not None:
        return
    m = realistic.Mesh("body_female_realistic", 1)
    part = m.islands()
    plan = skin.plan_of(m, part)
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    fig = figure(base, model, rig, "hourglass")
    show = sum(heroine.make("aurora", fig.form, fig.target).show.values()) > 0
    uv, _ = skin.laid(m, part, plan)
    n = m.normals()
    key = np.round(np.concatenate([m.vi[:, None], uv * 16384], 1)).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv = inv.ravel()
    k = m.vi[first]
    t, side = bw.tangents(m.v[k], n[k], uv[first], inv[m.corners])
    c = inv[m.corners]
    low = (n[k][c], t[c], side[c])
    fine = realistic.Mesh("body_female_realistic", 3)
    fine_part = fine.islands()
    for sheet, draw in (("head", skin.head_paint), ("body", skin.body_paint)):
        there, normal, _place, tri, b = skin.bake(sheet, plan, m, part, fine, fine_part, show, low)
        at = heroine.mm(_place)
        calm = 1 - 0.92 * skin.ease(-112, -138, at[:, 1]) * skin.ease(-275, -235, at[:, 1]) * (np.abs(at[:, 0]) < 90)  # the cords of the neck
        normal[..., :2] *= calm.reshape(normal.shape[:2])[..., None]
        colour, form, *rise = draw(m, part, plan, show, (there, tri, b))
        if rise:  # pits and fine folds, in the measure of the sheet
            dy, dx = np.gradient(rise[0])
            normal[..., 0] -= dx * 5.0
            normal[..., 1] += dy * 5.0
            normal /= np.linalg.norm(normal, axis=-1, keepdims=True)
        save(skin.Image.fromarray(((normal * 0.5 + 0.5) * 255 + 0.5).clip(0, 255).astype("u1"), "RGB"), f"Hero_{sheet}_normal")
        save(colour, f"Hero_{sheet}_paint")
        save(form, f"Hero_{sheet}_form")


def say(*a):
    print(*a, f"{time.time() - T0:.0f} s", flush=True)


T0 = time.time()


def credit():
    """A row a file in tools/assets-manifest.json; then `node tools/fetch-assets.mjs --credits` writes CREDITS.md."""
    path = os.path.join(HERE, "assets-manifest.json")
    book = json.load(open(path, encoding="utf8"))
    form = "Blender Studio and the Blender community, Human Base Meshes v1.4.1 (realistic woman)"
    rows = {}
    for folder, by, who in (("assets/models/heroes", "tools/build_heroes.py", form + "; MakeHuman team (stature and shapes of the body); face, eyes, hair and jewels made in code for this game (tools/humans); skeleton Quaternius"),
                            ("assets/textures/heroes", "tools/build_heroes.py --sheets", "drawn in code for this game over " + form)):
        for f in sorted(os.listdir(os.path.join(bh.ROOT, folder))):
            if f.endswith((".glb", ".png")):
                blob = open(os.path.join(bh.ROOT, folder, f), "rb").read()
                rows[folder + "/" + f] = {"id": "heroes-" + f[:-4].lower(), "source": "makehuman", "name": f"{f} (the main women, built from CC0 data)", "author": who,
                                          "source_url": "https://www.blender.org/download/demo-files/ (Human Base Meshes) and https://files.makehumancommunity.org/asset_packs/", "licence": "CC0 1.0",
                                          "file_url": "built by " + by, "bytes": len(blob), "sha256": hashlib.sha256(blob).hexdigest(), "dest": folder + "/" + f}
    files = [f for f in book["files"] if not f["dest"].startswith(("assets/models/heroes/", "assets/textures/heroes/"))]
    for dest, row in rows.items():
        files.insert(next((k for k, f in enumerate(files) if f["dest"].lower() > dest.lower()), len(files)), row)
    book["files"] = files
    open(path, "w", encoding="utf8", newline="\n").write(json.dumps(book, indent=2, ensure_ascii=False) + "\n")
    print(len(rows), "rows")


def main():
    if "--credit" in sys.argv:
        return credit()
    base = mh.Base(mh.Store(os.path.join(bh.ROOT, ".cache", "dl")))
    model = bh.Body(base, bh.RECIPES["wanderer"])
    if "--sheets" in sys.argv:
        return sheets(base, model)
    m = realistic.Mesh("body_female_realistic", 1)
    plan = skin.plan_of(m, m.islands())
    for who in bw.said("--only") or heroine.BOOK["women"]:
        rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
        fig = figure(base, model, rig, heroine.BOOK["women"][who]["body"])
        her = heroine.make(who, fig.form, fig.target)
        her.who = who
        bones = list(rig.bones)
        part = (bw.said("--part") or ["all"])[0]
        got = {} if part == "hair" else {**pieces(her, plan, bones), "H_Eyes": eyes(her, bones, heroine.BOOK["women"][who].get("centred", True)), "H_Lashes": lashes(her, bones), "H_Mouth": teeth(her, bones)}
        if got and heroine.BOOK["women"][who].get("rings"):
            got["H_Rings"] = rings(her, bones, heroine.BOOK["women"][who]["rings"])
        if got and heroine.BOOK["women"][who].get("bindi"):
            got["H_Dot"] = bindi(her, bones, heroine.BOOK["women"][who]["bindi"], heroine.face_fit.FORMS.get(who, {}).get("dot", 15.5))
        if part != "face":
            import hero_hair
            got |= hero_hair.grow(who, her, fig, bones)
        if part != "hair":
            os.makedirs(DUMMIES, exist_ok=True)
            np.savez_compressed(os.path.join(DUMMIES, who + "_body.npz"), **heroine.dummy(her, fig.frame))
        rig.wear(fig.own)
        # hair has no levels of detail drawn by the importer: it would tear the cards
        path = write(who + "_hair", fig, rig, {n: p for n, p in got.items() if p.kind == "Hero_hair"}, False) if "H_Hair" in got else ""
        path = write(who, fig, rig, {n: p for n, p in got.items() if p.kind != "Hero_hair"}) if part != "hair" else path
        say(who, {n: len(p.tris) for n, p in got.items()}, sum(len(p.tris) for p in got.values()), f"{os.path.getsize(path) / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
