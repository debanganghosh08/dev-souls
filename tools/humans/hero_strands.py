"""The picture on the hair cards of the women seen close: twelve strips side by side, roots up, no two alike and none with a
straight side. Every strip is drawn hair by hair, each with a length, a shade and a way of its own; they gather to strands toward
the tip, with air between them, and run out one after the other."""
import numpy as np
from scipy import ndimage as nd
from tailor import ease

COLUMNS = 12
# count: hairs; wide: share of the strip they fill at root and tip; knots: strands they gather to, and how much; ends: how far up
# the shortest stops; fat: pixels; stray: share of hairs that go their own way
MASS = dict(count=310, wide=(0.90, 0.74), knots=9, gather=0.45, ends=0.30, fat=(1.0, 2.6), stray=0.06, begins=0.30)
LOCK = dict(count=150, wide=(0.76, 0.36), knots=5, gather=0.62, ends=0.32, fat=(0.9, 2.3), stray=0.13, begins=0.26)
STRIPS = [MASS, MASS | dict(count=285, knots=7, gather=0.55), MASS | dict(count=260, knots=11, gather=0.5, ends=0.36),
          LOCK, LOCK | dict(count=130, knots=4, wide=(0.66, 0.24)), LOCK | dict(count=165, knots=7, wide=(0.76, 0.40), gather=0.5),
          LOCK | dict(count=118, knots=3, wide=(0.58, 0.20)), LOCK | dict(count=138, knots=6, wide=(0.72, 0.36), ends=0.42), LOCK | dict(count=108, knots=5, wide=(0.74, 0.44), gather=0.7, stray=0.2),
          dict(count=13, wide=(0.80, 0.60), knots=5, gather=0.4, ends=0.6, fat=(1.2, 1.9), stray=0.5, begins=0.2),
          dict(count=44, wide=(0.92, 1.0), knots=22, gather=0.15, ends=0.42, fat=(0.8, 1.6), stray=0.45, begins=0.34),
          dict(count=9, wide=(0.60, 0.60), knots=9, gather=0.0, ends=0.45, fat=(1.2, 1.8), stray=0.0, begins=0.1, wound=5.0)]


def sheet(w=4092, h=2048, seed=33):
    """R: each hair's own shade, G: its light, B: how far it leans to the side (0.5: straight down), A."""
    from PIL import Image
    W, rows = w // COLUMNS, np.arange(h)
    v = (rows + 0.5) / h
    out = np.zeros((h, w, 4), "f4")
    for col, s in enumerate(STRIPS):
        rng = np.random.default_rng([seed, col])
        n, knots = s["count"], s["knots"]
        a, own, lit, lean = np.zeros((h, W), "f4"), *(np.full((h, W), 0.5, "f4") for _ in range(3))
        # where a hair stands at the root: close in the middle, thinning out to both sides
        at = np.sort(np.where(rng.random(n) < 0.72, rng.uniform(-0.42, 0.42, n), rng.normal(0, 0.30, n)).clip(-0.68, 0.68))
        heart = np.sort(rng.uniform(-0.46, 0.46, knots) * 0.5 + np.linspace(-0.46, 0.46, knots) * 0.5)
        whose = np.abs(at[:, None] + rng.normal(0, 0.05, (n, 1)) - heart[None]).argmin(1)
        drift = [(rng.uniform(0, 6.3, 3), rng.normal(0, 1, 3)) for _ in range(knots)]
        shade, glow, reach = rng.normal(0, 0.09, knots), rng.normal(0, 0.07, knots), rng.uniform(0.80, 1.0, knots)
        across = np.interp(v, [0, 0.35, 1], [s["wide"][0], s["wide"][0], s["wide"][1]])
        order = rng.permutation(n)
        for rank, i in enumerate(order):
            b, r, g = whose[i], rng.random(10), rng.normal(0, 1, 6)
            ph, am = drift[b]
            pull = s["gather"] * ease(0.05, 0.85, v) * (0.75 + 0.4 * r[0])
            line = at[i] * (1 - pull) + heart[b] * pull
            line = line + ease(0.0, 0.5, v) * (0.035 * am[0] * np.sin(5.2 * v + ph[0]) + 0.022 * am[1] * np.sin(10.7 * v + ph[1]))
            line = line + 0.013 * g[0] * np.sin(6.3 * (0.7 + r[1]) * v + 6.3 * r[2]) + 0.0045 * g[1] * np.sin(6.3 * (4 + 4 * r[3]) * v + 6.3 * r[4])
            if r[5] < s["stray"]:
                line = line + 0.13 * g[2] * ease(0.05, 0.9, v) * np.sin(4.5 * v + 6.3 * r[6])
            if s.get("wound"):
                line = line + 0.20 * ease(0.05, 0.3, v) * (0.7 + 0.5 * r[6]) * np.sin(6.3 * s["wound"] * (0.8 + 0.4 * r[1]) * v + 6.3 * r[2])
            x = (0.5 + line * across) * W
            outer = np.clip(np.abs(at[i]) / 0.5, 0, 1.2)
            end = reach[b] - (1 - s["ends"]) * r[7] ** 1.6 * (0.55 + 0.45 * outer) * (0.8 if col < 9 else 1.0)
            begin = s["begins"] * r[8] ** 1.6
            thick = 0.5 * np.interp(r[9], [0, 0.5, 1], [s["fat"][0], (s["fat"][0] * 1.6 + s["fat"][1]) / 2.6, s["fat"][1]])
            half = thick * np.sqrt(ease(end + 0.01, end - 0.38, v)) * ease(begin - 0.012, begin + (0.10 if col < 9 else 0.035), v)
            top = rank / n  # those drawn last lie on top
            value = (0.5 + shade[b] + 0.15 * g[3], np.clip((0.36 + 0.26 * top + glow[b] + 0.12 * g[4]) * (1.06 - 0.22 * outer ** 2) * (1 + 0.16 * np.sin(6.3 * (1.5 + 1.5 * r[1]) * v + ph[2] + 1.5 * r[2])), 0.08, 1), np.clip(np.gradient(x) * 0.30, -1, 1) * 0.5 + 0.5)
            j0 = np.floor(x - 0.5).astype(int)
            for d in range(-2, 4):
                j = j0 + d
                cover = np.clip(half + 0.5 - np.abs(j + 0.5 - x), 0, 1) * np.minimum(1, half * 2.2) * ((j >= 2) & (j < W - 2))
                q = np.clip(j, 0, W - 1)
                for c, x_ in zip((own, lit, lean), value):
                    c[rows, q] += (x_ - c[rows, q]) * cover
                a[rows, q] = 1 - (1 - a[rows, q]) * (1 - cover)
        for reach_ in (2, 6, 20, 60):  # empty places take the colour of the hairs beside them
            k = nd.uniform_filter(a, (1, 2 * reach_ + 1)) + 1e-4
            for c in (own, lit, lean):
                near = nd.uniform_filter(c * a, (1, 2 * reach_ + 1)) / k
                c[:] = np.where((a < 0.02) & (k > 0.004), near, c)
        out[:, col * W:(col + 1) * W] = np.stack([own, lit, lean, a], -1)
    return Image.fromarray((out.clip(0, 1) * 255 + 0.5).astype("u1"), "RGBA")
