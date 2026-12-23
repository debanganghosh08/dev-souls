# G-SCATTER: rocks, cliffs, plants and dead wood

## What was added
- `data/dressing/vale.json` holds 78 sets (16 old hand-placed, 62 new rule sets), about 18,000 instances (was 510).
  At most 3,985 are resident while walking (cell streaming). On screen: 0.24M to 3.2M triangles per view.
- Cliffs and crags (7 scans) on ridge flanks, the Keel, the Farrow rim, the Spine stacks, sea cliffs and every
  island; boulders with scree and small stones round them; shore rock and shingle; ferns, nettles, weeds, celandine,
  dead bushes and scrub in clusters by water, walls and groves; logs, stumps, roots, branches, bark, snags; 20 hero trees.
- Island sets use zone `{"island": "*"}` (cinder, sallow, hoar need no edit); berths are fenced from `data/boat.json`.
- Plant cards cut out properly (`_alpha` PNG, scissor + alpha-to-coverage, two-sided, backlight), which also fixes
  the old fern_02, shrub_02, shrub_03 sets. Rock has one shared shader (grey-down, tint, top moss).
- Collision on 31 sets: convex hull of the coarsest LOD on cliffs, boxes on boulders, big logs, stumps and
  snags, cylinders on hero trunks. Nothing stands on roads, sites, `keep_out`, corridors, berths or the spawn (tested).
## New files (`level_dressing.gd` grew from 566 to 867 lines; its public API is unchanged)
`scripts/systems/dressing_{rules,materials}.gd`, `dressing_{foliage,rock}.gdshader`, `tools/blender/make_lods.py`,
`tools/{lod-manifest.json,dressing_texture_imports.py,dressing_report.gd}`, `tests/test_g_scatter.gd` (9 tests).
## Data format (one rule set; every key is documented at the top of `level_dressing.gd` and `dressing_rules.gd`)
`model`, `mesh`, `lods` (range ends in metres; 4 m overlap, no fade on rock), `far` (permanent coarsest level),
`zones` (rect, ring, circle, `island`, `sites`, `circles`), `spacing`, `chance`, `cluster`, `min_gap`, `around`,
`rules` (`slope`, `height`, `above_water`, `noise`, `near_site`), `scale`, `face: "slope"`, `push`, `sink`, `bury`, `collide`.
## LODs
39 assets, 3 levels each (cliff 12k/3k/600, boulder 4k/1k/200, stone 600/120, plant 1.5k/400, log 3k/800/200,
tree 30k/9k/2.5k), 18 MB in `assets/models/lod/`, original textures by reference. To regenerate (6 min):
`blender -b --factory-startup --python tools/blender/make_lods.py -- --manifest tools/lod-manifest.json`, then Godot
`--import`, `python tools/dressing_texture_imports.py`, Godot `--import` again. The script sets VRAM compression,
mipmaps and a 2k (cliff) / 1k (rest) limit on 149 textures (headless import leaves them lossless, no mipmaps); it
cut dressing mesh load by about 1.2 s. Texture files total 176 MB; VRAM not measured.
## Cost (1280x720 look harness, RTX 3070 Ti, one run each; the 18 ms budget at 1920x1051 was not measured)
| view | GPU ms before | after | draws before | after |
|---|---|---|---|---|
| a_spawn | 19.1 | 19.5 (18.8 with dressing hidden) | 3818 | 4460 |
| b_forest | 16.7 | 16.3 | 3039 | 3799 |
| c_ridge | 15.4 | 14.5 | 209 | 494 |
| d_castle | 13.0 | 13.1 | 1460 | 2139 |
| e_keel | 12.5 | 12.5 | 367 | 499 |
| f_farrow | 12.8 | 12.7 | 495 | 1054 |
| g_night | 15.9 | 15.4 | 1254 | 1757 |
- a_spawn was over 18 ms before too. In the fir grove at (212, 40): 24.8 ms, 24.6 ms with dressing hidden.
- Level load 4359 ms before, 5525 to 5551 ms after on quiet runs (dressing 1410 -> about 3000); up to 10.4 s under load.
- Draw calls are over 1.5x at c_ridge (2.4x) and f_farrow (2.1x), from low bases: the far cliff layer is one
  multimesh per 72 m block (1,050 in all). Other views are 1.17x to 1.47x.
## Lead's two additions
- Threaded model loads are now skipped when `DisplayServer.get_name() == "headless"` (plain `load()` instead);
  windowed is unchanged. `test_w22_stream.gd` then ran 4 times: 0 crashes, 14/14 each. `test_ground_cover` (whose
  child run died once with 0xC0000005 before this change) ran 4 more times: 0 crashes.
- The Farrow shrub is `searsia_lucida`. Its LOD maker had dropped 96% of the leaf cards and enlarged the rest 1.8x,
  and the set scaled it up to 1.7x. Rebuilt at 12k/3k/700 triangles, close-up enlargement capped at 1.1x (manifest
  key `grow`), set scale 0.9 to 1.3. Median leaf card is now 2 to 4 cm; not re-shot at the Farrow.
## Pins to change: none for dressing; no existing test was edited
All 93 test files: 722 pass, 12 fail, none about dressing (`test_g_trees`, `grass_zones`, `s0_sea`, `s1_map`,
`terrain_holes`, `treegen`, `w21_bridges`, `w21_map`, `w22_islands`; `overlays` was a child crash, passes since the headless change).
## Unused downloads that can be dropped: `rocks/boulder_01` (will not decimate below 27k triangles);
`foliage/periwinkle_plant`, `grass_bermuda_01`, `grass_medium_01/02`, `moss_01`; LOD folders `shrub_01`, `shrub_04`, `shrub_sorrel_01`.
## Known flaws
- The bright rosette plants at the spawn are not dressing: they are still there with the dressing node hidden.
- Small loose fragments float beside the middle Spine stack (ragged scan edges); seen in the last look, not fixed.
- Sea cliffs and shore shelves have no collider and were never caught in a shot. Hulls are loose round concave crags.
- A cliff can still show a thin edge on a sharply curving slope; the far cliff layer has no shadows; two hero fir
  spots were moved after the last placement check and not looked at close up.
