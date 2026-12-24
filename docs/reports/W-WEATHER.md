# W-WEATHER: weather, wet ground and boss fog

**Weather.** `data/weather.json`: states (clear, overcast, morning mist 4.5-9.5 h, rain, storm), their length and
what may follow, 55 s ease, soak 45 s / dry 280 s, lightning, islands (ash on the Cinder, snow on the Hoar where
rain falls as snow, 2.4x mist on the Sallow; centres from `data/areas/vale.json`). `WeatherModel` is pure and
seeded. `Weather` (node in `vale.tscn`) hands a `WeatherMods` to DayNightCycle, which folds it in as it paints:
the cycle stays the only writer of lights, sky and Environment. Weather writes two shader globals (`wetness`,
`weather_wind`), the sky's new `flash` uniform, grass wind, and `WeatherFx`: 6000 rain streaks, splashes born
where a drop meets a GPU height field (none under a roof, none underground), snow, ash, a shadowless lightning
light (never two flashes within 8 s; data asks 11-36 s). Nothing is saved; headless it stays clear; when clear
every emitter is off. Terrain (3 lines beside the `wet` mix), masonry, dressing rock and foliage darken and lose
roughness with `wetness`; twig cards sway with `weather_wind`.
**Boss fog.** `data/spawns/vale_fogwalls.json`: a ring round Hadrec (22 m) and the Mother of the Reef (27.5 m),
both open flat ground (probed), one wall across the only door of the Unlaid's hall. `FogWalls` asks one rule
every 0.2 s and on every boss/player/flag signal: shut only while the boss is engaged AND its flag is unset AND
the player is alive AND inside AND on its level. `FogWall`: three noise sheets, depth and edge-on fade, ragged
top, seamless round a ring, solid on the world layer at once, fog gathers in 1.1 s. cast_director.gd untouched.
**Files.** New: `data/weather.json`, `data/spawns/vale_fogwalls.json`, `scripts/systems/weather{,_model,_mods,_fx}.gd`,
`weather_{rain,rain_fall,splash,flake}.gdshader`, `scripts/systems/enemies/fog_wall{,s}.gd`, `fog_wall.gdshader`,
`tests/test_w_weather.gd`, `tests/test_w_fogwall.gd`. Edited: `daynight.gd` (`set_weather`, `repaint`, `_paint`),
`sky.gdshader`, `terrain.gdshader`, `structures/masonry.gdshader`, `dressing_rock.gdshader`,
`dressing_foliage.gdshader`, `twig_card.gdshader`, `project.godot` (`[shader_globals]`), `vale.tscn` (two nodes).
**Tests.** `test_w_weather.gd` 14 pass, `test_w_fogwall.gd` 10 pass (same seed same weather, eased not jumped,
soak/dry, flash gap, DayNight untouched when clear, never saved; the fog rule, real boss signals, death, respawn,
gate, load, 2000 random events). Full suite (`tools/look/suite.ps1`, 97 files): 785 pass, 0 fail, 0 script errors.
**Found by looking, fixed.** The Keel's post has no `y`, so "same level" was measured from 0 with the player 43 m
up: its fog would never have shut (now levelled from the terrain; a test holds it on the real heightfield). The
fog's sin() hash broke into blocks on this GPU; a ring had a seam; fog outshone night and hall (`gain`, `light`).
**GPU.** Same lake view, clear/storm alternated 4 times after warm-up, about 1920x1050, 8-frame means of the
viewport's GPU time: clear 24.43 ms, storm 24.53 ms: +0.1 ms, inside the +-0.4 ms noise (15 fps cap inflates the
absolutes). That timer may not count the particle simulation or the height-field pass, and snow (3600) and ash
(1500) were not measured: "under 0.8 ms" is likely, not proven. The Hoar and the Cinder always pay for flakes.
**Seen in pictures** (day and night): overcast, rain and storm grey the lake without crushing it; thin faint
streaks; splashes on the ground, none indoors; wet mud and stone darker and glossier; a flash lifting sky and
land; morning and Sallow mist; soft lit snow on the Hoar; dark ash on the Cinder; fog at the Keel, reef and door.
**Unverified / open.** Drift over real minutes ran only in the model. The Keel ring cuts through the lamp tower,
chapel and hold (any radius its arena allows does). Wetness is global, so a roofed floor also darkens. Splashes
and fog were judged from stills; no fight was fought through fog, but the real chain ran in the level (boss
from Cast wakes, fog shuts, player 60 m out opens it). I ran `git status` once by mistake (read-only).
