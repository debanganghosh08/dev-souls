"""The sheet Men_hair of tools/build_men.py: eight cards side by side, roots up, for hair of a few centimetres: locks of some hairs, wide
enough to be seen from a few steps, each running out in a point.
0-1 close and even, 2 four bundles, 3 loose bundles, 4 the few hairs of an edge, 5 a beard's close curls, 6 its loose ones, 7 short bristles.
R each hair's own shade, G its light, A."""
import numpy as np
from PIL import Image
from scipy import ndimage as nd
from tailor import ease

#         hairs, bundles, how far bundles draw together, wave (part of the width, turns), hair in points, where hairs end (from, to), roots spread down
KINDS = [(58, 14, 0.45, (0.012, 1.0), 4.6, (0.55, 1.0), 0.10), (50, 11, 0.55, (0.018, 1.3), 4.6, (0.50, 1.0), 0.12), (40, 8, 0.62, (0.024, 1.2), 4.8, (0.55, 1.0), 0.12),
         (32, 7, 0.60, (0.045, 1.6), 4.4, (0.45, 1.0), 0.16), (16, 9, 0.25, (0.030, 1.0), 3.4, (0.40, 1.0), 0.40), (46, 11, 0.50, (0.055, 2.2), 4.4, (0.50, 1.0), 0.16),
         (30, 8, 0.45, (0.075, 1.9), 4.2, (0.42, 1.0), 0.20), (22, 14, 0.15, (0.020, 0.6), 3.4, (0.40, 1.0), 0.42)]


def sheet(w=2048, h=1024, seed=31):
    n = len(KINDS)
    W, rows = w // n, np.arange(h)
    v = (rows + 0.5) / h
    out = np.zeros((h, w, 4), "f4")
    for col, (count, bundles, draw, (swing, turns), fat, ends, slip) in enumerate(KINDS):
        rng = np.random.default_rng([seed, col])
        own, lit, a = np.full((h, W), 0.5, "f4"), np.full((h, W), 0.45, "f4"), np.zeros((h, W), "f4")
        middle = (np.arange(bundles) + 0.5) / bundles + rng.normal(0, 0.10 / bundles, bundles)
        phase, speed, shade = rng.uniform(0, 6.3, bundles), rng.uniform(0.8, 1.25, bundles), rng.normal(0, 1, bundles)
        whose, up = rng.integers(bundles, size=count), rng.random(count)
        for i in np.argsort(up):
            b, r, g = whose[i], rng.random(8), rng.normal(0, 1, 5)
            x0 = np.clip(middle[b] + g[0] * 0.55 / bundles, 0.02, 0.98)
            tip = middle[b] * 0.86 + 0.07 + g[1] * 0.10 / bundles + 0.03 * g[2]
            k = draw * ease(0.0, 0.95, v)
            line = x0 * (1 - k) + tip * k + swing * ease(0, 0.2, v) * np.sin(6.283 * turns * speed[b] * v + phase[b] + 0.5 * g[3]) + 0.012 * np.sin(6.283 * (1 + 2 * r[0]) * v + 6.3 * r[1])
            line += 0.06 * g[4] * v ** 1.5 * (r[2] < 0.16)  # one that strays
            x = np.clip(line, 0.012, 0.988) * W
            end, begin = ends[0] + (ends[1] - ends[0]) * r[3] ** 0.6, slip * r[4]
            half = 0.5 * fat * (0.8 + 0.5 * r[5]) * ease(end, end - 0.55, v) * ease(begin - 0.005, begin + 0.02, v)
            tone = np.clip(0.5 + 0.12 * rng.normal() + 0.10 * shade[b], 0, 1)
            light = np.clip((0.26 + 0.34 * up[i] + 0.14 * r[6]) * (1 - 0.35 * np.abs(x0 - middle[b]) * bundles * 1.6) * np.interp(v, [0, 0.18, 1], [0.62, 0.95, 1.08]), 0.04, 1)
            j0 = np.floor(x - 0.5).astype(int)
            for d in (-1, 0, 1, 2):
                j = j0 + d
                cover = np.clip(half + 0.5 - np.abs(j + 0.5 - x), 0, 1) * np.minimum(1, half * 2.0) * ((j >= 1) & (j < W - 1))
                q = np.clip(j, 0, W - 1)
                own[rows, q] += (tone - own[rows, q]) * cover
                lit[rows, q] += (light - lit[rows, q]) * cover
                a[rows, q] = 1 - (1 - a[rows, q]) * (1 - cover)
        for reach in (2, 6, 20, 60):  # empty places take the colour of the hairs beside them
            k = nd.uniform_filter(a, (1, 2 * reach + 1)) + 1e-4
            for c in (own, lit):
                c[:] = np.where((a < 0.02) & (k > 0.004), nd.uniform_filter(c * a, (1, 2 * reach + 1)) / k, c)
        out[:, col * W:(col + 1) * W] = np.stack([own, lit, np.full_like(a, 0.5), a], -1)
    return Image.fromarray((out.clip(0, 1) * 255 + 0.5).astype("u1"), "RGBA")
