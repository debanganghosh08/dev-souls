# Sprint 2 — Things to find (plan, 27 November 2026)

Exit, from the roadmap: **each island has one intended route, one secret route and one thing worth the
trip.** Sprint 1 had to close first, because content nobody can reach is wasted: the river mouth landed
as `2fdc9ea`, and S1-C (boats that can leave the Vale, a mooring at the mouth, the routes measured)
runs before anything here.

## What the owner can expect in the game

| Island | Intended route | Secret route | Worth the trip |
|---|---|---|---|
| **The Keel** (S) | The skiff, from the river mouth, to the shoulder; **ladders** up the stack to the crown | Swim it, if stamina holds (rest rocks if the measured swim needs them) | A **small ruined castle** on the crown, and a **treehouse** in the wood on its shoulder, with a hidden item in each |
| **The Farrow** (NW) | The **broken causeway** to the rim's one gate | A **sea cave** through the rim's cliff, entered from the water | The **drowned village** in the rock bowl, its **wells**, and the **catacomb** beneath, entered down a well |
| **The Spine** (E) | Swim or sail along the reef | A walk along **bridges between the stacks** to the far end | A **wreck** on the reef, with the hidden item that the lore points to |

Plus: **lore that chains the islands** (a stone on each points at the next), the new places named on the
map, and every island on `places.json`.

## Order of work, one builder at a time

| ID | Task | Why here |
|---|---|---|
| S2-A | **Ladders**: a kit piece and a climb verb in its own script | The Keel's way up, the treehouse and the well descent all need it |
| S2-K | **The Keel** end to end: crown, ladders up the stack, castle, the shoulder wood and treehouse | Boat-only island; proves the whole chain first |
| S2-F | **The Farrow**: village in the bowl, wells, catacomb under a terrain hole, the sea cave | The largest; reuses the crypt and Hearth hole patterns |
| S2-S | **The Spine**: stack bridges, the wreck | Smallest; reuses crossings |
| S2-L | **Lore and hidden items**, `places.json`, map names | Chains the three once they exist |
| S2-T | **Traps**: a catacomb floor that gives | Cut first if time runs short |
| — | The tunnel from the Vale's east cliff to the Spine | Cut second; the Spine already has two routes |

## How quality is held (unchanged from Sprints 0 and 1)

- One Fable builder at a time; one Godot process, headless, BelowNormal, 4 of 20 cores.
- Builders never run git and never edit an existing test; the lead commits each task by explicit path
  after a full suite at 0 fail.
- The Vale is the regression test: no island work may move a height inside the 520 m ridge or a site.
- One real-renderer run before the export (nothing compiles shaders headless), then a fresh export, so
  the build the owner plays is never older than the code.
