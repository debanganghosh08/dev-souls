# S1-M: the full map now spans the whole world; two old assertions in `test_w21_map.gd` are red and handed back

**Result: `PASS 589 / FAIL 2`, 0 script errors, run tag `s1m_full1`** (71 result lines; one full run used, wall 422 s).
Baseline was 584 / 0 on `5539cba`. The difference is +7 from a new file, `tests/test_s1_map.gd` (7 / 0), and
**2 tests in `tests/test_w21_map.gd` that went red and that I did not touch**, as instructed. Every other file is as it was.
No git was run.

**Nothing here was looked at.** No window was opened and no picture of the map exists. Every claim below is about pixel
values read headless from the relief image, or about arithmetic. Whether the sea *looks* like sea, whether the colours sit
well in the panel, and whether the Vale is still comfortable to read at the new scale are all for someone with eyes.

## 1. The two red tests (decision needed)

Both pin the world as it was before the sea. Neither is a fault in the new map; neither was edited.

| Test | Assertion | Why it is red |
|---|---|---|
| `test_the_relief_is_the_heightfield_and_not_a_drawing_of_its_own` | "far past the ridge the land is faded to the floor" and "the fade runs with distance", at (549, -549) and (0, -549) on the real `vale.json` | `map_relief.gd` used to fade everything past the ridge to 15% alpha. That fade started 560 m out and would have hidden the cliff, the sea and all three islands at any span, so it is now off when the area has a sea. Those two points are solid sea. |
| `test_every_name_in_places_json_lands_on_the_full_map` | every name is inside a **1,100 m** map and on a **1,100 m** relief (both hard-coded) | I added The Farrow, The Keel and The Spine to `places.json`. They are 900 to 1,018 m out. This red is the one I chose: it is caused only by the new entries. Revert `places.json` (copy in the scratchpad, section 7) and it is green again, but then my own `test_the_islands_and_the_causeway_are_named_where_they_stand` goes red and should be deleted with the revert. |

Suggested repairs, both already proven in `tests/test_s1_map.gd` so they can be lifted across:
- fade: assert it on an area with `sea_level` erased (`test_an_area_with_no_sea_is_drawn_as_it_always_was` does exactly the two old assertions that way), and assert solidity on the real area;
- names: use the panel's `full_span` instead of 1,100 (the last block of `test_the_islands_and_the_causeway_are_named_where_they_stand` does this for every name in the file).

## 2. Span: 2,048 m

`scripts/ui/map_panel.gd`: `full_span` 1100 -> **2048**, the area file's `size`.
- The Farrow's skirt reaches 977 m from the middle on both axes (centre -720, reach 257.5), so anything under about 1,960 clips it. The real choice was 1,960 to 2,048.
- 2,048 makes the map's edge the world's edge: nothing that exists is off it and nothing is drawn that does not exist (`height_at` clamps past +-1,024).
- Cost of the choice: the Vale gets 0.47 px per metre on a 1080p screen where it had 0.87. Measured with the real label layout on an 1,840 x 960 map: before, 40 of 42 names were written; now **40 of 46** (all four new ones are written; **The Cutting, The Still Watch, Ashfarm and Maren's Croft are newly left off**, their dots still drawn). The Edge Shrine and The Girdle were already left off. There is no zoom or pan and I did not invent one.

## 3. Pixel count and build cost

The corner map draws the **same** relief texture (the test pins it as one object), so widening the span at 256 px would have
taken the corner map from 4.3 to 8 m per pixel. `DEFAULT_PX` is therefore **480**: 2048 / 480 = 4.27 m per pixel against 4.30 before.

Doing that naively was a hitch, so the relief no longer samples open water. `Heightfield.coast_reach()` promises that past
676 m the ground is sea floor except where an island or sea crest stands; pixels out there that are outside the boxes of every
island, sea crest and plateau (grown two pixels) are written as open sea without a `height_at` call. That is 54% of the image.
The river check also reuses the height already sampled instead of calling `in_river`, which sampled it again.

Measured (scratch `m_ab.gd`, tag `m_ab`: old code and new code alternated five times in one process, through the capped runner):

| | total build (`build_all`, = worst stall if M is pressed at once) | slowest single row | frames at the 3 ms budget |
|---|---|---|---|
| **Before**: 256 px / 1,100 m, old code | 534 to 586 ms | 3.8 to 5.2 ms | 138 to 151 (about 2.4 s) |
| Old code simply raised to 512 px / 2,048 m | 2,166 ms | 6.9 ms | about 580 (9.7 s) |
| **After**: 480 px / 2,048 m, shipped | **872 to 932 ms** | 3.1 to 4.7 ms | 215 to 225 (about 3.6 s) |

So: per-frame cost while building is unchanged (a row costs what it did; `RELIEF_BUDGET_USEC` is untouched), the background build
takes about 1.2 s longer, and the one-off stall in `MapPanel.open()` if the map is opened before the build finishes is up to
about 0.9 s where it was up to about 0.55 s. That last number is a real regression of about 0.35 s in a window about 3.6 s long
after the level loads. 384 px would bring it back to parity (about 510 to 620 ms) at 5.3 m per pixel, a corner map a quarter coarser.
I chose sharpness; it is one constant if the lead prefers the other.

## 4. The sea

`scripts/ui/map_relief.gd`:
- A pixel is sea when its ground is below `sea_level` (-12, read from `Heightfield.sea_level()`, not `water_level()`) **and** it lies past the ridge's inner radius, so no low ground in the Vale can turn salt. The pond is tested first and keeps its colour.
- Sea has its own pair: `SEA` (0.05, 0.09, 0.24) for open water, `SEA_SHOAL` (0.13, 0.19, 0.37) for water under 6 m deep (`SEA_RAMP_M`). Fresh water (`WATER`, `DEEP`, `MapView.WATER`) is a green steel-blue with blue about 1.25 x green; the sea is indigo with blue 1.9 to 2.7 x green and darker. The drowned causeway shelf (1 to 9 m under) should show as a paler line.
- Land pixels touching sea are tinted half-way to `COAST` (the shore colour `MapView` rims the pond with): a one-pixel coast line round the Vale's cliff foot and each island, about 1,600 pixels at the shipped size.
- The fade past the ridge is off when the area has a sea (section 1) and unchanged when it has none.

Verified, whole raster, not spot checks (scratch `m_verify.gd`, tag `m_ver3`, at the shipped 480 px / 2,048 m; all 230,400 pixels re-sampled with `height_at`):
- 148,840 pixels have ground below -12 past the ridge; **all 148,840 are exactly the sea colour for their depth**; 0 wrong.
- 81,560 do not; none matches any colour on the sea's ramp (the same exact match the suite uses; an earlier run of this probe, `m_ver2`, used a loose "bluer than red" test there and counted 18, which were river pixels just past the ridge's inner radius). 0 pixels are less than solid.
- 0 pixels inside the ridge's inner radius are below -12, so the distance gate currently excludes nothing real.
- The 124,355 skipped open-sea pixels: shallowest true ground among them is **-20.83 m**, deeper than the ramp's end at -18, so skipping them changes no colour.
- Island centres are land: Farrow +11.6 m, Keel +43.1, Spine +15.1.
The same checks run in the suite at 128 px (`test_s1_map.gd`), plus: a new island and a new plateau dropped into open water both come up as land; erase `sea_level` and there is no sea and the old fade is back. **A gap in the skip, not tested:** a crest that stays in the Vale's own list (`Heightfield.crests()`, one whose box comes within 526 m of the middle) but is long enough to reach past 676 m is in none of the boxes and its far end would be drawn as open sea. No such crest exists today, and the whole-raster test on the real area would go red the day one did. Two mutations were run against the test file and caught: sea branch disabled (2,152 wrong pixels), island boxes dropped from the skip list (5 assertions red, the Keel painted as sea).

## 5. The corner map

Checked, and not touched: `MapDraw.MINI_SPAN` is 320, `map_draw.gd`, `map_view.gd`, `map_labels.gd` and `map_shapes.gd` are unmodified, and the mini view is built and drawn by the same code path. What does differ, because it shares the relief:
- its texture is 4.27 m per pixel where it was 4.30 (no coarser; asserted);
- it now shows cliff, sea and islands when the player stands near them, where it showed land faded to 15%;
- until the relief is ready it draws the old flat ridge-and-floor placeholder, as before, for about 3.6 s instead of about 2.4 s.

## 6. `places.json`

The labelling system took these without any code change:
- regions **The Farrow** (NW), **The Keel** (S), **The Spine** (E), centred on each island. Names are the ones `docs/PLAN_W22.md` and `vale.json` already use. As regions they are written on the map and they also fix the footer, which would otherwise say "The Fallow Marches" while standing on the Farrow.
- place **The Broken Causeway**, kind `crossing`, no site, at (-513, -513) on the middle stack.

Not added: **the coast** and **the sea** itself. Nothing in the docs or data names either, the coast is a 3.4 km ring with no built site on it to anchor a label, and I did not want to invent lore. The `note` strings on the four new rows are mine, written from the comments in `vale.json`; treat them as placeholders. The Keel region's radius (190 m) is a guess meant to take in its shoulder.

## 7. Files

- `scripts/ui/map_panel.gd`: `full_span` and its comment.
- `scripts/ui/map_relief.gd`: `DEFAULT_PX`, sea classification and colours, coast line, open-sea skip, fade gated on no sea (279 lines).
- `data/places.json`: three regions, one place.
- `tests/test_s1_map.gd`: new, 234 lines, 7 tests.
- Not changed: `tests/test_w21_map.gd` (red, section 1), `heightfield.gd`, every other map script.
Pre-edit copies of the three changed files are in the scratchpad `s0` folder as `map_relief.gd.bak`, `map_panel.gd.bak`, `places.json.bak`.

## 8. UNVERIFIED

- **Everything visual.** The map has not been seen at any point. Sea colours, the coast line, the hard square edge where the sea meets the empty panel at the world's edge (it used to fade out softly), and how crowded the Vale's names are at half the old scale.
- The build was timed in a headless script at BelowNormal priority on 6 cores, not in the running game. The stall on opening the map early is an inference from `build_all` time; it was not felt.
- Whether the footer and region names read well on the islands; `Places.region_at` was asserted, the panel was not driven.
- The full run took 422 s against the roughly 4 minutes quoted. It is not this change: only the map tests touch `MapPanel` or `MapRelief`, and those five files together (the four old ones and the new one) run in about 2 s (`m_one2`). The machine was in use and the runner is capped; I have no timed baseline of my own to compare.

---

# S1-M2: the lead's rulings applied. `PASS 592 / FAIL 0`, tag `s1m_full2`

**Result: `PASS 592 / FAIL 0`, 0 script errors, 71 result lines, wall 333 s.** 584 baseline + 2 in `test_w21_map.gd` (8 -> 10) + 6 in
`test_s1_map.gd`. Sections 1 and 6 above describe the tree before this; the two reds there are gone. No git was run.

**The relief has now been looked at, by me, once:** `C:\Projects\porty\dev-souls\docs\reports\S1-M-map.png` (960 x 960, the shipped
480 px relief at 2x, no smoothing). It is the relief only. The full map as the player sees it, with roads, names and dots over
it, has still not been seen by anyone.

## A. The two tests, repaired in place (`tests/test_w21_map.gd`)
- `test_the_relief_is_the_heightfield_and_not_a_drawing_of_its_own` keeps its name and everything but the fade clause.
- New `test_the_fade_past_the_ridge_is_off_with_a_sea_and_on_without_one`: on the real area the two old points and all three island centres are solid; with `sea_level` erased the old two fade assertions hold word for word. Mutation run (`m_mutC`): fade switched back on with a sea -> this test, the names test and the sea test all go red.
- `test_every_name_in_places_json_lands_on_the_full_map` now takes the span from `MapPanel.new().full_span` (helper `_full_span()`) and builds its relief at that span; no number of its own. A negative control was added (a name 50 m off the world fails both checks).
- `test_the_islands_and_the_causeway_are_named_where_they_stand` moved here from `test_s1_map.gd`, beside it. `places.json` keeps the island entries.
- `test_s1_map.gd` is left with what is only its own: the span, the sea raster, the colours, the open-water skip, the corner map, and "no sea in the data, no sea on the map" (6 tests, 208 lines).

## B. 480 px kept. No change.

## C. The four dropped Vale names: the attempt did not work; nothing was changed
The two suggested levers cannot help, and that is worth knowing: **region names never block anything** (they are laid out as a
non-solid background layer), so shrinking them or ranking Vale places above the island regions changes no placement. The four
names lose to *other Vale places* at half the old scale. I then tried the levers that can matter, in a probe against the real
layout on an 1,840 x 960 map (scratch `m_lab.gd`, tag `m_lab`), without changing any shipped code:

| Variant (minor names only) | Written of 46 | Left off |
|---|---|---|
| as shipped | 40 | The Cutting, The Still Watch, The Edge Shrine, The Girdle, Ashfarm, Maren's Croft |
| type 1 px smaller | 41 | Ashfarm comes back |
| type 2 px smaller | 41 | same |
| type 1 px smaller, gap 2 px tighter, padding 1 px tighter | 42 | The Cutting and Ashfarm and Maren's Croft come back; **The Fisher's Shack is lost** |

Best case is 42 of 46 with tighter, smaller text and one name traded for another, so I stopped as instructed. For scale: on a
2,560 x 1,440 screen the shipped layout writes 44 of 46 (only the two that were always off); on a 1,366 x 768 one, 31. The honest
fix is a zoom or a pan, which is a feature, not a tweak. One thing I did not try because a pinned assertion forbids it ("six names
on one point: four sides, so four written and two left off"): diagonal label slots. That is the lever most likely to work.

## D. The crest gap: warned and asserted, not fixed
- Comment in `MapRelief._read_sea`, where the boxes are gathered, saying which crests are not in the list and what the cure is.
- Assertion in `test_open_water_is_skipped_only_where_the_heightfield_promises_sea_floor`: no crest in the Vale's own list (`crests()` less `sea_crests()`) has a box corner past `coast_reach()`. It names the crest and the fix when it fails. (My first version of it wrongly treated `crests()` as the Vale's list only and failed on all the sea crests; corrected before the full run.)
- The square edge is unchanged.

## E. `tools/map_png.gd`
New, 54 lines, documented in the manner of `tools/shot.gd`. Builds the relief exactly as `MapPanel` does (span read off a
`MapPanel`, `MapRelief.DEFAULT_PX`) and saves its `Image`. `-- --out <file.png> [--scale N] [--area vale]`.
`run.ps1` cannot pass a bare `--` from `powershell -File`; call it from PowerShell with
`& run.ps1 -Tag t -Extra @('--script','tools/map_png.gd','--','--out','<path>','--scale','2')`.
The PNG above was made before the last two comment-only edits to `map_relief.gd`; no code that draws changed after it.

What I saw in it, for the lead to check against his own eyes:
- The Vale's ridge ring, the pond and the river, with the sea all round it and the three islands where the data puts them: the Farrow top left with its rock ring and the lagoon inside it drawn as sea, the Keel bottom left as a stack with a long shoulder running north-west, the Spine at the right as a small disc with three stacks.
- The three causeway stacks show as three dots on the line from the Vale to the Farrow. **The drowned shelf between them does not show**; I had said in section 4 it "should show as a paler line". It is mostly deeper than the 6 m ramp.
- The sea is a strong navy, clearly not the teal of the river and pond, and clearly not the panel's near-black. It is **more saturated than anything else on the map**, which is otherwise muted greys and browns. It reads as sea; whether it is too loud is a taste call (`SEA` and `SEA_SHOAL` in `map_relief.gd`).
- The coast line is a thin pale rim on every shore and is visible at this size.
- The river in the relief is drawn wide and blocky; in the game `MapView` draws its own smooth ribbon over it.

## F. Files, final
Changed: `scripts/ui/map_panel.gd`, `scripts/ui/map_relief.gd` (285 lines), `data/places.json`, `tests/test_w21_map.gd` (283 lines).
New and untracked: `tests/test_s1_map.gd`, `tools/map_png.gd`, `docs/reports/S1-M.md`, `docs/reports/S1-M-map.png`.
No `.uid` files were written beside the two new scripts (checked).

## G. Still UNVERIFIED
- The full map with its overlays, the corner map, and the footer text: never drawn.
- The stall on opening the map early: inferred from `build_all` time, never felt.
- Label counts are from the layout arithmetic with the headless default font; a different font in the running game would move them.

## A note on the PNG

`S1-M-map.png` beside this report is **not tracked**: `.gitignore` line 17 is a blanket `*.png`, and
this is a generated artefact rather than something the game loads. The tool that made it *is*
tracked, so regenerate it instead of hunting for the file:

```
& run.ps1 -Tag map -Extra @('--script','tools/map_png.gd','--','--out','<path>','--scale','2')
```

The same blanket rule silently dropped five screenshots from a README commit on 16 November; the fix
then was an explicit exemption for `docs/screens/`. No exemption is added here, because a file a
committed tool can rebuild in seconds does not belong in the repository.
