# S0-W: the water story
**Result: `PASS 578 / FAIL 0`, 0 script errors, run tag `s0w1`** (one full-suite run used of three; baseline was 575 / 3). stderr is 138 lines against the
baseline's 150 and differs only by the two lines that were the `Drown_river` fault. **Do not export this tree as it stands: the sea row is in, as the brief ordered,
and it floods the Hearth chamber -- see "Handed back". A second, smaller decision for the lead is in section 4.**
*(Both were ruled and the flooding is fixed: see "S0-W2" at the foot of this file, which supersedes this warning.)*
No git was run. Files changed: `data/areas/vale.json` (one `waters` row), `tests/test_w10_village.gd`, `tests/test_w21_bridges.gd`, `tests/test_w22_swim.gd`.
`water.gd`, `player_swim.gd` and `stamina.gd` are **unchanged**: no code was wrong in the three failures.
## How it was run
Everything went through `scratchpad/s0/run.ps1`. `tests/run_tests.gd` takes **no file argument**, so for iteration I wrote scratch scripts in `scratchpad/s0/`
(outside the repo) and launched them with the same `run.ps1 --script <path>`: `one.gd` (the runner's loop over five water/stamina test files, 3 s),
`sea_probe.gd`, `census.gd`, `stam.gd`. This goes beyond what the brief described; each was a 0.3-3 s headless run, one at a time.
## 1. The sea (ran: `sea_probe.gd`, tag `probe1`, against the real `vale.json` and heightfield)
Row added: `{"name": "sea", "kind": "sea", "level": -12.0}` (+ a `_comment`); `sea_level` in the same file is -12.0 and `Heightfield.sea_level()` reads -12.0.
- **`stats()["sea"]` true**: `{surfaces: 2, volumes: 2, sea: true}`, bodies `river/river, sea/sea`, children `Water_river, Water_sea`.
- **The plane follows the player**: Water in a tree with a Node3D in group `player`; player at (700, 5, 300) -> plane (700, -12, 300) within 3 physics frames; moved to
  (-900, 40, -640) -> plane (-900, -12, -640). `scenes/player/player.tscn` puts the Player in group `player` (read, not run): nothing calls `Water.track`, the group lookup is the wiring.
- **`surface_level_at` is -12 past the coast**: (0, -900), (-1000, -1000), (640, 640) all -12.0 over ground at -22.0 / -24.1 / -25.3, so 10-13 m of water.
- **The river still wins**: at all ten authored river points the surface is the river's own level (-4.2 ... -7.5), not -12.
- No other reader of `waters` breaks on a row with no `points` (read: `map_shapes.gd`, `map_view.gd`, `tools/river_report.gd`, `test_w20_river.gd`; the suite confirms).
## 2. `test_w10_village.gd::test_water_builds_a_surface_and_something_to_drown_in`
Was a node count (`drain() == 2`). Now: the pool's surface node is hidden after the drain **and** `surface_level_at` / `depth_at` over its bed read -INF; the river keeps
its surface and its -1.0 level. **Surviving controls:** (a) before the drain the pool reads -2.0 and 3.0 m deep, so "-INF afterwards" is not true of a pool that never was;
(b) `drain(&"nothing_named_this")` returns 0 and leaves it visible and 3 m deep; (c) the -INF assertion itself. **Seen to fail (ran, tag `mut1`):** with `body.active = false`
removed from `Water.drain` it fails "expected -inf, got -2.0" and "got 3.0"; `water.gd` was restored byte-identical (`cmp`) before the full run.
## 3. `test_w21_bridges.gd::test_the_water_takes_you_at_the_knee_not_on_the_bank`
Was a measurement of kill boxes that no longer exist. Now `_bank_census`: the river line walked every 2 m (406 steps, mouths left out), bed at the centre and ground every
metre out to the cut's rim on both sides. Where the ground and the waterline are come from the **heightfield** (`height_at`, the cut's `surface_at`), the depth from
`Water.depth_at`, the band from `PlayerSwim.band_for`. Real Vale (ran, tag `census`): 1,448 bank points within an ankle (0.4 m) of the water, all WALK; 1,502 knee-to-chest
points, all WADE; 16,195 deep points, all SWIM out to the sheet's edge; all 406 centres SWIM (shallowest 2.40 m). **Surviving controls:** the channel centre must read SWIM at
every step (the brief's); the same river raised 0.9 m (the W20 fault) must be **caught** on > 100 bank points (it is caught on 1,448); a Vale with only its sea must show
no swim in the river bed (406 of 406). The pinned `surfaces == 1` / `volumes == 1` in the sheet test are **re-derived by name**: bodies are exactly `river, sea`, no
`Water_river_wide` node exists (the fold control), `Water_sea` does, and both counts equal the number of bodies (2). File is 392 lines (was 317, already over 300).
## 4. Stamina: the comparator is fine; the test over-ticked by one frame; **one rule is the lead's call**
`stamina.gd` `tick()`: `if delta <= _delay_left: _delay_left -= delta; return` -- a tick of exactly the delay regenerates nothing (ran: 0.0000). So `>` vs `>=` is ruled out.
What happens: the test's 60-frame loop ends `_update_water` (re-arms to 0.6) then `tick(DT)`, so **0.583333 s** is left on landing (ran, tag `stam`). The landing (wade)
frame **does not re-arm** it, and `tick(0.6)` pays one frame, 30 x 1/60: **95.5 against the expected 95.0**. That is literally the brief's second branch ("a wading frame
fails to re-arm"), and I judged it **design, not a bug**: the delay is 0.6 s from the last swim frame. Support: the comment over `_update_water` in `player_controller.gd`
("the moment the floor takes them, the ordinary delay-then-regen rule is back"), W22-D ("refills at 30/s after 0.6 s"), and the controller order (`_update_water` line 136
before `tick` line 140) matching the test loop. The other reading -- landing re-arms a full 0.6 s -- would be a change in `player_controller.gd`, outside my files, so it
was a hand-back either way. Test change: the assertion is kept and sharpened -- `tick(0.5)` holds at 95.0, `tick(0.2)` must give **98.5**, then the refill to 100.
**The 98.5 pins the current rule; if the lead rules that landing re-arms, it becomes 98.0.** **Surviving controls (ran on the real `Stamina`, tag `stam`; wrong rules
simulated in the scratch script, no code edited):** no delay ashore reads 100.0 at the hold; a re-arming wade frame reads 98.0, not 98.5.
## Handed back
**The sea floods the Hearth chamber.** `kind: "sea"` answers -12 at every (x, z), inside the ridge too. The chamber is placed at y -11.375 (`vale.tscn`) and its floor is
local -5.0 (`data/structures/hearth_chamber.json`), so the floor is at about **-16.4: 4.4 m under the sea**. With this row in, a player descending the Hearth stair wades
from -12.5 and swims (and can drown) from -13.4, in the game's goal room, and the 1400 m plane at -12 passes through the stairwell. This is read from data plus the
probed rule, **not played** (headless only). I did not fix it: the fix is a design choice (bound the sea to outside the coast, e.g. an optional inner radius on the row,
or have the level tell Water where the sea may not be) and it changes the PLAN_W22 section 3 row contract. Nothing else inside the ridge is affected: on a 2 m grid over
r <= 526 (217,249 points) no ground lies under the sea where the river is not above it; the lowest is the pond floor, -11.61, 0.39 m clear. The crypt floor is +11.1.
## UNVERIFIED / notes
- Everything visual: the sea plane was never rendered. How the plane's edge, the river-over-sea join and the shader look is the owner's to judge.
- The plane following the real Player in `vale.tscn` (verified with a stand-in node in the group, and by reading the scene).
- The river's `_comment` in `vale.json` still describes "the kill volume"; left as it was, it is stale since W22-D.

# S0-W2: the sea is only where the land is below it
**Result: `PASS 581 / FAIL 0`, 0 script errors, run tag `s0w3`, on the final tree** (578 + the 3 new tests; two full runs used of three -- `s0w2` was also 581 / 0,
before the sea-row pin in section 1 and a comment edit). stderr compared with `s0w1` as sorted, counted error lines with the backtrace lines left out: no difference.
The export block from S0-W is lifted **as far as the depth rule goes**; the plane's look in the Hearth stairwell is yours to decide (section 3). No git was run.
Files: `scripts/systems/water.gd` (+36 lines), new `tests/test_s0_sea.gd` (227 lines), and the sea row's `_comment` in `vale.json` (it described the old rule). Nothing else. `player_controller.gd` untouched, per the stamina ruling.
## The fix (`water.gd`)
A sea `Body` carries `ground: Heightfield` and answers `level` only where `ground.height_at(x, z) < level`; at or above it, -INF. `Water.build_area(path)` reads the area
file, makes the heightfield from it and rebuilds; `_ready`'s `auto_build` goes through it, so **the level needs no change** and the game's sea always knows its ground
(same file the terrain reads, so the same numbers). `set_ground(hf)` is there for a caller that already holds one. `surface_level_at` skips the ground lookup when a
higher surface has already won. **One thing to know:** a `Water` given a bare `rebuild([...])` and no ground still has a sea everywhere -- the pure-rule tests in
`test_w22_swim.gd` rely on it, and it is the simulated "old rule" control below. Nothing in the game builds that way (`vale.tscn` uses `auto_build`; read, and the suite's
child `vale.tscn` probes ran clean), but a future level that calls `rebuild` by hand must call `set_ground` too.
Ran (scratch `sea2.gd`, tag `sea2`): pond centre (0, 0) ground -11.38 -> -INF (was -12); Farrow dome (-720, -720) ground +11.55 -> -INF; Keel (-330, 840) +43.15 -> -INF;
Farrow lagoon (-780, -780) ground -12.33 -> -12.0, still wet; open sea (0, -900) -> -12.0.
## 1. The margin: **0.25 m** (`SEA_CLEARANCE`, `test_the_lowest_ground_inside_the_ridge_stands_clear_of_the_sea`)
Measured: lowest ground within r <= 526 (coast_from 556 less the ridge wobble 30) is **-11.609 at (-33.0, -28.25)**, 43 m from the pond's centre: **0.391 m clear**. A 2 m
sweep, then a 0.25 m sweep around its minimum. Why 0.25: it leaves 0.14 m to spend before anyone is told, and tells them while the ground is still a quarter of a metre
dry -- 0.75 m short of a wade -- instead of after the fact; a tighter margin would fire on the first honest touch-up of the basin, a looser one is no warning. Note the
ground directly over the chamber and stair is higher, -11.444 at its lowest (0.556 clear); the test guards the whole inside, as asked, so it fires first.
**Which sea:** two numbers call themselves the sea -- `sea_level` (the heightfield's) and the `waters` row's `level`, which is the one the depth query compares against.
The clearance is measured against the row's, read from a `Water` built by `build_area`, and the test pins the two equal; without that, raising the row alone left
every test green. **Controls (in the test, all three seen to trip it):** the real data with the pond dug 0.3 m deeper reads -11.909, 0.091 clear; `sea_level` raised
0.2 m; the sea row's `level` raised 0.2 m with nothing else touched.
## 2. The Hearth pinned dry (`test_the_hearth_is_dry_under_a_sea_that_knows_its_ground`)
Built through `build_area`, the level's own path. Every 0.5 m of the stair (x +-1.5, z -3.5..3.43) and the chamber floor (17.5 x 17 m), feet at -16.375, footprints read
from `hearth_chamber.json`: **1,358 points, 0 wet, depth -INF, all WALK.** **Control:** the same waters with no ground (the old global rule) are seen to stand over all
1,358, 4.375 m deep, SWIM, and to read -12 at the pond's centre; handing that same node the heightfield dries it. A third test,
`test_the_sea_is_still_the_sea_wherever_the_ground_is_below_it`, is the control on "dry": open sea still -12 and a swim, every island point wet exactly where its ground
is under the sea and dry where it is not, the Farrow lagoon still drowned, the river still at its own level.
## 3. Cull mode: **double-sided. A viewer below the plane sees it.**
`scripts/systems/water.gdshader` line 2: `render_mode blend_mix, depth_draw_always, cull_disabled, ...`. Every water surface uses it, the sea plane included. (The
`StandardMaterial3D` fallback, used only if the shader fails to load, sets no cull mode, so Godot's default back-face culling: that one would be invisible from below.)
Left as it is. **What I can add from the data, not rendered:** the plane is at chamber-local y -0.625. Over the chamber the ceiling slab spans local -0.8 to -0.5, so
the plane is inside the slab and hidden. In the **stairwell** (the 3 x 7 m opening the seal covers until the pond drains) nothing is at that height but the top two or
three treads, so once the seal is gone the sheet should cross the open shaft 0.6 m below the basin floor -- visible from above as well as from below, and the player's
camera passes through it. It has no depth rule behind it any more (you walk through it dry). UNVERIFIED by eye; if it shows, it is a rendering decision (hide the plane
near dry land, or cut it), not a depth one.
## Debt
- `test_w21_bridges.gd` (392 lines): the two water tests -- the sheet test, `test_the_water_takes_you_at_the_knee_not_on_the_bank`, `_bank_census`, `_miss`, about
  155 lines -- would move to a `test_w21_river_sheet.gd`, leaving the crossings (decks, stairs, abutments) at about 240.
- `water.gd` is 524 lines (was 488, already over): the static mesh builders (`walk`, `disc`, `ribbon`, `_levels_along`, about 130 lines) would split out as a `WaterMesh`.
## UNVERIFIED
- Anything seen: the stairwell sheet above, and the sea itself, were never rendered. The real Player in `vale.tscn` walking the Hearth stair was not played.
- Cost of the second `Heightfield.from_dict` in `build_area`: the suite's LOAD line still prints `water_ms=0.0`, but that field may not time `_ready`; not measured separately.

# S0-W3: the sea plane is not drawn inside the Vale
**Result: `PASS 582 / FAIL 0`, 0 script errors, run tag `s0w4`** (581 + 1 new test; the one full run of this task). stderr compared with `s0w1` as sorted, counted
error lines with backtrace lines left out: no difference. No git was run.
Files: `scripts/systems/water.gdshader` (+8 lines), `scripts/systems/water.gd` (now 572 lines), `tests/test_s0_sea.gd` (+1 test, 272 lines).
## What was done
- **Shader:** two uniforms, `dry_centre` (vec2, default 0, 0) and `dry_radius` (float, default 0.0), and at the top of `fragment()`:
  `if (dry_radius > 0.0 && distance(world_pos.xz, dry_centre) < dry_radius) { discard; }`. `cull_disabled` untouched.
- **The sea has its own material.** Every water shared one `ShaderMaterial`, and the river runs inside the disc, so setting the uniform on the shared material would
  have cut the river out of the world. `_build_sea` now makes a second `ShaderMaterial` on the same shader; `_cut_dry_disc` sets the two uniforms on it alone. The river
  and pools keep the default 0 and are cut by nothing.
- **The radius is derived, not typed:** `Water.dry_radius_of(ground)` = the heightfield's `coast_from()` less the ridge's `wobble` = 556 - 30 = **526**, the line inside
  which `Heightfield._sea` never runs. A sea with no ground gets 0 (no disc); `set_ground` cuts it afterwards.
- **The footgun comment** is on `rebuild`'s own definition, naming `build_area` and `set_ground`.
## One correction to the brief: `test_w22_islands.gd` uses 520, not 526
Its constant is `RIDGE := 520.0` (the ridge's outer radius); it has no 526. The 526 is in `vale.json`'s `seabed` comment and is what the heightfield computes as its skip
radius. So "fail if the two drift apart" could not be an equality. The test pins: the disc equals `coast_from - wobble` from the data (the same `_inside()` the 0.25 m
margin test sweeps, so "nothing real is discarded" is already guarded: no ground inside the disc is within 0.25 m of the sea); it equals 526; and the islands test's
`RIDGE`, read from that script's constant map, lies inside it by no more than the wobble (30). If you want strict equality with one of the two numbers, say which.
## How a shader rule was tested headless -- and what was not
`--headless` has no renderer: **no shader is compiled and no pixel is drawn in any run I made.** `test_the_sea_plane_is_not_drawn_inside_the_vale` pins the rule's inputs only:
- `Water_sea`'s material is a `ShaderMaterial` (not the fallback), is not the river's material, uses the same shader, and carries `dry_radius` = 526 and `dry_centre` = (0, 0);
- the river's material has no `dry_radius` set;
- the shader's **source text** contains the two uniform declarations, the `distance(world_pos.xz, dry_centre) < dry_radius` test and `discard;`;
- controls: a sea built with no ground carries 0, and `set_ground` then sets 526 -- so the value is not a constant that is always there.
**NOT verified, plainly:** that the edited shader compiles on a real driver; that the discard removes the sheet from the stairwell; that the cut edge at r = 526 is
hidden (it should be: it lies under ridge-top ground some 90 m above the plane, but that is reasoned from the heightfield, not seen); that the river still draws.
A GLSL typo here would pass this whole suite and show up as a missing or magenta sea in the export. The first thing to look at in the export is any water at all.
Also unchanged and unverified: if the shader ever fails to load, the `StandardMaterial3D` fallback cannot discard and the sheet would be back.
