#!/usr/bin/env python3
"""Furnishes the standing houses: writes every piece whose name starts with "home_" (furniture), "pane_" (windows) or "leaf_" (doors) into their layouts.

Run it again after changing a number here; what it wrote before is replaced, nothing else in a layout is touched
except the pieces a house says it gives up (`drop`) or has moved (`move`). Places are layout metres: [x, y, z, yaw].
A wall piece looks along +Z at yaw 0, +X at 90, -Z at 180, -X at -90. tests/test_homes.gd walks through them all.
"""
import json
import math
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent / "data/structures"
F = 0.12  # a house's floor
OURS = ("home_", "pane_", "leaf_")  # names of the pieces this tool writes
BED = dict(w=1.9, h=0.42, d=0.88, mat="planks")
seed = 0


def put(name, kind, *places, **params):
    global seed
    seed += 1
    if kind not in ("block", "pew", "altar_cloth", "fireplace", "chain_lamp", "banner"):
        params.setdefault("seed", seed)
    return {"name": "home_" + name, "kind": kind, "repeat": [list(p) for p in places], "params": params}


def bed(*places):
    return put("bed", "block", *places, **BED)


def logs(*places, w=0.55, h=0.32, d=0.45):
    return put("log_pile", "block", *places, w=w, h=h, d=d, mat="timber")


def crates(*places, s=0.6):
    return put("crates", "block", *places, w=s, h=s * 0.9, d=s, mat="timber")


def cottage(mat):
    up = 2.1
    return [
        put("fireplace", "fireplace", [-1.2, F, -2.75, 0], w=1.0, h=1.72, mat=mat),
        logs([-0.1, F, -2.5, 0]),
        bed([1.2, F, -2.25, 0]),
        put("hung", "hung", [0.95, 1.99, -1.45, 0], w=1.3),
        put("table", "laid_table", [-1.72, F, -0.45, 90], w=1.25, d=0.72),
        put("stools", "stool", [-1.08, F, -0.7, 0], [-1.08, F, 0.05, 40]),
        put("dresser", "dresser", [0.05, F, 2.74, 180], w=0.95, h=1.75),
        put("rug", "rug", [0.05, F, 0.35, 90], w=1.7, d=1.15),
        put("tools", "tools", [-2.24, F, 1.75, 90]),
        # Up in the loft, clear of its middle: some of these cottages keep a chest to open there.
        put("crates", "block", [-1.9, up, -2.4, 6], w=0.6, h=0.5, d=0.6, mat="timber"),
        put("sacks", "sacks", [1.75, up, -2.45, 0], count=2),
    ]


HOUSES = {
    "houses/cottage_intact": dict(drop=["hearthstone", "hearth_fire"], pieces=cottage("stone")),
    "houses/cottage_intact_blocks": dict(drop=["hearthstone", "hearth_fire"], pieces=cottage("blocks")),
    "village/townhouse": dict(drop=["hearth_fire"], pieces=[
        put("fireplace", "fireplace", [2.6, F, -0.9, -90], w=1.3, h=2.66, mat="stone", energy=2.8, range=9.0),
        logs([2.3, F, 0.55, 90], w=0.8),
        put("table", "laid_table", [-0.55, F, -1.0, 90], w=2.0, d=0.85),
        put("benches", "block", [-1.3, F, -1.0, 90], [0.2, F, -1.0, 90], w=1.7, h=0.45, d=0.3, mat="planks"),
        put("dresser", "dresser", [-2.6, F, -1.0, 90], w=1.5, h=1.95),
        put("barrels", "barrel", [2.2, F, -3.2, 0], [1.55, F, -3.25, 0]),
        put("crates", "block", [-2.2, F, -3.2, 5], w=0.65, h=0.6, d=0.65, mat="timber"),
        put("sacks", "sacks", [-1.25, F, -3.25, 0], count=2),
        put("hung", "hung", [1.5, 2.62, -2.9, 0], [2.0, 2.62, 1.9, 90], w=1.4),
        put("rug", "rug", [1.3, F, -0.9, 0], w=1.3, d=1.7),
        put("chest", "chest", [-2.3, F, 1.6, 90]),
        put("shelf", "wall_shelf", [-2.6, 1.55, 1.6, 90], w=1.1),
        put("tools", "tools", [0.45, F, 3.59, 180]),
        # Upstairs, where they slept.
        bed([1.6, 2.92, 3.0, 0], [1.6, 2.92, 1.7, 0]),
        put("up_chest", "chest", [-2.3, 2.92, -1.6, 90]),
        put("up_rug", "rug", [0.1, 2.92, 0.4, 90], w=2.0, d=1.3),
        put("up_table", "laid_table", [-2.15, 2.92, 0.8, 90], w=1.0, d=0.65),
        put("up_stool", "stool", [-1.5, 2.92, 0.8, 0]),
        put("up_shelf", "wall_shelf", [2.6, 4.5, 0.0, -90], w=1.2),
    ]),
    "houses/shack_intact": dict(move={"hearth_fire": [-0.95, 0.14, -1.4]}, pieces=[
        bed([0.98, F, -0.95, 90]),
        put("table", "laid_table", [-1.12, F, 0.45, 90], w=0.85, d=0.52),
        put("stool", "stool", [-0.5, F, 0.6, 0]),
        put("hung", "hung", [0.6, 2.62, -1.2, 0], w=1.2),
        put("shelf", "wall_shelf", [0.35, 1.6, -1.94, 0], w=1.1),
        put("barrel", "barrel", [1.12, F, 1.5, 0], radius=0.27, h=0.78),
        put("rug", "rug", [-0.05, F, -0.35, 90], w=1.3, d=0.85),
    ]),
    "houses/shack_intact_plaster": dict(move={"hearth_fire": [-0.95, 0.14, -1.4]}, pieces=[
        bed([0.98, F, -0.95, 90]),
        put("table", "laid_table", [-1.12, F, 0.45, 90], w=0.85, d=0.52),
        put("stool", "stool", [-0.5, F, 0.6, 0]),
        put("hung", "hung", [0.6, 2.62, -1.2, 0], w=1.2),
        put("shelf", "wall_shelf", [0.35, 1.6, -1.94, 0], w=1.1),
        put("sacks", "sacks", [1.1, F, 1.45, 90], count=1),
        put("rug", "rug", [-0.05, F, -0.35, 90], w=1.3, d=0.85),
    ]),
    "houses/barn_intact": dict(pieces=[
        put("hay", "haystack", [-2.35, F, -4.3, 0], radius=1.4, h=1.9, sink=0.0),
        put("hay_loft", "haystack", [2.35, 2.7, -4.7, 0], radius=1.05, h=1.3, sink=0.0),
        put("hay_loose", "haystack", [-2.7, F, -1.6, 0], radius=0.8, h=0.75, sink=0.0),
        put("crates", "block", [3.4, F, 4.9, 4], [2.6, F, 5.35, -8], w=0.75, h=0.7, d=0.75, mat="timber"),
        put("crates_up", "block", [3.35, F + 0.74, 4.95, 14], w=0.6, h=0.55, d=0.6, mat="timber"),
        put("barrels", "barrel", [3.45, F, 3.9, 0], [3.4, F, 3.15, 30], radius=0.34, h=0.95),
        put("sacks", "sacks", [1.6, F, -5.5, 0], count=4),
        put("tools", "tools", [-3.93, F, 3.0, 90], [-3.93, F, 4.2, 90]),
        logs([-3.5, F, 0.9, 90], w=1.6, h=0.4, d=0.6),
        put("trough", "trough", [-3.4, F, 5.2, 90], w=1.4, d=0.55, h=0.5, mat="planks", sink=0.0),
    ]),
    "village/mill": dict(move={"hearth_fire": [1.95, 0.14, 0.95]}, pieces=[
        put("sacks", "sacks", [-1.45, F, 2.2, 0], count=3),
        put("sacks_b", "sacks", [0.2, F, -2.25, 0], count=2),
        put("barrel", "barrel", [2.2, F, -0.45, 0], radius=0.32, h=0.9),
        put("shelf", "wall_shelf", [-2.55, 1.6, -0.6, 90], w=1.3),
        put("tools", "tools", [-2.54, F, 1.95, 90]),
        put("crates", "block", [-0.75, F, -2.2, 8], w=0.6, h=0.55, d=0.6, mat="timber"),
    ]),
    # The watch's room at the foot of a tower: stairs up the west side, the door to the south.
    "towers/watchtower": dict(pieces=[
        put("bed", "block", [2.38, F, -1.75, 90], **BED),
        put("table", "laid_table", [2.4, F, 0.55, 90], w=1.1, d=0.65),
        put("stool", "stool", [1.75, F, 0.5, 0]),
        put("barrels", "barrel", [2.45, F, 2.4, 0], [1.8, F, 2.45, 40]),
        put("sacks", "sacks", [0.2, F, -2.55, 0], count=2),
        put("torch", "wall_torch", [2.86, 1.95, -0.6, -90], out=0.34, flame=0.3, energy=1.9, range=8.0, day=0.9),
        put("crates", "block", [2.15, 3.4, -2.2, 7], w=0.7, h=0.65, d=0.7, mat="timber"),
        put("up_torch", "wall_torch", [0.0, 5.1, -2.86, 0], out=0.34, flame=0.3, energy=1.7, range=7.5, day=0.8),
    ]),
    "keel/keel_lamp_tower": dict(pieces=[
        put("table", "laid_table", [2.4, F, 0.55, 90], w=1.1, d=0.65),
        put("stool", "stool", [1.75, F, 0.5, 0]),
        put("barrels", "barrel", [2.45, F, 2.4, 0], [1.8, F, 2.45, 40]),
        put("crates", "block", [2.3, F, -2.3, 7], w=0.7, h=0.65, d=0.7, mat="timber"),
        put("sacks", "sacks", [1.2, F, -2.5, 0], count=2),
        put("torch", "wall_torch", [2.86, 1.95, -0.6, -90], out=0.34, flame=0.3, energy=1.9, range=8.0, day=0.9),
    ]),
    "keel/keel_hold": dict(pieces=[
        put("barrels", "barrel", [-1.88, F, -2.85, 0], [-1.2, F, -2.9, 40], [-1.9, F, -2.12, 75]),
        put("crates", "block", [1.85, F, 0.2, 5], [1.86, F, -0.55, -9], w=0.68, h=0.62, d=0.68, mat="timber"),
        put("crate_top", "block", [1.86, F + 0.62, -0.12, 24], w=0.52, h=0.45, d=0.52, mat="timber"),
        put("sacks", "sacks", [-1.8, F, 0.1, 90], count=3),
        put("torch", "wall_torch", [-2.28, 1.75, 0.0, 90], out=0.3, flame=0.28, energy=2.0, range=8.0, day=0.95),
        put("shelf", "wall_shelf", [-2.28, 1.4, 2.35, 90], w=1.1),
    ]),
    "keel/keel_chapel": dict(pieces=[
        put("pews", "pew", *[[x, F, z, 0] for z in (0.3, 1.6) for x in (-1.45, 1.45)], w=1.7),
        put("runner", "rug", [0, F, 0.6, 0], w=1.0, d=5.4, style="runner"),
        put("cloth", "altar_cloth", [0, 0.9, -2.9, 0], w=1.0, d=0.7, drop=0.45),
        put("candles", "candles", [-0.55, 0.91, -2.9, 0], [0.55, 0.91, -2.9, 60], count=6, radius=0.18, energy=0.8, range=4.5, day=1.0),
        put("floor_candles", "candles", [-1.15, F, -2.95, 30], count=8, radius=0.26, energy=0.8, range=4.0, day=1.0),
        put("lamp", "chain_lamp", [0, 4.8, 0.8, 0], drop=2.1, radius=0.42, energy=2.2, range=9.0, seed=4),
    ]),
    "houses/watch_intact": dict(move={"hearth_fire": [0.82, 0.14, -0.82]}, pieces=[
        put("barrel", "barrel", [-0.92, F, 0.92, 0], radius=0.26, h=0.74),
        put("stool", "stool", [0.85, F, 0.1, 0]),
        put("shelf", "wall_shelf", [-1.24, 1.55, -0.3, 90], w=1.1),
        put("hung", "hung", [0.0, 2.95, -0.9, 0], w=1.3),
    ]),
    "hoar/monastery": dict(pieces=[
        put("runner", "rug", [0, 0.2, -15.6, 0], w=1.5, d=12.0, style="runner"),
        put("cloth", "altar_cloth", [0, 1.3, -23.2, 0], w=1.7, d=1.2, drop=0.7),
        put("banners", "banner", [-3.6, 5.2, -24.95, 0], [3.6, 5.2, -24.95, 0], w=1.3, h=3.6, seed=8),
        put("lamps", "chain_lamp", [0, 9.0, -13.2, 0], [0, 9.0, -19.2, 40], drop=5.2, radius=0.6, energy=2.8, range=13.0, seed=6),
        put("candles", "candles", [-2.1, 0.2, -23.0, 0], [2.1, 0.2, -23.0, 70], count=11, radius=0.42, energy=1.0, range=5.5, day=1.0),
        put("fire", "fireplace", [-8.7, 0.2, -13.2, 90], w=1.8, h=4.6, mat="castle_wall", energy=3.2, range=11.0),
        put("log_pile", "block", [-8.35, 0.2, -11.4, 90], w=1.2, h=0.45, d=0.6, mat="timber"),
        put("shelves", "bookcase", [8.7, 0.2, -13.0, -90], [8.7, 0.2, -21.3, -90], w=2.0, h=2.4),
        put("table", "laid_table", [-6.2, 0.2, -21.6, 0], w=2.6, d=0.9),
        put("chest", "chest", [6.6, 0.2, -24.6, 0]),
        # The court: a paved way from the gate to the hall and on to the cells, and the brothers' graves in the garth.
        put("way_gate", "floor_slab", [11.2, -0.08, 0, 0], w=16.6, d=2.6, t=0.2, mat="stone"),
        put("way_hall", "floor_slab", [0, -0.08, -5.6, 0], w=2.6, d=6.2, t=0.2, mat="stone"),
        put("way_hub", "setts", [0, 0.09, 0, 0], radius=3.0, foot=1.6, mat="stone"),
        put("way_cells", "floor_slab", [10.4, -0.08, 17.4, 0], w=17.4, d=2.4, t=0.2, mat="stone"),
        put("graves", "grave_mound", *[[x, 0, z, 90 + (x * 7 + z * 5) % 9 - 4] for z in (3.0, 5.6, 8.2, 10.8) for x in (-10.6, -6.6)],
            w=0.9, d=2.0, mat="stone", wood="planks"),
        put("grave_stones", "headstone", *[[x, -0.05, z, 90 + (x * 5 + z * 3) % 11 - 5] for z in (3.0, 5.6, 8.2, 10.8) for x in (-12.0, -8.0)],
            w=0.6, h=1.1, t=0.16, mat="stone"),
        put("abbots", "tomb", [-3.4, -0.05, 6.0, 4], [-3.4, -0.05, 9.4, -3], w=1.0, d=2.2, h=0.8, lid=1, mat="stone"),
        put("trees", "dead_tree", [-9.4, 0, -2.6, 40], [16.6, 0, 6.2, 200], h=6.8),
        put("lights", "torch_post", [3.6, 0, -2.0, 0], [14.6, 0, 2.0, 0], [-2.1, 0, -7.6, 0], [2.1, 0, -7.6, 0], h=2.0, sink=1.0),
        put("props_hall", "buttress", *[[9.3, 0, z, 90] for z in (-12.0, -22.5)], *[[-9.3, 0, z, -90] for z in (-12.0, -22.5)],
            [-6.4, 0, -8.7, 0], [6.4, 0, -8.7, 0], w=1.1, h=4.6, depth=1.3, mat="castle_wall"),
        put("water", "barrel", [7.8, 0, 18.3, 0], [13.6, 0, 18.35, 40], radius=0.34, h=0.95),
    ]),
    "village/chapel": dict(pieces=[
        put("pews", "pew", *[[x, 0.2, z, 0] for z in (-2.7, -1.35, 0.0, 1.35, 2.7, 4.05) for x in (-2.05, 2.05)], w=2.5),
        put("runner", "rug", [0, 0.2, 0.55, 0], w=1.25, d=10.4, style="runner"),
        put("cloth", "altar_cloth", [0, 1.2, -5.6, 0], w=1.3, d=0.9, drop=0.6),
        put("candles", "candles", [-0.72, 1.21, -5.6, 0], [0.72, 1.21, -5.6, 60], count=6, radius=0.2, energy=0.8, range=4.5, day=1.0),
        put("floor_candles", "candles", [-1.7, 0.2, -5.7, 0], [1.7, 0.2, -5.7, 80], count=9, radius=0.34, energy=0.9, range=4.8, day=1.0),
        put("banners", "banner", [-2.3, 5.4, -6.82, 0], [2.3, 5.4, -6.82, 0], w=1.0, h=3.3, seed=5),
        put("lamp", "chain_lamp", [0, 7.4, 0.6, 0], drop=3.6, radius=0.5, energy=2.4, range=11.0, seed=3),
    ]),
}


# Houses whose window holes get a casement; a ruin's stay holes.
GLAZED = ["houses/cottage_intact", "houses/cottage_intact_blocks", "houses/shack_intact", "houses/shack_intact_plaster",
          "village/townhouse", "village/mill", "village/chapel", "village/smithy"]


def casements(pieces):
    """One casement for every hole above knee height in a straight wall, facing out of the house."""
    sizes = {}
    for p in pieces:
        hole = p.get("params", {}).get("opening")
        if p["kind"] != "wall" or not hole or hole.get("sill", 0) < 0.5 or "at" not in p:
            continue
        yaw = p.get("yaw", 0) or 0
        a = math.radians(yaw)
        off = hole.get("offset", 0)
        x, y, z = p["at"][0] + off * math.cos(a), p["at"][1] + hole["sill"], p["at"][2] - off * math.sin(a)
        if x * math.sin(a) + z * math.cos(a) < 0:
            yaw += 180
        key = (hole["width"], hole["height"], p["params"]["t"])
        sizes.setdefault(key, []).append([round(x, 3), round(y, 3), round(z, 3), yaw % 360])
    return [{"name": "pane_%d" % k, "kind": "casement", "repeat": at, "params": {"w": w, "h": h, "t": t}}
            for k, ((w, h, t), at) in enumerate(sizes.items())]

# Houses whose doorways get a door standing open. "broken": what is left of one, hanging off a hinge.
DOORS = {"houses/cottage_intact": "", "houses/cottage_intact_blocks": "", "houses/shack_intact": "", "houses/shack_intact_plaster": "",
         "houses/barn_intact": "", "houses/watch_intact": "", "village/mill": "", "village/townhouse": "", "village/workshop_leanto": "",
         "keel/keel_chapel": "", "keel/keel_lamp_tower": "", "towers/lighthouse": "", "towers/watchtower": "", "hoar/monastery": "",
         "houses/cottage_ruined": "broken", "houses/cottage_ruined_blocks": "broken", "houses/shack_ruined": "broken",
         "houses/barn_ruined": "broken", "houses/watch_ruined": "broken", "towers/watchtower_ruined": "broken",
         "farrow/cot_ruin": "broken", "farrow/smoke_ruin": "broken"}
# Doorways that look towards the middle of the site, not away from it, and ones that stay a plain opening.
FACE_IN = {"hall_s", "cell_front_0", "cell_front_1", "cell_front_2"}
NO_DOOR = {"upper_east", "partition_wall", "parapet_gap", "terrace_rail_gap"}
OVERHEAD = ("roof", "gable", "rug", "floor_slab", "cobweb", "banner")


def doors(pieces, state):
    """A door for every doorway in a straight wall, folded back to whichever side has nothing standing there."""
    out = []
    for p in pieces:
        hole = p.get("params", {}).get("opening")
        if p["kind"] != "wall" or not hole or hole.get("sill", 0) > 0.3 or hole["height"] < 1.7 or "at" not in p or p["name"] in NO_DOOR:
            continue
        yaw = p.get("yaw", 0) or 0
        a = math.radians(yaw)
        off = hole.get("offset", 0) or 0
        x, z = p["at"][0] + off * math.cos(a), p["at"][2] - off * math.sin(a)
        if (p["at"][0] * math.sin(a) + p["at"][2] * math.cos(a) < 0) != (p["name"] in FACE_IN):
            yaw += 180
        a = math.radians(yaw)
        w, t = hole["width"], p["params"]["t"]

        def crowd(side):
            """How much stands where the leaf would fold back: things, and holes in the same wall."""
            n = 0
            for q in pieces:
                if q["kind"].endswith(OVERHEAD) or q is p:
                    continue
                for at in q.get("repeat") or [q["at"]]:
                    dx, dz = at[0] - x, at[2] - z
                    gap = q.get("params", {}).get("opening") if q["kind"] == "wall" else None
                    if q["kind"] == "wall" and not gap:
                        continue
                    qa = math.radians(q.get("yaw", 0) or 0)
                    if gap:
                        dx, dz = dx + (gap.get("offset", 0) or 0) * math.cos(qa), dz - (gap.get("offset", 0) or 0) * math.sin(qa)
                    u, v = dx * math.cos(a) - dz * math.sin(a), dx * math.sin(a) + dz * math.cos(a)
                    if w * 0.5 < side * u < w * 1.5 + 0.7 and -0.3 < v < 1.2 and at[1] < p["at"][1] + 2.2:
                        n += 1
            return n

        left, right = crowd(-1), crowd(1)
        lift = 0.14 if p["at"][1] < 0.1 else 0.03
        params = {"w": w, "h": round(hole["height"] - lift, 3), "t": t, "side": -1 if left < right else 1,
                  "swing": 152 if min(left, right) == 0 else 98, "seed": len(out) + 1}
        if state:
            params["broken"] = True
        out.append({"name": "leaf_%d" % len(out), "kind": "door", "at": [round(x, 3), round(p["at"][1] + lift, 3), round(z, 3)],
                    "yaw": yaw % 360, "params": params})
    return out


def main():
    for house in DOORS:
        HOUSES.setdefault(house, dict(pieces=[]))
    for house in GLAZED:
        HOUSES.setdefault(house, dict(pieces=[]))
    for house, plan in HOUSES.items():
        path = ROOT / (house + ".json")
        raw = path.read_text(encoding="utf-8")
        data = json.loads(raw)
        drop = set(plan.get("drop", []))
        kept = [p for p in data["pieces"] if p["name"] not in drop and not p["name"].startswith(OURS)]
        for p in kept:
            if p["name"] in plan.get("move", {}):
                p["at"] = plan["move"][p["name"]]
        ours = plan["pieces"] + (casements(kept) if house in GLAZED else []) + (doors(kept, DOORS[house]) if house in DOORS else [])
        data["pieces"] = kept + ours
        if '\n\t\t{"name"' in raw:  # laid out by hand, a piece to a line: only our lines are written
            lines = [l for l in raw.split("\n") if not l.startswith(tuple('\t\t{"name": "' + o for o in OURS))]
            end = max(i for i, l in enumerate(lines) if l == "\t]")
            lines[end - 1] = lines[end - 1].rstrip(",") + ","
            lines[end:end] = ["\t\t" + json.dumps(p, ensure_ascii=False) + "," for p in ours]
            lines[end + len(ours) - 1] = lines[end + len(ours) - 1][:-1]
            text = "\n".join(lines)
            assert json.loads(text)["pieces"] == data["pieces"], house
            path.write_text(text, encoding="utf-8", newline="\n")
            print(house, len(ours))
            continue
        path.write_text(json.dumps(data, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8", newline="\n")
        print(house, len(ours))


if __name__ == "__main__":
    main()
