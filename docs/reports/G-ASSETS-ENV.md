# G-ASSETS-ENV: CC0 environment art (research, 2026-12-24)

**91 manifest entries (71 assets + 19 alpha maps + 1 metal map).** Fetch-script dry-run: **589.9 MB** by default, **664.7 MB** with `--include-optional` (`fir_sapling_medium`), against a ~900 MB budget.
JSON: `<session temp>/env_candidates.json` (session temp: copy it soon). Nothing was downloaded into the project.

## Fix these first
1. **`tools/fetch-assets.mjs` currently rejects every Poly Haven asset** ("no JSON-LD licence block", also on owned `fern_02`). The page tag is now `<script type="application/ld+json" data-next-head="">`. In `readPolyhavenLicence` change `ld\+json">` to `ld\+json"[^>]*>`. With that change in a scratch copy, all 91 entries passed the CC0 check, 0 failed.
2. **Alpha cut-outs are missing from these glTFs** (JPEG base colour). Owned `fern_02`, `shrub_02`, `shrub_03` are `MASK` materials with no alpha, so likely solid cards (not checked in-engine). The JSON adds `type:"maps"` PNG alphas into each `textures/`; **code must still plug them into the material** (as `tree_materials.gd` does).
3. glTF is full resolution only (no lower LOD reachable by the script). Rely on Godot import LODs, visibility ranges, MultiMesh; decimate the heavy ones.

Sizes: MiB from API, glTF+includes (models) or diffuse+nor_gl+rough+AO+disp (textures). Tris: `API polycount / counted from .gltf` in thousands (API figure is often unrelated). Model MB is at the recommended res; rock 1k/2k are in the API. Metres come from API `dimensions` (assumed mm, third axis up). All Poly Haven. Order = value per MB.

## Rocks and cliffs
| id | what | k tris | MB | res | use | pick |
|---|---|---|---|---|---|---|
| namaqualand_cliff_01 | 8x5 m fractured crag | 177/94 | 10.7 | 2k | hill flanks, stacks | YES |
| rock_face_01 | 7 m layered face | 20/20 | 9.7 | 2k | cheap cliff cladding | YES |
| rock_face_02 | 5 m layered face, mossy | 30/30 | 10.6 | 2k | cliff cladding | YES |
| namaqualand_cliff_02 | 20 m blocky cliff | 364/194 | 14.8 | 2k | break up domes | YES |
| mountainside | 10x10 m jagged wall | 288/153 | 14.7 | 2k | tall walls | YES |
| coastal_cliff_01 | 92 m shore cliff strip | 866/462 | 19.9 | 2k | island rims | YES (decimate) |
| namaqualand_boulder_04 | 2.5 m boulder | 111/59 | 3.5 | 1k | slopes | YES |
| namaqualand_boulder_05 | 1.4 m low rock | 118/90 | 4.5 | 1k | slopes, shore | YES |
| boulder_01 | 1.8 m boulder | 124/66 | 5.5 | 1k | paths | YES |
| namaqualand_rocks_01 | 4 small rocks | 161/86 | 4.6 | 1k | scatter | YES |
| namaqualand_stones_01 | 5 pebbles/stones | 107/70 | 4.0 | 1k | scatter (short range) | YES |
| rock_07 | small stone | 28/15 | 2.1 | 1k | rubble | YES |
| coast_rocks_01 | 60x42x3 m shore shelf | 1275/680 | 20.7 | 1k | shoreline | YES (decimate) |
| coastal_cliff_02 / coast_land_rocks_02 | cliff / shore rocks | 1769/943, 2421/1291 | 27.8 / 37.8 | 1k | - | no (too dense) |

## Trees, dead wood
| id | what | k tris | MB 1k / 2k | use | pick |
|---|---|---|---|---|---|
| island_tree_02 | gnarled broadleaf, 3.4 m tall, 8 m wide | 1762/1072 | 44.0 / 56.4 | hero tree (scale up) | YES (decimate) |
| fir_sapling_medium | 3 real firs, up to 9 m | 2308/1534 | 74.4 / 83.5 | hero conifers, replaces black strips | **optional, over 60 MB limit** (recommended; decimate) |
| pine_sapling_small | 3 pines, 1.3 m | 398/398 | 20.9 / 30.7 | young growth | YES |
| fir_sapling | 3 firs, 1.3 m | 433/433 | 24.2 / 33.0 | young growth | YES |
| searsia_lucida | leafy shrub-trees, 2.3 m | 842/377 | 18.9 / 23.6 | island scrub | YES |
| dead_quiver_trunk | 2 m bare trunk | 34/18 | 2.2 / 7.0 | dead trees | YES |
| pine_roots / single_root | surface roots | 163/163, 114/61 | 9.3, 3.7 / 25.5, 8.8 | tree bases | YES |
| tree_stump_02 / dry_branches_medium_01 | stump / branches | 62/62, 17/17 | 4.3, 3.1 / 12.4, 10.3 | debris | YES |
| island_tree_01 / tree_small_02 | 5 m / 4.7 m broadleaf | 3730/1599, 4653/2062 | 63.3, 96.3 / 76.1, 110 | - | no |
| pine_sapling_medium / fir_tree_01 / pine_tree_01 | large scans | 9785, 7854, 17427 (API) | 255, 465, 914 / 266, 487, 937 | - | no (D-009) |

## Ground cover (all 1k; MB excludes the sub-1 MB alpha)
| id | what | k tris | MB | use | pick |
|---|---|---|---|---|---|
| grass_medium_02 | dry dark grass clumps | 1044/8 | 0.8 | main grass | YES |
| grass_bermuda_01 | sparse/dead tufts | 224/1 | 1.4 | barrens, ash | YES |
| grass_medium_01 | lush grass clumps | 1607/25 | 2.9 | vale | YES |
| moss_01 | moss cards | 246/0.2 | 0.9 | rocks, ruins | YES |
| shrub_04 / shrub_sorrel_01 | low plant / sorrel | 48/27, 3/3 | 1.8 / 1.1 | filler | YES |
| weed_plant_02 / celandine_01 | weeds / small leaves | 17/11, 1747/9 | 2.0 / 1.5 | path edges | YES |
| nettle_plant | nettle | 46/31 | 2.4 | ruin bases | YES |
| periwinkle_plant | trailing plant | 67/34 | 2.8 | - | no (blend material, no alpha file) |
| shrub_01 | low shrub | 282/156 | 6.6 | bushes | YES |
| bark_debris_01 | bark litter | 363/193 | 7.7 | forest floor | YES (near only) |

## Props (1k unless noted)
| id | what | k tris (counted) | MB | use | pick |
|---|---|---|---|---|---|
| modular_fort_01 | 22 stone wall/tower pieces | 28/28 | 35.9 (2k) | **replace box ruins** | YES, 2k |
| gothic_statue | crowned chained figure 1.7 m | 28/28 | 3.8 | shrines, bosses | YES |
| stone_fire_pit / large_iron_gate | fire ring / iron gate | 4/4, 38/38 | 2.4 / 3.0 | bonfires, gates | YES |
| ceramic_pot, WoodenTable_01 | lidded clay pot, long old table | 3.6, 1.0 | 1.6 / 0.5 | camps, interiors | YES |
| wooden_stool_01, Lantern_01 | worn stool, hurricane lantern | 11, 34 | 0.9 / 1.4 | interiors | YES |
| wooden_barrels_01 | barrels and broken pieces | 33/33 | 7.1 | wreckage | YES |
| wooden_bucket_01, wooden_crate_02 | bucket, crate | 5, 5 | 2.2 / 2.1 | camps | YES |
| wooden_bookshelf_worn | empty shelf | 10 | 2.6 | interiors | YES |
| brass_candleholders, brass_goblets | candles, goblets | 42, 10 | 9.1 / 4.6 | altars | YES |
| kite_shield, antique_estoc, ornate_medieval_mace, ornate_war_hammer, wooden_axe_02 | arms | 10, 8, 15, 5, 2 | 3.6 / 2.4 / 2.6 / 2.0 / 2.1 | items, corpses | YES |
| dutch_ship_medium | sailing ship (+sail alpha) | 69/69 | 8.3 | wreck, harbour | YES |
| modular_wooden_pier | pier pieces | 85/85 | 7.5 | island docks | YES |
| ship_pinnace / wooden_candlestick | big ship / candlestick | 168, 213 | 20.1 / 8.0 | - | no |
| barrel_03, wooden_table_02, ceramic_vase_01/02, book_encyclopedia_set_01 | blue oil drum, new table, white vases, encyclopedias | - | - | - | no (modern look) |

**No match seen in Poly Haven's model list:** gravestones, pillars, skulls/bones, carts, chains, ropes, wells, mushrooms, reeds, ivy, bare full-size dead trees. Make these procedurally or in Blender.

## Textures
| id | use | 1k / 2k MB | pick (2k) |
|---|---|---|---|
| rock_face_03 | cliff A, triplanar on terrain slopes | 3.5 / 13.7 | YES |
| dark_rock | cliff B, stacks | 2.9 / 10.7 | YES |
| cliff_side | red stratified rock, barrens | 2.8 / 10.1 | YES |
| seaside_rock | coastal rock | 3.3 / 12.9 | YES |
| ganges_river_pebbles | shingle beach | 3.6 / 13.0 | YES |
| medieval_wall_02 / rabdentse_ruins_wall | ruined walls | 3.4, 3.7 / 13.1, 14.2 | YES |
| castle_brick_07 / mossy_stone_wall | castle brick / mossy stone | 2.6, 3.7 / 9.9, 14.1 | YES |
| forrest_ground_01 / mud_forest | dark forest floor / wet mud | 3.3, 3.9 / 12.5, 15.1 | YES |
| burned_ground_01 / withered_grass | ash / dead grass | 2.4, 4.9 / 9.3, 20.0 | YES |
| snow_02 / old_planks_02 | snow / old planks | 1.9, 1.4 / 8.1, 6.0 | YES |
| rusty_metal_04 | rusty iron (+`Metal` map entry) | 3.1 / 11.2 | YES |

Desert sand is already owned (`red_sand`).

## HDRIs (sky colour reference only; script cannot fetch `.hdr`, not in JSON)
| id | mood | 1k / 2k MB |
|---|---|---|
| kloofendal_overcast_puresky | grey day | 1.1 / 4.1 |
| overcast_soil_puresky | flat overcast | 1.1 / 4.4 |
| rogland_overcast | cold overcast | 1.4 / 5.7 |
| qwantani_dusk_2_puresky | dusk | 1.1 / 4.4 |
| qwantani_night_puresky | night | 1.3 / 5.2 |
| rogland_moonlit_night | moonlit night | 1.6 / 6.4 |

## Other sources and limits
- ambientCG (licence page states CC0): leaf atlases `LeafSet029`/`LeafSet017` (3.8 / 3.7 MB, 1K-JPG) returned for "ivy"; look not verified. Script has no ambientCG source and cannot unzip.
- "What it is" rests on names, tags and dimensions; previews were viewed for only some. In-engine look and performance are UNVERIFIED.
