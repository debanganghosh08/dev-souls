"""Spreads build, hair, gold and the short, short-sleeved and riding dresses of W23-A over the women of the Vale.

    python tools/spread_looks.py [--check] [--faces]   after tools/build_people.py (and place_people.gd), as often as you like

It touches `face`, `model`, `body`, `scale`, `hair`, `hair_piece`, `jewels`, `dress` and `dye` in data/women/*.json and nothing
else. What a woman gets hangs on her place in the list alone. Two in three are hourglass, round, full or tall, the other
builds share the rest; who has the skin of an old woman stays old. Most of those under fifty wear their hair long and
loose, in waves or curls. Age keeps grey hair to the old, skin keeps red and golden hair to those it is found on, and no
two of one place share a head of hair as long as there is a choice."""
import glob
import json
import os
import random
import sys
from collections import Counter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BOOK = json.load(open(os.path.join(ROOT, "data", "dresses.json"), encoding="utf8"))
TONES = {"black": ["#17120f", "#1f1814"], "brown": ["#3a2618", "#4b3322", "#5e4128"], "red": ["#6e3519", "#8a3a16"], "copper": ["#a5502a"],
         "golden": ["#b8863a", "#b98d5a"], "blonde": ["#d0ae78", "#94683c"], "grey": ["#8d8983", "#b3aea6"]}
WHICH = {"white": ["red", "blonde", "brown", "golden", "copper", "black", "brown", "golden", "red", "blonde", "brown"], "brown": ["black", "brown", "black", "red", "brown"],
         "black": ["black", "black", "brown"], "asian": ["black", "black", "brown"]}
CUTS = {"white": ["Curls", "Waves", "Long", "Curls", "Wavy", "Waves", "Curly", "Braid", "Waves", "Curls", "Long", "Wavy", "Bob", "Curls", "Waves", "Crownbraid", "Wavy", "Curls", "Tail", "Waves", "Long", "Page", "Curls", "Bun", "Wavy", "Waves", "Pixie"],
        "black": ["Curls", "Curly", "Afro", "Curls", "Braid", "Curly", "Waves", "Curls", "Afro", "Crownbraid", "Curly", "Curls", "Short"], "brown": ["Curls", "Waves", "Curly", "Long", "Curls", "Braid", "Waves", "Curls", "Wavy"],
        "asian": ["Waves", "Long", "Curls", "Wavy", "Waves", "Bob", "Long", "Waves", "Braid", "Curls"]}
AGED = ["Bun", "Waves", "Crownbraid", "Curly", "Braid", "Long", "Bun", "Wavy", "Tail"]  # past fifty the hair is oftener up
BUILDS = {"young": ["hourglass", "tall", "round", "hourglass", "slim", "hourglass", "tall", "petite", "hourglass", "round", "hunter", "tall", "hourglass", "smith", "round", "hourglass", "tall", "hourglass"],
          "middle": ["matron", "middle", "matron", "matron", "middle"], "old": ["elder"]}
GOLD = [["Hoops", "Bangles"], ["Drops", "Necklace"], ["Jhumkas", "Bangle"], ["Hoops", "Anklet"], ["Drops", "Bangles", "Anklet"], [], ["Hoops", "Necklace"], ["Necklace", "Bangle"], ["Jhumkas", "Bangles", "Necklace"], ["Drops"], ["Bangles", "Anklet"], []]
METAL = ["#c8983a", "#c8983a", "#b9b4a8", "#c07a4a"]  # gold twice, silver, copper
OTHER = {"kirtle": "summer_kirtle", "kirtle_apron": "orchard_wrap", "field_tunic": "summer_kirtle", "herb_smock": "orchard_wrap", "bodice_skirt": "tavern_dress", "market_stripe": "tavern_dress",
         "huntress": "bow_maiden", "ranger": "falconer", "riding_habit": "falconer", "may_dress": "feast_dress", "court_brocade": "feast_dress"}


FACES = list(json.load(open(os.path.join(ROOT, "tools", "humans", "folk_faces.json"), encoding="utf8"))["faces"])
APART = [{"gamine", "round"}]  # small features on round cheeks look too young
LIDS = os.path.join(ROOT, "tools", "humans", "folk_lids.json")  # written by --lids: the skin round the left eye under every face, from the ball's middle, mm
SKINS = json.load(open(os.path.join(ROOT, "data", "women_skins.json"), encoding="utf8"))
SKINS = SKINS.get("skins", SKINS)
ROUND = {"aged": 1.0, "eastern": 0.25, "": 0.45}  # the most of `round` a skin bears: more of its full cheeks on a smooth skin does not look 25
OVER = 12.30  # nearer to the middle than this the ball (12.42) stands through the fold of the upper lid
_given = []  # (home, place, name, how much of every face)


def lids():
    """Measures folk_lids.json from the heads themselves (needs what build_women.py needs)."""
    sys.path[:0] = [os.path.join(ROOT, "tools"), os.path.join(ROOT, "tools", "humans")]
    import folk_face
    q0, c0, out = folk_face.faces()
    d = q0 - c0
    on = ((d ** 2).sum(1) < 17 ** 2) & (q0[:, 0] > 0) & (d[:, 2] > 1) & (folk_face.plain().head.lid < 5)
    table = {"": d[on]} | {n: (q - c - d)[on] for n, (q, c) in out.items()}
    json.dump({n: [[round(float(x), 2) for x in v] for v in t] for n, t in table.items()}, open(LIDS, "w"), separators=(",", ":"))


def cover(mix, skin):
    """How near the skin of the lids comes to the middle of the ball in this mix, mm: forms add up, lids do not."""
    if not _lids:
        _lids.update(json.load(open(LIDS)))
    all_ = {**mix, **SKINS.get(skin, {}).get("ways", {})}
    some = [(k, _lids[n]) for n, k in all_.items() if n in _lids]
    return min(sum((v[a] + sum(k * t[i][a] for k, t in some)) ** 2 for a in range(3)) for i, v in enumerate(_lids[""])) ** 0.5


_lids = {}


def face(who, name, skin=""):
    """A mix of her own out of the ten faces: of many that hang on her name alone the one furthest from all who live
    where she does, and then from everybody else. What goes with her skin (women_skins.json, `ways`) lies over it."""
    best, far, spare = None, -1.0, (None, 0.0)
    draw = random.Random("face/" + name)
    ways = SKINS.get(skin, {}).get("ways", {})
    cap = next(v for k, v in ROUND.items() if k == "" or ways.get(k, 0.0) >= (0.7 if k == "aged" else 0.01))
    for _ in range(4000):
        some = draw.sample(FACES, 3)
        if any(len(pair & set(some)) > 1 for pair in APART):
            continue
        most = 0.7 if some[0] in ("gamine", "heart") else 0.95
        much = [draw.uniform(0.55, most), draw.uniform(0.15, 0.5), draw.choice([0.0, draw.uniform(0.1, 0.3)])]
        mix = {f: round(k, 2) for f, k in zip(some, much) if k}
        if mix.get("round", 0.0) > cap:
            continue
        d = min((apart(mix, m) * (1.0 if home == who["home"] else 1.6) for home, _, _, m in _given), default=9.0)
        if d > far:
            free = cover(mix, skin)
            if free >= OVER:
                best, far = mix, d
            elif free > spare[1]:
                spare = (mix, free)
    if best is None:
        best = spare[0]
        print(f"lids: no mix of {name} covers the ball, best {spare[1]:.2f} mm")
    _given.append((who["home"], who["place"], name, best))
    return best


def apart(a, b):
    return sum((a.get(f, 0.0) - b.get(f, 0.0)) ** 2 for f in FACES) ** 0.5


def closest():
    """The two women of one home, and of all, whose faces are most alike."""
    pairs = [(apart(a[3], b[3]), a[0] == b[0], a, b) for k, a in enumerate(_given) for b in _given[:k]]
    for what, some in (("of one home", [p for p in pairs if p[1]]), ("of all", pairs)):
        d, _, a, b = min(some, key=lambda p: p[0])
        print(f"closest faces {what}: {a[2]} ({a[1]}) {a[3]} and {b[2]} ({b[1]}) {b[3]}: {d:.2f}")


def main():
    if "--lids" in sys.argv:
        lids()
    turn, worn, seen, n = Counter(), Counter(), Counter(), 0
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "women", "*.json"))):
        text = open(path, encoding="utf8").read()
        data = json.loads(text)
        here = set()
        for name, who in data.get("women", {}).items() if isinstance(data.get("women"), dict) else []:
            look = who.get("look", {})
            if "folk_w_" not in look.get("model", "") or "hero" in look:  # the main women stay as they are
                continue
            look["face"] = {**look.get("face", {}), "shape": face(who, name, look.get("skin", ""))}
            n += 1
            if "--faces" in sys.argv:  # nothing but the faces
                continue
            kind, age = BOOK["skins"][look["skin"]], BOOK["ages"][look["skin"]]
            old = age == "old" or look["model"].endswith("elder.glb")
            build = "smith" if who.get("trade") == "smith" and age == "young" else "hunter" if who.get("trade") == "hunter" and turn["hunters"] % 2 == 0 else BUILDS[age][turn[age, "build"] % len(BUILDS[age])]
            turn["hunters"] += who.get("trade") == "hunter"
            turn[age, "build"] += 1
            low, high = BOOK["bodies"][build]["scale"]
            if look["body"] != build:
                look |= {"body": build, "model": BOOK["bodies"][build]["model"], "scale": round(low + (high - low) * ((n * 37) % 100) / 100, 3)}
            list_ = AGED if age != "young" else CUTS[kind]
            for _ in range(12):
                tone = "grey" if old else WHICH[kind][turn[kind] % len(WHICH[kind])]
                colour = TONES[tone][turn[tone] % len(TONES[tone])]
                cut = list_[turn[id(list_)] % len(list_)]
                turn[kind] += 1
                turn[tone] += 1
                turn[id(list_)] += 1
                if (colour, cut) not in here and (look["model"], look["skin"], cut) not in here:
                    break
            here |= {(colour, cut), (look["model"], look["skin"], cut)}
            look["hair"], look["hair_piece"] = colour, cut
            gold = GOLD[(n * 5) % len(GOLD)] if who.get("trade") not in ("smith", "sweep") else GOLD[(n * 5) % len(GOLD)][:1]
            look.pop("jewels", None)
            look.pop("jewel", None)
            if gold:
                look["jewels"], look["jewel"] = list(gold), METAL[(n * 3 + len(cut)) % len(METAL)]
            was = next((k for k, v in OTHER.items() if v == look["dress"]), look["dress"]) if look["dress"] in OTHER.values() and look["dress"] not in OTHER else look["dress"]
            if was in OTHER and was == look["dress"] and not old:
                worn[was] += 1
                if worn[was] % 2 == 0:
                    look["dress"] = OTHER[was]
                    dyes = BOOK["dresses"][look["dress"]]["dyes"]
                    look["dye"] = dyes[worn[was] // 2 % len(dyes)]
            for dye in BOOK["dresses"][look["dress"]]["dyes"]:
                if (look["dress"], look["dye"]) not in here:
                    break
                look["dye"] = dye
            here.add((look["dress"], look["dye"]))
            seen.update([tone, cut, look["body"], *(gold or ["no gold"]), BOOK["dresses"][look["dress"]]["cut"] + " dress", look["dress"]])
        fresh = json.dumps(data, indent="\t", ensure_ascii=False)
        if "--check" not in sys.argv and data.get("women"):
            open(path, "w", encoding="utf8", newline="\n").write(fresh)
    lost = set(BOOK["dresses"]) - {"shift"} - {k for k in seen if k in BOOK["dresses"]}
    closest()
    if lost and "--faces" not in sys.argv:
        print("nobody wears", sorted(lost))
    print(n, "women:", ", ".join(f"{k} {v}" for k, v in sorted(seen.items()) if k not in BOOK["dresses"]))


if __name__ == "__main__":
    main()
