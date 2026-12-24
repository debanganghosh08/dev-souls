"""Writes the GLB for tools/build_humans.py: wick.glb's nodes and clips, new joints, new meshes and textures."""
import io
import json
import struct

import numpy as np


class Writer:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accessors, self.images, self.textures, self.materials, self.meshes = [], [], [], [], [], []

    def view(self, data, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        v = {"buffer": 0, "byteOffset": len(self.bin), "byteLength": len(data)}
        if target:
            v["target"] = target
        self.bin += data
        self.views.append(v)
        return len(self.views) - 1

    def accessor(self, a, kind, target=None, bounds=False):
        code = {"f": 5126, "I": 5125, "H": 5123, "B": 5121}[a.dtype.char if a.dtype.char != "L" else "I"]
        out = {"bufferView": self.view(np.ascontiguousarray(a).tobytes(), target), "componentType": code, "count": len(a), "type": kind}
        if bounds:
            out["min"], out["max"] = np.atleast_1d(a.min(0)).tolist(), np.atleast_1d(a.max(0)).tolist()
        self.accessors.append(out)
        return len(self.accessors) - 1

    def image(self, im, name, quality=0):
        b = io.BytesIO()
        if quality:
            im.convert("RGB").save(b, "JPEG", quality=quality, subsampling=0)
        else:
            im.save(b, "PNG", optimize=True)
        self.images.append({"name": name, "bufferView": self.view(b.getvalue()), "mimeType": "image/jpeg" if quality else "image/png"})
        self.textures.append({"source": len(self.images) - 1, "sampler": 0})
        return len(self.textures) - 1

    def material(self, name, albedo=None, normal=None, orm=None, colour=(1, 1, 1, 1), rough=1.0, metal=0.0, cut=None, double=False, factor=1.0):
        pbr = {"baseColorFactor": list(colour), "roughnessFactor": rough, "metallicFactor": metal}
        m = {"name": name, "pbrMetallicRoughness": pbr, "doubleSided": double}
        if albedo is not None:
            pbr["baseColorTexture"] = {"index": albedo}
        if orm is not None:
            pbr["metallicRoughnessTexture"] = {"index": orm}
            m["occlusionTexture"] = {"index": orm}
        if normal is not None:
            m["normalTexture"] = {"index": normal, "scale": factor}
        if cut is not None:
            m["alphaMode"], m["alphaCutoff"] = "MASK", cut
        self.materials.append(m)
        return len(self.materials) - 1

    def mesh(self, name, surfaces):
        """surfaces: [(verts, normals, uvs, joints, weights, tris, material, rest place, light, distance to
        a torn edge)]. The edge is uv set 1; the two before it travel as uv sets 2 and 3, which Godot hands to the shader as CUSTOM0: xyz the resting place in metres, w the light."""
        prims = []
        for v, n, uv, j, w, t, mat, rest, light, *edge in surfaces:
            a = {"POSITION": self.accessor(v.astype("<f4"), "VEC3", 34962, True), "NORMAL": self.accessor(n.astype("<f4"), "VEC3", 34962)}
            a["TEXCOORD_0"] = self.accessor(uv.astype("<f4"), "VEC2", 34962)
            if j is not None:
                a["JOINTS_0"] = self.accessor(j.astype("u1"), "VEC4", 34962)
                a["WEIGHTS_0"] = self.accessor(w.astype("<f4"), "VEC4", 34962)
            if rest is not None:
                a["TEXCOORD_1"] = self.accessor(np.stack([edge[0], edge[0] * 0], 1).astype("<f4"), "VEC2", 34962)
                a["TEXCOORD_2"] = self.accessor(rest[:, :2].astype("<f4"), "VEC2", 34962)
                a["TEXCOORD_3"] = self.accessor(np.stack([rest[:, 2], light], 1).astype("<f4"), "VEC2", 34962)
            idx = t.ravel().astype("<u2" if len(v) < 65535 else "<u4")
            prims.append({"attributes": a, "indices": self.accessor(idx, "SCALAR", 34963), "material": mat})
        self.meshes.append({"name": name, "primitives": prims})
        return len(self.meshes) - 1

    def save(self, path, nodes, scene, skins, animations):
        j = {"asset": {"version": "2.0", "generator": "dev-souls tools/build_humans.py"}, "scene": 0, "scenes": [{"nodes": scene}], "nodes": nodes,
             "meshes": self.meshes, "materials": self.materials, "accessors": self.accessors, "bufferViews": self.views, "skins": skins, "animations": animations}
        if self.images:
            j.update({"images": self.images, "textures": self.textures, "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}]})
        while len(self.bin) % 4:
            self.bin.append(0)
        j["buffers"] = [{"byteLength": len(self.bin)}]
        text = json.dumps(j, separators=(",", ":")).encode()
        text += b" " * (-len(text) % 4)
        with open(path, "wb") as f:
            f.write(struct.pack("<4sIIII", b"glTF", 2, 28 + len(text) + len(self.bin), len(text), 0x4E4F534A) + text)
            f.write(struct.pack("<II", len(self.bin), 0x004E4942) + bytes(self.bin))


def carry_clips(w, rig, fps=30, drop=("Gun", "Shoot")):
    """wick's own clips on the new joints. Rotations are copied as they are; the legs, the hips' height and the
    feet are solved again at `fps`."""
    g, node = rig.g, rig.node
    solved = [node[f"{b}.{s}"] for s in "LR" for b in ("UpperLeg", "LowerLeg")]
    placed = [node["Body"], node["Foot.L"], node["Foot.R"]]
    out, lost = [], set()
    for clip in g.j["animations"]:
        if any(d in clip["name"] for d in drop):
            continue
        length = g.length(clip)
        times = np.linspace(0.0, length, max(2, int(round(length * fps)) + 1))
        samplers, channels = [], []

        def add(i, path, t, v):
            samplers.append({"input": t, "output": w.accessor(np.asarray(v, "<f4"), "VEC4" if path == "rotation" else "VEC3"), "interpolation": "LINEAR"})
            channels.append({"sampler": len(samplers) - 1, "target": {"node": i, "path": path}})

        clock = w.accessor(times.astype("<f4")[:, None], "SCALAR", None, True)
        for c in clip["channels"]:
            i, path = c["target"]["node"], c["target"]["path"]
            if i in solved or (i in placed and path == "translation"):
                continue
            if path != "rotation":
                lost.add(g.j["nodes"][i]["name"] + "/" + path)
                continue
            s = clip["samplers"][c["sampler"]]
            add(i, path, w.accessor(g.acc(s["input"]).astype("<f4"), "SCALAR", None, True), g.acc(s["output"]))
        frames = [rig.trs(g.sample(clip, t)) for t in times]
        for i in solved:
            q = np.array([f[i][1] for f in frames])
            for k in range(1, len(q)):
                if q[k] @ q[k - 1] < 0:
                    q[k] = -q[k]
            add(i, "rotation", clock, q)
        for i in placed:
            add(i, "translation", clock, [f[i][0] for f in frames])
        out.append({"name": clip["name"], "samplers": samplers, "channels": channels})
    return out, sorted(lost)
