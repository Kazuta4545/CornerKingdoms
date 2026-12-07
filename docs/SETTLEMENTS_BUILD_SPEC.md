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

## What is NOT built yet: settlements growing their own base

Today a settlement = a fixed Camp Hall + 3 melee + 3 ranged guards (`scripts/camps.gd`), hostile
when a soldier walks into its ring. The hostile faction (`raids.gd`, "Northbarrow Clan") sends
parties from `north_burrow` and never builds anything.

To meet the request, a settlement needs:

1. **Land and resources** — a claim ring around the hall (the camp already has `ring()`), and its
   own stock (wood/stone/food) filled by the settlement over time, or simply a build timer.
2. **A build list** — which buildings, in what order, on which free tiles. Smallest useful set:
   `wall` sections first (it should wall its base), then `farm`/`woodcutter` for its own supply,
   then `barracks`-like spawner so its raids get bigger as it grows.
3. **A build tick** — `camps.gd` placing one building every N seconds at the difficulty's rate
   (`build_every` in `data/bots.json`, e.g. beginner 240 s, intermediate 150 s, expert 90 s).
4. **Save/load** — camp buildings are ordinary model buildings (already saved); the camp needs its
   `built` count and timer in `save_state` so a reload does not restart its base.
5. **Interaction with the player** — its walls block the player's soldiers like any wall; a won camp
   already hands its land over, so the player can take the base the settlement built.

Difficulty idea (needs Jamie's OK on the shape, not the numbers):
`build_every` + `max_buildings` per level, on top of today's raid numbers — so Expert settlements
wall themselves and grow a barracks, Beginner ones put up a couple of sections slowly.

## Other answers recorded 2026-12-07

- **Maps:** keep the listed three (`meadow`, `glacier_teeth`, `ashfall_caldera`) - already what
  `data/maps/maps.json` lists. `data/maps/greycrag_pass.json` is the last unused file; four test
  scripts still name it as a fixture.
- **Difficulty is chosen on the New game page only**, never in Settings (pause menu Settings keeps
  zoom, sound and the older enemy-damage slider; that slider is not the bot level).
- **Pacing bot:** if it means the enemy bot, run both playstyles; if it means the AI player, use the
  "good player" style. Measure on **ashfall_caldera only**.
