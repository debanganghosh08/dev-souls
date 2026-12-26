"""Writes data/dresses_modern.json, the book of the modern wardrobe (W25-M): python -I tools/book_modern.py
The outfits are put together here from the pieces tools/humans/modern.py cuts, so that names, layers and the lists the
tests read (chest, seat) cannot drift apart from the cuts."""
import ast
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))

ROSE, BLUSH, HOT, PLUM, VIOLET, LILAC = "#dd6f98", "#efb5c6", "#cf3a70", "#6a2c5e", "#7a55b5", "#b497d6"
WHITE, BLACK, COAL, CREAM = "#f3f0ea", "#1d1c21", "#3b3a41", "#e6dfd0"
DENIM, WINE, TEAL, SAGE, CAMEL, NIGHT = "#4c6a92", "#7b2c3c", "#3c7c86", "#7f9170", "#c7a06a", "#27324d"
MAIN = [ROSE, PLUM, WHITE, BLACK, VIOLET, BLUSH, LILAC, HOT, COAL]
LIGHT = [WHITE, BLUSH, LILAC, CREAM, ROSE]
DARK = [BLACK, COAL, PLUM, WINE, NIGHT]
BLUES = [DENIM, NIGHT, BLACK, COAL, "#7f9cc0", WHITE]

jersey = lambda tint, **k: {"sheet": "Linen", "tint": tint, "bump": 0.16, "fuzz": 0.3, "gloss": 0.14, "fine": 4.0, **k}
sport = lambda tint, **k: {"sheet": "Linen", "tint": tint, "bump": 0.10, "fuzz": 0.2, "gloss": 0.18, "fine": 4.0, **k}
woven = lambda tint, **k: {"sheet": "Linen", "tint": tint, "bump": 0.22, "gloss": 0.10, "fine": 4.0, **k}
wool = lambda tint, **k: {"sheet": "Wool", "tint": tint, "fuzz": 0.2, **k}
denim = lambda tint="dye", **k: {"sheet": "Wool", "tint": tint, "fuzz": 0.12, "bump": 0.7, **k}
knit = lambda tint, **k: {"sheet": "Yarn", "tint": tint, **k}
silk = lambda tint, **k: {"sheet": "Silk", "tint": tint, "bump": 0.14, "gloss": 0.40, "fine": 4.0, **k}
shoe = lambda tint, sole, gloss=0.35: {"sheet": "Hide", "tint": tint, "pattern": "stripe", "second": sole, "gloss": gloss, "bump": 0.4}
drape = lambda tint, weave, **k: {"weave": weave, "tint": tint, **k}  # pieces of tools/build_drape.py: the folds are in their own sheets
cotton = lambda tint="dye", **k: drape(tint, "cotton", woven=0.55, rough=0.88, gloss=0.18, fuzz=0.45, **k)
stretch = lambda tint, **k: drape(tint, "jersey", woven=0.45, rough=0.84, gloss=0.22, fuzz=0.35, **k)
LEATHER = drape(WHITE, "leather", woven=0.18, rough=0.52, gloss=0.42, fuzz=0.0, second="#cfcac4", second_rough=0.85)
RIBBED = drape(WHITE, "jersey", woven=0.3, rough=0.92, gloss=0.12, fuzz=0.5)
gold = {"sheet": "Gold", "tint": "#d9b45a"}
TRAINERS = shoe(WHITE, "accent")
WHITE_TRAINERS = shoe(WHITE, "#d9d5cc")
BOOTS = shoe(BLACK, "#2c2a2c", 0.5)
TAN_BOOTS = shoe("#6a4a33", "#2c2420", 0.45)
CHUNKY = shoe(BLACK, "#3a393c", 0.45)
SANDALS = shoe("#8a5a36", "#3a2c22", 0.4)
PALE_SANDALS = shoe(CREAM, "#b8a88e", 0.4)
TIGHTS = knit(BLACK, bump=0.3)
SOCKS = knit(WHITE, bump=0.5)
BELT = {"sheet": "Hide", "tint": "#2a2220", "gloss": 0.45}

sweat = lambda tint, **k: drape(tint, "jersey", woven=0.55, rough=0.92, gloss=0.10, fuzz=0.55, second=WHITE, second_rough=0.85, **k)
SIX = ("aurora", "diya", "riya", "sophie", "maya", "elara")  # the main women: one figure up to the collarbones, one file of draped clothes
# running shorts and their top; jersey shorts and their top
GYM = {"aurora": (BLACK, BLACK, "#b9b9bf", ROSE), "diya": (PLUM, PLUM, COAL, WHITE), "riya": (HOT, HOT, "#b9b9bf", BLACK), "sophie": (NIGHT, NIGHT, CREAM, SAGE), "maya": (TEAL, TEAL, COAL, BLUSH), "elara": (WINE, WINE, BLACK, LILAC)}

OUT = []


def outfit(id_, name, parts, bare, climate, dyes, accents, **more):
    OUT.append((id_, {"name": name, "climate": climate, "dye": dyes[0], "accent": accents[0], "dyes": dyes, "accents": accents, "parts": parts, "bare": bare, **more}))


swim = dict(swim=True)
# ---- skirts and tops
outfit("ruffle_tube", "Tiered ruffle mini with a bow, strappy top, sandals", {"M_Rufflebow": woven("dye"), "M_Strappy": jersey("accent"), "M_Sandals": PALE_SANDALS},
       ["legs", "arms", "waist"], "warm", [ROSE, PLUM, WHITE, BLACK, LILAC, HOT, VIOLET], [WHITE, BLACK, BLUSH, PLUM, ROSE])
outfit("aurora_ruffle", "Aurora's own: ribbed band top, tiered ruffle mini with a yoke band, ribbed socks, chunky trainers", {"D_Ruffle": cotton(), "D_Bandtop": drape("accent", "rib", woven=0.60, rough=0.86, gloss=0.18, fuzz=0.35), "D_Socks": RIBBED, "D_Trainers": LEATHER},
       ["legs", "arms", "waist"], "warm", ["#7f4c8a"], [WHITE], hero="aurora")  # on screen a warm violet
DARK_TRAINERS = drape("#2b2931", "leather", woven=0.18, rough=0.52, gloss=0.42, fuzz=0.0, second=WHITE, second_rough=0.85)
rib = lambda tint, **k: drape(tint, "rib", woven=k.get("woven", 0.60), rough=0.86, gloss=0.18, fuzz=0.35)
bare = (["legs", "arms", "waist"], "warm")
outfit("diya_tank", "Diya's own: ribbed crop tank on broad straps, two-tiered ruffle mini, ribbed socks, dark chunky trainers",
       {"D_Twotier": cotton(), "D_Tank": rib("accent", woven=0.80), "D_Socks": RIBBED, "D_Trainers": DARK_TRAINERS}, *bare, [PLUM], [WHITE], hero="diya")
outfit("riya_ruffle", "Riya's own: ribbed crop tank, three-tiered ruffle mini with a bow, socks, white chunky trainers",
       {"D_Ruffle": cotton(), "D_Tank": rib("accent"), "D_Socks": RIBBED, "D_Trainers": LEATHER}, *bare, [ROSE], [WHITE], hero="riya")
outfit("sophie_twotier", "Sophie's own: ribbed band top, two-tiered mini, socks, white chunky trainers",
       {"D_Twotier": cotton(), "D_Bandtop": rib("accent"), "D_Socks": RIBBED, "D_Trainers": LEATHER}, *bare, [CREAM], [BLUSH], hero="sophie")
outfit("maya_jersey", "Maya's own: ribbed crop tank, soft jersey shorts with a drawstring, socks, white chunky trainers",
       {"D_Jerseyshorts": sweat("dye"), "D_Tank": rib("accent"), "D_Socks": RIBBED, "D_Trainers": LEATHER}, *bare, ["#8fa3bf"], [WHITE], hero="maya")
outfit("elara_twotier", "Elara's own: black ribbed crop tank, two-tiered mini, black socks, dark chunky trainers",
       {"D_Twotier": cotton(), "D_Tank": rib("accent"), "D_Socks": drape("#232127", "jersey", woven=0.3, rough=0.92, gloss=0.12, fuzz=0.5), "D_Trainers": DARK_TRAINERS}, *bare, [WINE], [BLACK], hero="elara")
# ---- gym, on the main women's figure
gym = lambda tint, second: drape(tint, "swim", woven=0.30, rough=0.70, gloss=0.28, fuzz=0.10, second=second, second_rough=0.75)
for who in SIX:
    name = who.capitalize()
    top, said = ("D_Crop", "plain halter crop") if who == "aurora" else ("D_Tank", "crop tank")  # a halter is tied on her own neck
    outfit(f"{who}_gym_run", f"{name}'s own, for running: {said}, running shorts with white piping, socks, trainers",
           {top: gym("accent", "accent"), "D_Runshorts": gym("dye", WHITE), "D_Socks": RIBBED, "D_Trainers": LEATHER}, *bare, [GYM[who][0]], [GYM[who][1]], hero=who)
    outfit(f"{who}_gym_jersey", f"{name}'s own, for the gym: {said}, jersey shorts with a drawstring, socks, trainers",
           {top: gym("accent", "accent"), "D_Jerseyshorts": sweat("dye"), "D_Socks": RIBBED, "D_Trainers": LEATHER}, *bare, [GYM[who][2]], [GYM[who][3]], hero=who)
outfit("ruffle_halter", "Tiered ruffle mini with a bow, halter crop top, sandals", {"M_Rufflebow": woven("dye"), "M_Halter": jersey("accent"), "M_Sandals": SANDALS},
       ["legs", "arms", "waist"], "warm", [ROSE, PLUM, BLACK, WHITE, VIOLET, BLUSH, HOT], [ROSE, WHITE, BLACK, PLUM, LILAC])
outfit("ruffle_crop", "Tiered ruffle mini with a bow, fitted crop top, trainers", {"M_Rufflebow": woven("dye"), "M_Crop": jersey("accent"), "M_Trainers": TRAINERS},
       ["legs", "waist"], "warm", [ROSE, PLUM, LILAC, BLACK, WHITE, VIOLET, HOT], [WHITE, BLUSH, BLACK, LILAC, ROSE])
outfit("tiefront_ruffle", "Tie-front top, tiered ruffle mini, sandals", {"M_Rufflebow": woven("dye"), "M_Tiefront": woven("accent"), "M_Sandals": PALE_SANDALS},
       ["legs", "waist"], "warm", [WHITE, BLUSH, LILAC, ROSE, BLACK, PLUM], [WHITE, BLUSH, LILAC, BLACK])
outfit("strappy_pleated", "Strappy top, pleated mini, trainers", {"M_Pleated": wool("dye"), "M_Strappy": jersey("accent"), "M_Trainers": TRAINERS},
       ["legs", "arms", "waist"], "warm", [BLACK, COAL, PLUM, WINE, NIGHT, VIOLET], [VIOLET, COAL, ROSE, WHITE, HOT, LILAC], petite=False)
outfit("tee_pleated", "Fitted tee, pleated mini, tights, ankle boots", {"M_Pleated": wool("dye"), "M_Tee": jersey("accent"), "M_Tights": TIGHTS, "M_Ankleboots": BOOTS},
       [], "mild", [PLUM, BLACK, WINE, COAL, VIOLET, NIGHT], [WHITE, BLACK, BLUSH, LILAC, ROSE], petite=False)
outfit("tube_denimmini", "Strappy top, denim mini, trainers", {"M_Denimmini": denim(), "M_Strappy": jersey("accent"), "M_Trainers": TRAINERS},
       ["legs", "arms", "waist"], "warm", BLUES, [ROSE, WHITE, BLACK, VIOLET, HOT, LILAC])
outfit("offshoulder_skater", "Off-shoulder top, skater skirt, sandals", {"M_Skater": wool("dye"), "M_Offshoulder": jersey("accent"), "M_Sandals": SANDALS},
       ["legs", "arms"], "warm", [BLACK, PLUM, ROSE, VIOLET, WHITE, WINE], [WHITE, BLUSH, BLACK, LILAC, ROSE])
outfit("tank_skater", "Tank top, skater skirt, waist chain, ankle boots", {"M_Skater": wool("dye"), "M_Tank": jersey("accent"), "M_Chain": gold, "M_Ankleboots": BOOTS},
       ["legs", "arms"], "mild", [ROSE, BLACK, LILAC, PLUM, WHITE, HOT], [BLACK, WHITE, PLUM, BLUSH, COAL])
# ---- gym
outfit("gym_set", "Gym set: wide-strap crop top, fitted shorts with side stripes, trainers", {"M_Gymshorts": sport("dye", pattern="stripe", second=WHITE), "M_Strappy": sport("dye"), "M_Trainers": TRAINERS},
       ["legs", "arms", "waist"], "warm", [ROSE, VIOLET, BLACK, PLUM, HOT, COAL, LILAC], [ROSE, VIOLET, BLACK, HOT, LILAC])
outfit("gym_leggings", "Gym set: halter crop top, leggings, trainers", {"M_Leggings": sport("dye"), "M_Halter": sport("accent"), "M_Trainers": TRAINERS},
       ["legs", "arms", "waist"], "mild", [BLACK, PLUM, COAL, VIOLET, NIGHT, WINE], [ROSE, VIOLET, WHITE, HOT, LILAC, BLACK])
# ---- dresses
outfit("minidress", "Fitted mini dress, waist chain, ankle boots", {"M_Minidress": jersey("dye"), "M_Chain": gold, "M_Ankleboots": BOOTS},
       ["legs", "arms"], "warm", [BLACK, PLUM, ROSE, WINE, VIOLET, WHITE, HOT], [BLACK])
outfit("skaterdress", "Skater dress, bangles, sandals", {"M_Sundress": woven("dye"), "M_Trinkets": gold, "M_Sandals": PALE_SANDALS},
       ["legs", "arms"], "warm", [ROSE, LILAC, WHITE, BLACK, PLUM, BLUSH, VIOLET], [WHITE])
outfit("shirtdress", "Shirt dress, ankle boots", {"M_Shirtdress": woven("dye"), "M_Ankleboots": TAN_BOOTS},
       ["legs"], "warm", [WHITE, BLUSH, LILAC, BLACK, ROSE, CREAM], [WHITE])
outfit("knitdress", "Knit dress, tights, chunky boots", {"M_Knitdress": knit("dye"), "M_Tights": TIGHTS, "M_Chunky": CHUNKY},
       [], "cold", [PLUM, BLACK, WINE, ROSE, COAL, VIOLET, CREAM], [BLACK])
# ---- shorts and trousers
outfit("crop_denimshorts", "Fitted crop top, denim shorts, trainers", {"M_Denimshorts": denim(), "M_Crop": jersey("accent"), "M_Trainers": TRAINERS},
       ["legs", "waist"], "warm", BLUES, [ROSE, WHITE, BLACK, LILAC, HOT, VIOLET])
outfit("halter_jeans", "Halter crop top, high-waist jeans, belt, ankle boots", {"M_Jeans": denim(), "M_Halter": jersey("accent"), "M_Belt": BELT, "M_Ankleboots": BOOTS},
       ["arms", "waist"], "mild", BLUES, [BLACK, WHITE, ROSE, PLUM, VIOLET, HOT])
outfit("leather_jeans", "Tee, leather jacket, high-waist jeans, ankle boots", {"M_Jeans": {**denim(), "under": 0.014}, "M_Tee": jersey("accent"), "M_Leatherjacket": {"sheet": "Hide", "tint": BLACK, "gloss": 0.55}, "M_Ankleboots": BOOTS},
       [], "mild", BLUES, [WHITE, ROSE, BLACK, LILAC, BLUSH])
outfit("hoodie_leggings", "Hooded jumper, leggings, trainers", {"M_Leggings": sport("dye"), "M_Hoodie": knit("accent", under=-0.015), "M_Trainers": TRAINERS},
       ["legs"], "mild", [BLACK, COAL, PLUM, NIGHT, WINE], [ROSE, LILAC, WHITE, BLUSH, VIOLET, COAL])
# ---- for the cold
outfit("jumper_denimmini", "Cropped jumper, denim mini, tights, ankle boots", {"M_Denimmini": denim(), "M_Jumper": knit("accent"), "M_Tights": TIGHTS, "M_Ankleboots": BOOTS},
       [], "cold", BLUES, [BLUSH, CREAM, LILAC, ROSE, BLACK, PLUM])
outfit("jumper_pleated", "Jumper, pleated mini, tights, ankle boots", {"M_Pleated": wool("dye"), "M_Jumper": knit("accent"), "M_Tights": TIGHTS, "M_Ankleboots": BOOTS},
       [], "cold", [PLUM, BLACK, WINE, COAL, NIGHT], [CREAM, BLUSH, LILAC, BLACK, ROSE], petite=False)
outfit("ribbed_skater", "Ribbed long-sleeve, skater skirt, tights, chunky boots", {"M_Skater": wool("dye"), "M_Ribbed": knit("accent"), "M_Tights": TIGHTS, "M_Chunky": CHUNKY},
       [], "cold", [WINE, PLUM, BLACK, ROSE, VIOLET], [BLACK, CREAM, PLUM, COAL])
outfit("hoodie_shorts", "Hooded jumper, denim shorts over tights, chunky boots", {"M_Denimshorts": denim(), "M_Hoodie": knit("accent", under=-0.015), "M_Tights": TIGHTS, "M_Chunky": CHUNKY},
       [], "cold", BLUES, [ROSE, LILAC, CREAM, PLUM, COAL])
outfit("jumper_jeans", "Thick jumper, jeans, chunky boots", {"M_Jeans": denim(), "M_Jumper": knit("accent"), "M_Chunky": CHUNKY},
       [], "cold", BLUES, [CREAM, ROSE, LILAC, PLUM, BLACK, BLUSH])
# ---- calmer cuts: matrons and elders
calm = dict(calm=True)
outfit("blouse_kneeskirt", "Blouse with rolled sleeves, knee skirt, ankle boots", {"M_Kneeskirt": wool("dye"), "M_Blouse": woven("accent"), "M_Ankleboots": TAN_BOOTS},
       ["legs"], "mild", [PLUM, BLACK, WINE, COAL, NIGHT, SAGE, CAMEL], [WHITE, BLUSH, LILAC, CREAM], **calm)
outfit("cardigan_kneeskirt", "Tank, open cardigan, knee skirt, ankle boots", {"M_Kneeskirt": {**wool("dye"), "under": 0.012}, "M_Tank": jersey(WHITE), "M_Cardigan": knit("accent"), "M_Ankleboots": BOOTS},
       ["legs"], "mild", [BLACK, PLUM, COAL, WINE, NIGHT, CAMEL], [ROSE, LILAC, CREAM, PLUM, BLUSH, SAGE], **calm)
outfit("blouse_wide", "Blouse with rolled sleeves, wide trousers, sandals", {"M_Wide": woven("dye"), "M_Blouse": woven("accent"), "M_Sandals": SANDALS},
       ["legs"], "warm", [BLACK, CREAM, PLUM, COAL, CAMEL, WHITE], [WHITE, BLUSH, LILAC, ROSE, BLACK], **calm)
outfit("cardigan_wide", "Tank, open cardigan, wide trousers, trainers", {"M_Wide": woven("dye"), "M_Tank": jersey(WHITE), "M_Cardigan": knit("accent"), "M_Trainers": WHITE_TRAINERS},
       [], "mild", [BLACK, COAL, PLUM, NIGHT, CAMEL], [LILAC, ROSE, CREAM, BLUSH, SAGE, PLUM], **calm)
outfit("blouse_jeans", "Blouse, jeans, belt, ankle boots", {"M_Jeans": denim(), "M_Blouse": woven("accent"), "M_Belt": BELT, "M_Ankleboots": TAN_BOOTS},
       [], "mild", BLUES, [WHITE, BLUSH, LILAC, ROSE, PLUM, BLACK], **calm)
outfit("jumper_kneeskirt", "Jumper, knee skirt, tights, ankle boots", {"M_Kneeskirt": wool("dye"), "M_Jumper": knit("accent"), "M_Tights": TIGHTS, "M_Ankleboots": BOOTS},
       [], "cold", [PLUM, BLACK, WINE, COAL, NIGHT], [CREAM, ROSE, LILAC, BLUSH, SAGE], **calm)
outfit("cardigan_jeans", "Ribbed top, open cardigan, jeans, chunky boots", {"M_Jeans": {**denim(), "under": 0.014}, "M_Ribbed": {**knit(CREAM), "under": 0.024}, "M_Cardigan": knit("accent"), "M_Chunky": CHUNKY},
       [], "cold", BLUES, [PLUM, ROSE, LILAC, WINE, COAL, SAGE], **calm)
# ---- swimwear: full cover, at the water only
two = drape("dye", "swim", woven=0.35, rough=0.70, gloss=0.16, fuzz=0.15, second=WHITE, second_rough=0.7, lining="dye pale")
dotted = two | dict(printed=4, print_tint="#efe8f6")
outfit("aurora_bikini", "Aurora's own, by the water: lined halter top with a broad band and a small bow, full brief under the navel, small white dots, white binding", {"D_Halter": dotted, "D_Brief": dotted},
       ["legs", "arms", "waist"], "warm", ["#8868b0"], [WHITE], hero="aurora", **swim)
outfit("aurora_bikini_wrap", "Aurora's own, by the water: the same with a wrap skirt tied at the hip, sandals", {"D_Halter": dotted, "D_Brief": dotted, "D_Wrap": cotton("dye pale"), "M_Sandals": PALE_SANDALS},
       ["legs", "arms", "waist"], "warm", ["#8868b0"], [WHITE], hero="aurora", **swim)
# the other five: one brief; a scooped or a straight top on broad straps (a halter is tied on Aurora's own neck); with or without the wrap skirt
for who, top, over, dye, trim, print_, look in (
        ("diya", "D_Scooptop", "", "#5e2a58", "#c79a3c", {}, "aubergine edged in gold"),
        ("riya", "D_Squaretop", "", "#c98592", WHITE, dict(printed=1, print_tint="#f0dcdc"), "dusty pink with small dots"),
        ("sophie", "D_Scooptop", "D_Wrap", "#e8cd7c", WHITE, {}, "butter yellow with white piping, wrap skirt, sandals"),
        ("maya", "D_Squaretop", "D_Wrap", "#1f7a7c", WHITE, dict(printed=3, print_tint="#2f9693"), "teal in two shades of stripe, wrap skirt, sandals"),
        ("elara", "D_Scooptop", "", "#6d1f31", "#efe3c8", {}, "wine red bound in cream")):
    cloth = two | {"second": trim} | print_
    parts = {top: cloth, "D_Brief": cloth} | ({over: cotton("dye pale"), "M_Sandals": PALE_SANDALS} if over else {})
    outfit(f"{who}_swim", f"{who.capitalize()}'s own, by the water: lined top on broad straps, full brief under the navel: {look}", parts, ["legs", "arms", "waist"], "warm", [dye], [WHITE], hero=who, **swim)
# ---- the wide band top: strapless, one high level edge; by day with a skirt or trousers, at the water with the full brief
PRINT = {"aurora": (4, "#efe8f6"), "riya": (1, "#f0dcdc"), "maya": (3, "#2f9693")}  # dots, small dots, stripes; the others plain
band = lambda tint, weave="jersey", **k: drape(tint, weave, woven=k.pop("woven", 0.50), rough=k.pop("rough", 0.84), gloss=0.18, fuzz=0.3, **k)
for who, day, under_, dye, accent, tint, said in (
        ("aurora", band("accent", "rib", woven=0.60), "D_Ruffle", "#7f4c8a", WHITE, "#8868b0", "white ribbed band top, violet ruffle mini"),
        ("diya", band("accent", woven=0.70), "D_Twotier", PLUM, "#d9b98a", "#5e2a58", "sand jersey band top, plum two-tiered mini"),
        ("riya", band("accent", printed=3, print_tint=WHITE), "D_Ruffle", ROSE, "#efc3cf", "#c98592", "blush striped band top, rose ruffle mini"),
        ("sophie", band("accent", "cotton", woven=0.55), "D_Twotier", CREAM, "#9db4c8", "#e8cd7c", "pale blue cotton band top, cream two-tiered mini"),
        ("maya", band("accent", "rib", woven=0.75), "M_Jeans", DENIM, "#e39a7c", "#1f7a7c", "coral ribbed band top, jeans"),
        ("elara", band("accent", "cotton", woven=0.40), "D_Twotier", WINE, BLACK, "#6d1f31", "black cotton band top, wine two-tiered mini")):
    skirt = under_ != "M_Jeans"
    low = {under_: cotton()} if skirt else {under_: denim()}
    outfit(f"{who}_band", f"{who.capitalize()}'s own: {said}, trainers", {"D_Bandtop": day, **low, **({"D_Socks": RIBBED, "D_Trainers": DARK_TRAINERS if who in ("diya", "elara") else LEATHER} if skirt else {"M_Trainers": WHITE_TRAINERS})},
           ["legs", "arms", "waist"] if skirt else ["arms", "waist"], "warm", [dye], [accent], hero=who)
    cloth = two | dict(second=WHITE, print_tint=PRINT[who][1], printed=PRINT[who][0]) if who in PRINT else two
    outfit(f"{who}_band_swim", f"{who.capitalize()}'s own, by the water: lined band top, full brief under the navel", {"D_Bandtop": cloth, "D_Brief": cloth}, ["legs", "arms", "waist"], "warm", [tint], [WHITE], hero=who, **swim)
outfit("swim_one", "Sporty one-piece swimsuit, sandals", {"M_Swim_one": sport("dye"), "M_Sandals": SANDALS}, ["legs", "arms"], "warm", [BLACK, PLUM, NIGHT, ROSE, VIOLET], [WHITE], **swim)
outfit("swim_two", "Two-piece swimsuit with full cover", {"M_Swim_top": sport("dye"), "M_Swim_bottom": sport("dye")}, ["legs", "arms", "waist"], "warm", [PLUM, BLACK, ROSE, NIGHT, VIOLET], [WHITE], **swim)
outfit("swim_shirt", "Two-piece swimsuit and open shirt", {"M_Swim_top": sport("dye"), "M_Swim_bottom": sport("dye"), "M_Openshirt": woven("accent")}, ["legs", "waist"], "warm",
       [BLACK, ROSE, PLUM, NIGHT], [WHITE, BLUSH, LILAC], **swim)

UNDER = {
    # the draped pieces close to the skin, so that a hand before a skirt stays before it
    0.038: ["D_Socks"], 0.036: ["D_Trainers"], 0.042: ["D_Halter", "D_Tank", "D_Crop", "D_Scooptop", "D_Squaretop", "D_Bandtop"], 0.043: ["D_Brief", "D_Runshorts", "D_Jerseyshorts"], 0.0360001: ["D_Wrap"], 0.0440001: ["D_Ruffle", "D_Twotier"],
     # metres a piece stands back behind what is worn over it; the body's own skin stands 0.05 back. An outfit may say its own "under" for a piece
    0.040: ["M_Tights", "M_Anklesocks"],  0.034: ["M_Swim_one", "M_Swim_top", "M_Swim_bottom", "M_Bikini_top", "M_Bikini_bottom"],
    0.028: ["M_Trainers", "M_Sandals"],
    0.024: ["M_Tee", "M_Tank", "M_Blouse", "M_Offshoulder", "M_Crop", "M_Halter", "M_Tube", "M_Strappy", "M_Tiefront"],
    0.022: ["M_Trinkets"], 0.018: ["M_Wide", "M_Gymshorts"], 0.014: ["M_Sundress", "M_Shirtdress", "M_Knitdress", "M_Minidress"],
    0.012: ["M_Jumper", "M_Ribbed", "M_Rufflebow", "M_Wrapskirt"], 0.006: ["M_Hoodie"],
    0.004: ["M_Belt", "M_Chain"],
    0.008: ["M_Denimshorts", "M_Pleated", "M_Denimmini", "M_Skater"],
    -0.004: ["M_Leggings", "M_Kneeskirt"],
    0.002: ["M_Jeans"],
    -0.002: ["M_Ankleboots", "M_Chunky"],
    0.0: ["M_Cardigan", "M_Leatherjacket", "M_Openshirt"],
}
COMMENT = ("W25-M. The modern wardrobe (tools/book_modern.py writes this file; tools/build_modern.py cuts the pieces; scripts/systems/modern_wear.gd wears them). "
           "In `parts` the word dye is the outfit's first colour, accent its second, 'dye dark' and 'dye pale' their shades. `dyes` and `accents`: colours that suit it. "
           "`bare`: the skin it shows, as the body's own pieces (`skin`: legs, arms, waist; breast and lap are in none). `under`: metres a piece stands back behind what is worn "
           "over it. `inside`: pieces whose inside is seen (skirts). `climate`: warm, mild, cold. `calm`: a cut for matrons and elders. `swim`: worn only where and when "
           "data/women_modern.json's rules allow. `petite: false`: not given to the petite build. pattern stripe with `second`: a piece of two colours in one draw (sole, side stripes).")


def main():
    lists = {}  # CHEST, SEAT ... as the cuts name them, read without their numpy
    for node in ast.parse(open(os.path.join(HERE, "humans", "modern.py"), encoding="utf8").read()).body:
        if isinstance(node, ast.Assign) and isinstance(node.targets[0], ast.Name) and isinstance(node.value, ast.Tuple) and all(isinstance(e, ast.Constant) for e in node.value.elts):
            lists[node.targets[0].id] = [e.value for e in node.value.elts]
    pieces = {p for _, o in OUT for p in o["parts"]}
    under = {p: u for u, names in UNDER.items() for p in names}
    missing = pieces - set(under)
    if missing:
        raise SystemExit(f"no layer for {sorted(missing)}")
    book = {"_comment": COMMENT, "bodies": ["slim", "round", "hourglass", "tall", "smith", "petite", "matron", "middle", "elder", "hunter"], "model": "modern/%s.glb",
            "under": dict(sorted(under.items(), key=lambda q: -q[1])),
            "inside": ["M_Wrapskirt", "M_Pleated", "M_Denimmini", "M_Skater", "M_Rufflebow", "M_Kneeskirt", "M_Sundress", "M_Shirtdress", "M_Knitdress", "M_Minidress"],
            "figure": {"aurora": "aurora", "diya": "aurora", "riya": "aurora", "sophie": "aurora", "maya": "aurora", "elara": "aurora"},
            "surfaces": {}, "skin": {"legs": "Legs", "arms": "Arms", "waist": "Waist"},
            "chest": lists["CHEST"] + ["D_Halter", "D_Crop", "D_Tank", "D_Scooptop", "D_Squaretop", "D_Bandtop"], "seat": lists["SEAT"] + ["D_Ruffle", "D_Twotier", "D_Brief", "D_Runshorts", "D_Jerseyshorts"], "crop": ["M_Crop", "M_Halter", "M_Tube", "M_Strappy", "M_Tiefront", "M_Swim_top", "M_Bikini_top"],
            "dresses": dict(OUT)}
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "..", "data", "dresses_modern.json")  # another place: to compare first
    with open(path, "w", encoding="utf8", newline="\n") as f:
        json.dump(book, f, indent=1, ensure_ascii=False)
        f.write("\n")
    print(f"{len(OUT)} outfits, {len(pieces)} pieces -> {os.path.normpath(path)}")


if __name__ == "__main__":
    main()
