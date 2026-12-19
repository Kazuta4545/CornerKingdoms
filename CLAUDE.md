# CLAUDE.md — read this first in a cloud / remote session

Corner Kingdoms: a Godot 4.7.2 base-building / defence game (GDScript), single repo.
Owner: Jamie ("kazuta"; GitHub `Kazuta4545`; in-game map credit "Kazuta").

Everything you need to work on this repo **without access to Jamie's PC** is in this
repo. Start here, then read the two documents below.

## Read these, in this order

1. `PASSOVER.md` — the mid-progress prompt: what is in flight, what is red on
   purpose, the exact gate loop, and the order of work. Written to be read cold.
2. `CHECKPOINT.md` — current state of the world: what shipped, the live build hashes,
   what is red and why, and what is next. It is a snapshot, not a log.
3. `PROGRESS.md` — the long history, one section per change, stating what was verified
   and what was not. Grep it for a feature before redoing work.
4. `docs/SETTLEMENTS_PLAN.md` and `docs/MAP_EDITOR_PLAN.md` — the two active plans.

`CHECKPOINT.md` was written on Jamie's Windows machine and quotes local paths
(`C:\Users\jamie\...`, `../tools/godot/...`). In a cloud container only the
**repo-relative** parts apply — substitute the commands in the next section.

## Running the tests in a cloud container (no Godot preinstalled)

The headless suites are the only truth. Fetch Godot **4.7.2, standard (not .NET)**:
godotengine.org/download → *All downloads* → Linux x86_64, unzip, then from the repo root:

```bash
./Godot_v4.7.2-stable_linux.x86_64 --version                          # must print 4.7.2.stable
./Godot_v4.7.2-stable_linux.x86_64 --headless --path . --import       # first run only
./Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s res://tests/test_army.gd
```

A suite prints one `N passed, M failed` line. Run the full gate (every
`tests/test_*.gd` except `test_base`, 87+ suites) before calling the tree good.

If Godot cannot be installed at all, you can still read, review and edit GDScript and
the JSON under `data/`, but **you may not claim a suite passes** — write "not run".

## Rules that matter here

- Write the failing check first; test data comes from the real JSON in `data/`
  (`maps/*.json`, `biomes.json`, `dungeons.json`, `objects.json`), never a test-only shortcut.
- Never delete or weaken a check to get green. A fixture can move; an assertion cannot.
- A suite printing "0 failed" can still be red: also look for `SCRIPT ERROR` and a
  non-zero exit code.
- Commit identity: `user.name="Jamie"`, `user.email="jamiegozz45@gmail.com"`.
- Docs and green code can go straight to `main`. The website is a separate repo,
  `corner-kingdoms-site` (Next.js on Vercel, live at
  https://corner-kingdoms-site.vercel.app/play); it serves `public/game/index.pck`.
  A deploy only counts when the **served** pck size and sha256 match the local export.
- Map geometry: the three played maps are **48 x 64** tiles (world 768 x 1024), every
  cave along the top edge (y ≈ 3-6), player start `[24,40]`. Open grass is y ≈ 36-60;
  the bottom half is the build area. A Keep must stand more than 17 tiles from a cave
  centre (`influence 8 + leash 7 + clearance 2`, `scripts/territory.gd`), so fixtures
  belong in the lower band — ignoring this once turned ~30 suites red.

## What is open (CHECKPOINT.md holds the fresh version)

- **The Dusk pass is live** (2026-12-19): GitHub Release **v0.10.0** with the map editor.
  Save version 23. Since then: Demolish takes down a living camp's walls with no refund
  (Jamie: "allow it"); live site `d0f6db6` (served pck 2,946,260 B, sha256 `cbaee0f0...`);
  GitHub Release **v0.10.1** (Latest) carries it. `tools/make_release.py` VERSION is v0.10.1. Playtest 2026-12-19 (`docs/playtests/`): open call, a new player's town starves because the tutorial never asks for a Storehouse (Farms deliver only there), and an empty town cannot recover. Jamie's open calls: Meadow's camp in the build band gets braziers
  only; editor torches may stand in the build band. The Dusk mood references stay in the
  private brief: never name them in the repo or the game.
- Red on purpose: `north_raid_sim` and `wolf_sim --job=gather` (balance calls for Jamie).

- A `claude/*` branch may be waiting for Jamie's OK to land on `main`; do not fast-forward
  one without his word. (`claude/corner-kingdoms-alive-0vt3jp` is not one: Jamie asked for
  that pass to go to `main`, and the branch mirrors it.)
- The ALIVE pass (`docs/ALIVE_PLAN.md`, stages 0-7, all on `main` and live). Jamie's
  answers (2026-12-13) are in: a third of the trees (`tiles_per_tree` 90), the wolf digs
  its own Den, hide 0.4. Still open: whether each map pins its enemy camp (with fewer trees
  Meadow's camp is in the build area).
- Wolf jobs and forms (2026-12-13, `WOLF_CREATURE_PLAN.md` section 10; PROGRESS "Wolf jobs
  and forms"): tap the Den for Free / Gather / Help build / Hunt and the spirit (-100 dark
  .. +100 light). The three looks are the three forms: Grey Elder (A), Frost Warden (C:
  waters Farms, Raise finishes a site), Night Pelt (B: life steal, Dread). Every number is
  in `data/wolf.json`; `tests/wolf_sim.gd -- --job=` measures the pace. Save version 19.
  Jamie OK'd it as built (2026-12-13): a camp whose last guard the wolf kills counts as
  won (reward, Camp Hall); Hunt with no camp left hunts raiders within 28 tiles of the Den;
  watering is a perk and Raise the power.
- Test switches: `TreesScript.forced`, `Village.forced`, `WolfScript.forced`,
  `WolfFxScript.forced` (the forms' motes and drops) and the Dusk ones (`static var forced`
  in `scripts/` weather, ruins, torches, life_fx, ground_look, transition, save_icon,
  day_night, idle_fx, impacts and ambience `.gd`) are -1 (the real rule: on only in the
  real game), 0 off, 1 on. Suites and sims run without them unless they turn them on, then
  set them back to -1. `Weather.pinned` holds one kind (the sims' `--weather=`).
- The phone build bar in village mode is exactly one full page (17 buildings and Demolish).
  A new toolbar building pages it and turns `test_phone_deck`, `test_phone_deck_states`,
  `test_research` and `test_review` red; a buttonless type goes in a list such as
  `"creatures"` in `data/buildings.json`.
- Caves get harder **left to right** on every map (Jamie, 2026-12-12; `test_maps` checks it).
- Balance on the taller map: the sims send the first army to the **leftmost** (easiest) cave
  (Jamie, 2026-12-13, `cdb667f`), and the Noticed level is at 48 (`data/impress.json`, "Slow the
  opening"); `map_sim`, `balance_sim` (both ways) and `impress_sim` pass.
- `tools/make_maps.py` is the old 48 x 40 map writer: do not run it, it would overwrite the
  48 x 64 maps.
- Run the gate's suites one at a time: they share `user://test_savegame.json`.
- Done 2026-12-13: settlements stage 5; the **map editor** (`docs/MAP_EDITOR_PLAN.md`, stages
  1-6, `tools/edit_maps.sh` / `.bat`); **full screen** (`docs/FULLSCREEN_PLAN.md`, stages 1-4:
  Esc > Settings > Window = Corner / Window / Full screen on the desktop, Normal / Full screen on
  the web, F11, `settings.cfg [display] mode / pixel / window_rect`; `WindowSwitch` does every
  change through one adapter, faked in `test_window_switch`). Next: settlements stage 6 (tuning,
  a balance pass: Jamie's call).

## Asking Jamie

He plays the web build, so a change is only "done" when it is committed, pushed, and —
if it changes gameplay — exported and deployed with the served hash verified. Report
what you ran, what passed, and what you could not run.
