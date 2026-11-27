# S2-A — Ladders: a kit piece, a prop and the climb verb

**Save file, read first.** My first physics probe (09:59, 27 Nov) wrote a blank new-game state over `user://save_slot_0.json`: autoloads exist under `--script`, and `Interactable.interact()` autosaves. I could not see what it replaced. The full suite then rewrote the same file at 10:16:09 with a blank state at the spawn point, seen once; several tests launch child Godot processes with `OS.execute`, and child logs at 09:44-09:45 match the pattern, but I did not trace which test writes it. Later probes redirected the slot first (`SaveGame.use_slot_path`). If the owner keeps a real save there, neither the suite nor a probe is safe for it today.

## Files (lines)
New: `scripts/systems/player_climb.gd` 251 · `scripts/systems/structures/kit_ladder.gd` 136 · `scripts/systems/interactables/ladder.gd` 154 · `scenes/props/ladder.tscn` 10 · `data/climb.json` 11 · `tests/test_s2a_ladder.gd` 435 (over the 300-line rule, as other test files are) · `tests/fixtures/s2a_ladders.json` 8.
Changed: `player_controller.gd` 539 -> 550 (+11: preload, state, a 3-line early-return branch, `get_climb()`, reset on respawn; `board()` refuses a climber) · `structure_builder.gd` 260 -> 265 (kind dispatch, mounts) · `player_animator.gd` 297 -> 297 (one line changed) · `data/sites/vale_houses.json` (+14, one prop). No existing test edited.
New scripts are reached by `preload`, not class name: a class added without an editor import is not in `.godot`'s class cache (`Moorings` is not either), and the headless suite runs from it.

## Placing one
Origin at the FOOT; the wall and the landing are toward the ladder's -Z; the climber hangs on +Z. As a site prop (yaw 0 = wall on the site's -Z side of it; every `set` key but `id` is optional, defaults shown):
```json
{"scene": "res://scenes/props/ladder.tscn", "at": [x, y, z], "yaw": 180.0,
 "set": {"id": "unique_id", "height": 4.0, "lean": 0.0, "width": 0.5, "rung_spacing": 0.3, "overrun": -1.0,
         "landing": 0.7, "sink": 0.0, "style": "wood", "material": "", "solid": true, "draw_distance": 160.0}}
```
As a kit piece in a layout (`repeat` works; each placement gets its own mount; the entry's `tilt` is untested with a ladder, use `lean`):
```json
{"name": "n", "kind": "ladder", "at": [x, y, z], "yaw": 0,
 "params": {"h": 4.0, "lean": 0.0, "w": 0.5, "rung": 0.3, "over": 0.9, "landing": 0.7, "sink": 0.0,
            "style": "wood", "mat": "", "collide": true}}
```
`height`/`h`: rise, foot to the landing's floor. `lean`: metres the top stands toward the wall (a 61 deg flank of rise h wants h/tan 61 = 0.55 h). `landing`: metres past the top where the climber is put down; that spot must hold a 0.35 m capsule or the step-off is refused. `overrun`/`over`: rails above the landing (-1 or absent = 0.9 wood, 0 iron). `sink`: rails below the foot. `style`: `wood` (planks rails and rungs) or `iron` (iron staples, no rails); `material`/`mat` overrides. `solid`/`collide`: one thin box for the whole ladder; rungs never collide. **Out of the sea: put the foot about 1.5 m under the surface** (a swimmer's feet hang 1.4 m down and take hold at their own height); the E prompt reaches 3.2 m from the foot.

## Climb rules (`data/climb.json`: up 1.6 m/s, down 2.2, standoff 0.5)
E at the foot or at the top (prompt "Climb"), on land or swimming; either prompt takes hold at the body's own height (from the landing that is 0.9 m below the top), because on a short ladder the detector can offer the top prompt from the ground. Forward up, back down. Pinned to the ladder every frame: no gravity, no `move_and_slide`. Top: stepped onto the landing if the capsule fits there, else held at the top. Bottom: lets go at the foot or at the first floor met on the way down (over water, a swim). Jump or dodge lets go with a 1.2 m/s push; the fall counts from there. Keys are ignored for 0.25 s after mounting. Refused mid-roll, aboard, dead or paused. **Stamina: no drain and no regen on a ladder** (the gauge is not ticked); mounting ends the swim and the drowning. Death lets go; respawn resets. While climbing `Game.player_position` is the mount point, so a save taken on a rung loads on the ground or in the water. A ladder nobody is on runs no code (probe: `is_processing` and `is_physics_processing` false).
Animation: `wick.glb` has 24 clips (listed in the probe), none a climb. A climber shows the existing airborne pose (`Run` held at 0.833 s).

## The Vale ladder
Site `castle_foot_watch` (the watch hut that holds the castle key), up its back wall to the lookout: foot at world **(139.9, 3.73, -9.0)**, landing (139.44, 6.98, -9.56), 3.25 m. Site-local `at [-0.8, -0.13, -1.86]`, yaw 180. Not a tower: `test_towers.gd` bars props on tower sites; a kit `ladder` in a tower layout was not tried (it would replace a flight in a layout three towers share).

## Checks
- `tests/test_s2a_ladder.gd`: 20 tests, 147 assertions. Suite: **PASS 636 / FAIL 0** (616 + 20), 0 `SCRIPT ERROR` lines in out and err.
- Negative controls: 110 single mutations (source and data), each run against the file, seen to fail, reverted (files hash-checked clean). 137 of 147 assertions were seen to fail under at least one. One control survived first time (a top mount treated as a foot mount) and the test was strengthened until it failed. Names and failures: scratchpad `s0/s2a_mutate.py`, `s0/out/s2a_controls.txt`.
- **10 assertions have no control**, against the brief's "every": they guard code I did not write (`Interactable.interact` returning true at the top prompt x2, `spawn_prop` coercion x3, MultiMesh for `repeat`, scene and materials exist, one set-up line, and "a non-climber is refused", whose only mutation is a script error).
- Physics probe (`s0/s2a_probe.gd`, real `player.tscn`, headless; run before the top prompt was changed to mount at the body's height, not rerun): detector focuses foot and top; foot mount, 4 m climb, step-off onto a platform behind a 0.9 m parapet at rest on its floor; top mount, descent, release on the floor; jump lets go, lands unhurt; a box on the landing refuses the step-off for 300 frames, removed it succeeds; death lets go, respawn clean; then the Vale ladder on the real `watch_intact` pieces at yaw -143: up to site-local (-0.8, 3.12, -1.16), and back down.

## UNVERIFIED
- Nothing was seen rendered: the look of both styles, the pose, the camera on a ladder, the feel of the speeds.
- Swimming to a ladder in real water, and the bottom exit into water (unit-tested as state only). A leaning ladder and a kit-placed ladder in physics. The floor test on a real 61 deg flank (a bump could end a descent early). The Vale ladder against real terrain collision (the probe used a flat floor at the measured height).
- Which prompt the detector picks at the foot of a short ladder with the camera pitched up. Attacks are not blocked on a ladder (they are not blocked swimming either). Other interactables in reach still take E.
- `.uid` files for the new scripts do not exist until the editor imports.
