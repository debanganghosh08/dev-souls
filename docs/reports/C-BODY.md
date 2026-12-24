# C-BODY, part 1: the player as a real textured human

**What.** `wick.glb` (flat, faceted) is replaced on the player by `wanderer.glb`: a lean hooded traveller built from
MakeHuman CC0 data by our own scripts. Skeleton names, tree, rest rotations and the 19 clips are wick's, so clips,
weapons, shield, torch and garments attach by name. Joints sit at human places; the legs were re-solved by IK for the
longer body (reach over full stretch in 0.1 % of frames). The bone shoulder pads and white hands are gone.
- Cloth is cut, slit and frayed before decimation; belt, strap, satchel and bracers are made in code. The right hand
  closes on the grip with the fist of the `Sword_Slash` clip (`HandHold`).
- Armour and cloaks are hidden `Fit_*` meshes in the same file, shown and tinted by the item worn. Figures without
  them keep the old armour cuts and `GarmentKit`.

**Rebuild.** `tools/fetch_humans.py` (pinned, hash-checked, ~500 MB), `tools/build_humans.py`, Godot `--import`,
`build_humans.py --pack`, `--import`, `fetch-assets.mjs --credits`; steps are in README. A fresh checkout needs them:
the player scene points at the built file. A build in a scratch folder from only the fetched set gave the same bytes.

**Files.** New: `tools/{fetch,build}_humans.py`, `tools/humans/*`, `tools/look/figure.{gd,ps1}` (turntable),
`scripts/systems/human_look.gd`, `hand_hold.gd`, `human.gdshaderinc`, `human_{cloth,skin,hair}.gdshader`,
`tests/test_c_body.gd`. Edited: `scenes/player/player.tscn` (model, dead overrides and materials out), `wardrobe.gd`,
`armour_kit.gd`, `player_weapons.gd`, `data/garments.json` (one `cloth` key), `tools/fetch-assets.mjs`,
`tools/assets.json`, `tools/assets-manifest.json`, `CREDITS.md`, `README.md`.

**Tests.** `test_c_body.gd` 8 pass. No existing test was changed and no pin had to move. Full suite: 785 passed, 0 failed, 0 script errors.

**Numbers.** 32,639 triangles in the default dress (robe 11,000, skin 6,500, straps 4,852, hood 4,500, boots 3,600,
trousers 1,103, hair, brows, lashes, eyes 1,084). **Full iron and a cloak: 46,069, over the 35k budget**, as the body
stays under the armour. Robe and hood 2048, skin 1024x2048, small parts 1024 or less: 28 sheets, 23 MB compressed.
The file is 24.4 MB. Height 1.886 m.

**Pictures** in `.cache/look/shots/`: `c_body.jpg` (poses, light, face, hand), `c_body_gear.jpg` (every cloak, armour
standing and moving), `c_body_level.jpg` (the real level). Woven cloth, worn hems, a face under the hood, a closed
grip; no holes and no bare skin in the poses shot.

**Weak points.** The hood peaks in the run. The leather coat is a cape, open in front; both helms share one shape; the
quilted jack shows no quilting. A slung round shield hangs a little off the arm. The cloak is skinned, not simulated.

**Corrected in part 2.** The player does have LODs (Godot makes them at import: half, quarter, eighth). The black figure
against the light, the clean young face and a red, scaly patch at the neck (a uv island the painter had missed) are mended.

**Unverified.** Motion was judged from still frames, never in live play. Climbing and swimming have no clips of their own.

# Part 2: villagers and the human enemies

**What.** Eight bodies (man, lad, broad, elder, woman, crone, youth, dead) in `characters/folk_*.glb`, each holding a chest
of about 45 pieces cut to fit it; a `look` names the pieces worn and a colour, which is the average the cloth then has.
All 28 people of `data/npcs.json`, 15 villagers (`data/villagers.json`, by the line they speak) and six kinds
(castle_guard, ruined_soldier, hunter, archer, drowned, boss_keel) wear them. Ids, scales, stats, reach and timings are
untouched. No human figure uses an old flat model any more; only animals do (the skeletons: part 3).
- Light: a little sun comes back off the ground into a figure's shadow side, in the shaders only.
- What a garment covers is not drawn (`tucked`), so shirts and boots do not come through. Dirt on plate is matt.
- The two old people sat on air: the stool's path in `npcs.json` was wrong. Lanterns are in the raised hand and hang
  plumb (`plumb.gd`; the lantern's `at` in `enemies.json` moved 4 cm up).

**Rebuild.** After part 1: `build_folk.py`, `--import`, `build_folk.py --pack`, `--import`, then `retarget_ual.py --only
folk_...` and `build_anim.gd` for `assets/anim/ual_folk_*.res` (needs the UAL sources in `.cache/ual`), credits.

**Files.** New: `tools/build_folk.py`, `tools/humans/folk.{py,json}`, `tools/look/crowd.gd`, `scripts/systems/folk_look.gd`,
`villager_look.gd`, `plumb.gd`, `data/villagers.json`, `data/people_sheets.json` (generated), `tests/test_c_folk.gd`.
Edited: `villager.tscn`, `cast_look.gd`, `cast_anim.gd`, `cast_npc.gd`, `enemy.gd`, `npcs.json`, `enemies.json`,
`retarget_ual.py`, `build_anim.gd`, `human*.gdshader*`, `tools/humans/*`, `fetch_humans.py`, README, manifest, credits.

**Tests.** Full suite 813 passed, 0 failed, 0 script errors. No existing test changed, no pin moved.

**Numbers.** Most have 10,700 to 14,000 triangles, with what they hold, and 7 to 12 draws. **Over the 14k limit: castle_guard 19,600,
boss_keel 19,500, aldous 17,700, pilgrim 16,100, archer 15,500, hunter 15,200, bram 15,100, ruined_soldier 14,500**; about 7k of the guard is
sword and shield. Without what they hold: guard 12,700, archer and hunter 13,300, soldier 11,100. LODs measured on one body: half, quarter, eighth; hair falls in fewer steps. New sheets: 28 MB compressed.
Village square, 15 people within 40 m: 15 ms GPU by day, 17 ms at dusk, the whole scene; no before to compare.

**Pictures** in `.cache/look/shots/`: `c_folk_*.jpg`.

**Weak points.** Skirts and tunics are skinned: in a long stride the front of a gown shows through the back as a dark patch,
and seated the lap bunches stiffly. `Stand` has the legs too wide. Eight faces for 49 figures, so some repeat. Plate is
still mottled close up. The hollow have sound boots and hands, little decay. Triangles, see above.
**Unverified:** live play, and the burn-away at death on the new figures by eye.

# Part 3: the skeletons and The Unlaid

**What.** `skeleton.glb` (24 enemies) and The Unlaid are replaced by one human skeleton made in code on the folk rig:
`folk_bones.glb` and `folk_unlaid.glb`. Skull, jaw and teeth, vertebrae, ribs to a breastbone, pelvis, shoulder blades,
long bones with knuckled ends, hands and feet. Each bone is stiff on one joint (vertebrae may share two); dried sinew,
linen and leather run over the joints. Right hand closes on the grip. The bone sheet is drawn in code.
- The common one has four dresses, taken in turn: rag kilt; torn mail and kettle hat; torn rags; kilt and kettle hat.
- The Unlaid: torn shroud, cloak, linen, crown, great axe. Ids, stats, reach and timings are untouched.
- Clips now come from the folk set, fitted to the same windows; how long a state lasts is set by the data, not the clip. Both
  now reel when staggered (no clip before). The Unlaid's `roar` clip is gone: it plays the stagger, as the Keel does.
- `boss_keel` drops the face its helm hides. The guard was left: its excess is sword and shield.

**Files.** New: `tools/humans/bones.py`. Edited: `build_folk.py` (`--sheets`), `humans/{folk.json,paint.py}`,
`retarget_ual.py`, `build_anim.gd`, `folk_look.gd`, `human_look.gd`, `human_cloth.gdshader`, `data/enemies.json`,
`tests/test_c_folk.gd`, README, manifest, credits. No data uses `skeleton.glb` now; the file and its row remain.

**Numbers.** Common 11,600 to 11,900 triangles, about 13,600 with the axe; The Unlaid 19,300, 22,400 with its axe; Keel
about 16,300, 18,800 with its hammer. 9 to 13 draws. New files 6.4 MB, one new 1024 sheet. Widest gap between
neighbouring bones over the clips used: limbs 1.1 cm, shoulder 1.6, small of the back 2.8 (start of the knockback; cords cross it).
LODs: half, a quarter, then less. Sound at 20 m; at 38 m ribs and shins thin to a haze (`c_bones_far.jpg`).

**Tests.** `test_c_folk.gd` 9 pass (3 new). Full suite: 840 passed, 0 failed, 0 script errors. No existing test changed, no pin moved.
**Pictures** in `.cache/look/shots/`: `c_bones_stage.jpg`, `c_bones_close.jpg`, `c_bones_level.jpg`, `c_bones_unlaid.jpg`.

**Weak points.** The kilt is a stiff bell round a thin spine. Ribs show facets within a metre, cords look like flat straps,
the skull is long in profile, and there are small gaps between finger bones and haft. The idle stoops and hides the face.
The overhead blow takes the haft close by, or through, the skull. The kettle hat is a little pink; the mail's white crest
shows. The Unlaid is dark in the crypt. Dresses go by order of appearance, so one that streams back in may have changed.
**Unverified:** live play, the burn-away at death by eye, and that a rebuild gives the same bytes.
