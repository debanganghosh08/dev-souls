# S1-C: the boat can leave the Vale, and the routes are measured
**Result: `PASS 616 / FAIL 0`, 0 `SCRIPT ERROR` lines, run tag `s1c_full2`, on the final tree** (609 + 7 new; 76 result lines; stderr 138 lines, the same count as the 609 baseline `s2_mouth_full`). No git was run. No existing test, no terrain, no save format, `boat.gd`, `player_controller.gd`, `settlements.gd` or `vale.gd` was touched.

## Files
| file | lines | change |
|---|---|---|
| `scripts/systems/moorings.gd` | 252, new | the mooring registry (`class_name Moorings`) |
| `data/boat.json` | 23 | `moorings` list (2 berths) and the `_comment` |
| `data/sites/vale_crossings.json` | 46 | the boat prop is gone from `crossing_hanging`; `_comment` rewritten |
| `scenes/levels/vale.tscn` | 120 | one `Moorings` node + its `ext_resource`, `load_steps` 12 -> 13 |
| `tests/test_s1c_moorings.gd` / `tests/test_s1c_berths.gd` | 210 / 139, new | 5 + 2 tests |
## Design
- **Berths, not a site prop.** `Moorings` reads `moorings` (id, `at` [x, z], yaw in degrees) and owns at most one `Boat` per berth, a direct child of an unrotated node, never reparented. Built when the player is within 370 m of the berth, freed beyond 450 m (the sites' radii; the gap is the hysteresis). `Boat.load_tuning` ignores the new key (read, and asserted).
- **Loose boats are held.** A boat that is ridden, or more than 1.5 m (XZ) from its berth, is never freed or moved by the stream. A berth builds only when it has no live boat anywhere, so there is no duplicate.
- **No soft-lock.** On `Game.respawned` and `SaveGame.loaded` every boat is put back on its berth (a rider is stepped off first through its own `disembark`), then streamed at `Game.player_position`: kept if in range, freed and rebuilt on return otherwise. So "stays where it is left" holds until the player dies or loads.
- It wires itself in `_ready` (Game, SaveGame, Water and the player found by path/group), so `vale.gd` and its pinned `LOAD_KEYS` are unchanged.
- **Berths.** `wide_water` (106.4, -290.4), yaw 75.8: S0-R's spot exactly, 0.99 m of water, heading (-0.969, -0.245). `river_mouth` (-584.2, -222.6), yaw 70.5, r 625, on the north wading shelf (+z is south here) 17.8 m from the river's sea end: 1.20 m under centre, all four corners and the bow probe; bank dry 6.8 m abeam (35 deg); 694 m from the other berth.

## Routes (probes `s1c_routes1/2/3`; depth = `Water.surface_level_at` - `Heightfield.height_at`; gauge 96 m, death at about 111 m)
"Raw" lets any ground 1.4 m deep or shallower end a swim. "Strict" needs somewhere to stand: slope <= 45 deg, in 0 to 1.4 m of water. Best-route numbers are hop searches on a 2 m grid (+/- 2 m).
| route | straight line | best route, raw | best route, strict | vs 96 m |
|---|---|---|---|---|
| (a) river gap to the sea | centre line 2.40 m deep throughout: a swim | **0 m**: a 1.20 m wading shelf on both banks, unbroken to r 638.6 (S) / 639.9 (N), past the river's end at r 630 | 0 m by depth (shelf slope not measured) | waded |
| (b) Vale coast to Keel shoulder | 183.0 m (r 630-813) | 148.9 m, and that lands on the stack's unclimbable side | **176.5 m**, (-384, 506) to (-486, 650) | 1.8x: fatal |
| (c) east cliff foot to Spine | 120.8 m (r 627-748) | 120.0 m | **120.0 m**, (628, 50) to (748, 50) | 1.25x: fatal |
| (d) causeway, cliff foot to Farrow | gaps of 15.8, 11.0, 11.3 m | **15.6 m** (hops 16 / 13 / 13) | **132.9 m**, (-468, -450) to (-562, -544) | raw 16 %; strict 138 % |

- **(d) hangs on one unmeasured thing.** The three stacks stand 6-14 m out of the water on ~61 deg flanks: no ground on them passes the strict rule. Whether a swimmer against such a flank stops draining is physics (`band_for` keeps a body that is not on a floor swimming; `try_climb_out` may hop it up the face). Not run: the true number is between 16 and 133 m.
- **The outer coast is a cliff into deep water.** 1440 bearings: the waterline is steeper than 45 deg on 1163 (81 %), mean 50.1 deg; the wading band averages 1.92 m wide; 331 bearings have a strict rest. It cannot be walked or waded. Swum from the mouth along the coast: to the causeway's foot 400 m, longest stretch with nowhere to stand **78 m** (inside the gauge, 81 %); to the Keel start 934 m, longest **195 m**; to the Spine start 1989 m (or 2327 m the other way), longest **341 / 334 m**. So on foot (b) and (c) cannot even be started; (d) can, in hops. By boat the gap is open: centre line 2.40 m deep to the sea, water over 0.7 m at least 44 m wide.

## Proposed rest rocks (NOT added; needs a lead-approved edit to `NEW_CRESTS` in `test_w22_islands.gd`)
Each is a skerry with a flat top 0.2 m out of the sea; all six are classed as sea crests on a copy of the data (boxes clear of the ridge disc). Measured with them in: (b) **51.6 m** (52 / 44 / 52), (c) **52.0 m** (52 / 52), (d) strict **33.9 m** (3 / 34 / 34 / 30). The Keel and Spine rocks only help a swimmer who can reach those cliff feet, which today needs the boat.
```json
{"name":"keel_rest_1","height":14.7,"half_width":4.0,"blend":14.0,"points":[[-419.0,554.0],[-417.0,554.0]]},
{"name":"keel_rest_2","height":12.6,"half_width":4.0,"blend":14.0,"points":[[-453.0,602.0],[-451.0,602.0]]},
{"name":"spine_rest_1","height":11.1,"half_width":4.0,"blend":14.0,"points":[[687.0,50.0],[689.0,50.0]]},
{"name":"causeway_rest_1","height":12.2,"half_width":4.0,"blend":14.0,"points":[[-467.0,-466.0],[-465.0,-466.0]]},
{"name":"causeway_rest_2","height":12.7,"half_width":4.0,"blend":14.0,"points":[[-498.0,-497.0],[-496.0,-497.0]]},
{"name":"causeway_rest_3","height":13.3,"half_width":4.0,"blend":14.0,"points":[[-530.0,-529.0],[-528.0,-529.0]]}
```
## Tests and negative controls
Tags: `s1c_t1` (new files plus boat, stream, sites, placement: 53 / 0), `s1c_tree1` (the node in a real tree: builds, floats within 0.03 m of the float line, held while ridden and when left 1.3 km away, no duplicate, home on respawn), `s1c_full2`. M1-M10 ran before `reset` lost its dead branch; M11 after. Mutations, each run, seen to fail, reverted (`cmp` against the saved copies):
| tag | mutation | fails |
|---|---|---|
| `s1c_mut_M1` | loose boats freed by distance | "nothing is freed", "the stream never takes the hull from under the player" |
| `s1c_mut_M2` | berth rebuilds while its boat is loose | "the berth did not build a duplicate" ([2,2,1,0] for [1,1,1,1]) |
| `s1c_mutb_M3` | respawn / load do nothing | 9 assertions of the respawn-and-load test |
| `s1c_mut_M4` | free at the build radius | "between the radii nothing changes" |
| `s1c_mut_M7` | mouth berth on the bank; boat prop put back | hull depth -7.11 m; "no site lists the boat scene" |
| `s1c_mut_M8` | no mouth berth; river berth mid-stream | berth list, "wading water, not a swim (3.15 m)", "the mouth skiff is built" |
| `s1c_mutb_M9` | loose tolerance 0.5 m | "1 m off the berth is home" |
| `s1c_mut_M10`, `s1c_mutc_M12` | keel placed at the surface; both yaws 30 deg off | "keel one draft under the water"; both heading assertions, hull depth 0.15 m |
| `s1c_mutc_M11` (final `reset`) | rider left aboard + duplicate ids kept + yaw not converted + `update` always settles | "with nobody aboard", "dropped (expected 2, got 3)", "yaw is degrees", "update() ignores..." |
Two mutants survived the first pass and were acted on: M9 (the test now pins 1 m and 2 m absolutely) and M6, "reset never frees out of range", which was equivalent code, so the branch was deleted.
## UNVERIFIED
- **Nothing was seen or played.** No run of the real level with the real player was inspected: boarding at either berth, sailing out through the gap, the hull against real terrain collision, the mouth skiff's look.
- Respawn in the real game: `PlayerController._on_respawned` and `Moorings` both hear `respawned`; either order is reasoned safe, only the moorings-first order with a rider is tested. `SaveGame.loaded` is tested with a stand-in node, not the autoload.
- Route (d)'s true swim, as above. Strict rests are sampled (2 m grid, 0.25 deg bearings); standing on a 35-45 deg underwater slope was not run.
- Steering the river skiff past `crossing_west`'s piers to reach the sea (S0-R's open question). A loose boat far away is not distance-culled (six box meshes) and still runs its float each frame.
- Stale wording left alone: `boat.gd`'s header and `PlayerController._check_boat`'s comment still say the skiff is a site prop.
