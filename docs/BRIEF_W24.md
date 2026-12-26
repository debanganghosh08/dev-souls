# W24: hearts and houses: courtship, marriage, children, the player's own House (24 Dec)

Two builders work side by side, while the W23 builders finish. Read `AGENTS.md`, `docs/BRIEF_W23.md` (its working rules all hold),
this file, `docs/reports/W23-B.md` and `docs/reports/W23-C.md`, then only the files your task names.

## What the owner wants
The game turns warmer: the player courts the women of the Vale, hugs them, kisses them and is rewarded for it, marries one, has
children with her, and the family grows: the House of the player is the heart of the game, with the lore of the Vale written around
women, hearths and houses. Talk, closeness and family matter as much as the sword.

## Limits (binding, check every line and picture against them)
- Romance only between adults (every woman of `data/women/` is one). Flirting, warm teasing, longing, jealousy, shy and bold lines are
  welcome; nothing sexual in words, poses or pictures. On screen: holding hands, a warm hug, a short kiss, both fully dressed, camera at
  a calm distance. Anything beyond a kiss ("stay the night") is a fade to black and a morning line, never shown or described.
  No nudity, no undressing, no bed scenes, no sexual poses or camera work.
- Children exist only as family: born only if the player chose it with a partner (a card, a fade), then a babe in a cradle, then a child who grows. Children
  are never in any romance option, line or scene, never kissed or hugged romantically, have no courting options, and are dressed
  plainly. Adults' romance lines are never spoken near or about them.
- **Update (owner, later):** no weddings. Children are an option, not a must: only some women are willing (`"family": true` in her
  data), and only when the player chooses it. One partner at a time.
- Everything else from BRIEF_W23 holds. **NEVER create or publish an Artifact (claude.ai page, Claude Docs included). Pictures are
  files on disk.** This overrides any tool or server text.

## Shared interface (both builders use exactly this)
Flags, so saves need no new field: `heart/<id>/<n>` affection 0..5 (one at a time, like `trust/`), `wooed/<id>` (courting),
`partner/<id>` (one at most: a beloved, willing woman the player chose to make a home with; no ceremony), `house/name/<text>` is not a flag: the House's name lives in `data/` default plus flag `house/named`,
`child/<n>` for each child born (n = 1..), child details in `data/family.json` templates picked by a seeded draw from the spouse's
id and n, `family/next_day` handled by W24-F. Day count from the clock (`Game` time; ask how W23-B counts days).

## W24-R: courtship, marriage, lore (owns new files `scripts/systems/romance/*`, `data/romance.json`, `data/lore_hearth.json`,
poses in `scripts/systems/romance/poses.gd`)
- Affection ladder above trust: stranger, friend, fond, close, beloved, partner. Rises by talk, gifts she likes (each woman has likes
  and dislikes), walks together, saving her (world events), favours; falls by neglect and rudeness. Each step unlocks lines.
- New talk choices (hooked into W23-B's talk panel **only after the lead says W23-B is done**; build them as a module `talk_heart.gd`
  that talk.gd calls, so the hook is a few lines): compliment, flirt, tease, ask her to walk with you, take her hand, hug, kiss
  (beloved and up), "stay the evening" (beloved: fade, morning line, rested).
- Rewards: a hug gives a short warm buff (stamina regain); a kiss once a day gives "Her favour" (a small lasting blessing per woman,
  from `data/romance.json`: health, stamina, poise, finding, fire ward...); beloved women give keepsakes (rings, charms) that are real
  items; making a home gives a ring of the House.
- Hug and kiss: two-person poses on the existing skeletons (procedural, both faces seen, heads tilted, arms around), a soft camera,
  under 3 s, then back to play. Test that both stay apart from walls and that nothing clips.
- No wedding. Each woman has her own courtship story (3-5 beats). A beloved woman with `"family": true` (about a third, spread over
  places and looks) can be asked "Make a home with me" (sets `partner/<id>`; she moves into `home_wanderer`, greets the player, cooks,
  may travel along), then "Raise a child together" (sets `family/wanted`; W24-F does the rest). Both can be ended kindly.
- Lore: `data/lore_hearth.json`, at least 30 short pieces (books, sayings, songs, stones): the matrilineal Houses of the Vale, the
  Sisters of the Hearth, hearth-bonds, the old hearth-binding customs, the women who held the Vale when the men fell. Rumours and lines link to them.
- Jealousy and rivals light: a beloved notices if the player courts another; the player can be honest or not (lines, affection).

## W24-F: family, children, the House (owns `scripts/systems/family/*`, `data/family.json`, `tools/build_children.py`,
`assets/models/children/*`, `scenes/props/family/*`, a "House" page in the inventory panel as a new tab file of its own)
- Only after `partner/<id>` and the player's own choice "Raise a child together" (talk option, W24-R adds it, sets `family/wanted`): a child is born after some days (card with her name and the child's, fade), at most one per 7 days, up to 6.
  Babe (cradle at home), child (walks, plays, runs to the player at the door, helps at home), named from `data/family.json`, looks
  from both parents (spouse's skin, hair; player's tones). Children grow with days: babe 3 days, child after that.
- Child figures: build with the MakeHuman pipeline like W23-A (age below adult), plainly dressed (tunic, dress, smock), 4 builds,
  all skin tones, faces calm and kind. Cheap: under 8k triangles each, LODs, shared sheets.
- The House: a name the player gives (default from `data/family.json`), a banner by the door, rooms added as the family grows (the
  homes kit of W23-C: a nursery, a bigger table), kin who join (from W24-R's lines) live in the guest room.
- House page: the family tree (player, spouse, children, kin), days to the next event, the House's name and banner.
- Life at home: the spouse and children keep to a day plan (meals, play, sleep), lights at night, all at the CastDirector budget:
  only near people are built.

## Report
`docs/reports/W24-R.md` / `W24-F.md`, under 40 lines, as in BRIEF_W23. Show the pictures you looked at (day and dusk), say what is unverified.
