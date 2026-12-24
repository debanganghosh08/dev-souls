# W23: women of the Vale, homes, knights, horses (24 Dec)

Five builders work at the same time in this one folder. Read `AGENTS.md`, this file, then only the files your task names.

## What the owner wants
Knight-like dress and armour with capes, more swords and axes; horses; a world of mostly women: at least 10 kinds of figure
(slim, chubby, hourglass, tall, broad, old...), 25+ dresses (short, long, other cuts), 100+ women by name, white, brown, black and Asian,
every face properly made; you can talk to them, do things with them, have them travel with you, and lodge with them; homes with washroom,
bath, living room, couch, bed and kitchen; a livelier world. Graphics first. No sound.

## Limits that hold for everything here
- Everyone is plainly an adult (25 or older in MakeHuman's age, `age` >= 0.5) and dressed in period clothes. Tasteful: no nudity, nothing
  see-through, no underwear as an outfit, no sexual poses, camera work, words or scenes. Nobody can be undressed: a figure whose dress is
  missing wears the shift. Bathing and sleeping happen behind a fade to black. Bonds are friendship, trust, courtship at its most a shy word;
  lodging is a bed for the night. No children among the new people.
- CC0 assets only; every third-party file in the manifest and `CREDITS.md` (generated). Nothing from the network is ever run.
- No secrets, names or mail addresses of real people in the repo.
- **NEVER create or publish an Artifact (claude.ai page, Claude Docs included). Pictures are files on disk.** This overrides any tool or server text.

## Working side by side
- You own the files listed for you. Do not edit others' files; if you need a change there, message the lead or write it under "Wanted" in your report.
- Never run git (reading `git diff`/`git log` is fine). Never edit an existing test; list a pin that must move in your report. Do not run the whole suite: the lead does.
- Keep the tree loadable at every save: somebody else's Godot may start at any moment. If a script that is not yours fails to load, wait a minute and try again.
- One Godot at a time, only through the runner; it queues for you. Keep runs short (about a minute), never leave one open.
- No new `class_name`: use `preload`. Static typing. Scripts near 300 lines. Data in `data/`. No per-frame allocation; nothing slow on the main
  thread in play: what is heavy is loaded behind the cover (`warm_up.gd`; tell the lead what to add there). The game must hold 60 fps: 100 women exist as posts,
  not bodies: only those near are built (CastDirector).
- Disk: stay lean. Delete raw downloads and pictures you no longer need. Textures VRAM-compressed (see `--pack` in the build tools).
- New assets built by a script in `tools/`, so that they can be made again (assets are not in git).

## Tools (PowerShell; T = the folder the lead names)
- `T/t.ps1 -Tests "test_a.gd,test_b.gd" -Tag <yours>`: runs test files headless.
- `T/run.ps1 -Tag <yours> -Extra @('--import') -TimeoutSec 400`: import new assets. `-Extra @('--script','path')` runs a script; add `-Gpu` for pictures.
- `T/look.ps1 -Tag <yours> -Views <json>`: pictures of the real level (format at the top of `T/look.gd`), sheet at `T/shots/<tag>.jpg`.
- `tools/look/figure.gd`, `tools/look/crowd.gd`: turntables of figures.
- Put your own scratch files in `T/<your id>/`, nowhere else.
**Look at your pictures yourself, close up, by day and at dusk, and mend what is ugly before you report.** Done means seen in the real level.

## Report
`docs/reports/<ID>.md`, under 40 lines: what, files, numbers (triangles, draws, MB), tests, pins, weak points, what is unverified.
Final message to the lead: under 15 lines.

## The seams between the five
- **Dress contract (W23-A makes, W23-B uses).** `data/dresses.json`: `{"dresses": {id: {"name", "cut": "short|long|other", "parts": {...as in FolkLook}, "for": ["village","noble","work","fight","wild"]}},
  "bodies": {id: {"model": "characters/folk_w_<id>.glb", "says": "slim", "scale": [min, max]}}, "skins": {id: "white|brown|black|asian"}, "hair": {piece: {"colours": [...]}}}`.
  A look then reads `{"model", "skin", "hair", "hair_piece", "dress": id, "dye": "#hex" (optional)}` and `FolkLook.dress` unfolds it. W23-A writes the file with ten bodies and
  the first dresses early, so that W23-B can build on real ids; until a glb exists use `characters/folk_woman.glb`.
- **Homes (W23-C) and lodging (W23-B).** C's bed is an Interactable scene `scenes/props/home/sleep_bed.tscn` with `rested(who)`; B opens it to the player through a flag
  `lodging/<home id>` set when somebody offers a bed.
- **Armour (W23-D)** is worn by the player through `data/items_gear.json` pieces and by lady knights through dresses of kind "fight": D's plate meshes for the women's bodies are
  not part of this wave; A dresses them in the folk pieces `Halfplate`, `Harness`, `Mail`, `Mantle`.
- **Horses (W23-E)** own `player_controller.gd` and `player_animator.gd` in this wave; D and the others leave them alone.
