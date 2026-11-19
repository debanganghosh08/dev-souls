# S0-R: the skiff is placed at the hanging bridge but cannot be steered yet; the descent is handed back
**Result: `PASS 582 / FAIL 0`, 0 script errors, run tag `s0r2`.** 70 result lines summing to 582, stderr 138 lines and identical to `s0w4`'s once
numbers and backtrace lines are stripped. Both of my two full runs were used: the first, `s0r1`, was **579 / 3** on a placement I then withdrew
(section 3). After `s0r2` one `_comment` string in `vale_crossings.json` was extended (the steering warning); the 27-file quick run was repeated on
that tree (`r_one3`), a full run was not.

*(Superseded: the lead authorised the script fix. See "S0-R2" at the foot of this file; the warning below describes the tree before it.)*
**DO NOT EXPORT THIS TREE AS IT STANDS. The suite is green and the skiff is afloat, boardable by the numbers, and unsteerable.** `boat.gd` turns the hull
with its *local* `rotation.y` against a world-space wish, the only legal host for the prop is a bridge, and this bridge is yawed 165.8 degrees. Ran
(scratch `yaw.gd`, the real `Boat.drive` in a tree under a parent with the site's yaw): **the hull settles 120 degrees off the direction it is asked
to go**, where it stops turning and backs up. Under an unrotated parent the same boat settles at 0.0. No test sees this because `test_w22_boat.gd`
never puts the boat under a rotated node. It needs a script change, so I stopped: see section 5 for the two lines and for the one-command revert.
No git was run. **One file changed: `data/sites/vale_crossings.json`** -- `crossing_hanging` gained a `props` entry and a `_comment`.
`data/sites/vale_river.json` was edited and then restored byte-identical (`cmp` against the copy taken before the edit). `data/areas/vale.json` is
untouched: no crest was ever added for the descent, so there is nothing to revert. No script, test or layout was changed.

**Nothing here was walked, sailed or seen.** Every number is the heightfield and the `Water` depth rule, read headless. No physics frame ran with the
skiff in the level: it has never floated, been boarded or been steered at this mooring.

**Two more things for the lead before the owner plays, both in section 4:** the skiff is freed out from under its rider if it is sailed into the river's last
~80 m at the western end, and it returns to its mooring whenever the player strays 450 m from the hanging bridge. Neither can be fixed in data.

## 1. Why the descent was dropped (so nobody rediscovers it)
**The Vale is a sealed bowl.** The ridge (`inner_radius` 410, `outer_radius` 520, `height` 95) has no walkable inner face on any bearing.
- Builder's measurement (scratch `prof.gd`, tags `r_p1` `r_p2` `r_p3`; full surface gradient, 0.5 m difference): r 400-526 swept every metre on 180
  bearings. **The gentlest bearing's worst slope is 52.7 deg (bearings 248 and 296); the steepest is 67.2 deg.** On the causeway diagonal (x = z, 1 m
  steps) the face is over 45 deg at 46 of 136 samples between r 432 and r 498, worst 58.8 deg.
- Lead's independent measurement (120 bearings, 9 m chords): 0 of 120 at 45 deg or less, gentlest 49.2, median 59, lowest crest on the ring 90 m.
- `cuts` holds only the two river channels. There is no pass, gate, notch, stair or tunnel through the ridge. W22-C said so at the time: "Getting DOWN
  the 107 m Vale cliff ... is the road builder's (a negative crest through ridge+coast, or a stair)".
- All of that face is inside r 526, where `test_w22_islands.gd` pins the Vale byte-identical and `test_s0_sea.gd` sweeps the sea clearance. No crest
  outside 526 can change it, so a route authored on the outer face starts where the player cannot stand.

Two things worth carrying into Sprint 1, from the diagonal profile (tag `r_p1`, 5 m steps) and `Heightfield._crest` (read):
- **The outer face cannot be fixed by "a chain of short shelf crests" either.** r 558 -> 603 falls 92 -> 23 m at 45-65 deg. A crest's lift is flat
  under its `half_width`, so a tread laid on a 62 deg face is still a 62 deg face; only the blend shoulder changes slope, by at most
  1.5 x height / blend, and overlapping crests take the tallest, not the sum. An over-the-top route therefore needs fill the size of a hill (107 m of
  fall at 40 deg is 128 m of ramp at the least), and a crest's box, grown by half_width + blend + 1, must clear 526 at its *corner*. Reasoned, not built.
- `causeway_stack_1` stands on the diagonal at r 667-692 with 65-70 deg sides, so anything arriving along x = z lands on it.

A pass or tunnel through the wall at low level would leave about 12 m of descent outside, so the outer leg should not be designed first.

## 2. The skiff
`crossing_hanging` in `data/sites/vale_crossings.json` now carries one prop: `res://scenes/props/boat.tscn` at site-local (8.0, -7.55, -27.5), yaw -90,
`set` {}. Read back out of the registry and through `Settlements.spawn_prop` (scratch `moor.gd`, tag `r_moor3`):

| | |
|---|---|
| Skiff, world | **(106.40, -290.40)**, starting y -6.01; the node is a `Boat`; bow heads (-0.969, -0.245): downstream, west |
| River surface there | -5.709; the keel floats at surface - draft = -6.009, which is the y it is placed at |
| **Water under it** | **centre 0.99 m**, bow 1.02, stern 0.96, bank-side gunwale 0.65, river-side gunwale 1.30 (`boat.gd` needs 0.7 under the bow to advance) |
| 2 m ahead of the bow | 1.05 m: it can pull away |
| Hull bottom over the bed | 0.69 m at the centre, 0.35 m under the bank-side gunwale: it is not aground |
| **Standing ground** | the water is under 0.5 m (WALK) from 1.35 m off the hull's centre line and the bank is **dry from 2.1 m**: about (105.9, -288.4), ground -5.7. Slope 25-28 deg |
| Wading in | 1.0 m from the centre line the water is 0.54 m: WADE, never SWIM, on the bank side |
| Keep-out | 0 of 45 points over the hull are in `SiteRegistry.keep_out("vale")`. The bridge's own mask is 0.9 m from the stern: the hull lies 6.2-9.8 m from the deck's centre line and the mask ends at 5.3 |
| Site rules | prop within 4 m of the footprint: true (1.0 m to spare); `site_check`: 242 sites, 0 problems |
| Nearest sites | `wide_water_cairn` 31 m, `wide_water_camp` 34 m |

**Where it is, for a player:** on the Wide Water's south bank at the foot of the hanging bridge, 8 m downstream of the deck, on the same side as the
Wide Water camp and 34 m from it. The walk from the camp down to the water's edge is no steeper than 28.4 deg (tag `r_p7`, 1 m steps). The deck is
7.2 m over the water and nothing of the bridge is in the river (anchors 40 m either side of the centre), so the skiff sits in open water beside it.

`ground_report` (tag `r_gr3`): `--footprint 2 --at 106.40,-290.40 --at 105.91,-288.46 --at 105.66,-287.49 --at 105.17,-285.56` gives ground
-6.70, -5.76, -5.24, -4.17. Its verdict column reads ILLEGAL on every row and that is expected: it judges *building* plots (NOT_DRY is against the pond's
-5.0 `water_level`). It was used for ground heights only. Through `run.ps1` it has to be launched from PowerShell with `'--'` and each coordinate pair
quoted; from bash the bare `--` is rejected.

## 3. Why it hangs off a bridge: no bank site can legally hold a boat
My first placement was a new cairn site, `wide_water_mooring`, in `vale_river.json`. It passed `site_check` and an eleven-file quick run, and
**failed three tests in the full run `s0r1`**, all of them correct about their own rule:
- `test_w21_content.gd`: the river file places exactly its seven named sites, scenery only, each within 50 m of a camp (two failures).
- `test_ground_probe.gd`: every placed site has a 7 m square round its `at` wholly above `water_level` + 0.5 = -4.5 (the cairn's read -5.53).

I withdrew it rather than touch a test. Then I searched for any legal bank site instead of guessing (scratch `seek2.gd`, tag `r_seek2`): every 4 m of
the river, both banks, the boat in 0.85 m of water, a `cairn_lone` or `shore_fire` site anywhere on a 0.4 m grid within 7 m of it, at 24 yaws, against
the footprint rules (above -4.5, fall <= 1.6), the 7 m dry square and the 4 m prop reach. **Feasible stations: 0.** The same search with the prop reach relaxed to 20 m finds 19 (tag `r_seek3`), so it can succeed; it is the 4 m that kills
it. Only those two layouts were tried. The rules pull apart: the square
has to stay above -4.5 for 3.5 m toward the river, the prop may be only 4 m from a footprint that is itself above -4.5, and the boat needs ground at
least 0.7 m under a river that already runs 0.4 to 2.5 m below -4.5. Where the bank is steep enough to close that gap, the footprint fails the 1.6 m
fall. A crossing is the one kind of site those rules exempt (`_is_crossing`: it stands over water on purpose) and its footprint spans the river, so the
skiff is a prop of the bridge. That is a legal use of the schema, not a relaxed rule, but it is a workaround: **a "mooring" layout kind that the dry
rules treat as a crossing is the real answer**, and it is a test-and-layout change for the lead.

## 4. How far it can sail
Scratch `river.gd` (tag `r_riv`): the river line walked every 2 m, depth from `Water.depth_at` over `Heightfield.height_at`.
- **It is not hemmed in.** Every centre point has 2.4-3.2 m of water, and the water at least 0.7 m deep is **29.5 m wide at its narrowest and 61 m at
  its widest** (48-61 m along the Wide Water). The land rule stops the bow about 14 m either side of the centre line in the narrow reaches.
- Floatable water runs the whole 863 m, from the east mouth (362, -158) to about (-368, -162), 18 m past the river's last point (tag `r_far2`).
- **Certain reach, nothing in the way: about 340 m** -- from the stone bridge `crossing_castle_road` (236, -276), ~130 m upstream of the mooring, down
  to `crossing_riverend` (-93, -333), ~207 m downstream.
- **Beyond that it depends on something I could not test.** The three stone bridges each stand three piers in the channel (3.0 m across the river at
  -10, 0 and +10 m from the centre, abutments from 15 m out; read from `river_bridge.json`). That leaves two 7 m openings and two of 3.5 m for a hull
  1.5 m in the beam. Headroom is not the problem (decks 20-22 m over the water; tag `r_span`). Whether the hull steers through a 7 m gap without
  catching is **UNVERIFIED**: it needs physics and a hand on the keys. If it does not, the owner's river is the 340 m above.

### Two hazards, neither fixable in data
`Settlements` frees a site, props included, once the player is more than 450 m from the site's `at` (`draw_distance` 320 + fade 30 + margin 20 +
gap 80; `vale.gd` lines 58-59 and 129-130). The skiff is a prop, so it lives and dies with the hanging bridge at (120.9, -315.1).
1. **Sailed into the river's western end, the skiff is freed with the rider aboard.** The river passes 450 m from the bridge at about (-318, -215):
   the last ~60 m of the river line plus the 18 m of water past it, downstream of `crossing_west`'s piers. `player_controller.gd` keeps `_boat` and
   tests it with `!= null` only. **Ran** (scratch `free.gd`, tag `r_free`, a real `Settlements` at the level's radii 370 / 450): with the stream
   centre 448 m from the bridge the site and its boat are resident; at 460 m, (-324.6, -201.3), the site is gone and the boat is a freed object.
   In that scratch a freed boat compares equal to null, so the likeliest outcome is the rider dropped into 2.4 m of water mid-river with no `left`
   signal and whatever boarding state `player_controller` holds left behind. The real player was not run. Upstream is safe (east mouth 288 m away).
   I tried to design round it: a mooring at (34.6, -298.2) would have put all floatable water within 425 m. That was the bank site section 3 rules out.
   No crossing is central enough -- `crossing_riverend` covers the west and loses the eastern ~90 m instead.
2. **Left anywhere, the skiff goes home.** Walk more than 450 m from the hanging bridge (the north half of the Vale is that far) and the skiff is freed
   and rebuilt at its mooring. Possibly acceptable ("it drifts back"), but nobody chose it.

The fixes are script changes and were not made: let the boat outlive its site (reparent on first boarding, or exempt it from the stream), and guard
`_boat` with `is_instance_valid`. Until then the owner should be told not to sail past the western bridge.

## 5. The steering fault, and the two ways out
`Boat.drive` (`boat.gd` line 211): `rotation.y = PlayerMotion.turn_toward(rotation.y, wish, turn_rate, delta)`. `wish` is world space; `rotation.y`
is relative to the parent, and a prop's parent is its site root, which carries the site's yaw. `heading()` reads the global transform, so throttle is
worked out against the true heading while the turn is applied to the wrong angle. `player_controller.gd` line 466 copies the same local
`_boat.rotation.y` onto the rider. Ran, `yaw.gd` (tag `r_yaw`), ten seconds of one wish, bow starting west:

| parent yaw | wish west | wish south |
|---|---|---|
| 0 | heading 0.0 deg off the wish | 0.0 |
| 11.1 (`crossing_riverend`) | 11.1 deg off | 11.1 |
| **165.8 (`crossing_hanging`)** | **120.2 deg off** | **121.1** |

At more than 120 degrees off, throttle is under -0.5, the turn is switched off and the hull reverses: the skiff backs away at up to 2 m/s, 60 degrees
from where it is pointed. There is no data fix: the bridge's yaw is what squares it to the river, and section 3 shows nothing unrotated can host a boat.
- **Way out A, a script change (the lead's call):** use `global_rotation.y` on both sides of that assignment in `boat.gd`, and `_boat.global_rotation.y`
  in `player_controller.gd`. Then this placement is right as it stands and needs one suite run. Not made, not tested.
- **Way out B, revert:** `scratchpad/s0/vale_crossings.json.bak` is the file as I found it; copy it over `data/sites/vale_crossings.json` and the tree
  is byte-for-byte the `s0w4` tree (582 / 0), with no skiff.
- Not taken: moving the prop to `crossing_riverend`, where the error is 11 degrees. It would sail, askew, with the rider turned 11 degrees from the
  hull, beside stone piers, and it would ship a known fault. I judged that worse than handing this back plainly.

## UNVERIFIED
- **Everything seen or played.** The skiff has never been rendered, floated, boarded or steered here. Whether it reads as a boat under the bridge, and
  whether the bridge's stays, rails or stair crowd it visually, is the owner's to judge.
- Boarding: the `Mount` reach box extends 1.35 m from the hull's centre line, where the water is 0.37 m (WALK). That a player standing there gets the
  prompt was not run.
- The first frames: the hull is placed at its float line from the heightfield; that it settles and does not drift before anyone boards was not run.
- Stepping off: `_landing` probes 2.35 m to each side, which at the mooring is the dry bank. Not run.
- Passing the stone bridges' piers, as stated. The steering fault and the 450 m free are **ran**, but in scratch harnesses, not in the level.
- No tree, grass or dressing placement near the mooring was checked.
- `test_w22_stream.gd` reports `rebuild_mismatches=0` with the prop in (quick run `r_one2` and the full run). That is a headless build and free of a
  boat that never moved.

## How it was run
Everything through `scratchpad/s0/run.ps1`, one process at a time. Scratch scripts in `scratchpad/s0/` (outside the repo): `prof.gd` (profiles and
ring sweeps), `river.gd`, `bank.gd`, `far.gd`, `span.gd`, `seek.gd`, `seek2.gd`, `prop2.gd`, `moor.gd`, and `yaw.gd`, `free.gd`, `seek3.gd`, and `one_r.gd` (the previous
builder's loop; 27 site, river, boat, stream and terrain test files, **212 pass / 0 fail**, tags `r_one2` and, on the final tree, `r_one3`). `tools/site_check.gd` three times,
`tools/ground_report.gd` three times. Two full suite runs: `s0r1` (579 / 3, withdrawn placement) and `s0r2` (final).

# S0-R2: the skiff steers, and a hull freed under its rider is a swim
**Result: `PASS 584 / FAIL 0`, 0 script errors, run tag `s0r3`, on the final tree** (70 result lines summing to 584; stderr 138 lines, same as `s0w4`) (582 + the 2 new tests; the one full run of this task).
Authorised by the lead: `boat.gd` and `player_controller.gd`. Files changed: `scripts/systems/boat.gd` (+29 lines, now 416),
`scripts/systems/player_controller.gd` (+23, now 538), `tests/test_w22_boat.gd` (+2 tests, 299 lines), and the `_comment` on `crossing_hanging`
(it said "not yet steerable"). `Settlements` and the streaming radii are untouched. The mooring is where it was: (106.40, -290.40). No git was run.

## 1. The steering fault (`boat.gd`)
`drive` now calls a new `turn(wish, delta)`, which eases the hull's **world** yaw toward the wish and writes back that yaw less the parent's.
`world_yaw()` is public; `player_controller.gd` copies it onto the rider in place of the hull's local `rotation.y`.
**One departure from the two lines I proposed, and why:** I did not write `global_rotation.y`. The test runner has no tree, where reading or setting a
global transform is an error, so the literal fix could not have been tested by the suite at all. Instead `_hull_transform()` out of a tree now
multiplies the parents' transforms by hand (in a tree it is `global_transform`, as before), and `world_yaw`, `heading` and `seat_position` all read
it. In a tree it is the same arithmetic as `global_rotation.y`. A boat with no parent behaves exactly as it did.
- **In the tree, ran** (scratch `yaw.gd`, the real `Boat.drive`, tag `r_yaw2`): parent yaw 0, 11.1 and 165.8, wishes west and south: **0.0 deg off the
  wish in all six**. Before the fix the same script read 0.0, 11.1 and 120-121.

## 2. The test that should have caught it
`test_the_hull_turns_to_the_world_direction_asked_under_a_turned_parent`: a boat under a `Node3D` carrying the hanging bridge's real transform
(yaw 165.8) and the prop's real local transform. It asserts the world yaw, the heading (bow downstream) and the seat are all carried by the site, then
runs `drive`'s own turn loop for ten seconds on four wishes and asserts the hull settles **within 0.5 deg** of each, under 165.8 and under 0.
**Controls, in the test:** the old local-yaw rule, run through the same loop, is within 0.5 deg under an unturned parent (which is why a test that only
ever used one could not fail), over 100 deg off under the bridge, and off by exactly 11.1 under `crossing_riverend`'s 11.1.
**Seen to fail without the fix** (ran, tag `r_mutA`: `turn` put back to the old rule, then restored and `cmp`'d): the test fails on all four wishes,
"120.22 / 121.10 / 120.12 / 121.16 deg off", and the other 9 tests in the file pass. With the fix: 10 / 10.
**Every other boat assertion still passes with the fix in, unedited:** the 8 tests that were in `test_w22_boat.gd` are untouched and green, as are
`test_w22_swim.gd` (12), `test_player.gd` (8), `test_player_jump.gd` (8), `test_player_animator.gd` (12) and `test_stamina.gd` (11) (tag `r_b2`).
Nothing went red from the change, so there was nothing to adjust.
A limit of this test, plainly: it calls `turn`, not `drive`, because `drive` goes on to `move_and_slide`, which needs a tree. `drive`'s one-line
call of `turn` is covered only by the scratch run above.

## 3. A hull freed under its rider
`PlayerController._check_boat()` runs first in `_physics_process`. If the rider is aboard and the hull is freed, queued to be freed, or out of the
tree while the rider is still in it, the rider is un-boarded **where they are**: `_boat` cleared, velocity zeroed, fall and jump state reset,
`disembarked` emitted once. Nothing is pinned to the dead hull. From that frame they are an ordinary body, so over the river they drop the 0.15 m from
the seat to the surface and the existing water rule makes it a swim.
A new `_aboard` flag carries "was aboard", because **a freed hull compares equal to null**: `_boat != null` was already false after a free. So the old
code did not crash on that line -- it silently stopped pinning, never emitted `disembarked`, and left whatever listens to it believing the rider was
still aboard. That is what mutation B below shows, and it corrects my earlier guess that this might error every frame.
`test_a_hull_freed_under_its_rider_puts_them_overboard_swimming`: board, **control** (a live hull is not lost; still aboard; nothing announced), free
the hull, then: the check fires, not aboard, not afloat, `current_boat()` null, `disembarked` once, body left at the seat, the check quiet afterwards;
then 2.4 m of water (the river's depth) reads SWIM, not drowning, full health; and the same player can board another hull.
**Seen to fail without the guard** (ran, tag `r_mutB`, guard disabled then restored and `cmp`'d): fails on "noticed on the next frame" and
"announced once (expected [\"left\"], got [])".

## What the rider does now when the hull is freed
Sail past about (-320, -210), the river's last ~80 m at the western end: the bridge's site is freed, the skiff with it, and on the next physics
frame the rider is in the water beside where the seat was, swimming, at full health, with the HUD and animator told they stepped off. The banks there
are 14-15 m either side of the centre line. Walk back within 370 m of the hanging bridge and the skiff is at its mooring again.

## UNVERIFIED
- **Still nothing seen or played.** Steering feel, the rider's facing on the seat, and the overboard moment have not been run with the real player,
  physics or a window. The 0.15 m drop and the swim are the water rule applied to a depth, not a simulated fall.
- The "out of the tree while the rider is in it" branch (the frame between `remove_child` and the free) is read, not tested: the runner has no tree.
- `_check_boat` un-boards without asking the boat to `leave()`, since there is no boat to ask; a hull that was only *removed* from the tree and later
  re-added would still think it had a rider. Nothing does that today.
- Everything listed as unverified in S0-R above still stands, except the steering fault and the crash question, which are closed as described.
