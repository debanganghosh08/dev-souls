"""Beards for tools/build_humans.py: a few skins of hair standing off the jaw, each thinner than the one below, cut out
of one sheet of strands. No source files. Metres, y up, facing +z."""
import numpy as np

import gear
import geom
from tailor import ease


def grows(at, lips, high=0.0, nose=None):
    """0..1 where a beard grows at a point of the face. `lips` is (height, foremost depth) of the mouth."""
    x, y, z = np.abs(at[..., 0]), at[..., 1] - lips[0], lips[1] - at[..., 2]
    line = np.interp(z, [0.0, 0.015, 0.045, 0.075, 0.10, 0.12], [0.020, 0.018, -0.004 + high, 0.016 + high, 0.06, 0.085])
    soft = lambda v, w: np.clip(v / w + 0.5, 0, 1)
    mask = soft(line - y, 0.014) * soft(y + 0.085, 0.05) * soft(0.135 - z, 0.02)
    if nose is not None:  # none on the nose, however far it hangs
        mask = mask * (1 - soft(0.019 - x, 0.008) * soft(y - nose, 0.006) * soft(0.03 - z, 0.01))
    return mask * (1 - soft(1 - np.hypot(x / 0.029, (y + 0.001) / 0.0105), 0.35))


def mouth(base, verts, skin):
    y = base.joint(verts, "joint-mouth")[1]
    return y, skin[(np.abs(skin[:, 0]) < 0.01) & (np.abs(skin[:, 1] - y) < 0.01), 2].max()


def make(base, body, skin, spec):
    """-> verts, normals, tris, uvs, weights, thinness. `skin` is the face as it is worn, `length` the hair at the chin."""
    lips = mouth(base, body.verts, skin.verts)
    m = grows(skin.verts, lips, spec.get("high", 0.004), spec.get("nose"))
    keep = (m[skin.tris] > 0.12).all(1)
    used, inv = np.unique(skin.tris[keep], return_inverse=True)
    t = inv.reshape(-1, 3)
    if len(t) > spec.get("tris", 420):
        t = geom.decimate(skin.verts[used], skin.normals[used], t, spec.get("tris", 420))
        few, t = geom.compact(t, len(used))
        used = used[few]
    p, n, w, m = skin.verts[used], skin.normals[used], skin.weights[used], m[used]
    y, z = p[:, 1] - lips[0], lips[1] - p[:, 2]
    long = spec["length"]
    # the chin carries most of it, the lip and the cheeks little
    chin = ease(0.0, -0.035, y) * ease(0.085, 0.03, z)
    grow = np.minimum(0.006 + 0.10 * long + long * chin, 0.004 + long)
    fall = np.stack([p[:, 0] * -1.2, np.full(len(p), -1.0), np.full(len(p), 0.32)], 1)
    fall /= np.linalg.norm(fall, axis=1, keepdims=True)
    layers = spec.get("layers", 5)
    out = [[], [], [], [], [], []]
    for k in range(layers):
        f = (k + 0.35) / layers
        away = n * (0.0015 + 0.35 * np.minimum(grow, 0.03) * f * 1.6)[:, None] + fall * (grow * f * ease(0.004, 0.03, grow) )[:, None]
        q = p + away * (0.4 + 0.6 * np.clip(m * 1.5, 0, 1))[:, None]
        out[0].append(q)
        out[1].append(n)
        out[2].append(t + k * len(p))
        out[3].append(np.stack([np.arctan2(p[:, 0], p[:, 2] - lips[1] + 0.075) * 0.55, (q[:, 1] - lips[0]) * 3.0 + 0.5], 1))
        out[4].append(w)
        out[5].append(np.clip(m * 1.6, 0, 1) * (1.0 - 0.62 * k / layers))
    return [np.concatenate(o) for o in out]


def strands(n=512):
    """-> rgba: hair falling down the sheet, repeating both ways; alpha is how far out a strand reaches."""
    rng = np.random.default_rng(9)
    f = np.fft.fft2(rng.standard_normal((n, n)))
    ky, kx = np.fft.fftfreq(n)[:, None] * n, np.fft.fftfreq(n)[None] * n
    x = np.fft.ifft2(f * np.exp(-(ky / 17.0) ** 2) * np.exp(-((np.abs(kx) - 75) / 45.0) ** 2)).real
    x = x / x.std() + 0.55 * gear.noise(n, 12, 41)
    order = np.argsort(np.argsort(x.ravel())).reshape(n, n) / (n * n)
    tone = np.clip(0.62 + 0.20 * x + 0.10 * gear.noise(n, 30, 42), 0.12, 1.1)
    return np.dstack([tone, tone, tone, 0.25 + 0.75 * order])
