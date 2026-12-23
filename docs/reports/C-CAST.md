# C-CAST: ten kinds, three bosses, twenty-eight people

## Kinds (`data/enemies.json`; blows are damage / wind-up in seconds)
| Kind (posts) | Health / poise | Chase m/s | Blows | Trick |
|---|---|---|---|---|
| castle_guard, Morrow Guard (15) | 120 / 46 | 3.1 | cut 18/.62 > back cut 16/.42, overhead 28/.95, bash 9/.5 | shield up 3 swings in 4, eats 80 % from the front |
| ruined_soldier (36) | 78 / 24 | 3.3 | slash 15/.66 > double 12/.6, lunge 22/.9 | rarely blocks or steps back |
| hunter, Holt Hunter (14) | 70 / 20 | 4.9 | chop 14/.52 > 13/.36, leap 22/.7 | fast axe, steps back |
| archer (11) | 52 / 14 | 3.6 | arrow 16/1.05, kick 9/.5 | keeps its distance, arrow flies where it looked |
| drowned (29) | 105 / 52 | 1.45 | rake 20/.85, fall on 30/1.1 | slow, hard to stagger, wades |
| skeleton, Unquiet Bones (25) | 48 / 10 | 2.7 | hew 16/.72, rush 21/1.0 | breaks at a touch, comes in numbers |
| giant_spider, Fen Weaver (11) | 66 / 26 | 3.9 | stab 15/.6, pounce 22/.85 | jumps from 3-7 m |
| rat (15), bat (8) | 16, 20 | 5.0, 4.8 | bite 7/.46, swoop 9/.7 | packs; the bat flies |
| wolf, Vale Wolf (17) | 58 / 14 | 5.6 | snap 12/.5, spring 18/.7 | the old Wolf scene is untouched |

At most two attack at once (bosses besides); nothing outruns a sprint; active windows are 0.25 s or less, so a roll passes them.

## Bosses (bar and name at the bottom of the screen, two phases, flag saved, unique drop)
| Boss | Where (arena) | Health | First half | Second half adds | Drop id / flag |
|---|---|---|---|---|---|
| Hadrec, Who Held the Keel | Keel hold (-337, 839), 19 m | 760 | sweep, return, fell 38, charge | earthfall (jump it), three blows | `keel_hammer` / `boss_keel_down` |
| The Unlaid | Sallow catacomb, deep hall (521, 814, floor -9.5), 14 m | 620 | hew x2 or late, rush | grave slam, calls bones | `unlaid_axe` / `boss_unlaid_down` |
| Mother of the Reef | Spine, the flat behind the stacks (894, 34), 24 m | 700 | stab x2, pounce, spit x3 | whirl, calls two spiders | `reef_fang` / `boss_weaver_down` |

**I-ITEMS: `keel_hammer`, `unlaid_axe`, `reef_fang` are not in the item files yet.** Unknown ids are passed over silently, so the bosses drop nothing until they are.

## People (`data/npcs.json`, placed in `data/spawns/vale.json`)
The thirteen: Maren (57, 84), Aldous (192, -128), bell-ringer (92, 134), Pell (67, 55), Oduya (120, 281), Bram (-118, 65), bog fisher
(-124, -58), deer-speaker (0, 210), salt merchant (-164, 262), Vesna (-248, -222), prophet (-232, 14), Tam (60, 236), pilgrim's shade
(98, 58). Fifteen townsfolk: eleven in and round Morrow (sweeper, water carrier, two talkers, smith's hand, gate watch, reaper, planter,
fold boy, market wife, a drunk), two at Greyhollow, two at the ferry. They idle or walk a round, turn their heads and then themselves to the
player, and say the next of 3-5 lines per press through the existing prompt and reading panel. Villagers in `data/sites` stay; the
director also ties them to the HUD, because sites stream in after the HUD has looked, and until now their lines went nowhere.

## Placement: 184 enemies, streamed
Vale roads lightly, castle, siege ground, camps, woods, graves and fords heavily; Farrow, Keel, Spine, and W-GATES' Cinder, Sallow with its
catacomb, and Hoar. None within 42 m of the start or in a village. Within 80 m a body is made (one a frame, nearest first, 25 at most) and
let go past 105 m. Beyond 26 m it thinks every third physics frame, beyond 50 m every eighth. The fallen return on a rest (the clock leaps
0.4 h or more) or on the player's death; bosses do not.

## Data formats
- **Kind**: one entry in `data/enemies.json` `kinds`: `name hp poise radius height walk chase strafe turn sight hear leash prefer aggression
  block block_cut dodge keep_off fly wade`, `look`, `clips {idle walk run death stagger guard roar}`, `loot {item: chance}`, `boss {id line
  phase_at roar speed_up summon}`, `moves [{id clip windup active recovery damage reach arc min max weight cooldown lunge heavy slam next phase shot}]`.
- **Look**: `model`, `paint {material: "#hex class"}`, `hat`, `wear`, `right/left/back` (ids of `gear`), `shrink`, `scale`, `grime rust damp lift`.
- Nobody hostile within 22 m of a waygate (lead, checked by `test_main_quest.gd`; eight posts removed).
- **Spawn**: `{"id","kind","x","z","yaw","patrol"[,"y"][,"arena"]}`; `y` only on a built floor. `tools/place_cast.gd` finds the spots and
  writes the file. **If an island is moved, run it again**: island posts follow their island's centre. Hand edits are fine, the test checks every row.
- Code: `scripts/systems/enemies/` (Enemy body, EnemyBrain pure state machine, CastLook/CastWear/CastAnim dress and move it, CastDirector streams).

## Clips
43 clips of the Universal Animation Library (CC0, OpenGameArt) retargeted to the three humanoid rigs:
`python tools/retarget_ual.py`, then `godot --headless --path . --script tools/build_anim.gd` writes `assets/anim/ual_{a,b,c}.res` (git-ignored
like all assets; sources in `.cache/ual/`). Every clip names a native stand-in, so the cast still moves without these files.
24 CC0 models from Poly Pizza added to `tools/assets.json`; `CREDITS.md` regenerated. No Blender used.

## Player
`wardrobe.gd` `_lift_clothes()`: cloth 1.7 times lighter with a faint rim. By day no longer a black shape; glowing and very light materials are left alone.
`Melee.apply_hits` now adds the target's `girth` (new field on `Damageable`, 0 for all but wide bodies): bare hands could not reach the Weaver.

## Checks (no pins to change)
- Whole suite, 04:50: **735 passed, 1 failed**. The failure is `test_i_items.gd`: `quest_fragment_windmill` has no floor under it (quest work, not
  the cast). `test_main_quest.gd` did not load in that run (`assert_almost_eq` does not exist in the test base), so it was not tested.
- `tests/test_c_cast.gd`: 21 passed, 0 failed (every row on real ground, bosses, drops, reach, nobody friendly within an enemy's sight).
- Headless fight probe, all 13 kinds, a wall between them and a standing player, then the player hits back bare-handed: every kind
  got round (or shot over) the wall and hurt the player. All ten ordinary kinds and the Weaver (78 s) were killed; Hadrec and the Unlaid were at 23 % and 12 %
  after the probe's 90 s, both in phase two. A first body costs 3-50 ms (now paid at load), the next ones about 1 ms.
- Seen in the Vale: all ordinary kinds in a line by day and dusk, all people by day, all three boss fights with their bar, a soldier and an
  archer fighting, posts on the Cinder, Sallow and Hoar. GPU 10-20 ms at 960x540 with 10-18 enemies alive.

## Known flaws
- **The catacomb is only partly dry (W-GATES).** The mire's `dry` circles cover the stair and the deep hall, not the ossuary, rest, drowned and
  embalmers' rooms: `Water.depth_at` gives 5.6 m on those floors, so the player would swim there on the way to the Unlaid. Circles cannot
  fix it (the ground above is under the mire); the query has to know the asker is below the ground. Enemies there already ignore it.
- No fog wall: a boss can be left by walking out of its ring; it then goes home and heals.
- No navmesh: feelers get a body round walls and huts, not through a maze; after 6 s without progress it gives up.
- Skeletons' limbs part a little at hip and shin in wide strides. The archer's clip is a one-armed aim, without a draw.
- The recoloured, smaller arrow is hit-tested but I have not seen it in flight since the change.
- Dusk and night are very dark; figures there show mostly as a thin rim. People were looked at by day only.
- Nothing on the Between; the third wolf of `farrow_far` found no level ground and is left out.
