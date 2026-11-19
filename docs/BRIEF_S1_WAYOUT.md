# Brief S1-W — a way out of the Vale

Written 19 November 2026 by the lead. **The single most valuable task in the roadmap**, because
everything W22 built — the sea, the three islands, the boat on open water — is behind a wall with no
door, and nothing downstream is reachable until there is one.

## The wall, measured

`data/areas/vale.json` `ridge`: `inner_radius` 410, `outer_radius` 520, `height` 95, `wobble` 30.
Measured on 120 bearings at 9 m steps, from the Vale floor up the **inner** face:

- **0 of 120 bearings have a climb of 45° or less** (the player's `floor_max_angle`).
- Gentlest 49.2°, median 59°. Lowest crest anywhere on the ring: 90 m.
- `cuts` contains only the two river channels. There is **no pass, gate or notch**.

The river does not help: it runs x +362 → −350 and never reaches the ridge.

## The opportunity nobody noticed

Along the **south-west diagonal** (x = z, both negative), ground height by radius from the origin:

| r | 380 | 400 | 420 | 480 | 520 | 560 | 600 | 640 | 660 | 720 |
|---|---|---|---|---|---|---|---|---|---|---|
| y | ~−7 | **−7.2** | +5.2 | +62 | +94 | +92 | +27 | **−9.2** | −17 | −2.8 |

**The Vale floor at r 400 is −7.2 m, and the sea is at −12.** They are **five metres apart**. The
ridge is not a hill the player must climb — it is a 95 m wall standing between two places that are
already at nearly the same height. A route through it is close to level; only a route *over* it is a
mountaineering problem. That is why a gorge beats a stair.

And it comes out in the right place: the `causeway_shelf` crest runs (−454.7, −454.7) → (−584.8,
−584.8) with three 22 m `causeway_stack` pillars standing ~10 m clear of the water. **Walk out of the
gorge and the broken causeway to the Farrow is in front of you.**

## Why this breaks no test — verify this first, do not assume it

`tests/test_w22_islands.gd::test_the_vale_inside_its_ridge_is_byte_identical` compares **every** point
within radius 520 against a legacy heightfield, with exact `==` on height *and* slope. A deliberate
gorge is a real change to that region, so this looks fatal. It is not:

`_legacy_data()` erases only `sea_level`, `seabed` and `islands`, and filters `crests` to those with a
point inside the ridge. **It does not touch `cuts`.** So a gorge authored as a `cuts` entry — or as a
negative crest with a point inside the ridge — is present in *both* heightfields, and the comparison
still holds. The test goes on proving what it was written to prove: that adding the sea disturbed
nothing. **Confirm this empirically before building anything.** If it turns out false, stop and tell
me; do not edit that test to fit.

Legacy also sets `size` to 1024, so keep the gorge's authored points inside ±512 (r ≤ 720 on this
diagonal). Past r 520 nothing is compared anyway.

## The one real unknown: which layer actually carves

Layers compose in this order: **noise → valley channel → pond basin → ridge → plateaus**, with crests
and the sea layer after. So:

- If **`cuts` compose before the ridge**, the ridge is re-added on top and your gorge is filled in.
  This approach fails and you must say so.
- **Negative crests are known to carve after the fact** — `farrow_lagoon` is one ("a negative crest,
  as the old river bed was", −23 on a 10 m floor), and crest `height` is additive.

**Settle this with a measurement first**, before authoring the real thing: put one test cut and one
test negative crest across the ridge, sample the result, and report which actually lowers it. Then
build with whichever works. Do not guess from reading the code alone — sample the heightfield.

## What to build

A walkable gorge from the Vale floor, through the ridge, to water the player can wade into, on the
south-west diagonal.

- **Every step ≤ 45°**, verified with `tools/ground_report.gd` against the real heightfield.
- Keep it narrow — a slot with near-vertical walls reads as a gorge and keeps the ridge reading as a
  wall everywhere else. It should feel like a cut through a mountain, not a missing section of it.
- It must be **findable**: coming up the Vale's south-west side, the opening should be visible rather
  than something the player walks past. Say in your report how you expect it to read, and admit that
  you cannot see it.
- **Do not move the skiff** and do not touch anything else. The mooring and the coast are the next
  task, not this one.

## Exit

`PASS n / FAIL 0` with the island, terrain and map tests all green · a route table from the Vale floor
to the waterline with the slope of every step · the gorge's data rows quoted in the report.

**If the measurement says neither cuts nor negative crests carve the ridge, that is a complete and
useful result. Hand it back and I will choose a different approach.**
