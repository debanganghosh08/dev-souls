"""Gives the six main women their own looks again. build_people.py deals skin by turn and spread_looks.py deals body and
hair by turn, so this runs last of the three:

    python tools/build_people.py; godot --headless --path . --script tools/place_people.gd
    python tools/spread_looks.py; python tools/main_looks.py

A woman gets "hero" (the close face, body and hair of data/heroes.json) only when her model is built.
"""
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATH = os.path.join(ROOT, "data", "women", "zhearts.json")
# id: skin, body, hair piece, hair colour, jewels
LOOKS = {
    "aurora": ("w_rose", "hourglass", "Curls", "#5e2a17", ["Hoops"]),
    "diya": ("w_amber", "round", "Curls", "#3a2618", ["Jhumkas", "Bangles", "Necklace"]),
    "riya": ("w_brown", "tall", "Waves", "#17120f", ["Hoops", "Bangle"]),
    "sophie": ("w_fair", "slim", "Waves", "#3a2618", ["Drops"]),
    "maya": ("w_amber", "hourglass", "Bob", "#17120f", ["Hoops"]),
    "elara": ("w_fair", "slim", "Curls", "#6e3b22", ["Drops"]),
}

AGES = {"aurora": 31, "diya": 32, "riya": 34, "sophie": 29, "maya": 30, "elara": 33}


def main():
    data = json.load(open(PATH, encoding="utf-8"))
    built = json.load(open(os.path.join(ROOT, "data", "heroes.json"), encoding="utf-8"))["women"]
    for key, (skin, body, piece, hair, jewels) in LOOKS.items():
        look = data["women"][key]["look"]
        look.update(skin=skin, body=body, model="characters/folk_w_%s.glb" % body, hair_piece=piece, hair=hair,
                    jewels=jewels, jewel="#c8983a", grime=0.0)
        data["women"][key]["age"] = AGES[key]
        look.pop("hero", None)
        if key in built:
            look["hero"] = key
    with open(PATH, "w", encoding="utf-8", newline="\n") as out:
        json.dump(data, out, ensure_ascii=False, indent="\t")
    print("main women:", ", ".join(k + (" (close)" if k in built else "") for k in LOOKS))


if __name__ == "__main__":
    main()
