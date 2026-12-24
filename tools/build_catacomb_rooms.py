#!/usr/bin/env python3
"""Writes data/structures/sallow/catacomb_rooms.json: the vaults, niches, bones and lights of the five small rooms.

The rooms themselves are catacomb.json's; this hangs from the same origin. Run it again after changing a number here.
"""
import json
import math
import pathlib

F = -12.4  # floor
OUT = pathlib.Path(__file__).resolve().parent.parent / "data/structures/sallow/catacomb_rooms.json"
pieces = []


def add(name, kind, places, **params):
    pieces.append({"name": name, "group": name.split("_")[0], "kind": kind,
                   "repeat": [[round(float(v), 3) for v in row] for row in places], "params": params})


def vault(room, x0, x1, zs, spring, h):
    """Two flat arches along X on wall piers, and a pair of diagonal ribs over the bay between them."""
    mid, span = (x0 + x1) / 2, x1 - x0 - 1.4
    y, rise = F + spring, h - spring - 0.05
    add(room + "_arches", "rib", [[mid, y, z, 0] for z in zs], span=round(span, 2), rise=round(rise, 2), w=0.45, d=0.55, fill=round(h - spring, 2), mat="castle_wall")
    add(room + "_piers", "pillar", [[x, F, z, 0] for z in zs for x in (x0 + 0.36, x1 - 0.36)], radius=0.33, h=spring, sides=12, mat="castle_wall")
    deep = zs[1] - zs[0]
    turn = math.degrees(math.atan2(deep, span))
    add(room + "_ribs", "rib", [[mid, y, sum(zs) / 2, t] for t in (-turn, turn)], span=round(math.hypot(span, deep), 2), rise=round(rise, 2), w=0.26, d=0.28, mat="blocks")


def webs(room, x0, x1, z0, z1, h, corners, w=1.5):
    r = 0.27 + w * math.sqrt(0.5)
    rows = {"nw": [x0 + 0.27, z0 + r, 45], "se": [x1 - 0.27, z1 - r, 225], "sw": [x0 + 0.27, z1 - r, -45], "ne": [x1 - 0.27, z0 + r, 135]}
    add(room + "_webs", "cobweb", [[rows[c][0], F + h - 0.02, rows[c][1], rows[c][2]] for c in corners], w=w, h=w)


def burials(room, tag, x, z, facing, w, cols, seed, coffins, bones):
    """A wall of niches along X; `coffins` and `bones` are (column, row) pairs of what lies in them."""
    add("%s_loculi_%s" % (room, tag), "loculi", [[x, F, z, facing]], w=w, h=2.9, t=1.0, cols=cols, rows=3, mat="castle_wall")
    spot = lambda c, r: [x + (c - (cols - 1) / 2) * w / cols, F + 0.38 + r * 0.803, z]
    if coffins:
        add("%s_coffins_%s" % (room, tag), "coffin", [spot(c, r) + [90 + 3 * r - 2 * c] for c, r in coffins], w=0.52, d=1.5, seed=seed)
    add("%s_bones_%s" % (room, tag), "skulls", [spot(c, r) + [70 * r + 40 * c] for c, r in bones], count=8, radius=0.36, seed=seed + 1)


def candles(name, rows, count=7, radius=0.28, seed=3):
    add(name, "candles", rows, count=count, radius=radius, seed=seed, energy=0.75, range=4.2, day=1.0)


# The vestibule: two arches across, and what the last mourners left.
for x in (-29.2, -22.5):
    add("vestibule_arch_%d" % abs(int(x)), "rib", [[x, F + 2.0, 0, 90]], span=6.6, rise=1.35, w=0.42, d=0.5, fill=1.4, mat="castle_wall")
    add("vestibule_piers_%d" % abs(int(x)), "pillar", [[x, F, z, 0] for z in (-3.64, 3.64)], radius=0.33, h=2.0, sides=12, mat="castle_wall")
candles("vestibule_candles", [[-30.6, F, 3.1, 20]])
add("vestibule_skulls", "skulls", [[-30.7, F, -3.2, 0], [-22.0, F, 3.2, 90]], count=7, radius=0.34, seed=21)
webs("vestibule", -31.5, -21.5, -4, 4, 3.4, ["sw", "ne"])

# The ossuary: its four pillars carry a net of arches; the heap in the middle has skulls on it at last.
px, pz, y = (-30.5, -24.5), (-22.5, -17.5), F + 2.1
A = dict(rise=1.2, w=0.36, d=0.46, fill=1.3, mat="castle_wall")
add("ossuary_arcade_x", "rib", [[-27.5, y, z, 0] for z in pz], span=5.2, **A)
add("ossuary_arcade_z", "rib", [[x, y, -20, 90] for x in px], span=4.2, **A)
add("ossuary_aisle_x", "rib", [[x, y, z, 0] for z in pz for x in (-32.32, -22.68)], span=2.85, **A)
add("ossuary_aisle_z", "rib", [[x, y, z, 90] for x in px for z in (-24.32, -15.68)], span=2.85, **A)
turn = math.degrees(math.atan2(5.0, 6.0))
add("ossuary_ribs", "rib", [[-27.5, y, -20, t] for t in (-turn, turn)], span=7.0, rise=1.26, w=0.24, d=0.26, mat="blocks")
add("ossuary_skulls", "skulls", [[-28.0, F, -20.4, 0], [-28.9, F, -19.2, 120], [-27.9, F, -21.6, 200]], count=20, radius=0.8, seed=31)
add("ossuary_skulls_feet", "skulls", [[-31.2, F, -22.9, 0], [-23.9, F, -23.2, 80], [-31.1, F, -16.9, 190], [-23.8, F, -16.9, 260]], count=8, radius=0.4, seed=32)
candles("ossuary_candles", [[-29.8, F, -20.9, 0], [-24.4, F, -21.7, 130]], seed=9)
add("ossuary_chain", "chain_lamp", [[-27.5, F + 3.35, -20, 0]], drop=0.95, radius=0.42, fire=True, seed=5, energy=1.7, range=9.0, day=1.0)
webs("ossuary", -34, -21, -26, -14, 3.4, ["nw", "se", "ne"])

# The hall of rest: long arches from the west wall to the two pillars, and the poor in the walls behind the tombs.
R = dict(rise=1.4, w=0.42, d=0.5, fill=1.5, mat="castle_wall")
add("rest_arches", "rib", [[-48.14, F + 2.1, z, 0] for z in (-2.6, 2.6)], span=8.3, **R)
add("rest_arches_e", "rib", [[-42.48, F + 2.1, z, 0] for z in (-2.6, 2.6)], span=1.45, **R)
add("rest_piers", "pillar", [[-52.64, F, z, 0] for z in (-2.6, 2.6)], radius=0.33, h=2.1, sides=12, mat="castle_wall")
turn = math.degrees(math.atan2(5.2, 8.3))
add("rest_ribs", "rib", [[-48.14, F + 2.1, 0, t] for t in (-turn, turn)], span=9.8, rise=1.44, w=0.26, d=0.28, mat="blocks")
burials("rest", "n", -50.1, -5.25, 0, 4.4, 2, 41, [(0, 0), (1, 1), (0, 2)], [(1, 0), (0, 1), (1, 2)])
burials("rest", "s", -50.7, 5.25, 180, 4.2, 2, 43, [(1, 0), (0, 1)], [(0, 0), (1, 1), (0, 2), (1, 2)])
candles("rest_candles", [[-49.4, F, -3.6, 0], [-49.5, F, 3.4, 90], [-42.4, F, 4.9, 200]], count=8, seed=12)
webs("rest", -53, -41.5, -6, 6, 3.6, ["ne", "se"])

# The drowned vault: heaved floor, coffins the water once floated off their shelves.
vault("drowned", -54, -41, (19.4, 24.6), 2.0, 3.4)
burials("drowned", "n", -51.1, 16.75, 180, 4.4, 2, 51, [(1, 0), (0, 2)], [(0, 1), (1, 2)])
burials("drowned", "s", -51.0, 27.25, 0, 4.4, 2, 53, [(0, 1)], [(1, 0), (0, 2), (1, 1)])
add("drowned_adrift", "coffin", [[-50.6, F, 21.6, 68], [-41.95, F, 18.9, 12], [-52.7, F, 23.0, 160]], w=0.55, d=1.7, seed=55)
add("drowned_flags", "flags", [[-49.5, F, 21.6, 15], [-44.6, F, 23.6, 100]], w=5.0, d=5.0, count=8, seed=56)
candles("drowned_candles", [[-42.0, F, 24.9, 0]], count=5, seed=14)
webs("drowned", -54, -41, 16, 28, 3.4, ["ne", "sw"], 1.8)

# The embalmers' room: the table under its lamp, the shelved dead behind it.
vault("embalmers", -29, -17, (19.2, 24.8), 2.0, 3.4)
burials("embalmers", "s", -22.6, 27.25, 0, 6.6, 3, 61, [(0, 0), (2, 0), (1, 1), (0, 2)], [(1, 0), (0, 1), (2, 1), (2, 2)])
add("embalmers_lamp", "chain_lamp", [[-23.0, F + 3.35, 24.2, 0]], drop=0.9, radius=0.42, fire=True, seed=6, energy=1.7, range=9.0, day=1.0)
candles("embalmers_candles", [[-22.2, F + 0.85, 24.7, 0], [-18.0, F, 24.6, 60]], count=5, radius=0.2, seed=15)
add("embalmers_skulls", "skulls", [[-23.7, F + 0.85, 24.4, 30]], count=4, radius=0.24, seed=62)
add("embalmers_skulls_floor", "skulls", [[-27.9, F, 25.9, 0], [-17.9, F, 17.0, 90]], count=9, radius=0.42, seed=63)
webs("embalmers", -29, -17, 16, 28, 3.4, ["nw", "ne"])

# The passages: a rib every three metres or so, so a corridor has a rhythm and a ceiling.
P = dict(span=2.5, rise=0.95, w=0.28, d=0.36, fill=1.0, mat="castle_wall")
along_x = [[x, F + 2.0, 0, 90] for x in (-39.5, -36.5, -33.5)] + [[x, F + 2.0, 22, 90] for x in (-38, -35, -32, -14, -10.5, -7, -3.5, 0, 3.5)]
along_z = [[-47, F + 2.0, z, 0] for z in (8.5, 11, 13.5)] + [[-24.5, F + 2.0, z, 0] for z in (7, 10, 13)]
add("passage_ribs", "rib", along_x + along_z, **P)
add("passage_webs", "cobweb", [[-46.2, F + 2.98, 12.6, 0], [-9.9, F + 2.98, 23.2, 180]], w=0.9, h=0.9)
candles("passage_candles", [[-35.0, F, 23.0, 0], [-7.0, F, 21.0, 120], [-37.0, F, -1.0, 40]], count=4, radius=0.16, seed=16)

OUT.write_text(json.dumps({"_comment": "Written by tools/build_catacomb_rooms.py; edit that. Vaults, burial niches, bones and candles for the small rooms and passages of catacomb.json, from the same origin. A site of its own so that the hall's layout stays as its tests know it.",
                           "name": "sallow_catacomb_rooms", "pieces": pieces}, indent=1).replace("\n    ", " ").replace("\n   ]", "]") + "\n", encoding="utf8", newline="\n")
print(len(pieces), "pieces,", sum(len(p["repeat"]) for p in pieces), "placements")
