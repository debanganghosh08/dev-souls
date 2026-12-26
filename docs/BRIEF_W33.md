# W33: the women of the Vale are drawn to the player

The owner, 25 Dec: the women should be very attracted to his character, notice him, love to start a conversation and
kiss him; some must take effort to win; some have a seductive manner and dance when he comes near.
Today (W27) only a Beloved or Partner walks up. Everything below adds to W24-R / W27 / W29; nothing of theirs goes.

## 1. Why, in the lore
One short reason the Vale's women feel him before they see him, that fits `docs/LORE_S2.md`, `data/lore.json` and
`data/lore_hearth.json` (the hearth he carries, warmth in a cold land). It draws the eye; it never takes a will: a
woman says so herself. Told in 6 to 10 pieces: women's lines, two notes to find, one song. Mark it DRAFT.

## 2. She sees him first (every grown woman who may be courted)
- Within about 12 m and in view: she looks, turns her head after him, smiles; some fix their hair, wave, or nudge a friend.
- Within about 6 m: a spoken line by temper and by how fond she is. Many different ones, none twice in a row, no crowd talking at once.
- She walks up and starts the talk herself (a prompt to answer, silence is fine). At most one at a time, with a gap, never in a fight.
- They speak to one another about him, and of his deeds (bosses felled, helped villagers) from existing flags.

## 3. Three ways to be won (`ease` in data, one per woman, spread through every village; the test holds the shares)
- **smitten** (about 40%): makes the first move. A kiss on the cheek at the first good talk, a short kiss offered soon after.
- **playful** (about 35%): teases, sets a small dare or asks for a dance first, then kisses.
- **hard won** (about 25%, and the main six by their own tales): says no at first and says what would change it: a gift she
  likes, an errand, a duel, a walk, days of trust. Each hint can be acted on with what exists. Her kiss gives the better favour.
The step from stranger to first kiss is shorter for the first two; Beloved, Partner, home and family stay as they are.
A no is always a fair answer, his or hers, and costs nothing.

## 4. Women who dance
- About 12 to 16 women with a dancer's manner, spread over villages, taverns, the shore, the fire at night, some main women on their evening.
- When he comes near she starts to dance toward him: swaying hips, turns, shoulder shimmy, arms, a look over the shoulder, a beckoning
  hand. She may ask him to dance: the two dance together, ending in a hug or a short kiss if she wants it.
- At least three dances that look different. First look what the clips in `assets/anim` / `.cache/ual` hold (CC0); else author them as a
  SkeletonModifier3D in the way of `poses.gd`: feet planted, smooth loop, no snapping, works on every body type and in a skirt.
- She goes on for a while, bows or laughs, and has a line. No sound.

## Limits (hard, and tested where a test can)
- Grown women only (roster ages 25+). No child within 14 m, none takes part or looks on; no enemy within 30 m. Women in couples.json are left out.
- Flirting, dancing, held hands, hug, short clothed kiss on screen; anything further is a fade to black and a morning line.
- The dances are lively and alluring, not sexual: no twerking, no grinding, no crouched or bent-over poses, no camera that
  closes in on a body; the camera stays the player's own. Swimwear stays by the water by day and no kiss or dance happens in it.
- No words about her body below the neck, no crude lines. Warm, witty, confident, longing.

## Rules of the house
AGENTS.md binds. New scripts: preload, no class_name, typed, under 300 lines. Flags only, no new save field. Do not edit
existing tests (say which pins must move); write `tests/test_w33_drawn.gd`. Do not touch: tools/build_*, tools/humans, neat_legs.gd,
modern_wear.gd, hero*.gd, assets/models (other builders are in them). Never run git. Never create an Artifact. Never print personal data.
No `python -` or heredoc in a background command. One Godot at a time through `run.ps1`; headless first, pictures at the end.
Speed: looks and barks run on the existing half-second ticks, no per-frame search over the cast; at most two dancers live near the player.
Finish with `docs/reports/W33.md` (under 40 lines): what works, real test results, what nobody has seen yet.
