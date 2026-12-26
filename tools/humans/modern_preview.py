"""Flat pictures of the modern outfits without Godot (tools/build_modern.py --preview DIR): a painter's sort, one colour a
surface. Good for looking at cuts and clipping in seconds; the real look is seen in the game."""
import os

import numpy as np
from PIL import Image, ImageDraw

SKIN = (224, 172, 148)


def _colour(said, dye, accent):
    said = {"dye": dye, "accent": accent, "dye dark": dye, "dye pale": dye, "": "#888888"}.get(said, said)
    return tuple(int(said[k:k + 2], 16) for k in (1, 3, 5))


def figure(form, got, spec, book, turn, size=(300, 620)):
    tris, cols, order = [], [], []
    names = list(spec["parts"]) + [book["skin"][b] for b in spec["bare"]]
    base = [(form.v, form.tris, None, 0.05)]
    layers = [(p.verts, p.tris, _colour(str((spec["parts"].get(n, {}).get(kind) or book["surfaces"].get(kind) or spec["parts"].get(n, {})).get("tint", "")) if not n.startswith("M_Skin") else "", spec["dye"], spec["accent"]) if not n.startswith("M_Skin") else SKIN,
               0.05 if n.startswith("M_Skin") else float(book["under"].get(kind if kind == "Shorts" else n, 0.0))) for n in names for p, kind in got[n]]
    head = form.v[:, 1] > 1.56
    hand = form.arm > 0.9
    c, s = np.cos(turn), np.sin(turn)
    light = np.array([0.35, 0.5, 0.8])
    img = Image.new("RGB", size, (60, 62, 66))
    d = ImageDraw.Draw(img)
    every = []
    for v, t, colour, under in base + layers:
        if colour is None:  # of the body only head and hands, the rest in grey so that holes show red
            keep = (head | hand)[t].all(1) | True
            colour_of = np.where((head | (form.limb(form.v)[0] > 0.42) & (form.arm > 0.5))[t].all(1)[:, None], np.array(SKIN)[None], np.array((200, 40, 40))[None])
        else:
            keep, colour_of = np.ones(len(t), bool), np.tile(np.array(colour)[None], (len(t), 1))
        p = np.stack([v[:, 0] * c + v[:, 2] * s, v[:, 1], -v[:, 0] * s + v[:, 2] * c], 1)
        q = p[t]
        n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
        shade = 0.35 + 0.65 * np.abs(n @ light)
        every.append((q[keep], (colour_of * shade[:, None])[keep], q[keep][..., 2].mean(1) - under))
    q = np.concatenate([e[0] for e in every])
    col = np.concatenate([e[1] for e in every])
    depth = np.concatenate([e[2] for e in every])
    k = size[1] / 1.95
    for i in np.argsort(depth):
        pts = [(size[0] / 2 + x * k, size[1] - 12 - y * k) for x, y, _ in q[i]]
        d.polygon(pts, fill=tuple(int(a) for a in np.clip(col[i], 0, 255)))
    return img


def sheets(form, got, book, path, per=6):
    ids = list(book["dresses"])
    for at in range(0, len(ids), per):
        row = ids[at:at + per]
        out = Image.new("RGB", (300 * 3 * len(row), 650), (40, 40, 44))
        for k, i in enumerate(row):
            for j, turn in enumerate((0.0, np.pi / 2, np.pi)):
                out.paste(figure(form, got, book["dresses"][i], book, turn), (k * 900 + j * 300, 30))
            ImageDraw.Draw(out).text((k * 900 + 8, 8), i, fill=(255, 255, 255))
        os.makedirs(os.path.dirname(path), exist_ok=True)
        out.save(f"{path}_{at // per}.jpg", quality=88)
