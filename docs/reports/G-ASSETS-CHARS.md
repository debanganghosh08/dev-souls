# G-ASSETS-CHARS — characters, creatures, animations, items (research only, 2026-12-24)

Checked: each Poly Pizza pick was downloaded (HTTP 200, content type `gltf-binary`), its page read for licence and its glTF JSON parsed. No game files changed. Nothing was run or imported in Godot.
Full ids, URLs, sha256, dest paths and clips: `<session temp>/char_candidates.json` (43 entries). Previews: `…s2\dl\previews\*.png`. Downloads (~100 MB): `<session temp>/dl\` (temp folder, copy what you keep).

## Recommendation: stay with wick's family (Quaternius, 62-joint `CharacterArmature`)
**Main cost:** no animation library found drops onto this rig. Until a retarget works, the family has only its 24 clips: **no block, climb, swim, sit, talk or torch**. That retarget is the top risk (feet parented to Root, three bind groups, different bone names).
- 11 more models on Poly Pizza have **the same 62 joint names and parent chain as wick.glb**; all CC0, flat materials, no textures, 24 clips each.
- Joints: Root, Body, Hips, Abdomen, Torso, Chest, Neck, Head; .L/.R Shoulder, UpperArm, LowerArm, Wrist, Index1-4, Middle1-4, Ring1-4, Pinky1-4, Thumb1-3, UpperLeg, LowerLeg, Foot, PT.
- **Three bind groups** (inverse bind matrices): (a) wick, `ZwF0`, `nIIt`, `qJ2g`; (b) King, Farmer, Worker, Hoodie, Casual, Suit, Bare-chest; (c) `5EGW` backpack alone. Farmer vs wick rest rotation differs up to 90° on arms/legs. Each GLB carries its own clips, so this is fine as shipped. Sharing clips or mesh parts across groups needs a retarget (UNVERIFIED).
- Foot.L/R are children of **Root**, not LowerLeg. Retargeting an FK library will leave feet behind unless this is handled.
- Parts are separate meshes (Head/Body/Legs/Feet), so NPC variants can be mixed within a bind group (engine swap UNVERIFIED).
- Clips (all 12 and wick): Idle, Idle_Neutral, Idle_Sword, Walk, Run, Run_Back/Left/Right, Roll, Sword_Slash, Punch_L/R, Kick_L/R, HitRecieve(_2), Death, Interact, Wave, Gun_* (ignore).
- Look: about realistic proportions, smooth flat colour. Passes in fog. Several outfits are **modern** (T-shirt, sneakers, suit, hi-vis): recolour to muted wool/leather; skip suit and hi-vis.

## Humanoids
| Name (Poly Pizza id) | URL https://poly.pizza/m/… | Licence | KB | Bones | Clips | Tris | Fit | Pick |
|---|---|---|---|---|---|---|---|---|
| King, armoured | I1gTjmuK2m | CC0 | 1957 | 62 | 24 std | 11100 | 4 | yes |
| Adventurer + backpack | 5EGWBMpuXq | CC0 | 1898 | 62 | 24 std | 10198 | 4 | yes |
| Farmer (hat) | 7pn3R6hPvE | CC0 | 1338 | 62 | 24 std | 5476 | 4 | yes |
| Adventurer, woman | ZwF0K7WBmu | CC0 | 1548 | 62 | 24 std | 6808 | 4 | yes |
| Woman in dress | nIItLV9nxS | CC0 | 1456 | 62 | 24 std | 6108 | 3 | yes |
| Woman, top/trousers | qJ2gsTUBHL | CC0 | 1494 | 62 | 24 std | 6424 | 3 | yes |
| Casual man | kZ3DmIoGip | CC0 | 1397 | 62 | 24 std | 5776 | 3 | yes |
| Hoodie youth | gKLBoRsyKe | CC0 | 1422 | 62 | 24 std | 6206 | 3 | yes |
| Bare-chest man | DojKLcO34E | CC0 | 1469 | 62 | 24 std | 6574 | 2 | yes (recolour) |
| Skeleton, slim | wODZYCgX5Z | CC0 | 174 | 12 | Idle, Running, Attack, Death, Spawn | 1810 | 3 | yes |
| Suit / Worker | JFrLIKqvCH / Yg2bQZO6Hj | CC0 | ~1400 | 62 | 24 | ~6000 | 1 | no (modern) |
| Skeletons, armed | yq5ATpujSt, 1XZD9GK6Kj | CC0 | 773/646 | 58 | ~15 | 14260/11668 | 1 | no (chibi) |
| Zombie | VlXjG0N8Eg | CC0 | 958 | 50 | Crawl, Walk, Attack… | 7822 | 1 | no (bright green, big head) |
| Giant/Goblin/Demon/Orc, Monk, wizards, Ghost | in scratchpad `s2\tools\pp.json` | CC0 | 87-500 | 4-43 | 0-14 | 1.6-11k | 1 | no (toy/creature) |
| Modular men/women set 2 (31 joints) | zMyPlQXBzq etc. | CC0 | ~480 | 31 | Sit, Clap, SwordSlash | ~2000 | 2 | no (modern, second rig) |
| KayKit Skeletons ×4 (GitHub, LICENSE.txt CC0) | github.com/KayKit-Game-Assets/KayKit-Character-Pack-Skeletons-1.0 | CC0 | ~4700 | 41 | **95** | 4.6-5.9k | 1 | no |
| KayKit Adventurers (Knight, Rogue_Hooded) | …/KayKit-Character-Pack-Adventures-1.0 | CC0 (LICENSE.txt read) | ~3600 | 41 | 76 | 6-7k | 1 | no |

KayKit is badly toy-like: head joint at 1.24 of a 2.2-2.3 tall model (top taken over all meshes, so head plus hat is approx. 45%). Excellent clips, wrong look. 
Other sources: **Universal Base Characters** (quaternius.com) has its download button only on itch.io: not script-fetchable as far as checked (OpenGameArt slug 404). **Kenney** animated characters, CC0 zip 718 KB at opengameart.org/sites/default/files/kenney_animated-characters-1.zip: found, not inspected.
**KayKit Dungeon Remastered** (203 gltf/glb; bottles, candles, banners) and **Halloween Bits** (63; bones, coffins, graves, candles): GitHub, LICENSE.txt CC0; static props worth taking for the catacombs, not downloaded, fit UNVERIFIED (flat KayKit style).

## Animation libraries (both CC0, License.txt in zip, direct zip from opengameart.org/content/universal-animation-library[-2])
| Library | Zip KB | Bones / naming | Useful clips | Fit |
|---|---|---|---|---|
| UAL1 Standard (46) | 14200 | 53, `DEF-*` | Sword_Attack, Sword_Idle, Hit_Chest/Head, Death01, Roll, Swim_Fwd/Idle, Sitting_*, Idle_Talking, Idle_Torch, PickUp, Crouch, Push | 4 |
| UAL2 Standard (43) | 10017 | 65, UE style (`pelvis`, `spine_01`) | Sword_Regular_A/B/C/Combo, Sword_Block, Idle_Shield, Shield_OneShot, Hit_Knockback, Idle_Lantern, ClimbUp_1m, Zombie_Idle/Walk/Scratch, OverhandThrow, Consume | 5 |

Neither matches wick by name, and they do not match each other. `Mannequin_F.glb` in the UAL2 zip is the one model here using UAL2's joint names. Use Godot's BoneMap/SkeletonProfileHumanoid retarget; quality UNVERIFIED, test one clip first. **Not found:** ladder-climb loop, bow draw (KayKit has `2H_Ranged_*` clips, probably crossbow: UNVERIFIED).

## Creatures
| Name | Source id | KB / bones / tris | Clips | Fit | Pick |
|---|---|---|---|---|---|
| Spider | yRYJiAJyiM | 438/39/2712 | Idle Walk Attack Jump Death | 4 | yes |
| Rat | iltq5bVNaV | 537/31/4004 | Idle Walk Run Attack Death | 4 | yes |
| Bat | hNO9XvjlKa | 226/23/1046 | Flying Attack Hit Death | 3 | yes |
| Snake | x9x0viZs8V | 211/15/1618 | Idle Walk Attack | 2 | yes |
| Sheep | rgJXF570ZK | 218/16/2528 | Idle Walk Run Headbutt Death | 2 | stand-in |
| Fish | BEcU9rjiAq | 79/6/686 | Swim | 3 | yes |
| Goat | OGA 3d-goat-animation-for-game `.blend` CC0 | 1743 | walk run attack die swim… | UNVERIFIED | blocked on Blender |
| Boar | OGA boar `.blend` CC0 | 1739 | attack walk default | UNVERIFIED | blocked on Blender |
| Raven (crow) | OGA raven-0 `.blend` CC0 | 1585 | fly stand | UNVERIFIED | blocked on Blender |
| Crab, Pigeon, blob/flying monsters, Pig, Bull | Poly Pizza | | | 1-2 | no (Bull fine as livestock) |

`.blend` candidates cannot be imported until converted to glb with Blender (not found on this machine); clip names come from raw file strings. No CC0 gull, owl or vulture found on Poly Pizza (other sources not searched for these).

## Items (Quaternius, static, CC0; lantern is Kay Lousberg) — fit 4, pick yes
Sword 9lLmH8Et4K / ajOJ2NLz5m · Axe o54NXjRI4V / uHXdfMmO8g · Spear fH1zmvjPNx · Dagger kSMpR711Y2 · Hammer UIXvQ73DS1 · Bow QnpqjLSKFU + Arrow Rt48KEPDGt · Staff PnGRvO4Lwd · Shields lWajrVXcnA / xoHSnOjsBG · Torch pNsfJzhXiD (WGsvr4KOZd is a flashlight: no) · Lantern CtHBJ1ufeW · Potion WJxYta4Z96 (white, tint it) · Keys h5nke04hRD / y3bSVdIjTh · Book Qkvcgg5tpj / JEDMpG0UIR · Scroll MWGB9nxMIc · Bone uMs0lDp1u3 · Ring xs1ULyDMUb (gaudy, fit 2).

## Mapping (all under assets/models/)
| Need | File | Treatment |
|---|---|---|
| Castle guard (heavy) | characters/knight_crowned.glb + shield_heater, spear | hide gold crown surface, dark steel, scale 1.1 |
| Hunter pack | animals/wolf.glb (owned) | darken; human variant: man_tunic + axe_small |
| Ranged (causeway) | characters/woman_ranger.glb + bow | hood/grey tint; no draw clip |
| Drowned one (water) | characters/man_barechest.glb | grey-green wet shader; later UAL2 Zombie_* |
| Catacomb undead | enemies/skeleton.glb | own rig and clips |
| Boss, Keel | knight_crowned ×1.5 + hammer_boss | |
| Boss, Farrow (catacomb) | skeleton ×2.2 + axe_double | 5 clips only |
| Boss, Spine | animals/spider.glb ×4 | |
| 1 Maren | woman_dress | grey hair, drab; no true old-age model |
| 2 Ser Aldous | knight_crowned | hide crown |
| 3 Bell-Ringer ghost | man_tunic | translucent ghost shader |
| 4 Pell | youth_hood ×0.65 | head bone slightly larger; no child model |
| 5 Oduya | woman_tunic | cloak colours; wick's Medieval_Head possible |
| 6 Bram / 12 Tam | man_tunic / man_tunic | same face suits brothers (retint one) |
| 7 Bog Fisher | farmer | |
| 8 Deer-Speaker | woman_ranger | earth greens |
| 9 Salt merchant | traveller_pack | its own bind group: no part mixing |
| 10 Vesna | woman_tunic | blindfold mesh needed |
| 11 Prophet | man_barechest | sunburnt, grime |
| 13 Pilgrim | wick.glb parts recoloured + staff | monk model on Poly Pizza is not humanoid-realistic |

Gaps: true old man/woman, child, monk, hermit, realistic skeleton with armour, golem, ladder and bow clips. Genders above for NPCs the docs do not specify are a casting suggestion only.
