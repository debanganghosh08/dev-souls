"""Says which modern outfit every grown woman of data/women/*.json wears (W25-M): writes data/women_modern.json.

    python -I tools/spread_modern.py

All of them, each her own: no two share outfit and both colours, and neighbours never the same outfit. Elders and matrons
get the calm cuts (knee skirts, trousers, blouses, cardigans), the middle-aged build those and the plainer rest; the
petite build never the cuts marked `petite: false`; jumpers and jackets on the Hoar and in the cold. A few young women
who live by the water also get swimwear, worn only as the "swim" rule of the file says. The main women have
their outfits under `named`. Always the same for the same roster: nothing is drawn by chance.
"""
import glob
import hashlib
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
COLD = ("The Hoar", "The Cold Watch", "The Overlook", "The Still Watch")
SHORE = ("The Farrow", "The Keel", "Riverend", "The Pond Shore", "The Wide Water Camp", "The Far Bank Hearth", "The Pond Shrine")
SHORES = {"The Mirror Pond": [44.0, 76.0, 16.0], "The Castle Shallows": [294.0, -277.0, 12.0], "The Last Mouth": [-148.0, -234.0, 12.0]}  # W34: x, z, metres
MIDDLE = ("jumper_jeans", "leather_jeans", "shirtdress", "knitdress", "hoodie_leggings", "tank_skater", "jumper_denimmini", "ribbed_skater")
WARMLY = ("jumper", "leather", "cardigan", "hoodie", "knit", "ribbed")
ROSE, PLUM, WHITE, BLACK, VIOLET, COAL = "#dd6f98", "#6a2c5e", "#f3f0ea", "#1d1c21", "#7a55b5", "#3a3a40"
LILAC, MAUVE = "#b497d6", "#c77a9c"
NAMED = {  # the main women: the first is her everyday one, on other days the next (ModernWear.look_of); nobody else has any
    "aurora": [["aurora_ruffle", "#7f4c8a", WHITE], ["aurora_gym_run", None, None], ["aurora_ruffle", "#7f4c8a", WHITE], ["aurora_gym_jersey", None, None]],
    "diya": [["diya_tank", PLUM, WHITE], ["diya_gym_run", None, None], ["ruffle_crop", PLUM, WHITE], ["tiefront_ruffle", ROSE, WHITE], ["minidress", ROSE, None]],
    "riya": [["riya_ruffle", None, None], ["riya_gym_jersey", None, None], ["skaterdress", None, None], ["tiefront_ruffle", WHITE, VIOLET], ["minidress", BLACK, MAUVE]],
    "sophie": [["sophie_twotier", None, None], ["sophie_gym_run", None, None], ["cardigan_kneeskirt", None, None], ["jumper_denimmini", None, None], ["leather_jeans", None, None]],
    "maya": [["maya_jersey", None, None], ["maya_gym_run", None, None], ["crop_denimshorts", None, None], ["leather_jeans", None, None], ["tiefront_ruffle", None, None]],
    "elara": [["elara_twotier", None, None], ["elara_gym_jersey", None, None], ["skaterdress", None, None], ["blouse_kneeskirt", None, None], ["knitdress", None, None]]}
LATER = (("diya", "minidress"), ("riya", "skaterdress"), ("maya", "tiefront_ruffle"))  # came instead of a resting top: they keep out of the first draw, or others would change colour
SWIMMERS = 8
RESTING = ("M_Halter", "M_Strappy", "M_Tube")  # tops whose cloth lies too close (W23-A measured them): nobody wears one until they are built anew
CLOSE = {  # and by body: pieces that lie smooth on the others but over 0.5 mm on this one
    "hunter": ("M_Tee", "M_Ribbed", "M_Shirtdress"), "smith": ("M_Sundress", "M_Jumper", "M_Tee", "M_Hoodie"), "elder": ("M_Jumper",),
    "slim": ("M_Tiefront", "M_Hoodie"), "hourglass": ("M_Ribbed", "M_Shirtdress"),
    "petite": ("M_Ribbed",), "round": ("M_Hoodie",), "middle": ("M_Hoodie", "M_Jumper")}
INSTEAD = {  # by body: outfits whose top lies smooth on it
    "hourglass": ("crop_denimshorts", "tiefront_ruffle", "skaterdress", "minidress", "ruffle_crop", "hoodie_leggings", "tank_skater", "jumper_jeans", "jumper_denimmini"),
    "tall": ("crop_denimshorts", "minidress", "ruffle_crop", "tank_skater", "hoodie_leggings"),
    "round": ("crop_denimshorts", "tiefront_ruffle", "skaterdress", "minidress", "ruffle_crop", "tank_skater", "shirtdress", "cardigan_wide"),
    "petite": ("crop_denimshorts", "tiefront_ruffle", "minidress", "ruffle_crop", "offshoulder_skater", "leather_jeans"),
    "slim": ("crop_denimshorts", "ruffle_crop", "jumper_jeans", "tank_skater", "minidress", "jumper_denimmini"),
    "hunter": ("blouse_jeans", "blouse_wide", "crop_denimshorts", "ruffle_crop", "jumper_jeans", "jumper_denimmini"),
    "smith": ("blouse_jeans", "blouse_wide", "crop_denimshorts", "ruffle_crop", "tiefront_ruffle", "tank_skater", "cardigan_wide"),
    "middle": ("crop_denimshorts", "ruffle_crop"),
    "elder": ("cardigan_kneeskirt", "cardigan_wide", "cardigan_jeans")}
SWIM_PASSED = ["aurora", "diya", "elara", "maya", "riya", "sophie"]  # who may wear her swimwear in the game: only women whose suit the reviewer has passed


def number(*said):
    return int(hashlib.sha256("/".join(said).encode()).hexdigest()[:8], 16)


def main():
    book = json.load(open(os.path.join(ROOT, "data", "dresses_modern.json"), encoding="utf8"))["dresses"]
    women = {}
    for path in sorted(glob.glob(os.path.join(ROOT, "data", "women", "*.json"))):
        women.update(json.load(open(path, encoding="utf8")).get("women", {}))
    everyday = [i for i, d in book.items() if not d.get("swim") and not d.get("hero")]  # a heroine's own outfits are hers alone
    swim = [i for i, d in book.items() if d.get("swim") and not d.get("hero")]
    out, last, swimmers, used = {}, {}, 0, {}
    named = {}
    for n, own in NAMED.items():
        pick = lambda o, k: o[k] or book[o[0]][("dyes", "accents")[k - 1]][number(n, o[0], str(k)) % len(book[o[0]][("dyes", "accents")[k - 1]])]
        named[n] = [{"outfit": o[0], "dye": pick(o, 1), "accent": pick(o, 2)} for o in own]
    taken = {(o["outfit"], o["dye"], o["accent"]) for n, own in named.items() for o in own if (n, o["outfit"]) not in LATER}  # theirs alone
    for who in sorted(women, key=lambda i: number(i, "turn")):
        w = women[who]
        look = w["look"]
        if who in named:
            out[who] = dict(named[who][0])
            own = who + ("_bikini" if who == "aurora" else "_swim")
            if own in book:
                out[who]["swim"] = {"outfit": own, "dye": book[own]["dyes"][0], "accent": book[own]["accents"][0]}
            last[w.get("place")] = named[who][0]["outfit"]
            continue
        body = look.get("body", "")
        cold = w.get("place") in COLD
        fit = [i for i in everyday if (book[i]["climate"] == "cold" or any(k in i for k in WARMLY) if cold else book[i]["climate"] != "cold" or number(who, "c") % 3 == 0)]
        if body in ("elder", "matron"):
            fit = [i for i in fit if book[i].get("calm")]
        elif body == "middle":
            fit = [i for i in fit if book[i].get("calm") or i in MIDDLE]
        else:
            fit = [i for i in fit if not book[i].get("calm") or number(who, "calm") % 7 == 0]
        if body == "petite":
            fit = [i for i in fit if book[i].get("petite", True)]
        fit = [i for i in fit if i != last.get(w.get("place"))] or fit
        few = min(used.get(i, 0) for i in fit)  # every outfit is seen somewhere
        fit = [i for i in fit if used.get(i, 0) <= few]
        outfit = fit[number(who, "outfit") % len(fit)]
        spec = book[outfit]
        pairs = [(d, a) for d in spec["dyes"] for a in spec["accents"] if d != a and (outfit, d, a) not in taken]
        dye, accent = pairs[number(who, "colours") % len(pairs)]
        taken.add((outfit, dye, accent))
        used[outfit] = used.get(outfit, 0) + 1
        last[w.get("place")] = outfit
        said = {"outfit": outfit, "dye": dye, "accent": accent}
        if w.get("place") in SHORE and body in ("slim", "tall", "hourglass", "round", "hunter", "smith") and swimmers < SWIMMERS and number(who, "swim") % 2 == 0:
            s = swim[swimmers % len(swim)]
            said["swim"] = {"outfit": s, "dye": book[s]["dyes"][number(who, "sd") % len(book[s]["dyes"])], "accent": book[s]["accents"][number(who, "sa") % len(book[s]["accents"])]}
            swimmers += 1
        out[who] = said
    for n, outfit in LATER:
        o = next(o for o in named[n] if o["outfit"] == outfit)
        free = [(d, a) for d in book[outfit]["dyes"] for a in book[outfit]["accents"] if d != a and (outfit, d, a) not in taken]
        if (o["dye"], o["accent"]) not in free:
            o["dye"], o["accent"] = free[number(n, outfit) % len(free)]
        taken.add((outfit, o["dye"], o["accent"]))
    for who in sorted(out):  # last, so that nobody else's outfit moves
        if who in named or not set(RESTING + CLOSE.get(women[who]["look"]["body"], ())) & set(book[out[who]["outfit"]]["parts"]):
            continue
        near = {out[o]["outfit"] for o in out if o != who and women[o].get("place") == women[who].get("place")}
        worn = [s["outfit"] for s in out.values()]
        free = {i: [(d, a) for d in book[i]["dyes"] for a in book[i]["accents"] if d != a and (i, d, a) not in taken] for i in INSTEAD[women[who]["look"]["body"]]}
        free = {i: pairs for i, pairs in free.items() if pairs}
        if women[who].get("place") in COLD:
            free = {i: pairs for i, pairs in free.items() if any(k in i for k in WARMLY)} or free
        outfit = min([i for i in free if i not in near] or free, key=worn.count)
        dye, accent = free[outfit][number(who, "colours") % len(free[outfit])]
        taken.add((outfit, dye, accent))
        out[who].update(outfit=outfit, dye=dye, accent=accent)
    out = dict(sorted(out.items()))
    worn = [(s["outfit"], s["dye"], s["accent"]) for s in out.values()]
    if len(out) != len(women) or len(set(worn)) != len(worn):
        raise SystemExit("somebody has no outfit, or two have the same")
    whole = {"_comment": "W25-M. Written by tools/spread_modern.py: every grown woman of data/women/*.json -> her modern outfit of data/dresses_modern.json and its two colours, no two alike; for a few who live by the water also what they swim in. `named`: the outfits of each main woman, one a day in turn, the first her everyday one (ModernWear.look_of). `swim`: where, between which hours and in what weather swimwear is worn at all (ModernWear.may_swim); everywhere else, at night, indoors and in every scene of W24-R she wears `outfit`. Children are not in this file and ModernWear refuses them.",
             "swim": {"passed": SWIM_PASSED, "places": list(SHORE), "shores": SHORES, "hours": [9.0, 17.5], "weather": ["clear"]}, "named": named, "women": out}
    text = "{\n" + ",\n".join(f"\t{json.dumps(k)}: " + (json.dumps(v) if k != "women" else "{\n" + ",\n".join(f"\t\t{json.dumps(i)}: {json.dumps(s)}" for i, s in v.items()) + "\n\t}") for k, v in whole.items()) + "\n}\n"
    json.loads(text)
    open(os.path.join(ROOT, "data", "women_modern.json"), "w", encoding="utf8", newline="\n").write(text)
    import collections
    print(len(out), "of", len(women), "women;", swimmers, "with swimwear;", dict(collections.Counter(s["outfit"] for s in out.values())))


if __name__ == "__main__":
    main()
