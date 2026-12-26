"""Reads MakeHuman data (base mesh, shape targets, .mhclo clothes, weights) for tools/build_humans.py.
Data only: everything is parsed here, nothing from the packs is ever run. Units out: metres, Y up, facing +Z.
"""
import glob
import gzip
import io
import json
import os
import re
import zipfile

import numpy as np

DM = 0.1  # MakeHuman works in decimetres


class LicenceRefused(Exception):
    pass


def parse_obj(text):
    """-> verts (n,3), uvs (m,2), faces [(group, [vi], [ti])]"""
    v, vt, f, group = [], [], [], ""
    for line in text.splitlines():
        p = line.split()
        if not p:
            continue
        if p[0] == "v":
            v.append([float(x) for x in p[1:4]])
        elif p[0] == "vt":
            vt.append([float(x) for x in p[1:3]])
        elif p[0] == "g":
            group = " ".join(p[1:])
        elif p[0] == "f":
            c = [q.split("/") for q in p[1:]]
            f.append((group, [int(q[0]) - 1 for q in c], [int(q[1]) - 1 if len(q) > 1 and q[1] else 0 for q in c]))
    return np.array(v), np.array(vt) if vt else np.zeros((1, 2)), f


def fan(faces):
    """Triangles as (n,3) vertex indices and (n,3) uv indices."""
    t, u = [], []
    for _g, vi, ti in faces:
        for k in range(1, len(vi) - 1):
            t.append((vi[0], vi[k], vi[k + 1]))
            u.append((ti[0], ti[k], ti[k + 1]))
    return np.array(t, int).reshape(-1, 3), np.array(u, int).reshape(-1, 3)


class Store:
    """The downloaded packs under .cache/dl, read straight out of their zips."""

    def __init__(self, root):
        self.root = root
        self.zips = [zipfile.ZipFile(p) for p in sorted(glob.glob(os.path.join(root, "mh-*", "*.zip")))]
        self.where = {}
        for z in self.zips:
            for n in z.namelist():
                self.where.setdefault(n, z)

    def read(self, name):
        return self.where[name].read(name)

    def folder(self, prefix):
        return [n for n in self.where if n.startswith(prefix.rstrip("/") + "/") and not n.endswith("/")]


def both(detail):
    """"@eyes/eye-scale-incr" stands for the left and the right target of that name."""
    out = {}
    for rel, amount in detail.items():
        if rel.startswith("@"):
            d, n = rel[1:].split("/")
            out |= {f"{d}/{side}-{n}": amount for side in "lr"}
        else:
            out[rel] = amount
    return out


def bust(stem, spec):
    """MakeHuman's cup and firmness (0..1, .5 the average) for a woman of `stem`: [(target, share)]."""
    c, f = spec.get("cup", 0.5), spec.get("firm", 0.5)
    if not stem.startswith("female") or (abs(c - 0.5) < 1e-3 and abs(f - 0.5) < 1e-3):
        return []
    three = lambda x, n: {"max" + n: max(0.0, x * 2 - 1), "min" + n: max(0.0, 1 - x * 2), "average" + n: 1 - abs(x * 2 - 1)}
    return [(f"breast/{stem}-{cn}-{fn}", cw * fw) for cn, cw in three(c, "cup").items() for fn, fw in three(f, "firmness").items()
            if cw * fw > 1e-3 and not (cn == "averagecup" and fn == "averagefirmness")]


class Base:
    def __init__(self, store):
        d = os.path.join(store.root, "mh-base")
        self.store = store
        self.verts, self.uvs, faces = parse_obj(open(os.path.join(d, "base.obj"), encoding="utf8").read())
        self.verts = self.verts * DM
        self.body = [f for f in faces if f[0] == "body"]
        self.cubes = {}
        for g, vi, _t in faces:
            if g.startswith("joint-"):
                self.cubes.setdefault(g, set()).update(vi)
        self.groups = {}
        for g, vi, _t in faces:
            self.groups.setdefault(g, []).append(vi)
        self.rig = json.load(open(os.path.join(d, "rig.game_engine.json"), encoding="utf8"))
        w = json.load(open(os.path.join(d, "weights.game_engine.json"), encoding="utf8"))["weights"]
        self.bones = [b for b in self.rig]
        self.weights = np.zeros((len(self.verts), len(self.bones)))
        for k, b in enumerate(self.bones):
            for i, x in w.get(b, []):
                self.weights[i, k] = x
        self.weights /= np.maximum(self.weights.sum(1, keepdims=True), 1e-9)

    def target(self, rel):
        path = os.path.join(self.store.root, "mh-targets", *rel.split("/")) + ".target.gz"
        out = np.zeros_like(self.verts)
        for line in gzip.open(path, "rt", encoding="utf8", errors="replace"):
            p = line.split()
            if len(p) == 4 and not p[0].startswith("#"):
                out[int(p[0])] = [float(x) * DM for x in p[1:]]
        return out

    def shape(self, spec):
        """MakeHuman's own macro arithmetic. gender 0 woman .. 1 man; age .5 is twenty-five, 1 is old;
        muscle, weight, height, proportions 0..1 with .5 the average; race {caucasian, african, asian}."""
        g, a = spec.get("gender", 1.0), spec.get("age", 0.5)
        m, w = spec.get("muscle", 0.5), spec.get("weight", 0.5)
        h, p = spec.get("height", 0.5), spec.get("proportions", 0.5)
        race = spec.get("race", {"caucasian": 1.0})
        total = sum(race.values())
        old = max(0.0, a * 2 - 1)
        young = max(0.0, (a - 0.1875) * 3.2) if a < 0.5 else 1 - old
        ages = {"old": old, "young": young, "child": 0.0 if a >= 0.5 else max(0.0, min(1.0, 5.333 * a) - young)}
        genders = {"male": g, "female": 1 - g}
        three = lambda x, n: {"max" + n: max(0.0, x * 2 - 1), "min" + n: max(0.0, 1 - x * 2), "average" + n: 1 - abs(x * 2 - 1)}
        out = self.verts.copy()
        for gn, gw in genders.items():
            for an, aw in ages.items():
                if gw * aw < 1e-4:
                    continue
                for r, rw in race.items():
                    out += self.target(f"macrodetails/{r}-{gn}-{an}") * gw * aw * rw / total
                for mn, mw in three(m, "muscle").items():
                    for wn, ww in three(w, "weight").items():
                        k = gw * aw * mw * ww
                        if k < 1e-4:
                            continue
                        out += self.target(f"macrodetails/universal-{gn}-{an}-{mn}-{wn}") * k
                        stem = f"{gn}-{an}-{mn}-{wn}"
                        if abs(h - 0.5) > 1e-3:
                            out += self.target(f"macrodetails/height/{stem}-{'max' if h > 0.5 else 'min'}height") * k * abs(h * 2 - 1)
                        if abs(p - 0.5) > 1e-3:
                            out += self.target(f"macrodetails/proportions/{stem}-{'ideal' if p > 0.5 else 'uncommon'}proportions") * k * abs(p * 2 - 1)
                        for rel, k2 in bust(stem, spec):
                            out += self.target(rel) * k * k2
        for rel, amount in both(spec.get("detail", {})).items():
            out += self.target(rel) * amount
        return out

    def joint(self, verts, cube):
        return verts[sorted(self.cubes[cube])].mean(0)

    def head_of(self, verts, bone):
        return self.joint(verts, self.rig[bone]["head"]["cube_name"])


class Garment:
    """One .mhclo: where every vertex sits on the base mesh, its triangles, its uvs and its textures."""

    def __init__(self, base, folder):
        s = base.store
        names = s.folder(folder)
        clo = next(n for n in names if n.endswith(".mhclo"))
        text = s.read(clo).decode("utf8", "replace")
        self.name = clo.rsplit("/", 1)[1][:-6]
        self.author, self.licence = self._rights(text, folder, s)
        obj = next(n for n in names if n.endswith(".obj"))
        _v, self.uvs, faces = parse_obj(s.read(obj).decode("utf8", "replace"))
        self.tris, self.tri_uvs = fan(faces)
        self.images = {n.rsplit("/", 1)[1]: n for n in names if n.lower().endswith((".png", ".jpg", ".jpeg"))}
        self.refs, self.bary, self.offs = [], [], []
        self.scale, self.hides, mode = {}, [], ""
        for line in text.splitlines():
            p = line.split()
            if not p or p[0].startswith("#"):
                continue
            if p[0] == "verts":
                mode = "verts"
            elif p[0] == "delete_verts":
                mode = "delete"
            elif mode == "verts" and re.fullmatch(r"\d+", p[0]):
                if len(p) >= 9:
                    self.refs.append([int(x) for x in p[:3]])
                    self.bary.append([float(x) for x in p[3:6]])
                    self.offs.append([float(x) for x in p[6:9]])
                else:
                    self.refs.append([int(p[0])] * 3)
                    self.bary.append([1.0, 0.0, 0.0])
                    self.offs.append([0.0, 0.0, 0.0])
            elif mode == "delete" and re.fullmatch(r"[\d-]+", p[0]):
                q, k = p, 0
                while k < len(q):
                    if k + 2 < len(q) and q[k + 1] == "-":
                        self.hides += range(int(q[k]), int(q[k + 2]) + 1)
                        k += 3
                    else:
                        self.hides.append(int(q[k]))
                        k += 1
            elif p[0] in ("x_scale", "y_scale", "z_scale"):
                self.scale["xyz".index(p[0][0])] = (int(p[1]), int(p[2]), float(p[3]) * DM)
        self.refs, self.bary, self.offs = np.array(self.refs), np.array(self.bary), np.array(self.offs)

    # The packs are called cc0, but some of the files in them say AGPL3 in their own header. The header wins.
    @staticmethod
    def _rights(text, folder, store):
        get = lambda k: (re.findall(r"(?im)^#?\s*%s[ :]+([^\r\n]+)" % k, text) or [""])[0].strip()
        licence, author = get("licen[sc]e"), get("author")
        system = store.where[store.folder(folder)[0]] is store.where.get("packs/makehuman_system_assets.json")
        if not licence and system:
            return author or "MakeHuman team", "CC0 (MakeHuman system assets)"
        if not re.match(r"cc-?0\b", licence, re.I):
            raise LicenceRefused(f"{folder}: header says '{licence or 'nothing'}'")
        return author, "CC0"

    def fit(self, verts):
        size = np.ones(3)
        for axis, (a, b, den) in self.scale.items():
            size[axis] = abs(verts[a, axis] - verts[b, axis]) / den
        return (verts[self.refs] * self.bary[:, :, None]).sum(1) + self.offs * DM * size

    def weights(self, base_weights):
        w = (base_weights[self.refs] * np.clip(self.bary, 0, None)[:, :, None]).sum(1)
        return w / np.maximum(w.sum(1, keepdims=True), 1e-9)


def image(store, name, size=None):
    from PIL import Image
    im = Image.open(io.BytesIO(store.read(name)))
    im = im.convert("RGBA" if "A" in im.getbands() or im.mode == "P" else "RGB")
    return im.resize((size, size), Image.LANCZOS) if size and im.width != size else im
