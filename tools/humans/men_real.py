"""The realistic man of Blender's Human Base Meshes (CC0, read by read_base_men.py) for men_face.py. The sculpt has the same map as the woman's, face for face, so realistic.py does the laying once he stands in her
frame: his joints at her heights and his eyes at her eyes, a head being a head. Metres, y up, facing +z."""
import numpy as np
import realistic
from scipy.spatial import cKDTree
from tailor import ease

NAME = "body_male_realistic"
HER_EYE = realistic.EYE.copy()
HIS_EYE = np.array([0.03291, 1.5737, 0.12217])
RISE = HIS_EYE[1] - HER_EYE[1]
HER = {n: np.array(p) for n, p in realistic.JOINTS.items()}
_kept = {}


def raw(name, level):
    return realistic.Mesh(name, level)


def centres(m):
    k = lambda a: np.stack([np.add.reduceat(a[:, q], m.start) / m.total for q in range(a.shape[1])], 1)
    return k(m.uv), k(m.v[m.vi])


def match():
    """How far his skin lies from hers, at every vertex of the coarsest level of hers."""
    if "match" not in _kept:
        f, m = raw("body_female_realistic", 0), raw(NAME, 0)
        island = f.islands()
        d, k = cKDTree(centres(f)[0]).query(centres(m)[0])
        _kept["names"] = (cKDTree(centres(f)[0]), island)
        a, b = centres(f)[1], centres(m)[1]
        _kept["match"] = (a[k], b)  # hers, his: the middle of the same face
    return _kept["match"]


def joints():
    """His joints, found from how the flesh round hers has moved."""
    hers, his = match()
    out = {}
    for n, p in HER.items():
        w = np.exp(-(np.linalg.norm(hers - p, axis=1) / 0.05) ** 2 / 2)
        out[n] = p + ((his - hers) * w[:, None]).sum(0) / w.sum()
    return out


def stood(v):
    """His points with the heights of her joints."""
    j = joints()
    a = [0.0] + [j[n][1] for n in ("Foot", "LowerLeg", "UpperLeg", "UpperArm")] + [1.42 + RISE, 2.0 + RISE]
    b = [0.0] + [HER[n][1] for n in ("Foot", "LowerLeg", "UpperLeg", "UpperArm")] + [1.42, 2.0]
    out = v.copy()
    out[:, 1] = np.interp(v[:, 1], a, b)
    out[:, 2] += (HER_EYE[2] - HIS_EYE[2]) * ease(1.30, 1.42, out[:, 1])
    return out


def mesh(level):
    """One level of his sculpt in her frame; islands() tells its parts by the map, which is hers."""
    m = raw(NAME, level)
    m.v = stood(m.v)
    match()
    tree, island = _kept["names"]
    names = island[tree.query(centres(m)[0])[1]]
    # one island, one name: what most of it says
    k = np.unique(np.concatenate([m.vi[:, None], np.round(m.uv * 1e5)], 1).astype(np.int64), axis=0, return_inverse=True)[1].ravel()
    e = np.concatenate([m.corners[:, [0, 1]], m.corners[:, [1, 2]]])
    n = k.max() + 1
    sp = realistic.sp
    part = sp.csgraph.connected_components(sp.csr_matrix((np.ones(len(e)), (k[e[:, 0]], k[e[:, 1]])), (n, n)), directed=False)[1][k[m.start]]
    for q in np.unique(part):
        said, much = np.unique(names[part == q], return_counts=True)
        names[part == q] = said[np.argmax(much)]
    m.islands = lambda: names
    return m
