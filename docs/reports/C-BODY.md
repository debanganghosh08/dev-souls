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

**Weak points.** Against the light the player goes near black, face too (`c_body_level/b_spawn_close.jpg`; the figure
behind is as dark, so partly the scene's light). The face is young and clean. The hood peaks in the run. The leather
coat is a cape, open in front; both helms share one shape; the quilted jack shows no quilting. The starting sword is
still a flat low-poly prop. A slung round shield hangs a little off the arm. The cloak is skinned, not simulated.

**Unverified.** Motion was judged from still frames, never in live play. Climbing and swimming have no clips of their
own, as before. The player has no LODs. Its own GPU cost was not measured apart from the scene's.
