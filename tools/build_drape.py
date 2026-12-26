"""Builds the draped wardrobe (W28): garments hung by cloth simulation on a woman's own figure, their folds, gathers, seams
and stitches baked into one sheet an outfit.

    python tools/build_drape.py --hero aurora [--only ruffle,trainers]     then Godot --import

Reads .cache/heroes/<who>_body.npz (her figure as she is drawn, tools/build_heroes.py) and tools/humans/modern_poses.json
(what her bones do, tools/look/poses.gd). Writes assets/models/modern/drape_<who>.glb and, under assets/textures/modern/,
<sheet>_normal.png and <sheet>_mask.png; the pieces are named in data/dresses_modern.json (tools/book_modern.py), whose
colours the game puts on (scripts/systems/garment.gdshader). Needs Blender in .cache/tools for new hangings; those already
hung lie in .cache/drape under a key of all that went into them. Every build checks its garments in every pose
(tools/humans/drape_check.py) and leaves out an outfit that fails, maps and net both. Another woman: another npz and her line in LOOKS."""
import json
import os
import pickle
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "humans")]
import numpy as np  # noqa: E402

import build_modern as bm  # noqa: E402
import drape_body  # noqa: E402
import drape_check as dc  # noqa: E402
import drape_looks as looks  # noqa: E402
import drape_net as net  # noqa: E402
import drape_levels as levels  # noqa: E402
import drape_spots as spots  # noqa: E402
import drape_tops as tops  # noqa: E402
import drape_verdict as verdict  # noqa: E402
import drape_write  # noqa: E402
from build_modern import bh, bw, mh, rigs, women  # noqa: E402

SHEETS = os.path.join(bh.ROOT, "assets", "textures", "modern")
LOOKS = {"aurora": ["ruffle", "trainers", "tank", "gym", "swim", "swimtops", "tubes"]}
NOT_SEATED = ("D_Brief", "D_Wrap")  # the low brief and its wrap skirt: worn standing and walking only, so these two are not asked in the seated poses, what is worn with them is (the coordinator, 26 December; tests/test_w34_shore.gd keeps whoever wears them from sitting)
GONE = ("D_Frill", "D_Tube")  # pieces no look has any more
SAME = ("diya", "riya", "sophie", "maya", "elara")  # their figures are hers up to the collarbones, and so are the clothes ("figure" of data/dresses_modern.json)


def figure(who):
    """-> her skeleton with her own joints, and her dummy."""
    folk = json.load(open(os.path.join(HERE, "humans", "heroes.json"), encoding="utf8"))["women"][who]["body"]
    base = mh.Base(mh.Store(os.path.join(bh.ROOT, ".cache", "dl")))
    rig = rigs.Rig(bh.ru, os.path.join(bh.CHARS, "wick.glb"))
    own = women.figure(base, rig.bones, bw.BOOK["bodies"]["folk_w_" + folk], bh.Body(base, bh.RECIPES["wanderer"]))[1]
    rig.wear(own)
    return rig, drape_body.Dummy(os.path.join(bh.ROOT, ".cache", "heroes", who + "_body.npz"), rig.bones, own)


def same_figure(who, high=1.40, most=0.001):
    """The others really have her figure below the collarbones, or the shared clothes would not be theirs."""
    load = lambda n: np.load(os.path.join(bh.ROOT, ".cache", "heroes", n + "_body.npz"), allow_pickle=True)
    her = load(who)
    low = np.asarray(her["own"], float)[:, 1] < high
    for n in SAME:
        far = float(np.linalg.norm(np.asarray(load(n)["own"], float) - her["own"], axis=1)[low].max())
        if far > most:
            raise SystemExit(f"{n} is no longer built like {who}: {far * 1000:.1f} mm apart")


def asked(worn, seen):
    """What is judged together, and in which poses: everything in all of them, but the pieces of NOT_SEATED in no seated one."""
    if not set(worn) & set(NOT_SEATED):
        return [(worn, seen)]
    rest = tuple(p for p in worn if p not in NOT_SEATED)
    up, sat = ({n: m for n, m in seen.items() if n.startswith("Sit") == s} for s in (False, True))
    return [(worn, up)] + ([(rest, sat)] if rest else [])


def build(who, only):
    same_figure(who)
    t0 = time.time()
    rig, D = figure(who)
    poses = dc.poses(D.bones)
    kept = os.path.join(drape_body.CACHE, f"joined_{who}.pkl")  # sheets not built this time keep what they had
    pieces = {}
    failed, sheets = [], []
    for name in only or LOOKS[who]:
        look = looks.LOOKS[name](D, poses, who)
        seen = {n: m for n, m in poses.items() if n.startswith(looks.AT_WATER) or not name.startswith("swim")}
        if name == "tubes":  # strapless: asked with her arms up, out and round somebody too
            seen |= tops.raised(D, poses["Stand"])
        sheet, size, parts = look.sheet, look.size, look.parts
        print(f"  {name}: cut and hung, {time.time() - t0:.0f} s", flush=True)
        wrong = []
        for worn in look.sets:
            for these, when in asked(worn, seen):
                wrong += verdict.judge(D, name + (" " + " ".join(these) if len(look.sets) > 1 else ""), {p: parts[p] for p in these}, when)
        every = [q for group in parts.values() for q in group]
        for on in (None, *look.loose):  # cloth shades cloth, and only what is worn together; her body never, or it would show in the map
            worn = [q for piece, group in parts.items() if (piece == on or on is None and piece not in look.loose) for q in group if not getattr(q, "twin", None)]
            if worn:
                net.shade(worn, [q.p.reshape(-1, 3) for q in parts.get("D_Brief", [])] if on else [])
        scale = net.pack(every, size)
        maps = net.bake(every, size)
        wrong += [f"{name}: {x}" for x in spots.judge(parts, maps[1])]
        made = {n: poses[p] for n, p in (looks.CLOSE | looks.skirts.POSES).items()}
        nets = {(piece, k): drape_write.joined(group, share, made) for piece, group in parts.items() for k, share in enumerate(drape_write.SHARES)}
        for worn in look.sets:  # the finest net is asked too: it is that which is drawn, not the dense cloth
            for k in range(len(drape_write.SHARES)):
                for these, when in asked(worn, seen):
                    wrong += levels.judge(D, " ".join(these), {p: nets[p, k] for p in these}, k, when)
        failed += wrong
        if wrong and "--anyway" not in sys.argv:
            continue  # neither its maps nor its net go into the game: the two always belong together
        sheets.append((sheet, maps))
        for piece, group in parts.items():
            for level in range(len(drape_write.SHARES)):
                pieces[piece + (f"_L{level}" if level else "")] = (sheet, nets[piece, level])
        print(f"  {name}: sheet {sheet} {size[0]} x {size[1]}, {scale / 100:.1f} px/cm, " + " ".join(p + "=" + "/".join(str(len(pieces[n][1]["tris"])) for n in (p, p + "_L1", p + "_L2", p + "_L3")) for p in parts) + f", {time.time() - t0:.0f} s", flush=True)
    if "--try" in sys.argv:  # everything asked, nothing written
        print(f"tried, {time.time() - t0:.0f} s: " + ("all checks passed" if not failed else "refused\n  " + "\n  ".join(failed)))
        return
    if not sheets:
        raise SystemExit("not written:\n  " + "\n  ".join(failed))
    if only and os.path.exists(kept):  # read only now: another build may have ended meanwhile
        pieces = {n: g for n, g in pickle.load(open(kept, "rb")).items() if not n.startswith(GONE)} | pieces
    pickle.dump(pieces, open(kept, "wb"))
    for sheet, maps in sheets:
        net.save_sheet(SHEETS, sheet, *maps)
    path = drape_write.write("drape_" + who, rig, pieces)
    print(f"{who}: {len(pieces) // len(drape_write.SHARES)} pieces in {len(drape_write.SHARES)} levels, {sum(len(g['tris']) for _, g in pieces.values())} triangles, {os.path.getsize(path) / 1e6:.1f} MB, {time.time() - t0:.0f} s" + ("" if not failed else "\nfailed" + (", left out:" if "--anyway" not in sys.argv else ", WRITTEN ANYWAY:") + "\n  " + "\n  ".join(failed)))


if __name__ == "__main__":
    said = lambda flag: sys.argv[sys.argv.index(flag) + 1].split(",") if flag in sys.argv else None
    for who_ in said("--hero") or list(LOOKS):
        build(who_, said("--only"))
