"""Textures, materials and baked shade for tools/build_humans.py."""
import beard
import bones
import gear
import mh
import numpy as np
import plate
from PIL import Image, ImageFilter
from tailor import pieces

# the islands of MakeHuman's skin sheet that a dressed figure shows: (u0, v0, u1, v1) with v up -> place in a
# 1024 x 2048 sheet that keeps the skin at (nearly) its native size: head, hands, inside of the eyelids, neck, wrists
ISLANDS = [((0.638, 0.146, 0.997, 0.821), (0, 0), 1.0), ((0.358, 0.008, 0.766, 0.200), (0, 1400), 1.0),
           ((0.009, 0.544, 0.154, 0.636), (724, 1200), 1.0), ((0.244, 0.832, 0.518, 0.978), (0, 1796), 0.83),
           ((0.002, 0.780, 0.050, 0.872), (480, 1796), 1.0), ((0.712, 0.780, 0.760, 0.872), (590, 1796), 1.0)]
SHEET = (1024, 2048)
SPARSE = ("Hair", "Beard", "Brows", "Lashes", "Eyes")  # cast no baked shade


def arr(im):
    return np.asarray(im).astype(float) / 255.0


def img(a):
    return Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype("u1"))


def blur(a, r):
    if a.ndim == 2:
        lo, hi = a.min(), a.max() + 1e-9
        return arr(img((a - lo) / (hi - lo)).filter(ImageFilter.GaussianBlur(r))) * (hi - lo) + lo
    return np.stack([blur(a[..., k], r) for k in range(a.shape[2])], -1)


def luma(a):
    return a[..., :3] @ np.array([0.3, 0.59, 0.11])


def flood(rgb, mask):
    """Runs the colour of the painted part out over the empty part, so no black creeps in with the mipmaps."""
    out, m = rgb * mask[..., None], mask.astype(float)
    for r in (2, 6, 18, 60):
        b, w = blur(out * m[..., None], r), blur(m, r)
        gap = (m < 0.5) & (w > 0.004)
        out[gap] = b[gap] / w[gap][:, None]
        m = np.maximum(m, gap)
    out[m < 0.5] = rgb[mask].mean(0)
    return out


def thinner(mask):
    """Without its outermost pixels, which are half background, and without stray specks."""
    return arr(img(mask.astype(float)).filter(ImageFilter.MedianFilter(5)).filter(ImageFilter.MinFilter(5))) > 0.5


def bumps(height, strength):
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True) * 0.5 + 0.5


def shade(chunks, sheds, rays=96, size=220):
    """Ambient light reaching each vertex, by looking at the whole dressed figure from many sides."""
    tri = np.concatenate([c.verts[c.tris] for c in sheds])
    rng = np.random.default_rng(7)
    area = np.linalg.norm(np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0]), axis=1)
    pick = rng.choice(len(tri), 260000, p=area / area.sum())
    r = rng.random((len(pick), 2))
    r[r.sum(1) > 1] = 1 - r[r.sum(1) > 1]
    dots = tri[pick, 0] + r[:, :1] * (tri[pick, 1] - tri[pick, 0]) + r[:, 1:] * (tri[pick, 2] - tri[pick, 0])
    lo, span = dots.min(0) - 0.05, 2.2
    k = np.arange(rays) + 0.5
    y = 1 - 1.75 * k / rays  # mostly from above, a little bounced from below
    a = np.pi * (1 + 5 ** 0.5) * k
    dirs = np.stack([np.cos(a) * np.sqrt(1 - y * y), y, np.sin(a) * np.sqrt(1 - y * y)], 1)
    got = {n: [np.zeros(len(c.verts)), np.zeros(len(c.verts))] for n, c in chunks.items()}
    mid = lo + span / 2 - 0.1
    for d in dirs:
        s = np.cross(d, [0.31, 0.2, 0.93])
        s /= np.linalg.norm(s)
        t = np.cross(d, s)
        cell = lambda p: tuple(np.clip((((p - mid) @ ax) / span + 0.5) * size, 0, size - 1).astype(int) for ax in (s, t))
        deep = np.full((size, size), -9.0)
        np.maximum.at(deep, cell(dots), (dots - mid) @ d)
        for n, c in chunks.items():
            face = np.abs(c.normals @ d) if n in SPARSE else c.normals @ d
            w = np.clip(face, 0, 1)
            p = c.verts + c.normals * 0.012
            seen = (p - mid) @ d > deep[cell(p)] - 0.012
            got[n][0] += w * seen
            got[n][1] += w
    return {n: np.clip(0.12 + 0.88 * (g[0] / np.maximum(g[1], 1e-6)) * 1.15, 0, 1) for n, g in got.items()}


class Painter:
    def __init__(self, store, base, body, rig, recipe, chunks, writer):
        self.store, self.base, self.body, self.rig, self.recipe, self.chunks, self.w = store, base, body, rig, recipe, chunks, writer
        self.made = {}

    def run(self):
        c = self.chunks
        light = shade(c, [c[n] for n in c if n not in SPARSE and not n.startswith("Fit_")])
        for n in light:  # what is dark only while the figure stands still
            light[n] = np.maximum(light[n], self.recipe["parts"].get(n, {}).get("light", 0.0))
        to_mesh = np.linalg.inv(self.rig.arm)
        turn = to_mesh[:3, :3] / np.linalg.norm(to_mesh[:3, :3], axis=0)
        for name, k in c.items():
            spec = self.recipe["parts"].get(name, {})
            kind = "skin" if name == "Skin" else "fit" if name.startswith("Fit_") else spec["kind"]
            mat = getattr(self, "_" + kind)(name, spec, k)
            j, w = four(k.weights)
            v = (to_mesh[:3, :3] @ k.verts.T).T + to_mesh[:3, 3]
            uv = np.stack([k.uvs[:, 0], 1 - k.uvs[:, 1]], 1)
            self.w.mesh(name, [(v, (turn @ k.normals.T).T, uv, j, w, k.tris, mat, k.verts, light[name], k.edge)])

    # ---- one method per kind of surface

    @staticmethod
    def tuck(k, s=2048):
        """Moves the uvs of bare skin onto the smaller sheet, once."""
        if getattr(k, "tucked", False):
            return k
        uv, part = k.uvs.copy(), pieces(len(k.uvs), k.tris)  # a seam splits its vertices, so a piece is an island
        size = np.maximum(np.bincount(part), 1)
        mid = np.stack([np.bincount(part, k.uvs[:, 0]), np.bincount(part, k.uvs[:, 1])], 1) / size[:, None]
        for (u0, v0, u1, v1), (x, y), f in ISLANDS:
            here = ((mid >= [u0, v0]) & (mid <= [u1, v1])).all(1)[part]
            uv[here, 0] = ((k.uvs[here, 0] * s - int(u0 * s)) * f + x) / SHEET[0]
            uv[here, 1] = 1 - (((1 - k.uvs[here, 1]) * s - int((1 - v1) * s)) * f + y) / SHEET[1]
        k.uvs, k.tucked = uv, True
        return k

    def _skin(self, name, spec, k):
        look = self.recipe["skin"]
        src = arr(mh.image(self.store, look["from"]).convert("RGB"))
        s, k = src.shape[0], self.tuck(k)
        if "old" in look:  # the lines of an older face over the same map
            other = arr(mh.image(self.store, look["old"][0], s).convert("RGB"))
            src = src * (1 - look["old"][1]) + other * look["old"][1]
        sheet = np.tile(src[int(0.45 * s), int(0.7 * s)], (SHEET[1], SHEET[0], 1))
        for (u0, v0, u1, v1), (x, y), f in ISLANDS:
            x0, x1, y0, y1 = int(u0 * s), int(u1 * s), int((1 - v1) * s), int((1 - v0) * s)
            cut = src[y0:y1, x0:x1]
            if f != 1.0:
                cut = arr(img(cut).resize((round((x1 - x0) * f), round((y1 - y0) * f)), Image.LANCZOS))
            sheet[y:y + len(cut), x:x + cut.shape[1]] = cut[:SHEET[1] - y]
        if "even" in look:
            sheet = self._even(sheet, k, look["even"])
        g = luma(sheet)
        fine, mid = g - blur(g, 3), blur(g, 3) - blur(g, 22)
        if "stubble" in look:
            sheet = sheet * (1 - look["stubble"] * self._beard(k)[..., None] * np.array([0.80, 0.86, 0.90]))
        if "sockets" in look:
            sheet = self._weather(sheet, k, look)
        col = sheet + (fine * 1.1 + mid * 0.75)[..., None]
        grey = luma(col)[..., None]
        col = grey + (col - grey) * look.get("colour", 0.8)
        col = col * np.array(look.get("tint", [1, 1, 1])) * look.get("gain", 1.0)
        nor = bumps(blur(g, 1.0) * 1.0 + mid * 1.6, look.get("bump", 5.0))
        rough = np.clip(0.56 - mid * 1.6 - fine * 1.2, 0.36, 0.8)
        orm = np.stack([np.clip(1 + mid * 2.5, 0.5, 1), rough, np.zeros_like(rough)], -1)
        t = self.w
        half = (SHEET[0] // 2, SHEET[1] // 2)
        return t.material(name, t.image(img(col), name + "_albedo", 93), t.image(img(nor), name + "_normal"),
                          t.image(img(orm).resize(half, Image.LANCZOS), name + "_orm", 92))

    def spots(self, k):
        if getattr(self, "_spots", (None,))[0] is not k:
            self._spots = (k, where(k, SHEET))
        return self._spots[1]

    def _even(self, sheet, k, share):
        """A neck as pale as the face over it, and less furrowed."""
        at, there = self.spots(k)
        chin = self.body.joints["Head"][1] - 0.02
        low = blur(sheet, 30)
        cheek = there & (np.abs(at[..., 1] - chin - 0.06) < 0.03) & (at[..., 2] > self.body.joints["Head"][2] + 0.05)
        neck = blur((there & (at[..., 1] < chin) & (at[..., 1] > 1.3) & (np.abs(at[..., 0]) < 0.2)).astype(float), 14)[..., None] * share
        return sheet * (1 - neck) + (low[cheek].mean(0) * 0.86 + (sheet - low) * 0.5) * neck

    def _weather(self, sheet, k, look):
        """A life out of doors: sunk eyes, wind-burnt cheekbones and nose, dirt in the skin of face and hands."""
        at, there = self.spots(k)
        eyes = self.chunks["Eyes"].verts
        face = there & (at[..., 1] > self.body.joints["Head"][1] - 0.03)
        near = np.zeros(face.shape)
        for s in (1, -1):
            c = eyes[eyes[:, 0] * s > 0].mean(0)
            r = np.hypot((at[..., 0] - c[0] + s * 0.004) / 0.023, (at[..., 1] - c[1] + 0.003) / 0.0165)
            near = np.maximum(near, np.exp(-r ** 2.4 * 0.8) * (at[..., 2] > c[2] - 0.02))
        near = blur(near * face, 4)[..., None] * look.get("sockets", 0.5)
        sheet = sheet * (1 - near * np.array([0.52, 0.62, 0.58]))
        c = eyes.mean(0)
        x, y = np.abs(at[..., 0]), at[..., 1] - c[1]
        burnt = np.exp(-((x - 0.036) / 0.02) ** 2 - ((y + 0.032) / 0.02) ** 2) + np.exp(-(x / 0.013) ** 2 - ((y + 0.038) / 0.022) ** 2) + 0.5 * np.exp(-((y - 0.045) / 0.02) ** 2 - (x / 0.05) ** 2)
        burnt = blur(np.clip(burnt, 0, 1) * face, 6)[..., None] * look.get("burnt", 0.4)
        sheet = sheet * (1 - burnt * np.array([0.10, 0.36, 0.40]))
        n = np.tile(gear.noise(1024, 9, 51) * 0.6 + gear.noise(1024, 40, 52) * 0.35 + gear.noise(1024, 170, 53) * 0.3, (2, 1))
        patchy = look.get("patchy", 0.8)
        soil = np.clip(n * patchy + 0.15 + (0.8 - patchy) * 0.5, 0, 1)[..., None] * look.get("dirt", 0.4)
        return sheet * (1 - soil * np.array([0.42, 0.50, 0.58]))

    def _beard(self, k):
        """Where a beard would grow, with the pores in it: worked out on the face itself, not on the picture."""
        at, there = self.spots(k)
        mask = beard.grows(at, beard.mouth(self.base, self.body.verts, k.verts)) * there
        dots = np.random.default_rng(5).random(mask.shape)
        dots = blur((dots > 0.86).astype(float), 0.8)
        return np.clip(blur(mask, 5) * (0.45 + 1.7 * dots), 0, 1)

    def _cloth(self, name, spec, k):
        key = json_key(spec)
        if key in self.made:
            return self.made[key]
        g, size = self.body.clothes[name], spec.get("size", 1024)
        files = g.images
        raw = mh.image(self.store, files[spec["albedo"]], size)
        a = arr(raw.convert("RGB"))
        empty = spec.get("empty")
        if empty == "black":
            a = flood(a, thinner(luma(a) > 0.03))
        elif empty == "white":
            a = flood(a, thinner(luma(a) < 0.985))
        grey = luma(a)[..., None]
        a = grey + (a - grey) * spec.get("colour", 1.0)
        a = (a * np.array(spec.get("tint", [1, 1, 1])) * spec.get("gain", 1.0))
        a = np.clip(a, 0, 1) ** spec.get("gamma", 1.0)
        lum = luma(a)
        fine = lum - blur(lum, size / 170)
        if "normal" in spec:
            n = arr(mh.image(self.store, files[spec["normal"]], size).convert("RGB"))
            if spec.get("flip"):
                n[..., 1] = 1 - n[..., 1]
            d = bumps(lum, spec.get("bump", 1.5)) - 0.5
            n = n + d * [1, 1, 0]
        else:
            n = bumps(lum, spec.get("bump", 3.0))
        rough = np.clip(spec.get("rough", 0.92) - fine * spec.get("rough_var", 0.8), 0.2, 1.0)
        orm = np.stack([np.clip(1 + fine * 4, 0.45, 1), rough, np.zeros_like(rough)], -1)
        t = self.w
        m = t.material(name, t.image(img(a), name + "_albedo", 92), t.image(img(n), name + "_normal"),
                       t.image(img(orm).resize((size // 2, size // 2), Image.LANCZOS), name + "_orm", 90), double=True)
        self.made[key] = m
        return m

    def _fit(self, name, spec, k):
        sheet, draw, deep = plate.SHEETS[name]
        if sheet not in self.made:
            a, h, rough, metal = draw()
            t = self.w
            self.made[sheet] = t.material(sheet, t.image(img(a), sheet + "_albedo", 92), t.image(img(bumps(h, deep)), sheet + "_normal"),
                                          t.image(img(np.stack([np.ones_like(rough), rough, metal], -1)), sheet + "_orm", 92), double=True)
        return self.made[sheet]

    def _straps(self, name, spec, k):
        a, h, rough, metal = gear.leather()
        t = self.w
        orm = np.stack([np.clip(0.75 + 0.3 * h, 0.4, 1), rough, metal], -1)
        return t.material(name, t.image(img(a), name + "_albedo", 92), t.image(img(bumps(h, 1.1)), name + "_normal"),
                          t.image(img(orm).resize((512, 512), Image.LANCZOS), name + "_orm", 92), double=True)

    def _bone(self, name, spec, k):
        size, t = spec.get("size", 1024), self.w
        a, h, rough = bones.sheet(size)
        orm = np.stack([np.clip(1 + h * 0.7, 0.45, 1), rough, np.zeros_like(rough)], -1)
        return t.material(name, t.image(img(a), name + "_albedo", 93), t.image(img(bumps(h, 2.0)), name + "_normal"),
                          t.image(img(orm).resize((size // 2, size // 2), Image.LANCZOS), name + "_orm", 92))

    def _beards(self, name, spec, k):
        t, a = self.w, beard.strands()
        a[..., :3] *= np.array(spec.get("tint", [0.5, 0.4, 0.3]))
        return t.material(name, t.image(img(a), name + "_albedo"), rough=0.7, cut=0.4, double=True)

    def _hair(self, name, spec, k):
        g, size = self.body.clothes[name], spec.get("size", 1024)
        a = arr(mh.image(self.store, g.images[spec["albedo"]], size).convert("RGBA"))
        rgb = flood(a[..., :3], a[..., 3] > 0.5)
        rim = spec.get("border", 0)  # what touches the edge of the sheet comes back at the other side
        if rim:
            a[:rim, :, 3] = a[-rim:, :, 3] = a[:, :rim, 3] = a[:, -rim:, 3] = 0
        a[..., 3] **= spec.get("thick", 1.0)
        if "flat" in spec:
            mean = rgb[a[..., 3] > 0.5].mean(0)
            rgb = mean + (rgb - mean) * spec["flat"]
        if "crisp" in spec:  # the strands themselves
            grey = luma(rgb)
            rgb = np.clip(rgb + (grey - blur(grey, 5))[..., None] * spec["crisp"], 0, 1)
        rgb = np.clip(luma(rgb)[..., None] * np.array(spec.get("tint", [1, 1, 1])) * spec.get("gain", 1.0) + np.array(spec.get("floor", [0, 0, 0])), 0, 1)
        t = self.w
        return t.material(name, t.image(img(np.dstack([rgb, a[..., 3]])), name + "_albedo"), rough=0.6, cut=spec.get("cut", 0.4), double=True)

    def _eyes(self, name, spec, k):
        t = self.w
        a = arr(mh.image(self.store, spec["texture"], 512).convert("RGB")) * spec.get("gain", 0.85)
        return t.material(name, t.image(img(a), name + "_albedo", 92), rough=0.12)


def where(k, size):
    """For every pixel of a sheet, the point of the resting body it is painted on."""
    out, there = np.zeros((size[1], size[0], 3)), np.zeros((size[1], size[0]), bool)
    p = np.stack([k.uvs[:, 0] * size[0], (1 - k.uvs[:, 1]) * size[1]], 1)
    for t in k.tris:
        q = p[t]
        lo, hi = np.floor(q.min(0)).astype(int) - 1, np.ceil(q.max(0)).astype(int) + 2
        lo, hi = np.maximum(lo, 0), np.minimum(hi, size)
        e, f = q[1] - q[0], q[2] - q[0]
        det = e[0] * f[1] - e[1] * f[0]
        if abs(det) < 1e-9 or (hi <= lo).any():
            continue
        yy, xx = np.mgrid[lo[1]:hi[1], lo[0]:hi[0]] + 0.5
        dx, dy = xx - q[0, 0], yy - q[0, 1]
        a, b = (dx * f[1] - dy * f[0]) / det, (dy * e[0] - dx * e[1]) / det
        m = (a > -0.02) & (b > -0.02) & (a + b < 1.02)
        v = k.verts[t]
        r = v[0] + a[m][:, None] * (v[1] - v[0]) + b[m][:, None] * (v[2] - v[0])
        out[yy[m].astype(int), xx[m].astype(int)] = r
        there[yy[m].astype(int), xx[m].astype(int)] = True
    return out, there


def json_key(spec):
    return spec.get("share") or id(spec)


def four(w):
    """The four heaviest bones of each vertex."""
    j = np.argsort(-w, axis=1)[:, :4]
    x = np.take_along_axis(w, j, 1)
    x[x < 0.01] = 0
    return np.where(x > 0, j, 0), x / x.sum(1, keepdims=True)
