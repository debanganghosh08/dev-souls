# C-ARMS: held gear as real, textured things

**What.** 29 weapons, shields and lights are built in Python from real cross-sections and baked to colour, normal and surface sheets: wear on
the edges, rust in the hollows, 9 CC0 scans of ambientCG underneath. Player, enemies, villagers, arrows, pickups and the bag's preview draw
them. Ids, stats, reach, timings, bones and grip points are unchanged. Six Poly Haven scans that were good already stay as they are.

**Also changed.** Shields are strapped to the forearm, and the player's guard has its own elbow, so the board faces ahead. Enemies' shields are
seated by measuring `Shield_Idle`, where the board lay on its side. The player's and hunter's axes struck with their backs (the hand's -X side
leads by 0.8 to 0.9); one-edged arms are turned half round the haft, for enemies by `turn` in the gear table, the archer's bow too. For the
skeletons' clip no side leads clearly; in stills the boss's axe comes down bit first. The pickup glint no longer cuts a blade in two.

**Rebuild** (README): `fetch_arms.py`, `build_arms.py`, Godot `--import`, `build_arms.py --pack`, `--import`. Without it plain shapes stand in.

**Files.** New: `tools/{fetch,build}_arms.py`, `tools/arms/*`, `tools/look/arms.{gd,ps1}` (turntable; `who:hunter` for a person),
`scripts/systems/arms_look.gd`, `arms_prop.gd`, `arms.gdshader`, `scenes/props/arms/*` (11), `tests/test_c_arms.gd`. Edited: `item_models.gd`,
`player_weapons.gd`, `offhand_{torch,arm,shield}.gd`, `enemy_projectile.gd`, `pickup_field.gd`, `item_preview.gd`, `data/enemies.json` (gear
table only), `tools/look/figure.gd`, `tools/fetch-assets.mjs`, `tools/assets.json`, `tools/assets-manifest.json`, `CREDITS.md`, `README.md`.

**Tests.** `test_c_arms.gd` 12 pass; no existing test edited, no pin moved. Final full suite: 798 passed, 0 failed, 2 script errors. Both come
from `test_w_weather.gd`, which did not load: somebody edited it during this work and line 365 calls `assert_almost_eq`, which does not
exist. The other 99 files ran. Before that edit, and before the last changes here (enemies' shield, bow, stand-in), it was 812 / 0 / 0.

**Numbers.** 796 to 4,622 triangles each, 3 to 5 simpler far levels (read back from the renderer on eight). Sheets 1024 or less, 38.6 MB
compressed (budget 40; this is what the test counts). The meshes are 1.9 MB more. One material and one draw per weapon.

**Pictures** in `.cache/look/shots/`: `arms_all.jpg` (all 29), `arms_p5.jpg` (player; axes before the turn), `arms_p7.jpg` (axes and blades as
they are now), `arms_w_a.jpg` (vale, sun and shade), `arms_w_b.jpg` (arrow, torch at night), `arms_c_*.jpg` (in the world), `arms_w_d.jpg`
(preview), `arms_g.jpg` (enemies; bow before the turn), `arms_g_shoot.jpg` (bow now), `arms_h.jpg` (block, run, boss), `arms_fade.jpg` (death).

**Weak points.** Castle guards block with `Sword_Block`, a parry that throws the shield arm back, so the board is not in front then; another
`guard` clip would mend it. Broad flat steel is plain and goes dark when it mirrors the ground. Wood grain is coarse close up. The bow does not
bend. The skeletons' axes float in fingerless hands, as before. `player_weapons.gd` (369 lines) and `offhand_torch.gd` (393) grew further past 300.

**Unverified.** Motion was judged from stills, never in live play. GPU cost was not measured by itself. No rebuild from an empty checkout. No
enemy carries `round_shield` yet. The greatsword stuck by its grave was not seen in place (the camera sat inside a stone).
