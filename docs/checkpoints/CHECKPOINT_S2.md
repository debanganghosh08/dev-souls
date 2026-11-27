# Sprint 2 checkpoint (27 Nov 2026, paused by the owner)

Main is green at f43caae (suite 663 / 0). Nothing pushed.

## Done
- 17bd2b1 S2-K0: island sites allowed (tests)
- 306fef5 S2-K1: Keel ladders, shoulder to crown
- e2a8fb5 S2-K2: Keel fort, Tally Wood and Perch, keel_landing berth
- f43caae S2-F1: Farrow causeway (broken last span), gate, Farrowdeep, Nine Wells, farrow_landing berth

## Next, in order
1. **S2-F2 groundwork (lead).** Apply `S2-F2-open-well-hole.patch` (`git apply`). It adds the shaft hole
   (-702, -702, 4, 4) under farrow_open_well and teaches test_terrain_holes about it. One pin must then change
   with it: `test_s2f_village.gd` `test_the_open_well_has_a_lid_no_hole...` asserts "no terrain hole yet"; flip it
   to "the hole exists and lies within the 12 m clear square". Then run the suite to 0 fail and commit.
2. **S2-F2 (builder).** The catacomb down the open well: floor the snapped hole and ladder down the shaft.
   The sea cave through the NW rim into the lagoon is a terrain cut, so the builder proposes a candidate
   and the lead applies it.
3. S2-S Spine (bridges between stacks, wreck; berth via `more_keys` + `spine_moorings`), S2-L lore/items
   (defaults for the 10 questions as told to the owner), S2-T trap, then a real-renderer run and a fresh export.

## Notes for the owner to judge
Keel trees cost up to 0.4 s on first stream-in (a possible hitch); the Vale watchtowers' stair foot may be
unreachable (found in the Keel lamp tower, untested in the Vale); E on a ladder landing re-grabs the flight just
climbed. Nothing in Sprint 2 has been seen rendered yet.
