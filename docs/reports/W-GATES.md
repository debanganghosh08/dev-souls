# W-GATES: three islands, the waygates, the Between

## Where things are (world x, z; north is -Z)
| Place | Island row (centre, radius/shore, top) | Gate site (at, yaw) | Berth (`gates_moorings`) |
|---|---|---|---|
| The Cinder (NE) | `cinder` (832, -560), 105/55, +4 | `gate_cinder` (783, -511), 135, **awake** | `cinder_landing` (724.66, -452.66) |
| The Sallow (SE) | `sallow` (480, 830), 120/40, -4.15 | `gate_sallow` (410, 758), 43.2 | `sallow_landing` (374.59, 719.11) |
| The Hoar (W) | `hoar` (-840, 230), 90/60, +6 | `gate_hoar` (-840, 239), 90, on the crown | `hoar_landing` (-698.8, 230) |
| The Between | `between` (250, -900), 19/50, +60 | `between_hall` (hub) | none: no boat can land |
| Vale / Farrow / Keel / Spine | (existing) | (65.9, 106.6) **awake**, 35 m S of spawn / (-652, -648) / (-352, 884) / (845, 38) **awake** | (existing) |

- Cinder: forge-temple `cinder_forge` (806.5, -534.5), door to the SW; pylons `cinder_mouth` (825.6, -553.6);
  crater `cinder_arena` at K = (856, -584): floor about +4, 34 m clear radius, wall +28 (`cinder_rim`), open to the SW.
- Sallow: standing water `sallow_mire` at -3.9 over ground at -4.15; raised path `sallow_causey` from the gate's
  knoll to the hill (506, 816, top +2.85); `sallow_chapel` + `sallow_graves` + `sallow_catacomb` all at (506, 814).
- Catacomb (chapel-local x, z; floor local y -12.4 = world -9.55): stair down from the chapel floor through terrain
  hole `[494, 812, 8, 4]` to vestibule (-31.5..-21.5, -4..4); ossuary (N), rest (W), drowned (SW), embalmers (S),
  deep_hall (0..24, -12..12, 7 m high = world 506..530, 802..826). Shortcut `c_short` embalmers -> vestibule:
  door `sallow_shortcut_door` locked by flag `sallow_shortcut_open`, lever `sallow_bar_lever` in the embalmers' room.
- Hoar: shelf +6, crown +34 (`hoar_crown`); `hoar_stair` foot (-777.6, 230), 3 flights west, 28 m; `hoar_monastery` (-846, 230).

## Data format
- A gate is ONE site row with a `gate` block, in any `data/sites/vale*.json` (reader: `scripts/systems/waygates.gd`):
  `{"id": "gate_x", "layout": "res://data/structures/gates/waygate.json", "at": [x, z], "yaw": deg, "island": "...",
  "gate": {"id": "x", "name": "The X", "awake": true},
  "props": [{"scene": "res://scenes/props/waygate.tscn", "at": [0, 0.25, 0], "yaw": 0, "set": {"gate_id": "x"}}]}`
  `awake` = lit from the start; `hub: true` = the Between itself; `arrive: [x, y, z]` = site-local landing
  (default 3.4 m in front of the arch). Woken state is the flag `gate_awake_<id>` (ordinary Flags, ordinary save).
- **To add a gate: add that one row.** The hub (`scripts/systems/waygate_hub.gd`) raises an arch for it on its ring
  next time it is built; give `gate.name` a matching region in `data/places.json` (test checks it).
- Ground look: `material.biomes` in `data/areas/vale.json`, max 6 rows: `{name, centre, radius, feather, tint,
  strength, rock_tint, rock_grey, ember, snow, wet, grass}`; read by `terrain_material.gd` -> `terrain.gdshader`
  (uniform arrays `biome_*`), and `grass` (0..1) by `vale.gd` `_biome_grass`. Reeds: zone `sallow_reeds` in
  `data/grass/zones_vale.json`.
- Travel: `WaygateTravel.place()` = `Terrain.update_streaming(dest)` -> `level._settle_streams(dest)` ->
  `PlayerController.warp(pos, yaw)` (new public method), inside a 0.45 s fade.
- Also new: pool rows in `waters` may carry `dry: [[x, z, r]]` (`Water.disc_with_dry`); `scenes/props/marsh_mist.tscn`.

## Checks run
- `tests/test_w_gates.gd`: **8 passed, 0 failed** (one-row gate format + hub arches; wake -> real SaveGame save ->
  wipe -> load -> awake; journey order terrain/settle/warp; every arrival on a slab on land; islands clear of each
  other, the coast and the map edge; catacomb buried, stair through the hole, walk through all 6 rooms, shortcut;
  three berths by the S1-C hull rules; mire dry under the hill).
- Full suite (93 files, capped runner): **724 passed, 10 failed**: 8 are the pins below, 2 are `test_treegen.gd`
  (builder G-TREES's files, untouched by me). `test_site_placement`, `test_sites`, `test_ground_probe`,
  `test_firelight`, `test_grass_sprint` and `test_interaction` (child headless runs of vale/greybox) pass.
- Looked at (8 rounds, 28 views) and fixed from looking: brown ash, white gate film, mossy Hoar rock, the mire
  sheet cutting through the hall and stairwell, grass through the chapel floor.

## Pins that must change (existing tests, not edited)
1. `tests/test_w22_islands.gd` `test_islands_rise_from_the_sea_and_fall_back_into_it`: `islands().size()` 3 -> **7**.
2. same file, const `NEW_CRESTS`: append `"cinder_rim", "sallow_rim", "sallow_hill", "sallow_causey",
   "sallow_knoll_1".."sallow_knoll_6", "sallow_pool_1".."sallow_pool_5", "hoar_crown"` (13 -> **29** names; the
   `crests().size()` assert then expects **37**).
3. `tests/test_terrain_holes.gd` `test_every_real_vale_hole_...`: `holes.size()` 2 -> **3**, and the "housed" list
   needs a third site `{"name": "sallow_hill", "centre": (506, 816), "radius": 20}` (hole `[494, 812, 8, 4]`).
4. `tests/test_w21_bridges.gd` `test_the_river_is_one_sheet_...`: body names `"river, sea"` -> **`"river, sea, sallow_mire"`**.
5. `tests/test_grass_zones.gd` `test_degenerate_input_and_the_zone_table`: zone count 11 -> **12**.
6. `tests/test_s1_map.gd` `test_the_full_map_spans_the_whole_world_and_every_island`: `islands().size()` 3 -> **7**.
7. `tests/test_w21_map.gd` `test_the_islands_and_the_causeway_...`: the `names` dictionary gains
   `"cinder": "The Cinder", "sallow": "The Sallow", "hoar": "The Hoar", "between": "The Between"`.
8. `tests/test_s0_sea.gd` `test_the_sea_is_still_the_sea_...`: on dry island ground the surface must be `-INF`
   **or the Sallow's mire (-3.9)**: `wrong += 0 if surface == -INF or is_equal_approx(surface, -3.9) else 1`.
Existing tests' open-sea probe points ((640, 640), (700, +-700), (600, -600)) are still sea: two islands were moved for it.

## Open spots (nothing placed; all flat and built)
- Boss: Cinder crater floor (856, -584) r 34; catacomb deep_hall centre world (518, 814) y -9.55, 24 x 24 x 7.
- Boss/elite: monastery court on the Hoar crown (-846, 230) y +34; forge nave (806.5, -534.5).
- Enemies: catacomb rooms ossuary (478.5, 794), rest (458.8, 814), drowned (458.5, 836), embalmers (483, 836);
  Sallow knolls 1..6 (dry ground in the mire); Hoar stair landings; Cinder burnt wood between gate and forge.
- Items: altar in the chapel (514, 810.8); tomb on the deep_hall dais (527.8, 814); catacomb niches; forge anvil
  block; the Between's dais (250, -900) y +61.

## Known flaws
- The Spine gate is awake from the start because its stack cannot be reached on foot; leaving it is gate-only.
- The Hoar's crown is a smooth steep cone (one crest), not broken cliff; shores of all three islands are 25-30 deg banks.
- Hub arch names are Label3D text; dark arches are see-through stone. Fade is plain black; no sound.
- Underground rooms are lit by the sky's ambient (the game has no indoor-dark system). Marsh mist is two flat sheets.
