# Dev Souls roadmap — from one valley to a world worth crossing

Written 18 November 2026. A plan only: no code was changed to write it. It builds on
[`PLAN_W22.md`](PLAN_W22.md) (the 2 km world) and the task board in [`TASKS.md`](TASKS.md); it does
not replace them. Every size and time figure below is an **estimate** until measured.

## Where the game actually is

| | State |
|---|---|
| **Published (GitHub, W21)** | The Ashen Vale, 523 tests passing, Windows build 526 MB, 268 MB of CC0 art |
| **On disk, not committed (W22 Wave 1)** | Terrain + content streaming, a 2048 m heightfield with three islands and a sea, wade/swim/drown, a boat. **Last run: 570 pass / 7 fail.** Three of four fix-ups were cut off by the rate limit |
| **Seen by the owner** | The 9 November recording was made about an hour after the W22 files were written, so it may have run that code — but it never left the Vale. **The sea, the islands, swimming and the boat have not knowingly been played or looked at** |

So the islands, the sea, swimming and the boat exist as code and tests, not yet as something played.

## The honest ceiling

With CC0 art and no artist, "closer to Elden Ring" means **lighting, atmosphere, density and world
design** — not asset fidelity. That is still a large gain, and most of it costs **no disk at all**,
because this world is generated. Disk buys three things only: sharper textures where the camera
gets close, animated creature and NPC models, and audio.

## Decision needed: the size budget

`AGENTS.md` caps the project at 5 GB on disk and the shipped game at 1.5 GB. The owner has now
offered 5–7 GB more. **That changes a hard rule and should be recorded as a decision, not assumed.**
Proposed: shipped game ≤ 3 GB, project ≤ 10 GB. Estimated spend if every sprint below lands:

| Item | Estimate |
|---|---|
| Today's build | 0.53 GB |
| Selective 2K/4K textures (ground, castle stone, bark) | +0.4–0.8 GB |
| Creature + NPC models with animations | +0.2–0.4 GB |
| Audio (ambience, footsteps, combat, music, compressed) | +0.2–0.5 GB |
| Island-specific props and ground sets | +0.2–0.4 GB |
| **Likely shipped total** | **~1.5–2.7 GB** |

The game does not need 5 GB to look much better. Asking for less is the stronger plan.

## Sprints

Each sprint is sized for **two builders at a time** — three or four in parallel hit the 5-hour
limit twice and left work half-fixed. Each has exit criteria and a cut order.

### Sprint 0 — Land what is already written *(not new features)*
**Re-scoped 19 November against a measured baseline — see [`BRIEF_S0.md`](BRIEF_S0.md).** The suite
reads **575 pass / 3 fail / 0 script errors**, not the 570 / 7 written here on the 18th. Two items
below were already finished by the builders the rate limit cut off:

- ~~The **shared-pieces bug**~~ — **fixed.** `test_w22_stream.gd` passes 14 / 14 with both negative
  controls, and the map sweep reports 0 rebuild mismatches over 2,366 builds and 1,937 frees.
- ~~Make the **`LOAD` timing line** print~~ — **it prints.** Measured at 2048 m **headless**: 6.2 s,
  of which 3,903 ms is `startup`. Measured again **with a real renderer**, which is what the owner
  actually waits through: **~11.4 s, of which 6.5–7.9 s is `startup`** — engine boot, autoloads and
  the fixed scenes, which streaming does not touch. Use the renderer figure for planning; the
  headless one leaves out every GPU upload. (The systems' own 2,328 ms was measured before the sea
  row was added, and `build_area` now builds a second heightfield, so that figure is a floor.) The streamed systems total 2,328 ms: `settlements` 643, `dressing` 594
  (561 of it a dozen glTF loads), `forest` 433, `keepout` 250. Residency at the spawn is 14,705 of
  17,180 nodes. **So Sprint 1's load work aims at `startup`, not at the systems.**
- The three remaining failures are all water: two are orphans of W22 removing the drown volumes (a
  `drain()` that no longer frees two nodes; a `get_node("Drown_river")` that is null), and one is the
  stamina-regen test sitting exactly on its 0.6 s delay boundary.

**Three items added, because without them this sprint cannot meet its own exit criterion.** Inspection
of the data files found the new world is not reachable or even wet:
- **The sea has no surface.** `waters` in `vale.json` lists only `river` and `river_wide`; the
  `kind: "sea"` row PLAN_W22 §3 called for was never added, so 2 km of sub-sea-level terrain is a dry
  pit. One data row.
- **The skiff is placed nowhere.** The code, the scene and the tests exist; nothing references them.
- **The coast cannot be walked down anywhere.** Sampled on 120 bearings, the worst slope near the
  waterline is **62.4°-77.7°** on every one, against a `floor_max_angle` of 45°. A descent has to be
  authored — in the south-west causeway corridor, which is already cut and already falls to the
  waterline. **This one may slip to Sprint 1**, and if it does it will be said plainly rather than
  half-built.

- **Exit:** suite green, 0 script errors, load time written down, committed, build exported.
  **Then the owner plays it** — first sight of the sea, swimming and the boat.

### Sprint 1 — The way out is the river *(revised 20 November to the owner's design)*

The owner's instruction, and it is a better idea than the one it replaces: **the ring of hills is low
in one place and water flows through it.** The Vale's river does not stop — it runs out through that
gap to the sea, and that gap is the way to the islands. Keep the islands themselves separate and
untouched; what changes is that there is now a way to reach them.

Why this beats the dry gorge that was half-built (`wayout*` in `vale.json`, uncommitted):

- **It explains itself.** A player who sees a river leaving a valley knows where it goes. A dry slot
  cut through a mountain needs a reason, and we had none.
- **It makes the skiff the point.** The channel is water, so the boat stops being a curiosity on a
  river and becomes how you leave. Swimming it should be possible and costly; sailing it should be
  the good answer. That is a reward for finding the boat, not a tax for missing it.
- **It is a secret, honestly.** A gap where water leaves is hidden by the hills around it rather than
  by an invisible wall. Nothing need be signposted.
- **It costs no new system.** Rivers, wade/swim/drown, the boat and terrain cuts all exist and are
  tested. This is data plus a channel, not a feature.

**S1-W — the river mouth.** Lower the ridge where the river already runs west and carry the channel
through it to the sea. **It must be survivable on foot**: a continuous swim longer than one stamina
gauge (about 96 m) is a drowning, so the channel needs wadeable shallows or banks to rest on, and the
report must say how long the worst unbroken swim is. Sailable end to end for the skiff.

**S1-N — night, and a light to carry.** The owner cannot see at night. Two parts: **moonlight**, so an
unlit night is navigable rather than black, and a **torch the player holds**, which is the Souls-like
answer and also the first real use for the fire that is already in the game. This is the one item here
that is not about the sea, and it is the one he asked for twice.

**S1-C — the coast and the mooring.** Move the skiff from its river berth to the mouth, where it is
found on the way out. Sea rendering and fog retuned for a sea horizon.

**Exit:** leave the Vale by water, reach at least one island, and come back. **Cut first:** the fog
and sea-rendering polish in S1-C; the route matters more than how it looks.

**Still true, and now visible in the 19 November recording:** the ridge's inner face reads as a vast
bare brown slope with no rock, no detail and grass stopping dead at its foot. That is a Sprint 4 look
problem, but it is the first thing the eye lands on when you walk to the edge of the world.

### Sprint 2 — Things to find *(PLAN_W22 Wave 3)*
**Status 27 November: paused by the owner after S2-A.** Done: ladders (`b622396`) and the lore plan
(`docs/LORE_S2.md`, ten questions waiting on the owner). Next when resumed: S2-K, the Keel, per
`docs/BRIEF_S2.md`. Sprint 1 closed first: river mouth `2fdc9ea`, moorings `01eb707`, rest rocks `2977313`.

- The Farrow's **rock-walled drowned village**, its wells and the **catacomb** beneath (terrain
  holes already work — the crypt proves it).
- The Keel's **small castle** on the crown and the **treehouse** you climb in the wood on its
  shoulder — which needs **ladders** (W9-T2, long READY).
- Secret routes: the sea cave under the Farrow, the tunnel from the Vale's east cliff to the Spine.
- Hidden items and the lore that chains one discovery to the next.
- More **castles and crossings**, reusing the 65 existing layouts: a ruined keep per island, and
  bridges between the Spine's stacks.
- **Traps** (W7-02): a floor that gives, a sluice that floods.
- **Exit:** each island has one intended route, one secret route and one thing worth the trip.
  **Cut first:** traps, then the tunnel.

### Sprint 3 — Things that fight back
Combat, health and wolf AI already exist, and deer and a pig already roam. This sprint is **new
kinds on existing systems**, not a new system.
- 3–4 enemy kinds with distinct behaviour: a slow heavy guard for the castles, a fast pack hunter
  for the woods, something that waits in water for swimmers, a ranged one for the causeway.
- One **boss-like encounter** per island, guarding what is hidden there.
- More **passive wildlife** on the same wander AI the deer use: birds on the stacks, goats on the
  Keel, fish in the shallows.
- Placement as data, streamed like everything else; lock-on targeting; hit reactions and stagger.
- **Exit:** a fight on every island that can be lost. **Cut first:** the water enemy.

### Sprint 4 — The look
Taken from what the 9 November frames still show wrong:
- **Forest floors and interiors go near-black** — fill light, tuned SDFGI, light where fire is not
  (W9-F2).
- **The player still reads as a dark silhouette** — rim and fill light on the character.
- **Sky and distance are flat grey** — stronger cloud shapes, sun shafts, layered distance haze.
- Water worth looking at: reflections, shore foam, depth colour.
- Selective high-resolution textures (the main disk spend); wind in the trees, not only the grass.
- **Exit:** the owner compares a fresh recording against the 9 November one. Only his eyes decide.

### Sprint 5 — Feel and physics
The engine is already Jolt. Every movement and combat number is still a first guess (O-1).
- Tune movement, dodge, swim and boat from the owner's play notes.
- Physical props: things that topple, break and float; ragdoll on death; boat wake and bob.
- Camera polish: collision, vista moments at the three best views.
- **Exit:** the owner signs off the feel numbers. **Cut first:** breakables.

### Sprint 6 — Sound and people *(blocked until the owner acts)*
- **Audio** — the largest missing piece of feel, and there is not one sound in the game. Blocked on
  a free Freesound API key (O-2). Fallback needing no key: Kenney's CC0 audio packs, already an
  allowed source — thinner, but enough for footsteps, impacts and UI.
- The **13 named NPCs** and the living village (W10 brief is already written). Blocked on signing
  off the design document (O-3).

### Running alongside — debt that will bite if ignored
- **At least twelve scripts are over the project's own 300-line rule**; `forest.gd` is 933. Split them,
  starting with a `TerrainStreamer` and a forest streaming file. Sprint 0 added to the list rather than
  shortening it, and the two it added have named shapes, so they are the cheapest to do:
  - `water.gd` **572 lines** (488 before Sprint 0) — its static mesh builders (`ribbon`, `disc`, `walk`)
    are pure functions and would lift out whole.
  - `tests/test_w21_bridges.gd` **392 lines** (317 before) — its two water tests and the river-census
    helpers want a `tests/test_w21_river_sheet.gd`.
  - `player_controller.gd` **515 lines** (297 before W22) — W22-D said it plainly: the water and boat
    frame wants its own node.
- **The sea's shader discard is unverified on a real driver** (D-050). Nothing compiles a shader
  headless, so a GLSL typo would pass all 582 tests — and because the river shares that shader, a
  failure means *no water draws at all*. First thing to look at in any export: does water appear.
- Grass re-thinning cost (W8-G3) and photoscan prop density (D-013) are still open.

## Left over from earlier requests

| Asked for | Where it is now |
|---|---|
| A bridge at "this exact location" (3 Nov video) | **Waiting on the owner** to name or mark the spot |
| More islands, sea, secret routes, boat | Code written (W22), lands in Sprints 0–2 |
| Tunnels, catacombs, wells, small castle, rock village, treehouse | Sprint 2 |
| More animals and enemies | Sprint 3 |
| Area cameras / vistas | Sprint 5 |
| Areas 2 and 3 (Wood, Barrens) | **Open decision for the owner** — become island biomes in the one world (a wooded island, a sand island), or stay separate levels as first designed |

## Only the owner can do these

1. **Play W21 and then W22** and say what is wrong — more valuable than any sprint.
2. **Freesound API key** (O-2) — unblocks all audio.
3. **Sign off the design document** (O-3) — unblocks NPCs and story.
4. **Choose a code licence** — the public repository currently has none.
5. **Decide the Wood and the Barrens**: island biomes in this world, or separate levels.
6. **Name the bridge location**, approve the size budget, and supply a game icon (O-4).

## Order, and why

**0 → 1 → 2 → 3**, with 4 and 5 fed by the owner's recordings after each, and 6 whenever its
blockers clear. Sprint 0 first because everything else stands on work that is not yet green.
Reachability before content, because content nobody can reach is wasted. Enemies after places,
because an enemy needs somewhere to guard.
