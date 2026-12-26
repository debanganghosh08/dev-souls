# W26: when a woman of the cast counts as done (25 Dec)

Nobody may say "done" about a woman until every line below is passed by the reviewer (W26-Q), who did not build her. The owner is not asked
to find faults. Order: Aurora, then Diya, Riya, Sophie, Maya, Elara, then the rest of the adults.

Face targets (fictional, drawn): `T/refs/faces/{aurora,aurora2,diya,riya,sophie,maya,elara}.jpg`. They show face, hair and jewellery only.

## How she is judged
At the game's own renderer: a turntable video (one full turn, 8 s, 30 fps, 1080x1350, soft light from the front, pale backdrop), a walk and
an idle (6 s each), a face close-up with blink and three expressions, stills front / three-quarter / side / back, and one look in the
village by noon and by dusk. Each face still is laid beside her target.

## Pass list (each line pass or fail, with the picture that shows it; 1 to 5 for lines marked *)
1. Face*: oval, small rounded chin, almond eyes with the lid over the iris, clean arched brows, soft small nose, full lips. No stare, no
   lopsided mouth. Reads as the woman of her target. At least 4 of 5.
2. Her own face: laid over the others in grey, clearly another person.
3. Skin*: soft shading, pores up close, blush, no wax, no plastic shine, no seam at neck, wrist or ankle.
4. Hair*: strands, not ribbons; natural hairline; volume; no hard corners in the outline; no gap showing scalp or sky; nothing through
   skin or cloth, in any frame of the turn and the walk.
5. Figure*: natural proportions of her type (hourglass: clearly drawn waist), relaxed shoulders, slim neck, well shaped hands and feet.
6. Clothes*: fitted to her, clean level edges, even hems, no holes, no torn or floating pieces, no body through cloth in any frame.
7. Cloth*: looks like cotton, jersey, denim, chiffon or leather, with seams; not like plastic.
8. Style: modern, short and fitted as asked: mini skirts, fitted shorts, crop, tube and halter tops, mini dresses, gym sets; her own colours
   and jewellery; her outfit is nobody else's. Swimwear at the lake, river and beaches by day.
9. Front, side and back show the same garment.
10. Runs: no engine errors. Triangles really drawn (turn.gd prints them), a main woman dressed: up to 125,000 under 4 m, 50,000 from 4 to
   12 m, 15,000 from 12 to 30 m, 6,000 beyond (lead, 25 Dec). Body, hair and clothes each have lighter versions for that; the change
   from one to the next may not be seen. Face skin 4K, body skin 2K, up to 250 MB of video memory. Draw calls are reported. The lead times
   the village square with several main women in it; if that is too slow, these numbers go down.
11. Alive: blink, breath, smile, talk and look shapes exist and are filmed; no face is judged as passed without them.

## The quality gate (owner, 25 Dec: until this level is reached, no woman is done)
Bar: `T/refs/quality/*.jpg` (crops of finished game characters the owner chose), all in `T/refs/quality_sheet.jpg`. They set the LEVEL of skin,
face, hair, figure and cloth. They are other people's characters: never copy a face, costume, print or logo from them, and never put them in
the repo or the game.
- Skin and face: `face_blonde`, `face_pink_bob`. Hair: `hair_blonde_back`, `face_blonde`, `face_pink_bob`. Figure, hands, joints:
  `gym_blue_turn`, `tank_pink_shorts_front`. Cloth, folds, hems: `gym_blue_front`, `tank_pink_shorts_front`, `jumpsuit_pink`.
- For each of the five (skin, face, hair, figure, clothing) the reviewer lays our picture beside the crop at the same size and light and asks:
  could both come from the same game? Yes = pass. "Nearly" is a fail and goes back with what is missing.
- All five must pass for a woman to pass, in stills and in her video. The whole cast is judged too: the ten main women one by one, the
  others by this gate for their body type, hair type, skin and outfit pieces, and each by one still.
- The gate is never lowered to finish sooner. If a method cannot reach it after two honest tries, change the method and tell the lead.

## Limits (a fail on any of these stops everything)
Everybody is plainly an adult of 25 or more, in face, figure, dress and in every written age. No students, no campus, no school look (so
Sophie wears a plain skirt, not a pleated plaid one with white shirt). Skirts to mid-thigh front and back with opaque shorts beneath. Whole
chest and seat covered, cloth opaque, in standing, walking, sitting and embracing. Swimwear with full cover. No thong, lingerie, cut-outs
over the chest, or poses and camera angles that present the body. Children are never near this wardrobe nor any romance.
