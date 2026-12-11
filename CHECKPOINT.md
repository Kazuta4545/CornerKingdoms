# CHECKPOINT — Corner Kingdoms, 2026-12-09 (Hermes / DeepSeek)

Read this first; it is the state of the world, not a log. The long history is PROGRESS.md.

## Integration branch: `claude/passover-2026-prompt-7825dc` (2026-12-11, Claude)

**LANDED and pushed 2026-12-09: `main` = `8f28df8`.** The branch's last two commits were
`PROGRESS.md` only; the integration itself had already merged earlier in `fa41c2e`.
A `CLAUDE.md` catch-up for cloud sessions went in at `6054fc5`. It merged, in
order, from `735f890`:
1. `armies-8x10` (Hermes stage 1, ends `94d0a3a`): 8 armies of 10, eight colours, a 4 x 2
   corner grid, the phone deck carries eight, old 20-man armies split on load (save
   version stays 14).
2. `raids-4sides` (Hermes stage 2, ends `b459619`): data only; four sides first at
   growth 2 (Expert), 3 (Intermediate), 4 (Beginner); the clock no longer adds sides.
3. `claude/game-dev-hermes-sync-7a0a47` (`712eee0`): texture pass stage 1 (ground of
   the three played maps, tundra/volcanic cliffs, wood/stone/gate walls).

Gates rerun by Claude after each merge (`ck-qa/logs/passover-1211-*`): armies **87
suites, 5686 passed, 0 failed**; + raids **5708 / 0**; + textures **5708 / 0**; no
`SCRIPT ERROR`, every rc 0. `test_raids_allsides` 8 runs out of 8 green (55/0) after the
raids merge. Palette check PASS on all 685 PNGs. The live web build is game `1fa9050`, pck
1,458,880 B / `06a4387a9bf1e5cf...`, still byte-identical to `build/web/index.pck`, so
`main` and the live game agree (only docs changed since that export).

**Gate state (2026-12-09, after C2 and D1 were merged): 91 suites, 6,273 passed,
0 failed, every rc 0, no `SCRIPT ERROR`.** Full run on `6e1aee9`. Before a gate in a fresh
checkout — or after new art lands — run `--headless --path . --import` first: a stale import
cache (`zombie_0.png` .ctex missing) once failed `test_map_shape`'s "loads with no SCRIPT
ERROR" check on a tree that was fine. Merged today: `construction-c2` (builders carry and
deliver materials, save 16) and `daynight-d1` (the ten-minute cycle). The only assertion
that had to change was D1's `VERSION == 15` check, now `== 16`, because C2 owns that bump.

## Where `main` is

- Repo: `C:\Users\jamie\Documents\Projects for Deepseek\CornerKingdoms` (Godot 4.7.2).
- Godot: `../tools/godot/Godot_v4.7.2-stable_win64_console.exe`.
- Suite: `timeout 280 ../tools/godot/Godot_v4.7.2-stable_win64_console.exe --headless --path . -s res://tests/<name>.gd`
- Site repo: `..\corner-kingdoms-site` (Next.js, Vercel, live at https://corner-kingdoms-site.vercel.app/play).
- `main` is **pushed** to `Kazuta4545/CornerKingdoms` (see `git log`). The site is pushed to
  `Kazuta4545/corner-kingdoms-site`.

## Shipped tonight

| thing | value |
|---|---|
| web game commit | site `e05efe3`, game `1fa9050` |
| web pck | **1,458,880 B** sha256 `06a4387a9bf1e5cf9405029b97f6960f2ed44a8c376ed3b359a755c2a272ea5d` (served hash verified) |
| Vercel | success; `/play` boots with 0 console errors, canvas + start screen |
| Windows exe | **110,727,376 B** sha256 `d2a21ca16ebb3468ab8e7352373834807ca473b3a4d77d2e9c543cf635938da7`, headless smoke rc 0 |
| Windows zip | **38,860,450 B** sha256 `ca60e9856d00d620c30fd5ef47c12a8a5db2207192f4d9176643d6f87e72eefb` (GitHub raw served hash verified) |

## What is new in the last day (newest first)

1. **A camp's walls feed its clan's raids** (stage 4 of `docs/SETTLEMENTS_PLAN.md`, commit `1fa9050`).
   `camps.wall_count()` counts `wall`/`stone_wall` on **un-won** camps; `raids._built_bonus()` adds
   `min(built_bonus_max, walls / built_bonus_per)` raiders to the Northbarrow party. Data:
   `hostile_settlements.json` 3 walls per raider up to +2; Beginner +1 per 6; Expert +3 per 2.
   Tests: `test_hostiles` 28 (was 18), `test_bots` 34, `test_raids` 42, `test_settlement_build` 35,
   `test_raids_allsides` 28, `test_save_v2` 42, `test_army` 77.
2. **No barracks panel; the roof flag is the only way to recruit; 20 per army** (commit `23854e8`).
   `main.open_barracks_row` opens the building, arms the roof flag and prints the hint; `_arm_pull`
   and `_queue_text` are gone; `Armies.MAX_ARMY = 20`, `Barracks.PULL_MAX = 20`; the roof flag shows
   the number it can hand over now. Camp land is not the player's: `territory.sources()` and
   `impress.standing()` skip buildings on camp land (that was the "enemy influence is wrong" bug).
3. **Taller maps, 48x64, caves along the top** (merged from `maps-taller`, `d9fdfd6` + `f2c8f4d`).
   Start tile `[24,40]`; preview/camera/minimap retargeted; a `monument` building exists in data.

## The one thing that bit us, and the recipe

The taller map moved **all caves into the top band (y≈4-5)** and the start from `[24,20]` to
`[24,40]`. The Keep must stand more than `influence 8 + leash 7 + clearance 2 = 17` tiles from any
cave, so the **old fixture blocks (y≈12-30) became illegal** and ~30 suites went red —
they were testing the map, not the game.

**The proven repair** (see `tests/test_army.gd`, 31/20 → 77/0): move the whole fixture block
**down 20 rows** —
- every world cell literal in the old build area gets `+20` in y (placements, spawns, move targets,
  the cells checks compare against);
- `cam.set_cam(Vector2i(x, y))` → `y + 320` (20 tiles × 16 px), so the block stays in the same
  screen place;
- every `tile(x, y)` / screen click that targets a fixture cell gets `+20` in y (screen position
  unchanged, so clicks land where they used to);
- **never** shift cave cells, `map_data` cells, direction vectors (`Vector2i(1,0)`), footprint
  sizes (`Vector2i(3,3)`), or anything with y < 8;
- if a check's subject was a lake that is no longer in the way, retarget it to a lake that still is
  (west x11-16 y17-21, south x21-26 y32-35) — never delete or weaken a check.

The open grass is now y≈36-60. The bottom half is the build area.

## Suites

Full gate (all `tests/test_*.gd` except `test_base`; 87 suites) is the only truth. Baseline before
the fixture repair: **87 suites, 44 red** (`4682 passed, 668 failed`) — all fixture coordinates,
none a game bug. After it:
**87 suites, 5608 passed, 0 failed, no `SCRIPT ERROR`, every rc 0** (`ck-qa/logs/final-1209b/`).
`ck-qa/logs/` keeps every run's `summary.txt` (one line per suite: `name|rc|N passed, M failed|SCRIPT_ERROR=n`).

### The sims after the taller map (measured 2026-12-09 night)

`north_raid_sim` PASS (4 raids, 14 raiders killed) once its fixture moved down; `dungeon_sim` PASS;
`burrow_sim` done. Still red, all for the same reason — **the map is 24 tiles taller, so the
northern cave sits ~33 tiles from the town instead of ~10**:

- `raid_sim` FAIL — the revenge party reaches town, 6 soldiers intercept it, the house takes 0
  damage. The sim expects a raid to damage a building; on the taller map the walk is long enough
  that the defenders always win. Fix by spawning the target house nearer the cave or by using
  `raid_side_distance` sides, not by loosening the expectation.
- `map_sim` FAIL — meadow and ashfall "not cleared (0 soldiers left)": the bot climbs to the
  caves along the top and dies there. Glacier Teeth passes.
- `balance_sim` FAIL, `impress_sim` FAIL (first level "at never", wanted 5:00-8:00), `grow_sim`
  FAIL — pacing numbers measured on the 48x40 map.

Treat those as a **balance pass on the taller map**, not test repair: stage 6 of
`docs/SETTLEMENTS_PLAN.md` plus a pacing measurement is the natural home.

## Next, in order

1. **Stage 5 of the settlements plan** — a won camp hands its buildings to the player instead of
   deleting them (`camps.gd`, `town.gd`, `tests/test_neutral_camps.gd`). Then stage 6 (tuning + an
   ashfall pacing hook). `docs/SETTLEMENTS_PLAN.md` has the table and the rules.
2. **Map editor, stages 2-6** (`docs/MAP_EDITOR_PLAN.md`, `scripts/map_editor/map_doc.gd` done,
   `tests/test_map_doc.gd` 123 checks green). Next is the window (`scenes/map_editor.tscn`,
   terrain paint with the game's own art).
3. The camp's farm/woodcutter/quarry are still **scenery** (a camp has no villagers or economy).
   Stage 4 made the walls matter; the supply chain is still only decorative. Decide with Jamie
   whether supply should also feed the clan (more party, faster builds) or stay decorative.
4. `test_sfx`'s "even with every voice busy" check is a **load-dependent flake** (fills every audio
   voice, needs `playing_count() == voices.size()` after one frame; passes 3/3 alone, sometimes drops
   one voice in a long sequential loop). Worth making robust, not weaker.

## Standing rules (unchanged)

- Write the failing check first; the runtime data comes from the real JSON (`data/maps/*.json`,
  `biomes.json`, `dungeons.json`, `objects.json`), never a test-only shortcut.
- Never claim a deploy is live without matching the served file's size **and** sha256 to the export.
- A suite printing "0 failed" can still be red: check for `SCRIPT ERROR` too.
- `build/CornerKingdoms.exe` is gitignored; the zip in `build/` is tracked and is what the download
  link serves (`.../raw/main/build/CornerKingdoms_win64.zip`).
