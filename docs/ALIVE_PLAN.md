# ALIVE PLAN — make Corner Kingdoms feel alive (2026-12-12)

The plan for the "calm idle game" pass Jamie asked for while playtesting the web build,
plus the gameplay pieces from the same playtest: a builder count the player controls,
sparser trees, natural obstacles that walls anchor to, and the first playable wolf.
Every stage lands on `main` and, when it is visible, on the live site, gated.

Baseline (2026-12-12, cloud container, Godot 4.7.2 Linux, fresh `--import`):
game `main` = `1cb6353`, full gate **91 suites, 6,274 passed, 0 failed**, no `SCRIPT ERROR`,
every rc 0 (264 s, sequential). Live pck = game `af99a67`, 1,557,024 B, sha256 `96de0377...`.
`map_sim`, `balance_sim -- --village` and `impress_sim` stay red on purpose (Jamie decides
which cave the sims attack first); this plan does not touch them.

## Jamie's brief (his words, the reference for "feel")

- "small yet impactful, you still notice them when you take a look at the game, you can
  appreciate how beautiful it is"
- "I don't want these screen effects to be too much or mesmerizing, that'd be frustrating
  for the player"
- "the leaves should be at the start of the day, 8 a.m. in game, a breeze comes in"
- "grass blowing in the wind; on the magma map maybe a pulsating floor"
- "every building has an animation, including the storehouse"
- "watch the building go up slowly as they add more stone, wood"
- "control the amount of builders; if there's any idle, instantly send them to be builders"
- "natural terrain like mountains or a river; a wall placed next to it builds itself up so
  soldiers can't get past"
- "more natural obstacles, trees more sparse, about a 2/3 reduction; mock up 1/3, 2/3, 3/3"
- the creature: "free will; gathers resources, fights off armies, basic attack, sweep attack
  on a cooldown, stomp; legendary"

## Stages

Each stage: write the check, see it red, build, full gate (sequential), commit, push `main`,
export + deploy + verify the served pck when it is visible, send a shot, PROGRESS entry,
update the status column here.

| # | Stage | Check (written first) | Status |
|---|---|---|---|
| 0 | Setup: Godot 4.7.2, baseline gate, this plan | the plan is committed | done (baseline 91 / 6,274 / 0) |
| 1 | Tree density mockups 3/3 (`tiles_per_tree` 30), 2/3 (45), 1/3 (90) on the three maps | one comparison sheet sent; nothing changes until Jamie picks | sheet sent; Jamie picked **1/3** (2026-12-13), applied after stage 8 |
| 2 | Builders the player controls (+/-, 0..N, default 1, saved) | 3 idle + count 3 = 3 builders at once; Market faster than with one (`probe_build_times`); `test_builders`, `test_people_panel`, `test_auto_jobs`, `test_construction`, save round trip | done (gate 92 / 6,362 / 0; Market 91.8 s -> 33.6 s with 3) |
| 3 | Sites that rise: the target's sprite revealed bottom-up, scaffold + dirt over the rest, a dust puff per delivery | drawn reveal fraction == construction progress at several points, every size; shot sequence 0/25/50/75/100% | done (gate 93 / 6,419 / 0; frame time within noise) |
| 4 | Wind and a living floor: the 8 a.m. breeze, tree sway (vertex shader), a floor per biome | schedule tests (start, stop, pause, `time_scale`, off in `-s`, off by the toggle); a shot per biome; frame time on vs off | done (gate 94 / 6,489 / 0; meadow +0.14 ms, Ashfall +0.05 ms) |
| 5 | Every building breathes: one small loop per type | every type in `buildings.json` has a loop whose frames exist; producers loop only while working; `animate = false` freezes all | done (`test_building_loops` 71 / 0; 46 loops on screen +0.07 ms) |
| 6 | Jamie's tree density; rock ridges on all three maps; walls that anchor to rock and water | a wall run one tile short of a rock line seals (A* finds no path); `test_maps` green, caves still harder left to right; a shot per map | done (`test_wall_anchor` 36 / 0, `test_maps` 33 / 0); tree density: Jamie's 1/3, applied 2026-12-13 |
| 7 | The wolf, first playable: free will (fight / gather / wander), bite, sweep, stomp | `tests/test_wolf_unit.gd` + `tests/wolf_sim.gd` (30 min: kills, resources delivered) | done (`test_wolf_unit` 136 / 0; `wolf_sim` 5 / 0 on all three maps; gate 97 / 6,733 / 1, the known wall-clock check; wolf in view: no measurable frame cost); the look, the summon and the toughness wait for Jamie |
| 8 | Docs: PROGRESS per stage; at the end CHECKPOINT, PASSOVER, CLAUDE.md "What is open" | — | done (CHECKPOINT "ALIVE pass", PASSOVER "Where things stand", CLAUDE.md "What is open") |

## Decisions taken up front (so no stage has to backtrack)

**One switch for everything alive.** A new `scripts/ambience.gd` node (built by `main.gd`
right after `day_night.gd`) owns every ambience effect: the breeze and its particles, the
tree sway material, the biome floor and the building loops' on/off. The building loops
themselves are drawn by `grid_view.gd` (it already redraws 8 times a second for smoke and
crops) and only read `grid_view.loops_on()` (the ambience node hands itself to the view).
- `Ambience.forced` (-1 = on in the real game, off in every `-s` script; the `DayNight.forced`
  pattern) x Settings > **Ambience** (`display/ambience`, ON by default, a row under Day and
  night in the pause menu's Settings page).
- Off = the world exactly as before the stage (house smoke and farm crops keep their old
  frames; no sway, no particles, no floor).
- Frozen by `grid_view.animate = false` (the view hands its flag to the ambience node), and
  stopped by pause; it follows `Engine.time_scale` because it is advanced by `_process` delta.
- All numbers in `data/ambience.json` (hours, breeze length, leaf counts, sway pixels,
  floor density, loop frames and seconds).

**The clock.** `day 0-360 s = 7 a.m. to 7 p.m.`, 30 s an hour, so 8 a.m. = 30 s into the
cycle (`data/ambience.json` `clock.day_start_hour` 7, `clock.seconds_per_hour` 30, `breeze.hour` 8).
The breeze reads `day_night.time` while the Day and night look runs; with the look off it
keeps its own timer over the same 600 s cycle, so it still comes every game morning.
A new game starts at 0 s, so the first breeze comes ~30 s after Start.

**Particles live in view space.** Leaves (meadow), snow (tundra) and embers (volcanic) are
placed relative to the visible world rectangle, so at most `breeze.max_particles` (10) are ever on
screen at any zoom and nothing is simulated off screen. They are a deterministic function of
the breeze time (no per-frame state to save or to drift), whole pixels, drawn in the world
under the army (units and HP bars stay on top) and far under the UI layer.

**Tree sway is a vertex shader** on the tree chunks (one `ShaderMaterial` shared by every
chunk; the chunks are still drawn once and cached). The top vertices of each 16 px tree quad
shift by whole pixels (UV.y = 0), the trunk base (UV.y = 1) never moves, the phase comes from
the quad's tile. The shader's time is a uniform the ambience node advances, so pause,
`time_scale` and `animate = false` all stop it.

**The floor.** Meadow: sparse grass tufts (about 1 grass tile in 12, hashed) that ripple in a
wave while the breeze blows and stand still otherwise. Tundra: snow drifts in the breeze instead
of leaves, and one ice tile glints at a time (every 2.5 s, for 0.5 s). Volcanic: the lava and
the glowing cracks pulse slowly (a shader on the ground chunks and the lava layers that steps
red and gold pixels ONE palette step up, so no new colour and no blur) and embers rise in the
breeze instead of leaves. *As built (stage 4):* tufts and glints are drawn by 16 x 16-tile
chunks under `terrain_view` (culled off screen like the ground, under every building), redrawn
at 8 Hz only while the waves run; particles and tufts are drawn grouped by frame, because a
texture switch per sprite cost a draw call each (+0.44 ms in the breeze before, +0.05 after).

**Building loops are small overlays**, not new full building sprites: 11 arts in
`assets/sprites/loops/<art>_<n>.png` (2-4 frames each, made by `tools/make_sprites.py`,
palette check), shared by type in `data/ambience.json` "loops" (keyed by the sprite the type
shows, so the Storehouse, its village yard and the old small Storehouse are all covered):
smoke (House, Camp Hall), pennant (Storehouse and yard, Manor, Watchtower, Keep, Gate,
walls), torch (Barracks, Archery Range), flame (Monument), glow (research), hen (Farm), chop
(Woodcutter), pick (Quarry), sign (Market), flower (road), ripple (pond). Drawn over the
building at offsets from the data, `0.4-1.5 s` a frame, the phase from the building id.
Producers (anything with `produces` or `workers`) loop only while `economy.is_busy(id)`:
working, someone in it, its buffer not full. Roads (1 in 10), ponds (1 in 3) and wall
sections (1 in 6) carry one only on some tiles, picked from the tile. Every frame also sits
in one atlas (`loops/atlas.png` + `atlas.json`, generated with the frames), so all loops are
one draw call: drawn from separate textures, 46 loops cost +1.2 ms a frame. With the look on,
the House's old smoke gives way to its loop (slower, calmer); with it off, the old `fx`
exactly as before.

**Builders.** The builder job becomes a slot count the player sets: `Jobs.builders_wanted`
(0..`builders_max` = 6 in `data/construction.json`, default `builders` = 1). While any site
waits, `ensure_builder()` takes idle villagers first, at once, up to that count; only the
FIRST builder may be taken from the biggest job (today's always-one rule). `builders.gd`
becomes a crew: each builder is its own walker with its own trip; they split the waiting
sites (fewest builders first) and share one when only one waits; a site advances by `delta x
builders working at it`, still never past what was delivered. The control is a compact
`Builders N [-] [+]` on the People panel's status row (no new row: `test_people_panel`
keeps "no builder row" and the 190 px limit) and the same panel is what the phone deck's
People button opens. Saved: `SaveGame.VERSION` 16 -> **17** (`jobs.builders_wanted` and the
crew's carried loads); a version 16 save loads with 1 builder and its one load in the first
builder's hands (`tests/test_save_v16.gd`).

**Sites that rise.** `_draw_site` draws the target's own sprite (`catalog.sprite_of`, frame
0) through `draw_texture_rect_region`, bottom rows only: `reveal_rows(id, h) =
floor(h x construction.fraction(id))`. The unbuilt part keeps the dirt pad, gets scaffold
posts and a plank at the reveal line; the 2 px bar stays. `builders.gd` asks `impacts` for a
puff on each delivery. Works for every footprint because it uses the target's size.

**Obstacles and anchoring.** Rock rectangles are added by hand to `data/maps/*.json`
`obstacles` (never `tools/make_maps.py`). Glacier Teeth: an ice ridge across rows 31-32 with
three passes (2, 4 and 2 tiles at their narrowest). Ashfall Caldera: a stepped basalt rim
on rows 30-32 with three 4-tile passes. Meadow: five small outcrops, every row still 39+
tiles open. Camps are a seeded pick among open spots, so a rock can move a camp: each spot
was chosen so every camp still falls where the suites' fixtures expect it (one first try put
Meadow's camp on the test Keep at (22, 24)). Every pass is at least 2 wide, so trees (kept 2 tiles apart) never close one.
A wall drag remembers the tiles it laid (`scripts/wall_anchor.gd` holds the rules); on
release, each END of the run looks up to 2 free tiles further in the run's direction (a
single tile: its nearest side) and, when that reaches rock, cliff or water, places the
gap's wall pieces too: the same wall, paid like any wall, all or nothing per gap (a
building in the way or too little wood: it stays open). A Gate is never carried on. Wall
pieces treat a neighbouring rock or water tile as connected, so the art runs into the rock.
With a wall tool in hand, free tiles beside rock and water on screen get a faint gold 6 px
line on that side (white vanished on snow).

**The wolf** (stage 7, as built; the full design is `WOLF_CREATURE_PLAN.md`): one wolf
that lives in a **Wolf Den**, no tech, no training system. The Den has no build button
(the phone build bar is exactly one full page, which four suites pin): 180 s after the
Keep stands the wolf digs the Den itself beside the town, runs in from the map edge and
howls. It is a player-side unit in `army.gd` (`kind: "wolf"`, so it paths, fights, has an
HP bar and is attacked like a soldier) that never joins a flag, is never box-selected and
is driven by `scripts/wolf.gd` (its own small brain: fight > haul > roam). Bite = its
normal hit; sweep = the boss's `windup` cleave reused (player side, foes only); stomp =
area damage + a short stun, its own cooldown, with a howl. HP 20 (the town's 6-20 rule)
with a hide that takes a quarter of every hit. It carries 10 wood or stone a trip with a
breather after each, about one Woodcutter's pace. Saved as a `"wolf"` block
(`SaveGame.VERSION` 18). Sprite: look A of three original designs until Jamie picks.

**Performance.** Each visual stage is measured the D1 way (meadow, 600 frames, look on vs
off) with `tests/alive_perf.gd`. In the cloud that runs under `xvfb-run` on Mesa's
software GL, so the absolute numbers are a CPU renderer's; the on-vs-off difference is the
number to watch. Budget about +0.2 ms per stage.

**Gate.** Every suite one at a time (they share `user://test_savegame.json`), run with its
own `XDG_DATA_HOME` so an ad-hoc run can never touch the gate's save file.

## Rules (from the brief and CLAUDE.md)

- Write the check first, with data from the real JSON. Never delete or weaken a check; a
  fixture can move, an assertion cannot. Fixtures in the lower band (y 36-60).
- Green = "0 failed" + no `SCRIPT ERROR` + rc 0, for every suite, run sequentially.
- **Calm, not busy:** every effect small, slow and sparse. Nothing flashes, nothing covers
  or tints the UI; units and HP bars stay readable. About ten leaves for about 20 s once per
  game morning, not a constant storm.
- Every ambience effect and building loop: the one "Ambience" toggle (ON by default), off in
  every `-s` script, frozen by `grid_view.animate = false`, culled off screen, desynced per
  building, numbers in `data/ambience.json`.
- Art: every PNG from `tools/make_sprites.py`, palette check passes, `sprite_hashes.json`
  updated. Shaders keep the pixel look: no blur, offsets in whole pixels.
- Original content only: Black & White 2 and Red Alert 2 are references for feel, never
  sources: no names, art, sounds or text from them. The wolf is an original design.
- Maps: `test_maps` stays green (Keep fits at `[24,40]`, every cave reachable on foot, the
  nearest without breaking anything, caves harder left to right). Never run
  `tools/make_maps.py`.
- Saves: bump `SaveGame.VERSION` only for new saved state; old saves still load.
- Commit as `Jamie <jamiegozz45@gmail.com>`. A visible change is done when it is pushed,
  exported, deployed and the served pck's size and sha256 match the export.

## Asked of Jamie (answers go here)

| Question | Asked | Answer |
|---|---|---|
| Tree density: 3/3, 2/3 or 1/3? | stage 1 | **1/3** (2026-12-13): `tiles_per_tree` 90 in `data/trees.json` |
| Wolf look: which of the 2-3 designs? | stage 7 | — (sheet sent again 2026-12-13; A is in) |
| How is the wolf summoned? (built: it digs its own Den 3 min after the Keep; a Den button would page the phone bar) | stage 7 | **it digs its own Den** (2026-12-13) |
| How tough is the wolf? (built: hide 0.25, never died in the sims; 0.4 lets a party of five kill it) | stage 7 | **hide 0.4** (2026-12-13) |
| The camps moved with the rocks (stage 6) and again with the trees: keep the seeded spots, or pin a camp per map? (`screenshots/alive_s9_camps_*.png`) | stage 6, again after the answers | — |
