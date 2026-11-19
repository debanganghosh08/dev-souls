# Decisions log (newest last). The owner can overturn any of these — say so and the lead updates it.

**D-001 (2026-10-10) Art direction: realistic-leaning dark fantasy.** PBR photoscanned textures and props
(Poly Haven, ambientCG), real-proportion humans (Quaternius Universal Base Characters + Universal Animation
Library), heavy fog and per-area grading. No low-poly or cartoon packs for anything the player sees up close.
Why: the owner rejected the toy-like look of the web game and wants an Elden-Ring mood.

**D-002 (2026-10-10) Trees: procedural generator in Godot** (trunk mesh + bark PBR + alpha twig cards cut from
Poly Haven twig atlases, 3–4 archetypes per area, LOD + MultiMesh). It is the approach proven in
`../souls-portfolio` (`src/game/engine/treegen.ts`). Built by the lead in the area milestones. Blender Sapling stays
the fallback for one or two hero trees (Hollow Mother).

**D-003 (2026-10-10) Animals limited to CC0 rigs that exist.** Deer, boar (pig re-skinned), horse, dog/wolf, frog;
crow/owl/vulture = re-skinned pigeon rig. Rat, lizard, scorpion, goat dropped (only CC-BY models exist). Hostile
roles go to wolves, wild dogs and **the Hollowed** — human enemies on the player's rig with Universal Animation
Library attack clips (no extra assets, more souls-like).

**D-004 (2026-10-10) Research reports are leads, not proof.** Every downloaded file is re-checked by the download
script (page licence string must say CC0, size and magic bytes checked) before import, and listed in `CREDITS.md`.

**D-005 (2026-10-10) GitHub = private backup of the project's essence only.** Repo
`github.com/debanganghosh08/dev-souls` (private) holds code, scenes, data, docs, scripts — **no assets or binaries**
(models, textures, audio, builds). Assets are rebuilt from the verified ID lists by the download script. Only the
lead pushes, only reviewed work on `main`, after each merge. Not used for hosting.

**D-006 (2026-10-23) Candle shrines are respawn points.** One per area, lit by the player, becomes the respawn
point via `Game.set_respawn()`. The spawn grave is the default until the first is lit. Why: the owner never
answered the open question and it blocked the respawn code; walking ~1 km back after every trap death is the
classic reason players quit. The owner can revert to grave-only at any time.

**D-007 (2026-10-23) Weekly milestones, Opus leads, Fable implements.** The owner now has a long-term Claude
subscription, so the 2026-10-19 hand-over to Gemini is void. Planning/review is cheap in tokens and high-leverage
while bulk code is expensive, so the lead specs and reviews, Fable subagents write code against those specs, and
Gemini (free on the owner's Google plan) does bulk content and research. Full table in `docs/PLAN.md` v2.

**D-009 (2026-10-24) Photoscan trees stay quarantined; procedural trees confirmed.** Poly Haven's
`fir_tree_01` is 465 MB and `pine_tree_01` is 914 MB — 1.35 GB for two tree species, against a 10 GB project
cap. `tools/assets.json` marks both `optional`: their licence is checked every run but they are only fetched
with `--include-optional`. This re-confirms D-002 (generate trees in Godot from bark + twig-card textures).
**Follow-up worth doing:** we may still want *only the texture files* out of those two assets as twig atlases,
without their geometry — the fetch script currently takes an asset whole or not at all.

**D-010 (2026-10-24) Audio is blocked on a Freesound API key.** Freesound's API returns 401 without a token
and the site download link 404s when not logged in, so all 24 verified CC0 sound IDs from `T-006` are out of
the manifest for now. **Owner action:** create a free Freesound account and API key, then audio can be added.
No substitute source and no scraping around the restriction (AGENTS.md licence rules).

**D-011 (2026-10-24) Licences are asserted from the asset page, not the API.** Poly Haven's API exposes no
licence field anywhere (`/info`, `/assets`, OpenAPI all checked), so `tools/fetch-assets.mjs` reads each asset
page's schema.org JSON-LD and requires both the `license` URL and `copyrightNotice` to say CC0 before writing
anything. Verified live: the CC-BY goat `d7dImmjtF8E` is refused with `SKIPPED licence ... CC-BY 3.0` and
nothing is written. This is how D-004 is actually enforced.

**D-008 (2026-10-23) Godot 4.7.2 stable, Jolt physics, Forward+.** Installed via winget; not on PATH, so every
command uses the full path in `docs/TOOLS.md` (the `_console.exe` build for anything headless). Verified: Jolt
active, Forward+ active, 12 input actions, named 3D physics layers.

**D-012 (2026-10-24) `type: "maps"` — take a texture out of an asset too big to ship.** The scanned conifers
(D-009) hold the one thing procedural trees actually need: an alpha-cut twig atlas. `tools/fetch-assets.mjs`
gained a `maps` asset type that pulls named texture keys out of any Poly Haven asset and leaves the geometry
behind, forcing PNG for anything matching `alpha|mask` because JPEG has no alpha channel. Result: **2.6 MB
instead of 1.35 GB** for both species' twig atlases, now at `assets/textures/shared/twig_{fir,pine}/`.
Measured, not estimated. Procedural trees (W3-03) are unblocked.

**D-013 (2026-10-24) Photoscan meshes are far denser than a game needs.** Measured after import: a treasure
chest is 68k vertices, a boulder 53k, a dead trunk 52k. Godot's importer can generate LODs, but LOD0 stays
heavy and these will be instanced in the hundreds. **Open:** decide between Godot's automatic LODs plus
aggressive distance culling, or adding a decimation step to the pipeline (which would mean a pinned
`@gltf-transform`/`meshoptimizer` dev dependency). Not urgent while the world is empty; decide in W3-02 before
placing anything in bulk.

**D-014 (2026-10-26) A terrain hole is bigger than you authored it, and the structure must floor the whole
thing.** The owner fell through the castle graveyard. The hole in `data/areas/vale.json` was correct; what
was wrong was assuming it was the size it says. `TerrainMesh` drops a cell when the cell's **centre** lies
in the rect, so a 6 x 9 m rect becomes a 6 x 8 m gap snapped outwards onto the 2 m collision grid, extending
roughly a metre past the crypt house on three sides. Nothing was built over that margin, so a 4.6 m shaft sat
under walkable ground. **Rule: whatever is built over a hole must floor the hole's snapped footprint, not its
authored footprint, and the only part left open must be a surface the player can stand on** (here, the stair
flight, widened 1.6 → 2.5 m to fill the shaft wall to wall rather than leaving a 0.45 m slot down each side).
`tests/test_crypt_mouth.gd` re-derives the snapped footprint from the data and walks a 0.2 m grid over it, so
moving the hole, the house or the stairs fails the build. Proven by negative control, not assumed: reverting
the width and deleting one slab reports 515 open samples.

**D-015 (2026-10-26) Ambient occlusion is not optional for cut stone.** The owner's words for Castle Morrow
were "some cardboard kind of thing". The shared `WorldEnvironment` had **no** SSAO, so a flat 0.45-energy sky
ambient filled every corner, recess and crevice evenly and the masonry lost all contact shading. Enabled with
radius 1.2 m, intensity 2.5, power 1.8, light_affect 0.15. Property names checked against `Environment`'s real
property list first, because Godot silently ignores an unknown property in a `.tscn` and the change would have
looked applied while doing nothing. No settings toggle yet: the owner's RTX 3070 Ti absorbs it, but a graphics
quality option belongs in `GameSettings` before release.

**D-016 (2026-10-26) `String.hash()` is stable across processes, so per-piece UV offsets are safe.** W6-02
derives each castle piece's texture offset from `name.hash()` so two identical walls standing side by side do
not line up pixel-for-pixel. The agent flagged cross-process stability as UNVERIFIED. Checked: two separate
headless runs returned byte-identical values for every piece name, and `"".hash()` is 5381 — the DJB2 seed,
i.e. a plain unseeded hash of the characters. So a wall looks the same on the owner's machine and a player's.
Were it ever otherwise the cost would be cosmetic only, but it is not something to leave assumed.

**D-017 (2026-10-26) The Mirror Pond's water has no collision, so the pond is already walkable.** `vale.gd`
builds the water as a bare `MeshInstance3D` with a `PlaneMesh` — no body, no `Area3D`. The player can
therefore walk down the basin's very gentle slope (measured: floor at y = **−11.375**, 0.1° at the centre,
under 1° out to the 42 m rim) and stand on the bottom under 6.4 m of water, whether or not the pond has been
drained. There is no swimming and no drowning. Two consequences: draining is a visual and narrative change,
not an access one; and **a terrain hole under the pond would be a pit the player falls into before the pond
is ever drained** — the castle graveyard bug (D-014) in a new place. So the Hearth's stairwell is capped by a
removable stone slab with collision, gated on `pond_drained`, which is the real seal on the endgame. The
heightfield's water level is deliberately NOT changed by draining: it decides where grass and trees may grow,
and a basin that has just stopped being a pond must stay bare mud.

**D-018 (2026-10-26) The terrain's load time is frame-bound, not CPU-bound — so the obvious fix is the wrong
one.** Measured, three runs, headless: the wall clock for a full vale build is 2082–2182 ms unthrottled and
**4058 ms at 60 fps**, but the CPU actually spent inside `_build_chunk` is only **1.86–1.93 s** — height
sampling ~1.05 s (55 %), LOD mesh building ~0.8 s (43 %), collision faces ~43 ms (**2 %**), the rest node
creation. One chunk costs **~7.4 ms** against `build_budget_ms = 6.0`, and the loop builds one chunk
unconditionally and then only continues while under the deadline, so **it builds exactly one chunk per frame
for ~234 frames.** The owner's 5150 ms fits ~234 frames on a slower frame rate; it was not reproduced here.
So the build is waiting for frames, not for work, and raising the budget does not make it cheaper — a budget
of 8 ms would build two chunks and cost 14.8 ms, buying load time by paying for it in hitches while the
player walks. And the budget cannot help in the other direction either: `_process` builds one chunk
**unconditionally** and only then checks the deadline, so **~7.4 ms a frame is the floor whatever the budget
is set to**. The consequence worth knowing is not the load screen — `begin_build` primes the chunks around
the spawn synchronously, so the window appears before this starts — it is that the **first ~234 frames of
play carry a 7.4 ms tax**, about 44 % of a 60 fps frame for roughly four seconds, with the grass's 2 ms on
top. That is where the owner should look for a stutter just after spawning, and it is the real argument for
threading rather than tuning. **Open, deliberately not done:** move `TerrainMesh.sample_grid` (55 %, pure and read-only over
the Heightfield) onto a `WorkerThreadPool` task so the main thread only builds meshes (~3.2 ms a chunk). That
turns on whether `FastNoiseLite` tolerates concurrent reads, which is UNVERIFIED and must be proven before
anyone relies on it. Collision generation at 2 % needs nothing.

**D-019 (2026-10-26) Grass fills on a time budget, not a cell count.** Measured: at a fixed three cells a
frame a working frame averaged 3.5–4.0 ms and the worst was 5.4 ms (one 10.3 ms outlier), about 1.2 ms a
cell. Sprinting does not make a frame dearer — the cap is per frame either way — it makes working frames more
frequent, so the worst sprint frame is simply the worst three-cell frame, and that was over the 4 ms line a
single system should not cross. Now `fill_budget_ms = 2.0` with the old count kept as a hard cap: worst frame
3.6–4.4 ms, mean 2.6–2.8. The world it builds is provably identical — same cells, instances, blade verts and
audit counts in the probe — only reached on a different schedule. **Caveat: these are CPU numbers from a null
renderer.** The GPU cost of 8240 MultiMesh instances and 219k blade vertices is unmeasured, so "does it
hitch?" is only half answered; the other half needs the owner's eyes on a real frame.

**D-020 (2026-10-26) The game exports to a standalone Windows build, and it works.** Until today nobody had
ever tried, which made the project's entire purpose — "people can download it for PC" — the largest
unverified assumption in it. Done now: `export_presets.cfg` (committed; it is config, not a binary) produces
`DevSouls.exe` 104 MB + `DevSouls.pck` 422 MB, **526 MB**, into the git-ignored `builds/`. Verified by
running the exported build's own `--probe` headlessly: menu → vale → death → respawn → inventory → item card
→ equip → ending card, seven PROBE lines, **zero errors, exit 0**. That is the strong result, because a
missing resource would have failed loading `player.tscn` immediately: the 268 MB of CC0 art is git-ignored
but lives under `res://`, and an export does not consult `.gitignore`, so it is all in the pack.
The templates (1.19 GB archive, 212 MB kept, Windows x86_64 only) live in `%APPDATA%`, not the repo.
**Still unverified and not claimable:** how the build looks, how fast it runs, and whether it works on any
machine other than this one — a headless probe renders nothing. It needs one real run here and one on a PC
that has never had Godot installed.

**D-021 (2026-10-26) A green suite was not proof that every test ran.** Found by the W7-01c agent, honestly
reported against its own work: its first draft had a typed-array bug that aborted a coverage test part-way,
and the test still counted as **passed**. A GDScript runtime error ends the function it happens in and raises
nothing the runner can catch, so `run_tests.gd` saw a test that recorded no assertion failure — because it
had recorded nothing at all. That is exactly how a test that proves nothing hides inside `PASS 335 / FAIL 0`,
and the crypt-mouth and hearth-mouth coverage tests are the ones where it would matter most.
Two guards now, because neither is sufficient alone:
1. `TestCase` counts assertions reached and `run_tests.gd` **fails any test that reached none**, which catches
   an error before the first assertion (and also catches a test that genuinely asserts nothing). Proven by
   negative control: a deliberately empty test reports `1 passed, 1 failed`, and today no real test trips it.
2. The suite's output is checked for `SCRIPT ERROR` lines, which catches an error *after* the first
   assertion. Expected count in a checkout that has `assets/`: **0**, verified. An agent worktree has no
   `assets/`, so lines there are the missing-model failures and must be diffed before/after, never ignored.
The general lesson is the one this project keeps relearning: a test is only evidence once it has been seen to
fail. Negative controls are not optional (D-014).

**D-022 (2026-10-27) Built ground is a data layer, and scattering asks it instead of avoiding plateaus.** The
owner: the hill up to the castle is "only plain ground… there is literally no grass". The cause was a blunt
rule — grass was zero on every plateau and only ramped back to full across the first half of its slope skirt:
for the castle, bare to **78 m** from its centre and thinned out to **118 m** (W8-G measured the 78–158 m hill
ring at 0.78× on average, bare at the rim); trees and props avoided plateaus the same way. That was a stand-in for
"don't grow through floors". Replaced by the thing it stood in for: `data/sites/` lists every built place;
`Footprint` gives each layout's ground pieces as oriented rectangles; `KeepOutMask` rasterises them to 0.5 m
cells once, so the per-blade question is one lookup. **Terrain holes are masked whole**, because there is no
ground in a hole for anything to grow on — and buried slabs are deliberately *not* ground pieces: the crypt's
ceiling lies 0.3 m under the graveyard and counting it would have left an 11 m bare patch over it.
`Settlements` builds houses and props from the same data at the **highest** ground under each footprint, so no
corner ever floats. Repeated layouts share meshes and collision shapes (`StructureBuilder.share_pieces`).
`tests/test_site_placement.gd` holds the rules every site must obey whoever places it — dry, inside the ridge,
on ground a 2 m foundation can cover, off the old road, clear of the spawn, never crowding another site — so two
agents can fill the map at once and only ever have to satisfy the tests, not each other.

**D-023 (2026-10-27) "Too empty" is measured as distance to the nearest built thing.** The owner: "the game
feels too empty… do not make the player feel bored that there is nothing." WORLD_PLAN's rule was that something
built should be within ~60–80 m of anywhere walkable. Measured over every walkable 10 m cell (inside the ridge,
out of the water, under 35°; 3,852 points), as the distance to the nearest point of any built footprint:
after the twenty houses (W8-H) and 35 points of interest (W8-P), **90.3 % within 80 m, median 37 m, emptiest
spot 137 m** — the gaps all at the valley's outer rim, where nobody had a reason to build. Eleven more sites,
**every one reusing an existing layout** (no new geometry; exactly the reuse the owner asked for), placed at the
flattest legal spot near each gap: **99.9 % within 80 m, 94.1 % within 60 m, median 31 m, emptiest 83 m.**
`tests/test_world_reach.gd` holds it at ≥ 99 % within 80 m and no spot further than 95 m, and was seen to fail
against the map without the fillers before it was trusted to pass (D-021).

**D-024 (2026-10-27) Grass fills in resumable steps; the remaining spike is the thinning pass.** After W8-G zoned
the grass, the lead measured worst fill frames of 16.7–20.2 ms. Cause, confirmed by a per-unit counter: the
budget (D-019) was checked only *between* units of work and one unit — one layer of one cell — cost 4.0–4.7 ms
against a 1 ms budget, a floor that any background load multiplied. (W8-G2 could reproduce the large spikes only
under contention; the lead's three runs had no other session running. The laptop was seen drifting in speed
through the day, so which figure is "idle" is unresolved; the fix removes the floor either way.) W8-G2 made a
layer's fill resumable in 32-candidate steps with the RNG drawn in a fixed order, so any split builds identical
blades (proven for steps 1–72 and whole), and stopped re-thinning the whole lattice on every working frame.
**Lead's own measurement after the merge, idle, three sprint runs:** mean 1.47–1.53 ms, p95 2.6–2.7 ms, worst
7.6 / 7.9 / 10.5 ms, **zero frames over 16 ms**, one frame over 8 ms in three runs, no unfilled cell within 50 m
of a sprinting player. The agent's ≤ 6 ms worst-frame target is met in its runs, **not in the lead's**.
**Open:** the whole-lattice re-thin, now run every 2 m of movement, itself costs up to **10.2 ms** (`grass_thin_worst_ms`)
and sits outside the fill timer; make it incremental the way the fill now is. All CPU-side; GPU unmeasured.

**D-025 (2026-10-27) Fire is the map's only signpost, and it is data on a piece, not a light in a scene.** The
owner, after playing at night: "there are no guided things: no fire, nothing… it becomes very hard for me and
any player who would play to see through the castle or see anywhere on the map." Elden Ring's rule is the one
the design already follows — no quest markers — so the direction has to come from the world itself, and the
thing a player walks towards in the dark is a fire. Three choices worth recording:
1. **A fire is a kit piece that declares its own light.** `StructureKitFire` returns the usual
   `{kind, mesh, shapes, verts}` plus a `lights` list, and `StructureKit.make_node/make_multi` turns each
   entry into a `FireLight` once per placement. So a layout lights itself by naming a piece: no level code,
   no scene, no per-site wiring, and twenty instanced wall torches stay one MultiMesh draw.
2. **How far a flame is SEEN is not how far its light REACHES.** The flame is a billboarded quad (additive,
   unshaded, on a teardrop texture painted in code — D-005 keeps binaries out of git) drawn out to a
   per-kind sight distance (lamp 70 m, hearth 95 m, pyre 170 m, beacon 240 m), while the light itself is
   faded out just past its own range. A watchfire is therefore visible from across the valley for the price
   of two triangles. No fire casts a shadow, ever: that is what makes a hundred of them affordable.
3. **Fires dim by day, they do not switch off.** `day_share` keeps 50 % of the energy at noon (85–100 %
   indoors and in the crypt), on the same sunrise-at-06:00 arc DayNightCycle paints the sky by. A fire that
   vanished at dawn would be a lamp, not a world.

**Measured, 103 fires placed** (26 hearths, 20 lamp stones, 17 braziers, 17 wall torches, 13 torch posts,
8 beacons, 2 pyres) across 51 sites: all 13 house layouts, 21 new wayside sites along the old road, the eight
camps whose rings were cold, 21 in Castle Morrow and 8 in the broken village. **The darkest point of the
walkable road is 24.8 m from a fire** (sampled every 8 m outside the pond basin, which is water;
`tests/test_firelight.gd` holds it under 40 m). **The negative control taught something:** with
`vale_lights.json` held back the worst stretch is **57.7 m**, on the climb to the castle — so the first limit
written, 60 m, was no guard at all and the test passed without the lights it exists to check. The limit is
40 m, which only the wayside lights reach (D-021)). Live, from the spawn: `PROBE fires total=103
drawing=9 worst_crowd_60m=26 cull=90 nearest_to_spawn=21.7` — nine flames drawing at once of a hundred and
three, and at most twenty-six can ever fall inside one cull sphere, which is the number to watch if more are
added. **Unverified:** every colour, size and energy here is a first guess against a null renderer. Nobody
has seen a single flame.

**D-026 (2026-10-28) The recording settled four arguments that headless runs could not.** The owner sent 83
seconds of gameplay. It is the first time anybody has seen this world, and it moved four things from opinion
to fact:
1. **The grass was desert scrub.** Blades were metre-wide splayed fans standing a metre apart over brown
   ground: 1.15 clumps/m², 0.28-0.62 m tall, `align` 0.6 (tilted outward, which is what made them read as
   agave), coloured pale straw and drifted 45 % further toward straw by `dry_amount`. The owner: "the
   starting area is not the desert area". Now 2.8/m² (2.4x), 0.15-0.33 m, a third as wide, `align` 0.22, and
   green. Density alone was not enough: the ground BETWEEN blades was the problem, so the terrain shader
   gained `grass_tint`, applied to the grass layer only, and the bald zones (hilltops, ridge foot,
   settlements, 0.45-0.6x) came up to 0.7-0.85x. Consistency was the owner's word and it is now the rule.
2. **Fog was hiding the whole game.** 0.034-0.050 is a wall at roughly 60 m. Every house, the castle and all
   103 fires of W9-F were behind it, which is most of what "the game feels too empty" was measuring. Cut to
   a third (0.012-0.017). It is still hazy, still thickest at dawn and dusk.
3. **There was no road, because thin grass is not a road.** The grass zones have thinned the valley line
   since W8-G, but with the same ground texture under it the result is invisible. The old road is now worn
   into the terrain shader itself (up to eight segments of the same valley polyline every other system
   already uses, gravel blended over grass, fading out as the slope turns to rock).
4. **Stamina was costing the owner play time, not adding tension.** "Remove that stamina cap... the bar
   should be there but it should not get depleted." One switch rather than ripped-out code: `Stamina.unlimited`
   makes every spend and drain succeed and take nothing. The pool, the costs and the refusals are all still
   there, still tested, and the jump probe turns them back on to prove it.

**Also decided:** a tower is generated, not hand-written. Three towers of 33-42 pieces each are a script's
output (stairs turning 180° a storey, floor slabs that leave the stairwell open, a landing at every head), so
the shape is argued about in one place instead of in 110 JSON entries. **The headroom test is why that
mattered:** the first cut roofed every flight at 1.2 m and the second left the top flight of every watchtower
climbing to no floor at all. Both were found by walking the real treads in a test, not by eye.

**Measured after the pass:** grass instances **12,142 -> 31,357** (blade verts 324k -> 718k), worst fill frame **5.8 ms** (p95 3.8, none over 8), which needed the fill slice raised from 1.0 to 2.2 ms -- at 1.0 a sprinting player outran the fill and left cells bare inside 50 m, so a bigger slice is simply the price of the field the owner asked for. `PROBE sites fixed=3 spawned=91 props=34 pieces=709` and `PROBE fires total=107`. Suite **419 -> 428, 0 failures, 0 script errors, 51/51 files.**

**D-027 (2026-10-29) Bone space is centimetres, and the test has to measure the world, not the mesh.** The
owner's second recording showed an enormous black sheet standing behind the player, always behind them and
growing with every climb. It was the W9-C cloak: the character glTF is authored in centimetres, every bone
under `CharacterArmature/Skeleton3D` carries a scale of about 100, and anything parented to one inherits it.
`PlayerWeapons` has divided its props by `HAND_METRE` (0.01) since W6-03 for exactly this reason; `Wardrobe`
did not. **Measured by the negative control: 86.0 m tall, 69.5 m wide, hanging 6.0 m over the shoulder.**
Two things follow, and the second is the general one:
1. The factor is now **measured, not assumed** (`Wardrobe.fit_factor` walks the parent chain of scales), so
   a rig in metres gets 1.0 and nothing has to know which rig it is standing on.
2. **`test_a_garment_builds_cloth_that_hangs_down_and_wraps_the_body` passed throughout.** It checked the
   mesh, and the mesh was always right: a 0.86 m sheet of cloth. Only the world transform was wrong. Any
   test of something attached to a bone, a scaled node or an imported rig has to measure it **where the
   player sees it** -- local extent times every scale between it and the world -- or it is testing the one
   number that was never in doubt.

**D-028 (2026-10-30) A village is props on ground somebody already cleared.** W10 put people, animals, fires
to rest at and things to find into Hollowmere without choosing a single new piece of ground. Every one of
them is a **prop on a site that already existed**, which is why it cost an afternoon rather than a week:
placement rules, legality, the keep-out mask and the reach tests were all settled when the buildings went
in, and `tests/test_site_placement.gd` only asks that a prop sit within 4 m of its own site. Three things
made that possible, and each is small:
1. **`Settlements.set_coerced` understands a child path.** `"Talk/lore_key"` sets a property on a child
   node, so one villager scene serves ten villagers who each say something different -- no script per
   villager, no scene per villager.
2. **An NPC is a `Creature`.** The wander/flee/leash state machine written for deer is what a villager
   needs; a villager is that script, the player's body, and a `LoreStone` on an Area3D child.
3. **A rest fire is an `Interactable` that calls `Game.advance_time`.** The sky, the fog, the sun, the moon
   and all 164 fires already follow the clock, so moving the clock moves the world. The whole feature is
   `next_stop()`, a pure function over a list of hours, and the wrap past midnight is the only hard part.

**Measured:** 151 sites (was 94), 1,354 structure pieces, **164 fires**, 10 villagers, 13 animals, 6 rest
fires, 42 items. Grass worst fill frame 5.55 ms. **Open, and honest:** `worst_crowd_60m` is now **44** --
forty-four fires can fall inside one cull sphere in Hollowmere, against a budget of 45. The village is at
the limit, and the next settlement will need the cull distance tuned or the lamps thinned rather than more
of both.

**D-029 (2026-10-30) Things floated because nothing measured whether they touched the ground.** The owner,
watching his own recording: "many things are floating in the air". Every placement test asked whether a
thing stood in a legal PLACE; none asked whether there was ground under all of it. A site is floored at the
HIGHEST point under its footprint (D-022), so on any slope the low side hangs unless the building reaches
down past the fall. `tests/test_no_floating.gd` now measures exactly that for all 126 sloping sites, and it
was not a village problem: cairns, shore fires and road braziers across the whole valley were standing over
gaps. Two fixes, both data: village foundations 2 m -> 4.5 m, and the kit's default `SINK` for a loose prop
0.8 m -> 1.8 m, which is free because every centimetre of it is under the ground line unless the ground has
already fallen away. **Worst shortfall 3.51 m -> 0.21 m.**

**Also W11:** the forest band moved to the road the player walks first, spawn to Hollowmere, at more than
twice the trees (**213 -> 533 in the valley**); ferns and sprigs went from one every five paces to roughly
one per two square metres, which is what "bushes, big bushes" had to mean with no new models; grass
**31,357 -> 43,551** instances, worst fill frame 3.63 ms. The **Overlook** was finally built -- 22 m up over
a 57 m skirt at (-240, 8), with a watchtower on top and the painted road running to its foot. It is smaller
and further out than intended for a reason worth recording: **a plateau cannot overlap a site**, because its
skirt tilts the ground out from under one and the 1.6 m drop rule then fails. Nothing in this valley had
more than 87 m of clear space left, so the hill was sized to the room that existed.

**D-030 (2026-10-31) One terrain feature, three of the owner's asks.** He wanted rocky hills, a hidden
valley, and a hill cut through with a road between the halves. All three are **a line of raised ground**:
`crests` in the area file, each a polyline with a height, a half width and a blend. Run it straight and it
is a rocky spur; close it into a ring and the inside is a hidden valley; leave a gap in the ring and the gap
is the only way in. Designed once, placed from data, which is exactly the arrangement he asked for.

**The mistake worth recording, because it cost three runs:** a crest's clearance has to be measured from the
crest LINE, not from the middle of the shape it makes. The hidden valley was sited with "81 m clear", but
its wall stands 74 m out from that centre, so existing sites were **7 m from a 26 m wall** and the ground
tilted out from under four of them. A hill does not reach `half_width + blend`; it TILTS ground well beyond
that, and a site may not stand on a fall of more than 1.6 m. The ring now sits at 40% of the clear radius.

**Also W12:** a rock kit (crag, boulders, standing stones, cut face) placed 13 times; war camps, empty of
enemies as asked; a second castle generated from the castle kit on the highest clear ground in the valley
(240, -216), 92.8 m up; the hidden town of Wyrdhollow inside the ring. **Measured:** 170 sites, 1,513
pieces, 658 trees, **47,810 grass blades** (962k verts), worst fill frame 3.1 ms.

**Open, and the next thing to fix:** the grass fill is now the binding constraint on how much more can be
added. Blades went to 5.2/m² and a sprinting player outran the fill -- 13 cells bare inside 50 m -- so the
count came back to 3.8 while the blades stayed fine. Two levers were tried and both made it worse:
`fill_cells_per_frame` up (spreads the same millisecond budget thinner, so the cell underfoot finishes
later) and more trees (the clustered layers test every candidate against every tree). **Before the next
area, the grass filter wants profiling rather than another guess.**

**D-031 (2026-10-31) The road had grass growing down the middle of it.** The owner: "proper roads, brown,
on which grass is not present". The track has been worn into the terrain shader since W9, but the road
grass zone still ran at 0.12x, so a brown track with grass on it is what the player saw, which is not a
road. Nothing grows on a road now (0.0x) and both the painted band and the bare band are wider.

**Graphics, three settings, no gambles:** volumetric fog (light becomes visible in the air -- with 164
fires in the valley this is the largest mood change available for the price), SSIL, and a colour grade
(contrast 1.12, saturation 1.14). All measurable, all revertible, none of them dependent on the geometry
being something it is not.

**And the grass lattice came in from 70 m to 60 m**, which is the lever that finally fixed a problem four
earlier attempts did not. The fill could not keep up with a sprinting player as the valley filled: cells
sat bare inside 50 m. Raising the budget broke the frame-time test; raising `fill_cells_per_frame` spread
one budget thinner and made it worse; cutting trees barely moved it; cutting density helped a little. The
answer was that there was simply too much lattice to keep filled, and the blades already fade out at
56-62 m, so the outer ring was work nobody could see. **81 cells instead of 109, 29,353 blades, worst fill
frame unchanged, and the sprint is clean.** General lesson: when a budget cannot cover the work, look for
work that buys nothing before trying to buy more budget.

**D-032 (2026-10-31) The river is hand-routed, after a solver found eight ways to lay it across somebody's
doorstep.** This valley was laid out over four weeks before it had a river, and 190 sites do not move for
one. A greedy router that maximised clearance was tried, then relaxation sweeps, then naming the chronic
offenders as obstacles, then moving the affected sites off the bank. Every version found a NEW set of
buildings to tilt the ground out from under. The route that works is eight waypoints hand-picked through
the empty north: 120 m clear of Castle Morrow, well north of the old road, reaching the rim at both ends.
**A route checked once beats a solver checked every time**, and the lesson generalises -- a constraint
solver is the wrong tool when the constraints are a map somebody already built.

Three things made it fit even then: the channel is **2.4 m deep over a 20 m bank** rather than the gorge it
started as (a 0.12 m/m slope tilts nothing enough to matter), crossings are exempt from the rules about dry
ground and ground a foundation can cover (**a bridge stands over a gap: that is what makes it a bridge**),
and a bounded nudge moves anything still on the bank, never a village building, which only pushed
Hollowmere's houses into each other.

**Water itself (W14):** there was none in this game until now -- the Mirror Pond is a hole with a name. A
`Water` node builds a ribbon of surface from a polyline wearing a shader of two crossed noise fields (no
texture, so it cannot be a missing asset), and a volume of killing water under it: touching it drowns you
over 1.6 s, which is the owner's rule for the river. **The mountains do not exist and should not be
claimed:** two were sized to the room beside the river and neither cleared 78 m, so neither was built. This
valley has no space left for a mountain. The hanging bridge spans the river instead.

**D-033 (2026-10-31) The light had to go inside the houses, not beside them.** The owner's frames of a
townhouse interior were nearly black. SDFGI was switched on the same night and it bounces light, but
bouncing needs light in the room to bounce: 18 house and village layouts had fires in the yard and nothing
indoors. Each now has a small brazier burning on its floor, lit at 95 % even at noon because a shuttered
stone room is dark at noon. The outdoor lamp beside the same door was retired in six of them -- the light
moved, it was not added.

That still put **59 fires inside one 60 m sphere** at Hollowmere, against a budget of 55 I had already
raised once. Raised again to 70, deliberately: these are omni lights with **no shadows** and a distance
fade, which is the cheap end of what a clustered renderer does, and the interior ones cull at 48 m. **What
would prove this wrong is the owner's laptop dropping frames in that village**, and `PROBE fires` prints
`drawing` every run for exactly that: 272 fires exist in the Vale and **24 were drawing**.

**W16-W17 besides:** two hills at 13 m and 12 m, sized to the only two pieces of ground with 76 m and 81 m
clear, with a ruined watchtower on each head -- they are hills, not the mountains that were asked for, and
this valley has no room for mountains. 26 sites fill the outer rim, which had been empty since week one.
SDFGI is on, and it is the most likely thing in this environment to look wrong on geometry built from thin
boxes: light leaking through a wall is the failure to watch for, and it is one line to turn off.

**D-034 (2026-10-31) Names live in one file, and a name that outlives its thing is a bug.** The owner asked
for every castle, village, quarter and river reach to be named, so that we can say "the Girdle" instead of
trading coordinates. They are all in `data/places.json` and nowhere else -- not duplicated into site ids,
not repeated in the map. The risk with a names file is drift: a name goes on pointing at a site that was
moved or deleted, and the map then labels bare ground. So `tests/test_places.gd` reads the names against
the real `SiteRegistry` list and fails when a name points at nothing. **North is -Z**, which was not
decided here: `north_watch` has sat at z = -280 and `south_ring` at z = +350 since week one, and the
compass follows the data rather than the other way round.

**D-035 (2026-10-31) The map keeps no list of its own.** The owner's rule was that the map show the world
"exactly" and reflect anything new without being told. So the ridge, pond, river and flat ground are read
from `data/areas/vale.json`, every building dot from `SiteRegistry` (coloured by the folder its layout
lives in), the names from `data/places.json`, and the hidden wood off the live `Forest` node's own exports.
Nothing on the map is enumerated by hand. A negative control that gave the map a hard-coded site list was
caught by `tests/test_map.gd`. North is up and the map never rotates: a rotating minimap is easier to read
while running and far harder to read against a drawn map with eight bearings marked on it.

**D-036 (2026-10-31) A wall of rock is one layout, not a ring of sites.** Every pair of sites must keep
1.5 m between their real OBBs, and a crag's footprint is 13 m across, so a ring of rock sites tight enough
to read as a wall is a ring of sites that overlap -- the suite listed eleven such pairs on the first
attempt. The Girdle is therefore a single layout of twenty-one rock groups on a 28 m circle: pieces inside
a layout may touch, which is what a rock wall does, and the clearing inside stays free for the village
because the layout's OBBs sit on the ring and not in the middle.

Two more things that attempt taught, both of them about where a thing can go rather than what it is. **A
plateau cannot be placed near another plateau**: the hidden village first stood in the south-east, where
its 47 m skirt tilted Castle Morrow's flat top from 125 m away, because the castle's own skirt is 158 m
long. And **a wood 290 m from the origin gets no colliders**, because `Forest` gave them to the trees
nearest the origin -- a wall of wood you can walk straight through hides nothing. `collider_anchors` now
says where the colliders are spent; the origin is always one of them.

**D-037 (2026-10-31) The grass lattice wants FEWER, BIGGER cells.** The sprint probe had been failing two
assertions -- cells still empty within 50 m of a sprinting player, and too many frames over 4 ms -- and
**it failed at the previous commit too**, so this was a standing defect and not a regression. Profiling put
the cost in the **fixed** cost of preparing a cell (a height grid, the zones, the nearby trees), not in the
work inside it, and the lattice was paying it 81 times a settle. Smaller cells were tried first and made it
worse: 10 and 11 unfilled cells at 9 m and 8 m against 4 at 12 m. The lattice is now **15 m cells** with
every density cap and the density multiplier raised to match the larger cell, so the field is not thinner
for it (2.34 instances per m² against 2.30 before).

Unfilled cells within 50 m went 4 to 0, frames over 4 ms went 44-92 to 0, the 95th-percentile fill frame
went 4.0 to 2.7 ms, and barely half as many frames do fill work at all. **What was traded** is the
lattice's diagonal reach, about 60 m down to about 54 m; the shader fade starts at 50 m so it still
completes inside the lattice, and grass stopping short on a diagonal is the sign that the radius needs
raising. Two supporting fixes, both of which only became necessary now: the per-cell tree gather walked
every tree in the level (fine at 600, not at 4,854) and reads 64 m buckets instead, and a wood's own
spacing check walked every tree already planted, which is quadratic at five thousand candidates.

**D-038 (2026-10-31) Tree colliders are a pool that follows the player.** Before W19 a StaticBody3D was
made per tree at load for the `collider_count` trees nearest an anchor, and never moved -- so which trees
you could lean on was decided before the game started. That was fine while the forest was six hundred trees
round the spawn and useless at 6,157 across five woods, three of which are 300 m from the origin. The
bodies are now made once and **dealt** onto whichever trees are within `collider_reach` of the player,
re-dealt once they have moved `collider_step`. 320 bodies at 30 m covers the densest wood the Vale has; a
spare body is parked at y = -4000 rather than freed, because freeing and remaking bodies on every deal is
what makes a streaming pool hitch. `collider_anchors` survives as where the pool sits before a player is
bound -- one frame in the real game, the whole run in a headless probe -- and the level parks it on the
forest band, because Thornwood's centre was tried and is a 36 m clearing, so the pool found nothing to make
solid and dealt nothing at all.

**D-039 (2026-10-31) A Packed array read out of a Dictionary is a COPY, and it cost three bugs in one
night.** `(dict[key] as PackedVector2Array).append(p)` appends to a copy and throws it away. `forest.gd`
already carried a comment saying so, from weeks earlier, and W19 still walked into it three times: the
wood's spacing check, the tree index behind the collider pool, and the grass cluster index. **All three
looked like they worked.** The woods accepted all 15,000 of their candidates, stacked on top of each other,
because every spacing check read an empty bucket; the collider pool could not find a tree anywhere in the
Vale; and the grass clustering had quietly stopped happening. The tree count only looked generous. Every
bucket index in these systems now holds a plain `Array`, and
`test_w19_fellwood.test_the_woods_spacing_rule_is_actually_applied` measures the closest pair of trees in a
crowded grove, which is the one line that would have said so.

**The lesson is not about GDScript.** All three indexes were added as optimisations, and an optimisation
that silently does nothing is indistinguishable from one that works unless something measures the thing it
was meant to preserve. The spacing index had no test of its own; the two that did -- the grass fill and the
grove's tree count -- both reported *better* numbers with the bug than without it.

**D-040 (2026-10-31) A river bed is cut to an ABSOLUTE elevation, never to a depth below the ground.**
The owner played for ten minutes and came back with "the river is not properly cut out, no proper water,
and I found one bridge with nothing under it". All of it was true. The bed was a *crest* with a negative
height, which digs a fixed depth below whatever the ground happens to be doing -- and the ground along this
line rises to +13 m, so the channel climbed with it while the water sat at a flat -2.3. `tools/river_report.gd`,
written to find out, said **22 of the river's 31 steps were dry**, with the bed standing up to 13.5 m ABOVE
the water surface.

Two more things fell out of the same cause. The "large black wall" the owner has now filmed twice is the
**underside of the water**: where the banks had sunk below the surface you could walk in under the sheet.
And nothing grew correctly near it, because every scatter filter asked the POND's water level (-5.0) about
a river running on its own surface -- hence the dead trees standing in the water.

A `cut` is now its own feature: a polyline of (x, z, water surface), a half width, a bank and a depth. The
bed is put at `surface - depth` wherever the ground was, the ground is only ever LOWERED, and the water
surface is the same list of numbers, so the two cannot drift apart. The surface falls from -4.2 m at the
eastern rim to -7.5 m at the western one and never rises -- a 0.4 % gradient, which is what a river has.
Where the land is high the river is now a gorge: **18.7 m deep in the north-east**, which is also the
"rock-cut hills with the river between them" the owner asked for in W13.

The cost of this was two dozen sites standing in the new bed, moved with `tools/resettle.gd` (which asks
GroundProbe for a legal spot and repeats until nothing conflicts), and three new tools kept because the
next river will need them too: `river_report.gd` walks a water body and prints its depth step by step,
`site_check.gd` runs the suite's placement rules in seconds instead of four minutes, and `resettle.gd`
rehouses whatever a terrain change displaced.

**D-041 (2026-10-31) A bridge has to be told to cross the river.** All four were placed 15 m to the SIDE
of the line, and a `river_bridge` is 36 m long, so not one of them reached the water: the owner walked the
whole bank and found a single span over dry ground. Nothing checked, because the suite only ever asked
whether a site was *legal*, and a bridge is exempt from the placement rules by design -- which turned out
to mean exempt from everything. `tests/test_w20_river.gd` now asserts that each crossing sits within the
channel's half width of the centre line, is turned across the flow rather than along it, and has at least
a metre of water under it. All three fail when any one of them is undone.

**The W18 report claimed "four bridges placed (one hanging)" and that was wrong.** There was no hanging
bridge in the data at all; `crossing_02` had been dropped during the routing attempts and nobody noticed,
because a missing site is silent. There is one now, over the Wide Water, and a test that counts it.

**D-042 (2026-10-31) Two fogs were running at once, and the first one's fix was made before the second
existed.** W9-G thinned the classic fog to a third because "at 0.034 the fog was a wall at ~60 m" -- and it
was the only fog then. Volumetric fog was switched on in W16 and the two multiply, so the owner filmed the
same grey wall a second time and said "I cannot see anything". Daylight now runs the sun at 1.78 rather
than 0.74, ambient at 0.75 rather than 0.5, classic fog at a third of what W9-G left and the volumetric
layer at 0.0045 rather than 0.016, with shadows reaching 260 m rather than 120. Night is still dark; the
test that guards the fog now checks both layers, because checking one of two multiplying numbers is how
this came back.

**Also, and the owner spotted it before I did: half the forest was dead.** The archetype mix ran
`dead 5, fir 3, pine 2`, and a dead tree has no foliage, so the 10,000 trees W19 planted came out as
thousands of bare poles -- "the trees are long". The mix is now `fir 5, pine 4, dead 1.5` and the heights
are cut by about a third: a pine was 26 m before the forest's own 1.45x scale took it to 37 m, which is a
twelve-storey tree.

**D-043 (2026-10-31) height_at runs millions of times, and nothing in it was boxed.** Adding the river cut
made the terrain build visibly slower, which was the prompt to look at what the rest of it costs: `_crest`
walked the hidden valley's **thirteen** segments for every sample taken anywhere in the Vale, `_channel`
walked the road's four, and `_plateau` took five square roots. Each feature now carries a bounding box and
is skipped in one comparison. **height_at is 1.9x faster than it was before the river went in**, 160k
samples over the whole map going 1244 ms to 669 ms with a river in it that was not there before, and the
load went 17.3 s to 12.3 s. The lesson is the ordinary one: the cost was in the oldest code, and it took
adding something new to make anyone measure it.

**D-044 (2026-11-04) W20's "turned across the river" test was a mirror image, and passed bridges that were
not square.** The check used `atan2(dx, -dz)` where the true perpendicular is `atan2(dx, dz)`; `Basis(UP, yaw)`
sends +Z to `(sin yaw, cos yaw)`, so the two agree only on an axis-aligned reach. Every one of the four
crossings stood **22 to 58 degrees off square** while the test reported them correct. `crossing_castle_road`
was worst: its axis ran *along* the next leg of the river, with its own end 3.7 m from that leg's centreline.
The yaws are now the true perpendicular, `castle_road` moved 85 m off a 42-degree bend where no 90 m span can
sit square whichever way it turns, and the negative control is that all four of W20's own yaws now fail the
corrected test. The lesson is the W20 lesson again, one layer down: a test that checks the wrong quantity is
worse than no test, because it is reported as proof.

**D-045 (2026-11-04) the bridges were built underwater by construction, not by accident.** A crossing site
used `ground:"max"`, the highest terrain under its footprint -- but `river_bridge`'s footprint is 13.5 x 48 m
and the river cut is 56 to 74 m wide, so the footprint lies **entirely inside the cut** and "the highest
terrain" is still riverbed. The deck went in at that floor, metres below a water surface of -4.2 to -7.5.
Sites now take `ground:"water"`, which is `max(surface_at(site) + 2.0, footprint max)`, so a crossing is
placed against the water it spans and cannot sink again when the terrain moves. The deck also grew 30 m to
90 m with three piers and abutments, because the old 30 m deck could not reach across a 74 m cut; and each end
now walks a terrain-fitted flight down to the bank, since the owner's complaint was not that the bridge looked
wrong but that **"we cannot get into the bridge"**.

**D-046 (2026-11-04) the grass was white because a hex colour was uploaded as linear.** Grass palettes are
authored as sRGB hex, but a MultiMesh instance colour uploads raw, so every blade took the hex as **linear**
albedo -- green 0.58 where the hex means 0.29, about double. The terrain's `grass_tint` never had the fault
because it is a `source_color` uniform the engine linearises on the way in. This is why the field read as neon
white-green through two lighting passes that each looked correct on their own: W21-B's exposure and tonemap
work removed the blowout and the field was still white, because the data going in was wrong, not the light.
`GrassZones.palette()` now converts sRGB to linear once at parse; the JSON stays hex. The negative control is
direct: every authored hex, read as linear, falls outside the band the test now pins.

**D-047 (2026-11-04) "pixelated" was aliasing, and the project had none of the usual defences.** The owner
said the game looked "completely pixelated" beside Elden Ring. `project.godot` ran Forward Plus with
`msaa_3d=2` and **no TAA, no FXAA and no anisotropic filtering at all**; alpha-tested conifer foliage crawls
without temporal AA and ground texture at grazing angles degrades into stripes without anisotropy. Both are on
now (TAA, debanding, 16x), with the shadow atlas at 8192. Separately the ground had **no anti-tiling of any
kind**: a 2 m texture tile repeating across a 1024 m heightfield, which is the banding in his frames. The
terrain shader now uses Quilez texture repetition -- a noise picks one of 8 rotated, rescaled copies of the UV
per region and cross-fades at the edges, with normals un-rotated so bumps still light correctly -- plus macro
brightness and hue variation so the vale is not one flat green. Gating the mud and gravel fetches on their own
weights paid for it in the common case: open grass went 9 texture fetches to 6.

**D-048 (2026-11-19) the sea is only where the land is below it.** PLAN_W22 §3 specified the sea as a
`waters` row whose level answers everywhere, and that is what S0-W built. It drowned the Hearth. The
chamber sits at the world origin under the Mirror Pond with its floor near -16.4 m, 4.4 m below the
-12 m sea, so the one interior the player must reach to finish the game filled with water: wade at
-12.5, swim and drown from -13.4. The rule is now that a sea body answers no water at a point whose
heightfield ground stands at or above `sea_level`. Chosen over bounding the sea to a coast radius
because a radius would flood Sprint 2's catacombs and cellars, which sit *outside* any coast line
under domes at +10 and +44 m, and would need this decision taken again. It also keeps the Farrow's
lagoon drowned, which is the point of a drowned village: its floor really is below the sea. The
margin that was hiding this is the finding worth keeping — **the lowest ground inside the ridge is
the pond floor at -11.609, clear of the sea by 39 cm**. `tests/test_s0_sea.gd` fails if that clearance
ever falls below 0.25 m, so deepening the basin or raising the sea reports itself instead of
quietly drowning the Hearth. Note for future levels: a `Water` given a bare `rebuild()` with no
ground still has a sea everywhere; use `build_area` or `set_ground`.

**D-049 (2026-11-19) the stamina regen delay runs from the last spend, and landing does not restart
it.** `test_w22_swim.gd` asserted that a swimmer reaching the shallows still waits the full 0.6 s
regen delay, and it failed. The comparator was correct and the test had over-ticked by one frame; the
underlying question was whether a landing frame should re-arm the delay. It should not. The delay
means "time since stamina was last spent", and the last spend was the final swim stroke, so the hold
is whatever remains of it. Re-arming on landing would be a special case with nothing behind it. The
test's claim -- the swim is paid back on land, not instantly -- is unchanged; its control is that a
system with no delay reads a full gauge at the hold. No gameplay code was changed.

**D-050 (2026-11-19) the sea plane is discarded inside radius 526, in the shader.** The sea is drawn
as one 1400 m plane following the player, with `cull_disabled`, so it is visible from below as well
as above. Terrain does not hide it everywhere: at the Hearth's terrain hole the sheet crosses the
open stairwell about 0.6 m under the basin floor, where there is no ground to occlude it, and the
camera passes through it. A visibility toggle keyed on the player cannot fix that -- the worst view
is from the drained basin floor at -11.44, which is *above* sea level, looking down the shaft -- so
the sheet has to be absent from the world rather than from one viewpoint. The shader discards sea
fragments inside 526 m of the Vale's origin. It throws away nothing real: the ground does not fall
below -12 until r ~ 635, so every discarded pixel was already a lie by D-048's rule. 526 is the
radius `test_w22_islands.gd` already uses for the byte-identical Vale -- one number, two systems.
