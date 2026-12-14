# Settlements that build their own base — spec from Jamie (2026-12-07)

Jamie's words: "Beginner / Intermediate / Expert changes difficulty of the settlements around
you, making them more aggressive and hostile, attacking, I wanted them to build their own base."

## What the levels do today

`data/bots.json` overrides `data/hostile_settlements.json` per level (`scripts/bots.gd` `tune()`),
and `raids.gd` reads the merged numbers:

| level | clan | raids | first raid | interval | party |
|---|---|---|---|---|---|
| No bot | no | no | - | - | - |
| Beginner | yes | **yes (changed today)** | 600 s | 300 s, min 150 | 1 -> 3 |
| Intermediate | yes | yes | 300 s (the settlement file) | 150 s, min 60 | 2 -> 6 |
| Expert | yes | yes | 180 s | 90 s, min 45 | 3 -> 9 |

So the ladder of aggression is now real data, not code. Adding a knob means adding a key to
`data/hostile_settlements.json` and, if only one level differs, to that level in `data/bots.json`.

## How it works: settlements growing their own base (stages 1-5, 2026-12-07..13)

A settlement is still a Camp Hall + 3 melee + 3 ranged guards (`scripts/camps.gd`), hostile
when a soldier walks into its ring. On top of that it now grows its own base on the ring, on
its own clock:

1. **What, and in what order** (`data/settlements_build.json`): **6 wall sections first**, in
   one connected run outward from the hall — `_free_land_cell` takes a free cell of the
   camp's land that touches the piece built last (the hall first), nearest the ring's centre
   on a tie, so the walls join up and the supply sits against the base. Then **farm,
   woodcutter, quarry**, cycling. Every piece goes through `town.model.place()` on the camp's
   own land; the camp pays nothing and its own land is never the player's to build on.
2. **Pace and cap, per level** (`data/bots.json`, read through `Bots.build_every()` /
   `Bots.max_buildings()`; a level that names nothing keeps today's 150 s / 12):

   | level | `build_every` | `max_buildings` | first wall | 6 walls | full base |
   |---|---|---|---|---|---|
   | Beginner | 240 s | 6 | 4:00 | 24:00 | 24:00 (walls only) |
   | Intermediate | 150 s | 12 | 2:30 | 15:00 | 30:00 |
   | Expert | 90 s | 20 | 1:30 | 9:00 | 30:00 |

   Measured (stage 6a, `tests/test_settlement_build.gd`): at Intermediate the first wall of
   the first camp stands at 150 s and its 6 walls by 15:00 on **meadow, glacier_teeth and
   ashfall_caldera**; in the same 20 minutes Beginner builds 5 pieces, Intermediate 8 and
   Expert 13 (2.6 x Beginner), and each stops at its own cap (6 / 12 / 20).
3. **Walls feed the war** (`scripts/raids.gd`): `_built_bonus()` counts the wall sections
   standing on **living** camps (`camps.wall_count()`) and adds one raider per
   `built_bonus_per` walls, up to `built_bonus_max` — `data/hostile_settlements.json` 3 / 2
   for Intermediate, Beginner 6 / 1, Expert 2 / 3. A won or overrun camp's walls feed nothing;
   a farm or quarry is not a wall. So raiders grow as the base does, faster on Expert.
4. **Save/load**: the camp's `built` list and its `build_at` clock are in its save entry
   (`camps.save_state()` / `load_state()`); an older save loads with `built == []` and a fresh
   clock. A reload does not restart the base: the next piece comes when the saved clock says.
5. **Winning and losing the base**: every guard dead -> the camp is **won**: its hall becomes
   your Camp Hall and every piece of its base stays where it stands and is the player's from
   then on (demolishable with the normal refund). A hostile party kills the last guard -> the
   camp is **overrun**: hall, guards and every piece of the base go.

Commits: stage 1 `7d8cd18`, stage 2 `0b08717`, stage 3 `aabd3f7`, stage 4 `1fa9050`,
stage 5 `a566930`; stage 6a is the test commit `8aab3d4`, the screenshots `ac5be80` and the
docs commit that follows them on `settlements-6a`.

The shape Jamie OK'd on 2026-12-07 is that pair of knobs, `build_every` + `max_buildings` per
level, on top of the raid numbers — so Expert settlements wall themselves fast and grow a big
base, Beginner ones put up a couple of sections slowly. (No barracks: a camp's raids are the
clan's, and the walls are what grew its parties.)

## Other answers recorded 2026-12-07

- **Maps:** keep the listed three (`meadow`, `glacier_teeth`, `ashfall_caldera`) - already what
  `data/maps/maps.json` lists. `data/maps/greycrag_pass.json` is the last unused file; four test
  scripts still name it as a fixture.
- **Difficulty is chosen on the New game page only**, never in Settings (pause menu Settings keeps
  zoom, sound and the older enemy-damage slider; that slider is not the bot level).
- **Pacing bot:** if it means the enemy bot, run both playstyles; if it means the AI player, use the
  "good player" style. Measure on **ashfall_caldera only**.
