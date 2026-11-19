# S1-N — a night you can navigate, and the torch

Builder S1-N, on `1975c93`. Nothing committed or staged. `data/areas/vale.json` not touched.

## Read this first: the brief's premise for Part 2 was wrong

**A torch already existed, end to end.** `data/items.json` had a `torch` (weapon slot), `data/weapons.json`
its stats, `player_weapons.gd` its prop and a shadowless `OmniLight3D`, one sits in the chest of the broken village on
the west plateau (`scenes/structures/village.tscn`, `VillageChest` — not Hollowmere, which is further south), and eight test files use it. The grep that found nothing
was mistaken. So Part 2 was not "build a torch" but "find out why the owner has never had one in his hand":

1. **It is about 250 m from the spawn** (chest near (-189, 151); spawn (49, 76)). A new player's first night has none.
2. **It ranks last.** Auto-equip picks sword > spear > hammer > torch, so with any other weapon the torch
   only comes out through Tab -> select -> Equip.
3. **It was taken away again.** Every pickup of *anything* re-ran auto-equip, so a player who chose the
   torch lost the light the moment they picked up a key or a keepsake. This was a real bug; fixed.

I did not move the torch: where loot lies is the owner's call, and each item has exactly one source
(`test_houses`). **Open question for the lead:** move it to the brazier beside the spawn (the fire in the
PNGs below)? Moonlight is what covers the first night either way, which is why it came first.

## Part 1 — night

**Measured before** (linear luminance = colour converted from sRGB x energy; this is what the renderer sums):
midnight fill light was **0.0019 against noon's 0.2401 — 1/126**. The moon gave 0.053. So anything the moon
did not strike directly was black, and the moon is the only light. W20's "lifted a little" lifted
`ambient_energy`, but the fill's *colour* was the near-black night horizon, so the product stayed near zero.

**Changed** — two new optional per-keyframe keys in `data/daynight.json`, read by `SkyProfile`:
- `ambient_color`: the fill light's colour. Omitted, it is that keyframe's own `sky_horizon` — exactly what
  the fill was before — so only frames that name it change. The sky stays black; the ground gets light.
- `moon_energy`: the moon's peak energy (0.12 where omitted). Replaces the `moon_energy` export on
  `DayNightCycle`, which is now `moon_energy_scale` (1.0), a live multiplier.

The Vale's six frames outside 06:00–18:00 (0, 4.5, 5.5, 18.75, 20, 22) got `ambient_color #6b7d9c` and
`moon_energy 0.35`. The four true-night frames also got slightly lighter fog (`#0c1016` -> `#141b26` at
midnight) and 15–17 % less of it (0.0054 -> 0.0046 at 0 and 22; 0.0063 -> 0.0052 at 4.5; 0.00585 -> 0.005 at
20); the 0 and 22 frames also got a horizon one notch up (`#0f141b` -> `#151c27`).

| Vale, linear | fill 00:00 | moon 00:00 | open ground 00:00 | fill 20:00 | fill 18:00 | fill 12:00 |
|---|---|---|---|---|---|---|
| before | 0.0019 | 0.0533 | 0.0553 | 0.0044 | 0.0787 | 0.2401 |
| after | **0.0573** | **0.1556** | **0.2129** | 0.0628 | 0.0787 | 0.2401 |

Fill is 30x what it was and still 24 % of noon's and under sunset's; it only falls from 18:00 to midnight.

**Rendered** (real renderer, RTX 3070 Ti Laptop, 1920x1051, midnight, from the spawn; luma 0–255 of the
lower half of the frame, i.e. the ground; "black" = share of all pixels under 8/255):

| view | before mean / median / p90 / black | after mean / median / p90 / black |
|---|---|---|
| toward the pond | 2.0 / 1.1 / 5.0 / 75 % | 9.9 / 8.1 / 21.4 / 31 % |
| back up the meadow | 2.9 / 2.8 / 5.6 / 86 % | 12.9 / 13.9 / 22.6 / 34 % |

- `docs/reports/S1-N-night-before.png` — the old night: two fires and nothing else.
- `docs/reports/S1-N-night-after.png` — shipped palette, same view: meadow, tree line against the sky, moon shadows, buildings.
- `docs/reports/S1-N-night-after-pond.png` — shipped palette, the pond, the tower and the far bank.
- `docs/reports/S1-N-night-torch.png` — torch in hand.

It is still a dark night: the ground median is ~8–14 of 255. I rendered a dimmer candidate too (fill 0.034,
moon 0.25: ground median 5–9) and shipped the brighter. I stopped there on purpose: more fill would make
midnight shadow lighter than the 18:00 sunset's. That ceiling is mine (with the advisor), not the brief's, and `test_s1n_night.gd` enforces it: night fill can
go from 0.057 up to 0.079 before the test trips, about 1.4x. **If the owner still finds this too dark, that
headroom is small; past it the dusk and dawn are too dark as well, and the honest lever is the camera
exposure/tonemap for the whole low end, not night alone.**

**Day is unchanged — proven, not asserted.** `tests/test_s1n_night.gd` samples the live Vale against
`tests/fixtures/daynight_before_s1n.json` (the file as it was, frozen) at all 49 quarter hours 06:00–18:00,
all 18 keys; `wood` and `barrens` at all 96 quarter hours. Negative controls, each run and restored:
- noon `ambient_energy` 0.75 -> 0.80: `FAIL ... the Vale at 09.25 samples as it did before S1-N (differs in ["ambient_energy"])`
- night `ambient_color` removed: `FAIL ... fill at 00.00 is 0.0032, at least 0.03`
- "just make it brighter" (`#b8c6dc`): `FAIL ... fill at 20.00 (0.1734) stays under the 18:00 sunset's (0.0787)`

## Part 2 — the torch

- **Carrying it:** new `torch` input action, **T**, swaps the torch in and out of the hand
  (`PlayerLoadout.toggle_torch`); with nothing else held it stays out, and a press mid-swing is dropped. Picking up a non-weapon no longer
  re-ranks the hand (`PlayerLoadout.should_reequip`). Finding a *weapon* still hands you the best weapon.
- **Data-driven:** the torch's `light` block in `data/items.json` — `energy`, `range`, `color`, `flicker`,
  `flame`, `shadows`, `burn_seconds`, `gutter_share`, `relight_radius` — read by the new
  `scripts/systems/torch_flame.gd` (144 lines, pure). The four `torch_light_*` exports are gone: one source.
- **Fire system reused, not duplicated:** same no-shadow rule; the head now wears the valley fires' own flame
  quad (`FireLight.flame_mesh/flame_material`); a spent torch is relit from any fire in `FireLight.GROUP`.
  The light is still the existing `OmniLight3D` under `Weapons`. Range 9 -> 11 m for outdoors.
- **Burn-out decision: it does NOT burn out (`burn_seconds: 0`). It is a tool.** Why: there is exactly one
  torch in the world; the complaint is being unable to see, and a light that expires re-creates it at the
  worst moment; and fuel is not in the save format. **To change his mind he edits one number:** set
  `burn_seconds` (try 300) and it burns that long in the hand, gutters over the last 15 %, goes dark *in the
  hand* (never leaves the inventory) and is made new by standing within 3.5 m of any lit fire. Both modes are
  tested. With burning on there is no HUD gauge (the guttering is the warning) and a loaded save starts full.

**Cost of the carried light** — one torch-sized omni (11 m, 2.2) in the densest trees within 80 m of the
spawn (25 trees inside its range; the frame is real forest, `scratchpad/s0/shots/night_cost_shadowed.png`), midnight, whole-frame viewport GPU time, 30 frames each, measured twice:

| | GPU ms / frame | draw calls |
|---|---|---|
| no light | 17.63, 17.67 | 1290 |
| shadowless (shipped) | 18.17, 18.05 (**+0.46 ms, +2.6 %**) | 1290 |
| shadowed | 18.66, 18.57 (**+0.97 ms, +5.5 %**) | 1417 |

Shadows double the light's cost and add 127 draw calls every frame. Affordable on this GPU, but for nothing I
could show is worth it, and the light sits in the player's hand, so their own body would throw the largest
shadow in the frame. Shipped shadowless; `"shadows": true` turns them on.

## Suite

**607 pass / 0 fail**, tag `s1n_full2` (final code; 73 of 73 files reported, per-file sum 607, 0 `SCRIPT ERROR`,
stderr holds only the 12 expected negative-test lines). Two full runs spent, the limit: `s1n_full1` was also
607/0, before the mid-swing and lost-weapon guards went in. I have no stderr baseline from `1975c93` to diff against. 592 + 15 new: `test_s1n_night.gd` 6, `test_torch.gd` 9.
`test_daynight.gd` 8/8 and `test_firelight.gd` 13/13 went through untouched. Torch negative control: with
`shadows` true, `burn_seconds` 60 and the pickup fix reverted, `test_torch.gd` fails 3 tests with 8 messages.

Touched: `scripts/systems/{sky_profile,daynight,player_weapons,player_loadout,player_controller}.gd`,
new `scripts/systems/torch_flame.gd`, `data/{daynight,items}.json`, `project.godot` (the `torch` action),
`tools/shot.gd` (a `SHOT_STUDY` env hook so one capped run can do a study), `docs/TOOLS.md` (controls line),
new `tests/{test_s1n_night,test_torch}.gd` + fixture. `--headless --import` was run twice (4–6 s each) to
register the new class and the new `.uid` files. The one real-renderer run (tag `s1n_gpu1`) was driven by
`scratchpad/s0/s1n_study.gd`; its raw numbers are in `scratchpad/s0/s1n_gpu1.out.txt`. Existing `test_daynight.gd` and `test_firelight.gd`: not edited.

## UNVERIFIED

- **The owner's screen.** I judged the PNGs; he judges the game. Only midnight was rendered, from the spawn,
  two views. 20:00, 22:00, 04:30 and the dusk/dawn transitions are data-checked, never drawn.
- **No noon render.** "Day unchanged" is proven on the palette data and on what the cycle writes to the
  Environment, not on pixels.
- **The torch PNG was taken under the dimmer candidate palette**, not the shipped one; the torch itself is as shipped.
- **Nobody has pressed T.** The swap logic and the key binding are tested; the live input path is not.
- **Burn mode has never been drawn**, and relighting was tested against stand-in lights, not a real
  `FireLight` in a running tree. That every rest fire has a `FireLight` within 3.5 m is assumed.
- **Torch at 11 m indoors** (crypt, houses) not seen. **A shadowed torch** not seen: the cost used a
  stand-in light standing still, and a carried light moves every frame.
- **Cost is one spot, one GPU, 20 fps cap, BelowNormal on 4 cores.** CPU times were noise (1.8–2.4 ms) and
  are not reported as a finding.
- **A known oddity:** at midnight open flat ground receives more light (0.213) than at the 18:00 sunset
  (0.079), because the moon is overhead and the setting sun grazes. Fill (shadow) light does fall
  monotonically. It may read as "moonrise" or as wrong; not seen in motion.
- **`wood` and `barrens` are untouched** and as dark at night as the Vale was. Neither is reachable
  (`set_area` is only called by `skytest`). Their dusk frames sit inside the day window, so the same recipe
  needs pinned 06:00/18:00 frames first.
- **7.6 MB of PNG now sits in `docs/reports/`** (S1-M's map is the precedent). The lead decides if it is committed.
- One of my scratch runs hung on a script error; I identified the two processes by command line as mine and stopped them.
