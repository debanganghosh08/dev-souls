# G-KIT: weathered masonry and timber for the structure kit

Final sheets: `docs/reports/G-KIT-a.jpg` (castle 4 m, castle 60 m, Farrow, tower, house, chapel interior) and `docs/reports/G-KIT-b.jpg` (castle, north side, ruined wall, Keel, village, crag). Old kit, views of sheet b: `docs/reports/G-KIT-before.jpg`.

## Why shaded stone was black
The kit wound its triangles counter-clockwise; Godot's front is clockwise. Every box was drawn inside out, so faces in shade were really the far side of the box, and normal maps had no tangents. Fixed in `mesh_builder.gd`. The shader also gives shaded stone a share of the sun (`bounce`, 0.13). On screen, shaded castle stone now has 0.40 of the brightness of sunlit stone (target 0.35-0.45; about 0.2 before the bounce). The bounce ignores shadows, so buried rooms (catacomb, castle crypt, hearth chamber) are marked `deep` and get none: they stay dark and torch-lit. Roofed rooms above ground do get it.

## What changed (all in scripts/systems/structures/)
- `masonry.gdshader`: one shader for all stone. Object-space mapping that runs on across modules, macro colour, damp band and soil at the ground, moss on upward faces, streaks under tops, edge wear. Timber stays on StandardMaterial.
- `kit_skin*.gd`, `kit_units.gd`, `kit_courses.gd`, `kit_rubble.gd`: bevelled stones, quoins, plinth, string course, coping, battered towers, merlons, corbels, arrow slits, voussoirs, broken crests with rubble hearts, fallen stones, slates with uneven eaves and sagging ridges, planks, braced timber frames, rounded rock.
- `kit_context.gd`: tells a piece what stands beside, over and under it, so joints close and corners bond.
- `kit_dress.gd`: `piece["mesh"]` stays the old box massing (collision's twin, what tests measure); the skin is `piece["drawn"]`. Collision, footprints, openings, walkable tops and public functions are unchanged.
- `structure_builder.gd`: only the hook that works out the context (kept per shared layout, so a rebuilt site looks the same) and calls Dress. `materials.gd`: the surface table.
- `data/structures/materials.json`: metres-per-tile values retuned. It is outside structures/, so please check it.
- New CC0 textures used: medieval_wall_02, old_planks_02. Tried and left out: castle_brick_07 (red), rabdentse (too dark), mossy_stone_wall (moss everywhere).
- `tests/test_g_kit.gd`: 10 tests (determinism, rebuilt sites, massing, clear doorways and arches, protrusion, rubble, winding, context, buried rooms).
- Measured over every layout: beside doors and stairs the skin stands at most 0.10 m out (0.114 m for the small stones at the foot of stairs); fallen stones elsewhere 0.30 m. Broken crests rise up to 0.28 m over the old box.

## Cost (old kit against new on the same world snapshot, back to back)
| | old | new |
|---|---|---|
| Streamed sites (> 200 m away), build ms, 95 layouts | 249 | 236 (x0.95; worst x1.50 lighthouse, then x1.29) |
| Built with full skin at once, all layouts | 249 | 616 (**x2.47, over the 1.5x limit**) |
| castle_morrow, full skin at once | 19.6 | 62.1 (**x3.2**) |
| Triangles near, all layouts | 125k | 2.02M (x16) |
| Triangles far LOD (~110 m on), all layouts | 125k | 229k (x1.8) |
| castle_morrow near / far | 10.0k | 254k / 17.5k |

A streamed site wears its boxes first and is dressed at 2 ms a frame before it comes into view. The castle, the initial load and any site closer than 200 m pay the full price at once: the settlements step of the load went from 0.90 s to 1.22 s. Fix if it matters: let the castle use the same queue.

| View (15:00) | GPU ms old -> new | draws | primitives |
|---|---|---|---|
| castle 4 m | 19.6 -> 19.2 | 1178 -> 1176 | 0.87M -> 1.23M |
| castle 60 m north | 24.0 -> 23.7 | 2374 -> 2394 | 1.48M -> 1.80M |
| ruined wall | 23.3 -> 23.4 | 3483 -> 3487 | 2.74M -> 3.31M |
| Keel | 14.6 -> 14.9 | 475 -> 482 | 0.61M -> 0.72M |
| village | 21.6 -> 20.1 | 2764 -> 2882 | 1.05M -> 1.70M |
| crag | 25.2 -> 24.9 | 528 -> 525 | 0.58M -> 0.57M |

GPU pair was measured with `bounce` 0.06; the final 0.13 (one more dot product) rendered in the same range.

## Tests
Structure, site and castle tests on the live tree: 195 passed, 1 failed; the last run, after one small edit, 194 passed, 2 failed (the second is the crash below). The constant failure is `test_w21_bridges` `test_the_river_is_one_sheet...`: it expects river + sea and now also finds `sallow_mire` (water data, not the kit).
**Two things to know about `test_w22_stream` (headless):**
- It sometimes crashes (signal 11), after RID errors from `level_dressing.gd` `_mesh_for`. Not the kit: with the old kit on the same snapshot it crashed in 1 of 4 runs. With the new kit it crashed in 2 live runs, once in the test's child run of the Vale (that log was lost; same exit code). Likely, not proven: `load_threaded_get` against the headless dummy renderer. Someone should own this.
- With the new kit, "streaming printed no script errors" failed once. The test hides the text, so the cause is **unknown**. It did not come back in 3 more runs, 6 direct probes, 3 probes slowed to one core, or 3 later live runs.
Pins to change: none.

## Known flaws
- `village/townhouse`: gables sit on the eave sides and the stair block floats. That is layout data, not touched.
- Ember and pyre glow is still a flat glowing box. Tiny light specks under the chapel roof. The catacomb's deep hall has pale fog at its ceiling, with the old kit too.
- The wall texture repeats every 3 m or so; pale stones are damped but can be found if looked for.

## Slots better textures should fill
Dressed cut stone (now mossy_rock, desaturated), the castle wall (squared blocks, grey), rock and crag, thatch and hay, soil, iron, ember.
