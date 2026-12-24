# E-CASTLE: Castle Morrow raised, and a hall for the Unlaid

**What.** Both jobs APPEND to layouts that already worked; no existing entry was moved or edited.
- **Castle** (`castle_morrow.json`, 100 -> 149 pieces). A great keep outside the north curtain, 43 m to its torn crown,
  55 m to its one slate turret, a signal fire in the breach. Twin drums before the old gate towers (one roofed, one
  burst), upper stages on three corner towers, battlements on corbels, buttresses, a hoarding, banners, lit windows,
  a chapel front with an empty rose, three flying buttresses. Ground: a walled forecourt with a ruined outer gate, a
  flagged causeway with parapets, outer ward wall fragments all round, rubble, graves, a trebuchet, dead trees.
- **Hall** (`sallow/catacomb.json`, 93 -> 130). Transverse, arcade and aisle arches and cross ribs springing from
  capitals on the six pillars; tomb niches with nine chest tombs and an open, empty tenth by the door; a wall of
  burial niches with coffins and bones; an arch and pall behind the dais; chain fire bowls, candles, cracked flags,
  rubble, cobwebs.

**Files.** New: `scripts/systems/structures/kit_forms.gd`, `kit_gothic.gd`, `kit_gothic_parts.gd`, `kit_burial.gd`
(20 kinds, no `.gd.uid` yet: the editor writes them), `tests/test_e_castle.gd`. Edited: `structure_builder.gd` (falls
through to the new kit; per-entry `far` draw range) and the two layouts. No downloads; manifest and CREDITS unchanged.

**Tests.** `test_e_castle.gd`, 7 tests: every kind builds; the old pieces come first, in place; nothing new floats;
eleven castle routes, the gate passage, torches and guard posts are clear of new colliders; the crypt mouth is
clear; the hall's nave, doorway, passage and fog wall are clear; nine laid, one empty. No existing test was edited,
no pin moved. Full suite: 809 passed, 3 failed, 0 script errors; the three are `test_s1n_night.gd` (sun to fill
ratio, day-night) and `test_c_folk.gd` (folk bodies missing from the manifest): files this work did not touch.

**GPU ms** (one process, old and new layout swapped, 3 x 40 frames each after a warm-up, 1280x720, new minus old):
shore day -1.4, shore night -1.5, court keep -0.3, court chapel 0.0, court night **+1.6** (limit 2; an earlier run
gave -0.1). Single samples spread about +-1.5 ms, so only the last is a real cost. Draw calls +75 to +160.
**The fighting floor** is defined and tested as the nave between the pillar rows (x 2.3..22.5, |z| <= 6.6): the 14 m
arena reaches three walls, and tombs, half piers and the niche wall stand in the aisles against them.

**Asked of you.** `data/areas/vale.json`: the painted road still runs into the west wall; its last leg should end at
world (158, -125), where the causeway starts. A dry ditch needs a terrain cut; I built the fallen ward instead.

**Weak points.** From the shore at night the castle is a cluster of small lights; its mass shows by day and at
dusk. Lit windows are flat orange panes at noon; keep and drum windows are panes, not openings, and the chapel
front's real openings are stepped up close. Dead trees are square in section; curtain buttresses are two sizes of
one module. The chapel front has no door (the old wall behind never had a gap) and the keep cannot be entered.
The hall's aisles are dim; a teal band under its ceiling was there before and still is.
**Unverified.** Nobody has walked it: collision was checked by arithmetic on the kit's own shapes. Enemy
path-finding round the forecourt, weather on the new pieces and other quality tiers were not looked at.
