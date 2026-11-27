# Lore S2: hidden items and the chain across the Farrow, the Keel and the Spine (PROPOSAL, 27 November 2026)

Status: **proposal for the owner.** `GAME_DESIGN.md` is not signed off and says nothing about the islands, so every line
here is draft. Nothing is in `lore.json`, `items.json` or `places.json` yet. S2-L would add it after sign-off, with the
`DRAFT (O-3)` comment convention used for the house inscriptions.

## 1. How the islands fit the story

**Already fixed, and relied on (nothing below contradicts it):**
- The Hearth sleeps under the Mirror Pond; nobody tends it; "it has not looked up in a long time" (`shrine_verse`).
- The Quiet: Oswin, Aldric and Maud were laid down in years 3, 7 and 11, Maud "the last of us". Islanders must leave
  before year 3, or after it as a few; I write them as having left *early*, never with a year.
- The lord shut his gate from the inside (`grave_gatekeeper`, `castle_key`). The toll-men took "three carts east",
  one iron sluice-sized wheel under sacking, "no toll taken" (`toll_ledger`). The Pilgrim leaves wax wick seals where
  he sleeps (`pilgrim_token`) and a tenth grave waits for him (`maren_tally`).
- The Drowned Light on the pond islet is "still lit at the top" (`places.json`). The Vale already points out to sea
  without edits: `toll_ledger` (east), `villager_widow` ("where the river went"), `edge_shrine_tablet` (faces out),
  the Fisher's Shack ("nets, and no boat").
- No Kindling, no NPC and no Name fragment is placed on an island (see decision 2).

**Silent in the design, so owner's decision (max two options each):**
- **D1, who built the island ruins.** **A (recommended):** refuges. People who left the Vale by the river early, to
  the Farrow (families), the Keel (a lamp-keeper's hold that answered the Vale's light) and the Spine (the toll-men's
  boat route). It needs no new myth and echoes "gone to the farms for the sowing". **B:** older than the Vale: the
  Hearth's first seats, tended before the Vale had a name. Richer, but it rewrites the Hearth's age.
- **D2, the Wheel.** The ledger says the wheel went east. **A (recommended, matches the design):** the Spine's wreck
  shows it was *put ashore* and went on by land to the Barrens. **B:** the wreck holds the Sluice Wheel itself. That
  moves a core quest item onto a boat-only island; only worth it if the Barrens are cut (ROADMAP "open decision").

## 2. The chain

Each find names a place and carries a second pointer, so after the first find any order works. Intended order:

```
VALE (no edits)  toll_ledger "carts east" ------------------------------------> SPINE (any time)
                 widow / edge shrine / fisher's shack: "the river goes out" ---> any island
 1 KEEL  landing stone -> treehouse tally boards ("the Farrow's wells rose first")
 2 FARROW  gate stone ("a lamp on the Keel's crown") -> drowned lane -> well rim (stair, lid) -> catacomb lintel
           -> the Last Niche [boathook]
 3 KEEL  ladders -> hold lintel -> chapel tablet ("a bell on the reef answered") -> cold lamp log [Keeper's Lamp]
 4 SPINE  rope-post -> stern board ("the bell is still aboard") -> wreck: bell clapper, toll page
 5 toll page -> "the wheel went on by land to the dry country" -> the Barrens / back to the Vale
SECRET (off-route):  Keel swim seal -> Farrow sea-cave seal -> Spine far-end seal  [Pilgrim's Sea-Cloak]
```
The secret thread is three wax wick seals, one at the end of each secret route (swim, sea cave, bridge walk), each
scratched with a third of one sentence: **TAKE THE HARD WAY DOWN / THE HEARTH ONLY LOOKS UP / FOR THOSE WHO CAME THE
LONG WAY.** It echoes `shrine_verse` and suggests the Pilgrim went the hard way each time. The intended-route player
never reads it whole. The third seal also holds the cloak. Nothing here gates the main quest.

## 3. New lore entries (keys for `lore.json`; voice and length follow it)

**Keel**
- `keel_landing_stone` / Landing Stone. Keel shoulder, at the mooring. Points at the treehouse.
  "Skiffs crossed to this stone from the river mouth all day, and the children were sent up into the wood to count them home. The count is nailed up in the oldest tree. It stops mid-column."
- `keel_tally_boards` / Tally Boards. Treehouse wall. Points at the Farrow's wells.
  "Boats in, boats out, in a child's hand. Lower down, in a larger one: the Farrow's wells stood high a full day before the sea did, every time. Nobody wrote why. They wrote that it kept happening."
- `keel_hold_lintel` / Hold Lintel. Castle gate on the crown. Points at the Drowned Light and the cold lamp.
  "Built to watch the water, and to be watched from the Vale by a lamp that answered the Vale's lamp. Both were kept by order. When the order stopped, the Keel burned a night and a day more, out of habit."
- `keel_chapel_tablet` / Chapel Tablet. Inside the castle's chapel. Points at the Spine wreck's bell.
  "The keeper prayed down toward the Vale and lit the Keel for what lived under it, so it would know the sea road home. It did not come. A bell on the reef to the east answered instead, though no church stands there."
- `keel_keeper_last` / Keeper's Last Entry. On the crown, beside the cold lamp. Points at the lamp.
  "Oil for one more night. I lit it toward the Vale for forty years and the Vale never once lit back. I am told that is what a lamp is for. I should like to be told by someone who has tried it."
- `keel_swim_seal` / Sea-Washed Seal. Rock crack above the tide line on the swim approach. Secret seal 1 of 3.
  "A thumb of wax pressed into a crack above the tide line, stamped with a wick. Scratched beneath: TAKE THE HARD WAY DOWN. Whoever left it swam, with a boat sitting easy in the cove."

**Farrow**
- `farrow_gate_stone` / Gate Stone. At the rim's one gate, causeway side. Points at the Keel's crown.
  "The Farrow shut its gate on the Vale early, and not in anger. There was a lamp on the Keel's crown, they said, and a keeper who would take whoever could not stay. The causeway broke without anyone's help."
- `farrow_lane_stone` / Drowned Lane Stone. Where the lane meets the lagoon.
  "The lane ran down to the well and then down into the lagoon, and the houses went in after it by the roof. The dry half kept its doors shut for the wet half. Nobody told the wells."
- `farrow_well_rim` / Well Rim. The oldest of the wells. Points at the catacomb.
  "Nine wells, one to a family and one for the rest. They rose before the sea rose and fell before it fell. The oldest has a stair cut in its throat, and a lid that was fitted from below."
- `farrow_catacomb_lintel` / Catacomb Lintel. Foot of the well stair. Points at the lowest niche.
  "They laid their dead down here to keep them dry, and the sea came to keep them company. Count the niches by the water-line, not the names. The names were cut in the order the tide reached them."
- `farrow_last_niche` / The Last Niche. Deepest niche, empty and wide. Points at the boathook.
  "Left empty on purpose, and wide, for someone who would come late and not by the road. The keeper of the Keel's lamp left his boathook here in his place. He had a reason, and it was not written down."
- `farrow_cave_seal` / Seal in the Cave Roof. Sea cave, roof above the swim line. Secret seal 2 of 3.
  "The same wick, pressed into the roof where only a swimmer would look up. Scratched beside it: THE HEARTH ONLY LOOKS UP."

**Spine**
- `spine_rope_post` / Rope-Post. Where the bridge walk starts. Points at the wreck.
  "The stacks were bridged for the toll-men, who raised each span behind them so that what they carried would not be followed. Someone has laid the planks back. Not recently, and not for you."
- `spine_stern_board` / Stern Board. On the wreck's stern. Points at the bell and the hold.
  "Painted over twice, and the first name still shows through: THE TOLL-MEN'S PENNY. She took two carts of freight at the east cliff, bound for the Keel's lamp, and got no further than this reef. The bell is still aboard."
- `spine_last_seal` / Seal on the Last Stack. Far end of the bridge walk. Secret seal 3 of 3; points at the Hearth.
  "The wick again, the last of three, set where the bridge ends and the sea begins. Scratched: FOR THOSE WHO CAME THE LONG WAY. Beneath it, folded in oilcloth, something warm for the walk back."

## 4. Hidden items (kinds from `items.json`; one source each, as `tests/test_houses.gd` audits)

| id | name | kind | where | what it does or means |
|---|---|---|---|---|
| `keeper_lamp` | Keeper's Lamp | tool | Keel crown, on the cold lamp's stand (**Keel's worth-the-trip**) | Card: "Shuttered, cold since the last night it was lit. Held up at dusk it throws a longer, paler light than a torch." **Needs an owner call:** a stronger held light is a data row only if the torch's light is data-driven (UNVERIFIED). |
| `keel_counting_jar` | Jar of Counting Stones | keepsake | Treehouse, under a loose board | One pebble per skiff counted home; nearly full. Nothing mechanical. |
| `farrow_boathook` | Salt-Iron Boathook | tool, slot weapon | The Last Niche (**Farrow's worth-the-trip**) | A fifth weapon; needs a `weapons.json` row (first guess: damage 1.05, stamina 1.1, reach +0.9, unverified). Card: "Black with salt, kept sharp for fending off. A hand-hole worn in the shaft. Laid here by someone who meant to come back for it." |
| `well_bucket_bell` | Well-Bucket Bell | keepsake | Oldest well, on the stair before the lid | "Tied to the rope so the family above would know the bucket had reached water. Nothing on the end of the rope answers." |
| `spine_bell_clapper` | Bell Clapper | keepsake | Wreck, under the stern | "Bronze, green at the tip, worn on one side only. Its bell rang under the Keel's lamp. Nothing hung it back." Points at the chapel tablet. |
| `toll_master_page` | Loading List | lore | Wreck hold, strongbox (**Spine's worth-the-trip**) | Card: "The Penny's loading list. Two carts aboard for the Keel. The third, one iron wheel under sacking, to go on by land: no boat will take iron that size, and only the dry country wants it. No toll taken." This is the main-quest hint (the Wheel is in the Barrens). Under D2-B it changes. |
| `pilgrim_sea_cloak` | Pilgrim's Sea-Cloak | garment, wear | Far end of the bridge walk (secret route) | "Oilcloth, folded square and dry in the middle. A wick is stitched inside the collar in wax-coloured thread." Needs a `garments.json` row (colours, spread). |

**Flagged mechanics:** none are required. Possible asks: a stronger held light (`keeper_lamp`), a ringable bell
on the wreck (reuse `Bell`, optional), and a catacomb niche count (optional; reading alone works).

## 5. Flags
There is no `data/flags.json` in the tree (AGENTS.md names one); flags live in `hearth.json` and `puzzles/vale.json`,
snake_case, area-prefixed: `vale_bells_rung`, `pond_drained`, `hearth_rekindled`. S2-L should confirm where
they are declared. Proposed, none of them gating progress and none touching `hearth.json`:
`keel_crown_reached`, `farrow_catacomb_entered`, `spine_wreck_found` (for NPC lines to react to), and
`isles_seal_keel`, `isles_seal_farrow`, `isles_seal_spine` (set when each seal is read; the three together are
the secret thread). How "lore read" is recorded today is UNVERIFIED by me.

## 6. New places (`places.json`; each must name a real site, per D-034 and `tests/test_places.gd`)
- **Farrow:** The Farrow Gate (pass), Farrowdeep (village, the drowned half and the dry), The Nine Wells (ruin),
  The Farrow Catacomb (graves), The Salt Mouth (rock, the sea cave).
- **Keel:** The Keel Landing (crossing), The Tally Wood (forest) with the Tally Perch (house, the treehouse),
  The Keel Ladders (pass), The Keel Hold (castle), The Hold Chapel (chapel), The Cold Lamp (tower).
- **Spine:** The Rope Walk (crossing, the bridges), The Toll-Men's Penny (ruin, the wreck), The Last Stack (rock).

## 7. Open questions for the owner
1. D1: refuges (A, recommended) or the Hearth's older seats (B)?
2. Should any island hold a Name fragment? Default no: the Hearth asks for *every* `fragment` item, so a fourth
   changes the ending's requirement.
3. D2: the wreck shows the Wheel was put ashore (A, matches the design) or holds the Wheel (B, if the Barrens are cut)?
4. Is the Pilgrim's three-seal sentence yours to allow, given his arc (NPC 13) is yours?
5. Does the Keel's lamp "answering the Vale's lamp" mean the Drowned Light? Is that what the Light is?
6. Keeper's Lamp: a stronger torch variant, or something new?
7. A fifth weapon (the Boathook) when the design says 2 to 3: yes, or make it a keepsake?
8. Catacomb niches: reading only, or a counted-by-water-line puzzle?
9. Should Pell or the Pilgrim ever react to the island flags?
10. No NPCs on the islands (the design is silent): confirm, or name one.
