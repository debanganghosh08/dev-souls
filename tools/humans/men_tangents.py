"""Tangents of a mesh with a uv for every corner, for hero_skin.bake: (normals, tangents, side) at the corners of every triangle."""
import numpy as np


def along(v, n, uv, tris):
    """The way u runs on the surface, and whether the picture lies mirrored there."""
    e1, e2 = v[tris[:, 1]] - v[tris[:, 0]], v[tris[:, 2]] - v[tris[:, 0]]
    d1, d2 = uv[tris[:, 1]] - uv[tris[:, 0]], uv[tris[:, 2]] - uv[tris[:, 0]]
    f = np.sign(d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1])[:, None]
    tu, tv = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * f, (e2 * d1[:, :1] - e1 * d2[:, :1]) * f
    t, b = np.zeros_like(v), np.zeros_like(v)
    for k in range(3):
        np.add.at(t, tris[:, k], tu)
        np.add.at(b, tris[:, k], tv)
    t = t - n * (t * n).sum(1, keepdims=True)
    lost = np.linalg.norm(t, axis=1) < 1e-12
    t[lost] = np.cross(n[lost], [0.31, 0.2, 0.93])
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-12)
    return t, np.where((np.cross(n, t) * b).sum(1) < 0, -1.0, 1.0)


def of(m, uv):
    n = m.normals()
    key = np.round(np.concatenate([m.vi[:, None], uv * 16384], 1)).astype(np.int64)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    inv, k = inv.ravel(), m.vi[first]
    t, side = along(m.v[k], n[k], uv[first], inv[m.corners])
    c = inv[m.corners]
    return n[k][c], t[c], side[c]
