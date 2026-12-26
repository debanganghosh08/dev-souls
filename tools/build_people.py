"""W23-B. Writes data/women/<file>.json from the rosters in tools/people/*.txt.

    python tools/build_people.py            (then: godot --headless --script tools/place_people.gd, which puts
                                             every stop on dry, open, peaceful ground and rewrites the files)

A roster is plain text, one block per place:

    == key | Display name | file
    @ square=-120,250 well=-120,237 fire=-120,263 smithy=-134,221      anchors, world x,z
    id | Name | Role | trade | body | skin | dress | home | flags
    f: said the first time          a: said when you have met          s: about herself (several)
    p: about the place              n: at night      r: in rain        b <boss id>: once that boss is down
    m: the morning after a night under her roof     c <Place>: said on the road there, as a companion
    1: ... {trust=2} {flag=x} {has=item} {gives=item} {sets=flag} {mark=Place}       a story, step by step

body is an id of data/dresses.json `bodies`; skin one of w b k a (white, brown, black, asian) and the age follows
the body; dress an id of `dresses`. home is a site id or x,z. flags: comp=<kind>:<right>[+<left>] bed night noon
work=<anchor or x,z> pair=<id>.
"""
import glob
import json
import os
import random
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOOK = json.load(open(os.path.join(ROOT, "data", "dresses.json"), encoding="utf-8"))
GROUPS = {"w": "white", "b": "brown", "k": "black", "a": "asian"}
DARK = ["#17120f", "#1f1814", "#3a2618"]
FAIR = ["#3a2618", "#4b3322", "#5e4128", "#5a2a17", "#6e3519", "#8f6f42", "#a5854f", "#1f1814"]
GREY = ["#8d8983", "#b3aea6"]
PIECES = [p for p in BOOK["hair"].keys()]

# trade -> (anchor of the work, [[clip, seconds], ...] done there in turn, spread in metres, idle clips)
TRADES = {
    "sweep": ("home", [["Harvest", 7], ["Harvest", 6], ["Stand", 4]], 4.0, ["Stand", "Fold_Arms"]),
    "water": ("well", [["Drink", 5], ["Carry_Walk", 1], ["Stand", 4]], 0.0, ["Stand"]),
    "smith": ("smithy", [["Chop", 9], ["Stand", 3], ["Chop", 7]], 1.5, ["Fold_Arms", "Stand"]),
    "field": ("field", [["Plant", 8], ["Harvest", 8], ["Stand", 4]], 6.0, ["Stand", "Fold_Arms"]),
    "herb": ("home", [["Kneel_Work", 9], ["Harvest", 6], ["Stand", 4]], 3.5, ["Stand", "Nod"]),
    "craft": ("home", [["Kneel_Work", 10], ["Stand", 5]], 2.0, ["Stand", "Fold_Arms"]),
    "stall": ("market", [["Stand", 9], ["Talk", 6], ["Fold_Arms", 6]], 1.5, ["Stand", "Fold_Arms"]),
    "water_edge": ("water", [["Lean_Rail", 9], ["Throw", 3], ["Stand", 6]], 3.0, ["Lean_Rail", "Stand"]),
    "watch": ("post", [["Stand", 9], ["Fold_Arms", 8], ["Walk_Formal", 1]], 5.0, ["Stand", "Fold_Arms"]),
    "learned": ("home", [["Stand", 8], ["Lean_Rail", 8], ["Nod", 2]], 2.5, ["Stand", "Lean_Rail"]),
    "grave": ("post", [["Harvest", 8], ["Kneel_Work", 8], ["Stand", 5]], 5.0, ["Stand", "Fold_Arms"]),
    "lamp": ("square", [["Idle_Lantern", 7], ["Stand", 3]], 9.0, ["Idle_Lantern", "Stand"]),
    "noble": ("post", [["Stand", 8], ["Walk_Formal", 1], ["Fold_Arms", 7]], 4.0, ["Stand", "Fold_Arms"]),
}
NIGHT_FOLK = {"lamp", "watch", "grave"}
COMPANIONS = {
    "fighter": {"hp": 150, "walk": 1.5, "run": 8.2, "prefer": 1.9, "clips": {"idle": "Sword_Idle", "guard": "Sword_Block"}, "moves": [
        {"id": "cut", "clip": "Sword_A", "windup": 0.42, "active": 0.16, "recovery": 0.6, "damage": 17, "reach": 2.3, "arc": 110, "max": 2.4, "weight": 5, "lunge": 1.8, "next": "back"},
        {"id": "back", "clip": "Sword_B", "windup": 0.34, "active": 0.16, "recovery": 0.7, "damage": 15, "reach": 2.3, "arc": 120, "max": 0, "weight": 0, "lunge": 1.4},
        {"id": "over", "clip": "Sword_Over", "windup": 0.7, "active": 0.16, "recovery": 0.9, "damage": 26, "reach": 2.4, "arc": 60, "max": 2.8, "weight": 2, "lunge": 2.2, "cooldown": 5}]},
    "scout": {"hp": 110, "walk": 1.6, "run": 8.6, "prefer": 1.8, "clips": {"idle": "Stand"}, "moves": [
        {"id": "chop", "clip": "Chop", "windup": 0.36, "active": 0.14, "recovery": 0.5, "damage": 13, "reach": 2.0, "arc": 95, "max": 2.1, "weight": 5, "lunge": 2.0, "next": "again"},
        {"id": "again", "clip": "Sword_B", "windup": 0.3, "active": 0.14, "recovery": 0.7, "damage": 12, "reach": 2.0, "arc": 100, "max": 0, "weight": 0, "lunge": 2.4},
        {"id": "leap", "clip": "Sword_Over", "windup": 0.55, "active": 0.18, "recovery": 0.9, "damage": 20, "reach": 2.1, "arc": 70, "min": 2.8, "max": 5.5, "weight": 4, "lunge": 9.0, "cooldown": 5}]},
    "archer": {"hp": 95, "walk": 1.5, "run": 8.4, "prefer": 11.0, "clips": {"idle": "Stand"}, "moves": [
        {"id": "loose", "clip": "Idle_Gun_Pointing", "windup": 0.9, "active": 0.1, "recovery": 0.8, "damage": 15, "reach": 0, "arc": 0, "min": 4.5, "max": 22, "weight": 5, "lunge": 0, "shot": {"speed": 24, "drop": 2.0, "model": "items/arrow.glb"}, "cooldown": 1.2},
        {"id": "kick", "clip": "Kick_Right", "windup": 0.4, "active": 0.14, "recovery": 0.8, "damage": 8, "reach": 1.8, "arc": 80, "max": 1.8, "weight": 5, "lunge": 1.0}]},
    "healer": {"hp": 100, "walk": 1.5, "run": 8.2, "prefer": 2.0, "heals": 22, "clips": {"idle": "Stand"}, "moves": [
        {"id": "strike", "clip": "Sword_A", "windup": 0.5, "active": 0.16, "recovery": 0.9, "damage": 10, "reach": 2.3, "arc": 100, "max": 2.4, "weight": 5, "lunge": 1.2}]},
}


def point(text):
    x, z = text.split(",")
    return [float(x), float(z)]


def parse(path):
    places, place, woman = [], None, None
    for raw in open(path, encoding="utf-8"):
        line = raw.rstrip("\n")
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        if line.startswith("=="):
            key, name, file = [s.strip() for s in line[2:].split("|")]
            place = {"key": key, "name": name, "file": file, "anchors": {}, "women": []}
            places.append(place)
        elif line.startswith("@"):
            for pair in line[1:].split():
                k, v = pair.split("=")
                place["anchors"][k] = point(v)
        elif re.match(r"^[a-z0-9_]+ \|", line):
            f = [s.strip() for s in line.split("|")]
            woman = {"id": f[0], "name": f[1], "role": f[2], "trade": f[3], "body": f[4], "skin": f[5], "dress": f[6], "home": f[7],
                     "flags": f[8].split() if len(f) > 8 else [], "say": {"self": []}, "story": [], "remarks": {}}
            place["women"].append(woman)
        else:
            tag, text = line.strip().split(":", 1)
            text = text.strip()
            opts = dict(m.split("=", 1) for m in re.findall(r"\{([^}]*)\}", text))
            text = re.sub(r"\s*\{[^}]*\}", "", text)
            say = woman["say"]
            if tag == "f": say["first"] = text
            elif tag == "a": say["again"] = text
            elif tag == "s": say["self"].append(text)
            elif tag == "p": say["place"] = text
            elif tag == "w": say.setdefault("water", []).append(text)
            elif tag == "water":  # W34: from-to | shore | way x,z | x,z,clip,seconds,look x,look z ; ...
                hours, shore, way, stops = [t.strip() for t in text.split("|")]
                woman["water"] = {"from": float(hours.split("-")[0]), "to": float(hours.split("-")[1]), "shore": shore, "way": point(way),
                                  "stops": [[float(v) if v[-1].isdigit() else v for v in stop.strip().split(",")] for stop in stops.split(";")]}
            elif tag == "n": say["night"] = text
            elif tag == "r": say["rain"] = text
            elif tag == "m": say["morning"] = text
            elif tag.startswith("b "): say.setdefault("boss", {})["boss_%s_down" % tag[2:].strip()] = text
            elif tag.startswith("c "): woman["remarks"][tag[2:].strip()] = text
            elif tag.isdigit():
                step = {"line": text}
                for k, v in opts.items():
                    step[k] = int(v) if k == "trust" else v
                woman["story"].append(step)
            else:
                raise SystemExit("%s: unknown line '%s'" % (path, line))
    return places


def skin_for(group, age, turn):
    wanted = [s for s, g in BOOK["skins"].items() if g == GROUPS[group]]
    exact = [s for s in wanted if BOOK["ages"][s] == age]
    if not exact:  # nobody of that age in the book: the nearest one
        order = {"young": ["middle", "old"], "middle": ["young", "old"], "old": ["middle", "young"]}[age]
        for other in order:
            exact = [s for s in wanted if BOOK["ages"][s] == other]
            if exact:
                break
    return exact[turn % len(exact)]


def build():
    rng = random.Random(23)
    files, turn, used = {}, 0, {"body": set(), "skin": set(), "dress": set()}
    sites = {}
    for f in glob.glob(os.path.join(ROOT, "data", "sites", "*.json")):
        data = json.load(open(f, encoding="utf-8"))
        for site in data.get("sites", []) if isinstance(data, dict) else data:
            if isinstance(site, dict) and "id" in site and "at" in site:
                sites[site["id"]] = [float(site["at"][0]), float(site["at"][-1])]
    for path in sorted(glob.glob(os.path.join(ROOT, "tools", "people", "*.txt"))):
        for place in parse(path):
            out = files.setdefault(place["file"], {})
            anchors = place["anchors"]
            day_n = 0
            for n, w in enumerate(place["women"]):
                turn += 1
                flags = dict((f.split("=", 1) + [""])[:2] for f in w["flags"])
                body = BOOK["bodies"][w["body"]]
                age = body.get("age", "young")
                skin = skin_for(w["skin"], age, turn)
                dress = BOOK["dresses"][w["dress"]]
                dyes = dress.get("dyes", [dress.get("dye", "#5b5448")])
                tones = GREY if age == "old" else (FAIR if w["skin"] == "w" else DARK)
                piece = "Afro" if w["skin"] == "k" and turn % 3 == 0 and "Afro" in PIECES else PIECES[(turn * 7) % len(PIECES)]
                if piece == "Afro" and w["skin"] != "k":
                    piece = "Braid"
                lo, hi = body.get("scale", [0.97, 1.03])
                # no two of one place alike: another dye of the same dress, another way of wearing the hair
                seen = place.setdefault("_seen", set())
                dye = next((dyes[(turn + n + k) % len(dyes)] for k in range(len(dyes)) if (w["dress"], dyes[(turn + n + k) % len(dyes)]) not in seen), dyes[(turn + n) % len(dyes)])
                plain = [p for p in PIECES if p != "Afro"]
                piece = next((q for q in [piece] + plain if (w["body"], skin, q) not in seen), piece)
                seen.add((w["dress"], dye))
                seen.add((w["body"], skin, piece))
                look = {"model": body["model"], "body": w["body"], "skin": skin, "hair": tones[turn % len(tones)], "hair_piece": piece,
                        "dress": w["dress"], "dye": dye, "scale": round(lo + (hi - lo) * rng.random(), 3), "grime": 0.25}
                for key in ("body", "skin", "dress"):
                    used[key].add(look[key])
                home = sites[w["home"]] if w["home"] in sites else point(w["home"])
                trade = TRADES[w["trade"]]
                work_key = flags.get("work", trade[0])
                work = home if work_key == "home" else (anchors[work_key] if work_key in anchors else (point(work_key) if "," in work_key else anchors.get("square", home)))
                a = rng.random() * 6.283
                spread = trade[2]
                spots = []
                for i, (clip, secs) in enumerate(trade[1]):
                    import math
                    r = spread * (0.4 + 0.6 * rng.random()) if spread > 0 else 1.6
                    spots.append([round(work[0] + math.cos(a + i * 2.2) * r, 1), round(work[1] + math.sin(a + i * 2.2) * r, 1), clip, secs] + ([work[0], work[1]] if spread <= 2.0 else []))
                if w["trade"] == "water":  # to the well and home again with the pail
                    spots = [[work[0], work[1], "Drink", 5, work[0], work[1]], [home[0], home[1], "Stand", 4]]
                square = anchors.get("square", home)
                fire = anchors.get("fire", square)
                ring = turn * 2.4
                import math
                # noon: in twos about the market, facing one another, one talking while the other listens
                market = anchors.get("market", square)
                if "well" in anchors and len(place["women"]) > 12 and (day_n // 2) % 3 == 2:
                    market = anchors["well"]  # a big village does not all stand in one place
                pair = day_n // 2
                side = 1 if day_n % 2 else -1
                reach = 0.0 if len(place["women"]) < 3 else 2.4 + 2.5 * math.sqrt(pair)
                centre = [market[0] + math.cos(pair * 2.4 + 0.7) * reach, market[1] + math.sin(pair * 2.4 + 0.7) * reach]
                across = pair * 1.9
                spot = [round(centre[0] + math.cos(across) * 0.75 * side, 1), round(centre[1] + math.sin(across) * 0.75 * side, 1)]
                if len(place["women"]) < 3:
                    spot = [round(square[0] + math.cos(ring) * 3.2, 1), round(square[1] + math.sin(ring) * 3.2, 1)]
                    centre = square
                face = [round(centre[0], 1), round(centre[1], 1)]
                meet = [spot + ["Talk", 7] + face, spot + ["Fold_Arms", 6] + face] if side > 0 else [spot + ["Stand", 7] + face, spot + ["Talk", 6] + face]
                # evening: two rings round the fire, so nobody stands in another's back
                far = 3.0 + 1.5 * (day_n % 2) if len(place["women"]) > 6 else 2.6
                if place["key"] == "hollowmere":
                    far += 1.9
                warm = [round(fire[0] + math.cos(ring) * far, 1), round(fire[1] + math.sin(ring) * far, 1), "Fold_Arms" if turn % 2 else "Stand", 20, fire[0], fire[1]]
                day_n += 0 if (w["trade"] in NIGHT_FOLK or "night" in flags) else 1
                door = [home[0], home[1], "Stand", 30]
                shift = round((turn % 5) * 0.2 - 0.4, 1)
                if w["trade"] in NIGHT_FOLK or "night" in flags:
                    day = [[15.0 + shift, spots], [18.0 + shift, [warm]], [20.5 + shift, [s[:2] + ["Idle_Lantern", s[3]] for s in spots]], [6.0 + shift, [door]]]
                    asleep = [8.0, 14.5]
                    if "noon" in flags:  # W29: up by noon, though she keeps the night as well
                        day.insert(0, [12.3 + shift, [warm]])
                        asleep = [8.0, 12.0]
                else:
                    day = [[6.0 + shift, spots], [12.0 + shift, meet], [13.5 + shift, spots], [17.5 + shift, [warm]], [21.5 + shift, [door]]]
                    asleep = [22.5, 5.5]
                entry = {"name": w["name"], "role": w["role"], "trade": w["trade"], "place": place["name"], "home": w["home"] if w["home"] in sites else place["key"],
                         "at": [round(home[0], 1), round(home[1], 1)], "look": look, "idle": trade[3], "day": day, "asleep": asleep, "say": w["say"]}
                if "water" in w:
                    entry["water"] = w["water"]
                if w["story"]:
                    entry["story"] = w["story"]
                if "bed" in flags:
                    entry["bed"] = True
                if "comp" in flags:
                    kind, _, arms = flags["comp"].partition(":")
                    comp = dict(COMPANIONS[kind])
                    comp["kind"] = kind
                    right, _, left = arms.partition("+")
                    comp["right"] = right
                    if left:
                        comp["left"] = left
                    if w["remarks"]:
                        comp["remarks"] = w["remarks"]
                    entry["companion"] = comp
                if w["id"] in out or any(w["id"] in other for other in files.values() if other is not out):
                    raise SystemExit("two called " + w["id"])
                out[w["id"]] = entry
    total = sum(len(v) for v in files.values())
    for name, women in files.items():
        json.dump({"_comment": "W23-B. Written by tools/build_people.py from tools/people/*.txt and put on the ground by tools/place_people.gd; edit the roster, not this.",
                   "women": women}, open(os.path.join(ROOT, "data", "women", name + ".json"), "w", encoding="utf-8"), ensure_ascii=False, indent="\t")
    print("women", total, "files", sorted(files), "stories", sum(1 for v in files.values() for e in v.values() if "story" in e),
          "companions", sum(1 for v in files.values() for e in v.values() if "companion" in e))
    for key, book in (("body", "bodies"), ("skin", "skins"), ("dress", "dresses")):
        print("unused", key, sorted(set(BOOK[book]) - used[key] - {"shift"}))


if __name__ == "__main__":
    os.makedirs(os.path.join(ROOT, "data", "women"), exist_ok=True)
    build()
