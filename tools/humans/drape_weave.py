"""The fine cloth of the draped wardrobe (W28), our own: tiles of 5 cm at 512 points, what the shader lays over the baked
folds. jersey: small knit stitches in slanted pairs; rib: the same knit in fine upright ribs; cotton: a plain weave; leather: a fine pebble; swim: a very fine rib."""
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from drape_net import IMPORT  # noqa: E402

N = 512


def soft(wide, seed):
    a = np.random.default_rng(seed).normal(size=(N, N))
    a = ndimage.gaussian_filter(a, wide, mode="wrap")
    return a / a.std()


def height(kind):
    y, x = np.mgrid[0:N, 0:N] / N
    if kind == "jersey":
        c, r = 40, 56
        u, v = x * c, y * r
        leg = np.abs(np.mod(u, 1) - 0.5) * 2
        h = np.sin(np.pi * np.mod(v + leg * 0.55, 1)) ** 0.7 * (1 - leg ** 4) * 0.5
        return h + 0.10 * soft(1.2, 1) + 0.35 * soft(9, 2)
    if kind == "rib":  # one row of stitches up, one back, every 2.5 mm
        c, r = 20, 44
        leg = np.abs(np.mod(x * c, 1) - 0.5) * 2
        up = np.cos(np.pi * leg) * 0.5 + 0.5
        knit = np.sin(np.pi * np.mod(y * r + leg * 0.7, 1)) ** 0.7
        return 1.5 * up + 0.45 * knit * up + 0.08 * soft(1.2, 1) + 0.45 * soft(10, 2)
    if kind == "cotton":
        c = 64
        u, v = x * c, y * c
        over = np.mod(np.floor(u) + np.floor(v), 2)
        h = np.where(over > 0, np.sin(np.pi * np.mod(u, 1)), np.sin(np.pi * np.mod(v, 1))) * 0.45
        slub = ndimage.gaussian_filter(np.random.default_rng(4).normal(size=(N, N)), (0.6, 14), mode="wrap") * 3 + ndimage.gaussian_filter(np.random.default_rng(5).normal(size=(N, N)), (14, 0.6), mode="wrap") * 3
        return h + 0.30 * slub + 0.55 * soft(11, 3)
    if kind == "leather":
        p = np.random.default_rng(6).random((900, 2)) * N
        q = np.concatenate([p + [a * N, b * N] for a in (-1, 0, 1) for b in (-1, 0, 1)])
        from scipy.spatial import cKDTree
        g = np.stack(np.mgrid[0:N, 0:N], -1).reshape(-1, 2)
        d = cKDTree(q).query(g, k=2)[0]
        return np.clip((d[:, 1] - d[:, 0]) / 6, 0, 1).reshape(N, N) ** 0.6 * 0.8 + 0.12 * soft(1.0, 7) + 0.25 * soft(12, 8)
    return 0.30 * np.sin(2 * np.pi * 72 * x) + 0.12 * soft(1.0, 9) + 0.30 * soft(14, 10)


def main(folder):
    os.makedirs(folder, exist_ok=True)
    for kind, deep in (("jersey", 0.55), ("rib", 0.55), ("cotton", 0.55), ("leather", 0.9), ("swim", 0.5)):
        h = height(kind)
        gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * deep, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * deep
        n = np.stack([-gx, -gy, np.ones_like(h)], -1)
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        path = os.path.join(folder, f"weave_{kind}.png")
        Image.fromarray(np.round((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(path, optimize=True)
        if not os.path.exists(path + ".import"):
            open(path + ".import", "w", encoding="utf8", newline="\n").write(IMPORT % 1)


if __name__ == "__main__":
    main(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures", "modern"))
