# Brief S0 — land W22 Wave 1 and make the water real

Written 19 November 2026 by the lead (Opus 5). Sprint 0 of [`ROADMAP.md`](ROADMAP.md).
**No new systems.** Every task below finishes work already written, or adds a row to a data file.

## Why this sprint exists

`builds/windows/DevSouls.exe` is dated **4 Nov 19:59**. Every W22 file is dated **9 Nov 21:30–21:50**.
The owner has now twice played a build that predates the work. Sprint 0 ends with an export, and the
export is a deliverable, not a formality.

## What the lead measured before briefing (facts, not guesses)

- `data/areas/vale.json` `waters` holds **`river` and `river_wide` only**. There is **no `kind: "sea"`
  row**, so `Water` builds no sea surface: `stats()["sea"]` is false and the 2 km of terrain below
  −12 m is a dry pit. PLAN_W22 §3 called for that row; it was never added.
- The **skiff is placed nowhere**. `boat.gd`, `boat.tscn` and `data/boat.json` exist and are tested;
  no site, prop or scene references them.
- **The coast cannot be walked down anywhere.** Sampling the real heightfield on 120 bearings, the
  worst slope within 70 m of the waterline is **62.4°–77.7°** on every single bearing. The player's
  `floor_max_angle` is 45°. There is no gentle sector to find; a route has to be authored.
- The **river never reaches the sea** — it runs x +362 → −350, inside a ridge of radius ~520.
- The **south-west causeway corridor is already cut** and already falls to the waterline:
  r 520 → 640 reads +93.8, +94.1, +92.4, +62.1, +27.3, +11.7, **−9.2**. Past it the broken causeway
  continues (submerged `causeway_shelf`, +7 on a −24 floor, with three 22 m `causeway_stack` pillars
  standing ~10 m clear of the water). **This is where the descent goes.** The hard part is r 560→600,
  which falls 92 → 27 m over 40 m.

## Rules for every task

1. **One task at a time, one Godot process at a time.** Run only through
   `scratchpad/s0/run.ps1` (headless, BelowNormal, 6 of 20 cores). It refuses to start a second
   process. The owner is working in other codebases; a capped slow run beats a fast one.
2. **Headless only.** No editor, no game window, no visual capture. `--headless` initialises no
   renderer, so these runs must not touch the GPU.
3. **Never weaken a test to make it pass.** AGENTS.md lines 58–59: a test you did not write failing
   is you having broken something. Every re-expressed assertion **keeps its negative control** — the
   control is the only thing proving the assertion can fail.
4. **No `git add -A`, no commits.** The lead commits, by explicit path. Untracked map leftovers sit
   in this public repo.
5. Report in `docs/reports/S0-<x>.md`: what ran, the output, what is still unverified.

## Baseline, measured 19 Nov (not assumed)

`run.ps1 -Tag baseline --script tests/run_tests.gd`, exit 0:

**PASS 575 / FAIL 3 / 0 script errors.** Every line on stderr comes from a test that deliberately
feeds bad data (a corrupt save, a garbage config, a missing lore key). The ten-day-old "570 / 7 with
a script error" figure is dead; **two planned tasks were already finished** by the cut-off builders:

- **S0-A is green.** `test_w22_stream.gd` passes 14 / 14, including the shared-pieces check and both
  its negative controls, and the map sweep reports `rebuild_mismatches=0` over 2,366 builds and
  1,937 frees. The 49-vs-67 fault is fixed. *Not re-opened; watched.*
- **S0-B is green.** The `LOAD` line prints. Real numbers at 2048 m, in milliseconds:

  | startup | terrain | keepout | wet | settlements | forest | dressing | grass | **systems total** |
  |---|---|---|---|---|---|---|---|---|
  | **3903** | 177 | 250 | 136 | 643 | 433 | 594 | 95 | **2328** |

  So load is **~6.2 s**, and **63 % of it is `startup`** — engine boot, autoloads and the fixed
  scenes, none of which streaming touches. Inside the streamed systems the costs are `dressing_mesh`
  561 (a dozen glTF `load()`s), `settlements` 643, `forest_mesh` 253. Residency at the spawn:
  14,705 of 17,180 nodes, 1,899 of 5,425 trees. Streaming saves 14 % at the Vale's centre and earns
  its keep at the edges, exactly as W22-B predicted. **No optimisation this sprint** — it is written
  down so Sprint 1 aims at `startup`, not at the systems.

### The three real failures

| Test | Says | Actually |
|---|---|---|
| `test_w10_village.gd::test_water_builds_a_surface_and_something_to_drown_in` | `drain()` returned 1, expected 2 | Draining used to free two nodes: a surface **and** a drown `Area3D`. The drowning is no longer a node, so the count fell to 1. The water does still go. |
| `test_w21_bridges.gd::test_the_water_takes_you_at_the_knee_not_on_the_bank` | "the river drowns" | `get_node("Drown_river")` is null. Was the suite's script error; `assert_not_null` now catches it first. |
| `test_w22_swim.gd::test_stamina_drains_only_while_swimming_and_recovers_on_land` | "the ordinary regen delay still applies ashore" | Ticks **exactly** `regen_delay` (0.6 s) and expects no regen. A knife-edge: whether the delay is `>` or `>=`. Either the test is on the boundary or a wade frame fails to re-arm the delay. |

## Tasks

### S0-W — the water story *(one builder: data + tests)*

**First** add the sea, **then** make every water test honest about the world that now has one. In that
order: adding the sea moves the counts the tests pin, and fixing them twice is waste.

1. Add `{"name": "sea", "kind": "sea", "level": -12.0}` to `waters` in `data/areas/vale.json`,
   matching the heightfield's `sea_level`. Verify: `stats()["sea"]` true; the plane follows the
   player; `surface_level_at` returns −12 past the coast; and the **river still wins** where it runs
   out over the sea (`water.gd` takes the highest surface).
2. `test_w10_village.gd` — re-express against what draining now means. The intent is *"draining takes
   the water away and the drowning with it"*. Assert the surface is gone **and** that the depth query
   reports no water there any more (the `Body` went inactive) — not a node count. **Keep a control
   that fails if draining left the water queryable**, which is the actual lie this guards against.
3. `test_w21_bridges.gd` — the intent is a geometry control: *standing on a bank an ankle above the
   water must not drown you.* Re-express against the bands: on the bank, `Water.depth_at` stays
   inside WALK (< 0.5 m). **Keep a control that fails if the bands were wrong** — a point in the
   channel must read SWIM. Re-derive any pinned `stats()["volumes"]`, do not nudge it.
4. `test_w22_swim.gd` — **read `stamina.gd` and find out which it is** before touching the test. If
   the delay is `>=` and the test sits on the boundary, move the tick off the knife-edge (assert the
   hold just under the delay, the refill past it) and say so. If a wading frame genuinely fails to
   re-arm the delay, **that is a code bug — fix the code, not the test.** Do not delete the
   assertion; it is the one that proves a swim is paid back on land.

**Exit: suite green, 0 script errors, and no assertion left without a control that can fail it.**

### S0-R — reach the water *(one builder, after S0-W: data)*

The coast cannot be walked down **anywhere** — 62.4° to 77.7° on all 120 bearings measured, against a
`floor_max_angle` of 45°. So:

1. **A way down, in the south-west causeway corridor**, which is already cut and already falls to the
   waterline. Verify with `tools/ground_report.gd --grid` / `--at` against the real heightfield, never
   an estimate. Pattern: a chain of short shelf crests at falling heights, as `causeway_shelf` (+7)
   and `keel_shoulder` (+20) already do — crest `height` is **additive** over base ground, so a
   switchback is several short crests stepping down. Every crest **wholly outside radius 526**, or
   `test_w22_islands.gd`'s byte-identical Vale breaks.
   **Exit: a continuous route from the Vale floor to water you can wade into, no step over 45°.**
   **If two rounds of ground_report do not produce that, stop and hand it back.** It moves to
   Sprint 1 and the lead says so plainly. Do not ship a route with a 60° step in it.
2. **Moor the skiff** at the foot of that route — a **prop on a shore site**, schema already in place
   (`data/sites/vale_fellwood.json`: `props: [{scene, at, yaw, set}]`), no new system. It needs
   ≥ 0.7 m of water under it (`boat.gd` refuses to beach), ground beside it the player can stand on,
   and to stay off the keep-out masks.

## Sprint exit

Suite green · 0 script errors · `LOAD` numbers written down · a commit by explicit path · a fresh
export whose timestamps are newer than every source file · then the owner plays it.
