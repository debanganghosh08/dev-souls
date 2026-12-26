"""The sheets of the five women whose faces are measured from their pictures (tools/humans/face_solve.py, face_fit.py):
    python -I tools/build_hero_faces.py            assets/textures/heroes/Hero_face_paint, Hero_face_form, Hero_brows_own
    python -I tools/build_hero_faces.py --brows    the brows only
Normals, pores, lashes, hair and body they share with Aurora, whose own sheets this never touches. The scalp is taken from hers."""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_heroes as b  # noqa: E402
import numpy as np  # noqa: E402
from PIL import Image  # noqa: E402

skin, heroine, realistic = b.skin, b.heroine, b.realistic


def save(im, name):
    path = os.path.join(b.SHEETS, name + ".png")
    im.save(path)
    if not os.path.exists(path + ".import"):
        open(path + ".import", "w", encoding="utf8", newline="\n").write(b.TEXTURE % 2)
    b.say(name, im.size)


def main():
    save(skin.brows(skin.OWN_BROWS), "Hero_brows_own")
    if "--brows" in sys.argv:
        return
    m = realistic.Mesh("body_female_realistic", 1)
    part = m.islands()
    plan = skin.plan_of(m, part)
    uv, on = skin.laid(m, part, plan)
    size = skin.SIZE["head"]
    first = ~np.isin(skin.charts(m, part)[0], list(plan["twins"]))[m.face_of]
    pick = np.nonzero(on[m.face_of] & first & (heroine.mm(m.v)[m.tris][:, :, 1].min(1) > -330))[0]
    of, bary = skin.raster(uv[m.corners[pick]].reshape(-1, 2) * size, np.arange(len(pick) * 3).reshape(-1, 3), size)
    there = of >= 0
    colour, form, _ = skin.head_paint(m, part, plan, None, (there, pick[of[there]], bary[there]), own=True)
    old, new = np.asarray(Image.open(os.path.join(b.SHEETS, "Hero_head_form.png")).convert("RGBA")), np.array(form)
    new[..., 1] = old[..., 1]
    save(colour, "Hero_face_paint")
    save(Image.fromarray(new, "RGBA"), "Hero_face_form")


if __name__ == "__main__":
    main()
