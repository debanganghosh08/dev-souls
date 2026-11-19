# S1-W — a way out of the Vale

20 November 2026. Builder S1-W, alone.

## State of the tree: read this first

- `data/areas/vale.json` is **byte-identical to what I was given** (`cmp` against my backup). The suite on
  it is the 592 / 0 I started from; I did not re-run it. The only differences in the tree are two new
  files under `docs/reports`: this report and the candidate JSON, which is a deviation from "vale.json
  only". No test reads anything under `docs/` (grepped).
- The river mouth exists as a **candidate file**, not in the tree:
  `docs/reports/S1-W.candidate.vale.json` (copy also at
  `C:\Users\primu\AppData\Local\Temp\claude\1edf6643b40fc33d\bc6b9788-60ec-49ef-9ad7-b86cdf233156\scratchpad\s0\vale.area.s1w.CANDIDATE.json`).
  To apply it, copy it over `data/areas/vale.json`.
- With the candidate applied the full suite is **591 pass / 1 fail**, 0 `SCRIPT ERROR`, per-file sums add
  up (71 files). The one failure is a crest-count pin in `tests/test_w22_islands.gd`. Making it pass means
  editing that test, which the brief forbade and the permission system refused when I tried. **That
  decision is yours**; the exact lines are in "The one red assertion" below.
- No test was edited or added. No git. The skiff, the sea row and the seabed block are untouched.

## Which mechanism carves the ridge

Measured, not read. One test cut and one test negative crest on the same line across the ridge
(south-west diagonal, r 389 to 665), sampled on the real heightfield:

| r | untouched | test cut (level −6, depth 2) | test crest (height −100) |
|---|---|---|---|
| 400 | −7.81 | −8.00 | −96.61 |
| 440 | 24.12 | −8.00 | −75.88 |
| 480 | 62.39 | −8.00 | −37.61 |
| 520 | 93.70 | −8.00 | −6.30 |
| 550 | 94.45 | −8.00 | −5.55 |
| 600 | 28.02 | −8.00 | −71.98 |
| 640 | −7.10 | −8.00 | −107.10 |

- **A `cuts` row carves, and is the right tool for a channel.** It is absolute and runs last in
  `Heightfield.height_at`: the floor is `level − depth` whatever the ridge was doing. The brief's worry
  (cuts composed before the ridge) is not the case.
- **A negative crest also lowers, but subtracts.** The floor keeps the shape of the ridge it was taken
  from, with pits where the ridge was low. It cannot make a level floor on its own. It is the only
  primitive that can lower the ridge *broadly*, which matters below.
- **Both survive `_legacy_data()`.** The real `tests/test_w22_islands.gd` byte-identical test passes with
  cuts through the ridge and with the four crests (10 of that file's 11 tests pass on the candidate; the
  11th is the count pin, a different test).

## What changed on the way, and why

1. **The dry gorge (first brief) cannot be built as a `cuts` row.** A cut is a river to every consumer:
   `surface_at` answers its level, and `test_w21_bridges.gd`'s bank census reads that as water. With the
   dry gorge in place the census failed 35 times ("5.13 m over the boots, Water says −23.62"). A dry cut
   has to stay 45 m clear of the river, and the river runs along the ridge foot on that diagonal.
   Two facts the brief did not have: the "Vale floor at −7.2" at r 400 is the **riverbed**, and
   `crossing_west` already ends on the ridge skirt at r 431, +14.7, on that same diagonal.
2. **The river mouth (your second message) cannot be a slot through the full ridge either.**
   `test_w10_village.gd` asks that the river's banks rise less than 0.85 m per m at every point of the
   `river` row. Through the 95 m ridge they rise **3.91**. So the ridge itself has to be low where the
   river leaves, which is also what the owner asked for in his own words.
3. **Lowering the ridge needs crests.** Four negative crests do it, and that is what trips the count
   pin. The two alternatives were rejected **from reading the code and tests, not by running them**: a
   plateau should fail its own skirt rule on the ridge (1.26 m per 1.5 m in `test_heightfield.gd`), and
   a wide cut would move `reach_of_cuts()` and be painted as river on the map.

## The candidate

The river is continued from its old end at (−350, −168): 35 m on along its own heading, a 40 m leg to
turn, then out on bearing 199° to the sea at r 630. About 260 m of new river (35 + 40 + 87 + 77 + 21). Four crests lower the ridge
around it; a second cut makes a wading shelf along both banks.

`cuts[0]` "river" and `waters[0]` "river" each gain the same five points after `[-350.0, -168.0, -7.5]`:

```
[-380.4, -150.6, -7.6], [-420.2, -147.1, -7.8], [-502.1, -175.8, -8.8],
[-574.8, -201.2, -10.9], [-594.6, -208.2, -12.0]
```

New `cuts` row, appended after `river_wide`:

```
{"name": "river_shallows", "half_width": 20.0, "bank": 17.0, "depth": 1.2,
 "points": [[-350.0, -168.0, -7.5], [-380.4, -150.6, -7.6], [-420.2, -147.1, -7.8],
            [-502.1, -175.8, -8.8], [-574.8, -201.2, -10.9], [-594.6, -208.2, -12.0]]}
```

New `crests` rows, appended after `causeway_stack_3`:

```
{"name": "river_gap_1", "height": -88.0, "half_width": 0.5, "blend": 96.0,  "points": [[-502.4, -133.6], [-526.7, -140.1]]}
{"name": "river_gap_2", "height": -84.0, "half_width": 0.5, "blend": 100.0, "points": [[-490.7, -171.8], [-507.8, -177.8]]}
{"name": "river_gap_3", "height": -90.0, "half_width": 0.5, "blend": 100.0, "points": [[-476.0, -209.0], [-489.9, -215.1]]}
{"name": "river_gap_4", "height": -96.0, "half_width": 0.5, "blend": 60.0,  "points": [[-476.0, -209.0], [-531.1, -233.2]]}
```

Every row carries a `_comment` in the file giving its reasons; the river's two existing comments have a
sentence added. Nothing else in the file differs from the baseline. One slip in those comments, left in
so the file stays the bytes that were tested: the river's says "45 m on along its own heading", and the
first new point is 35 m out.

Why the numbers are what they are:

- **Crests start at r 519.9 with a blend near 110.** The ridge rises over 110 m (410 to 520). A spoke
  whose blend falls away inward over the same distance cancels the ridge's inner face instead of digging
  a pit under it. Each has a point inside r 520 so the legacy heightfield keeps it.
- **Levels.** The bed is level − 2.4. Inside r 526 the bed must stay above the pond floor (−11.609,
  `test_s0_sea.gd`), so the level holds above −9.2 there: −8.8 at r 532. It reaches −10.9 at r 609 and
  falls the last 1.1 m in 21 m, inside the mouth the bank census skips. Lowest ground inside r 526 on
  the candidate: −11.06 (the channel bed), 0.55 m above the pond floor.
- **Every crest box stays inside `coast_reach()` 676** (667.9, 670.3, 670.8, 661.8), which
  `test_s1_map.gd` requires. This is what limits how far the gap can be lowered on the seaward side.
- **Bank rule on the candidate** (limit 0.85 m per m): 0.17, 0.43, 0.75, 0.71, 0.38 at the five new
  points. The thinnest is 0.75 at r 532.

### The ground across the gap

Metres above datum; radius down, offset from the river's line across (negative is north). The river is
the −10 to −14 column.

| r | −160 | −120 | −80 | −40 | 0 | +40 | +80 | +120 | +160 |
|---|---|---|---|---|---|---|---|---|---|
| 440 | 56 | 34 | 14 | 0 | −10 | 0 | 25 | 48 | 61 |
| 480 | 93 | 79 | 35 | 3 | −11 | 11 | 45 | 88 | 93 |
| 520 | 101 | 93 | 42 | 9 | −11 | 2 | 38 | 85 | 96 |
| 560 | 73 | 77 | 43 | 17 | −12 | 1 | 42 | 68 | 67 |
| 600 | 1 | 17 | 5 | 13 | −13 | 2 | 24 | 9 | −3 |

Table from the run before the last two tweaks (river_gap_4 to r 580, last two river points moved 3 m);
the +40 column at r 580 to 610 is a few metres lower in the final candidate. A V-shaped gap about 80 m
wide at the floor, rising to the full ridge 120 to 160 m either side.

## Route table: Vale bank to the sea, on foot

Entry is at the river's old end, from the north-east (Vale) bank, on the line through (−351.7, −167.0),
s 104. **This bank is made by the candidate, and it is the steepest thing on the route.** The shelf
(20 m + 17 m bank) squeezes what was a 28 m river bank into 17 m: the same line is 26.5° at worst on the
baseline and **39.4° on the candidate**. Lines either side are steeper still on the candidate: 43° at
s 96, 45° at s 88. Offset is metres from the river's centre line; step is between samples 1 m apart on
the collision mesh; facet is the 2 m collision triangle under the sample.

| offset | x, z | candidate ground | water depth | step° | facet° | baseline ground | step° | facet° |
|---|---|---|---|---|---|---|---|---|
| 38 | −332.9, −134.0 | −0.31 | dry | 4.3 | 6.8 | −0.31 | 4.3 | 6.8 |
| 37 | −333.3, −134.9 | −0.39 | dry | 4.9 | 13.2 | −0.37 | 3.8 | 8.6 |
| 36 | −333.8, −135.8 | −0.58 | dry | 10.8 | 13.2 | −0.47 | 5.6 | 8.6 |
| 35 | −334.3, −136.6 | −0.97 | dry | 21.4 | 25.7 | −0.63 | 8.8 | 11.2 |
| 34 | −334.8, −137.5 | −1.49 | dry | 27.2 | 33.1 | −0.82 | 10.9 | 14.9 |
| 33 | −335.3, −138.4 | −2.16 | dry | 33.8 | 35.5 | −1.07 | 14.1 | 15.6 |
| 32 | −335.8, −139.2 | −2.93 | dry | 37.6 | 38.5 | −1.38 | 17.3 | 19.0 |
| 31 | −336.3, −140.1 | −3.71 | dry | 38.2 | 39.4 | −1.71 | 18.1 | 20.5 |
| 30 | −336.8, −141.0 | −4.53 | dry | 39.3 | 39.4 | −2.07 | 20.1 | 20.5 |
| 29 | −337.3, −141.8 | −5.32 | dry | 38.1 | 37.9 | −2.48 | 22.1 | 22.9 |
| 28 | −337.8, −142.7 | −6.05 | dry | 36.4 | 34.1 | −2.92 | 23.5 | 25.3 |
| 27 | −338.3, −143.6 | −6.73 | dry | 34.2 | 34.4 | −3.36 | 24.0 | 23.6 |
| 26 | −338.8, −144.4 | −7.29 | dry | 29.3 | 28.1 | −3.82 | 24.9 | 25.3 |
| 25 | −339.3, −145.3 | −7.77 | 0.26 | 25.4 | 21.8 | −4.31 | 25.7 | 26.5 |
| 24 | −339.8, −146.2 | −8.16 | 0.65 | 21.3 | 19.6 | −4.80 | 26.3 | 26.3 |
| 23 | −340.3, −147.0 | −8.40 | 0.89 | 13.4 | 13.6 | −5.29 | 26.2 | 25.7 |
| 22 | −340.8, −147.9 | −8.58 | 1.07 | 10.5 | 7.5 | −5.78 | 25.9 | 26.2 |
| 21 | −341.3, −148.8 | −8.68 | 1.17 | 5.4 | 1.2 | −6.26 | 25.7 | 25.9 |
| 20 | −341.8, −149.6 | −8.70 | 1.19 | 1.2 | 1.2 | −6.74 | 25.8 | 25.9 |
| 18 | −342.8, −151.4 | −8.71 | 1.20 | 0.0 | 0.2 | −7.63 | 23.4 | 23.0 |

From there the walk is the shelf, in 1.2 m of water (wade band is 0.5 to 1.4). Lines 18 m either side
of the river's centre. `s` is metres along the river from (−300, −256). "step" is the slope between
samples 2 m apart on the collision mesh; "facet" is the steepest 2 m collision triangle under the line.
Each row is the worst of the three samples it covers.

| s | centre x, z | r | water surface | mid depth | south: ground | depth | step° | facet° | north: ground | depth | step° | facet° |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 96 | −344.8, −171.0 | 385 | −7.43 | 2.40 | −8.70 | 1.27 | 0.7 | 2.3 | −8.70 | 1.27 | 1.5 | 2.3 |
| 102 | −350.0, −168.0 | 388 | −7.50 | 2.40 | −8.70 | 1.20 | 0.0 | 0.1 | −8.70 | 1.20 | 0.0 | 0.1 |
| 126 | −371.5, −155.7 | 403 | −7.57 | 2.40 | −8.79 | 1.22 | 0.6 | 4.6 | −8.77 | 1.20 | 0.2 | 0.2 |
| 138 | −382.5, −150.4 | 411 | −7.61 | 2.40 | −8.79 | 1.21 | 2.2 | 8.0 | −8.84 | 1.23 | 1.2 | 3.8 |
| 150 | −395.1, −149.3 | 422 | −7.67 | 2.40 | −8.87 | 1.20 | 0.3 | 0.3 | −8.97 | 1.29 | 1.6 | 5.2 |
| 162 | −407.6, −148.2 | 434 | −7.74 | 2.40 | −8.94 | 1.20 | 0.3 | 0.3 | −9.03 | 1.29 | 0.4 | 12.0 |
| 174 | −420.2, −147.1 | 445 | −7.80 | 2.40 | −9.02 | 1.17 | 1.5 | 3.0 | −9.00 | 1.20 | 0.7 | 2.3 |
| 210 | −454.5, −159.1 | 482 | −8.22 | 2.40 | −9.42 | 1.20 | 0.7 | 0.7 | −9.42 | 1.20 | 0.7 | 0.7 |
| 258 | −500.2, −175.1 | 530 | −8.78 | 2.40 | −9.98 | 1.20 | 0.7 | 0.7 | −9.98 | 1.20 | 0.7 | 0.7 |
| 282 | −523.1, −183.2 | 554 | −9.41 | 2.40 | −10.61 | 1.20 | 1.6 | 1.6 | −10.61 | 1.20 | 1.6 | 1.6 |
| 330 | −569.1, −199.2 | 603 | −10.73 | 2.40 | −11.93 | 1.20 | 1.6 | 1.6 | −11.93 | 1.20 | 1.6 | 1.6 |
| 336 | −574.8, −201.2 | 609 | −10.90 | 2.41 | −12.11 | 1.21 | 1.9 | 2.4 | −12.11 | 1.21 | 1.9 | 2.2 |
| 348 | −586.7, −205.4 | 622 | −11.56 | 2.40 | −12.76 | 1.20 | 3.1 | 3.0 | −12.76 | 1.20 | 3.1 | 3.0 |
| 360 | −598.4, −209.5 | 634 | −12.00 | 2.40 | −13.20 | 1.20 | 2.7 | 1.7 | −13.34 | 1.34 | 2.7 | 1.8 |
| 366 | −604.0, −211.5 | 640 | −12.00 | 3.79 | −15.33 | 3.33 | open sea | | −17.48 | 5.48 | open sea | |
| 378 | −615.3, −215.5 | 652 | −12.00 | 11.71 | −23.68 | 11.68 | | | −23.61 | 11.61 | | |

Every 6 m row between those shown is in `s1w_m4.out.txt`; none exceeds the rows above. On the shelf
from s 96 to the mouth: **worst step 3.2°, worst facet 12.0°**. Upstream of s 96 the 18 m lines are on
the existing river's bank (step up to 21.1°, facet up to 37.6°), which is not shelf.

Depths are from a built `Water` (`build_area`, `depth_at`), as the bank census measures them, not from
the cut's numbers.

## The numbers you asked to judge on

- **Longest unbroken stretch deeper than 1.4 m with no wadeable ground beside it: 0 m.** At every 2 m
  station from (−300, −256) to the last river point there is ground under less than 1.4 m of water, on a
  collision facet of 45° or less, within 37 m on **both** sides. The farthest it ever is from the centre
  line is 17.5 m. The shelf is continuous on both banks from s 96 to r 634. Past r 640 it is open sea,
  3 to 12 m deep, with no rest until an island: that is the next task's problem.
- **Skiff, by depth: yes.** Shallowest mid-channel water from the old river end to the last point is
  2.38 m, against `min_depth` 0.7. The shelf at 1.2 m also clears it.
- **Skiff, in fact: no, for a reason outside this task.** `crossing_hanging`'s own comment says the
  skiff is freed with its site 450 m from the site's `at` (120.9, −315.1). The river's old end is 493 m
  from it, so the skiff is gone before it reaches the first new point. I did not confirm 450 in a run; it
  is the data's own note (S0-R).
- **Worst slope on the walking route: 39.4°**, on the entry bank, which the candidate made (26.5° before). In the gap itself 3.2°.

## The one red assertion

`tests/test_w22_islands.gd`, in `test_every_sea_feature_is_boxed_and_clear_of_the_vale`:

```
const OLD_CRESTS: Array[String] = ["hidden_ring", "hill_1", "hill_2", "wide_water_shoulder"]      # line 28
...
assert_eq(vale_side, OLD_CRESTS, "the Vale still pays for exactly the four crest boxes it paid for before W22")   # 287, passes
assert_eq(_hf.crests().size(), OLD_CRESTS.size() + NEW_CRESTS.size(), "crests() still reports every crest in the data")   # 288, FAILS: expected 14, got 18
```

What the pin guards is cost: `_crest` runs on every height sample, and the Vale's list was held at four
boxes. Accepting the candidate means the Vale pays for **four more crest boxes**, each about 215 m
square, around the gap. Samples outside those boxes pay one box test each; I did not measure frame cost.

The edit I would have made, and did not: add
`const GAP_CRESTS: Array[String] = ["river_gap_1", "river_gap_2", "river_gap_3", "river_gap_4"]`, compare
`vale_side` (sliced to eight) against `OLD_CRESTS + GAP_CRESTS`, and add `GAP_CRESTS.size()` to line 288.
That pins the Vale's list crest for crest rather than by count. **Not run**: 592 / 0 with it is an
expectation, since this is the only failing assertion.

## How I expect it to read from inside the Vale

Expectation, not fact. Nobody has seen any of this.

- The river no longer dies against the wall at its western end. A player who follows it downstream
  finds it bending left into a notch. I expect that to be the main way it is found.
- The gap is at bearing 199° (west-south-west), about 80 m wide at the floor with the ridge at full
  height 120 to 160 m either side. From the middle of the Vale the notch should show as a dip in the
  skyline; it is not on any road and nothing points at it. The first leg runs along the ridge foot
  before turning out, so from the east the mouth of the gap is side-on and I expect it to be hidden
  until one is near the river's end.
- The gap floor is rolling ground at 0 to +20 m, not a slot. Its side walls peak near 50° to 58°.
- The map will draw the river running out through the ridge to the sea (`map_relief` paints water from
  the cuts). That is true now, but it is a signpost on the map even if the land hides it.

## Invocations

All through `run.ps1`, headless. Scratch scripts and outputs are in
`…\scratchpad\s0\` with the prefix `s1w_`.

| what | script | output |
|---|---|---|
| cut against crest, and the legacy comparison | `s1w_probe.gd` | `s1w_p1.out.txt` |
| where `crossing_west` stands | `s1w_bridge.gd` | `s1w_b1.out.txt` |
| dry-gorge candidates and the bridge invariants | `s1w_eval.gd` | `s1w_e1` to `s1w_e5` |
| the ground across the gap, the bank rule, crest boxes | `s1w_saddle.gd` | `s1w_s1` to `s1w_s10` |
| depths, rest ground, shelf slopes, coast line | `s1w_measure.gd` | `s1w_m4.out.txt` |
| the entry bank, candidate against baseline | `s1w_bank.gd` | `s1w_bank.out.txt` |
| 17 terrain, island, river, bridge, site and map test files | `s1w_one.gd` | `s1w_t1` to `s1w_t4` |
| full suite on the candidate | `tests/run_tests.gd` | `s1w_full1.out.txt` |

`tools/ground_report.gd` was not the instrument in the end. It reports placement legality and the drop
across a footprint, not slope along a line or water depth, so the tables above come from the scratch
probes, which call the same `Heightfield` and `Water`. "Facet" slopes are my own reconstruction of the
2 m collision triangles (`TerrainMesh.collision_faces`, split on the same diagonal, grid origin −1024).

## UNVERIFIED

Nothing here has been walked, sailed or seen. Specifically:

- That a player can walk down the entry bank (39.4° facet, 43° to 45° either side of the line), and that a
  swimmer is taken by the shelf: the lip between channel and shelf is a 1.2 m rise over about 4 m.
- That the skiff behaves on the last 21 m, where the water surface falls 1.1 m (3°).
- How the river sheet looks where it meets the sea. From r 561 the bed is below −12, so the sea plane
  lies under the river sheet; at the last point the two are at the same height and may flicker.
- How the lowered ground looks: the terrain material on the gap's walls, the notch in the skyline, LODs.
- Frame cost of four more Vale crests.
- The coast moved. Beside the mouth the −12 line is 1.5 to 10 m further inland than it was, within 60 m
  either side of the river (−7.0, −3.5, −10.0 north; −8.5, −1.5, −3.5 south). Beyond ±80 m it did not
  move. "Do not touch the coast" is bent by that much; a river mouth cannot leave it alone entirely.
- The mid-gap banks above the shelf are steeper than 45° in places (facets 50° to 59° at s 240). The
  bank rule passes because it is an average over 28 m. A player can wade the shelf end to end but may
  not be able to climb out onto the gap's floor everywhere.
- Trees, props and grass are filtered by `in_river` and the ridge radius; I did not check what now
  grows in the gap.
- 592 / 0 with the pin updated.

## Handed back

1. The crest-count pin: accept four more Vale crests and update `test_w22_islands.gd`, or not.
2. The skiff cannot reach the mouth (site freed at 450 m). Needs a code change or a second mooring.
3. `crossing_west` still ends on the ridge skirt at +14.7 with nowhere to go. Untouched.
4. A dry passage cannot be a `cuts` row while every cut is read as water. A `dry` flag on cuts would be
   the clean fix if one is ever wanted.
5. The entry bank. A narrower shelf with a wider bank (say 16 + 21, still 37) should soften the 39.4°.
   Not tried.
