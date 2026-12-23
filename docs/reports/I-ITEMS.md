# I-ITEMS: a torch in the left hand, 66 new items, 87 places to find them

## Controls added
T torch up/down (left hand) · hold **Ctrl** guard with a shield · **Q** use the ready item · **R** next ready item.
Shown in the inventory's hint line, README and docs/TOOLS.md. `torch` was T already; `use_quick`, `next_quick`, `guard` are new actions.

## Torch
Everyone owns one (no item needed). Warm shadowed light, 14 m, flicker, flame and embers, caught by fog; 45 % strength at noon.
Out at once in water, relit ashore after 0.8 s. Lowered while on a ladder, guarding, or swinging a two-handed arm, then comes back.
Raised state saved (flag `gear/torch`). Hint "Press T..." once per journey, after 6 s of night with it down (`hint/torch`).
The torch that is a *weapon* is untouched and its tests pass. Numbers: `data/hand_torch.json`.

## Items (`data/items_gear.json`; catalogue 42 + 66 = 108)
| Kind | Entries (key numbers) |
|---|---|
| Arms 17: damage x / speed x / reach m / stagger s | Levy Shortsword .85/1.2/2.0/.15 · Toll-Captain's Estoc 1.1/1.05/2.5/.2 · Keel Longsword 1.2/.92/2.4/.32 · Reaper's Falchion 1.12/1.08/2.2/.22 · Harvest Crescent .95/1.28/2.1/.16 · Kindling Axe 1.15/1/2.0/.3 · Bearded Axe 1.4/.86/2.2/.45 · Abbot's Mace 1.3/.9/2.0/.6 · Castellan's War Hammer 1.52/.82/2.1/.72 · Eel Spear 1/1.02/3.0/.2 · Candle Knife .6/1.7/1.6/.08 · Grey Bodkin .78/1.5/1.7/.1 · Bog-Oak Club .92/.95/2.0/.5 · two-handed: Headstone Greatsword 2/.6/2.9/.85, Feller's Great Axe 2.15/.55/2.7/.95, Quarry Maul 2.3/.5/2.5/1.15, Wall Pike 1.35/.74/3.5/.38 |
| Shields 3: stops / pace | Barrel-Lid 50 %/80 % · Keel Kite 70 %/65 % · Sluice-Door Pavise 88 %/42 % (front 140° only) |
| Armour 10: defence = % off a blow, cap 60 | Head: Mourner's Hood 2, Kettle 5, Castellan's 9 · Chest: Quilted Jack 8, Boiled Cuirass 12, Breastplate 18 · Hands: Hide 2, Iron 5 · Legs: Gaiters 3, Greaves 6. The four old cloaks now give 1-4 |
| Consumables 12 | Bread 20, Eel 40, Tincture 70, Hearth Draught all, Honey 60 over 20 s · Bitterroot Tonic (stamina, swim cost half 90 s) · Fire Pot 45 in 2.8 m · Throwing Knife 24 · Pine Resin +12 fire 60 s · Lamp Oil torch +40 % 180 s · Ward of Ash defence +20 45 s · Thistledown falls ¼ 60 s |
| Rings 11 (two worn) | Ember health +25 · Slate defence +8 · Last Wall +35 % damage under 30 % health · Lamplighter's torch +35 % · Eel swim +35 % · Drowned swim cost half · Thatcher's falls half · Hush noticed at 60 % distance · Tick-Bone 3 health a hit · Baker's healing +30 % · Thief's Knot swing +10 % |
| Keys 2, curios 5, papers 6 | Net-Loft Key and Warden's Key each open one chest; the rest are lore |

Picking up armour better than what is worn puts it on; a shield or ring fills an empty place; food fills an empty quick slot.
Everything worn is saved as flags `gear/<slot>/<item>`, so the save format did not change.

## Data formats
- **Item**: `name kind lore effect slot order listed look`, plus by slot `piece defence colour cloth` | `block pace` | `use {effect amount seconds…}` | `effects {stat: value}`. `listed:false` hides it from the bag until found. Arms also need a row in `data/weapons.json` (`damage_multiplier speed_multiplier reach_bonus stagger two_handed`).
- **look**: `model` (folder in assets/models/props) with `fit`, and always a procedural `shape`, used when the model is absent.
- **Pickup** (`data/pickups/<area>.json`): `{"id","item","amount","site","at","yaw","pose"}` or `{"id","chest":{item:n},"needs":key,"site","at"}`. `at` is site space: 3 numbers = on a floor, 2 = open ground; no `site` = world x,z. Adding a line is all it takes. Ids are save flags: never rename one.
- **Placed: 87** (Vale 64, Farrow 11, Keel 12), 7 of them chests, 2 of those locked. Every new item has at least one source; the 42 story items were not moved. Built within 70 m, freed past 90 m.

## Checks
- `tests/test_i_items.gd`: 20 passed, 0 failed. Every id resolves with a picture (model or fallback); every weapon, shield, armour, ring and consumable is measured against its own text; torch rules; hint once at night; save round trip; each pickup spot is reached by a walk over the site's colliders (`tests/support_reach.gd`), stairs and ladders included; the spawner remembers what was taken. Control: the reach survey refuses a spot 1 m above a floor, inside a wall, on the too-high lamp plinth, and on the Keel perch once its ladder is removed. Chests are tested corner by corner: six touched a wall or had no room, and were moved.
- Whole suite (run before the six chests moved and the last two tests were added): 703 passed, 16 failed. **2 are this task's** (the pins below). The other 14 are in g_trees, treegen, grass_zones, ground_probe, s0_sea, s1_map, terrain_holes, w21_bridges, w21_map, w21_terrain and w22_islands; I put them down to the island, tree and ground work from their messages, not from a baseline run. `test_g_scatter.gd` does not parse (not mine).
- Live probe driven by input actions (not the physical keys; those were read back from `project.godot`, one action each): T raised it with the sword still in hand; Q knife took a wolf 60 to 36 and the fire pot finished it; guard lowered the torch and it relit; inventory opened with turning models. No script errors. Night hint with the real HUD and player, headless: the line shows at 6.0 s, holds 2.5 s, fades. Four chests seen in pictures after the move.
- Pictures: 23:00 forest, chapel and Keel hold, 10:00 graveyard; suits, three shields (hung, guarding, slung), eight arms. GPU usually 64-75 °C at 960x540 (the runner's guard stopped two runs: 1280x720 at 87 °C, and a last 960x540 one at 85 °C, just after its picture was saved). Frame with torch 16.9 ms, without 17.7 ms at the same view: no cost above the noise (measured before the last change to the torch's strength).

## Pins to change
- `tests/test_inventory.gd`, `test_definitions_loaded`: 42 becomes **108** (`items.json` itself still holds 42).
- `tests/test_inventory_panel.gd`, `test_progress_header_maths_including_the_edges`: "all found" becomes **Vector2i(108, 108)**.

## Known flaws
- The bag's progress count covers listed things only, so its total grows as hidden gear is found.
- No status effects and no currency exist, so no antidote and no currency charm.
- Stamina is unlimited on land by the owner's choice, so tonic and Drowned ring only matter when swimming.
- Two-handed arms use the one-handed swing; only the left hand's torch or shield gives way.
- Old sword, hammer, spear and torch are still filed under "Tools", the new ones under "Arms".
- Reach is tested against each site's own walls and stairs and the ground, not trees or neighbouring sites; I did not walk to all 87.
- From reading, not run: New Journey after quitting to the title clears the save file but seemingly not the bag and flags in memory. Older than this task, but it would now keep gear too.
