# W22 — The Drowned Coast: a 2 km world, three islands, and the verbs to reach them

Owner's brief, 9 November: make the world 1–2 km with 2–3 islands reached by secret routes — a broken
bridge, a boat, a journey. More exploration, more hidden things: tunnels, catacombs, wells, a small
castle, a village walled in by rock, a treehouse you climb. More animals, more mechanics. Keep improving
graphics and visibility. Reuse what exists; add layers on top rather than rebuilding.

This is the plan. It is written before any code, and it is the contract the builders work to.

## 1. The one hard constraint

The Vale loads in **12.3 s** today, and **everything except grass and terrain collision is built eagerly
and never released**: all 256 terrain chunks (about 7.4 ms of CPU each, D-018), all 239 spawned sites, all
trees, all dressing, all 289 fires. Worse, **no per-system timing exists**, so the 12.3 s is not attributed
to anything.

A 2 km world is 4x the area: 1,024 chunks and roughly 4x the content. Expanding first would produce a
world that takes the better part of a minute to load and may not fit in memory. **So the order is forced:
measure, then stream, then expand.** Any plan that builds the islands first is a plan that has to throw
them away.

Settled by research, so it is not re-litigated: Godot keeps acceptable single-precision accuracy for an
on-foot world up to **8192 x 8192 m centred on the origin**. At 2 km we need **no** double-precision build
and **no** floating-origin machinery. The cost of scale here is streaming, not arithmetic.

## 2. Shape of the world

Keep the Ashen Vale **exactly as it is** — it is built, tested and the owner knows it. The heightfield
grows from 1024 m to **2048 m** and everything new lives in the ring outside the Vale's ridge. If no new
feature overlaps the Vale, the Vale's terrain is byte-identical and its 240-odd sites do not move.

```
                  N
        +-------------------------+
        |      THE FARROW         |   north-west island: drowned village in a rock bowl,
        |     (rock bowl)         |   reached by the BROKEN CAUSEWAY
        |          \              |
        |           \  causeway   |
        |      +-----\---------+  |
        |      |  THE ASHEN    |  |   the existing Vale, untouched
   W    |      |     VALE      |  |              E
        |      +---------------+  |
        |            |            |
        |        sea channel      |
        |            |            |
        |     +-------------+     |
        |     |  THE KEEL   |     |   south island: the small castle on a stack,
        |     +-------------+     |   reached only BY BOAT
        +-------------------------+
                  S
```

Three new landmasses, each with one intended route and at least one secret alternative:

| Island | Character | Intended route | Secret route |
|---|---|---|---|
| **The Farrow** (NW) | A village in a bowl of rock, half drowned. Wells, a catacomb beneath. | The **broken causeway** — a long stone road with a collapsed middle span | A sea cave at the base of the cliff, entered at the shore |
| **The Keel** (S) | A bare stack with a **small castle** on its crown, and a treehouse wood on its shoulder | **The boat** — a skiff moored on the Vale's south shore | Swim it, if your stamina holds |
| **The Spine** (E, small) | A reef of rock stacks, a wrecked ship, a hidden item | Swim or boat | A tunnel from the Vale's east cliff |

The sea fills everything below `sea_level`. The Vale's existing ridge becomes its coast.

## 3. Data contracts — fixed here so builders do not collide

Two builders touch the world's shape and they must agree without talking. These schemas are the contract.

**`data/areas/vale.json` gains:**

```jsonc
"size": 2048,                 // was 1024
"sea_level": -12.0,           // ground below this is seabed; distinct from water_level (-5) which is the pond
"islands": [                  // radial landmasses, each bounded on its own
  { "name": "farrow", "centre": [-620, -560], "radius": 230, "shore": 70,
    "height": 46, "noise": 0.55 }
]
```

An island is a dome: full `height` within `radius`, falling to `sea_level` across `shore` metres. `noise`
scales the existing terrain noise over it. **Islands never overlap the Vale ridge (outer radius 520).**

**`waters` gains one entry:**

```jsonc
{ "name": "sea", "kind": "sea", "level": -12.0 }
```

`kind:"sea"` means a plane that follows the player rather than a ribbon or a disc.

**Swim depth bands** (used by the player and by placement filters):

| Depth at feet | State |
|---|---|
| < 0.5 m | walk |
| 0.5 – 1.4 m | wade — slower, no stamina cost |
| > 1.4 m | swim — surface, slower, drains stamina |
| swimming at 0 stamina | drowning — damage over time |

This replaces today's rule, where any water 0.5 m deep kills in about 1.6 s. **Deep water must stop being
instant death or none of this world is reachable.**

## 4. Order of work

**Wave 1 — foundation. Nothing else can land before these.**

| ID | Task | Owns |
|---|---|---|
| W22-A | Terrain chunk streaming + per-chunk timing: build and free chunks by player distance | `terrain.gd`, `terrain_mesh.gd` |
| W22-B | Content streaming + load instrumentation: sites, forest, dressing built and freed by distance; a timing line that attributes the load | `settlements.gd`, `forest.gd`, `dressing.gd`, `vale.gd` |
| W22-C | Heightfield: `size` 2048, `sea_level`, `islands`; the Vale unchanged | `heightfield.gd`, `data/areas/vale.json` |
| W22-D | Traversal verbs: wade, swim, stamina drain, drowning; the boat | `player_*.gd`, `water.gd`, new `boat.gd`, `project.godot` |

**Wave 2 — the world itself.** Sea rendering and shores; the three islands' terrain tuned; the causeway
and its broken span; the map and `places.json` extended to the new coast; view distance and fog retuned
for sea horizons.

**Wave 3 — what is hidden in it.** Catacombs and tunnels (the crypt already proves terrain holes work),
wells, the treehouse, the rock-walled village, the small castle, hidden items and the lore that chains
them. Animals. Vista cameras at the three best views.

**Cut first if time runs short:** vista cameras, then animals, then the Spine. The causeway, the boat and
the swim verb are the spine of the brief and are not cut.

## 5. How quality is held

Every builder: no git, no Godot runs, no suite — the lead runs it centrally so one heavy process touches
the laptop at a time. Every builder writes tests with a named negative control per assertion, and a report
of at most 40 lines saying what is UNVERIFIED. The installed `godot-*` agent skills
(`.claude/skills/`) are the reference for engine patterns; `AGENTS.md` wins wherever they disagree.

**The Vale is the regression test.** 523 tests pass today. If a change to the world's shape moves a single
existing site or breaks a single existing test, it is wrong — the Vale must come through this untouched.

## 6. Known limits to lift along the way

- `Heightfield._half` clamps sampling at ±512 m; it must follow `size`.
- `map_panel.gd` assumes a 1,100 m extent and `map_view.gd` has a hard-coded 410 m ridge fallback.
- `TerrainMaterial.MAX_ROAD_SEGMENTS` is 8, with a fixed array in the shader.
- `ground_probe.gd`'s `ridge_limit` rule assumes the single origin ridge.
- `Heightfield` has one noise, one pond, one valley, one ridge and one water level.
- W8-03 (area streaming, two areas resident) is still READY and unbuilt; this plan deliberately goes a
  different way — **one level, one heightfield, many landmasses** — because the owner wants a world you
  can cross, not a world you load into.
