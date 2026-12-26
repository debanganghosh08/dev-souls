# Handover of the faces: W23-A -> W32 (25 Dec, 07:25)

T = `…/scratchpad/s2`. Kit for you: `T/w32/` (yours to change). All six files on disk stand still and build. Aurora is frozen: never write `aurora.glb`.
Run everything from `C:\Projects\porty\dev-souls`.

## What is whose now
- You: `assets/models/heroes/<id>.glb`, `tools/humans/heroine.py`, `tools/humans/heroes.json` (the hair moved out of it), face keys of `data/heroes.json` (paint, brows, lash, gold, dot).
- Me: `<id>_hair.glb`, `hero_hair.py`, new `hero_hairs.json`, keys `hair`, `hair_pale`, `paint.scalp_from` in `data/heroes.json`, `tools/build_heroes.py` (I will change `LEVELS` for the far versions; one line to me before you edit it).
- Both scripts below read the file, change their own keys and write it back, so run them, do not keep an old copy open.

## Commands
| What | Command | Time |
|---|---|---|
| Write a face's numbers | `python T/w32/face_spec.py diya` | 1 s |
| See it in grey clay (front, 3/4, side, ratios) | `python T/w32/clay.py T/w32/clay.jpg aurora diya` | 10 s |
| Build one woman without her hair | `python -I tools/build_heroes.py --only diya --part face` | ~50 s |
| Pictures beside her crop | `bash T/w32/shoot.sh diya` -> `T/w32/z_diya.jpg` | 2 to 10 min, the Godot queue is long |
| Blink, smile, looks | `bash T/w32/acts.sh diya` -> `T/w32/acts.jpg` | same |
Build at most 3 or 4 at once. After a build Godot must import (shoot.sh does it for the first id). My hair is grown on your face: tell me when one stands still, I grow it again (21 s).

## How a face is made (`heroine.make`, all in mm about the middle between the eyes; x her left, y up, z forward)
1. `realistic.Mesh("body_female_realistic", 1)`: head of the CC0 Blender bundle. `Head` marks lids (`head.lid`: 1 = rim), lips (`head.lip`: 1 = edge of the red), mouth corners.
2. `field(spec, p)` moves it: `field` = 100-odd soft bumps fitted to curves I traced on her picture, times `strength`; then `sculpt`, a list of thumb touches applied in order, mirrored when x is not 0:
   `move [at] [width] [way mm]`, `scale [at] [width] [factors]`, `turn [at] [width] degrees` (outer eye corner up). All fade out at the hairline (y 40 to 70), the jaw's underside and z -28 to -62, so ears, skull and neck are everybody's.
3. `gentle` (ears, neck cords), `balls` (centre of an eyeball of fixed size 12.42 fitted to the new rim), `clear` (no lid inside the ball).
4. `moods` makes the shapes FROM the new form, so they follow any sculpt: `lids(down, up)` turns lid skin about the ball by a share of the open gap. `rest` mixes blink / smile / sad into the standing face, `settle` smooths the lid fold, then the moods are made again.
5. The acts: blend shapes blink smile surprise sad talk breath look_up look_down on the head, four gaze shapes on the eyes (`build_heroes.eyes`, `GAZE`), lashes and teeth have the same names. Level B keeps blink, smile, talk; C none.
`head.soft` = everybody but Aurora: softer lid weights. Keep that switch, it keeps her as approved.
Brows: rows of one sheet (`hero_skin.brows`: arched, straight, soft, full), picked in `data/heroes.json`. Lids, lips, iris, freckles, blush: uniforms there (`paint`).

## Diya's blink (open; not started, my diagnosis from reading the code, not proven)
`build_heroes.eyes(centred=True)` turns the ball outward by a few degrees, so the cornea's bulge is off the ball's axis. `clear` leaves room for it only within 7.5 mm of the axis. The black iris then stands through the closed lid.
Try: in `clear` centre the 1.75 mm term on the turned axis (or widen 7.5 to ~12), and `more` 0.9 -> 1.4 for the blink of soft heads. Check blink, smile, look_down, and level B. One of Elara's lashes also pokes through her closed lid (`lashes`, the +2.4 mm).

## What was measured, and what failed
- Curves traced on the crops (lids, lips, jaw, nose) -> least squares for camera and field (`T/w23a/fit2.py`, `refs.json`, `lmk.py`). Good for Aurora. For the others it caught too little of the likeness: crops are turned and tilted, depth is a guess, and `strength` below 1 pulled all towards the same mean head. Maya's picture could not be fitted; hers is a mix of two others plus sculpt.
- W26-Q's verdict "same face from the front" was on builds BEFORE 07:08. The present sculpts (`face_spec.py`) are stronger and clearly different in clay, but not yet judged beside the crops. In the first look Diya's face now is too wide and heavy, with a large mouth; her picture is softer and smaller in jaw. Reviewer's measures: `docs/reports/W26-Q.md`, `T/w26q/faces_grey_v11.jpg`.
- Because the hold keeps skull, ears and hairline common, differences must come from eye size and tilt, nose length and width, mouth width, chin length, jaw width.

## Traps
- No painted shade at nose sides, under eyes, on the neck (lead); depth is light only. Lips soft, natural.
- `scale` on the lips makes them stand out: follow it with a `move` back in z (Sophie: still too far out, blurred edge).
- Eyes scaled above 1.12 give crumpled lids and a staring look; then raise `rest.blink` (0.30 to 0.40). At 0.54 she is half asleep.
- A changed vertex count is fine; a renamed mesh or blend shape is not (`hero.gd`, `hero_life.gd`, W28's clothes use them).
- `.cache/heroes/<id>_body.npz` is the dummy W28 cuts clothes on. A face build writes it again, with the same body. Do not change the body or neck.
- Never render her without clothes; use the outfit of the job. For Aurora `-Outfit old`.
- Limits: everybody 25 or older in face and figure.

## Notes from W23-A since then
- 07:45 `hero_skin.gdshader`: only the scalp under the hair is darker now (`f.g`, new varying `scalp`); no line of the face was touched. Head sheet: channel G (hairline) is painted by single hairs.
- `build_heroes.py --part face` writes your file, `--part hair` mine. Hair stands in `tools/humans/hero_hairs.json`.
- `build_heroes.py` `write()`: parts that carry `tangents` (hair only) get their binormal sign so that it runs from root to tip; heads and eyes are untouched. `hero_skin.gdshader`: scalp under the hair no longer glints (`1 - scalp` on the specular line).
