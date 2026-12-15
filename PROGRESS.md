# Corner Kingdoms: progress

## Woodcutter rule removed, villagers verified, QA nits (2026-12-08, Hermes/DeepSeek)

Jamie: "remove the need for a woodcutter to be near a storehouse" and "make sure villagers are properly walking across paths and not glitching out or getting stuck in buildings", plus a pass over the QA report's remaining nits.

### Done
- **The rule is gone (village mode).** `data/buildings.json`: the Woodcutter's `"village"` block keeps `"needs_adjacent": null` and `"carries": "log"` and no longer carries `needs_near` (was `storehouse` / `small_storehouse` within 6 tiles). A Woodcutter now works wherever a grown tree is within 3 tiles (`needs_source`), however far the Storehouse is. Its carrier still walks the load to the cheapest reachable depot, so distance costs time, and a Woodcutter walled off from every depot still pauses on "No path to a Storehouse" (the carry rule, not the old distance rule). The plain (non-village) catalog keeps `needs_adjacent: "storehouse"`; no shipped build uses it.
- **Texts follow the rule.** A tree-less Woodcutter's need text is now "a grown tree within 3 tiles" (no Storehouse half); the details panel, the type summary and the Auto reason lose the Storehouse line. `trees.gd` plants wherever a Woodcutter stands. README and `build/PLAY.txt` state the tree rule.
- **Tests re-encode the new spec.** `test_storehouse`: the Woodcutter works at any distance (4 positions), with no Storehouse at all, and behind a wall; the legacy Small storehouse keeps its +50 storage but gates nothing; the Auto check asserts the far Woodcutter's slot is offered and filled. `test_trees`: a Woodcutter far from the Storehouse plants saplings. `test_carriers`: a far Woodcutter works and carries; the trees hook is the only "not working" state left. Totals after: `test_storehouse` 71, `test_trees` 114, `test_carriers` 135, all 0 failed.
- **Villagers: new guard suite** `tests/test_village_walking.gd` (20 checks) on a real `Main` village: a villager walks House -> Farm for 40 s and never stands on a solid tile; a road two rows off the straight line wins (>= 4 road tiles on the route, `speed_at` doubles there); several villagers run 120 s with 0 solid-tile samples, 0 off-map samples and no outside villager still for >= 1 s; a Pond dropped on a walking villager's route re-plans it, nobody stands on the Pond. Proven able to fail: with the re-plan removed on building placement "nobody stands on the Pond" fails (40 samples); with `WALK_SPEED = 0` the stall check fails at 119.97 s.
- **No walking bug found in the shipped code** beyond that: the 2026-12-06 villager fixes hold. One quirk is documented, not changed: when a House and its workplace share a door tile the path is 1 tile and the villager stays indoors (drawn only while outside), which is correct but looks like an idle workplace.
- **QA nits.** The five `check(true, ...)` notes that could never fail are gone (`test_big_map`, `test_yards`, and the three conditional `else` branches in `test_neutral_camps` / `test_raids` / `test_tutorial_quests` now print a note instead of counting a pass); the four history comments cite the rule, not the incident (`main.gd`, `save_game.gd`, `army.gd`, `grid_view.gd`); `storehouse_note` builds its plurals through `_plural()`. The `impress_meter.hovered` nit was wrong: `village.gd:73` connects it (`_show_impress`), so the signal stays.

### Decisions
- The `needs_near` data key and its `economy` support stay (data-driven; one type could use it later). Only the Woodcutter's use of it is removed.
- The sims' "resources still in use at exit" lines are engine teardown noise from the static sprite caches; clearing statics at exit risks a crash on quit, so they stay and the suites/sims are judged on rc and `SCRIPT ERROR`.

## Barracks pull and wolf plan (2026-12-07, Hermes/DeepSeek)

Goal: an army is made by clicking a Barracks / Archery Range, clicking it again, then dragging: the distance sets the count, the men are paid for and queued at that building, and the flag fills as they train. The ring gesture is gone; a flag is disbanded by dragging it onto its own military building. Plus a design-only wolf creature plan (no code).

### Done
- **Step 1 read-only check.** `main` at 3308627, clean except the 4 untracked `screenshots/wall_*` and `tests/wall_shot_v.gd.uid` (left alone). Baseline: `test_army_flags` 28 passed, `test_two_barracks` 50 passed, both 0 failed.
- **Step 2 failing test first.** `tests/test_army_pull.gd` failed on the old tree for the right reasons: version 13, no `armed_building`, and a drag with no free soldiers made no flag. Now 42 passed.
- **Steps 3-6: input + count + pay/queue + disband.** `grid_view` no longer has `FLAG_RING`: a first press on a training building arms it (roof flag lifted, `armed_building`), the second press starts `FLAG_PULL`, motion sets the count, release plants the flag through `Armies.create_pending` and `Barracks.enqueue_pull`. A placed flag drags as `FLAG_MOVE`; dropped on a building that trains its kind it cancels its orders (`Barracks.cancel_army`, the panel's refund path) and disbands.
- **Step 7 save.** Flags carry `pending`; `SaveGame.VERSION` 13 -> **14**; the pins in `test_save_v6/v7/v8` and `test_armies` say 14. A v13 flag (no `pending`) loads with 0, tested in `test_army_pull`.
- **Ported suites:** `test_army_flags` 36 passed (was 28: ring drag replaced with "a placed flag drag no longer sizes it" and drop-on-building disband), `test_two_barracks` 51 passed (was 50: pulls now queue instead of drafting free men; roof flags no longer depend on the free pool), `test_armies` 57 and `test_touch` 20 unchanged and green. `flags_shot.gd` now shoots `_pull.png`.
- **Edge found by review: demolishing a Barracks.** Its queue was refunded but a pulled flag was left "pending" forever. `Barracks._on_removed` now tells the flag (`Armies.orders_cancelled`) how many of its orders died, and the flag goes when it has no men and nothing left on order. Covered in `test_army_pull` (demolish the building: flag gone, queue gone, places freed, costs refunded).
- **Portrait and phone (step 8).** `tests/pull_shot.gd` (new) shot a desktop and a portrait pull; both were looked at: the ring, the "6" ghost flag and the lifted roof flag fit above the deck. The first full run found two phone suites red because a closed panel left the roof flag armed (`test_phone_deck_states` 5 failed, `test_phone_touch_taps` 4 failed). Fixed with `grid_view.disarm()`, called from `main.close_barracks`, `pick_building` and `pick_demolish`; both suites are green (241 and 16).
- **Step 9 full suite.** 82 suites, **5298 passed, 0 failed, 0 `SCRIPT ERROR`**, every run exit 0 (baseline 81 suites / 5239 passed; `test_army_pull` adds 50, the two ported suites add 9).
- **Step 10 web.** `build/web/index.pck` **1,428,072 bytes**, md5 `4b762426f74ea3a0f219ffd41c12589f`; copied to the site clone, `"index.pck":1428072` in `public/game/index.html`, site `main` pushed as `b30f176`. Vercel serves `content-length: 1428072` on `/game/index.pck` (checked at 12:58) and `/play` loads the start screen in a real browser: "Corner Kingdoms", "Map: Green Meadow", "Bot: Intermediate".
- **Step 11 desktop.** Exe **110,696,568 bytes**; `build/CornerKingdoms_win64.zip` **38,893,843 bytes**, SHA-256 `bf0c0455d27fcb729862e36c4bb9fd7e190fe151e7c513195b6e6108a2a8c2ab`, containing `CornerKingdoms.exe` + `PLAY.txt` at the root. Unzipped to a temp folder and ran `--headless --quit-after 40`: exit 0, log shows the 18-type catalog, Green Meadow and the start screen.
- **Track B.** `WOLF_CREATURE_PLAN.md` committed alone (`ff19612`): fantasy, the B&W2 paraphrase, our 256 px version, the numbers table, Hati/Fenrir paths, integration map (save 15), 8 stages, tests and 6 open questions. No wolf code, data or sprites.

### Next
- Nothing: shipped. `main` pushed after the build.

### Unverified
- Nobody has played the new gesture by hand (mouse or phone): the suites send events, and the portrait check is a screenshot of a drawn pull, not a finger on glass.
- The wolf plan is design only; none of its numbers have been simulated.

### Decisions
- The drag maximum is `min(free queue slots, what the stock pays for, House room)` at that building, computed by `Barracks.accept_cap`; the pulled flag takes no free soldiers.
- A pull always makes at least 1 soldier; `size_for_distance` stays the count curve (0 was the old ring's disband).
- Armed state is a grid_view field; a press elsewhere disarms, and so do closing the training panel and picking a build/demolish tool (found by the phone suites).
- The roof flag is shown on every training building regardless of the free pool; it is lifted while armed.
- Disbanding by drop is allowed on any military building that trains the flag's kind (buildings have no saved kind-specific origin id).
- Save: flags gain `pending` (a pulled flag must remember the men still training for it); `SaveGame.VERSION` 13 -> 14; a v13 flag loads with `pending` 0.

## Merge and release (2026-12-07, Hermes/DeepSeek)

Goal: every branch with work not in `main` merged, all suites green, web + Windows builds rebuilt and published.

### Done
- **Step 1 read-only check.** `main` at 9cf01cd, clean except the 4 untracked `screenshots/wall_*` plus `tests/wall_shot_v.gd.uid` (left alone).
- Branches with unique commits, verified with `git rev-list --count main..<b>`: `flag-armies` 11, `group-pathing` 15, `raid-burrows` 15, `storehouse-sizes` 1. Three remote-only branches also showed unique commits and were checked, not merged:
  - `origin/claude/affectionate-brown-ebr7z2` (6): tech tree / Gate / Watchtower from 2026-12-03. Superseded: `main` has the newer tech tree (65a5457 2026-12-04, then 0214eb4 2026-12-05) and animated `gate_0..15`. Merging would regress.
  - `origin/claude/expanding-world-gras8q` (2): the PAUSED expanding-world design note + throwaway `tests/spike_world_perf.*`. `main` already quotes its spike numbers and Jamie's answers (PROGRESS "Performance" and "Settlements" sections). Not merged: docs-only, and its own note says "nothing merged".
  - `origin/codex/research-start-fix` (1): `git cherry` shows the patch is already in `main` (646c67b).
- **Step 2: `flag-armies` merged** (merge commit below). Conflicts and how they were resolved:
  - `.gitignore`: kept both sides (`.tokgraph/` + `probe_out/`, `step_out/`).
  - `PROGRESS.md`: kept both sections (main's "Fix: attack order on an unreachable enemy" and the branch's "Flag armies").
  - `scripts/army.gd`: took the branch's file (it is the only side with the flag-army/`walls_present`/`can_reach`/`order_blocked` code) and ported main's two newer additions onto it: `path_searches` (`tests/test_attack_unreachable.gd` reads it) and the 9cf01cd `_draw` foot offset so an archer on a wall stands on the cap.
  - `tests/test_attack_unreachable.gd`: the rig set the water AFTER `army.setup()` and never rebuilt nav, so the A* grid still called the lake walkable; main's hybrid-only route masked it, the branch's ground routing exposed it. Fixed the rig (`army.rebuild_nav()` in `water_line`) and gave the soldier time to walk to the closest tile before the "does not shuffle" snapshot (same assertion, later observation point). The freeze check now counts 5 searches in 2.0 s, exactly main's baseline.

### Result (all steps done)
- Merge commits: `4705c88` flag-armies, `6c8b2e9` group-pathing, `081aab1` raid-burrows, `6bd0b6f` storehouse-sizes. `git rev-list --count main..<branch>` = 0 for all four.
- **Full suite on the merged tree: 81 suites, 5231 passed, 0 failed, 0 `SCRIPT ERROR`, every run exit 0** (baseline before the job: 80 suites, 5212 passed on group-pathing 6d9eb50). Sims: `grow_sim` PASS, `burrow_sim` exit 0 ("burrow sim: done"; it prints no PASS line).
- **Old saves:** probe loaded every fixture in `tests/fixtures/` (v7 x4, phone_portrait v12) through `Main` on the merged tree; every building in each save came back (5/5, 26/26, 26/26, 26/26, 6/6), `5 passed, 0 failed`. `SaveGame.VERSION` stays 13 (no bump needed).
- **Web:** `build/web/index.pck` 1,420,824 bytes, md5 `dfcf1486094231219f40933e0e151bb1`; copied to the site clone, `"index.pck"` size string updated, site `main` pushed as `4afd959`. Vercel serves `content-length: 1420824` on `/game/index.pck` (checked at 11:47:21) and `/play` loads the start screen in a real browser: "Map: Green Meadow" and "Bot: Intermediate" buttons visible.
- **Desktop:** exe 110,689,320 bytes; `build/CornerKingdoms_win64.zip` 38,825,857 bytes, SHA-256 `6a25aeb105b9a42a307a91193afce59fa2fafa4d68b55e29f6086ced5cbe14cd`, containing `CornerKingdoms.exe` + `PLAY.txt` at the root. Smoke test: unzipped to a temp folder, ran `--headless --quit-after 60`, exit 0, log shows the catalog, map (Green Meadow) and start screen.

### Fix after release: bot difficulty on the in-game New game page (2026-12-07)
Jamie: "new game does not allow you to change bot difficulty". True: only the start screen had the Bot button. `scripts/pause_menu.gd` now builds a `new_bot` button on the New game page (`Bot: <level>`), between the map picker and Start. `press_new_bot()` cycles `Bots.ids()` and calls `Bots.set_level` at once (so `main.new_game` saves it), `sync_new_bot()` labels the page when it opens, and tapping it after Start is armed disarms Start again. The page still fits 256 px. `tests/test_bots.gd` gained `_test_new_game_bot` (8 checks). New totals: **81 suites, 5239 passed, 0 failed, 0 SCRIPT ERROR**; web pck 1,421,288 bytes (md5 `c0dc04036fc0deea247387395c38370d`, site `75c1b22`); zip and exe rebuilt 2026-12-08 (`392d847`), sizes and SHA-256 in the section below, smoke-tested (exit 0).

### Windows build rebuilt from `2fdcf67` (2026-12-08, QA fix pass)
The zip in `build/` was a day behind `main` (built 2026-12-07 12:57, before the Beginner raid ladder and the camp builds). Re-exported with the repo's "Windows Desktop" preset (`binary_format/embed_pck=true`), then re-zipped with Python's `zipfile` (exe + `PLAY.txt` at the root; git-bash has no `zip`). Rebuilt again after the Woodcutter rule change and the hover-box line (`392d847`), so the numbers below are that build:
- `build/CornerKingdoms.exe` **110,701,688 bytes**, SHA-256 `c2d7ef687e80dbcee0b0fce4aad88cded5d0bba0db0b186f66204b78a9a12d81`.
- `build/CornerKingdoms_win64.zip` **38,898,932 bytes**, SHA-256 `d56a6df5d1f359221f2bbf400bb2137c4da9beafc5ad1a83b2f287c5d22cbb8d`; its exe entry is dated 2026-12-08 06:53:42, after HEAD (`392d847`, 06:51).
- Smoke test: unzipped outside the repo into a temp folder, `APPDATA` pointed at a fresh temp dir, `CornerKingdoms.exe --headless --quit-after 40` -> exit 0, log has `catalog: loaded 18 building types` and `start_screen: start 84 108 88 16` (the leaked-instance warnings at exit are the usual preloaded-resource noise).

### Unverified
- Nobody has played the merged build on a phone or a real desktop window: the browser check is a screenshot of the start screen, the exe check ran headless (no window).
- The bot levels were only exercised by their suites, not played.

### Decisions
- Merge order: `flag-armies` -> `group-pathing` -> `raid-burrows` -> `storehouse-sizes` (oldest base first, as the brief says; the later two contain the first).
- The three extra remote branches are not merged, for the reasons above.
- **After every merge: run `--import`.** A merge that adds a `class_name` script (e.g. `Bots`) leaves `.godot/global_script_class_cache.cfg` stale; without the import every suite dies with `Identifier "Bots" not declared`.
- **`group-pathing` merged.** Only `scripts/army.gd` conflicted (the branch has the A* wall-route heap; my main-side ports from merge 1). Resolution: took the branch's file again and re-applied `path_searches` (2 call sites) and the elevated draw offset.
- **`tests/test_save_v2.gd` picker section adapted to the 3-map catalog** the branch ships (`meadow`, `glacier_teeth`, `ashfall_caldera`): the old code indexed `MapCatalog.ids()[3]` / `[19]` and expected "20/20", which raises `Out of bounds get index '3'` (a real SCRIPT ERROR the branch itself had). The same navigation/wrap/confirm assertions now use the catalog size: next -> `ids[at+1]`, `at+2` prev clicks -> wraps to the last map, count `%d/%d`. Nothing loosened; `at == 1` is still asserted.

## Decisions
- **RTS update (2026-11-29):** see "RTS expansion chat" at the end: 48x40 scrolling map, Keep + influence, Barracks, soldiers, caves. Right click now gives orders; removing buildings is the Demolish tool (X).
- **Engine: Godot 4.7.2 stable** (standard build, GDScript, GL Compatibility renderer). Reason: free, small 2D footprint, built-in borderless and always-on-top window settings, beginner-friendly GDScript, exports a standalone Windows .exe.
- Window: 256 x 256 viewport, borderless, always on top, placed at the bottom-right of the primary monitor's usable area (above the taskbar) by `scripts/window_sizer.gd`. Window size 256/512/768/1024 (Settings). Esc opens the pause menu (when no building is selected); Exit in the menu quits.
- Pixel art: nearest-neighbour default texture filter, stretch mode `viewport` + scale mode `integer`, 2D pixel snapping.
- Layout (updated by grid chat, see below): `scenes/main.tscn` is a single Main Node2D; everything else is built in code by `scripts/main.gd`. `scripts/grid.gd` (setup chat's placeholder grid) is no longer used: `scripts/grid_view.gd` draws the grid now. It can be deleted once Jamie agrees.

## Done (setup chat, 2026-11-29)
- Godot 4.7.2.stable.official.ed1daf0bf found (winget install). Mono 4.7.2 also installed.
- Project ran (`--quit-after`): log printed `usable=1920x1032 size=(256,256) pos=(1664,776) borderless=true on_top=true`. A screenshot showed the grid in the bottom-right corner.

## Conflict between chats (2026-11-29), resolved
- The setup chat and the grid chat ran at the same time in this folder. The grid chat created `project.godot` and `scenes/main.tscn` at the same moment the setup chat did, and replaced the setup chat's `scripts/main.gd`.
- Jamie told the grid chat to continue. `project.godot` now merges both chats' settings (stretch viewport + integer, pixel snap, GL Compatibility, borderless, always on top). Corner placement and Esc-to-quit were moved into the new `main.gd`. A windowed run printed `usable=(1920, 1032) size=(256, 256) pos=(1664, 776)`, the same as the setup chat's result.
- The economy chat also changed `data/buildings.json` during this time (it added `grid`, `economy` and more buildings). The grid code reads that format.

## Done (grid / base-building chat, 2026-11-29)
Files:
- `scripts/grid_model.gd` (`GridModel`): grid data only, with no drawing. Tracks bounds and occupied tiles; provides `can_place`, `place`, `remove_at`, `building_at`, `get_all_buildings`, `count_by_type`, and the signals `building_placed(id)` and `building_removed(id, info)`. **The economy should hook in here.**
- `scripts/building_catalog.gd` (`BuildingCatalog`): loads `data/buildings.json`, which can be a plain array or an object with `grid` / `economy` / `buildings`. Each type has `id`, `name`, `size` (Vector2i), `cost` (Dictionary), `color` (Color), plus any extra keys left untouched (`population`, `workers`, `produces`, `needs_adjacent`). Also provides `grid_size` (from `grid`), `raw` (the whole file, e.g. `raw.economy`) and `cost_text()`. Bad entries are skipped with a warning.
- `scripts/grid_view.gd`: draws a checker ground, grid lines, buildings (color plus name, or the first letter if the name doesn't fit) and the hover highlight. It handles mouse input.
- `scripts/toolbar.gd`: a bottom strip with one button per building from the data (keys 1-9) and a status line (name, size, cost).
- `scripts/main.gd`: wires everything together and places the window.
- Tests: `tests/test_grid_model.gd` (33 checks) and `tests/test_scene.gd` (24 checks, which send real mouse and keyboard events through the main scene).

Controls: 1-9 or a toolbar button picks a building. Left click or drag places it (the top-left tile goes under the cursor). Right click or drag removes a building (no refund). Tab hides/shows the toolbar. Esc deselects, or quits if nothing is selected.

Grid size comes from `grid` in the data file (currently 16 x 13 = 208 px). The 48 px strip below it holds the toolbar, so the toolbar never covers tiles.

To add a building: add one entry to `buildings` in `data/buildings.json` (id, name, size [w,h], cost, color). The toolbar button appears automatically; no code edit is needed. Tested with a 4th/6th type.

Verified by running (Godot 4.7.2 console exe):
- Headless: `--headless --path . -s res://tests/test_grid_model.gd` printed 33 passed, 0 failed. `-s res://tests/test_scene.gd` printed 24 passed, 0 failed. These cover hover on all 208 tiles, valid/invalid highlight, overlap, off-edge, flush in the corner, drag-place skipping occupied tiles, drag over occupied tiles, no placing after release, toolbar clicks not reaching the grid, right-click removal through a non-origin tile, right-drag removal, and Esc deselect.
- Windowed screenshot: grid, labelled buildings, red invalid highlight, and the 6-button toolbar below the grid all rendered correctly.

Not verified:
- Real hand testing with a mouse (all input was simulated).
- The green highlight in a screenshot (it is checked in code only).
- Window position on a second monitor.

## Done (economy chat, 2026-11-29)
Files (new):
- `scripts/resource_manager.gd` (`ResourceManager`): stockpile with `add`, `can_afford`, `spend` (all-or-nothing), `missing`, signal `changed`. Amounts are floats; the UI shows whole numbers (rounded down).
- `scripts/economy.gd` (`Economy`): rules on top of GridModel: `check_place`/`try_place` (tiles, then population, then cost; pays only on success), `try_remove` (no refund; a House whose people are working can't be removed), `population_capacity`, `workers_used`, `is_active` (needs_adjacent rule), `production_rates`, `tick(delta)`.
- Tests: `tests/test_economy.gd` (49 checks, headless), `tests/test_live_production.gd` (real 60 s run of the main scene; `-- --seconds=N --shot=path.png`).

Small edits to the grid chat's files (GridModel API and data format unchanged):
- `scripts/grid_view.gd`: optional `economy` var. When set, the highlight uses `economy.check_place` (so it's red when you can't afford it or have no free workers), and placing/removing goes through the economy. New signal `action_blocked(reason)`. Idle buildings (a Woodcutter with no Storehouse touching it) get a red dot in the top-right corner.
- `scripts/main.gd`: creates the Economy, calls `economy.tick(delta)` every frame, adds the stockpile line at the top (mouse passes through it), and shows block reasons ("Need 5W", "Need a House (pop 4/4)") in the toolbar status line for 2 s.
- `tests/test_scene.gd`: gives itself 99999 of each resource plus extra population at the start, because it tests grid input, not costs.

Screen: top line `F38 W43 S1 G1  Pop 6/8` (resources, then workers used / capacity). The toolbar status shows the selected building's cost, output, workers and population, e.g. `Market 10F 30W 20S  +0.2G/s  2wk`.

### Starting numbers and rates (all in `data/buildings.json`)
| What | Value |
|---|---|
| Starting stockpile | Food 20, Wood 50, Stone 0, Gold 0 |
| Base population (without houses) | 0 |
| House 2x2 | 15 Wood, +4 population |
| Farm 2x2 | 10 Wood, 1 worker, +0.5 Food/s |
| Storehouse 1x1 | 10 Wood (enables Woodcutters touching it) |
| Woodcutter 1x1 | 5 Wood + 5 Food, 1 worker, +0.5 Wood/s only if edge-touching a Storehouse |
| Quarry 2x2 | 25 Wood + 10 Food, 2 workers, +0.25 Stone/s |
| Market 2x2 | 30 Wood + 20 Stone + 10 Food, 2 workers, +0.2 Gold/s |

Opening the start pays for: House, Storehouse, Woodcutter, Farm. That leaves F15 W10, Pop 2/4.

How to tune: edit the numbers in `data/buildings.json` and press F5. Keys: `economy.starting_stockpile`, `economy.base_population`, and per building `cost`, `population`, `workers`, `produces` (resource: amount per second), `needs_adjacent` (building id that must touch it). No code changes are needed; the tests read their expected values from the same file.

### Verified by running (Godot 4.7.2 console, headless unless noted)
- `test_grid_model.gd` 33 passed, `test_scene.gd` 24 passed, `test_economy.gd` 49 passed.
- Economy test covers: all-or-nothing spend; the start affords the opening; a failed buy (too poor, overlap, off-grid, no house) changes neither stock nor tiles; the cost is taken once; a simulated 60 s gives exactly +30 Food, +30 Wood (only the woodcutter touching a storehouse), +15 Stone, +12 Gold; the woodcutter stops when its storehouse is removed; placement is blocked at the population limit; a house in use can't be removed; removing an unused house lowers capacity; changing `produces` changes the rate.
- `test_live_production.gd`, 60 s of real time: 14 passed. The game produced +30.00 Food, +30.00 Wood, +15.00 Stone and +12.00 Gold in 59.84 s of measured wall time (within 0.3%), and the label changed 37 times and ended matching the stockpile (`F65 W70 S15 G12  Pop 6/8`). Also a windowed 6 s run with a screenshot: the top line updated live, there was a red highlight on an unaffordable Market, and the status line showed the cost.

### Balance problems noticed (not fixed: tuning decisions for Jamie)
- Gold has no use yet: nothing costs Gold. Stone is only used by the Market.
- Food only pays for building costs (there's no upkeep), so it piles up once 1-2 farms run.
- The Woodcutter pays itself back in about 10 s (5W+5F for 0.5W/s). Wood snowballs, and population (one 15W House per 4 workers) is the only brake.
- A 1x1 Storehouse can serve at most 4 Woodcutters (its 4 sides). That's the only reason to build more storehouses.
- No storage cap, so resources grow forever while idle. Removing a building refunds nothing.

### Next
- Tune the numbers above, or give Gold a use (e.g. a gold cost on a later building).
- `HANDOVER_PROMPT3.md` deleted (Jamie agreed, 2026-11-29).

## Done (pixel art chat, 2026-11-29)
All art is original and drawn pixel by pixel by `tools/make_sprites.py` (Python + Pillow) from one shared palette. To change a sprite, edit its `make_*` function and run `python tools/make_sprites.py`. The script rewrites every PNG and checks that each one uses only palette colours, with no half-transparent pixels. You can also open any PNG in GIMP and paint over it (steps below), but running the script again will overwrite those edits.

### Palette: `assets/palette/corner_kingdoms.gpl` (32 colours)
- Ramps: outline + shadow (2), green 0-5 (6), brown 0-5 (6), red 0-3 (4), grey 0-4 (5), gold 0-3 (4), blue 0-2 (3), white, purple. Light comes from the top-left.
- `assets/palette/corner_kingdoms.png` is an 8 x 4 swatch (1 px per colour).
- Installed in GIMP: copied to `%APPDATA%\GIMP\3.2\palettes\`. A GIMP 3.2.8 batch check printed `LOADED 32 8` (32 colours, 8 columns).

### Sprite files (all PNG, all in the palette above)
| File | Size | Colours | Notes |
|---|---|---|---|
| `assets/sprites/terrain/grass_1.png` | 16x16 | 4 | plain grass + tufts |
| `assets/sprites/terrain/grass_2.png` | 16x16 | 8 | tiny white/yellow flowers |
| `assets/sprites/terrain/grass_3.png` | 16x16 | 7 | pebble |
| `assets/sprites/terrain/grass_4.png` | 16x16 | 5 | clover patch |
| `assets/sprites/terrain/grass_5.png` | 16x16 | 6 | dirt patch (rare: about 1 in 30 cells) |
| `assets/sprites/buildings/farm.png` | 32x32 (2x2) | 16 | wheat rows, fence, red barn, scarecrow |
| `assets/sprites/buildings/house.png` | 32x32 (2x2) | 22 | red tile roof, chimney, timber-frame wall |
| `assets/sprites/buildings/storehouse.png` | 16x16 (1x1) | 11 | plank roof, stone wall, crate |
| `assets/sprites/buildings/woodcutter.png` | 16x16 (1x1) | 11 | pine, log pile, stump + axe |
| `assets/sprites/buildings/quarry.png` | 32x32 (2x2) | 14 | stepped pit, crane, cut blocks, cart |
| `assets/sprites/buildings/market.png` | 32x32 (2x2) | 19 | two striped stalls, banner, coin chest |
| `assets/sprites/ui/icon_food.png` / `icon_wood.png` / `icon_stone.png` / `icon_gold.png` | 8x8 | 5-6 | apple, log, rock, coin |
| `assets/sprites/ui/frame.png` | 16x16 | 6 | toolbar 9-slice frame (4 px border, gold rivets) |
| `assets/sprites/ui/bar.png` | 6x6 | 3 | stockpile bar 9-slice (2 px border) |
| `assets/sprites/ui/button.png`, `button_hover.png`, `button_pressed.png` | 8x8 | 4 | toolbar buttons, 9-slice (3 px border) |

### Code changes
- `scripts/grid_view.gd`: draws grass tiles (the same tile in the same cell every run) and building sprites. A building with no `assets/sprites/buildings/<id>.png` still falls back to its data colour + name, so a new building added only in the data file still shows up. Grid lines are now 1 px rects at 10% black, so they land on whole pixels.
- `scripts/stock_bar.gd` (new): the top line now shows an icon + amount per resource, then `Pop x/y`. `main.stock_label.text` still equals `economy.stock_text()`, so the tests are unchanged.
- `scripts/toolbar.gd`: the panel uses the wooden frame, and the buttons use the pixel button textures (gold border = selected). It falls back to the old flat boxes if the PNGs are missing. Padding was trimmed so the toolbar still fits in the 48 px strip.
- `project.godot`: font antialiasing off and subpixel positioning off, so 8 px text is crisp instead of blurry.
- `data/buildings.json` is unchanged. The `color` values are kept as the fallback.
- Tests (new): `tests/art_preview.gd` (sprites on grass, 1x + 2x shots) and `tests/art_shot.gd` (the real game with every building, 1x + 2x shots). Run: `godot --path . -s res://tests/art_shot.gd -- --out=C:/path/prefix`.

### Verified in Godot 4.7.2
- Farm first: the 1x capture matched the PNG exactly (0 pixel mismatches), and the 2x window looked crisp.
- Terrain: an 8 x 8 mix of all 5 tiles showed no visible seams.
- Whole game window (`screenshots/art_1x.png`, `screenshots/art_2x.png`): all 6 buildings, the icon stock bar and the framed toolbar read clearly at 1x. At 2x (512 x 512 window grabbed from the screen), every 2x2 block is a single colour, so nothing is blurred. The only differences from a perfect 2x copy are 1-step colour rounding where the see-through grid lines blend, plus the Windows "Activate Windows" watermark that sits over the screen.
- Existing tests still pass: grid 33/33, economy 49/49, scene 24/24, live production 14/14 (5 s run).

### Polish pass (same day)
- House roof redrawn: the far slope is lit (red2/red3) and the near slope is one step darker, with staggered tile gaps instead of vertical stripes.
- Woodcutter: the pine was moved left and its tip trimmed, so its outline and shadow stay inside the 16 px tile.
- Hover highlight checked with the new art: `art_shot.gd` now sends a real mouse-move event. The green highlight on a free spot (`screenshots/art_1x.png`) and the red one over the Quarry (`screenshots/art_1x_invalid.png`, run with `--invalid`) both read clearly. The 2x grab still has 0 blurred 2x2 blocks, and all tests pass again (33/49/24/14).

### Still rough / not done
- The toolbar buttons wrap to 2 rows (6 buttons). A 7th building would need a 3rd row, which won't fit in the 48 px strip.
- No building art yet for future buildings, no animation (smoke, crops) and no water or road tiles.
- Blender wasn't used (and isn't installed). Every sprite is flat pixel art.

### Edit a sprite or use the palette in GIMP (beginner steps)
1. Open GIMP (Start menu > GIMP 3).
2. File > Open > `C:\Users\jamie\Documents\Corner Kingdoms\assets\sprites\buildings\house.png`.
3. View > Zoom > 800% (or press 8 a few times).
4. Windows > Dockable Dialogs > Palettes, then double-click **Corner Kingdoms**. Click a swatch to make it the paint colour.
5. Press N for the Pencil tool (hard 1 px edges, not the Paintbrush). In Tool Options, set Size to 1.
6. Paint. Use Shift+E for the eraser, and in its Tool Options tick "Hard edge".
7. File > Overwrite house.png (this keeps it a PNG). Then press F5 in Godot.
Remember: `python tools/make_sprites.py` regenerates every sprite and will undo hand edits. Run it only if you edit the script instead.

## Open bugs / notes (older; all resolved by the fix chat below)
- ~~*.json export filter~~: done in `export_presets.cfg`.
- ~~Tooltips cut off~~: replaced by an in-window info box.
- ~~16 x 16 grid under the toolbar~~: startup layout guard + test.
- ~~Resize check~~ and ~~Windows export~~: done.

## Fix chat (17 issues), 2026-11-29
### Jamie's answers (batch questions)
- Export: Mono 4.7.2 editor + its installed templates (no download).
- `scripts/grid.gd`: OK to delete.
- Balance: apply all four parts: slower Woodcutter (10W+5F, 0.3 W/s), Food upkeep (0.05 F/s per worker; at 0 Food everything except Farms pauses), storage cap (100 per resource, +50 per Storehouse), Manor (20W 20S 15G, +10 pop) + 50% refund on removal.
- Roads: Jamie wants a gameplay effect: villagers walk faster on roads and prefer roads over grass. There were no villagers yet, so this chat adds visual walkers (house <-> workplace) that path-find with roads costing less. Production is not affected by walking.
### Progress
- Step 1: baseline tests pass (33 / 49 / 24 / 14).
- Step 2 Export: done (see below). Step 3 Resize check: done. Step 4 Toolbar + info box: done.
- Step 5 Layout guard: done. Step 6 Art: done. Step 7 Balance: done. Step 8 grid.gd deleted.
- Step 9 Hand-test checklist + second-monitor review: below. Step 10 final run: see "Final test run".

### Windows export (issues 6, 7)
- `export_presets.cfg`: preset "Windows Desktop", x86_64, pck embedded in the exe, `include_filter="*.json"` (non-resource files, so `data/buildings.json` is packed), excludes `tests/ tools/ screenshots/ build/`. `application/modify_resources=false` so no rcedit tool is needed (the exe keeps Godot's default icon).
- Built with the **Mono 4.7.2 console editor** and its installed `4.7.2.stable.mono` templates. This works for a GDScript-only project: no .NET errors, and `project.godot` was not changed.
- Re-export command (PowerShell, one line):
  `& (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine.Mono_*\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe").FullName --headless --path "C:\Users\jamie\Documents\Corner Kingdoms" --export-release "Windows Desktop" build/CornerKingdoms.exe`
- Output: `build/CornerKingdoms.exe` (one ~110 MB file, runs on its own). Verified by starting it from another folder: its log (`%APPDATA%\Godot\app_userdata\Corner Kingdoms\logs\godot.log`) shows the `window:` line with the bottom-right position and `catalog: loaded 9 building types from res://data/buildings.json: ...`.

### Resize crispness (issue 8)
- New `tests/resize_check.gd` (needs a window): resizes the real window to 256/512/768 px, moves it to the top-left of the screen (away from the Windows watermark), checks that it stayed there (main.gd only moves the window once, in `_ready`), grabs the pixels from the screen and checks that every NxN block is one colour and matches the game's own 256x256 frame. Animations and the economy are frozen during the grab.
- Result: 12/12 passed, 0 blurred blocks and 0 differing blocks at 1x, 2x and 3x. Shots: `screenshots/resize_1x.png`, `resize_2x.png`, `resize_3x.png`.

### Toolbar + info box (issues 1, 11)
- `scripts/toolbar.gd` rewritten: status line + ONE row of 20x20 icon buttons (16x16 icons from `assets/sprites/icons/<id>.png`; a building without an icon gets a box in its data colour). 11 buttons fit; with more, `<` `>` arrows page through them (10 per page). Keys 1-9 still pick the first 9 (and flip to their page).
- Native tooltips are off. Hovering a button shows an info box just above the toolbar, clamped inside the window: `[1] House 2x2 / Cost / Makes / Must touch / Workers + food eaten / Houses N people / Storage / info / Remove: refund`.
- Tested with 3 temporary extra entries (12 types): test_scene 31/31 including paging, every button inside the window and below the grid, and the info box fully inside the window with no text cut off for every button. The temporary entries were then removed (data file restored from a backup).

### Layout guard (issue 17)
- `main.gd` `check_layout(view_h, grid_h, toolbar_h)`: if the strip below the grid is shorter than the toolbar needs, it prints a startup warning naming how many rows are covered and the largest grid.height that fits. `main.layout_problem` holds it; test_scene checks it is empty now and that a 16x16 grid is flagged.

### Art (issues 2, 3, 4)
All drawn by `tools/make_sprites.py` in the same 32-colour palette (palette check PASS):
- House roof: front (lower) slope is now red2 tiles with red1 lines and red3 edges (was red1/red0); far slope red3.
- `terrain/water_0.png`, `water_1.png` (2-frame ripple), `buildings/pond_<0-15>.png` (shore overlays that join neighbouring ponds), `buildings/road_<0-15>.png` (straight, corner, T, cross, end; auto-join), `buildings/manor.png`, `buildings/farm_1.png` (crop sway frame), `fx/smoke_0-3.png` (chimney smoke), `fx/villager_<0-2>_<0-1>.png` (3 colours x 2 walk frames), `icons/<id>.png` (toolbar icons, made from the building sprites).
- `scripts/grid_view.gd` reads optional data keys: `anim_fps` (Farm sways at 2 fps, only while working), `fx` (House smoke overlay), `autotile` (Road, Pond), `underlay` (water under the Pond). `animate = false` freezes everything for pixel tests.
- **Hand-edit protection:** `make_sprites.py` now never silently overwrites a sprite. It skips (and prints `SKIPPED (kept your version)`) any file listed in `tools/hand_edited.txt`, and any file that changed since the script last wrote it (fingerprints in `tools/sprite_hashes.json`, so a forgotten GIMP edit is also kept). `python tools/make_sprites.py --force` overwrites everything. Tested: a simulated GIMP edit was kept, a listed file was kept, `--force` restored it.
- To register a GIMP edit: open `tools\hand_edited.txt` in Notepad and add a line like `buildings/house.png`.
- After adding NEW png files, Godot must import them before the game can see them: open the project in the Godot editor once, or run `godot --headless --path . --import`.

### Villagers and roads (Jamie's road answer)
- `scripts/walkers.gd`: one villager per worker slot (max 16) walks House -> workplace -> House (3 s inside at work, 2 s at home). Path-finding with AStarGrid2D: buildings are solid, except ones with `walk_cost` (Road 0.3, so grass costs 3.3x a road tile and villagers take a road even when it is longer). Speed 12 px/s on grass, x `walk_speed` (Road 2.0) on roads. Visual only: walking does not change production.
- `tests/test_walkers.gd` (14 checks, headless): prefers a road that is 4 tiles longer, 2x faster on road, walks around ponds, one villager per worker, re-plans when buildings change.

### Balance applied (issues 12-16), all in `data/buildings.json`
| Change | Numbers | Code |
|---|---|---|
| Woodcutter slower / costlier | cost 10W + 5F (was 5+5), 0.3 W/s (was 0.5). Payback ~50 s | data only |
| Food upkeep | `economy.upkeep_per_worker.food = 0.05` per worker per second. At 0 Food every building that doesn't make Food pauses (gold dot, Food shows red), Farms keep going. Food never goes below 0 | economy.gd |
| Storage cap | `economy.base_storage = 100` for every resource; Storehouse `storage: 50` each. Gains stop at the cap (amount shows gold); stock above a lowered cap is kept | economy.gd, resource_manager.gd |
| Gold + Stone use | new Manor 2x2: 20W 20S 15G, +10 population | data + sprite |
| Refund | `economy.refund_fraction = 0.5`: removing gives back floor(cost x 0.5) | economy.gd |
All keys are optional: data without them behaves as before. New tests in test_economy (now 81 checks): storage cap, upkeep + hunger, refund, Manor.

### Second-monitor code review (issue 10)
`main.gd _place_window_in_corner()` uses `window_get_current_screen()` + `screen_get_usable_rect(screen)`. The usable rect is in desktop coordinates, so the maths (`usable.position + usable.size - win.size`) is right on any monitor, including one to the left of / above the main one (negative x/y) and with the taskbar on any side. Limits: the game always opens on the screen Godot starts it on (the main monitor), the borderless window can't be dragged to another monitor, and on a monitor with Windows scaling above 100% the 256 px window looks smaller. The log line now prints `screen=N of M` to help the hand test.

### Hand-test checklist for Jamie (issues 9, 10)
Run the game: double-click `build\CornerKingdoms.exe` (or press F5 in Godot).
Mouse:
1. Hover over grass: a light square follows the mouse, one tile at a time.
2. Click a toolbar icon: it gets a gold border and the status line shows its cost.
3. Hover each toolbar icon: an info box appears above the toolbar, fully readable, not cut off at the window edge (check the left-most and right-most icons).
4. Left click on free grass: the building appears and its cost leaves the top bar. Left-drag along a row: several are placed, never on top of each other.
5. Hold left click over the toolbar: nothing is placed under it.
6. Right click a building (also on its edge tiles): it disappears and half its cost comes back.
7. Pick Road and drag a line with a corner: the road joins up. Build a House, a Farm and a road between them: villagers walk on the road.
8. Press Tab (toolbar hides/shows), Esc (deselects, then opens the pause menu; see the pause-menu checklist below).
Second monitor (only if you have one):
9. Windows Settings > System > Display: click the second monitor, tick "Make this my main display". Start the game: it should sit in the bottom-right corner of that monitor, just above its taskbar.
10. Switch the main display back. If the second monitor is to the LEFT of the main one, start the game again and check it is still bottom-right of the main monitor.
11. If something is wrong, open `%APPDATA%\Godot\app_userdata\Corner Kingdoms\logs\godot.log` and send the `window:` line.

### Issue status (fix chat)
| # | Issue | Status |
|---|---|---|
| 1 | Toolbar full | Fixed: icon row + paging, tested with 12 types |
| 2 | Missing art | Fixed: water, pond, roads (16 joins), Manor, smoke, crop sway, villagers, icons |
| 3 | House front roof dark | Fixed: one step lighter |
| 4 | make_sprites wipes hand edits | Fixed: hand_edited.txt + fingerprints, --force to override |
| 5 | grid.gd unused | Fixed: deleted (Jamie said yes) |
| 6 | No .exe | Fixed: build/CornerKingdoms.exe (Mono templates) |
| 7 | *.json filter | Fixed: include_filter="*.json" |
| 8 | Resize check | Fixed: 1x/2x/3x pass (tests/resize_check.gd) |
| 9 | Mouse by hand | Left for Jamie: checklist above |
| 10 | Second monitor | Code reviewed; hand test left for Jamie |
| 11 | Tooltips cut off | Fixed: in-window info box, tested |
| 12 | Gold/Stone no use | Fixed: Manor |
| 13 | Food piles up | Fixed: upkeep 0.05/worker/s |
| 14 | Wood snowballs | Fixed: Woodcutter 10W+5F, 0.3/s |
| 15 | Storehouse only feeds 4 | Fixed: Storehouse also +50 storage cap |
| 16 | No cap / no refund | Fixed: cap 100 (+50/Storehouse), 50% refund |
| 17 | 16x16 under toolbar | Fixed: layout guard + test |

### Final test run (fix chat, 2026-11-29)
- test_grid_model 33/33, test_economy 81/81, test_scene 30/30 (31 with 12 types), test_live_production 14/14 (5 s run; the 60 s run also passed: Food +12.0, Wood +18.0, Stone +15.0, Gold +12.0 in 59.76 s), test_walkers 14/14, resize_check 12/12, art_shot ran, palette check PASS.
- Screenshots: `screenshots/final_1x.png`, `final_2x.png` (green highlight), `final_1x_invalid.png`, `final_2x_invalid.png` (red), `resize_1x/2x/3x.png`, `exe_running.png` (screen grab of the exported exe in the corner).
- New test commands: `godot --headless --path . -s res://tests/test_walkers.gd` and `godot --path . -s res://tests/resize_check.gd -- --out=C:/path/prefix` (needs a window).

### Next (ideas, not started)
- Jamie's hand tests (checklist above).
- An .ico for the exe needs rcedit (free) and `application/modify_resources=true`.

## Pause menu + settings chat (2026-11-29)
### Decisions
- Corner code moved to `scripts/window_sizer.gd` (`WindowSizer`): pure functions `corner_position`, `fits`, `fitting_scales`, `clamp_scale` (take the usable rect, so tests can fake any screen) + `apply(window, scale)` which resizes and re-places and prints the `window:` log line (now with `scale=Nx`).
- Pause = `get_tree().paused`; the menu runs with `PROCESS_MODE_ALWAYS`. Esc: main handles it while playing (deselect, else open menu); the menu handles it while open (Settings -> back to menu, menu -> close).
- Menu button: small "≡" icon at the right end of the top stock bar.
- Settings file: `user://settings.cfg` (ConfigFile/INI): `[audio] sfx, bgm` (0-100, slider step 5), `[display] scale` (1-4).
- 1024 on a 1080p screen: Jamie's usable area is 1920x1032, so 1024x1024 FITS (8 px spare). The too-small case is tested with fake screens.
### Progress
- Step 1 done: runtime resize + re-place proven on Jamie's screen (1x/2x/3x/4x/2x/1x): every position exact, e.g. `scale=4x size=(1024, 1024) pos=(896, 8)`, `scale=2x size=(512, 512) pos=(1408, 520)`.
- Step 2 done: `scripts/settings_store.gd` (`SettingsStore`) + `default_bus_layout.tres` (SFX, BGM -> Master). `tests/test_settings.gd` 19/19; two-process restart check (`--phase=write` then `--phase=read`) kept sfx=35 bgm=0 scale=3.
- Step 3 done: `scripts/pause_menu.gd`. The menu button first went in the top stock bar, but it covered grid tile (15,0) and test_scene's click there opened the menu, so it now sits at the right end of the toolbar status line (below the grid, never over a tile). If the toolbar is hidden with Tab, use Esc. test_scene 30/30 (info box checks included).
- Step 4 done: Settings page (SFX/BGM sliders, Size dropdown, Back). New art in `make_sprites.py` `make_ui()`: `ui/menu_icon*.png`, `knob*.png`, `slider_track.png`, `slider_fill.png`, `arrow_down.png`, `tick.png` (palette check PASS). Screenshots `screenshots/menu_game.png`, `menu_menu.png`, `menu_settings.png`, `menu_dropdown.png` (`tests/menu_shot.gd`, laptop screen faked so 768/1024 show "too big").
- Step 5 done: new `tests/test_menu.gd` (59 checks): Esc/button open-close, Esc on Settings goes back, pause stops economy + villagers + animations, clicks/drags/right-clicks on every tile around the panel do nothing, toolbar/1-9/Tab blocked while paused, panel fits + centred at 256x256 with no cut-off text, slider -> bus volumes (0 mutes, mouse drag too), saved at once, dropdown on 6 fake screens, disabled size can't be picked, Exit, next start loads saved values. `tests/resize_check.gd` now 1x-4x (36 checks): resize through `main.set_window_scale`, corner position, mouse events through `Input` land on the right tile up to each tile edge, crispness. All suites pass (see Final test run below).
- Step 6 done: `build/CornerKingdoms.exe` re-exported (Mono console editor, same command as above). Started from %TEMP% with a saved scale of 1, 2 and 4; its log printed:
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=2x size=(512, 512) pos=(1408, 520)`
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=4x size=(1024, 1024) pos=(896, 8)`
  Screen grabs: `screenshots/exe_1x.png`, `exe_2x.png`, `exe_4x.png`, `exe_2x_menu.png` (Esc sent to the exe opened the menu). The log is only written when the game closes normally; a force-killed game leaves an empty log.
- Note: `user://settings.cfg` was written once by a failing test_scene run during this chat. It was reset to the defaults (sfx 80, bgm 80, scale 1). All tests now use `user://test_settings.cfg`, never the real file.

### Controls (new)
- Esc: deselects the building if one is selected; otherwise opens the menu. With the menu open: Esc on Settings goes back to the menu page, Esc on the menu page closes it.
- The "≡" button at the right end of the toolbar status line opens the menu (hidden along with the toolbar when Tab hides it; Esc still works).
- Menu: Resume, Settings, Exit (Exit saves and quits; it's the only way to quit now).
- Settings: SFX and BGM sliders 0-100 % in steps of 5 (0 = muted), Size dropdown 256 x 256 / 512 x 512 / 768 x 768 / 1024 x 1024, Back. Every change is saved at once.
- While the menu is open the game is paused: no production, no food upkeep, villagers and animations stop, and clicks/keys never reach the grid or toolbar.

### Screen too small for a size
- On Jamie's 1080p screen the usable area is 1920x1032, so 1024x1024 fits (8 px spare) and is enabled: the window goes to (896, 8).
- On a smaller usable area (tested with fake screens: 1920x1000, 1080p at 125% = 1536x824, a 1366x728 laptop, 1280x480, 200x200) the sizes that don't fit are greyed out and labelled e.g. "1024 too big"; they can't be picked. 256 is always allowed.
- If the saved size doesn't fit at start-up (e.g. the game is moved to a laptop), it starts at the largest size that fits; the saved value is kept until you pick a new size.

### Final test run (pause menu chat, 2026-11-29)
| Suite | Result |
|---|---|
| test_grid_model | 33/33 |
| test_economy | 81/81 |
| test_scene | 30/30 |
| test_live_production (5 s) | 14/14 |
| test_walkers | 14/14 |
| test_settings (new) | 19/19, restart write+read 1/1 + 2/2 |
| test_menu (new) | 59/59 |
| resize_check (1x-4x, windowed) | 36/36 |
| palette check | PASS |
New commands (`godot` = the standard console exe):
- `godot --headless --path . -s res://tests/test_menu.gd`
- `godot --headless --path . -s res://tests/test_settings.gd` (restart: add `-- --phase=write`, then run again with `-- --phase=read`)
- `godot --path . -s res://tests/resize_check.gd -- --out=C:/path/prefix` (needs a window)
- `godot --path . -s res://tests/menu_shot.gd -- --out=C:/path/prefix` (menu screenshots)
Screenshots: `screenshots/menu_game.png`, `menu_menu.png`, `menu_settings.png`, `menu_dropdown.png`, `resize_1x.png` ... `resize_4x.png`, `exe_1x.png`, `exe_2x.png`, `exe_4x.png`, `exe_2x_menu.png`.

### Hand-test checklist: pause menu (Jamie)
Double-click `build\CornerKingdoms.exe`.
1. Press Esc: a "Paused" panel appears in the middle and the game goes darker. The numbers in the top bar stop changing.
2. Press Esc again: the menu closes and the numbers move again.
3. Click the "≡" icon at the right end of the toolbar's text line: the menu opens. Click Resume: it closes.
4. Press 1 (House is picked), then Esc: only the selection goes away, the menu does NOT open. Esc again: now it opens.
5. With the menu open, click on grass around the panel and right-click a building: nothing is built or removed.
6. Settings: drag the SFX slider to 0 % and BGM to 50 % (no sound in the game yet, so just check the numbers move). Click Back, then Settings again: the values are still there.
7. Size: pick 512 x 512. The window doubles and stays in the bottom-right corner above the taskbar. Hover over grass: the highlight sits exactly under the mouse. Try 768 and 1024 too (1024 nearly fills the screen height). The pixels should look sharp, never blurry.
8. Click Exit: the game closes. Start it again: it opens at the size you picked last, and Settings shows your slider values.
9. If something looks wrong, open `%APPDATA%\Godot\app_userdata\Corner Kingdoms\logs\godot.log` and send the `window:` line. To reset everything, delete `%APPDATA%\Godot\app_userdata\Corner Kingdoms\settings.cfg`.

### Next (ideas)
- Real sounds/music: put an AudioStreamPlayer on bus "SFX" or "BGM" and the sliders already control it.
- Keyboard navigation in the menu (arrow keys) is not done; mouse + Esc only.

## RTS expansion chat (2026-11-29)
Jamie approved combat against cave enemies only. Still no raids: enemies never leave their cave area and buildings never take damage.
Backup made mid-task (Jamie asked): `backups/CornerKingdoms_backup_2026-11-29_0714.zip` (39 MB: the old working exe + the half-changed source at that moment). `backups/` has a `.gdignore`, so Godot and the export ignore it.

### Decisions
- **Map** 48 x 40 tiles (768 x 640 px, about 3 x 3 screens). Lakes come from `data/map.json` (rectangles). Lakes and caves are "terrain" in `GridModel` (`set_terrain` / `terrain_at`): nothing can be built on them, nobody walks through them.
- **Camera** `scripts/camera_rig.gd` is a Camera2D (top-left anchor, no smoothing). Its position `cam` is always a whole-pixel Vector2i. Range: x 0-512, y 0-432 (the map's bottom row stops just above the 48 px toolbar strip). Speed 160 px/s for keys and edge. Edge zone 4 game px; the mouse must rest there 0.2 s first (so crossing the edge on the way into the window doesn't scroll). Middle-drag moves 1:1. Frozen while paused; it still tracks key releases during the pause, so no key gets stuck.
- **UI stays fixed**: stock bar, toolbar, minimap, army buttons and menu are on CanvasLayers. The map is drawn in world pixels; `make_input_local()` turns window pixels into world pixels, so clicks land right at any camera position and window size.
- **Minimap** (`scripts/minimap.gd` inside `scripts/hud.gd`): top-right under the stock bar, 52 x 44 px (1 px per tile + 2 px frame). Under it are the two army buttons (sword / bow + how many are alive). **M** hides/shows both. The map's top-right corner tiles sit under them; M frees those tiles. Q/E still work while hidden.
- **Keep + influence** (`scripts/territory.gd`, checked by `Economy.check_place` before costs): a new game starts with the Keep tool selected and only the Keep (and Demolish) button showing. The Keep is free, unique and `"removable": false`. It can't go within (keep radius 8 + leash 7 + clearance 2) = 17 tiles of a cave centre, so every cave starts outside the first ring. Influence is a union of discs: a tile is inside when its centre is within the building's `influence` radius of the building's centre. Every footprint tile must be inside. The ring is a 1 px line along the edge of the inside tiles (light when a building tool is picked, gold otherwise), with a 1 px dark line just outside it.
- **Demolish** is a tool now (toolbar hammer button at the left end, or **X**): left click/drag removes with a 50% refund. Right click drops whatever tool is selected; with no tool, right click gives orders.
- **Toolbar**: Demolish + one button per visible building. The Keep button hides once the Keep exists, leaving 10 buildings, which fit one row (no paging). Clicking a Barracks (no tool) swaps the row for its train buttons + queue text.
- **Soldiers and population**: queuing a party pays its cost at once and holds 3 population (`economy.reserved`). When it is trained they become `economy.soldiers`. Pop on the stock bar = workers + soldiers + held. Soldiers eat Food like workers (0.05/s each). Training pauses at 0 Food, like other non-food buildings. A dead soldier frees his place. Demolishing a Barracks refunds everything still queued. Reason for holding pop at queue time: you can't queue more soldiers than you can house.
- **Units** (`scripts/army.gd`): 8-direction A* (AStarGrid2D, no corner cutting). Buildings/lakes/caves are solid, Roads are walkable. No stacking: every unit claims one tile. Group moves give each unit its own tile (breadth-first from the clicked tile, checkerboard first so the group stands loosely and HP labels don't overlap). Melee takes free tiles next to the target; archers take the nearest free tile in range. Idle soldiers attack enemies within their aggro range; ones that auto-chase give up 3 tiles past it and go back.
- **Enemies** use a per-cave A* grid where every tile beyond the leash radius is solid, and their position is also clamped to the leash circle. They attack soldiers inside the leash within 4 tiles. If the target leaves the area they walk home; at home they heal.
- **Caves** (`scripts/caves.gd`): first wave at the start. Each wave goes on free tiles within spawn_radius, no two touching (8-way). The layout comes from a generator seeded with cave id + wave number, so every run is the same. The next wave comes `wave_delay` s after the last enemy dies. Cleared: sprite with gold flag + rubble, reward added once (each resource stops at the cap), status line e.g. `Mossy Hollow cleared! +30S 20G` (`(store full)` if the cap cut it).
- **HP text** uses a new 3x5 pixel digit font (`ui/digits.png`) on a dark backing, so "12/12" is 19 px wide and sharp at 1x. The HP bar is 10 x 2 px and shows on every unit. **Jamie's choice (after seeing the 1x screenshots): the "cur/max" text shows only on selected units, the unit under the mouse, and hurt units** (`army.shows_hp_text`).
- **Data layout**: `data/units.json` (units, parties, queue, regen), `data/caves.json` (caves, waves, rewards, delay, keep clearance), `data/map.json` (lakes, start camera). `data/buildings.json` only got new optional keys (`influence`, `keep`, `removable`, `trains`), two new entries (Keep, Barracks) and the bigger `grid`.

### Controls (new)
| Key / mouse | Does |
|---|---|
| Arrow keys / W A S D | scroll the camera |
| Mouse resting on the window edge | scroll (after 0.2 s) |
| Middle mouse drag | pan |
| Click / drag on the minimap | jump the camera there |
| M | hide/show minimap + army buttons |
| X or hammer button | Demolish tool |
| Left click soldier | select his party |
| Left drag on ground | selection box |
| Right click ground / enemy | move / attack (selected soldiers) |
| Right click with a tool | drop the tool |
| Q or sword button | select every Melee soldier |
| E or bow button | select every Ranged soldier |
| Left click a Barracks (no tool) | show its train buttons |
| Esc | drop tool, then close Barracks buttons, then clear soldier selection, then open the menu |
Unchanged: 1-9 pick buildings (only after the Keep exists), Tab hides/shows the toolbar.

### Numbers
Influence (`influence` in buildings.json): Keep 8 tiles, House 4, Manor 6. Keep: free, 3x3, +2 population. Barracks: 2x2, 30 Wood + 10 Stone.

| Unit (`data/units.json`) | HP | Damage | Range (tiles) | Cooldown | Speed | Aggro |
|---|---|---|---|---|---|---|
| Shieldman (melee) | 12 | 3 | 1.5 (next tile) | 1.0 s | 24 px/s | 4 |
| Archer (ranged, arrow 110 px/s) | 8 | 2 | 4.5 | 1.4 s | 24 px/s | 5.5 |
| Burrowling (cave enemy) | 10 | 2 | 1.5 | 1.2 s | 20 px/s | 4 |

| Party | Soldiers | Cost | Training |
|---|---|---|---|
| Melee party | 3 Shieldmen | 20 Food 15 Wood | 10 s |
| Ranged party | 3 Archers | 20 Food 25 Wood | 12 s |
Queue: 3 parties per Barracks. Healing: 1 HP every 2 s after 4 s out of combat.

| Cave (`data/caves.json`) | Tile | Waves | Reward |
|---|---|---|---|
| Mossy Hollow (top-right) | 40, 3 | 3, 4 | 30 Stone 20 Gold |
| Rootdeep Den (bottom-left) | 3, 34 | 3, 4, 5 | 40 Stone 30 Gold 20 Food |
| Ember Pit (bottom-right) | 42, 34 | 4, 5, 5 | 50 Gold 50 Stone |
Spawn radius 3, leash radius 7, wave delay 3 s.

### Balance pass (`tests/balance_sim.gd`, simulated time, real rules)
A fresh game with a simple build order (Keep in the middle, then House, Storehouse, Woodcutter, Farm, Woodcutter, Quarry, House, Barracks, House, one Melee + one Ranged party), marching to the nearest cave:
| Time | Event | Stock after |
|---|---|---|
| 0:00 | Keep, House, Storehouse, Woodcutter, Farm | F15 W5 Pop 2/6 |
| 0:16 | 2nd Woodcutter | |
| 0:58 | Quarry | Pop 5/6 |
| 1:23 | 2nd House | Pop 5/10 |
| 2:13 | **Barracks** | |
| 2:38 | 3rd House | Pop 5/14 |
| 3:03 / 3:45 | Melee party / Ranged party queued | Pop 11/14 |
| 3:57 | army of 6 ready | |
| 4:13 | arrived at Mossy Hollow (23 tiles from the Keep) | |
| **4:26** | **Mossy Hollow cleared**, +30 Stone 20 Gold, 0 soldiers lost | S71 G20 |
Survivors' HP: 6/12, 4/12, 12/12, 8/8, 2/8, 8/8. So the first cave is winnable in about 4.5 minutes, but two soldiers came close to dying. The bigger caves (4-5-5 for Ember Pit) need a second army or healing between waves. No numbers were changed after this run.

### Tests (final run, Godot 4.7.2)
| Suite | Result |
|---|---|
| test_grid_model | 33/33 |
| test_economy | 81/81 (unchanged; Economy without a Territory still works as before) |
| test_walkers | 14/14 |
| test_settings | 19/19 |
| test_scene | 37/37 (was 30: Keep first + whole-map influence like its 99999 resources; hover checked on all 1920 tiles by moving the camera screen by screen; right-click removal became Demolish-tool checks; new: right click drops the tool, removes nothing) |
| test_menu | 60/60 (Keep placed first; clicks through the menu on every on-screen tile) |
| test_live_production (5 s) | 15/15 |
| resize_check (windowed, 1x-4x) | 44/44, including clicks at camera (0,0) and (37,53) at each size and the crispness grab at the offset camera. A later re-run failed the 4x hover check only, because Jamie's real mouse cursor was resting where the 4x window opens (Windows sends its own mouse events); the test now prints that cause. Clicks still landed right at 4x in that run. |
| **test_camera (new)** | 44/44: 48x40, pan limits, whole pixels after odd frame times / edge / drag, all 8 keys, edge delay + 4 edges + mouse-exit, middle drag, hover at 4 offsets, Keep placed by click at an offset, UI fixed, minimap colours / view rectangle / click + drag jump / M, pause |
| **test_influence (new)** | 48/48: Keep first, free, one only, can't be removed (economy + Demolish), exact disc maths, edge, House grows ring, red highlight + "Outside influence", Demolish refund, right click no longer removes, villagers + production still work, Keep vs caves for every allowed spot |
| **test_army (new)** | 65/65 (after the HP-text change): train by clicking (cost, pop held, 10 s, party of 3 on 3 tiles), soldiers eat Food, "Need a House", death frees pop, army-button counts, queue max 3, only first trains, hunger pauses, Barracks demolish refund, click/box select, Q/E/buttons, paths avoid buildings + water, no stacking + loose spacing, melee kills, archer fires a visible arrow from 4 tiles and it hits on arrival, HP text, healing, pause freezes combat/training/waves |
| **test_caves (new)** | 29/29: 2-3 caves, 2-3 waves of 3-5, first wave near each cave, spread out, next wave after the delay with the right size, reward once + storage cap + status text, cleared sprite + minimap, kiting for 4 rounds never pulls an enemy past its leash, they go home, same layout every run |
| balance_sim | PASS (table above) |
| palette check | PASS |
New commands (`godot` = the standard console exe):
- `godot --headless --path . -s res://tests/test_camera.gd` (also test_influence, test_army, test_caves, balance_sim)
- `godot --path . -s res://tests/rts_shot.gd -- --out=C:/path/prefix` (RTS screenshots, needs a window)

### Screenshots
`screenshots/rts_start.png` (camera + minimap, Keep tool), `rts_ring.png` (ring + green highlight), `rts_ring_red.png` (red + "Outside influence"), `rts_party.png` (selected party), `rts_combat.png` (fight with HP bars), `rts_cleared.png` (cleared cave + reward message), `exe_rts.png` (exported exe), `resize_1x.png`-`resize_4x.png`, `art_1x.png`, `menu_*.png`.

### Exe
Re-exported with the same Mono console command (2026-11-29 08:48, after the HP-text change). Started from `%TEMP%\ck_exe_test` with `--quit-after 600`; exit code 0; its log:
- `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`
- `catalog: loaded 11 building types from res://data/buildings.json: house, farm, storehouse, woodcutter, quarry, market, manor, road, pond, keep, barracks`
Screen grab `screenshots/exe_rts.png`: Keep tool, minimap and army buttons in the corner.

### Not verified
- Real hand play with a mouse (all input in tests is simulated).
- HP text clutter: with text on every unit, labels overlapped in fights at 1x. Jamie chose "selected/hurt only": now text shows on selected, hovered and hurt units; bars on all. New shots `rts_party.png` (selected party with text, others bars only) and `rts_combat.png` (only the hurt soldier shows "8/12").
- Agentern drafted: data/units.json + data/caves.json (kept as given), the four test scaffolds (helpers kept, checks written by Claude), the arrow sprites (kept), this hand-test checklist (corrected). Its other small-sprite draft was cut off, so those were drawn by Claude.

### Hand-test checklist: RTS (Jamie)
Double-click `build\CornerKingdoms.exe`.
**Start and Keep**
1. The status line says "Place your Keep (free). Arrows/WASD scroll." The toolbar shows only the hammer (Demolish) and the Keep.
2. Move the mouse over the map: a 3x3 highlight follows it. Green = allowed. Scroll to a corner (arrow keys) near a dark rock cave: the highlight turns red and the status says "Too close to a cave".
3. Left click on green ground: the Keep appears, the status says "Keep built! Build inside the ring.", the Keep button goes and the other 10 buildings appear. A thin gold line now circles the Keep.
**Camera and minimap**
4. Arrow keys and W A S D scroll; the map stops at its edges.
5. Rest the mouse on the window's right edge (push it against the screen edge): after a moment the map scrolls right. Try the left, top and bottom edges.
6. Hold the middle mouse button (wheel click) and drag: the map follows the mouse.
7. Top-right minimap: blue lakes, dark grey caves, your town, white rectangle = what you see. Click anywhere on it: the view jumps there. Drag on it: the view follows.
8. Press M: the minimap and the two small buttons under it hide. M again: they come back.
**Building and influence**
9. Press 1 (House). Inside the ring the highlight is green (the ring turns light while a building is picked). Move outside: red, and the status says "Outside influence". A click outside builds nothing.
10. Build a House right at the ring's edge: the ring grows out around it.
**Demolish**
11. Press X (or click the hammer): the status says "Demolish: click buildings (half refund)". Click a House: it disappears and 7 Wood comes back.
12. Click the Keep with Demolish: it stays, and the status says "Can't demolish the Keep".
13. Right click anywhere: the Demolish tool drops. Right click a building with no tool: nothing is removed.
**Barracks and soldiers**
14. Build a Quarry, wait for 10 Stone, then build a Barracks (last button, 30 Wood 10 Stone) inside the ring.
15. With no tool picked (Esc), left click the Barracks: the toolbar shows two soldier buttons and "Queue empty". Hover each: cost, time, HP.
16. Click the left button (Melee party): 20 Food 15 Wood leave the top bar and Pop goes up by 3. The queue text counts down from 10 s; then 3 soldiers appear below the Barracks, a little apart.
17. Queue 3 parties fast: the 4th click says "Queue full (3/3)". With Pop full it says "Need a House".
18. Esc closes the soldier buttons.
**Orders and fighting**
19. Click a soldier: his whole party gets gold rings under their feet. Click empty grass: the rings go.
20. Drag a box over soldiers on empty grass: a white box shows; everyone inside gets selected.
21. Press Q: all melee soldiers selected; E: all archers. The sword/bow buttons under the minimap do the same and show how many are alive.
22. Right click grass behind a building or lake: the selected soldiers walk around it and stop on separate tiles.
23. Every soldier and enemy shows a small HP bar. The "12/12" text appears only above selected soldiers, the unit under your mouse, and anyone hurt. Hover a healthy archer: its text appears; move away: it goes.
**Caves**
24. Scroll to the top-right cave (Mossy Hollow): 3 purple Burrowlings stand around it, spread out.
25. Select your soldiers and right click a Burrowling: a red ring marks it; melee soldiers walk up next to it, archers stop at a distance and shoot arrows. Hit units lose HP; at 0 they vanish.
26. Kill a wave: about 3 s later the next one appears. Lead one soldier away from the cave: the Burrowlings chase only a short way, then walk back. They never come to town and never hurt buildings.
27. After the last wave: the cave gets a gold flag and rubble, and the status line says "Mossy Hollow cleared! +30S 20G". Those resources are in the top bar (up to the storage cap).
**Pause**
28. During a fight press Esc until the menu opens (Esc first drops a tool, then closes the Barracks buttons, then clears the selection): the fight, the training countdown and the waves all stop, and the map doesn't scroll at the edge. Esc again resumes.
If something looks wrong, send the `window:` line from `%APPDATA%\Godot\app_userdata\Corner Kingdoms\logs\godot.log` and a screenshot.

### Next (ideas)
- Sounds for hits/arrows (the SFX bus is ready).
- An attack-move order, and soldiers healing faster near the Keep.

## GitHub push chat (2026-11-29)
Goal: fresh exe, zipped, and the whole source + zip pushed to `main` of the private repo `Kazuta4545/CornerKingdoms`.

### Decisions
- The raw exe (104.6 MB) is over GitHub's 100 MB limit, so it is ignored; `build/CornerKingdoms_win64.zip` (exe at the zip root + `PLAY.txt`) is committed instead. No LFS, no Release.
- `.gitignore` drops `.godot/`, `backups/`, `.codemap/`, `New folder/`, `build/*.exe`, Godot export credentials / mono folders, Python cache, OS junk, and Jamie's notes `CHAT_PROMPTS.md` + `HANDOVER_*.md` (Jamie chose: keep them local). `*.import` files and `screenshots/` are kept.
- `.gitattributes`: `* text=auto eol=lf` (Godot's default) so Git for Windows keeps LF endings instead of switching files to CRLF.
- History: local repo made with `git init -b main`, then `git reset origin/main` + `git checkout -- LICENSE README.md`, so the new commit sits on top of the remote's "Initial commit" (`f44672f`). Normal push, no force.

### Done
1. Remote check: PRIVATE, default branch `main`, holds only LICENSE + README.md (1 commit). No local README/LICENSE, so no clash. Only file over 50 MB (outside .godot/backups): `build/CornerKingdoms.exe`.
2. Tests (Godot 4.7.2 standard console exe): test_grid_model 33/33, test_economy 81/81, test_walkers 14/14, test_settings 19/19, test_scene 37/37, test_menu 60/60, test_camera 44/44, test_influence 48/48, test_army 65/65, test_caves 29/29, balance_sim PASS (Mossy Hollow cleared at 4:26, 0 lost), test_live_production (5 s) 15/15, palette check PASS. resize_check skipped (needs a window).
3. Exe re-exported 2026-11-29 09:06 (Mono console command, exit 0). Smoke test from `%TEMP%\ck_exe_test` with `--quit-after 600`: exit code 0, log has `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)` and `catalog: loaded 11 building types ...`. Exe SHA-256 `DD9D9C779EA87A6667D92D5520AF34055D3EC16E8FF55651303FC511FC2220D5`.
   Zip `build/CornerKingdoms_win64.zip`: 36.5 MB (38,316,635 bytes), SHA-256 `DEA655BF475EFF6610501BD5560DD01E601F64402A98951AF96C55C171D29EF9`.
4. Git: 383 files staged (assets 235, screenshots 58, scripts 40, tests 35, tools 3, data 4, scenes 1, build zip 1, root files). Nothing from the ignored folders; only staged file over 1 MB is the zip. Secret scan (gho_/ghp_/github_pat_/api key/password/secret/token/private key/AWS/Slack/Google key patterns, own email) found nothing.

5. Commit `0a1c183` "Add Corner Kingdoms source and Windows build zip", pushed with `git push -u origin main` (normal fast-forward `f44672f..0a1c183`, no force). `main` tracks `origin/main`.
6. Checked on GitHub: `gh api .../contents/build` lists `CornerKingdoms_win64.zip  38316635`. Cloned into `%TEMP%\ck_github_check`: README.md, LICENSE, .gitignore present; zip SHA-256 identical to the local one (`DEA655BF...29EF9`). Unzipped exe (SHA-256 `DD9D9C77...20D5`, same as the export) smoke-tested from `%TEMP%\ck_github_check\run`: exit 0, both log lines present. `gh repo view --json visibility` = PRIVATE.
7. This PROGRESS update committed and pushed as a second commit.

### Not verified
- Download through the browser (only `gh` clone was tested; same file).
- Real hand play of the exe (smoke test only starts it and quits after 600 frames).

### How to update GitHub later
After changing the game: re-export, re-zip (exe + PLAY.txt into `build/CornerKingdoms_win64.zip`), then `git add -A`, `git commit -m "..."`, `git push`. Each new zip adds ~37 MB to the repo history; GitHub warns above 1 GB per repo.

## SFX + impact chat (2026-11-29)
Goal: soft synthesised sound effects (combat, caves, town, UI) from a Python generator, plus impact animations that start on the same frame as their sound. Worked in the git worktree branch `claude/corner-kingdoms-sfx-impacts-9fb497`, merged into local `main` at the end.

### Decisions
- **Generator** `tools/make_sfx.py`: standard library only (`math`, `random`, `struct`, `wave`, `zlib`). 44100 Hz, 16-bit mono. Each sound has its own seed (`zlib.crc32(name)`), so re-runs write byte-identical files. Every sound: raised-cosine fade in/out, 25 Hz DC-block, scaled to its own peak. Also writes `build/sfx_preview.wav` (all sounds, 0.5 s gaps; `build/.gdignore` stops Godot importing it, `.gitignore` drops it).
- **Recipes** (one line each):
  - melee_hit 0.30 s, -3 dBFS: falling sine 115->55 Hz thud + low-passed noise + wooden modal knock (380 Hz) + faint metal tick (1850 Hz).
  - arrow_fire 0.40 s, -3: Karplus-Strong bow string (165 Hz) + band-pass noise swish gliding 1.1->3.3 kHz.
  - arrow_hit 0.20 s, -3: falling sine 230->120 Hz + small wood knock (700 Hz) + tiny noise burst.
  - soldier_death 0.60 s, -3: two body thumps (fall + settle) + four quiet armour clinks.
  - enemy_death 0.55 s, -3: squashy "whoomp" 185->55 Hz + muffled noise + dirt trickle grains.
  - wave_start 1.30 s, -3: low rumble (noise LP 120 Hz) + 48 Hz sub + wobbling stony scrape (BP 620 Hz) + pebbles.
  - cave_cleared 1.70 s, -3: warm rolled C-E-G chord then high C, soft additive tones with chorus + vibrato, LP 3.5 kHz.
  - coins 0.60 s, -6: four soft inharmonic metal clinks (2.3-3 kHz).
  - build 0.50 s, -4: wood knock + smaller settling knock + breath of dust.
  - demolish 0.75 s, -4: low thud + 40 crumbling noise grains that thin out.
  - trained 0.95 s, -7: short horn call G3 -> C4 (additive brass-like, vibrato, LP).
  - blocked 0.22 s, -9: soft low "thup" (145->95 Hz).
  - click 0.07 s, -12 / hover 0.05 s, -24 / slider_tick 0.04 s, -14: small wooden ticks.
  - menu_open / menu_close 0.26 s, -10: two ticks up (down) + a little page swish.
- **Player** `scripts/sfx.gd` (`Sfx`, created by `main.gd`, referenced by `preload` so a stale class cache never breaks `-s` runs): 16 AudioStreamPlayers on bus `SFX` (12 world + 4 kept for UI). Voice limits per key (melee_hit 4, arrow_fire 3, arrow_hit 3, deaths 2 each, build 3, demolish 2, click 2, slider 2, everything else 1), at most 2 starts of one key per frame, min gaps for blocked 150 ms / hover 40 ms / slider 30 ms. Full pool or limit = the new sound is skipped (nothing cut off). Pitch +/-2-7 %, volume +/-1 dB from its own RNG (game randomness untouched).
- **Pause**: world sounds are refused while paused; UI sounds (menu open/close, button clicks, slider ticks) still play because the menu only exists while paused. Sounds already playing finish.
- **Off screen**: on screen = full volume; up to 160 px beyond the view edge = 6-14 dB quieter; further = skipped. Cave cleared and coins always play (news). Shake only for on-screen deaths; always for cave clears.
- **Glue** `scripts/impacts.gd` (Node2D above the army): one handler per event plays the sound and starts the effect in the same call. Army got two signals: `shot(unit, target)` and `struck(target, src, ranged, dir)` (emitted just before the damage).
- **Effects**: hit flash = unit drawn with its white silhouette `units/<kind>_<f>_w.png` for 2 frames; 1 px knockback away from the attacker for 0.1 s (`kick`/`kick_t` draw offset, `u.pos` never changes); spark (melee) / hit dust (arrow) 7x7; death puff 11x11; build dust 9x6 (2-3 puffs along the base, more on demolish); 1 px screen shake via `Camera2D.offset` (0.1 s deaths, 0.3 s cave clear), never `cam`/position, so the CanvasLayer UI never moves. Effects freeze while paused and while `view.animate` or `army.animate` is false; a frozen game never starts a shake.
- **Sprites** (all from `make_sprites.py` `make_impacts()` + `make_unit_flash()`, palette only): `fx/spark_0..2`, `fx/hitdust_0..2`, `fx/puff_0..3`, `fx/builddust_0..3`, `units/{melee,archer,enemy}_{0,1,2}_w.png` (made from the unit PNGs on disk, so a hand-painted unit gets a matching flash).
- **Setting**: `[display] shake = true` in settings.cfg (`SettingsStore.screen_shake`, default on). Settings page row "Screen shake  [On]" between BGM and Size.

### Progress
- Step 1 done: one-sound spike. WAV imports as `AudioStreamWAV` (0.28 s, Godot default QOA compression), plays on bus `SFX` (index 1) from a throwaway headless script, exit 0. Note: `play()` errors if the player isn't in the tree yet.
- Step 2 done: Sfx + every event wired. First run failed: a new `class_name` isn't in Godot's class cache until an editor scan, so main.gd now uses `preload`. After the fix all suites passed with the old counts.
- Step 3 done: all 17 sounds + preview (17.3 s). Re-run gives byte-identical files (compared).
- Step 4 done: impact sprites (palette check PASS), flash/knockback/spark/puff/dust/shake, Screen shake setting. All 12 suites pass with the old counts, balance_sim unchanged (Mossy Hollow 4:26, 0 lost). Sounds still playing when a test quits left "resources still in use" warnings; `Sfx` now stops every voice when it leaves the tree.
- Step 5 done: `tests/test_sfx.gd` 158/158. It checks: all 17 WAVs load (AudioStreamWAV, mono 44100 Hz, short), 16 voices all on `SFX`, the SFX slider mutes / sets -6 dB on that bus; each event asks for its key exactly once (build, demolish, blocked click, trained, train refused, arrow fire, arrow hit, melee hit, killing hit = hit + death, enemy/soldier death, each wave, cave cleared = fanfare + coins once, toolbar click + hover, menu open, Settings click, slider tick, Resume = menu_close with no extra click); flash 2 frames, knockback back to 0 within 0.1 s, spark/puff play out; shake starts at once, 1 px whole pixels, `cam`/position unchanged, toolbar + HUD fixed; `view.animate = false` freezes effects and never shakes; a 32-unit fight keeps every voice limit, the 12+4 pool and 2 starts/key/frame; pause refuses world sounds, keeps UI sounds, starts no shake, freezes effects/flash/knockback, resumes after; Screen shake default on, saved, the Settings button toggles it, off = no shake, off mid-shake stops it.
  - Found while writing it: with every voice busy a UI click was lost, so a UI sound now replaces the oldest UI voice (world sounds are still just skipped). Also the menu's Exit now stops all sounds and waits 0.15 s before quitting so the log stays clean.
- Step 6 done: `tests/sfx_shot.gd` (windowed). `screenshots/sfx_hit.png` (Burrowling in white flash + gold spark on the attacker's side, mid-fight at Mossy Hollow), `screenshots/sfx_puff.png` (death puff, frame 1), bonus `screenshots/sfx_build.png` (dust at a new House's corners). All crisp at 1x.
- Step 7 done: exe re-exported (Mono console command, exit 0, 109,913,744 bytes, SHA-256 `ECE7055A...6C83EFB`). Smoke test from `%TEMP%\ck_exe_test_sfx` with `--quit-after 600`: exit 0, log has `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)` and `catalog: loaded 11 building types ...`, no errors. Zip `build/CornerKingdoms_win64.zip` rebuilt (exe + PLAY.txt, which got one line about Esc > Settings for SFX volume and Screen shake): 38,472,442 bytes (36.7 MB), SHA-256 `D98F7A82...FF7B4A1D`; the exe inside matches the export.
- Step 8: committed locally (no push; Jamie decides).

### Tests (final run, Godot 4.7.2)
| Suite | Result |
|---|---|
| **test_sfx (new)** | 158/158 |
| test_grid_model | 33/33 |
| test_economy | 81/81 |
| test_walkers | 14/14 |
| test_settings | 19/19 |
| test_scene | 37/37 |
| test_menu | 60/60 (Settings panel with the new row still fits) |
| test_camera | 44/44 |
| test_influence | 48/48 |
| test_army | 65/65 |
| test_caves | 29/29 |
| balance_sim | PASS, Mossy Hollow cleared at 4:26 (266 s), 0 of 6 lost |
| test_live_production (5 s) | 15/15 |
| palette check | PASS |
| make_sfx re-run | 18 files byte-identical |
resize_check skipped (needs Jamie's mouse out of the way). Note: test_army, test_camera, test_menu and balance_sim now print an exit-time "ObjectDB instances leaked / resources still in use" warning, because they quit while a sound is still mid-play (Godot's audio thread hasn't let go yet). The counts are unaffected; test_sfx and the game's Exit wait for the audio thread, so they're clean.

### Not verified
- **How anything sounds.** Headless tests can't hear; they only prove the right sound is asked for, starts on the SFX bus and respects the limits. Checked by numbers only: every file starts and ends at 0 (no clicks), no DC offset, peaks as planned, Windows reads the preview as 17 s. Jamie needs to listen (`build\sfx_preview.wav`, then the game).
- Real hand play with a mouse (input in tests is simulated). The flash is only 1-2 frames, so it's subtle on purpose.

### How to tweak a sound
1. Edit its function in `tools/make_sfx.py` (e.g. `def coins():` - times in seconds, pitches in Hz, the last number on the `return` line is its loudness in dBFS).
2. `python tools/make_sfx.py` (rewrites every WAV + `build\sfx_preview.wav`).
3. `godot --headless --path . --import` (or just open the project in Godot) so Godot picks up the new file.
4. Listen to `build\sfx_preview.wav`; play the game. Run `tests/test_sfx.gd` to be sure nothing broke.

### Hand-test checklist: sounds + impacts (Jamie)
See the final report of this chat (same list).

## Web build + Vercel chat (2026-11-29)
Goal: play the game in any browser (computer, phone, tablet) from Jamie's Vercel site.

### Decisions (Jamie's answers)
- Downloaded the official `Godot_v4.7.2-stable_export_templates.tpz` (1222 MB, SHA-512 matched Godot's `SHA512-SUMS.txt`). Only `web_*.zip` + `version.txt` were installed into `%APPDATA%\Godot\export_templates\4.7.2.stable\` (about 90 MB); the big download was deleted. The Mono templates (Windows exe) are untouched.
- The game lives on the existing site: `https://corner-kingdoms-site.vercel.app/play` (a redirect to `/game/index.html`; the files sit in the site repo's `public/game/`). Home page got "Play in your browser" buttons and up-to-date feature text + screenshot.
- Touch controls added (Jamie chose yes).

### Changes in this repo
- `export_presets.cfg`: new preset "Web": single-threaded (`variant/thread_support=false`, so no COOP/COEP headers are needed on Vercel), output `build/web/index.html`, canvas resize policy adaptive, dark page background. `build/web/` is git-ignored here (it is committed in the site repo).
- `scripts/window_sizer.gd`: in a browser it doesn't touch the window (prints `window: web build, the browser sets the size`). Stretch mode stays viewport + integer, so the browser shows the biggest whole multiple of 256 that fits, with dark bars (desktop 1024x768 browser = 3x; phone 375 px wide at 2x pixel density = 2x).
- `scripts/pause_menu.gd`: Exit and Size are hidden in a browser.
- `scripts/touch_input.gd` (new): Godot already turns the first finger into the left mouse button (`input_devices/pointing/emulate_mouse_from_touch=true`, now explicit in project.godot), so tap = click and one-finger drag = selection box / drag-build. Added: long press 0.5 s with the finger still (6 px slop) = right click (move/attack with soldiers selected, or drop the tool), ignored on the toolbar/minimap/buttons; two-finger drag pans the camera (whole pixels; cancels what the first finger started).
- `scripts/camera_rig.gd`: no edge scrolling while a finger is down; lifting the last finger counts as the mouse leaving the window.
- `scripts/grid_view.gd`: `secondary_click(screen)` shared by right click and long press.
- `scripts/main.gd`: creates the touch node; on touch screens the status line shows touch hints ("Tap: build  Hold: order  2 fingers: scroll", "Place your Keep (free). 2 fingers scroll.").

### Tests
- New `tests/test_touch.gd` 16/16 (real ScreenTouch/ScreenDrag events through Input): tap places the Keep, lifting at the edge doesn't edge-scroll, two-finger pan moves exactly (whole pixels) and builds nothing, pan ends on lift, long press drops the tool and picks nothing on release, long press on a toolbar button is not a right click, long press orders the selection to the pressed spot and keeps it selected, a moving finger draws a box instead, no panning while paused.
- All other suites still pass: grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, live_production 15, balance_sim PASS, palette PASS.
- Browser check (in-app browser, local server): the web build loads with no errors (console shows Godot 4.7.2, WebGL 2, single-threaded, the `window: web build` line and the catalog line); desktop size draws at exactly 3x; phone size (375x812, touch emulated) draws at 2x and shows the touch hints; a tap placed the Keep and the ring + toolbar appeared.

### How to update the web version later
1. Export: `godot --headless --path . --export-release "Web" build/web/index.html` (standard console exe, not Mono).
2. Copy everything from `build\web\` into `C:\Users\jamie\Documents\corner-kingdoms-site\public\game\` (replace the old files).
3. In the site folder: `git add -A`, `git commit -m "chore: update web build"`, `git push`. Vercel redeploys in a minute or two.

### Not verified
- Real phones/tablets and real two-finger gestures (the in-app browser can only emulate one-finger taps; two-finger pan and long press are covered by test_touch with real touch events).
- Safari on iPhone/iPad (WebGL 2 is needed; recent iOS has it).
- Sound in browsers starts only after the first tap/click (browser rule).

## Cave dungeons chat (2026-11-29)
Goal: cleared caves become entrances to a dark, torch-lit dungeon (one per cave, about 24x20 tiles) with skeletons, skeleton mages, a breakable door and a big skeleton boss. Repeatable, harder and better paid each level. Worked in the worktree branch `claude/dungeon-crawling-system-b86781`. Local only: nothing pushed or deployed.

### Decisions (made before building)
- **Worlds**: each cave gets its own dungeon world (`scripts/dungeon.gd`), made the first time soldiers go in: its own `GridModel` (24x20), its own `army.gd` instance (path-finding, combat, HP bars all reused), a view (`scripts/dungeon_view.gd`: floor, walls, stair, torches, blood, door + mouse input), a light layer (`scripts/dungeon_light.gd` + `assets/shaders/dungeon_light.gdshader`) and an overlay (torch flames, HP bars of lit units, cleave warning). All worlds sit at the same world origin; only the one being viewed is visible and gets input, but every world keeps running (town economy, training, cave AI, dungeon fights). Pause stops all of them (they are normal pausable nodes under Main). `scripts/dungeons.gd` manages entering, leaving, runs and view switching.
- **Unit ids**: each dungeon army numbers its own units from 1,000,000 x (cave index + 1), so a soldier keeps his id when he moves between maps and never clashes with an enemy.
- **Layouts**: hand-drawn ASCII maps in `data/dungeons.json` (one per cave, same every run). Blood decals come from a fixed seed per dungeon.
- **Enemies** (`data/dungeons.json` "units", merged into that dungeon army's data at the start of each run, scaled for its level): skeleton (melee), skeleton mage (keeps distance, purple bolt), boss (big skeleton, 2x2 look, claims the 3x3 around it so soldiers stand clear of the body; telegraphed cleave), door (a still "unit" with HP on the doorway tile, which is also solid terrain until it breaks).
- **army.gd** gets only optional, off-by-default fields, so the overworld behaves exactly as before: `static` (door: no thinking/moving/healing, never auto-targeted), `body` (boss size for claims and reach), `min_range` (mage backs off), `windup`/`arc`/`reach` (cleave), `bar_y`/`bar_w` (HP bar placement for big sprites), plus signals `windup_started` and `cleaved`.
- **Entering**: left click/tap on a CLEARED cave with soldiers selected: only those soldiers walk to the cave mouth and go down one by one (the first arrival switches the view to the dungeon unless a building tool is in hand). Uncleared caves keep their old click behaviour. Nothing selected: "Select soldiers first" (if that dungeon already has soldiers inside, the click shows it instead).
- **Leaving**: a soldier who stands still on the stair tile leaves; the **Leave** button / **L** key sends the selected soldiers to the stair and out. They come out on free tiles next to the cave. When the last soldier is out the view returns to the town.
- **View toggle**: **T** key and a HUD button under the army buttons ("Dungeon" / "Town"). The button only shows while a dungeon has soldiers inside or is being viewed, so the normal overworld looks exactly as before. In dungeon view the toolbar row shows [Town] [Leave] + the run status; building tools are dropped. Minimap shows the viewed map (dungeon at 2 px per tile, so it stays 52x44). Camera limits follow the viewed map; the town camera position is remembered.
- **Runs**: a run starts when the first soldier enters an empty dungeon and ends when none are left inside. Boss dead = cleared: reward paid once (storage cap respected, status line like cave rewards) and the level goes up. A run that ends without the boss dying (wipe or everyone left) resets the dungeon with no reward; a wipe says "run failed".
- **Level scaling** (all numbers in `data/dungeons.json` "scaling"): HP and damage x (1 + per_level x (L - 1)), rounded to whole numbers; L - 1 extra enemies on the '+' spots; reward x (1 + reward_per_level x (L - 1)).
- **Light**: a shader on one rectangle over the dungeon. For every world pixel it takes the brightest of up to 64 lights (torches, soldier glows, mage bolts); each light has 3 hard rings at 50/75/100 % of its radius, so there are only 4 darkness levels and no gradients. Light centres are whole pixels; torch flicker changes the radius by whole pixels a few times a second. The game renders at 256x256 and is scaled by whole numbers, so every rendered pixel becomes one NxN block.
- **Sounds**: new dungeon sounds live in a separate list in `sfx.gd`/`make_sfx.py` (test_sfx checks that the original list has exactly 17 keys).
- **New keys**: T (Town/Dungeon view), L (Leave). Neither is in the used list.

### Progress
- Step 0: fresh worktree import. `godot --headless --path . --import` crashed (segfault) part-way through the WAV files the first two times; a third run finished. Baseline then: all 14 suites pass with the old counts (test_sfx 158/158 once the WAVs were imported).
- Step 1 done (light spike): `assets/shaders/dungeon_light.gdshader` + `scripts/dungeon_light.gd`. New windowed `tests/light_check.gd -- --spike`: dark test room, one torch, one glowing soldier: 32/32 at 1x, 2x, 3x, 4x (every NxN block one colour, screen = 256x256 frame, torch centre = full floor colour, unlit floor = darkest level, a row through the torch has exactly 4 colours in 7 hard runs). Shots `screenshots/light_spike_1x.png`-`4x.png`. Web: a throwaway export of the same room (main scene swapped for that export only, then restored; files deleted) ran in the in-app browser from a local server: WebGL 2.0, Compatibility, single-threaded, no errors, and the same pixel colours as desktop (lit `81838c`, dark `28232f`).
- Steps 2-5 done (built together, they share the same files): `scripts/dungeon.gd`, `dungeon_view.gd`, `dungeon_overlay.gd`, `dungeons.gd`, `data/dungeons.json` (3 hand-made 24x20 layouts, checked by a script: door seals the boss room, every spawn reachable). Hooks: `main.gd` (T/L keys, soldier count over all maps, status line, cleared-cave hover hint), `grid_view.gd` (`cave_handler`, asked before a click touches the selection), `minimap.gd` (`set_world`, 2 px per tile), `hud.gd` (hidden view button), `impacts.gd` (`setup_combat`, `muted`, per-unit sound names), `sfx.gd` (`EXTRA_SOUNDS`), `army.gd` (opt-in keys listed above + `remove_unit`/`adopt`/`register_leash_rect`/`rebuild_nav_full`/`draw_bars`). Art in `make_sprites.py` `make_dungeon()` (palette check PASS). First real-game run (`tests/dungeon_shot.gd`) went cave -> dungeon -> bolt -> door -> boss -> reward -> level 2.
- Found: `AStarGrid2D.update()` keeps old solid points when the region doesn't change, so `army.rebuild_nav()` never re-opens a tile. In the TOWN this means a demolished building's tiles stay blocked for soldiers (pre-existing bug, confirmed with a probe; NOT fixed here because it changes the overworld). The dungeon uses the new `rebuild_nav_full()` (clears solids first) so the broken door really opens.
- `tests/test_dungeon.gd`: 129/129.
- Step 6 done: 8 dungeon sounds in `make_sfx.py` (`DUNGEON_SOUNDS`: bone_rattle, bolt_cast, bolt_hit, cleave_windup, cleave, door_hit, door_break, stairs); the 17 original WAVs are byte-identical. Sounds only play for the map on screen. test_dungeon has 17 sound checks.
- Light check in the real game: `tests/light_check.gd` (no --spike) 24/24 at 1x-4x (blocks one colour, screen = frame, 4 light levels, brighter level = brighter pixels).
- Screenshots: `screenshots/dungeon_entrance.png`, `dungeon_lit.png`, `dungeon_bolt.png`, `dungeon_door.png`, `dungeon_door_break.png`, `dungeon_cleave.png`, `dungeon_reward.png`, `light_spike_1x-4x.png`, `light_game_1x-4x.png` (from `tests/dungeon_shot.gd` + `light_check.gd`, both need a window).
- Balance tweak: `hp_per_level` 0.25 -> 0.2 after the first sim.

### Numbers (`data/dungeons.json`)
| Unit | HP | Damage | Range | Cooldown | Speed | Notes |
|---|---|---|---|---|---|---|
| Skeleton | 10 | 2 | 1.5 | 1.2 s | 20 | melee |
| Bone Caller (mage) | 8 | 2 | 4.5 (keeps 2.5 away) | 1.8 s | 18 | purple bolt 80 px/s |
| Grave Warden (boss) | 80 | 5 | 2.6 | 3.2 s | 14 | 0.8 s wind-up, hits every soldier within 3 tiles in a 120 degree arc, stays in its room |
| Sealed Door | 30 | - | - | - | - | blocks the boss room until broken |
Per level: HP x(1 + 0.2(L-1)), damage x(1 + 0.2(L-1)), +1 enemy, reward x(1 + 0.5(L-1)). Rewards at level 1: Hollow Crypt 30G 20S, Rootdeep Barrow 35G 30F, Ember Vault 45G 30S.

### Balance run (`tests/dungeon_sim.gd`, fresh party of 3 Shieldmen + 3 Archers each level, rests when hurt, no dodging)
| Dungeon | Level | Boss dead | Out | Lost of 6 |
|---|---|---|---|---|
| Hollow Crypt | 1 / 2 / 3 | 0:47 / 1:15 / 2:05 | 1:02 / 1:26 / 2:17 | 0 / 5 / 5 |
| Rootdeep Barrow | 1 / 2 / 3 | 0:48 / 1:05 / 1:30 | 1:03 / 1:17 / 1:42 | 1 / 4 / 4 |
| Ember Vault | 1 / 2 / 3 | 0:46 / 1:28 / 1:37 | 1:00 / 1:39 / 1:48 | 0 / 3 / 3 |
Level 1 is safe; from level 2 the cleave kills Shieldmen who don't step out of the red tiles. Tuning knobs: boss `damage`/`cooldown`, `hp_per_level`.

### Unresolved / not done this session (usage limit reached)
- Exe and web smoke tests only START the game (and the web test placed the Keep). Entering a dungeon was tested in the editor build (tests + `dungeon_shot.gd`), not clicked through in the exe or the browser. No real hand play yet; the new sounds haven't been listened to.
- Town bug found (pre-existing, not fixed, changes the overworld so Jamie decides): `army.rebuild_nav()` never re-opens tiles, so a demolished building stays blocked for soldiers. One-line fix: use `rebuild_nav_full()` in `_on_building_removed`.
- Fresh-worktree import crashes (segfault) part-way through WAVs; re-running `--import` finishes it.
- The test window was resized to 2x/3x twice during `dungeon_shot.gd` runs (only the menu's Size picker does that); probably real mouse input on the always-on-top window, not reproduced.
- Exit warnings "N resources still in use" in several suites (sounds still playing at quit; counts unaffected).
- Leaving a dungeon before the boss dies resets it (design choice); several dungeons can run at once but T only toggles to the last one viewed (click its cave to view another).
- HP text over a selected party overlaps at 1x (same rule as the town).

### Next session plan (plan only, not built)
1. Finish step 7: exe export (Mono command above) + zip, smoke test with `--quit-after 600`; web export, local server, in-app browser, console check; full suite table.
2. Save/Load: save buildings, stock, soldiers (kind, HP, map, tile, party), cave states, dungeon levels/run state (or force runs to end on save), training queues, camera/view; JSON in `user://save_1.json` (IndexedDB on web) with `"version": 1`; manual Save/Load in the pause menu + autosave every 2 min; test: save, new main, load, compare dictionaries. Files: new `scripts/save_game.gd`, `pause_menu.gd`, `main.gd`, `economy.gd`, `army.gd`, `caves.gd`, `dungeon(s).gd`, `barracks.gd`, `tests/test_save.gd`.
3. Live difficulty slider (Settings page, 50-200 %): scales enemy HP/damage/count and wave delay (rewards optional); live enemies keep their HP fraction (`hp = round(frac * new_max)`, whole numbers); tests for scaling, rounding, HP text. Files: `settings_store.gd`, `pause_menu.gd`, `army.gd`, `caves.gd`, `dungeon.gd`, `tests/test_difficulty.gd`.

### Final suite run (2026-11-29)
- test_grid_model exit=0 :: grid model tests: 33 passed, 0 failed
- test_economy exit=0 :: economy tests: 81 passed, 0 failed
- test_walkers exit=0 :: walker tests: 14 passed, 0 failed
- test_settings exit=0 :: settings tests: 19 passed, 0 failed
- test_scene exit=0 :: scene tests: 37 passed, 0 failed
- test_menu exit=0 :: menu tests: 60 passed, 0 failed
- test_camera exit=0 :: camera tests: 44 passed, 0 failed
- test_influence exit=0 :: influence tests: 48 passed, 0 failed
- test_army exit=0 :: army tests: 65 passed, 0 failed
- test_caves exit=0 :: caves tests: 29 passed, 0 failed
- test_sfx exit=0 :: sfx tests: 158 passed, 0 failed
- test_touch exit=0 :: touch tests: 16 passed, 0 failed
- balance_sim exit=0 :: balance: PASS
- test_live_production exit=0 :: live production tests: 15 passed, 0 failed
- test_dungeon exit=0 :: dungeon tests: 146 passed, 0 failed
- dungeon_sim exit=0 :: dungeon balance: PASS

### Step 7: exports (2026-11-29, after the usage-limit pause)
- `scripts/dungeons.gd` now logs `dungeons: loaded 3 dungeons from res://data/dungeons.json: ...` at start, so a smoke test can prove the JSON is packed.
- Exe: Mono console export, exit 0, `build/CornerKingdoms.exe` 110,090,472 bytes (SHA-256 starts `09E324777D2F5D70`). Started from `%TEMP%\ck_exe_test_dungeon` with `--quit-after 600`: exit code 0; log lines:
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`
  - `catalog: loaded 11 building types from res://data/buildings.json: house, farm, storehouse, woodcutter, quarry, market, manor, road, pond, keep, barracks`
  - `dungeons: loaded 3 dungeons from res://data/dungeons.json: Hollow Crypt, Rootdeep Barrow, Ember Vault`
- Zip `build/CornerKingdoms_win64.zip` rebuilt: exe + PLAY.txt (two new lines: how to enter a dungeon, T and L). 38,420,891 bytes, SHA-256 starts `F179FA6ED0952380`; the exe inside matches.
- Web: `godot --headless --path . --export-release "Web" build/web/index.html`, exit 0. Served from a local server, opened in the in-app browser: Godot 4.7.2, WebGL 2.0 Compatibility, single-threaded, `window: web build...`, the catalog line and the dungeons line; no errors. The first load (browser pane just opening, canvas 0x0) printed 4 WebGL "Framebuffer is incomplete: Attachment has zero size" warnings; a reload in the same tab printed none, and the old build loaded clean in that tab too, so they come from the zero-size canvas, not the game. Clicking placed the Keep, no errors. NOT copied to the Vercel site repo (local only).
- After the log line: test_dungeon 146/146, test_scene 37/37, test_camera 44/44.

## Save + difficulty chat (2026-11-29)
Goal: (1) right click (or long press) on a cleared cave sends the selected soldiers into its dungeon, (2) Save / Load, (3) a live Difficulty slider. Worked on a NEW local branch `claude/save-difficulty` made on top of `claude/dungeon-crawling-system-b86781` (in the same worktree). The dungeon branch is NOT merged into `main` (main is a straight ancestor, so a merge would be a fast-forward): waiting for Jamie. Nothing pushed or deployed.

### Decisions (made before building)
- **Right click on caves**: `grid_view.gd` `_secondary()` asks `cave_handler` after "drop the tool" and BEFORE `army.order_at`. The left-click path in `_finish_box` is removed, so a left click on a cave is a plain ground click again. Uncleared caves: the handler says "not mine" and the right click is the normal move order.
- **Save files**: `user://savegame.json` (Save button) and `user://autosave.json` (every 120 s of unpaused play, only once the Keep exists). Windows: `%APPDATA%\Godot\app_userdata\Corner Kingdoms\`; browser: IndexedDB (kept across reloads/restarts). Format: JSON `{"game": "Corner Kingdoms", "version": 1, "saved_at": "...", "state": ...}`; `state` uses Godot's `JSON.from_native` (keeps ints, floats, Vector2/Vector2i and typed arrays exact) and is read back with `JSON.to_native` with objects NOT allowed (a save file can't run code).
- **Loading**: the file is read and checked first (missing / not JSON / wrong game / newer version / broken state -> clear message, the game in progress is untouched). Then the scene is reloaded and the new Main applies the save before its first frame, so nothing from the old game can leak in.
- **Old saves**: version 1 is the first. A file with a higher version says "Save is from a newer version"; a lower one (none exist yet) would be converted step by step in `save_game.gd`.
- **What is saved**: buildings (ids kept, so Barracks queues still match), stock, Barracks queues + held population, every unit in the town and in every dungeon (all fields: HP, max HP, party, tile, position, orders, selection, home, cave), arrows/bolts in flight, cave waves (wave, alive, delay, cleared, paid), dungeon level / runs / clears and the run in progress (enemies, door broken or not, boss dead or not), soldiers walking into a cave, camera position per map, which map is on screen, minimap/toolbar shown, play time. Dungeon runs are saved FULLY (no forced exit).
- **Not saved** (cosmetic or rebuilt): villagers (walkers, rebuilt from the buildings), hit flashes/dust/shake, sounds, the building tool in hand, an open Barracks row, status messages. Difficulty is a setting (settings.cfg), not part of the save.
- **Difficulty**: Settings page row "Difficulty", 50-200 % in steps of 25 (default 100 %). Labels: 50 Very easy, 75 Easy, 100 Normal, 125 Hard, 150 Harder, 175 Brutal, 200 Brutal+. Saved in settings.cfg `[game] difficulty`. It scales enemy HP and enemy damage only (cave Burrowlings, dungeon skeletons, mages, boss, and the door's HP). Enemy counts, wave delay, rewards, soldiers, buildings: unchanged. New max HP = max(1, round(base x k)); a living enemy keeps its HP fraction: hp = clamp(round(hp / old max x new max), 1, new max). Damage = max(1, round(base x k)) when it hits (arrows/bolts already flying keep theirs). At 100 % the code uses the base numbers directly, so the game is exactly today's.
- **No new keys** (F5 would reload the page in a browser).
- **Tests never touch Jamie's saves**: when a test has redirected `SettingsStore.default_path` (they all do), saves go to `user://test_savegame.json` / `user://test_autosave.json`.

### Progress
- Step 1 (state check) done. Baseline, all pass with the old counts: grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 146, live_production 15, balance_sim PASS, dungeon_sim PASS.
- Found: the Godot export templates were missing from `%APPDATA%\Godot\export_templates` (earlier sessions had them inside the Claude app's private AppData copy, `%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\Godot\export_templates`). Copied only the needed files from there (web_nothreads debug/release, Mono windows x86_64 debug/release + console, version.txt; no download).
- Step 2 (save spike) done: a throwaway scene counted launches in `user://spike_probe.json`. Exe (run with an `override.cfg` that swapped the main scene; exported templates refuse a scene path on the command line): n=0 -> 1 -> 2 over two runs. Web (exported with the main scene swapped for that export only, project.godot restored, git clean): headless Edge with a fixed profile, page loaded, browser killed, loaded again: "spike: read n=0" then "spike: read n=1", `persistent=true`, dir `/userfs/godot/app_userdata/Corner Kingdoms`. The spike folder was deleted; the tiny `spike_probe.json` is left in the user data folder (harmless).
- No in-app browser tools this session: web checks use headless Microsoft Edge (`--headless=new --use-angle=swiftshader`), console read from its log.
- Step 3 (right click on caves) done: `grid_view.gd` `_secondary()` asks `cave_handler` after dropping the tool and before `army.order_at`; the left-click call in `_finish_box` is gone. Hover hint: "<Dungeon> LvN: right click to send selected" ("hold" on touch screens); the T message says "right click a cleared cave". test_dungeon 146 -> 155: left click on an uncleared cave clears the selection (old ground click); right click on an uncleared cave = move order, selection kept, nobody enters; cleared + nothing selected + right click = "Select soldiers first"; cleared + left click = ground click (nobody enters, nobody moves); hint says right click; right click sends exactly the selected party and keeps it selected; a real touch long press (0.6 s) on the cleared cave sends the selected party and keeps it selected. test_touch 16, test_army 65 unchanged. PLAY.txt (only inside the zip) is updated when the zip is rebuilt in step 6.
- Step 4 (Save / Load) done. New `scripts/save_game.gd` (class SaveGame: paths, write via temp file + rename, read + checks, version, `pending`). Hooks: `main.gd` (`collect_state`, `apply_save`, `save_game`, `load_game`, autosave timer, `play_time`), `army.gd` (`save_state`/`load_state`), `grid_model.gd` (`place_with_id`, `next_id`, `set_next_id`), `caves.gd`, `dungeon.gd`, `dungeons.gd` (`save_state`/`load_state`, `town_cam`), `impacts.gd` (`loading`: no build sound/dust while a save is rebuilt), `pause_menu.gd` (Save game / Load game / Load autosave + message line; Load asks for a second click; Load buttons greyed out without a file). Loading keeps the window where it is (no resize/move). New `tests/test_save.gd` 57/57.
- Step 5 (Difficulty) done. `settings_store.gd` `[game] difficulty` (clean_difficulty, difficulty_name), `army.gd` (`enemy_scale`, `scaled`, `set_enemy_scale`, `damage_of`; enemies keep `base_hp`), `main.gd` (`set_difficulty`, applied at start, on the slider and after a load), `dungeons.gd` (new worlds start at today's scale), Settings row "Foes [slider] 100%" + "Difficulty: Normal" under it. New `tests/test_difficulty.gd` 49/49 (uses its own settings file so no other suite sees a changed slider). balance_sim and dungeon_sim print exactly the old tables (Mossy Hollow cleared 4:26, survivors 6/12 4/12 12/12 8/8 2/8 8/8; Hollow Crypt boss 0:47 / 1:15 / 2:05).
- Found while testing in the browser (fixed): after the first Load click the confirm message made the centred menu taller, so the buttons jumped and the second click hit a different button. The message area now always keeps room for 2 lines; test_save checks the Load button doesn't move between the two clicks (test_save 57 -> 59).
- Step 6 (full run + exports) done, see below. Step 7 (this write-up) done.

### Controls (new / changed)
| Key / mouse | Does |
|---|---|
| Right click (touch: hold 0.5 s) on a CLEARED cave, soldiers selected | only the selected soldiers walk in and go down into its dungeon; they stay selected |
| Right click / hold on a cleared cave, nothing selected | "Select soldiers first" (or shows that dungeon if soldiers are already inside) |
| Right click on an uncleared cave | normal move order (as before) |
| Left click on any cave | plain ground click (as before the dungeons) |
| Esc > Save game | saves to `savegame.json`, message "Saved 14:18" |
| Esc > Load game / Load autosave | first click asks ("Click to confirm"), second click loads; greyed out when there is no such file |
| Esc > Settings > Foes slider | Difficulty 50-200 % (name shown under it), works at once |

No new keys. Autosave every 120 s of unpaused play once the Keep exists (status line "Autosaved" for 1 s).

### Numbers
- Difficulty: 50 Very easy, 75 Easy, 100 Normal (default), 125 Hard, 150 Harder, 175 Brutal, 200 Brutal+. Enemy max HP and damage = max(1, round(base x %/100)); dungeon level scaling is applied first, difficulty on top. At 150 %: Burrowling 15 HP / 3 dmg, Skeleton 15 HP, Bone Caller 12 HP, Grave Warden 120 HP / 8 dmg, door 45 HP. At 50 %: Burrowling 5 HP / 1 dmg. Soldiers, enemy counts, wave delay and rewards never change.
- Autosave interval: 120 s (`SaveGame.AUTOSAVE_SECONDS` in `scripts/save_game.gd`).

### Tests (final run, Godot 4.7.2, 2026-11-29)
| Suite | Before | Now |
|---|---|---|
| test_grid_model | 33 | 33 |
| test_economy | 81 | 81 |
| test_walkers | 14 | 14 |
| test_settings | 19 | 19 |
| test_scene | 37 | 37 |
| test_menu | 60 | 60 |
| test_camera | 44 | 44 |
| test_influence | 48 | 48 |
| test_army | 65 | 65 |
| test_caves | 29 | 29 |
| test_sfx | 158 | 158 |
| test_touch | 16 | 16 |
| test_dungeon | 146 | 155 (new right click / left click / long press checks; the task asked for this update) |
| test_save (new) | - | 59 |
| test_difficulty (new) | - | 49 |
| test_live_production | 15 | 15 |
| balance_sim | PASS | PASS, same table (Mossy Hollow cleared 4:26, survivors 6/12 4/12 12/12 8/8 2/8 8/8) |
| dungeon_sim | PASS | PASS, same table |
| palette check (`python tools/make_sprites.py`) | PASS | PASS (no art changed; the generator's output is byte-identical, git clean) |

### Exports (local only, nothing pushed or deployed)
- Exe: Mono console export of THIS worktree (`--path` = the worktree folder), exit 0, `build/CornerKingdoms.exe` 110,105,424 bytes (SHA-256 starts `4DC3690920C10488`). Started from `%TEMP%\ck_exe_test_save` with `--quit-after 600`: exit code 0, no errors; log:
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=2x size=(512, 512) pos=(1408, 520)` (2x because Jamie's own settings.cfg says 2x)
  - `catalog: loaded 11 building types from res://data/buildings.json: house, farm, storehouse, woodcutter, quarry, market, manor, road, pond, keep, barracks`
  - `dungeons: loaded 3 dungeons from res://data/dungeons.json: Hollow Crypt, Rootdeep Barrow, Ember Vault`
- Zip `build/CornerKingdoms_win64.zip` rebuilt: exe + PLAY.txt (new lines: Difficulty in Settings, Save/Load + autosave, right click the cave). 38,619,678 bytes (SHA-256 starts `889868F8C4787748`).
- Web: `godot --headless --path . --export-release "Web" build/web/index.html`, exit 0. Served from `build/web` on 127.0.0.1:8772 and driven in headless Microsoft Edge through its DevTools port (a small Python script in the session scratchpad): console shows Godot 4.7.2, WebGL 2.0 Compatibility, single-threaded, `window: web build, the browser sets the size`, the catalog line and the dungeons line; no errors, no warnings. Clicked: place Keep -> menu -> Save game -> page reload (fresh game, "Place your Keep") -> menu -> Load game twice -> the scene reloaded with the Keep back and "Loaded save (14:29)". Shots: `screenshots/save_web_saved.png`, `save_web_fresh.png`, `save_web_loaded.png`.
- Desktop shots (`tests/save_shot.gd`, needs a window): `screenshots/save_cave_hint.png` (hint "Hollow Crypt Lv1: right click to send selected"), `save_cave_sent.png` (party walking in, still selected), `save_menu.png` (Save/Load menu after saving), `save_load_confirm.png`, `save_settings.png` (Difficulty row at 150 %).
- NOT copied to the Vercel site repo, NOT pushed.

### Unresolved / not done (Save + difficulty chat)
1. Not merged: `claude/dungeon-crawling-system-b86781` and the new `claude/save-difficulty` (on top of it) are local branches; `main` has neither. Merging is Jamie's call (it would be a fast-forward).
2. Town nav bug still there (pre-existing, not fixed, Jamie decides): a demolished building's tiles stay blocked for soldiers. Fix = `rebuild_nav_full()` in `army.gd` `_on_building_removed`. (After a Load the bug is gone for buildings removed BEFORE saving, because the new game builds its grid from the saved buildings only.)
3. The exe was only started (smoke test). Saving/loading by clicking inside the exe was not done; it is covered by the file spike in an exported exe (user:// survives a restart), by test_save in the editor build and by the clicked save/reload/load in the exported web build.
4. Web checks used headless Edge (software WebGL), not the in-app browser (not available this session), not a real phone, not Safari.
5. Export templates were missing from `%APPDATA%\Godot\export_templates` (earlier sessions had them only in the Claude app's private copy of AppData). The needed ones were copied over (no download). If an export fails with "No export template found", check that folder.
6. test_scene and test_live_production don't redirect the settings file, so they read Jamie's real settings.cfg (now including difficulty). They don't check enemy numbers, so their counts don't change, but they run at Jamie's difficulty. Changing those old tests needs Jamie's OK.
7. One manual save slot + one autosave slot; no slot picker, no "save before Exit?" question. A building tool in hand, an open Barracks row, hit flashes and sounds are not saved.
8. Rounding happens at every slider change, so after many back-and-forth moves a hurt enemy can end up 1 HP different from where it started. HP is always whole and between 1 and max (tested).
9. The Settings row is labelled "Foes" (with "Difficulty: Normal" under it) because "Difficulty" doesn't fit the 22 px label column of the slider rows.
10. No old-version saves exist yet; `SaveGame._upgrade()` is an empty hook for version 2+.
11. A tiny `spike_probe.json` (from the persistence spike) is left in `%APPDATA%\Godot\app_userdata\Corner Kingdoms\`; harmless, can be deleted.
12. Older notes still open: "N resources still in use" exit warnings in suites; HP text overlap at 1x; fresh-worktree import can segfault on WAVs (re-run it).

### Hand-test checklist: right click, Save/Load, Difficulty (Jamie)
1. PowerShell: `& "C:\Users\jamie\Documents\Corner Kingdoms\.claude\worktrees\dungeon-crawling-system-b86781\build\CornerKingdoms.exe"`
2. Place the Keep; build a House, a Farm, a Woodcutter and a Barracks; train a Melee party (click the Barracks, then the sword button).
3. Walk them to Mossy Hollow (top-right) and clear it. Left click the cleared cave: nothing special happens (the selection clears). Select the party again and hover the cave: the status line says "right click to send selected". Right click the cave: they walk in and stay selected.
4. In the dungeon press Esc (twice if soldiers are selected) and click Save game: "Saved hh:mm".
5. Resume and play on (break the door, lose a soldier). Esc > Load game, then Load game again ("Click to confirm"): the game comes back as saved, still in the dungeon.
6. Esc > Settings > drag the Foes slider to 150 %: "Difficulty: Harder"; enemies' HP (hover them) grows at once, e.g. 10/10 -> 15/15. Back to 100 %: 10/10.
7. Play 2 minutes: "Autosaved" flashes; Esc > Load autosave is clickable.
8. Exit, start the exe again: Esc > Load game brings the game back.
9. Browser version (local, not Vercel): in PowerShell run `python -m http.server 8773 --bind 127.0.0.1 --directory "C:\Users\jamie\Documents\Corner Kingdoms\.claude\worktrees\dungeon-crawling-system-b86781\build\web"`, open http://127.0.0.1:8773 in your browser, Save, reload the page (F5), Load. Stop the server with Ctrl+C.

### Next session plan (PLAN ONLY, not built): town raids + walls
**A. Enemy waves that attack the town**
- Where from: the map edges, not the caves (caves stay "clear them for rewards"). 3 fixed spawn points in a new `data/raids.json` (left, bottom, right edge middles), picked by a seeded generator so a run is repeatable. A horn sound, status "Raid from the west in 20 s!" and a red arrow on the minimap 20 s before.
- When: first raid at 6:00 of play (after balance_sim's first cave clear at 4:26), then every 150 s; never before the Keep exists; paused with the game. Settings toggle "Raids: On/Off" so the peaceful game stays possible (default to be decided with Jamie; tests run with raids off).
- How they grow: raid n has 3 + n Raiders (new unit "raider", melee, HP 10, dmg 2, speed 20); from raid 3 also raider archers (HP 7, dmg 2, range 4.5). Every cleared cave adds +1 to later raids. All numbers in `data/raids.json`.
- What they target: the nearest building, the Keep last; they fight soldiers who attack them or come within 3 tiles. Buildings get HP for the first time (optional `hp` per building in buildings.json, e.g. House 40, Farm 30, Keep 150); a building at 0 HP is destroyed (no refund). If the Keep falls: "Your Keep fell" screen with the Load buttons.
- Caves/dungeons: raiders never enter caves or dungeons; soldiers in a dungeon don't defend the town (dungeon status line warns "Raid in town!"). Cave enemies and raiders ignore each other.
- Difficulty slider: raiders are side "enemy", so their HP/damage already follow it; whether it also scales raid size is a later decision.
- Save/Load: raid timer, raid number and live raiders go in the save (version 2; `_upgrade()` from 1 starts the timer fresh).
- Files: new `scripts/raids.gd`, `data/raids.json`; `army.gd` (building targets), `grid_model.gd`/`economy.gd` (building HP, destroy), `main.gd` (wiring, game over, status), `grid_view.gd` (building HP bars, hit flash), `minimap.gd` (raid arrow), `impacts.gd` + `tools/make_sfx.py` (horn, building hit/collapse), `tools/make_sprites.py` (raider sprites, palette check), `save_game.gd` (v2), `pause_menu.gd` + `settings_store.gd` (Raids toggle).
- Tests: `tests/test_raids.gd` (timer + warning, seeded spawn points, size per raid, nearest building then Keep, building HP and destruction, soldiers defend, no raids before the Keep / when off, pause freezes, difficulty scaling, save/load mid-raid), `tests/raid_sim.gd` (can the balance_sim town survive raids 1-5), all old suites unchanged.

**B. Walls and gates**
- Buildings: "wall" (1x1, 2 Stone, HP 60, autotile like roads) and "gate" (1x1, 4 Stone + 2 Wood, HP 80), inside influence like other buildings, half refund on demolish.
- Path-finding: walls are solid for everyone; gates are walkable for soldiers and villagers but solid for enemies, so the army needs a per-side nav grid (enemy grid treats gates as solid). Needs the town nav bug fix first (`rebuild_nav_full()` on removal) so broken walls really open: ask Jamie.
- Raiders: path to their target on the enemy grid; with no path (town sealed) they attack the nearest wall/gate on the way (lowest HP first), then re-path when it breaks.
- Repairs: a damaged wall/gate heals 1 HP every 3 s when no enemy is within 6 tiles, costing 1 Stone per 10 HP (stops at 0 Stone). No builders yet.
- Soldiers use gates automatically; archers shoot over walls (range ignores walls, like now).
- Files: `data/buildings.json` (wall, gate, hp), `army.gd` (per-side nav, wall targets), `grid_view.gd` (autotile, HP bars), `economy.gd` (repair cost), `walkers.gd` (villagers use gates), `tools/make_sprites.py` (wall/gate tiles + icons), `save_game.gd` (building HP), toolbar (2 more buttons: the row must still fit; test_scene/test_menu layout checks).
- Tests: `tests/test_walls.gd` (soldiers pass gates, raiders don't, walls block paths, sealed-in raiders attack walls, a broken wall re-opens paths, repairs cost Stone and stop near enemies, save/load keeps wall HP), plus all old suites.

## Review + pin + release chat (2026-11-29)
Goal: an always-on-top (pin) button, the approved town nav fix, a stranger's code review without changing how the game plays, then merge into `main`, push to GitHub and put the new version on Vercel. Worked in the worktree branch `claude/corner-kingdoms-review-ui-82a855`, fast-forwarded onto `claude/save-difficulty` (4df42c1) first.

### Progress
- Step 1 (catch up) done. Line confirmed: `main` = `origin/main` = 63b8979 -> `claude/dungeon-crawling-system-b86781` (02e7895, 8604af8) -> `claude/save-difficulty` (64b7628, 95c2f87, 4df42c1). Main folder checkout of `main` is clean apart from an untracked `screenshots/web_live.jpg`. `--import` finished first try.
- Baseline (before any change): grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 59, difficulty 49, live_production 15, balance_sim PASS, dungeon_sim PASS, palette check PASS, `make_sprites.py` + `make_sfx.py` outputs byte-identical (git clean).
- Step 2 (pin) done, commit 0afd8d6. Push pin (7x8, gold = on top, grey = not; `make_sprites.py` `pin_icon`, palette PASS) just left of the menu button in the toolbar status row, plus a Settings row "Always on top [On/Off]" under Screen shake. Both call `main.set_on_top(on)`: saves `[display] on_top` (default true = as before), `WindowSizer.set_on_top()` -> `DisplayServer.window_set_flag(WINDOW_FLAG_ALWAYS_ON_TOP, ...)`, updates both buttons, status line "Always on top: on/off". Applied at start. Headless and web: the call does nothing; in a browser the pin and the row are hidden (`WindowSizer.is_web()`, with a `pretend_web` test hook). No new key. New `tests/test_pin.gd` 38/38; windowed `tests/pin_check.gd` 7/7, and a PowerShell watcher read the real Windows style at the same time: `WS_EX_TOPMOST` set -> cleared -> set -> cleared -> set, matching every click. Shots `screenshots/pin_on.png`, `pin_off.png`.
- Step 3 (nav fix) done. `army.gd` `_on_building_removed` -> `rebuild_nav_full()`. New `tests/test_nav.gd` 16/16 (5 checks fail on the old code): House tiles open after demolish, a soldier walks onto one, the Demolish tool's click on a Storehouse opens a straight path through it, a rebuilt Storehouse and the Keep stay solid. All old suites same counts; balance_sim and dungeon_sim tables identical.
- Step 4 (code review) findings, written before changing anything:
  1. Texture cache `_tex()` copied 5 times (army, grid_view, impacts, dungeon_view, dungeon_overlay) -> one `scripts/tex_cache.gd`.
  2. UI building blocks copied: `_tex_box` (toolbar, pause_menu, hud), `_label` (toolbar, pause_menu, stock_bar), `_over_ui` (grid_view, dungeon_view) -> one `scripts/ui_kit.gd`.
  3. `main.gd` `_unhandled_input` + `_dungeon_key`: two long `elif` chains with the same Q/E/M/T/Tab lines -> one `match`, Esc in its own function.
  4. `grid_view.gd` old single `ui_blocker` setter, only used once by main -> main appends to `ui_blockers`, setter removed.
  5. Dead helpers with no caller anywhere (checked with grep in scripts, tests, tools, data, shaders; no string calls): `BuildingCatalog.cost_text`, `camera_rig.screen_to_world`, `dungeon_light.alpha_at`, `GridModel.terrain_cells`, `impacts.shake_offset` -> removed.
  6. `hud.gd` `add_view_button` swapped `_row` back and forth so `_army_button` would add to another row -> `_army_button` takes the row.
  7. Tests: `check`, `motion`, `button`, `click`, `click_control`, `key`, `scr`, `tile`, `frames`, `new_main` copied into up to 13 suites, plus the clear-a-cave loop (test_dungeon, test_save, dungeon_sim, dungeon_shot, save_shot) -> `tests/test_base.gd` that the suites extend; a suite with a different helper keeps its own (camera's button mask, menu's tile, the verbose checks).
  8. `tools/make_sprites.py`: the white hit-flash loop written 3 times (units, dungeon units, door) -> one helper; output must stay byte-identical.
  9. `export_presets.cfg`: the Web preset excludes `backups/*`, the Windows one doesn't (an export from the main folder could pack Jamie's backups) -> same filter.
  10. Stale/missing comments: main.gd's control list lacks the pin; small fixes.
  Left alone on purpose: the town/dungeon view input (the town's has tools, caves, buildings and drag-build; only `_over_ui`/`secondary_click` were truly the same; a shared base class would tie the two views together for ~10 lines); `camera_rig._input` (event-type dispatch, reads fine); `make_sfx.py` (already factored); the windowed screenshot scripts in tests/ (all still parse, are documented above, and have no headless test to prove a refactor; they keep their own helpers); `default_bus_layout.tres` (NOT dead: Godot loads it by default, it defines the SFX and BGM buses).
- Step 4 done (commits 9346a22, e5d5831, 6de0e85, ca77c36, 776cde0). Findings 1-10 all fixed as listed (`tex_cache.gd` also replaced grid_view's separate building-texture cache). Jamie approved deleting: `tests/window_probe.gd.uid`, the empty `New folder/` (main folder, git-ignored), `screenshots/fix_art_1x/2x.png`, and all `screenshots/*.png.import` (new `screenshots/.gdignore`). After every group: all suites same counts, balance_sim + dungeon_sim tables identical, palette check PASS, `make_sprites.py` and `make_sfx.py` outputs byte-identical (git clean). The windowed pin check re-run on the refactored code: 7/7, real `WS_EX_TOPMOST` followed every click.
  - Mistake noted: one suite run overlapped my test edits and showed 2 false failures (dungeon_sim, live_production read a half-converted test_base.gd); a clean re-run passed. Rule kept: no edits while suites run.
- Step 5 (exports) done. Exe: Mono console export of this worktree, exit 0, `build/CornerKingdoms.exe` 110,108,864 bytes (SHA-256 starts `B2B714400A7E2196`). Started from `%TEMP%\ck_exe_test_pin` with `--quit-after 600`: exit code 0, stderr empty, log:
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`
  - `catalog: loaded 11 building types from res://data/buildings.json: house, farm, storehouse, woodcutter, quarry, market, manor, road, pond, keep, barracks`
  - `dungeons: loaded 3 dungeons from res://data/dungeons.json: Hollow Crypt, Rootdeep Barrow, Ember Vault`
  Zip rebuilt (exe + PLAY.txt with one new line about the pin): 38,437,418 bytes, SHA-256 starts `D45D32C70E7BB557`; the exe inside matches.
  Web: `--export-release "Web"` exit 0 (needs `build/web` to exist first in a fresh worktree). Local server 127.0.0.1:8774, in-app browser: Godot 4.7.2, WebGL 2.0 Compatibility, single-threaded, the window/catalog/dungeons lines. First load printed the known 4 "Attachment has zero size" warnings (pane opening with a 0x0 canvas, seen in earlier chats); a reload printed none and no errors. Click placed the Keep; no pin in the toolbar; Settings has no Always on top and no Size row.
- Step 6 (merge + push) done. Main folder: on `main`, only an untracked `screenshots/web_live.jpg` (left alone). Scan of `origin/main..HEAD` (16 commits, 251 files): no tokens/keys/passwords/email; only big file the 36.7 MB zip; `build/*.exe` still ignored. `main` fast-forwarded 63b8979 -> ed9237b in the main folder and pushed normally (`63b8979..ed9237b main -> main`, no force). `gh api repos/Kazuta4545/CornerKingdoms/commits/main` = ed9237b9b8ff...; the zip on GitHub has the same size (38,437,418) and git blob hash (65f5827d...) as the local one.
- Step 7 (Vercel): new `build/web` copied into `corner-kingdoms-site/public/game/` (the live game was still the old pre-dungeon build: pck 403,048 -> 595,060 bytes); home page feature texts got two short additions (dungeon under each cleared cave; save any time, pick your difficulty) instead of a new card, so the 3x2 grid stays. Site commit 896c9a6, pushed normally.
  Vercel deploy for 896c9a6: success. Live `https://corner-kingdoms-site.vercel.app/play` (opened in Chrome): console shows Godot 4.7.2, WebGL 2.0 Compatibility, single-threaded, `window: web build, the browser sets the size`, the catalog line and `dungeons: loaded 3 dungeons from res://data/dungeons.json: Hollow Crypt, Rootdeep Barrow, Ember Vault`; no errors, no warnings. A click placed the Keep ("Keep built! Build inside the ring."), no pin in the browser toolbar.
- Step 8 (this write-up) done.

### Controls (new)
| Mouse | Does |
|---|---|
| Pin button (bottom right, left of the menu button; desktop only) | window always on top on/off: gold = on top, grey = not. Saved. |
| Esc > Settings > Always on top [On/Off] | the same switch (hidden in a browser) |
No new keys.

### Tests (final run, Godot 4.7.2, 2026-11-29)
| Suite | Baseline | Now |
|---|---|---|
| test_grid_model | 33 | 33 |
| test_economy | 81 | 81 |
| test_walkers | 14 | 14 |
| test_settings | 19 | 19 |
| test_scene | 37 | 37 |
| test_menu | 60 | 60 (Settings page with the new row still fits) |
| test_camera | 44 | 44 |
| test_influence | 48 | 48 |
| test_army | 65 | 65 |
| test_caves | 29 | 29 |
| test_sfx | 158 | 158 |
| test_touch | 16 | 16 |
| test_dungeon | 155 | 155 |
| test_save | 59 | 59 |
| test_difficulty | 49 | 49 |
| test_live_production (5 s) | 15 | 15 |
| **test_pin (new)** | - | 38 |
| **test_nav (new)** | - | 16 (5 fail on the old code) |
| balance_sim | PASS | PASS, table identical (filtered for the exit-time leak warning) |
| dungeon_sim | PASS | PASS, table identical |
| pin_check (windowed, new) | - | 7/7 + real WS_EX_TOPMOST followed every click |
| palette check | PASS | PASS |
| make_sprites / make_sfx outputs | - | byte-identical (only the 4 new pin PNGs added) |
No old test's checks were changed; suites only moved their copied helpers into `tests/test_base.gd`.

### Unresolved / not done (Review + pin + release chat)
1. Not hand-played: the pin was clicked by simulated input (headless + a real window); nobody has clicked it with a real mouse yet. Windowed resize_check, light_check, dungeon_shot, save_shot were not re-run (no change touched them; light/dungeon drawing only swapped to the shared texture cache, covered by test_dungeon).
2. With always-on-top off the window can go behind others; there's no key to bring it back (click it in the taskbar). By design: no new key.
3. Turning the pin off at start: the window starts on top (project setting) and drops it in the first frame, so it can flash on top for a moment.
4. The web test only checks a small part of the game (load, Keep, Settings page); the full game in browsers is covered by older chats' notes (real phones and Safari still untested).
5. Older notes still open: "N resources still in use" exit warnings in some suites; HP text overlap at 1x; fresh-worktree `--import` can segfault on WAVs (re-run it); test_scene and test_live_production read Jamie's real settings.cfg (changing them needs Jamie's OK); the first load in a freshly opened in-app browser pane prints 4 zero-size canvas warnings (a reload doesn't).
6. The windowed screenshot scripts in tests/ still carry their own copies of the input helpers (left alone, see findings).
7. `screenshots/web_live.jpg` sits untracked in the main folder (not from this chat; left alone).

### Next session plan
Raids + walls, exactly as written at the end of the "Save + difficulty chat" section above (the nav fix it needed is now in). Jamie has also queued a new brief (failed-dungeon raiders that attack a building, building HP + regen, 20 biome maps, destructibles) that overlaps that plan: merge the two when planning.

## Raids + biomes chat (2026-11-30)
Goal: building HP + regen, revenge raids from failed dungeon runs, 20 biome maps with map objects, a movable window, a Research building with 6 starter techs, a map picker and save version 2. Worked in the worktree branch `claude/corner-kingdoms-features-f6e38e` (made from `main` 83c4d80). Nothing pushed or deployed.

### Step 1: baseline (before any change)
`--import` finished first try. All suites pass with the recorded counts: grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 59, difficulty 49, pin 38, nav 16, live_production (5 s) 15, balance_sim PASS (Mossy Hollow cleared 4:26, survivors 6/12 4/12 12/12 8/8 2/8 8/8), dungeon_sim PASS (Hollow Crypt boss 0:47 / 1:15 / 2:05, lost 0 / 5 / 5).

### Step 2: code review (written before any change; NOT fixed this session)
Read as a stranger: every script in `scripts/`, the data files, `tools/make_sprites.py` header + layout, and the tests that touch maps/toolbar.
1. `scripts/walkers.gd:55-61` `_rebuild_grid()` re-uses one AStarGrid2D with the same region, so `update()` keeps every old solid point: villagers keep walking around a demolished building until the game is reloaded (the same AStarGrid2D trap that was fixed for soldiers last chat). Cosmetic today; this session adds destroyed buildings and broken rocks, which will show it more.
2. `scripts/grid_model.gd:135-140` `clear()` has no caller anywhere, and is wrong if used: it emits `building_removed` while `_cells` still holds every tile (listeners rebuilding nav see the old tiles) and leaves terrain. Dead + buggy.
3. `scripts/save_game.gd:65-69` the old save is deleted BEFORE the temp file is renamed over it; if the rename fails (file locked by a virus scanner, disk full) the player has no save at all. Not atomic on Windows.
4. `scripts/army.gd:245-249` `claimed_by()` walks every unit and is called for every candidate tile in `_approach_tile()` (`army.gd:856-865`) and in caves' spawn search, every 0.4 s per attacker: units x tiles x attackers. Fine at 6-12 units; a performance risk once raiders and more soldiers share the town.
5. `scripts/army.gd:160-168` every building placed (each Road tile of a drag) rebuilds the whole 48x40 nav grid plus every cave leash grid. Performance risk with drag-building.
6. `scripts/army.gd:1044-1045` and `1066-1067`: the unit list is copied and sorted twice per frame (body pass + bar pass). Minor.
7. `scripts/army.gd:496-505` `kill()` doesn't reset `hover_uid` or drop arrows aimed at the dead unit, while `remove_unit()` (`509-522`) does both. Harmless today (lookups fail safely) but the two paths disagree.
8. `scripts/economy.gd:69-103`, `scripts/territory.gd:49-58`, `scripts/grid_view.gd:329`: `model.get_all_buildings()` makes a deep copy of every building on each call, and it's called several times per frame (production, population, `has_keep()` from `main._process`, every redraw). Minor performance cost that grows with town size.
9. Texture loading is still copied in places the last review didn't reach: `scripts/caves.gd:58-60` (own `_tex` dict), `scripts/terrain_view.gd:29-38`, `scripts/walkers.gd:34-39`, `scripts/dungeons.gd:342-344` load PNGs themselves instead of `scripts/tex_cache.gd`.
10. `tests/test_scene.gd:150` the paging check clicks ">" and then looks at `tb._buttons[tb.per_page]`, an index into ALL building types; the hidden Keep sits at that index, so the check fails the moment the toolbar ever needs two pages, even though paging works. Test bug; it blocks adding an 11th visible building with paging (see decisions below for how this session avoids it).
11. Single-map assumptions (risks for this work, not bugs): `scripts/main.gd:39,218-227` one hard-coded `data/map.json`; `scripts/caves.gd:31-57` reads the cave list straight from `data/caves.json`; `scripts/dungeons.gd:50-55` finds a dungeon by cave id and `scripts/dungeons.gd:65` + `scripts/dungeon.gd:98` number dungeon units by the layout's position in the file (two caves using one layout would clash); `scripts/minimap.gd:2,49` and `scripts/camera_rig.gd:21` assume 48x40.
12. `scripts/army.gd:418-424` `load_state()` takes any saved unit; a unit whose `kind` isn't in `defs` silently gets default stats (speed 20, damage 1). Risk for saved raiders (their stats come from dungeon data, not units.json).
13. `scripts/dungeon.gd:97` every dungeon army loads its own copy of `units.json`; anything that changes soldier stats at run time must update the town army AND every dungeon world. Risk for the Longbows tech.
14. `scripts/save_game.gd:111-126` `check_state()` checks top-level keys only; a hand-edited file with e.g. a non-array Barracks queue passes the check and then errors inside `main.apply_save()` (`main.gd:524`) after the running game is already gone.
15. `scripts/touch_input.gd:53` calls `view._over_ui()`, a private helper of another script (coupling; renaming it in grid_view breaks touch silently).
16. `scripts/main.gd:283-286` only the Barracks row reacts to its building being removed; any future panel tied to a building must remember to do the same (relevant to the Research panel).
17. Still open from older chats: test_scene and test_live_production read Jamie's real settings.cfg; "N resources still in use" exit warnings; HP text overlap at 1x; fresh-worktree `--import` can segfault on WAVs.
Blocking this work: none needs a fix first. #10 forced a toolbar decision (below), #11-#13 are handled by the new code without changing old behaviour.

### Decisions (made before building)
- **Maps**: one JSON per map in `data/maps/<id>.json`, ordered by `data/maps/maps.json`. Every map is 48x40 (grid size stays in buildings.json; minimap, camera and HUD unchanged). A map holds: name, biome, start camera tile (= Keep hint), lakes (rectangles, drawn in the biome's liquid: water, ice, lava, tar, salt...), obstacles (rectangles of solid "rock" terrain in the biome's look), caves (same fields as caves.json + `dungeon`: which of the 3 dungeon layouts sits under it), objects. Map 1 `meadow.json` = today's map.json lakes + caves.json caves, byte-for-byte the same numbers. `caves.json` keeps the shared cave rules (enemy, wave delay, keep clearance). A plain start is always Meadow (the map is never stored in settings.cfg, so test_scene/test_live_production, which read the real settings, never see another map).
- **Dungeon per cave**: a cave names its layout (`"dungeon": "hollow"`); Meadow's caves map to their own layouts as today. Dungeon unit ids are numbered by the CAVE's position on its map (Meadow: same numbers as today).
- **Biomes (12)**: meadow, forest, tundra, desert, swamp, volcanic, mountain, coast, badlands, autumn, heath, saltflat. Each: 5 ground tiles, 2 liquid frames + 16 shore overlays, 2 obstacle tiles, 3 decorations, minimap colours. Meadow keeps its existing files untouched. All inside the 32-colour palette (no new colours needed).
- **Building HP** (`hp` per type in buildings.json): House 40, Farm 30, Storehouse 30, Woodcutter 20, Quarry 50, Market 50, Manor 70, Keep 150, Barracks 60, Research 50. Road and Pond: no HP, indestructible, never targeted. Regen (`building_hp` in buildings.json): +1 HP every 2 s once no enemy has hit the building for 8 s. 0 HP = destroyed: no refund, nav re-opens, status line "House destroyed!". Keep destroyed = "Your Keep fell" page (Load game / Load autosave / New game / Exit), game paused.
- **Revenge raids** (`data/raids.json`): a run that ends without the boss dying (wipe or everyone left) starts a raid on that cave: after 8 s, 3 enemies picked at random (seeded: cave + run number) from that dungeon's non-boss units (skeleton / bone caller) at the dungeon's current level, scaled by difficulty like every enemy, climb out next to the cave. Target rule: the destructible building nearest to the cave mouth (straight line, centre to centre, lowest id on ties); the Keep only if nothing else is left. They walk there and hit it; a raider that is hit, or a soldier within 2 tiles, gets fought until it dies or runs 3 tiles past the raider's aggro range, then the raid goes on. When the target falls they walk back to the cave and go down (removed, no death). They are side "enemy" with no leash, so cave enemies ignore them, and caves are solid terrain, so they can't enter any cave or dungeon. Status line "3 skeletons climb out of Hollow Crypt!"; minimap: raiders blink gold/red. Successful runs never raid.
- **Map objects** (on several maps, not all): rock (HP 20, reward 5 Stone), crate (HP 10, 8 Wood), barrel (HP 6, 5 Gold), door (HP 40, no reward; gates a pass). Each is a "neutral", static unit (like the dungeon door) on a tile that is solid "object" terrain until it breaks; right click attacks it; never auto-targeted; enemies ignore them; difficulty doesn't scale them; HP bar only when hurt. On break: terrain clears, nav re-opens, reward paid (storage cap), status line. Explosive barrel: not built (optional).
- **Window move**: grip button (8x9, palette art) in the toolbar status row, left of the pin; press + drag moves the window (method decided after a spike: `window_start_drag()` first). Saved as `[display] window_pos` (Vector2i) in settings.cfg; missing/junk = bottom-right corner as today. Clamp rule: the whole window stays inside the usable area of the screen holding the window's centre (or the nearest screen if none does); applied at start, after a drag, after a Size change (a moved window keeps its top-left; an unmoved one goes to the corner as today) and on "Reset". Esc > Settings "Window [Reset]" row puts it back in the corner and forgets the position. Web: grip and row hidden.
- **Research**: building `research` 2x2, 40 Wood + 20 Stone, HP 50, no workers, only one per town, buildable from the start (after the Keep). Toolbar: it is the 11th building button (no number key: 1-9 are taken). So that 11 buttons still fit one row without paging (#10 above), the toolbar drops the 2 px gap between building buttons to 0 only when more than 10 buttons show; with 10 or fewer it looks exactly as before. Clicking it opens the Research panel. One research at a time, cost paid up front, time counts in game time (pauses with the game). If the Research building is destroyed or demolished, the current research pauses and KEEPS its progress; it continues when a new Research building stands. State goes in the save.
- **Techs** (`data/techs.json`): Masonry (+25% building max HP), Repair Crews (needs Masonry; regen twice as fast), Lookouts (raid warning as soon as a run fails + the cave blinks on the minimap during the 8 s countdown), Better Farms (+20% Farm food), Drill Yard (training 25% faster), Longbows (needs Drill Yard; archers +1 range). Effects apply to existing and new buildings/units at once, in every world. With nothing researched every number is the old one (multipliers are skipped at 1.0).
- **Map picker**: Esc > "New game" page: map name, biome, caves, 2 px/tile preview, < > through the 20 maps, Start (asks for a second click) and Back. Also on the Keep fell page.
- **Save version 2**: adds map id, building HP, pending raids + raider stats, broken map objects, research state. Version 1 files upgrade to Meadow, full HP, no raid, no research.

### Progress
- Step 3 (multi-map spike) done, commit ab4365a. `scripts/map_catalog.gd` (class MapCatalog), `data/maps/maps.json` + `data/maps/meadow.json` (today's lakes + caves, same numbers), `data/biomes.json`. main.gd loads the map by id (plain start = Meadow); caves.gd takes the map's cave list; dungeons.gd finds a cave's layout by its `dungeon` key and numbers dungeon units by cave position. All 20 suites same counts; balance_sim and dungeon_sim tables identical (diffed line by line). Lesson: a new `class_name` script needs `--import` before headless suites see it (the first run hung on a parse error; suite timeout cut to 420 s).
- Step 4 (movable window) done, commit 878c725. Grip `ui/grip.png` / `grip_hover.png` (8x9, palette PASS) left of the pin; `scripts/window_drag.gd`; `WindowSizer.clamp_position/usable_rects/valid_pos`, `apply(win, scale, saved)`; settings `[display] window_pos`; Settings row "Window [Reset]". Spike result: BOTH `DisplayServer.window_start_drag()` ("os") and moving the window by hand ("manual") passed the real-mouse check, so "os" is the default as asked and "manual" stays as a one-line fallback (`window_drag.mode`). New `tests/test_window.gd` 52/52; windowed `tests/window_move_check.gd` + `tests/window_drag_driver.ps1` (real Windows mouse via SetCursorPos/mouse_event, real window rect via GetWindowRect): 10/10 in both modes: window followed a (-300, -200) drag to (1364, 576) (GetWindowRect agreed), a drag far past the bottom-right ended clamped at (1664, 776), Reset put it back in the corner. test_pin 38, test_menu 60, test_scene 37, test_settings 19, test_camera 44, test_touch 16 unchanged.
- Step 5 (building HP) done, commit 73907a0. `scripts/building_hp.gd`; `building_hp` block + `hp` per type in buildings.json; `GridModel.remove_at(cell, extra)` (optional, default unchanged) so a destroyed building's removal carries `destroyed: true`; impacts plays `building_collapse` instead of `demolish` for it, `building_hit` + dust on hits; grid_view draws a 2 px HP bar along the top of hurt buildings and the `<id>_w.png` flash for 2 frames; pause menu "Your Keep fell" page. 5 new sounds (`building_hit`, `building_collapse`, `raid_horn`, `object_break`, `research_done`) in a new `RAID_SOUNDS` list (make_sfx + sfx.gd; the 25 older WAVs byte-identical). New `tests/test_building_hp.gd` 44/44. All old suites same counts, sims identical.
- Step 6 (revenge raids) done, commit (this one). `scripts/raids.gd`, `data/raids.json`, `"raid_noun": "skeletons"` in dungeons.json; army.gd: raider think/attack-building/approach code (only units with a `raid` field), `building_struck` / `raider_left` signals, `range_bonus` (for Longbows, empty = old maths); dungeons.gd calls `raids.on_run_failed` when a run ends without the boss; minimap blinks raiders (and, with Lookouts, the cave during the countdown). New `tests/test_raids.gd` 42/42. `tests/raid_sim.gd` (balance_sim town + 6 soldiers by the Keep, a party wiped in Hollow Crypt): 3 raiders (bone caller + 2 skeletons) out at 8.1 s, target the House nearest the cave (#10, 40 HP); defended: first hit 19.9 s, House down to 36/40, all 3 raiders killed, 0 soldiers lost; `--no-defence`: House destroyed at 68.4 s, raiders walked home. All 20 old suites same counts (test_dungeon 155 and test_save 59 include failed runs: unaffected), sims identical.
- Step 7 (art) done, commit 2727a64. In `tools/make_sprites.py`: `BIOMES` (11 biomes: ground_1..5, liquid_0/1, shore_0..15, rock_1/2, decor_1..3 under `terrain/<biome>/`), map objects (`objects/<type>_0/_1/_w.png`), `buildings/research.png` + flash, toolbar icon `icons/research.png`, 6 tech icons `icons/tech_*.png`, building flashes `buildings/<id>_w.png`. 315 new PNGs; palette check PASS; every older PNG byte-identical. `data/biomes.json` (12 biomes, minimap colours; Meadow's are the old constants). terrain_view draws the biome (Meadow path unchanged) + a 1 px dark edge around obstacle blocks; minimap uses biome colours.
- Step 8 (map objects) done, same commit. `scripts/map_objects.gd`, `data/objects.json` (rock 20 HP +5 Stone, crate 10 HP +8 Wood, barrel 6 HP +5 Gold, door 40 HP). army.gd: right click falls back to "neutral" units (objects), town HP bars hide for still units at full HP. Only the object types a map uses are registered (Meadow: none, so test_army's "every unit 6-15 HP" check still passes; it failed once when all 4 types were registered on every map).
- Step 9 (20 maps) done, commits 2727a64 + d4e19da. `tools/make_maps.py` writes maps 2-20 and checks them (Keep fits + 17 tiles from every cave, objects on free tiles, every cave reachable with objects broken, nearest cave reachable without, nearest cave has the easy waves). It hands the easiest waves + reward to the cave nearest the start (the first map_sim run failed 10 maps where a [4,5,5] cave was nearest). Glacier Teeth's door first stood beside its wall; now the north-east cave is fenced in and only reachable through the door (checked by flood fill). New `tests/test_maps.gd` 38/38; `tests/map_sim.gd` (auto builder) PASS on all 20 (table in the final write-up).
- Step 10 (Research) done, commit ae50b69. `scripts/research.gd`, `scripts/research_panel.gd`, `data/techs.json`, Research in buildings.json (`unique`); economy `unique` check + `rate_mult` (empty = old maths); barracks `speed` (1.0 = old maths); toolbar `compact` (gaps 2 -> 0 only while more than 10 buttons show: after the Keep, so the normal game row now has no gaps between buttons). Esc closes the panel first. New `tests/test_research.gd` 53/53. raid_sim with `--techs=masonry,repair_crews`: defended House took 4 of 50 HP (8%, vs 4 of 40 = 10% without) and was back to full at 33.7 s (vs 37.6 s); undefended it fell at 77.4 s (vs 68.4 s). All 20 old suites same counts, Meadow balance_sim and dungeon_sim identical.
- Step 11 (map picker + save v2) done. Pause menu: "New game" button (between Load autosave and Settings) -> map picker page; the Keep fell page's New game opens it too (Start needs one click there, two from the menu). `MapCatalog.preview_image`. `SaveGame.VERSION = 2`, `_upgrade` 1 -> 2, `check_state` also refuses an unknown map. New `tests/test_save_v2.gd` 41/41. **Old check changed by design, NOT edited (needs Jamie's OK): `tests/test_save.gd:178-179` "file is JSON with game name and version 1" now fails (the file says 2), so test_save shows 58/59.** test_menu 60/60 with the extra button.
- Step 12 (full run, exports, smoke tests, screenshots) done.
  - Exe: Mono console export of this worktree, exit 0, `build/CornerKingdoms.exe` 110,497,528 bytes (SHA-256 starts `F4CF73DA6F1BA954`). From `%TEMP%\ck_exe_test_raids` with `--quit-after 600`: exit code 0, stderr empty. (The first export logged one engine error, "Couldn't find ... window_pos": a missing key was read with a null default. Fixed with `has_section_key`, then re-exported.) Log: `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`, `catalog: loaded 12 building types ... barracks, research`, `map: Green Meadow (Meadow, 3 caves)`, `dungeons: loaded 3 dungeons ...`.
  - Exe window drag (`tests/exe_drag_check.ps1`, real Windows mouse on the grip of the exported exe): window 1664,776 -> 1364,576 (GetWindowRect, moved -300,-200); the game saved `window_pos=Vector2i(1364, 576)`; Jamie's settings.cfg was backed up first and restored afterwards (hash identical).
  - Zip `build/CornerKingdoms_win64.zip`: exe + PLAY.txt (5 new lines: grip, New game, building HP + raids, map objects, Research). 38,629,903 bytes, SHA-256 starts `612F9011D1537D74`; the exe inside matches.
  - Web: `--export-release "Web"` exit 0 (pck 983,724 bytes). Local server 127.0.0.1:8781, in-app browser: Godot 4.7.2, WebGL 2.0 Compatibility, single-threaded, window/catalog/map/dungeons lines. The first load printed the known 4 "Attachment has zero size" warnings (pane opening); the reload printed none and no errors. Clicked: Keep placed; no grip, no pin in the toolbar; Esc > New game > 6/20 Ashfall Caldera > Start twice -> `map: Ashfall Caldera (Ash fields, 4 caves)`, volcanic ground; Settings shows no Always on top, no Window row, no Size. NOT copied to the Vercel site repo.
  - Screenshots (1x, `tests/biome_shot.gd`): `screenshots/biome_forest/tundra/desert/swamp/volcanic/mountain/coast/badlands/autumn/heath/saltflat.png`, `objects_door.png`, `research_panel.png`, `raid.png`, `map_picker.png`, `keep_fell.png`, `maps_overview.png` (all 20 maps, 3 px per tile). The first Research panel shot showed the right-hand column floating between rows; fixed (CenterContainer per row) and re-shot.

### Numbers
| Building | HP | | Building | HP |
|---|---|---|---|---|
| House | 40 | | Market | 50 |
| Farm | 30 | | Manor | 70 |
| Storehouse | 30 | | Keep | 150 |
| Woodcutter | 20 | | Barracks | 60 |
| Quarry | 50 | | Research | 50 |

Road, Pond: no HP (never targeted, can't be destroyed). Regen: +1 HP every 2 s after 8 s without an enemy hit. Raids: 8 s after a failed run, 3 raiders (the dungeon's skeleton / bone caller at its current level, times difficulty), notice range 2 tiles, they give up a chase 3 tiles past their aggro range.

| # | Map | Biome | Caves | Objects |
|---|---|---|---|---|
| 1 | Green Meadow | meadow | 3 | - |
| 2 | Whispering Woods | forest | 3 | 2 crates, barrel |
| 3 | Frostmere | tundra | 2 | 3 rocks |
| 4 | Sunscar Dunes | desert | 3 | 3 barrels |
| 5 | Mirefen | swamp | 2 | 2 crates, barrel |
| 6 | Ashfall Caldera | volcanic | 4 | 3 rocks, barrel |
| 7 | Greycrag Pass | mountain | 3 | door (gates the east), rock (second pass), crate |
| 8 | Saltwind Isles | coast | 3 | 2 crates, barrel |
| 9 | Redrock Mesas | badlands | 3 | 2 rocks, barrel |
| 10 | Amberleaf Vale | autumn | 3 | 2 crates |
| 11 | Heatherdown | heath | 3 | - |
| 12 | Whitepan Flats | saltflat | 5 | 3 barrels |
| 13 | Deepbark Hollow | forest | 4 | 2 crates, rock |
| 14 | Glacier Teeth | tundra | 2 | 2 rocks, door (fences the NE cave) |
| 15 | Glasswind Wastes | desert | 3 | 2 barrels, crate |
| 16 | Blackwater Bog | swamp | 3 | rock, crate |
| 17 | Cinder Steps | volcanic | 3 | 2 rocks, barrel |
| 18 | Highwatch Ridge | mountain | 3 | door + rock (the two passes north) |
| 19 | Gullrock Bay | coast | 4 | 2 barrels, crate |
| 20 | Dustbowl Canyons | badlands | 3 | 2 rocks (half-block a gap), 2 barrels |

| Tech | Needs | Cost | Time | Effect |
|---|---|---|---|---|
| Masonry | - | 30W 30S | 45 s | building max HP x1.25 (existing ones gain the difference) |
| Repair Crews | Masonry | 20W 20S 10G | 40 s | regen every 1 s instead of 2 |
| Lookouts | - | 25W 10G | 30 s | warning as soon as a run fails + the cave blinks on the minimap during the 8 s |
| Better Farms | - | 20F 20W 10S | 40 s | Food production x1.2 |
| Drill Yard | - | 30W 20S | 45 s | training x1.25 speed (a 10 s party in 8 s) |
| Longbows | Drill Yard | 20W 20G | 50 s | Archers +1 range (4.5 -> 5.5), town and every dungeon |

### Tests (final run, Godot 4.7.2, 2026-11-30)
| Suite | Baseline | Now |
|---|---|---|
| test_grid_model | 33 | 33 |
| test_economy | 81 | 81 |
| test_walkers | 14 | 14 |
| test_settings | 19 | 19 |
| test_scene | 37 | 37 |
| test_menu | 60 | 60 |
| test_camera | 44 | 44 |
| test_influence | 48 | 48 |
| test_army | 65 | 65 |
| test_caves | 29 | 29 |
| test_sfx | 158 | 158 |
| test_touch | 16 | 16 |
| test_dungeon | 155 | 155 |
| test_save | 59 | **58/59**: lines 178-179 expect "version 1", the file now says 2 (by design; not edited, waiting for Jamie) |
| test_difficulty | 49 | 49 |
| test_pin | 38 | 38 |
| test_nav | 16 | 16 |
| test_live_production (5 s) | 15 | 15 |
| balance_sim | PASS | PASS, table identical |
| dungeon_sim | PASS | PASS, table identical |
| test_window (new) | - | 52 |
| test_building_hp (new) | - | 45 |
| test_raids (new) | - | 42 |
| test_maps (new) | - | 38 |
| test_research (new) | - | 53 |
| test_save_v2 (new) | - | 41 |
| map_sim (new) | - | PASS on all 20 maps |
| raid_sim (new) | - | PASS |
| window_move_check (windowed, new) | - | 10/10 in "os" and "manual" mode, real mouse |
| palette check | PASS | PASS (older PNGs byte-identical; the 25 older WAVs byte-identical) |

map_sim (auto builder, starting resources, limit 8:00): army of 6 ready at 3:57 on every map. First cave cleared at: meadow 4:26, whispering_woods 4:23, frostmere 4:29, sunscar_dunes 4:30, mirefen 4:24, ashfall_caldera 4:22, greycrag_pass 4:24, saltwind_isles 4:21, redrock_mesas 4:25, amberleaf_vale 4:20, heatherdown 4:25, whitepan_flats 4:20, deepbark_hollow 4:21, glacier_teeth 4:25, glasswind_wastes 4:23, blackwater_bog 4:20, cinder_steps 4:24, highwatch_ridge 4:25, gullrock_bay 4:26, dustbowl_canyons 4:28. Soldiers lost: 0-3 of 6.

### Changes to old behaviour (each one listed)
1. Toolbar: after the Keep there are 11 building buttons, so the 2 px gaps between buttons drop to 0. Before the Keep, and with 10 or fewer buttons, it looks as before.
2. Toolbar status row: a grip button left of the pin (desktop only); the status text is 10 px narrower (223 -> 213 px; the widest hint is 167 px).
3. Pause menu: "New game" button between Load autosave and Settings. Settings page: "Window [Reset]" row (desktop only).
4. Esc order: an open Research panel closes first.
5. A failed dungeon run (wipe, or leaving before the boss) now sends a revenge raid 8 s later.
6. Saves are version 2 (version 1 files still load, as Meadow).
7. `GridModel.remove_at(cell, extra := {})`, `army.order_at` falls back to neutral units, town HP bars hide still units at full HP, `army.attack_range` adds `range_bonus` (empty = same maths), `economy.rate_mult` / `barracks.speed` (1.0 = same maths), `caves.setup(..., cave_list)`, `dungeon.setup(..., cave_id)`, `WindowSizer.apply(..., saved)`. All are optional; the defaults give the old results (sims identical).

### Unresolved / not done (Raids + biomes chat)
1. Not hand-played by a person: everything was driven by tests, sims, a real-mouse script and clicks in the in-app browser. Raids, research and map objects have not been played through by hand in the exe; the new sounds haven't been listened to.
2. test_save stays at 58/59 until Jamie OKs changing its "version 1" check to 2.
3. `data/map.json` and the cave list in `data/caves.json` are now unused (Meadow lives in `data/maps/meadow.json`). They stay until Jamie says they can go.
4. Review items 1-17 (Step 2 above) are NOT fixed. #1 (villagers keep avoiding a destroyed building's tiles until reload) shows more now that buildings get destroyed.
5. map_sim times vary by a few seconds / 1-2 soldiers between runs (the first 2 frames of each new game run with real frame times before the sim takes over). Every run so far passed with a wide margin (latest 4:20-4:30 vs the 8:00 limit).
6. Raiders only target buildings; they don't attack villagers, and soldiers inside dungeons can't defend the town. If only Road/Pond are left, a raid climbs out and goes straight back down.
7. Explosive barrels: not built (optional). Map objects use one art set on every biome.
8. Window: the clamp keeps the window inside a usable screen area. A monitor unplugged WHILE the game runs is only handled at the next drag, Size change or start. Second monitors were tested with fake screen lists only (one real monitor here).
9. The Research panel doesn't pause the game; research time does pause with the pause menu.
10. Web: in-app browser (Chromium) only; no phone, no Safari. The web build is NOT on Vercel.
11. Older notes still open: "N resources still in use" exit warnings in some suites; HP text overlap at 1x; a fresh-worktree `--import` can segfault on WAVs; test_scene and test_live_production read Jamie's real settings.cfg.

### Hand-test checklist (Jamie)
1. PowerShell: `& "C:\Users\jamie\Documents\Corner Kingdoms\.claude\worktrees\corner-kingdoms-features-f6e38e\build\CornerKingdoms.exe"`
2. **Move the window**: at the bottom right, left of the gold pin, there are six dots. Hold the left mouse button on them and drag: the window follows. Let go. Drag it half off the screen and let go: it jumps back fully on screen. Exit (Esc > Exit) and start it again: it opens where you left it. Esc > Settings > Window: Reset puts it back in the corner.
3. **New game**: Esc > New game. Click > a few times: each map shows a small picture, its name, biome and cave count. Pick "Frostmere" and click Start twice: a snowy map.
4. **Research**: place the Keep, then build a House, a Storehouse + Woodcutter, a Farm and a Quarry. When you have 40 Wood and 20 Stone, click the last toolbar button (blue dome) and build the Research. Click the Research building: the panel opens. Click Start on Masonry (30W 30S): the bar fills in 45 s and the status line says "Masonry researched!". Esc closes the panel.
5. **Raid**: build a Barracks, train a Melee party and clear the nearest cave (right click the enemies). Right click the cleared cave to send the party down, then let them die (or press L to leave before the boss). About 8 s later: "3 skeletons climb out of ...!", a horn, and blinking marks on the minimap. They walk to your nearest building; it flashes and gets an HP bar. Train soldiers and right click the skeletons to defend. After the fight the building slowly heals.
6. **Map objects**: Esc > New game > Greycrag Pass. A wooden door sits in the cliff line east of the town. Select soldiers and right click the door: they break it ("Old Door broken!") and the pass opens.
7. **Keep fell** (optional): let a raid destroy everything. When the Keep falls, the "Your Keep fell" page offers Load / New game.
8. **Browser version** (local, not Vercel): `python -m http.server 8790 --bind 127.0.0.1 --directory "C:\Users\jamie\Documents\Corner Kingdoms\.claude\worktrees\corner-kingdoms-features-f6e38e\build\web"`, then open http://127.0.0.1:8790 and try New game; there is no grip or pin there. Ctrl+C stops the server.

### Next session plan (PLAN ONLY, not built)
**A. Tech tree to 12 techs (tier 2 needs 2 tier-1 techs)**
- Tier 1 (built): Masonry, Repair Crews, Lookouts, Better Farms, Drill Yard, Longbows.
- Tier 2 (each needs 2 tier-1 techs): Stone Walls (Masonry + Repair Crews: unlocks the Wall + Gate buildings), Watchtowers (Lookouts + Longbows: a 1x1 tower that shoots raiders, range 5), Granary (Better Farms + Masonry: Food upkeep -20%), Veterans (Drill Yard + Longbows: soldiers +2 max HP), Field Medics (Repair Crews + Drill Yard: soldiers heal twice as fast out of combat), Delving (Lookouts + Drill Yard: dungeon rewards +25%).
- Data: `needs` lists already work; add a `tier` per tech. Files: `data/techs.json`, `scripts/research.gd` (new effect keys: unlock_building, soldier_hp_bonus, heal_mult, dungeon_reward_mult, food_upkeep_mult), `economy.gd`, `army.gd`, `dungeon.gd`, `tools/make_sprites.py` (6 icons + tower art), `tests/test_research.gd` (+ tier tests).
- Tech tree screen (256 px): either two tabs "Tier 1" / "Tier 2" (6 rows each, same row layout as now), or a grid of 24x24 icon tiles (3 rows x 4) with 1 px lines from each tier-2 tile to its two needs. The hovered tile's name / cost / time / effect shows in a 3-line box under the grid, with the Start button bottom right. It must fit 212 x 190 px above the toolbar. Tests like test_research: fits, every tile clickable, locked tiles say what they need.

**B. Walls + gates** (the "Save + difficulty chat" plan, now that building HP exists)
- Wall 1x1 (2 Stone, HP 60, autotile like roads), Gate 1x1 (4 Stone + 2 Wood, HP 80), unlocked by Stone Walls.
- Walls are solid for everyone; gates are walkable for soldiers and villagers but solid for enemies, so army.gd gets a per-side nav grid (the enemy grid treats gates as solid; raiders use it). Sealed-in raiders attack the nearest wall/gate on their path (lowest HP first) and re-path when it breaks (rebuild_nav_full). Repair = the existing building regen, or 1 Stone per 10 HP (decide with Jamie).
- Files: `data/buildings.json`, `army.gd` (enemy grid, wall targets), `raids.gd` (target rule with walls), `grid_view.gd` (autotile + HP bars), `walkers.gd` (gates; fix review #1 first), `tools/make_sprites.py` (wall/gate tiles + icons), toolbar (13 buttons: compact mode, then pages with arrows, so review #10's test needs fixing first, with Jamie's OK). Building HP is already saved, so `save_game.gd` needs nothing new.
- Tests: `tests/test_walls.gd` (soldiers pass gates, raiders don't, sealed raiders break walls, a broken wall re-opens paths, regen, save/load), and raid_sim with walls.

## Review + cleanup chat (2026-11-30, cloud)
Goal: a sceptical second look at the Raids + biomes work (read as if a stranger wrote it), fix only what Jamie approves, delete unused files he approves. Cloud session (Linux container, repo cloned from GitHub), branch `claude/raids-biomes-review-teiqw2` from `main` 3e1361f. Nothing merged; Jamie merges the PR.

### Step 1: setup (cloud)
- Tools: Python 3 + Pillow 13.0.0 present; xvfb-run present; **Godot NOT installed** (asked Jamie before downloading). No `.codemap/`, no `codemap`: used grep.
- Palette check `python3 tools/make_sprites.py`: **PASS**, but `git status` was NOT clean afterwards: all 510 PNGs + `tools/sprite_hashes.json` were rewritten. Every one of the 510 has **identical pixels** (decoded and compared to HEAD); only the PNG compression bytes differ (Pillow 13 / zlib 1.3 here vs Jamie's PC). Restored with `git checkout`. Linux note: the "byte-identical" rule can't be checked in this cloud; pixel-identical can (see N10).
- Suites: not run yet (no Godot). Baseline to be recorded after the download, before any code change.

### Step 2: review list (written BEFORE any code change)
Severity: high = players will hit it; medium = real bug in rarer cases; low = edge case / performance / test gap; nit = style.
Status: confirmed / partly / wrong / new. Line numbers are for `main` 3e1361f.

Known issues (pre-existing code):
1. **confirmed, high** `scripts/walkers.gd:55-61` `_rebuild_grid()` sets the same region and calls `astar.update()`, which does nothing when the region is unchanged, and the loop never sets a tile back to walkable. So villagers keep avoiding the tiles of a demolished OR raid-destroyed building until reload. army.gd already works around the same trap (`rebuild_nav_full`, comment at army.gd:189). See also N1.
2. **confirmed, nit (dead code)** `scripts/grid_model.gd:140-145` `clear()`: no caller anywhere (grep). If used it would emit `building_removed` while `_cells` still holds the tiles, leave terrain, and not reset `_next_id`. Delete (deletion list).
3. **confirmed, medium** `scripts/save_game.gd:66-68` the old save is removed before the temp file is renamed in; if the rename fails (file locked by antivirus, disk full) there is no save at all, and `read()` doesn't look at the `.tmp`.
4. **confirmed, low (performance)** `scripts/army.gd:263` `claimed_by()` loops over every unit, and is called for every candidate tile in `_approach_tile()` (army.gd:989) and the new `building_approach_tile()` (army.gd:900), every 0.4 s per attacker. Fine at today's 6-15 units.
5. **confirmed, low (performance)** `scripts/army.gd:147,178` every building placed (each Road tile of a drag) re-runs the full 48x40 walkable scan (each tile calls `model.get_building()`, a dictionary copy) and every leash grid.
6. **confirmed, nit** `scripts/army.gd:1190,1217` units copied + sorted twice per frame (body pass and `draw_bars`).
7. **confirmed but harmless, nit** `scripts/army.gd:520` `kill()` doesn't clear `hover_uid` or drop arrows aimed at the dead unit (`remove_unit()` at 533 does). Arrows fly on to the last aim point and vanish without damage; uids are never reused, so a stale hover id matches nothing. Only the two paths disagree.
8. **confirmed, low (performance)** `get_all_buildings()` deep-copies every building: `economy.gd:75,82,105,246`, `territory.gd:50,64`, `grid_view.gd:335`, `walkers.gd:131`, new `raids.gd:109`. Several times per frame; grows with town size.
9. **partly, nit** `caves.gd`, `terrain_view.gd`, `walkers.gd:38`, `dungeons.gd` (and the new toolbar grip) call `load()` themselves. Godot's `load()` already caches resources, so there's no duplicate memory or speed cost; it's only inconsistency with `tex_cache.gd`. Not worth a change.
10. **confirmed, low (blocks walls/gates)** `tests/test_scene.gd:150` uses `tb._buttons[tb.per_page]` (a raw index) instead of the first button of page 2. Worked out: toolbar inner width 248 px, so a paged toolbar has `per_page` = 9, and raw index 9 is the Keep (hidden after it is built). With 12 visible buttons (walls/gates) the check fails although paging works. Today it never runs at all, see N3.
11. **wrong (only stale comments)** `scripts/minimap.gd` uses `model.width/height` everywhere; only its header comment (line 2) says 48 x 40. `scripts/camera_rig.gd:21` `map_size` default is overwritten by `setup()` from main and dungeons. No single-map bug left; the comments could say "the map".
12. **partly, low** `scripts/army.gd:431` `load_state()` accepts a unit of any `kind`; an unknown kind keeps its saved HP but gets default damage 1 / range 1.5 / speed 20. More relevant now: raider kinds like `skeleton@2` exist only through `raids.defs` in the same save. `check_state` doesn't check kinds.
13. **partly, low** `scripts/dungeon.gd:97` each dungeon army loads its own units.json. The new code handles the only run-time changes (difficulty and Longbows' `range_bonus` are copied to existing worlds and to worlds made later, dungeons.gd:84-85; checked). Still a trap for future techs (Veterans, Field Medics).
14. **confirmed, medium** `scripts/save_game.gd:120` `check_state()` checks shapes shallowly. Loading reloads the scene first (main.gd:684), so a bad value that errors inside `apply_save()` (e.g. a non-array Barracks queue at main.gd:642) leaves a half-built new game, not the old one. The v2 data is even shallower: see N2.
15. **confirmed, nit** `scripts/touch_input.gd:53` calls grid_view's private `_over_ui()`.
16. **confirmed, low** `scripts/main.gd:343` only the Barracks row closes when its building goes. The Research panel doesn't need it (it shows "Build a Research first" / stalled), so no current bug.
17. **confirmed (settings), rest unverified** test_scene and test_live_production don't set `SettingsStore.default_path`, so they read the real settings.cfg (in the cloud there is none: defaults). Exit warnings / HP text overlap at 1x: need Godot to check.

Unresolved list from the Raids + biomes chat:
- U1. **confirmed, can't do in the cloud**: nothing hand-played; the 5 new sounds never listened to. On Jamie's PC list.
- U2. **confirmed** `tests/test_save.gd:177-178` expects version 1; saves are version 2. Proposal: compare with `SaveGame.VERSION` (same count, won't break again at v3). Needs Jamie's OK.
- U3. **confirmed, low** `tests/map_sim.gd:86` uses `new_main()` (test_base.gd:96 waits 2 real frames) before turning processing off, so economy, caves, army and research run 2 frames on real frame times. Cheap fix: start main with processing disabled before it enters the tree.
- U4. **confirmed (design)** `scripts/raids.gd:140` with only Road/Pond left the target is 0, so the raid climbs out (horn + "3 skeletons climb out") and turns straight back. Raiders never attack villagers (walkers aren't army units). Soldiers inside a dungeon can't defend. See N7.
- U5. **confirmed** nothing reacts to a monitor being unplugged while running (Godot gives no screen-change signal here); Windows itself usually moves such windows. Also see N4.
- U6. **checked, sensible** the Research panel is like the Barracks row: non-modal, blocks map clicks under it, closes on Esc and when the view switches to a dungeon (main.gd `_process`). Research time stops in the pause menu. No change suggested.
- U7. **confirmed, can't do in the cloud** (no phone / Safari / Vercel here).
- U8. **confirmed** explosive barrels not built; one object art set for all biomes. Optional; no change suggested now.

New problems found in this review:
- N1. **new, medium** `scripts/walkers.gd:41-42` villager paths only rebuild on building placed/removed, not when a map object breaks (`map_objects.gd:85-89` clears terrain and rebuilds only the army's nav). Villagers keep walking around a broken rock/door for the rest of the game (with #1, even after the next rebuild).
- N2. **new, medium** save v2 inner data isn't checked: `building_hp` values (`building_hp.gd:147` `var v: Array = d[k]` errors on a non-array), `raids.pending` entries / `raids.defs` values, `research.done` / `current`, `objects` entries. A hand-edited or cut-off file passes `check_state` and then breaks mid-load (see #14).
- N3. **new, low (test gap)** the Research building made 11 buttons, so the toolbar uses compact mode (no gaps, 1 page). The paging part of test_scene (lines 146-150) is skipped (`page_count() > 1` is false), so the "> arrow shows the next page" claim isn't tested any more. (Compact-mode maths itself checked: 12 x 20 px = 240 <= 248 px inner width; correct, no overflow.)
- N4. **new, low** `scripts/window_sizer.gd:114-120` `apply()` chooses the scale from the screen the window is on at start (usually the main one), then moves it to the saved position's screen. On a smaller second monitor a 4x window can be taller than that screen and spill off (the clamp only keeps the top-left in). The clamp maths for one window/one screen is correct (checked by hand against test_window lines 55-72).
- N5. **new, low (test honesty)** `tests/test_window.gd:106` "Size change keeps a dragged position" can't fail headless: `apply()` returns early and `can_move()` is false, so `window_pos` simply never changes.
- N6. **new, nit** `scripts/army.gd` `_think_raider` (about line 877): a raider that reaches hitting range mid-path stops on its current tile without the `claimed_by` check `_engage` uses (army.gd ~1000), so two raiders can stand on one tile.
- N7. **new, design, low** a raid's target is fixed when it climbs out; demolishing that building (50% refund) sends the whole raid home at once, an easy dodge. Re-targeting would change raid behaviour (raid_sim), so it's a design call for a later chat, not a fix here.
- N8. **new, low, unverified** a leaving raider is only removed within 1 tile of its cave mouth (`army.gd:860-863`); if that spot becomes unreachable (e.g. buildings around the mouth) it retries forever and the raid never ends. Needs a test run to confirm it can happen with the building rules.
- N9. **new, low** `scripts/map_objects.gd:66,127` an object finds its unit by the uid given at spawn; after loading, the army's units are replaced and the link only holds because objects are always spawned first in the same order. Safer: find the unit by its `object` field.
- N10. **new, low (tooling)** PNG bytes depend on the Pillow/zlib version (see Step 1). A pixel compare (decode both, compare RGBA) in `make_sprites.py` would make the "older art unchanged" check work on any machine.
- N11. **new, nit (old code)** `scripts/terrain_view.gd:17-18` two fallback colours (`3d5a3a`, `36523a`) are not in the 32-colour palette; only drawn if a grass PNG is missing.
Checked and fine: save v2 load order (research before building HP, raider stats before the army, objects after it, main.gd:633-645); Research effects after load incl. dungeon worlds made later; raider kinds re-registered before units load; raids paused with the game; `remove_at(..., extra)` keeps the old default; economy `unique` + `rate_mult`; barracks `speed`; colours in data/biomes.json are all in the palette.

Proposed fix order (if approved): #1 + N1 (villager paths), #3 (atomic save), #14 + N2 (save checks), U3 (map_sim), #10 + N3 (paging test, needs OK to change an old check), then small ones (#7, #12, #15, N4-N6, N9) and performance (#4, #5, #6, #8).

### Step 3: Jamie's answers (one batch)
- Download Godot 4.7.2 Linux (SHA-512 checked): yes.
- Fix: all four groups. Visible bugs (#1 + N1, #3, #14 + N2), test fixes (U3, N5, N3), small cleanups (#7, #12, #15, N4, N6, N9), speed-ups (#4, #5, #6, #8).
- Delete: data/map.json, the caves list in data/caves.json (+ caves.gd fallback + comments), grid_model `clear()`, CHECKPOINT.md (at the end).
- Old test checks: test_save version check -> `SaveGame.VERSION`; test_scene paging check -> first button of page 2.
- Not in scope (design calls for later): N7 raid re-targeting, N8 (only if a test shows it can happen), N10/N11, U4-U8.

### Step 1b: Linux baseline (Godot 4.7.2-stable linux.x86_64, SHA-512 checked, before any code change)
`--import` exit 0 first try (no WAV crash), `git status` clean afterwards. Every suite matches the Windows baseline: grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 58/59 (version check, U2), difficulty 49, pin 38, nav 16, live_production (5 s) 15, window 52, building_hp 45, raids 42, maps 38, research 53, save_v2 41. balance_sim, dungeon_sim, map_sim, raid_sim PASS. Exit warnings ("N ObjectDB instances leaked", "N resources still in use") appear in 15 logs, as on Windows (#17).
U3 confirmed: a second unchanged map_sim run differed on 2 of 20 maps (sunscar_dunes 4:25/2 lost -> 4:27/1; redrock_mesas 4:25 -> 4:23). balance_sim and dungeon_sim were identical on both runs (kept as the reference tables).
Decision: new checks go in a NEW suite `tests/test_review.gd`, so every old suite keeps its exact count (only test_save's one check is changed, and test_scene's check 150 keeps its count).

### Step 4: fixes (each: new check in tests/test_review.gd seen failing on the old code first, then all suites re-run)
- #1 + N1 villager paths, commit fe0202c: walkers.gd opens every tile before re-marking solids; GridModel has a new `terrain_changed` signal (set_terrain only emits on a real change) that walkers listens to. 4 new checks failed on the old code (walkable after demolish, straight path, cleared terrain, Greycrag door).
- #3 atomic save, commit 37e608c: old save -> `.bak`, temp -> save, drop `.bak`; failed rename puts the old save back; `read()`/`exists()` accept a lone `.bak`. Test hook `SaveGame.fail_next_rename`. Proof on old code: the old logic + only the hook -> 4 checks failed (old save gone, no recovery).
- #14 + N2 + #12 save checks, commit 140569f: `check_state` also checks queues, stock, building HP, raids, research, objects, projectiles; `army.load_state` skips units of an unknown type (warning). 14 checks failed on the old code; no real save in any suite lost a unit (only the test's fake "dragon").
- U3 / N3 / #10 / U2 tests, commit beea502: map_sim gives one table on 3 runs (was 2 of 20 maps different between runs); test_scene paging check fixed (still 37); test_save 58/59 -> 59/59; new 12-button paging test.
- #7, #15, N4, N5, N9, commit (this one): `kill()` clears `hover_uid` (arrows keep flying, harmless, comment says why); `over_ui()` public on grid_view + dungeon_view (touch uses it); `WindowSizer.placement()` fits the scale to the screen a saved position lands on, `apply()` uses it; test_window:106 now checks real maths (count still 52); map objects re-find their units by the `object` field after a load. #7, #15, N9 checks failed on the old code; N4's test can't load on the old code (new function).
- **N6 held back (needs Jamie's OK)**: the fix (a raider in range mid-path only stops on a tile nobody else claims) worked (its check failed on the old code, passed after) but changed raid_sim: defended House took 8 of 40 HP instead of 4, fight over at 45.6 s instead of 37.6 s (still PASS). That's a balance change, so it was reverted; raid_sim is identical to the baseline again. The patch is 7 lines in `_think_raider` (copy the `claimed_by` test from `_engage`).
- Speed-ups #4 #5 #6 #8, commit (this one): `army.claims_except()` built once per tile search (`_approach_tile`, `building_approach_tile`); a placed building marks only its own tiles solid (town + leash grids) instead of a full rescan; `draw_bars` reuses `_draw`'s sorted list; `GridModel.buildings_view()` (no copy, read-only by contract) for economy, territory and grid_view drawing. Equivalence checks in test_review (#5 seen failing when the new code was broken on purpose). Every sim output identical (balance, dungeon, raid_sim, map_sim table); map_sim run time 58 s -> 29 s.

### Step 5: deletions (approved by Jamie)
`git rm data/map.json`; the `"caves"` list removed from data/caves.json (kept enemy, wave_delay, keep_clearance); caves.gd takes the cave list only from the map (no fallback; `cave_list: Array = []`); header comments updated in caves.gd + terrain_view.gd; the stale mentions in data/maps/meadow.json "info" and tools/make_maps.py fixed; `GridModel.clear()` deleted. grep: no code or data mentions data/map.json or the caves.json list any more (only PROGRESS history). `python3 tools/make_maps.py --check` OK on all 20 maps, files unchanged. All suites same counts, sims identical. CHECKPOINT.md goes last (after PROGRESS is final).

### Tests (final run, Linux, Godot 4.7.2, 2026-11-30)
| Suite | Baseline | Now |
|---|---|---|
| test_grid_model | 33 | 33 |
| test_economy | 81 | 81 |
| test_walkers | 14 | 14 |
| test_settings | 19 | 19 |
| test_scene | 37 | 37 (paging check fixed, #10) |
| test_menu | 60 | 60 |
| test_camera | 44 | 44 |
| test_influence | 48 | 48 |
| test_army | 65 | 65 |
| test_caves | 29 | 29 |
| test_sfx | 158 | 158 |
| test_touch | 16 | 16 |
| test_dungeon | 155 | 155 |
| test_save | 58/59 | **59/59** (version check now `SaveGame.VERSION`, U2, approved) |
| test_difficulty | 49 | 49 |
| test_pin | 38 | 38 |
| test_nav | 16 | 16 |
| test_live_production (5 s) | 15 | 15 |
| test_window | 52 | 52 (check 106 now tests real maths, N5) |
| test_building_hp | 45 | 45 |
| test_raids | 42 | 42 |
| test_maps | 38 | 38 |
| test_research | 53 | 53 |
| test_save_v2 | 41 | 41 |
| test_review (new) | - | 46 (incl. N6) |
| balance_sim | PASS | PASS, table identical |
| dungeon_sim | PASS | PASS, table identical |
| map_sim | PASS (2 of 20 rows changed between runs) | PASS, same table every run; 58 s -> 29 s |
| raid_sim | PASS | PASS; identical until N6, which changed it on purpose (Step 6) |
| palette check | PASS | PASS (pixels identical; PNG bytes differ only with this cloud's Pillow, not committed) |

### Changes to old behaviour (each one)
1. Villagers now walk over tiles freed by a demolished/destroyed building or a broken map object (before: avoided until reload).
2. Saving goes through `<save>.bak`; a lone `.bak` (crash mid-save) is loaded like the save.
3. Broken save files are refused in more cases ("Save file is broken"); a saved unit of an unknown type is left out (warning in the log).
4. `GridModel.set_terrain` only emits/changes on a real change and has a new `terrain_changed` signal; `GridModel.clear()` is gone; `buildings_view()` added.
5. `grid_view._over_ui` / `dungeon_view._over_ui` renamed `over_ui` (public).
6. A dragged window on a smaller second monitor gets a size that fits that monitor.
7. data/map.json and the caves list in data/caves.json are gone.

### Unresolved / not done
1. (done) N6 applied after Jamie's OK, see Step 6.
2. N7 raid re-targeting / demolish dodge, U4 (raid with only Road/Pond left turns straight round; raiders ignore villagers; dungeon soldiers can't defend): design calls for a later chat.
3. N8 a leaving raider could loop forever if its cave mouth is walled off: not shown to happen; needs a test with the building rules.
4. N10 PNG bytes depend on the Pillow version (a pixel compare in make_sprites.py would fix it); N11 two off-palette fallback colours in terrain_view.gd (only if a PNG is missing).
5. U5 monitor unplugged while running; U7 phone/Safari/Vercel; U8 explosive barrels, per-biome object art: unchanged.
6. #9 (texture loads), #11 (stale "48 x 40" comments), #13 (per-world units.json copies), #16, #17 exit warnings / HP text overlap at 1x: not changed (low value or not verifiable here).
7. Not done in the cloud: exe + zip export, exe smoke test, real-window drag checks, listening to sounds, hand play, web export (needs export templates). See the list below.

### To do on Jamie's PC (after merging the PR)
1. Get the merged main: `cd "C:\Users\jamie\Documents\Corner Kingdoms"; git checkout main; git pull`
2. Re-import: `& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import` (run it again if it crashes on WAVs).
3. Re-export the exe (Mono console command from "Windows export"): `& (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine.Mono_*\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe").FullName --headless --path "C:\Users\jamie\Documents\Corner Kingdoms" --export-release "Windows Desktop" build/CornerKingdoms.exe`
4. Smoke test: `New-Item -ItemType Directory -Force "$env:TEMP\ck_exe_test_review" | Out-Null; Copy-Item build\CornerKingdoms.exe "$env:TEMP\ck_exe_test_review\"; & "$env:TEMP\ck_exe_test_review\CornerKingdoms.exe" --quit-after 600; $LASTEXITCODE` -> 0, and the log shows the `window:`, `catalog:` and `map:` lines.
5. Rebuild the zip (exe + PLAY.txt at the root): `Compress-Archive -Force -Path build\CornerKingdoms.exe, build\PLAY.txt -DestinationPath build\CornerKingdoms_win64.zip` (PLAY.txt needs no new lines for this chat).
6. Windowed checks: `tests/window_move_check.gd` with `tests/window_drag_driver.ps1`, and `tests/exe_drag_check.ps1` on the new exe.
7. Listen to the 5 new sounds in play: building_hit, building_collapse, raid_horn, object_break, research_done.
8. Hand test: demolish a House next to a road and watch a villager walk straight across its old tiles; on Greycrag Pass break the door and watch villagers use the pass; save twice (Esc > Save) and load.
9. Optional cleanup: `Remove-Item "$env:APPDATA\Godot\app_userdata\Corner Kingdoms\spike_probe.json"` (never touch savegame.json, autosave.json or settings.cfg).

### Step 6: N6 applied (Jamie: "apply raiders not sharing a tile") + merge
- `army.gd` `_think_raider`: a raider that comes into hitting range mid-path only stops on its tile if no other unit claims it (the same test `_engage` uses); otherwise it walks on to the free tile it picked. test_review N6 check failed without the fix, passes with it (46/46).
- raid_sim changed, as expected (balance change, approved): defended House lowest 36/40 -> 32/40 (4 -> 8 HP lost), fight over at 37.6 s -> 45.6 s, still 0 soldiers lost; **undefended (`--no-defence`) House destroyed at 68.4 s -> 42.4 s** (all 3 raiders now hit; before, a raider stuck on another's tile wasted swings). balance_sim, dungeon_sim and map_sim tables identical; every other suite the same count.
- Jamie asked to merge the PR into main.

### Step 7: merged + deployed (2026-11-30)
- Game PR #1 (review + cleanup, with N6) merged into `main` at Jamie's request: merge commit 47a55ed.
- **Web build deployed to Vercel** (Jamie: "deploy it to vercel"): https://corner-kingdoms-site.vercel.app/play now runs `main` 47a55ed.
  - How, without the 1.2 GB export templates: a web build = engine (`index.js`, `index.wasm`, worklets; the same Godot 4.7.2 single-threaded template output as last time) + game data `index.pck`. Only the pck was rebuilt: `godot --headless --path . --export-pack "Web" <folder>/index.pck` (986,260 bytes; works without templates), copied into the site's `public/game/`, and the `"index.pck"` size in `GODOT_CONFIG` inside `public/game/index.html` updated to match (it's only used for the loading bar). The engine files were left as they were.
  - Checked locally and on the live site in headless Chromium (WebGL 2): loads with no errors, log shows `catalog: loaded 12 building types ... research`, `map: Green Meadow`, `dungeons: loaded 3 dungeons`; a click placed the Keep; Esc menu has New game; no grip/pin. Not checked: real phones, Safari, sound.
  - Site PR #1 (web build) and site PR #2 (home page text: "20 maps, 12 biomes", "Defend your town", "Research" cards; tagline + description mention raids and maps) merged into the site's `main`; Vercel redeployed each in about a minute.
  - This pck-only route only works while the engine version stays 4.7.2. After a Godot upgrade, do a full `--export-release "Web"` (needs that version's web templates) as in "Web build + Vercel chat".
- `tests/test_review.gd.uid` committed (Godot made it during the export; every other test has its .uid in git).

## Settlements chat (2026-11-30, cloud)
Goal: several maps in one game. Clearing every cave on your newest city's map unlocks a **Settlement** on the next map in `data/maps/maps.json`. There you place a small **Outpost** instead of the Keep and build a second city. Cloud session (Linux, Godot 4.7.2-stable linux.x86_64, SHA-512 checked against the official SHA512-SUMS.txt), branch `claude/brave-bohr-bhq1ux` from `main` 9dbfa3d. Jamie's question "are biomes on Vercel?": yes. Before this chat the live `/game/index.pck` was byte-identical to the site repo copy (md5 e423cca8…) and contained `biomes.json` (game merge 47a55ed).

### Decisions (Jamie, before building)
- **Unlock:** clear every cave of the newest city.
- **Map:** the next map in the list. Home = the map the game started on, so a game started on Dustbowl Canyons never gets one.
- **Enemies:** Settlement N's enemies are x(1 + 0.2·N), on top of the difficulty slider. Home stays x1.0.
- **One shared stockpile.** Population, workers and influence stay per city.
- **Every city keeps running** (economy, training, caves, raids, regen, dungeon fights). You see one at a time.
- **Outpost falls:** not game over. "Outpost fell! Place a new one". Only the home Keep falling opens the "Your Keep fell" page.
- **Research:** one Research building per city is allowed; research runs if any city has one; techs apply to every city and its dungeons.
- **Save version 3.** The old check in `tests/test_save_v2.gd:98` ("version 2") now compares with `SaveGame.VERSION` (approved; count unchanged at 41).
- **Merge and deploy to Vercel** when everything passes (approved).

### What was built
- **`scripts/town.gd`** (new, preload, no `class_name`): one city's model, economy, territory, building HP, army, caves, map objects, Barracks, grid view, impacts, dungeons and raids.
  - `main.gd` keeps `towns` ([0] = home) and `town` (the city on screen). `_bind_town()` points the old aliases (`main.model`, `main.army`, …) at the city on screen, so the roughly 1,000 test uses of them still work.
  - `main._process` ticks every city in the old order.
  - Signals carry the city's index, not the town object: binding the object made RefCounted cycles and leaked whole towns; with indexes the exit warnings are back to the baseline.
- **`scripts/settlements.gd`** (new) + **`data/settlements.json`** (`enemy_step` 0.2, `outpost`, `confirm_seconds` 4):
  - Unlocking, the map chain, the realm storage cap, and the C key / HUD city button. On an unfounded Settlement the first press asks; a second press within 4 s founds it.
  - The status line names the city when you switch: "Green Meadow (home)" / "Whispering Woods: Settlement 1, enemies x1.2".
  - The city button blinks gold/red while a city off screen has raiders out or a raid counting down.
- **dungeons.gd / raids.gd:** each has a `town` (main itself if unset). Game state goes through it. HUD, camera and auto view switching only happen for the city on screen. News from a city off screen gets a prefix ("Whispering: House destroyed!"). Its raid horn plays without position.
- **research.gd:** `has_building()` checks every city; `apply_effects()` reaches every city's building HP, Food rate, Barracks speed, Lookouts, archer range and dungeon worlds.
- **Economy:** optional shared ResourceManager, plus `cap_source` (realm cap = base 100 once + every city's storage). The Outpost gives +50.
- **Outpost:** in a new `"outposts"` list in buildings.json: 2x2, free, `keep: true`, influence 6, population 2, HP 100, storage 50. `BuildingCatalog.extra_types`: `get_type()` finds it, but `catalog.types` doesn't list it, so old button counts stay the same. The toolbar gets its button (`toolbar.add_type`) when the first Settlement is founded.
  - `Territory.keep_override` makes the Outpost a Settlement's keep. The Keep there says "Keep only at home"; the Outpost at home says "Outposts go in Settlements". Messages and the hint use the keep's name ("Place your Outpost (free)").
- **impacts.gd:** `silent` (a city off screen makes no sounds or shake), separate from `muted` (dungeon view).
- **minimap.gd:** `set_town()`. **hud.gd:** city button row under the Dungeon/Town row, hidden until a Settlement is unlocked.
- **Save v3:** the home city stays at the top level (the v2 layout). New keys: `settlements` (per-city entries with the same keys as home, minus stock/research), `view_town`, `unlocked`.
  - `_upgrade` 2→3 fills in one city.
  - `check_state` runs the same per-city checks on home and every Settlement (`_town_check`) and refuses `view_town` out of range.
  - After a load, the saved city goes back on screen with its dungeon view, and a v2 save whose caves are all cleared unlocks Settlement 1.
- **Art** (`tools/make_sprites.py` `make_outpost`): `buildings/outpost.png` (stone tower with a blue banner behind a low wall) + `outpost_w.png` flash, `icons/outpost.png`, `ui/city.png` (8x8, two towers). Palette check PASS. All 510 older PNGs have identical pixels (only this cloud's Pillow compression bytes differed, so the old files were restored with git checkout). `sprite_hashes.json`: only the 4 new entries added.

### Controls (new)
- **C** or the HUD city button: next city. On an unlocked, unfounded Settlement: press twice to found it.
- The city button reads `1/2` = city 1 of 2 on screen; `+` = one more can be founded; `Settle?` = press again.
- **T** still switches between the city on screen and its own dungeons.

### Numbers
| What | Value |
|---|---|
| Enemy scale | home x1.0, Settlement 1 x1.2, 2 x1.4, … (times the difficulty slider) |
| Outpost | 2x2, free, influence 6, population 2, HP 100, +50 storage |
| Storage cap | 100 once for the realm + every Storehouse/Outpost in any city |
| Confirm window | 4 s between the two C presses |

settlement_sim (Meadow home, all home caves cleared → stock F40 W50 S100 G100 at founding, the map_sim builder in Whispering Woods from the shared stock):

| Run | Town built | Army of 6 | First cave | Cleared | Lost of 6 |
|---|---|---|---|---|---|
| x1.2 (real rule) | 2:38 | 3:57 | Brook Burrow [3, 4] | 4:24 | 2 |
| x1.0 (enemy_step 0) | 2:38 | 3:57 | Brook Burrow [3, 4] | 4:24 | 1 |

Speed (run alone): every city's rules 60 µs per tick with 1 city, 388 µs with 6 cities (grows in a straight line, about 65 µs per city). A loaded machine gave 89 / 366.

### Tests (final run, Linux, Godot 4.7.2, 2026-11-30)
| Suite | Baseline | Now |
|---|---|---|
| grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 59, difficulty 49, pin 38, nav 16, live_production (5 s) 15, window 52, building_hp 45, raids 42, maps 38, research 53, review 46 | same | same counts, all pass |
| test_save_v2 | 41 | 41 (version check now `SaveGame.VERSION`, approved) |
| test_settlements (new) | - | 85 |
| balance_sim, dungeon_sim, map_sim, raid_sim | PASS | PASS, tables identical to the baseline (diffed line by line) |
| settlement_sim (new) | - | PASS |
| palette check | PASS | PASS |

Runner note (cloud): suites ran 4 at a time, each with its own `XDG_DATA_HOME`. Parallel suites that share `user://` overwrite each other's test saves; that caused 4 false failures in the first baseline run.

### Changes to old behaviour (each one)
1. Saves are version 3 (version 1 and 2 files still load, as one city).
2. Keep messages use the keep's name: "Keep built! …" is unchanged at home; a Settlement says "Outpost built!". The "Only one Keep" and "Place your Keep first" checks also name the keep.
3. Optional new arguments/fields; their defaults give the old results: `Economy.new(model, catalog, shared)`, `economy.cap_source`, `territory.keep_override`, `impacts.silent`, `catalog.extra_types`, `toolbar.type_ids()/add_type()`, `hud.add_city_button()`, `minimap.set_town()`. main's signal handlers take an optional city index.
4. The HUD Dungeon/Town button now calls `main.toggle_dungeon_view()` (the dungeons of the city on screen).
5. `main._load_map()` moved to `town.gd` `load_map()`. `main.map_id/map_data/biome` are still the home map.

### Unresolved / not done
1. Not hand-played: everything was driven by tests, sims, xvfb screenshots and a Chromium smoke test.
2. Soldiers can't move between cities; each city trains its own. Map objects and cave rewards are not scaled in Settlements (only enemies are).
3. Hunger is shared: with no Food, every city's non-Farms stop together.
4. A Settlement off screen still runs its full army and cave AI every frame. Six cities cost about 0.4 ms per frame on this machine; the single-threaded web build will cost more. Not measured on a phone.
5. Windows exe + zip not rebuilt here (needs the Windows export). See the PC list below.

### Hand-test checklist (Jamie)
1. New game on Green Meadow. Place the Keep, build up, train soldiers and clear all 3 caves. The last one says "All caves cleared! Settle Whispering Woods: press C", and a small towers button with `1/1+` appears under the minimap.
2. Press C: "Found a settlement on Whispering Woods? Press C again". Press C again: you're on a forest map with only the Outpost button. Place it (free); the toolbar fills up.
3. Build a House there: the Wood comes from the same stock as home. Press C: back home ("Green Meadow (home)"); home kept producing.
4. Let a Settlement raid happen while you're home (fail a dungeon run there): the news line says "Whispering: 3 skeletons climb out of …!", and the city button blinks.
5. Save (Esc > Save), Load: both cities are back, with the city you were looking at on screen.

### Screenshots
`screenshots/settlement_unlock.png` (home, unlock message + `1/1+`), `settlement_outpost.png` (Whispering Woods with the Outpost), `settlement_home.png` (back home, `1/2`). Made with `tests/settlement_shot.gd` under xvfb.

### To do on Jamie's PC (after pulling main)
1. `git checkout main; git pull`, then `--import` (the console Godot command from the Review + cleanup chat's list).
2. Re-export the exe and rebuild the zip (same commands as that list), and add a PLAY.txt line: "C: switch city / found a Settlement after every cave is cleared".
3. Run the hand test above in the exe.

## Villages chat (2026-11-30, cloud)
Goal: an original god-game village feel. One-line hints (≤10 words), a quest chain with rewards (top left), achievements, influence from every building, random neutral camps (3 melee + 3 ranged guards patrolling their ring), and a per-city shop (build menu) opened with B. Cloud session (Linux, Godot 4.7.2-stable linux.x86_64, SHA-512 checked against SHA512-SUMS.txt), branch `claude/blissful-ride-ygtdzw` from `main` be92422.

### Step 1: baseline (before any code change)
`--import` exit 0. Every suite matches the Settlements chat: grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 59, difficulty 49, pin 38, nav 16, live_production 15, window 52, building_hp 45, raids 42, maps 38, research 53, save_v2 41, review 46, settlements 85. balance_sim, dungeon_sim, map_sim, raid_sim, settlement_sim PASS (tables kept as the reference).

### Step 2: issues list (stranger read of main be92422, written BEFORE any code change; NOT fixed in this chat)
Severity: high / medium / low / nit. "Confirmed" = seen in the code, not run.
1. **medium, confirmed (code), impact suspected** `scripts/territory.gd:108-113` lets any non-keep building go anywhere inside influence, including a cave's spawn area. `scripts/caves.gd:117-149` `spawn_tiles()` then finds fewer or 0 free tiles; a wave with 0 units counts as beaten (`caves.gd:95-102`), so walling a cave in clears it for free and pays the reward. Chaining Houses already reaches caves; influence from every building makes it easier. Fix: refuse building within `spawn_radius + 1` of an uncleared cave, or make an empty wave wait.
2. **low, confirmed** `scripts/main.gd:290` autosave only counts down while the city ON SCREEN has a keep: sitting on a fresh Settlement before placing its Outpost stops autosaves. Fix: `towns[0].territory.has_keep()`.
3. **low (latent), confirmed** `scripts/main.gd:438`, `scripts/dungeons.gd:110` copy `ui_blockers` once, when a city or dungeon world is made; UI added later never blocks map clicks there. Fix: one shared array or `main.add_ui_blocker()` (this chat adds such a helper for its own UI only).
4. **low (latent), confirmed** `scripts/town.gd:185-186` `all_caves_cleared()` is false on a map with 0 caves, so the Settlement chain would stop there for good. All 20 maps have 2-5 caves today.
5. **low, suspected** `scripts/raids.gd:146-159` if no tile is free at the cave mouth, 0 raiders spawn but the horn plays and the line says "0 skeletons climb out of …". Fix: skip or retry when `tiles` is empty.
6. **low (design), confirmed** `scripts/economy.gd:157-168` `check_remove()` lets you demolish the House/Manor holding up part of the ring; buildings left outside influence keep working.
7. **nit, confirmed** `scripts/main.gd:527-530` on the cave that unlocks a Settlement, the unlock text replaces the reward text (the player never sees what that cave paid).
8. **nit (design), confirmed** `scripts/main.gd:612-616`, `scripts/toolbar.gd:439` keys 1-9 map to the raw catalog index: Barracks (10) and Research (11) have no key; key labels skip numbers when buttons are hidden.
9. **low (latent), confirmed** `scripts/army.gd:782-794` `_nearest_foe()` treats every other side as a foe; it only works because today's "neutral" units (map objects) are `static`. The camps need this changed (done, see "old code touched").
10. **low (test), confirmed** `tests/test_settlements.gd:187` hard-codes `r.version == 3`, so it fails at save v4. Jamie approved changing it to `SaveGame.VERSION`.
11. **nit (perf), confirmed** `scripts/raids.gd:121` `pick_target()` still deep-copies every building (`get_all_buildings`); `buildings_view()` would do. Once per raid, harmless.
12. **carried over, still open**: Review + cleanup N7, N8, U4, U5, U7, U8, N10, N11, #9, #11, #13, #16, #17; Settlements unresolved #2-#4.

### Jamie's answers (one batch)
- (a) **B** opens/closes the city's shop (building row hidden until open); **C** keeps switching city; 1-9 open the shop and select.
- (b)+(e) Per-city unlock lists from city goals, **and chain quests can also unlock** buildings / give a free tech. Achievements: in-game list + toast only.
- (c)+(d) Every building with HP gets influence by size (1x1: 2, 2x2: 3; Keep 8, Manor 6, House 4, Outpost 6 unchanged; Road/Pond none). On in the real game, off in the old tests/sims. **A beaten camp joins you** (Camp Hall).
- Approved: `tests/test_settlements.gd:187` → `SaveGame.VERSION` (save v4); deploy to Vercel at the end; merge both branches into main once every suite passes and the sims are identical.

### Key decision: one "village mode" switch
`scripts/village.gd` `on()`: ON in the real game (exe, web, F5 in the editor); OFF when a script is the main loop (`godot -s res://tests/...`), which is how every old suite and sim runs. New suites force it on (`Village.forced = 1`). So the old counts and sim tables stay exact without editing old tests (apart from #10). (First try used "settings path redirected", but test_scene keeps the real path (#17 of the Review chat) and failed 3 checks, so the rule changed.)

### Step 3: per-city shop (done)
- New `scripts/village.gd` (switch + event hub), `scripts/shop.gd` (per-city unlocks), `data/quests.json` "unlocks".
- In village mode the toolbar's building row is the city's shop:
  - closed = a "Shop [B]" button (and a small shop toggle in the status line);
  - **B**, that button, the toggle or keys 1-9 open it; Esc (after dropping the tool) or B closes it;
  - placing the Keep or an Outpost closes it (the next hint teaches B).
- Locked buttons are greyed and disabled; the info box and the number key say the goal ("Locked: Build 2 Farms here").
- Locks and goals, per city, kept once met:
  - open from the start: House, Farm, Storehouse, Woodcutter, Road, Pond;
  - Quarry: House + Farm;
  - Barracks: 2 Houses;
  - Market: 2 Farms;
  - Manor: Market;
  - Research: Barracks + Market.
- `shop.unlock(t, id, everywhere)` for quest rewards (one city or the realm, also later cities).
- Old code touched:
  - toolbar.gd: shop mode, `set_locked`, `select_index` refuses locked buttons and opens the shop, train row via `_refresh_rows`;
  - main.gd: B key, locked 1-9 message, Esc order (tool → train row → shop → selection → menu), `village` node, `add_ui_blocker()`, `village.on_town_shown()` in `show_town`, `village.wire_town()` in `_wire_town`;
  - town.gd: `shop_unlocked`.
- With shop mode off (all old suites) every path is the old one.

### Step 4: influence from every building (done)
- `data/village.json` `influence_by_size {"1": 2, "2": 3, "3": 4}` → `Territory.default_radius` (village mode only).
- `Territory.radius_of(type)`: a type's own "influence" wins (Keep 8, House 4, Manor 6, Outpost 6); else a building with `hp` gets a radius by its largest side; Road/Pond (no hp) none.
- Economy's info box shows the radius.
- Also added for camps (step 8): `Territory.foreign` (camp land: "Camp land: win the camp first"; the Keep: "Too close to a camp"). Empty by default.
- Checks: test_shop 75/75. Every old suite has the same count; all 5 sim tables identical to the baseline (diffed).

### Step 5: quests + panel (done)
- `scripts/quests.gd`, `scripts/quest_panel.gd`, `data/quests.json` "chain" (13 quests). Goals count over the whole realm, from the game itself (so an older save catches up quietly).
- The chain, with rewards:
  1. Place your Keep: +10W;
  2. Build a House: +10F;
  3. Build a Farm: +15W;
  4. Storehouse + Woodcutter: +20W;
  5. Build a Quarry: +10W 15F;
  6. Grow to 2 Houses: +10S;
  7. Build a Barracks: +20F and **Research unlocked in that city**;
  8. Train a party: +20W;
  9. Clear a cave: **free tech** (the cheapest that can start);
  10. Clear every cave: +20S 20G;
  11. Found a Settlement: +30F 30W;
  12. Place your Outpost: +20S;
  13. Win over a camp: +30G and **Manor unlocked in every city**.
- Panel: top-left under the stock bar, 140 px wide, "Quest n/13", title + progress ("1/2"), reward in gold. A click or **J** folds it to "n/13". Hidden while the Research panel is open. It blocks map clicks in every city (`main.add_ui_blocker`).
- "Quest done: Build a House! +10F" on the status line.

### Step 6: mini tutorial hints (done)
- `scripts/tutorial.gd` + `data/hints.json` (14 hints, all ≤10 words, checked by the suite).
- One hint at a time, in a gold one-line banner just above the toolbar (ignores the mouse). Priority = file order; a hint is done when its "done" condition holds ("seen" = after N seconds on screen).
- Done ids are saved in settings.cfg `[tutorial] done` (SettingsStore `hints_done`, written only when non-empty, so old settings files and test_settings are unchanged). Never repeated, also in a new game; Reset hints is on the Achievements page (step 7).
- First steps of a new game:
  1. "Place your Keep on open grass";
  2. "Press B to open the shop";
  3. "Build a House to grow";
  4. "Every building grows your ring of land";
  5. "Farms make food: build one";
  6. "Woodcutters must touch a Storehouse";
  7. … "Build a Barracks to train soldiers";
  8. "Click the Barracks to train a party";
  9. "Q selects soldiers; right click enemies to attack";
  10. "Clear every cave to unlock a Settlement";
  11. "Press C twice to found a Settlement";
  12. "Place your Outpost on open grass";
  13. "Beat a camp's six guards to win it".
- Old code touched: main.gd (J key); settings_store.gd (`hints_done`, `[tutorial]`).
- Checks: `tests/test_tutorial_quests.gd` 62/62 (a scripted new player from the Keep to a founded Settlement, hint + quest at every step; data word counts and widths; panel position/fold; quiet catch-up; hints saved/reset). test_shop 75/75. All old suites same counts; sims identical.

### Step 7: achievements (done)
- `scripts/achievements.gd` + `data/achievements.json`, 16 achievements:
  - First Stone, Homestead (5 Houses), Breadbasket (4 Farms), Stonecutter, Call to Arms;
  - Cave Breaker, Clean Sweep, New Horizons, Realm of Three, Open Hand (camp won);
  - Wide Lands (400 tiles in one city), Full Stores, Scholar, Delver (dungeon boss), Shopkeeper (whole shop unlocked), Questor (chain done).
- Conditions reuse the quest goal format.
- Kept across games in `user://achievements.json` (tests: `test_achievements.json`).
- Toast: "Achievement: <name>" with a trophy, top centre, 3 s, one at a time (queued), with the research chime.
- Esc > **Achievements**: a list page (n/16, trophy or lock per row, scrolls) with **Reset hints** and Back. The panel is checked to fit 212 x 190.
- Old code touched: pause_menu.gd `add_page()` / `make_button()` / `_hide_extra()` (an extra page + a button above Exit, only when village mode adds one); main.gd calls `village.setup_late()` after the menu is built.
- Checks: `tests/test_achievements.gd` 29/29. test_menu still 60. All old suites same counts; sims identical.

### Step 8: neutral camps (done)
- `scripts/camps.gd` (one per city, a child of its view like the caves) + `data/village.json` "camps" + `buildings.json` "camps": the **Camp Hall** (2x2, HP 80, influence 6, pop 4, can't be demolished, no toolbar button).
- Placement: 1-2 camps per map, seeded by map id + city index (the same map always gets the same camps). Rules:
  - the ring (radius 5) fits on the map;
  - the centre is ≥14 tiles from the start tile;
  - it keeps ring + cave leash + 3 tiles from every cave, and 4 tiles from other camps;
  - the hall tiles are free; at least 70% of the ring is open ground.
  - Every one of the 20 maps gets 1 or 2 (7 maps get 2).
- Guards: 3 "Camp Spear" (melee) + 3 "Camp Slinger" (ranged), side "neutral", leashed to the camp (`cave = "camp:<id>"`). They walk 8 waypoints round the ring. Difficulty and the Settlement enemy scale apply.
- Hostile when a guard is hit by a player unit (army `camp_hit` signal) or a player soldier walks into the ring; idle guards then go for the nearest intruder. Calm again after 10 s with nobody inside and no fighting (back to patrolling, they heal). The ring is drawn tan (palette brown4), orange while hostile.
- Calm guards are never auto-targeted by soldiers, cave enemies or raiders. Right click a guard to attack it on purpose.
- Camp land: "Camp land: win the camp first"; a Keep nearby: "Too close to a camp".
- All 6 guards dead → "<Name> joins you! +20F 20G": the hall becomes your Camp Hall (your land grows by its influence), the camp land is free to build on, and quest 13 / Open Hand trigger.
- Old code touched:
  - army.gd: `_think_camp` / `_patrol`, `camp_hostile` callable, `camp_hit` signal, `_nearest_foe` skips calm neutrals, camp guards in `set_enemy_scale` / `damage_of`;
  - building_catalog.gd: also reads the "camps" list;
  - minimap.gd: guards in brown4;
  - town.gd: `camps`.
- Checks: `tests/test_neutral_camps.gd` 38/38 (all 20 maps, seeding, guards, patrol stays in the ring, build rules, entry → hostile → guards attack → calm, hit → hostile, nobody else targets calm guards, difficulty scaling, winning). All old suites same counts; **map_sim and every other sim identical** (village mode is off in sims).

### Step 9: art (done)
- `tools/make_sprites.py` `make_village()` (run alone with `python3 tools/make_sprites.py village`), palette only:
  - `buildings/camp_hall_camp.png` (neutral camp: timber longhall, thatched roof, stake fence, tan pennant), `buildings/camp_hall.png` (yours: blue pennant) + `_w` flash, `icons/camp_hall.png`;
  - `units/camp_melee_0-2` (+`_w`) "Camp Spear" (leather cap, brown tunic, green shield; recoloured Shieldman rows) and `units/camp_ranged_0-2` (+`_w`) "Camp Slinger" (red hood);
  - `ui/shop.png` + `shop_hover.png` (8x8 stall), `icons/shop.png` (16x16), `ui/lock.png` (6x7 padlock on locked buttons), `ui/quest.png` (scroll), `ui/trophy.png`;
  - `ui/shop_frame.png` (the toolbar frame in gold: the toolbar wears it while the shop is open).
- Palette check PASS on all 533 files. The full run rewrote the 510 older PNGs with different bytes but **identical pixels** (decoded and compared to HEAD), so they were restored with `git checkout`; `sprite_hashes.json` only gained the 23 new entries.
- Tweaks after looking at the screenshots:
  - the achievement toast moved down to just above the hint banner (it covered the quest panel);
  - Full Stores now needs every resource at its cap (Wood alone hits 100 in the first minute).
- Screenshots (`tests/village_shot.gd`, xvfb, `--rendering-driver opengl3`): `screenshots/village_start.png`, `village_closed.png`, `village_shop.png`, `village_camp.png`, `village_hostile.png`, `village_toast.png`, `village_achievements.png`.

### Step 10: save version 4 (done)
- `SaveGame.VERSION` 4. New keys, all optional (a game without village mode, e.g. every old suite, writes none):
  - top level: `quests` ({index, trained});
  - per city (home at the top, each Settlement entry): `shop` (unlocked ids) and `camps` (id, name, origin, center, hostile, won, calm, paid).
  - Guards are ordinary army units with `camp`, `patrol`, `wp` fields.
- `_upgrade` 3→4 adds `quests = {}`. A missing `shop` / `camps` means "work it out": shop unlocks latch from the buildings, fresh camps are placed clear of buildings and the player's land, the quest chain catches up quietly (no rewards).
- `check_state` type-checks the new keys when present (broken camps/quests are refused).
- Load order:
  1. `main.apply_save` first takes the freshly generated camps off the map (`village.before_load`): a won camp's Camp Hall stands on its old hall tiles and wouldn't fit on camp terrain;
  2. cities founded during a load don't place camps;
  3. `village.after_load` puts the saved camps back, then shop unlocks, then quests.
- Old test changed (approved): `tests/test_settlements.gd:187` "reads back as version 3" → `SaveGame.VERSION` (count still 85).
- Checks:
  - test_neutral_camps 56/56 (+ save of a won camp with its Camp Hall; hostile camp with guard HP and patrols; v3 upgrade with fresh camps off the buildings; broken data refused);
  - test_tutorial_quests 67/67 (+ two-city save: the Settlement's camps, guards and both shops come back).

### Tests (final run, Linux, Godot 4.7.2, 2026-11-30)
| Suite | Baseline | Now |
|---|---|---|
| grid_model 33, economy 81, walkers 14, settings 19, scene 37, menu 60, camera 44, influence 48, army 65, caves 29, sfx 158, touch 16, dungeon 155, save 59, difficulty 49, pin 38, nav 16, live_production 15, window 52, building_hp 45, raids 42, maps 38, research 53, save_v2 41, review 46 | same | **same counts, all pass** |
| test_settlements | 85 | 85 (version check → `SaveGame.VERSION`, approved) |
| test_shop (new) | - | 75 |
| test_tutorial_quests (new) | - | 67 |
| test_achievements (new) | - | 30 |
| test_neutral_camps (new) | - | 56 |
| balance_sim, dungeon_sim, map_sim, raid_sim, settlement_sim | PASS | PASS, **tables identical** to the baseline (diffed line by line after every step) |
| palette check | PASS | PASS (533 files; old PNG pixels identical) |
| make_maps.py --check | OK | OK (20 maps, files unchanged) |
Exit warnings ("N ObjectDB instances leaked", "resources still in use") come and go between runs of the same code: map_sim at the baseline commit printed 12 leaks on one run and none on the next. Not caused by this chat (Review chat #17).

### Write-up: what a new player sees (village mode, real game only)
- Fresh game: the gold banner above the toolbar says "Place your Keep on open grass". The quest panel (top left) shows "Quest 1/13 · Place your Keep · +10W"; the shop is open (gold frame) on the Keep.
- Place the Keep: "Quest done: Place your Keep! +10W" and First Stone. The shop closes to a "Shop [B]" button; the banner says "Press B to open the shop".
- B opens the city's shop:
  - House, Farm, Storehouse, Woodcutter, Road, Pond are open;
  - Quarry, Barracks, Market, Manor, Research are greyed with a padlock; hover or their number key says the goal ("Locked: Build 2 Houses here");
  - each unlocks per city ("Market unlocked in Green Meadow").
- Every building with HP now grows the ring (1x1: 2 tiles, 2x2: 3).
- The quest chain and hints walk through House → Farm → Storehouse + Woodcutter → Quarry → 2 Houses → Barracks (unlocks Research there) → a party → first cave (free tech) → every cave → C, C to found a Settlement → its Outpost → winning a neutral camp (Manor unlocked everywhere).
- 1-2 neutral camps per map: a thatched hall in a tan ring, 3 spear and 3 sling guards walking round it. Walk in or hit one and the ring turns orange and they fight; leave and they calm down after 10 s. Kill all 6 and "<Name> joins you!": a Camp Hall (influence 6, pop 4) + 20F 20G.
- Achievements pop up as a toast above the hint banner; Esc > Achievements lists all 16 (kept across games) and has Reset hints.
- New keys: **B** shop, **J** fold the quest panel. C (city), T, Q/E, M, X, Tab are unchanged.

### Hand-test checklist (Jamie / Agentern, in the exe and on the website)
1. New game on Green Meadow. The banner says "Place your Keep on open grass"; the quest panel says Quest 1/13 Place your Keep +10W; the toolbar has a gold frame with the Keep picked.
2. Place the Keep. The status line says "Quest done: Place your Keep! +10W"; a toast "Achievement: First Stone" shows above the banner; the toolbar shows "Shop [B]"; the banner says "Press B to open the shop".
3. Press B: the building row appears (gold frame). Quarry/Barracks/Market/Manor/Research are grey with a padlock. Hover the Quarry: the last line says "Locked: Build a House and a Farm here". Press 5: same message, nothing picked.
4. Build a House and a Farm: "Quarry unlocked in Green Meadow" (or the quest message), and the Quarry turns normal. The ring grows around the Farm too.
5. Esc with nothing picked closes the shop; Esc again opens the pause menu. Esc > Achievements shows 1-2/16; Back returns.
6. Click the quest panel: it folds to "n/13"; J unfolds it.
7. Scroll to a camp (the tan ring on the minimap side of the map; guards are brown dots on the minimap). Watch the 6 guards walk round. Try to build a House inside the ring: "Camp land: win the camp first".
8. Train 2 parties, select them (Q/E), right click a guard: the ring turns orange and the guards fight. Pull your soldiers out: about 10 s later it turns tan again and they patrol. Go back and kill all 6: "<Name> joins you! +20F 20G", a Camp Hall with a blue pennant stands there, and the land around it is yours.
9. Clear every cave and press C twice: Whispering Woods opens; the banner says "Place your Outpost on open grass"; that city's shop has its own locks again.
10. Save (Esc > Save game), quit, start the game, Load: quests, shop unlocks, camps (won, hostile, guards' HP) are all back.
11. Start a second new game: the Keep hint doesn't come back (it's learnt). Esc > Achievements > Reset hints, then a new game: it does.
12. Listen: the achievement toast plays the research chime. No new sound files in this chat.

### AGENTERN TASKS (each self-contained; run on Jamie's PC in PowerShell)
**A1. Windows exe + smoke test + zip**
- Files: `build/CornerKingdoms.exe`, `build/PLAY.txt`, `build/CornerKingdoms_win64.zip`.
- Steps:
  1. `cd "C:\Users\jamie\Documents\Corner Kingdoms"; git checkout main; git pull`
  2. `& "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe" --headless --path . --import` (run again if it crashes on WAVs).
  3. `& (Get-ChildItem "$env:LOCALAPPDATA\Microsoft\WinGet\Packages\GodotEngine.GodotEngine.Mono_*\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe").FullName --headless --path "C:\Users\jamie\Documents\Corner Kingdoms" --export-release "Windows Desktop" build/CornerKingdoms.exe`
  4. `New-Item -ItemType Directory -Force "$env:TEMP\ck_exe_test_village" | Out-Null; Copy-Item build\CornerKingdoms.exe "$env:TEMP\ck_exe_test_village\"; & "$env:TEMP\ck_exe_test_village\CornerKingdoms.exe" --quit-after 600; $LASTEXITCODE`
  5. Add these lines to `build\PLAY.txt` (under the controls): `B: open/close the shop (build menu) of this city`, `J: fold/unfold the quest panel`, `Esc > Achievements: your achievements, Reset hints`.
  6. `Compress-Archive -Force -Path build\CornerKingdoms.exe, build\PLAY.txt -DestinationPath build\CornerKingdoms_win64.zip`
- Expected: step 4 prints `0`; the log shows the `window:`, `catalog:` and `map:` lines and no `SCRIPT ERROR`.
- Check: `Get-Item build\CornerKingdoms_win64.zip | Select Length` (a few MB); open the zip and see both files.

**A2. Hand test**
- Run the "Hand-test checklist" above in the exe from A1, then on https://corner-kingdoms-site.vercel.app/play.
- Expected: every item as written. Report: item number, pass/fail, and for a fail what happened (a screenshot if possible: Win+Shift+S).

**A3. More hint texts (optional)**
- File: `data/hints.json`.
- Steps: add entries to "hints" in the same format `{ "id": "<unique>", "text": "<10 words or fewer>", "show": "<condition>", "done": "<condition>" }`. Use only condition names listed in `scripts/tutorial.gd` `cond()` (no_keep, keep, no_outpost, outpost, shop_closed, shop_opened, no_house, house, has_house, no_farm, farm, no_woodcutter, woodcutter, shop_has_locks, no_barracks, barracks, no_soldiers, soldiers, first_cave, cave, more_caves, unlocked, can_found, founded, camp_near, camp_won) or `"done": "seen", "seconds": 6`. Order = priority. Don't change existing ids.
- Check: `& "<console Godot from A1 step 2>" --headless --path . -s res://tests/test_tutorial_quests.gd` → `tutorial + quest tests: N passed, 0 failed` (it checks words ≤10 and width).

**A4. More achievements (optional)**
- File: `data/achievements.json`.
- Steps: append `{ "id": "<unique>", "name": "<≤16 chars>", "info": "<≤30 chars>", "when": <goal> }`. Goal types: keep; build {building, count}; train {count}; cave {count}; all_caves; found {count}; camp {count}; research {count}; influence {tiles}; full_store; boss; shopkeeper; questor.
- Check: `... -s res://tests/test_achievements.gd` → 0 failed.

**A5. More quests (optional)**
- File: `data/quests.json` "chain".
- Steps: append new entries AFTER the "camp" entry only, format `{ "id", "title" (short: must fit 140 px with "  10/10"), "goal", "reward": {"res": {...}} }` with the goal types of A4 (not influence/full_store/boss/shopkeeper/questor).
- Check: `... -s res://tests/test_tutorial_quests.gd` and `... -s res://tests/test_neutral_camps.gd` → 0 failed.

**A6. More camp names (optional)**
- File: `data/village.json` `camps.names` (original names only, ≤12 characters).
- Check: test_neutral_camps 0 failed.

### UNRESOLVED ISSUES (noticed, not fixed in this chat)
Issues 1-12 of the Step 2 list above are all still open (pre-existing code). New ones found while building:
13. **medium (design), confirmed**: village-mode balance is untested. The sims run with village mode off, so influence by size, shop locks, quest rewards and camp guards (12/8 HP, 3/2 damage) were never balanced by a sim. `data/village.json`, `data/quests.json`. Fix: a `village_sim.gd` that plays the quest chain with village mode forced on and prints when each quest finishes.
14. **low, confirmed**: `scripts/village.gd:33-37` village mode can't be turned off (no Settings toggle), and it's on in the editor (F5) too. Fix: a Settings row "Village mode on/off" (needs a settings key and a new game).
15. **low, confirmed**: `scripts/army.gd` `_think_camp` guards stay inside their leash (ring + 1.5), so archers outside it can shoot them while they can't answer (ranged 4.5 vs leash). An easy kite. Fix: guards step out up to N tiles while hostile, or the ring grows for hostile camps.
16. **low, confirmed**: `scripts/quests.gd` `_reward` rewards stop at the storage cap with no "(store full)" note, unlike caves (`main.gd:527`).
17. **low, suspected**: `scripts/camps.gd` `load_state(null)` (older save) places camps only away from the player's land; on a map the player already covers, 0 camps → quest 13 can never finish. Fix: allow a smaller ring, or skip quest 13 when the realm has no camp.
18. **low, confirmed**: `data/hints.json` hints are keyboard-only ("Press B", "Press C twice", "Q selects…"); touch players get no tap version (the old status line has touch variants). Fix: a `touch_text` per hint used when `main.touch_mode`.
19. **nit, confirmed**: `scripts/achievements.gd` `_show_toast` reuses the "research_done" chime; no dedicated achievement sound.
20. **nit (test gap), confirmed**: the Delver (boss) achievement has no check in test_achievements (needs a dungeon run).
21. **low, confirmed**: `scripts/main.gd` `add_ui_blocker()` is only used by the village UI (quest panel); issue #3 (copied blocker lists) is unchanged for the old UI.
22. **nit, confirmed**: the hint banner and the achievement toast sit over the bottom map rows (they ignore the mouse, so clicks pass through, but they hide a strip of map while shown).
23. **low, not measured**: the cost of camps (6 extra units per camp, a 0.25 s entry check) on the single-threaded web build and phones.
24. Still not checked in the cloud: hand play, the Windows exe (A1), phones/Safari.

### NEXT SESSION plan (not built): tech advancements from the Research building
- **Goal**: tier 2 and tier 3 techs, each needing 2 earlier techs, shown in a tech tree that fits 212 x 190 px.
- **Ideas** (tier: needs → effect):
  - T2 Stone Walls (Masonry + Repair Crews): Wall/Gate buildings (1x1, high HP, walk-blocking; Gate lets soldiers through);
  - T2 Watchtowers (Lookouts + Longbows): 1x1 tower that shoots raiders in range 5;
  - T2 Granary (Better Farms + Masonry): +50 food storage per Storehouse;
  - T2 Veterans (Longbows + Repair Crews): new soldiers +2 HP;
  - T2 Field Medics (Better Farms + Lookouts): soldiers regen 2x out of combat;
  - T3 Delving (Veterans + Stone Walls): dungeon levels give +25% rewards;
  - T3 Shop Discounts (Granary + Watchtowers): building costs -15%;
  - T3 Wide Banners (Granary + Field Medics): influence radius +1 for all buildings;
  - T3 Camp Diplomacy (Veterans + Wide Banners): pay 60G to win a camp without a fight.
- **Data**: extend `data/techs.json` entries with `"tier": 1|2|3`, `"needs": [2 ids]` (already supported by `research.missing_needs`), `"pos": [col, row]` for the tree layout, and new effect keys (`unit_hp_bonus {unit: n}`, `regen_soldier_mult`, `storage_bonus {food: n}`, `cost_mult`, `influence_bonus`, `dungeon_reward_mult`, `camp_buyout`). Walls/towers as normal buildings in buildings.json with `"needs_tech"` (shop lock reason "Research Stone Walls").
- **How techs reach every city**: keep `research.apply_effects()` as the one place. It already loops every town and dungeon world; add the new keys there (economy `cost_mult`, territory `influence_bonus`, army `unit_hp_bonus` for new spawns, camps `buyout`). Shop locks: `shop.locked_ids()` also asks `research.is_done(needs_tech)`.
- **Tree screen**: replace the list in `research_panel.gd` with 3 columns (tiers) × up to 5 rows of 16 px icons joined by 1 px lines (palette grey2 = locked, gold2 = done); the selected tech's name/cost/effect/Start below. Fits 212 x 190 (3 × 60 px columns + margins; rows 26 px).
- **Tests**: new `tests/test_tech_tree.gd`: needs/locks, effects in every city and in later Settlements, save/load of done techs, panel fits 212x190, the tier-3 effects. research_sim if balance matters. Old suites unchanged (test_research's 53 checks use the tier-1 techs).
- **Agentern can do**: the techs.json entries from that format (names/costs/info texts), icon checks with `python3 tools/make_sprites.py` palette check, the exe export and hand test. Design of effects and the tree code stay with Claude.

### Step 11: merged + deployed (2026-11-30)
- Game: `claude/blissful-ride-ygtdzw` merged into `main` at Jamie's request (merge commit bf53538).
- Web: `--export-pack "Web"` from main bf53538 → `index.pck` 1,080,700 bytes (md5 f317263f409ce6c5706b773606ef258d), copied to the site's `public/game/`, the `"index.pck"` size in `public/game/index.html` updated (1006724 → 1080700), plus a "Village life" card on the home page. Site branch merged into the site's `main` (9bafd6b); Vercel redeploys from main. Engine files untouched (still Godot 4.7.2, so the pck-only route is valid).
- Where to resume: everything above is done. Left for Jamie's PC: AGENTERN TASKS A1 (exe + zip) and A2 (hand test). Then the NEXT SESSION plan (tech tree).

## ChatGPT (Codex) work, 2026-12-01 and 12-02 (written afterwards from the commits; ChatGPT left no notes)
Pushed straight to `main` as Kazuta4545. Not rewritten or reverted by anyone; later commits only fix forward.
- **646c67b (12-01)** Research "Start" click fix (`research_panel.gd`: the Start control stays visible between press and release) + a frame-spanning test in test_research; Windows zip refreshed.
- **eb900f6 (12-02) "feat: support wall platform movement"** (26 files):
  - **Wall** building (`data/buildings.json`: 1x1, 5 Wood, HP 35, `"wall": true`, no tech lock, no gate). Drawn in code by `grid_view.gd` `_draw_wall_section` (no sprite file, no toolbar icon).
  - Soldiers climb and walk along connected wall sections, one soldier per section; Archers get +1 range on walls (`army.gd` `walls_enabled`, set in `town.gd`).
  - **Northbarrow Clan** hostile settlement: `data/hostile_settlements.json` + `caves.json` `raid_source` ("North Burrow", a 2x2 cave found by `caves.gd` `_find_northern_source` near the top edge, centre column) + `raids.gd` `_tick_faction`. First raid after 75 s, then every 120 s (shrinks 12 s per 240 s stage, min 60 s), parties of 2 growing to 6, target = nearest live neutral camp, else Keep/Outpost, else any building. Also `raids.on_building_placed`: cave enemies within 8 tiles of a newly built building attack it. The Keep may not be built near the North Burrow (`keep_rules()`).
  - **Training is one soldier at a time**: `units.json` parties are now "Shieldman" 7F 5W and "Archer" 7F 9W, 4 s each, +1 pop (was 3 per party for 20F 15W / 20F 25W, 10 s / 12 s). Queue entries carry `count`.
  - Shift + right click queues ground waypoints; two-finger hold on touch queues one.
  - Save VERSION 4 -> 5 (optional `count`, queued waypoints, `faction`, camp `lost`); older saves are upgraded with defaults.
  - New tests `tests/test_walls.gd` (48), `tests/test_hostiles.gd` (18); test_army 65 -> 73, test_save 59 -> 60, test_save_v2 41 -> 42, test_touch 16 -> 17; test_maps, test_raids, test_neutral_camps, test_research edited.
  - `project.godot` was rewritten by the Godot editor (comment header, one setting moved, `[input_devices]` block removed: see gap 2).
- Site **17b8821 (12-02)**: web pck with walls (index.pck 1,099,972 bytes) + a site PROGRESS entry that listed 11 suites as passed.

## Catch-up + tech tree chat (2026-12-03, cloud)
Goal: Part 1 finish the wall + north-raid work (gaps below), Part 2 the tech tree. Cloud session, Linux, Godot 4.7.2 (SHA-512 checked). Branches: `claude/finish-walls` (Part 1), `claude/tech-tree` (Part 2). Nothing merged, nothing deployed.

### Step 1: state check (done)
- Cloud container = fresh clones of GitHub. Game `main` = origin/main = eb900f6, site `main` = origin/main = 17b8821, no stashes, no untracked files, nothing ahead or behind. **I cannot see Jamie's PC**: if ChatGPT left uncommitted/unpushed files in `C:\Users\jamie\Documents\Corner Kingdoms` or `...\corner-kingdoms-site`, they are not in this session. Check there with `git status` (steps in the Part 1 report).
- Branch `codex/research-start-fix` still exists on origin (stale copy of 646c67b). Untouched.

### Step 2: baseline on main eb900f6 (before any change; Linux, headless; also re-run serially to rule out load)
**Result: ChatGPT's push broke 6 suites and 3 sims.** The "11 suites passed" note only covered suites that still pass.
| Suite | pre-ChatGPT (7f59949) | main eb900f6 | Cause |
|---|---|---|---|
| test_influence | 48/0 | 47 pass, **1 fail** | "tried > 50 allowed Keep spots": the North Burrow's clearance leaves 41 on Meadow (check threshold, not a game bug) |
| test_live_production | 15/0 | 6 pass, **9 fail** | the test's Keep at (10,8) is now "Too close to a cave" (North Burrow at (23,1)) |
| test_research | 53/0 | 53 pass, **3 fail** | toolbar now 12 buttons not 11 (Wall); Drill Yard check assumes a 10 s party (now 4 s) |
| test_review | 46/0 | 45 pass, **1 fail** | "12 buttons: no compact mode": there are 13 now |
| test_scene | 37/0 | 37 pass, **1 fail** | the Wall's info text is too long for the hover box (real UI bug) |
| test_tutorial_quests | 67/0 | 58 pass, **9 fail** | quest 8 "train 3 soldiers" now needs 3 trainings (one party = 1 soldier); hint/achievement text still says "party" |
| test_neutral_camps | 56/0 | 56/0 or 55/1 | **flaky, pre-existing**: "guards attack the intruder" failed 1 of 3 runs on main AND 1 of 3 on 7f59949 |
| all others | | pass | achievements 30, army 73, building_hp 45, camera 44, caves 29, difficulty 49, dungeon 155, economy 81, grid_model 33, hostiles 18, maps 38, menu 60, nav 16, pin 38, raids 42, save 60, save_v2 42, settings 19, settlements 85, sfx 158, shop 75, touch 17, walkers 14, walls 48, window 52 |
`tests/test_base.gd` is a helper, not a suite (it never exits: ignore).
Sims on main: **balance_sim FAIL, raid_sim FAIL, settlement_sim FAIL, map_sim FAIL (19 of 20 maps), dungeon_sim PASS (table identical to 7f59949)**. On 7f59949 all five PASS.

### Step 3: the gaps, verified
1. **PROGRESS had nothing for ChatGPT's work**: confirmed, written above.
2. **`emulate_mouse_from_touch` removed from project.godot: NOT a bug.** Godot's default for that setting is `true` and the editor drops settings equal to the default when it saves. Checked by running: `ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch")` is `true` on main and on 7f59949. Taps still become clicks. A regression check goes into test_touch; the real tap test is in the browser with touch emulation (Part 1 step 6).
3. **No wall icon, wall not in the palette: confirmed.** `icons/wall.png` doesn't exist, so the toolbar and shop show the generic coloured box (`toolbar.gd` `_icon_for`). `_draw_wall_section` uses 5 colours (453c39, 927957, b7a078, 6e5944, 332b31) and **none of them is in the 32-colour palette**, so the "palette check for art" rule was broken. The Wall's info text is also too long for the hover box (test_scene).
4. **Windows zip built before walls: confirmed.** The zip was last changed in 646c67b (12-01); eb900f6 didn't touch `build/`. Its exe has no walls, no north raids, no one-soldier training.
5. **README/PLAY.txt controls: confirmed**, nothing about walls, waypoints, one-soldier training or the north raids.
6. **Sims: broken, two separate causes.**
   a. `balance_sim`, `map_sim`, `settlement_sim` queue "one melee party + one ranged party" and wait for 6 soldiers; each party is now 1 soldier (army of 2, never 6). Fix = queue 3 + 3.
   b. **Real balance problem, not a sim bug:** the Northbarrow raid timer starts at game start and the first raid comes at 75 s whether or not the player can defend. Measured (Keep + House, no soldiers, Meadow): raid #1 at 75 s (12 enemy units on the map), Keep 150 -> 114 HP at 100 s, **Keep destroyed at 137 s**. In `map_sim` the Keep dies while the sim waits for wood, so 19 of 20 maps fail with "Place your Keep first". New players get their first soldier at about 3 min (old balance_sim: Barracks at 133 s). Needs Jamie's call (below).
   c. `raid_sim` FAIL only by its own rule ("PASS = a building took damage"): the 6 waiting soldiers now kill every raider with 0 damage (old run: 8 HP). That is a better defence, not a bug; the PASS rule needs rewording. Its result also includes the faction raid (75 s).
7. **Old wall plan (stone Wall + Gate, Stone Walls tech) vs the built wood Wall: confirmed mismatch.** Needs Jamie's walls answer before Part 2.

### Step 4: Jamie's answers (one batch, 2026-12-03)
- **Walls**: add a Stone Wall + Gate on top of ChatGPT's wood Wall (wood Wall stays free and unlocked). Part 2: the tier-2 "Stone Walls" tech unlocks both new buildings.
- **North raids**: keep, but the clock starts when the Keep is placed: first raid 240 s after the Keep (was 75 s from game start), then every 150 s (was 120 s). Growth unchanged. Sims defend and are re-run.
- **One-soldier training**: keep. Quest 8 / Call to Arms still ask for 3 soldiers; texts say "soldiers"; sims queue 3 + 3.

### Step 5: fixes on `claude/finish-walls` (each new check in `tests/test_finish_walls.gd` seen FAILING on the old code first: 11 of 15 failed; then all suites re-run)
- **Gap 3 art**: `tools/make_sprites.py` `make_walls()` writes `buildings/wall_0..15.png` (connected palisade, palette colours only) and `icons/wall.png` (from the E|W piece); `grid_view.gd` `_draw_wall_section` now draws those textures instead of 5 off-palette `draw_rect` colours. `python3 tools/make_sprites.py` palette check PASS (all files). Pillow here re-encodes every old PNG with different bytes (pixel-identical, as in the Review chat), so those were restored with `git checkout`; only the 17 new PNGs and their entries in `tools/sprite_hashes.json` were kept.
- **Wall info text** shortened to "Soldiers climb it; archers +1 range on it" (it overflowed the hover box; test_scene).
- **Gap 6b raids**: `raids.gd` `_tick_faction` does nothing until the city has a Keep/Outpost (`territory.has_keep()`), so the whole clock (first raid, stages, interval) starts at the Keep. `data/hostile_settlements.json`: `first_raid` 75 -> 240, `interval` 120 -> 150 (growth unchanged: stages every 240 s, minimum 60 s). Jamie's answer.
- **Barracks info text** (Jamie asked, 2026-12-03): "Click it to train soldiers one at a time" (was "parties of 3 soldiers"); check added to test_finish_walls (now 16 checks, failed first on the old text). Web pck rebuilt: 1,110,432 bytes, md5 28876ff5c8050b9cc886ce478ec56e9d.
- **Training texts**: hint "Click the Barracks to train soldiers", achievement Call to Arms "Train your first 3 soldiers" (count still 3).
- **Gap 6a sims**: balance_sim, map_sim, settlement_sim queue 3 Shieldmen + 3 Archers one by one. New `tests/north_raid_sim.gd` (defended town, first 4 north raids).
- **Gap 5**: README controls (Shift + right click, two-finger hold, Shieldmen/Archers) + a "Soldiers, walls and raids" section. PLAY.txt lines are in the Jamie-PC steps below.
- **Gap 2**: regression check in test_finish_walls (`emulate_mouse_from_touch` is true); real tap checked in the browser.
- **Old tests changed to the new, intended behaviour** (counts in brackets): test_influence ">30 allowed Keep spots" (was >50; 41 on Meadow); test_live_production Keep at (10,14) (the North Burrow's zone blocks (10,8)); test_research toolbar is paged at 12 buttons, Drill Yard 4 s soldier trains in 3.2 s (still 56 checks); test_review 13 buttons (46); test_tutorial_quests queues 3 soldiers, new hint text (67 -> 69); test_hostiles interval 138 and countdown 240 (18); test_save_v2 countdown 240 (42).

### Tests (final run, Linux, Godot 4.7.2, 2026-12-03, `claude/finish-walls`)
| Suite | Passed / failed |
|---|---|
| achievements 30, army 73, building_hp 45, camera 44, caves 29, difficulty 49, dungeon 155, economy 81, grid_model 33, hostiles 18, influence 48, live_production 15, maps 38, menu 60, nav 16, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, scene 38, settings 19, settlements 85, sfx 158, shop 75, touch 17, tutorial_quests 69, walkers 14, walls 48, window 52 | all pass, 0 failed |
| test_finish_walls (new) | 15 / 0 |
| test_neutral_camps | 56 / 0 on most runs, 55 / 1 on some, **even when run alone** (a rerun after the Barracks text fix failed once alone): "guards attack the intruder" failed 1 of 3 runs on main, 1 of 3 on 7f59949 and once in a 4-parallel run (pre-existing, not from ChatGPT) |
Run one at a time or 4 in parallel (`xargs -P 4`); test_base.gd is a helper, not a suite.
Sims (Linux, one run each): balance_sim PASS (Mossy Hollow cleared 4:21, 1 lost; army of 6 ready 3:52; old 4:26, 0 lost, 3:57); raid_sim PASS (house 36/40, raiders killed 3, soldiers lost 1; old 32/40, 0 lost); settlement_sim PASS; map_sim PASS on all 20 maps (army of 6 at 3:52, first cave cleared 4:14-4:24 with 0-3 lost; old 3:57, 4:19-4:29 with 0-2 lost); dungeon_sim PASS (table identical to 7f59949); north_raid_sim PASS (6 soldiers sent at raiders: 4 raids at 240/378/516/642 s, 14 raiders killed, 2 soldiers lost, no building lost); dungeon/other tables otherwise unchanged. Same sim with `--no-defence` (soldiers idle at the Keep) or 0 soldiers: **the Keep is destroyed ~45 s after raid #1 (about 285 s)**. Soldiers only fight within about 4 tiles; the player has to send them at raiders. With 6 never-replaced soldiers the Keep still falls around 15 minutes (raids of 5-6 raiders). Open design point for Jamie: auto-defend near a raided building, or leave as is.

### Changes to old behaviour (this chat)
- North raids start 240 s after the Keep (was 75 s from game start) and repeat every 150 s (was 120 s).
- Wall: palette art (looks a little different), toolbar icon, shorter info text.
- Hint/achievement texts say "soldiers" instead of "party".
- Sims queue 3 + 3 single soldiers (old: 2 parties); their tables moved by about 5 s (soldiers train in 4 s each).
- Toolbar: 12 buttons after the Keep (Wall) means two pages with < > arrows, Research is on page 2 outside the village shop (ChatGPT's change; the old test just hadn't been updated).

### Web build (Part 1)
Site branch `claude/finish-walls` (bbf79d5): `index.pck` 1,110,416 bytes, md5 96191e9ad9583ea6d2d05567505088dc, size updated in index.html. Browser check in headless Chromium: loads, mouse click places the Keep, B + 9 builds connected walls with the new sprites, touch-emulated tap places the Keep. Not checked in the browser: a soldier climbing a wall (test_walls, headless), real phones/Safari.

### To do on Jamie's PC (PowerShell)
1. Check what ChatGPT left locally (nothing is changed by these):
   `cd "C:\Users\jamie\Documents\Corner Kingdoms"; git fetch; git status; git stash list; git log --oneline origin/main..HEAD`
   `cd "C:\Users\jamie\Documents\corner-kingdoms-site"; git fetch; git status; git stash list; git log --oneline origin/main..HEAD`
   If either shows modified or untracked files or commits ahead, paste the output to Claude before going on.
2. After Jamie says yes to the merge: `git checkout main; git pull`, then run AGENTERN TASK A1 (above). Add to PLAY.txt: `Walls: pick Wall in the toolbar; soldiers can climb walls and walk along them (one per section).`, `Train soldiers one at a time in the Barracks. Shift + right click queues waypoints.`, `The Northbarrow Clan raids from the north burrow, from about 4 minutes after your Keep. Send soldiers at the raiders.`

## Soldiers defend (2026-12-03, branch `claude/auto-defend`, from main 7a4b700; Jamie: "merge and soldiers defend")
- `finish-walls` merged into `main` at Jamie's OK: game 7a4b700, site 9d8a424 (pushed; Vercel redeploys the site from main).
- **Idle player soldiers now defend**: `army.gd` `_raider_to_defend`: an idle soldier with no foe in its own aggro range attacks the nearest raider (a unit with `raid_state`, not one that is leaving) that is within `defend_radius` (10 tiles, `data/units.json`, 0 = off) of its post, or that is marching on a building within 10 tiles of its post. It chases up to radius + 3 tiles from the post, takes the next raider in reach, and walks back to its post when none is left. Explicit orders (move, attack, queued waypoints) are never overridden. Covers dungeon-raid skeletons, Northbarrow parties and cave enemies pulled in by a new building.
- New suite `tests/test_auto_defend.gd` (11 checks; the defence ones failed on the old code first: no `defend_radius`, soldier stayed idle). `tests/north_raid_sim.gd` now sends no orders by default (`--orders` = the old player-like orders): 6 idle soldiers, 4 raids (240/378/516/642 s), 14 raiders killed, 0 soldiers lost, lowest Keep HP 142, no building lost. Before this change the same setup lost the Keep ~45 s after raid #1.
- Tests (Linux): every suite passes (auto_defend 11, finish_walls 16, the rest as in the table above), except test_neutral_camps (known flake, 55/1 this run). Sims: balance_sim, raid_sim (house 36/40), settlement_sim, dungeon_sim PASS with unchanged tables; map_sim PASS on all 20 maps, one row moved (greycrag_pass cleared 4:27 with 2 lost, was 4:20 with 1).
- Change to old behaviour: idle soldiers now start fights on their own against raiders within 10 tiles of their post (they used to wait for you). README updated.
- **Merged + deployed (2026-12-04, Jamie: "push to main")**: `claude/auto-defend` merged into `main`: game d55df33, site bd0c2d9 (web pck 1,111,360 bytes, Vercel redeploys from site main). Still open: Windows exe + zip rebuild on Jamie's PC (A1), the local-folder `git status` check, then Part 2 (tech tree, branch `claude/tech-tree` from this main).

## Part 2: tech tree (2026-12-04, branch `claude/tech-tree` from main ba6ff51; Jamie: "work on part two then push to main and vercel site")
- **Techs** (`data/techs.json`, 14 now; each has `tier` and `pos`): tier 1 unchanged (Masonry, Repair Crews, Lookouts, Better Farms, Drill Yard, Longbows). Tier 2 (two needs each): **Stone Walls** (Masonry + Repair Crews: unlocks Stone Wall + Gate), **Granary** (Better Farms + Masonry: Storehouse storage x1.5), **Watchtowers** (Lookouts + Longbows: unlocks the Watchtower), **Veterans** (Longbows + Repair Crews: soldiers +2 max HP), **Field Medics** (Better Farms + Lookouts: soldiers heal x2). Tier 3: **Delving** (Veterans + Stone Walls: dungeon rewards x1.25), **Bulk Orders** (Granary + Watchtowers: building costs x0.85, rounded up, min 1), **Wide Banners** (Granary + Field Medics: influence +1 tile).
- **Not built: Camp Diplomacy** (pay 60G to win a camp without a fight, in the old plan): it needs its own click interaction on a camp. Left for a later chat.
- **How it works**: `research.apply_effects()` stays the one place (new keys: `unlock`, `storage_mult`, `unit_hp_bonus`, `soldier_regen_mult`, `dungeon_reward_mult`, `cost_mult`, `influence_bonus`). It reaches every city and every dungeon world (new ones copy it in `dungeons.world()`). Veterans stores what each unit already got in `hp_bonus`, so re-applying or loading a save never stacks it. Buildings carry `needs_tech`; `economy.check_place` refuses them ("Research Stone Walls") and the shop/toolbar grey them out with that reason (`shop.locked_ids`). The Shopkeeper achievement ignores tech locks.
- **Buildings** (`data/buildings.json`, after the Wall): **Stone Wall** (2 Stone, 70 HP, same climbable wall rules as the wood Wall, wood Wall stays free), **Gate** (4 Stone + 2 Wood, 90 HP; soldiers and villagers walk through, raiders can't), **Watchtower** (25 Wood + 15 Stone, 60 HP, shoots raiders within 5 tiles, 2 damage per 1.4 s; never cave monsters or camp guards).
- **Gate nav**: `army.gd` has a second grid `foe_astar` (same as `astar` but Gates solid) used for enemy-side units that aren't leashed (raiders). **Raiders walled in** (no way to their building) wait 1.2 s, then pick the nearest wall or gate they can reach (`raid_main` remembers the real target), break it, and carry on. Before this, a walled-in raider walked up to the wall and stood there.
- **Tree screen**: the research panel has tabs `1: x/6`, `2: x/5`, `3: x/3` in the title row (same row layout as before, Start / bar / Done / Locked). A locked row shows "Needs X + Y" instead of its cost. It stays 190 px tall. Chosen over a drawn grid with lines (simpler, old panel checks stay valid). Reopening shows the tier being studied.
- **Art** (`tools/make_sprites.py`, palette check PASS): `stone_wall_0..15`, `gate_0..15` (wood with a doorway), `watchtower` (+ flash), 8 tech icons, toolbar icons for the 3 buildings. Pillow re-encodes old PNGs, so those were restored with `git checkout`; only new files and their `sprite_hashes.json` entries are kept.
- **Tests**: new `tests/test_tech_tree.gd` (127 checks: data, locks and unlocks, shop/toolbar locks in village mode, Veterans incl. save/load and no stacking, Field Medics, Granary, Bulk Orders incl. refund, Wide Banners, Delving incl. new dungeons, a later Settlement, gate walkability per side, a sealed raider breaking a wall and still reaching its House, the Watchtower, tabs fitting, save/load). On the old code the suite cannot even run (no `tier`, no new buildings). Old checks changed to the new, intended counts: test_research ("tier-1 techs come first", 15 toolbar buttons, 14 rows), test_review (16 buttons).
- **Run on Linux, Godot 4.7.2, every suite**: all pass, same counts as before (research 56, review 46, scene 38, shop 75, walls 48, finish_walls 16, auto_defend 11, settlements 85, ...), test_neutral_camps 55/1 in the parallel run (known flake) and 56/0 alone. Sims unchanged: balance_sim (Mossy Hollow 4:21, 1 lost), raid_sim (house 36/40), settlement_sim, dungeon_sim, north_raid_sim (14 raiders, 0 soldiers lost), map_sim 20/20 (greycrag_pass 4:27, 2 lost).
- **Not checked**: hand play, phones/Safari, the Windows exe + zip (still the A1 task on Jamie's PC: it has no tech tree yet), a raider breaking a wall in real play on a real map (covered by the test ring only), the balance of the new costs (numbers are first guesses).

## Villagers, jobs, impressiveness, desires (2026-12-04, branch `claude/villager-jobs-5f82is` from origin/main aceb29a)
Branch name: the session requires `claude/villager-jobs-5f82is` (not plain `claude/villager-jobs`); nothing is pushed to main or the site until Jamie says "push".

### Step 0: baseline on aceb29a (before any code change; Linux, Godot 4.7.2, SHA-512 checked, `--import` exit 0)
Every suite passes, 4 in parallel: achievements 30, army 73, auto_defend 11, building_hp 45, camera 44, caves 29, difficulty 49, dungeon 155, economy 81, finish_walls 16, grid_model 33, hostiles 18, influence 48, live_production 15, maps 38, menu 60, nav 16, neutral_camps 56, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, scene 38, settings 19, settlements 85, sfx 158, shop 75, tech_tree 127, touch 17, tutorial_quests 69, walkers 14, walls 48, window 52 (35 suites, 0 failures). Sims: balance_sim PASS (Mossy Hollow cleared 4:21, 1 lost; Pop 5/6 at 0:58 with 5 workers), raid_sim PASS (house 36/40), dungeon_sim PASS, settlement_sim PASS, north_raid_sim PASS (14 raiders, 0 lost, lowest Keep 142), map_sim: see end of this section when done.

### Design (written BEFORE code; questions a-e in the chat are open, defaults in brackets)
**Switch.** Everything new lives behind the existing village-mode switch (`Village.on()`; ON in the real game, OFF when a script is the main loop; new suites set `Village.forced = 1`). With it off, `economy.jobs == null` and every old line runs untouched, so old suites and sims keep their exact numbers. `workers` stays in `buildings.json` (it now means "job slots"); I add `"job": "farmer"` next to it. Nothing is removed from the data.

**Data.** `data/jobs.json`: `jobs` [{id, name, icon}] = farmer, woodcutter, miner, trader (Farm -> farmer, Woodcutter -> woodcutter, Quarry -> miner (stone), Market -> trader (gold; there is no gold mine, so the "stone/gold" miner is Quarry + Market's trader)); `start_villagers` 2 (arrive with the Keep/Outpost); `immigration` {seconds 20, min_food 10, welcome 4}; `leaving` {overcrowd_seconds 20, starve_after 10, starve_seconds 15}. `data/impress.json`: standing weights, event points, decay, `levels` (threshold, name, effects). `data/desires.json`: desires with weight, test name, per-group weight multipliers, output curve.

**Pool (scripts/jobs.gd, class Jobs, one per city, owned by `economy.jobs`, no back-reference so no RefCounted cycle).** `pool` = villagers living in the city; `assigned {job: n}`; `slots(job)` = sum of `workers` of that job's buildings; invariant `assigned[j] <= slots(j)` (a removed building returns the extra people to idle); `idle() = pool - sum(assigned)`. `+` is enabled when idle > 0 and a free slot exists; `-` when assigned > 0.
- **Production.** Per job the assigned people fill the job's ACTIVE buildings (needs_adjacent met) in building-id order. Building output = `produces x filled/slots x tech rate_mult x mood_mult(job)`. A producer with no `job` keeps full output. With assigned == slots and mood_mult 1 this equals the old numbers exactly (test: same stock after 60 s as a legacy Economy on the same buildings). Hunger rule unchanged (only Food producers work at 0 Food).
- **Population accounting.** `pop_used = pool + soldiers + reserved`; `eaters = pool + soldiers` (idle villagers eat too); capacity unchanged (Houses). Placing a building no longer asks for free pop ("Need a House" stays only in legacy mode and for Barracks orders). Demolishing a House is allowed: the extra people leave slowly (below).
- **Soldiers** [stay Barracks-trained, share House room and Food as now].
- **Immigration.** Progress `arrive += dt / (seconds / speed)` while all hold: free House room (`capacity - pop_used >= 1`), `pool < cap_for_level`, Food stock >= 10 and net Food >= 0, impressiveness >= 4. At 1.0 a villager arrives (idle) with a news line. `speed` and `cap_for_level` come from the impressiveness level (below).
- **Leaving.** Over capacity: one villager leaves per 20 s (idle first, then the job with most people). Food at 0 with net < 0: after 10 s one villager dies/leaves per 15 s. Never all at once; stops when the cause is gone; soldiers never leave.

**Impressiveness (scripts/impress.gd, one per city).** `value = standing + bonus`.
- *Standing* (recomputed from the buildings): Keep/Outpost +3, each other building with HP +0.5 (max 20 counted), each distinct building type +1.5 (variety), Monument [if Wonder = yes] +25.
- *Bonus* (events, times `witness = clamp(pool/4, 0.25, 1)` so an empty town impresses nobody): tech finished +6, cave cleared +10, camp won +12, raider killed by soldiers +1.5, dungeon boss +15, desire turned from unmet to met +1; continuous +0.02 x pool per second while mean mood >= 70. Bonus decays 0.05/s starting 45 s after the last gain, never below 0.
- *Levels* (data, tuned by `tests/impress_sim.gd` so a normal opening reaches level 1 near minute 5-8): L0 (<30): villager cap 8, immigration x1; L1 Noticed (30): cap 16, x1.5; L2 Admired (70): cap 32, x2, +1 influence radius (territory `impress_bonus`), unlocks the Monument in the shop (new goal type `impress`); L3 Legendary (130): no cap, x3, +2 radius. A level change shows a news line + sound.
- HUD: a star + 28 px bar + number in the stock bar row (between the resources and Pop); hover/long press shows "Admired 74 -> Legendary at 130".

**Desires (scripts/desires.gd) [per JOB GROUP, plus Idle]**: each group has a mood 0-100. Desires: shelter (everyone has room: pop <= capacity and a House exists) 30, food (not hungry and Food >= 5) 40, wood (Wood >= 5) 10, safety (only after the first raid, until 90 s after the last raider is gone: >= 2 soldiers or a Watchtower or >= 8 wall pieces) 20, market (a Market stands) 10, rest (Ponds x 8 >= villagers) 10; per-group multipliers (traders x2 market, farmers x1.5 rest, miners x1.5 safety, woodcutters wood x0). `target = 100 - sum(weight x unmet)`; mood moves 1.5/s toward it. Output multiplier = 1 when mood >= 60, else 0.5 + 0.5 x mood/60. Unmet desires: red icon in the panel (hover shows "Farmers want a Pond to rest"), a red "!" badge on the People button. Workers never refuse; unhappy only means slower [(b) open: leave when mood is below 15 for a minute].

**Save (version 6).** Per city (home at the top level, every Settlement entry), all optional: `jobs` {pool, assigned {job: n}, arrive, leave, starve}, `impress` {bonus, grace, level, seen types}, `desires` {mood {group: n}, raid_until}. An older save (<= 5) loads with `pool = old workers_used`, `assigned = every slot filled`, mood 100, bonus 0: the same production as before. A save without village mode writes none of the keys.

**UI (all 256 x 256, must end above y = 208 where the 48 px toolbar starts).**
- People panel (scripts/jobs_panel.gd), same shape as the research panel: 212 px wide, centred, top = stock bar height + 2, at most 190 px tall: title row "People" + x (11x10) [14 px]; status "Pop 8/10  Idle 2  Mood 74" [10 px]; 4 job rows 18 px each: icon 16 | "Farmer 1/2" over "+0.5 Food/s" | `-` and `+` buttons 14x11; a row of 6 desire icons (8 px) per group on hover or a second page [~50 px]; impressiveness bar + level line [18 px]; hover info line [10 px]. About 150 px. Hold a button to repeat (touch); Esc, x or V closes it.
- Open it with V or the new "People" HUD button (row under the army buttons, shows idle count; red "!" when a desire is badly unmet). The map ignores clicks on it (ui_blockers), like the research panel.
- Walkers: one per FILLED slot (still max 16), plus idle villagers standing at House doors.

**Tests (each fails on the old code first).** `tests/test_jobs.gd` (pool, slots, equal-to-legacy production, clamping, growth, shrink), `tests/test_impress.gd`, `tests/test_desires.gd`, `tests/test_people_panel.gd` (fit, click, touch hold, disabled states, Esc); test_save / test_save_v2 updated for version 6 plus an upgrade test; `tests/impress_sim.gd` prints impressiveness over a normal opening; balance_sim gets a `--village` flag that plays the same opening with auto-assignment so the old and new tables can be compared.

### Jamie's answers (one batch): a1 b2 c1 d1 e3
- (a) desires per JOB GROUP (+ Idle). (b) **unhappy people can leave**: a group whose mood stays below 15 for 60 s loses one person, then one more every 30 s while it stays below (they never refuse work; low mood also slows output). (c) soldiers stay trained at the Barracks. (d) one pool per city, shared stockpile. (e) **Wonder (Monument) plus the usual buildings contribute, B&W2 style**: every building type has its own `impress` value in `buildings.json` (bigger / grander buildings count more, decorations count a little, the n-th building of one type counts less: each extra one x0.8), plus a variety bonus per distinct type, and the Monument is worth a lot. This replaces the flat "+0.5 per building" of the design above.

### Step 2: job pool replaces fixed workers (done)
- New `scripts/jobs.gd` (class `Jobs`, one per city in village mode, `economy.jobs`), `data/jobs.json`, and `"job"` next to `"workers"` on Farm (farmer), Woodcutter (woodcutter), Quarry (miner), Market (trader). `workers` stays in the data (= slot count).
- `economy.gd`: with `jobs` set, `pop_used = pool + soldiers + reserved`, `eaters = pool + soldiers`, a building makes `produces x filled/slots x mood`, placing a building no longer asks for free population, a House can be demolished (people leave slowly, step 3). With `jobs == null` every line is the old one.
- `walkers.gd`: `replan()` (villager list only) and one walker per FILLED slot when `jobs` is set; `town.gd` creates the Jobs only when `Village.on()`.
- New `tests/test_jobs.gd`: 95 checks, incl. "same stock after 60 s as the old fixed-worker economy on the same buildings" (identical to 1e-6) and "same Pop / workers / eaters". The suite cannot run on the old code (no `Jobs` class), like earlier new suites.
- Check after the step: test_economy 81, test_walkers 14, test_live_production 15, test_scene 38, test_shop 75 pass; balance_sim PASS, Mossy Hollow still 4:21, 1 lost.
- Note: a new `class_name` needs `godot --headless --path . --import` once before headless runs find it.

### Step 3: growth and shrink (done)
- Logic is in `jobs.gd` `tick()` (called from `economy.tick`, so every driver runs it): progress `arrive += dt x speed / 20 s` while House room >= 1, the villager cap of the level is not reached, `welcome` (impressiveness) is true, and the Food stock >= 10 with net Food >= one more mouth's upkeep (checked every 0.5 s). Newcomers are idle. Progress is kept while a gate is shut.
- Leaving: over capacity one per 20 s (idle first, then the biggest job group); Food 0 and no income: after 10 s, then one per 15 s; a group below mood 15: after 60 s, then one per 30 s. Soldiers never leave. `town.gd` shows "A villager arrives (n)" / "A villager left: no House room / no Food / unhappy".
- New `tests/test_growth.gd`: 41 checks (arrival timing, speed, every gate, kept progress, overcrowd, biggest-group rule, soldiers stay, hunger timing and recovery, unhappy timing and restart, never all at once).

### Step 4: People panel (done)
- `scripts/people_panel.gd` (opens with **V** or the HUD **People** button, which shows "N idle" and turns gold while an idle villager has a free slot): 212 px wide, centred under the stock bar, 162 px tall now (190 px is the limit; the impressiveness row of step 5 adds 18). Rows: Farmer / Woodcutter / Miner / Trader / Idle, each with an icon, `name n/slots`, a dim line (what the job makes now, "no slots: build a Farm", "(1 not working)"), and `-` `+` buttons 14 x 11 px. A button acts on press and repeats while held (0.45 s, then every 0.12 s), which is also the touch way (Godot turns touch into mouse presses). Disabled states: `-` with nobody on the job, `+` with no idle villager or no free slot; hovering a disabled `+` explains why. Esc, the x button, V or the People button close it; opening Research closes it and the other way round; the quest panel hides under it; clicks on it never reach the map (ui blocker).
- A new hint "Press V: send idle villagers to work" (shows while an idle villager has a free slot, 8 s, then done for good).
- Art (`make_people()` in `tools/make_sprites.py`, palette check PASS): `icons/job_farmer|woodcutter|miner|trader|idle` (16 x 16), `ui/people`, `ui/icon_star`, `ui/want_shelter|safety|rest` (8 x 8). Old PNGs re-encoded by Pillow were restored with `git checkout`; only the new files and their `sprite_hashes.json` entries are kept.
- `tests/test_people_panel.gd`: 51 checks (off without village mode, fit and size, buttons, disabled states, hold, close paths, exclusivity, map ignores the panel, hint). Screenshots: `screenshots/people_panel.png`, `people_hud.png` (`tests/people_shot.gd`).
- Old test changed: `tests/test_tutorial_quests.gd` step 5b added: after the first Farm the new People hint shows for 8 s before the woodcutter hint (the two start villagers are idle). Intended behaviour change.

### Step 5: Impressiveness + Monument (done)
- `scripts/impress.gd` (class `Impress`, one per city, `town.impress`), `data/impress.json`. **value = standing + bonus.** *Standing* (B&W2 style): every building type has its own `"impress"` in `buildings.json` (Keep 3, Outpost/Camp Hall 2, Research 2, Manor 2.5, Market/Barracks 1.5, Watchtower 1.2, House/Farm/Quarry 0.8, Pond 0.6, Storehouse/Woodcutter 0.5, Gate 0.4, Stone Wall 0.1, Road/Wall 0.05, **Monument 25**); the n-th building of a type counts x0.8^(n-1); each distinct type worth >= 0.4 adds +1 variety. *Bonus* (events x witness = clamp(villagers/4, 0.25, 1), 0 with nobody home): tech +6, cave cleared +10, camp won +12, raider killed +1.5, Monument built +10; happy villagers (mean mood >= 70) +0.01 per villager per second; after 45 s without an event the bonus decays 0.05/s; capped at 150.
- **Levels** (real effects, applied every tick): Unknown (0): villager cap 8, newcomers x1; **Noticed (45)**: cap 16, x1.5; **Admired (95)**: cap 32, x2, +1 influence tile (`territory.impress_bonus`), unlocks the **Monument** (`needs_impress`, "Needs Admired", greyed in the shop and refused by `check_place`); **Legendary (170)**: no cap, x3, +2 tiles. Below 4 points nobody moves in (`welcome`). A level-up shows "Admired! Impressiveness 96 +1 influence".
- **Monument** (new, `village_only`: the catalog skips it unless village mode is on, so old suites keep their button counts): 3x3, 120W 100S 60G, 120 HP, unique, influence 4; art `buildings/monument.png` (+ hit flash + toolbar icon) from `make_monument()`.
- **HUD**: `scripts/impress_meter.gd` in the stock bar just left of Pop: star + 24 px bar toward the next level + number; hover shows "Noticed 47 -> Admired 95" in the status line, a click opens the People panel, which now has a star row with the level text and a 70 px bar (panel 180 px tall, limit 190).
- Hooks: `village.gd` `impress_event()` (caves, camps, raiders via `army.unit_died`, wonder), `main._on_research_finished`, `town.tick` (tick + apply), `shop.locked_ids`.
- **Numbers vs the target**: `tests/impress_sim.gd` plays the balance_sim opening in village mode, then Research + Masonry, Market, Houses, a second Farm, idle villagers sent to free slots (food first): value 16.8 at 1:49 (army ready), 33.5 after the cave at 2:20, **Noticed at 5:58** (after Masonry), villagers stuck at the level-0 cap of 8 until then, 12 by 7:00 and 14 by 9:00. PASS needs the first level in 5:00-8:00 and the pool never above the cap before it.
- **Village-mode balance_sim, old code vs new** (the old table 4:21 is without village mode; village mode adds quest rewards and removes nothing else): old code in village mode: Mossy Hollow cleared 2:09, 1 lost, Barracks at 0:33. New code (`balance_sim.gd -- --village`, idle villagers sent to free slots): cleared 2:20, 2 lost, Barracks at 0:43. That is +8.5%: the two start villagers work at once, but more arrive only every 20 s, where the old fixed workers were free the moment a building stood. Under 10%, so no stop.
- Tests: `tests/test_impress.gd` 103 checks (data, standing with repeats/variety/Monument, witnesses, grace + decay + cap, happy trickle, levels and every effect, Monument lock + shop + placement + wonder bonus, events in a real game, meter and panel fit). All 35 old suites + test_jobs 95, test_growth 41, test_people_panel 51 pass.

### Step 6: Desires per job group (done)
- `scripts/desires.gd` (class `Desires`, one per city, `town.desires`, village mode only) + `data/desires.json`. One **mood** (0-100) per job group (Farmer, Woodcutter, Miner, Trader, Idle), per Jamie's answer a1. Every desire has a weight; `target mood = 100 - weights of the group's unmet, active desires x the group's multiplier`; the mood walks toward it at 1.5 points/s (never jumps). Checked twice a second.
- Desires (weight): **a home** 30 (people fit the House room), **food** 40 (not hungry and Food >= 5), **firewood** 10 (Wood >= 5; Woodcutters x0), **safety** 20 (only from the first raider until 90 s after the last one is gone; met by 2 soldiers, or a Watchtower, or 8 wall pieces; Miners x1.5), **a Market** 10 (from 3 villagers; Traders x2), **rest** 10 (a Pond per 8 villagers, from 4 villagers; Farmers x1.5).
- Effects: **output** of a job = 1.0 while mood >= 60, then falls to 0.5 at mood 0 (`jobs.mult`, read by `production_rates`; content villagers = exactly the old numbers). **Leaving** (step 3, now fed by real moods): a group under 15 for 60 s loses one, then one per 30 s. A farmer can reach it only with almost everything unmet (home + food + wood + safety + Market + rest). **Impressiveness**: happy villagers already trickle points; a want that was unmet for 20 s and then gets met gives a `desire` event (+1 x witnesses) and "Villagers are glad: food".
- UI: in the People panel every row shows 8 x 8 icons (red-orange) for what that group wants and lacks, the group name turns amber under mood 60 and red under 30; hovering a row reads "Farmers want food: keep Food over 5 (mood 30)"; the HUD People button gets a "!" and a red tint when a group with people is under mood 40. Panel stays within 190 px. Art reused: `ui/icon_food`, `ui/icon_wood`, `ui/shop`, plus the step-4 `want_shelter|safety|rest`.
- `tests/test_desires.gd`: 117 checks (data/icons, weights per group, target + output math, each desire's own test and edge values, the safety window, moods move slowly and settle, output follows mood and one group does not touch another, leaving via real moods, cheer rules, save/load of the state, town + People panel + button + impressiveness hook). Cannot run on the old code (new class).
- Checks after the step: all 36 old suites + the new ones pass (test_save_v2 failed once while 4 suites ran in parallel because they share `user://` files; alone it passes 42/42, twice). `impress_sim` still PASS at 5:58, `balance_sim --village` still 2:20 with 2 lost (desires cost nothing at the start: no Market/Pond wanted below 3-4 villagers). Screenshots: `screenshots/people_desires.png`, `people_hud_unhappy.png`.

### Step 7: save version 6 (done)
- `SaveGame.VERSION` 5 -> 6. Per city (home at the top level, every Settlement entry) three optional keys: `jobs` {pool, assigned{job: n}, arrive, overcrowd, starve, founded}, `impress` {bonus, grace, level}, `desires` {mood{group: 0..100}, raid_left}. `check_state` validates their shapes (`_jobs_ok`, `_impress_ok`, `_desires_ok`), so a hand-edited file is refused with "Save file is broken" before the scene reloads. A game without village mode writes none of them and reads them as absent.
- Load: `village.after_load` calls the new `Town.load_village(s)` for every city. With `jobs` the pool comes back exactly (assignments clamped to the slots and never above the pool; progress values clamped; moods 0..100; impressiveness bonus capped, level worked out from the value so no level-up pop-up); **without `jobs` (versions 1-5)** the pool = as many villagers as the old fixed workers, every slot filled, no bonus, every mood 100, which plays exactly like the old economy (same production rates, Pop used and eaters, checked). One deliberate addition: an old save with a Keep but no workplace yet gets the 2 start villagers, otherwise its first Farm could never be staffed (new villagers need Food income first).
- `tests/test_save_v6.gd`: 54 checks (no village keys without village mode, home + Settlement round trip through a real file, versions 5 and 4 load like the old game, nine kinds of broken value refused, odd values made safe).
- Old test changed: `tests/test_neutral_camps.gd` line 246 asserted "version == 5 and VERSION == 5"; it now asserts the current version (>= 5). Intended: the version bump.
- Flaky when 4 suites run in parallel (they share `user://` files / timing): test_save_v2 once, test_sfx once ("every voice busy"); both pass alone, repeatedly. Not caused by this work (neither touches jobs).

### Step 8: full run (Linux, Godot 4.7.2, headless; 4 suites in parallel, then the 2 flaky ones alone)
| Suite | Baseline (aceb29a) | Now |
|---|---|---|
| achievements | 30 | 30 |
| army | 73 | 73 |
| auto_defend | 11 | 11 |
| building_hp | 45 | 45 |
| camera | 44 | 44 |
| caves | 29 | 29 |
| desires | new | 117 |
| difficulty | 49 | 49 |
| dungeon | 155 | 155 |
| economy | 81 | 81 |
| finish_walls | 16 | 16 |
| grid_model | 33 | 33 |
| growth | new | 41 |
| hostiles | 18 | 18 |
| impress | new | 103 |
| influence | 48 | 48 |
| jobs | new | 95 |
| live_production | 15 | 15 |
| maps | 38 | 38 |
| menu | 60 | 60 |
| nav | 16 | 16 |
| neutral_camps | 56 | 56 |
| people_panel | new | 51 |
| pin | 38 | 38 |
| raids | 42 | 42 |
| research | 56 | 56 |
| review | 46 | 46 |
| save | 60 | 60 |
| save_v2 | 42 | 42 |
| save_v6 | new | 54 |
| scene | 38 | 38 |
| settings | 19 | 19 |
| settlements | 85 | 85 |
| sfx | 158 | 158 |
| shop | 75 | 75 |
| tech_tree | 127 | 127 |
| touch | 17 | 17 |
| tutorial_quests | 69 | 70 (+1) |
| walkers | 14 | 14 |
| walls | 48 | 48 |
| window | 52 | 52 |

**41 suites, 2265 checks, 0 failures** (35 old suites with the same counts except test_tutorial_quests 69 -> 70; 6 new suites: jobs 95, growth 41, people_panel 51, impress 103, desires 117, save_v6 54 = 461 new checks).

**Sims** (old = aceb29a, new = this branch; non-village sims never create a job pool, so they must be identical, and they are, line for line, apart from the speed timing line):
| Sim | Old | New | Result |
|---|---|---|---|
| balance_sim | Mossy Hollow cleared 4:21, 1 lost | 4:21, 1 lost, output identical | PASS |
| balance_sim --village (new flag) | old code with village mode on: 2:09, 1 lost, Barracks 0:33 | 2:20, 2 lost, Barracks 0:43 (+8.5%, under the 10% rule) | PASS |
| impress_sim (new) | - | first level (Noticed) at 5:58; 14 villagers by 7:30 | PASS |
| raid_sim | House lowest 36/40 | identical | PASS |
| map_sim (20 maps) | cleared 4:14-4:27 | identical table | PASS |
| settlement_sim | x1.2 4:21 / x1.0 4:19 | identical (only the speed line differs: 102 vs 112 us/tick, noise) | PASS |
| dungeon_sim | boss table | identical | PASS |
| north_raid_sim | 14 raiders killed, 0 lost, lowest Keep 142 | identical | PASS |

### Old tests changed (this chat) and why
1. `tests/test_tutorial_quests.gd`: step 5b added (69 -> 70). After the first Farm the new People hint ("Press V: send idle villagers to work") shows for 8 s before the woodcutter hint, because the two start villagers are idle. Intended behaviour change.
2. `tests/test_neutral_camps.gd` line 246: `version == 5 and VERSION == 5` -> `version == VERSION and VERSION >= 5`. Intended: save version 5 -> 6.
3. `tests/balance_sim.gd`: gained the `--village` flag, an `_auto_jobs()` policy and an `Imp` column; the default run is unchanged (output identical to the old one).
No other old test or sim was edited.

### What is NOT verified
- Hand play: nobody has played this with a mouse for a whole session. Headless tests, sims and 4 xvfb screenshots only (`screenshots/people_hud.png`, `people_panel.png`, `people_desires.png`, `people_hud_unhappy.png`).
- Phones and Safari: not tried. Touch relies on Godot's built-in touch-to-mouse emulation (the +/- hold-to-repeat is driven by button_down, tested with mouse events only).
- The Windows exe has not been rebuilt (do this on Jamie's PC after "push").
- The web build has NOT been exported or pushed (waiting for "push"). The site repo is untouched.
- Balance of growth, thresholds and desire weights is tuned by the sims only (impress_sim, balance_sim --village); a real player's pace may differ (first threshold at 5:58 in the sim; the target was 5-8 minutes).
- The 8 px desire icons are all tinted the same red-orange, so they are told apart by shape and by the hover line; readable in the screenshots at 3x, not tested on a small real screen.
- Pre-existing, not touched: the achievement toast can sit over the People panel's bottom info line for a few seconds.

### To do on Jamie's PC (after "push")
1. PowerShell: rebuild the Windows exe + zip from the merged main (Mono console export, as in the earlier chats), test it starts.
2. Open the live web game once and play 5-10 minutes: press V, send villagers to work, watch the star meter and the People button.

### Step 9: what happens on "push" (not done yet)
Merge `claude/villager-jobs-5f82is` into main (fast-forward), push main; export Web into `corner-kingdoms-site/public/game/`, smoke test, commit and push the site, check the Vercel deploy. Nothing of this has been done.


## Auto job assignment (2026-12-04, branch `claude/auto-job-assignment-dbypa3`, on top of `claude/villager-jobs-5f82is` f13b400)

### Step 1: state + baseline + design (done)
- **Branch state.** `claude/villager-jobs-5f82is` is NOT merged (origin/main = aceb29a). My branch was at aceb29a with no commits of its own, so I fast-forwarded it to f13b400 (the villager-jobs tip) and build on that. Nothing touches main, the site repo or Vercel.
- **Tooling.** Godot was not installed in this container: downloaded the official 4.7.2 Linux build from the godotengine/godot-builds release (SHA-512 matched `SHA512-SUMS.txt`), linked as `godot`, ran `godot --headless --path . --import` once (exit 0, no files changed).
- **Baseline (f13b400, 4 suites in parallel, no rerun needed): 41 suites, all pass, counts exactly as in the task list** (tutorial_quests 70; jobs 95, growth 41, people_panel 51, impress 103, desires 117, save_v6 54). Sims: balance_sim Mossy Hollow 4:21 / 1 lost; `balance_sim -- --village` 2:20 / 2 lost; impress_sim first level 5:58; raid, map, settlement, dungeon, north_raid PASS (outputs saved to compare later).

### Design (written before code)
**Where it lives.** `scripts/auto_jobs.gd` (`class_name AutoJobs`, RefCounted, pure logic, no UI, no reference to Jobs/Economy kept: every call gets the `Economy`; `e.jobs` is the pool). Numbers in `data/auto_jobs.json`. One `AutoJobs` per city, owned by `Jobs` (`jobs.auto`), because the latch has to tick with the pool (`Jobs.tick`, so every driver incl. the sims runs it) and be saved with it. The glue in jobs.gd is 4 small spots (create, tick, save, load). The panel and village.gd only call `AutoJobs`.

**One press (`run(e)`).** Loop: re-read the state, score every job, give ONE idle villager to the best job, repeat until nobody is idle or nothing scores. Never calls `remove`, never goes above `can_add`. Ties: the fixed job order of jobs.json (farmer, woodcutter, miner, trader). Pure function of the state: same state, same result.

**Which slot counts as free.** `can_add(job) == ""` AND an ACTIVE building of that job still has room (a Woodcutter with no Storehouse next to it has slots but makes nothing: the villager would just stand there, so Auto does not use that slot).

**Scores** (all numbers in data/auto_jobs.json; `explain(e)` returns the numbers per job so the choice can be read):
1. **Food first** (Farmer): if net Food (all mouths paid) < one mouth's upkeep + `surplus` (0.05/s), OR Food in `lookahead` (60 s: stock + 60 x net) is under `low_stock` (15): Farmer scores `top_score` (100), above anything else, as long as a Farmer slot is free. Because the check uses the state after the previous pick, one Farmer that fixes the shortage is not followed by a second one; if food is still short after the first, the second slot is filled as well.
2. **Need by stock** (Wood, Stone, Gold): `score = weight x need / (max(stock + lookahead x net, 0) + k)`. `weight`: wood 1.0, stone 0.8, gold 0.6; `k` 20; `need` = 1 normally, `1 + goal_bonus` (1.0) when the "goal" building is short of that resource. Goal = the cheapest building (by total cost, with the game's cost multiplier) that you cannot afford yet, taken from the data list `goal_buildings` (house, storehouse, farm, woodcutter, quarry, market, research, barracks, watchtower, manor); a building that is locked (tech/impressiveness), unique and already built, or not in the catalog is skipped. Techs are NOT counted (their costs are not reachable from Economy, not "easy"). Looking ahead (stock + 60 s of net income) is what makes each pick count: after one Woodcutter the Wood score drops, so the next villager goes to the next-lowest resource.
3. **Nothing wasted:** a job whose resource is at the storage cap (>= `full_fraction` 0.98 of the cap) scores 0; no free (working) slot = not a candidate; Trader needs a Market slot (that is simply "its slots"; nothing without a Market). Farmer when Food is fine: a tiny `base_score` (0.004, below every need score) so a villager still farms when no other job is open (more Food = more newcomers), 0 when Food is capped.
4. **Mood:** rule-2 score x `1 - mood_weight x (1 - jobs.mult)` (mood_weight 0.5; mult is 1.0 at mood >= 60 and falls to 0.5, so the score drops by at most 25%, "a little"). The Food-first score is not lowered.
**Feedback text (`describe(result)`):** "Auto: 2 Farmer, 1 Miner" (jobs.job_name, jobs order); nobody idle: "Nobody idle"; idle but no free slot: "No free slot: build a Farm" (the building of the best-scoring job ignoring slots; same wording as the panel's "no slots: build a Farm"); everything storable is full: "Storage full: build a Storehouse"; a job whose only buildings are inactive: "Woodcutter needs a Storehouse next to it".
**Latch** (`latch`, default OFF, `latch_seconds` 3): when ON and a villager is idle, `tick(e, dt)` runs the same fill at most once per 3 s (the first one right away after a quiet spell). Never removes anyone. Saved as optional key `auto` (bool) inside the existing per-city `jobs` save data; no new save version (6 is unreleased); a save without the key loads OFF. A latch assignment shows the same "Auto: ..." line; with nothing to do it stays silent (no spam).
**UI (title row only, so the panel keeps its height).** `People ....... [Auto] [Always OFF] [x]`: `Auto` (>= 12 x 10 px, press = one fill), `Always OFF/ON` toggle (gold + pressed look when ON). Hover info line: "Fills idle villagers: Food first, then what you lack" (shortened if it does not fit 204 px). The result line goes to the main message line and to the panel info line for 3 s.
**Shortcut key: NONE.** A is the camera's "left" key (`camera_rig.gd` KEYS_LEFT = [LEFT, A]); pressing it with the panel open would both scroll the map and assign villagers. Per the task: skipped. Open question for Jamie: another free key (e.g. G)?
**Sims.** `balance_sim --village` and `impress_sim` call the real `jobs.auto.run()` every tick (what a player who presses Auto at once would get); a `--latch` option uses the real 3 s latch instead. The old hand policy stays in the file only as a comment/option for the comparison.

### Steps 2-4: scoring class, panel button, latch + save (done, one commit; sims in step 5)
- **Built:** `scripts/auto_jobs.gd` (class `AutoJobs`, pure logic), `data/auto_jobs.json` (every number + an explanatory "info"), `tests/test_auto_jobs.gd`. Glue: `jobs.gd` owns `auto` (creates it, ticks the latch in `tick()`, `auto_assigned` signal, `"auto"` bool in `save_state`/`load_state`/`load_default`), `save_game.gd` `_jobs_ok` (auto must be true/false or missing), `people_panel.gd` (Auto + Always buttons in the title row, hover tips, result line; `_building_of` now asks `AutoJobs.building_name` so the "no slots: build a Farm" hint and the Auto hint share one source), `village.gd` (`auto_assigned` -> news line). No new save version (still 6); old saves load with the latch OFF.
- **Decisions made while building:**
  - Two buttons, not one: `Auto` (press = one fill) and `Always OFF/ON` (the latch; gold text + pressed look when ON). Title row only, so the panel did not grow: **177 px tall** (limit 190), buttons Auto 22 x 12, Always 48 x 12, x 11 x 12 (all >= 12 x 10), all inside the 212 px panel, which ends at y = 193 (toolbar starts at 208).
  - **No shortcut key.** A is the camera's left key (`camera_rig.gd` `KEYS_LEFT = [KEY_LEFT, KEY_A]`); a test asserts that A assigns nobody. Per the task, skipped. (If you want a key: G, F or Y are free; say so.)
  - Hover text "Fills idle villagers: Food first, then what you lack" fits (184 of 204 px); longest feedback line "Auto: 1 Farmer, 2 Miner, 1 Trader, 1 Woodcutter" is 186 px of the 202 px status line.
  - Result line: "Auto: 1 Farmer, 2 Miner" (+ " (2 idle)" when people are left), "Nobody idle", "No free slot: build a Farm", "Storage full: build a Storehouse", "Woodcutter needs a Storehouse next to it". It goes to the main message line and to the panel info line for 3 s. The latch shows the same line (only when it assigned someone).
  - Slots in a building that does not work (Woodcutter without a Storehouse next to it) are NOT used by Auto (jobs.gd would let a click assign there; the villager would just stand). Added after reading `Jobs._allocate`.
  - Techs are not part of the "goal building" (their costs are not reachable from Economy without more plumbing); the goal is the cheapest unaffordable building of `goal_buildings`. The shop's unlock state is not consulted either (Auto cannot see it), so the goal may name a building the shop has not unlocked yet.
- **Tests:** `test_auto_jobs.gd` 188 checks, green. Old suites touched by the glue re-run: people_panel 51, jobs 95, growth 41, desires 117, impress 103, save 60, save_v2 42, save_v6 54, tutorial_quests 70, touch 17 (all unchanged). Full table in the final step.
- **"Seen failing on old code":** the suite needs the new class (`AutoJobs`, `jobs.auto`, `panel.auto_button`), so it cannot run on the old code (accepted). Instead I broke the new logic on purpose, one rule at a time (mutation test, script kept in my scratchpad, original restored and diffed after each), and checked that the suite fails: food rule off (14 checks fail), food stock rule off (2), food net rule off (3), capped not zero (5), need ignores stock (4), need ignores production lookahead (1), slots not limited to working buildings (2), one stale pick for all villagers (6+), mood ignored (2), ties go last (2), takes people off first (14), slot check removed (24), latch interval 0 (4), latch ON by default (12), goal ignored (1), goal ignores unique (1), no storage-full text (1). Two checks were too weak on the first try (the goal bonus hid the stock rule; the "next villager" check hit a full slot instead of testing the production lookahead); fixed and re-mutated until each mutation is caught.

### Step 5: sims with the real Auto instead of the hand policy (done)
- `balance_sim -- --village` now calls the real `jobs.auto.run()` every tick (a player who presses Auto at once). Options: `--latch` (the real Always switch, 3 s), `--hand` (the old policy, kept for comparison). The village log line now also prints the job counts (`jobs F1 W2 M2 T0`), so two policies can be diffed line by line. Default (non-village) output is untouched.
- `impress_sim` gets the same options plus `--pure`. Its old policy had two parts: "food first by moving people" (a removal) and "idle -> first free slot". Auto never removes, so the default run is **Auto + the player's hunger fix** (when Food is short, a Farmer slot is free and nobody is idle, the player moves one villager to the Farm), `--pure` is Auto alone.

| Sim | Hand policy (before) | Real Auto, pressed every tick | Real Always switch (3 s) | Change |
|---|---|---|---|---|
| `balance_sim --village`: Mossy Hollow cleared | 2:20, 2 lost, Barracks 0:43 | 2:20, 2 lost, Barracks 0:43 | 2:20, 2 lost, Barracks 0:43 | 0 % (every log line identical, incl. the job counts: Auto picks Farmer, Woodcutter x2, Miner x2 like the old order, because Wood and Stone are both near 0 and Wood weighs more) |
| `impress_sim`: first level (Noticed) | 5:58, 14 villagers at 7:30, level held | 5:58, 14 villagers at 7:30 (identical lines to 12:00) | 5:58, same | 0 % (must be 5:00-8:00: PASS) |
| `impress_sim --pure` (Auto only, nobody ever moved by hand) | - | first level still 5:58 (PASS), but **the village starves afterwards**: Food 0 from 7:00, villagers 14 -> 4, level lost at 8:18 (Unknown), 7 villagers at 12:00 | - | see below |
- **Finding (real, tell Jamie):** at 4:07 the Market opens 2 Trader slots and the 2 idle villagers take them (Food was short but there was no Farmer slot, so Auto correctly used the open slots). At 4:23 the second Farm opens a Farmer slot, but nobody is idle, and Auto never takes anyone off a job, so the slot stays empty, Food net stays -0.05/s, stock hits 0, villagers leave. This is a consequence of the "never removes" rule, not a scoring bug: a human moves one Trader to the Farm (that is the "hunger fix" in the sim, and with it Auto = the old policy exactly). I did NOT change the economy or drop the rule. What I added instead: **a Food hint** (`AutoJobs.food_warning`): while Food is short and Auto cannot fix it, the panel's default info line says "Food short: put someone on the Farm" (a Farmer slot is free) or "Food short: build a Farm". Open choice for Jamie: let Auto HOLD villagers back (keep them idle) while Food is short and no Farmer slot exists, so the next Farm gets them; costs a little output while waiting. Not built.
- The stop rule ("worse by more than 10 %") is not triggered: both headline numbers are 0 % different. Raid, map, settlement, dungeon and north_raid sims do not use village mode; compared in the final run.

### Step 6: full run, screenshots, README (done)
**Suites** (Linux, Godot 4.7.2 headless, 4 in parallel; `test_save_v2` failed once only because it ran in parallel and passed alone, the known flake). **42 suites, 2461 checks, 0 failures.**
| Suite | Baseline (f13b400) | Now |
|---|---|---|
| achievements 30, army 73, auto_defend 11, building_hp 45, camera 44, caves 29, difficulty 49, dungeon 155, economy 81, finish_walls 16, grid_model 33, hostiles 18, influence 48, live_production 15, maps 38, menu 60, nav 16, neutral_camps 56, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, scene 38, settings 19, settlements 85, sfx 158, shop 75, tech_tree 127, touch 17, tutorial_quests 70, walkers 14, walls 48, window 52 | same | **same (35 suites, no count changed)** |
| jobs 95, growth 41, people_panel 51, impress 103, desires 117, save_v6 54 | same | **same** |
| **auto_jobs** | new | **196** |

**Sims** (old non-village sims compared line by line with the baseline run; timing lines ignored):
| Sim | Before | Now |
|---|---|---|
| balance_sim | Mossy Hollow 4:21, 1 lost | identical |
| raid_sim, map_sim (20 maps), settlement_sim, dungeon_sim, north_raid_sim | PASS | identical output, PASS |
| balance_sim --village | 2:20, 2 lost (hand policy) | 2:20, 2 lost (real Auto, and real Always switch) = 0 % |
| impress_sim | first level 5:58 (hand policy) | 5:58 (real Auto; and real Always switch) = 0 %, PASS (5:00-8:00) |
| impress_sim --pure (Auto alone, nobody fixes hunger by hand) | - | first level 5:58, then the village starves (see step 5) |

**Screenshots** (`tests/auto_shot.gd`, xvfb, 256 x 256, looked at at 3x): `screenshots/auto_panel_off.png`, `auto_panel_pressed.png`, `auto_panel_latch_on.png`, `auto_panel_food_hint.png`.
- Looks right: title row `People [Auto] [Always OFF] [x]` is neat; Always ON is clearly different (gold border + gold text, pressed look); nothing clipped; the longest result line "Auto: 1 Farmer, 1 Woodcutter, 2 Miner, 1 Trader" fits both the panel info line and the message line (it ends about 20 px before the toolbar icons); the "Food short: put someone on the Farm" hint is amber, readable.
- Things to know: (1) after a press the result line keeps the panel info line for 3 s, so hovering a button in that time shows the result, not the button's tip (the tips themselves were read in the earlier shots); (2) the tutorial hint ("Press B to open the shop") and the status text are the existing ones, untouched; (3) with 0 free slots and idle people the panel keeps showing "Idle n / waiting for work" (existing).
- README: one bullet added in the villagers section. No art was needed (text-only buttons), so `tools/make_sprites.py` and `sprite_hashes.json` are untouched.

### Old tests changed in this chat
None of the 35 old suites was edited. Changed old files, all sims: `tests/balance_sim.gd` (village policy = real Auto, `--latch`, `--hand`, job counts in the village log line; default non-village run untouched, output identical) and `tests/impress_sim.gd` (same options + `--pure`; the player's hunger fix is now explicit). `scripts/people_panel.gd`'s `_building_of` now calls `AutoJobs.building_name` (same text); test_people_panel still 51.
New files: `scripts/auto_jobs.gd`, `data/auto_jobs.json`, `tests/test_auto_jobs.gd`, `tests/auto_shot.gd`, 4 screenshots.

### What is NOT verified
- **Hand play.** Nobody has played with Auto in a real session. Headless tests, sims and 4 xvfb screenshots only. Whether the Auto choice FEELS right to a human (weights 1.0 / 0.8 / 0.6, k 20, 60 s lookahead, goal bonus x2, Food line 15) is untested; they are in `data/auto_jobs.json`.
- **Never removes** is what you asked for, and the sims show its cost (step 5): if a Farm opens while everybody works elsewhere, Food can spiral unless the player moves someone. A hint covers it; "hold villagers back while Food is short" is not built.
- The goal building ignores the shop's unlocks and techs (see step 2-4 notes).
- Phones, Safari, real touch: not tried; clicks tested with mouse events only (Godot's touch-to-mouse). Buttons are 22 x 12, 48 x 12 and 11 x 12 px at 1x.
- The latch ticks in game time (`Jobs.tick`); with the game paused (menu open) it does nothing; not separately tested in the real pause path.
- A Settlement's own latch works through the same code and the news line gets the city prefix when off screen; only the home city's latch is tested through the scene.
- The Windows exe and the web build are NOT rebuilt (waiting for "push"); the site repo is untouched.
- Upstream: `claude/villager-jobs-5f82is` is still UNMERGED. This branch contains it (f13b400) plus this work; merging this branch into main would bring both.

### Step 9: "push" (Jamie said push; done 2026-12-04)
- **Game repo:** `claude/auto-job-assignment-dbypa3` (which contains `claude/villager-jobs-5f82is`) fast-forwarded into `main`: `aceb29a..8dd6cff`, pushed. Nothing else on main.
- **Web export:** downloaded the official 4.7.2 export templates (1.28 GB, SHA-512 matched), installed only `web_nothreads_release.zip`, `godot --headless --path . --export-release "Web" build/web/index.html` exit 0 (pck 1,218,112 bytes; `build/web` is git-ignored here).
- **Smoke test** (headless Chromium, phone viewport 390 x 844, touch on, local server): console shows Godot 4.7.2, WebGL 2.0, single-threaded, `window: web build`, catalog with 17 types incl. the Monument (village mode ON), the map and dungeons lines; no errors, one harmless "AudioContext not allowed to start" warning (no user gesture yet). A touch tap placed the Keep (quest "Place your Keep!" done), V opened the People panel ("Food short: build a Farm" hint shown), tapping Auto gave "No free slot: build a Farm", tapping Always switched it to ON. A real farm + villagers flow was not driven in the browser (the shop has to unlock buildings first).
- **Site repo:** `public/game/` replaced by the new build (only `index.pck` and one number in `index.html`'s `GODOT_CONFIG` changed; line endings kept CRLF to keep the diff small), commit `bcf83b0`, pushed to `main` (`8cf8744..bcf83b0`). Vercel status for that commit: see the chat for the final state.
- Still NOT done: the Windows exe + zip (needs Jamie's PC with the Mono console export), hand play on the live site, real phone check.

## Auto: issues review (2026-12-04, branch `claude/corner-kingdoms-auto-issues-mlksb9` from main 72b7da9)
Jamie's list of 10 known issues with the new Auto button + Always latch, plus what I found (most of it on the phone). "fix" = fixed here with a test or measurement seen failing first; "ask" = only described, with a recommendation; nothing goes to main, the site or Vercel.

### Step 1: baseline (done)
- `git fetch`: origin/main = 72b7da9 (no newer commit). The branch started at 72b7da9.
- Godot 4.7.2 Linux build from godotengine/godot-builds (SHA-512 matched `SHA512-SUMS.txt`), linked as `godot`, `--import` exit 0, no file changed. Web export templates (1.28 GB, SHA-512 `ca4d71c4...ca84079` matched); only `web_nothreads_release.zip` + `version.txt` installed, the archive deleted from my scratchpad afterwards.
- **42 suites, 2461 checks, 0 failures, 4 in parallel, no rerun needed; every count exactly as in the task list** (auto_jobs 196).
- Sims: balance_sim 4:21 / 1 lost; `--village` 2:20 / 2 lost (also `--village --latch`); impress_sim first level 5:58 (also `--latch` and `--pure`); raid, map (20 maps), settlement, dungeon, north_raid PASS. Outputs kept to diff against at the end.
- Baseline web export: `index.pck` 1,218,112 bytes, the same size as the live site's build (bcf83b0).

### Step 2: the issue list (ranked; final status)
Severity: **High** = can ruin a game; **Medium** = real harm to play or a real risk; **Low** = annoying or cosmetic; **Info** = a fact to know.
Phone check of the CURRENT live build (Playwright Chromium, iPhone 13 preset = 390 x 844 css, dpr 3, touch): the whole flow works by touch (Keep, shop, Farm, House, Storehouse, Woodcutter, People, Auto -> "Auto: 1 Farmer, 1 Woodcutter", Always ON, Quarry, both newcomers become Miners by themselves), console: 0 errors.

| # | Issue | Severity | Status |
|---|---|---|---|
| 2 | Auto never takes anyone off a job, so a village can starve (impress_sim --pure: Market's 2 Trader slots take the 2 idle at 4:07, the 2nd Farm at 4:23 finds nobody idle, Food 0 at ~7:30, villagers 7 -> 4, level lost at 8:18). Note: the earlier PROGRESS line said "14 -> 4"; the --pure log peaks at 7 (14 is the default run's count) | Medium-High | **asked**: flag `hold_back_when_food_short` built + tested, OFF; recommend ON (step 5) |
| 1 | People panel touch targets tiny: Auto 22x12, Always 48x12 (46x12 when ON), x 11x12, - / + 14x12 logical px. **Measured on the phone emulation: the game is drawn at 1.33x on a 3x iPhone, not 1.52x** (integer stretch: 1170 device px / 256 = 4 device px per game px = 1.33 css px), so Auto is 29x16 pt, x 15x16 pt (guides: 44-48) | Medium | **fixed** (step 3: 16 x 16+ hit areas, test seen failing; phone 45/45 edge taps on iPhone 13 and Pixel 7, step 6b); a bigger phone redesign: **asked** |
| N7 | (new, found by the phone edge taps; desktop too) **Stuck hold-repeat:** "-" on the last Farmer (or "+" on the last free slot) greys that button out during its own press, Godot then ignores the release, and the repeat keeps running while the panel is open: every Farmer that Auto / Always adds is taken off again within 0.12 s ("Auto: 1 Farmer" shown, Farmer 0/1 on screen); with Always ON it churns every 3 s | Medium | **fixed** (step 3; 4 checks failed first) |
| N1 | (new, phone) The 256 px game uses only 341 x 341 of a 390 x 844 phone screen (integer stretch, 60 % black). Scale depends on the phone: 1.33x on dpr 3 (iPhone), 1.5x on dpr 2, 1.52x on a Pixel 7 (dpr 2.625) | Medium | **asked** (phone redesign, step 7 questions) |
| 5 | Untested paths: latch while the pause menu is open, a Settlement's latch + news prefix through the real scene, Auto when the viewed city is a Settlement, Auto with the dungeon view shown | Medium (risk) | **fixed** (tests, step 4; each one shown to have teeth by a mutation) |
| 6 | Real farm + villagers flow never driven in the web build on a phone | Medium (risk) | **fixed** (browser, step 6b: 20-step touch flow, 0 console errors) |
| 4 | The "goal building" ignores the shop's quest unlocks (Market before 2 Farms, Research before Barracks + Market...), so Auto can save up for a building the shop has not unlocked. (Correction to the earlier note: building TECH locks were already respected: research.gd sets `economy.tech_lock` for every city and `goal_of` checks it.) | Low-Medium | **fixed** (step 4: `goal_filter` from the shop; 5 checks failed first) |
| N5 | (new, phone, outside the panel) Other tiny targets: status-line icons shop 9x9, pin 9x9, menu 12x9 px (8x9 grip hidden on web); toolbar buttons 20x20 | Low-Medium | **asked** (step 7 questions) |
| 3 | After a press the result keeps the panel info line for 3 s: hovering (or tapping) another button shows the result, not its tip. Seen on the phone too: after tapping Always the line still says "Auto: 1 Farmer, 1 Woodcutter" | Low | **fixed** (step 4; on the phone: step 6b frame 14) |
| N2 | (new) Hover tips stick: leaving Auto/Always for an empty spot keeps that button's tip; the x button has no tip, so it shows whatever was hovered before | Low | **fixed** (step 4) |
| N3 | (new) The Always button is 48 px as "Always OFF" and 46 px as "Always ON", so the title row reflows and Auto jumps 2 px on every toggle | Low | **fixed** (step 3) |
| 7 | The achievement toast (y 176-194, z 5) covers the People panel's info line (y 178-190) and its bottom edge for 3 s (TOAST_SECONDS); same for the Research panel (ends y 204) | Low | **fixed** (step 6a; 5 checks failed first) |
| N4 | (new, phone) The panel's default line says "Hover a job...": a phone has no hover (a tap does the same) | Low | **fixed** (step 4: "Tap or hover a job...") |
| N8 | (new, found by the Settlement test) A Settlement's latch news has its city name in front ("Whispering: Auto: ..."): the longest possible line, "Whispering: Auto: 1 Farmer, 1 Woodcutter, 2 Miner, 1 Trader", is 234 px, the status line 202 px, so the end is clipped (typical lines like "Whispering: Auto: 1 Farmer" fit) | Low | **asked** (described, step 7) |
| N6 | (new, phone, pre-existing) After a tap on the map or on a building button the status line says "Tiles blocked" and a red ghost shows where the finger was (touch leaves the "mouse" at the last tap) | Low | **asked** (described, step 7) |
| 9 | test_save / test_save_v2 / test_sfx flake in parallel (shared user:// files); seen here also: test_save_v6 (shares test_savegame.json) and test_achievements (shares test_achievements.json with 5 suites) | Low (dev only) | **asked** (fix described in step 7; test_auto_jobs's own share fixed in step 5) |
| 8 | No shortcut key (A is the camera's left key) | Info | **asked** (G recommended, not added; step 7) |
| 10 | Windows exe rebuild, real phone + Safari, hand play | - | **not possible** from the cloud |

### Step 3: issue 1, touch targets (done) + N3 + N7
- **Change** (`scripts/people_panel.gd`): every button is drawn at its OLD size inside a bigger invisible hit area. A tiny `SkinBox` StyleBox (inner class) draws the old button texture at a fixed size, centred in whole pixels, whatever the button's real rect is; the Button itself (its rect = the hit area) takes the input. Title row buttons sit with 0 separation (their hit areas touch; the drawn buttons keep the old 4 px gaps); - / + likewise (drawn 2 px apart as before).
- **Measured** (logical px; pt on the iPhone 13 at the real 1.33x):

| Button | Before: hit = drawn | After: hit area | After: drawn |
|---|---|---|---|
| Auto | 22 x 12 (29 x 16 pt) | **26 x 16** (35 x 21 pt) | 22 x 12 |
| Always | 48 x 12 OFF / 46 x 12 ON (64 x 16 pt) | **52 x 16** both (69 x 21 pt) | 48 x 12 both (N3 fixed: Auto no longer moves) |
| x | 11 x 12 (15 x 16 pt) | **16 x 16** (21 x 21 pt) | 12 x 12 (1 px wider so the "x" centres on whole pixels) |
| - and + (8 buttons) | 14 x 12 (19 x 16 pt) | **16 x 22** (21 x 29 pt, the full job-row height) | 14 x 12 |
| Panel | 212 x 177, y 16-193 | **212 x 177, y 16-193 (unchanged)**; limit 190 tall, toolbar at 208 | title row 12 -> 16 px, the panel's column spacing 1 -> 0 (see step 6) |
- **Desktop look** (screenshots at 3x, before/after side by side): identical buttons; the title row is 4 px taller, the x and the - / + column sit 2 px further left, "People" is vertically centred on the buttons. Nothing clipped. The row text loses 2 px of width (no text got clipped in the shots).
- **Tests first** (`test_auto_jobs.gd`, new `test_touch_targets`, 28 checks failed on the old code: sizes 22x12 ... , drawn sizes, the 4 corners of a 16 x 16 square around every button reaching it, corner presses, Always ON resizing the row), then green.
- **N7 stuck repeat** (found here): new `test_hold_stops_when_disabled` failed 4 checks on the old code ("Auto right after: the Farmer it adds stays (0 after 0.5 s)"); fix: a press that greys out its own button starts no repeat, and a repeat stops when its button turns grey. test_people_panel's own hold test still passes (51).
- **Phone proof** (Playwright, iPhone 13 preset, 390 x 844 css, dpr 3, touch taps, 1 game px inside every edge of each hit area): flow Keep -> shop -> Farm, House, Storehouse, Woodcutter, Quarry -> People -> Auto -> Always ON -> 2 newcomers become Miners by themselves; then **45 checks, 0 failed**: Always at its 4 corners (OFF/ON/OFF/ON) + centre, - and + at all 4 corners on the Farmer, Woodcutter and Miner rows (each tap changes / restores the row, pixel-compared), Auto at its 4 corners (refills the Farmer taken off), x at its 4 corners (closes; the People button reopens). Console: 0 errors. (The first run had 5 failures: 4 were N7 above, 1 my too strict pixel threshold.) The Trader row was not tapped on the phone (no Market without 2 Farms); its buttons have the same geometry, covered headless.
- Suites after this step: auto_jobs 246 (196 + 50), people_panel 51.

### Step 4: issues 3, 4, 5 + N2, N4 (done)
- **Issue 3 + N2** (`people_panel.gd`): every hover goes through `_set_hover`: the Auto result stays only while the pointer (or finger) is on Auto; entering any other control (Always, x, a row, a - / +, the impress row) ends it at once and shows that control's text. Leaving Auto / Always / x for an empty spot drops their tip (the result itself keeps its 3 s). The x got a tip: "Close (V or Esc)". A press sets the hover to Auto itself (a tap can arrive without a hover).
- **N4**: default line "Tap or hover a job. Hold + / - to repeat." (fits: checked by width).
- **Issue 4** (`auto_jobs.gd` + `village.gd`): `AutoJobs.goal_filter` (optional Callable, type -> bool); `goal_of` skips buildings it refuses. `village.wire_town` sets it for every city (home + Settlements) to `shop.is_unlocked(that city, id)`, bound to the city INDEX (no reference cycle). AutoJobs still holds no node and knows nothing about the shop. Tech and impressiveness locks were already checked (Economy's `tech_lock` / `impress_lock`).
- **Issue 5** (tests only, through the real scene): (a) Always ON + 2 idle + the pause menu open for 3.6 s: nobody assigned, the tree is paused; menu closed: assigned within 0.5 s. (b) a Settlement founded off screen with an Outpost, Farm, Storehouse, Woodcutter: its own latch fills its own villagers, the news line reads "Whispering: Auto: 1 Farmer, 1 Woodcutter", the home city is untouched, and it has its own shop filter. (c) the Settlement on screen: the panel shows its people, Auto fills ITS pool (home idle unchanged), the message has no prefix, Always switches only its latch, back home the button shows the home switch (OFF). (d) dungeon view: the panel closes itself, a click where Auto was assigns nobody, V says "Villagers live in the town: T for town view", back in the town Auto works.
- **Seen failing first:** on the old code 11 checks failed: goal filter (3 logic + 2 scene), flash on Always / on a row's + / on x (3), tip after leaving Auto (1), "tap" wording (1), Settlement shop filter (1). The issue-5 tests test behaviour that already worked, so they passed on the old code; to show they have teeth I broke the code on purpose, one thing at a time, ran the suite, restored with git (tree clean afterwards): latch ticking in real time while paused (1 check fails), latch news without the prefix (1), panel always on the home pool (2), panel left open in the dungeon view (3), goal filter ignored (3), flash not ended (3), N7 repeat not stopped (4). Every mutation was caught.
- **Suites:** all 42 pass, only auto_jobs grew: **294** (196 + 98). **Sims:** all 11 runs line-for-line identical to the baseline (only exit-leak warnings and the settlement_sim speed line vary between runs), incl. impress_sim 5:58 and balance_sim --village 2:20 with the shop filter on.

### Step 5: issue 2, hold-back behind a flag (built, OFF; Jamie decides)
- **Flag:** `"hold_back_when_food_short": false` in `data/auto_jobs.json` (+ its line in "info"); `AutoJobs.hold_back` reads it. **Not turned on.**
- **Rule** (`AutoJobs.hold_count`): only while Food is short (the same Food-first test) AND no Farmer slot is free, Auto keeps back as many idle villagers as one Farm has slots (1): it stops assigning when only that many are idle. When a Farmer slot is free, Food first fills it (nothing held); with more idle villagers than open slots nothing extra is held; it never removes anyone. Result: `held` + reason `"hold"`; text "Auto: 1 Trader (1 kept for a Farm)" or, when only holding, "Food short: 1 kept idle for a new Farm". The latch holds the same way and stays silent when it only holds.
- **Tests first** (`test_hold_back`, 8 checks failed on the old code, then green): data key false, OFF by default; the --pure situation in small (7 villagers, Farm staffed, Food 2 -> 11 in 60 s, a Market's 2 Trader slots, 2 idle): flag OFF both become Traders (as before), flag ON 1 Trader + 1 kept, pressed again still kept, a 2nd Farm -> the kept villager farms; Food fine -> nobody held; a free Farmer slot -> filled first, then nobody held; more idle than slots -> nothing extra held; latch ON -> same hold, nobody removed, silent.
- **Sims** (`--hold` option added to balance_sim and impress_sim; it sets the flag for that run only):

| Sim | Flag OFF (as shipped) | Flag ON (`--hold`) |
|---|---|---|
| balance_sim --village (also --latch) | Mossy Hollow 2:20, 2 lost | **identical, every line** |
| impress_sim (Auto + the player's hunger fix) | first level 5:58; 14 villagers at 7:30; Imp 78.2 Noticed at 12:00; F99 W150 S127 **G112** | 5:58; 14 at 7:30; Imp 78.2 Noticed; F99 W150 S127 **G110** (one villager waits idle 4:07-4:23 instead of trading; nothing else changes) |
| impress_sim --latch | same as above | same, G110 |
| impress_sim --pure (Auto alone, nobody moved by hand) | 5:58, then **starves**: at 4:07 both idle take the Market, the 2nd Farm (4:23) finds nobody, Food 0 at 7:30, villagers 7 -> 4 (8:00), level lost at 8:18, Imp 40.6 Unknown and 7 villagers at 12:00 | 5:58, **no starvation**: 1 Trader + 1 kept at 4:07, the kept one farms at 4:23, Food +0.45/s from 4:30, 14 villagers at 7:30, Noticed held, Imp 78.2 at 12:00 (= the default run, minus 2 Gold) |
- Every flag-OFF sim stays line-for-line identical to the baseline (all 11 runs).
- **Recommendation:** turn it ON. It costs one villager's output for the time between "Food short" and the next Farm (2 Gold in impress_sim), and it turns the one real starvation case of Auto into the same result a player gets by moving someone by hand. It does not touch balance_sim at all. Your call: it stays OFF until you say so.
- **Parallel-run note:** the first full run after this step had test_achievements fail 6 checks (alone: 30/30). Cause: test_auto_jobs's scenes unlock achievements in the shared `user://test_achievements.json` (and its old set-up even deleted that file), which test_achievements expects fresh; my longer scene tests made the window bigger. Fix for MY suite only: `achievements.gd` got a test hook `file_override` (default "" = unchanged behaviour), test_auto_jobs uses `user://test_auto_jobs_achievements.json`. The other suites sharing it are issue 9. Two more full runs: 41/42 each, failing only test_save (known flake) once and test_save_v6 once (alone 54/54; it writes the same shared `user://test_savegame.json` as test_save / test_save_v2, so it belongs to issue 9's family).
- Suites: auto_jobs **311**; all others unchanged.

### Step 6a: issue 7, the toast (done) + a layout touch-up
- **Fix** (`achievements.gd`): while the People or Research panel is open, a toast waits: hidden, its 3 s standing still, the queue held; it shows when the panel closes. A toast already showing when a panel opens hides and comes back afterwards with the time it had left. Nothing is lost.
- **Test first** (`test_toast_waits_for_panel`, 5 checks failed on the old code: "toast true at (72, 176) 113 x 18, panel (22, 16) 212 x 181" etc.), then green. test_achievements still 30.
- **Layout touch-up found in the 3x shots:** with the 16 px title row the panel ended at y 197 and its bottom frame covered the top border of the tutorial hint banner under it (text still readable). The panel's column spacing went 1 -> 0 (the title row has 2 px of its own under the buttons): the panel is **177 px again, y 16-193, exactly as before**; the info line, the impress row and the banner are back where they were; the status line sits 3 px lower, the job rows 2 px.
- New screenshots: `screenshots/auto_panel_hit_areas.png` (hit areas outlined in magenta by the screenshot script only) and `screenshots/auto_panel_tip_after_press.png` (right after an Auto press the pointer is on Always: its tip shows at once). The 4 older Auto shots re-rendered.
- auto_jobs **318**.

### Step 6b: issue 6, the real flow in the web build on a phone (done)
- **Build:** web export of the final code (571e2c1, after a last null-safety refactor of the N7 fix), `index.pck` 1,222,192 bytes (main: 1,218,112), served from my scratchpad only: nothing went to the site or Vercel.
- **Flow by touch** (Playwright Chromium, iPhone 13 preset at 390 x 844 css, dpr 3, `touchscreen.tap` only, 20 steps):
  - Keep, then the Shop button, then Farm, House, Storehouse, Woodcutter, then People, Auto, Always, x.
  - The Quarry, which the shop unlocks after the "Storehouse + Woodcutter" goal; then People again and a 45 s wait.
- **Seen on the frames:**
  - the Food hint "Food short: put someone on the Farm" with 2 idle;
  - the Auto tap gives "Auto: 1 Farmer, 1 Woodcutter" (info line and status line);
  - the Always tap gives a gold "Always ON" and **its own tip at once** (issue 3, on the phone);
  - x closes the panel;
  - the "Stonecutter" achievement toast shows while the panel is closed (issue 7);
  - after the Quarry the latch alone makes both newcomers Miners: 1/2 after 25 s, 2/2 after 45 s.
- **Console: 11 lines, 0 errors, 0 page errors.** The only warnings are Chromium's "GPU stall due to ReadPixels", caused by the screenshots.
- **Edge taps on this build:**
  - **iPhone 13 (1.33x): 45 checks, 0 failed. Pixel 7 (dpr 2.625, 1.52x): 45 checks, 0 failed.** Console: 0 errors on both.
  - Each tap lands 1 game px inside an edge of a hit area:
    - Always: 4 corners plus the centre;
    - - and +: 4 corners each, on 3 rows;
    - Auto: 4 corners;
    - x: 4 corners.
  - Each tap is checked by comparing pixels before and after.
- **Phone notes:**
  - (a) N6 is still there: after a tap on the map or the toolbar the status line says "Tiles blocked" and a red ghost marks the last tap.
  - (b) While the panel is open it covers most of the HUD People button; x, V or Esc close it.
  - (c) The game uses only 341 x 341 css px of the iPhone screen (N1).
  - (d) At 1.33x the panel text was readable in the emulation, and nothing was clipped.

### Step 7: final run (done)
- **Suites:** 42 suites, **2583 checks, 0 failed, in one parallel run (4 at a time), with no rerun needed**.
  - Every count equals the baseline except auto_jobs: **196 -> 318** (+122).
  - achievements 30, army 73, auto_defend 11, **auto_jobs 318**, building_hp 45, camera 44, caves 29, desires 117, difficulty 49, dungeon 155;
  - economy 81, finish_walls 16, grid_model 33, growth 41, hostiles 18, impress 103, influence 48, jobs 95, live_production 15, maps 38;
  - menu 60, nav 16, neutral_camps 56, people_panel 51, pin 38, raids 42, research 56, review 46, save 60, save_v2 42;
  - save_v6 54, scene 38, settings 19, settlements 85, sfx 158, shop 75, tech_tree 127, touch 17, tutorial_quests 70, walkers 14, walls 48, window 52.
- **Sims:** all 11 runs are **line-for-line identical to the baseline**. The comparison ignores only the exit-leak warnings and the speed line.

| Sim | main 72b7da9 (before) | this branch (after) |
|---|---|---|
| balance_sim | Mossy Hollow cleared 4:21, 1 of 6 lost, PASS | identical |
| balance_sim --village / --village --latch | 2:20, 2 of 6 lost, PASS | identical |
| impress_sim / --latch / --pure | first level 5:58, PASS (--pure then starves: issue 2) | identical |
| raid_sim | 3 raiders killed, 1 soldier lost, PASS | identical |
| map_sim | 20 maps PASS | identical |
| settlement_sim, dungeon_sim | PASS | identical |
| north_raid_sim | 4 raids, 14 raiders killed, 0 lost, lowest Keep HP 142, PASS | identical |

- The flag-ON numbers (`--hold`, a sim option only) are in the step 5 table.
- **Mutations:** 7 of 7 caught. I ran the N7 one again on the final helper (`_stop_hold_at_limit`): 4 checks fail, and the tree is clean afterwards.
- **Screenshots, desktop, viewed at 3x:**
  - `auto_panel_off`, `_pressed`, `_latch_on`, `_food_hint`, `_hit_areas`, `_tip_after_press`.
  - The buttons are drawn at their old sizes. The title row is 4 px taller.
  - The panel is still 177 px (y 16-193), ending above the hint banner and the toolbar (208).
  - Nothing is clipped. In the magenta hit areas (drawn only by the screenshot script), neighbouring buttons touch (Auto, Always and x; each - and +), and every hit area stays inside the panel.
  - A re-render from the final code: 2 shots are pixel-identical. The other 4 differ only in time-dependent details: desire icons not shown yet, the hint banner not updated yet, the water animation, and Food 11 vs 12. So I kept the committed ones.
- **Screenshots, phone:**
  - The 20 flow frames (iPhone 13) and the 68 frames of each edge-tap run (iPhone 13, Pixel 7), notes in step 6b.
  - They stay in my scratchpad and are not committed: they would only repeat the desktop shots at another scale.

### Old tests changed in this chat (no existing check changed or removed)
- `tests/test_auto_jobs.gd`:
  - Extended with 122 new checks: touch targets, the hold stop, the goal filter (logic and scene), hold-back, the flash, the toast, the pause menu, the dungeon view and the Settlement.
  - The set-up no longer deletes the shared `user://test_achievements.json`. It writes its own file instead (`user://test_auto_jobs_achievements.json` through the new `Achievements.file_override`). That delete made test_achievements fail in parallel runs.
- `tests/balance_sim.gd`, `tests/impress_sim.gd`:
  - A `--hold` option.
  - The `policy:` line adds " + hold" only with it.
  - The default output is identical to the baseline.
- `tests/auto_shot.gd`: 2 new shots. The 4 older shots were re-rendered because the panel changed.
- Every other suite and sim: untouched (`test_people_panel` included, still 51).

### What is NOT verified
- Windows exe rebuild, Jamie's real phone, Safari/WebKit, hand play. The phone checks are Chromium's emulation only (iPhone 13 and Pixel 7 presets, touch through the DevTools protocol).
- The web build was served from my scratchpad only. The live site and Vercel are untouched, as asked.
- The Trader row's - / + taps on the phone: the flow has no Market. Same geometry, covered headless with mouse events.
- On the phone: the hold-back flag ON, the Settlement, dungeon and pause-menu paths (headless tests only), and sound (no audio device).

### Questions for Jamie (nothing below is done; each needs your word)
1. **Hold-back ON?**
   - Recommendation: **yes**. It is one line in `data/auto_jobs.json` (`"hold_back_when_food_short": true`).
   - balance_sim does not move.
   - impress_sim's default and `--latch` runs: Gold 112 -> 110 at 12:00, everything else equal.
   - `--pure` stops starving: Imp 40.6 -> 78.2 at 12:00, 7 -> 14 villagers. **That moves impress_sim `--pure` by more than 10 % (in the good direction), so the flag stays OFF until you say so.**
   - The tests already cover both settings.
2. **Shortcut key?**
   - G, F and Y are all free: no handler and no input-map entry. The keys in use are 1-9, WASD/arrows, Q, E, X, M, T, C, B, J, V, L, Tab and Esc.
   - Recommendation: **G** ("give jobs"). It sits with the other village keys (V People, B shop, T town view) and does not touch WASD.
     - F is right next to D (camera right), so a scrolling hand hits it by accident.
     - Y sits in the bottom row on German keyboards.
   - Proposed behaviour:
     - works with the panel open or closed and shows the same result line;
     - in the dungeon view says "Villagers live in the town: T for town view", like V;
     - the tip becomes "Auto (G): ...".
   - Not added.
3. **A bigger phone redesign** (issue 1's "bigger" part, N1, N5). In order of cost:
   - (a) The SkinBox hit areas for the status-line icons (shop 9x9, pin 9x9, menu 12x9 -> 16 x 16), plus tapping a whole job row to add a villager.
   - (b) Fractional stretch on the web build, so an iPhone draws at 1.52x instead of 1.33x (14 % bigger, game pixels 4-5 device px wide instead of 4). Test it on your phone first.
   - (c) A portrait phone layout that uses the black space under the game for big buttons. This breaks "keep the 256x256 window", so it is your call.
   - Recommendation: (a) now, (b) as an experiment, (c) only if phones become a main platform.
4. **N8:**
   - A Settlement's longest possible latch line (234 px) is clipped by the 202 px status line.
   - Recommendation: fall back to "Whispering: Auto: 5 got jobs" when the full line does not fit (measured with the font, like the hint width check).
   - Rare (needs 4 different jobs in one latch tick), so only described.
5. **N6** (pre-existing, outside Auto):
   - After a touch tap the placement ghost stays at the last tap and the status line says "Tiles blocked".
   - Recommendation: when a touch ends, clear the map hover and skip that message.
6. **Issue 9** (parallel flakes).
   - Recommendation: per-suite files.
     - `SaveGame.path_for` and `Achievements.file_path` would build the test file name from the suite's own settings file (every suite sets `SettingsStore.default_path`; for example `user://test_save_v6.cfg` -> `user://test_save_v6_savegame.json`).
     - test_save and test_sfx would get their own settings files (both use `user://test_settings.cfg` today).
     - The game's own paths stay the same.
   - That edits old tests wherever they name the shared files directly: test_save (5 lines), test_save_v2, test_save_v6, test_achievements (2), test_desires, test_impress, test_neutral_camps (2) and 3 shot scripts. That is why I ask first.
   - Stop-gap without any test change: run that family (test_save, test_save_v2, test_save_v6, test_sfx, test_achievements, test_desires, test_impress, test_neutral_camps) one after another, and the rest in parallel.

### Commits (branch `claude/corner-kingdoms-auto-issues-mlksb9`, not merged; no PR)
9b3d543, e04713e, 2dd2a8a, e074dbc, ed6e35e, 390fb91, 571e2c1, c2fc4e8 (PROGRESS final), plus this one (issue table sorted by severity).

## Local build + checks (Jamie's PC, 2026-12-04)
Work is done in the worktree `.claude\worktrees\corner-kingdoms-windows-verify-d272cd`. The main clone had 5 untracked files (4 Godot export logs in `build\`, `screenshots\web_live.jpg`) and its local `main` was 27 commits behind; Jamie said to use the worktree, so the main clone is not touched.
Test, smoke and drag runs get their own `APPDATA` folder, so Jamie's real saves and settings are not read or written by them.

### Jamie's decisions (answers to "Questions for Jamie")
- Hold-back ON: **yes**.
- Shortcut key G: **yes**.
- Phone redesign: **(c) portrait layout**. It has no spec and breaks the 256x256 window rule, so a design proposal comes after steps 1-6; nothing is built before Jamie approves it. (a) and (b) were not chosen.
- N8: **yes**. N6: **yes**. Issue 9: **no**. N5 (icon targets, part of (a)): not chosen.

### Step 1: branch (done)
- `claude/corner-kingdoms-auto-issues-mlksb9` at 0a9c499; `--import` exit 0; tree clean afterwards (no new .uid files).

### Step 2: Windows exe (done)
- Export with the mono editor ("Windows Desktop" preset): exit 0.
- `build\CornerKingdoms.exe`: 110,736,000 bytes, SHA-256 `EFECB94F06AD2614BDB86D01556CBA32519938CA60139E5250F022021787E70A`.
- Smoke test (copy in `%TEMP%\ck_exe_test_auto`, `--quit-after 600`): exit 0, nothing on stderr.
  - `window: screen=0 of 1 usable=(1920, 1032) at (0, 0) scale=1x size=(256, 256) pos=(1664, 776)`
  - `catalog: loaded 17 building types from res://data/buildings.json: ...`
  - `map: Green Meadow (Meadow, 3 caves)`
  - `dungeons: loaded 3 dungeons from res://data/dungeons.json: Hollow Crypt, Rootdeep Barrow, Ember Vault`

### Step 3: Windows tests (done)
- All 42 suites, one at a time: **2583 passed, 0 failed**, every exit code 0, no script errors, no reruns.
  - achievements 30, army 73, auto_defend 11, auto_jobs 318, building_hp 45, camera 44, caves 29, desires 117, difficulty 49, dungeon 155
  - economy 81, finish_walls 16, grid_model 33, growth 41, hostiles 18, impress 103, influence 48, jobs 95, live_production 15, maps 38
  - menu 60, nav 16, neutral_camps 56, people_panel 51, pin 38, raids 42, research 56, review 46, save 60, save_v2 42
  - save_v6 54, scene 38, settings 19, settlements 85, sfx 158, shop 75, tech_tree 127, touch 17, tutorial_quests 70, walkers 14, walls 48, window 52
- Required sims match: `balance_sim --village` Mossy Hollow cleared 2:20, 2 of 6 lost, PASS; `impress_sim` first level 5:58, PASS.
- Windows baseline of all 11 sims (before any code change), all PASS and equal to the cloud's numbers: balance_sim 4:21 / 1 lost; `--village` and `--village --latch` 2:20 / 2 lost; impress_sim and `--latch` 5:58, Gold 112 at 12:00; `--pure` 5:58, Imp 40.6 and 7 villagers at 12:00; raid_sim 3 killed / 1 lost; map_sim, settlement_sim, dungeon_sim PASS; north_raid_sim 4 raids, 14 killed, 0 lost, lowest Keep HP 142.
- Next: step 4, real-mouse drag checks.

### Step 4: real-mouse drag checks (done)
- `tests\window_drag_driver.ps1` (mode os): in-game check **10 passed, 0 failed**. Outside reading: window 1664,776 -> 1364,576 after drag 1. After drag 2 the driver printed "(no window)" and a blank exit code because it reads after the check has already quit (blank exit code: the script never touches `$p.Handle`); the in-game lines show drag 2 clamped at 1664,776 and Reset working.
- `tests\exe_drag_check.ps1` on the new exe: window moved -300,-200 (1664,776 -> 1364,576), the game saved `window_pos=Vector2i(1364, 576)`, the four boot lines, no ERROR line. Exit code blank (same PowerShell quirk).
- Both ran with a throwaway `APPDATA`, so the settings.cfg in play was a fresh one, not Jamie's.
- Next: step 5, phone.

### Step 5: phone (blocked over plain http; options given to Jamie)
- Web export from the branch: exit 0, `build\web\index.pck` 1,222,192 bytes (same size as the cloud's build).
- Served on the LAN (`python -m http.server`, `192.168.1.147:8000`) and opened on this PC in the built-in browser: the game does **not start**: "Error The following features required to run Godot projects on the Web are missing: Secure Context - Check web server configuration (use HTTPS)". `localhost` would work, a phone cannot use it. Server stopped again.
- Network facts: the PC is on Ethernet, Windows calls the network **Public**, and Python already has an inbound Allow rule for Public networks, so no firewall prompt appears (nothing was changed).
- Options: (1) https on the home network with a self-made certificate (no install, nothing on the internet, the phone warns once), (2) a temporary free https tunnel, (3) test on the live site after "push".
- Jamie's answer: **skip the phone for now**. Jamie's phone: iPhone with Firefox. The real-phone check stays not done.
- Next: step 6, Jamie's play test with the exe (own save folder backup first, then the checklist).

## 4x4 Storehouse (2026-12-04, branch `claude/adoring-goldberg-3y6tvf`)
Jamie's task: the Storehouse becomes a 4x4 building with a yard (4 piles that follow its own share of the stock), villagers carry goods to the nearest Storehouse, it holds more, the Woodcutter rule gets ready for "trees later". Nothing goes to main, the site or Vercel; no PR until Jamie says "push".

### Status (updated after every step)
- [x] Step 1: baseline + inspection
- [x] Step 2: design written; Jamie answered (below)
- [x] Step 3: save migration (tests first), done
- [x] Step 4: 4x4 Storehouse + Woodcutter rule + `source_check` hook, done
- [x] Step 5: sprite + piles, done
- [x] Step 6: carriers
- [x] Step 7: sims before/after, done (Jamie approved cost 10 Wood and accepted `--pure` FAIL)
- [x] Step 8: phone + web, done
- [x] Step 9: final run, commit, push, report

### Step 1: baseline and inspection (done)
- **Start commit:** origin/main (72b7da9) does NOT contain 0a9c499, so the branch was fast-forwarded to `claude/corner-kingdoms-auto-issues-mlksb9` = fb4c3c0 (0a9c499 plus Jamie's Windows notes). The feature branch `claude/adoring-goldberg-3y6tvf` was at main 72b7da9, so this is a plain fast-forward.
- Godot 4.7.2 stable Linux build from godotengine/godot-builds (SHA-512 matched `SHA512-SUMS.txt`), linked as `godot`, `--import` exit 0, tree clean. (Web export templates are installed in step 8.)
- **Suites (baseline, 4 in parallel): 42 suites, 2583 passed, 0 failed, every exit code 0, no script errors. auto_jobs 318, equal to the task's baseline, every other suite count equals the baseline list in the PROGRESS "Auto: issues review" section.** (`tests/test_base.gd` is the shared helper, not a suite; it idles forever if run.)
- **Sims (baseline):** balance_sim Mossy Hollow cleared 4:21, 1 of 6 lost; `--village` 2:20, 2 of 6 lost; `--village --latch` 2:20, 2 of 6 lost; impress_sim first level 5:58 (also `--latch`, `--pure`; Gold 112 at 12:00; `--pure` Imp 40.6, 7 villagers at 12:00); raid_sim 3 killed / 1 lost; map_sim PASS (20 maps, 3:52 army, 4:15-4:23 cleared); settlement_sim PASS (4:21 / 4:19); dungeon_sim PASS; north_raid_sim 4 raids, 14 killed, 0 lost, lowest Keep HP 142. All equal to the task's table.

#### Where the Storehouse and "needs_adjacent" are used
| Area | Where | What it does today |
|---|---|---|
| Data | `data/buildings.json` | `storehouse` 1x1, cost 10W, hp 30, impress 0.5, storage 50; `woodcutter` has `needs_adjacent: "storehouse"`; `economy.base_storage` 100 |
| Economy | `economy.gd` `storage_capacity()` (base + sum of `storage` x `storage_mult`), `is_active()` / `_touches_type()` (needs_adjacent), `type_summary`/`type_details` texts ("(by Storehouse)", "Must touch a Storehouse", "+50 store") | |
| Settlements | `settlements.gd` `total_storage()` (realm cap = base once + every city's own storage), `economy.cap_source`; the Outpost also has `storage: 50` | one stock for the realm |
| Auto | `auto_jobs.gd` (`needs_adjacent` text: "Woodcutter needs a Storehouse next to it", `_storage_name`, "Storage full: build a Storehouse", `goal_buildings` list), `data/auto_jobs.json` | |
| Tutorial / quests | `data/quests.json` quest `wood` "Storehouse + Woodcutter" (`build storehouse` + `build woodcutter`, counted by `model.count_by_type`), `data/hints.json` hint "Woodcutters must touch a Storehouse", test_tutorial_quests | |
| Shop | no unlock rule for the Storehouse (always available); `shop.gd` counts types by id | |
| Territory | `data/village.json` `influence_by_size` has keys "1", "2", "3" only: **a 4x4 would get radius 0 in village mode** (needs a "4" key) | |
| Research | `techs.json` Granary: `storage_mult` 1.5 ("Storehouses hold +50% more") | |
| Sprites | `tools/make_sprites.py` `make_storehouse` (16x16), `DESTRUCTIBLE` (flash `_w`), toolbar icon list; `tools/sprite_hashes.json` | |
| Saves | `save_game.gd` VERSION 6; a building is saved as `{id, type, origin}` only (size comes from the catalog on load); `grid_model.place_with_id` **silently drops** a building whose tiles are taken, so a 1x1 save loaded as 4x4 would lose buildings | |
| Tests using "storehouse" | economy 12, auto_jobs 33, nav 6, jobs 5, building_hp 5, tutorial_quests 4, influence 3, shop 2, tech_tree 2, army 2, live_production, settlements, raids, hostiles, touch, menu, grid_model (own type) | most run with village OFF (see below) |
| Sims / shots with fixed Storehouse tiles | balance_sim, impress_sim, raid_sim, north_raid_sim, map_sim, settlement_sim (all at (21,22) or similar), plus shot scripts (art_shot, art_preview, rts_shot, people_shot, auto_shot, menu_shot, settlement_shot, biome_shot, resize_check) | |

**How "behind Village.on()" can work (checked in code):** `Village.on()` is ON in the real game and OFF whenever a script is the main loop (every old suite and sim) unless `Village.forced = 1`. `building_catalog.gd` is already the place where village mode changes the catalog (`village_only`). So the plan is one new optional key per building entry, `"village": {...}`, merged over the entry when `Village.on()` (a `null` value removes a key). Non-village suites and sims then see EXACTLY today's 1x1 Storehouse with `needs_adjacent`, and their numbers cannot move. Suites that force village mode (auto_jobs panel part, shop, tutorial_quests, tech_tree, save_v6, impress, desires, ...) and the village sims (`balance_sim --village`, impress_sim) are the ones that see the 4x4, and only those get changed tiles. This looks possible, so I am not asking about it.

### Jamie's answers (2026-12-04)
- **Numbers:** the recommended set: **cost 15 Wood (no stone), storage +200, HP 80, impress 1.0, influence radius 5** (`influence_by_size` gets key "4": 5).
- **Woodcutter rule:** **within 6 tiles of a Storehouse** (straight tile distance; counts the legacy small Storehouse too).
- **Old saves:** **replace each old 1x1 Storehouse with a free 4x4 where it fits** (not my default). Fallback where nothing fits: the legacy `small_storehouse`.
- **Migration mechanics I chose for that answer** (all of it only for saves older than version 7, only in village mode):
  1. Old Storehouses are handled in building-id order. For each, look for a free 4x4 whose nearest tile is at most 3 tiles from the old tile (all 16 tiles on the map, no terrain, no other saved building; the old tile itself counts as free). Best = the nearest one (a 4x4 that contains the old tile first), ties by centre distance, then by y, x. A tile already taken by an earlier replacement counts as taken.
  2. Found: the building keeps its id, becomes `storehouse` at the new origin, its saved HP entry is dropped (full HP of the new type), and the player gets the refund a demolition would give (5 Wood, up to the storage cap), so the free upgrade costs the player nothing and gives nothing but the 4x4.
  3. Not found: it becomes `small_storehouse` (1x1, +50, HP 30, impress 0.5, removable with a 5W refund) and does not move.
  4. A Woodcutter that touched the old tile is at most 1 + 3 = 4 tiles from the new 4x4 (6 allowed), so every old Woodcutter keeps working.
  5. A one-line news message tells what happened ("2 Storehouses grew into 4x4 yards"); the numbers go to a test.
- **Sprite file names** (decision, changes nothing in the task): the new art is `buildings/storehouse_yard.png` + `storehouse_yard_w.png` + `icons/storehouse_yard.png`; the old 16x16 `storehouse.png` is not touched (the legacy type and the non-village game keep it). A building entry may name its art with a `"sprite"` key; the village block of the Storehouse sets it.

### Step 2: design (proposal; Jamie answers below)
**a. Numbers (Jamie decides).** Today: cost 10W, +50 storage, HP 30, impress 0.5, influence by size (1x1 = 2).
- **Finding that changes the example numbers:** the start stock is Food 20, Wood 50, Stone 0. The opening is House 15W + Storehouse + Woodcutter 10W/5F + Farm 10W. Wood only comes from Woodcutters, and a Woodcutter needs the Storehouse. With the example cost 30 Wood + 10 Stone the start can NOT afford the opening: the Storehouse needs stone, stone needs a Quarry (25W + 10F, locked until House + Farm are built), and House 15 + Farm 10 + Quarry 25 = 50W leaves nothing, with no way to earn wood again (only quest rewards could rescue it). Any Storehouse over 15W also delays the Farm (15 + X + 10 + 10 <= 50 means X <= 15).
- **Recommendation: cost 15 Wood (no stone), storage +200, HP 80, impress 1.0, influence radius 5 (new key "4": 5 in `influence_by_size`).** 15 W keeps the whole opening affordable at the start (exactly 50W). +200 is 4x today, so one Storehouse takes the cap from 100 to 300. HP 80 sits between Manor 70 and Monument 120. Impress 1.0 (Barracks 1.5, Research 2): a showpiece yard; the effect on impress_sim should be about +0.5 of ~23 standing, I will measure it. Influence continues the size ladder 2 / 3 / 4 / 5.

**b. Woodcutter rule (Jamie decides).** Edge-touching a 4x4 would allow 16 Woodcutters in a tight ring.
- **Recommendation: "within 6 tiles of a Storehouse" by straight tile distance** (the gap between the Woodcutter's tile and the nearest Storehouse tile is at most 6, so up to 5 free tiles between), counting the legacy small Storehouse too (so an old Woodcutter that touched one keeps working). Data keys: `"needs_near": {"types": ["storehouse", "small_storehouse"], "tiles": 6}`. Not walking distance: the economy would need the path grid, and production would then depend on roads and walls, which carriers must not do.
- **Trees hook:** `Economy.source_check: Callable` (`source_check(info) -> bool`), unset = always true; the Woodcutter gets `"needs_source": "tree"`; only a building with that key asks the hook. Test: a check returning false stops a Woodcutter. No trees, no map change.
- Old tests/sims: in village mode the Woodcutters' fixed tiles move only where the new 4x4 footprint covers them.

**c. Old saves (Jamie decides; default as in the task).** Version 6 and older: on load every `storehouse` becomes the legacy type **`small_storehouse`** (1x1, +50 storage, HP 30, impress 0.5, cost 10W so the refund is 5W, own old sprite, not in the toolbar or shop, can still be removed). Version 7 saves never contain a 1x1 `storehouse`, so a `storehouse` there always means the 4x4. Done in `SaveGame._upgrade` only for saves older than 7 and only in village mode. Why this and not "keep the id and store sizes": the catalog would then give an old 1x1 the new +200, HP and sprite. Notes: the legacy type counts for the Woodcutter rule; for the quest `wood` the legacy Storehouse should count as a Storehouse (so an old save mid-chain is not stuck); impress "variety" sees it as one more type (a tiny bump only in an old save that also builds a new Storehouse). Settlement saves go through the same upgrade (per-city buildings).

**d. Share order and pile steps (I decide).**
- **Share order:** the realm stock fills `base_storage` first, then every building with `storage` in build order (home city by building id, then Settlement 1, 2, ... each by building id). A building's capacity is `storage x storage_mult` (Granary). Its share of a resource = clamp(stock - capacity of everything before it, 0, its capacity). Stock above the total cap (after a removal) shows as all full. The Outpost's +50 takes its place in the order but has no yard; the legacy small Storehouse takes its place and shows no piles (1x1).
- **Pile steps:** empty + 5 steps per resource. step = 0 when share < 1, else `clamp(ceil(share / capacity * 5), 1, 5)` (a single unit already shows step 1; 5 = completely full). 20 pile sprites (4 resources x steps 1-5, 16 px wide) over 4 painted pads in the yard; piles are overlays drawn from the data, so nothing is stored in the save.
- **Sprite layout (64x64):** hall in the top 38 rows (plank roof, stone wall, big double door), a low fence and a cobbled yard below with 4 pads at x = 0, 16, 32, 48. `_w` flash made by the existing flash helper. The legacy art is re-created as `small_storehouse.png` (pixel-identical to today's) so the old save and the non-village game keep it.

**e. Carriers (I decide).** New sibling `scripts/carriers.gd` (own cap `MAX_CARRIERS = 8`, on top of the 16 walkers), village mode only; uses the walkers' path grid (roads cost less and are faster). One carrier per working, staffed producer (data key `"carries": "log" | "stone" | "sack" | "coin"` on Woodcutter, Quarry, Farm, Market), producers in building-id order until the cap. Route: producer door -> nearest reachable Storehouse door (cheapest path cost, ties by id) -> drop -> back empty -> wait -> again. No reachable Storehouse = no carrier. Re-planned on place / remove / jobs change; carriers vanish with their producer or Storehouse. Looks only: they never touch `Economy`.

**f. Things I will also check:** the toolbar hover text ("Storage +200 each", "Must be within 6 tiles of a Storehouse"), the tutorial hint text ("Woodcutters must stand near a Storehouse"), the Auto reason text, `_storage_name`, and that the 4x4 fits the ring around the Keep in the real opening (sim tiles).

### Step 3: save migration (done)
- **Tests first:** new suite `tests/test_save_v7.gd` (58 checks, own save file, no clash with the suites that share `test_savegame.json`). Against a do-nothing stub of the migration and the old data it failed **28 checks**; after the code it passes 58/58. It covers: without village mode nothing is replaced (a version 6 file with a 1x1 Storehouse loads as before); village catalog values (4x4, 15W, +200, HP 80, impress 1.0; legacy type 1x1, +50, HP 30, 10W, not on the toolbar); a version 7 round trip (4x4 and legacy both come back unchanged, no refund, no second migration); a version 6 save with a Storehouse in open ground (same building id, 4x4, covers the old tile, within 3 tiles, nothing dropped, nothing overlaps, +5 Wood, HP reset to the full 80 even though 10 was saved, cap 100 + 200, a second save is a clean version 7); a Storehouse wedged by a 9x9 block of Walls (legacy, same tile, no refund, +50 cap, removable with the 5W refund); two old Storehouses side by side plus a third (all three 4x4, no overlap, +15W); a Settlement entry (replaced too, refund goes to the realm stock); and the rule on small grids (map corner, a 3x3 map, a ring of water, other buildings as obstacles, deterministic).
- **Code:**
  - `data/buildings.json`: the Storehouse entry keeps the old numbers and gets a `"village"` block (size [4,4], cost 15W, storage 200, HP 80, impress 1.0, `sprite`/`icon` "storehouse_yard", `yard`); a new `"legacy"` list holds `small_storehouse` (old numbers, art "storehouse"). `data/village.json`: `influence_by_size` "4": 5.
  - `building_catalog.gd`: `"village": {...}` blocks are laid over an entry only while `Village.on()` (null removes a key); `"legacy"` types are found by `get_type` but not on the toolbar; `sprite_of(id)`. `grid_view.gd` and `toolbar.gd` read `"sprite"` / `"icon"` (the Storehouse art arrives in step 5; until then the 4x4 draws as a coloured box).
  - `save_game.gd`: VERSION 7; `_upgrade` marks a save older than 7 (`storehouse_upgrade`, also on every Settlement entry). `scripts/storehouse_upgrade.gd` does the replacement on the saved building list before it is placed (`main.apply_save` for the home town, `town.load_state` for a Settlement); the refund is added after the buildings are placed (the new 4x4 raises the cap first). The load message says "Loaded: 2 Storehouses grew to 4x4" (or "stay small").
- **Old tests changed in this step (and why):** `test_save_v6`: three checks said "version 6" (`VERSION == 6`, two `r.version == 6`), now 7 / the current version (the save version moved). `test_shop` "1x1 buildings: 2" used the Storehouse as its 1x1 example; it now uses `small_storehouse` and a new check says the 4x4 Storehouse has radius 5 (the Storehouse's size is the reason).
- **Suites after this step:** 43 suites (the new one), every suite passes; `test_save_v2` failed once in the parallel run and passed alone (the known shared-file flake).

### Step 4: the Woodcutter rule and the trees hook (done)
- **Tests first:** new suite `tests/test_storehouse.gd` (81 checks). Against stubs (the `source_check` variable and `need_text` existing but doing nothing, old data) it failed **23 checks**; after the code 73/73, then 81 with the quest and Woodcutter continuity checks. It covers: placing the 4x4 (16 tiles, paid 15W, no overlap or partial overlap, not over the map edge, "Need 1W" at 14 Wood, cap 100 / 300 / 500, Granary x1.5 on the Storehouses only = 700, gains stop at the cap); removal through any of its 16 tiles (cap back to 100, stock above the lower cap kept, refund 7 Wood); the rule at gap 1, 6 and 7 in all four directions and on the diagonal (6 works, 7 is idle), a staffed Woodcutter makes its wood 5 tiles away and stops when the Storehouse is removed and works again with a new one, and a wall between does not stop production; the legacy Small storehouse counts (touching, 6, 7 tiles) and adds +50; the hook (unset = works; false = idle and no wood; the Farm has no `needs_source` and is unaffected; only Woodcutters are asked; the answer is read live; both rules apply together); the same hook with the plain catalog; the texts; the plain catalog is exactly the old Storehouse and the touching rule; quests and the shop count a legacy Small storehouse as a Storehouse.
- **Rule as built:** `needs_near: {"types": ["storehouse", "small_storehouse"], "tiles": 6}` on the Woodcutter's `"village"` block (which removes `needs_adjacent`). A building is near when the gap between the two footprints is at most 6 tiles in both directions (Chebyshev, so diagonals count): touching = gap 1, 5 free tiles between = gap 6. `Economy.is_active` checks `needs_adjacent`, then `needs_near`, then the hook. Distance only, not walking: roads and walls never change production.
- **Hook:** `Economy.source_check: Callable` (`source_check(info) -> bool`, `info` = the building's model info), unset = always true, asked only by types with a `needs_source` key. The Woodcutter has `"needs_source": "tree"` in BOTH catalogs (inert while the hook is unset). Nothing sets the hook in the game; no trees, no map change.
- **Texts:** `Economy.need_text` ("a Storehouse next to it" / "a Storehouse within 6 tiles"), used by Auto ("Woodcutter needs a Storehouse within 6 tiles"; the old text stays in the plain catalog), toolbar summary ("(near Storehouse)") and hover details ("Must be within 6 tiles of a Storehouse"). The tutorial hint now reads "Woodcutters must stand near a Storehouse" (8 words, village only).
- **Legacy type and quests:** the legacy `small_storehouse` has `counts_as: "storehouse"`; `BuildingCatalog.count_built` is used by the quest `build` goals and the shop goals, so an old save that could not be upgraded is not stuck at "Storehouse + Woodcutter".
- **Old Woodcutters after a migration** (added to `test_save_v7`): a Woodcutter that touched an old Storehouse still works after the replacement (it is at most 4 tiles from the new 4x4), and one next to a legacy Small storehouse still works.
- **Old tests changed in this step (and why):** `test_tutorial_quests`: the hint string "Woodcutters must touch a Storehouse" is now "Woodcutters must stand near a Storehouse" (the Woodcutter rule is the reason). Nothing else: every non-village suite sees the unchanged 1x1 Storehouse and the touching rule.
- **Suites after this step:** 44 suites, 2717 passed; the only failure of the parallel run was `test_save_v2` (4 checks, a script error from the shared `test_savegame.json`), which passes alone (42/42): the known flake.

### Step 5: sprite and piles (done)
- **Art** (all original, drawn pixel by pixel in `tools/make_sprites.py`, same 32-colour palette): `buildings/storehouse_yard.png` 64x64 (a plank-roofed stone hall with a loading hatch, a gold crest, a double door, crates and a barrel, and in front a cobbled yard behind a low fence with four wooden pallets, one per resource), its flash `storehouse_yard_w.png`, the toolbar icon `icons/storehouse_yard.png`, 20 piles `piles/<food|wood|stone|gold>_<1-5>.png` (15x17: grain sacks, a log stack that grows taller, a rock heap, a coin heap with glints) and 4 carrier items `fx/carry_<log|stone|sack|coin>.png`. **`python tools/make_sprites.py` ends with `palette check: PASS`** (every new file listed "ok", none off-palette or semi-transparent). The run re-encoded old PNGs byte-wise; I then `git checkout`ed every old file (and `tools/sprite_hashes.json`) and kept only the 27 new PNGs plus their 27 `sprite_hashes.json` entries. The old 16x16 `storehouse.png` is untouched.
- **Code:** `scripts/store_yards.gd` (the share rule, `step_of`, the pile list with the slot positions), `grid_view.gd` draws the piles over the yard (`yard_piles()`, from `main.yard_shares` bound per city in `town.gd`), only for types with `"yard": true`. Looks only: nothing there changes a number, nothing is saved (the piles come from the live stock and the buildings).
- **Share rule as built:** stock fills `base_storage` first; then every building with storage in build order (home city by building id, then Settlement 1, 2, ...; capacity = storage x Granary multiplier); a building's share of one resource = clamp(stock - what comes before it, 0, its capacity); stock above the whole cap shows as all full. The Outpost (+50) and the legacy Small storehouse (+50) take their place in the order but draw no piles. Removing the first Storehouse moves the second one up; a rebuilt one is last (new id).
- **Steps:** empty + 5. step 0 when the share is under 1 unit, else `ceil(share / capacity x 5)` limited to 1..5 (so 1-40 of 200 = step 1, 100 = step 3, 160.1+ = step 5).
- **Tests:** new suite `tests/test_yards.gd` (78 checks): the step table, one Storehouse (the base fills first: stock 100 = empty, 101 = 1 unit, 300 = full, 380 still full), two Storehouses (250: 150 / 0, 300: 200 / 0, 400: 200 / 100, 500: both full; base + shares add up), removal and rebuild order, Granary x1.5, the legacy and Outpost buildings, home city before Settlements, the pile list (slots left to right Food, Wood, Stone, Gold; empty piles left out; every pile sprite inside the 64x64 building), the 20 + 4 + 3 art files and their sizes, the real scene (no Storehouse = no piles; stock changes add and remove piles; a second Storehouse fills after the first; removing the first moves the second up; the view draws), and the plain catalog (no yard, no piles). **Teeth** (the code was written before this suite, so I broke it on purpose, one thing at a time, ran it, restored it): base not filled first -> 28 checks fail; newest-first order -> 10; step rounds down -> 9; Settlements before home -> 1.
- **Screenshots** (`tests/yard_shot.gd`, a real window under `xvfb-run`, the 256x256 view saved at 3x = 768x768): `screenshots/yard_empty.png` (stock 20/50/0/0: four empty pallets), `yard_half.png` (every resource 100 over the base: every pile step 3), `yard_full.png` (all 300: every pile step 5), `yard_two.png` (two Storehouses side by side, stock Food 500 / Wood 400 / Stone 330 / Gold 250: the first holds Food, Wood, Stone full and Gold at step 3; the second Food full, Wood step 3, Stone step 1, Gold empty).
- **Suites:** 45 suites, **2804 passed, 0 failed** in one parallel run.

### Step 6: carriers (done)
- **What you see:** a villager walks from a staffed Farm (sack), Woodcutter (log), Quarry (stone) or Market (coin) to the nearest reachable Storehouse with the item over their head, goes in, drops it, and walks back empty. Nothing is drawn while they are inside (loading 1.5 s, dropping 1.0 s). **Looks only:** `carriers.gd` never reads or writes the stock, the rates or the jobs.
- **Data:** a `"carries"` key (`sack` / `log` / `stone` / `coin`) in the `"village"` block of Farm, Woodcutter, Quarry and Market, and `"depot": true` on the 4x4 Storehouse (village block) and the legacy Small storehouse. The plain catalog has neither key, so nothing changes outside village mode. The Outpost is not a depot.
- **Code:** new `scripts/carriers.gd`, made by `grid_view.setup` only when `Village.on()`; it is a sibling above the walkers and reuses their path grid (`door_of`, `path_between`, `speed_at`: roads cheaper and 2x faster, buildings solid). `walkers.gd` got one signal, `replanned`, emitted after every re-plan, so the carriers re-plan after buildings or jobs change. `town.gd` gives the carriers the city's economy and pauses them with the walkers when the city is not viewed.
- **Rules:** one carrier per producer that has a villager working in it (`jobs.filled > 0`, so an inactive Woodcutter has none), at most `MAX_CARRIERS = 8` (the walkers' cap is 16). The route goes to the depot with the **cheapest walkable path** (not the nearest as the crow flies; a depot walled in is skipped; no reachable depot = no carrier). At every pickup the carrier asks `economy.is_working(producer)`: a hungry town, a Woodcutter outside the 6-tile rule or the future `source_check` saying "no tree" keeps the carrier inside.
- **Tests:** new suite `tests/test_carriers.gd` (74 checks): the data keys and item art; the right item for each producer, door-to-door routes over walkable tiles; nearest reachable (walled-in depot skipped, both walled in = none, a gap = back, a near depot behind a long wall loses to a farther one in the open); the cap (14 staffed farms = 8 carriers); removal (producer, Storehouse, the last Storehouse, rebuilt, removed mid-walk); no worker = no carrier; a full trip (item only on the way out, drops, turns at the door, never on a solid tile); road speed 2x; not-working and `source_check` hold the carrier inside; **60 s of carrying leaves the stock and `production_rates` identical to a twin without carriers**; the real scene (node exists, wired, drawn above walkers, freezes with the view); the plain game (no node, no keys). **Teeth:** first depot wins (1 check fails), no cap (1), leaves when not working (1), item also on the way back (2).
- **Cost:** 8 carriers = 9.7 us of logic per frame natively (headless, 2000 frames); drawing is at most 8 small textures. Web frame time is measured in step 8.
- **Screenshot:** `screenshots/yard_carriers.png` (`tests/carriers_shot.gd`, xvfb, 3x): a villager with a log, one with a stone and one with a coin heading for the yard; the piles are in the Storehouse's yard.
- **Suites:** 46 suites, **2878 passed, 0 failed**.

### Step 7: sims before / after (done)
**Jamie's decision on the table below: cost 10 Wood (not 15), and accept that `impress --pure` FAILs.** The village Storehouse now costs 10 Wood (refund 5), data and tests updated; the first column below is the first run (15 Wood), the final table follows it.
**What I changed in the sims:** the plain sims use the 1x1 Storehouse and are untouched. The village sims (`balance_sim --village`, all three `impress_sim`) put buildings at fixed tiles; the 4x4 Storehouse covers x 21-24, y 22-25, so the first Woodcutter, the Research building, the Market and the Manor moved to free tiles beside it (`balance_sim.gd`: Woodcutter 1 (22,22) -> (25,22) in village mode only; `impress_sim.gd`: Woodcutter (25,22), Research (25,24), Market (24,26), Manor (19,25)). Without that move the village sims built nothing for 15 minutes (the first run: balance FAIL, impress FAIL).

Baseline = start of this branch (step 1); after = HEAD with carriers, same seeds, 11 sims, same runner.

| Sim | Before | After | Move |
|---|---|---|---|
| balance (plain) | PASS | identical log | 0 |
| map, north_raid, raid, dungeon, settlement (plain) | PASS | identical (only the leak warnings at exit and the us/tick timing line differ) | 0 |
| balance --village: barracks built | 0:43 | 0:52 | **+21%** |
| balance --village: army ready (6 soldiers) | 1:49 | 1:58 | +8% |
| balance --village: arrives at Mossy Hollow | 2:07 | 2:16 | +7% |
| balance --village: survivors after the cave | 4 | 5 | PASS both |
| balance --village --latch | same as above | same as above | PASS both |
| impress / impress --latch: first level | 5:58 | 6:07 | +2.5% (window 5:00-8:00, PASS) |
| impress: Imp at 6:00 | 50.4 | 44.7 | **-11%** (the level came 9 s later) |
| impress: Imp at 12:00 | 78.2 | 75.2 | -4% |
| impress: standing at 12:00 | 23.0 | 23.5 | +0.5 (Storehouse impress 0.5 -> 1.0) |
| impress --pure (Auto only, no hunger fix) | PASS at 5:58 | **FAIL, never** | over 10% |

**Why:** (1) the 4x4 costs 15 Wood instead of 10: the opening is 5 Wood slower, so the Barracks comes 9 s later and everything after shifts. (2) The impress standing is +0.5. (3) `--pure` is a knife-edge scenario by design (it shows what "never removes a villager" costs): in the baseline it ends at Food 5 and -0.05/s. After the change the Hollow fight leaves one more soldier alive (Pop 12 instead of 11), so food is -0.10/s, runs out around 5 minutes, the town starves and never reaches level 1.

**Variants tried (data changed for the test only, then restored):**
| Variant | balance --village barracks / arrival | impress first level | impress --pure |
|---|---|---|---|
| as built (15 Wood, impress 1.0) | 0:52 / 2:16 | 6:07 | FAIL |
| 10 Wood, impress 1.0 | 0:43 / 2:07 (identical to before) | 5:58 | FAIL |
| 15 Wood, impress 0.5 | 0:52 / 2:16 | 6:07 | FAIL |
| 10 Wood, impress 0.5 | 0:43 / 2:07 (identical) | 5:58 | FAIL |
So the Wood cost alone explains the timing shifts; `--pure` fails in every variant (the extra survivor comes from the changed layout and paths, not from the numbers).

**Final after the decision (cost 10 Wood, impress 1.0, everything else as built):**

| Sim | Before | Final | Move |
|---|---|---|---|
| balance, map, north_raid, raid, dungeon, settlement (plain) | PASS | identical logs | 0 |
| balance --village and --latch: barracks / army ready / arrival | 0:43 / 1:49 / 2:07 | 0:43 / 1:49 / 2:07 | 0 |
| balance --village: survivors | 4 (HP 10/12, 8/12, 12/12, 8/8) | 5 (6/12, 12/12, 8/12, 4/8, 8/8) | +1 (different fight geometry), PASS |
| impress / --latch: first level | 5:58 | 5:58 | 0, PASS |
| impress: Imp at 6:00 / 12:00 | 50.4 / 78.2 | 50.8 / 75.8 | +1% / -3% |
| impress --pure | PASS at 5:58 | **FAIL (never)** | accepted by Jamie |

**Old tests changed for the 10 Wood decision (cost is the reason):** `test_storehouse` (cost 15 -> 10 in the data check, the Wood after paying 45 -> 50, the "not enough" stocks 14 -> 9 and 10 -> 5, paid 15 -> 10, refund 7 -> 5, the shop text "Cost: 10W") and `test_save_v7` (the cost check). Suites after this: 46 suites, 2878 passed, 0 failed.

### Step 8: phone and web (done)
- **Build:** the web templates came from the official 4.7.2 archive (SHA-512 `ca4d71c4...ccb84079` matched `SHA512-SUMS.txt`; only the `web_*` files and `version.txt` were extracted). `godot --headless --path . --export-release "Web" build/web/index.html` exit 0 for the branch (`index.pck` 1,256,448 bytes) and for the start commit fb4c3c0 (1,222,192 bytes, from a temporary worktree in my scratchpad, removed afterwards). `build/web` is git-ignored; nothing went to the site repo or Vercel. The existing "Web" preset is single-threaded, no preset file changed.
- **Phone check** (`tests/phone_yard.js` + `tests/phone_lib.js`, Playwright Chromium, iPhone 13 preset 390 x 844 css, dpr 3, touch only: `touchscreen.tap`, local server on 127.0.0.1): Keep -> shop -> House, Farm, **4x4 Storehouse** (placed with one tap, the red ghost afterwards is just the hover over the new building), Woodcutter beside it -> People -> `+` Farmer and `+` Woodcutter -> close with x. The villagers walk to the Farm and the Woodcutter, **carriers appear** with a sack and a log, and after about 3 minutes the Wood stock (151) passes the base cap of 100 so the **Wood pile** rises on its pallet (Food at 99 is still empty, as it should be). Console: **0 errors** (4 browser "GPU stall due to ReadPixels" warnings from software WebGL, same count in the old build). Shots: `screenshots/yard_phone_built.png` (just built, carriers walking), `yard_phone_carrier_pile.png` (carrier with a sack, Wood pile in the yard), `yard_phone_people.png` (the People panel, ends at y = 192 of 256).
- **UI above y = 208:** the quest panel ends at y 55, the minimap block at y 88, the People panel at y 192 (the lowest piece, read from the shot); only the bottom toolbar sits from y 208. The 4x4 adds no UI. The headless layout suites stay green.
- **Frame time** (rAF intervals in the page, software WebGL in the cloud so absolute numbers are slow, 3 phases, same taps; the build before has the 1x1 Storehouse and no carriers or piles):

| Phase | Before (start commit) mean / p50 / p95 | After (this branch) mean / p50 / p95 |
|---|---|---|
| Empty map, 8 s | 58.3 / 50.1 / 66.8 ms | 65.0 / 66.6 / 83.3 ms (no carriers exist yet: startup noise) |
| Built, villagers working, 15 s | 67.0 / 66.7 / 83.4 ms | 70.6 / 66.7 / 83.4 ms |
| Late (about 5 min), 10 s | 62.9 / 66.6 / 83.4 ms | 63.7 / 66.6 / 83.3 ms |

The page is capped at about 15 fps by the software renderer (66.7 ms steps), and both builds sit on that step in every phase: no measurable slowdown from carriers and piles. Native logic cost of 8 carriers: 9.7 us per frame (`test_carriers`). A real phone is NOT measured.

### Step 9: final run
- **Suites:** 46 suites, **2878 passed, 0 failed** (baseline 42 suites, 2583; new: `test_save_v7` 60, `test_storehouse` 81, `test_yards` 78, `test_carriers` 74). In the very last parallel run `test_save_v2` and `test_save_v6` failed 5 checks: both use the same `user://test_savegame.json` (and `test_save` too), so running them in parallel races. Run alone: `test_save_v2` 42/0, `test_save_v6` 54/0, `test_save` 60/0. The same race showed in an earlier run; it is old (shared file), not caused by this work. Run those three one after another.
- **Sims:** the final table is in step 7 (plain sims identical; village sims identical in timing at 10 Wood; `impress --pure` FAIL, accepted by Jamie).
- **Old tests / sims changed:** `test_save_v6` (3 version checks), `test_shop` (1x1 example + a new radius check), `test_tutorial_quests` (the Woodcutter hint text), `balance_sim` and `impress_sim` (village layout tiles only). `test_storehouse` and `test_save_v7` are new suites, adjusted for the 10 Wood decision.
- **NOT verified:** the Windows exe (not exported or run), a real phone and Safari (only Playwright Chromium with the iPhone 13 preset, software WebGL), hand play of the new Storehouse, carriers on real roads in a busy town, sound, and the real Windows save folder.
- **Open questions for Jamie:** (1) `impress --pure` now FAILs (accepted): do you want that sim's expectation changed, or left as a known knife-edge? (2) The Woodcutter rule is "within 6 tiles" by distance only, not by walking: should a Woodcutter walled off from its Storehouse still work? (3) Carriers show only for producers with a villager at work, one per producer, at most 8: more or fewer? (4) Pile steps are 5 per resource; the Outpost and the legacy Small storehouse draw no piles.

## Growing map (2026-12-04, branch `claude/growing-map`, from origin/main 7e8c974)
Jamie's task: ONE map per game that grows. Clearing every cave of the current land grows the map by one step, automatically, at most 5 times, with one short message. No Settlement unlock, no C prompt, no city button, no second city. Old saves (version 7 and older, with or without Settlements) keep loading without losing a building. Nothing goes to main, the site or Vercel; no PR until Jamie says "push".

### Status (updated after every step)
- [x] Step 1: baseline + inspection
- [x] Step 2: design written below; Jamie answered (1c 2a 3a 4c 5a, see "Jamie's answers")
- [x] Step 3: save migration (tests first); the Settlement code went with it (4c)
- [x] Step 4: growth core + trigger
- [x] Step 5: new land content
- [x] Step 6: big-grid performance and UI: the fixes, native + web measurements (also 400 buildings at size 5), `tests/test_big_map.gd` (124 checks; found and fixed 2 bugs), camps set only their hall tiles
- [x] Step 7: Settlement flow out of the player's game (3 leftover lines changed, README section, 4 new checks)
- [x] Step 8: sims before / after (the 10 shared sims identical to the start commit; new grow sim PASS)
- [x] Step 9: phone + web (the web export matches the code byte for byte; desktop shots before / after a growth / at size 5 with a city, every UI piece above y = 208; iPhone 13 by touch: 23 checks, 0 console errors)
- [x] Step 10: final run (49 suites, 3134 passed, 0 failed; the 10 shared sims identical to the start commit, grow sim PASS), commit, push to `claude/growing-map`, report

### Step 1: baseline and inspection (done)
- **Start commit:** origin/main 7e8c974 is the merge of PR #4 (4x4 Storehouse, carriers, save v7), so the branch starts there. The repo was cloned read-only over https: attaching it with push access was refused by this session's permission check, so nothing is pushed yet (see the report).
- Godot 4.7.2 stable Linux from godotengine/godot-builds, SHA-512 matched `SHA512-SUMS.txt`, linked as `godot`; `--import` exit 0, tree clean.
- **Suites: 46 suites, 2878 passed, 0 failed**, every exit code 0, no script errors (2 at a time on this 2-core machine, each with its own `XDG_DATA_HOME`; test_save, test_save_v2, test_save_v6 one after another). Equal to the task's baseline. Counts: achievements 30, army 73, auto_defend 11, auto_jobs 318, building_hp 45, camera 44, carriers 74, caves 29, desires 117, difficulty 49, dungeon 155, economy 81, finish_walls 16, grid_model 33, growth 41, hostiles 18, impress 104, influence 48, jobs 95, live_production 15, maps 38, menu 60, nav 16, neutral_camps 56, people_panel 51, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, save_v6 54, save_v7 60, scene 38, settings 19, settlements 85, sfx 158, shop 76, storehouse 81, tech_tree 127, touch 17, tutorial_quests 70, walkers 14, walls 48, window 52, yards 78.
- **Sims (all 11 on the same commit; the logs are kept for line-by-line diffs later):**

| Sim | Baseline |
|---|---|
| balance (plain) | Mossy Hollow cleared 4:21, 1 of 6 lost, PASS |
| balance --village (--latch: identical log) | barracks 0:43, army 1:49, arrival 2:07, cleared 2:19, 1 of 6 lost, PASS |
| impress (--latch: same times) | first level 5:58, Imp 50.8 at 6:00, 75.8 at 12:00, PASS |
| impress --pure | FAIL, never (known, accepted) |
| raid | 3 raiders killed, 1 soldier lost, PASS |
| map | 20 maps PASS (army 3:52, cleared 4:15-4:23) |
| settlement | x1.2 cleared 4:21 (2 lost), x1.0 4:19 (1 lost), PASS |
| dungeon | PASS (levels 1-3: 1:02 / 1:26 / 2:17) |
| north_raid | 4 raids, 14 killed, 0 lost, lowest Keep HP 142, PASS |

#### Where Settlements, cities, the C key and the city button are used
| Where | What |
|---|---|
| `scripts/settlements.gd` | unlock (`check_unlock`: every cave of the newest city cleared), `unlock_text` "All caves cleared! Settle <map>: press C", `cycle` (C / button: switch, ask, found), `city_count`, `can_found`, `city_text`, `total_storage` (realm cap), `alert` (button blinks), save keys `settlements`, `view_town`, `unlocked` |
| `scripts/main.gd` | `settlements` node (:199), `found_settlement` (:445), `show_town` (:480), cave cleared -> `check_unlock` / `unlock_text` (:569), `KEY_C` -> `cycle` (:685), save / load (:773, :844, :860), Outpost fell (:383), `set_difficulty` x `enemy_mult` (:757) |
| `scripts/town.gd` | `index`, `short_name`, `enemy_mult`, `all_caves_cleared` (:185), per-Settlement `save_state` / `load_state` |
| `scripts/hud.gd` | the city button (:87-108), hidden until a Settlement is unlocked |
| `scripts/save_game.gd` | v3 keys, `_upgrade` 2 -> 3, `check_state` (`settlements` entries, `view_town` range, `unlocked`) |
| quests, hints, achievements | `quests.gd` goals `all_caves`, `found`, `outpost`; `data/quests.json` 10 "Clear every cave", 11 "Found a Settlement", 12 "Place your Outpost"; `tutorial.gd` conditions `no_outpost`, `outpost`, `more_caves`, `unlocked`, `can_found`, `founded`; `data/hints.json` "outpost", "caves" ("Clear every cave to unlock a Settlement"), "found" ("Press C twice to found a Settlement"); `data/achievements.json` Clean Sweep (all_caves), New Horizons (found 1), Realm of Three (found 2) |
| loops over `main.towns` | settlements.gd 11, tutorial.gd 10, village.gd 9, quests.gd 8, achievements.gd 3, research.gd 2, store_yards.gd 1 |
| other | `territory.keep_override` ("Keep only at home" / "Outposts go in Settlements"), `economy.cap_source` + the shared stock, `toolbar.add_type` (Outpost button), `minimap.set_town`, `impacts.silent`, `raids.gd` (Outpost target, horn off screen), `dungeons.gd` (`town`), `building_catalog.gd` "outposts", `data/settlements.json`, `data/buildings.json` "outposts" |
| `city_count` | settlements.gd only |
| tests | `test_settlements` (85, non-village), `settlement_sim`, `settlement_shot`; village suites that call `main.found_settlement()` directly: auto_jobs, save_v6, save_v7, shop, tech_tree (yards uses Settlement towns too); `test_tutorial_quests` presses C, C and checks the Settlement hints and quest ids |

#### Where the 48 x 40 grid size is baked in
| Where | What |
|---|---|
| `data/buildings.json` "grid" -> `building_catalog.grid_size` -> `town.gd:65` | the model size |
| `grid_model.gd` `in_bounds` | 0..width, 0..height |
| `terrain_view.gd:112-135` | every tile in ONE `_draw`, redrawn 1.5 times a second for the water frame, plus the grid lines |
| `minimap.gd` (:60-63, :82, :162, :171-179, :202) | 1 px per tile image of the whole map; its size sets the HUD width; every tile refreshed after any change |
| `camera_rig.gd` `map_size`, clamp 0..max | `main.gd:136, :499` and `dungeons.gd:363` pass the model size |
| `army.gd` | `rebuild_nav` over Rect2i(0, 0, w, h), every tile (:301); a removed building = full rebuild of every tile and every leash (:226); leash grids clipped to (0, 0, w, h) (:353); route ids `y * width + x` (:530-535, needs x >= 0); `NONE = (-1, -1)` (:78) |
| `walkers.gd` | region (0, 0, w, h) (:65); full rebuild of every tile on EVERY place / remove / terrain change (:49-59, :82); door sentinel (-1, -1) (:124) |
| `territory.gd:124-125` | influence clamped to 0..w / 0..h |
| `grid_view.gd` | `NO_CELL = (-1, -1)` (:28), outline clamp (:445); 8 redraws a second walk every building and every influence tile (`_draw_ring`) |
| `camps.gd:98-105` | placement scans every tile, 0-based edge checks; `rebuild_nav_full` per camp |
| `caves.gd:97-102` | North Burrow searched in the top rows of the 48-wide map; (-1, -1) = no start tile / not found |
| `raids.gd:117, :203` | `source_tile (-1, -1)` = no burrow (saved in v5+ files) |
| `main.gd:141, :503`, `camps.gd:98` | start tile default = map centre |
| `save_game.gd` | no size check (buildings, units and the camera are type-checked only) |
| not affected | dungeons (own 24 x 20 grids), `map_catalog.preview_image` (the 48 x 40 New game picture), the 20 map files |
| tests that assume 48 x 40 | test_camera :22 / :37, test_maps :94, test_dungeon :226 / :299, test_save :202 (`camera.map_size`): all non-village, so they never see a growth |

**Tests, sims and shots with fixed tiles:** 67 files use literal tiles (most: storehouse 58, carriers 50, save_v7 44, economy 43, tech_tree 36; sims: impress 7, balance 6, raid 5, north_raid 4, settlement 2, map 1, dungeon 1). With rule (a) below the first map keeps its tiles, so none of them has to change because of the growth.

### Step 2: design (proposal; five questions for Jamie at the end)

**a. Coordinates (I decide): tiles never move.** The first map keeps its tiles (0..47, 0..39): the Keep stays at (22,18), every building, cave, camp, map object, dungeon and unit keeps its coordinates, and old saves need no coordinate change. Land added on the left or top gets negative tile numbers. `GridModel` gets `bounds: Rect2i` (default (0, 0, 48, 40)); `width` / `height` stay as the bounds size, so old code and tests keep working; `in_bounds` and every loop that ran 0..width use the bounds. Checked in Godot 4.7.2 (a scratch script): AStarGrid2D works with a region at negative tiles (paths, solid points, `is_in_boundsv`), and changing the region resets every point, so a growth rebuilds each grid once. The (-1, -1) sentinels (`grid_view.NO_CELL`, `army.NONE`, the walkers' door, the caves' "not found") become a tile far outside any map; `raids.source_tile (-1, -1)` stays as it is (it is in saved files) because the burrow always sits inside the first map. This works whatever the answer to question 3 is.

**b. One growth (I decide the mechanics).** When the last cave of the home map is cleared (village mode only), at the end of that frame:
1. the new land for step k is made (c. below), checked against the live game;
2. `model.set_bounds()` to the next size; its lakes, rocks, map objects, caves and camps go on the map;
3. every grid follows once: army nav + leashes, walkers (carriers use them), influence (marked dirty: rings now reach past the old edge), terrain chunks, minimap, camera limits;
4. the new caves' first waves appear as on a fresh map; one status line "The land grows! (2/5)" with the research chime; quests, hints and achievements get a `grow` event.
Nothing that exists moves. The 5th growth is the last: clearing that land's caves only shows the normal "cleared" line. Each step happens once (a level counter, saved).

**c. New land content (I decide the rules; numbers go in a new `data/growth.json`).**
- Look: the home map's biome (its ground, liquid, rock and decor art); no new sprites.
- Caves: 3, 4, 4, 5, 5 per step, placed like the hand-made maps (2-3 tiles inside the new outer edge, corners first, then the middle of each side); 2x2 cave terrain, leash 7, spawn 3, dungeon layouts hollow / den / pit in turn, names from short word lists ("Far Hollow"). A cave's leash stays clear of every building and of the other caves' leashes, and it keeps the Keep rule (keep radius + leash + clearance). Its spawn ring stays outside the player's land when there is room; if the land already covers the whole new band, the cave still goes in the new band, never on a building.
- Camps (village mode): 1 per step where one fits, with the camps.gd rules and the scan limited to the new band (hall in the new band, ring clear of buildings, the player's land, caves and other camps).
- Lakes and rock blobs: 1-3 of each per step; map objects (rocks, crates, barrels) 2-4. All inside the new band and none within 3 tiles of the old edge, so the old border always stays walkable and the new land can never wall in a building. Check: every new cave mouth is reachable on foot from the Keep (objects count as breakable); if not, that step's terrain is rolled again with the next seed.
- Seeds: map id + step, so the same layout gives the same land. The result is SAVED (d.), so a later change to the generator can never put a lake on a saved building.
- Difficulty: question 5.

**d. Save version 8 (I decide the mechanics; what happens to Settlements is question 4).**
- New top-level key, written only once the map has grown: `"growth": {"level": k, "steps": [{"bounds": [x, y, w, h], "water": [[x, y, w, h], ...], "rock": [...], "objects": [{type, tile}], "caves": [full cave entries + "mult"]}, ...]}`. Camps of the new land go in the existing `camps` list (plus an optional `mult`); their guards and the caves' progress (waves, cleared, rewards paid) are saved where they always were (army units; the `caves` list by id); dungeons by cave id as before.
- Load order: the town is built on the first map, THEN the saved steps are replayed (bounds, terrain, objects, caves; no waves and no camps yet), THEN the buildings are placed, so a building on new land always fits. `check_state` checks the key (level 0-5, as many steps as the level, each bounds containing the one before, numbers in every rect, the cave entries).
- Versions 7 and older: no `growth` = level 0, the first map. **A save whose home caves are all cleared grows once right after loading** (size 2, with the message), because that is the trigger. Settlement saves: question 4. The 4x4 Storehouse upgrade of version 6 and older runs as before.
- A game without village mode (every old suite and sim) writes no `growth` key and never grows; its saves only change the version number.

**e. Behind `Village.on()`.** The trigger and the generator run only in village mode, i.e. in the real game. Non-village runs (every old suite and sim) keep the 48 x 40 map and the old Settlement flow, so their numbers cannot move. A saved `growth` is always applied on load, in any mode, so no building is ever dropped.

**f. Settlement flow out of the player's game.** In village mode: no unlock, no "press C" line, no founding; quest, hint and achievement texts change (question 5). `main.found_settlement()` stays as the code that rebuilds a saved Settlement, so the village suites that call it directly keep working. Non-village keeps the old flow for `test_settlements` and `settlement_sim`.

**g. Performance (I decide; step 6 measures before / after, native and web).** The paused Expanding world spike (old engine, 4 cores) measured at 48 x 40: nav rebuild 2.6 ms, walkers rebuild 2.4 ms (on every building placed), minimap refresh 5.4 ms (every change), terrain redraw 4.6 ms (1.5 times a second); at 192 x 160: 25 / 15 / 36 / 37 ms natively and 158 / 94 / 209 / 855 ms in the web build with the CPU throttled 4x (a phone stand-in). So whatever the final size, these are built before the measurement:
1. terrain in 16 x 16-tile chunks, each drawn once; only chunks with water redraw for the water frame;
2. minimap: the same 48 x 40 box (the HUD keeps its width), the whole map sampled into it (buildings and caves win over grass in a pixel), refreshed only around what changed; a full refresh only on growth, load and city switch;
3. the walkers' grid and the army's grids updated per changed tile on place / remove / terrain (a full rebuild only on growth);
4. camp placement scans only the new band;
5. the influence ring drawn on its own layer, redrawn only when the land changes;
6. units: at most one land's caves are alive at a time (the next growth needs all of them cleared); camps are the long-lived units, measured.

**h. Tests (written first in each step and seen failing).** New suites: `test_save_v8.gd` (v7, v6 and v3 fixtures with and without Settlements, an all-caves-cleared save, v8 round trips at every level 0-5, broken `growth` refused), `test_map_grow.gd` (coordinates, buildings, Keep, influence, caves, camps and cleared dungeons unchanged by a growth; at most 5; each once; new land walkable and buildable only inside influence; the trigger; no "settle", no C prompt, no second town in village mode), `test_new_land.gd` (caves exist and can be cleared, leash / clearance rules to the Keep and each other, clearing them grows the map; camps, objects, biome, difficulty, reachability), `test_big_map.gd` (camera limits, minimap mapping, walker / carrier / army paths over negative tiles, terrain chunks, incremental grids equal to a full rebuild, raids, Storehouse piles and Auto at the biggest size). A new `grow_sim.gd` (an army per step: time and losses per land) for the difficulty table.
**Old tests I expect to change** (each will be listed here when it happens): `test_save_v6:18` and `test_save_v7:26, 164, 203` (they say "version 7"; the version moves to 8); `test_tutorial_quests` (it presses C, C to found a Settlement and checks the Settlement hint and quest texts); perhaps `test_achievements` (if the achievement texts change, question 5). Nothing else should change: the non-village suites never grow, and the village suites keep the first map's tiles.

### Questions for Jamie (one batch; my recommendation is (a) each time)
1. **Sizes.** (a) 48x40 -> 68x56 -> 88x72 -> 108x88 -> 128x104 -> 148x120 (each growth adds 10 tiles left and right, 8 top and bottom; the last is 3x as wide and tall, 9.25x the tiles). (b) smaller, +8 / +6 per side: ... -> 128x100 (6.7x the tiles). (c) bigger, +12 / +10 per side: ... -> 168x140 (12.25x). Why (a): it is the "2-3x" you expected, each new band is wide enough for a cave and its leash, and with the fixes in g. the map size stops costing frame time; the number of units is the real cost and stays bounded.
2. **Trigger.** (a) every cave of the current land cleared (the North Burrow raid cave does not count). (b) the next impressiveness level (there are only 3 levels above the first, so not 5 steps). (c) a building count (for example 15 / 30 / 50 / 75 / 100).
3. **Where the land grows.** (a) all four sides: the city stays in the middle; the camera stays where it is and can scroll further; the minimap keeps its size and shows the whole map, a bit more zoomed out after each growth. (b) only east and south (the city ends up in the top-left corner). (c) all four sides, but the minimap shows only the area around the camera at 1 px per tile.
4. **Old Settlement saves and the other maps.** (a) Settlements stay as legacy cities: they load with every building, villager, cave and camp, keep running and sharing the stock; C and the city button appear only in such a save and only switch city (never found one); the home map grows as usual. All 20 map files stay (New game picker, legacy cities); the new land uses the home map's biome; nothing is deleted. (b) merge: move each Settlement's buildings onto the home map's new land where they fit (a whole town rarely fits; whatever did not fit would have to stay a legacy city anyway). (c) remove the Settlement code and files (old Settlement cities would be lost; not recommended).
5. **Difficulty and texts.** (a) enemies of step k's land x(1 + 0.2k) on top of the difficulty slider (x1.2 ... x2.0, the old Settlement step), waves +1 every 2 steps, rewards +25% per step, 1 camp per step. Quest 10 stays "Clear every cave" (= the current land), 11 becomes "Grow the land twice" (+30F 30W), 12 "Win over a camp" (moved up), 13 "Grow the land 5 times" (+50G). Hints: "Clear every cave to grow the land" replaces the Settlement hint, "Press C twice..." goes, a new hint after the first growth: "New caves wait at the edge". Achievements keep their ids: New Horizons = "Grow the land", Realm of Three becomes "Vast Realm: grow the land 5 times". (b) as (a) but x(1 + 0.3k). (c) your own texts.

### Jamie's answers (2026-12-04, one batch): 1c 2a 3a 4c 5a
- **Sizes (1c, the bigger set):** 48x40 -> 72x60 -> 96x80 -> 120x100 -> 144x120 -> 168x140. Each growth adds 12 tiles on the left and right and 10 on the top and bottom, so after step k the land is the rectangle from (-12k, -10k), size (48 + 24k) x (40 + 20k). Final: 23,520 tiles (12.25x).
- **Trigger (2a):** every cave of the current land cleared (the North Burrow raid cave does not count).
- **Sides (3a):** all four sides. The camera stays where it is with wider limits; the minimap keeps its box and shows the whole map, more zoomed out after each growth.
- **Settlements (4c): delete the Settlement code and files.** This overrides "never lose a player's buildings" for Settlement cities only (the consequence was in the question and in the earlier Expanding world answer, which was the same). What I do with it:
  1. An old save with Settlements loads its home city only: every home building, unit, cave, camp, dungeon and the shared stock come back; the `settlements`, `view_town` and `unlocked` keys are read but ignored. One load note says so ("Loaded: Settlements are gone, your home land grows now"). The home caves were all cleared in such a save (that is how the first Settlement unlocked), so the home map also grows once right after loading.
  2. Files deleted (approved by 4c): `scripts/settlements.gd`, `data/settlements.json`, `tests/test_settlements.gd`, `tests/settlement_sim.gd`, `tests/settlement_shot.gd` (each with its `.uid`), the Outpost type (`"outposts"` in `data/buildings.json`) and its art (`buildings/outpost.png`, `outpost_w.png`, `icons/outpost.png`, `ui/city.png`, each with its `.import`), `make_outpost` in `tools/make_sprites.py` and those 4 entries in `tools/sprite_hashes.json`. Code removed: the C key, the HUD city button, `found_settlement` / city switching, the Outpost rules (`territory.keep_override`, "Outpost fell"), the Settlement quests, hints and achievement conditions, the Settlement lines in README / PLAY text.
  3. Kept on purpose: `data/hostile_settlements.json` (the Northbarrow Clan raids, not this feature), the 20 map files (New game picker; the new land takes the home map's biome), the old `screenshots/settlement_*.png` (history pictures that older sections of this file point to; nothing in the game uses them), and `main.towns` as a one-city list (about 40 game and test uses read `main.towns[0]`; removing the list itself would change many files for nothing).
  4. `settlement_sim` goes with the code, so the sim table has 10 old sims plus the new `grow_sim`.
- **Difficulty and texts (5a):** enemies of step k's land x(1 + 0.2k) on top of the difficulty slider; waves +1 every 2 steps (+floor(k / 2)); rewards +25% per step; 1 camp per step. Quests: 10 "Clear every cave" (the current land), 11 "Grow the land twice" (+30F 30W), 12 "Win over a camp" (+30G, Manor everywhere; moved up from 13), 13 "Grow the land 5 times" (+50G). Hints: "Clear every cave to grow the land" replaces the Settlement hint, the "Press C twice" and "Place your Outpost" hints go, new hint after the first growth: "New caves wait at the edge". Achievements keep their ids: New Horizons = "Grow the land", Realm of Three becomes "Vast Realm" ("Grow the land 5 times").

### Step 3: save migration (done)
- **Fixtures written by the OLD game** (origin/main 7e8c974, a scratch script run before any code change; `tests/fixtures/`): `v7_village_basic.json` (26 buildings, 1 of 3 caves cleared), `v7_village_all_caves.json` (the same town with every cave cleared, plus buildings at the old edges: Houses at (0, 0) and (46, 38), a Farm at (0, 37), Roads on row 39, Walls on column 47), `v7_village_settlements.json` (that home plus 2 founded Settlements with Outposts, 3 and 2 buildings, shared stock 61/74/52/33), `v7_plain.json` (no village mode).
- **`test_save_v8.gd` came first:** against a do-nothing stub it failed 19 checks (and 7 script errors cut its test functions short). Now **156 passed**: version 8; the four fixtures load with every home building back (id, type, tile), nothing overlapping or standing on terrain; the all-caves save grows once right after loading (72 x 60 from (-12, -10), 3 new uncleared caves on the new land, the edge buildings untouched, nothing within 3 tiles of the old edge, "The land grows! (1/5)"), saved again and loaded it stays level 1; the Settlement save loads one city with the stock and says "Settlements are gone. The land grows! (1/5)"; the same games written as versions 1-6 load (the all-caves one grows once each time); version 8 round trips at every level 0-5 with Roads on negative tiles (same land, buildings, terrain on every tile, caves, map objects, camps); a level 2 file loads the same without village mode; six kinds of broken `growth` are refused.
- Found on the way: a float multiplier like 1.4 came back as 1.4000000000000001 from a file written without full precision, so multipliers are stored as `roundi(x * 100) / 100.0` (exact in any file).
- Code (the core had to exist for the saves): `grid_model.gd` bounds (`origin`, `bounds`, `grow_to` + `finish_growth`, quiet `set_terrain`, `NO_TILE`); `map_growth.gd` (level, steps, trigger, apply, save / replay / grow-after-load, `check()`); `land_gen.gd`; `data/growth.json`; `town.apply_land()`; caves (`add_caves`, per-cave `mult`), map objects (`add_objects`), camps (`place_land`, unique ids, `mult` saved); army (grid over the bounds, route ids with the origin, `NONE` far away, per-unit `mult`, rebuild on `bounds_changed`); walkers (bounds, `NO_DOOR`, carriers check it); territory (bounds); grid view (`NO_CELL` far away, outline); terrain view (bounds); camera (`map_origin`, `min_cam`); minimap (fixed box, `tiles_per_px`, priority sampling, partial refresh); dungeons and revenge raiders of newer land x the cave's `mult`; `save_game.gd` VERSION 8.
- Two reference cycles found by the exit warnings (balance_sim printed "24 ObjectDB instances leaked" after my first version): lambdas that held the model inside the model's own signal (minimap, territory). Now methods; the leak lines are back to the baseline's level (19 suites print them, 20 did before).
- **Settlements deleted (4c)** in the same commit, because the save format needed it: files as listed under Jamie's answers; `main.gd` (no `settlements`, `found_settlement`, `show_town`, C key, Outpost-fell branch), `town.gd` (no `enemy_mult`, `short_name`, `set_viewed`, `cam`, Settlement `load_state`, `shared` stock), `economy.gd` (no `cap_source` / shared stock), `territory.gd` (no `keep_override`), `hud.gd` (no city button), `minimap.gd` (no `set_town`), `toolbar.gd` (no `add_type`), `impacts.gd` (no `silent`), `building_catalog.gd` / `buildings.json` (no "outposts"), `raids.gd` (no Outpost target), `village.gd` (home only), quests / hints / achievements as answered.

### Step 4: growth core (done)
- **`test_map_grow.gd`, 63 checks:** one growth keeps every coordinate (every building's id, type, tile and size; the Keep at (22, 18); every influence tile; the old caves' tiles and progress; camps; guards; map objects; the same cleared dungeon world; a soldier; the camera position) while the camera's limits and the minimap scale follow; the five sizes with 3 / +3 / +4 / +4 / +5 / +5 caves; a 6th growth and clearing the last land's caves do nothing; the trigger (two caves of three: nothing; the last: the land grows at the end of that frame with "The land grows! (1/5)", and again "(2/5)" after the new caves); three triggers in one frame give one growth; the new land is walkable for soldiers and villagers, buildable only inside a ring (a Road and a House on negative tiles, whose ring spreads the land); a replayed step (the load path, where no camp rebuilds anything) updates the army's and villagers' grids by itself; no `settlements` node, no city button, C, C does nothing, no Outpost type or button, no Settlement quest or hint; no growth without village mode.
- The core code came before this suite (step 3 needed it), so its teeth were shown by breaking the code on purpose and running it: growth moving the origin back to (0, 0) -> 18 failures; no trigger in main -> 3; the army's grids ignoring the growth -> 2; the walkers' grid ignoring it -> 1; no last size -> 3; no once-per-frame protection (guard and re-check removed) -> 2. Every break was reverted.

### Step 5: new land content (done)
- **`test_new_land.gd`, 36 checks:** step 1 brings 3 caves at x1.2 with the map wave patterns and +25% rewards; an enemy there has HP and damage x1.2, the difficulty slider multiplies on top and back; a new cave can be cleared and pays; its dungeon is x1.2; step 5 brings 5 caves at x2.0 with waves +2. Next to the real v7 town built out to the old edges (the all-caves fixture), steps 1-5 keep every rule (on the new land past the 3-tile strip, 1-6 tiles from the outer edge, no building in a leash, leashes apart, the Keep rule, every cave reachable on foot) and no building is walled in. 2-4 map objects per step with their still units, breakable; lakes and rocks; the home biome; one camp per step with its hall on the new land and 6 guards at x1.2; unique camp ids. Two identical games get identical land, Whispering Woods other land. **All 20 maps grow 5 times by these rules.**
- The first run of the suite found a real gap: a camp's hall could stand inside the 3-tile strip next to the old land (now halls keep off the strip too). Teeth: terrain allowed in the strip -> 6 failures; a leash allowed to hold buildings (and caves pushed inward) -> 7; no wave step -> 1; no multiplier on cave enemies -> 3.
- **Known flaky check (not from this work):** `test_neutral_camps` "guards attack the intruder" fails about 1 run in 6; it does the same on the start commit 7e8c974 (6 runs there: 1 failure).

### Step 6: big-grid performance (done)
- **Where the time went at 168 x 140** (`tests/grow_perf.gd`, native headless with Godot's 6.9 ms idle sleep switched off): every water frame (1.5 a second) drew the whole terrain again (22-45 ms); removing a building rebuilt every army grid (36 ms); every placement or removal rebuilt the villagers' grid (9 ms); `production_rates()` asked every building's needs_near rule every frame (squared in the city size); camp guards on the far new land patrolled unseen (about half the army's time per frame).
- **Fixes (no rule or number changes; the same results, less work):**
  - `terrain_view.gd`: the land is drawn in 16 x 16 chunks, each drawn once; a chunk's water tiles sit on their own layer over it, and only those layers are drawn again when the water frame changes; a tile change redraws its chunk and its neighbours' chunks. Water is opaque, so this looks exactly like the old one-pass drawing: **128 window shots (4 maps x 16 camera spots x both water frames) are pixel-identical to the start commit** (xvfb + opengl3; 90 of them show water).
  - `walkers.gd`: a placed / removed building or a changed tile sets only its own tiles again (`_cell`, the same rules as the full rebuild).
  - `army.gd`: a removed building, a broken map object and a won or overrun camp set only their tiles again in every grid (`update_cells` / `_nav_cell`); the full rebuild stays for growth, load and the dungeon door.
  - `economy.gd`: `is_active()` is cached until `GridModel.buildings_revision` moves (it goes up before every placed / removed signal, so listener order can't serve a stale answer); with a `source_check` hook it is never cached.
  - `camps.gd` / `army.gd`: a camp of a grown map's newer land (only those carry "mult") sleeps while calm, off screen and with no soldier or raider within ring + 12 tiles: its guards skip their turn (`army.asleep`). The map's own camps never sleep, so a map that never grew is untouched. Army step at size 5: 0.72 -> 0.28 ms.
- **Suites after the fixes: 48 suites, 3006 passed, 0 failed.** The first full run caught a real mistake in the activity cache (it kept answers made before a test set `source_check`: 7 failures in test_carriers / test_storehouse); fixed by the revision rule above. The leak lines at exit are audio playbacks still playing when a suite quits; their counts move from run to run on the start commit too (test_army: 14 there, 18-20 here).
- **Native frame time, ms** (grow_perf: the Keep at (22, 18), the city as a fixed ring pattern of Houses / Farms / Woodcutters / Roads, every cave cleared before each growth):

| | start commit 7e8c974, 48 x 40, 150 buildings | branch, 48 x 40, 150 | branch before step 6, size 5 (168 x 140), 150 | branch now, size 5, 150 | branch before step 6, size 5, 400 | branch now, size 5, 400 |
|---|---|---|---|---|---|---|
| frame, camera still: mean / p95 / max | 2.87 / 4.01 / 7.60 | 1.79 / 2.45 / 4.71 | 4.00 / 5.56 / 26.55 | **2.44 / 3.35 / 5.35** | 11.91 / 24.31 / 44.16 | 5.24 / 8.38 / 15.77 |
| frame, camera panning: mean / p95 / max | 2.67 / 3.91 / 7.86 | 1.70 / 1.83 / 3.81 | 3.91 / 4.81 / 22.64 | **2.34 / 2.67 / 7.72** | 11.87 / 24.64 / 40.52 | 5.18 / 8.39 / 16.93 |
| place a House + its frame: mean / max | 14.89 / 19.45 | 10.15 / 11.73 | 23.87 / 37.32 | 11.36 / 12.90 | 63.78 / 87.05 | 29.82 / 33.51 |
| remove a House + its frame: mean / max | 18.39 / 21.53 | 10.13 / 11.63 | 63.36 / 77.78 | 11.49 / 13.27 | 110.47 / 173.15 | 30.60 / 37.83 |
| frame with a water frame change (worst of 5) | 4.07 (whole map) | 2.40 | 22.18 (whole map) | 3.60 | 45.32 (whole map) | 10.70 (mostly the city's own frame) |
| whole terrain drawn again (now only growth / load) | 4.35 | 5.61 | 22.18 | 22.77 | 45.32 | 28.77 |
| army grids full rebuild (now only growth / load / dungeon door) | 3.29 | 3.50 | 36.15 | 36.13 | 35.63 | 36.82 |
| villagers' grid full rebuild (now only growth / load) | 1.66 | 1.67 | 8.96 | 9.24 | 10.57 | 11.54 |
| minimap full refresh (now only growth / load) | 1.93 | 2.45 | 23.20 | 24.87 | 24.22 | 25.74 |
| growth steps 1-5 | - | - | 43 / 79 / 156 / 189 / 221 | 25 / 40 / 59 / 85 / 116 | 37 / 73 / 101 / 146 / 197 | 24 / 40 / 61 / 88 / 125 |

- **Web frame time, ms** (official 4.7.2 web templates, SHA-512 of the .tpz matched the official SHA512-SUMS.txt, only the web_*.zip installed; a copy of each project with `tools/web_perf/` as its main scene; headless Chrome 158 with software WebGL (ANGLE -> Vulkan -> llvmpipe), 512 x 512 page; work per frame = first `_process` of the frame to `frame_post_draw`; 600 frames; 0 console errors in every run):

| | start commit, 48 x 40, 150 | branch, 48 x 40, 150 | branch, size 5, 150 (run 1) | branch, size 5, 150 (run 2) |
|---|---|---|---|---|
| work, camera still: mean / p95 / max | 21.45 / 31.9 / 48.9 | 16.5 / 22.5 / 46.8 | **17.63 / 24.6 / 34.1** | **18.41 / 26.6 / 39.4** |
| work, camera panning: mean / p95 / max | 21.47 / 30.7 / 42.7 | 11.47 / 16.0 / 25.9 | 13.32 / 19.6 / 51.4 | 12.95 / 19.7 / 30.6 |
| time between frames, camera still: mean | 59.5 | 49.0 | 49.0 | 51.6 |

- So with the same city the fully grown map is **not slower than the start commit** (native and web). A city of 400 buildings (more than 48 x 40 can hold) costs more per frame and per placement; that is the city's size, not the map's (the same per-building costs as before: the grid view draws every building and the influence ring 8 times a second, `territory.cells()` 3.7 ms with 341 sources after a change, `jobs._on_placed` 2.9 ms).
- **Paused here (2026-12-05)** at Jamie's request to hand over to a cloud session. Pushed to `claude/growing-map` on GitHub at Jamie's word ("push the necessaries to github"); no PR, nothing merged, main untouched. The same commits also went to Jamie as a git bundle (`CornerKingdoms-growing-map.bundle`).
- **Resumed 2026-12-05 in a cloud session** (Linux VM, 4 cores; Godot 4.7.2 and the official 4.7.2 web templates, SHA-512 checked again, only the web zips installed). This machine is slower and noisier than the first one, so every before / after below was measured here, one run at a time.
- **`tests/test_big_map.gd` (new suite, 124 checks, about 4 s):** a village game grown 5 times by the real trigger (the Keep at (22, 18), every cave of the land cleared, the land grows at the end of that frame), then at 168 x 140 from (-60, -50):
  - camera: origin and size, min cam (-960, -800), max cam (1472, 1232), at max cam the last column ends at the window's right edge and the last row just above the toolbar; set_cam clamps both ways; held Left + Up and D + S reach the corners and stop; the camera did not move through the 5 growths, and the 5th message says (5/5);
  - minimap: the same 52 x 44 box, 3.5 tiles per pixel, every tile in exactly one pixel block (1920 blocks = 23,520 tiles), the corners, the Keep's tile at pixel (23, 19), pixel -> world -> pixel for all 1920 pixels, priority colours (the Keep, a cave of the 5th land, a House on negative tiles), a partial refresh equal to a full one, the view rectangle at both corners, real mouse clicks on 3 pixels and a drag, unit marks at the land's corners inside the box;
  - terrain: 110 chunks, each its 16 x 16 cell cut to the land, covering every tile once; the water layers hold exactly the water tiles (each once, in its own chunk, a layer only where there is water), also after a tile of the new land turns to water and back;
  - path grids: walkers.astar (weights too), army.astar, army.foe_astar and all 30 leash grids equal a full rebuild after the 5 growths, after 7 placements (a 4x4 Storehouse, a Farm far out, a Gate, a Road and a Wall inside a 5th-land cave's leash), after removals, after a broken map object and after a won camp;
  - paths: a villager to a Farm (every tile negative), a villager path from the old town to the far corner, a carrier from a Woodcutter to a 4x4 Storehouse door to door (walked there and back), a soldier's path and walk to the far corner, the raiders' grid the way back; never a solid tile;
  - 4x4 Storehouse piles on negative tiles (the right steps, on their pallets inside the 64 x 64 yard);
  - Auto (a real click on the People panel button) gives jobs at workplaces that all stand on the new land, and their villagers walk there over open tiles;
  - raids: a revenge raid from a 5th-land cave (its dungeon is x2.0; the run fails): 3 raiders carry the cave's x2.0 on top of the difficulty (HP and damage), reach the House by the mouth over the new land and hit it, never on a solid tile; a Northbarrow party marches on its target.
- **It found two bugs, both fixed:**
  - `minimap.gd` `tile_px()` (new on this branch) used floor(d / s), but `_block()` draws tiles floor(p s) .. floor((p + 1) s) - 1, so at 1.5 / 2.5 / 3.5 tiles per pixel some tiles (e.g. tile 3 at 3.5) "belonged" to pixel 0 while pixel 1 drew them: the partial refresh after a placement could miss the pixel that shows it (a stale pixel until the next full refresh) and a unit mark could sit one pixel off. Now p = ceil((d + 1) / s) - 1, the exact inverse of `_block()`. A map that never grew is 1 tile per pixel and keeps the old path (same pixels).
  - `army.gd` `_on_building_changed()` (code from before this branch): it skipped every walkable tile after the foe grid, so a Gate placed inside a cave's leash stayed open in that leash grid (the cave's enemies could walk through it) until the next full rebuild. The start commit rebuilt everything on every removal, which hid it; with step 6's per-tile removals it lasted longer. Now each footprint tile is set by `_nav_cell()` (the full rebuild's rules); every other tile ends exactly as before.
- **`camps._add_camp()` now sets only the hall's 4 tiles** (`army.update_cells`) instead of a full rebuild per camp (about 48 ms each at 168 x 140 here). A new game and a growth have up-to-date grids when a camp is added, and `load_state()` still ends with one full rebuild; test_big_map proves the grids equal a full rebuild after the 5 growths.
- **The test has teeth:** each break below, made on purpose in a scratch copy, makes test_big_map fail (then thrown away):

| Break | test_big_map |
|---|---|
| camps: the hall tiles not set in the grids | 2 fail (army and foe grids after the growths, 4 tiles) |
| army: a removal leaves its tiles | 3 fail (army 9 tiles, foes 10, 2 leash grids) |
| walkers: a removal leaves its tiles | 1 fail (11 tiles) |
| walkers: a placement leaves its tiles | 3 fail (after the growths, after placements (58 tiles), after the won camp) |
| minimap: the old floor(d / s) | 3 fail (block mapping, the blocks tile the land once, the House's pixel) |
| army: the old `_on_building_changed()` | 1 fail (leash g2_3 at the Gate (-24, -16)) |

- **Native ms on this machine** (grow_perf as above, with a new last row: Save, then what the pause menu's Load does; 150 buildings at size 5: the median of 4 runs before and 5 runs after the camp change, the load row 4 runs; the rest one run each):

| | start commit, 48 x 40, 150 | branch now, 48 x 40, 150 | before the camp change, size 5, 150 | now, size 5, 150 | before, size 5, 400 | now, size 5, 400 |
|---|---|---|---|---|---|---|
| frame, camera still: mean / p95 / max | 4.26 / 6.30 / 13.58 | 2.69 / 3.91 / 8.24 | 3.52 / 5.18 / 8.81 | **3.44 / 4.59 / 7.57** | 7.25 / 11.79 / 19.99 | 6.62 / 11.61 / 19.84 |
| frame, camera panning: mean / p95 / max | 3.87 / 5.98 / 12.69 | 2.61 / 3.92 / 9.81 | 3.45 / 4.86 / 6.93 | **3.51 / 5.20 / 8.04** | 6.44 / 10.94 / 13.81 | 7.53 / 12.31 / 19.30 |
| place a House + its frame: mean / max | 21.97 / 26.58 | 13.75 / 17.79 | 16.40 / 21.86 | 14.83 / 16.99 | 36.02 / 39.98 | 41.40 / 55.11 |
| remove a House + its frame: mean / max | 27.36 / 32.70 | 15.94 / 27.02 | 16.25 / 20.00 | 15.03 / 17.46 | 37.63 / 42.22 | 45.14 / 66.86 |
| growth steps 1-5 | - | - | 31 / 55 / 84 / 118 / 169 | **24 / 39 / 57 / 85 / 114** | 31 / 59 / 87 / 154 / 187 | 22 / 41 / 57 / 82 / 109 |
| load the game from its save (read, new scene, apply, first frame) | 615 | 468 | 1012 | **685** | 3065 | 2985 |

  (The 400-building place / remove rows moved both ways between single runs; nothing in them changed.)
- **Web ms on this machine** (the same harness as above; headless Chrome with software WebGL, here ANGLE -> Vulkan -> SwiftShader, so not comparable with the first machine's table; one browser, the three pages one after another; 600 frames each; **0 console errors on every page**):

| | start commit 7e8c974, 48 x 40, 150 | branch now, size 5, 150 | branch now, size 5, 400 |
|---|---|---|---|
| work, camera still: mean / p95 / max | 42.04 / 56.5 / 79.1 | **33.41 / 43.3 / 51.5** | **42.16 / 55.6 / 70.5** |
| work, camera panning: mean / p95 / max | 41.74 / 53.7 / 90.2 | 23.56 / 32.8 / 46.7 | 29.92 / 45.3 / 60.3 |
| time between frames, camera still: mean | 58.78 | 49.64 | 58.37 |

- So at the biggest size the game is still not slower than the start commit: with the same 150 buildings it is faster natively and on the web, and even a 400-building city at 168 x 140 costs no more per frame on the web than the start commit's 150 at 48 x 40.
- **Suites on the step 6 commit ea07a2a (a clean copy of it): 49 suites, 3130 passed, 0 failed** (the 3006 before + test_big_map's 124), no script errors.

### Step 7: Settlement flow out of the player's game (done)
- The Settlement code, data and suites already went in step 3 (Jamie's 4c): no Settlement node, unlock line, C key, city button, Outpost type or button, Settlement quest, hint or achievement (`tests/test_map_grow.gd` "no Settlement flow is left" presses C twice and checks all that); `test_settlements`, `settlement_sim` and `settlement_shot` were deleted then.
- Searched every text a player can see: every string in `data/*.json` (the top-level "info" of a file is a note for developers and never shown; nested "info" texts ARE shown: achievement lines, building and tech infos), the scenes, the scripts (status-line messages, labels, buttons, tooltips, the pause menu and its pages) and the README.
- Three lines still spoke of several cities; changed (text only, no number changes):
  - `shop.gd`: a realm-wide quest unlock (quest 12's Manor) said "Manor unlocked in every city"; now "Manor unlocked in <map name>", like every other unlock (one city now).
  - `toolbar.gd`: the Shop button's tip "This city's buildings" -> "Buildings to place".
  - `data/achievements.json`: Wide Lands "Own 400 tiles in one city" -> "Own 400 tiles of land".
- Kept on purpose: "Settlements are gone." (what an old save with Settlements says when it loads: Jamie's 4c); code comments and the top-level "info" notes that still mention Outposts or settlements (never shown); `data/hostile_settlements.json` is the Northbarrow Clan's data (an enemy settlement, not the player's Settlements; its file name is never shown).
- README: a new section "The growing map" (one map that grows on all four sides when every cave of the land is cleared, the six sizes, nothing moves, new caves and a camp per growth with the multipliers, building where influence reaches, and that old saves say "Settlements are gone.").
- 4 new checks in `tests/test_map_grow.gd` (now 67): no string of any data file speaks of Settlements, Outposts or several cities; the live UI (every Label, Button, LineEdit, RichTextLabel and tooltip under the root, with the shop, the People panel, the pause menu and its Achievements page open: 159 texts) neither; the Shop tip's 3 lines; the realm unlock line names the map. **Seen failing on the old texts first** (a scratch copy with the three old lines): 63 passed, 4 failed, one per check. With the new texts: 67 passed, 0 failed; test_shop 65, test_achievements 30, test_tutorial_quests 67, test_scene 38, test_touch 17, test_menu 60, all 0 failed.

### Step 8: sims before / after (done)
- All sims on the start commit 7e8c974 (step 1's logs) and on the branch after step 7 (1d80549 + the new grow sim), the same runner (4 at a time, each with its own `XDG_DATA_HOME`), compared line by line. **balance_sim and impress_sim do not move at all**, so no stop for the 10% rule.

| Sim | Start commit 7e8c974 | Branch | Move |
|---|---|---|---|
| balance (plain) | Mossy Hollow cleared 4:21, 1 of 6 lost, PASS | identical log | 0 |
| balance --village, --village --latch | barracks 0:43, army 1:49, arrival 2:07, cleared 2:19, 1 of 6 lost, PASS | identical logs | 0 |
| impress, impress --latch | first level 5:58, Imp 50.8 at 6:00, 75.8 at 12:00, PASS | identical logs | 0 |
| impress --pure | FAIL, never (known, accepted) | identical log | 0 |
| raid | 3 raiders killed, 1 soldier lost, PASS | identical log | 0 |
| map | 20 maps PASS (army 3:52, cleared 4:15-4:23) | identical log | 0 |
| dungeon | PASS (levels 1-3: 1:02 / 1:26 / 2:17) | identical log | 0 |
| north_raid | 4 raids, 14 killed, 0 lost, lowest Keep HP 142, PASS | identical log | 0 |
| settlement | x1.2 cleared 4:21 (2 lost), x1.0 4:19 (1 lost), PASS; 1 city 99 us/tick, 6 cities 528 | deleted with the Settlements (Jamie's 4c, step 3) | - |
| grow (new) | - | PASS: 5 growths by the real trigger, all 24 caves cleared by soldiers (table below) | new |

  ("Identical" = every line the same; only the leak warnings at exit and the run times differ, as between two runs of the start commit.)
- **New `tests/grow_sim.gd`** (the growth itself, simulated time, real rules, village mode): the Keep at the map's start tile; then land by land (the first map = land 0, then the 5 rings it grows by) ONE fresh army of 6 (3 Shieldmen + 3 Archers, spawned beside the Keep, no techs) clears that land's caves nearest first, walking from cave to cave; a new army of 6 only when it is wiped out. The land's last cave makes the real trigger grow the map; the next land gets its own army. Camps (their guards only patrol: camps.gd does not run) and north raids are left out; soldiers are spawned, not trained (the economy is balance_sim's and map_sim's job). PASS = every cave of every land falls to soldiers within a 60-minute safety cap per land and the map reaches its 5th size. Deterministic (the same table alone and 4 at a time); about 4 minutes.

| Land | Size | Caves | Enemies | First cave waves | Cleared in | Each cave cleared at (soldiers lost there) | Armies of 6 | Lost | Result |
|---|---|---|---|---|---|---|---|---|---|
| 0 | 48x40 | 3 | x1.0 | [3, 4] | 2:35 | 0:29 (lost 2), 1:31 (lost 6), 2:35 (lost 4) | 3 | 12 | PASS |
| 1 | 72x60 | 3 | x1.2 | [4, 5, 5] | 3:45 | 1:19 (lost 7), 2:06 (lost 1), 3:45 (lost 4) | 3 | 12 | PASS |
| 2 | 96x80 | 4 | x1.4 | [5, 6, 6] | 9:38 | 2:32 (lost 15), 5:29 (lost 11), 7:46 (lost 5), 9:38 (lost 5) | 7 | 36 | PASS |
| 3 | 120x100 | 4 | x1.6 | [4, 5] | 11:54 | 1:49 (lost 6), 5:34 (lost 15), 7:57 (lost 3), 11:54 (lost 14) | 7 | 38 | PASS |
| 4 | 144x120 | 5 | x1.8 | [5, 6, 7] | 27:37 | 4:48 (lost 32), 8:04 (lost 12), 15:36 (lost 30), 19:53 (lost 15), 27:37 (lost 26) | 20 | 115 | PASS |
| 5 | 168x140 | 5 | x2.0 | [5, 6, 7] | 37:54 | 4:48 (lost 21), 14:08 (lost 38), 20:46 (lost 16), 27:59 (lost 25), 37:54 (lost 27) | 22 | 127 | PASS |

  speed: the rules take about 230 us per 0.1 s tick on land 0 and 720-830 us at the 5th size (6 camps' guards and bigger grids; the frame-time tables of step 6 are the real game's cost).
- **What it says about balance (Jamie's 5a numbers, unchanged; an open question in the report):** the first map's first cave costs 2 soldiers, as in map_sim (1-2). Lands 0 and 1 cost 12 soldiers each, lands 2 and 3 about 37, and lands 4 and 5 about 115-127 (20-22 armies, half an hour of fighting each). From the 4th land on, a wave of 5-7 Burrowlings with x1.8-x2.0 HP and damage wins against a plain army of 6 after losing one or two (and they heal between armies), so a player needs a much bigger army or techs there.

### Step 9: phone + web (done)
- **Web export** into `build/web` (git-ignored, `.gitignore` line 36) with the project's "Web" preset (the game only: tests, tools, screenshots and build are excluded) and the official 4.7.2 web templates. It was exported after step 8, and no game file changed after step 7, so it is the branch's game. Checked: a fresh export of the working tree has byte-identical `index.pck`, `index.wasm` and `index.js` (SHA-256 49082df5..., fc74679e..., 33c94cb3...).
- **Desktop shots** (`tests/grow_shot.gd`, new: the real 256 x 256 window under xvfb with OpenGL 3; `xvfb-run -a godot --path . --rendering-driver opengl3 -s res://tests/grow_shot.gd`; 11 checks, 0 failed). Each is also saved as `*_3x.png` (768 x 768, nearest neighbour):

| Shot | What it shows |
|---|---|
| `screenshots/grow_1_before.png` | Before a growth: the 48 x 40 map, a small town round the Keep, every cave cleared but the one nearest the Keep, the minimap at 1 tile per pixel |
| `screenshots/grow_2_after.png` | Right after that cave falls: the status line says "Mossy Hollow cleared! The land grows! (1/5)", the minimap keeps its box and zooms out (72 x 60, the old land in the middle), the camera has not moved |
| `screenshots/grow_2b_new_land.png` | Then the camera on the new land: its camp (x1.2 guards), the ring of the town's influence |
| `screenshots/grow_3_size5_city.png` | Fully grown, 168 x 140 (the 5th size), with a big city (300 buildings placed by the script, 311 in all), the minimap showing the whole land at 3.5 tiles per pixel |

- **Every UI piece above y = 208:** in each of the 4 shots grow_shot walks every visible Label, Button, Panel, PanelContainer, TextureRect and NinePatchRect outside the toolbar strip: **22 pieces in each shot, 0 end below y = 208 or outside the window**, and the status line's text fits (the growth message is 167 of 202 px). The pause menu is the one piece that reaches into the strip (y 38-217 on the web). It is a modal, unchanged since 7e8c974, and closed in the shots.
- **Phone** (`tests/phone_grow.js`, new; `node tests/phone_grow.js <port> <shot dir> tests/fixtures/v7_village_all_caves.json <size-5 save>`). It uses Playwright Chromium with the iPhone 13 preset (390 x 844, dpr 3, touch) and touch only: taps, plus a two-finger drag through the DevTools protocol. `build/web` is served on 127.0.0.1. Saves go straight into the game's IndexedDB (Godot's `/userfs`), written from a same-origin page while the game is closed. After every step the script saves by touch (menu, Save game, Resume) and reads that save back from IndexedDB, so **each step is checked on the game's own state, not only by eye. Last run: PHONE: PASS, 23 passed, 0 failed** (the same 23 in the run before it):

| Step (all by touch) | The game's own save, read back | Result |
|---|---|---|
| A new game: the Keep, then Save game | version 8, 48 x 40, 1 building | PASS |
| The v7 fixture (version 7, every cave cleared, 26 buildings) put in the slot, then Load game (it asks, the second tap loads) | version 8, growth level 1, **72 x 60**, 26 buildings; the status line says "The land grows! (1/5)" | PASS |
| Shop, House, a free tile, the shop icon (closes the shop) | 27 buildings, the House at tile (25, 19) | PASS |
| Two-finger drag | camera (256, 216) -> (346, 276) | PASS |
| Tap on the minimap's bottom-left pixel | camera (-192, 592), exactly the land's bottom-left corner | PASS |
| The size-5 save (grow_shot's city) put in the slot, then Load game | level 5, **168 x 140**, 311 buildings ("Vast Realm" pops: the browser has its own achievements file) | PASS |
| Two-finger drag | camera (248, 208) -> (168, 148) | PASS |
| Taps on the minimap's top-right pixel, bottom-left pixel, then the Keep's pixel | (1472, -800), (-960, 1232), (232, 192): each exactly the expected camera | PASS |
| Shop, House, a free tile, the shop icon | 312 buildings, the House at tile (25, 17) (Wood -15, Pop limit +4) | PASS |
| Nothing crosses y = 208 in the 9 shots taken with the menu closed | the toolbar's top edge is whole in each: y 208 dark in 256 of 256 pixels, y 209 gold in 253 of 256 (the shot with the menu open breaks it: 176 / 1) | PASS |
| Console | **0 errors**. The 10 warnings come from the test browser: SwiftShader's "GPU stall due to ReadPixels" (screenshots) and Chrome's "AudioContext was not allowed to start" before the first tap of each page | PASS |

- **Phone shots** (the game's 256 x 256 canvas at the phone's pixels, 1023 x 1023): `screenshots/grow_phone_1_v7_loaded_grows.png` (the old save loaded and grown, with the message), `grow_phone_2_built.png` (the House by touch beside the Keep), `grow_phone_3_scrolled.png`, `grow_phone_5_size5_city.png`, `grow_phone_8_size5_corner_sw.png` (the far corner of the 5th land: a cave and its guards), `grow_phone_9_size5_built.png`, and `grow_phone_full_page.png` (the whole iPhone 13 screen).
- Found on the way. These are test details, not game bugs:
  - On the web the pause menu has no Exit button, so its buttons sit 10 px lower than on the desktop. grow_shot now prints both layouts (desktop: Resume y 47; web: Resume y 57, Save 76, Load 95, the shop icon at 229..238 x 211..220), and the phone script taps the web ones. The first phone run missed Save because of this.
  - Here, in a software-rendered browser, the save reaches IndexedDB 3-6.5 s after the Save tap (116 KB at size 5); the game has it at once and shows "Saved hh:mm". One run read it back after a fixed 3 s and saw the old file, a false "didn't scroll". The script now waits until the file changes. A diagnostic run showed taps right after a two-finger drag work: 6 of 6 opened the menu.
- Seen, not changed (from before 7e8c974): on a touch screen the status line's hint "Tap build  Hold order  2-finger hold queues  2-finger drag pans" is cut after "2-finger drag p" by the shop icon. It is in the report's open questions.

### Step 10: final run (done)
- Run on the final code: 9d9678f plus this PROGRESS commit (no game file changed after step 7's 1d80549). Linux, Godot 4.7.2, headless, with the same runners as step 1: 4 at a time, each with its own `XDG_DATA_HOME`, and test_save / _v2 / _v6 one after another.
- **Suites: 49 suites, 3134 passed, 0 failed, no script errors** (the start commit: 46 suites, 2878 passed, 0 failed). Counts are passed / failed:

| Suite | Start commit 7e8c974 | Final | Note |
|---|---|---|---|
| test_achievements | 30 / 0 | 30 / 0 |  |
| test_army | 73 / 0 | 73 / 0 |  |
| test_auto_defend | 11 / 0 | 11 / 0 |  |
| test_auto_jobs | 318 / 0 | 306 / 0 | a Settlement's own Auto test removed (4c) |
| test_big_map | - | 124 / 0 | new |
| test_building_hp | 45 / 0 | 45 / 0 |  |
| test_camera | 44 / 0 | 44 / 0 |  |
| test_carriers | 74 / 0 | 74 / 0 | one check: "an Outpost or a House" -> "a House" (4c) |
| test_caves | 29 / 0 | 29 / 0 |  |
| test_desires | 117 / 0 | 117 / 0 |  |
| test_difficulty | 49 / 0 | 49 / 0 |  |
| test_dungeon | 155 / 0 | 155 / 0 |  |
| test_economy | 81 / 0 | 81 / 0 |  |
| test_finish_walls | 16 / 0 | 16 / 0 |  |
| test_grid_model | 33 / 0 | 33 / 0 |  |
| test_growth | 41 / 0 | 41 / 0 |  |
| test_hostiles | 18 / 0 | 18 / 0 |  |
| test_impress | 104 / 0 | 103 / 0 | file unchanged: one check per building type, and the Outpost type is gone (4c) |
| test_influence | 48 / 0 | 48 / 0 |  |
| test_jobs | 95 / 0 | 95 / 0 |  |
| test_live_production | 15 / 0 | 15 / 0 |  |
| test_map_grow | - | 67 / 0 | new |
| test_maps | 38 / 0 | 38 / 0 |  |
| test_menu | 60 / 0 | 60 / 0 |  |
| test_nav | 16 / 0 | 16 / 0 |  |
| test_neutral_camps | 56 / 0 | 56 / 0 | the camp quest is 12th now (index 11) |
| test_new_land | - | 36 / 0 | new |
| test_people_panel | 51 / 0 | 51 / 0 |  |
| test_pin | 38 / 0 | 38 / 0 |  |
| test_raids | 42 / 0 | 42 / 0 |  |
| test_research | 56 / 0 | 56 / 0 |  |
| test_review | 46 / 0 | 46 / 0 |  |
| test_save | 60 / 0 | 60 / 0 |  |
| test_save_v2 | 42 / 0 | 42 / 0 |  |
| test_save_v6 | 54 / 0 | 50 / 0 | version 8; the Settlement part of the round trip removed (4c) |
| test_save_v7 | 60 / 0 | 54 / 0 | version 8; the Settlement Storehouse test removed (4c) |
| test_save_v8 | - | 156 / 0 | new |
| test_scene | 38 / 0 | 38 / 0 |  |
| test_settings | 19 / 0 | 19 / 0 |  |
| test_settlements | 85 / 0 | - | deleted with the Settlements (4c) |
| test_sfx | 158 / 0 | 158 / 0 |  |
| test_shop | 76 / 0 | 65 / 0 | the Settlement and Outpost checks removed (4c) |
| test_storehouse | 81 / 0 | 81 / 0 |  |
| test_tech_tree | 127 / 0 | 125 / 0 | "a Settlement founded later" removed (4c) |
| test_touch | 17 / 0 | 17 / 0 |  |
| test_tutorial_quests | 70 / 0 | 67 / 0 | the run grows the land twice instead of founding a Settlement |
| test_walkers | 14 / 0 | 14 / 0 |  |
| test_walls | 48 / 0 | 48 / 0 |  |
| test_window | 52 / 0 | 52 / 0 |  |
| test_yards | 78 / 0 | 75 / 0 | shared stock and Outpost checks removed (4c) |
| **Total** | **46 suites, 2878 passed, 0 failed** | **49 suites, 3134 passed, 0 failed** | |

- **Sims:** the 10 shared sims are line for line the same as on the start commit (only the leak lines at exit and the run times differ):
  - balance (plain, --village, --village --latch): PASS
  - impress (plain, --latch): PASS, first level at 5:58
  - impress --pure: FAIL, as on the start commit (known, accepted)
  - raid, map (20 maps), dungeon, north_raid: PASS
  - settlement_sim went with the Settlements (4c)
  - grow_sim: PASS, with the same table as step 8 (deterministic)
- **Old tests changed in this chat, and why.** Every change is there because the Settlement flow went (Jamie's 4c) or because of the growth itself. No other old check was changed or removed:
  - `test_save_v6.gd`: the version check says 8 instead of 7. The round trip no longer founds a Settlement, and its 4 Settlement checks went (the home city's checks are unchanged).
  - `test_save_v7.gd`: the version check says 8. "Reads back as version 7" becomes "as the current version" (2 checks). `_test_settlement` (an old Storehouse inside a Settlement) went; old saves with Settlements are covered by test_save_v8.
  - `test_tutorial_quests.gd`: the new player clears every cave and the land grows twice, instead of founding a Settlement with C, C and placing its Outpost. So the hints change ("Clear every cave to grow the land", "New caves wait at the edge"), the quest ids become grow2 / camp / grow5 instead of found / Outpost / camp, and the panel shows Quest 12/n instead of 13/n. The save test is of the grown game (camps, shop, land level 2) instead of two cities, and the saved hint is "caves" instead of "found".
  - `test_neutral_camps.gd`: the camp quest index 12 becomes 11 (the camp quest is 12th since the Settlement quests went). Same checks.
  - `test_auto_jobs.gd`: `test_settlement_auto` went (a Settlement's own Auto and Always switch), with its helper.
  - `test_shop.gd`: the Settlement part of `_test_cities` went (founding one, its own locks, the Outpost, a city unlock, switching cities); "a realm unlock opens it in the city" stays. The Outpost's influence check went.
  - `test_tech_tree.gd`: "a Settlement founded later has every new bonus" and "Stone Walls is unlocked there too" went.
  - `test_yards.gd`: `town()` no longer takes a shared stock (the Settlements' shared stock is gone); the Outpost check and `test_settlements` (home first, then the Settlements) went.
  - `test_carriers.gd`: "an Outpost or a House is not a depot" becomes "a House is not" (the Outpost type is gone).
  - `test_impress.gd`: not changed. It has one check per building type, and the Outpost type is gone, so it has 103 checks instead of 104.
  - Deleted with the Settlements (4c, step 3): `test_settlements.gd`, `settlement_sim.gd`, `settlement_shot.gd` (each with its `.uid`).
- **New tests:** `test_save_v8.gd` (156), `test_map_grow.gd` (67), `test_new_land.gd` (36), `test_big_map.gd` (124); `grow_sim.gd`, `grow_perf.gd`, `grow_shot.gd`, `phone_grow.js`; 4 fixtures written by the old game.
- **What is NOT verified:**
  - The Windows exe: not built or run (Linux here). `build/CornerKingdoms_win64.zip` on main is the old game.
  - A real phone and Safari: only Chromium's iPhone 13 emulation with software WebGL.
  - Hand play of all 5 growths in real time. The growths are driven by the suites, grow_sim (soldiers really fight every cave), grow_shot and the phone run (which loads saves).
  - The sound of the growth (a dummy audio driver here).
  - Frame times on hardware with a GPU (native headless and software-rendered web here).
- **Open questions for Jamie** (nothing below is done):
  1. Balance from the 4th land on (your 5a numbers, unchanged). A plain army of 6 loses 115-127 soldiers per land there (20-22 armies, about half an hour of fighting). Keep it, or soften the later lands (for example x(1 + 0.15k), or waves +floor(k/3))?
  2. test_big_map found and fixed two bugs. One is in this branch's code (minimap `tile_px`). The other is in older code: a Gate placed inside a cave's leash stayed open in that leash grid until the next full rebuild. Merging this branch fixes that one on main too.
  3. From before this work: on a touch screen the status line's hint "Tap build  Hold order  2-finger hold queues  2-finger drag pans" is cut after "2-finger drag p". Shorten it?
  4. The pause menu (a modal, unchanged) reaches y 217 on the web while the game is paused. I counted it outside the "every UI piece above y = 208" rule, as before. Is that right?
  5. Merge to main, the site and Vercel: waiting for your "push".
- **Commits on `claude/growing-map`** (from origin/main 7e8c974; no PR; main, the site and Vercel untouched): 56cd1f9, c6a1bf1 (baseline, design, your answers), 0214eb4 (save version 8 + growth; Settlements removed), a0db1e2 (core and new-land suites), cc20b6d, f80be87 (step 6 part + handover), ea07a2a (step 6), 1d80549 (step 7), 1adab0b (step 8), 9d9678f (step 9), and this PROGRESS commit.

## Storage and trees (2026-12-05, branch `storage-and-trees`, off `claude/growing-map` 3b585a3)
Jamie's task: cone-shaped resource piles, one per corner of the Storehouse yard, that grow live as villagers carry goods in; random trees on the map; Woodcutters chop trees (3 hits, flash + hop, falls to logs, regrows); basic buildings need no extra population. Playable on Vercel.

### Status
- [x] Step 1: prototype the chop cycle (test first); path grids, build rules, frame time
- [x] Step 2: random trees (new games + grown land); old saves get trees once
- [x] Step 3: Woodcutter radius, jobs, carriers; wood income in the sims
- [x] Step 4: cone piles in 4 corners; test_yards + screenshots
- [x] Step 5: remove the population goal; quests + hints
- [x] Step 6: delete dead files; check legacy systems
- [x] Step 7: full suites, sims, screenshots, iPhone 13, web export
- [x] Step 8: push, copy build to site, push, verify Vercel 0 errors
- [x] Step 9: known issues + fix prompt

### Decisions (written before code)
- **Tree storage:** own system `scripts/trees.gd` + `data/trees.json`; NOT map objects, NOT buildings. A tree tile is always solid "object" terrain (standing AND stump), so it is never buildable and always blocks pathing; only its visual + state change. Saved (save version **9**) as top-level `"trees": [{tile:[x,y], state:"standing"|"stump", regrow:float}]`.
- **Save version 9:** VERSION 8 -> 9. Migration: a save without a "trees" key (v8 and older) generates trees once on load (deterministic, all standing) and writes v9.
- **Tree placement + density:** deterministic (seed = map_id + ":trees" for the base map; map_id + ":" + step + ":trees" for each grown band). Target about 1 tree per 40 tiles (~2.5%): base map ~48 trees, each grown band proportional to its area. Clear of the Keep (influence + clearance), cave tiles/leashes/spawn rings, camp rings, buildings, water/rock, roads, and the 3-tile clear strip (grown land).
- **Regrow:** a felled tree (stump) regrows to standing after **60 s** (`data/trees.json` `regrow_seconds`). Fixed timer, no RNG. The stump stays solid, so the tile is never buildable.
- **Chop cycle:** a staffed Woodcutter near a Storehouse (existing `needs_near`) with a tree tile within **tree_radius = 3 tiles (Chebyshev)** is active. It chops the nearest tree in that radius: one hit every **4 s** (flash white + hop), **3 hits**, then the tree falls to a stump (logs) and its regrow timer starts. **Wood production stays 0.3/s continuous while active** (rate unchanged), so balance is preserved; the source gate is static (a tree tile in range). No tree tile in range = inactive (produces nothing) until one regrows or the Woodcutter is moved.
- **Pile layout:** the 4 resources become cone heaps, one per CORNER of the 64x64 yard (Food bottom-left, Wood bottom-right, Stone top-left, Gold top-right), still 5 steps each. store_yards.gd corner positions + make_sprites.py redraws the pile sprites as cones (same 32-colour palette, all original).
- **Population goal:** the worker/population gate (`economy.gd check_place`) already does not apply in village mode (`jobs != null`). Step 5 verifies this and adds a test that the Woodcutter, Farm, Quarry and Market place with no population; no quest/hint text names population today.
- **Quest/hint wording:** the wood hint "Woodcutters must stand near a Storehouse" becomes "Woodcutters chop trees near a Storehouse" (or similar); exact wording in step 5.

### Step 1: prototype the chop cycle (done)
- Baseline: Godot 4.7.2 (`4.7.2.stable.official.ed1daf0bf`) on this machine (Windows); branch `storage-and-trees` off `claude/growing-map` 3b585a3; `--import` exit 0, tree clean.
- New `scripts/trees.gd` (tree state machine: standing -> 3 hits -> stump -> regrow, static source gate, save/load) + `data/trees.json` (tree_radius 3, hits 3, hit_seconds 4, regrow_seconds 60, tiles_per_tree 40) + `tests/test_trees.gd` (**24 passed, 0 failed**): place + solid "object" terrain, the source gate (gap 1 vs 4, a stump still counts), the chop cycle (3 hits with flash + hop, falls to a stump, regrows), no worker -> no chop, save/load round trip.
- Trees use the existing "object" terrain kind, so path grids (army, walkers, carriers) and build rules (no building on solid tiles) already handle them: no new path-grid or build-rule code. Frame time is measured in step 7 (the placeholder draw is a few rects; real sprites land in step 2).

### Step 2: trees on the map + save v9 (done)
- New `scripts/tree_gen.gd` (deterministic placement: base map + each grown band, clear of caves / raid source / camps / start / buildings; about 1 per 40 tiles) + `trees.gd generate()`. Trees wired into `town.build()` (new games), `map_growth.apply()` (each grown band, not on load), `town.tick()`, and saved/loaded (save version 9, top-level "trees"; a save without it gets trees once on load).
- **`Trees.forced` gate** (like `Village.forced`): trees exist only in the real game (the main loop has no script) or when a test sets `Trees.forced = 1`. Every other suite runs without them, so their fixed building tiles stay clear; `test_trees.gd` forces them on.
- **Found and fixed on the way:** base trees were generated before a loaded save's buildings, so `place_with_id` silently dropped any building whose tile got a tree. `town.build()` now generates base trees only when `SaveGame.pending` is empty (a new game); the migration adds them after the buildings, avoiding them.
- Version checks in `test_save_v6/v7/v8` move 8 -> 9. `tests/test_trees.gd` now 32 checks. **Full suite: 50 suites, all pass** (49 + the new test_trees).

### Step 3: the Woodcutter needs a tree (done)
- `economy.source_check = trees.has_source` is set whenever the trees node exists (the real game + `Trees.forced = 1`). A staffed Woodcutter near a Storehouse now also needs a tree tile within tree_radius (3) to work; the chop (3 hits -> stump -> regrow) runs from `town.tick`.
- **Found and fixed:** trees are generated after `army.setup`, and the army does NOT listen to `terrain_changed` (only walkers/minimap/terrain do), so soldiers walked straight through trees. `trees.gd` now holds an army ref and calls `army.update_cells([tile])` on add / clear / load, plus a new `clear()`.
- `balance_sim --village` and `impress_sim` now force trees, clear the random ones, and plant one tree beside each fixed Woodcutter. **Both run line-for-line identical to the baseline** (barracks 0:43, army 1:49, arrival 2:07, cleared 2:19; impress first level 5:58, Imp 75.8 at 12:00) — wood income unchanged, so no 10% stop was needed.
- `tests/test_trees.gd` now 35 checks (adds "trees block soldiers"). Full suite: 50 suites, all pass.

### Step 4: cone piles in the four corners (done)
- The 4 resource piles are now CONES (straight-sided heaps; `_heap` taper `frac ** 1.7` -> linear) in the 4 corners of the Storehouse yard: Food bottom-left, Wood bottom-right, Stone top-left, Gold top-right. `make_store_piles()` draws all four as cones (wood keeps sawn log ends, gold keeps glints); the yard's 4 pads moved from a row (x 2/17/32/47) to the corners (`YARD_PAD_X/Y`).
- `store_yards.gd`: `PAD_X` -> `[2, 49, 2, 49]`, `PILE_Y` -> `[43, 43, 35, 35]` (per-resource). `test_yards.gd` and `test_big_map.gd` position checks updated. `make_sprites.py` re-run: **palette check PASS**.
- Full suite: 50 suites, all pass (`test_neutral_camps` had its one known flaky check fail once; green on re-run).

### Step 5: no population goal + hint wording (done)
- The worker/population gate (`economy.check_place`, `jobs == null` only) never applied in village mode, so the Woodcutter, Farm, Quarry and Market already place with no population. Added `test_trees.test_no_population` (5 checks) to lock it in.
- The wood hint "Woodcutters must stand near a Storehouse" -> "Woodcutters chop trees near a Storehouse" (`data/hints.json`); `test_tutorial_quests` and `test_storehouse` updated to match. No quest text names population. `test_trees` now 40 checks.

### Step 6: legacy systems + minimap tree colour (done)
- Checked the legacy systems via the full suite (50 suites, all pass): carriers, yards, jobs/Auto, impressiveness, influence, map objects, path grids, grown land, quests, hints, achievements and legacy save keys are all green with trees.
- **Minimap tree colour:** trees were drawn as `C_OBJECT` (brown, same as rocks). The minimap now holds a `trees` ref and draws a tree tile as `C_TREE` (dark green `2c5534`), so forests read as forests. `test_trees.test_minimap_tree` locks it in (`test_trees` now 41 checks).
- No dead files were introduced (the cone-pile rewrite replaced, not duplicated, the old drawing).

### Step 7: suites, sims, screenshots, web export (in progress)
- Full suite: 50 suites, all pass (`test_trees` 41 checks). Sims all PASS: `balance_sim --village` and `impress_sim` identical to baseline; `raid/map/dungeon/north_raid/grow` all PASS.
- Screenshots re-rendered on the NVIDIA GPU: `yard_empty/half/full/two` (cone piles in the 4 corners), `yard_carriers` (a carrier hauling logs to the yard), `grow_1_before/2_after/2b_new_land/3_size5_city` (trees on grown land).
- Web export: `--export-release "Web" build/web/index.html` succeeds (index.wasm 39.5 MB, index.pck 1.28 MB). The web templates were already installed at `AppData/Roaming/Godot/export_templates/4.7.2.stable`.
- **iPhone 13 phone run: PASS, 23 passed / 0 failed, 0 console errors** (`tests/phone_grow.js` against a local `python -m http.server`; `phone_grow.js` save-version checks updated 8 -> 9; `package.json` now pins `playwright`).

### Step 8: push + deploy to Vercel (done)
- Game repo: pushed branch `storage-and-trees` (7 commits) to GitHub; `git` creds were fixed with the `gh` token (the bundled GCM prompts on a missing TTY).
- Site repo: `corner-kingdoms-site` cloned, `build/web/*` copied over `public/game/` (only `index.html` + `index.pck` changed — the engine `.wasm` and loaders are identical), committed `1501967`, pushed to `main`.
- **Vercel is live**: `corner-kingdoms-site.vercel.app/game/index.pck` serves 1,283,288 bytes (was 1,218,112) with `Content-Type: application/octet-stream`; the matching `index.html` carries `"index.pck":1283288`. `/play` redirects to `/game/index.html`. No Vercel build log is readable from here (no token/CLI), but the new build serving is proof the deploy succeeded.

### Step 9: known issues + fix prompt (done)
- No known bugs: 50/50 suites, all 8 sims, and the 23-check iPhone 13 run are green.
- **Not verified** (see the report): the Windows exe, and a real phone/Safari run.
- Minor design notes: tree density is sparse (1 tree / 40 tiles); the wood cone uses brown4..1 (a warm tan) so it reads slightly golden next to the paler food cone.

## Release to main + Windows rebuild (2026-12-06)
- `night-work` (13 commits: trees, HUD fade, wall-fix, test fixes) fast-forwarded into `main` on top of origin/main 74730f3. Branch `claude/prompt-builder-codex-completion-150ebc` held nothing new (tip eb900f6 already in main).
- NOT merged on purpose: `origin/claude/affectionate-brown-ebr7z2` (older competing tech tree; main already has the tech tree from `claude/tech-tree`, merge conflicts in 20+ files), `expanding-world` (design note only), `storehouse-sizes` (mockup), `codex/research-start-fix` (already in main as 646c67b).
- Headless suites: 53 suites, 3253 checks, 0 failed.
- `build/CornerKingdoms.exe` re-exported (standard 4.7.2 template, 110,559,176 bytes, `--quit-after 120` exit 0); `build/CornerKingdoms_win64.zip` rebuilt with a new PLAY.txt. Web build/site NOT redeployed.

## Hold-back ON + G key (2026-12-06, DeepSeek)

Jamie's decisions ("Questions for Jamie" items 1 and 2, 2026-12-04) built. Branch `deepseek/holdback-gkey`.

### Hold-back ON
- `data/auto_jobs.json`: `"hold_back_when_food_short": true`; the `info` text now says "(ON; Jamie approved 2026-12-04)".
- `scripts/auto_jobs.gd`: comments only (the class default stays false; the JSON sets the flag).
- `tests/test_auto_jobs.gd`: the two default checks in `test_hold_back` now expect ON ("data: hold_back_when_food_short is there and ON", "ON by default (Jamie approved it 2026-12-04)"). Both settings are still covered: the flag-off and flag-on `hungry_city` cases are unchanged.
- One fixture changed: `test_inactive_slots`'s "ok" city had a Storehouse + Woodcutter and no Farm. With hold-back ON, net Food is negative (no producer), no Farmer slot is free, so Auto now keeps the lone villager for a new Farm ("Food short: 1 kept idle for a new Farm") instead of staffing the Woodcutter. The city now also has a Farm with 1 farmer (pool 2), so Food is produced and the check is again about the inactive-slot logic: "Auto: 1 Woodcutter".

### G key = give jobs
- `scripts/main.gd` `_unhandled_input`: `KEY_G -> village.give_jobs()`, next to KEY_V/KEY_B.
- `scripts/village.gd`: new `give_jobs()`: in the dungeon view shows "Villagers live in the town: T for town view" and assigns nobody (exactly like V); otherwise calls the panel.
- `scripts/people_panel.gd`: new `give_jobs()` holds the old `_on_auto` body (same `AutoJobs.run` call, same result line on the message line, plus the panel's info line for 3 s when the panel is open); `_on_auto()` now only calls it. Header doc updated.
- `AUTO_TIP` = "Auto (G): Food first, then what you lack" (fits the 204 px info line; checked).
- `README.md`: "There is no shortcut key ..." replaced with "Press **G** (or the Auto button) to give jobs."
- New suite `tests/test_g_key.gd` (uid made by `--import`): 18 checks. The Auto button's line as baseline; G with the panel open (same "Auto: 1 Farmer, 2 Miner" line, panel stays open, info line shows it); G with the panel closed (same line, panel not opened); G in the dungeon view (nobody assigned, exact V message); the tip starts "Auto (G): ".

### Suites (all one at a time, 54 of them, `tests/test_base.gd` skipped: shared helper)
- **3271 passed, 0 failed**, every exit code 0, no script errors, no reruns.
- achievements 30, army 73, auto_defend 11, auto_jobs 307, big_map 124, building_hp 45, camera 44, carriers 74, caves 29, desires 117, difficulty 49, dungeon 155, economy 81, finish_walls 16, g_key 18, grid_model 33, growth 41, hostiles 18, hud_fade 24, impress 103, influence 48.
- jobs 95, live_production 15, map_grow 67, maps 38, menu 60, nav 16, neutral_camps 57, new_land 36, people_panel 51, phone_hint 5, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, save_v6 50.
- save_v7 62, save_v8 156, scene 38, settings 19, sfx 158, shop 65, storehouse 81, tech_tree 125, touch 17, trees 49, tutorial_quests 67, walkers 14, wall_stuck 31, walls 48, window 52, yards 75.
- Balance sims not re-run: hold-back ON was already measured in the 2026-12-04 review (balance_sim unchanged; impress_sim default Gold 112 -> 110 at 12:00, `--pure` Imp 40.6 -> 78.2), and the flag is now on, matching those "hold" runs.

## N6 + N8 (2026-12-06)
Branch `claude/n6-n8-e4a9e1`, off 80f473c. Both were approved by Jamie on 2026-12-04 (see "Jamie's decisions"). Not pushed or merged.

### N6: touch leaves a ghost and "Tiles blocked" (fixed)
- Cause: Godot turns the first finger into a mouse, and the "mouse" stayed at the last tap. So the red placement ghost stayed there. During the one frame the finger was down, the status line also said "Tiles blocked" for the building the tap had just placed, and that text stayed.
- `touch_input.gd`: when the last finger lifts, `view.clear_hover()` runs (this covers the town view and the dungeon view, because `touch.view` follows the active view).
- `main.gd` `_process`: the hover-reason line ("Tiles blocked" or the type summary) is skipped while a finger is down. A desktop mouse has no fingers, so desktop behaviour is unchanged. Real failures, such as not enough resources, still come through `action_blocked` messages.
- `test_touch`: 3 new checks (no ghost after a tap, no "Tiles blocked" after a tap, a mouse move still hovers). The first 2 failed on the old code. Now 20/20.

### N8: long Auto line clipped (fixed)
- Settlements are gone on this branch (save v8), so the "Whispering: " prefix no longer exists. The plain line can still be too long, though. The status line is 213 px. "Auto: 2 Farmer, 1 Woodcutter, 2 Miner, 2 Trader (23 idle)" is 219 px, and a "(12 kept for a Farm)" tail is about 264 px.
- `AutoJobs.run` now also returns `short`: "Auto: 7 got jobs (23 idle)" ("Auto: 1 got a job" for one villager). When nothing was assigned, `short` is the same as `text`.
- `toolbar.status_fits(text)` measures the line with the status label's own font: 1 line on desktop, 2 wrapped lines in the phone layout (`get_multiline_string_size`). `toolbar.fit_status(full, short)` picks the full line or the short one.
- Used for the latch news (`village._on_auto_assigned`) and for the Auto button's status-line message (`people_panel._on_auto`). The panel's own info line is unchanged. `data/auto_jobs.json` was not touched.
- `test_auto_jobs`: 10 new checks (`test_short_line` 4, `test_latch_line_fits` 6). 5 failed on the old code. Now 317/317.

### Tests
- `--import` once in the worktree (the first run crashed on exit and left the sfx imports missing; a second run gave exit 0).
- Every `tests/test_*.gd` suite run one at a time, headless: **53 suites, 3266 passed, 0 failed**, every exit code 0, no script errors, no reruns needed (`test_neutral_camps` 57/57 on the first try).

## Tree performance (2026-12-06)
Branch `claude/tree-perf-bdc895` (cut from `80f473c`). Goal: trees on a grown map should cost about nothing per frame.

### Before / after
`tests/grow_perf.gd -- --level=5` (168x140 land, 150 buildings, 76 units, 600 trees; trees are forced on from level 5, `--no-trees` is the A/B run). Headless, native, 3 runs each, **median** shown. "Before" = `80f473c`, "after" = this branch; the no-trees column is the after run (the before no-trees run matched it within noise: still frame 2.27 / 3.21 / 5.68, load 566).

| what (ms) | trees, before | trees, after | no trees |
|---|---|---|---|
| frame, camera still: mean / p95 / max | 3.40 / 4.66 / 8.71 | **2.32 / 3.24 / 5.51** | 2.36 / 3.27 / 5.37 |
| frame, camera panning: mean / p95 | 3.73 / 6.29 | **2.26 / 3.08** | 2.26 / 3.06 |
| place a House + its frame (mean) | 13.27 | **9.44** | 9.47 |
| frame with the whole terrain drawn again | 25.79 | **23.82** | 21.49 |
| growth step 5 | 115 | **91** | 75 |
| load the game from its save | 931 | **605** | 579 |

Target (frame mean within ~15 % of no trees) **reached**: 2.32 vs 2.36 ms, i.e. no measurable difference. The issue list's older figures (3.13 -> 5.81 ms) were taken on a busier machine; this table is one session, same machine, runs interleaved. Note that grow_perf staffs no Woodcutter (0 villagers), so no chopping happens there; a separate check on the same map with trees ticking + drawn vs frozen + hidden gave the same frame mean (1.98 / 1.93 / 1.95 vs 1.93 / 2.02 / 1.98 ms), and redrawing every tree chunk at once costs ~0.7 ms (a hit redraws one chunk).

### What was slow, what changed
1. **economy.is_active() threw its cache away whenever a source check was set** (always, with trees), so `production_rates()` worked out every building's `needs_near` rule (all buildings x all buildings) plus `has_source` (all trees) every frame. New optional hook `economy.source_revision` (town.gd sets it to `trees.get_revision`): the cache now also keys on the trees' `revision`, which moves only when tree tiles come or go (a stump still counts as a source). Unset hook with a source check = no cache, as before (test_storehouse flips its fake source with no notice).
2. **trees.gd tick()** walked all 600 trees twice a frame and re-found the Woodcutters (sort + catalog lookups over every building) and, for each, scanned every tree for the nearest. Now: only trees with a running timer (`_busy`: flash, hop, stump) are walked; the Woodcutter id list is cached per `buildings_revision`; each Woodcutter's trees in reach are cached per (buildings_revision, revision). `has_source` / `nearest_standing` look at the tiles of the footprint grown by the radius when that is fewer than the trees. Ties still go to the first tree in `trees` order, regrown signals still fire in `trees` order.
3. **trees.gd _draw()** drew all 600 trees whenever any tree flashed or hopped. Trees are now drawn in 16x16-tile chunks (`TreeChunk`, like terrain_view): a hit redraws its chunk only and the renderer skips chunks off screen. Entries changed by hand (tests, shots) call `trees.refresh()` (timers + redraw) or `redraw_all()`.
4. **Loading / generating**: each tree fired its own `terrain_changed`, so terrain_view refilled up to 5 chunks, walkers re-planned every villager and the minimap merged a rect, 600 times. New `GridModel.set_terrain_many(cells, kind)` + signal `terrain_changed_many(cells)`; terrain_view, walkers and minimap handle the batch once. `generate()`, `load_state()` and `clear()` use it (and one `army.update_cells()` call). Single `add_tree()` is unchanged.
5. **tree_gen.place()**: same tiles (checked: identical hashes for the base map and all 5 bands at level 5), ~2.3x faster (band 5: 26 -> 11 ms): rows skip the inner rect, the cave / camp / raid circles are read once with a square test before the exact distance, and the 2-tile spacing checks the 8 neighbours instead of every tree so far.

Behaviour unchanged: same chop cycle, flash + hop, regrow, saves, path blocking (test_trees 49 -> 60 checks: the new checks compare has_source / nearest_standing with walking every tree over a 40x38 area, the economy cache turning a Woodcutter on and off, one batch signal, a loaded stump regrowing, and a generated batch being solid for soldiers and villagers).

### Checks
- All 53 suites `tests/test_*.gd`, one at a time headless: **3264 passed, 0 failed** (test_trees 60, test_storehouse 81, test_walkers 14, test_big_map 124, test_map_grow 67, test_save_v8 156, test_neutral_camps 57 first run).
- `balance_sim --village`: PASS, Mossy Hollow cleared at **2:20** (unchanged). `impress_sim`: PASS, first level at **5:58** (unchanged).
- Not checked: the web build / a real phone (all numbers above are native headless; the GPU side of drawing is not counted).
- `tests/trees_shot.gd` now calls `trees.refresh()` after changing a tree by hand (`queue_redraw()` on the trees node no longer redraws the chunks).

## Portrait layout A (2026-12-06, Hermes/Claude)

### Steps 0 and 1: baseline and the canvas-resize spike (branch `portrait-a`)
- **Step 0, baseline** (start commit `17c5664`): 54 suites `tests/test_*.gd`, one at a time headless: **3295 passed, 0 failed**. Sims all PASS: balance_sim (+ `--village`), impress_sim (first level 5:58), dungeon_sim, map_sim (20 maps), raid_sim, north_raid_sim, grow_sim (5th size, 37:54).
- **Step 1, spike: PASS.** `scripts/phone_canvas.gd` (a node `main._ready` adds on the web build only) sets `get_window().content_scale_size` to 256 x N on an upright, touch, phone-sized page and back to 256 x 256 when the page turns. Below the 256 x 256 map it draws a coloured area with 1 px test lines (no deck yet). Playwright iPhone 13 (`tests/phone_portrait_spike.js`, shots measured by `tests/phone_portrait_spike.py`): upright -> sideways -> upright -> sideways -> upright.
  - Upright: page 1170 x 1992 device px, canvas 256 x 497 at **4 device px per game px**; every 1 px stripe run (vertical and horizontal) is exactly 4 device px; frame at the canvas's edges; same in all three upright shots. Sideways: back to today's layout (768 x 768 device px square, no deck). **0 console errors.** 27 measurements, all ok.
  - Finding 1: `Window.size_changed` did not fire on the page turning, so the canvas is re-planned from `_process` when `get_window().size` changes (the first run stayed on 256 x 498 sideways).
  - Finding 2: a canvas height that fills the page exactly (498 x 4 = 1992) made Godot's integer scaling drop to **3** device px per game px. The height is now `(page_px - 1) / scale` (497), which keeps 4. One spare device px (4 at most); step 2's `phone_layout.gd` must keep this.
  - Suites after the spike: same 54 suites, **3295 passed, 0 failed**, identical per-suite counts.
- **Not verified:** sims after the change (the change is web-only code); the desktop screenshot baseline (`grow_shot` etc. need a window; not taken); WebKit / a real iPhone / Firefox (Chromium emulation only); phones other than the iPhone 13 preset; the map's camera and clicks in the taller canvas (step 3), the toolbar (still at the canvas bottom, hidden under the coloured area in the spike).

### Step 2: `scripts/phone_layout.gd`, the pure rule (branch `portrait-a`)
- `PhoneLayout.plan(win_px, dpr, touch)` (static, no scene) returns `{on, scale, height, deck, button, columns, grid_rows}`; off = 256 x 256, scale 1, rest 0. Rule: touch, page height >= 1.3 x width (integer compare, 13/10), width <= 600 css px, and a deck of >= 160 game px at the largest whole scale.
- Both step 1 findings kept: canvas height = `(page_px - 1) / scale` (**497** on an iPhone 13, deck 241, not 498 / 242); the 160 px deck minimum is checked on that real height, so scale = min(width / 256, (page_px - 1) / 416). (`phone_canvas.gd` still re-checks the window size every frame; unchanged.)
- Button = max(30, ceil(48 css px / css px per game px)); columns fit a 256 px deck with 6 px side margins and 3 px gaps; grid_rows = rows that fit between the 24 px status line and the 22 px info lines, above one action row. These deck constants are my reading of mockup A, tuned so the section 5 table's button and per-row numbers come out (36/6, 30/7, 48/4, 32/7); step 4 may adjust them.
- `tests/test_phone_layout.gd` written first and seen failing (script would not load: no `phone_layout.gd`). Now **134 passed, 0 failed**: iPhone 13 / Pro Max / SE / Pixel 7, sideways phone, iPad, no touch, exactly 1.3 tall (and 1 px either side), 600 / 601 css px, deck 159 / 160, squares 256-1024 at three ratios, bad input. Mutation checks (spare px, `<` vs `<=` on 1.3, `>` vs `>=` on 600, min button 30) each make a test fail.
- Table differences, from the spare device px: deck 241 / 187 / 293 / 295 (proposal 242 / 188 / 294 / 295). Only the SE needs paging (4 x 3 = 12 slots < 17).
- **Not wired in:** `phone_canvas.gd` still uses its own spike `plan()` (same rule except the 160 px check uses the page height, so it would accept a 159 px deck). Swapping it to `PhoneLayout.plan` is left for step 3/4. **Not verified:** the other 53 suites after this step (only new files were added, no existing file changed, so not re-run); web build; the Auto / Off setting (not part of this step).

### Step 3: the map area (branch `portrait-a`)
- Imported the merged release first (`--import`). In portrait the canvas is 256 x N and the map is its top 256 x 256; the rows under it are the deck. The old `STRIP` is now `main.map_margin` (48 on desktop / landscape, the deck height in portrait) and `main.map_bottom()` is the row where the map ends (208 / 256).
- `main.apply_phone_layout(plan)` (called by `phone_canvas.gd` after it sets the canvas size) sets `phone_view` and `map_margin`, moves the camera (`camera_rig.set_view`), places `main.deck_shield` and sets the views' `map_bottom`. `phone_canvas.gd` now uses `PhoneLayout.plan`; its spike `plan()` is gone.
- Taps in the deck: `deck_shield`, a mouse-STOP Control over canvas rows 256..N (created before the toolbar so the toolbar stays on top of it until step 4) and a blocker of every view (hover, long press). A selection box dragged from the map into the deck stops at the map's bottom edge (`grid_view` / `dungeon_view` `_above_map_bottom`; `INF` = off on desktop).
- Places that assumed viewport = map: `main.gd` camera set-up and `set_camera_to_town`, `dungeons.gd` (2 `cam.setup`), the achievement toast and the tutorial banner (both now `main.map_bottom()` instead of `view.y - STRIP`). The minimap and `sfx.gd` already used `view_size - bottom_margin` and follow with no change.
- `tests/test_phone_map_area.gd`, **32 checks**, written first (RED on the old code: no `apply_phone_layout`, the map click at y 250 hit the toolbar), now **32 passed, 0 failed**: desktop numbers (map ends 208, camera range `(512, 432)`); iPhone 13 canvas 256 x 497 really applied to the test window; margin 241; camera range `(512, 384)`; clamps at both land edges; the last land row ends at y 256; minimap jump centres the 256 x 256 map; a Keep click at map y 250 builds; a House click on the map builds and the same taps at y 256 / 300 / 400 / 496 build nothing and show no hover; no drag or box starts in the deck; a click on a soldier in the map selects it; the box stops at 256 and does not select a soldier under the deck; toast and banner above y 256; turned sideways = desktop numbers again. Mutation checks (each reverted): shield not STOP -> 1 FAIL, no box clamp -> 2 FAILs, margin left at 48 -> 9 FAILs, old toast formula -> 1 FAIL.
- All suites (`tests/test_*.gd`, test_base skipped): **59 suites, 3660 passed, 0 failed**, every exit 0 (`step3_out/summary.txt`). Counts that moved against the step 0 baseline are only the release's new/extended suites (test_carriers 74 -> 114, test_trees 60 -> 104, soldier_levels, villager_fixes, wall_hold) plus phone_layout 134 and phone_map_area 32.
- Desktop screenshots, real window, before vs after the change (`shots_before/`, `shots_after/`, scripts `run_shots.sh`): 130 PNGs compared (grow, people, village, trees, yard, carriers, hud, menu, rts shots). 120 identical. 10 differ (`grow_1_before`, `grow_3_size5_city`, `village_achievements/camp/hostile/toast`, `yard_empty/full`, + the `_3x` copies), all inside the map area and the size of a walker's step / animation frame (checked one crop: a villager's legs). The unchanged code differs from ITSELF in the same shots between two runs (e.g. `village_hostile` 23,928 px, `yard_full` 5,301 px), so those shots are not pixel-stable; no UI-only region (stock bar, toolbar, HUD, toast box) changed.
- Tracked `screenshots/` were restored after each run (`git checkout`), nothing there changed.
- **Not verified:** the web build and a real phone / Playwright run (the headless test sets the window to 256 x 497 itself, it is not the browser); a dungeon view in portrait (only `dungeons.gd`'s `cam.setup` margin and the world views' `map_bottom` were changed; the existing dungeon suites pass); edge scrolling by a resting mouse at the canvas bottom (unchanged, touch has none); `camps.gd` `_doze` still uses the whole canvas as "on screen" (wider than the map in portrait: only wakes guards a little early); the toolbar is still drawn at the canvas bottom in portrait (step 4); sims (no game rule changed).

### Step 4: the deck, mockup A (branch `portrait-a`)
- Imported the merged release first (`--import` twice, both exit 0). New `scripts/phone_deck.gd` (a Control in main's UI layer; hidden and not processing unless the plan is on). It drives the toolbar's functions and copies none: building buttons call `main.pick_building(i)` (the code of keys 1-9, now one function: dungeon message, locked reason + `blocked` sound, `toolbar.select_index`), Demolish calls `main.pick_demolish()` (key X), Cancel calls `main.drop_one(in_dungeon, false)` (Esc's chain without the closed-shop step; never opens the menu; `_on_escape` is now `if not drop_one(): open_menu()`, same behaviour), Melee / Ranged call `select_army`, People / Quests call `village.toggle_people / toggle_quests`, Menu calls `open_menu`.
- Layout (canvas rows 256..N), all whole pixels at scale 1: status line (2 lines, mirrors `toolbar.status_text()`), grid (Demolish + shown buildings; locked ones grey with the lock and say why in the status and info lines; 2x sprites when the button is >= 36 px, else 1x), info lines (2 lines: name, size, cost / what it gives as many detail lines as fit 244 px, or `Locked: <reason>`, or Demolish), free space, action row (Melee, Ranged, People, Quests, Cancel, Menu; counts and "N idle" / quest progress mirrored from the HUD). Positions come from the pure `PhoneDeck.compute(plan, slots)`; a button is `plan.button` px (>= 48 css px) on every table phone. The iPhone SE (4 columns) has 2 action rows and a paged grid (`<` `>` in the last two slots; the page follows a pick made by key).
- Toolbar: hidden in portrait without touching its setting. New `main.toolbar_shown` is the player's wish (Tab, and the save's `toolbar_visible`); `main.sync_toolbar()` sets `toolbar.visible = toolbar_shown and not deck.visible`. So a save made on a phone keeps the PC's toolbar setting. `toolbar.gd` got 3 read-only helpers (`status_text`, `selected_index`, `icon_of`) and `status_width_override` (the deck's status width, so `fit_status` measures the deck, 2 lines, instead of the hidden toolbar's label).
- Desire banner: `_place_panel` used the toolbar's top as its floor; in portrait the hidden toolbar is at the canvas bottom, so the panel could end under the map. Floor = `min(toolbar top, main.map_bottom())` (208 on desktop, same as before; 256 in portrait).
- Font fact: the game font is 12 px tall, so 2 lines need 24 px. `phone_layout.gd` budgeted 24 + 22 (status + info). The deck uses its own 25 (24 under the 1 px frame) + 24; `phone_layout.gd` is unchanged (its test pins `grid_rows`), and `plan.grid_rows` is not used by the deck (it ignores the SE's 2 action rows).
- `tests/test_phone_deck.gd`, **324 checks**, written first (RED: script would not load, no `phone_deck.gd`, no `main.phone_deck`), now **324 passed, 0 failed**: desktop unchanged (deck hidden, toolbar shown, Tab and the save as before); grid rule for 4 phones; iPhone 13 geometry; Keep first; every building by a real tap (select, pressed look, info line, status line, 2nd tap drops it, info lines fit 244 px and both lines drawn); locked say why; Demolish and Cancel (Cancel never opens the menu); Melee / Ranged / People / Quests / Menu; 2-line status; Tab + save in portrait; desire panel inside the 256 x 256 map at 10 camera positions; for iPhone 13, Pro Max, SE, Pixel 7: nodes sit where `compute()` says, every button >= plan.button and >= 48 css px, whole pixels, inside the deck, none overlapping, words fit buttons, every building reachable by taps (SE through paging); sideways = deck gone, toolbar back; upright again = nothing lost.
- Mutation checks (each reverted, test fails): pressed look not recorded (18 FAIL), locked not greyed (1), Cancel = Esc (1), save writes `toolbar.visible` (1), banner floor = toolbar (1, "3 bad"), buttons 1 px small (4), no paging (10), status measured by the toolbar label (1).
- Existing test changed: `test_phone_map_area` pressed in the deck at (40, 300); that is now the Demolish button. The press point is x 3 (the deck's side margin). Same check, same count (32).
- All suites (`tests/test_*.gd`, test_base skipped, one at a time headless): **62 suites, 4157 passed, 0 failed**, every exit 0 (`step4_out/summary.txt`; new this step: phone_deck 324; the release added desire_banner 113, ui_info 50 since step 3).
- Desktop screenshots, real window: `run_shots.sh` on the merge commit c437eb8 (`shots_head/`) vs this working tree (`shots_step4/`): **136 PNGs compared, 136 identical.**
- Portrait shots (real window, `tests/phone_deck_shot.gd`), looked at all three: `screenshots/phone_deck_497.png` (iPhone 13, 256 x 497, Farm in hand), `phone_deck_551.png` (Pixel 7, 256 x 551, a locked Market tapped), `phone_deck_497_banner.png` (desire panel open low on the map, entirely above the deck), each with a `_3x`.
- **Not verified:** the web build and a real phone / Playwright (headless and real-window Godot only; the shots set the root window's size, they are not the browser); the Barracks train row and the dungeon view in the deck (step 5: for now the Barracks cannot train on a phone, the toolbar being hidden), the tutorial hint (still over the map), the HUD's army / People buttons (still shown on the map as well as in the action row, step 5); the "Phone layout: Auto / Off" setting; touch taps (mouse events only); Pro Max and SE and Pixel 7 only through geometry tests, no shot (SE has no screenshot); 1x sprites on 30-35 px buttons (Pro Max, Pixel 7) look small, a design call.

### Step 5: deck states, hint and info in the deck, HUD buttons (branch `portrait-a`)
- **Barracks** (`phone_deck.gd`, `train_mode`): with a Barracks picked, the grid shows the toolbar's own train row instead of the buildings: Melee / Ranged buttons (sprite + word, 1x sprite so the word fits) and the queue box in the rest of the row (the toolbar's queue text, live). A tap is the toolbar entry's own `on_press` (`main._train`: cost paid, population held; refusals like `Need ...` / `Queue full` go to the status line as before). The info lines show the last tapped entry (name and cost, then time and stats). Cancel closes the row (never the menu); a tap on the ground, a building pick and demolishing the Barracks close it too and the grid comes back. A phone can now train soldiers.
- **Dungeon view**: the same mechanism. `dungeons.show_view` fills the toolbar's train row with Town view / Leave; the deck shows them as `Town` and `Leave` buttons (key letters like `[T]` are cut from the info text), no queue box. Cancel drops the soldier selection (no menu). The HUD's own Dungeon / Town button stays on the map (it is not an army button).
- `toolbar.gd`: `train_entries()`, `queue_text()`, `train_serial` (read-only helpers). The entries (`main.open_barracks_row`, `dungeons._dungeon_buttons`) got an optional `label` word; the desktop toolbar ignores it.
- **Tutorial hint**: no banner over the map in portrait; when nothing is picked (no building, Demolish or Barracks state) the deck's info lines say the hint, gold, wrapped to 2 lines if it is ever wider than the box (today's 15 hints are 85-183 px, one line). A picked building's details take the place of the hint and give it back. `tutorial.gd`: `_in_deck()`, `refresh_banner()`; the `shop_closed` condition is off in portrait (the deck's shop is always open, so "Press B to open the shop" would have stayed up for ever). Decision: the proposal put the hint on the status line's 2nd line; step 4 gave that line to wrapped status text, so the hint lives in the info lines.
- **Hover info box**: the toolbar's box stays shut in portrait (its buttons are hidden); the deck's info lines replace it (buildings since step 4, train / dungeon buttons now).
- **HUD**: `hud.set_phone(on)` hides the army row and the People row in portrait (minimap and Dungeon / Town button stay); back when the layout is off; a People button made later is born hidden. Hidden controls do not block map taps (`over_any` checks visibility).
- **Bug found and fixed (step 4's code, real phone start-up)**: `phone_canvas.gd` runs inside `main._ready` before the HUD exists; on a phone that starts upright `phone_deck.refresh()` read `main.hud.melee_button` on null (SCRIPT ERROR). `refresh()` now waits for the HUD, and `main._ready` calls `hud.set_phone` + `phone_deck.refresh()` once the HUD is built. Test: `test_starts_in_portrait` builds main with the plan already set.
- **`phone_layout.gd` brought in line with the deck (orchestrator's call), numbers changed ON PURPOSE**: `STATUS_H` 24 -> **25**, `INFO_H` 22 -> **24** (the font is 12 px tall: 2 lines = 24 px), and `grid_rows` now counts the real action rows (6 buttons: 1 row at 6+ columns, 2 rows on the SE) and the 1 px frame under them. The deck uses `plan.grid_rows` again (its own sum is gone; `PhoneDeck.STATUS_H` / `INFO_H` are the layout's). `test_phone_layout` pinned numbers changed: **iPhone SE `grid_rows` 3 -> 2**, **Pixel 7 `grid_rows` 6 -> 5** (iPhone 13 = 3 and Pro Max = 3 unchanged; button / columns / deck / height unchanged for all four phones). New checks there: the two constants, grid_rows fits the deck and one more row would not (6 phones), the frame pixel at the page 513 / 514 boundary: 134 -> **149** checks. The deck draws the same as in step 4 (its own sum gave the same rows). `test_phone_deck` +13 checks (rows = `plan.grid_rows`; a plan with 1 row pages, with 9 rows does not): 324 -> **337**. The Step 2 and Step 4 notes above that say the layout budget is 24 + 22 and unused by the deck are superseded by this note.
- **Existing test changed on purpose**: `test_phone_map_area` (32, same count) checked that the hint banner sits above the map's bottom edge IN PORTRAIT; it now checks that there is no banner on the map in portrait. The desktop banner is checked sideways in `test_phone_deck_states` and by `test_tutorial_quests` (unchanged).
- Tests first: new `tests/test_phone_deck_states.gd` (+ .uid), **262 checks**, RED on the step 4 code (script error at start-up in portrait, ~40 FAILs, new deck API missing), GREEN now. Covers: start-up upright; HUD rows hidden / back (sideways, upright again); hint in the deck (first hint, picked building, all 15 hints in the 244 x 24 box, a long hint wraps, no `Press B`, banner back sideways); Barracks on 4 phones (train buttons >= 48 css px, words fit, sprite + word inside the button, nothing overlaps, queue box = rest of the row; train Melee and Ranged by tap: cost, population, queue text, info lines, status; the queue runs down; no stock and queue full say why; Cancel, ground tap, building pick and demolish close it; a row left open while the phone turns upright shows in the deck); dungeon (Town / Leave, no queue box, info lines, Leave with nobody and with a soldier, Cancel, building pick message, Town, the HUD button takes the deck back down, SE and Pixel 7).
- Mutation checks (22, each reverted; FAIL lines): train state never entered 20; every button trains entry 0 9; queue text never updated 5; queue box in a dungeon 1; People row not hidden 1; army row not hidden 3; banner floats 17; hint never shown 20; HUD not told at start-up 2; no HUD guard (start-up crash) 0 FAIL lines but a SCRIPT ERROR (the suite does not turn a script error into a FAIL; reading the logs does); info does not follow the tap 2; key letters kept 3; Town button without word 1; 2x sprite on the train button 4; hint colour 1; deck ignores `plan.grid_rows` 5 (test_phone_deck); layout one action row 4, status 24 1, info 22 1 (test_phone_layout). Three mutations first SURVIVED and I strengthened the tests: "Press B" (the check ran before the Keep, so the hint could not show: moved after it), "hint not wrapped" (no real hint is wider than the box: added a long synthetic hint), "no frame pixel" in the layout (added the page 513 / 514 boundary). Each of those three now fails.
- All suites (`tests/test_*.gd`, test_base skipped, one at a time headless): **63 suites, 4446 passed, 1 failed** on the full run (`step5_out/summary.txt`); the one FAIL was `test_phone_map_area`'s old banner check (changed on purpose, above). After that edit, re-run alone: phone_map_area 32 / 0, phone_deck_states 262 / 0. So 4447 passed, 0 failed, the last two edits covered by re-running those two suites, not by a second full loop. No SCRIPT ERROR line in any log.
- Portrait shots (real window, `tests/phone_deck_states_shot.gd`), looked at all four: `screenshots/phone_barracks_497.png` (iPhone 13, two orders queued: status, Melee / Ranged, queue box, Archer info, action row; no army buttons under the minimap), `phone_barracks_551.png` (Pixel 7, 32 px buttons: "Ranged" fits inside the frame with about 1 px to spare), `phone_dungeon_497.png` (Town / Leave, dungeon map above), `phone_hint_497.png` (gold hint in the info lines under the full grid, no banner on the map), each with a `_3x`.
- Desktop screenshots, real window (`run_shots.sh`): step 4 run (`shots_step4/`) vs this commit (`shots_step5/`) vs the same commit again (`shots_step5b/`), 142 PNGs: 116 identical in all three runs; 26 differ step 4 vs step 5, **24 of those also differ between the two runs of the SAME step 5 code**, so they are run-to-run noise (walkers, growth animation; step 4 had been lucky). The 2 others (`trees_1_town` + `_3x`: different trees in the map, UI identical) are noise too: the step 4 code run twice again gives two different `trees_1_town` images, neither equal to the old one. Where the differences are: all in the map area, except `grow_3_size5_city`, which also has differing pixels in the toolbar's status-line rows (y 212-221; it differs there between the two step 5 runs as well, a message / hover timing), and nothing in the stock bar, the HUD column or the toolbar buttons (`hud_shot` differences are in the map area). Not a pixel-for-pixel "136 identical" like step 4, so say if you want the shots made deterministic.
- **Not verified**: the web build and a real phone / Playwright (step 7); touch taps (mouse events only); the Phone layout Auto / Off setting (not built; `pause_menu.gd` and `settings_store.gd` untouched as asked); sims (no game rule changed); the hint texts still talk about keys ("Press V", "Q selects soldiers"): a touch rewrite is a content job; a Barracks with more than 5 trainable units would need a second train row (today 2); in a dungeon the status line is often empty (the dungeon's own status, as on desktop).

## Orchestration run (2026-12-06): Jamie's decisions and job list
- Portrait phone layout: **mockup A, crisp whole pixels, an off switch**; build approved (Hermes on Claude, one plan step per run).
- Trees: **a felled tree vanishes; Woodcutters plant saplings that grow into a small forest** (job `trees-forest`, DeepSeek).
- Carrying: **real carrying, distance matters**: stock rises only when a carrier delivers a load (job `carry-real`, Hermes on Claude).
- Desires: **a desire banner by the Keep only** (BW2-style flag, top 3 wants as icons; no thought bubbles) (job `desire-banner`, queued).
- Next-villager line ("Next villager in 12 s" / "Build a House") + building impressiveness shown in tooltips (job `ui-info`, queued).
- Archers on a wall hold the wall and shoot; they no longer step down to chase (job `archers-hold`, queued).
- Villager bug hunt: a probe sim first, then fix certain bugs (job `villager-bugs`, queued).
- Soldier levels like BW2: proposal given to Jamie, not started.
- Rule: Claude jobs run through Hermes (Anthropic provider) on Jamie's API credit; DeepSeek jobs on deepseek-flash. Every branch is reviewed and its key tests rerun before merging into `claude/codemap-09bbb4`. Nothing goes to GitHub or Vercel without Jamie's yes.

## Release check on 17c5664 (2026-12-06, DeepSeek)
- All 54 suites (`test_base.gd` skipped), one at a time, own APPDATA: **3295 passed, 0 failed**, every exit 0, no script errors, `test_neutral_camps` 57/0 first try.
- All 11 sim runs PASS. balance_sim 4:21 / 1 lost; `--village` and `--village --latch` 2:20 / 2 lost; impress_sim, `--latch` and `--pure` first level 5:58, at 12:00 Imp 78.7, 14 villagers, Gold 110 (the expected hold-back ON change: was Gold 112, `--pure` Imp 40.6 / 7 villagers); raid_sim 3 killed / 1 lost; north_raid_sim 4 raids, 14 killed, 0 lost, lowest Keep HP 142; map_sim 20 maps PASS; dungeon_sim 3 levels PASS; grow_sim levels 0-5 PASS.
- Cosmetic, not explained: grow_sim's boot line lists 17 building types (with Monument), the other sims 16.

- Soldier levels (Jamie, 2026-12-06): **every soldier involved in a kill gets a share of its XP (by damage dealt), so fighting solo levels faster but is riskier.** 5 ranks (Recruit/Soldier/Veteran/Elite/Champion), +10% HP and damage per rank, chevrons, saved. Job `soldier-levels` (DeepSeek), starts after `archers-hold` is merged (same army code).
- Hermes limits raised with Jamie's OK: max_turns 30 -> 150, run_budget_seconds 900 -> 3600.


## Archers hold the wall (2026-12-06)
Branch `archers-hold` (cut from `17c5664`). Jamie: "archers leave the wall to attack enemies, I want them to sit there and attack and not jump down and die."

### What changed (scripts/army.gd only, +62 lines)
New rule: a RANGED player unit standing on a wall section holds it. It shoots any foe it can reach from where it stands (its own `attack_range`, wall bonus included: no new bonus invented) and never takes a step on its own: no chase, no auto-defend walk, no following a target out of range. With nothing in reach it waits.
- `holds_wall(u)` (army.gd:1809): player + kind "ranged" + `elevated` + `path.is_empty()` + `wall_at(tile_of(u))`. Covers Wall, Stone Wall and Gate (all `"wall": true` in data/buildings.json). Watchtower tops are NOT wall tiles in that data, so an archer there follows the old rules.
- `_foe_in_reach(u)` (army.gd:1819): nearest foe whose elevated distance is within `attack_range(u, o)`; same skips as `_nearest_foe` (own side, `static`, calm neutral camp guards).
- `_hold_wall(u, t)` (army.gd:1838): clears any path, shoots when the target is in reach and off cooldown, otherwise drops to idle with `auto = false` and its own tile as post.
- `_think_soldier` idle scan (army.gd:1414): for a wall holder it scans with `_foe_in_reach` instead of aggro + `_raider_to_defend`, so `defend_radius` can never pull it off.
- `_think_soldier` "attack" branch (army.gd:1387): `if u.auto and holds_wall(u): _hold_wall(...)` before the leash / `_raider_to_defend` logic.

Decisions:
- **`u.auto` is the "the player said so" flag.** `order_move` and `order_attack` both set `auto = false`; every automatic target (aggro scan and auto-defend) sets it true. So rule 2 (the player can still order it down) needed no new code, and a player attack order on an out-of-range target simply runs the old `_engage` (which may walk it along the wall or down to the ground).
- Rules 3 and 4 came free: melee never matches `kind == "ranged"`, a grounded archer never matches `elevated`.
- The optional "Holding the wall" status (rule 5) was **skipped**: it is UI text, which the brief said to skip.
- No data change, no save change (nothing new is saved; `auto`/`order`/`target` already are).

### Tests: tests/test_wall_hold.gd (+ .uid), 22 checks
`tests/test_wall_hold.gd` (new). RED on the old code, 1 failed: `FAIL: B the archer holds the wall (tile=(22, 15) wall=true elevated=true order=attack target=14 auto=true)` - the archer leaves its section and walks along the wall toward a raider 118.9 px away (out of its 88 px reach) that is inside `defend_radius`. Green on the new code: **22 passed, 0 failed**.
Cases: A enemy in reach (68.4 px) - it is shot (10 -> 2 HP) and the archer never leaves its tile; B the same out-of-range raid case above; C player `order_move` to a ground tile - it goes there (`(22,17)`, not elevated); D player `order_attack` on an out-of-range enemy - it leaves its section and damages the target; E a Shieldman on the wall still leaves its section to fight (unchanged); F an archer on the ground still walks 32 px to a target out of range but inside aggro (unchanged).
`tests/test_wall_stuck.gd` unchanged and still green (31 checks): one soldier per section, walk along the top, save mid-climb.

### Checks
- All 55 suites `tests/test_*.gd` (test_base skipped), one at a time headless: **3317 passed, 0 failed**. Includes test_army 73, test_auto_defend 11, test_raids 42, test_wall_stuck 31, test_walls 48, test_wall_hold 22, test_neutral_camps 57 (no flake this run).
- `tests/raid_sim.gd`: PASS, identical before and after (first hit on the house 19.9 s, house lowest 36/40, damage 4 HP, raiders killed 3, soldiers lost 1, raiders left 0).
- `tests/north_raid_sim.gd`: PASS, identical before and after (raids sent 4, raiders killed 14, soldiers lost 0 of 6, buildings 10 -> 10, lowest Keep HP 142).
  No change was expected: neither sim puts an archer on a wall (both squads stand by the Keep on open ground), so the new rule never fires there.
- Not verified: the web/phone build, and a real player's walled town (no grown-map sim has archers stationed on walls; a raid reaching a walled archer was only exercised by the unit test above).
- Optional "Holding the wall" status not done (UI, skipped per brief).


## Real carrying: goods reach the stock only by carrier (2026-12-06)
Branch `carry-real`. **Not finished** (the run hit its tool limit before any game code was changed). Only `data/carry.json` (load 5, buffer_loads 2, per-type overrides; nothing reads it yet) is added.
- Baseline sim numbers at 17c5664 (own APPDATA): balance_sim --village and --latch: Mossy Hollow cleared at 2:20, stock F26 W20 S52 G20. impress_sim (default / --latch / --pure): first level 5:58; 12:00 stock F99 W243 S127 G110 (latch F98). raid_sim and north_raid_sim PASS.
- The full design (economy buffers, carriers stepped from town.tick, save v10, tests to change and add) is in `JOB_REPORT.md` in the folder root (not committed).
- NOT verified: nothing new was run beyond the baseline sims.


### Update (same day, second run): carrying built, NOT finished
Code: `economy.gd` (hauler, buffers, take_load / give_back, carry_note, building_status, production_rates(direct_only), buffers filled in tick), `carriers.gd` rewritten (stepped by `town.tick`, no logic cap, buffer -> load -> walk -> stock, waits at a full depot, replan keeps trips, save_state / load_state), `town.gd` (tick, `carry` key), `save_game.gd` (version 10, `_carry_ok`), `main.gd` (clicking a building shows `economy.building_status`), `data/carry.json` (load 5, buffer_loads 2; per type: farm 11, woodcutter 6, quarry 6, market 5), `WALK_SPEED` 12 -> 18 (needed: with 12 the sims were 20 % slow).
Tests changed on purpose (rule changed): `test_carriers` (`test_production_unchanged` replaced by `test_carrying`; `test_cap` -> `test_no_cap`; trip / not-working checks tick the economy because a carrier now leaves only with a load from the buffer), `test_big_map` (carrier route check fills the Woodcutter's buffer instead of `c.wait = 0`), `test_save_v6/v7/v8` (VERSION 9 -> 10).
Sims with the final numbers (speed 18, loads 11/6/6/5) vs baseline: balance_sim --village: cave cleared 2:37 vs 2:20 (+12 %). impress_sim (default, --latch, --pure all equal): first level 6:24 vs 5:58 (+7 %); stock at 12:00 F90 W232 S122 G100 vs F99 W243 S127 G110 (-9 %, -5 %, -4 %, -9 %). The gap is mostly goods in transit (buffers + loads in hand are not in the stock). Load 5 for everything: sims FAIL (food 0, cave not cleared). Clear time stays ~2:35-2:50 for any loads: the first delivery has to wait for a buffer to fill.
Suites: 52 of 53 old suites 0 failed on the first full run (3097 passed) with test_big_map 123/124; test_big_map fixed afterwards (124/124). test_carriers now 111 checks: 2 FAIL (below). Not re-run as a whole after the last edits.
KNOWN FAILING (to fix next): test_carriers `test_scene_save`: "loaded: same Farm, buffer ..." (buffer after a real save/load differs from the saved one: 5.46 vs saved) and "old save: empty buffers, the carrier waits at its Farm" (after loading a version 9 file the buffers are not empty; probably Main applies the save and the economy has already ticked / carriers replan puts a load back, or load_village runs before buildings exist). Not investigated.
NOT run after the final numbers: raid_sim, north_raid_sim, the whole suite list again. Not verified: tests failing on the old code (the old code has no buffers, so they cannot compile there), the web build, a real game by hand.


### Final run (third run): all green
Cause of the two failing `test_scene_save` checks: not a load-path bug. `new_main()` lets the scene run 2 real frames before a test can stop it, so the loaded Farm had farmed ~0.08 s more (buffer 5.47 vs saved 5.39) and the "older save" buffer was 0.07 instead of 0.0. Load order is right: `apply_save` places the buildings, `village.after_load` -> `town.load_village` restores jobs, trees and then (last) `carriers.load_state`, which clears the carriers, restores buffers and carriers, and falls back to fresh carriers for anything that does not fit. The test now allows 0.25 of buffer growth, checks the old-save buffer is under 0.25 and the carrier idle with no load, and saves in the middle of a real trip (idx >= 1, has load) and checks the loaded carrier is still on the way with its load. `test_carriers` 114/114.
All 54 suites (`tests/test_base.gd` skipped), run in parallel with one APPDATA folder each, all exit 0, no FAIL / SCRIPT ERROR: **3335 passed, 0 failed**. Per suite: achievements 30, army 73, auto_defend 11, auto_jobs 317, big_map 124, building_hp 45, camera 44, carriers 114, caves 29, desires 117, difficulty 49, dungeon 155, economy 81, finish_walls 16, g_key 18, grid_model 33, growth 41, hostiles 18, hud_fade 24, impress 103, influence 48, jobs 95, live_production 15, map_grow 67, maps 38, menu 60, nav 16, neutral_camps 57, new_land 36, people_panel 51, phone_hint 5, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, save_v6 50, save_v7 62, save_v8 156, scene 38, settings 19, sfx 158, shop 65, storehouse 81, tech_tree 125, touch 20, trees 60, tutorial_quests 67, walkers 14, wall_stuck 31, walls 48, window 52, yards 75.
Sims (final numbers: speed 18, loads farm 11 / woodcutter 6 / quarry 6 / market 5, default 5, buffer_loads 2):
| sim | before (17c5664) | after | change |
|---|---|---|---|
| balance_sim --village | cave cleared 2:20, F26 W20 S52 G20 | 2:37, F16 W21 S54 G20 | +12 % time |
| balance_sim --village --latch | 2:20, same | 2:37, same | +12 % |
| impress_sim | first level 5:58; 12:00 F99 W243 S127 G110 | 6:24; F90 W232 S122 G100 | +7 %; -9 / -5 / -4 / -9 % |
| impress_sim --latch | 5:58; F98 W243 S127 G110 | 6:24; F90 W232 S122 G100 | +7 %; -8 / -5 / -4 / -9 % |
| impress_sim --pure | 5:58; F99 W243 S127 G110 | 6:24; F90 W232 S122 G100 | +7 %; -9 / -5 / -4 / -9 % |
| raid_sim | PASS (house 36/40, 3 killed, 1 soldier lost) | PASS, same numbers | none |
| north_raid_sim | PASS (14 killed, 0 lost, Keep 142) | PASS, same numbers | none |
All 7 PASS. Honest limits: only the cave time (+12 %) is a little over the ~10 % wish. It moves little with any loads (2:33-2:51 over every combination tried) because the first delivery waits for a buffer to fill; shorter loads or faster walkers would cost throughput on the longer routes (second Woodcutter, Quarry, Farm are 8-11 tiles from the 4x4 Storehouse). The stock gap at 12:00 is mostly goods in transit (buffers + loads in hand are not in the stock). With load 5 everywhere the sims FAIL (food 0, cave not cleared at 15:00): the Farm needs ~11 because its round trip is ~25 s at 0.5 food/s.
Not verified: the new tests failing on the old code (it has no buffers, they cannot compile there), the web build, a hand play-through, other jobs' branches. Deliberate behaviour: a carrier whose producer is demolished loses its load; a producer losing its worker gives the load back to its buffer; a trip is kept when a better depot appears mid-walk (idle carriers re-route).

## Trees vanish, Woodcutters plant a forest (2026-12-06)

Branch `trees-forest`, from main 17c5664. Jamie's choice: **Woodcutter plants forest**. A felled tree no longer leaves a stump; Woodcutters plant and grow their own trees.

### Decisions
1. **Stages, not states**: a tree entry is `sapling`, `young` (at half `grow_seconds`) or `grown`. Grown trees are solid, choppable and the only wood source (`has_source`, `nearest_grown`); saplings and young trees are solid "object" terrain (nobody walks or builds on them) but cannot be chopped and do not count as a source. Wild trees from map generation are grown; nothing regrows on its own.
2. **Felling deletes the entry**: `_fell()` erases the tile from `_by_tile`, `trees`, its chunk's list and `_busy`, rebuilds `_index`, bumps `revision` and frees the tile through one `set_terrain_many([tile], "")` + `army.update_cells([tile])`, so soldiers, walkers, the minimap and builders all see free grass. `chopped(tile)` still fires; the old `regrown` signal is gone.
3. **Planting gate is the Storehouse rule only** (`_near_ok`, a copy of `economy._near_type`'s Chebyshev gap kept inside trees.gd, because `economy.is_active` also demands a tree and economy.gd's production code was not to be touched). "Staffed" could not use `jobs.filled()`: that counts only ACTIVE buildings, so a Woodcutter waiting on a bare spot reads as unstaffed and could never replant. `_staffed()` deals `jobs.count(job)` villagers to the job's buildings in id order, the same order `jobs.gd` uses.
4. **Deterministic tile pick**: candidates are free tiles (model.is_free, so no road/building/water/rock/cave terrain and no tree) inside the footprint grown by `tree_radius`, further filtered by tree_gen's cave / raid-source / camp circles (`trees.town`, set in town.gd). The pick is `RandomNumberGenerator.seed = hash("map:building id:plant counter")`; counter and timer are saved.
5. **Numbers tuned, not the suggested start**: `data/trees.json` started at hits 3 / hit_seconds 4 / rest 24 / plant 15 / grow 60 / max 6. With those, the sims (one starting tree per fixed Woodcutter) fell to 4:16 cleared and 7:25 first level — far outside the 10% band — because a 1-tree Woodcutter is idle for most of `grow_seconds`. Tuned to **rest_seconds 12, plant_seconds 5, grow_seconds 15, max_trees_near 6** (hits/hit_seconds unchanged): sims back to 2:23 / 6:02. The planting timer now keeps counting while a stand is full, so the sapling for a fell is planted in the same second.
6. **Save version 10**: trees are `{tile, state, grow, hits}`; `tree_plant` holds `{id: {t: planting timer, n: counter, r: rest}}`; `town.gd` saves/loads it. Migration is in `trees.load_state`: a v9 `standing` loads grown, a v9 `stump` loads as a **sapling at growth 0** (nothing vanishes on load), an unknown state loads grown. `save_game._trees_ok` accepts `grow`, and `_plant_ok` validates the timers.
7. **Art** via `tools/make_sprites.py` (palette check PASS): new `objects/tree_young.png`, `tree_sapling.png` and their white hit-flash `_w` copies. `trees.gd` draws stage sprites and no longer uses `tree_stump.png`; the stump art is still generated (nothing in the code draws it now) rather than deleted, to keep old screenshots and the hash file consistent. Note: in this project `_w` means the white hit-flash copy, not winter — there is no winter art anywhere, so the new sprites follow that convention.
8. **Minimap** needed no change beyond keeping saplings/young in `trees`: `minimap.gd` colours any tree tile `C_TREE`, and tests now check all three stages.

### Tests that changed because the rule changed on purpose
- `tests/test_trees.gd` rewritten: 104 checks (was 60) — felled tile free and buildable, tile walkable for soldiers and villagers, saplings planted within radius, off buildings/roads, cap respected, determinism, sapling/young not a source and not choppable, stages at half/full `grow_seconds`, save round-trip with growth + planting timer, v9 `stump` -> sapling migration, minimap colours for every stage, and a 5-minute pacing check (one starting tree: **0.0%** of the time without a grown tree after 2 minutes, 6 trees standing).
- `test_storehouse.gd` and `test_tutorial_quests.gd`: the wood hint text is now "Woodcutters chop trees, then plant new ones" (8 words, fits 256 px) — both asserted the old sentence.
- `test_save_v6/v7/v8.gd`: the `SaveGame.VERSION == 9` assertions are now `== 10` (version bump as required).

### Checks
- `test_trees`: **104 passed, 0 failed**. The suites changed here re-run alone: test_storehouse, test_tutorial_quests (67), test_save_v6 (50), test_save_v7 (62), test_save_v8 (156) — all 0 failed.
- A full loop over every `tests/test_*.gd` (54 suites, one at a time headless, after the last code change): **3339 passed, 0 failed**. Every suite exit code 0.
- Sims (same command, same machine): `balance_sim --village` **2:20 -> 2:23** (PASS; +2.1%, inside 10%). `impress_sim` **5:58 -> 6:02** (PASS; first level, inside 10%).
- Not verified: the real-window look of the new sapling/young sprites (`tests/trees_shot.gd` updated but not run — no window in this session), the web build, and long-session gameplay feel with 15 s growth.

Re-confirmed on the same head (2026-12-06, second full pass): 54 suites / **3339 checks, 0 failed**; `test_trees` 104/0 with **0.0%** without a grown tree after 2 minutes (6 trees); `balance_sim --village` **2:23** (+2.14% on 2:20); `impress_sim` **6:02** (+1.12% on 5:58). No further tuning needed.


## Villager bug hunt (2026-12-06)
Branch `villager-bugs`. Jamie: "investigate villagers because they seem quite buggy at the moment". Full list with evidence: `JOB_REPORT.md` (not committed).

### How
`tests/villager_probe.gd` (new, an investigation tool, not a suite): village mode + trees ON, real rules, ~12 simulated minutes per seed, checks walkers, carriers and the job pool against the map every second, with pokes (tree / house on a route, demolition, save + load, map growth x2, homeless / hungry leaving) and a random fuzz. Seeds 1-6, before and after.

### Fixed (each has a check in `tests/test_villager_fixes.gd`, 38 checks, RED on the old code: 7 failed, GREEN now)
1. **jobs.gd / economy.gd: stale "who works where" when a Woodcutter's trees change** (a loaded save, a growth band, trees added later). The Woodcutter's villager did not work, walk or carry until the next job change (up to ~70 s). `Jobs.source_rev_fn` (= `economy.source_revision`): `filled()`/`working()` recompute when it moves, `Jobs.tick` touches once so walkers and carriers re-plan. Probe: `jobs_filled_cache_stale` 40-111 s per seed -> 0; save + load lost a walker/carrier in 6/6 seeds -> 0.
2. **walkers.gd: no walker when the best door is a cut-off pocket** (`doors_of()` added, `door_of()` untouched; 3 doors per side, 9 pairs).
3. **walkers.gd: a sealed-in nearest House cost the villager its walker** (next 3 Houses tried; a bed is used only by a real walker). Probe `walker_missing_but_a_home_is_reachable` 280-2028 s per seed -> 0.
4. **walkers.gd: every re-plan sent every villager back indoors** (2 re-plans per placement/removal, plus arrivals, job changes, tree batches). `_plan()` now keeps a walker whose home, workplace and route are the same. Changed route / new workplace: a new walker indoors, staggered as before. (medium risk: walkers keep state across re-plans.)

### Reported, NOT fixed
- carriers.gd (another job rewrites it): C1 the same door problem, worse (producers with a worker and no carrier although another door reaches a Storehouse: 53-4612 s per seed; fix = use `walkers.doors_of()`); C2 `replan()` restarts every carrier (a carried item vanishes).
- Walker/carrier whose home and work door are the same tile (route length 1): shows for one frame every 2-3 s. Needs a design decision.
- Design questions for Jamie: MAX_WALKERS 16 serves workplaces in id order; manual +/- can employ a villager in an inactive Woodcutter; 2 re-plans per placement (first on the old path grid, wasteful not wrong); sealed-in workplaces get no villager and no hint; walls are solid for villagers (only Road and Gate walk).

### Numbers
- All 56 suites (`test_base` skipped), one at a time, own APPDATA: **3355 passed, 0 failed**, every exit 0, no SCRIPT ERROR (3317 before + 38 new). `test_neutral_camps` 57/0 first try.
- Sims, before (old jobs/economy/walkers) vs after, output diffed: `balance_sim` 4:21 / 1 lost, `--village` 2:20 / 2 lost, `--village --latch` 2:20 / 2 lost, `impress_sim` + `--latch` + `--pure` first level 5:58, at 12:00 Imp 78.7, 14 villagers, Gold 110: **all six identical** (only the exit-time "ObjectDB instances leaked" count differed once, 17 vs 16).
- Probe, seconds failed per seed 1-6 before -> after: `jobs_filled_cache_stale` 40/111/111/111/111/48 -> 0; `walker_missing_but_a_home_is_reachable` 280/790/2028/707/1168/- -> 0; `walkers_fewer_than_filled_slots` 280/280/520/359/526/- -> 0/0/280/0/141 (what is left are workplaces with no route to any House: expected); `save_load_changed_walkers/carriers` 6 of 6 runs -> 0; `carrier_missing_but_a_depot_is_reachable` and the zero-length routes unchanged (carriers.gd / design).

### Not verified
Web/phone build and the real window (headless, walkers stepped by hand); raids destroying buildings under walkers (not in the probe); cost of the extra door/house searches on the biggest map with many sealed workplaces (not timed); `people_panel.gd` and `auto_jobs.gd` only partly read.

## Soldier levels (2026-12-06)
Branch `soldier-levels` (cut from the merged archers work, `51e81a5`). Jamie: "soldiers gain levels like Black & White 2. Whoever is involved in a kill gets a share of the XP, so fighting solo levels faster but is riskier."

### What changed
- **`data/levels.json`** (new): XP table and ranks. `base_hp` 10 (a basic raider), `base_xp` 10; `per_kind` {boss 60, door 0}; `hp_damage_per_rank` 0.1; `flash_seconds` 0.35; ranks Recruit 0, Soldier 20, Veteran 60, Elite 140, Champion 300.
- **`scripts/army.gd`**: loads levels.json in `setup()`; `damage()` records `xp_src` (unit id string -> HP actually dealt) for any player soldier hitting a non-static enemy or camp guard (recording does not require the camp to be hostile yet: the first hit is the one that makes it hostile); `kill()` calls `_award_xp()`; `_award_xp` splits `xp_value()` among the living contributors by damage, `snapped(..., 0.1)`, a solo killer gets all of it; `add_xp`/`_grant_xp` apply a new rank through the same `_apply_hp_bonus` path as `set_soldier_bonuses` (`want` = tech flat bonus + `round(base HP x 10% x rank)`), so the two add up; `damage_of()` multiplies a soldier's damage by `1 + 10% x rank`; `step()` ticks `rank_flash`; `draw_bars()` draws 1-4 chevrons (grey4; gold2 at Champion) above the HP bar and lifts the HP text; `_draw()` uses the `_w` (white) sprite while `rank_flash` runs. New `rank_up(text)` signal, one combined line per payout. `load_state()` fills `rank` 0 / `xp` 0 (and clamps rank) for older units.
- **`scripts/main.gd`**: town armies' `rank_up` -> `_town_at(i).notify(text, MESSAGE_SECONDS)`; the one-soldier selection status line gains `rank_line()` (`"Archer  Soldier (25/60 XP)"`) after the existing "N selected: ..." text (no new UI).
- **`scripts/dungeons.gd`**: each dungeon world army's `rank_up` -> `main.show_message`, so rank-ups inside a dungeon are announced too; `status_text()` adds the rank/XP of one selected soldier (the dungeon's own info line).
- **`scripts/save_game.gd`**: `VERSION` 9 -> 10 (rank + XP live on the army units). `_upgrade` 9 -> 10 is a no-op: `army.load_state` gives an old soldier Recruit / 0 XP.

### Decisions
- **Doors and static things are not worth XP.** The sealed dungeon door is `"static": true` and an obstacle, not one of the brief's enemy kinds; `per_kind` also sets `door: 0` as a second guard. Rocks/objects (`obj_*`, neutral static) give nothing.
- **XP scales with the enemy's max HP at death** (no per-kind entry): a grown-map or deeper-dungeon skeleton is worth more than a fresh one; bosses are a fixed 60 in data.
- **Hostile camp guards count.** Damage is recorded for any non-static camp guard (the first hit is the one that sets the camp hostile), but the payout only happens if `camp_hostile(id)` is true when it dies. Raiders killing neutral guards award no player XP because they are not player soldiers.
- **One damage formula:** a rank's +10% is folded into `damage_of()`, so rounding per hit is the same as the enemy difficulty scaling; melee, archers and cleaves all use it.
- **Rank/heal:** `_apply_hp_bonus` gains the rank HP on rank-up, which is exactly "heals by the HP it gained, not to full"; decreasing a bonus still never kills.
- **Message:** one `rank_up` line per XP payout, parts joined with a space (two soldiers ranking on the same kill = one line); `main.show_message` shows it, dungeon armies route it the same way.
- **Selected info:** appended to the existing status line for exactly one selected player soldier; multi-selection keeps the old text.
- **New soldiers:** `spawn()` defaults a player unit to `rank` 0 / `xp` 0 (barracks training and cave/dungeon transfers all go through it).

### Tests: tests/test_soldier_levels.gd (+ .uid), 55 checks
RED on the old code (`FAIL: data/levels.json parses`, missing `ranks`/`rank`/`xp_value`/`add_xp`...), green now: **55 passed, 0 failed**. Cases: solo kill gets all 10 XP; two soldiers split 6/4 by damage; a soldier who died before the kill gets nothing (survivor gets 10); both hits on a camp guard count from the first one (5/5); rank thresholds at 0/20/60/140/300 and no next rank at Champion; message text exactly `Archer reached Soldier!`; two rank-ups in one kill = one combined line naming both; heal by the HP gained (12 -> 13 max, hp 3 -> 4) and the flash ends; tech +4 HP and Veteran (+2 from base 12) = 18 max and damage 3 -> 4; chevrons 0/1/2/3/4; battle save/load round trip keeps rank/XP/max HP; an old unit without rank/xp loads as Recruit 0; a dungeon kill counts (10 XP) and boss 60 XP split 23/23/34 of 80 HP rounds to 0.1 (total 59.9-60.0); a soldier keeps rank/XP coming back to town; the selected-soldier info line shows `Soldier` and `/60 XP` in town and in a dungeon world.

Existing checks changed on purpose (rule 5 bumps the save version): `tests/test_save_v6.gd`, `tests/test_save_v7.gd` and `tests/test_save_v8.gd` each asserted `SaveGame.VERSION == 9` with "9" in the label; each now asserts and labels 10 (the labels also name the new version's rule). No other check was weakened.

### Checks
- All 56 suites `tests/test_*.gd` (test_base skipped), one at a time headless, own APPDATA: **3372 passed, 0 failed**, every exit 0, no script errors, `test_neutral_camps` 57/0 first try. Includes test_army 73, test_soldier_levels 55, test_save_v6 50, test_save_v7 62, test_save_v8 156, test_dungeon 155. (Before this job: 55 suites, 3317 passed; the new suite adds 55.)
- Sims, before -> after (same machine, same seeds):
  - `balance_sim`: 4:21, 1 of 6 lost, survivors ["4/12","12/12","8/8","4/8","8/8"] -> **identical**. Reason: 9 cave enemies x 10 XP split over 6 soldiers is ~15 XP each, under the 20 XP Soldier threshold, so nobody ranks before the cave is cleared.
  - `balance_sim --village` and `--village --latch`: 2:20, 2 of 6 lost, same survivors -> **identical** (same reason).
  - `raid_sim`: first hit 19.9 s, 4 HP damage, 3 raiders killed, 1 soldier lost -> **identical**.
  - `north_raid_sim`: 4 raids, 14 raiders killed, 0 lost of 6, buildings 10 -> 10, lowest Keep HP 142 -> **identical**.
  - `dungeon_sim`: PASS; L1 door 0:39 / boss 0:47 / out 1:02 / 0 lost; L2 out 1:26 / 5 lost; L3 out 2:17 / 5 lost -> **identical times and losses**. The only visible change is survivor max HP from rank-ups: L1 archers 8/8 -> 9/9 and L2/L3 survivor 8/8 -> 10/10 (Soldier rank reached inside the dungeon; 6-8 skeletons + 60 XP boss is enough to cross 20).
  - `map_sim`: all 20 maps PASS, first cave cleared at 3:52 on every map -> **identical**.
  - No sim's key number moved more than 10%, so no enemy was retuned (Jamie decides).
- Not verified: the chevrons and the white flash are drawn in `army.gd` but only their data (count, timer) is tested - no screenshot comparison; the web/phone build was not run; a long campaign (where ranks actually stack) is not covered by these short sims.


## Next-villager line + building impressiveness shown (2026-12-06)

Branch `ui-info`. Jamie: "it's not clear how to get villagers in game and buildings don't show impressiveness". Code: `scripts/jobs.gd`, `scripts/people_panel.gd`, `scripts/economy.gd`, `scripts/main.gd`, `scripts/float_text.gd` (new), `scripts/tutorial.gd`, `data/hints.json`, `tests/test_ui_info.gd` (new, 50 checks).

- **Why villagers do not come, in words.** `Jobs.arrival_status(e) -> {"ok", "seconds", "reason"}`. The checks are the same four `can_arrive` had, in the order a player meets them: Houses (`population_capacity() - pop_used() < 1` -> "Build a House for a new villager"), Food (`_food_ok`, the same surplus check) -> "New villagers need more Food", the impressiveness cap (`pool >= cap`) -> "The town is full: grow the map", the welcome gate (`impress.welcome()`) -> "Make the village more impressive for newcomers". `can_arrive` now returns `arrival_status(e).ok`, so the two cannot drift apart (one small Dictionary per city per frame).
- **So many reasons to build a House first** is deliberate: the Keep alone holds 2 (pop 2/2) and a House adds 4. The Food rule is the existing one and is stricter than "Food > 0": it needs a *surplus* (`net_rates` >= upkeep per worker), so a Farm with its farmer is needed too; the panel therefore says "New villagers need more Food" until a Farm actually makes Food (up to 0.5 s after it starts, the surplus is re-checked twice a second).
- **People panel line.** New first line under the title, `arrival: Label`: "Next villager in 12 s" (gold-dim) or the reason (warning gold). Live: refreshed every frame from `arrival_status`, text only set when it changes. Fits: `fit_text()` measures with the label's own font against `size.x` (same idea as the toolbar's `status_fits`, N8) and falls back to a short form from `ARRIVAL_SHORT` ("Build a House: no room", "New villagers need Food", "The town is full", "Not impressive enough"). Panel height 177 -> 189 px (measured; limit 190, three suites check it; it ends at y 205, the toolbar starts at 208), so its bottom edge now reaches the tutorial banner's place: the banner hides while the panel is open (`tutorial._show` -> `_covered()`, and `people_panel.open/close` call `tutorial.check()` so it moves at once, not up to 0.25 s later). Test: banner hidden with the panel open, back after it closes.
- **Impressiveness per building.**
  - Type info box (`Economy.type_details`, the toolbar's hover box): `+N Impressiveness` for types with `impress > 0` (House "+0.8", Monument "+25", Road "+0.05"); nothing for a type without it. `Economy.num_text()` prints 25 / 1.5 / 0.05 without trailing zeros.
  - A placed building's status line (`type_summary`, so both a clicked building via `building_status` and a selected type): `Imp +0.8`.
  - Placing a building with impressiveness in village mode (not on load): `float_text.gd`, a Node2D in the map view that draws "+0.8 Imp" in palette gold (gold2 `e6bf3e`), rises 12 px over 1 s and fades, then `queue_free()`. Group `float_text` for tests. No art added, so `tools/make_sprites.py` / the palette check are untouched.
- **Hint.** `data/hints.json` had "Build a House to grow" but nothing about villagers. Added, last in the list (so it never pre-empts a hint the tutorial play-through expects): `{ "id": "villagers", "text": "Houses bring new villagers", "show": "villager_room_short", "done": "seen", "seconds": 6 }` (4 words). New condition in `tutorial.gd`: keep + a House + free population capacity < 1, i.e. exactly the "no room" case the panel names.
- Save format: untouched (no new saved state; `Jobs.arrive`/`cap`/`welcome` were already there).
- Data: no numbers added; impress values were already in `data/buildings.json`.

Tests: `tests/test_ui_info.gd` (new, 50 checks): `arrival_status` for all four reasons plus the ok case (seconds 5 s at half of 20 s and speed 2, 10 s from the start, priority Houses-first, `can_arrive` agreeing), the panel line (reason before the Keep, "Next villager in 5 s" after House+Farm, updates live to 1 s, back to the reason when the Houses are full, measured width, inside the window), the type info (`+0.8 / +25 / +0.05 Impressiveness`, nothing for a type without, status line "Imp +0.8", hover box lines and width, `building_status` and the status line after a click), the float text (Keep +3 and House +0.8 appear on placement, one on an new Quarry, in the map view above the building, gone after 1.4 s), the Houses hint (text, words, width, condition true only when full).
Deliberate test-setup notes: the plain `fresh()` city in the test places a Farm and one farmer, because the Food rule needs a surplus; two checks failed at first for that reason (test bug, not code). `e.free()` on RefCounted economies is a Godot error ("Can't free a RefCounted object") — removed.
Changed on purpose: none of the old checks were weakened or changed.

Suites (whole list, `tests/test_base.gd` skipped): **56 suites, 3407 checks, all exit 0, no FAIL / SCRIPT ERROR**. Per suite: achievements 30, army 73, auto_defend 11, auto_jobs 317, big_map 124, building_hp 45, camera 44, carriers 114, caves 29, desires 117, difficulty 49, dungeon 155, economy 81, finish_walls 16, g_key 18, grid_model 33, growth 41, hostiles 18, hud_fade 24, impress 103, influence 48, jobs 95, live_production 15, map_grow 67, maps 38, menu 60, nav 16, neutral_camps 57, new_land 36, people_panel 51, phone_hint 5, pin 38, raids 42, research 56, review 46, save 60, save_v2 42, save_v6 50, save_v7 62, save_v8 156, scene 38, settings 19, sfx 158, shop 65, storehouse 81, tech_tree 125, touch 20, trees 60, tutorial_quests 67, ui_info 50, walkers 14, wall_hold 22, wall_stuck 31, walls 48, window 52, yards 75.
Sims (unchanged by design — this job touches no game rule): all 7 PASS, and the numbers equal the recorded baseline to the digit: balance_sim (4:21 Mossy Hollow, 30S 20G), balance_sim --village and --village --latch (2:37, F16 W21 S54 G20), impress_sim / --latch / --pure (first level 6:24, 600 s F66 W160 S92 G75), raid_sim PASS, north_raid_sim PASS, dungeon_sim PASS, grow_sim all 5 maps PASS, map_sim all maps PASS.
Not verified: the web/phone build (a browser pass), a hand play-through, and the tooltip's feel at 2x-4x window scale. Visual check done by screenshots from a real window (panel line "Next villager in 19 s", info box "+0.8 Impressiveness", status "House 15W +4 pop Imp +0.8", gold "+0.8 Imp" above a new Quarry); those shots went to this job's own APPDATA, not `screenshots/`.

## Saplings never block carriers (2026-12-06)

Branch `trees-carry-fix`, from 7926239 (real carrying + trees merged).

### Cause (checked, and the brief's guess was only half right)
In `impress_sim` on 7926239 no producer ever showed "No path to a Storehouse" (logged `economy.carry_note` for every building, every tick). What happened instead: Woodcutters planted saplings on the Farm's route, so the carrier's path to the Storehouse grew from 9 tiles (`(26,17)..(23,22)`) to a 19-tile detour round the Keep by t = 120 s and stayed 19. That halves the Farm's deliveries (food F0 from 4:30, villagers 7 -> 3), so the level never came. Control: not "trees off" (that also starves the Woodcutters).

### What changed
- `scripts/trees.gd`: new refs `walkers`, `carriers` (set in `scripts/town.gd`; null in suites without them, then the new rules simply do nothing). `_plant_one` now picks (same seeded RNG, same pick when nothing is excluded) among free tiles that are NOT: a tile of any carrier route (`carriers.carriers[].path`) or villager walk (`walkers.walkers[].path`); a door tile or the tile next to one (`walkers.door_of` of each door building towards each depot, and each depot's door towards each producer); inside `depot_ring` tiles (Chebyshev) of any depot. The picked tile must then pass `_routes_survive`: with that tile solid on the walkers' A* grid, every carrying producer within `route_check_tiles` still has `carriers.route_for(...)` to a depot; otherwise it is dropped and the RNG picks again; if nothing is left, nothing is planted (the plant timer resets, as before for "no free tile").
- `data/trees.json`: two NEW keys only, `depot_ring` 1 and `route_check_tiles` 6, plus the info text. No existing number touched. `data/carry.json` untouched.
- Wild trees from map generation: unchanged. No save change (no new saved state, version stays 11).
- `tests/test_trees.gd`: +10 checks (114, was 104): a walled pocket with ONE 1-wide corridor between a Farm and the Storehouse and a Woodcutter planting next to both; 10 simulated minutes; every second both producers have a route, no sapling ever goes on a route / door / depot ring, the Woodcutter still plants a forest (> 6 trees), Farm and Woodcutter both deliver. A second test runs 40 plants and checks the same tile rules directly.
- Failed first: on the old planting code (`_plant_one` of 7926239 with the two new vars) the new checks FAIL: 582 s without a route, 8 saplings on route/door/ring tiles, Farm delivered 0 food, and the 40-plant check found 2 forbidden tiles. With the fix: 114 passed, 0 failed.

### Numbers (same machine, same commands)
| sim | before (7926239) | after (this branch, depot_ring 1) |
|---|---|---|
| balance_sim | PASS 4:21 | PASS 4:21 |
| balance_sim --village | PASS 2:36 | PASS 2:57 |
| balance_sim --village --latch | PASS 2:36 | PASS 2:57 |
| impress_sim | FAIL never | PASS first level 6:37 |
| impress_sim --latch | FAIL never | PASS 5:15 |
| impress_sim --pure | FAIL never | PASS 6:37 |
| raid_sim | PASS | PASS |
| north_raid_sim | PASS | PASS |
| map_sim | PASS | PASS (same times) |
| dungeon_sim | PASS | PASS |
| grow_sim | PASS | PASS (same rows) |

Suites: all `tests/test_*.gd` except test_base, one loop, every exit code 0: **55 suites, 3411 passed, 0 failed** (trees 114, carriers 114, walkers 14, save_v8 156, storehouse 81, ...).

### Decision for the orchestrator: depot_ring 1 costs the village opening 13 %
`depot_ring` 1 follows the brief (ring around any depot) and gives 2:57 for the cave in `balance_sim --village` (+13 % on 2:36). Cause, measured: the second Woodcutter is unstaffed for the first ~25 s and used to live off saplings the first Woodcutter planted beside the Storehouse; the ring now forbids those, so it runs out of trees for a while (army ready 2:26 instead of 2:06). With `"depot_ring": 0` (doors, routes and the route check all stay) the sims give: balance --village 2:36 (= before, food F17 vs F6), impress 5:07 in all three modes (inside 5:00-8:00, close to the lower edge), everything else PASS the same. The route check already guarantees the Storehouse stays reachable, so the ring is a belt-and-braces rule; flip the number in `data/trees.json` if the 13 % matters more than the extra margin. I did not flip it because the brief names the ring.

### Not verified / notes
- No real-window look (headless only), no web build, no hand play.
- first-level time in `impress_sim` swings 5:07 / 5:15 / 6:02 / 6:37 / 8:09 across tiny planting changes (seen while narrowing the door rule: the first version, "every tile touching any worker/house/depot building", gave 8:09 on `--latch`, FAIL). The window is passed here but the sim is on a cliff.
- Observed, not fixed (outside the job): `jobs.filled()` is only recomputed on a job change, so a Woodcutter that has no grown tree when it is allocated can stay "unfilled" after trees grow (my test had to touch the job count). Not what broke impress_sim.
- While running the suites I once started another job's `runall.sh` in the shared scratch folder by mistake (it `cd`s to ck_villagers); killed it after it ran only `test_achievements` there. Nothing in ck_villagers was edited by me.


## Desire banner (2026-12-06)
Branch `desire-banner`. Jamie's choice: "Desire banner only" (no thought bubbles). A flag on a pole beside the Keep, like Black & White 2's desire flag, showing the town's top wants as icons. Report: `JOB_REPORT.md` (not committed).

### What it does
- `scripts/desire_banner.gd` (Node2D, child of the city's map view, so above terrain / trees / buildings and below the UI; hidden with the view in the dungeon). Made in `village.wire_town` (village mode only), stored as `Town.banner` (`town.gd`, one new var). One per city.
- **Spot**: the first free tile (`model.is_free`: no building, no terrain feature, no tree) of a ring around the Keep, in the order east side (bottom up), south, west, north, then a second east ring. The sprite box (18 x 32) stands on the bottom of that tile, pole near its west edge, cloth to the east. It is decoration: it does not reserve the tile. If something is built there, the next refresh (0.25 s) moves it to another free tile. No Keep (never placed, or destroyed) = hidden, panel closed.
- **Ranking** (`DesireBanner.rank(ds, counts, max)`, static, pure): for every desire, the sum over the job groups that have it unmet of `Desires.weight(group, id)` x people in the group (`Jobs.group_count`; groups with nobody do not count; weight 0 = group does not care, e.g. woodcutters and firewood). Top 3. Equal scores keep the order of `data/desires.json`. Nothing unmet: one `content` icon on a green cloth. `shown` / the icons change only when the id list changes (`changes` counter).
- **Look**: pole + 12 x 26 cloth (red when it shows wants, green when content), 8 x 8 icons stacked at a 7 px pitch (shared outline row), centred on the cloth. Sway: 3 frames, sequence 0,1,2,1 at 1.5 fps; the cloth bands shift 0-2 px and each icon follows the band it sits in. `view.animate = false` freezes it (anim_time).
- **Click / tap**: hit area = the whole 18 x 32 box (never below 16 x 16; `hit_min`). A left press with no tool in hand opens the panel (the press is consumed, so no selection box starts). Panel: title, one row per shown want = icon, `want_text(id)` ("a Market: build a Market"), and the groups in grey ("Farmers, Miners"). Closed by Esc (only the panel; the pause menu stays shut), a click on the banner again, or any other press on the map (consumed, nothing else happens). The panel sits under the banner or above it, whichever covers less of it, always inside the window and above the toolbar; it never covers the banner's middle.
- **Hover** (desktop): the top want on the status line (`fit_status`: full text, else the short name); "Villagers are content" when content.
- No save change (all derived), no version bump.

### Art (`tools/make_sprites.py`, `python tools/make_sprites.py banner`, also part of `all`; palette check PASS, `tools/sprite_hashes.json` updated by the script)
`fx/banner_pole.png`, `fx/banner_cloth_<0-2>.png`, `fx/banner_cloth_ok_<0-2>.png`, `fx/banner_icon_<home|food|wood|safety|market|rest|content>.png`. The cloth frames are drawn from `data/desire_banner.json` (sizes, sway bands, icon layout), so script and art share one source. Desire id -> icon name is in that file (`icons`); a desire without banner art falls back to its People-panel icon (`data/desires.json` `icon`). The rest icon is a water drop (the People panel has a crescent for it).

### Data
`data/desire_banner.json`: max_icons 3, refresh 0.25 s, hit_min 16, box, cloth, icon layout, sway (fps 1.5, 3 frames), icon map, group names ("Farmers"... "Idle villagers"), panel texts and width.

### Tests
- New `tests/test_desire_banner.gd` (+ .uid): **113 checks**: ranking (weights x people, empty groups ignored, inactive ignored, ties, max 3), content icon, icons untouched when the ranking is unchanged, banner tile (outside the Keep, 1-tile ring, free, walkable, not a building, no terrain written; a house can be built on it and the banner steps aside), click opens / click again closes / Esc closes without opening the menu / outside tap closes / a demolish tool in hand skips the banner, panel texts and groups equal `want_text` and the real group counts, panel inside the 256 window and above the toolbar at 9 camera positions, hover line, hidden in the dungeon view (panel closes, clicks do nothing), hidden when the Keep is removed, one banner per city under its own map view, sway frames, art files exist. RED on the old code (no hook: 4 FAIL + script errors), GREEN now.
- Old checks changed: none.
- Full loop over every `tests/test_*.gd` (`test_base` skipped), one at a time headless with own APPDATA: **57 suites, 3552 passed, 0 failed**, every exit code 0, no FAIL / SCRIPT ERROR line. (`test_neutral_camps` 57/0 first try.) Re-run alone after the last edit (viewport-width clamp): test_desire_banner 113/0, test_people_panel 51/0, test_desires 117/0, test_hud_fade 24/0.
- Sims, run on the commit before this branch (hook reverted) and on this branch, output diffed: **identical** (`balance_sim` 4:21 / 1 lost; `--village` and `--village --latch` 2:36 / 1 lost; `impress_sim`, `--latch`, `--pure` first level 5:32, `impress_sim` Imp 68.7 at 12:00). These differ from the older numbers in the villager-bug section above because the base commit itself already differed; before and after on this base are the same.
- Screenshots (real window, `tests/banner_shot.gd`, opengl3): `screenshots/banner_1.png` (3 wants), `banner_2.png` (panel open), `banner_3.png` (content), each with a `_3x` copy. Looked at all three.

### Not verified
Phone / portrait layout and the web build (panel clamps to the viewport width and the toolbar top, but no portrait run); a real touch tap (mouse events only; touch is emulated mouse in Godot); hover on a real mouse with a long-running game; more than one city on screen (the game has one city, the code is per city and tested for that one); the banner next to a Keep with no free tile around it (it hides; no test builds that).

---

## Carriers use any open door (2026-12-06)

### The bug
`carriers.route_for()` picked ONE door per building — `walkers.door_of(src, depot centre)` and `door_of(depot, farm centre)` — and gave up on that depot if `path_between()` returned nothing. A nearest door that is a walled pocket (walkable tiles with no way out) therefore produced "no carrier" and the note "No path to a Storehouse", although another door of the Farm, or another door of the Storehouse, walks there. `walkers.gd` had already been fixed for villagers (`doors_of()`, the ladder); carriers had not.

### What changed (`scripts/carriers.gd`, `tests/test_carriers.gd` only)
- `route_for()`: the nearest-door pair is still tried first (`doors_of()[0]` is `door_of()`; `tests/test_villager_fixes.gd::test_doors_agree` proves it), so every route that worked before is the same route: same carriers, same depots, same paths. Only when that walk finds no way does it search the other doors: first the walkers' ladder (`_door_route(..., false)`: doors 0..2 of each side, six pairs), then every pair (`_door_route(..., true)`), keeping the shortest walk found (`path.size()`, as before). Depots are still tried closest first and a depot whose straight gap cannot beat the best walk is still skipped; a door pair farther apart as the crow flies than the best walk so far is skipped too.
- Deliberate relaxation: with a working nearest door the walk is NOT re-searched across every pair (that would only ever shave a tile); "cheapest wins" over all doors applies when the nearest door is sealed. Perf reason, measured: an exhaustive pair sweep is 45 ms per re-plan at 24 farms + 3 Storehouses against 3 ms before; ladder-then-all-when-failed is 3.7 ms. `replan()` runs on every building placed/removed and on every job change (`jobs.changed -> walkers.replan -> carriers.replan`), so the exhaustive version would hitch the game and much worse on a phone.
- The class comment now says routes may use any door; no data, no save change (no version bump needed: carrier state shape unchanged), no art.

### Bug 2 ("every re-plan restarts every carrier"): VERIFIED ALREADY FIXED, no change
`replan()` was checked with new tests before touching it, and both passed on the unmodified code: a carrier mid-trip keeps its dictionary (same `pos`, `idx`, `path`, `back`, `load`) when a building is placed elsewhere; `_trip_ok()` keeps it while its depot and remaining tiles stand; a job change (`_has_worker` false) and a lost depot (no route) `economy.give_back()` the load to the producer's buffer — checked as buffer + load exactly, and the goods are delivered once a Storehouse is back. Nothing in the report's bug 2 needed a fix; the new checks now lock it in.

### Tests (`tests/test_carriers.gd`, +83 lines)
- `test_other_doors` (new): Farm at (26,20), Storehouse at (20,20), walls turn the Farm's west doors (25,20)/(25,21) and the Storehouse's east doors (22,20)/(22,21) into sealed pockets. The pocket is the closest door on both sides. FAILED on the old code with `FAIL: a carrier (no carrier)`, `FAIL: the Farm has a route (note "No path to a Storehouse")`, `FAIL: it delivers through the open door (100.0 food after 150 s)`; passes now: one carrier, route door-to-door over walkable tiles, leaves by a door that is not the pocket, 150 s of sim delivers (food > 100). "No path to a Storehouse" still appears only when nothing connects (`test_no_path`, unchanged: a fully walled Farm).
- `test_replan_keeps_load` (new): mid-trip with a load, a wall placed elsewhere keeps `pos`/`idx`/`path`/`load`; a farmer removed gives the load back to the buffer exactly; back again = a fresh idle carrier; the only Storehouse removed mid-trip returns the load to the buffer, `has_route()` false, "No path to a Storehouse" shown; a new Storehouse = a carrier again and the buffered goods delivered.
- No existing check was weakened or changed.

### Numbers
- Perf (ad-hoc probe, deleted, not committed): 24 farms + 3 Storehouses, 24 carriers, `replan()` average — old 2957 us, exhaustive door sweep 44858 us, final 3737 us.
- `test_carriers`: 132 passed, 0 failed (127 passed + 3 failed on the old code).
- Full loop over every `tests/test_*.gd` (`test_base` skipped), one at a time headless with own APPDATA: **59 suites, 3685 passed, 0 failed**, every exit code 0, no FAIL / SCRIPT ERROR line. `test_neutral_camps` 57/0 first try.
- Sims, old `carriers.gd` vs new, full output diffed (exit-time ObjectDB/resource warnings ignored — they differ run to run): `balance_sim` plain (Mossy Hollow cleared 4:21, 1 of 6 lost), `--village` (3:09, 1 lost), `--village --latch`, `impress_sim` plain/`--latch`/`--pure` (first level 5:15 each), `raid_sim`, `north_raid_sim` (4 raids, 14 killed, 0 lost of 6), `map_sim`, `dungeon_sim`, `grow_sim` (levels 1-5 times, deaths, ticks) — all **IDENTICAL**; the only diff line is `grow_sim`'s "speed:" timer readout (122 -> 129 us/tick on land 0, 497 both at 5th size: measurement noise; that sim has no carriers). No sim layout has a sealed door, so nothing was expected to move.

### Not verified
The phone / web build (perf measured headless on desktop only; a 3.7 ms re-plan at 24 farms is untested on a phone); a sealed door in the real running game (tests only; no screenshot); a producer with 2+ walls of doors as pockets (only one pocket per side is tested); a road that makes a non-nearest door pair the genuinely cheapest walk (by design not searched while the nearest door works — see the relaxation above).


## Faster opening (2026-12-06)

Jamie approved bringing the village opening back near 2:20 (it had slipped to 3:09 with carrying, trees and the sapling fix together).

- `data/trees.json` `depot_ring` 1 -> 0: Woodcutters may plant next to a Storehouse again. Door tiles, carrier routes, villager walks and the route check still apply, so saplings never cut a route (test_trees covers that). The ring was what starved the unstaffed second Woodcutter for about 25 s.
- `data/buildings.json` `starting_stockpile` food 20 -> 30, wood 50 -> 55 (shared by classic and village mode).

Sims on the merge of everything + carry-doors (b0692fa), before -> after:

| Sim | Before | After |
|---|---|---|
| balance_sim --village (and --latch) | 3:09 | 2:24 |
| balance_sim (classic) | 4:21 | 4:05 |
| impress_sim plain / --latch / --pure | 6:37 / 5:15 / 6:37 (ring 1, pre carry-doors) | 6:05 / 6:05 / 6:05 |
| raid, north_raid, map, dungeon, grow | PASS | PASS |

Mixes tried (ring 0): 20/50 = 2:36, impress 6:04; 30/65 = 2:05, impress 5:39, classic 3:49; 25/55 = 2:24 but impress 4:55 (FAIL, under the 5:00 floor); 25/60 = 2:17, impress 5:55; 30/55 = 2:24, impress 6:05 (chosen: mid-window, impress swings a lot with small changes).
All 59 suites: 3685 passed, 0 failed. Not verified: a hand play-through, the web build.
---

## Game speed x1 / x2 / x3 (2026-12-06)

### What changed
- `scripts/settings_store.gd`: `[game] speed = 1..3` (`DEFAULT_SPEED` 1, `SPEED_MIN`/`SPEED_MAX`, `clean_speed()`: numbers round and clamp to 1..3, junk = 1, like `clean_difficulty`). Read in `load_file()`, written in `save()`.
- `scripts/pause_menu.gd`: a **Game speed** row under the Difficulty name: a normal menu button showing `x1` / `x2` / `x3`; each click goes up one and wraps (`press_speed()`), `set_speed(n)` stores it, tells main through `on_speed_changed` and saves at once — the same look/flow as the Difficulty row and the toggle rows (`_toggle_row`, UiKit).
- `scripts/main.gd`: `set_speed(n)` sets `Engine.time_scale = n` and the HUD marker; `_ready()` applies the saved speed before anything is built. Every rule advances with `delta` (all game code is `_process(delta)`; there is no `_physics_process` anywhere in `scripts/`), so economy, production, carriers, walkers, trees, army fights, raids, dungeons, build/train/research timers and quest polls all scale together — one delta, no rule left behind.
- Real-time UI (divided back with the new `scripts/game_speed.gd`, `GameSpeed.real_delta(delta)`): camera key/edge scrolling (`camera_rig.gd`), touch long-press and pan timing (`touch_input.gd`), status-line + news messages, autosave clock and recorded play time (`main.gd`), fades (`hud_fade.gd`), the desire banner's animation/refresh cadence only — its logic untouched (`desire_banner.gd`), `float_text.gd`, water/sway animation (`grid_view.gd`, `terrain_view.gd`), hit/death effects (`impacts.gd`), People panel flashing/hold-repeat (`people_panel.gd`), quest panel refresh (`quest_panel.gd`), tutorial hints (`tutorial.gd`), achievement toast (`achievements.gd`), quest check poll (`quests.gd`). The 0.15 s "let the audio go" wait in `exit_game()` is asked for as real time (`0.15 * Engine.time_scale`).
- HUD marker: `stock_bar.gd` puts a gold 8 px `x2` / `x3` label at the far right of the stock line, after Pop; hidden (and empty) at x1. Measured in the test: inside the 256 px window, stock line still fits.
- Pause unchanged: `get_tree().paused` still freezes everything; `Engine.time_scale` is not touched by the menu, so closing it resumes at the chosen speed. Speed is a setting, not in the save; no save version change.

### Physics (asked in the brief)
There is no `_physics_process` and no physics body/collision in the game: `Engine.physics_ticks_per_second` is 60 and `Engine.max_physics_steps_per_frame` 8, both irrelevant. Units move through an explicit path with a per-cell budget loop (`army.gd::_move`, `walkers.gd::step`, `carriers.gd::step`: `budget = speed * delta`, consume it cell by cell), so a bigger delta only means more cells walked in one frame — no tunnelling through walls at x3, no collision skipping. No change made.

### Tests
- New `tests/test_game_speed.gd` (+ .uid), **39 checks**, RED first (parse error: `clean_speed` missing; then failing row/HUD/camera checks): settings 1..3 round-trip, `[game] speed` key, junk = 1, 2.7 = 3, out-of-range clamp; the row cycles x1→x2→x3→x1, drives `Engine.time_scale` through `on_speed_changed`, saves, Settings page still fits 256 px; HUD marker hidden at x1, "x3" at x3, inside the window; a status message lasts `MESSAGE_SECONDS` **real** seconds at x3 (check: within 0.4 s); the camera pans the same px per real second at x1 and x3 (the check's tolerance is 2 px/s around the 160 px/s `SPEED`); open menu at x3 freezes `play_time` and close resumes; 10 real seconds at x2 vs 20 s at x1 (same 60 fps frame count × scaled delta) gives the same economy+carrier result (food x1 105.00 / x2 105.00, carrier walked x1 96.0 px / x2 96.0 px, positions within 8 px) and the same army result (walked x1 830.9 px / x2 830.7 px, party centre within 2 px).
- No existing check was changed or weakened.
- Full loop over every `tests/test_*.gd` (`test_base` skipped), one at a time headless with own APPDATA: **60 suites, 3724 passed, 0 failed**, every exit code 0, no FAIL / SCRIPT ERROR line.
- Sims before (this commit's parent, script modifications stashed, untracked files kept) and after, full output diffed ignoring exit-time ObjectDB/resource warnings: `balance_sim -- --village` (3:09, Mossy Hollow cleared 30S 20G, 1 of 6 lost, F24 W33 S60 G20) and `impress_sim` (first level 5:15, Imp 75.5 at 12:00, PASS) — **IDENTICAL**. The sims run at x1 (`Engine.time_scale` default 1; they never build a Main scene).

### Not verified
A real window / web build at x3 (headless only; no screenshot of the marker — its rect was checked inside 256 px); a phone build (no touch run; touch timing is divided but untested on hardware); long x3 sessions (performance of 3x path/budget loops, e.g. many carriers, not measured); the marker with a full stock line (Pop 18/18 etc. — the layout reserves ~25 px spare at Pop 0/0, a wider Pop leaves less margin, untested for overflow at 4-digit stocks); `Engine.time_scale` while a save file is being written mid-frame (autosave clock is real, save code has no delta).


## Portrait layout A (2026-12-06, Hermes/DeepSeek): the "Phone layout: Auto / Off" switch and build-plan step 6

### Part A: the off switch (Jamie approved it in docs/portrait_proposal.md, question 3)
- `scripts/settings_store.gd`: `[display] phone_layout = "auto" | "off"`, default **"auto"**, written with the other settings and read back with them; `clean_phone_layout(v)` (like `clean_speed`) accepts only the exact words "auto" / "off" and sends anything else to "auto". A settings file without the line (every file until now) stays "auto", so old files keep working. **No save-file change and no save version change** (the layout is never stored in a save).
- `scripts/phone_layout.gd`: the pure rule takes the switch as a 4th input, `plan(win_px, dpr, touch, enabled := true)`; `enabled = false` returns the off plan (256 x 256, scale 1, no deck numbers) **before** the shape test, so Off beats "upright phone" but changes nothing where the layout was already off.
- `scripts/phone_canvas.gd`: `enabled()` reads it from `main.settings`; the plan is now `PhoneLayout.plan(win.size, dpr, touch, enabled())`. New `refresh()`, called by main when the setting changes, plans again with the same page size (no window change would trigger it), so the switch takes effect **at once, without a restart**. Tests only: `test_dpr` / `test_touch` (headless Godot reports ratio 1.0 and no touch screen).
- `scripts/pause_menu.gd`: a "Phone layout" row right under "Game speed", the same UiKit toggle row as Game speed, Auto <-> Off per click, saved at once, `on_phone_layout_changed` -> `main.set_phone_layout`. **Decision (the brief allowed either): the row is hidden when `WindowSizer.is_web()` is false** (the Windows exe, where the layout can never be on), visible in the web build. Desktop is therefore unchanged, panel height included.
- `scripts/main.gd`: `var phone_canvas` (the node was anonymous before), `set_phone_layout(mode)` (setting + `phone_canvas.refresh()`, nothing else; the menu saves), wired to the menu.
- Survives the switch (checked in the test): the picked building tool (the toolbar's own selection is untouched), an open People panel, the iPhone SE's shop page. The deck is only hidden and shown; it is never rebuilt.

### Part B: build-plan step 6, turning the phone and the browser's bars
- `tests/test_phone_turn.gd` (new), 63 checks: upright (iPhone 13) -> sideways -> upright -> the page 60 css px shorter (bars hiding), with (a) a building tool in hand and the People panel open, (b) the Barracks train row open, (c) the iPhone SE shop on page 2. Each: deck size and the plan's button size, every shown grid button inside the deck, grid rows = what the plan allows, the camera's view/margin and its clamp at the land's edge, and the tool / panel / page / pick still there (and a Melee tap still queues after the turn).
- **Nothing in the step 1-5 code had to be fixed for the turn**: the deck re-reads `toolbar.train_open()` and its page on every refresh, and `apply_phone_layout` re-does the camera and the deck. The tests are the proof (mutation M4 below shows they would catch a lost page).
- **One real bug found and fixed (not a turn bug): the step 1 spike's coloured band covered the deck on a real web page.** `phone_canvas.gd` drew it on a CanvasLayer at layer 50, above main's UI layer (1), and left it visible whenever the plan was on; every deck shot so far called `main.apply_phone_layout` by hand and never ran `phone_canvas`, so nobody had seen it. Now `_band.visible = active and not _deck_exists()` (the deck is built after `phone_canvas` in `main._ready`), and `main._ready` calls `phone_canvas.refresh()` once the deck exists. Test + mutation M5.

### Tests
- Written first and seen RED (parse errors: `plan()` took 3 arguments, no `clean_phone_layout`, then the new API missing), then green.
- `tests/test_phone_layout.gd`: 149 -> **165 checks** (+16): Off on the 4 table phones, the 4th input left out = Auto, Off a no-op on a desktop square.
- `tests/test_phone_switch.gd` (new): **43 checks**. The setting (auto / off / exact word only / junk in code and in the file / an old file without the line), the menu row (under Game speed, cycles and saves, panel still fits 256 px, hidden on a non-web build), and the live switch through `phone_canvas` in a web main: Auto -> Off gives the 256 x 256 canvas, the strip and the toolbar at once; Off -> Auto gives the 256 x 241 deck back; tool, People panel and the SE shop page survive both; the spike band is not over the deck.
- `tests/test_phone_turn.gd` (new): **63 checks** (Part B above).
- Mutation checks (each applied alone, suite run, reverted with `git checkout`):
  - M1 `phone_canvas.enabled()` always true -> test_phone_switch **3 FAIL** ("Off: the canvas plan is off", ...).
  - M2 the rule ignores `enabled` -> test_phone_layout **12 FAIL** ("390x664 x3.0 with the switch Off: off", ...).
  - M3 menu row always visible -> test_phone_switch **1 FAIL** ("the row is hidden on a non-web build").
  - M4 deck sets `page = 0` when hidden -> test_phone_turn **5 FAIL** ("SE upright again: still page 2 (1)", ...).
  - M5 band visible whenever the plan is on -> test_phone_switch **1 FAIL** ("the step 1 coloured band is not drawn over the deck").
- All suites (`tests/test_*.gd`, `test_base` skipped, one at a time headless, own APPDATA): **66 suites, 4626 passed, 0 failed**, every exit 0, **no SCRIPT ERROR line in any log** (`all_out/summary.txt`; the loop includes the two new suites). Against step 5's 4447: +16 phone_layout, +43 phone_switch, +63 phone_turn, and the release merged before this job added test_game_speed 39 and test_carriers 114 -> 132; those account for all of it.
- Desktop unchanged: `tests/menu_shot.gd` with its 4 PNGs run twice on the same code is identical (so the shots are deterministic), and run on the previous commit's `pause_menu.gd` + `main.gd` vs this tree it is **identical too** (menu, settings, dropdown, game) - the new row is hidden on a non-web build, so the Settings page does not move.

### Screenshots (real window, `tests/phone_switch_shot.gd`, all four looked at)
- `screenshots/phone_settings_256.png` + `_3x`: the Windows exe, Settings page, **no Phone layout row**, panel inside 256 x 256.
- `screenshots/phone_settings_497.png` + `_3x`: an upright page (256 x 496 canvas, the web build stood in for with `pretend_web` + `test_dpr` 1 / `test_touch` 1), Settings page with **"Phone layout  Auto"** right under Game speed, panel fully drawn over the dimmed deck.
- `screenshots/phone_settings_off_256.png` + `_3x`: the row pressed -> **"Off"**, canvas back to 256 x 256, the strip and the Shop button back under the map.
- `screenshots/phone_off_256.png` + `_3x`: the same after closing the menu - today's square game with the toolbar, no deck.

### Not verified
- **No web build and no real phone / Playwright in this job** (the branch's own step 7 does that): the row on a real phone browser, touch taps on it, the browser's own device ratio, WebKit/Safari. The live switch was driven in a real 256-px window through `phone_canvas` with the ratio and touch forced (a stand-in, `pretend_web`), not in a browser.
- The SE page check runs on a 256-px-wide 1:1 page (4 columns, 2 grid rows, 6 slots a page - the SE's paged grid) rather than a 375 css px page: with the window wider than the canvas, headless clicks do not line up, so the page check would have tested the click, not the page.
- Sims not re-run (no game rule, balance number, army/tree/carrier or speed code touched). Game speed logic untouched; the new row only sits under it.
- The settings panel at 256 px *in a web browser window* (where the row shows): the Off shot shows it fits with the row, but that window was a real 256-px one, not a browser.
- `phone_switch_shot.gd` has no `.uid` yet (Godot writes it on the next import).

## Portrait layout A (2026-12-06, Hermes/DeepSeek): build-plan step 7, the web build + the phone run, and touch wording

### Part B: the words on a phone (tests/test_phone_text.gd, new, 136 checks)
- `scripts/main.gd`: `touch_ui()` (the phone layout is on **or** the screen is a touch screen) and `town_view_hint()` ("tap Town" / "T for town view"). The status line uses `touch_ui()` for its four wordings: no Keep "Place your Keep (free). 2 fingers scroll.", idle **"Tap a building, then the map"**, Demolish "Demolish: tap buildings (half refund)", selected units "hold to move; ... 2-finger hold queues waypoint". `apply_phone_layout` now calls `_show_selection_status()`, so turning the phone (or the switch) changes the words at once instead of at the next status change.
- The five "Building/Villagers ... : T for town view" messages (main.gd x2, village.gd x3) go through `town_view_hint()`; `scripts/dungeons.gd` gains `queue_hint()` ("Tap Town or Leave" / "T: town  L: leave"), and its "Entered ..." message, its "no soldiers ... right click a cleared cave" message and its two status lines use `touch_ui()`.
- `data/hints.json`: a `touch` text for the four hints that named a key or a click (shop "Tap a building, then the map", people "Tap People to send villagers to work", train "Tap the Barracks to train soldiers", attack "Tap a soldier, then tap an enemy"); every other hint reads the same on both. `scripts/tutorial.gd`: `hint_text(h, touch)` (static) and `text()` return the phone's words when the deck is on.
- Desktop: **every string unchanged** - the test pins all 15 hint texts and the desktop status lines ("1-9 build  X demolish  Q/E army  M map", "Place your Keep (free). Arrows/WASD scroll.", "Demolish: click buildings (half refund)") and the shop button "Shop [B]". `test_tutorial_quests` (which pins "Press B ...", "Press V ...") still passes unchanged. `tests/test_phone_deck_states.gd`: one check now compares the deck's hint with `hint_text(h, true)` (the phone words): 258 passed + 4 failed -> **262 passed, 0 failed**.
- Also asserted: every hint's phone text is at most 10 words; `keys_in()` (the same list as the JS run) finds no key name in any text shown in portrait (status, info lines, queue, both army counts, the hint), with "A"/"I" read as ordinary words.

### Part A: tests/phone_portrait.js (new) - the deck driven by touch on four phones
- Playwright, presets iPhone 13 (390 x 664), iPhone SE (375 x 550), iPhone 14 Pro Max (430 x 740), Pixel 7 (412 x 840) at 3 / 2 / 3 / 2.625 device px per css px, **touch only**. The page-to-game mapping comes from the game's own `phone_canvas` line and from the drawn integer scale, not from the plan's scale (with the switch Off the plan says 1 while the square is still drawn 4x).
- Per phone: canvas 497 / 549 / 443 / 551 at scale 4 / 2 / 5 / 4; the deck is there; every button inside the deck, `plan.button` (36 / 48 / 30 / 32) square and at least 48 css px; 6 / 4 / 7 / 7 columns; the square whole device pixels (one-colour runs along map lines are multiples of the scale, the deck's gold frame exactly the scale thick, the side bands flat). Then: Keep by a map tap; **Farm, House, Storehouse** by deck tap + map tap, each confirmed by a save read back from IndexedDB (candidate tiles spread over the view: a blocked tile keeps the tool and builds nothing); People -> Auto -> close; Quests collapse and open again; Menu -> Save game -> Resume; Cancel -> the idle line; **a tap 1 game px inside all four corners of every deck button** (the deck prints each press; the Menu button is corner-tapped four times with a Resume between, as it is modal), and the save afterwards shows no fall-through built anything; sideways (256 x 256, deck off, toolbar back) and upright again with the tool still in hand; Settings -> "Phone layout" Off (256 x 256 + toolbar, the row says Off) then Auto (deck back); then `tests/fixtures/phone_portrait.json` (new, written by the new `tests/phone_fixture.gd`: Keep, 2 Houses, Farm, Storehouse, Barracks, 400 of each stock) loaded by touch, the Barracks tapped, `Train_0` tapped and the soldier waited for; a screenshot `screenshots/portrait_<phone>.png`; 0 console errors; and **no key name in any of the ~140 texts the deck showed** (part B, in a real browser).
- `scripts/phone_deck.gd` (portrait only, `DEBUG`): prints the layout (every button's canvas rect, disabled ones said so), every button press (its own and any panel's, hooked once) and every status / info / queue / army-count text it shows. A `DebugDump` child with `PROCESS_MODE_ALWAYS` keeps the panel dump (`.uib` / `.uip` lines: the pause menu's Save game, Settings, Back, Resume; the People panel's Auto and x; the quest panel's rect) coming **while the game is paused** - the deck's own `_process` stops there, which is why the first run found no pause-menu buttons at all.

### Tests
- One loop over all `tests/test_*.gd` (`all_out2/summary.txt`): **67 suites, 4758 passed, 4 failed, no SCRIPT ERROR in any log.** All four were `test_phone_deck_states`'s hint checks (they compared the deck's hint with the desktop words); fixed as above and re-run alone: **262 passed, 0 failed**, so the tree's totals are 4762 passed, 0 failed.
- `tests/test_phone_text.gd`: **136 checks**, written first (RED: parse errors, `hint_text` did not exist), now green.
- `tests/phone_portrait.js`, iPhone 13 with the whole flow: **186 checks, PASS**. That is where `screenshots/portrait_iphone_13.png` comes from (looked at: map at the top with the side bands, status "Tap a building, then the map", the grid with its locks, the hint in the info lines, the action row 1 melee / 0 ranged / 2 idle / 3/13 / Cancel / Menu; the hint's last word touches the right edge of the info box - cosmetic).
- **The four-phone run is not green yet.** With the last crispness measurement in place iPhone 13 was 186 pass / 1 fail and iPhone SE 119 pass / 1 fail (both only "the square is whole device pixels"), and the run had not reached the Pro Max and Pixel 7 when the session ran out of time. The crispness check has since been rewritten (it stepped in game px instead of device px; it now steps in device px between game px 96 and 250, samples a row/column only along an axis that is a whole number of device px, and takes the longest gold run near the map's edge for the frame) and **has not been re-run**. Earlier failures it is meant to fix: the Pro Max and Pixel 7 frame read one device px thin, and the Pixel 7's fractional 2.625 ratio resamples the screenshot horizontally.
- **Desktop unchanged (screenshots):** the old code (HEAD 22c6687, in a throwaway worktree `.head_tree`) run twice through `run_shots.sh` gives 158 PNGs, **25 of which differ between the two runs of the same code** (walkers, growth, the HUD's hover). This tree: 162 PNGs (the 4 extra are the new `portrait_*.png`); **all but one are identical to an old run or inside that 25-image noise set**; `res/village_camp.png` differs where the two old runs agreed - not explained (map area, likely a walker's frame), said plainly rather than claimed pixel-identical.

### Not verified
- The four-phone phone run all green (see above): the Pro Max and Pixel 7 flows, the rewritten crispness check, and the Settings Off/Auto step on those two phones.
- The iPhone SE's paged grid: the corner sweep skips the disabled `<` button (a disabled button cannot be pressed), and the rotation test picks whichever building button is on the page shown rather than the Farm.
- A real iPhone with Firefox/WebKit (step 9), and the browser's own bars hiding and showing (step 6 covered the sideways turn and a shorter page headlessly).
- Sims not re-run: no game rule, balance number, army/tree/carrier or speed code was touched.

### Step 7 follow-up (2026-12-06, Hermes/DeepSeek): the phone run green on all four phones, opt-in logging, the info lines' margin

**1. The console dump is opt-in (`scripts/phone_deck.gd`).** `const DEBUG := true` is gone: `debug` is decided once per deck by the pure rule `PhoneDeck.wants_debug(search, args)` - the web page's `?phone_debug=1`, or `--phone-debug` in `OS.get_cmdline_user_args()`. The page's query string is read with `JavaScriptBridge.eval("location.search")` only in a web build (`OS.has_feature("web")`), and only when a deck is built. `DebugDump` (the node that keeps the panel dump coming while the game is paused) is created **only when the dump is on**; `_dbg_ui()` returns at once and walks no Controls; `_dbg()` writes nothing (`debug_lines` stays 0, a counter the test reads). A static `forced` (like `Village.forced`) lets a test force either way.
- `tests/test_phone_debug.gd` (new, written first, seen RED: `wants_debug()` did not exist): **18 checks** - the rule (nothing / another query / `phone_debug=0` / `phone_debug=1` / in the middle of a query string / `--phone-debug` / another argument), a player's deck (no debug, no `DebugDump` node, `walking_ui()` false, `_dbg()` writes nothing, `_dbg_ui()` returns false), and forced on (debug, the node with `PROCESS_MODE_ALWAYS`, the line written, the walk on).
- `tests/phone_portrait.js` opens `index.html?phone_debug=1`.

**2. Four phones, every check (`tests/phone_portrait.js`).** Two faults were **mine, in the measurement, not the layout**:
- the crispness window truncated the first and the last colour run of every line, so a run cut by the window's edge was called odd - always exactly 2 per column on the Pro Max (scale 5) at game y 97 and 250. Only runs that both begin **and** end inside the window count now.
- the page size was checked against the game's 2-decimal dpr (`dpr=2.62`) instead of the browser's `window.devicePixelRatio` (2.625), which flagged the Pixel 7's 1081 x 2205 page and left it with no axis to sample. It uses the browser's ratio now.

Final run, one go, `shots_portrait/run_v4.txt`:

| Phone | Checks | Result |
|---|---|---|
| iPhone 13 (390 x 664, x3, canvas 256 x 497, scale 4) | 188 | **PASS** |
| iPhone SE (375 x 550, x2, 256 x 549, scale 2) | 177 | **PASS** |
| iPhone 14 Pro Max (430 x 740, x3, 256 x 443, scale 5) | 188 | **PASS** |
| Pixel 7 (412 x 840, x2.625, 256 x 551, scale 4) | 188 | **PASS** |
| **total** | **741** | **PASS (741 passed, 0 failed)**, exit 0 |

The SE has 11 fewer checks because its grid pages: the corner sweep skips the disabled `<` on page 0 (a disabled button cannot be pressed) and there is no Farm on the page shown at the turn.

**3. Screenshots, all four looked at** (`screenshots/portrait_<phone>.png`, full page, device px):
- `portrait_iphone_13.png`: the square map with the side bands (village: Keep, 2 Houses, Farm, Storehouse, Barracks, quest banner, minimap), the deck's status "Tap a building, then the map", the 6 x 3 grid with its locks, the hint in the info lines, the action row 1 / 0 / 2 idle / 3/13 / Cancel / Menu.
- `portrait_iphone_se.png`: same, at 1:1 - the 4 x 2 paged grid with `<` `>` in the last two slots, the six actions in two rows of three.
- `portrait_iphone_14_pro_max.png`: same at scale 5, the square filling the width (no bands), 7 columns in 3 rows.
- `portrait_pixel_7.png`: same at scale 4 on the taller page, 7 columns in 3 rows, a taller gap under the info lines.
- In all four the hint "Woodcutters chop trees, then plant new ones" now ends well inside the right edge (see 4).

**4. The info lines' margin.** `PhoneDeck.INFO_INSET := 2`: the info box is `PAD + 2` from each side and `BASE - 2 * PAD - 4` wide (240 px instead of 244), so a word wraps before the deck's edge. `tests/test_phone_deck_states.gd` pins the 240 x 24 box (262 passed, 0 failed); the screenshot shows the hint clear of the edge.

**5. `res/village_camp.png` - NOT settled.** The task asks for the old code twice more and this code twice more, which needs four real-window runs of all nine shot scripts (about 20 minutes). The run budget ran out before them, so this is still open: the last comparison had 25 of 158 images differing between two runs of the *same* old code, and `res/village_camp.png` was the one image outside that noise set that differed. `task5_shots.sh` (committed) does exactly the four runs asked for - `.head2` worktree at 22c6687 (`shots_oldA`, `shots_oldB`), this tree (`shots_newA`, `shots_newB`) - so it is one command away.

**6. Ports.** Everything was served on 127.0.0.1:8766 only; the `python -m http.server 8766` was stopped at the end. 8765 (Jamie's bot) was never touched.

**7. All suites, one loop**, `all_out3/summary.txt`: **68 suites, 4780 passed, 0 failed**, every exit 0, **no SCRIPT ERROR line in any log** (the new `test_phone_debug` is in the loop; `test_phone_deck_states` 262, `test_phone_text` 136, `test_phone_debug` 18).

- Orchestrator check (2026-12-06): `res/village_camp.png` is run-to-run noise, not a change. The kept shot runs give four different images; two runs of the same step 5 code (`shots_step5` vs `shots_step5b`) already differ (MD5 9EC9D77148 vs 6062DFF534). `task5_shots.sh` (a throwaway script for that check) removed.

## Release check after the portrait merge (2026-12-06)

Branch `claude/codemap-09bbb4` with everything merged (trees, carrying, villagers, archers, soldier levels, desire banner, UI info, carry-doors, faster opening, game speed, portrait layout A steps 0-7 + the Auto/Off switch). Not pushed.
- All suites: 68 suites, 4780 passed, 0 failed, no SCRIPT ERROR.
- Sims: balance plain 4:05, --village 2:24, --village --latch 2:24; impress plain / --latch / --pure first level 6:05; raid, north_raid, map (20 maps), dungeon, grow: PASS.
- Phone run (tests/phone_portrait.js, web build, Playwright): 4 phones, 741 passed, 0 failed (on portrait-a before the merge; the merge was fast-forward content-wise).
- Not verified: Jamie's real iPhone (portrait step 9, needs https), a hand play-through, x3 speed late-game performance.
- Before any web export for a deploy: delete the untracked scratch folders in a job worktree (`shots_*`, `*_out`) because `all_resources` packs them (the job saw a 17 MB .pck).
## Vercel preview for Jamie's iPhone (2026-12-06, Jamie: "Vercel preview link")
- Web export of af30775 (index.pck 1,388,112 bytes); `tests/phone_portrait.js` on that exact build: 4 phones, 741 passed, 0 failed, 0 console errors.
- Site repo branch `preview/portrait` (commit f4dfcae, from site main 3755c93; only `public/game/` changed), pushed. Site `main` and the live site are untouched. Vercel: "Deployment has completed" (deployment 8wpzuYfVVaxdX7n8XWpADLZMrZtV); its address is shown in Jamie's Vercel dashboard (the branch alias is longer than 63 characters, so Vercel shortens it).
- Next: Jamie plays 5 minutes on the iPhone (portrait step 9 checklist). Merging into the site's main = the live site, only on Jamie's yes.

## Start screen (2026-12-06)

Jamie: "add start game button which loads into a random 1 of the 20 maps, before anything else". A launch page now comes up before any map is played (exe and web), with **Start game**, **Load game**, **Load autosave**, **Settings** and **Exit** (desktop only).

**What changed**
- `scripts/start_screen.gd` (new): the page. Title "Corner Kingdoms" in gold, the pause menu's frame/buttons (`pause_menu.make_button` + UiKit), `get_tree().paused = true` while it shows, `mouse_filter = STOP` over the whole canvas (every tap is the page's), its own `CanvasLayer` at layer 9 (PROCESS_MODE_ALWAYS) under the pause menu's layer 10.
- `scripts/main.gd`: after `_ready` has built everything, `if get_tree().current_scene == self and not StartScreenScript.started_session: show_start_screen()`. `show_start_screen()` wires the page to `new_game`, `load_game`, `SaveGame.exists`, `exit_game`, `open_menu_settings`; it also sets `phone_canvas.process_mode = ALWAYS` so a phone page that turns while the start screen is up still gets its 256 x N canvas. `new_game()` and `load_game()` set `StartScreenScript.started_session = true` (they reload the scene, and the reloaded Main must go straight into the game). `apply_phone_layout()` forwards the plan to the page.
- `scripts/pause_menu.gd`: `open_settings_from_start()` (the Settings page alone, game paused), `start_back` hook and `_settings_back()`; Back and Esc on the Settings page return to the start screen while the hook is set, else the menu page as before. `close()` clears the hook.

**Decisions**
- **The switch** is `get_tree().current_scene == self`, checked in `_ready` (verified: the engine has `current_scene` set before `_ready` runs — probed with a print on a plain `godot --path .` launch: `PROBE current_scene=Main:<Node2D#...> self=Main:<Node2D#...>`), plus the static `started_session` flag so New game / Load never show it again. Tests and sims call `new_main()`, which adds main.tscn with `current_scene` null, so they never see the page.
  - The test cannot *assign* `current_scene` before `add_child` (Godot refuses: `p_scene->get_parent() != root`), so `tests/test_start_screen.gd` launches the engine's own way: `change_scene_to_file("res://scenes/main.tscn")` — the same `_change_scene` the engine uses for the first scene and for new_game / load_game.
- **Random map**: `start_screen.random_map()` = `MapCatalog.ids()[randi() % ids.size()]` (all 20); Start game calls `main.new_game(id)`, i.e. `MapCatalog.pending_new` + a scene reload — the pause menu's New game path (`press_new_start`). No data file touched.
- **Load is one click** here (the pause menu asks twice because a game in progress would be lost; at launch there is none). A refused/broken file stays on the page and shows the reason.
- **Exit** is hidden when `WindowSizer.is_web()`, like the pause menu.
- **World stopped**: `get_tree().paused`, so no raids, no clock, no autosave, no play time (checked: play_time and wood are unchanged over 30 frames). The toolbar and the portrait deck are behind the page and get no clicks (checked: a click on the toolbar strip and on the map changes nothing).
- **Phones**: in the portrait layout the buttons are `max(20, plan.button)` tall — `plan.button` is already the deck's ">= 48 css px" number — 152 wide, with 12 game px text (the 4 test phones: 48.0 / 48.0 / 50.0 / 48.8 css px tall, 16.0 / 12.0 / 20.0 / 18.3 css px text). Desktop keeps the pause menu's 72 x 13 and 8 px.
- The page prints `start_screen: start <x> <y> <w> <h>` (canvas px) once per open; the two old phone scripts (`phone_grow.js`, `phone_yard.js`) tap that spot, since they have no debug dump.

**Tests (written first, seen failing: the suite did not parse, and the first working build failed 5 checks with `current_scene` assigned after `add_child`)**
- `tests/test_start_screen.gd`: **127 passed, 0 failed** (exit 0). Covers: a suite's Main gets no page; the engine's scene gets it, paused, with the right title/buttons/Load states/Exit; play time and stock frozen; Start game → a catalog id, 20 ids, 50 draws cover >= 5 maps, the callable is `main.new_game`; Load buttons follow the files (manual writes then autosave, both pressed, a broken load stays); Settings → the pause menu's page, Back and Esc both return, still paused; Exit calls the exit hook; no clicks through to the toolbar or the map; portrait sizes on the 4 phones of `test_phone_layout.gd` (>= 48 css px, text >= 10 css px, text fits, panel inside 256 x N, title fits); no Exit in a browser (`WindowSizer.pretend_web`); and after `new_game("meadow")` and a `load_game`, the reloaded Main has no page, is unpaused, and is on the right map / the loaded save.
- `tests/start_shot.gd` (new): real-window screenshots `screenshots/start_desktop.png` (256 x 256) and `screenshots/start_portrait.png` (256 x 497, the iPhone 13 canvas). **Looked at both**: gold title, five buttons in the gold frame, greyed Load buttons, the dimmed game behind (stock bar, minimap, "Place your Keep (free)" status); the portrait one sits in the middle of the 256 x 497 canvas with 36 px buttons and 12 px text, the deck dimmed below. No text cut off.
- A plain `godot --path .` launch (real window, not headless) prints `start_screen: start 92 89 72 16` and "map: Green Meadow": the page is up before anything is played.

**All suites**: 69 suites, **4907 passed, 0 failed**, every exit 0, no FAIL / SCRIPT ERROR line. (The loop does 68 suites = 4892 passed; `test_live_production` hung in the loop after 8 min with no CPU use and was killed, then run alone: 15 passed, 0 failed, exit 0 in 61 s. Nothing in it touches the start screen, which a suite never gets.) Before this branch: 68 suites, 4780 passed; 4780 + 127 = 4907.

**Sims**: `balance_sim -- --village`: Mossy Hollow CLEARED at 2:24, paid 30S 20G, 1 of 6 lost, PASS. `impress_sim`: first level at 6:05, Imp 75.1 at 12:00, PASS. Both are the documented "Release check" numbers on this branch's base (2:24 / 6:05); the sims never build a Main, and no game rule, data number, tree/carrier/army file, `grid_view.gd` or `touch_input.gd` was touched.

**Phone run** (`tests/phone_portrait.js`, fresh web export of this branch: `index.pck` 1,394,600 bytes, served on 127.0.0.1:8766, server stopped after):
- **4 phones: 633 passed, 0 failed, 0 console errors**, PASS (iPhone 13 161, SE 150, Pro Max 161, Pixel 7 161). The old portrait run had 188 per phone: the count is run-dependent (the same Pro Max gives 181 checks when run alone and 161 in the 4-phone run — some checks are per tap attempt and the deck's corner sweep covers 22 buttons); every section of the run's header ran and passed (Start game, Keep, Farm/House/Storehouse, People, Quests, Menu/Save/Resume/Cancel, the corner sweep 22 of 22, sideways, Phone layout Off/Auto, the fixture save + Barracks train row, the screenshot, no key names in 166 texts). Not diffed label by label against the old run.
- `openGame()` now taps **Start game** first (from the deck's debug dump) and waits for the reloaded map's deck. The Keep tap had to change: Start game picks a random map, so the old fixed Meadow tile (120,90) can be a lake or a cliff — the run now taps the tile the camera starts on (136,136) and then its neighbours until the deck drops `Type_keep`.

**Not verified**: Jamie's real Windows exe window (I could not put a window grab around the borderless 256 x 256 window: `MainWindowHandle` is 0 for it; the launch itself was run and printed the page), a hand play-through on a phone, `phone_grow.js` / `phone_yard.js` (updated to tap Start game from the console line, **not run**: they were already stale — they pin save version 9 and the square layout's fixed tap coordinates, both older than this branch), and the ~27-checks-per-phone difference in the phone run (above).
## Camera zoom (2026-12-06)

Branch `camera-zoom`. Jamie: "zoom in and zoom out with scroll wheel to change how much you can see on camera in game". Wheel over the map steps 0.5x / 1x / 2x, towards the point under the mouse; a two-finger pinch does the same on touch. Tests first: `tests/test_camera_zoom.gd` was written and run before the code existed (30 passed / 9 failed: minimap rect, wheel-over-toolbar guard, pinch, plus first-draft mistakes in the suite itself) and now passes 41/41.

**Decisions**
- Steps in `data/camera.json` (`steps` [0.5, 1.0, 2.0], `default` 1.0, `pinch` 0.25 = the finger-distance change that steps once); `camera_rig.load_steps()` falls back to the built-in 0.5 / 1 / 2 if the file is missing or broken.
- Screen = (world - cam) * zoom (Camera2D `ANCHOR_MODE_FIXED_TOP_LEFT` + `zoom`): `cam` stays whole world pixels, one step per wheel notch. Visible world = `view_size / zoom` -> `camera.visible_world()`, now used by min_cam/max_cam, jump_to (minimap tap), key and edge scrolling (SPEED is screen px: the land moves the same on screen at every zoom), middle-drag, touch pan, the minimap `view_rect()`, camps' asleep-wake rect and the sfx offscreen distance.
- Clicks, the placement ghost and the selection box needed no coordinate change: grid_view / dungeon_view already convert through make_input_local() / get_global_transform_with_canvas(), which include the camera zoom. The suite proves it at 0.5x and 2x (hover tile + Keep/House placed by clicking).
- Selection box outline: 1 SCREEN px wide at 0.5x (army._draw asks the viewport camera), 1 world px otherwise.
- Zoom is remembered in settings.cfg `[game] zoom` (0.25..4; the camera snaps the nearest step of data/camera.json) and saved on each step, NOT in the save file: no save version change, no migration.
- The wheel over UI does not zoom and does nothing else either (the wheel did nothing over UI before): main sets `camera.ui_guard = _over_ui_for_zoom` (pause menu, the viewed world's blockers: toolbar, stock bar, HUD/minimap, panels, deck shield).
- Float text (`main._float_impress`) is counter-scaled by 1/zoom so "+0.8 Imp" keeps its 8 px letters; it is the only world-space text. The desire banner's flag is a map object and zooms with the land like buildings; its panel lives on the UI CanvasLayer and never zoomed.
- Not touched: CLICK_SLOP / _finish_box / the long press (orchestrator's tap fix), game rules, balance numbers, start screen. main.gd edits are 4 small local ones.

**Performance** (real window, NVIDIA GTX 1050 Ti, 120 x 100 land, 285 buildings, 316 trees, 50 soldiers; 240 frames per zoom while panning one tile a frame; `tests/zoom_perf.gd --level=3 --city=300`, vsync off)

| zoom | avg | p95 | max | drawn world |
|---|---|---|---|---|
| 1x | 4.68 ms | 6.32 ms | 7.85 ms | 256 x 208 |
| 0.5x | 6.68 ms | 8.90 ms | 11.53 ms | 512 x 416 |
| 2x | 3.54 ms | 4.81 ms | 7.37 ms | 128 x 104 |

Zooming out draws 4x the area for +2 ms a frame on that map: terrain and trees are CanvasItem chunks, so the renderer culls them against the zoomed visible rect. The explicit rects (camps' doze, sfx distance) now use visible_world() too.

**Tests**
- New `tests/test_camera_zoom.gd` 41/41: wheel steps 1 -> 0.5 -> 0.5 (clamped) -> 1 -> 2 -> 2 (clamped); the world point under the mouse stays put at 2x / 0.5x / 1x; the Keep is placed at 0.5x and a House at 2x by clicking a window point; a 110 px screen drag draws a 220 world px selection box at 0.5x and selects the soldiers in it; land-edge clamp at each zoom, and zooming out at a far corner pulls the view back inside; key and edge scrolling 160 screen px/s and a 10 px middle-drag = 20 world px at 0.5x; minimap view rect 32 x 26 tiles at 0.5x, 8 x 7 at 2x; wheel over toolbar, minimap and with the pause menu open does not zoom (and does again once it closes); toolbar / stock bar / minimap rects and scale unchanged at every zoom; pinch out > 25% -> 2x, pan with the distance kept does not step, pinch in -> 1x; portrait layout: map ends at row 256 and the 256 x 256 map area shows 512 x 512 world px at 0.5x, hover lands on tile (12, 31); settings.cfg `[game] zoom` round-trip; switching to a dungeon keeps the zoom and a 0.5x click selects the soldier on the clicked dungeon tile.
- All suites (one loop): 69 suites, 4821 passed, 0 failed. Before: 68 suites, 4780 passed, 0 failed. Only `test_camera_zoom` is new; every other suite's count is identical (test_camera 44, test_touch 20, test_settings 19, test_phone_map_area 32, test_phone_deck_states 262, test_dungeon 155, test_desire_banner 113, test_trees 114, test_walkers 14, ...). Exit-time "resources still in use" warnings come and go as before (audio thread).
- Sims, before -> after, identical tables: balance PASS, dungeon PASS, grow PASS (2:28 / 3:16 / 9:25 / 13:46 / 27:39 / 37:00 in both runs), impress PASS (first level 6:05), map PASS (20 maps), north_raid PASS, raid PASS. Only grow_sim's machine-speed line moved (1333 -> 264 us/tick on land 0), which is other jobs' CPU load, not the code: sims never step the camera.
- Screenshots `screenshots/zoom_05x.png`, `zoom_1x.png`, `zoom_2x.png` (`tests/zoom_shot.gd`), looked at: 0.5x shows small buildings, wide land, normal-size toolbar / stock bar / minimap with its big view rectangle; 1x is today's view; 2x shows chunky, sharp pixels with the UI unchanged. No blur, gaps or misalignment. The script prints the world point under the mouse at each zoom: (392, 328) at all three.

**NOT verified**: the web build (perf and the Playwright run; tools/web_perf needs a web export) - the numbers above are native; Jamie's real iPhone pinch (needs the https preview); a hand play-through. At 0.5x a whole world pixel is half a screen pixel, so with nearest filtering a tile can be 7 or 8 px wide (seen in the screenshot, judged acceptable for "as clean as possible").

## Merges and checks after the start screen and zoom (2026-12-06)
- Merged `start-screen` and `camera-zoom` into claude/codemap-09bbb4. All 72 suites: 4972 passed, 0 failed.
- Web export + 4-phone run on the merged build: 708 of 709, 0 console errors. The one miss is the iPhone 13
  wobbly Barracks tap, which misses about 1 run in 5 in Chromium's touch emulation (5 of 5 and 4 of 5 in reruns;
  the headless finger test passes every time). The test now prints the console tail and a plain-tap retry on a miss.
- Soldier Pop (Jamie: "when soldiers die the pop doesnt reduce"): not reproduced. tests/test_soldier_pop.gd: town
  deaths and a dungeon wipe both give the Pop back. Two things that look like it: a Barracks queue paused by "no Food"
  keeps its Pop reserved; with Food to spare, new villagers fill the freed places. Waiting for Jamie's details.
- Vercel preview branch `preview/portrait` updated with this build (site main / the live site untouched).
## Archers on walls are safe until the wall breaks (2026-12-06)

Jamie: "make it so that enemies have to hit walls before killing archers". Branch `wall-archers-safe`, commits f4799e5 + f661f69.

**Rule as built.** A player unit standing on a tile that holds a standing wall-type building (`wall`, `stone_wall`, `gate`) cannot be damaged or targeted by enemies while that section stands. This is `army.shelter_of(u)` (a building id, or `GridModel.NO_BUILDING` on open ground): the tile under the unit decides, not `holds_wall`, so a melee soldier resting on a section is safe too. Gate tiles count: a Gate is a wall section (`"wall": true`), so a unit in the gateway is behind the gate. `walls_enabled` is false in dungeon armies, so dungeon enemies are unchanged.

**Four places it is enforced** (`scripts/army.gd`):
1. `damage()` - every enemy hit (melee, arrow, cleave/windup) on a sheltered player unit is redirected to the section under it (`_hit_building`), so it takes the same damage the soldier would have. Friendly fire (`src.side == "player"`) and `src`-less damage are untouched.
2. `_nearest_foe()` - an enemy scanning for targets skips sheltered player units.
3. `_nearest_sheltered()` + `_siege_wall()` - new helpers: walk to the wall under such a soldier and hit it; melee closes in, ranged stops at its own `range` and `_attack_building` fires a projectile with `bld` (the existing raider machinery). If no free approach tile and no path (`building_approach_tile` / `path_for` fail), `_siege_wall` returns false and the caller picks another target as before, so nothing waits forever.
4. Hooks: `_think_enemy` (cave enemies: a ground target in scan range keeps priority, otherwise siege; an attack order on a unit that climbs onto a wall is dropped), `_think_camp` (hostile camp guards, leashed to their camp), `_think_raider` (a soldier who climbs a wall ends the "attack" order; a raider within `raid_notice + aggro` tiles of a sheltered soldier re-points `u.raid` at that section and keeps its real target in `raid_main` - the existing "break the wall first" mechanism, so when the section falls the raider walks on and the soldier is a normal target).

**Numbers:** none added, no retune. An enemy's hit on a wall is its normal damage. `data/*.json` unchanged. Save format unchanged (the shelter is derived from the grid + the unit's tile; no new saved field, version not bumped); a save made mid-siege reloads with the soldier on its section (test 7).

**Performance:** `step()` sets `army._shelter_any` once per tick (is anyone on a wall?); while false, `_nearest_sheltered` and the `_nearest_foe` skip return at once. grow_sim's speed line: before 206 us/tick (48x40) / 650 (168x140); first version without the flag 433 / 1140; with the flag 293 / 1021. Single samples, same machine, so the remaining ~90/370 us may be noise; not measured repeatedly.

**Tests.** New `tests/test_wall_archers_safe.gd` (20 checks, 0 failed) on a bare 16x12 GridModel + real `army.gd` + `building_hp.gd`: melee enemy next to a wall-top archer (archer 8/8, wall 35 -> less), ranged enemy (same, shots land on the wall), a direct `damage()` hit (archer untouched, wall -3), the section destroyed (`_hit_building` 1000) -> soldier on the ground where the section stood and is hit for 2, a soldier on open ground hit as before, a solid 3x3 wall block with the archer on the middle section -> the enemy targets the ground soldier and hits it (never stalls), save/load mid-siege keeps the soldier on its section and the wall still takes hits.
RED on the old code (`army.gd` at a0ef629): 7 FAIL lines then the suite hung (old code kept running the wall-block case until the 300 s tool timeout; this is a hang of the *test harness on old code*, not of the new code):
`FAIL: melee enemy next to the wall: the archer takes 0 damage (0/8)`, `the wall's HP goes down (35/35)`, `ranged enemy: the archer takes 0 damage (0/8)`, `ranged enemy: the wall's HP goes down (35/35)`, `the shots really land on the wall (35 HP left)`, `a direct enemy hit costs the archer nothing`, `the same hit lands on the wall section (35 -> 35)`.
All suites, one loop, branch head f4799e5: **69 suites, 4800 passed, 0 failed**, every exit 0, no SCRIPT ERROR. After the follow-up `_shelter_any` commit (f661f69) `test_army`, `test_walls`, `test_wall_hold`, `test_wall_stuck`, `test_raids`, `test_finish_walls`, `test_neutral_camps`, `test_auto_defend`, `test_dungeon`, `test_wall_archers_safe` were re-run: all pass. The other 59 suites were not re-run after that commit (the flag only gates a search that no other suite reaches).

**Sims, before (a0ef629) vs after (f4799e5), byte-compared (banner lines ignored):** balance plain/--village/--village --latch, impress plain/--latch/--pure, raid, north_raid, map (20 maps), dungeon, grow - **all identical, all PASS**. raid_sim: 3 raiders, first hit 19.9 s, house lowest 36/40, 4 HP total damage, raiders killed 3, soldiers lost 1. north_raid_sim: 4 raids (240/378/516/642 s), 14 raiders killed, 0 soldiers lost, 10 -> 10 buildings, Keep lowest 142. grow_sim: lands 0-5 PASS with the same times and losses. Reason: no sim builds a wall and no sim unit stands on one, so the new rule never fires there - the sims do not exercise it, only the new suite does.

**NOT verified:** a hand play-through of a real raid against a walled town (does a raider that is being shot by three archers pick the right section and does the town hold?); raiders that switch from a distant building raid to a wall section and back when it falls (unit tests cover the mechanism, not a whole raid); the same for hostile camp guards (their walls case has no test - `_think_camp` calls `_siege_wall` but no suite puts a wall next to a hostile camp); the phone/web build.

## Slow after the first expansion: draw calls (2026-12-06, branch perf/terrain-atlas)
- Jamie: "starts to chunder after the first expansion" (Firefox, Vercel and the local test).
- tests/perf_probe.gd (village, 120 buildings, 40 villagers; real game loop): headless the frame cost is flat from
  land 0 to 3 (7.6 ms), so the rules do not grow with the land. In a real window: **1458 draw calls a frame**, and the
  terrain layer made 1223 of them: five grass tiles picked by hash = a texture change almost every tile = ~200 calls per
  16x16 chunk. Forest map: 1193 at land 0 -> 1702 after the first growth; 0.5x zoom: 2464. Every WebGL call goes through
  JavaScript, so Firefox pays for each.
- Fix: terrain_view.gd packs every ground / water / shore / rock / decor tile into one atlas (1 px extruded border,
  a white block for the grid lines and rock edges); the tiles are AtlasTextures into it. Draw calls 1461 -> 230
  (meadow, land 1), 2464 -> 242 (forest, land 1, 0.5x); native frame 4.75 -> 2.53 ms.
- Same pixels: zoom_shot 0.5x / 1x / 2x and biome_shot (11 biomes) compared pixel by pixel with the old code: 0 pixels
  differ. All 73 suites: 4992 passed, 0 failed.
- Left: ~180 calls from grid_view (buildings, trees, villagers: one texture each) and ~40 from the UI.

## Merge of all feature branches to main + 15 min playtest at x3 (2026-12-06)
- `claude/codemap-09bbb4` (105 commits) merged into `main` (only PROGRESS.md conflicted; both sides kept). Not merged on purpose: `storehouse-sizes` (mockup), the older competing tech tree and `expanding-world` on origin. `ck_gfx` has uncommitted Norse art drafts and an older zoom: left as it was.
- All 73 suites on the merge: 4992 passed, 0 failed. Not pushed to origin.
- Scripted playtest of the real game with mouse and key events at x3, map glacier_teeth, recorded with Godot's movie writer: 71 checks, 70 passed. It used test cheats (resource top-ups, spawned soldiers and raiders) to reach every feature in 15 minutes.
- **BUG (open): an attack order on an unreachable enemy freezes the soldiers and the game.** On glacier_teeth a door at (40,10) closes off cave `berg`. Right-click an enemy behind it with 13 soldiers: none move, `army.step` goes from 0.6 to 383 ms (0 of 13 moving). With the door broken first: 13 of 13 move, 18.6 ms. Likely cause: `army._engage` re-plans whenever `u.path.is_empty()`, so a failed route is searched again every tick, ignoring `REPATH`.
- Balance note: with no soldiers, the first north raid (3 raiders, about 4 game minutes in) took the Keep from 140 HP to destroyed in about 30 game seconds (10 s at x3).
- Not covered: portrait phone layout, web build, achievements page, real frame rate on screen (the recording runs at a fixed frame rate).

## Fix: attack order on an unreachable enemy re-ran A* every tick (2026-12-07)

Jamie: "fix the target freeze". The open bug from the merge playtest (`army._engage` re-planned whenever `u.path.is_empty()`).

**Cause.** `_engage`, `_think_raider`, `_siege_wall` and the mage step-back all used
`u.repath -= delta; if u.path.is_empty() or u.repath <= 0.0:` -> a route that failed or came back
short leaves `u.path` empty, so the condition was true every tick and the search ran per frame,
ignoring `REPATH`. `_set_goal` now records the outcome in `u.no_path`, and `_search_due(u, delta)`
only blocks the immediate search when the last attempt failed; a path that merely ran out
(arrival, chase) still re-plans at once, so chasing behaves as before. `_think_camp_raider` already
had this throttle and is unchanged.

**Instrumentation (kept):** `army.path_searches` counts route searches (`path_for` + `_hybrid_route`),
so a perf test can assert the count instead of timing.

**Test first, RED then GREEN.** `tests/test_attack_unreachable.gd`: a melee soldier ordered onto an
enemy behind a full column of water (free ground either side, no route).
- Before the fix: **120 path searches in 2.0 s** (one per tick) - FAIL.
- After: **5 searches in 2.0 s** (REPATH 0.4), the soldier stays at the closest tile, the sealed
  enemy is untouched, a fresh order after the failure is obeyed at once, and a reachable enemy is
  still closed on and hit. 8 passed, 0 failed.

**Suites re-run (all green):** army 73, walls 48, wall_stuck 31, wall_hold 22, wall_archers_safe 20,
raids 42, auto_defend 11, dungeon 155, neutral_camps 57, big_map 124, attack_unreachable 8 =
**591 checks, 0 failed**. Full 73-suite loop NOT re-run.

**Not verified:** the glacier_teeth repro by hand (the suite is a rig, not that map); enemy raids
against a sealed town (their path is the same `_search_due`, but no suite seals a building);
step time in ms (the test counts searches, not microseconds).

**Environment note:** this clone's `.godot/global_script_class_cache.cfg` was stale (no `GameSpeed`),
which made every Main-based suite fail to compile / hang. Fixed with
`godot --headless --path . --import`. Unrelated to the code change.

## Flag armies (2026-12-07, Hermes/DeepSeek, branch `flag-armies`)

Armies in the style of Black & White 2, per HERMES_BRIEF.md: a flag pulled out of a Barracks, sized by dragging a ring, selected from the world flag or its corner copy; no soldier ever selected or ordered alone. Steps 1-2 (movement speed + the glacier_teeth freeze) come first.

### Baseline, measured before any change (probes, headless, this machine)

`tests/probe_move_cost.gd` (meadow, `Village.forced = 1`), one move order:

| map | 6 soldiers | 20 soldiers | step while walking (20) |
|---|---|---|---|
| level 0, 48x40 | 169.0 ms | 647.7 ms | 0.1 ms avg |
| level 2, 96x80 | 449.9 ms | 1531.9 ms | 0.4 ms avg |
| level 5, 168x140 | 522.6 ms | **1741.6 ms** | 0.7 ms avg |

(village off in the real game; "nobody ordered" 0.0 / 0.2 / 0.6 ms per step. The brief quoted 161 / 526 / 1468 ms on its machine - same shape, this PC is slower.)

`tests/probe_unreachable.gd` (13 soldiers, attack order):

- glacier_teeth cave `berg` (enemy at (41,4), door at (40,10)): idle 0.5 ms/step -> **431.0 ms/step**, **0 of 13 soldiers moving** (the freeze).
- glacier_teeth cave `fang` (enemy at (3,36)): 0.4 -> 1.4 ms/step, 8 of 13 moving (fine).
- meadow `hollow`: 0.2 -> 20.6 ms/step, 13 of 13 moving; `pit`: 0.4 -> 22.3 ms/step (the per-tick chase re-plan cost, not a freeze); `den`: 0.4 -> 0.6 ms.

### Decisions so far
- Probes are tracked (tests/probe_move_cost.gd, tests/probe_unreachable.gd) so the numbers can be re-run; they are not suites (no test_ prefix).

### Step 1: AStarGrid2D for ordinary ground routes (done)
- `army.gd _set_goal` now asks the ground AStarGrid2D first (`path_for`, 0.02 ms) and keeps `_hybrid_route` for: goals on a wall, ground goals the ground grid cannot reach, and ground goals where a standing wall section lies on the straight line between soldier and goal (`_wall_on_line`). A climb route is only taken when it is shorter than the ground one, so a lake's detour never gets longer. `walls_present()` (cached on `model.buildings_revision`) skips the climb search entirely in a town with no walls.
- Timings after (same probe, same machine): 20 soldiers, 48x40 **647.7 -> 0.8 ms**; 96x80 **1531.9 -> 0.6 ms**; 168x140 **1741.6 -> 0.8 ms** (6 soldiers: 169 / 449.9 / 522.6 -> 0.2 / 0.2 / 0.3 ms). Walking steps unchanged (worst 1.3 ms).
- Wall shortcut kept: `tests/test_army_route.gd` walls off a rock column so the ground way is 14 tiles and the climb is 5; the route climbs (elevated steps > 0), is shorter, and the soldier really walks over and arrives.

### Step 2: the unreachable-target freeze (done)
- `_engage` now re-plans only when the path is empty (arrived / never had one) or REPATH (0.4 s) has run out; a route that fails outright sets `REPATH_FAILED` (2 s) before it is searched again. `can_reach()` (ground route complete, or a climb for a wall) answers "is this possible at all"; `order_attack` checks it once per order (`_any_can_reach`) and emits the new `order_blocked(text)` signal, shown on the status line via `main.gd`.
- Probe after: glacier_teeth `berg` 431.0 ms/step **-> 0.9 ms/step**, **13 of 13 soldiers moving** (they walk as close as the closed door lets them). The others: fang 1.4 -> 0.3, meadow hollow 20.6 -> 0.4, pit 22.3 -> 0.5.
- New suite `tests/test_army_route.gd` (26 passed, 0 failed): move order for 20 soldiers on the fully grown map < 20 ms + every step while they walk < 20 ms; the wall shortcut above; glacier_teeth berg: the message is said, avg and worst step under 20 ms, some soldiers moving.
- Wall suites green after the change: test_walls 48, test_wall_hold 22, test_wall_stuck 31, test_wall_archers_safe 20, test_finish_walls 16, test_army 73, test_raids 42, test_dungeon 155 - all 0 failed, no SCRIPT ERROR.

### Step 3: the army model, no UI (done)
- `scripts/armies.gd` (new, `class_name Armies`): flags of one kind, at most `MAX_ARMIES` 4, colours from a 4-colour list, `create` / `resize` (nearest free soldiers taken, furthest released) / `disband` / `cycle` (Q/E) / `select` / `follow` (a marching flag rides with its army) / `sync` / `save_state` / `load_state`. Ownership is a per-soldier `"army"` field on the unit (0 = free), so health, XP, ranks and deaths are untouched and a flag's size is just how many living units carry its id.
- `town.gd` builds `town.armies` after `army.setup`, ticks `armies.follow()`, and saves `"flags"`; `main.gd` has an `armies` alias and loads `s.get("flags", {})` right after `army.load_state`. Save version 12 -> **13** (`save_game.gd`); a version 12 save has no "flags" and no unit "army" field, so every soldier loads free (tested).
- Selecting a flag marks its members' existing `selected` flag, so the status line, HP numbers and the order code in army.gd work unchanged; a free soldier is never selected by an army.
- Tests: the three version pins in `test_save_v6/v7/v8` now say 13 (each is a "the current save version" check, nothing else in them changed). `tests/test_armies.gd` (new): **57 passed, 0 failed** - making flags, one kind only, colours, resize up/down limited by the free pool, the 4-army cap, a kind with nobody free, 0 disbands, deaths lowering the count and the last death removing the flag (and the selection), orders reaching every soldier of the army and no free one, save -> read -> load round trip (sizes, tiles, colours, nothing selected), and a hand-written version 12 file loading with every soldier free.
- Save suites after the version bump: test_save 60, test_save_v2 42, test_save_v6 50, test_save_v7 62, test_save_v8 156 - all 0 failed, no SCRIPT ERROR.

### Step 4: the world flag UI (done)
- `scripts/flags_view.gd` (new, drawn inside army so it is above the soldiers): a pole + cloth in the army colour, a light/dark mark for Shieldmen / Archers, the living count above it in army.gd's own digit font, a bright foot under a selected flag. While a flag's ring is dragged it draws the dashed ring and the number the ring will give (0 = disbands).
- `grid_view.gd`: soldier click-select and the drag box are gone (`Drag.BOX` -> `FLAG_RING`/`FLAG_PULL`). With no tool: a left press on a flag selects it and starts the ring drag (release sets `armies.resize` from the distance, 0 disbands); a left press on a Barracks starts pulling a flag (the kind is main's `_flag_kind`: the last party trained there, Shieldmen until Archers are trained); a drop on a non-walkable tile says "Drop the flag on open ground"; a plain click on the Barracks still opens it; a click on a soldier or the ground does nothing / clears the selection.
- Found and fixed while testing: every left *release* ran `_finish_left` from `_input` (before the GUI), so a click on a HUD button also counted as a ground click and cleared the selection. `_press_on_map` (set only by a press that reached the map) now gates it.
- `main.gd`: `press_flag` (1st click selects, 2nd moves the camera), `jump_to_flag`, `select_army` (Q/E now `armies.cycle`), `_flag_kind`, status line says "Shieldmen N: right click moves..." and "in a dungeon, T to view" when the army is down a cave; Esc/`_on_building_clicked` clear through `armies.clear_selection()` so no stale flag stays selected.
- `hud.gd`: the old melee/ranged buttons are gone; `flag_row` is one button per flag (flag_icon.png tinted with the flag colour, count as text, `armies.refresh_flags` on every change). Fixed a bug where `build(top, on_flag)` assigned the parameter to itself, so the button callback was invalid and a corner click did nothing.
- `tests/test_army.gd` under the new rules (75 passed): clicking a soldier and dragging a box select nothing; Q/E select the Shieldman / Archer army; corner flag clicks select; free counts replace the old button counts.
- `tests/test_army_flags.gd` (new, 28): drag a flag off a Barracks (kind, size 1, selected, its soldier selected), ring drag sizes it and drag-to-zero disbands, a Barracks click makes no flag / opens the panel, world flag click selects, soldier click and box drag select nothing, right-click orders the whole army and no free soldier, Q/E cycle, a corner click selects, and (step 5) a dungeon's corner flag + world flag.

### Step 5: corner flags in town and dungeon views (done)
- `hud.gd`: `flag_source` (null = town, every flag; a dungeon world's army = only the flags with soldiers down there, with the count inside that dungeon). `set_flag_source` is called by `dungeons.show_view`.
- `armies.gd`: `sources` (the town army + every dungeon world's army, `watch()`), so `soldiers_of`/`count_of`/selection follow a flag between maps; `units_in(node, id)`, `flag_at_in` (dungeon click), `refresh_selection`. `follow()` and `resize` stay town-only (a flag rides with its town soldiers). A flag is no longer dropped when it has no units for one frame while a soldier moves between maps (`sync(false)` from soldiers_changed; only deaths drop a flag), and `load_state` trusts the saved list because dungeon worlds load after the armies.
- `flags_view.gd` has a `source`: the dungeon's own instance draws only flags with soldiers inside and stands each at their middle, redrawing every frame (it moves with them).
- `dungeon_view.gd`: click-select and the box are gone; a left click selects the flag drawn on that map, the floor / soldiers do nothing.
- `dungeons.gd`: each world gets `armies`, a flags view and `town.armies.watch(w.army)`; `show_view` switches the corner flags and re-marks the selection; `load_state` ends with `armies.sync()`.
- Screenshot script `tests/flags_shot.gd` (needs a window): `screenshots/flags_town.png` (red 5 and blue 4 flags + the two corner flags with counts), `flags_ring.png` (dashed ring + number while sizing) and `flags_dungeon.png` (5 Shieldmen down Hollow Crypt with their flag and a corner flag "5").

### Step 6: walls, dungeons, doors and raids with armies (done)
- New `tests/test_army_flags_orders.gd` (**30 passed, 0 failed**): the Archer flag (corner click) mans a wall put up by hand and its 4 Archers climb it; the Shieldman flag right-clicks a cleared cave and all 4 walk in, the view follows and they are still selected down there; right click on the sealed door targets it with the whole army; the door breaks and the boss dies so they can leave; L sends all 4 to the stair and they come back to the town with the corner flags back to the town source; then a failed run sends a raid, the corner flag selects the army to defend, a real mouse right click on the town ground orders all 4 to move, and `grid_view.secondary_click` (the touch / long-press entry point) makes all 4 attack a raider while the 2 free Shieldmen stay idle.
- **Game bug found and fixed**: the test's town right click ordered nobody. Cause: `raids.kind_for()` calls `dungeons.world(cave_id)` for a cave whose dungeon was never entered, which builds a whole dungeon world. Its `dungeon_view` still ran `_unhandled_input` (it calls `set_input_as_handled()` on every mouse press), so the town was mouse-dead: no click, no right-click order, no flag press. `dungeon_view.setup()` does call `set_active(false)`, but a node's input methods are switched back on when it enters the tree (`add_child`), so that call did not stick. `dungeons.world()` now calls `w.view.set_active(false)` right after `add_child`/`move_child`, with a comment saying why. Every other path already went through `show_view`, which sets the flag itself.
- Also fixed in the same commit: `main.press_flag` only moved the camera when its army was already the selected one, so a flag whose soldiers had just come back up out of a dungeon (marks gone, `selected_id` kept) could not re-mark them; it now re-selects when the view army's marks do not match.
- Suites after the change: test_armies 57, test_army 75, test_army_flags 28, test_army_route 26, test_army_flags_orders 30, test_walls 48, test_wall_hold 22, test_wall_stuck 31, test_wall_archers_safe 20, test_finish_walls 16, test_raids 42, test_save 60 - all 0 failed. test_dungeon 137 passed, 0 failed but still prints 1 SCRIPT ERROR (`hud.melee_button`, a removed button the test itself reads): step 8.

### Step 7: touch and portrait layout (done, 4b26e19)
- The deck's Melee / Ranged buttons are gone: the action row starts with one button per army flag (colour icon + living count; a tap selects, a second tap moves the camera), then People / Quests / Cancel / Menu. `PhoneDeck.compute(p, slots, actions)` budgets the row by however many buttons it holds and takes a grid row back when a full flag row needs one, so the info lines stay inside the deck.
- `hud.shown_flags()` / `flag_count(f)` are public for the deck; `flags_shown()` is the deck's view of them.
- Dungeon flag views are added to the dungeon world instead of the army node, so a flag draws above the HP bars and their "12/12" labels (screenshots/flags_dungeon.png re-shot).
- Suites after: test_phone_deck 333, test_phone_deck_states 260, test_phone_debug 18, test_phone_hint 5, test_phone_layout 165, test_phone_switch 43, test_phone_touch_taps 16, test_phone_turn 63 - all 0 failed. Still red then, left for step 8: test_phone_map_area (3 checks expect the old soldier click / box), test_phone_text (7 SCRIPT ERRORs reading action_button("melee") -> nil), test_phone_deck_states' barracks part (two train buttons in one Barracks).

### Two military buildings: Barracks + Archery Range (TWO_BARRACKS_BRIEF, 55e3fb2)
- The building a flag is pulled from decides the army's kind, replacing "the kind last trained there". `barracks` keeps its id, name, cost, HP and impress and trains `["melee"]`; the new `archery_range` ("Archery Range") trains `["ranged"]` with the same size/cost/HP/impress. Its sprite is the Barracks' hall with a green shingle roof, a green banner with an arrow, straw targets and a quiver; same 32x32 and a 16x16 toolbar icon, all from `tools/make_sprites.py` (plus a `_w` hit flash).
- Both unlock together: `data/quests.json` has the Archery Range rule with the Barracks' goal ("Build 2 Houses here"). Hints now say "Build a Barracks, then an Archery Range" / "Click a Barracks or Archery Range to train", the attack hint drops "tap a soldier" (it is a flag now), and `goal_buildings` in auto_jobs includes archery_range.
- `barracks.can_train` refuses a kind the building does not train ("Barracks trains Shieldmen only" / "Archery Range trains Archers only"), so the panel and the API agree. The panel gains a "Free for a flag: N" line; `status_text` names the building.
- `grid_view.roof_flag_kind(id)` (unit-tested) says which roof flag a building shows; the roof flag is drawn in grid_view and disappears when that kind has no free soldiers. A pull from a building with none makes no flag, shows no ghost flag, and says why on the status line (armies.can_create: "No free archers: train some at an Archery Range"). `armies.trained_at` / `kind_colour` carry the wording and colours.
- Old saves: nothing is converted or added. The Barracks stays a Barracks (now melee only) and any Archer order already in its queue still finishes, because queues are saved by party id and the loader does not re-check the kind.
- New suite `tests/test_two_barracks.gd` (**50 passed, 0 failed**): the two data entries and their art, both locked then unlocked by two Houses, each refuses the other kind, roof flags appear/vanish with the free pool, a no-freemen drag says why and makes nothing, the panel shows the free count, a deck tap queues an Archer, and a save with no Archery Range loads with its queued Archer still training.
- Known reds after this change (step 8): `test_army` 11 checks and `test_tutorial_quests` 3 checks still expect two train buttons in one Barracks and the old hint words.

### Step 8: old suites, README, every suite (done, checked by Claude)
- Old suites updated for flag-only selection and the two buildings; README controls rewritten.
- Full run on this PC: 78 suites, 5156 passed, 0 failed, no SCRIPT ERROR.
- balance_sim, impress_sim and map_sim still trained Archers at the Barracks; they now build an Archery Range.
- Painted banners removed from the Barracks and Archery Range sprites, so the only flag on a roof is the one that means "free soldiers".
- Sims: balance, dungeon, grow, impress, north_raid and raid PASS. map_sim FAILS on 10 of 20 maps (see below).
- Changed tables: balance_sim army of 6 ready 3:35 -> 4:25 (cave cleared 4:05 -> 4:54, lost 1 -> 0); impress_sim first level 6:05 -> 5:39.

### First north raid moved to 5:00 (Jamie's choice, done)
- data/hostile_settlements.json first_raid 240 -> 300; README and the raid tests updated.
- Full run: 78 suites, 5155 passed, 1 failed (test_finish_walls still expected 4:00; updated, then 16 passed, 0 failed). All 7 sims PASS, map_sim 20 of 20 maps.

### Next
- Jamie tries the branch; merge into main only if Jamie says so.
- Raid burrows on expansion: separate branch `raid-burrows`.

### Questions for Jamie
- (none open)

## Group pathing: the wall route search (2026-12-07, branch `group-pathing`)

Jamie's question: "would it be more efficient to have a leader for each army and the others
follow, to reduce pathing?" **Answer: a leader is not needed.** The wall route search
(`army._hybrid_route`) ran once per soldier, and the search itself was the cost - it walked
the whole map by breadth-first before reaching a goal 20 tiles away. Ordinary moves already
use Godot's AStarGrid2D (0.5 ms for 20 soldiers), so the wall cases were the only slow ones.

### Measured (headless, this PC; `tests/probe_wall_cost.gd`, 11 wall sections, one order)

| case | before | after |
|---|---|---|
| 20 soldiers, past a wall (48x40) | 273.4 ms | 17.3 - 21.1 ms |
| 20 soldiers, past a wall (168x140) | 275.5 ms | 18.5 - 20.8 ms |
| 6 soldiers, past a wall (48x40) | 78.0 ms | 5.2 - 5.6 ms |
| 6 soldiers, past a wall (168x140) | 74.7 ms | 5.3 - 5.8 ms |
| 20 archers, ordered onto the wall | 30.5 / 38.3 ms | 4.4 - 5.8 ms |
| the same orders with nothing in the way | 0.5 - 0.6 ms | 0.3 - 0.6 ms |

Three runs each side; the after column is the spread of 3 runs. About 14x faster on the wall
cases; the no-wall cases are untouched (they never used the slow search).

### What changed (`scripts/army.gd` only, no behaviour change)

1. `_hybrid_route` is A* instead of breadth-first: a binary min-heap (`_heap_push` /
   `_heap_pop`) ordered by `g + Chebyshev(tile, goal)`. One step never closes that distance
   by more than 1, so the first route found is still the shortest - the routes are the same
   length as before (the test below works three of them out by hand).
2. `_search_ctx` builds the search's constant inputs once: the ground grid, the `claims_except`
   map (it was asked tile by tile, scanning every unit) and the climb flag.
3. `_ctx_walkable` / `_ctx_wall` / `_ctx_grid_ok` memoise the three per-tile answers for the
   length of one search (a tile is asked about up to eight times, once per neighbour, and each
   answer costs several table lookups).

Not a leader: soldiers still each get their own tile and their own shortest route, so nothing
about how an order looks or behaves in play changed. First tried only the claims map (273 ->
263 ms): that was not where the time went, which is why the search itself was changed.

### Tests

- New `tests/test_army_group_route.gd`: **23 passed, 0 failed**. Covers: 20 soldiers ordered
  past 11 wall sections take under 60 ms (273 before); all 20 get their own tile on the far
  side and all 20 walk there; 8 archers ordered onto the wall take under 60 ms, each on its
  own section, all climbing it; the shortest route on a bare grid matches hand-worked lengths
  (2 / 4 / 4 steps from three tiles); a soldier resting on a section still lets a route cross
  it but no second soldier may stop there.
- Wall and army suites, after the change: test_army_route 26, test_walls 48, test_wall_stuck 31,
  test_wall_hold 22, test_wall_archers_safe 20, test_finish_walls 16, test_army 75,
  test_army_flags 28, test_army_flags_orders 30, test_dungeon 155, test_raids 42 - all 0 failed,
  no SCRIPT ERROR.
- **All suites, one loop: 79 suites, 5179 passed, 0 failed**, no SCRIPT ERROR, every exit 0.
  (flag-armies had 78 suites, 5155 passed; the new suite adds 23 and two run-dependent phone
  counts moved by one.)
- **No behaviour change, checked against the base commit**: `grow_sim` was run in `ck_flags`
  (flag-armies, 6937159) and in this worktree. Both give the identical table - every cave
  cleared at the same second with the same losses (2:18 / 3:19 / 9:01 / 14:05 / 28:22 / 36:22,
  PASS on all six lands). Only the machine-speed line moved (305 vs 169 us/tick on land 0),
  which is this PC's load, not the routing.

### Not verified

- A hand play-through: the numbers are headless, one order at a time, on this PC.
- The pod/web build (Firefox was never fast at this anyway; the fix cuts GDScript work, so it
  should help, but it is unmeasured).
- The 20 ms target: 20 soldiers land at 17-21 ms on this machine, so it is at the line rather
  than comfortably under it. A phone will be slower in absolute terms; the cut is ~14x either way.

### Decisions

- Built the invisible speed-up, not a visible leader: Jamie was asked "invisible fix only, or
  also a leader-follow?" and did not answer, so the track that cannot change how orders look or
  behave was taken. **Asked, not answered** - if Jamie wants armies to walk in a line behind a
  lead soldier, that is a separate change on top of this one.
- Wall manning (right-click a wall) was fixed in the same pass (Jamie said yes).
- `tests/probe_wall_cost.gd` is committed here (it came from the stage 0 folder, where it was
  untracked) so the before/after numbers can be re-run.

## Three maps, then the bot level (2026-12-07, branch `group-pathing`)

Jamie: "1 Ice map, 1 Grassland map and 1 volcano map... Delete the files", and the main menu
"player picks 1 of 3 maps and then selects difficulty of bot or if to even have a bot", with the
levels meaning: "beginner wont attack but will defend, intermediate will send out smaller waves
and then expert will be almost impossible to defend and attack". Confirmed by Jamie: the
grassland map is Green Meadow, and No bot = no enemy clan at all, Beginner = the clan sits at
home and only fights if attacked.

### Maps: 20 -> 3 (commit 05fc281)

- `data/maps/maps.json` is now Green Meadow (grassland), Glacier Teeth (ice), Ashfall Caldera
  (volcano, 4 caves). The other 16 map files are deleted.
- **`greycrag_pass` is kept on disk but out of the list**, by Jamie's answer: it is the only map
  with a door inside a rock wall, and `test_maps` uses it to prove a broken door opens a blocked
  pass. It is not playable.
- Five suites named a deleted map and were retargeted (frostmere/whispering_woods/cinder_steps ->
  the kept maps) plus test_maps' roster checks: test_maps 32, test_new_land 36, test_save_v2 31,
  test_start_screen 127, test_neutral_camps 57, test_review 46, all 0 failed; `map_sim` PASS on
  all three maps.

### The bot level (scripts/bots.gd, data/bots.json, `[game] bot` setting)

| Level | What it does |
|---|---|
| No bot | no enemy clan at all: nothing ever raids |
| Beginner | the clan stays at its burrow and only fights if you attack it: no raids |
| Intermediate | exactly today's numbers (data/hostile_settlements.json untouched) |
| Expert | first raid 180 s (today 300), every 90 s (today 150), parties 3 -> 9 (today 2 -> 6), bolder every 180 s (today 240), fastest interval 45 s |

- `Bots.tune()` merges a level's overrides over the settlement's own numbers, so intermediate and
  a missing data file both behave exactly as the game does today.
- `raids.gd` reads the level: `_tick_faction` and `send_faction_party` refuse to raid at all when
  the level has no raids; party size, interval, first raid and the "grows bolder" step all come
  from the tuned numbers.
- The level is a SETTING (`SettingsStore.bot`, saved in settings.cfg), applied in
  `Main._ready` and saved by `Main.new_game`, so it survives a restart. Old settings files and
  junk fall back to intermediate. Not stored in the save file, so loading an old save keeps
  whatever level is set - that also means no save-version bump.
- Start screen: two cycling buttons were added above Start game - "Map: Green Meadow" and
  "Bot: Intermediate" - and Start uses both (it used to pick a random map).

### Tests

- New `tests/test_bots.gd`: **26 passed, 0 failed**. Covers the four levels and their order and
  names; intermediate tuning being byte-identical to data/hostile_settlements.json; Expert's
  first raid landing at **180.1 s with 4 raiders** against today's 300 s; No bot and Beginner
  sending **nothing in 900 s**; the settings round trip and junk fallback; and the two buttons
  cycling all three maps and all four levels with Start passing the chosen map and level.
- test_raids 42, test_settings 19, test_start_screen 151, test_save_v2 31, test_phone_layout 165,
  test_phone_deck 342 - all 0 failed.

### Not verified

- A full-suite loop after these two commits (running when this was written).
- A hand play-through of Expert: the numbers above are one 200 s window with a bare Keep, not a
  real game. Expect Expert to need tuning after Jamie plays it.
- The phone taps: the JS phone runs find the Start button by the coordinates the screen prints,
  and those moved down by two buttons; unmeasured since (the GDScript suites pass).
- Beginner's "only fights if you attack it" is only half real: the clan sends nothing, but its
  burrow cannot be attacked yet (that is raid stage 4).

## Raid burrows (branch `raid-burrows`)

### Stage 0: raids as they are today (done 2026-12-07)

Measured only: no game code or data changed. `tests/burrow_sim.gd` (new) runs land size
0-5, each a fresh meadow game in village mode (so neutral camps and trees exist), the land
grown by `map_growth.grow_next()` called by hand (nothing depends on clearing caves), the
same stated defence, and the real faction clock reset so the first raid comes 300 s after
the town is ready, then run until 3 raids are sent and every raider is gone (cap 900 s).
Cave waves are frozen (`caves.tick` not called) so each row is the raid rules alone.

**The stated defence**: north_raid_sim's town (Keep at (22,18), Storehouse, 3 Houses,
2 Woodcutters, Farm, Quarry, Barracks) and 6 soldiers standing by the Keep with NO orders
(3 Shieldmen, 3 Archers), so soldiers only fight inside army.gd `defend_radius`. A tree sits
on the 2nd Woodcutter's tile (22,22) in village mode, so that building goes on the nearest
free tile, (21,21); 10 buildings on every land. A raid counts as survived when the Keep is
still standing once all of its raiders have gone.

**Two rows per land size.** `pick_faction_target()` prefers a neutral camp with guards over
the Keep, and camp Thornwick is always nearer the North Burrow - so in the real game **no
raid reaches the town at any land size**. The "raid on town" row marks the camps cleared for
the run (the `lost` flag `pick_faction_target()` already skips) so the SAME raids come at the
Keep: that is the row that measures the defence and the row stage 3 compares against.

Two runs in a row give identical raiders, survived, losses, targets and raid times:

| Land | Size | Raiders per raid | Survived | Soldiers lost | Buildings lost | Keep HP | us/tick with raiders |
|---|---|---|---|---|---|---|---|
| 0 as today | 48x40 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 240 |
| 0 raid on town | 48x40 | 3, 3, 4 | 3/3 | 0 | 0 | 142/150 | 351 |
| 1 as today | 72x60 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 395 |
| 1 raid on town | 72x60 | 3, 3, 4 | 3/3 | 0 | 0 | 144/150 | 437 |
| 2 as today | 96x80 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 513 |
| 2 raid on town | 96x80 | 3, 3, 4 | 3/3 | 0 | 0 | 140/150 | 565 |
| 3 as today | 120x100 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 588 |
| 3 raid on town | 120x100 | 3, 3, 4 | 3/3 | 1 | 0 | 142/150 | 698 |
| 4 as today | 144x120 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 746 |
| 4 raid on town | 144x120 | 3, 3, 4 | 3/3 | 1 | 0 | 142/150 | 815 |
| 5 as today | 168x140 | 3, 3, 4 | 3/3 | 0 | 0 | 150/150 | 963 |
| 5 raid on town | 168x140 | 3, 3, 4 | 3/3 | 0 | 0 | 142/150 | 993 |
| 5 stress | 168x140 | 18 | - | 4 | 1 | destroyed | 1466 |

- **Raids do not scale with the land**: the same 3, 3, 4 raiders at every size (`party_size`
  2 + 1 per 240 s stage, capped at 6; interval 150 s - 12 s per stage), and the raids are
  over at the same moments on every size: 319.0, 455.8, 598.6 s after the town was ready
  (317-318 / 455-456 / 595-599 s when they come at the Keep instead).
- **No raid ever reaches the town while a camp is nearer**: every "as today" raid targets
  camp Thornwick, fights its guards and leaves, so the 6 soldiers never fight and the Keep is
  never touched. This is the targeting trap RAID_COMMON lists, and it is already true today,
  before any new burrows. The "as today" rows kill 14: 10 raiders plus 4 camp guards.
- **With the raids sent at the Keep**, 6 idle soldiers hold 3, 3, 4 raiders at every land
  size: Keep 140-144 of 150, 0-1 soldiers lost, 0 buildings lost, 10 of 10 raiders killed.
- **The stress row** (18 raiders at once, all sent at the Keep, fully grown map) destroys the
  Keep before the 600 s cap, with 3 raiders killed and 4 of the 6 soldiers lost. That is
  today's ceiling with no scaling - and today's raid strength never gets there.
- **Rules tick cost grows with the land**: median 240 us/tick on 48x40, 963 us on 168x140
  with raiders alive, 1,466 us with 18 raiders (about 6x from land 0 to the stress row). The
  `us` column is wall-clock: it moves 5-15% between runs, so read it as a trend, not a fixed
  value. Native numbers only; the Firefox/web cost is still unmeasured.
- The sim prints, it does not assert (exit 0); no SCRIPT ERROR in it. Godot prints
  "3 ObjectDB instances were leaked" / "1 resource still in use" at exit, after the table.
- Noticed, not changed: `north_raid_sim`'s own building list puts the 2nd Woodcutter on the
  same tile, so that sim runs with 9 buildings, not 10.
- Claude's unattended run left this file uncommitted and its Godot hung; Jamie said to stop
  it (hermes pid 14616) and finish by hand. Its median-tick timing and its nearest-free-tile
  town fix were kept, and the "raid on town" rows were added on top.
- Next: **group pathing** (`PATHING_HANDOVER.md`), then pacing, then burrow stages 1-4.

### Questions for Jamie
- (none open; pacing numbers are asked for when pacing starts)

## Pacing stage 0: asked, not answered (2026-12-07)

**Target changed by Jamie (2026-12-07): the 5th land expansion at about 60 to 90 minutes of
play**, "challenging but not annoying" - replacing the earlier 45-60 minutes in
`PACING_0_MEASURE.md` and in RAID_BURROWS_NOTES.md. Measure against 60-90 from now on.

"Challenging but not annoying" needs numbers to be judged by, so the pacing report also prints
per land: soldiers lost to raids, raids that got into the town, and buildings lost. A run that
reaches the 5th expansion in 75 minutes but loses the Keep twice on the way is annoying, not
challenging, even though the clock looks right.

Played at Intermediate (today's balance) unless Jamie says otherwise; Expert is the same clock
with harsher raids, Beginner and No bot have no raids at all.

Before starting `PACING_0_MEASURE.md` I asked Jamie two questions in one batch; the session
timed out with both unanswered, so pacing has NOT been started:

1. Should the measuring bot play like a good player (economy first, trains non-stop, clears a
   cave as soon as it has an army) or a cautious one (home guard, expand only when safe)? A
   third option offered was to run both and report each.
2. Which three maps should it play - meadow / forest / glacier_teeth (the three Jamie plays),
   any three of my choosing, or every map?

Next session: re-ask before writing any pacing code. The answers change the whole bot, and the
brief says the times are what Jamie will tune numbers against, so guessing would waste the run.

## Difficulty + main menu: Jamie's request, not started (2026-12-07)

Jamie's words: "bot player should have difficulty you change at the start, means making a main
menu with start game button and settings before loading into game, allow player to pick from
Beginner, Intermediate and Expert. I think glacier teeth and forest would be perfect maps, we
could remove the other maps and keep them as the main ones. maybe one of the fire maps"

What already exists, checked in `ck_pathing` (so it is on flag-armies): `scripts/start_screen.gd`
(220 lines) already IS that main menu - Start, Load, Load autosave, Settings, Exit, and it picks
a random map. There is no difficulty anywhere in it. The New game list is `data/maps/maps.json`
with **20 maps**: meadow, whispering_woods (biome forest), glacier_teeth (tundra), two volcanic
ones (ashfall_caldera 4 caves, cinder_steps 3 caves), frostmere, and 15 more.

So the work is: add a difficulty choice to the existing start screen, carry it into the game, and
narrow the map list. Asked, NOT answered (four questions, batch timed out):

1. What do Beginner / Intermediate / Expert change - raids and cave enemies only (economy
   identical, so pacing numbers stay comparable), raids + economy (starting resources, build and
   train speed), or everything (also soldier stats, building health, costs)?
2. Which maps stay: Glacier Teeth + Whispering Woods + Ashfall Caldera (4 caves) / + Cinder Steps
   (3 caves) / just the two?
3. The other 17 maps: unlist only (files kept, one line to restore) or delete the files?
4. Where the difficulty can be changed: New game only, or Settings too (mid-game)?

Order to confirm when answered: pace AFTER difficulty exists, because the pacing bot has to play
at each difficulty - otherwise every pacing number is measured against numbers that are about to
change. Do not start pacing or the menu until these are answered.

## Jamie's answers (2026-12-07, after the batch timed out)

- **Difficulty = settlement aggression.** Beginner / Intermediate / Expert change how aggressive
  and hostile the settlements around you are: they attack more. Wired today: `Beginner` now sends
  raids (600 s first, 300 s apart, 1 -> 3 raiders) instead of never, so every level above No bot
  attacks and the ladder is data (`data/bots.json`). See `docs/SETTLEMENTS_BUILD_SPEC.md`.
- **Settlements should build their own base** — NEW, not built. Spec in
  `docs/SETTLEMENTS_BUILD_SPEC.md` (claim ring, build list, build tick per difficulty, save/load).
- **Maps:** keep the three listed (`meadow`, `glacier_teeth`, `ashfall_caldera`, already in
  `data/maps/maps.json`). The other 17 files are already gone; `greycrag_pass.json` is the last
  unused one and four test scripts still use it as a fixture.
- **Difficulty is picked on the New game page only**, never in Settings. The pause-menu Settings
  keeps its enemy-damage slider (Jamie, 2026-12-07: "keep it") — that slider is separate from the
  bot level and stays.
- **Pacing:** enemy bot -> run both playstyles; AI player -> the good-player style. Measure on
  **ashfall_caldera only**.

## Settlements build their own base — stage 1 done (2026-12-07)

Staged plan: `docs/SETTLEMENTS_PLAN.md` (6 stages, one session each; prompts in
`C:\Users\jamie\prompts\ck-settlements\01-state.md` ... `06-tune-and-prove.md`).

Stage 1 (state + data, no visible change): a camp dict now carries `built` (`[{type, cell}]`) and
`build_at` (seconds to its next build), both saved in `save_state()` and restored in
`load_state()`; an older save without the keys loads with `built == []` and a fresh clock.
Difficulty ladder for growth: `data/bots.json` `build_every` 240/150/90 s and `max_buildings`
6/12/20 for beginner/intermediate/expert, read through `Bots.build_every()` /
`Bots.max_buildings()` (150 s / 12 = today, so Intermediate lists nothing).

Tests: new `tests/test_settlement_build.gd` 10 passed, 0 failed (red first: the keys did not
exist). `test_bots` 34/0, `test_neutral_camps` 57/0. Nothing places a building yet — that is
stage 2 (`02-walls.md`).

## Settlements build their own base — stage 2: walls (2026-12-07)

`camps.gd`: `_build_next()` / `_free_land_cell()`. Every `Bots.build_every()` seconds an unwon,
un-lost camp puts up one 1x1 `wall` on its own land, on the tile touching the piece it built last
(the hall first), so the base is one connected run and not a scatter of single blocks. It stops at
`Bots.max_buildings()`; a won camp builds nothing more; `army.rebuild_nav()` runs after each piece.

Tests: `tests/test_settlement_build.gd` 20 passed, 0 failed — wall on the camp's land, clock reset,
cap honoured, connected run (every piece shares an edge with the one before), survives save/load,
won camp stops. `test_neutral_camps` 57/0, `test_big_map` 124/0, `test_hostiles` 18/0, `test_walls`
48/0.

`tests/settlement_shot.gd` (new) renders the camp at 2x: 12 walls now form a ring around the hall.
Balance note for stage 6: Intermediate reaches 12 pieces in ~30 min and Expert 20 in ~30 min, so an
unplayed settlement becomes walled in; whether that is too much is a pacing question, not a bug.

## Settlements build their own base — stage 3: supply (2026-12-08)

`data/settlements_build.json` (new) says what a camp builds after its walls: `walls` 6, then
`order` farm, woodcutter, quarry, cycling. `camps.gd`: `plan()` loads it (falls back to the same
list in code), `_next_type()` picks the next piece, `_build_next()` places it and `_free_land_cell`
now takes the building's size, so a 2x2 farm or quarry fits against the base and always lands
inside the camp's own land. Cap is still the level's `Bots.max_buildings()`.

Tests: `test_settlement_build` 35 passed, 0 failed — walls stop at 6, then farm, woodcutter,
quarry in order, each on the map and on the camp's land, then the cap holds. Also
`test_neutral_camps` 57/0, `test_economy` 81/0, `test_save_v2` 42/0, `test_walls` 48/0.
Honest note: unlike stages 1-2 the stage-3 checks were written in the same pass as the code, so
they were not seen failing first.

Shot (`tests/settlement_shot.gd`, expert, 14 pieces): hall, fence run, farm plots and a quarry on
the camp's land, nothing overlapping.

## One way to recruit: the flag pull (2026-12-08)

Jamie, playing: "u can train AND also use the flag to recruit them but obviously i only want one,
i also need it to be more obvious on what you need to do." He picked the flag over the Train button.

`main.gd` `open_barracks_row`: the train entries no longer queue anything. Their `on_press` is
`_arm_pull(id, party_id)`, which arms the building's roof flag (`view.armed_building`) and says
"Now drag the flag off the roof: up to N soldiers" (or the cap reason). The tooltip lines read
"<Name>: tap here, then drag its roof flag" / cost / train time / stats / "Drag up to N now".
`grid_view._press_begin` now also says "Press it again and drag the flag off its roof to recruit"
when a building is armed by a plain press. The pull itself is unchanged, so the queue, cost and
population rules are the same code path.

Note: a mid-edit mistake put that arming `return` inside the else branch, which disarmed the
building immediately and broke every pull; `test_army_pull` caught it (50 checks), fixed before
anything was committed.

## Raids come from all sides after the first expansion (2026-12-09)

Jamie: "after the first expansion i would prefer enemies to be randomly placed to return the attacked
from all sides feeling. the game needs to ease you in to then overwhelm you late."

`scripts/raids.gd` `send_faction_party()`: at growth level 0 nothing changes (2 raiders leave the
northern cave). From growth 1 it picks 1-4 sides of the *built* area (`_choose_sides`, never the
last raid's sides while another is free), spawns each share on free walkable ground
`raid_side_distance` tiles out (`side_spawn_tiles`), and stamps `raid_side` on each raider so the
march and the log know the direction. `faction_state.last_sides` is saved and restored.

The ladder is data: `data/hostile_settlements.json` sides 1 / max_sides 3 / sides_every 2 /
sides_growth 1 / raid_side_distance 6; Beginner gentler (max_sides 2, sides_every 4, sides_growth 3,
distance 8); Expert harsher (max_sides 4, distance 5). Intermediate overrides nothing, so today's
numbers are its numbers.

Tests: new `tests/test_raids_allsides.gd` 28/0 (red first: the helpers did not exist), `test_raids`
42/0, `test_bots` 34/0, `test_hostiles` 18/0, `test_auto_defend` 11/0, `north_raid_sim` PASS.
Merged into `main` as `3c1b891`.

## Taller maps, caves along the top — WIP (2026-12-09)

Branch `maps-taller` in the `ck_mapsize` worktree, commit `f2c8f4d`. Grid 48x64 (768x1024 px), all
caves moved into the top quarter, start `[24,40]`, preview/camera/minimap constants updated. Two
real bugs fixed on the way: `tree_gen.BASE` and `map_growth`'s step validator hardcoded 48x40 (the
new bottom 24 rows would have had no trees), and `greycrag_pass.json`'s wall stopped at y=39.

NOT merged and NOT green yet: the suites that hardcode the old geometry still fail. Worked out
numbers for the edit pass: max_cam desktop (512, 816), portrait (512, 768), 0.5x (256, 512); growth
level 5 bounds `Rect2i(-60,-50,168,164)`; minimap level 0 `tiles_per_px` 1.6, level 5 4.1 with a
41x40 picture and `_img_off (3,0)`; camera max at 168x164 `(1472, 1616)`; save v2 preview 96x128.
Affected suites: camera, camera_zoom, maps, map_doc, map_grow, new_land, trees, save_v2, save_v8,
phone_map_area, phone_turn, big_map.

## Catch-up + the flag-pull leftovers (2026-12-09)

Re-ran the whole gate on `2404ea0` (the last commit, 2026-12-08 10:18) instead of trusting the
log: `84 suites, 5354 passed, 5 failed`, plus `test_soldier_pop` timing out at 300 s with no
result, and `SCRIPT ERROR` in 2 suites. The flag-pull commit (`2404ea0`) had left three suites
on the old contract, and none of them was in the counts it committed:

- `tests/test_soldier_pop.gd` called `main._train`, which no longer exists (renamed
  `_arm_pull`): the call raised `SCRIPT ERROR`, the suite never reached `finish()` and every
  later check in `_initialize` was lost. Now queues through the real pull path
  (`barracks.enqueue_pull(bid, ids[0], 1, 0)`), 8/0.
- `tests/test_sfx.gd:108` also called `main._train`; the `SCRIPT ERROR` aborted the rest of
  `test_town_events` while still printing `157 passed, 0 failed`. Now calls `_arm_pull` and
  asserts it says `blocked` **and queues nothing**, 159/0.
- `tests/test_phone_turn.gd:208` asserted a tap on Melee queues one soldier. Re-encoded to the
  new truth: the tap arms the roof flag, queues nothing, then the pull queues one. 66/0.
- `scripts/main.gd` `_arm_pull` played `click` even when the cap was 0, so a refused train
  button lost the `blocked` sound the old `_train` played. Now `blocked` + the cap reason
  (this is what makes the sfx check above meaningful).
- `tests/test_live_production.gd` measured a 60 s timer against wall clock, and the player's
  own settings now sit at **speed x3** (`settings.cfg` `speed=3`, `Engine.time_scale`), so the
  timer expired after 19.8 s while production accrued 60 s of game value: 4 red checks that
  were pure environment. The suite now pins `settings.speed = 1` / `Engine.time_scale = 1` and
  says so in a check, 16/0.

Full gate after the fixes (logs `ck-qa/logs/catchup-1209b/`): **85 suites, 5496 passed, 0 failed,
0 SCRIPT ERROR, every rc 0** — the 84 of the pre-fix baseline plus the new `test_map_doc` (123).
The five touched suites read `test_soldier_pop 8`, `test_sfx 159`, `test_phone_turn 66`,
`test_live_production 16`, all green.

## Map editor — stage 1: the document (2026-12-09)

Jamie: "make a map building tool similar to FinalAlert 2 YR but for corner kingdoms". Plan and
the five remaining stage prompts: `docs/MAP_EDITOR_PLAN.md`,
`C:\Users\jamie\prompts\ck-map-editor\02-the-window.md` ... `06-polish-and-prove.md`.

Stage 1 is the document with no window: `scripts/map_editor/map_doc.gd` (`class_name MapDoc`).
It loads `data/maps/<id>.json` into the shape `MapCatalog` reads, edits it (paint a water or
rock rect, erase part of one, add/move/remove a cave with its numbers, place objects, move the
start), keeps a 60-step undo/redo stack of file text, validates against the game's own
`biomes.json` / `dungeons.json` / `objects.json`, and writes the file back in the game's key
order (`info` left out when empty, so the shipped files round-trip byte for byte).

Tests: new `tests/test_map_doc.gd` **123 passed, 0 failed** — the 3 shipped maps round-trip
(open → write → parse-equal to the file on disk, then save into a temp folder and read back
byte for byte), painting/erasing rects with clipping, caves and objects and their refusals,
undo/redo back to the exact text, save/save-as, and the problems list (Keep in water, rect off
the map, an object type the game does not know, a missing cave).
Red first: 4 fails, and the first run died on `set_meta` clashing with `Object.set_meta`
(renamed `set_field`). One real fix fell out of it: a map with no `info` key must not gain one.

## Builds from `196021d` (2026-12-09)

Web (exported, deployed, live): `build/web/index.pck` **1,451,616 bytes**
sha256 `c58145304d579291b8a532334495c98fe25a111f60426a4119235c37332c0c40`, exported with
`--export-release "Web" build/web/index.html` from a clean `build/web/` (no node_modules or
screenshot bloat: 1.43 MB -> 1.45 MB is the new `map_doc.gd`). Site clone committed
`a2a9f53` ("web: the flag pull's leftover fixes and map editor stage 1 (game 196021d;
pck 1451616)"), `fileSizes["index.pck"]` taken from the export's own `index.html`.
Vercel commit status: success. Live `/game/index.pck` (cache-busted) returns
**Content-Length 1451616** and that exact sha256, byte-identical to the local export.
Real-browser boot of `/play` with an error hook installed before navigation: **0 console
errors**, canvas up, start screen drawn (Map: Ashfall Caldera, Bot: Intermediate,
Start game / Load game / Load autosave / Settings).
Rollback: site `main` back to `e53e1d6` (pck 1435500).

Windows: `build/CornerKingdoms.exe` **110,720,112 B** sha
`161459acf6b387cc9978e483b07f3db9a5729a39e27aca4a2caebde633e8963e`;
`build/CornerKingdoms_win64.zip` **38,855,548 B** sha
`60f652f3236cce7aeebdb298a2a8429b26ccb11f432ae73b3edfdc0253b0c0e5` (exe + PLAY.txt at
the root, written with Python `zipfile`, level 9). Smoke: exe `--headless --quit-after 120`
with `APPDATA` at a fresh temp folder -> rc 0, `catalog: loaded 18`, map Green Meadow,
`start_screen: start`; the extracted zip's exe is the same sha256 and runs `--quit-after 40`
-> rc 0. Only the known teardown line ("resources still in use at exit"), no `BUG:` and no
`SCRIPT ERROR`. The web build was NOT phone-checked this pass (not asked).

## Flag-only recruiting, 20 per army, camp land is not yours (2026-12-09)

Jamie, playing: "the barracks still queue instead of just using the flag so if u use it and
spawn some in you cant control them, remove the ui for the barracks overall and just have the
flag and it shows how many soldiers are available, set the limit to 20 soldiers in one single
army. apply these to both the barracks and the ranged barracks."

- **No train row at all.** `main.open_barracks_row` builds no entries any more: it hides the
  row, clears the queue text, arms the roof flag and says "<Name>: drag its roof flag to
  recruit up to N <Shieldman|Archer>" (or the cap's own reason). `main._arm_pull` and
  `_queue_text` are deleted, the per-frame queue-text refresh is gone, and `drop_one` now
  closes an open military building, so Esc no longer falls through to the pause menu.
- **One army holds 20.** `Armies.MAX_ARMY = 20` clamps `create_pending`, `resize` and
  `max_size_of`; `Barracks.PULL_MAX = 20` lets one drag queue 20 orders while the AI's own
  `enqueue` still stops at `army.queue_max` (3). The pull is the only path a soldier is
  created through, and it always carries the flag's army id, so nothing spawns loose.
- **The roof flag counts.** `grid_view._draw_roof_flag` prints the number of soldiers the
  building can hand over right now next to the pole (proof shot: `pull_shot.gd` shows 20 on
  the Barracks, the ghost flag at 5, and no row on the toolbar).
- **Camp buildings are not the player's.** `territory.sources()` and `impress.standing()` skip
  any building standing on camp land, and `main._on_building_placed` returns early for them:
  a settlement's walls/farm/quarry no longer widen the player's influence ring, add Imp, or
  pop a "+0.05 Imp" float. Before: a 14-piece settlement drawn with three "+0.05 Imp" labels
  and the player's ring over the camp; after (`settlement_shot`): none. The camp's own tan
  ring is untouched.
- Docs: README's controls table and Armies bullet say there is no training panel, the roof
  flag shows the count and one army holds up to 20.
- Tests rewritten to the new contract (not deleted): `test_army` 77, `test_army_pull` 50,
  `test_two_barracks` 53, `test_phone_deck_states` 301, `test_phone_turn` 66,
  `test_phone_text` 121, `test_phone_touch_taps` 16, `test_sfx` 159, `test_army_flags` 41
  (the 44-order drag now expects the 20 clamp), `test_army_flags_orders` 30.
  `test_influence` 48, `test_impress` 104, `test_neutral_camps` 57 and
  `test_settlement_build` 35 guard the camp-land fix.
- Full gate (`ck-qa/logs/flag-only-1209b/`): **85 suites, 5550 passed, 1 failed**, no
  `SCRIPT ERROR`. The one red is `test_sfx`'s "...even with every voice busy (oldest UI sound
  gives way)": it fills every audio voice and asserts `playing_count() == voices.size()` after
  one frame, which drops a voice when a frame runs long under the sequential loop. It passes
  **3/3 in isolation** on the same tree (and passed in the 09:xx gate), so it is a pre-existing
  load-dependent flake in the audio check, not this change; the `blocked`-sound check that this
  change did touch passed in every run.

## The taller map's bill, and the camps feed their clans (2026-12-09, night)

Night session, Jamie asleep: "work for the next 2 hours". Two deliveries and one debt paid.

### Shipped
- **A camp's walls feed its clan's raids** (stage 4 of `docs/SETTLEMENTS_PLAN.md`, commit
  `1fa9050`). `camps.wall_count()` counts `wall`/`stone_wall` on un-won camps (a won camp's walls
  are the player's); `raids._built_bonus()` adds `min(built_bonus_max, walls / built_bonus_per)`
  raiders to the Northbarrow party and raises its ceiling by the same amount, so the clan's
  parties grow with what its settlements raise. Data: `hostile_settlements.json` 3 walls per
  raider up to +2; Beginner +1 per 6 (gentler), Expert +3 per 2 (harsher); a level that names
  nothing keeps today's numbers, and no camps means bonus 0. Tests, red first ("Nonexistent
  function `wall_count`"): `test_hostiles` 18 -> **28**, plus `test_bots` 34, `test_raids` 42,
  `test_settlement_build` 35, `test_raids_allsides` 28, `test_save_v2` 42, `test_army` 77.
- **Windows zip rebuilt** (the download was still the 08:31 build): exe **110,727,376** sha
  `d2a21ca1…a7`, zip **38,860,450** sha `ca60e985…efb`, headless smoke on a fresh APPDATA (catalog
  18, Green Meadow, start screen, rc 0, no SCRIPT ERROR), extracted exe hash identical, and the
  GitHub raw URL serves that hash. Commit `624dfcc`.
- **Web redeployed**: pck **1,458,880** sha `06a4387a…ea5d`; site commit `e05efe3`, Vercel
  success, served `/game/index.pck` hash matches, `/play` boots with 0 console errors.

### The debt: the 48x64 map had left 44 suites red
`maps-taller` (merged as `d9fdfd6`) put **every cave in the top band (y≈4-5)** and moved the
start `[24,20]` -> `[24,40]`. The Keep needs `influence 8 + leash 7 + clearance 2 = 17` tiles of
clearance from a cave, so the old fixture blocks at y≈12-30 became illegal: **44 of 87 suites** were
red (baseline `ck-qa/logs/pristine-d9fdfd6/`: 4682 passed, 668 failed), and none of them because the
game was wrong. The game itself (and the shipped build) placed
the Keep on the new start area fine.

**The repair** (proven on `test_army`, 31/20 -> 77/0, then applied by four parallel workers to the
rest and re-run by hand): move the fixture block **down 20 rows** — every world cell in the old
build area +20 in y; `cam.set_cam(x, y+320)` so the block keeps its screen place; every
`tile(x, y)` click that aims at a fixture cell +20 in y; never shift caves, `map_data`, direction
vectors or footprint sizes; where a check needed a lake in the way, retarget it to a lake that
still is (west x11-16 y17-21, south x21-26 y32-35) rather than deleting or weakening it.

Repaired (all 0 failed, no `SCRIPT ERROR`, `ab7f221` + `e2c63e3`): achievements 30, army 77,
army_flags_orders 30, army_group_route 23, auto_jobs 317, building_hp 45, carriers 135,
desire_banner 113, desires 117, dungeon 155, finish_walls 16, g_key 18, impress 104, influence 48,
live_production 16, menu 60, neutral_camps 57, people_panel 51, phone_deck 342, phone_deck_states
301, phone_switch 43, phone_text 121, phone_touch_taps 16, research 56, save 60, save_v6 50,
save_v7 61, scene 38, sfx 159, shop 65, soldier_levels 55. `CHECKPOINT.md` (new) carries this state
and the recipe.

- **Full gate, final run** (`ck-qa/logs/final-1209b/`): **87 suites, 5608 passed, 0 failed, no
  `SCRIPT ERROR`, every rc 0.** That is the whole tree green on the 48x64 map for the first time
  since it landed (44 of those suites were red when the night began). Sim note: `north_raid_sim`
  PASS, `dungeon_sim` PASS, `burrow_sim` done; `raid_sim`, `map_sim`, `balance_sim`,
  `impress_sim`, `grow_sim` still measure the old 48x40 pacing — diagnosed in `CHECKPOINT.md`,
  they need a balance pass, not a fixture shift.

### Where things stand
`main` = the seven commits above, pushed to `Kazuta4545/CornerKingdoms`. The live web build and the
downloadable zip both contain the barracks flag-only work, the taller map with caves along the top,
and stage 4. `CHECKPOINT.md` lists what is next: settlements stage 5 (a won camp hands its
buildings over), the map editor's window (stage 2 of 6), and the camp's supply buildings still
being scenery.








## 8 armies of 10 (2026-12-11, Hermes/DeepSeek)

Jamie's stage 1 of the armies/raids work: "The player can have up to 8 armies (today 4),
each holding up to 10 soldiers (today 20)... The most soldiers all armies can hold
together stays 80 (8 x 10 = 4 x 20)." Armies are flags; a flag pulled off a Barracks roof
is still the only way to recruit. Housing and population limits are not part of this stage.
Branch `armies-8x10`, from main `735f890`.

### Step 1: baseline (this worktree, before any change)

- Fresh worktree: one `--headless --path . --import` (rc 0), no crash.
- Full gate, `ck-qa/logs/armies8x10-baseline/`: **87 suites, 5615 passed, 0 failed, no
  `SCRIPT ERROR`, every rc 0.** (CHECKPOINT.md's 5608 was the night before two more commits.)

### Step 2: the probe, measured before the change

`tests/probe_armies_perf.gd` (not `test_*`, so the gate skips it). It grows the map twice
(96 x 104), spawns 80 Shieldmen in the middle, packs them into as many armies of
`Armies.MAX_ARMY` as they fill, gives every army one move order to the far side of the map
and times `army.step(1/30)` over 300 ticks. Village mode and trees are on.

Before, on the untouched tree:

```
PROBE armies=4 size=20 soldiers=80 ticks=300 avg_ms=0.993 worst_ms=2.105 worst_tick=135 still_walking=80 map=(96, 104)
```

### Step 3: the limits (commit `846abec`)

`Armies.MAX_ARMIES` 4 -> **8**, `Armies.MAX_ARMY` 20 -> **10**, and
`Barracks.PULL_MAX := Armies.MAX_ARMY` (the constant, not a second 20), so one roof-flag drag
queues one army's worth. The 9th flag is refused with "At most 8 armies" (grid_view's own
message) and `resize` can never take a flag past 10.

Existing checks changed on purpose (none deleted, none weakened):

| check | suite | why |
|---|---|---|
| "four armies exist", "a fifth army is refused" | `test_armies` | the cap is 8 now: seven more armies are made, the 9th is refused with "At most 8 armies" |
| "dragging past every free soldier stops at 12", "12 in the army" | `test_armies` | one army stops at 10, not at the 12 free soldiers: now 10 in the army and 2 free |
| "dragging in to 4 lets 8 go", "its 4 soldiers are free again (9 free)" | `test_armies` | the free counts move with the smaller army: 6 go, 5 free at the end |
| "40 px asks for 18 men" -> "one pull holds at most 10" | `test_army_pull` | the count curve is untouched; `want` is now `mini(size_for_distance(40), MAX_ARMY)` and every 18 in the labels became `want` |
| "an 25 pull stops at 20" | `test_phone_deck_states` | `Barracks.PULL_MAX` is 10; the check reads the constant |

New checks: the 9th flag refused through the real click-and-drag with "At most 8 armies" on the
status line (`test_army_pull`), no flag grows past 10 (`test_army_pull` resize 99 -> 10,
`test_armies` ring test), `Barracks.PULL_MAX == Armies.MAX_ARMY` and 8 x 10 (`test_army_flags`).
Green after the change: `test_armies` 67, `test_army_flags` 43, `test_army_pull` 60,
`test_phone_deck_states` 301, plus `test_army` 77, `test_army_flags_orders` 30,
`test_two_barracks` 53, `test_army_group_route` 23, `test_army_route` 26, `test_phone_deck` 342,
`test_phone_turn` 66, `test_phone_text` 121, all 0 failed.

### Step 4: eight colours and the corner (commit `6afc834`)

- **The eight colours**, in order: `c2493a` red, `3f6fd8` blue, `4f9c46` green, `c9a227` gold
  (today's four, unchanged for armies 1-4), then `28b7c4` cyan, `d9558f` pink, `b07fe0` violet,
  `9ccc3c` lime. None is the raiders' / camp soldiers' purple (`6a3f74`), the HP bars' orange
  (`d9714a`) or the terrain greens/browns.
- **No two living armies share a colour.** `Armies.free_colour()` returns the first colour no
  living flag is using; `create`, `create_pending` and a hand-edited save with no colour all take
  it, so a disbanded army's colour comes back to the next flag.
- **The corner is a 4 x 2 grid.** `hud.flag_row` became a `GridContainer` with four columns: eight
  40 x 14 px buttons under the minimap, measured at x 93..256 and y 59..88 on the 256 x 256 screen
  (four in a row would be 327 px wide). The button, the 8 px font and the count are exactly what
  they were; the HUD is still flush with the right edge. The minimap is stretched to the row's
  163 px width, exactly as it already was with four flags (its picture stays 48 x 40 at the left).
- **The portrait deck carries all eight** (`phone_deck.MAX_FLAGS = 8`). With 8 flags and 4 fixed
  actions, `PhoneDeck.compute` makes two action rows of six and gives one grid row back, so the
  status and info lines still fit (checked on the iPhone 13 / SE / Pixel 7 plans).
- Tests: `test_armies` 73 (was 67: eight distinct colours, 1-4 unchanged, a freed colour reused);
  `test_army_flags` 49 (was 43: eight corner flags all inside the 256 x 256 screen, none
  overlapping, each tap area at least today's 40 x 14, the eighth still selects its army);
  `test_phone_deck_states` 309 (was 301: eight deck flags inside the deck, none overlapping, each
  at least the plan's button size, the info lines clear of them, the eighth selects).
- Shots (real window, `tests/armies8_shot.gd`, 8 armies of 10): `screenshots/armies8_corner.png`
  (256 x 256, two rows of four corner flags) and `screenshots/armies8_phone.png` (256 x 497
  iPhone 13 deck, six flags a row), with `_3x.png` copies. The old `hud_shot.gd` and
  `phone_deck_shot.gd` still run (they re-shot the same pictures; those were left as they were).
  Both were looked at: every flag has its own colour and a readable "10".

### Step 5: old saves (commit `2a8b82f`)

`Armies.split_oversized()`: after the flags load (and again from `main.apply_save` once the
dungeon worlds are in, since a flag's soldiers can be down there) a flag holding more than
`MAX_ARMY` gives up its furthest soldiers to a new flag of the same kind, `MAX_ARMY` at a time,
while there are fewer than 8 armies. Once the cap is reached the rest are set free (they defend
the town, as released soldiers always have). Every other field of a soldier (HP, rank, XP, tile)
is untouched and no unit is created or deleted: **no soldier is lost on load**. The split flags
take the first free colour and a walkable tile beside the old flag. The save format did not
change, so `VERSION` stays 14.

New checks in `test_save_v8` (three hand-made states on top of a real save, because a file
written today can never carry a 20-man flag):

| save | loads as | free |
|---|---|---|
| 1 army of 20 | 2 armies of 10 | 0 |
| 4 armies of 20 | 8 armies of 10 | 0 |
| 5 armies of 20 | 8 armies of 10 | 20 |

Each case checks the flag count, that no army holds more than 10, the kinds, that no two armies
share a colour, and that the soldier total is the same before and after the load.
`test_save_v8` 160 -> **187 passed, 0 failed**.

### Step 6: the probe, measured after the change

Same probe, same map, same 80 soldiers, now eight armies of ten:

```
PROBE armies=8 size=10 soldiers=80 ticks=300 avg_ms=0.949 worst_ms=3.029 worst_tick=0 still_walking=80 map=(96, 104)
```

| | armies | avg ms | worst ms |
|---|---|---|---|
| before | 4 x 20 | 0.993 | 2.105 (tick 135) |
| after | 8 x 10 | 0.949 | 3.029 (tick 0) |

The worst tick did not double (2.105 -> 3.029, x1.44): it is the first tick of the run, when
eight armies' worth of A* routes are built, not the steady state - the average actually fell a
little. Nothing for "Questions for Jamie".

### Questions for Jamie

None so far.

### Step 7: the full gate, green

`ck-qa/logs/armies8x10-final3/`: **87 suites, 5686 passed, 0 failed, no `SCRIPT ERROR`, every
rc 0** (baseline in this worktree: 87 suites, 5615 passed, 0 failed). The 71 new checks are
`test_armies` 57 -> 73, `test_army_flags` 41 -> 51, `test_army_pull` 50 -> 60,
`test_phone_deck_states` 301 -> 309, `test_save_v8` 160 -> 187.

One earlier full run (`armies8x10-final/`) had a single red: `test_raids_allsides`'s
"8 raids used 2 different sides [0, 3]". It is a random draw (`raids._choose_sides` excludes
only the previous raid's side and then picks uniformly at random), it touches no army code, and
the same suite passed **5 times out of 5** on the same tree straight after, then passed in the
next two full gates. A load-dependent/random flake, not this change.

### Report

Commits on `armies-8x10` (from main `735f890`): `7d3c634` probe, `846abec` limits, `8710233`
docs, `6afc834` colours and corner, `f402c0a` docs, `2a8b82f` old saves, `cd45f55` docs,
`b5e9659` README/header docs, `99090cc` docs, `5bb30f5` uid files, `546dd39` Q/E across eight.

- **Probe, before**: 4 armies of 20 -> `avg_ms=0.993 worst_ms=2.105` (tick 135).
  **After**: 8 armies of 10 -> `avg_ms=0.949 worst_ms=3.029` (tick 0, the first tick).
  The worst did not double (x1.44); the average fell slightly.
- **Screenshots**: `screenshots/armies8_corner.png` (256 x 256, two rows of four corner flags)
  and `screenshots/armies8_phone.png` (256 x 497 iPhone 13 deck, six flags a row), plus `_3x`
  copies. Both need a real window and were taken with one (`tests/armies8_shot.gd`); `hud_shot.gd`
  and `phone_deck_shot.gd` also ran windowed and still work.
- **The eight colours**: `c2493a` red, `3f6fd8` blue, `4f9c46` green, `c9a227` gold (the original
  four, still armies 1-4) + `28b7c4` cyan, `d9558f` pink, `b07fe0` violet, `9ccc3c` lime.
- **A real phone or the web build: NOT tested.** No browser, no export, no deploy: this stage
  only ran the headless gate and the two windowed screenshots. The portrait deck was exercised by
  its suites at the iPhone 13 / SE / Pixel 7 plans and by the windowed screenshot, not by a finger.

### Unverified

- Nobody has played eight armies by hand (mouse or touch): the corner/deck checks send events and
  measure rects, and the screenshots are of drawn state, not of a finger.
- The old-save split was checked by hand-built save states (a v14 file cannot hold a 20-man flag
  any more); no real pre-change player save with a 20-man army was loaded.
- The two new scripts' `--import` was run once on this worktree (rc 0); their `.uid` files are
  committed.

## Raids from four sides (2026-12-11, branch `raids-4sides`)

### Stage 2: every level reaches four sides (done, `ab177c0` + `fd3aa60`)

**Baseline** (`ck-qa/logs/raids-4sides-base/`, tree = `735f890` plus this branch's
test file): **87 suites, 5615 passed, 0 failed, no `SCRIPT_ERROR`, every rc 0.**
The gate ran while the new checks were being written, so its
`test_raids_allsides` line reads 43 passed / 9 failed: that red is exactly the new
checks below (the intended RED), and the same suite at `735f890` alone is
**33 passed, 0 failed** (`test_raids_allsides_pristine.log`).

#### Before: sides by level and growth, today's data

`stage 0` / `stage at 90 min` = `min(5400 / progress_every, stage cap)`.
Stage cap = `min(maximum_party - party_size, ceil((interval - minimum_interval) / interval_step))`:
Beginner 2, Intermediate 4, Expert 6.

```
level        growth   stage 0   stage at 90 min
beginner     0        1         1
beginner     1        1         1
beginner     2        2         2
beginner     3        2         2
beginner     4        2         2
beginner     5        2         2
intermediate 0        1         1
intermediate 1        1         3
intermediate 2        2         3
intermediate 3        3         3
intermediate 4        3         3
intermediate 5        3         3
expert       0        1         1
expert       1        1         4
expert       2        2         4
expert       3        3         4
expert       4        4         4
expert       5        4         4
```

Read: Beginner can never pass 2 sides (`max_sides 2`, `maximum_party 3`), Intermediate
stops at 3 and so never reaches four, and Expert's fourth side comes from the clock
(stage 6, ~18 min after the Keep) at growth 1 — the land does not decide it.

#### After: the same table with the new data

```
level        growth   stage 0   stage at 90 min
beginner     0        1         1
beginner     1        1         1
beginner     2        2         2
beginner     3        3         3
beginner     4        4         4
beginner     5        4         4
intermediate 0        1         1
intermediate 1        2         2
intermediate 2        3         3
intermediate 3        4         4
intermediate 4        4         4
intermediate 5        4         4
expert       0        1         1
expert       1        3         3
expert       2        4         4
expert       3        4         4
expert       4        4         4
expert       5        4         4
```

The column reads the same at stage 0 and at 90 minutes on every level: the clock
stops naming sides. Four sides first: Expert growth 2, Intermediate 3, Beginner 4;
each level goes up by exactly one side per growth step (Beginner 1-2-3-4,
Intermediate 2-3-4, Expert 3-4) and never drops.

#### The data change (no code change)

`scripts/raids.gd` `_faction_sides()` already expresses this schedule
(`sides + floor(stage / sides_every) + sides_growth x (growth - 1)`, capped at
`max_sides`), so only data moved:

| file | key | old | new |
| --- | --- | --- | --- |
| `data/hostile_settlements.json` (Intermediate base) | `sides` | 1 | 2 |
| | `max_sides` | 3 | 4 |
| | `sides_every` | 2 | 5 |
| `data/bots.json` Beginner | `sides` | (inherited 1) | 1 (named) |
| | `maximum_party` | 3 | 4 |
| | `max_sides` | 2 | 4 |
| | `sides_growth` | 3 | 1 |
| `data/bots.json` Expert | `sides` | (inherited 1) | 3 |
| | `sides_every` | 2 | 7 |

Plain `sides_growth` is 1 on every level (Expert's and the base's 1 is unchanged,
Beginner's 3 drops to 1). Nothing else in either file moved: `sides_every` on Beginner
(4), `max_sides` on Expert (4), every party size except Beginner's ceiling, every
interval, `progress_every`, `raid_side_distance` and the built-wall bonus keys are as
they were.

Beginner's `maximum_party` 3 -> 4 is the smallest ceiling that lets a party of four
fill four sides (a raid never uses more sides than it has raiders).
The three `sides_every` values are the smallest that keep the clock out of it:
Beginner 4 against a stage cap of 3, Intermediate 5 against 4, Expert 7 against 6,
so no stage reachable by minute 90 adds a side at any growth level.

#### Checks changed in `tests/test_raids_allsides.gd` (on purpose)

- **(b)** "growth 1, stage 0: one side" -> **two sides**: Intermediate's first
  expansion is two sides now, so the party is split one per side. The band and memo
  checks now use each raider's own `raid_side` (stronger: they used to assume every
  raider stood on `sides[0]`), and a new check asserts one raider on every side the
  raid names.
- **(c)** reworked for two-side raids: every raid records two distinct sides, 8 raids
  use all four, and consecutive raids share no side (with 2 of 4 sides the pool rule
  makes each raid the complement of the one before; the old check asked for >= 3
  sides used and >= 6 of 7 single-side changes).
- **(d)** "intermediate: the clan has learned to come from 3 sides" -> **2 sides at
  growth 1** (a third side needs growth 2 now). The ladder check compares
  `maximum_party` (4 < 9) and base `sides` (1 < 3) instead of `sides_growth`, which is
  1 on every level now.
- **(d), late raid**: this check was measuring the wrong level all along - `Bots`
  holds one global level and `_test_curve` ends on Expert, so the "intermediate" raid
  ran Expert's schedule (it passed before only because both happened to read 3
  sides). It now sets Intermediate back first and expects 2 sides.
- **(e)** unchanged (Intermediate growth 2, stage 2: 4 raiders over 3 sides) and
  still passes.
- **New (f)**: for every level and growth 0-5, at every stage up to the one reached by
  minute 90, four sides first appear at the design growth, the land alone gives four
  sides there (stage 0), no stage brings four early, sides never drop, and no raid
  asks for more sides than it has raiders. **New (g)**: at that growth a party of four
  puts at least one raider on each of the four sides.

#### Full gate after the change

`ck-qa/logs/raids-4sides-final2/` (re-run after the last test edit; the earlier
`raids-4sides-final/` gave the same totals): **87 suites, 5637 passed, 0 failed, no
`SCRIPT_ERROR`, every rc 0.** Against the baseline's **87 suites, 5615 passed, 0
failed** (the baseline run's own 9 red lines were the new checks before the data
moved, and `test_raids_allsides` grew 33 -> 55 checks).

Not verified here: a played game by hand, the export/zip/web build (not rebuilt, as
the stage says), and a bare wood-only town at growth 4-5 - the side spawn tiles come
from `raids.side_spawn_tiles()`, and a side whose whole band is walled (a wall is a
building, so never a free spawn tile) is skipped and simply not recorded in
`last_sides` rather than failing the raid. Worth watching when walls start covering a
whole side.


#### Sim check (not suites, run once each)

- `tests/north_raid_sim.gd`: **PASS** - raids at 300.1, 438.2, 576.3 and 702.4 s,
  3/3/4/4 raiders, Keep 150 HP, lowest 148, buildings 10 -> 10. Unchanged by this
  stage: the sim never grows the land, so it stays at growth 0 (one side, out of
  the cave), where the old and new data read the same.
- `tests/raid_sim.gd`: **FAIL**, the known taller-map fixture failure and not this
  change: the 3 cave raiders are killed 32.5 s after they reach the town with
  "damage to the target: 0 HP" (the 6 soldiers reach them first). The same run
  with the two data files checked out at `ab177c0` prints the identical line. Left
  alone, as the stage says.

### Questions for Jamie

**Can a wooden `wall` be upgraded to `stone_wall` in place? No - the player must
demolish it and build again.** Nothing in the tree converts a placed building:
`grep upgrade scripts/` only finds the Storehouse *save-format* migration
(`scripts/storehouse_upgrade.gd`, `main.gd` on load), which is not a player action.

- Placing on the wall's tile is refused while it stands: `Economy.try_place`
  (`scripts/economy.gd:242`) -> `check_place` -> `GridModel.can_place`
  (`scripts/grid_model.gd:75`), which needs every footprint cell `is_free()`, so a
  stone wall on top of a wooden one returns "Tiles blocked".
- The only way through is `Economy.try_remove` (`scripts/economy.gd:271`): a wall is
  removable (`check_remove`, `economy.gd:252` - the type sets no `removable: false`),
  `GridModel.remove_at` (`grid_model.gd:168`) frees the tile and drops its HP, and
  `refund_for` gives back `floor(cost x refund_fraction)` = floor(5 wood x 0.5) =
  **2 wood** (`data/buildings.json` economy.refund_fraction 0.5). The stone wall then
  costs 2 stone and needs the `stone_walls` tech (`data/techs.json`, tier 2, 30 wood +
  50 stone, 60 s; until then `Research.building_lock`,
  `scripts/research.gd:83`, shows "Research Stone Walls").
- The rebuilt wall comes back at full HP (70), not at the wooden wall's damaged HP:
  HP is per new building id (`scripts/building_hp.gd`), so every rebuild is also a
  free repair.

So "keep upgrading walls on every side" **needs a new feature** if Jamie wants the
tile to keep its place, its damage and its identity: an in-place upgrade (pay the
difference in cost, keep the cell, optionally keep the HP fraction). Today it is a
demolish + rebuild click on every segment, and the town loses 3 of each wall's 5
wood. Report only - nothing changed here.

## Texture detail pass, stage 1: ground, cliffs and walls (2026-12-11)

Jamie asked for more detail in the game's textures, keeping the 32x32 sprite size and the 32-colour
palette. All of it is in `tools/make_sprites.py`. Run `python tools/make_sprites.py` and the palette
check passes.

- **Ground of the three played maps** (meadow `grass_1..5`, `tundra/ground_1..5`,
  `volcanic/ground_1..5`). The flat colour with per-pixel speckle is replaced by soft tileable clumps
  (`_noise16` and `_mottle`: value noise that repeats every 16 px, ranked into 3 shades, with a light
  ordered dither). Each biome then gets its own small marks: grass blade tips and roots, snow wind
  ripples (`_ripple`), basalt cracks with a lit lip (`_crack`). Tiles 1 to 4 are each a quarter of
  the land, so their marks stay small. The bold ones (frozen pond, lava vent) are on the rare tile 5.
  - The noise mix leans on 2-4 px clumps. With bigger clumps, the same tile repeating under the
    game's grid line showed as a lattice in game (checked with `tests/art_shot.gd`).
- **Cliffs** (`tundra/rock_1..2`, `volcanic/rock_1..2`). These are now raised cells lit from the
  top-left (`_cell_map`, `_bevel_cells`): columnar basalt for volcanic, frost-covered rock for tundra.
  `rock_1` and `rock_2` share one wrapped cell layout and differ only inside, so a cliff block joins
  without seams. Volcanic cliff cells are a shade lighter than the ground, so the obstacle reads apart
  from walkable rock.
- **Walls, stone walls, gates** (all 16 join masks each, plus their toolbar icons). The wooden wall
  is sharpened logs with grain and log rings. The stone wall has cap stones, staggered brick courses
  with mortar, weathering and a speck of moss, plus a crenellated tower post. The gate has an iron
  band on the door. Every arm casts a ground shadow. All repeating patterns have a 4 px period so
  arms line up tile to tile.
- Other biomes keep the old ground (`RICH_GROUND = ("tundra", "volcanic")`). Buildings, units,
  icons and UI are unchanged in this stage.

Checks: palette check PASS; `test_walls` 48/0, `test_finish_walls` 16/0, `test_maps` 32/0, no
`SCRIPT ERROR`. No other suite reads these pixels; the full gate was not run for this art-only
change.

Next (if Jamie likes the direction): buildings (roof tiles, wood grain, stone courses, coloured
edges instead of black on the lit side), then units.

## Passover session: the two Hermes jobs and the texture pass merged (2026-12-11, Claude)

Brief: `C:\Users\jamie\prompts\ck-passover-2026-12-11.md`. Branch
`claude/passover-2026-prompt-7825dc`, from main `735f890`.

### Step 1: state check, review, merges (done, on this branch only)

- Both Hermes sessions had ended (`ws_orphan_reap`, the terminal tabs closed) after their
  final commits; neither was cut off mid-step. Armies: 12 commits ending `94d0a3a`.
  Raids: 3 commits ending `b459619`.
- Review of the armies diff (`armies.gd`, `barracks.gd`, `hud.gd`, `main.gd`,
  `phone_deck.gd`): no problems found. `Barracks.PULL_MAX` follows `Armies.MAX_ARMY`;
  `free_colour()` keeps colours unique; `split_oversized()` only changes each soldier's
  `army` id, so no soldier is lost. A soldier split out while inside a dungeon stays
  there under the new flag, which is how flags already behave. The flags show through
  the corner buttons in the screenshot because the HUD buttons are translucent (the
  HUD is a CanvasLayer, so world flags cannot draw over it); that was already so with
  four flags.
- Review of the raids diff: data only, as briefed. Beginner `maximum_party` 3 -> 4 is
  the one balance number outside the sides keys, and it is needed (a raid never uses
  more sides than it has raiders).
- Merged in the brief's order: armies, raids, textures. Each merge had one conflict,
  `PROGRESS.md` (every branch appended a section); resolved by keeping all three
  sections in merge order.
- Gates (`ck-qa/logs/`): `passover-1211-armies` **87 suites, 5686 passed, 0 failed**;
  `passover-1211-raids` **5708 / 0**; `passover-1211-textures` **5708 / 0**. No
  `SCRIPT ERROR`, every rc 0. The flake Hermes saw once (`test_raids_allsides` "8 raids
  used 2 different sides") did not come back: 8 runs out of 8 green, 55/0 each.
- Palette check on the merged tree: 685 PNGs, PASS.

### Shadow fix, first look (for step 3)

A contact sheet of ten buildings on grass, snow and basalt, with four shadow options:
the baked `green1` shadow of today, the palette `shadow` colour baked, and a runtime
black silhouette at 30% (offset 1,1) and 35% (offset 2,2). The green halo is plain on
snow and basalt; the palette colour reads as a heavy outline on snow; the runtime
silhouette reads as a shadow on all three. Leaning to the runtime one: it needs a
shadow pass in `grid_view._draw` (all shadows first, then all buildings, because
buildings are drawn in id order, not by position) and the same in `trees.gd`, and the
`cv.shadow()` calls come out of `tools/make_sprites.py`. The palette check forbids
semi-transparent pixels, so a baked translucent shadow is not an option. To confirm in
game on all three maps.

### Jamie's answers (2026-12-11)

- Merge and push: done. `main` fast-forwarded to `da8e88f` and pushed.
- Download Pixelify Sans: yes (done, step 2 below).
- In-place wall upgrade: **queued** as a Hermes job after construction (both touch
  building placement). Listed in `C:\Users\jamie\prompts\ck-armies-raids\00-PLAN.md` (row W)
  and the passover file.
- Expert sides: **smooth it**, 1-2-3-4 like Intermediate (done, `0484e62`).

### Expert sides smoothed (`0484e62`)

`data/bots.json` Expert `sides` 3 -> 2: Expert now gains one side per growth, four at growth
3, exactly like Intermediate; Expert stays harder through its parties (9 raiders every 54 s
at 5000 s, against Intermediate's 6 every 102 s). `test_raids_allsides`, on purpose:
`FOUR_SIDES_AT` expert 2 -> 3; "expert overwhelms" asks for at least Intermediate's sides
(they are equal at growth 1 by design) and a new check pins Expert's two sides there.
56 passed, 0 failed; `test_bots` 34/0, `test_raids` 42/0, `test_hostiles` 30/0,
`test_settlement_build` 35/0.

### Step 2: Pixelify Sans (`cb0aa55`)

- Files: `assets/fonts/pixelify_sans/PixelifySans-Variable.ttf` (79,160 bytes, from
  `github.com/google/fonts` `ofl/pixelifysans/PixelifySans[wght].ttf`) and its `OFL.txt`
  (4,488 bytes). Credited in README, which now says the font is the one non-CC0 file.
- Import: antialiasing off, hinting normal, subpixel positioning off.
  `project.godot` `gui/theme/custom_font` = `pixelify_ui.tres`, a FontVariation with
  `spacing_top = -1`. That sets `ThemeDB.fallback_font` too, so `grid_view` and
  `float_text`, which draw text themselves, use it without a code change.
- Size: the font is drawn on a grid of about 91 units per 1000 (1/11 em), so 10 and 11
  put every stroke on whole pixels (7 px capitals); 8 and 9 lose strokes (e reads as o,
  B as G). 10 is the narrower: `UiKit.FONT_SIZE = 10`, and every other size constant
  (pause menu, start screen, toolbar, float text, grid labels, HUD, people and research
  panels) now reads it. The portrait start screen uses 11 (was 12, which is off the grid).
- Height: the font is 13 px tall at 10 px; the trim makes it 12, exactly what Open Sans 8
  was, so the phone deck's 2-line status (25 px) and info (24 px) boxes still hold two lines.
- Width: about a quarter wider than Open Sans 8. What had to move, each on purpose:
  - quest `wood` title "Storehouse + Woodcutter" -> "Chop and store wood": the old title
    with "10/10" was 153 px in a 134 px line. `test_tutorial_quests` checks follow it.
  - people panel: the Auto skin 22 -> 28 px and Always 48 -> 58 px ("Always OFF" is 53 px);
    the Always tooltips lost a word to fit the 204 px info line. `test_auto_jobs`'s
    "drawn as before" sizes follow.
  - `test_phone_deck`'s stand-in two-line hint is one phrase shorter (three lines in the
    wider font). The real touch hints are checked by `test_phone_text`, which passed as is.
  - `test_start_screen`'s desktop look reads `UiKit.FONT_SIZE` instead of 8.
  - Found by the full gate (`passover-1211-font`: 5705 passed, 4 failed), fixed in the
    next commit: the desire panel 200 -> 224 px (`data/desire_banner.json`, it was 108 px
    tall, over its 100); pause menu and start screen buttons 72 -> 84 px ("Click to
    confirm" widened the menu between the two Load clicks) and the confirm message is
    now "Click again: this game is lost" (two lines); the research panel 212 -> 236 px
    ("Needs Better Farms + Lookouts" is 156 px). `test_start_screen` 72 x 13 -> 84 x 13.
- Tried and dropped: a 1 px narrower space. Words ran together ("noslots:builda Farm").
- Desktop status line: it is one clipped line, as before; the start hint "Place your Keep
  (free). Arrows/WASD scroll." now loses its last character to the toolbar icons.
- Before and after screenshots (real window): `C:\Users\jamie\prompts\ck-armies-raids\font-shots\`
  (`before/`, `after/`, `cmp_*.png`). The repo's own screenshots were left as they were.
- **For Jamie:** in Pixelify Sans, 5 looks like S ("256" reads "2S6"), Z like 2, and B is
  rounded on the left. Google's own preview draws them the same, so it is the design.

### Step 3a: buildings and trees lit, shadows drawn by the game (`ce04507`)

- `tools/make_sprites.py`: no sprite bakes a ground shadow any more (the green `green1`
  band that showed round buildings on snow and ash). `finish(cv)` ends every building,
  tree stage and camp hall: `Canvas.light()` (edge pixels facing the top or left one
  step up their colour ramp, facing the bottom or right one step down), then
  `outline(lit=True)`: the outline on the top-left takes a dark shade of the colour it
  borders instead of black, never lighter than step 2 of its ramp (`LIT_EDGE_MAX`), so a
  pale stone lip keeps a mid-dark edge on dark ground. Ramps live in `RAMPS`; a colour
  on several takes the first, and grey is listed before brown so white shades to grey,
  not tan.
- The game draws the shadow: `tex_cache.gd draw_shadow`, the sprite's own silhouette in
  black at 33% alpha, offset (1, 2). `grid_view._draw` now draws roads and ponds first,
  then every building's shadow, then the standing buildings (a shadow crosses a road,
  never a roof; buildings are drawn in id order). The building body moved, unchanged, to
  `_draw_building`; `building_texture` picks the frame for both passes. Walls keep their
  own baked shade. `trees.gd` draws a chunk's shadows before its trees (the shadow stays
  on the ground while a tree hops); `camps.gd` draws the camp hall's.
- 31 building sprites, 8 tree sprites and 15 toolbar icons changed; palette check PASS.
- Checked in a real window on meadow, glacier_teeth and ashfall_caldera:
  `C:\Users\jamie\prompts\ck-armies-raids\light-shots\` (`before_*`, `after_*`, `cmp_*`,
  `zoom_*`). Suites: test_scene 38, test_trees 115, test_neutral_camps 57, test_review 46,
  test_live_production 16, test_building_hp 45, test_walls 48, test_finish_walls 16,
  test_yards 74, test_storehouse 71, test_army_pull 60, test_two_barracks 53,
  test_army_flags_orders 30, all 0 failed.

Full gate on `ce04507` (`passover-1211-shade`): 87 suites, 5709 passed, 0 failed,
SCRIPT_ERROR 0.

### Step 3b: units lit from above, contact shadows, left-facing units in place

- `finish_unit(cv)` ends every unit frame (soldiers, archers, camp units, burrowling,
  skeleton, skeleton mage, boss), the villagers and the two train icons:
  `light(top_only=True)` (top edges one step up, bottom edges one step down; units flip
  to face left, so a top-left light would swap sides), then the black outline as before
  (small units need it on every ground). Purple's ramp is now outline/shadow/purple:
  before, it lit to red2 and the burrowling and skeleton mage came out red-edged.
- Contact shadow: `tex_cache.gd draw_contact_shadow`, a two-row see-through pill under the
  feet (black 33%, 7 then 5 px wide for an 11 px unit). `army.gd` draws every unit's first,
  then the units, so a shadow never falls on the unit behind; `walkers.gd` and
  `carriers.gd` do the same for villagers.
- **Bug found and fixed (old):** every left-facing unit was drawn one sprite-width (11 px)
  right of where it stands: `draw_texture_rect(tex, Rect2(tl.x + w, tl.y, -w, h))`, but in
  Godot 4 a negative width mirrors the sprite in place (the rect keeps its position). The
  shot showed an archer's HP bar and shadow over empty grass and the archer drawn into
  the soldier beside it. Now `Rect2(tl.x, tl.y, -w, h)`. It was the only such call.
- 41 unit frames, 6 villager frames, 3 icons; palette check PASS.
- Real-window shots, before and after, on all three maps:
  `C:\Users\jamie\prompts\ck-armies-raids\light-shots\units_*`, `cmp_units_*`, `uz12_row1.png`.
  On ash the contact shadow is faint (black on dark ground), as expected.
- Suites: test_army 77, test_army_flags 51, test_army_route 26, test_army_group_route 23,
  test_walkers 14, test_carriers 135, test_village_walking 27, test_dungeon 155,
  test_soldier_levels 55, test_hostiles 30, test_wall_archers_safe 20, test_wall_hold 22,
  test_neutral_camps 57, test_caves 29, all 0 failed.
- Full gate on `9cfca10` (`passover-1211-units`): 87 suites, 5709 passed, 0 failed,
  SCRIPT_ERROR 0.

### Jamie's answers: enemy overhaul (2026-12-11)

- Stats: **the proposal**. Orc warrior HP 12, damage 4, swing 1.4 s, speed 18. Orc archer
  HP 8, damage 3, range 4.5, shot 1.8 s, speed 18. Zombie HP 18, damage 2, swing 1.4 s,
  speed 12. Skeleton HP 7, damage 2, swing 1.0 s, speed 26. Bone Caller HP 6, damage 2,
  range 4.5, 1.6 s, speed 22. (Today: Burrowling 10/2/1.2 s/20, Skeleton 10/2/1.2 s/20,
  Bone Caller 8/2/1.8 s/18.) The pacing tune rebalances afterwards.
- Orc archers: **yes**. Raids and orc camps mix warriors and archers.
- Names: **Ironjaw Clan, from the Black Crag** (replaces the Northbarrow Clan and the
  North Burrow).
- A won orc camp: **same as today** (its land, walls and hall become the player's, plus
  the reward).

### Pushed (Jamie's OK)

`main` fast-forwarded `da8e88f..129ba31` and pushed: Expert sides, the font, the shading,
the unit flip fix and these notes.

### Stage E1: orc warrior, orc archer, zombie sprites (`456a7f9`)

- `UNIT_ROWS` in `tools/make_sprites.py` gains `orc`, `orc_archer` and `zombie` (11 x 12,
  frames 0-2 plus `_w` flash copies, `finish_unit` light). Orcs: olive skin, white tusks,
  red eye; the warrior has dark iron shoulders, a red war cloth and an axe, the archer a
  red bandana, bare arms, a leather vest and a bow. Zombie: pale grey skin with green rot,
  red eye, arms held out, torn blue rags. A green zombie was tried and dropped: it read as
  an orc in a shirt.
- 18 new PNGs, nothing else changed; palette check PASS. Seen in a real window beside the
  player's soldiers on all three maps (`light-shots/enemies_*.png`). Nothing uses them yet.

### Stage E2 launched (Hermes)

- Brief: `C:\Users\jamie\prompts\ck-enemies\E2-orcs-zombies.md`. Worktree
  `C:/Users/jamie/Documents/Projects for Deepseek/ck_enemies`, branch `enemies-e2`, made from
  `456a7f9` (main + the E1 sprites, so the job has the art).
- Decided in the brief beyond Jamie's answers, flagged for Jamie: raids mix two warriors to
  one archer (`"units": ["orc", "orc", "orc_archer"]`); an orc archer shoots soldiers from
  4.5 tiles but hits buildings and walls only from 1.5 (`building_range`), so walls still
  keep houses safe; camp guards take the orc numbers ("Orc Guard", "Orc Lookout"); internal
  ids (`north_burrow`, `northbarrow`, `camp_melee`, `camp_ranged`) stay for saves; old
  saves turn Burrowlings into zombies (cave guards) or orcs (the rest); the `burrowling`
  def stays as a stand-in for old tests.

### Next

1. When E2 reports: review the diff, rerun its suites and the full gate, then ask Jamie
   before merging.
2. Construction stage C1 launched (Hermes): brief `C:\Users\jamie\prompts\ck-construction\C1-sites.md`,
   worktree `C:/Users/jamie/Documents/Projects for Deepseek/ck_build`, branch `construction-c1`
   from main `129ba31`. C1: placing makes a site (cost still paid at once, the site builds
   itself over its build time), not working, raiders can destroy it, demolish refunds all
   paid, save version 15; off in tests unless `Construction.forced`. C2 (builders, paid as
   delivered) is briefed after C1 is reviewed. Runs alongside E2 (different code; 2.7 GB
   free with both).

### Jamie's answers: construction (2026-12-11)

- Build time: **from cost**, 4 s + 0.5 s per resource unit once the materials are there
  (house 12 s, farm 9 s, market 34 s, monument 144 s, a wall piece 2 s). The Keep and roads
  stay instant.
- Raiders **can** attack a site (low HP); a site they destroy is lost with what was
  delivered.
- Cancel or demolish a site: **everything delivered goes back** to stock.
- Walls: one trip carries materials for **6 pieces**.

### Jamie's message (2026-12-11)

- Day/night: **10-minute day, ON by default** ("auto activate it"), with a Settings switch.
- Job filler: **the Always switch starts ON in a new game** (done, `b15610c`: data
  `auto_jobs.json` `latch_on_new_game`; saves keep their own setting; test scripts start
  it OFF unless `AutoJobs.forced_start`, like trees and village mode). `test_auto_jobs`
  324 passed, 0 failed (7 new checks). Not seen in a real new game yet.
- Tutorials: **planned for later**: arrows pointing at what to do next on a first
  playthrough, with a "Skip tutorials" option. Listed in
  `C:\Users\jamie\prompts\ck-armies-raids\00-PLAN.md` (row U) and the passover file.

### Questions for Jamie

- None open. (Pixelify Sans: kept, pushed with Jamie's OK, which named the 5/S and Z/2 look.)


## Enemy overhaul, stage E2: orcs raid, zombies guard the caves, skeletons get faster

Branch `enemies-e2` (from `456a7f9` = main `129ba31` + the E1 sprites). The
brief: `C:\Users\jamie\prompts\ck-enemies\E2-orcs-zombies.md`.

### Step 1: baseline gate

Import ran clean in the new worktree; the full gate on the untouched tree
(`ck-qa/logs/enemies-e2-baseline`): **87 suites, 5709 passed, 0 failed,
SCRIPT_ERROR 0**, every rc 0. The brief's baseline (`9cfca10`: 87 / 5709 / 0)
reproduced exactly.

### Step 2: an archer raider hits buildings only from `building_range`

- `army.gd building_range_of(u)`: a unit's `building_range` when its data has one,
  else its `range`. Used where a unit hits a *building*: the in-range test in
  `_think_raider`, the wall siege (`_siege_wall`), and `building_approach_tile`
  (so the archer walks up to the wall instead of stopping 4 tiles short of the
  house behind it). Soldier combat still uses `range`, so an archer raider
  shoots a man 4.5 tiles away. Every other unit has no `building_range` and is
  unchanged.
- `_think_raider`: `dest == NONE` (no free tile to stand on at all, which is what
  a house inside a closed ring now gives an archer) counts as sealed, so it
  picks a wall and breaks it after `BREACH_AFTER` instead of walking away.
  Before this, only a *partly* reachable route was "sealed".
- `tests/test_enemies.gd` (new): an archer raider outside a closed wall ring
  never touches the House inside it but damages a wall section, and shoots a
  soldier 4 tiles away; a target with no walkable route makes it leave after
  20 s instead of freezing. Seen red first (house 0/40 at the time).
- Suites: test_enemies 9/0, test_walls 48, test_wall_hold 22,
  test_wall_archers_safe 20, test_army 77, test_attack_unreachable 8,
  test_army_route 26, test_hostiles 30, all 0 failed.

### Step 3: the new unit types and the orc raid mix

- `data/units.json`: `orc` "Orc Warrior" 12 HP / 4 damage / range 1.5 /
  1.4 s / speed 18 / aggro 4.0 / sprite `orc`; `orc_archer` "Orc Archer" 8 / 3 /
  4.5 / 1.8 s / 18 / aggro 5.5 / sprite `orc_archer`, arrow at speed 100,
  `building_range` 1.5; `zombie` "Zombie" 18 / 2 / 1.5 / 1.4 s / 12 / aggro 4.0 /
  sprite `zombie`. The `burrowling` def stays with a `_note` (no longer spawned;
  the suites use it as a stand-in).
- `data/hostile_settlements.json`: faction "Northbarrow Clan" -> "Ironjaw Clan",
  `"unit": "burrowling"` -> `"units": ["orc", "orc", "orc_archer"]`.
- `raids.gd faction_party_kinds(n)`: raider `i` is `units[i % size]`; a party of
  3 is two warriors and an archer, a party of 1 a warrior. The older single
  `unit` key is still read when `units` is missing (`data/bots.json` names no
  unit, so no level overrides the mix), and its code fallback is now `orc`.
- Suites: test_enemies 53/0, test_hostiles 30, test_raids 42,
  test_raids_allsides 56, test_bots 34, test_big_map 123, test_finish_walls 16,
  test_neutral_camps 57, test_tech_tree 125, test_impress 104, test_review 46,
  test_wall_hold 22, test_maps 32, all 0 failed.

### Step 4: zombies guard the caves, orcs hold the camps, skeletons are quick

- `data/caves.json`: `"enemy"` burrowling -> zombie; `raid_source.name`
  "North Burrow" -> "Black Crag" (id `north_burrow` kept: saves use it).
  `caves.gd`'s code fallbacks follow (zombie, "Black Crag").
- `data/village.json` camps (ids kept: saves use them): `camp_melee`
  "Camp Spear" 3 dmg / 1.1 s / speed 16 / sprite `camp_melee` -> "Orc Guard"
  4 dmg / 1.4 s / speed 18 / sprite `orc` (HP 12, range 1.5, aggro 4.0, side
  neutral unchanged); `camp_ranged` "Camp Slinger" 2 dmg / 1.5 s / speed 16 /
  sprite `camp_ranged` -> "Orc Lookout" 3 dmg / 1.8 s / speed 18 / sprite
  `orc_archer` (HP 8, range 4.5, aggro 5.5, arrow at 100, side neutral
  unchanged).
- `data/dungeons.json`: Skeleton 10 HP / 1.2 s / speed 20 -> 7 / 1.0 / 26;
  Bone Caller 8 / 1.8 / 18 -> 6 / 1.6 / 22. Damage, range, min_range, aggro
  unchanged; the per-level scaling is untouched.
- `tests/test_difficulty.gd` follows the cave guard now being a Zombie: the
  whole suite was written around a 10 HP / 2 damage enemy, so the numbers
  became 18 HP / 2 damage (100 %), 27/36 HP at 150 %/200 %, 9 HP at 50 %,
  14 at 75 %, and the hurt values were chosen even so the shares stay whole
  (12/18 -> 18/27, 4/18 -> 6/27). No rule changed, only the unit's numbers.
- `tests/test_neutral_camps.gd _test_scaling`: the old check
  `damage_of(g) == roundi(3 * 1.5) or g.kind == "camp_ranged"` pinned the
  Spear's 3 damage (and passed on the ranged branch by luck). It now pins an
  Orc Guard: 4 damage at 100 %, 4 x 1.5 = 6 at 150 %.
- `tests/test_dungeon.gd`: the sanity range "skeleton HP in 8-12" -> "6-12"
  (the design makes the Skeleton 7 HP).
- `tests/test_army.gd`: the sanity range "small whole-number HP (6-15)" ->
  "(6-20)" (the Zombie is 18 HP).
- `tests/test_enemies.gd`: the camp guards' data and numbers, the skeleton and
  Bone Caller numbers, the Black Crag name, and the live game (a fresh cave's
  wave is Zombies; a camp's 3 + 3 guards are orcs / orc archers at 12 and
  8 HP). 99 checks.
- Suites: test_enemies 99/0, test_difficulty 49, test_neutral_camps 58,
  test_dungeon 155, test_new_land 36, test_sfx 159, test_army 77,
  test_research 56, test_auto_defend 11, test_soldier_levels 55, test_maps 32,
  test_big_map 123, test_review 46, test_hostiles 30, test_tech_tree 125,
  test_wall_hold 22, test_impress 104, test_raids 42, all 0 failed.

### Step 5: old saves come back as the units that do those jobs now

- `army.gd LEGACY_KINDS` + `_migrate_legacy_unit`: a loaded unit of kind
  `burrowling` becomes `zombie` when its `cave` is not empty (a cave guard) and
  `orc` otherwise (a raider). Position, orders, path and waypoints are kept; its
  share of HP is kept on the new unit's max (5/10 -> 9/18), and `base_hp` /
  `max_hp` come from the new def x the difficulty (and the land's `mult`), as a
  fresh spawn would. No save version bump: `SaveGame.VERSION` stays 14 and the
  old fixtures load as before.
- `raids.gd load_state` no longer restores the faction `name` from the file (it
  is the data's "Ironjaw Clan"), so a save written as the Northbarrow Clan shows
  the new name; the id `northbarrow`, the source tile and the clock still load.
- `tests/test_enemies.gd`: every fixture in `tests/fixtures/` that holds a
  burrowling (phone_portrait, v7_plain, v7_village_basic) loads with no unit of
  that kind and each cave guard back as a Zombie in place; a synthetic save
  covers the "no cave -> Orc Warrior" branch (12/12 HP); an old clan name loads
  as the Ironjaw Clan with its id and stage. 112 checks.
- Suites: test_enemies 112/0, test_save 60, test_save_v2 42, test_save_v6 50,
  test_save_v7 61, test_save_v8 187, test_new_land 36, test_hostiles 30,
  test_raids 42 and all 10 phone suites, 0 failed.

### Step 6: every name the player reads

- `README.md`: "North raids / the Northbarrow Clan lives in the North Burrow" is
  now two lines: **Enemies** (Zombies guard the caves, Skeletons and Bone
  Callers hold the dungeons) and **Orc raids** (the **Ironjaw Clan** in the
  **Black Crag**, parties of **Orc Warriors** and **Orc Archers** that shoot a
  man from 4.5 tiles but must walk up to a wall, and the neutral camps held by
  their **Orc Guard** and **Orc Lookout**). "Clear every cave of the land (the
  North Burrow doesn't count)" -> "(the Black Crag doesn't count)".
- No player-facing old name is left in `data/*.json` (raids faction, cave
  `raid_source.name`, camp names, README); the ids `north_burrow`,
  `northbarrow` and the unit ids `burrowling`/`camp_melee`/`camp_ranged` are
  unchanged because saves use them.
- Tests whose *labels* named the old clan follow: test_big_map (2 checks and a
  header comment), test_finish_walls (a print), test_live_production (a
  comment). No check changed its rule.
- `tests/test_enemies.gd _test_old_names`: every `data/*.json` is parsed and
  every string value is searched for "burrowling", "northbarrow" and
  "north burrow" (case-insensitive). Keys (ids) and `_note` keys are skipped —
  the legacy `burrowling` def keeps its own name, which is why the walk stops
  at that key. Proved not vacuous by renaming the Black Crag back to "North
  Burrow" for one run: the check failed, then the data was restored.
- `tests/test_enemies.gd` is 138 checks; test_big_map 123, test_finish_walls 16,
  test_live_production 16, all 0 failed.

### Step 7: the two sims, before and after

Both still run (not suites: no PASS rule of their own beyond their banner).
"Before" = the same sims on the pre-E2 tree: `git archive 456a7f9` into
`%TEMP%/e2base` and imported there, so the worktree never changed branch.

- `tests/raid_sim.gd` (a party wiped in Hollow Crypt, 3 skeletons out):
  **before: FAIL** - the 3 raiders (2 skeletons, 1 bone caller at level 1) were
  killed before they touched the House (0 of 40 HP, over at 32.5 s).
  **after: PASS** - first hit at 26.7 s, the House's lowest is 32/40 (8 HP, 20 %),
  all 3 raiders killed, 0 soldiers lost, over at 51.8 s. The quicker skeleton
  (26 speed, 1.0 s swing) reaches the wall of soldiers and lands hits where the
  old one died first.
- `tests/burrow_sim.gd` (the clan's raids, one row per land size, 3 raids each):
  **after: 13 rows, "burrow sim: done"**. Every row is still 3/3 raids survived
  with 0 buildings lost; the only building lost is the 18-raider **stress row**
  (Keep destroyed, 6 soldiers lost), exactly as before. What changed is the
  soldiers the town loses - Orc Warriors hit for 4 every 1.4 s and the archers
  shoot from 4.5 tiles, where a Burrowling hit for 2:

  | Land (as today / raid on town) | soldiers lost before -> after |
  |---|---|
  | 0 | 0 / 0 -> 1 / 1 |
  | 1 | 1 / 0 -> 1 / 1 |
  | 2 | 0 / 0 -> 2 / 1 |
  | 3 | 0 / 0 -> 0 / 3 |
  | 4 | 0 / 0 -> 0 / 0 |
  | 5 | 0 / 0 -> 0 / 2 |

  Keep HP lands within 12 of the before run in every row (e.g. land 5 "as today"
  146 -> 138), and a rules tick with raiders alive is the same cost (244 -> 260
  us at land 0, 984 -> 991 us in the stress row). Party sizes and timing are
  unchanged (3, 3, 4 raiders; raids over after ~312/450/590 s).
- For Jamie: the raid_sim's PASS line now fires because the skeletons are
  quicker; the balance of the clan's parties moved in the soldiers-lost column
  only, which is the pacing stage's to tune.

### Step 8: full gate, green

`ck-qa/logs/enemies-e2-final2`: **88 suites, 5848 passed, 0 failed,
SCRIPT_ERROR 0**, every rc 0. Baseline (step 1): 87 suites, 5709 passed, 0
failed. The 139 new checks are `test_enemies` (138) plus one in
`test_neutral_camps` (57 -> 58).

The first final run (`enemies-e2-final`) was red in `test_map_grow`: its scan of
every data string for the Settlement flow's wording caught the word
"hostile_settlements.json" inside the `burrowling` `_note`. The note was
reworded (`60b0694`); the check is untouched.


## Report: enemy overhaul, stage E2

### Commits (branch `enemies-e2`, from `456a7f9`)

- `146d464` docs: PROGRESS for the E2 baseline gate
- `6e4e44e` feat(army): raiders hit buildings only from their building range
- `59ca856` feat(data): orc warrior, orc archer and zombie, and the Ironjaw
  Clan's mixed parties
- `383a615` feat(data): zombies guard the caves, orcs hold the camps, quicker
  skeletons
- `c133ac4` feat(army): old saves map a burrowling to the zombie or orc that
  replaced it
- `40f86ca` docs: the Ironjaw Clan, Black Crag and the orc, zombie and skeleton
  names
- `a2996c8` docs: the E2 sims, before and after
- `60b0694` fix(data): keep the word Settlement out of the burrowling note

### Gate

| | suites | passed | failed | SCRIPT_ERROR |
|---|---|---|---|---|
| before (`enemies-e2-baseline`) | 87 | 5709 | 0 | 0 |
| after (`enemies-e2-final2`) | 88 | 5848 | 0 | 0 |

### Numbers changed (old -> new)

| where | old | new |
|---|---|---|
| `orc` (new) | - | "Orc Warrior", enemy, 12 HP, 4 dmg, 1.5 range, 1.4 s, speed 18, aggro 4.0, sprite `orc` |
| `orc_archer` (new) | - | "Orc Archer", enemy, 8 HP, 3 dmg, 4.5 range, 1.8 s, speed 18, aggro 5.5, sprite `orc_archer`, arrow 100, `building_range` 1.5 |
| `zombie` (new) | - | "Zombie", enemy, 18 HP, 2 dmg, 1.5 range, 1.4 s, speed 12, aggro 4.0, sprite `zombie` |
| `burrowling` | spawned as cave guard and raider | kept as a def with a `_note`; nothing spawns it |
| raid party | `unit: burrowling` | `units: [orc, orc, orc_archer]`, raider i = units[i % 3] |
| cave guard (`caves.json enemy`) | burrowling | zombie |
| `camp_melee` | Camp Spear 3 dmg / 1.1 s / speed 16 / `camp_melee` | Orc Guard 4 dmg / 1.4 s / speed 18 / `orc` (12 HP, 1.5, aggro 4.0 unchanged) |
| `camp_ranged` | Camp Slinger 2 dmg / 1.5 s / speed 16 / `camp_ranged` | Orc Lookout 3 dmg / 1.8 s / speed 18 / `orc_archer` (8 HP, 4.5, aggro 5.5 unchanged) |
| `skeleton` | 10 HP, 1.2 s, speed 20 | 7 HP, 1.0 s, speed 26 |
| `skeleton_mage` | 8 HP, 1.8 s, speed 18 | 6 HP, 1.6 s, speed 22 |

No other number changed: party sizes, timings, rewards, per-level scaling,
difficulty maths and building HP are as they were.

### Texts renamed (file: old -> new)

- `data/hostile_settlements.json`: "Northbarrow Clan" -> "Ironjaw Clan" (id
  `northbarrow` kept).
- `data/caves.json`: `raid_source.name` "North Burrow" -> "Black Crag" (id
  `north_burrow` kept).
- `data/village.json`: "Camp Spear" -> "Orc Guard", "Camp Slinger" ->
  "Orc Lookout" (ids kept).
- `scripts/caves.gd`, `scripts/raids.gd`: the code fallbacks for those names
  (used only when the data is missing) follow.
- `README.md`: "North raids ... the Northbarrow Clan lives in the North Burrow"
  -> an **Enemies** line (Zombies, Skeletons, Bone Callers) and an **Orc raids**
  line (Ironjaw Clan, Black Crag, Orc Warriors/Archers with their 4.5-tile
  soldier range and 1.5-tile building range, Orc Guard/Orc Lookout camps);
  "the North Burrow doesn't count" -> "the Black Crag doesn't count".
- `tests/test_big_map.gd` (2 labels + header), `tests/test_finish_walls.gd` (a
  print), `tests/test_live_production.gd` (a comment): the old clan name in
  test text only.
- Kept on purpose: the cave place-name list in `data/growth.json` ("Burrow",
  "Warren"), the ids `north_burrow` / `northbarrow` / `burrowling` /
  `camp_melee` / `camp_ranged`, the `enemy_*` and `camp_*` sprites.

### Existing checks changed, and why

- `test_difficulty` (most of the suite): written around cave guards having 10 HP
  and 2 damage; cave guards are now Zombies (18 HP). Numbers and labels only:
  27/36 max at 150 %/200 %, 9 at 50 %, 14 at 75 %, hurt values 12/18 and 4/18
  chosen so the shares stay whole.
- `test_neutral_camps _test_scaling`: pinned the Camp Spear's 3 damage (it also
  passed by luck on its `or camp_ranged` escape). Now pins an Orc Guard: 4 at
  100 %, 6 at 150 %. One check added (`test_neutral_camps` 57 -> 58).
- `test_dungeon`: sanity range "skeleton HP in 8-12" -> "6-12" (the Skeleton is
  7 HP now).
- `test_army`: sanity range "small whole-number HP (6-15)" -> "(6-20)" (the
  Zombie is 18 HP).
- `test_big_map`, `test_finish_walls`, `test_live_production`: labels/comments
  that named the old clan. No rule changed.
- No check was deleted or weakened. `test_map_grow` was **not** changed: it
  caught my own `_note` wording, which was fixed instead.

### Sims

- `raid_sim`: before FAIL (0 damage to the House), after PASS (first hit 26.7 s,
  32/40 lowest, 3 raiders killed, 0 soldiers lost).
- `burrow_sim`: 13 rows, 3/3 raids survived everywhere, 0 buildings lost except
  the 18-raider stress row (Keep destroyed, as before). Soldiers lost went up in
  4 of 12 rows (orcs hit for 4 every 1.4 s and archers add 4.5-tile reach), Keep
  HP lands within 12 in every row, a rules tick is unchanged. Party sizes and
  timing are unchanged.
- Both sims were run on the pre-E2 tree too (`git archive 456a7f9` into
  `%TEMP%/e2base`, imported there); the worktree never changed branch.

### What I did NOT verify

- No real window: no screenshots of the orcs, zombies or the orc camps in game.
  The sprites' presence (frames 0-2 + `_w`) is checked, not how they look.
- The web build and the phone build were not rebuilt or run.
- `tests/burrow_sim.gd` prints its own table but has no PASS rule; its stress row
  still spawns Burrowlings (it reads the old `unit` key, which the data no longer
  has, so it takes the code fallback). Left as is: the brief says the sims are
  not to be fixed.
- `tests/north_raid_sim.gd` (the clan sim with its own town) was not run.

### Questions for Jamie

- The new `test_enemies` string scan skips the legacy `burrowling` def, because
  design 9 keeps that def and its display name. Every other string in
  `data/*.json` is checked. Say if you would rather the def's `name` change too.
- The opening Intermediate party is 2 raiders, and with `units = [orc, orc,
  orc_archer]` that is two Orc Warriors: the first Orc Archer only arrives with
  the third raider. Change the mix order if the archer should show up sooner.


### Construction, stage C1 (2026-12-11)

A building the player places first stands as a **building site** and becomes the building when
its build time has passed. The cost is still paid on placement and the site builds itself, so
the game stays playable; C2 replaces that with villagers carrying materials (paid as delivered)
and a reserved builder, C3 batches walls, C4 draws the site sprites.

- **Where it lives:** `data/construction.json` (all numbers), `data/buildings.json` (a new
  `"construction"` group with the type `site`, a non-menu group like `camps`; `building_catalog.gd`
  reads it into `extra_types`, so it never gets a toolbar button) and `scripts/construction.gd`
  (one per city, made by `town.gd`, with the `forced`/`on()` switch: ON in the real game, OFF in
  every `-s` script unless a suite sets `Construction.forced = 1`, exactly like Village / Trees /
  PhoneDeck).
- **Placement:** `economy.try_place` still runs `check_place` and pays `cost_of(type)`, then asks
  `construction.start(type, origin, paid)`: a site of the target's size goes down (its own type),
  or, for the instant types and the free types, the building itself. `start()` registers the site
  in `sites` **before** `model.place` (building_hp asks `max_hook` from its `building_placed`
  handler).
- **Completion:** `construction.tick(delta)` (called from `town.tick`, `delta` already x
  `Engine.time_scale`, pause stops it) calls `advance(id, delta)` — the ONE place that decides how
  far a site gets, which is where C2 adds "materials still missing" and "needs a builder". Done:
  the site leaves the grid (`model.remove_at`, its own `building_removed` fires) and the target is
  placed at the same origin **with a new building id**, so every normal placement signal fires and
  caps, jobs, walkers, influence, impress and the drawing all follow. `town.gd`
  `_on_site_finished` adds `impacts.spawn("builddust", ...)` and "House built!".

Build times (`base_seconds` 4 + `per_resource` 0.5 x the sum of the cost; tested for every type):

```
house 11.5   farm 9.0    storehouse 9.0   woodcutter 11.5   quarry 21.5   market 34.0
manor 31.5   watchtower 24.0   barracks 24.0   archery_range 24.0   research 34.0   monument 144.0
instant (0 s): keep, road, pond, wall, stone_wall, gate — and any type with an empty cost
```

- **Rules that only see finished buildings.** A site is a *different type*, and every rule reads
  the type of a building, so a site answers 0/no everywhere. Checked one by one in the suite:
  - `economy.gd` `population_capacity()`, `workers_used()`, `storage_capacity()`,
    `production_rates()`, `job_rates()`, `is_working()` — a site has no population, workers,
    storage or produces.
  - `economy.gd` `_touches_type()` / `_near_type()` (needs_adjacent, needs_near) — a Storehouse
    *site* is not a `storehouse`. Checked through `is_active()`: a finished Woodcutter beside a
    Storehouse site is idle.
  - `economy.gd` `check_place()` — the `unique` count is `model.count_by_type(type.id)`, so a
    Research site does not block a second Research **and** does not count as one when it stands.
  - `building_catalog.gd` `count_built()` — the counter behind the quests
    (`quests.gd` `_goal`/`_count`), the shop goals (`shop.gd`), the tutorial hints
    (`tutorial.gd` `_count`) and the achievements (`achievements.gd` -> `quests.goal_met`).
  - `research.gd` `has_building()` / `building_lock()` — a Research site neither allows studying
    nor unlocks techs.
  - `impress.gd` `standing()` and `territory.gd` `sources()` / `radius_of()` — a site has no
    `impress` and no `influence` (and no `hp` key, so `radius_of` cannot fall back to the
    default radius).
- **Site HP:** `building_hp.max_hook` (new: `func(id) -> int`, 0 = the type's own hp) asks
  `construction.max_hp_for`: `max(site_hp_min 10, round(target hp x 0.25))` — house 40 -> **10**,
  market 50 -> 13, manor 70 -> 18, quarry 50 -> 13, keep 150 -> 38, monument 120 -> 30 (a type
  with no hp at all gets the 10 minimum). `hp_mult` (Masonry) applies on top. Raiders pick any
  building with HP (`raids.pick_target`), so a site is a target: a destroyed site is gone with
  what was paid and its tiles are walkable again; `building_hp.damage` needs no change.
- **Demolish:** `economy.try_remove` asks `construction.record_of(id)` first and refunds
  `paid` in full (not `refund_fraction`); a finished building keeps the old half refund. Refunds
  still stop at the storage cap, as for any building.
- **Look** (temporary; C4 brings sprites): `grid_view._draw_site` draws a dirt pad
  (`brown2`) with a 1 px `brown1` frame, a 2 x 2 `brown3` post in each corner and a 2 px build bar
  along the bottom (`gold2` on `outline`), whole pixels, palette colours only. `is_flat()` returns
  true for a site, so it casts no shadow and roads/other shadows draw over it. A hit flashes a
  white frame like a wall.
- **Info:** `economy.building_status` returns `construction.status_text(id)` = "House: building
  60%" for a site, so the desktop status line and (the same text, mirrored) the phone deck's
  status line say it on a tap. The phone deck's *info box* still describes the picked build
  button: a tapped building has never had an info box of its own.
- **Saves:** `VERSION` 14 -> 15. The state gains the optional `"construction"` list
  (`[{target, origin, size, done, need, paid}]`, `save_game.gd._construction_ok` checks it). Sites
  are NOT in `"buildings"` (`town.save_state` skips the `site` type): `apply_save` puts them back
  from that list once the buildings stand, with new ids. A v14 save (and every fixture) has no
  `"construction"` and loads with no sites and every building complete.
- **Known, on purpose:** a site's own HP is not saved (a site saved at 4/10 loads at 10/10 — its
  progress and its paid cost are kept). And because the build limits only see finished buildings,
  two Research *sites* can stand at once and both finish (the design's wording, point 4).
  **Both changed in Claude's review (2026-12-11), see below.**
- **Tests:** `tests/test_construction.gd`, **139 passed, 0 failed**: the data and every build time;
  a House site (2x2, 15W paid at once, no population, still a site at 11.0 s, the House and its 4
  places at 11.5 s, the normal `building_placed`, build dust, 40 HP after); keep/road/pond/wall/
  stone_wall/gate instant; each rule above; site HP and `raids.pick_target`; destroyed = nothing
  back and free tiles, demolished = everything back (half once built); a mid-build save (5 s) that
  loads with its progress, its target and its HP, and finishes on time; every fixture loads with no
  sites and every saved building back; x2 in half the real time (hand-fed deltas *and* real frames
  with `Engine.time_scale = 2`), no progress while paused; `forced = 0` places at once.
- **Shots** (real window, meadow, `tests/construction_shot.gd`): a House site at 0% and one at 60%
  next to a finished House — `C:/Users/jamie/prompts/ck-construction/shots/site_1x.png`,
  `site_2x.png` (and `zoom_sites.png`, a 6x nearest-neighbour crop of the two sites).
- Commits: `54a9bf7` (feature), `45273fc` (the suite + the shot script), `0e4f77a` (impress 0) and this
  docs commit.
- Suites I re-ran by hand: test_construction 139/0, test_save_v8 187/0, test_armies 73/0,
  test_army_pull 60/0 (all SCRIPT_ERROR 0).
- **Not verified:** the site drawing on the phone layout and on snow / ash maps (only meadow, 1x
  and 2x, desktop); a real raid walking to a site and breaking it (only `damage()` and
  `pick_target` were exercised); the cost of a site on a big city (the per-frame loops are the
  same ones, every rule reads one more type).
- Full gate before (pristine `129ba31`, `construction-c1-baseline2`): 87 suites, 5709 passed,
  0 failed, SCRIPT_ERROR 0. After (`0e4f77a`, `construction-c1-final2`): 88 suites, 5849 passed,
  0 failed, SCRIPT_ERROR 0 (every rc 0). The first after-run (`construction-c1-final`) went red on
  one check only — `test_impress` "site has an impress value" — fixed by `0e4f77a` (`impress: 0`).

### Next

1. Jamie's OK to push `0484e62` (Expert), `cb0aa55` + `ebb82e7` (font), `ce04507` +
   `6561d5c` (shading), `9cfca10` (unit flip fix) and construction C1 (`54a9bf7`, `45273fc`).
2. Stage C2: villagers carry the materials (paid as delivered) and a builder is reserved — both
   go into `construction.gd` `advance()`, which is the only place a site advances today.
3. Stage C4 (Claude): the site sprites (dirt pad, posts, the bar) replacing `grid_view._draw_site`.

### C1's questions

- (Answered in Claude's review: a unique type's site now counts for "Only one ...", and a site's
  HP is saved. See "C1 review fixes" below.)


## Construction C1: Claude's review fixes (2026-12-11)

- **A unique type counts its site.** `economy.check_place()`: "Only one Research" now also when a
  Research *site* is going up (`construction.count_target(id)`). Before, two Research sites could
  both be placed and both finish, a second Research hall, which the game never allows.
- **A site's HP is saved.** `construction.save_state(building_hp.state)` writes `"hp"` per site;
  `main.apply_save` calls `construction.restore_hp(building_hp)` after `building_hp.load_state`
  (a site gets a new id on load, so building_hp's own save can't find it). `_construction_ok`
  checks the optional `"hp"` is a number. No version change: v15 is new on this branch.
- `tests/test_construction.gd`: 4 new checks, **143 passed, 0 failed**. `test_save` 60/0,
  `test_save_v8` 187/0, `test_building_hp` 45/0.


## Claude's review: E2 and C1 merged into the passover branch (2026-12-11)

Both are merged into `claude/passover-2026-prompt-7825dc`, **not into `main`** (that waits for
Jamie's OK).

- **E2 (`enemies-e2`, 10 commits `146d464..497d307`)**: read the whole code/data diff. Raiders
  hit buildings from `building_range_of()` (an orc archer shoots men at 4.5 but walks up to a
  wall at 1.5); a raider with no reachable tile at all now counts as walled in and breaks a wall;
  old saves map `burrowling` to zombie (cave) / orc (raider) keeping its share of HP; the clan
  name follows the data. Old checks changed only to the new numbers (HP range 6-20 for the
  zombie's 18, skeleton 6-12 for its 7, zombie instead of burrowling in the difficulty sums,
  the Orc Guard's 4 damage). Reran in its worktree, all 0 failed / 0 script errors:
  test_enemies 138, test_raids 42, test_raids_allsides 56, test_hostiles 30,
  test_neutral_camps 58, test_dungeon 155, test_difficulty 49, test_army 77, test_walls 48,
  test_wall_hold 22, test_caves 29, test_save 60, test_save_v7 61, test_attack_unreachable 8,
  test_army_route 26. Seen in a real window (meadow): an orc camp (3 Orc Guards, 3 Orc
  Lookouts), 7 zombies at a cave, a 3-raider party (2 warriors + 1 archer):
  `C:\Users\jamie\prompts\ck-enemies\shots\e2_ingame.png`.
- **Gate after merging E2** (log `passover-1211-e2merge`): **88 suites, 5855 passed, 0 failed,
  SCRIPT_ERROR 0** (E2's 5848 + the job filler's 7).
- **C1 (`construction-c1`, `54a9bf7..0e4f77a` + Claude's `a45bb64`)**: read the whole diff.
  Sites live in one place (`construction.gd`, `advance()` is C2's hook); every rule that counts
  buildings sees a site as its own type `site`, so it gives nothing until finished; save v15.
  Claude fixed the two things C1 left as questions (a unique type counts its site; a site's HP
  is saved), see "C1 review fixes" above. C1's shots: `C:\Users\jamie\prompts\ck-construction\shots\`.
- **Gate after merging C1 too** (log `passover-1211-c1merge`): **89 suites, 6000 passed, 0 failed,
  SCRIPT_ERROR 0, every rc 0.**
- **Day/night look prototype** (Claude, not in the game): a screen shader over the world only
  (multiply tint + saturation + brightness cap), warm window glows drawn after it, the HUD
  untinted. Phases: day 1/1/1 sat 1; dusk 1.04/0.88/0.76 sat 0.85 cap 0.95; night
  0.52/0.60/0.92 sat 0.30 cap 0.62; dawn 0.98/0.92/1.02 sat 0.85 cap 0.97. Shots:
  `C:\Users\jamie\prompts\ck-daynight\shots\daynight_proto.png`; script
  `C:\Users\jamie\prompts\ck-daynight\proto_daynight_shot.gd`. Notes for the brief: the night
  layer must sit just above the world and under every UI panel (the quest box got tinted in the
  prototype); Ashfall at night is the darkest map, so check it stays readable.
- **Not verified:** E2 and C1 on the phone layout and on the web build; a real raid walking to
  a building site in a real window; north_raid_sim after E2; the job filler starting ON in a
  real new game (the suite checks it, no window run).


### Jamie's answers after the review (2026-12-11)

- **Merge and push**: yes (E1 sprites, E2, C1, the job filler, notes, and Hermes's `aef6594`
  gate runner that was on local `main`).
- **First raid: warrior + archer.** `hostile_settlements.json` `units` is now
  `["orc", "orc_archer", "orc"]`: 1 raider = a warrior, 2 = a warrior and an archer, 3 = two
  warriors and an archer, 6 = 4 and 2 (still 2:1). The one check that pinned the old order
  (`test_enemies` "a party of 3") now expects the new order, on purpose; 2 new checks (a party of
  2, a party of 6). Suites after the change, all 0 failed / 0 script errors: test_enemies 141,
  test_raids 42, test_raids_allsides 56, test_hostiles 30, test_big_map 123,
  test_neutral_camps 58, test_wall_hold 22, test_walls 48, test_wall_archers_safe 20,
  test_difficulty 49, test_construction 143. (No full gate after this one data change.)
- **C2 builders:** materials come from the **nearest Storehouse that has them (the Keep if
  none)**, and a site builds **only while its builder is working on it** ("Needs a builder"
  otherwise).


### Pushed, and C2 launched (2026-12-11)

- `main` merged with this branch (`fa41c2e`, which also carries Hermes's `aef6594` gate runner)
  and pushed: `129ba31..fa41c2e`.
- **Construction C2 (builders)** running in Hermes (deepseek-flash): worktree
  `C:/Users/jamie/Documents/Projects for Deepseek/ck_build2`, branch `construction-c2` from
  `fa41c2e`, brief `C:\Users\jamie\prompts\ck-construction\C2-builders.md`, terminal tab c2.
  Claude's calls in the brief (marked there): placing still needs the full cost in stock but takes
  nothing; with nobody idle the builder comes from the biggest job (farmers last); a load in hand
  for a destroyed site goes back to the stock; builder load 10; save version 16.
- **Day/night D1** running in Hermes (deepseek-flash): worktree
  `C:/Users/jamie/Documents/Projects for Deepseek/ck_daynight`, branch `daynight-d1` from `fa41c2e`,
  brief `C:\Users\jamie\prompts\ck-daynight\D1-day-night.md`, terminal tab c1. Prototype v2
  (night lighter than the dungeon, banded light pools): `C:\Users\jamie\prompts\ck-daynight\shots\daynight_proto2.png`.
- **Still to do (Claude):** review C2 and D1 when they finish (merge to this branch only, no push
  without Jamie), C4 site sprites + `job_builder` icon, update `03-pacing-measure.md`'s start
  condition, then brief C3 (walls, 6 pieces a trip).

## Construction, stage C2 (2026-12-11)

A building site no longer builds itself: one villager is the town's **builder**, it fetches
materials from the nearest Storehouse (the Keep when there is none), carries them to the site
and builds while it stands there. The stock drops as a load leaves the depot and a site can
only be as far along as what it has delivered. Brief: `C:\Users\jamie\prompts\ck-construction\C2-builders.md`.
Stage C1 (sites, instant types, site HP, save 15) is the base; C3 batches walls, C4 draws the sites.

### Step 1: baseline gate

Full gate on this worktree's start commit `fa41c2e` (log `ck-qa/logs/c2-step1-baseline`):
**89 suites, 6002 passed, 0 failed, SCRIPT_ERROR 0, every rc 0** (the brief's 6000 plus
`test_enemies`' two new checks). Runner: `tools/gate_c2.sh <name>` (the COMMON gate, pointed at
this worktree instead of the main tree).

### Step 2: the builder job and the always-one-builder rule (design 1-2)

- `data/jobs.json` gains `builder` (Builder), listed **last** (ties for "the biggest job" go to
  the last listed, so the farmers are the last to be taken from); its icon is `job_miner` until
  C4 draws `job_builder` (noted in the file's info). `data/construction.json` gains `builders: 1`,
  `builder_load: 10`, `builder_dust_seconds: 1` and `builder_items` (resource -> the sprite over a
  carrier's/builder's head).
- `scripts/jobs.gd`: `slots("builder")` asks the new `builder_slots_fn` hook (a method Callable,
  so the pool holds nothing back); `ensure_builder()` fills the job as far as its slots go at
  once, whatever the Always switch says: an idle villager first, else one from the job with the
  most people (`_biggest_job`, a tie to the last listed). Slots 0 -> the builder goes back to
  idle. `can_remove("builder")` refuses ("The builder is needed at the site") while a site waits.
  It runs in `jobs.tick` (before the Always filler, which never picks it: it offers no slot a
  building works in) and at the end of `economy.try_place`.
- `scripts/construction.gd`: `builder_count()`, `builder_load()`, `builder_slots()`
  (`builders` while any site waits, else 0). `town.gd` wires `jobs.builder_slots_fn`.
- **The People panel has no builder row**: a 6th job row is 23 px and would make the panel 213 px,
  past the 190 px it may be (`test_auto_jobs` checks it ends above the toolbar). The builder is
  not the player's to assign anyway (the town fills it at once and the minus is refused), so the
  panel's status line now counts it: "Pop 8/10  Idle 2  Builder 1".
- `tests/test_builders.gd` (new, Village mode, 36 checks): the job, the slots, the idle-first
  pick, the tie (woodcutter) and the clear-biggest pick (farmer), the refused minus, and back to
  idle with no site. Seen red first (6 failed plus the missing `builder_slots`).
- Existing checks changed: `test_desires` "a mood for every job group" 5 -> 6 groups (the builder
  is a job group with a mood like any); `test_auto_jobs` iterates one job row fewer (328 checks
  instead of 334) and its panel check passes at 189 px.

### Steps 3-4: paid as delivered, the trips, building, and what a site says (design 3-7)

- **Placement takes nothing.** `economy.check_place` still wants the whole cost in stock;
  `try_place` then only puts the site down (`construction.start(type, origin, cost)`), so the stock
  may go elsewhere afterwards and the site waits. A site's record keeps `cost` (what it will need)
  and `delivered` (stage C1's `paid`, now grown a load at a time).
- **`scripts/builders.gd` (new, village mode only, drawn like a carrier):** the one builder walks
  to the nearest depot by walking cost (`carriers.route_for`, roads cheaper; the Keep when no depot
  can be reached), takes one load (data `builder_load` 10, less when the site needs less or the
  stock has less) of the site's most-missing resource the stock has -- **the stock drops as the load
  LEAVES the depot** -- walks to the site with the item over its head (`builder_items`: wood is a
  log), hands it over on arrival and builds while it stands there (`builddust` about once a second,
  `builder_dust_seconds`). It serves the lowest site id first and skips a site whose missing
  materials are all out of stock; then it goes to another site that can be served, and with no site
  at all it is idle. A site whose way in is sealed takes the carriers' route from its other door
  (a pocket must not stop it).
- **`construction.advance()`** now gains the delta only while `builder.working_at(id)` (the builder
  stands there) and never past `need x delivered fraction`: the builder delivers, builds up to what
  is delivered, fetches again. The seconds stay C1's formula.
- **What a site says** (`status_lines`, one line each; `status_text` joins them with two spaces):
  "House: building 40%", then one of "Needs a builder" (nobody in the pool can be spared),
  "Waiting for Wood" (a missing resource is out of stock: the first one) or "Builder on the way",
  then "Wood 10/15" for what has arrived. The desktop status line and (new) the phone deck's info
  box show them: a tap on a site sets `main.peek_site`, the deck's `_refresh_info` packs the lines
  into the two-line box (`phone_deck._peek_site_text`), and `_show_selection_status` clears it.
- **Losing a site:** demolished -> `economy.try_remove` refunds `delivered` and builders.gd returns
  a load in hand to the stock; destroyed by raiders -> `delivered` is lost, the load in hand comes
  back (it never arrived). The builder then picks the next site or goes idle.
- **Saves: `VERSION` 15 -> 16.** A site saves `cost` + `delivered` (a version 15 entry's `paid`
  loads as fully delivered, keeping its progress); the city gains the optional `"builder"` key
  `{site: [x, y], res, load}` while a load is in the builder's hands (`SaveGame._builder_ok`). On
  load the builder re-walks the last leg from the depot's door, so nothing is lost or doubled; a
  site that is gone gives the load back to the stock.
- `tests/test_builders.gd` now 116 checks (trips and the stock timing, stock at 0, two sites, a
  site skipped for the next, demolish vs a raid, a save mid-trip, a version 15 site, pool 0, the
  tap/status/phone lines); `tests/test_construction.gd` 159 (rewritten around the builder).

### Step 6: the look, and how long it takes

- Shots (a real window, meadow, `tests/builders_shot.gd`; the view is the meadow's start area,
  because the map's top-left is a cave's no-build ring):

```
C:/Users/jamie/prompts/ck-construction/shots/c2_carrying.png  the builder on its way with a log
C:/Users/jamie/prompts/ck-construction/shots/c2_working.png   the builder at the site ("House: building
                                                              13%  Wood 10/15") with the bar at 13%
C:/Users/jamie/prompts/ck-construction/shots/c2_waiting.png   a second site: "House: building 0%
                                                              Waiting for Wood"
```

- Build times with ONE builder, on the meadow, a Storehouse 6 tiles from the site, plain grass
  (no roads), plenty of stock (`tests/probe_build_times.gd`, game seconds; at x2 half of it in
  real time):

```
house     33.7 s  (2 loads, 11.5 s of work + 2 round trips)
market    91.8 s  (6 loads, 34.0 s of work + 6 round trips)
monument 297.0 s  (28 loads, 144.0 s of work + 28 round trips)
```

  A round trip is 12 tiles of walking at 18 px/s (about 10.7 s), which is where the rest goes; a
  nearer Storehouse, roads (`walk_cost`, `walk_speed`) or more builders would cut it.

### Step 7: the full gate, and every existing check this stage changed

Gate after the stage (log `ck-qa/logs/c2-step7-final`, the last commit of the branch):
**90 suites, 6142 passed, 0 failed, SCRIPT_ERROR 0, every rc 0** (the run before the last two
touch-ups, `c2-step7-gate2`, was 90 / 6140 / 0 / 0; `c2-step7-gate`, before the people panel
row fix, was red on that one check). Before it (`c2-step1-baseline`, this worktree's start commit
`fa41c2e`): 89 suites, 6002 passed, 0 failed. The first after-run (`c2-step7-gate`) was red on
one check only, `test_people_panel` "a row per job plus Idle", which the builder row made wrong;
fixed as listed below.

Existing checks changed, and why:

- `tests/test_construction.gd` (143 -> 159 checks; Village mode ON now, the builder is a villager):
  "the 15 Wood were paid at once" -> nothing is paid at placement; the two timed lines (52% at
  6 s, the House at 11.5 s) -> a tick-by-tick watch that progress never passes the delivered
  fraction and never moves while the builder is away, then "the House stands"; `run(20)` /
  `run(11.5)` -> `run_until(...)` (the builder has to walk); `e.workers_used() == 0` ->
  `e.jobs.filled(farm site) == 0` (in village mode the builder is an employed villager); the
  Storehouse spot `spot(1x1)` -> `spot(storehouse.size)` and "adds 50" -> adds the data's storage
  (the village Storehouse is 2x2, 200); "the finished Farm produces" now assigns a Farmer first
  (village mode needs a worker); the site-HP table: the Monument is 30 and the village Storehouse
  20 (both exist in village mode, they used to be "no hp" types); the `is_active` half of "a
  Storehouse site does not meet a Woodcutter's needs_adjacent" is gone (village mode gives the
  Woodcutter no such rule: it wants trees, and trees are off in this suite) while both direct
  helper checks and a data check stay; the refund test now demolishes after one load arrived and
  leaves Food out of the exact sums (villagers eat it as the clock runs); the save test: version
  16, `cost` + `delivered` instead of `paid`, "finishes on time" -> a run-until loop; the x2 rig
  gets a stub builder (advance() needs one) and a fully delivered site.
- `tests/test_desires.gd`: "a mood for every job group and Idle" 5 -> 6 groups (the builder has a
  mood like any job).
- `tests/test_auto_jobs.gd`: one job row fewer in the panel checks (328 checks instead of 334);
  the panel stays 189 px.
- `tests/test_people_panel.gd`: "a row per job plus Idle" -> "a row per job plus Idle (the builder
  has none)" + "no builder row": a 6th 23 px row makes the panel 213 px, past the 190 px it may be
  and under the toolbar.
- `tests/test_armies.gd`, `tests/test_army_pull.gd`, `tests/test_save_v6.gd`, `test_save_v7.gd`,
  `test_save_v8.gd`: "save version is 15" -> 16.

- One more rule found while reviewing: the builder gives a load in its hands back to the stock
  when it stops being the builder (a villager leaving the town can take the count to 0 for a
  tick), so no materials vanish.
- Not verified: the phone layout in a real window (only `phone_deck._peek_site_text()` in
  `test_builders`); a real raid destroying a site (only `building_hp.damage`); the web build; the
  cost of the builder on a big city (one extra tick and a couple of A* searches per trip).

## Day and night, stage D1 (2026-12-11, branch `daynight-d1`, from main `fa41c2e`)

The town's 10-minute day. Looks only: no rule, timer or number reads the clock.
`scripts/day_night.gd` (one per game, the `forced` / `on()` pattern of village.gd),
`assets/shaders/day_night.gdshader`, numbers in `data/day_night.json`.

- **The clock**: 600 s of game time (day 360, dusk 60, night 120, dawn 60). Each phase's
  values are reached at the middle of its span and blend linearly into the next phase's
  middle (day 180, dusk 390, night 480, dawn 570), so nothing jumps; the cycle wraps both
  ways. It follows `Engine.time_scale` (delta is already scaled) and stops while paused.
  A new game starts at 0 s, which is 30 s past the dawn's middle: the first minutes carry a
  slight dawn afterglow (pool 0.26 vs the dawn's 0.30) and the day is exactly untinted from
  180 s on.
- **The look**: a full-screen ColorRect on **CanvasLayer 1** over the world canvas (0) with
  `hint_screen_texture`: grey-shift x sat, multiply by the phase tint, cap at `lift`; up to
  `max_lights` (64) warm light pools in the dungeon's two stepped bands (inside 0.55 r: 0.8,
  inside r: 0.4), bringing the day colour back warmed. Lights: keep 30 px (centre + 8 px
  down), house 14 (+10), manor 18, watchtower 24, barracks 16, archery_range 16 — the four
  with no offset in the brief use the house's +10 (Claude's choice); culled to the screen,
  settled in whole screen pixels, only finished buildings (a site's type is `site` and has
  no entry). Warm house windows (sprite x 5-7 / 23-25, y 21-24) are drawn on
  **CanvasLayer 2** (`follow_viewport_enabled`), alpha x glow.
- **No UI is tinted**: every UI Control moved to **`main.UI_LAYER` = 3** (`main.ui_layer`);
  the start screen (9), pause menu (10) and phone band (50) stay above. The prototype's
  tinted quest box came from two CanvasLayers with the same number drawing in creation
  order; explicit numbers fix it for good.
- **HP bars**: while the look is on the town army is `bars_in_draw = false` and its bars are
  drawn by the layer-2 overlay (the dungeon's own pattern). Off puts them back in the army.
- **On/off**: `DayNight.forced` (-1 = on in the real game, off in every `-s` script) times
  Settings > Day and night (`display/day_night` in settings.cfg, ON by default). Off = no
  layer at all. Hidden while `main.dungeons.viewing != ""`.
- **Save**: optional top-level `"day_time"` (seconds into the cycle), a number or
  `SaveGame.check_state` refuses the file. `SaveGame.VERSION` stays **15** (another stage
  owns the bump). Written only while the look is on, so every old save and fixture is
  unchanged; a file without the key loads at 0 s.
- **Gate**: before, on the pristine tree (log `daynight-d1-step1-baseline`): **89 suites,
  6002 passed, 0 failed, SCRIPT_ERROR 0**, every rc 0. After (log `daynight-d1-step7b`):
  **90 suites, 6133 passed, 0 failed, SCRIPT_ERROR 0**, every rc 0. `test_day_night` 130
  (the step7 run before the last two fixes: 90 suites, 6132, `test_day_night` 129).
  `test_enemies` counts 141 or 142 depending on its own branches (142 on the pristine tree
  too); no check changed or weakened anywhere.
- **Frame time** (meadow, 600 frames each, vsync off, GTX 1050 Ti): night **1.233 ms/frame**,
  look off **1.120 ms/frame** (+0.11 ms, ~10%). Four runs: +0.11 / +0.14 / +0.19 / +0.24 ms.
- **Day at its middle is pixel-identical to the look off**: 0 of 65536 pixels differ by more
  than 2/255 (`DAY vs OFF` line in the shot run), so the shader is an exact no-op by day.
- **Shots** (`C:\Users\jamie\prompts\ck-daynight\shots\`, HUD visible, made by
  `tests/day_night_shot.gd`): `d1_meadow_day/dusk/night/dawn.png`,
  `d1_glacier_teeth_*`, `d1_ashfall_caldera_*`, `d1_fight_night.png` (soldier 9/12 vs raider
  8/12, both bars over the darkness). Mean world luminance of the night shots vs the
  prototype's `dn2_*`: meadow 85.9 vs 83.5, glacier 141.6 vs 141.1, ashfall 59.0 vs 56.7;
  day/dusk/dawn match as closely. The night keeps ~77% of the day's brightness on meadow
  (5th percentile 45.3 vs 61.6), far above the dungeon's 0.86-alpha darkness.
- **Not verified**: the portrait phone layout and the web build (no rebuild of either, per
  COMMON); a full 10-minute cycle watched end to end in a window (the clock itself is
  tested, the shots set it); a town with more than 64 lights on screen (the cap is tested by
  lowering `max_lights`); the look on an iPhone.

### Questions for Jamie

- Nothing blocking. One consequence to look at when you play: starting at the beginning of
  the day means the first ~3 minutes still carry a faint dawn warmth; say if you would
  rather t = 0 be plain day.

## Cloud catch-up and the sims on 48x64 (2026-12-12, Claude, branch `claude/catchup-nb53s3`)

Verified from a cloud container (Godot 4.7.2 Linux, fresh `--import`), no gameplay change:

- `main` `808db60` = `origin/main`. Full gate: **91 suites, 6273 passed, 0 failed**, every rc 0,
  no `SCRIPT ERROR`. A 3-at-a-time run had `test_save_v2` at 33/4 + one SCRIPT ERROR: suites
  share `user://test_savegame.json` and another one overwrote the manual save between its save
  and its load. Alone: 42/0 three times. Run the gate sequentially.
- Served `/game/index.pck` 1,557,024 B, sha256 `a9056665...3495656` = the site repo's file.
- `4f3b7bc`: the four `.uid` files C2 left out (a fresh import makes them).
- `35934e2`: `balance_sim`, `impress_sim`, `raid_sim` (`keep_c` only) and `grow_sim` (the
  168x164 literal) join the fixture shift. `impress_sim`'s second Farm is (24,36), not
  (24,35): the lakes stayed where they were and (24,35) is water.
- Sims after it: `raid_sim` PASS (house lowest 10/40; it was 32/40 with the stale `keep_c`),
  `balance_sim` PASS (Rootdeep Den 5:29, 4 of 6 lost), `grow_sim` PASS (lands 0-5: 3:19,
  5:48, 12:37, 19:05, 34:50, 46:12), `north_raid_sim` PASS, `dungeon_sim` PASS;
  `balance_sim -- --village` FAIL (wiped at Rootdeep Den 3:43), `impress_sim` FAIL (first
  level 10:02), `map_sim` FAIL (meadow, ashfall; glacier PASS).
- Baseline on `2fdcf67` (the last 48x40 commit, a throwaway worktree): `balance_sim --village`
  cleared Mossy Hollow (2 waves) at 3:15 with 0 lost and `impress_sim` PASSED at 5:39. The
  difference is the first cave: on 48x64 the cave nearest `[24,40]` is the 3-wave one on meadow
  (Rootdeep Den) and ashfall (Smoke Vent); `map_sim` passes exactly where it has 2 waves. Data
  and design (Jamie), not a sim to loosen.
- Not run: `tests/grow_shot.gd` (still checks 168 x 140), any shot script, the web build (no
  gameplay change), a real window.

## Caves get harder left to right; the catch-up lands (2026-12-12, Claude, cloud)

- Jamie: "yes" to landing `claude/catchup-nb53s3`: gate on its tip `bbbc36a` was 91 suites,
  6273 passed, 0 failed, every rc 0, no SCRIPT ERROR; `main` fast-forwarded to it.
- Jamie: "Scale difficulty left to right, left easiest, right hardest." `test_maps` now checks
  it on the three played maps (enemies over all waves, strictly rising by tile x); red first on
  `ashfall_caldera [14, 12, 13, 7]`. `af99a67` swaps the tiles of Cinder Mouth (4,5,5) and
  Magma Hollow (3,4): [5,4] <-> [43,3]; each keeps its waves, reward and dungeon. Now 7, 12,
  13, 14. Meadow (7, 12, 14) and Glacier Teeth (7, 13) already followed the rule.
- Gate on `af99a67`: 91 suites, 6274 passed, 0 failed (`test_maps` 33/0). `test_save_v2` was
  40/2 in a 3-at-a-time run (its v1-save checks read the shared `user://` save another suite had
  written); alone 42/0, 3 runs out of 3.
- `map_sim` unchanged (meadow and ashfall FAIL, glacier PASS): the sims walk to the nearest cave,
  the 3-wave middle one. Whether they should take the leftmost instead is Jamie's call.
- Web: `--export-pack "Web"` in the cloud container (no export templates needed): pck
  1,557,024 B (same size: the edit swaps "5" and "43"), sha256 `96de0377...a59e1d4`;
  `index.html` unchanged. Inside the pck, against a re-export of `6e1aee9` made the same way,
  only `data/maps/ashfall_caldera.json` and the exported `main.scn` differ; that re-export
  differs from the served Windows build only in `.godot/uid_cache.bin`,
  `global_script_class_cache.cfg` and `main.scn` (machine caches, same sizes). Headless
  Chromium on the new pck: 0 console errors, start screen drawn, Start game loads a map
  (it picked Glacier Teeth; Ashfall itself was loaded only by the headless suites).
  Site `582b110` pushed to `main`.
- Found: `tools/make_maps.py` is the old 48 x 40 writer (20 maps, other cave tiles and waves);
  running it would overwrite the 48 x 64 maps. Not changed.
- Texture pass re-checked for Jamie: `make_sprites.check_palette()` over all 704 committed PNGs
  (read-only): PASS; its commits (`712eee0`, `ce04507`, `9cfca10`, `456a7f9`) are in the live
  build.

## ALIVE stage 0-1: the plan, and the tree density mockups (2026-12-12, Claude, cloud)

`docs/ALIVE_PLAN.md` holds the stage table, Jamie's brief, the rules and the decisions taken
up front for the "calm idle game" pass (ambience node + one Settings toggle, view-space
particles, a vertex-shader sway on the tree chunks, building loops as small overlays, a
builder crew, sites revealed bottom-up, walls that anchor, the wolf as a player-side unit).

- **Stage 0.** Godot 4.7.2 Linux (`4.7.2.stable.official.ed1daf0bf`), fresh `--import`,
  baseline gate on `1cb6353`: **91 suites, 6,274 passed, 0 failed**, no `SCRIPT ERROR`,
  every rc 0, 264 s, one suite at a time (each run with its own `XDG_DATA_HOME`, so an
  ad-hoc run can never write the gate's `user://test_savegame.json`). Plan committed as
  `5966b0f`.
- **Stage 1.** `tests/density_shot.gd` (a shot script, not a suite; needs a window, run
  under `xvfb-run` on Mesa's software GL): each played map at the start camera with the HUD,
  then the same spot at the 0.5x zoom step, the trees generated again from a copy of
  `data/trees.json` with `tiles_per_tree` 30 / 45 / 90 (same seed). Trees on the base map:
  **102 / 68 / 34** on all three maps. Sheet: `screenshots/alive_s1_tree_density_sheet.png`,
  sent to Jamie with the question "3/3, 2/3 or 1/3?". **Nothing in `data/` changed**; stage 6
  applies his pick.
- Worth knowing for the pick: a Woodcutter works only with a grown tree within 3 tiles, and
  Woodcutters plant saplings around themselves; at 1/3 the first Woodcutter has fewer spots,
  not fewer trees once it is planting.
- Not run: the web build (nothing visible changed).

## ALIVE stage 2: builders the player controls (2026-12-12, Claude, cloud)

The People panel's status row now ends in **"Builders N  -  +"**: how many villagers build
while a site waits (0..`builders_max` 6, default 1 = `builder_count()`), saved with the game.

- **The crew.** `scripts/builders.gd` is now a crew of `Member`s (one per builder job), each
  with its own walk, load and site. A member picks the waiting site with the fewest other
  members (ties to the oldest), so 3 builders and 2 sites split 2 + 1, and 3 builders and
  1 site all work there: the first one at a site builds, the others fetch what it still
  lacks (`uncommitted()` = missing minus the loads already on the way, so nothing is paid
  twice). `construction.advance()` adds `delta x builders at the site`, and still never
  passes what was delivered.
- **Who builds.** `jobs.ensure_builder()` takes idle villagers first, up to the count, at
  once; only when there is no builder at all may it take one from the biggest job (the old
  rule, kept for the first builder only).
- **The control** sits on the existing status row (no new row): the panel stays 190 px wide
  and above the toolbar; buttons 16 x 12 (hit area >= 12 x 10); "-" greys out at 0, "+" at 6;
  the hover tip says "Builders while a site waits: idle go first".
- **Save v17.** `builders_wanted` (top level of the city) and `builder_crew` (every member
  but the lead's load; `builder` is still the lead's, as in v16). A v16 save loads with the
  count 1 and the builder's load intact: `tests/fixtures/v16/builder_load.json` is a real
  v16 save written by `5966b0f` (a git worktree at that commit), in a subfolder so
  `test_construction`'s fixture walk (which expects no sites) does not read it.
  `SaveGame.check_state` refuses a non-number count and a crew that is not a list of
  builder states. Version pins 16 -> 17 in 7 suites (the precedent of every bump).
- **Numbers** (`tests/probe_build_times.gd`, one builder vs a crew of 3, real costs):
  House 33.7 s -> 17.2 s, **Market 91.8 s -> 33.6 s**, Monument 297.0 s -> 100.8 s. The
  one-builder times match C2's table exactly.
- Checks written first and seen red: `test_builders` +7 parts (three at once, none idle while
  a site waits, the split, the count, no double pay, the Market faster, the crew save), 8
  `SCRIPT ERROR`s + 2 FAIL before, **171 / 0** after; `test_people_panel` +`_test_builder_control`
  (red: `SCRIPT ERROR`), **66 / 0**; `test_save_v16` (new, written after the code) **21 / 0**.
- First gate: 92 suites, 3 failed (the fixture walk above); moved the fixture. **Gate: 92
  suites, 6,362 passed, 0 failed**, no `SCRIPT ERROR`, every rc 0, 272 s.
- Shot: `screenshots/alive_s2_sheet.png` (`tests/crew_shot.gd` under xvfb: three builders
  at a Market and a House site, and the panel with "Builders 3").
- Web: game `3dbec82`, pck **1,563,600 B**, sha256 `bac14719...2a390b5780`; `index.html`
  size updated; headless Chromium on the local copy: 0 console errors, Start game loads a
  map. Site `52963d2` on `main`; the **served** pck matched size and sha256 (15th poll,
  ~2.5 min after the push).

## ALIVE stage 3: sites that rise (2026-12-12, Claude, cloud)

A building site now shows **its own building**, revealed from the bottom up as the build
goes on; the part still to come is the dirt pad with scaffold (posts up both sides, light
poles every 8 px, a plank on the build line); the 2 px progress bar stays.

- `grid_view._draw_site`: rows shown = `site_reveal_rows(id, h)` = floor(h x progress), and
  never more than floor(h x delivered fraction) (`construction.advance()` already holds the
  progress there; the picture holds it too, whatever set the progress). The rows come from
  the bottom of the target's frame 0 (`site_texture(id)`), drawn with
  `draw_texture_rect_region`, whole pixels, palette colours only. The dirt lies under the
  whole footprint until the site is done (it shows through the building's open pixels). The
  site stays flat (no shadow) until it becomes the building. `drawn_reveal[id]` keeps what the
  last draw showed, for the test.
- A dust **puff** on the site's bottom edge for every load a builder delivers
  (`builders.delivered` -> `town._on_load_delivered`; the existing 4-frame "puff" effect).
- Sizes: every type the shop builds as a site, 1 x 1 (Woodcutter, Storehouse outside village
  mode, Watchtower) to **3 x 3 (Monument)**. In village mode the Storehouse is the
  **2 x 2 yard** (`buildings.json` "village" block); the brief's "4x4 Storehouse" and some
  older comments (`building_catalog.gd`, `save_game.gd`, `main.gd` messages) are from before
  it shrank: not changed here, worth knowing.
- `tests/test_site_rise.gd` (new, written first): red with 2 `SCRIPT ERROR`s + 1 FAIL; then
  red on a real gap (a progress set past the delivered amount showed 32 rows of 16), fixed
  in `site_reveal_rows`; the Watchtower needed its research in the fixture. **57 / 0**:
  every site type at 0 / 25 / 50 / 75 / 99.9 % (the drawn rows after a real redraw equal
  floor(h x progress)), never past delivered, a puff with every load of a real builder.
- Shots: `screenshots/alive_s3_rise_sheet.png` (`tests/site_rise_shot.gd` under xvfb, 3x):
  Woodcutter, House, Monument and Storehouse yard at 0 / 25 / 50 / 75 / 100 %.
- **Frame time** (`tests/alive_perf.gd`, new probe: meadow, 6 sites at 50 %, 600 frames,
  vsync off, xvfb + llvmpipe, so only the two sides compare): before (`3dbec82`, a worktree)
  5.65 / 5.44 / 5.63 ms, after 5.91 / 5.07 / 5.28 ms: means 5.57 vs 5.42, inside the
  run-to-run noise (+-0.4 ms).
- **Gate: 93 suites, 6,419 passed, 0 failed**, no `SCRIPT ERROR`, every rc 0, 280 s.

## ALIVE stage 4: wind and a living floor (2026-12-12, Claude, cloud)

`scripts/ambience.gd` (one per game, built by `main.gd` after `day_night.gd`), numbers in
`data/ambience.json`, art from `tools/make_sprites.py ambience` (palette check PASS),
`assets/shaders/tree_sway.gdshader` and `assets/shaders/lava_pulse.gdshader`.

- **The breeze.** The day phase (0-360 s) is 7 a.m. to 7 p.m., 30 s an hour, so 8 a.m. is
  **30 s** into the cycle; it blows for **24 s** (3 s rising, 3 s falling). It reads the day /
  night clock while that look runs, else its own 600 s timer; switching Day and night hands
  the time over, so the morning goes on. Up to **10** particles (gold leaves on meadow, snow on
  the tundra, embers on the volcanic map) cross the view once from the west, entering over
  the first 7 s, 12-16 s each, a slow wobble, whole pixels; a deterministic function of the
  breeze time (nothing to save). Drawn by an `AmbienceAir` node right before the army (under
  the units and HP bars, far under the UI).
- **Trees sway** all the time: the vertex shader moves each tree's (and its shadow's) top edge
  by `round(amp x sin)` whole pixels, the trunk base fixed, a phase per tree from its tile,
  period 4.4 s; amp 1 px, 2 px in the breeze. Its time is a uniform the ambience advances,
  so pause, `Engine.time_scale` and `animate = false` hold it. New tree chunks get the
  material (`trees.set_chunk_material`).
- **The floor.** Meadow: a grass tuft on about 1 grass tile in 12 (hashed; 230 on the meadow
  map), bent 2 px at the tips while one of the breeze's waves (every 6 s, 70 px/s, 28 px wide)
  passes. Tundra: one ice tile glints at a time (every 2.5 s, 0.5 s). Volcanic: red and gold
  pixels of the ground and the lava step ONE palette step up while a slow triangle wave (9 s)
  is above 0.7, the wave drifting across the tiles: palette colours in, palette colours out.
  Tufts and glints are drawn by 16 x 16-tile chunks under `terrain_view` (under every
  building, culled off screen like the ground), kept in step with the terrain (a tree planted
  on a tuft tile takes it away).
- **On / off.** `Ambience.forced` (-1: on in the real game, off in every `-s` script) x
  Settings > **Ambience** (`display/ambience`, ON by default; a row under Day and night, the
  page still ends at y = 240 of 256). Off = no material on the trees or the ground, no
  particle, no floor.
- **Art seen and changed before committing:** green leaves vanished on green grass (now gold),
  white snow on white snow (now a white pixel with a darker blue one), tufts in the grass's
  own greens vanished (now light blades on a dark root). The first shots showed none of the
  art at all: new PNGs need `--import` before Godot loads them, so `test_ambience` now checks
  that every frame exists and is imported.
- `tests/test_ambience.gd` (new, written first; red: no data, no script): **69 / 0** — the
  numbers, the art, Settings, off in `-s` (nothing drawn), the schedule on both clocks (30 s,
  every morning, not before or after), x1 / x2 speed, pause, `animate = false`, particles (up to
  10, whole pixels, inside the view, all one way, none outside the breeze), the sway material on
  every chunk and new chunks, amp 1 -> 2, tufts (1 in 12, only on grass, 16 x 16 chunks, bent only
  in the breeze), the toggle both ways (pause menu and `main.set_ambience`), the layers (air
  before the army, not on a CanvasLayer; floor under `terrain_view`), tundra glints only on ice
  and one at a time, volcanic embers and the pulse on every ground chunk and lava layer.
- **Frame time** (`tests/alive_perf.gd`, xvfb + llvmpipe, 6 sites, 3 runs each, 3,000 frames):
  - Meadow: off **5.33**, on **5.47** (+0.14), on in the breeze **5.45** ms (+0.13).
  - Ashfall: off **5.41**, on in the breeze **5.46** ms (+0.05).
  - The first measurement was +0.44 ms in the breeze. The particles' maths was only ~30 us a
    frame, so the cost was drawing: each sprite switched texture, a draw call each. Drawing
    grouped by frame fixed it. The pulse costs nothing measurable: grey pixels skip the wave
    maths, and a triangle wave replaced the sine.
- Shots: `screenshots/alive_s4_breeze_sheet.png` (the three maps in the breeze) and
  `alive_s4_meadow.gif`, `alive_s4_glacier_teeth.gif`, `alive_s4_ashfall_caldera.gif`
  (20 frames, 0.25 s apart, 2x; `tests/ambience_shot.gd`).
- **Gate: 94 suites, 6,489 passed, 0 failed**, no `SCRIPT ERROR`, every rc 0, 274 s.
- Web: game `da507e6`, pck **1,589,860 B**, sha256 `3402904c...ffcaa1ac9`; headless Chromium on
  the local copy: 0 console errors, Start game loaded Ashfall (trees with the sway shader, ground
  with the pulse shader: both compile in WebGL). Site `85c6ab8`; the **served** pck matched.

## ALIVE stage 5: every building breathes (2026-12-12, Claude, cloud)

One small loop per building type, drawn by `scripts/grid_view.gd` over the building, its numbers
and places in `data/ambience.json` "loops", art from `tools/make_sprites.py ambience`
(`make_loops`, palette check PASS).

- **Keyed by sprite** (`catalog.sprite_of`), so every type in `data/buildings.json` is covered in
  both modes: the 18 buildings, the legacy small Storehouse (shares `storehouse`), the camps'
  Camp Hall and the village Storehouse yard. Building sites have none (they rise instead).
- **11 arts, 2-4 frames, 0.4-1.2 s a frame:** chimney smoke (House, Camp Hall), a red pennant
  (Storehouse and its yard, Manor, Watchtower, the Keep's two corner towers, Gate, 1 wall section
  in 6), a torch by the door (Barracks, Archery Range), the Monument's two flames, a blue glow round
  the research rod's tip, a hen pecking (Farm), an axe and chips (Woodcutter), a pick and dust in
  the pit (Quarry), the Market's coin sign swinging, a flower by 1 road tile in 10, a ripple on 1
  pond tile in 3. Anchors were read off the sprites' pixels (chimney top, tower crenels, torch
  bowls); frames over the building's own pixels (Monument flames, the rod tip) cover every one.
- **Producers loop only while busy:** `economy.is_busy(id)` = working (active, not hungry), someone
  in it (village jobs), and with carriers its buffer not full. No worker, a hungry town (the
  Market) or a full buffer: still.
- **Calm and in step with the rest:** the phase comes from the building id (four Houses, four
  phases); the sparse tiles are picked from the tile, so they stay put; `animate = false` freezes
  every loop (the clock is `grid_view.anim_time`, real seconds); buildings off the screen draw none;
  Settings > **Ambience** off (and every `-s` script) = no loop and the House's old 4-frame smoke
  exactly as before. With loops on, the House's loop replaces that smoke (3 frames, 0.6 s).
- **One draw call:** every frame is also in `assets/sprites/loops/atlas.png` with its region in
  `atlas.json` (generated with the frames). Drawn from 34 separate textures, 46 loops on screen cost
  **+1.2 ms** a frame on llvmpipe (8.76 / 8.17 vs 7.50 / 6.98 ms); from the atlas, **+0.07 ms**.
- `tests/test_building_loops.gd` (new, written first; red: no "loops"): **71 / 0** — every type in
  both modes has a loop (2-4 frames, 0.4-1.5 s, a place), every frame exists, the atlas holds each
  frame's pixels where `atlas.json` says; off in `-s` (the old smoke drawn); in the village every
  type placed draws its loop; each producer idle with nobody in it and looping when staffed, the
  Market still while the town is hungry; four Houses at four phases, one frame every `frame_s`;
  `animate = false` freezes them; roads / ponds / walls / stone walls on some tiles only, stable;
  culled with the camera away; the toggle both ways; a site has none.
- **Frame time** (`tests/alive_perf.gd -- --town=60 --loops=1/0`, ambience on in both, 40 buildings
  + a road + a wall line packed in the view, 46 loops drawn, 1,500 frames, 3 runs each): loops on
  **8.18 / 7.65 / 8.02** ms, off **8.24 / 7.44 / 7.96** ms: +0.07 ms, within the noise.
- Shots: `screenshots/alive_s5_town.gif` and `alive_s5_work.gif` (30 frames 0.1 s apart, 2x;
  `tests/loops_shot.gd`) and `alive_s5_loop_sheet.png` (every art's frames, 8x).
- **Gate: 95 suites, 6,560 passed, 0 failed**, no `SCRIPT ERROR`, every rc 0, 299 s.
- Web: game `0e1e3be`, pck **1,617,724 B**, sha256 `e8aba21a...46bc5437b1`; headless Chromium on the
  local copy: 0 console errors, Start game, a Keep placed: its two corner pennants draw (the loop
  atlas works in WebGL). Site `b9eaa08`; the **served** pck matched.

## ALIVE stage 6: rock ridges, and walls that reach the rock (2026-12-12, Claude, cloud)

Tree density is **not** applied: Jamie has not picked 3/3, 2/3 or 1/3 yet (sheet sent in stage 1).

- **Obstacles, by hand in `data/maps/*.json` `obstacles`** (never `tools/make_maps.py`):
  - Glacier Teeth: an ice ridge on rows 31-32, `[0,31,13,2]`, `[30,31,4,2]`, `[42,31,6,2]`;
    three passes, 2, 4 and 2 tiles at their narrowest.
  - Ashfall Caldera: a stepped basalt rim, `[0,30,10,2]`, `[28,30,8,2]`, `[40,31,8,2]`;
    three 4-tile passes on row 31.
  - Green Meadow: five small outcrops, `[38,21,3,2]`, `[18,27,2,2]`, `[28,29,2,1]`,
    `[33,24,3,2]`, `[41,29,2,3]`; every row still has 39+ open tiles.
  - Every pass is at least 2 wide, so trees (kept 2 apart) never close one. Caves are untouched
    and `test_maps` (still harder left to right) is green.
- **Camps move with the rocks.** A camp is a seeded pick among open spots, so a new rock
  changes the pick:
  - First try: one Meadow outcrop sat on test fixtures (`test_tech_tree`'s ring,
    `test_scene`'s drag row, `test_live_production`'s Market).
  - Second try: the moved outcrop put Meadow's camp on the test Keep at (22, 24)
    (`test_big_map`, `test_save_v8`, `test_two_barracks`).
  - Fix: a probe (scratch, not committed) listed the camp for candidate spots; the outcrop went
    to `[38,21,3,2]`, where the suites' camp is (14, 52) (it was (29, 55) before stage 6).
  - In the real game (trees on) the camps moved too: Meadow (38, 30) -> (6, 26), Glacier
    (16, 22) -> (28, 19), Ashfall (9, 24) -> (6, 36). This is reported to Jamie
    (`screenshots/alive_s6_meadow_camp.png`); pinning camps per map would be a small new feature.
- **Walls that anchor** (`scripts/wall_anchor.gd`, static rules; `grid_view.gd` uses them):
  - A wall drag remembers the tiles it laid. On release, each end looks up to 2 free tiles
    further along the run's direction (a single tile: its nearest side).
  - When that reaches rock, cliff or water, the gap gets the same wall, paid like any wall,
    all or nothing per gap. A building in the way, or too little wood, leaves it open, with a
    "Need ... to reach the rock" line. A Gate is never carried on.
  - Wall art treats a rock or water neighbour as connected (`neighbour_mask`), so the wall runs
    into the rock.
  - With a wall or stone wall tool in hand, free tiles beside rock or water on screen show a
    faint gold line on that side: gold2 at 70 %, 6 x 1 px, 2 px inside the tile. White
    vanished on snow.
- `tests/test_wall_anchor.gd` (new, written first; red with no `wall_anchor.gd`): **36 / 0**.
  - The ridge shapes come from the JSON.
  - Glacier: walls on the other passes, then a real mouse drag stopping one tile short of the
    rock. The gap is walled, every section paid, and there is no `foe_astar` path (also after
    `rebuild_nav`).
  - 3 tiles short changes nothing; 2 short fills both tiles; a road in the gap blocks; a Gate
    run is not carried on; a stone wall run is; wood for 2 sections leaves the gap open.
  - The art masks include rock, water and the next wall.
  - The marks show only with a wall tool.
- **Frame time** (`tests/alive_perf.gd`, new `--tool=` and `--cam=`, 1,500 frames, 3 runs):
  - Glacier ridge in view, wall tool held, 40 marks: 4.73 / 4.74 / 5.01 ms; no tool 4.84 /
    4.81 / 4.54; before stage 6 (`0e1e3be`, tool held) 5.29 / 4.54 / 4.74. The marks cost
    about **+0.1 ms**, within the noise.
  - The stage 5 town (`--town=60 --ambience=1`): after 8.49 / 9.70 / 8.99, before 8.99 /
    9.02 / 8.70 (median equal).
- Sims:
  - `raid_sim`, `balance_sim` and `grow_sim` (five growths) **PASS**.
  - `map_sim`, `balance_sim -- --village` and `impress_sim` are red the known way: the first
    army dies at the nearest, 3-wave cave on Meadow and Ashfall.
- Shots: `screenshots/alive_s6_<map>.png` (0.5x overview), `alive_s6_<map>_marks.png` (1x, wall
  tool held), `alive_s6_wall.png` (a Glacier pass walled by a drag one tile short),
  `alive_s6_sheet.png`, `alive_s6_meadow_camp.png`; `tests/anchor_shot.gd`.
- **Gate: 96 suites, 6,595 passed, 1 failed.** The one red was `test_army_group_route`'s
  wall-clock limit: 67.21 ms against 60 under the gate's load. Rerun alone three times it took
  51.4-52.3 ms, and 50.1-51.3 ms on the stage 5 tree: load, not a change. No `SCRIPT ERROR`.
- Web: game `fc3e65e`, pck **1,622,832 B**, sha256 `0df2abe6...128faf2a1d`; headless Chromium on the
  local copy: 0 console errors, Start game, a Keep placed and drawn. Site `247eb16`; the
  **served** pck matched.
- Stage 7 prep: `WOLF_CREATURE_PLAN.md` rewritten to the simple wolf (`a863f92`); three original
  wolf looks sent to Jamie (`screenshots/alive_s7_wolf_looks.png`: A Grey Elder, B Night Pelt,
  C Frost Warden, drawn with the palette and the unit finish). A is used until he picks.

## ALIVE stage 7: the wolf, first playable (2026-12-12, Claude, cloud)

One great wolf with a will of its own. Full design and numbers: `WOLF_CREATURE_PLAN.md`.
The wolf's look is design A of the three sent in stage 6; Jamie has not picked yet.

- **How it comes (decided here, asked of Jamie).** The brief's default was a Wolf Den the
  player builds. That broke the phone: the village build bar on an iPhone 13 is exactly
  one full page (6 x 3: 17 buildings and Demolish), and a Den button paged it. The
  discovery gate showed it: `test_phone_deck` 22 failed, `test_phone_deck_states`,
  `test_research` and `test_review` 1 each. So the Den is in a new buttonless list
  (`"creatures"` in `data/buildings.json`, loaded like `camps`; `building_catalog.gd`), and
  **180 s after the Keep stands the wolf digs it itself**:
  - The spot is the free 2x2 nearest a point 1 right and 7 below the Keep's corner, within
    10 tiles, not north of the Keep's top row, inside the land, and only where
    `Economy.check_place` allows it. It is placed through `model.place`, so it is a
    normal building: it can be hit, lost and demolished.
  - The wolf runs in from the nearest map edge, howls, and the status line says "A great
    wolf has dug a den by the town." A lost Den sends it away; 180 s later it digs again.
  - `WolfScript.forced` (-1 the real rule, 0 off, 1 on), like the trees' switch: every
    headless suite and sim runs without the dig unless it turns it on.
- **Body.** `data/units.json` `wolf`: HP 20 and a **hide of 0.25** (new `army.damage` rule:
  every hit times `hide`, rounded, at least 1). The first plan's 90 HP broke `test_army`'s
  6-20 rule for town units; the rule stayed and the toughness moved into the hide. Bite 5
  every 1.0 s, speed 30, its own 16 px HP bar, heals 1 HP a second out of a fight. It is a
  unit of the town army (`"wolf": true`) and is left out of `soldiers()`, clicks, boxes,
  flags and XP. Camps ignore it (walking through camp land is no intrusion).
- **Will** (`scripts/wolf.gd`, numbers in `data/wolf.json`), every 0.5 s:
  - fight a raider within 7 tiles of it or 12 of the Den (never chasing past 18); it never
    starts on a calm camp; when its target dies it goes back to what it was doing;
  - sweep (the Grave Warden's cleave reused: 6 damage, 160 degrees, 2 tiles, 0.6 s windup,
    every 7 s) and stomp (4 damage and a 1.5 s stun to every foe within 2 tiles, 0.4 s
    crouch, every 11 s, with a howl), each only with 2 or more foes in reach;
  - else haul 10 Wood or Stone (the scarcer) from a grown tree or rock within 20 tiles of the
    Den to the nearest Storehouse or the Keep: 8 s at the source, 1 s drop, then a 10-16 s
    breather; it never fells or breaks anything; a full store means rest;
  - else roam within 5 tiles of the Den (walking home first if it is further) and sit.
- **Tuning by `tests/wolf_sim.gd`** (new: 30 min of a soldier-less village town under the real
  raids, once with the wolf held off and once with the real rule):
  - Haul: 12 a trip, 4 s, no breather made about 30 Wood + 21 Stone a minute, a Woodcutter
    and a Quarry together. Now 10, 8 s and a breather: about 17-19 a minute, one Woodcutter.
  - Radius 14 found no rock for a Den south of the Keep on Meadow; 20 does.
  - Dig at 10 min: Ashfall's Keep fell at 5:56 first. Now 180 s.
  - Hide 0.5: it died once on every map and every Keep fell. 0.4: a party of five killed it
    on Glacier after one kill. **0.25**: it never died.
  - Results at 0.25 (without the wolf / with it):
    - Meadow: Keep fell at 18:22 / Den at 2:59, 42 raiders came, 38 killed (18 by the wolf),
      320 Wood + 190 Stone carried, Keep fell at 21:45 to a party of six that reached it.
    - Glacier Teeth: Keep fell at 12:35 / 72 came, 62 killed (52 by the wolf), 280 + 240,
      nothing lost.
    - Ashfall Caldera: Keep fell at 5:56 / 72 came, 66 killed (all by the wolf), 280 + 220,
      nothing lost.
    - Each run: 5 passed, 0 failed (the held-off run has no Den and no haul, the Den was dug,
      at least one kill, both resources carried, no more buildings lost than without).
- **`tests/test_wolf_unit.gd`** (new, written first, on Glacier Teeth): **136 passed, 0
  failed.** Data (no button, free Den, HP 20, the hide), the dig (none at -1, none before
  180 s, one by 185 s near the Keep and inside the land, again after a demolish, kept by a
  save, none without a Keep), arrival and the howl, the fight (bite, sweep only with two in
  the arc, stomp and stun, the hide, never a player unit or building), haul (one load
  delivered, no tree felled, both resources), roam (within 5 tiles; home first from 12 away),
  never selected or a soldier, death and the 90 s return, a lost Den sends it away, and a
  save round trip (one wolf, its HP, its place, its wait; a save without the block loads).
  Seen red before the fix: the roam home (134 / 2) and "back from the fight" (the wolf
  stayed in its fight task after its target died).
- **Save.** `SaveGame.VERSION` 17 -> **18**: a `"wolf"` block {respawn, dig, kills, deaths,
  delivered}; the wolf itself rides in `army`. The version pins in `test_armies`,
  `test_army_pull`, `test_construction`, `test_day_night`, `test_save_v16`, `test_save_v6/7/8`
  moved to 18 (pins, not checks).
- **Art and sound** (all from the generators, palette check PASS, `sprite_hashes.json`):
  `units/wolf_0..3` and flash frames (look A, 26 x 16), `buildings/wolf_den` (a grassy mound
  with a burrow, a log, stones and a bone) and its flash, the Den's loop `loops/tuft_0..3`
  (a grass tuft on the mound, `data/ambience.json`). No icon: no button. The load hangs
  under the snout (`army.gd`): a grey stone on the grey head could not be seen.
  `assets/sfx/howl.wav` from `tools/make_sfx.py` (`WOLF_SOUNDS`); the other 30 sounds are
  byte-identical.
- Shots: `screenshots/alive_s7_wolf_den.png`, `_haul.png`, `_fight.png` (1x, `tests/wolf_shot.gd`),
  `alive_s7_wolf_sheet.png` (the Den, four frames, the tuft, 6x).
- **Frame time** (`tests/alive_perf.gd --town=60 --ambience=1 --frames=1500`, new `--den=1`:
  a Den dug in view and the wolf beside it, left to its will; it was hauling in all three):
  with 7.13 / 8.12 / 7.28 ms, without 8.61 / 6.91 / 7.79 ms. No measurable cost (the
  medians are 0.5 ms apart the other way; run-to-run noise is about ±0.9 ms).
- **Gate: 97 suites, 6,733 passed, 1 failed**, no `SCRIPT ERROR`, 313 s. The one red is
  again `test_army_group_route`'s wall-clock limit (76 ms against 60 under the gate's load).
  Alone, five runs on this tree: 49.9 / 56.6 / 60.3 / 50.5 / 52.5 ms; five on stage 6
  (`5aa0632`): 52.7 / 51.5 / 51.6 / 58.8 / 51.8 ms. Same timing on both trees, so the wolf
  did not cause it. The check sits near its limit on a loaded machine. It is worth making
  robust (not looser) in its own change.
- Sims (the wolf is off in all of them, as before): `raid_sim`, `balance_sim`, `grow_sim`
  **PASS**; `map_sim` (meadow and ashfall lose all 6 at the 3-wave cave, glacier passes),
  `balance_sim -- --village` (wiped at Rootdeep Den 3:43) and `impress_sim` (first level
  10:02) are red the known way.
- Web: game `df06e74`, pck **1,684,160 B**, sha256 `8891b94b680140fffaa44ea1aff3ae723b2ad6db2b5e09c10e2bbaf14a3b706c`.
  Headless Chromium on the local copy, the real game loop (`smoke_wolf.js`, scratch): 0
  console errors; a Keep placed; at 200 s the impress had risen by the Den's; at 240 s the
  wolf stood by the Keep with its HP bar and Stone had gone 0 -> 10 (no Storehouse, so it
  delivered to the Keep). The Den itself was below the view. Site `3d30ccc`; the **served**
  pck matched size and sha256 on the 5th poll, and the served `index.html` says 1684160.
- Not verified: nobody has played it with a finger or a mouse; the wolf has never met a
  dungeon boss or a four-side raid; the sims' town has no soldiers, so nobody has watched
  the wolf and an army fight side by side.

## ALIVE: Jamie's answers applied (2026-12-13, Claude, cloud)

Jamie: "let wolf dig its own den, hide should be 0.4, 1/3 trees and send screenshot of wolf
mockups and enemy camp placement".

- **The Den:** unchanged; the wolf digs it 180 s after the Keep, as built in stage 7.
- **Hide 0.4** (`data/units.json`, was 0.25). The check came first: `test_wolf_unit`'s
  "Jamie's hide: 0.4 of every hit" was red at 0.25 (136 / 1), green after (137 / 0). The
  other hide checks read the value, so they follow it (an orc's 4 now takes 2, a 12-point
  blow 5).
- **A third of the trees** (`tiles_per_tree` 90 in `data/trees.json`, was 30): 34 trees on a
  48 x 64 base map instead of 102. Check first: `test_trees`' "a third of the trees: one
  per 90 tiles" was red at 30 (116 / 1), green after (117 / 0), with "the base map gets its
  whole count (34 of 34)".
- **The camps moved again.** A camp is a seeded pick among open spots, and trees take spots,
  so fewer trees move the camps in the real game (the suites run without trees, so their
  camps did not move). New `tests/camp_shot.gd` draws each map whole at 1x (a 768 x 1024
  view, the UI hidden) and prints every camp and cave; the same script on the stage 5 tree
  (`0e1e3be`, a scratch worktree) gave the before-stage-6 spots:

  | Map | Before stage 6 | Stage 6 (live until now) | Now (1/3 trees) |
  |---|---|---|---|
  | Green Meadow | Millbrook (39, 31) | Hollin Cross (7, 27) | Hollin Cross (14, 51): the build area, about 15 tiles south-west of the start |
  | Glacier Teeth | Ashby Fold (17, 23) | Duskmoor (29, 20) | Wrenfield (16, 23) |
  | Ashfall Caldera | Wrenfield (10, 25) | Millbrook (7, 37) | Wrenfield (18, 18) |

  Sheets (each map whole, the camp ringed and named, the start marked):
  `screenshots/alive_s9_camps_<map>.png`. Sent to Jamie with the wolf looks sheet
  (`alive_s7_wolf_looks.png`). Whether a map should pin its camp is his call.
- **`wolf_sim` at hide 0.4 with 1/3 trees**, all three maps 5 passed, 0 failed:
  - Meadow: without the wolf the Keep fell at 5:54 (3 raiders, the camp is off their road
    now); with it 72 came, 66 killed, all by the wolf, no wolf deaths, 270 Wood + 140 Stone,
    nothing lost.
  - Glacier Teeth: Keep fell at 16:32 without; with the wolf 54 came, 43 killed (42 by the
    camp, which now stands on the road), the wolf fell at 25:08 fighting by the Keep, the
    Keep at 25:18.
  - Ashfall Caldera: Keep fell at 14:35 without; with the wolf 48 came, 42 killed (37 by the
    camp), the wolf fell at 23:29, the Keep at 23:59.
  - So the wolf is mortal now, as Jamie wanted: alone in a town with no soldiers it lasts
    23-25 minutes on Glacier and Ashfall, and all 30 on Meadow.
- **Frame time** (`tests/alive_perf.gd`, new `--trees=1`: the map's trees on as in the real
  game; `--town=60 --ambience=1 --frames=1500 --cam=4,40`, 3 runs each, the density
  swapped in the data for the "before" runs and put back): all the trees (103-108, the
  Woodcutters' saplings included) 6.02 / 6.19 / 6.52 ms; a third (39-44) 6.40 / 5.92 /
  5.91 ms. About 0.3 ms cheaper, inside the noise.
- **Gate: 97 suites, 6,737 passed, 0 failed**, every rc 0, no `SCRIPT ERROR` (320 s).
- The six balance sims were not rerun: they run with trees and the wolf off (the switches
  are -1 in a script), so neither number reaches them.
- Web: game `2dff979`, pck **1,684,416 B**, sha256 `58121b5dd741bfe03154e326360c8b5f3111bf4d732659467028972fdce443d4`;
  headless Chromium on the local copy: 0 console errors, a Keep placed, fewer trees round it.
  Site `049262e`; the **served** pck matched size and sha256 (5th poll) and the served
  `index.html` says 1684416.
- Not verified: nobody has played a game with the thinner woods (how far Woodcutters now
  walk, whether wood runs short early); the wolf's 0.4 hide was seen only in the soldier-less
  sim, not beside an army.

## Wolf jobs and forms (2026-12-13, Claude, cloud; branch `claude/laughing-cray-jww3pf`)

Jamie's brief: the great wolf takes jobs from its Den (Free, Gather, Help build, Hunt) and
grows into what it is used for: Grey Elder (look A) is the base, hauling and helping turn it
into the pale Frost Warden (look C), killing and wrecking turn it into the black Night Pelt
(look B); each form has small perks and one super power. Design: `WOLF_CREATURE_PLAN.md`
section 10.

### Step 1: setup (done)
- Godot 4.7.2 Linux (standard), fresh `--import`. Baseline gate on `37eec86` (game
  `2dff979`): **97 suites, 6,737 passed, 0 failed**, every rc 0, no `SCRIPT ERROR`
  (sequential, each suite with its own `XDG_DATA_HOME`). `test_army_group_route` 23/0 this time.

### Step 2: design on paper (done)
- `WOLF_CREATURE_PLAN.md` section 10: the jobs and the fallback, `may_hit` (who it may hit),
  the spirit (-100 dark .. +100 light) with every push, forms at +/-60 leaving at +/-35,
  perks (+25%), the two powers (Raise, Dread), the Den panel, the version 19 save fields.
- Decisions taken: the stat is the **spirit**; drift 1 a minute toward 0 while the wolf is on
  the map; Help build and Gather fight only in self-defence; Hunt picks the unwon camp
  nearest the Den, retreats to heal at 35% HP and returns at 90%; a camp whose last guard
  the wolf kills is won by today's rule (asked of Jamie); outside Hunt the wolf does not
  fight a camp guard back; watering is a Frost perk (a visit after a delivery), "build in
  one go" is the Frost power (Raise), the damage buff and life steal are Night perks and the
  aura (Dread) is its power; powers fire by themselves on a cooldown; the panel is a small
  Research-style panel on the map (no toolbar or deck button).

### Step 3: the Den panel (done, `fe28ba0`)
- `scripts/den_panel.gd`: a tap on the Den opens a 208 px panel on the map: "Wolf Den", the
  form name (its colour) and its lean, a spirit bar with the four lines, the four jobs as
  toggle buttons (the chosen one pressed and gold) and what the wolf is doing. A second tap
  on the Den, Esc, the x, or a tap on another building closes it. No toolbar or deck button:
  the phone build bar is still exactly one page.
- Checks (written first, seen red): desktop and iPhone 13 portrait (fits above the deck,
  buttons at least 14 x 40, the deck's buttons unchanged), the chosen job saved and loaded.
  `test_wolf_unit` 171/0; `test_phone_deck` 342/0, `test_phone_deck_states` 309/0,
  `test_research` 56/0, `test_review` 46/0, `test_people_panel` 66/0, `test_phone_touch_taps` 16/0.
- Found: the quest overlay drew over the panel's title: `open()` now moves it to the front.
  Shots: `screenshots/wolf_jobs_panel.png` (desktop), `wolf_jobs_panel_phone.png`.

### Step 4: the jobs and the fall back (done, `ced37c0`)
- Gather: hauls only; fights only a foe that bit it (to the end of that fight). Help build:
  takes a site's missing materials from the store (the stock pays when the load leaves, never
  more than still needed), carries them, then works there; construction.gd counts it as a
  builder at that site (`helper_rate`), builders.gd counts its load (`extra_on_the_way`), so
  nothing is fetched twice and the stock pays the cost exactly once (checked with and without
  a villager crew). Hunt: the unwon camp nearest the Den within 40 tiles; walking on its land
  makes it hostile (camps.gd treats a hunting wolf as an intruder of that camp only); it fights
  the guards coming at it, wrecks the camp's buildings when free, retreats to the Den below
  35% HP and returns at 90%; the last guard falling to it wins the camp (today's rule).
- `may_hit()`: an enemy always, the hunted camp's guards only on Hunt, never a player unit;
  army.gd's sweep/stomp release asks it. A camp piece brought down says "<camp>'s Wall
  wrecked" instead of "Wall destroyed!".
- Fallback: a job with nothing to do (store full, no site, no camp) is free will, the panel
  says "Nothing to do: free will", and every 2 s it looks again; work back -> back to the job.
- Checks (written first, seen red: 183/2 plus missing functions): `test_wolf_unit` 220/0;
  `test_neutral_camps` 58/0, `test_hostiles` 30/0, `test_construction` 159/0, `test_builders`
  171/0, `test_army` 77/0, `test_building_hp` 45/0, `test_settlement_build` 35/0, `test_walls` 48/0.

### Steps 5-6: the spirit, the forms, the looks (done, `5f5e288`)
- `push(kind, amount)` moves the spirit by `spirit.push[kind]` per unit: hauling +0.35 a unit,
  a site load +0.35 a unit, build work +0.15 a second; damage dealt -0.3 an HP (army.damage
  calls `wolf.on_dealt`, only for a foe it may hit), a kill -2, a camp building -0.12 an HP.
  Drift 1 a minute toward 0 (never past it) while the wolf is about. Tallies in `wolf.pushed`.
- Forms: Frost Warden at +60, back to grey at +35; Night Pelt at -60, back at -35. The change
  sets the unit's `look` (`army.sprite_of`), howls once, one dust puff, one line of news;
  nothing flashes. A killed wolf returns in its form.
- Art: `units/wolf_frost_0..3` = look C (pale, blue stripes, tail curled), `units/wolf_night_0..3`
  = look B (black, hackles up), with flash frames; palette check PASS; looked at at 6x beside a
  Shieldman on grass and snow (`screenshots/wolf_forms_sheet_6x.png`).
- Found: the Hunt's wrecking check was flaky (the army's unseeded randomness): sometimes the
  wolf was still fighting the one guard the fixture stuns, killed it, and the camp was won
  before any building fell. Fixed in both: the fixture ends that fight first, and a stunned
  guard no longer draws the wolf off its wrecking.
- Checks (first, seen red): `test_wolf_unit` 267/0; `test_ambience`, `test_enemies`,
  `test_finish_walls`, `test_army`, `test_neutral_camps`, `test_hostiles`, `test_construction`,
  `test_builders` green.

### Step 7: the perks and the powers (done, `492c49c`)
- Frost Warden: haul and build loads x1.25 (10 -> 13), work at a tree or rock /1.25 (8 -> 6.4 s),
  build rate x1.25. Watering: after a haul delivery, the dry Farm nearest it within 10 tiles of
  the Den gets a 2 s visit and makes +25% Food for 90 s (`economy.boost`, read by
  `production_rates`, `job_rates` and the carriers' buffers; +1 light). Raise: at its site, when
  the stock holds everything still missing, the stock pays it and `construction.complete` gives
  the site its whole build time; the next tick finishes it as any site (dust, news). 150 s
  cooldown, +3 light.
- Night Pelt: bite x1.25 (5 -> 6; sweep and stomp too: `army.damage_of` reads `dmg_mult`); life
  steal 25% of the HP taken, whole HP, the rest kept for the next bite. Dread: with 2+ foes
  (by `may_hit`) within 2.5 tiles, 6 pulses of 2 over 6 s to each foe in reach; no strike, no
  flash; life steal and the spirit count it; 30 s cooldown.
- `scripts/wolf_fx.gd`: six slow dark motes under the Night Pelt during Dread, three blue drops
  on a watered Farm; off in `-s` scripts, frozen by `army.animate`.
- Checks (first, seen red): `test_wolf_unit` 308/0 — the loads and times per form, a watered
  Farm +25% (measured against the same Farm unwatered at the same moment), not watered twice,
  dry after 90 s; Raise in one go (<= 0.5 s after it got to work, the stock paying exactly the
  cost), its cooldown, the next site built normally at x1.25; life steal 3 HP off a 12 HP orc;
  Dread 12 to each foe, the Shieldman beside it untouched, 6 HP stolen, no second Dread on the
  cooldown, none as a Grey Elder. `test_carriers`, `test_economy`, `test_jobs`,
  `test_people_panel`, `test_construction`, `test_builders`, `test_army`, `test_neutral_camps`,
  `test_hostiles`, `test_enemies` green.

### Step 8: save version 19 (done, `078f11f`)
- `SaveGame.VERSION` 19. The "wolf" key adds job, spirit, form, form_at, the power timers,
  steal, watered Farms (building ids survive a load; the economy boost is put back), hunt_camp,
  falling_back and the tallies. The unit's look and bite follow the loaded form. A load held for
  a site goes back to the stock on load (sites get new ids). A version 18 save loads a Grey
  Elder, spirit 0, job Free, no timers.
- Checks (first, seen red: 12 failed): `test_wolf_unit` 329/0. Version pins moved 18 -> 19 in
  `test_armies`, `test_army_pull`, `test_construction`, `test_day_night`, `test_save_v16`,
  `test_save_v6`, `test_save_v7`, `test_save_v8`; those and `test_save`, `test_carriers`,
  `test_auto_jobs`, `test_neutral_camps` green.

### Step 9: wolf_sim `--job=` and tuning (done)
- `tests/wolf_sim.gd -- --map=<id> --job=gather|build|hunt|free [--trace]`: one 30-min run,
  the wolf on that job from the start, a `WOLF_JOB` line (form reached and when, spirit, kills,
  camp buildings wrecked, camps won, Wood/Stone hauled, units to sites, sites, Raises, Dreads,
  waterings, deaths, buildings lost, hits on the player's buildings, which must be 0) and a
  PASS (gather and build reach the Frost Warden, hunt the Night Pelt). `--trace`: a line a
  minute and how each fight began (job, hitter or not, foe, distance).
- The sim town is a played one: Keep, two Houses, Storehouse, Woodcutter, Quarry, Farm; a
  garrison of 3 Shieldmen and 2 Archers, one more Shieldman every 3 min (to 12), each idle
  soldier running at the nearest raider within 14 tiles of the Keep (as raid_sim), the Keep
  held. Gather: the store spent down to 100 each minute. Build: construction on, no villager
  builder, a new building placed whenever no site waits, every resource topped up to 300 each
  minute. Hunt: the store left to the economy.
- What the runs found, and what changed:
  - With no defence the raids took the Keep (5:54-26 min) and the wolf on Gather spent the run
    biting raiders back (Meadow: 33 fights, every one a raider that hit it from 0-1 tiles; 42
    kills, 4 deaths; a Night Pelt at 28 min). That is the stat working in an undefended town,
    not steady use of Gather: hence the garrison.
  - Gather and Help build chased a biter up to `leash` (18) tiles. Now `defend_reach` 4: a
    biter that backs off is let go (check written first, seen red).
  - Hunt had work for 90 s: each map has one camp (6 guards, nothing built yet at 3 min).
    Then free will, which hauls, so a Hunt wolf on a calm map turned **light** (Glacier: +69).
    Now, with no unwon camp left, Hunt hunts the raiders within `hunt.raid_radius` (28) tiles
    of the Den: it goes out to meet a raid (check written first, seen red). With neither camp
    nor raider, free will as before. Panel line: "Hunting raiders".
  - The Build fixture ran out of Food (a Quarry site wants 10), so sites stalled and Raise could
    not pay: fixed in the fixture.
  - Pushes: `site_per_unit` 0.35 -> **0.10**, `build_per_second` 0.15 -> **0.05** (Help build
    reached the Frost Warden in 4 min), `damage_per_hp` -0.30 -> **-0.45**, `kill` -2 -> **-3**,
    `wreck_per_hp` -0.12 -> **-0.18** (Hunt took 17-19 min).
- Final table (minutes after the wolf came at 3:08; 30-min runs; own_hits 0 and buildings
  lost 0 in every run; camp buildings wrecked 0 in every run, as the camp falls before it builds):

  | Map | Gather -> Frost Warden | Help build -> Frost Warden | Hunt -> Night Pelt |
  |---|---|---|---|
  | Meadow | **11.9** (hauled 283 W + 181 S; 18 kills in self-defence; ends grey +3) | **11.5** (450 units to 23 sites, 2 Raises; ends +81) | **13.0** (35 kills, 1 camp won, 8 Dreads) |
  | Glacier Teeth | **9.7** (370 W + 311 S; 0 kills; ends +100) | **9.6** (395 units, 21 sites, 1 Raise) | **13.1** (43 kills, 1 camp, 6 Dreads) |
  | Ashfall Caldera | **10.0** (331 W + 311 S; 3 kills) | **8.8** (446 units, 23 sites, 2 Raises) | **16.6** (33 kills, 1 camp, 6 Dreads) |

- `test_wolf_unit` 338/0.

### Step 10: frame time, gate, push, deploy (done)
- `tests/alive_perf.gd -- --den=1 --trees=1 [--form=grey|frost|night --power=1]`, xvfb on
  software GL, interleaved runs; "before" is a worktree at `37eec86` (game `2dff979`):

  | Run | ms per frame | vs before |
  |---|---|---|
  | before (6 runs) | 5.283, 4.777, 5.087, 5.231, 5.128, 4.946: mean **5.075** | |
  | grey (6 runs) | 5.516, 5.051, 5.114, 5.070, 5.046, 4.997: mean **5.132** | +0.06 |
  | Frost Warden, a watered Farm (its drops) (3) | 5.412, 5.137, 5.112: mean **5.220** | +0.15 |
  | Night Pelt, Dread on (its motes) (3) | 5.218, 5.075, 4.931: mean **5.075** | +0.00 |

  Run-to-run noise is about +/-0.3 ms; every mean is within +0.2.
- Gate on `28fbe69`: **97 suites, 6,938 passed, 0 failed**, every rc 0, no `SCRIPT ERROR`
  (sequential, own `XDG_DATA_HOME` each). `main` fast-forwarded `37eec86` -> `28fbe69`.
- Export `--export-pack "Web"`: **1,729,728 B**, sha256 `d3e84d1b00887f959cf226c8d5ac7917
  4451e2654801f5e3973c4e29e9c6019e` (two exports, the same bytes). Site `2151934` on `main`
  and the branch; Vercel served it after about 2 min, and the **served** file matched size
  and sha256. Headless Chromium on /play: the game loads, "Start game" opens Meadow, 30 s
  of play, 0 console errors, the pck 200.

### Step 11: shots and docs (done)
- `tests/den_shot.gd --part=panel|forms|powers` (xvfb): `screenshots/wolf_jobs_panel(_phone)`
  (Gather marked, "Fetching Wood", leans light; the phone bar one page), `wolf_jobs_forms` (the
  three forms by the Den), `wolf_jobs_raise`, `wolf_jobs_water`, `wolf_jobs_dread`, each with a
  3x copy; `wolf_forms_sheet_6x.png` (the art beside a Shieldman). Two fixture fixes seen in the
  first takes: the Dread shot froze a bite's hit flash and the form change's puff (it now warms
  Dread up on the town's clock only), and the panel shot caught the wolf before its first
  decision (the store was over its cap, so Gather had fallen back: the shot now leaves room).
  Sent to Jamie.
- Docs: this section, `WOLF_CREATURE_PLAN.md` section 10 (Hunt's raiders, `defend_reach`, the
  tuned pushes, the pace), `CHECKPOINT.md`, `CLAUDE.md` "What is open".
- Not verified: the wolf in the browser build (the smoke test does not place a Keep and wait
  3 min); any of it on a phone or on Jamie's GTX 1050 Ti; a whole played game with each job.
- Asked Jamie: does a camp whose last guard the wolf kills count as won (overlaps settlements
  stage 5)? Is Hunt hunting raiders once its camp is gone what he wants? Watering a perk and
  Raise the power? Hunt from the start wrecks nothing (the camp falls before it builds).
  **Jamie (2026-12-13): "yes this is all fine"**: all four stay as built; no change.


## The "every voice busy" sfx check no longer depends on load (2026-12-12, night shift)

`tests/test_sfx.gd`'s pause check played a real stream on all 16 voices, awaited one
frame and then required 16 still playing. The real streams are short (the longest in
`assets/sfx` is 1.7 s, `wave_start` is 1.3 s), so **one long frame** — exactly what this PC
gives under a full gate — let them finish and the count fell below 16 with no code change.
That was the flake CHECKPOINT listed as "worth making robust, not weaker"; it was never
observed in this run's gates, but it is reproduced deterministically.

- **The mechanism**, measured with `tests/probe_sfx_voices.gd` (new, headless, prints the
  counts): a fill then a same-frame count is 16/16; after one frame 16/16; after a 250 ms
  stall 16/16; after a 2000 ms stall **0/16**. `AudioStreamPlayer.play()` reports
  `playing == true` immediately, so nothing has to wait a frame.
- **The failing reproduction**: the old check with a 1.6 s stall inserted before its
  `await frames(1)` printed `FAIL: ...even with every voice busy (oldest UI sound gives
  way)` — the only change being how long that frame took.
- **The fix** (`200eb07`): a `fill_voices(sfx)` helper fills the voices and returns
  `playing_count()` in the same frame; the old one-line check is now two — "every one of
  the 16 voices busy (N)" and "a menu click plays even with every voice busy". Stronger
  (two checks, and a wrong count is named instead of hiding inside a failed `and`), not
  weaker, and structurally independent of frame length. `test_sfx` 159 -> 160 checks.
  A second run with two CPU hogs running stayed 160/0.
- `tests/probe_sfx_voices.gd` is kept: it is the measurement, and it is not a `test_*.gd`,
  so the gate ignores it.
- **Gate**: before any change (main `808db60`, log `night-1212-0826`): **91 suites,
  6273 passed, 0 failed, SCRIPT_ERROR 0**, rc 0. After (`night-1212-0837b`): **91 suites,
  6274 passed, 0 failed, SCRIPT_ERROR 0**, rc 0. The extra check is the split above.
- `6a585d5` (chore): the four `.uid` files the `construction-c2` merge left untracked
  (`scripts/builders.gd`, `tests/test_builders.gd`, `tests/builders_shot.gd`,
  `tests/probe_build_times.gd`) are now in git, so a fresh checkout is clean.
- **Not verified**: the flake in its natural habitat (it did not appear in tonight's two
  full gates); nothing else in the game changed, so nothing else needs a look.


## The builder's pace is now asserted (2026-12-13, night shift)

`tests/probe_build_times.gd` measured a House at 33.7 s with one builder (Market 91.8,
Monument 297.0) and **nothing read those numbers**: a slower walk, a smaller load or an
extra trip per site would have changed how long every build takes and no suite would have
said so. That was the small job CHECKPOINT named next; it is `test_builders.gd` Part 13 now.

- **The check** (`b3130f3`). A fresh town, a Storehouse on the first free 2x2 spot by the
  Keep, the type's site 6 tiles off it with a walkable way, one builder, plenty of stock,
  then the town ticked by hand until the building stands. Per type (house, market,
  monument), four checks that each guard a different number:
  - the trips it took equal what the cost and one load need (15 Wood = 2 trips of 10 + 5;
    the sum is derived from `data/buildings.json` and `builder_load`, not written down);
  - it is never faster than `construction.seconds_for(type)` — the site cannot advance
    while the builder walks;
  - the walking half (`t - work`) equals the ground it covered, `builder.walked` px at the
    pinned `WALK_SPEED` of 18 px/s, within one tick per arrival (2 per trip + 1);
  - the whole build is within 15% of the measured baseline.
- **The baseline is the suite's own rig, not the probe's**: `spot()` puts the Storehouse at
  `(20,36)` and the site search lands at `(14,30)` — 12 tiles from the Keep, where the
  probe's site is 6 — so the same builds measure **50.6 / 130.1 / 452.5 s** here versus the
  probe's 33.7 / 91.8 / 297.0. Deterministic: the clock is manual, no frames, three runs
  printed identical numbers. The table is a pacing contract; a deliberate pacing change
  updates it, an accident fails.
- **Teeth, proven by mutation**: `WALK_SPEED` 18 -> 9 fails the speed pin, the walking-half
  check (39.11 s of walk against 78.27 s taken) and the time band on all three types;
  `builder_load` 10 -> 5 fails the time band on all three (and the older load checks).
  Both reverted before the commit.
- `test_builders` **118 -> 143 checks** (25 more: the speed pin, seven checks per type, and
  the fresh-town Keep each of the three places); suite alone 143 passed, 0 failed, and it is
  the only suite that moved.
- **Gate**: before any change (main `8183001`, log `night-1213-0759`): **91 suites,
  6274 passed, 0 failed, SCRIPT_ERROR 0**, rc 0. After (`b3130f3`, log `night-1213-0807b`):
  **91 suites, 6299 passed, 0 failed, SCRIPT_ERROR 0**, rc 0 -- `test_builders` is the only
  suite whose line differs between the two summaries.
- **Not verified**: nothing here on a real window — the check is headless by design; the
  numbers are this PC's, though they come from a manual clock so load should not move them
  (one run was made with the machine quiet).


## Map editor stage 2: the window (2026-12-13, Hermes/DeepSeek, branch `map-editor-2`)

Goal (docs/MAP_EDITOR_PLAN.md stage 2): `godot --path . res://scenes/map_editor.tscn`
opens a window that draws one real map with the game's own terrain art, a top bar
whose New / Open / Save / Save as work, a status line, zoom 1x-3x, panning and a live
hover tile. No painting (stage 3), no inspector (stage 4).

### Step 1: import and baseline (done)
- Import: `--headless --path . --import`, rc 0 (all assets in place).
- Baselines, each alone with `APPDATA=ck-qa/appdata/mapedit2`:
  `test_map_doc` **123 passed, 0 failed** (rc 0, no `SCRIPT ERROR`);
  `test_maps` **33 passed, 0 failed** (rc 0, no `SCRIPT ERROR`).
- Next: write `tests/test_map_editor_ui.gd` (checks a-g) and see it red.

### Step 2: the suite, written first (done; seen red)
- `tests/test_map_editor_ui.gd` (checks a-g, ~60 checks) written against the planned
  names; `view.terrain.biome` is compared to the biome's sprite folder
  (`MapCatalog.biome(id).get("ground", "")`), because `scripts/town.gd` passes
  `biome.ground` to `TerrainView.setup` and meadow's ground is `""` (the grass tiles),
  not `"meadow"`.
- Run: **0 passed, 1 failed**, rc from the pipeline not checked (tail last), first
  errors exactly:
  `ERROR: Cannot open file 'res://scenes/map_editor.tscn'.` /
  `ERROR: Failed loading resource: res://scenes/map_editor.tscn.` /
  `FAIL: the editor scene exists (res://scenes/map_editor.tscn)`.
- Not committing red; the scene and scripts come next.
- Next: `scenes/map_editor.tscn`, `editor_app.gd`, `editor_view.gd`.

### Step 3: the scene, the canvas, the bar (done; a, b, c, f, g green)
- New files: `scenes/map_editor.tscn` (a root `Node` with `editor_app.gd`, like
  main.tscn), `scripts/map_editor/editor_app.gd`, `scripts/map_editor/editor_view.gd`
  (+ their `.gd.uid`s from `--import`). No other file changed.
- The canvas is `EditorView`: one `GridModel(MapDoc.W, MapDoc.H)` filled from the doc
  ("water" where `doc.is_water`, "rock" where `doc.is_obstacle`, nothing else, in two
  `set_terrain_many` batches), a `TerrainView` child set up with the biome's sprite
  folder (meadow's is `""`, so it draws the grass tiles), markers (cave = 2x2 grey box
  with its id, object = 8x8 brown square, the Keep's 3x3 in white, the map's border),
  the grid layer and the hover layer. The old TerrainView is freed and the grid rebuilt
  on every open / new; the view never writes the doc.
- Camera: `origin` (world point at the window's top-left) and `zoom` become this node's
  transform; `set_origin` clamps to `[0, map - window]` per axis (a map smaller than the
  window is centred), `set_zoom` keeps the middle of the window on the same world point,
  the grid layer is visible at 2x and up.
- The bar is a `CanvasLayer` with an `HBoxContainer`: New, Open (MenuButton listing the
  `.json` files in data/maps/ except maps.json, sorted, read from the folder), Save,
  Save as (a PanelContainer with a LineEdit; Enter or `text_submitted` saves) and the
  status Label. Buttons are `FOCUS_NONE` so keys always reach the canvas. Save writes
  to `save_dir` (default `MapDoc.DIR`; the suite points it at `user://`).
- Status: `<path or "unsaved">  <* when dirty>  problems: <n>  tile x,y`; rebuilt every
  frame, the Label is only set when the text changes.
- Suite run: **89 passed, 15 failed**, rc 1, no `SCRIPT ERROR`: exactly checks d and e
  red (no key / mouse input wired yet; the view's zoom is still 1x), a, b, c, f, g green
  (all four maps' 3,072 tiles compared tile by tile against the doc; the Open menu; Save
  and Save as into `user://test_map_editor_ui/`; data/maps/ unchanged byte for byte; New).
- Next: camera keys / middle-button drag / hover (step 4).

### Step 4: zoom, pan, grid, hover (done; the whole suite green)
- `editor_view.gd` `_unhandled_input`: `1`/`2`/`3` set 1x/2x/3x, `-`/`=` step the
  zoom by one (clamped 1-3, the middle of the window stays on the same world point),
  arrows pan one tile per press, the middle button drags the map (it follows the hand;
  the delta comes from the last mouse position, so a synthetic motion without
  `relative` still drags), motion sets `hover_tile` through `screen_to_tile`
  (`floor(world / 16)`, `(-1, -1)` outside the map). Buttons are `FOCUS_NONE`, so no
  Control ever eats those keys.
- `test_map_editor_ui`: **104 passed, 0 failed**, rc 0, no `SCRIPT ERROR`. d: 1x/2x/3x,
  `-`/`=`, the grid hidden at 1x and shown at 2x/3x, 400 arrow presses stopping exactly
  at `origin.x` 512 (the map's right edge) then 0, `origin.y` 768 then 0, and a middle
  drag with a plain motion after the release not panning. e: `(24,40)` -> tile 1,2 at
  1x, `(48,48)` -> tile 1,1 at 3x, a point past the right edge -> `(-1,-1)`, the status
  line following each.
- Headless boot smoke: `--headless --path . res://scenes/map_editor.tscn --quit-after
  120` -> **rc 0**, nothing printed after the engine banner, no `SCRIPT ERROR`.
- Next: `tests/map_editor_shot.gd` and the two screenshots (step 5).

### Step 5: the screenshots (done)
- `tests/map_editor_shot.gd` (a `SceneTree` script, a real window like
  `tests/zoom_shot.gd`): opens the editor scene, meadow at 1x with the origin at the
  top-left (the 48 x 64 map fits the 968 x 1064 editor window), then glacier_teeth at
  2x with the grid, centred on its first cave, and saves the viewport.
- Wrote `screenshots/map_editor_s2_meadow.png` and
  `screenshots/map_editor_s2_glacier_x2.png`, both **968 x 1064**, 145,015 B and 82,858 B
  (the shots after the two fixes below), rc 0. Seen with my
  own eyes: meadow shows the whole map (grass, four lakes, the rock patches, the three
  caves "hollow" / "den" / "pit" as dark 2x2 boxes with labels, the white 3x3 Keep
  outline with the hover tile inside) and the status line
  `res://data/maps/meadow.json    problems: 0  tile 24,40`; glacier shows the tundra
  ground with the grid on, the "fang" cave box and label, its rock bands and a brown
  object square, status `res://data/maps/glacier_teeth.json    problems: 0  tile 9,6`.
- Two fixes seen in the first takes: the bar had no background (its text sat over the
  map at 2x and was hard to read) so it is now an opaque strip
  (`PanelContainer`, palette `1a1420`); cave ids were white on white snow, so each id
  now has a dark backdrop. Suite re-run after both: **104 passed, 0 failed**, rc 0.
- Not verified: any of this by hand in the window (the shots are the evidence); how it
  behaves on a 4K / scaled display; the web build (the editor is not exported).
- Next: the six suites (step 6).

### Step 6: the six suites, each alone (done)
Same `APPDATA=ck-qa/appdata/mapedit2`, one Godot process at a time, every suite its own
run. All six: rc 0, no `SCRIPT ERROR`, no `FAIL`:

| suite | count |
|---|---|
| `test_map_editor_ui` | **104 passed, 0 failed** |
| `test_map_doc` | **123 passed, 0 failed** (baseline, unchanged) |
| `test_maps` | **33 passed, 0 failed** (baseline, unchanged) |
| `test_start_screen` | **151 passed, 0 failed** |
| `test_menu` | **60 passed, 0 failed** |
| `test_scene` | **38 passed, 0 failed** |

The full gate (`tools/run_suites.sh`) was **not** run: the orchestrator runs it.

### Questions for Jamie
1. The editor window sizes itself at run time (content scale off, 968 x 1064 px, no
   border, not always-on-top) because the game's own window is 256 x 256. It is fixed
   (the project's window is not resizable): do you want it resizable, or a different
   size? Nothing else depends on this.
2. **Save over a shipped map is unguarded in this stage**: `save_dir` is
   `res://data/maps/`, so pressing Save on meadow in the real window rewrites
   `data/maps/meadow.json` with no "are you sure" (the plan puts the shipped-id warning
   in a later stage; this stage's prompt says to wire Save to `save_dir` only). Say if
   you want the warning now instead of in stage 6.
3. The 1x/2x-3x grid rule is the editor's own bright grid layer. The ground itself
   keeps the game's faint 10 % tile lines at every zoom (they are part of
   `terrain_view.gd`'s look, the same as in game). Fine, or should 1x hide those too?
4. Nothing else in the stage needed a call from you.

### Not verified
- The window was never used by hand: no real mouse or keyboard in the live window. The
  camera, bar and status are driven by synthetic `InputEvent`s in
  `test_map_editor_ui.gd` plus the two real-window screenshots (which I did look at).
- How the window behaves on a scaled / high-DPI display, on Jamie's own monitor, or on
  Linux: only 1x scaling on Windows 11 was run.
- The game itself: untouched (no `main.tscn`, start screen, key, `data/*.json` or balance
  change); the six suites above are the evidence. The web build was not exported or
  deployed: the editor scene is not in the web export's paths and stage 2 changes no
  gameplay.
- Stage 3 (painting) and 4 (inspector) are not started: no clicks edit anything yet.
- `MapDoc` was not changed this stage (no stage 1 bug found).

### Decisions
- The game marks water as terrain `"water"` and obstacles as `"rock"`
  (`scripts/town.gd` `load_map`), so the editor fills its `GridModel` the same way.
- Window size: the editor scene sets its own window at run time (content scale mode
  disabled, 968 x 1064 px) so the 48 x 64 map is usable; skipped under `--headless`.
  The game scene never does this, so the player's window is unchanged.
- Status label: `<path or "unsaved">  <* when dirty>  problems: <n>  tile x,y`
  (`tile -, -` when the mouse is off the map); "unsaved" = the doc's file does not
  exist on disk yet. Rebuilt each frame and only set when the text changes.

### Not verified
- See the consolidated list at the end of this section.


## Settlements stage 5: a won camp hands over its base (2026-12-13, Hermes/DeepSeek, branch `settlements-5`)

Plan: `docs/SETTLEMENTS_PLAN.md` stage 5; prompt
`C:\Users\jamie\prompts\ck-settlements\05-own-the-base-hermes.md`. Worktree
`Projects for Deepseek/ck_settle5`, cut from origin/main `b78a018`.

Design (as decided by the prompt): ownership is the camp's state, not a new field
— `wall_at()` / `camp_of_cell()` only answer for a living camp (neither won nor
lost). A won camp's standing pieces stay where they are, same type, as ordinary
player buildings (demolishable with the normal refund, raiders' loss reads
"X destroyed!", HP kept); its `built` list stays in the save. `_overrun()` takes
every standing piece of `built` off the map and empties the list. Save version
stays 19; no load code for old saves.

### Step 1: import, baselines, probe (done)
- Import once after the checkout: rc 0.
- Baselines, each run alone with
  `APPDATA=Projects for Deepseek/ck-qa/appdata/settle5`:
  `test_neutral_camps` 58 passed, 0 failed (rc 0); `test_settlement_build`
  35/0 (rc 0); `test_wolf_unit` 338/0 (rc 0). No `SCRIPT ERROR` in any.
- Throwaway probe (`tests/_probe_handover.gd`, not committed; deleted at the end)
  on Meadow, camp `c0` at (15.0, 53.0), ring 5, grown with `camps.tick(every + 1)`:

  | moment | wall_at | camp_of_cell | has_hp | workers_used | pop_cap | pop_used | storage_cap | impress | production |
  |---|---|---|---|---|---|---|---|---|---|
  | no pieces | - | - | - | 0 | 0 | 0 | 100.0 | 0.0 | food/wood/stone/gold 0.0 |
  | 7 pieces (6 walls + farm) | true | c0 | true | 0 | 0 | 0 | 100.0 | 0.0 | all 0.0 |
  | after the win (won=true) | true | c0 | true | 0 | 4 | 0 | 100.0 | 5.0 | all 0.0 |
  | overrun fixture, 7 pieces | true | c0 | true | 0 | 0 | 0 | 100.0 | 0.0 | all 0.0 |
  | after the overrun (lost=true) | true | c0 | true | 0 | 0 | 0 | 100.0 | 0.0 | all 0.0 |

  So a living camp's pieces do NOT feed the player today: no workers, no pop, no
  storage, no production, no impressiveness (impress.gd counts a building only
  when its centre tile is not camp land). Nothing for Questions there. What does
  show is the bug this stage fixes: after the win AND after the overrun the pieces
  are still `wall_at`/`camp_of_cell` of `c0`, so they cannot be demolished.
  (The win's pop_cap 4 and impress 5.0 are the Camp Hall, which is a player
  building already.)

### Step 2: the new checks, red on today's code (done)
Checks a-e are in `tests/test_neutral_camps.gd` (`_test_handover_win` a+d,
`_test_handover_wolf` b, `_test_handover_overrun` c, `_test_handover_old_states` e),
each on its own fresh Meadow game, the camp grown on its own clock
(`camps.tick(Bots.build_every() + 1)`, real `data/bots.json` /
`data/settlements_build.json`). Run on `b78a018` + tests only: **86 passed,
12 failed** (rc 1). The twelve FAIL lines, all for the right reason:

```
FAIL: the won base is the player's: no camp claims it (0 of 7)          (a: wall_at/camp_of_cell still c0)
FAIL: the player may demolish every piece (0 of 7)                      (a: check_remove "The camp's wall")
FAIL: and still the player's: none claimed (0), all removable (0)       (d: same after load)
FAIL: demolishing a handed wall works                                   (a: try_remove refused)
FAIL: and it is gone
FAIL: and it refunds like any wall (+2 wood)
FAIL: and the won camp is no longer its hunt (c0)                       (b: wolf still hunts the won camp)
FAIL: no handed piece is a hunt target (7 of 7)                         (b: _is_hunted_building true)
FAIL: the base is the player's: none claimed (0), all removable (0)     (b)
FAIL: no piece of its base is left on the map (4 of 4)                  (c: _overrun leaves them)
FAIL: and its built list is empty (4)                                   (c)
FAIL: the freed cells are walkable for the army (4 of 4 solid)          (c)
```

Passing already (so not weakened): the pieces stay at their cells with the same
type and their HP, the save carries the won camp's `built`, a camp state with no
`built` key still loads and wins, and a won camp with `built == []` still loads.

### Step 3: the code (done, `a566930`)
- `scripts/camps.gd`, design rule 1: `camp_of_cell()` and `wall_at()` skip a camp
  that is won or lost, so a handover piece is the player's (economy may demolish
  it, main.gd's raider message reads "X destroyed!", no camp claims it).
  Doc comments on both and on `wall_count()` say so. `wall_count()` itself is
  unchanged (it already skipped them).
- design rule 3: `_overrun()` now `model.remove_at()`s every standing piece of
  `built`, empties `built`, and calls `army.rebuild_nav_full()` when anything
  came off the map (the cheap `rebuild_nav()` would keep the old solid points;
  `rebuild_nav_full()` clears them first — once per camp, so the cost is fine).
- one decision beyond the two rules, inside rule 2: `_win()` clears
  `wolf.hunt_camp` when the town's wolf was hunting the camp it just won. Without
  it wolf.gd's `_is_hunted_building()` keeps returning true for the handed
  `built` list (it only reads `camps`), so the wolf would go on wrecking the
  player's new buildings and `may_hit()`/`hunting()` would stay true for a camp
  the design says is nobody's quarry. No wolf.gd edit; the hunt target is
  dropped, which is what `_hunt_target()` does on its next look anyway.
- `test_neutral_camps`: **98 passed, 0 failed**, rc 0 (up from 58/0: 40 new
  checks). Run alone with the suite `APPDATA`.

### Step 4: mutation check (done)
- Undone rule 1: removed the `if c.won or c.get("lost", false): continue` from
  `camp_of_cell()` and `wall_at()` (both back to looking at every camp). 91
  passed, **7 failed**, rc 1 — exactly the a/b/d checks:

```
FAIL: the won base is the player's: no camp claims it (0 of 7)          (a)
FAIL: the player may demolish every piece (0 of 7)                      (a)
FAIL: and still the player's: none claimed (0), all removable (0)       (d)
FAIL: demolishing a handed wall works                                   (a)
FAIL: and it is gone                                                    (a)
FAIL: and it refunds like any wall (+2 wood)                            (a)
FAIL: the base is the player's: none claimed (0), all removable (0)     (b)
```

- Undone rule 3: removed `_overrun()`'s `remove_at()` loop, `c["built"] = []`
  and the `rebuild_nav_full()` call. 95 passed, **3 failed**, rc 1 — exactly c:

```
FAIL: no piece of its base is left on the map (4 of 4)                  (c)
FAIL: and its built list is empty (4)                                   (c)
FAIL: the freed cells are walkable for the army (4 of 4 solid)          (c)
```

- Both restored (`git checkout -- scripts/camps.gd`): `git diff` empty for
  `scripts/`, `test_neutral_camps` **98 passed, 0 failed**, rc 0 again.

### Step 5: the eleven suites, each alone (done, all green)
Every suite run on its own, `APPDATA=Projects for Deepseek/ck-qa/appdata/settle5`,
one Godot process at a time, no `SCRIPT ERROR` line in any:

| suite | count | rc |
|---|---|---|
| test_neutral_camps | 98 passed, 0 failed (58 before) | 0 |
| test_settlement_build | 35 / 0 | 0 |
| test_hostiles | 30 / 0 | 0 |
| test_wolf_unit | 338 / 0 | 0 |
| test_building_hp | 45 / 0 | 0 |
| test_save | 60 / 0 | 0 |
| test_save_v2 | 42 / 0 | 0 |
| test_army | 77 / 0 | 0 |
| test_bots | 34 / 0 | 0 |
| test_raids | 42 / 0 | 0 |
| test_review | 46 / 0 | 0 |

The throwaway probe `tests/_probe_handover.gd` is deleted (never committed).

### Decisions made
- Rule 1 and rule 3 exactly as the prompt states; no owner field, no new file,
  save version untouched (19), `built` stays in the save for a won camp.
- `_overrun()` uses `army.rebuild_nav_full()` (not `rebuild_nav()`): a removal
  makes tiles walkable again and `rebuild_nav()` keeps the old solid points.
  Once per camp, so the cost does not matter.
- `_win()` drops the wolf's `hunt_camp` when it was hunting the camp just won
  (reason in step 3). This is the one thing beyond the two rules.
- The test grows a camp with `camps.tick(Bots.build_every() + 1)` (the camp's own
  clock, real `data/bots.json`), kills guards through `army.damage()` so
  `last_hit_side` is set: a player soldier → won, the wolf unit → won, an orc →
  overrun. The wolf fixture digs its Den with `wolf.dig_den()` (no 180 s wait)
  and sets `hunt_camp` itself; no test-only shortcut in the game code.

### Questions for Jamie
1. The wolf clearing its own hunt when a camp is won lives in `camps.gd::_win()`
   (one line, `wolf.hunt_camp = ""`), because the prompt's file list leaves
   `scripts/wolf.gd` alone. Without it the wolf keeps wrecking the base it just
   handed you (`_is_hunted_building()` reads `built`, which stays in the save).
   Say if you would rather that rule lived in wolf.gd.
2. Nothing else: no balance number changed, no art, no toolbar, no save version.
   `docs/SETTLEMENTS_PLAN.md`, `CHECKPOINT.md` and `CLAUDE.md` are NOT updated
   (the prompt allows only the three files above) — stage 5 needs a line in
   `CHECKPOINT.md` and the plan's table wants a "done" tick when you fold this in.

### Not verified
- Not played in a real window and not exported: no look at the overrun's base
  coming down, the player's demolition of a handed wall, or the raider message
  reading "X destroyed!" for a won camp's piece (the code path is
  `main.gd::_on_building_destroyed` → `camp_of_cell()`, which the checks cover,
  but no frame was drawn).
- The full gate (`tools/run_suites.sh`) was NOT run, as the prompt says; the
  eleven suites above are the whole of what was run. `test_walls`,
  `test_impress`, `wolf_sim`, `map_sim` etc. were not run here.
- Nothing checked on the web build or a phone.


## Orchestration (2026-12-13, Claude local)

Brief: `ORCHESTRATE_LOCAL.md` (the passover prompt for a local Claude routing Hermes on
DeepSeek 4.1 Flash and a local Qwen/Gemma agent). This section is the run's state; it is
updated after every step. Work happens in worktree `ck_orch` (branch `orch-1213`, cut from
`origin/main` `b78a018`); the CornerKingdoms folder itself is not touched (see step 1).

### Step 1: state (08:31)

- `git fetch`: origin/main `b78a018` is 34 commits ahead of local `main`, and **local
  `main` has commits origin lacks** (7 by 08:31, still growing): Hermes's night shift
  (desktop app, profile `game-dev`) is committing in the CornerKingdoms folder itself —
  the sfx busy-voice flake fix, `.uid` files (already upstream), the builders' pace pin
  (`test_builders` Part 13) and its docs. Its last full gate on its own tree
  (`ck-qa/logs/night-1213-0813d`): 91 suites, all 0 failed. Per the brief: not
  fast-forwarded, not rebased, not touched. Question for Jamie below. Everything new is
  cut from `origin/main` instead.
- Live at 08:10: that night shift was running a full gate in the main folder and a second
  Hermes task was patching `god-game` (another project). Both gates had ended by 08:31.
- Worktrees: 40+ old `ck_*` and `.claude/worktrees/*` folders from earlier jobs, all on
  branches already merged or abandoned; none has a running job. Left as they are (deleting
  any that holds unmerged work is Jamie's call).
- Free RAM at start: ~4.1 GB of 15.5 GB.
- Queue (CHECKPOINT unchanged): settlements stage 5 -> map editor stage 2-6 -> pacing
  (needs Jamie) -> small local-agent jobs between stages.

### Questions for Jamie

1. ~~May I rebase the night shift's local commits onto origin/main and push?~~ **Yes**
   (Jamie, 2026-12-13); see "Jamie's answer" above.
2. ~~Pacing: leftmost cave?~~ **Yes** (Jamie, 2026-12-13); done, see "Pacing: the sims'
   first army goes to the leftmost cave". `map_sim` and both `balance_sim` runs pass.
4. ~~`impress_sim` at 4:54: leave it or slow the opening?~~ **"Slow the opening"** (Jamie):
   Noticed 45 -> 48, first level 6:36; see "Pacing: a slower opening".
3. ~~Settlements stage 5: should captured camp pieces refund half or nothing?~~ **"Keep half
   refund"** (Jamie, 2026-12-13): a won camp's pieces stay ordinary player buildings with the
   normal `refund_fraction` 0.5. No change.

### Step 2: how each worker is launched (found on this PC)

- **Hermes** (Hermes Agent desktop app, CLI `hermes` on PATH from WindowsApps). Root
  config `%LOCALAPPDATA%\hermes\config.yaml`: `model.provider: deepseek`,
  `model.default: deepseek-flash` (the provider's model list: `deepseek-flash`,
  `deepseek-v4-pro`), `agent.max_turns: 150`, `agent.run_budget_seconds: 3600`. The
  launch form from Jamie's PowerShell history, made explicit:
  `hermes --provider deepseek -m deepseek-flash --in "<worktree>" -z "<prompt>"`
  (`-z` runs one prompt and exits; `--continue` resumes the last session). One terminal
  tab per job; Claude starts it with run_in_terminal (cwd must be the CornerKingdoms
  folder, `--in` points at the worktree).
- **Local agent**: llama.cpp `llama-server` behind llama-swap at `http://127.0.0.1:8090`
  (OpenAI-compatible; `D:/LocalLLM/config.yaml`). Models: `gemma-smart` (Gemma 4 E4B,
  the default), `gemma-agent` (E2B), `qwen-agent` / `qwen-claude` (Qwen 3.5 4B),
  `qwen-coder-max` / `qwen-coder-fast` (Qwen 2.5 Coder 7B / 3B). No Ollama CLI. Driven
  two ways: the Agentern MCP tool (`ask_agentern`), or
  `python -I ck-qa/local_agent.py <model> <prompt_file> <out_file> [files...]`
  (temperature 0, writes the reply to a file so a script can check it). It has no tools:
  Claude writes its output to disk and commits it. Unload before a gate:
  `curl http://127.0.0.1:8090/unload`.
- Smoke runs in a scratch worktree `ck_scratch` (detached at `b78a018`): Hermes wrote
  `SMOKE_HERMES.txt` = `hermes ok\n` (10 bytes, ~30 s); Gemma answered `local ok`. Both
  checked with `od`, then the worktree was removed.

### Step 3: calibration of the local agent (gemma-smart, temperature 0)

| trial | known answer | result |
|---|---|---|
| 1. `night-1213-0813d/summary.txt` -> Markdown table + TOTAL line | 91 rows; TOTAL suites=91 passed=6299 failed=0 script_errors=0 | **FAIL**: all 91 rows exact, but TOTAL wrong both runs (`suites=65 passed=2493`, then `suites=77 passed=2778`) |
| 2. copy of `data/wolf.json`, `respawn_seconds` 90.0 -> 75.0, nothing else | parse + byte compare against the expected file | **PASS**: parses, value-equal and text-identical |

Checked by script (`check_table.py`, a json/difflib compare). Each run ~105 s at ~18 tok/s.
**Routing from here: summaries only** (the brief's rule for one failed trial). It may copy
rows into a table or draft prose, but it never does arithmetic: any count or total in its
output is computed by a script and compared, and no file edits go to it.

### Step 4: baseline gate (done, matches the cloud)

On `orch-1213` = origin/main `b78a018`, worktree `ck_orch`, with its own APPDATA
(`ck-qa/appdata/orch`) so no other run shares its `user://` files. Script:
`ck-qa/run_suites_wt.sh` = `tools/run_suites.sh` with only the `cd` line changed to
`cd "${CK_WT}"`. Log: `ck-qa/logs/orch-1213-base/`.
**97 suites, 6,938 passed, 0 failed, SCRIPT_ERROR 0, rc 0** (counted by script from
`summary.txt`): exactly the last cloud gate on `28fbe69`. Windows does not differ. It ran
while job 1 ran its own suites with another APPDATA; no suite flaked.

### Jamie's answer: rebase the night shift and push (2026-12-13)

Jamie: "Yes, rebase and push". Done in worktree `ck_night` (branch `night-rebase`, from
local `main` `15f464f`), not in the CornerKingdoms folder: `git rebase origin/main`.
`6a585d5` (.uid files) dropped as already upstream. Conflicts, all resolved by keeping
both sides: PROGRESS.md (upstream's sections first, then the night shift's), CHECKPOINT.md
"Next" (upstream items 4-5 kept, item 6 the sfx flake marked done), and
`tests/test_builders.gd` twice (upstream's ALIVE stage 2 crew tests and the night shift's
Part 13 pace test are independent; order now Part 11, crew, Part 12, Part 13, and the
runner calls the crew tests, then `_test_pace`, then `_test_off_by_default`). Result: 6
commits on `b78a018`, `fd62fac`..`7f536eb`. Gate on it (`ck-qa/logs/orch-1213-night/`): **97 suites, 6,958
passed, 0 failed, but 3 SCRIPT ERRORs in `test_builders`, rc 1: red.** The pace rig read
`builder().walked`, which moved onto each crew `Member` in ALIVE stage 2, so
`_measure_pace` aborted before its walking-half and time-band checks: the 190 passes hid
9 checks that never ran. Fix `eef200a` (test only): the rig holds the lead member through
the build and checks the crew never grew past one. `test_builders` **199 passed, 0 failed**,
no SCRIPT ERROR; mutation `WALK_SPEED` 18 -> 9 fails 7 pace checks (restored). The measured
times (50.6 / 130.1 / 452.5 s) hold with the crew code. Not pushed alone: it goes in with
the two jobs below, under one gate on the exact tree pushed.

### Jobs

| # | job | worker | brief | worktree | branch | state | gate log | landed |
|---|---|---|---|---|---|---|---|---|
| 1 | Settlements stage 5 | Hermes / deepseek-flash | `C:\Users\jamie\prompts\ck-settlements\05-own-the-base-hermes.md` | `ck_settle5` | `settlements-5` (from `b78a018`) | **landed** (exited 08:54) | `ck-qa/logs/orch-1213-review` 98/7,111/0 | `aa75a5a` (merge `985e18b`), live |
| 2 | Map editor stage 2 (the window) | Hermes / deepseek-flash | `C:\Users\jamie\prompts\ck-map-editor\02-the-window-hermes.md` | `ck_mapedit2` | `map-editor-2` (from `b78a018`) | **landed** (ran alongside job 1: disjoint files, 5.6 GB free, own APPDATA; exited 08:53) | `ck-qa/logs/orch-1213-review` 98/7,111/0 | `aa75a5a` (merge `04c6064`), live |
| 3 | Map editor stage 3 (painting) | Hermes / deepseek-flash | `C:\Users\jamie\prompts\ck-map-editor\03-painting-hermes.md` | `ck_mapedit3` | `map-editor-3` (from `aa75a5a`) | **landed** (exited 09:23) | `ck-qa/logs/orch-1213-review2` 98/7,310/0 | `4f094e2` (merge `c532f0e`) |
| 5 | Pacing: a slower opening, Noticed 45 -> 48 (Jamie's answer) | Claude (one number, sims as the measure) | - | `ck_pace2` | `pacing-opening` (from `555d602`) | **landed, live** | `ck-qa/logs/orch-1213-review3` 98/7,310/0 | `d67dd4d` (merge `7f3cd92`) |
| 6 | Map editor stage 4: the inspector | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-map-editor\04-inspector-hermes.md` | `ck_mapedit4` | `map-editor-4` (from `ed7246c`) | **landed** (exited 10:19) | `ck-qa/logs/orch-1213-review4` 98/7,579/0 | merge `f227d16` |
| 7 | Map editor stage 5: Play, New game list, launchers, README | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-map-editor\05-ship-it-hermes.md` | `ck_mapedit5` | `map-editor-5` (from `0fd992e`) | **landed** (exited 11:35) | `ck-qa/logs/orch-1213-review5` 99/7,679/0 | merge `9ab8206` |
| 8 | Map editor stage 6: polish and proof (resizable window, prompts, minimap) | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-map-editor\06-polish-hermes.md` | `ck_mapedit6` | `map-editor-6` (from `6797e60`) | **landed** (exited 12:34) | `ck-qa/logs/orch-1213-review6` 99/7,928/0 | merge `87fab4d` + `b109a21` |
| 9 | Full screen stage 1: the canvas follows a size | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-fullscreen\01-canvas-hermes.md` | `ck_full1` | `fullscreen-1` (from `0f3d173`) | **landed** (exited 12:54) | `ck-qa/logs/orch-1213-review7` 100/7,972/0 | merge `4814452` |
| 10 | Full screen stage 2: the UI follows the canvas | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-fullscreen\02-ui-follows-hermes.md` | `ck_full2` | `fullscreen-2` (from `f4570b0`) | **landed** (13:04-13:14) | `ck-qa/logs/orch-1213-review8` 101/8,155/0 | merge `c2a838f` |
| 11 | Full screen stage 3: frame time on a big canvas | Hermes (measure + cull, a plan stage) | `C:\Users\jamie\prompts\ck-fullscreen\03-fast-hermes.md` | `ck_full3` | `fullscreen-3` (from `621047f`) | **landed** (exited 13:31) | `ck-qa/logs/orch-1213-review9` 101/8,155/0 | merge `0635898` |
| 12 | Full screen stage 4: the switch (Corner / Window / Full screen, F11) | Hermes (multi-file GDScript, a plan stage) | `C:\Users\jamie\prompts\ck-fullscreen\04-switch-hermes.md` | `ck_full4` | `fullscreen-4` (from `11f3975`) | **landed, live** (13:39-13:56) | `ck-qa/logs/orch-1213-review10` 102/8,261/0 | merge `e6b7b59` |
| 4 | Pacing: sims' first army to the leftmost cave (Jamie's answer) | Claude (a few lines, no spend) | - | `ck_pacing` | `pacing-leftmost` (from `b433058`) | **landed**; `impress_sim` 4:54 is a question | `ck-qa/logs/orch-1213-pacing` 98/7,111/0 | `cdb667f` |
| L1 | Gate table for `orch-1213-review` | local / gemma-smart | inline (rows only; `ck-qa/local_agent.py`) | - | - | done: 98 rows exact, totals by script | - | `ck-qa/logs/orch-1213-review/table.md` |

Decisions for job 1 (in the brief): ownership follows the camp's state (a piece is the
camp's only while the camp is living; `wall_at` / `camp_of_cell` skip won and lost
camps), no owner field, no save-version bump; a won camp's standing pieces become
ordinary player buildings (demolish with the normal 0.5 refund); an overrun camp's pieces
are removed; the wolf's kill counts as a win (Jamie, 2026-12-13). Hermes runs only the
stage's eleven suites with its own APPDATA (`ck-qa/appdata/settle5`); the full gate is mine.

### Step 6: review of jobs 1 and 2 (both exited ~08:54)

The start times in the job table were estimates; both Hermes runs took about 15-20 min.

**Job 2, map editor stage 2** (4 commits `f023350`..`ba681a5`; files: `scenes/map_editor.tscn`,
`scripts/map_editor/editor_app.gd`, `editor_view.gd`, `tests/test_map_editor_ui.gd`,
`tests/map_editor_shot.gd`, two screenshots, PROGRESS). Diff read in full: MapDoc stays the
only holder; the grid is rebuilt from the doc; the TerrainView gets the biome's `ground`
folder exactly as `town.gd` passes it; Save goes to `save_dir` (the suite points it at
`user://` and proves data/maps/ unchanged by md5). Nits, not blockers: the status line runs
`doc.problems()` every frame (an editor, cheap enough); a tile that is both lake and obstacle
draws water where the game ends up rock (no shipped map has one; noted in CHECKPOINT for the
stage 3 brief). Screenshot `map_editor_s2_meadow.png` looked at: real meadow tiles, caves,
rock, Keep outline, status line. My reruns (APPDATA `ck-qa/appdata/review`):
`test_map_editor_ui` 104/0, `test_map_doc` 123/0, `test_maps` 33/0, boot smoke rc 0 and no
SCRIPT ERROR: the same as Hermes's report.

**Job 1, settlements stage 5** (5 commits `4b4b2e7`..`c17c33d`; `scripts/camps.gd` +43/-9,
`tests/test_neutral_camps.gd` +266/-0, PROGRESS). Diff read in full: `camp_of_cell` and
`wall_at` skip won and lost camps; `_overrun` removes standing pieces (`remove_at` returns
bool), empties `built`, full nav rebuild once; doc comments updated. One addition outside
the brief's design: `_win` clears `wolf.hunt_camp` when the wolf hunted that camp. Kept: the
wolf re-picks only at its next errand (`_hunt_target` skips won camps), so without it a
mid-errand wolf could still wreck a handed piece through `_is_hunted_building`; check b
covers it. No existing check removed (0 deletions in tests). Red first 86/12, green 98/0,
both mutations bite (rule 1: 7 fails, rule 3: 3 fails). Probe: a living camp's pieces never
counted for the player (no workers, pop, storage or impress) — nothing to fix there. My
reruns: `test_neutral_camps` 98/0, `test_wolf_unit` 338/0, `test_settlement_build` 35/0,
`test_save_v2` 42/0, `test_building_hp` 45/0: the same as Hermes's report.

**How the workers did** (for routing): Hermes on deepseek-flash did both stages in one run
each, inside its file list, test-first with the red output and mutation checks recorded, and
flagged its one out-of-design line instead of hiding it. Good fit for one-stage briefs with
exact file lists. The local model: rows yes, arithmetic no (step 3).

### Landing

Review branch `review-1213` (worktree `ck_night`): `night-rebase` (`eef200a`) + merge
`map-editor-2` + merge `settlements-5` + merge `orch-1213`, then docs (CHECKPOINT top
section, CLAUDE.md "What is open", both plans' tables ticked). Every merge conflicted only
in PROGRESS.md (appended sections), resolved by keeping both in merge order. Full gate on
this tree: `ck-qa/logs/orch-1213-review/`: **98 suites, 7,111 passed, 0 failed, SCRIPT_ERROR 0,
rc 0** (counted by script; `test_builders` 199/0, `test_neutral_camps` 98/0,
`test_map_editor_ui` 104/0).

- Pushed: local `main` moved to `review-1213` (`git reset --keep`; the pre-rebase night
  commits are kept on local branch `night-pre-rebase-1213`, ends `15f464f`), then
  `git push origin main`: `b78a018..aa75a5a`. `main` = `origin/main` = `aa75a5a`.
- Deploy (settlements stage 5 changes gameplay): `--export-pack "Web" build/web/index.pck`
  from `ck_night` at `aa75a5a`, rc 0: **1,743,620 B, sha256
  `9bdcbcd811623a4e695629049198fba236a115920aefb05254168a7cdbc88701`**. Site
  `corner-kingdoms-site` fast-forwarded to `2151934`, pck copied, `"index.pck":1743620`,
  pushed as `429385e`. **Served** `/game/index.pck` after ~2.5 min: 1,743,620 B, same
  sha256 (first try); served `index.html` says 1743620.
- Not verified: the build was not played in a browser; nobody has watched a won camp's
  walls change hands or an overrun base come down in a real window (headless only).


## Pacing: the sims' first army goes to the leftmost cave (2026-12-13, Claude local)

Jamie (2026-12-13): **"Yes, leftmost cave"** — `map_sim`, `balance_sim` and `impress_sim`
send the first army to the leftmost (easiest) cave instead of the nearest. Caves get harder
left to right on every map (`test_maps`), so this is the easy first fight the game means.
Test-only change: a `first_cave(keep_c)` helper in each sim (smallest x; a tie goes to the
nearer cave) replaces the nearest-cave loop; header comments updated. No game or data file.

Measured on this PC (`ck-qa/run_sims.sh`, own APPDATA), before = `main` `b433058`:

| sim | before (nearest cave) | after (leftmost cave) |
|---|---|---|
| `map_sim` meadow | Rootdeep Den [3,4,5]: all 6 lost, FAIL | Mossy Hollow [3,4]: cleared 5:16, 3 lost, **PASS** |
| `map_sim` glacier_teeth | Fang Hollow [3,4]: cleared 5:26, 4 lost, PASS | same cave (it is the leftmost): **PASS** |
| `map_sim` ashfall_caldera | Smoke Vent [3,4,5]: all 6 lost, FAIL | Magma Hollow [3,4]: cleared 5:13, 1 lost, **PASS** |
| `balance_sim` | Rootdeep Den cleared 5:29, 4 lost, PASS | Mossy Hollow cleared 5:14, 2 lost, **PASS** |
| `balance_sim -- --village` | wiped at Rootdeep Den 3:41, FAIL | Mossy Hollow cleared 3:39, 2 lost, **PASS** |
| `impress_sim` | first level 10:02 (cave not cleared), FAIL | cave cleared 3:39, first level **4:54**, FAIL (window 5:00-8:00) |

Logs: `ck-qa/logs/pacing-before/`, `ck-qa/logs/pacing-after/`. Every run rc as shown, no
SCRIPT ERROR.

- `impress_sim` is now red the other way: the town reaches Noticed **6 s early** (the
  cave's reward lands at 3:39). The window (`FIRST_MIN` 300, `FIRST_MAX` 480) is an
  assertion and stays; whether to slow the opening a little (data) or call 4:54 fine is a
  balance choice: **Question for Jamie.**
- Not run: `impress_sim --latch / --pure / --hand`, `raid_sim`, `grow_sim` (they do not
  pick a cave this way, or did not change).


this tree: `ck-qa/logs/orch-1213-review/` (running).

## Map editor stage 3: painting (2026-12-13, Hermes/DeepSeek, branch `map-editor-3`)

Goal (docs/MAP_EDITOR_PLAN.md stage 3): a palette (Water / Rock / Erase / Cave /
Object / Start), a left-drag paints a rect of water or rock or erases what is in the
rect, a left-click drops a cave / an object / the start. Every edit goes through
MapDoc, so Ctrl+Z / Ctrl+Y take it back and redo it and the status line's problem count
follows. Keys: W R E C O S (1/2/3 stay zoom from stage 2). The player's game does not
change.

### Step 1: import and baseline (done)
- Import: `--headless --path . --import`, rc 0.
- Baselines, each alone with `APPDATA=ck-qa/appdata/mapedit3`:
  `test_map_editor_ui` **104 passed, 0 failed** (rc 0, no `SCRIPT ERROR`);
  `test_map_doc` **123 passed, 0 failed** (rc 0, no `SCRIPT ERROR`).
- Next: step 2, the two new MapDoc methods, test first.

### Step 2: MapDoc `paint_terrain` and `erase_rect` (done; seen red first)
- `tests/test_map_doc.gd`: two new functions, `test_paint_terrain` (a rock band
  `[20,30,6,2]` cut by a lake over its left half -> `obstacles == [[23,30,3,2]]`, rock
  over water clears it, clipped `[44,60,10,10]` -> `[44,60,4,4]`, one `undo()` restores
  the exact `to_json()`, a `redo()` repaints, refused kind / off-map rect leave
  `can_undo()` false) and `test_erase_rect` (one rect takes a lake, a rock line, a cave
  inside it and an object inside it in ONE step, the cave and object outside it stay,
  one `undo()` restores the exact text; an empty rect and an off-map rect return false
  and open no undo step; a rect over part of a lake takes that part only, one undo
  restores it).
- Red, seen: **125 passed, 0 failed**, rc 0, but TWO `SCRIPT ERROR` lines (so the rest
  of each function never ran):
  `SCRIPT ERROR: Invalid call. Nonexistent function 'paint_terrain' in base 'RefCounted (MapDoc)'.`
  at `test_map_doc.gd:99` and at `:132` (`erase_rect`'s setup calls it too).
- `scripts/map_editor/map_doc.gd`: `paint_terrain(kind, rect)` (clip, `_snap()` once,
  append the rect to its kind, `_subtract` it from the other) and `erase_rect(rect)`
  (clip, compute the two rect lists and the kept caves/objects, return false without
  `_snap()` when nothing would go, else `_snap()` and write all four lists). Plus one
  private helper `_in_rect(r, t)`. `paint_rect` untouched.
- Green: `test_map_doc` **159 passed, 0 failed**, rc 0, no `SCRIPT ERROR` (123 + 36 new).
- Commit `7910801 map editor: MapDoc paint_terrain and erase_rect, one undo step each`.
- Next: step 3, the "paint" part of `test_map_editor_ui.gd`, written first.

### Step 3: the "paint" part of `test_map_editor_ui.gd`, written first (done; seen red)
- New checks h-n, ~150 of them, driving the real nodes through `root.push_input`:
  the palette's six buttons and the W/R/E/C/O/S keys, the object type row (the
  game's four ids, one lit, O cycles, a button picks one), a press-move-release
  over exactly the dragged tiles (+ its border, + one new rect in the document),
  the drag preview (rect and warning), rock and rock-over-water, a drag off the
  map edge clipped, Erase over water / rock / an object / a cave, Cave / Object
  (each of the 4 types) / Start clicks, three refusals (cave on water, object on
  water, the Keep on water) with `can_undo()` unchanged and the reason in the
  status, Ctrl+Z / Ctrl+Y / Ctrl+Shift+Z, the same at 2x, `TerrainView` still the
  same node and the camera still, the grid equal to the doc on every tile, a
  lake/rock overlap file in `user://` opened through the app showing "rock", and
  the problem count following a lake on the Keep and its undo.
- Helpers added to the suite: `aim(tile, at)`, `tile_point(t)`, `drag(from, to)`,
  `ctrl_key(k, shift)`, `grid_bad()`, `_write(path, text)`. `aim` pans so the
  tile sits at window (176, 120): inside the 256 x 256 headless window and clear
  of the bar (bottom y 35) and the palette (x 4-92).
- Red, seen: **135 passed, 14 failed**, rc 1, first lines:
  `SCRIPT ERROR: Invalid access to property or key 'tool_buttons' on a base object of type 'Node (editor_app.gd)'.`
  (h), `SCRIPT ERROR: Invalid access to property or key 'dragging' on a base object of type 'Node2D (EditorView)'.`
  (i), `SCRIPT ERROR: Invalid access to property or key 'redraws' on a base object of type 'Node2D (Overlay)'.`
  (k), `FAIL: an object is on the map to erase`, `FAIL: the status line says why (res://data/maps/meadow.json    problems: 0  tile 12,10)`.
  Two parse errors on the way (`Cannot infer the type of "first" / "json_before"`:
  `:=` on an untyped `app.*` property, so those are typed) and one duplicated
  `var origin_before`, fixed before the red run above.
- Next: step 4, the palette, the tools, the preview, the edits.

### Step 4: the palette, the tools and the edits (done; the suite is green)
- `scripts/map_editor/editor_app.gd`: `TOOLS`/`TOOL_TEXT`, a `VBoxContainer`
  palette on the bar's CanvasLayer at (4, 40) — six `toggle_mode` buttons, focus
  none, one lit (`set_pressed_no_signal`), the object types in an `HBoxContainer`
  under them shown only with Object (font size 10). `select_tool` (cycles the
  object type when O comes with Object already chosen) and `select_object_type`;
  `_size_palette()` (a VBox only takes its children's size when told to).
  `_unhandled_input`: W/R/E/C/O/S, Ctrl+Z undo, Ctrl+Y or Ctrl+Shift+Z redo.
  `undo`/`redo`/`_after_change` call `view.refresh()` and never move the camera.
  `_on_paint_requested` (water / rock / erase through `paint_terrain` /
  `erase_rect`) and `_on_place_requested` (cave / object / start), each refusal
  naming its reason (`_why_not_cave`, `_why_not_object`, `_why_not_start`).
  `open_map(id, from_dir := MapDoc.DIR)` so a fixture in `user://` opens through
  the same path. Status line is now
  `<path>  <*>  problems: N  tool: <tool[ type]>  tile x,y  <reason>`.
- `scripts/map_editor/editor_view.gd`: `tool` / `object_type` / `drag_rect` /
  `drag_valid` / `dragging`, signals `paint_requested` / `place_requested`, a
  `preview` overlay (green4 `7fa645` for a plain paint, gold2 `e6bf3e` when the
  rect covers a cave, an object or the Keep: still painted, the problems list
  says so), `_on_left` (press starts a rect or places at once; the release
  reports the rect between the press and the release tile, unbounded so MapDoc
  clips it), `tile_unclamped`, `cancel_drag`, `refresh()` (only the tiles that
  differ, then the markers again), and the rock-first order in `_rebuild` (and
  in `refresh`). `Overlay` gained a `redraws` counter (the tests' "the markers
  moved").
- Two layout facts found by measuring, not guessing (a temporary print of the
  rects): the headless window is 256 x 256, the bar strip is y 0-35, and a
  VERTICAL type list put the last three buttons below y 256 where a click cannot
  land — hence the type row is horizontal. The suite's stage 2 hover probes
  ((24, 40) and (48, 48)) also sat under the new palette; they moved to
  (200, 40) -> tile 12,2 and (200, 100) -> tile 4,2 (same assertions, new point).
- `glacier_teeth` really has a tile in both the water and the obstacles: **(12,32)**
  (checked with a script over the four files; meadow, ashfall_caldera and
  greycrag_pass have none). Stage 2's note "no shipped map has such a tile" was
  wrong, and its check b compared the canvas to a water-first rule. That loop now
  uses the game's own rule (rock first) — the assertion ("every tile matches the
  doc") is unchanged, its expected value is the game's.
- One test fixture moved: a cave was placed on (12,20), which is inside meadow's
  lake `[12,17,4,5]`; it is now (12,25), and the erase / preview checks use
  meadow's own caves at (38,4) and (22,5) because (6,4) sits under the palette.
- Green: `test_map_editor_ui` **267 passed, 0 failed**, rc 0, no `SCRIPT ERROR`
  (104 at the stage 2 baseline + 163 new). Headless boot smoke
  `--headless --path . res://scenes/map_editor.tscn --quit-after 120`: **rc 0**,
  nothing printed after the banner.
- Commit `map editor: paint water, rock, caves, objects and the start (stage 3)`.
- Next: step 5, the two mutation checks.

### Step 5: the mutation checks (done; both bite, code restored)
- **Mutation 1**: `editor_view.refresh()` made a no-op (`return` as its first
  line). `test_map_editor_ui` -> **258 passed, 9 failed**:
  `FAIL: the canvas grid equals the doc on every tile (6 wrong)`,
  `FAIL: and the canvas follows (6 wrong)`,
  `FAIL: the canvas follows redo too (10 wrong)`,
  `FAIL: the canvas shows rock there (10 wrong)`,
  `FAIL: and the canvas matches (14 wrong)`,
  `FAIL: the canvas matches the doc after the erases (6 wrong)`,
  `FAIL: and the canvas matches (12 wrong)`,
  `FAIL: the marker layer was drawn again`,
  `FAIL: and the whole grid still matches (2 wrong)`.
- **Mutation 2**: `erase_rect`'s "nothing there" return disabled
  (`if false and ...`), so it always opened an undo step. `test_map_doc` ->
  **157 passed, 2 failed**: `FAIL: erasing empty land returns false`,
  `FAIL: neither opened an undo step`.
- Both restored; `git diff --stat` and `git status --short` print nothing (the
  tree's `scripts/` is exactly the committed code). Green again:
  `test_map_doc` **159 passed, 0 failed**, `test_map_editor_ui` **267 passed,
  0 failed**, rc 0, no `SCRIPT ERROR`.
- Next: step 6, the two stage 3 screenshots.

### Step 6: the two stage 3 screenshots (done)
- `tests/map_editor_shot.gd` extended (the stage 2 shots' code untouched): it now
  also opens meadow at 1x with the origin at the top-left and saves
  `screenshots/map_editor_s3_before.png`, then picks Water with the W key, drags
  (14,30) -> (18,33), picks Rock with R, drags (14,38) -> (20,38) — through the
  same `root.push_input` motion / button / key path the suite drives — and saves
  `screenshots/map_editor_s3_after.png`. It prints
  `after: 11 water rects, 6 rock rects, 0 problems` (meadow ships 10 and 5).
- Run: `--path . --rendering-driver opengl3 -s res://tests/map_editor_shot.gd`,
  rc 0, four `saved ... (968 x 1064)` lines. Seen with my own eyes: the before
  shot has the palette down the left (Water / Rock / Erase / Cave / Object /
  Start, Water lit), the bar with `... problems: 0  tool: water  tile 16,31`, the
  three caves, the Keep and the hover tile; the after shot has the new lake, the
  new 7-tile rock line with its dark block edges, `tool: rock`, the dirty `*`,
  `problems: 0`, Rock lit. PNGs: before 146,768 B, after 147,854 B.
- The re-run also re-rendered the two stage 2 PNGs (the window now carries the
  palette and the `tool:` field). The brief says they stay as they are, so they
  are `git checkout`ed back to their committed bytes (145,015 B and 82,858 B);
  anyone re-running the script gets them rewritten. Not committed as changed.
- Commit `map editor: stage 3 screenshots (meadow before and after a lake and a rock line)`.
- Next: step 7, the six suites and the boot smoke, one at a time.

### Step 7: the six suites and the boot smoke (done)
Same `APPDATA=ck-qa/appdata/mapedit3`, one Godot process at a time, each suite its
own run and its own log (`ck-qa/appdata/mapedit3/s7/`). Every line: `SCRIPT ERROR` 0,
rc 0, no `FAIL`:

| suite | count |
|---|---|
| `test_map_editor_ui` | **267 passed, 0 failed** (104 at the stage 2 baseline) |
| `test_map_doc` | **159 passed, 0 failed** (123 at the baseline) |
| `test_maps` | **33 passed, 0 failed** (baseline, unchanged) |
| `test_start_screen` | **151 passed, 0 failed** (baseline, unchanged) |
| `test_menu` | **60 passed, 0 failed** (baseline, unchanged) |
| `test_scene` | **38 passed, 0 failed** (baseline, unchanged) |

Headless boot smoke `--headless --path . res://scenes/map_editor.tscn
--quit-after 120`: **rc 0**, nothing printed but the engine banner, `SCRIPT ERROR`
count 0. The full gate was **not** run (the orchestrator runs it).

### Decisions
- The palette's object types are one **HBox row** under the six tool buttons, not
  a stacked second list. Reason (measured): the tool column already ends at y 202
  in a 256-px window, so a stacked list put rock / crate / barrel / door at y 226,
  257, 288, 319 — three of the four below the window and impossible to click, which
  is three of the stage's own checks. Reported under Questions as a deviation.
- The view never writes: a left press/release only emits `paint_requested` /
  `place_requested`; the app calls MapDoc and then `view.refresh()`. So undo/redo
  and painting take the same path and there is one writer.
- The status line gained a `tool:` field (`tool: object crate` for Object) and
  shows the last refusal. Stage 2 checks that look for `problems: N` and `tile x,y`
  still read it.
- Painting over a cave / object / Keep is allowed (the brief says so): the preview
  turns gold and `problems()` then lists what the paint broke; the cave in water
  check in `test_map_doc` and the UI suite both cover that it is not silently lost.

### Questions for Jamie
1. **The object type row is horizontal, not a stacked second row** (reason above,
   and it is what makes the four type buttons clickable in the 256-px test window).
   Say the word if you want it stacked in the tall real window; the suite would then
   need a different way to reach the lower buttons.
2. `glacier_teeth.json` has a tile in both the water and the obstacles: **(12,32)**
   (checked over all four files; the other three have none). The game draws it as
   rock and the editor now does the same, so nothing is broken — but the file is
   inconsistent and you may want it cleaned in stage 6. I did not touch `data/maps/`.
3. Re-running `tests/map_editor_shot.gd` also re-renders the two stage 2 PNGs (the
   window now carries the palette and the `tool:` field). They are restored to the
   committed bytes now, as the brief says they stay as they are; say if you would
   rather they were re-shot with the palette.
4. `docs/MAP_EDITOR_PLAN.md`'s stage table still shows stage 3 as open: it is not in
   this brief's file list, so I left it for the orchestrator.

### Not verified
- The window was never used by hand: the evidence is the suite (synthetic
  `push_input` events) and the four screenshots, not a real mouse or keyboard.
- A drag that leaves the **right** edge is checked (tile 45 -> 60 clipped to
  [45,30,3,2]); the left / top / bottom edges are not exercised.
- Painting at 3x (1x and 2x are), the Object tool's own drag path (it places on the
  press, and `cancel_drag()` drops a rect when the tool changes), undo history
  beyond a handful of steps (HISTORY is still 60), and the 4K / scaled display the
  stage 2 note already flagged.
- The counts are from this worktree only; the full gate, the merge and any deploy
  are the orchestrator's.


### Job 3 review: map editor stage 3 (Claude, 2026-12-13)

5 commits `7910801`..`481c80d`, inside the brief's file list (`map_doc.gd` +50, `editor_app.gd`,
`editor_view.gd`, three test files, two screenshots, PROGRESS). Diff read: the view only emits
`paint_requested` / `place_requested`; the app edits through MapDoc; `refresh()` diffs the
grid against the doc and keeps the TerrainView node and the camera; `paint_terrain` and
`erase_rect` each take one undo step and `erase_rect` opens none when nothing is there; the
overlap rule is now rock-wins like `town.gd`. Removed test lines: the stage 2 overlap order
(water-first, now rock-wins on purpose: glacier_teeth (12,32) is in both — my stage 2 note
"no shipped map has one" was wrong) and the hover checks, moved to screen points clear of the
new palette (same assertions). Red first (MapDoc: SCRIPT ERRORs for the missing methods; UI
135/14), both mutations bite. My reruns: `test_map_editor_ui` **267/0**, `test_map_doc`
**159/0**, `test_maps` 33/0, boot smoke rc 0, no SCRIPT ERROR: the same as Hermes's report.
`map_editor_s3_after.png` looked at: palette, a new lake and a rock line, status `*`.
Hermes's questions (object types in one row, re-shooting the stage 2 shots) are cosmetic:
kept as built.


## Pacing: a slower opening — Noticed at 48 (2026-12-13, Claude local)

Jamie (2026-12-13): **"Slow the opening"** — after the sims moved to the leftmost cave,
`impress_sim` reached its first level (Noticed) at 4:54, 6 s before its 5:00-8:00 window.
What drove it: clearing the cave adds `events.cave` 10 plus a tech event's 6 to the bonus at
3:39 (bonus 2.9 -> 19.2), and Noticed needed 45. Kept the cave's reward (it is the reward
feel) and raised the first level's bar instead: `data/impress.json` `levels[1].at`
**45 -> 48**. One number; Admired 95 and Legendary 170 unchanged; no suite pins 45.

Sweep (`ck-qa/sweep_noticed.sh`, logs `ck-qa/logs/pace2-sweep/`), first level by policy:

| Noticed `at` | auto | --latch | --pure |
|---|---|---|---|
| 45 (was) | 4:54 FAIL | - | - |
| **48 (chosen)** | **6:36** | 6:39 | 6:36 |
| 50 | 7:00 | 7:01 | 7:00 |
| 52 | 7:00 | 7:01 | 7:00 |
| 55 | 7:55 | 7:58 | 7:55 |

48 is the lowest value with a comfortable margin both ways (about 1.5 min to either end of
the window). With 48 (`ck-qa/logs/pace2-at48/`): `map_sim` PASS on all three maps (same
caves and times as before the change), `balance_sim` PASS (Mossy Hollow 5:14, 2 lost),
`balance_sim --village` PASS (3:39, 2 lost), `impress_sim` **PASS** (first level 6:36).
Every run rc 0, no SCRIPT ERROR. All three pacing sims are green for the first time on the
48 x 64 maps.

- Not verified: a real game by hand (the opening's feel); `impress_sim --hand`, `grow_sim`
  and `raid_sim` were not rerun (Noticed's radius is 0, so map growth does not read it).


### End of run (2026-12-13, Claude local)

- `main` = `d67dd4d`, pushed. Last gate on the landed code (`7f3cd92` + docs only):
  **98 suites, 7,310 passed, 0 failed**, 0 SCRIPT ERROR, rc 0 (`ck-qa/logs/orch-1213-review3`).
- Live build: exported from `d67dd4d`, `index.pck` **1,753,716 B**, sha256
  `2128a4d177b9349c4a0d3011b6ca1c2c3883b315ae8fcf2a0cfe7a04987acb1c` (has Noticed 48); site
  `7251468`; the **served** file matched size and sha256 on the second poll, served
  index.html says 1753716. Not played in a browser.
- Landed today: settlements stage 5 (Hermes), map editor stages 2 and 3 (Hermes), the night
  shift rebased (+ the `test_builders` pace fix), the sims' leftmost cave, the slower opening.
- Every pacing sim passes on the 48 x 64 maps (`map_sim` x3, `balance_sim`, `--village`,
  `impress_sim`). Questions for Jamie: none open (leftmost cave yes, slow the opening,
  keep the half refund).
- Next: map editor stage 4 (the inspector, Hermes, brief still to write); settlements stage 6
  (tuning); Hermes's cosmetic editor questions (window size, save-over-a-shipped-map guard,
  1x lines) wait for stage 6's polish.
- Left alone (Jamie's call): the old worktrees, `night-pre-rebase-1213` (backup), and today's
  merged branches/worktrees (`ck_orch`, `ck_settle5`, `ck_mapedit2`, `ck_mapedit3`,
  `ck_night`, `ck_pacing`, `ck_pace2`, `ck_review2`) — all their work is on `main`.

### Job 6 launched (2026-12-13 09:56, Claude local)

Jamie: "Yes, start stage 4". Brief `C:\Users\jamie\prompts\ck-map-editor\04-inspector-hermes.md`
(decided in it: a new `editor_panel.gd` on the right, the window widened to fit, at most
1280 px; MapDoc gets only `problem_list()` with `problems()` built on it, every string
unchanged; a field commit = one undo step, a same-value commit none; the Cave tool selects an
existing cave; a problem click centres its tile). Launch, from the CornerKingdoms folder:
`hermes --provider deepseek -m deepseek-flash --in "...\ck_mapedit4" -z "Read the file
...04-inspector-hermes.md completely, then carry it out exactly..."`. APPDATA `mapedit4`.
Free RAM at launch 5.6 GB; nothing else running. Do not relaunch while pid 15160 lives.



## Map editor stage 4: the inspector (2026-12-13, Hermes/DeepSeek, branch `map-editor-4`)

Plan: `docs/MAP_EDITOR_PLAN.md` stage 4; prompt
`C:\Users\jamie\prompts\ck-map-editor\04-inspector-hermes.md`. Worktree
`Projects for Deepseek/ck_mapedit4`, cut from `main` after stage 3. Goal: an inspector
panel on the right of the editor window (map fields, the selected cave's numbers, the
objects list, the live problems list that jumps to its tile); every edit through
MapDoc, so Ctrl+Z / Ctrl+Y take it back and the panel follows.

### Step 1: import and baseline (done)
- Import once after the checkout: `--headless --path . --import`, rc 0.
- Baselines, each alone with `APPDATA=Projects for Deepseek/ck-qa/appdata/mapedit4`
  and `GODOT=Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe`:
  `test_map_editor_ui` **267 passed, 0 failed** (rc 0, no `SCRIPT ERROR`);
  `test_map_doc` **159 passed, 0 failed** (rc 0, no `SCRIPT ERROR`).
- Next: step 2, `MapDoc.problem_list()`, test first.

### Step 2: MapDoc `problem_list` (done; seen red first)
- `tests/test_map_doc.gd`: `test_problem_list()` (5 checks per shipped map plus the
  broken / kept fixtures' lists, via a `_checks_problem_list(d, label)` helper), and
  the tile / field cases: a Keep with one water tile in its 3 x 3 -> the first bad
  cell; a cave with rock under it -> the cave's tile; an object with water under it ->
  its tile; a rect whose corner is off the map -> the corner clipped into the map;
  an empty name and an empty id -> `field`; "no cave" -> neither tile nor field;
  every `problem_list()` dictionary has exactly the keys text / tile / field.
- Red, seen: **163 passed, 0 failed**, rc 0, and **7 `SCRIPT ERROR` lines**, every one
  the same missing method:
  `SCRIPT ERROR: Invalid call. Nonexistent function 'problem_list' in base 'RefCounted (MapDoc)'.`
  (the 4 shipped maps' `_checks_problem_list`, the faraway and noid fixtures, and the
  broken / kept ones; the checks after each call never ran, so the count is short).
- `scripts/map_editor/map_doc.gd`: `problem_list() -> Array` (the old body of
  `problems()`, each entry `{text, tile, field}` through a `_problem()` helper and a
  `_clip_tile()` for rect corners / far-away tiles), and `problems()` is now the texts
  of it, unchanged in string and order.
- One expectation of mine was wrong on the first green run: `FAIL: the missing cave has
  neither tile nor field (3)` — the noid fixture has three tile-less problems (id,
  biome, the missing cave), so the counters counted the `field` ones too. The assertion
  is the same; the check now counts only entries with a tile AND a field of "". Then:
- Green: `test_map_doc` **199 passed, 0 failed**, rc 0, no `SCRIPT ERROR` (159 + 40).
- Commit `b0ba58b map editor: MapDoc problem_list (each problem's tile or field)`.

### Step 3: the "inspector" part of test_map_editor_ui.gd, written first (done; seen red)
- New parts o-s at the end of the suite, ~215 checks: the panel's place and width,
  meadow's map fields and lists, each field commit / refusal / same-value commit, the
  biome redraw with the camera still, each cave's numbers from the document, the waves
  / radii / rewards / dungeon / id / name edits with Ctrl+Z and Ctrl+Y, the cave id and
  waves refusals, Delete cave, the objects list + Remove, the problems list (a lake on
  the Keep and its undo, a problem at the map's edge, field problems focusing their
  field), typing tool letters into a field, and a click + drag on the panel.
- Helpers: `panel_shown(on)` (the panel is 300 px on the right and the headless window
  is 256 x 256, so it covers the canvas: the checks that click the canvas hide it),
  `depth()` (undo to the start and redo back, so "no undo step" is a count, not a
  flag), `commit_line`, `waves_text_of`, `only_changed` / `cave_only_changed` (compare
  parsed `to_json()` around the one key), `typed_key(ch)` (a keypress with its
  character, as a real keyboard sends it).
- Panel fields are driven through their own API: LineEdits by setting `text` and
  emitting `text_submitted` (Enter), SpinBoxes by setting `value`, OptionButtons by
  `select()` + `item_selected`, ItemLists by `select()` + `item_selected`, and the two
  buttons (Delete cave, Remove) by `pressed.emit()` because their rows sit below the
  256-px headless window (the stage 3 lesson). Every canvas click and drag goes through
  the real `root.push_input` path with the panel hidden for that click.
- One stage 3 assertion changed by this stage's design, in `test_refusals`: a click on
  a cave tile with the Cave tool used to say "already has a cave" and is now a
  *selection* of that cave (the brief's rule), so the check is
  `app.selected_cave_id() == "den"`; "and there is no second cave there" and "opened
  no undo step" are unchanged and still there.
- Red, seen: **263 passed, 5 failed**, rc 1, one `SCRIPT ERROR`:
  `SCRIPT ERROR: Invalid call. Nonexistent function 'selected_cave_id' in base 'Node (editor_app.gd)'.`
  (which also cut the four checks after it in `test_refusals` short). The FAIL lines:
  `FAIL: the window has an inspector panel (is it a PanelContainer?)` and the same for
  test_inspector_caves / _objects / _problems / _input.
- Not committed red. Two lessons: a runtime error inside a coroutine aborts the rest of
  that coroutine, so the panel guard reads `var p = app.get("panel")` (a plain
  `app.panel` SCRIPT ERROR stopped the whole suite and hung it until the timeout).
- Next: step 4, `editor_panel.gd`, the wider window and the wiring.

### Step 4: the panel, the wider window, the wiring (done; the suite is green)
- New file `scripts/map_editor/editor_panel.gd` (`extends PanelContainer`, built in
  code, stock Controls only, palette colours): a `ScrollContainer` + `VBoxContainer`
  with four sections. Map: id / name / info LineEdits (commit on Enter and on losing
  focus, Escape gives the keyboard back), a `biome` OptionButton from
  `MapDoc.biome_ids()`. Cave: an ItemList of `id  x,y`; the selected cave's id, name,
  waves ("3, 4, 5"), spawn_radius / leash_radius SpinBoxes (min 1), one SpinBox per
  `MapDoc.REWARDS` (min 0), a dungeon OptionButton, dungeon_name, "Delete cave".
  Objects: one `type x,y` line each + "Remove". Problems: one line per
  `problem_list()` entry in order, "No problems" when empty.
- 300 px wide, anchored to the window's right edge at y 40, on the bar's CanvasLayer
  (so its clicks and scroll never reach the canvas). `WINDOW_SIZE` is now
  **1268 x 1064** (768 + 200 + 300, under the 1280 cap). In the real window the view
  gets `inset_left` / `inset_right` (the palette's width, the panel's), so the camera
  keeps the whole map between them at 1x; in headless both are 0, so every stage 2 / 3
  camera and click check still holds (no fixture moved).
- `editor_app.gd`: `panel`, `cave_id` (the pick, by id, so an undo that renumbers the
  caves keeps it), `object_tile`, `_shown_biome`; `on_doc_edited()`, `notice()`,
  `refresh_panel()`, `select_cave(i)`, `cave_index()`, `selected_cave_id()`,
  `select_object_at(i)`, `jump_to_tile(t)`; `_after_change()` refreshes the panel too
  and re-syncs the biome art and the picks. `_bind_doc()` (open / new) clears the picks
  and refreshes the panel. With the Cave tool a click on an existing cave selects it,
  and a newly placed cave becomes the selected one.
- `editor_view.gd`: `inset_left` / `inset_right` and `_view_centre()` so the camera
  clamps between them; `centre_on_tile()`, `refresh_art()` (rebuild the TerrainView in
  the document's biome, camera and zoom untouched), `refresh_selection()`;
  `selected_cave_id` / `selected_object_tile` / `mark_tile` drawn in green4 / gold2.
- The panel never writes: every edit goes `MapDoc.set_field` / `set_cave` /
  `remove_cave` / `remove_object_at`, then `app.on_doc_edited()`; a refusal calls
  `app.notice(why)` and puts the fields back from the document (`refresh()`).
- Green: `test_map_editor_ui` **482 passed, 0 failed**, rc 0, no `SCRIPT ERROR`
  (267 at the stage 3 baseline + 215 new; 496 once step 7's cave id / dungeon / name
  undo+redo checks are in). `test_map_doc` unchanged at 199 / 0. Boot
  smoke `--headless --path . res://scenes/map_editor.tscn --quit-after 120`:
  **rc 0**, nothing after the banner.
- Three fixes on the way to green: the Remove button had no `pressed` handler (its
  three checks failed); the problems part needed `W` (a previous part left the Cave
  tool on) and now guards `get_item_text(0)` on an empty list; and the typing checks
  needed keypresses with `unicode` set, because a synthetic `InputEventKey` without a
  character is not text input, so the LineEdit ignored it and the editor's own
  `W/R/E/C/O/S` handler took the key (that is why "tool letters into a field" failed).
- Commit `map editor: the inspector - map fields, caves, objects, problems (stage 4)`.

### Step 5: the mutation checks (done; both bite, code restored)
- **Mutation 1**: `_after_change()`'s `refresh_panel()` commented out, so the panel
  skips its refresh after an undo. `test_map_editor_ui` -> **469 passed, 12 failed**:
  `FAIL: the field shows the slug (Meadow Renamed!)`,
  `FAIL: and the waves field shows the old waves (5, 6, 7)`,
  `FAIL: the SpinBox shows the old value again (5 vs 3)` (spawn_radius),
  `FAIL: the SpinBox shows the old value again (5 vs 7)` (leash_radius),
  `FAIL: the SpinBox shows the old food reward (12)`, `...the old wood reward (12)`,
  `...the old stone reward (12)`, `...the old gold reward (12)`,
  `FAIL: and the list is whole again (2)` (x2: the cave list and the objects list),
  `FAIL: with no stale fields`, `FAIL: the problems list shows it (0)`.
- **Mutation 2**: `_on_problem_selected`'s `app.jump_to_tile(tile)` replaced by `pass`,
  so a problem click marks nothing and moves nothing. **478 passed, 4 failed**:
  `FAIL: clicking the problem centres its tile ((8, 8) vs (24, 40))`,
  `FAIL: and marks it ((-1, -1))`,
  `FAIL: the camera clamps at the map's bottom-right corner ((40.0, 520.0))`,
  `FAIL: the clipped corner tile is still on screen ((720.0, 496.0))`.
- Both restored (`git checkout --`); `git status --short` and `git diff --stat` print
  nothing for `scripts/`. Green again: `test_map_editor_ui` **482 passed, 0 failed**,
  rc 0, no `SCRIPT ERROR`. Committed with the step 4 commit's code (no code change).

### Step 6: the two stage 4 screenshots (done)
- `tests/map_editor_shot.gd` extended (the stage 2 and 3 parts untouched; it still
  writes those four PNGs, which were then `git checkout`ed back to their committed
  bytes). New: meadow at 1x with its 'den' cave picked -> `screenshots/map_editor_s4_cave.png`
  (the inspector with its numbers: waves 3, 4, 5, both radii, the four rewards, the
  dungeon); then meadow again with a lake dragged onto the Keep tile through the real
  mouse path, the view at 2x and that problem clicked in the list ->
  `screenshots/map_editor_s4_problem.png`. It prints
  `layout: window (1268, 1064) viewport (1268.0, 1064.0) origin (-144.0, -20.0) zoom 1.0
  insets 96.0/308.0 palette (88.0, 182.0) panel (300.0, 1020.0)`,
  `cave: den, waves 3, 4, 5, problems 0` and
  `problem: ["the Keep needs 3 x 3 clear tiles at the start: (24, 40) is water"] at
  (24, 40) (zoom 2.0, origin (128.0, 382.0))`.
- Run: `--path . --rendering-driver opengl3 -s res://tests/map_editor_shot.gd`, rc 0,
  six `saved ... (1268 x 1064)` lines. PNGs: `map_editor_s4_cave.png` **166,347 B**,
  `map_editor_s4_problem.png` **100,960 B**; the four older shots are back at their
  committed bytes (145,015 / 82,858 / 146,768 / 147,854 B).
- Seen with my own eyes (crops too): the cave shot has the palette down the left, the
  whole 48 x 64 map between it and the panel, the 'den' box outlined in gold with its
  label, the panel listing hollow / den / pit with den lit and its numbers down to
  dungeon_name, "No problems"; the problem shot is at 2x, centred on the Keep (the white
  3 x 3 outline in the canvas' middle) with the one lake tile over it ringed in white,
  `problems: 1`, and the problems list showing "the Keep needs 3 x 3 clear tiles at ...".
- Two fixes seen in the first takes: the map sat 48 px left of centre (the sign of the
  inset in `_clamp_axis`: `origin` is the world point at the window's top-left, so the
  centring is `(span - canvas) / 2 - inset` and the clamp is
  `[-inset, span - canvas - inset]`); and a green4 outline is invisible on the grass, so
  the selection is gold2 and the problem's mark is white (both palette colours). The
  problem shot is at 2x because at 1x the whole map fits the window, so the camera
  correctly cannot move and the jump would not show.
- The problems list clips a long problem with "...": the full sentence is in the
  document and on the status line's count; widening it is stage 6's polish.
- Commit `6d8efcc map editor: stage 4 screenshots (a cave picked, a problem jumped to)`
  — which also carries the two fixes above in `editor_view.gd` (the `_clamp_axis` sign
  and the two colours), seen and made while shooting.

### Step 7: the six suites and the boot smoke (done)
- Before the sweep, three checks the brief's list asked for and step 4 had left implicit:
  the cave *id*, the *dungeon* and the *name* each get their Ctrl+Z ("restores the exact
  document (…)") and Ctrl+Y, with the field / option / list showing the old value again.
  The cave id's undo takes the pick with it (the pick is the id it held), so the test
  takes the cave again before the name edits and checks that; the redo leaves it
  cleared. `test_map_editor_ui` then **496 passed, 0 failed**. The mutation runs above
  were on the 482-check file and bite in the same checks (the 14 added ones are of the
  same "the field shows the old value" family).
- Same `APPDATA=ck-qa/appdata/mapedit4`, one Godot process at a time, each suite its own
  log (`$APPDATA/s7/`). Every line: no `FAIL`, `SCRIPT ERROR` 0, rc 0:

| suite | count |
|---|---|
| `test_map_editor_ui` | **496 passed, 0 failed** (267 at the stage 3 baseline) |
| `test_map_doc` | **199 passed, 0 failed** (159 at the baseline) |
| `test_maps` | **33 passed, 0 failed** (baseline, unchanged) |
| `test_start_screen` | **151 passed, 0 failed** (baseline, unchanged) |
| `test_menu` | **60 passed, 0 failed** (baseline, unchanged) |
| `test_scene` | **38 passed, 0 failed** (baseline, unchanged) |

- Headless boot smoke `--headless --path . res://scenes/map_editor.tscn --quit-after
  120`: **rc 0**, nothing after the engine banner, `SCRIPT ERROR` 0. The full gate was
  **not** run (the orchestrator runs it).

### Decisions
- The panel is 300 px wide on the right, in a `ScrollContainer` + `VBoxContainer`, stock
  Controls in palette colours, anchored to the window's right edge at y 40. Window
  **1268 x 1064**. In the real window the canvas keeps clear of the palette and the panel
  through `inset_left` / `inset_right`; they stay 0 under `--headless`, which is why no
  stage 2 / 3 fixture had to move (the headless window is still 256 x 256 and its clicks
  and hover points are the same ones).
- The suite hides the panel while it clicks the canvas: a 300 px panel covers the whole
  256-px headless window, so a canvas click would land on the panel. The panel's own
  fields are driven through their API (see step 3) and its two buttons through
  `pressed.emit()` (their rows are below the 256-px window: the stage 3 lesson).
- The cave pick is kept as the cave's **id**, not an index, so it survives an undo that
  renumbers the caves; an undo that removes that id clears the pick and the panel's cave
  fields. The object pick is its tile.
- The biome redraw is decided in `_after_change()` by comparing the document's biome with
  `_shown_biome`, so a biome change, its undo / redo, an open and a New all redraw the
  ground in the right art without touching the camera or the zoom.
- Selection colours: **gold2** for the picked cave / object and **white** for the tile of
  a clicked problem — green4 disappeared against the grass (seen in the first shot);
  all three are palette colours, no new art.
- The waves field refuses `0` itself (MapDoc would coerce it to 1): the brief asks for a
  refusal, an undo step for nothing and a reason, and the field shows the old waves.
- A dungeon change leaves a non-empty `dungeon_name` alone (`MapDoc.set_cave`'s own rule
  from stage 1): the panel shows the name it has, and the name is a field of its own.
- The problem marks: the Keep -> the first bad cell of its 3 x 3; a cave or an object ->
  its tile; a rect outside the map -> its corner, clipped into the map; id / name /
  biome -> the field. `problems()` is now the texts of `problem_list()`, in the same
  order, and `test_map_doc` compares the two on all four map files plus the broken,
  kept, faraway and noid fixtures.
- "No problems" is a Label shown when the list is empty (the ItemList is hidden).

### Fixtures moved
- None. The only stage 3 assertion that changed is the Cave-tool click on a cave
  ("already has a cave" -> it selects that cave, the brief's rule, step 3).

### Questions for Jamie
1. A long problem is clipped with "..." in the 300 px list ("the Keep needs 3 x 3 clear
   tiles at …"). The whole sentence is in the document and the count is on the status
   line; a wrap or a tooltip is stage 6 polish. Say if you want it now.
2. Changing a cave's dungeon leaves its `dungeon_name` as it was (MapDoc only fills it
   when it is empty). A new look for a renamed dungeon is your call; nothing depends on
   this.
3. Re-running `tests/map_editor_shot.gd` rewrites the four stage 2 / 3 PNGs at the new
   1268-wide window; they are `git checkout`ed back to their committed bytes, as the
   stage 3 note said. Say if you would rather they were re-shot with the palette and the
   inspector.
4. Nothing else in this stage needed a call from you.

### Not verified
- The window was never used **by hand**: no real mouse or keyboard in the live window.
  The evidence is the suite (synthetic `root.push_input` events through the real nodes)
  and the two new screenshots, which I did look at (and cropped).
- The panel's **scrolling**: the content fits the 1064-tall window in these shots, and
  the suite checks that a click and a drag on the panel never reach the canvas, but a
  mouse wheel over the panel (ScrollContainer) was not exercised.
- The panel on a scaled / high-DPI display, and the real window on Linux: 1x scaling on
  Windows 11 only.
- The 3x view with the inspector open, a cave or object picked at 2x / 3x, and an object
  removed while its line is picked and then undone (the Remove + undo path is checked).
- The game itself: untouched (no `main.tscn`, start screen, key, `data/*.json` or balance
  change); `data/maps/` is proven byte-identical by the suite's md5 snapshot. The editor
  scene is not in the web export, and nothing was exported or deployed.
- The counts are from this worktree only; the full gate, the merge and any deploy are the
  orchestrator's.

### Job 6 review: map editor stage 4 (Claude, 2026-12-13)

5 commits `b0ba58b`..`39d050e`, inside the brief's file list (+ Godot's `editor_panel.gd.uid`).
Diff read: `problem_list()` returns `{text, tile, field}` and `problems()` is its texts, every
string and its order unchanged (checked line by line); nothing but MapDoc writes `doc.data`
(no `.data[` / `_snap` outside it). Removed test lines: the stage 3 "a Cave click on a cave is
refused, status says so" pair, replaced as the brief asked (the click now selects the cave;
"opened no undo step" kept, a selection check added), and one shot-script comment. Red first
(MapDoc 163/0 with 7 SCRIPT ERRORs; UI 263/5 + a SCRIPT ERROR), both mutations bite (469/12,
478/4). My reruns (APPDATA review): `test_map_editor_ui` **496/0**, `test_map_doc` **199/0**,
`test_maps` 33/0, boot smoke rc 0, no SCRIPT ERROR — same as Hermes. `map_editor_s4_cave.png`
looked at: 'den' picked with its waves 3,4,5, radii 3/7, rewards 20/0/40/30, "No problems";
the empty Objects list is right (meadow has no objects; glacier's 3 are checked line by line).
Gate on `f227d16`: **98 suites, 7,579 passed, 0 failed**, 0 SCRIPT ERROR, rc 0.

Hermes's questions (cosmetic, for stage 6, not blocking): long problems clip with "..." in
the 300 px list (wrap / tooltip?); changing a cave's dungeon keeps its old dungeon_name
(MapDoc fills it only when empty); re-shoot the stage 2/3 screenshots at the new width?

### Job 7 launched (2026-12-13 11:18, Claude local)

Jamie: "Yes, start stage 5". Brief `C:\Users\jamie\prompts\ck-map-editor\05-ship-it-hermes.md`.
Decided in it: Play and Add to New game list act only on a saved map with no problems (else
refused with the reason); Play sets `pending_new` and `started_session` like `main.new_game`,
puts back the game's window (the editor turns content scale, borderless and always-on-top off)
and changes scene to main.tscn; MapCatalog gets `dir` / `index` vars and `forget()` (the only
game-file change, default unchanged) so tests use `user://` and Play never reads a stale cached
map; `MapDoc.add_to_list` keeps `maps.json` byte for byte; a new suite `test_map_editor_play`
(the gate becomes 99 suites); `tools/edit_maps.sh` + `.bat`; a README section. No test may
write `data/maps/`. Free RAM at launch 2.0 GB (Jamie's own apps; nothing of mine running).
Do not relaunch while pid 13536 lives.


## Map editor stage 5: ship it to the game (2026-12-13, Hermes/DeepSeek, branch `map-editor-5`)

Plan: `docs/MAP_EDITOR_PLAN.md` stage 5 ("Play, Add to New game list, tools/edit_maps.sh,
README"); prompt `C:\Users\jamie\prompts\ck-map-editor\05-ship-it-hermes.md`. Worktree
`Projects for Deepseek/ck_mapedit5`, cut from `main` after stage 4 (`0fd992e`). Goal: a
**Play** button that starts the real game (`main.tscn`) on the map being edited, an **Add
to New game list** button that writes `maps.json`, launchers (`tools/edit_maps.sh`,
`tools/edit_maps.bat`) and a README section. The player's game does not change.

### Step 1: import and baseline (done)
- Import once after the checkout: `--headless --path . --import`, rc 0.
- `GODOT=Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe`,
  `APPDATA=Projects for Deepseek/ck-qa/appdata/mapedit5`, one suite at a time:
  `test_map_editor_ui` **496 passed, 0 failed** (rc 0, no `SCRIPT ERROR`);
  `test_map_doc` **199 passed, 0 failed** (rc 0, no `SCRIPT ERROR`);
  `test_maps` **33 passed, 0 failed** (rc 0, no `SCRIPT ERROR`).
- Next: step 2, MapDoc `list_ids` / `add_to_list`, test first.

### Step 2: MapDoc list_ids and add_to_list (done; seen red first)
- `tests/test_map_doc.gd`: new `test_new_game_list()` (15 checks), run straight after the
  three shipped maps' round trip (so the `user://` folder already holds real map files):
  `list_ids` on the shipped `maps.json` is meadow, glacier_teeth, ashfall_caldera; a
  missing list lists nothing; a `user://` copy of the list lists the same three; the
  writer (`MapDoc._write_list(_list_info, list_ids, path)`) writes the unchanged list
  **byte for byte** as the shipped file; `add_to_list("islet")` appends the id last and
  the whole file equals the shipped text with only the last line changed; the info line
  is kept; already listed / no map file in the folder / empty id / spaces: false and the
  file's md5 is unchanged; the shipped `maps.json` is never written (it is read into
  memory and compared).
- Red, seen: **rc 1**, 5 `SCRIPT ERROR` lines, all the missing statics
  (`Parse Error: Static function "add_to_list()" / "_list_info()" not found in base
  "MapDoc"`). A parse error stops the suite before its checks run (the stage 4 lesson
  was about runtime errors inside a coroutine; here nothing ran).
- `scripts/map_editor/map_doc.gd`: `list_ids(index_path)` (reads `maps`), `add_to_list(id,
  index_path)` (empty / already listed / no map file in the list's folder -> false, file
  untouched; else append and write) and the two private helpers it needs,
  `_list_info(path)` and `_write_list(info, ids, path)` (`JSON.stringify(..., "  ", false)
  + "\n"`, which is the shipped file exactly). The test drives `_write_list` /
  `_list_info` directly for the unchanged round trip — there is no other way to reach
  the writer without adding an id, and the brief allows only the two public methods.
- Green: `test_map_doc` **214 passed, 0 failed**, rc 0, no `SCRIPT ERROR` (199 + 15).
  `git status --porcelain data/` empty.
- Commit `map editor: MapDoc list_ids and add_to_list (the New game list, byte for byte)`.

### Step 3: MapCatalog dir, index and forget() (done; seen red first)
- `tests/test_maps.gd`: new part `_test_catalog_dir()` (9 checks) right after
  `_test_catalog()`: `dir` / `index` are the game's own consts by default and the list
  is the shipped three; then `dir` / `index` point at `user://test_maps_dir/` holding a
  copy of the real `greycrag_pass.json` under the id `islet` and a list naming it — after
  `forget()` `ids()` is `["islet"]` and `load_map("islet")` is that file's data (name and
  cave count), `load_map("meadow")` is `{}` there, and `take_pending()` with an unknown id
  still falls back to meadow; back on the defaults (consts + `forget()`) `ids()` is the
  shipped three and meadow loads.
- Red, seen: **rc 1**, `SCRIPT ERROR: Parse Error: Cannot find member "dir" / "index" in
  base "MapCatalog"` and `Static function "forget()" not found`, plus one warning-as-error
  of mine (`var map := JSON.parse_string(...)` is Variant — changed to `=`). Parse error,
  so the suite stopped before its checks.
- `scripts/map_catalog.gd` (only what the brief allows): `static var dir := DIR` and
  `static var index := INDEX`; `ids()` reads `index`, `load_map()` reads `dir` (the
  preview reads through `load_map`, so it follows too); `static func forget()` empties the
  cached list (`_ids = []`) and the map cache (`_cache.clear()`). The consts stay.
- Green, no fixture moved: `test_maps` **42 passed, 0 failed** (33 + 9),
  `test_start_screen` **151 passed, 0 failed**, `test_save_v2` **42 passed, 0 failed**,
  `test_new_land` **36 passed, 0 failed**; every rc 0, no `SCRIPT ERROR`.
  `git status --porcelain data/` empty.
- Commit `maps: MapCatalog dir, index and forget() (the editor's Play reads a fresh map)`.

### Step 4: the play suite and the "ship" part, written first (done; seen red)
- New `tests/test_map_editor_play.gd` (52 checks) — its own file, because Play
  changes the scene: the two buttons and their focus; a clean map never saved in the
  game's folder (Play and Add both say "save it in the map folder first", nothing
  changes, the list file is untouched); a New map's one problem ("fix 1 problem
  first", nothing saved); a map made through the app (a lake dragged at (6,50,4,3), 2
  caves at (8,44) / (40,44), the start at (24,40), no problems, dirty); "save first"
  for both buttons; Save as `test_isle` into the `user://` folder `MapCatalog.dir` /
  `index` point at; Add appends it last (the whole list file is the shipped text with
  that one line added), Add is then disabled and a second press says "already on the
  list" and writes nothing; `project_window()` is the project's own window (viewport
  content scale, 256 x 256, borderless, always on top — cross-checked against
  ProjectSettings); then the map is cached, the first cave moves to (10,44) and is
  saved again, Play is pressed, and the scene is `scenes/main.tscn` running
  `test_isle` with the doc's 2 caves at its tiles, the doc's start, and
  `MapCatalog.pending_new` taken. The statics go back, `data/maps/` is md5-compared.
- `tests/test_map_editor_ui.gd`: a "t. ship" part (24 checks, incl. the 3 Open-menu
  checks): Play and Add to New game list exist, sit after Save as on the bar, take no
  focus; Add is disabled for meadow (on the shipped list) and pressing it anyway says
  "already on the list"; Add is enabled for greycrag_pass (not on the list); a dirty
  map is refused by both with "save first" and no pending map; a lake on the Keep
  makes Play say "fix 1 problem first". It never presses Play on a playable map.
- Red, seen:
  - UI: **496 passed, 0 failed**, rc 0, with **1 `SCRIPT ERROR`** —
    `Invalid access to property or key 'play_button' on a base object of type 'Node
    (editor_app.gd)'` — which aborted `test_ship` (the stage 4 lesson: the aborted
    coroutine leaves the count short, so "0 failed" alone is not green).
  - Play: the first run **hung** (no `finish()`): the same missing-member error fired
    inside `_initialize` itself, which then never called `finish()`. Killed by the
    400 s timeout; a guard now reports a missing bar member as a FAIL and finishes
    (`if app.get(prop) == null`). Second run: **3 passed, 1 failed**, rc 1,
    `FAIL: the editor bar has no ["play_button", "add_list_button"]`.
- Not committed red.

### Step 5: Play, Add to New game list, the window restore (done)
- `scripts/map_editor/editor_app.gd`: `play_button` / `add_list_button` (`_bar_button`,
  so FOCUS_NONE, after Save as); `ship_refusal()` = the one gate both use — problems
  first ("fix N problem(s) first"), then "save first", then "save it in the map folder
  first" when `MapCatalog.dir + id + ".json"` is not there; `_refresh_ship_buttons()`
  greys Add out while `MapDoc.list_ids(MapCatalog.index)` already has the doc's id
  (called from `_build_bar`, `_bind_doc`, `_after_change` and `_save_into`, not every
  frame — it reads the list file); `_on_add_to_list()` = `MapDoc.add_to_list(doc.id(),
  MapCatalog.index)` then `MapCatalog.forget()` and "added to the New game list", or
  "already on the list" / "could not write the New game list" and nothing written;
  `_on_play()` = `MapCatalog.forget()`, `pending_new = doc.id()`,
  `StartScreenScript.started_session = true` (the same two lines `main.new_game` sets),
  `restore_project_window()`, `get_tree().change_scene_to_file("res://scenes/main.tscn")`;
  `project_window()` reads the game's own `display/window/*` settings (viewport content
  scale, 256 x 256, borderless, always on top) and `restore_project_window()` puts them
  on the window — except under `--headless`, where there is no window and the values
  are what the suite checks. A map that is not on the list may be played (a test play).
- Green: `test_map_editor_play` **52 passed, 0 failed**, `test_map_editor_ui`
  **520 passed, 0 failed** (496 + 24), both rc 0, no `SCRIPT ERROR`. Boot smoke
  `--headless --path . res://scenes/map_editor.tscn --quit-after 120`: rc 0, 0
  `SCRIPT ERROR`. `git status --porcelain data/` empty. Godot's
  `tests/test_map_editor_play.gd.uid` added by `--import`.
- Commit `map editor: Play and Add to New game list (stage 5)`.

### Step 6: the launchers and the README section (done)
- New `tools/edit_maps.sh`: `REPO` = this repo, converted with `cygpath -m` when
  git-bash provides it (Godot is a native program and refused the `/c/...` path — the
  first run exited 1 with `Invalid project path specified: "/c/Users/..."`), `GODOT`
  from the environment or `$REPO/../tools/godot/Godot_v4.7.2-stable_win64.exe`, a
  two-line "was not found" message and exit 1 when it is not there, then
  `exec "$GODOT_BIN" --path "$REPO" res://scenes/map_editor.tscn "$@"` — every
  argument after the script's name goes straight to Godot. Writes nothing.
- New `tools/edit_maps.bat` for a double-click: `set "REPO=%~dp0.."`, GODOT from the
  environment or `%REPO%\..\tools\godot\Godot_v4.7.2-stable_win64.exe`, the same
  "was not found" message followed by `pause` (and `if errorlevel 1 pause` after the
  run) so the message stays visible, then the same command line with `%*`.
- **The .sh, run for real:** `tools/edit_maps.sh --headless --quit-after 120` — rc **0**,
  **0** `SCRIPT ERROR`, only the engine banner printed (the `--headless` is mine: the
  pass-through is what carries `--quit-after`, and it keeps a window from opening on
  Jamie's PC during the run). Its "not found" path was run too
  (`GODOT=/nonexistent/godot tools/edit_maps.sh`): the message printed, rc 1.
- `README.md`: a "Map editor" section between Build from source and License — how to
  open it (double-click `tools\edit_maps.bat`, or `tools/edit_maps.sh`), the tools and
  keys (W/R/E/C/O/S, 1/2/3 and -/= zoom, arrows / middle drag, Ctrl+Z / Ctrl+Y), the
  inspector, Save / Save as, Play (no problems, nothing unsaved, saved in the game's
  folder), Add to New game list, and that it writes nothing until you press one of
  those. No other README change.
- Commit `map editor: launchers and the README section`.

### Step 7: the mutation checks (done; both bite, code restored)
- **Mutation 1**: `_on_play`'s `MapCatalog.forget()` commented out, so Play starts the
  game on the cached map. `test_map_editor_play` -> **51 passed, 1 failed**, rc 1:
  `FAIL: at the doc's tiles ([[8, 44], [40, 44]])` (the suite cached the map with the
  cave at (8,44), moved it to (10,44) and saved; without `forget()` Main read the old
  copy). Restored with `git checkout --`.
- **Mutation 2**: `_write_list`'s indent `"  "` changed to `"\t"`, so the list is
  written in another shape. `test_map_doc` -> **212 passed, 2 failed**, rc 1:
  `FAIL: an unchanged list is written back byte for byte` and `FAIL: only the list's
  last line changed (byte for byte)`. Restored with `git checkout --`.
- After restoring: `git diff --stat scripts/` empty, `test_map_doc` **214 passed, 0
  failed**, `test_map_editor_play` **52 passed, 0 failed**, both rc 0, no `SCRIPT ERROR`.

### Step 8: the nine suites and the boot smoke (done)
Same `APPDATA=ck-qa/appdata/mapedit5`, one Godot process at a time, one suite at a
time, each its own log under `$APPDATA/s8-`. Every line: rc 0, `SCRIPT ERROR` 0:

| suite | count | baseline |
|---|---|---|
| `test_map_editor_ui` | **520 passed, 0 failed** | 496 |
| `test_map_editor_play` | **52 passed, 0 failed** | new |
| `test_map_doc` | **214 passed, 0 failed** | 199 |
| `test_maps` | **42 passed, 0 failed** | 33 |
| `test_start_screen` | **151 passed, 0 failed** | 151 |
| `test_menu` | **60 passed, 0 failed** | 60 |
| `test_scene` | **38 passed, 0 failed** | 38 |
| `test_save_v2` | **42 passed, 0 failed** | 42 |
| `test_new_land` | **36 passed, 0 failed** | 36 |

- Headless boot smoke `--headless --path . res://scenes/map_editor.tscn --quit-after
  120`: rc **0**, **0** `SCRIPT ERROR`, nothing after the banner.
- `git status --porcelain data/` empty after all of them (the suites' own md5 snapshots
  of `data/maps/` are in `test_map_editor_ui` and `test_map_editor_play` too).
- The full gate was **not** run (the orchestrator runs it).

### Decisions
- The bar's two new buttons come after Save as in this order: **Play**, then **Add to
  New game list** (`_bar_button`, so FOCUS_NONE like the rest).
- One gate, `ship_refusal()`, serves both buttons, in the brief's order: problems
  ("fix N problem(s) first", singular for 1), then "save first", then "save it in the
  map folder first" when `MapCatalog.dir + id + ".json"` does not exist. Both act on
  the map as saved, so nothing is auto-saved.
- Add greys itself out by reading `MapDoc.list_ids(MapCatalog.index)`; refreshed on
  bar build, open/new, every edit and every save (not every frame: it is a file read).
- `MapDoc._write_list` / `_list_info` are private helpers of `add_to_list`; the suite
  calls them for the "written back unchanged" check because there is no other way to
  reach the writer without adding an id and the brief allows only the two public
  methods.
- Play restores the window from `project_window()` (the game's own
  `display/window/*` settings: viewport content scale, 256 x 256, borderless, always
  on top) only when there is a real window; the suite checks the values.
- The play suite guards missing bar members with `app.get(prop) == null` so a red run
  reports a FAIL and finishes instead of hanging (the stage 4 lesson, learned again:
  the first red run hung because the error fired inside `_initialize`).
- `tools/edit_maps.sh` converts its own path with `cygpath -m` when git-bash provides
  it: Godot is a native program and rejected the MSYS `/c/...` path. Committed as
  mode 755 (`git update-index --chmod=+x`).
- The play suite uses `--headless`-friendly evidence only; nothing in the stage needed
  a screenshot.

### Questions for Jamie
1. **A way back from the game to the editor** is not in this stage (the brief rules it
   out): Play leaves the editor and a relaunch is the only way back. Do you want a
   "back to the editor" path in stage 6 (a key, or Play remembering the map id)?
2. **A "Remove from New game list"** button was not built (the brief rules it out). The
   list can only be edited through Add right now. Say if you want Remove.
3. **Saving over a shipped map asks nothing** (the same note as stage 2, "Save over a
   shipped map is unguarded"): `save_dir` is `res://data/maps/`, so Save on a map
   opened from there rewrites the shipped file straight away; the plan puts the
   shipped-id warning in a later stage and this stage's design did not include it. Do
   you want the once-only confirm in stage 6?
4. Play is allowed on a map that is not on the New game list (a test play, the brief's
   rule), so the game can run a map the start screen never offers. Fine as is?

### Not verified
- **Play was never pressed by hand in a real window.** The evidence is
  `test_map_editor_play` in `--headless` (the scene change, `main.tscn` on the written
  map, its caves and start) and the boot smoke; the window restore is checked as the
  values `project_window()` would set, not on a live window.
- The **.bat was not double-clicked** (checked by reading it); the `.sh` was run with
  `--headless --quit-after 120` (rc 0), so no real editor window was opened on this PC.
- The two new bar buttons at the real 1268 x 1064 window: "Add to New game list" is a
  long label on a row that also holds the status line — nobody has looked at it on a
  screen (no screenshots this stage). The headless window (256 px) clips it; the UI
  suite only checks its state.
- The real write into `res://data/maps/maps.json` (and a Save over a shipped map) was
  never exercised: every check uses `user://` copies, and `data/` is proven unchanged.
- The game after Play was not played (no build, no mouse). The web export and the site
  are untouched, as required.
- The full gate, the merge and any deploy are the orchestrator's.

### Job 7 review: map editor stage 5 (Claude, 2026-12-13)

5 commits `3b5d38e`..`20df691`, inside the brief's file list (+ the new suite's `.uid`). Diff
read: MapCatalog's only change is `ids()` / `load_map()` reading `index` / `dir` (vars that
default to the old consts) and `forget()`; `add_to_list` writes `JSON.stringify(..., "  ",
false) + "\n"`, proven byte for byte against the shipped `maps.json`; Play refuses (problems,
unsaved, never saved in the map folder) before touching anything, then `forget()`,
`pending_new`, `started_session`, the project window back, `change_scene_to_file`. Removed
lines: only the two const reads and an old header comment. The play suite pre-caches the map,
moves a cave and saves, presses Play and finds the moved cave in the running game — so the
`forget()` mutation (51/1) is a real bite. My reruns (APPDATA review): `test_map_editor_play`
**52/0**, `test_map_editor_ui` **520/0**, `test_map_doc` **214/0**, `test_maps` **42/0**,
`test_start_screen` 151/0, `test_new_land` 36/0, `tools/edit_maps.sh --headless --quit-after
120` rc 0; no SCRIPT ERROR; `git status --porcelain data/` empty. The `.bat`'s default Godot
(`..\tools\godot\Godot_v4.7.2-stable_win64.exe`) exists on this PC. Gate on `9ab8206`:
**99 suites, 7,679 passed, 0 failed**, 0 SCRIPT ERROR, rc 0, `data/` untouched.
No deploy: no gameplay change. Hermes also wrote two lessons (cygpath for native Godot,
guarding a suite's `_initialize`) into its own `godot` skill, outside this repo.

Not verified: Play pressed by hand in a real window, the `.bat` double-clicked, the bar with
the two new buttons in the real 1268 px window (the long "Add to New game list" label next
to the status line), a real write to `data/maps/maps.json`.

Questions for Jamie (from Hermes, for stage 6, not blocking): a way back from the game to the
editor? a "Remove from New game list"? the once-only confirm before saving over a shipped map?
is Play on a map not on the list (a test play) fine?

### Job 8 launched, and a full screen plan (2026-12-13 12:22, Claude local)

Jamie's answers to the stage 6 defaults: the editor window **resizable** (the rest as proposed:
ask once before saving over a shipped map, wrap long problems, a cave's dungeon name follows
its dungeon unless typed, re-shoot the screenshots, Play on an unlisted map is fine, no way
back from the game and no "Remove from list" for now). Brief
`C:\Users\jamie\prompts\ck-map-editor\06-polish-hermes.md`. Free RAM at launch 2.6 GB.

He also asked for the GAME: "resizable window for full screen mode too ... and allow player to
change it back to corner mode", and picked **more of the map** (not a bigger 256 x 256) on
**web and desktop**. That is a plan of its own: `docs/FULLSCREEN_PLAN.md` (4 stages; the
switch only appears in stage 4, so stages 1-3 land without the player seeing half a feature).
Its three defaults are under its "Questions for Jamie". Stage 1 starts after job 8 lands.


## Map editor stage 6: polish and proof (2026-12-13, Hermes/DeepSeek, branch `map-editor-6`)

Plan: `docs/MAP_EDITOR_PLAN.md` stage 6 ("Polish + proof"); prompt
`C:\Users\jamie\prompts\ck-map-editor\06-polish-hermes.md`. Worktree
`Projects for Deepseek/ck_mapedit6`, cut from `main` after stage 5 (`6797e60`). Goal: a
resizable window with one `layout(size)`, the once-only save-over-a-shipped-map prompt, the
discard prompt on New/Open, wrapped problem lines, the dungeon-name rule, undo depth proof,
the shortcuts (Ctrl+S / Ctrl+Shift+S / Ctrl+N / Ctrl+O / F5), the inspector minimap, fresh
screenshots and the plan's "Done when" end to end. The player's game does not change.

### Step 1: import and baseline (done)
- Import once after the checkout (`--headless --path . --import`), rc 0.
- Same tools as stage 5: `GODOT=Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe`,
  `APPDATA=ck-qa/appdata/mapedit6`, one suite at a time, each its own log there.
- Baseline: `test_map_editor_ui` **520 passed, 0 failed**; `test_map_editor_play`
  **52 passed, 0 failed**; `test_map_doc` **214 passed, 0 failed**. Every run rc 0,
  `SCRIPT ERROR` 0.

### Step 2: MapDoc, the dungeon name and 60 steps of history (done; seen red first)
- `tests/test_map_doc.gd`: `test_dungeon_name_follows()` (the three dungeons have three
  names; a new cave is hollow + its default name; changing hollow -> den moves a name that
  was hollow's default to den's; one undo puts dungeon and name back exactly, one redo sets
  both; a typed "My Vault" is kept through den -> pit and that is one undo step too; an
  empty name follows; an unknown dungeon is refused with no undo step and no change; the
  stack holds 5 steps, not 6) and `test_history_depth()` (`MapDoc.HISTORY` is 60; 60 edits
  undo in order back to the exact opening `to_json()` text with nothing older; after 61
  edits 60 undos succeed, the 61st returns false, and the text is exactly the state after
  the first edit).
- Red, seen: **rc 1**, `FAIL: the default name follows the dungeon (Hollow Crypt -> Hollow
  Crypt)` and `FAIL: one redo sets both again` (the history checks were already green: the
  60 steps are the code as it was). 296 passed, 2 failed, `SCRIPT ERROR` 0.
- `scripts/map_editor/map_doc.gd`, `set_cave`'s `dungeon` branch only: keep the old name and
  the old dungeon's default name before the change, then set `dungeon_name` to the new
  default when the old name was empty or that default; a typed name is left alone. Still one
  `_snap()`, one undo step.
- Green: `test_map_doc` **298 passed, 0 failed**, rc 0, `SCRIPT ERROR` 0.
- Commit `map editor: a cave's dungeon name follows its dungeon unless typed`.

### Next
- Step 3: the new UI checks and the end-to-end check, then steps 4-8.

### Step 3: the new checks, written first (done; seen red)
- `tests/test_map_editor_ui.gd`, six new sections after "t. ship": **u. the window layout**
  (`layout(960x720 / 1268x1064 / 1920x1080)`: palette and inspector inside the window, the
  inspector 300 px and right of the palette, the bar spanning the window with no control
  past its end, the canvas insets the palette + inspector, `view.canvas_size()`, the camera
  clamped at both corners and the canvas always over the map, then `layout_reset()`);
  **v. the shipped-map prompt** (Save on a shipped map asks `Overwrite the shipped map
  '<id>'?`, nothing written while it waits, Cancel writes nothing and says `nothing was
  saved`, a later Save asks again, OK writes and then the same map does not ask again, Save
  as to a new id never asks, Save as to a shipped id asks and Cancel keeps the doc's id);
  **w. discard on New/Open** (Cancel keeps the exact document and says the map was kept, OK
  goes on); **x. the shortcuts** (Ctrl+S saves, Ctrl+Shift+S the id box, Ctrl+N New, Ctrl+O
  the Open menu, F5 is Play — "save first" — and none of the five acts while the name field
  has the keyboard); **y. the minimap** (a land tile is the biome's `minimap.ground`, a lake
  tile its `liquid`, the Keep white, a cave dark, bigger than 1 px per tile, follows a
  paint, a click centres the view on that tile, the canvas area is outlined and follows the
  camera); **z. wrapped problems** (a fixture map whose two problems are long: every row is
  the whole text, wraps, is drawn over several lines, and a click still jumps to its tile).
- Fixtures moved: `open_map()` (the suite's helper) now answers the discard prompt OK, as a
  person does — the Open section is unchanged otherwise; `test_save`'s Save on meadow now
  answers the shipped-map prompt (meadow is a shipped file) and checks it asked.
- `tests/test_map_editor_play.gd`: **j. the plan's Done when** (a fresh editor: New, the
  tundra biome through the inspector, a lake and a rock line through the canvas' requests,
  three caves at 8,44 / 24,44 / 40,44 each given its own waves and gold in the inspector,
  the start, no problems, Save as `test_three`, Add to the list, Play — the running game has
  the three caves at those tiles with those waves and golds, and the map is the tundra one)
  and **k. round trip** (every map file in `data/maps/` saved through MapDoc into `user://`).
- Red, seen (UI): **rc 1**, 32 `SCRIPT ERROR` lines — `Invalid access to property or key
  'MIN_SIZE'`, `Nonexistent function 'prompt_pending'`, `Invalid access to property or key
  'minimap'` — and 2 FAILs, **515 passed, 2 failed**. The play suite's new part was already
  green at **93 passed, 0 failed** (it uses only stage 5 features; its checks are what the
  implementation then had to keep green).
- Not committed red.

### Step 4: layout, the two prompts, wrapped problems, shortcuts, the minimap (done)
- `scripts/map_editor/editor_app.gd`: `MIN_SIZE` (960 x 720), `BAR_HEIGHT` (40), `strip`
  kept as a member, one `layout(size)` that places the bar strip, the palette, the
  300 px inspector (free of its anchors) and the save-as box and tells the view its
  `view_size` and insets; `_place()` helper; `layout_reset()`; `_size_window()` sets
  `resizable`, `min_size`, the 1268 x 1064 size and connects `size_changed` to
  `_on_window_resized()` → `layout(get_window().size)` (nothing under `--headless`);
  `_sync_insets()` stands down once `layout()` has run. One `ConfirmationDialog` (`ask`),
  `prompt_pending()`, `is_shipped(id)` (a file in `data/maps/` or an id on the game's own
  `data/maps/maps.json` — never a user:// list, so a map just added to the list does not
  start asking), `_save_into()` asks once per shipped id per session (`_asked`), `_write_now()`
  does the write, `_ask_discard()` for New/Open, `_on_ask_yes/_on_ask_no` (Cancel: "nothing
  was saved" / "the map was kept"), `_new_now()`. Keys: Ctrl+S, Ctrl+Shift+S, Ctrl+N, Ctrl+O
  (`open_menu.show_popup()`), F5, all through the same functions, and `_text_focused()` keeps
  them out of a focused LineEdit / TextEdit / SpinBox.
- `scripts/map_editor/editor_view.gd`: `view_size` (0 = the real viewport), `_window()`,
  `canvas_size()`; `_canvas()`/`_view_centre()` read them.
- `scripts/map_editor/editor_panel.gd`: `problem_list` is now the new
  `scripts/map_editor/problem_list.gd` (a VBox of autowrapped buttons keeping the ItemList's
  `clear` / `add_item` / `item_count` / `get_item_text` / `select` / `item_selected`), and
  the new `scripts/map_editor/minimap.gd` sits at the bottom of the column under a "Map"
  heading; `refresh()` refreshes the minimap. New `.uid` files came from `--import`.
- Green: `test_map_editor_ui` **637 passed, 0 failed** (520 + 117), `test_map_editor_play`
  **93 passed, 0 failed**, `test_map_doc` **298 passed, 0 failed**; every run rc 0,
  `SCRIPT ERROR` 0. Boot smoke `--headless --path . res://scenes/map_editor.tscn
  --quit-after 120`: rc 0, `SCRIPT ERROR` 0. `git status --porcelain data/` empty.
- Fixture moved (test-side, not an assertion): the UI layout section's camera expectations
  now allow the axis the map is shorter than the canvas on (at 1268 x 1064 and 1920 x 1080
  the 1024-px map is centred vertically, which is what the view has always done), and `test_shortcuts`'
  Ctrl+N runs on a saved document (the F5 "save first" case moved after it, leaving the
  document dirty on purpose for the focused-field check).
- Commit `map editor: resizable window, save and discard prompts, shortcuts, minimap (stage 6)`.

### Step 5: the end-to-end check green (done)
- `test_map_editor_play` **93 passed, 0 failed** (52 + 41), rc 0, `SCRIPT ERROR` 0, with
  sections j and k above; `data/maps/` md5-untouched (the suite's own snapshot).
- Fixture note on section k: **the three played maps** (meadow, glacier_teeth,
  ashfall_caldera) round-trip **byte for byte**; `greycrag_pass` does not and cannot — it is
  a hand-laid-out fixture file (its caves and objects each sit on one line, 1035 bytes) and
  the editor's writer re-formats it to 1765 bytes with the same values in the same key order,
  which is what the check asserts for it. Changing either file was out of bounds for this
  stage, so this is under Questions for Jamie.
- Commit `map editor: the plan's Done when, end to end`.

### Step 6: the mutation checks (done; both bite, code restored)
- **Mutation 1**: `is_shipped()` made to `return false`, so the shipped-map prompt never
  asks. `test_map_editor_ui` -> **rc 1**, 12 FAILs, the first of them
  `FAIL: Save on the shipped meadow asks first ()`, `FAIL: Save on a shipped map asks ()`,
  `FAIL: nothing is written while it waits`, `FAIL: Save as to a shipped id asks ()`
  (the suite then wrote the files it should not have). Restored with `git checkout --`.
- **Mutation 2**: `set_cave`'s dungeon branch back to only following an empty name
  (`was_name == ""`), so a cave's dungeon name never follows. `test_map_doc` -> **rc 1**,
  2 FAILs: `FAIL: the default name follows the dungeon (Hollow Crypt -> Hollow Crypt)` and
  `FAIL: one redo sets both again` (296 passed, 2 failed). Restored with `git checkout --`.
- After restoring: `git status --porcelain` shows nothing under `scripts/`, `test_map_doc`
  **298 passed, 0 failed**, `test_map_editor_ui` **637 passed, 0 failed**, both rc 0,
  `SCRIPT ERROR` 0.

### Step 7: the screenshots and the README (done)
- `tests/map_editor_shot.gd` (a real window, no `--headless`): the six stage 2/3/4 shots
  re-taken at the current window (1268 x 1064), then two new ones —
  `screenshots/map_editor_s6_full.png` (**1920 x 1080**, a `user://` fixture map whose two
  problems are long sentences, the inspector scrolled to the bottom so the wrapped list and
  the minimap are both in shot) and `screenshots/map_editor_s6_small.png` (**960 x 720**,
  meadow at 1x with a cave picked). The 1920 x 1080 shot is taken borderless: with a title
  bar Windows gave a 1920 x 1071 client area, and the brief asks for 1920 x 1080.
- Run: rc 0, `SCRIPT ERROR` 0, every size printed as asked (1268x1064 x6, 1920x1080,
  960x720). **All eight PNGs looked at**: the whole meadow sits between the palette and the
  inspector at 1268, the problem line in `s4_problem` wraps over two gold lines with the
  canvas area outlined on the minimap, `s6_full` shows the two wrapped problems and the
  Overview minimap with nothing clipped, `s6_small` shows the bar's six buttons and the
  status line ending inside 960 px with the inspector scrolling.
- Two fixes the first shot run found: `Window` has no `resizable` property in 4.7 (the
  assignment was a `SCRIPT ERROR` and left the window at its default size) — the app now
  sets `unresizable = false` and `maximize_disabled = false`; the minimap keeps its 240 px
  width (`SIZE_SHRINK_CENTER`) instead of stretching, and its heading is "Overview" (a
  second "Map" heading in the same inspector read as a mistake).
- `README.md`'s "Map editor" section: the shortcuts, the resizable window and minimum size,
  wrapped problem lines and the minimap, and the two prompts.
- Commit `map editor: stage 6 screenshots and the README shortcuts`.

### Step 8: the seven suites and the boot smoke (done)
Same `APPDATA=ck-qa/appdata/mapedit6`, one Godot process at a time, one suite at a time,
each its own log under `$APPDATA/s8-`. Every line: rc 0, `SCRIPT ERROR` 0.

| suite | count | baseline |
|---|---|---|
| `test_map_editor_ui` | **637 passed, 0 failed** | 520 |
| `test_map_editor_play` | **93 passed, 0 failed** | 52 |
| `test_map_doc` | **298 passed, 0 failed** | 214 |
| `test_maps` | **42 passed, 0 failed** | 33 |
| `test_start_screen` | **151 passed, 0 failed** | 151 |
| `test_menu` | **60 passed, 0 failed** | 60 |
| `test_scene` | **38 passed, 0 failed** | 38 |

- Headless boot smoke `--headless --path . res://scenes/map_editor.tscn --quit-after 120`:
  rc **0**, **0** `SCRIPT ERROR`.
- `git status --porcelain data/` **empty** after all of them (the suites' own md5 snapshots
  of `data/maps/` are in `test_map_editor_ui` and `test_map_editor_play` too).
- The full gate was **not** run (the orchestrator runs it).

### Decisions
- **One `layout(size)`** in `editor_app.gd` places the bar strip, the palette, the
  inspector (free of its anchors, `_place()`) and the save-as box, and hands the view its
  `view_size` and insets; the view draws in that size instead of the real viewport, so the
  suite can lay the editor out at any size in the 256 px headless window. `layout_reset()`
  puts the headless window's own geometry back. Under `--headless` nothing is laid out at
  start-up (the stage 2-5 fixtures click the canvas with no insets); a real window lays out
  at `_ready`, on `size_changed` and at `WINDOW_SIZE` (1268 x 1064, `min_size` 960 x 720,
  `unresizable` false, `maximize_disabled` false).
- **`is_shipped()`** reads the game's own `data/maps/` (files and `maps.json`), never
  `MapCatalog.dir` / `.index` — a map the editor saved into a `user://` folder, or one just
  added to a `user://` list, is not a shipped map, and the play suite's own Save must not
  start asking. The prompt is one `ConfirmationDialog` reused for both questions,
  `prompt_pending()` says which; the "asked" mark is set only by an OK, so a Cancel asks
  again next time.
- **Save as to a shipped id defers the id change too**: on Cancel the document keeps its old
  id and nothing is written (the id would otherwise change before the prompt was answered).
- **The problems list** is a new `scripts/map_editor/problem_list.gd` (a VBox of
  autowrapped buttons) keeping the ItemList's tiny API (`clear`, `add_item`, `item_count`,
  `get_item_text`, `select`, `item_selected`), so the stage 4 checks and the panel's click
  handler did not move; `ItemList` has no `autowrap_mode` in 4.7 (checked in the engine).
- **The minimap** (`scripts/map_editor/minimap.gd`) draws the doc itself from the biome's
  `minimap` colours (`MapCatalog.preview_image` reads by id through `MapCatalog.dir`, so it
  cannot show an unsaved doc without pointing a static elsewhere; the brief allows drawing
  from the doc instead). 5 px per tile (240 x 320), caves dark, objects brown, the Keep
  white — the same colours `preview_image` uses. The visible canvas area is outlined and
  follows the camera (`_process` compares the visible tiles); a click centres the view. It
  sits under an "Overview" heading at the bottom of the scrolling inspector.
- **Shortcuts** call `_on_save` / `_on_save_as` / `_on_new` / `open_menu.show_popup()` /
  `_on_play`, so every prompt and refusal applies; `_text_focused()` keeps them (and the old
  tool letters) out of a focused LineEdit / TextEdit / SpinBox.
- `--import` added the two new scripts' `.uid` files.

### Questions for Jamie
1. **`greycrag_pass.json` cannot round-trip byte for byte.** It is a hand-laid-out fixture
   (its caves and objects each on one line, 1035 bytes); the editor's writer produces the
   same values in the same key order at 1765 bytes. The stage 6 brief asked for "every file
   in `data/maps/` … byte for byte", which is impossible for that file without either
   re-formatting `data/maps/greycrag_pass.json` (out of bounds: never write `data/maps/`) or
   a formatting-preserving writer in `MapDoc` (out of bounds: only the dungeon-name rule).
   The suite now checks the three played maps byte for byte and `greycrag_pass`'s values and
   key order. Say if you want the fixture re-formatted (a data change) or the check left as
   it is.
2. **A way back from the game to the editor** and a **"Remove from New game list"** button
   are still not built (your 2026-12-13 decision: not now). Play on a map not on the list is
   still allowed.
3. Nothing else in the brief needed your word: the layout numbers, the wording of the two
   prompts, the minimap size and colours are mine and listed above.

### Not verified
- **Resizing by hand** (dragging the border, the maximise button): the layout is proven by
  `layout(960x720 / 1268x1064 / 1920x1080)` in the headless suite and by the two screenshots
  taken from a real 1920 x 1080 and a real 960 x 720 window; the `size_changed` handler is
  code, not a drag. `unresizable`/`maximize_disabled` are set, not tried.
- **The prompts clicked in a real window**: `ask` is a real `ConfirmationDialog` and its
  OK/Cancel buttons were pressed in the headless suite (`get_ok_button().pressed.emit()`),
  never with a mouse; the dialog's position on a multi-monitor desktop is untried.
- **A real Save over a shipped map**: every check points `save_dir`/`MapCatalog` at `user://`
  copies and `data/` is proven unchanged (`git status --porcelain data/` empty, md5
  snapshots in two suites). The editor at its own `res://data/maps/` was not asked to
  overwrite anything.
- The **minimap's colours on every biome** were only checked on meadow (its ground, liquid,
  cave, Keep); the other 11 biomes use the same code path and `data/biomes.json` keys.
- The **Ctrl+O menu** is shown/hidden in headless; whether the native popup takes the click
  where the mouse is, on a real window, was not tried.
- The game itself, the web export and the site are untouched (no gameplay change).
- The full gate, the merge and any deploy are the orchestrator's.

### Job 8 review: map editor stage 6 (Claude, 2026-12-13)

6 commits `0f68b80`..`b2d46f0`, inside the brief's file list (+ two new editor scripts,
`minimap.gd` and `problem_list.gd`, and their `.uid`s). Diff read: MapDoc's only change is the
dungeon-name rule (an empty name or the old dungeon's default follows; a typed one stays, one
undo step); removed lines are the replaced ItemList, the old fixed-size code and a comment;
the play suite still ends through `_end`. My reruns (APPDATA review): `test_map_editor_ui`
**637/0**, `test_map_editor_play` **93/0**, `test_map_doc` **298/0**, `test_maps` 42/0, boot
smoke rc 0, no SCRIPT ERROR — same as Hermes. `map_editor_s6_full.png` looked at (1920 x 1080:
wrapped problems, the Overview minimap, the bar with Play and Add).

Hermes's question 1 decided by me (test design, a fixture can move): `greycrag_pass.json`, the
hand-laid-out test map, did not round-trip byte for byte, so Hermes checked it by value only.
I re-saved it once through `MapDoc.save` (1035 -> 1765 B; Python: equal values, same key order,
no float formatting) and made `test_round_trip` check **every** map file byte for byte with no
exception (`b109a21`). With the old file: 98 passed, 2 failed ("greycrag_pass is the shipped
file byte for byte (1765 vs 1035 bytes)", "every map file round-trips byte for byte (3 of 4)").
With the new one: **100/0**; `test_maps` 42/0, `test_map_doc` 298/0, `test_map_editor_ui` 637/0.
Gate on review6 (merge `87fab4d` + `b109a21`): **99 suites, 7,928 passed, 0 failed**, 0 SCRIPT
ERROR, rc 0. The map editor plan is complete. No deploy (no gameplay change).

Not verified by anyone: the editor window resized by hand, the prompts clicked in a real window.

### Job 9 launched (2026-12-13 12:44, Claude local)

Full screen stage 1 (`docs/FULLSCREEN_PLAN.md`): a pure `WindowMode` rule (corner / window /
full -> canvas and pixel size; 1080p, 1440p and 4K give 640 x 360, a 1366 x 768 laptop
683 x 384, never below 256) and `main.apply_canvas(size)` for the map area, with a map
smaller than the view centred in `camera_rig.gd`. Nothing a player can reach calls it yet.
Files: window_mode.gd (new), main.gd, camera_rig.gd, test_window_mode.gd (new). Free RAM at
launch 1.6 GB (Jamie's own apps). Do not relaunch while pid 30792 lives.


## Full screen stage 1: the canvas follows a size (2026-12-13, Hermes/DeepSeek, branch `fullscreen-1`)

Goal (docs/FULLSCREEN_PLAN.md stage 1): a pure `WindowMode` rule (mode + screen px ->
canvas W x H + pixel size S) and `main.apply_canvas(size)` that makes the camera, map
clicks and the selection-box limit work on any landscape canvas, with a map smaller than
the view centred. Nothing a player can reach changes: corner mode is today's game.

Done so far:
- Step 1 (baseline, APPDATA full1, one suite at a time, after `--import`): `test_camera`
  **44 passed, 0 failed**; `test_camera_zoom` **41/0**; `test_phone_map_area` **32/0**;
  `test_window` **52/0**. No SCRIPT ERROR, rc 0.
- Step 2: `tests/test_window_mode.gd` Part 1 written first and seen red (preload of the
  missing `res://scripts/window_mode.gd`: "Parse Error: Preload file ... does not exist",
  "Failed to load script ... Parse error", rc 1). `scripts/window_mode.gd` written
  (auto_pixel / max_pixel / plan, corner = 256 x 256 at the corner scale 1..4): Part 1
  green, **17 passed, 0 failed**.

Next: nothing left in stage 1. Stage 2 (docs/FULLSCREEN_PLAN.md) - the UI follows the canvas -
and stage 3 (big canvas, still fast).

Decisions:
- The rule is `class_name WindowMode`, static functions, no instance (PhoneLayout's shape).
- The camera centres a small map inside `min_cam()` / `max_cam()` (`_axis_min` / `_axis_max`),
  so on a centred axis min == max and `clamp_cam` / `step` / `jump_to` all get it for free.
  The strip stays the bottom margin; the map area is canvas - 48 on every canvas.
- `apply_canvas` does NOT set `main.phone_view`: `_place_deck_shield` reads
  `phone_view.y > 256` as "portrait", so setting it to a landscape canvas showed the deck
  shield over the map's bottom rows (found by the test: hover at (2, 311) on 640 x 360 was
  "over UI"). Leaving `phone_view` alone keeps the phone path untouched, which is what the
  brief asks; the selection box limit stays INF (today's desktop) on a landscape canvas.
- Part 2's drag check is the honest one: there has been no box select since the flags
  ("no box select any more", grid_view.gd line 517), so it checks that a drag over two real
  units draws no box and selects nobody, and that the strip is never the map.

Step 3 (red, before `apply_canvas` existed): `SCRIPT ERROR: Invalid call. Nonexistent
function 'apply_canvas' in base 'Node2D (main.gd)'` at set_canvas, and the first FAIL line
`FAIL: every canvas: ... (256, 256)/0.5x: limits (0, 0)..(512, 816), want (0, 0)..(256, 608)`;
40 passed, 3 failed, rc 1.

Step 4: camera centring (`_axis_min` / `_axis_max`) + `main.apply_canvas`. `test_window_mode`
**44 passed, 0 failed**, rc 0, no SCRIPT ERROR (the exit leak warnings are every suite's).
Baselines rerun, no fixture change: `test_camera` 44/0, `test_camera_zoom` 41/0,
`test_phone_map_area` 32/0, `test_window` 52/0.

UI pieces seen out of place on a big canvas (for stage 2): the HUD/minimap does NOT follow a
wider canvas — `hud.gd _place()` sets `position.x = viewport width - w` and nothing hooks
`size_changed`, so it re-places only when its contents change (checked: it stays at the 256 px
right edge). It is also the one Control that eats the top-right corner (a click there jumps the
minimap's camera), so the corner-hover checks hide it (`main.hud.visible = false`, restored
after). The deck shield's portrait test (`phone_view.y > 256`) would misfire for any canvas one
later sets `phone_view` from.

Step 5, mutation checks (each run and seen red, then restored; `git diff -- scripts/` empty after):
- **`apply_canvas` skips `camera.set_view`** (`scripts/main.gd`): `window mode tests: 31 passed,
  13 failed`. Failing lines: `FAIL: every canvas: the window's canvas, the camera's view and
  map_bottom follow it :: (480, 270)/1.0x: view (256, 256) margin 48 map bottom 208` (and every
  other canvas), `FAIL: every canvas: the camera's limits are the land minus the view, or the map
  centred`, and the click checks `FAIL: a click in the border at (40.0, 100.0) is no tile ((2, 31))`,
  `FAIL: a click in the border at (20.0, 400.0) is no tile ((1, 50))`, `FAIL: a click in the border
  builds nothing`, plus `FAIL: 960 x 540 at 1x: the 768 px map is centred, 0 px of border each side
  ((0, 402))`, `FAIL: the minimap jump ... leaves the top-left at (256, 408) (want (-96, 266))`,
  `FAIL: after growth the view is still the applied 640 x 360 canvas ((960, 1200) / 48)`,
  `FAIL: back to today: 256 x 256 view, 48 px strip, the map ends at 208 ((960, 1200) / 48 / 1152)`.
- **The camera does not centre a small map** (`_axis_min` / `_axis_max`'s `if seen > float(size)`
  -> `if false`): `window mode tests: 37 passed, 7 failed`. Failing lines: `FAIL: every canvas: the
  camera's limits are the land minus the view, or the map centred :: (480, 270)/0.5x: limits
  (0, 0)..(0, 580), want (-96, 0)..(-96, 580)`, `FAIL: 960 x 540 at 1x: the 768 px map is centred,
  0 px of border each side ((0, 402))`, `FAIL: 960 x 1200 (taller than the 1024 px map): the map is
  centred, the camera pinned ((0, 0)..(0, 0))`, `FAIL: the minimap jump ... (0, 266) (want (-96, 266))`
  and the three border-click lines above.
- Restored (`cp` of `main.gd`; `git checkout -- scripts/camera_rig.gd`): `test_window_mode`
  **44 passed, 0 failed** again, `git status --short` empty.

Step 6, every suite in the brief one at a time (APPDATA full1), all rc 0, 0 SCRIPT ERROR:
`test_window_mode` **44/0**, `test_camera` **44/0**, `test_camera_zoom` **41/0**,
`test_phone_map_area` **32/0**, `test_phone_layout` **165/0**, `test_phone_switch` **43/0**,
`test_phone_turn` **66/0**, `test_window` **52/0**, `test_scene` **38/0**, `test_new_land` **36/0**,
`test_review` **46/0**.
Other suites that use `camera.set_view` / `min_cam` / `max_cam` / `clamp_cam` / `visible_world`
(grep of `tests/`): `test_army_flags` **51/0**, `test_big_map` **123/0**, `test_dungeon` **155/0**,
`test_map_grow` **67/0**, `test_phone_deck_states` **309/0**, `test_scene` (above), and
`tests/zoom_perf.gd` - **not run**: it is a frame-time tool that needs a real window, and the
brief says no full gate.

Questions for Jamie: none. Nothing needs a UI change to work; nothing in the design or the
numbers had to move.

Not verified: no real window and no web build (headless only, so the window's content scale was
checked through `get_visible_rect()`); the whole gate (the orchestrator runs it); `zoom_perf`;
the corner window's pixels (no suite renders them here, but every existing suite is green with
no fixture change, and `apply_canvas(256, 256)` gives back boot's numbers, checked).

### Job 9 review: full screen stage 1 (Claude, 2026-12-13)

3 commits `a9cc2b6`..`d89e17d`, inside the brief's file list. Diff read: `WindowMode` is pure and
gives every brief number; `apply_canvas` sets `content_scale_size`, `camera.set_view(c, STRIP)`
and the deck shield, and leaves `phone_view` alone (setting it misfired the portrait shield, a
good catch by its own test); `camera_rig.min_cam` / `max_cam` centre an axis where the visible
world is bigger than the land. My reruns (APPDATA review): `test_window_mode` **44/0**,
`test_camera` 44/0, `test_camera_zoom` 41/0, `test_dungeon` 155/0, `test_phone_map_area` 32/0,
`test_big_map` 123/0, no SCRIPT ERROR — same as Hermes.

Found in review (Hermes did not list it): the brief asked which zoom steps make the visible world
bigger than the land. The main map never is (0.5x in the corner shows 512 x 416 < 768 x 1024), but
a **dungeon** is 24 x 20 tiles = 384 x 320 px, so at 0.5x in today's corner game the centring now
applies: a zoomed-out dungeon sits in the middle instead of the top-left. Kept (better, and the
0.5x dungeon click in `test_camera_zoom` still passes); deployed so the live game matches `main`.
Gate on `4814452`: **100 suites, 7,972 passed, 0 failed**, 0 SCRIPT ERROR, rc 0.

### Deploy: full screen stage 1 (2026-12-13, Claude local)

Exported from `f4570b0` (rc 0, no errors): `index.pck` **1,790,276 B**, sha256
`1b3f922da39a7fe8502996c5962ec09e2e72f42dc301d119ff20cff169b0a780` (+36 KB since `d67dd4d`: the map
editor's scripts; no art). Site `fd3e051`; the **served** file matched size and sha256 on the second
poll, served index.html says 1790276. Not played in a browser.



## Full screen stage 2: the UI follows the canvas (2026-12-13, Hermes/DeepSeek, branch `fullscreen-2`)

Goal (docs/FULLSCREEN_PLAN.md stage 2): every bar, panel, popup and overlay of the game sits
inside the canvas, in its place, at any canvas size `main.apply_canvas(size)` sets, and moves
when the size changes while the game runs. Nothing a player can reach calls `apply_canvas`
(stage 4 adds the switch); the 256 x 256 corner game is today's game, number for number.

Done so far:

- Step 1 (baseline, APPDATA `ck-qa/appdata/full2`, after `--headless --import`, one suite at a
  time): `test_window_mode` **44 passed, 0 failed**; `test_window` **52/0**; `test_research`
  **56/0**; `test_review` **46/0**; `test_phone_deck` **342/0**. rc 0, no SCRIPT ERROR.
- Step 2: read every piece's placement code. The table (piece / how it placed itself / what it
  needed):

  | piece | placed itself by | needed |
  |---|---|---|
  | stock bar (`stock_bar.gd`) | `PRESET_TOP_WIDE` anchor | nothing (follows) |
  | toolbar (`toolbar.gd`) | `PRESET_BOTTOM_WIDE`, grows up, min height 48 | nothing (follows); pages computed once from the build width (allowed: it shows fewer, never more) |
  | HUD/minimap/army flags (`hud.gd`) | `_place()`: `position.x = get_viewport_rect().size.x - w` at build / content change | **listen** (it never re-placed on a size change: stayed at 204) |
  | Research, People, Den panels | `(256 - WIDTH) / 2` once in `build()` | **listen** + `_top` kept |
  | quest panel | `(1, stock height + 1)` | nothing (any width) |
  | tutorial hint | centred from `get_visible_rect()` and `map_bottom()` each `_show()` | **listen** (re-shown on change) |
  | achievement toast | centred from `get_visible_rect()` in `_show_toast()` | **listen** (`place_toast()`) |
  | desire banner's panel | `_place_panel()` beside the banner, clamped by the view width, when opened | **listen** while open |
  | pause menu, start screen | `PRESET_FULL_RECT` + `CenterContainer` | nothing (follows) |
  | day/night overlay | `rect.size = get_visible_rect()` every frame | nothing (follows) |
  | toolbar info box | `_place_info()` from the viewport width, clamped, on hover | nothing (placed when opened) |
  | `show_message` toast | the toolbar's status line (inside the toolbar) | nothing |
  | phone deck + deck shield | portrait plan only (`apply_phone_layout`) | untouched (stage 2 keeps the phone bar exactly one page) |

- Step 3: `tests/test_window_ui.gd` written first and seen red. With only the design's API
  missing the first failures were `SCRIPT ERROR: Invalid call. Nonexistent function
  'canvas_size' in base 'Node2D (main.gd)'`, then, with `canvas_size()` / `canvas_changed` in
  place and no listener on any piece: **150 passed, 26 failed**, e.g.
  `FAIL: (480, 270): the HUD's right edge is the canvas's right edge, under the stock bar
  (hud [P: (204.0, 14.0), S: (52.0, 59.0)], bar [P: (0.0, 0.0), S: (480.0, 14.0)])`,
  `FAIL: (640, 360): the Research panel is centred under the stock bar ([P: (10.0, 16.0),
  S: (236.0, 188.0)])`, and the same for the People panel (`[P: (22.0, 16.0), S: (212.0, 189.0)]`)
  and the Den panel (`[P: (24.0, 16.0), S: (208.0, 69.0)]`), at every canvas (480 x 270,
  640 x 360, 683 x 384, 960 x 540, and again in the 640 -> 256 -> 960 running run).
- Step 4: `main.canvas_changed(size)` + `main.canvas_size()` (256 x 256 until one is applied;
  `apply_canvas` emits after the camera is set) and the listeners: `hud.place(canvas)`,
  `research_panel.place`, `people_panel.place`, `den_panel.place` (each centred, `_top` kept,
  256 x 256 gives x 10 / 22 / 24 - today's numbers), `tutorial` re-shows its banner,
  `achievements.place_toast()`, `desire_banner` re-places its open panel. Everything anchored
  (stock bar, toolbar, pause menu, start screen, day/night, info box) was checked and needed no
  change. Commit `a1a235b` **full screen: the UI follows the canvas (stage 2)**.
  `test_window_ui` **183 passed, 0 failed**, rc 0, no SCRIPT ERROR.

Decisions:
- The corner game's minimap rule is honest, not slack: on a 256 px canvas the centred Research
  (236 wide, x 10..246) and People (212 wide) panels DO cover the top-right minimap - that is
  today's look and stage 2 may not change it. The "nothing covers the minimap" check therefore
  watches the small overlays (quest panel, hint, toast, desire panel, info box, status line) on
  every canvas and the three centre panels from 480 px up, where they are centred and clear of
  the corner.
- The hint banner and the desire panel are checked by rule at 256 (`centred, just above the
  toolbar` / `inside the canvas`), not rect-for-rect against the boot, because their size and
  place follow the words and the Keep's wants, which the run itself changes (the hint moves
  from "shop" to "house" once the suite opens the shop). Every other piece - 16 rects: stock bar,
  HUD, minimap, toolbar, status line, research, people, den, quest, toast, pause menu and its
  settings / new game / achievements pages, start screen, info box - is compared exactly with
  the boot's; the desire panel is also compared on x.
- The Den panel's placement is measured with a small stand-in wolf (an inner `StubWolf` class in
  the suite: the panel closes itself when its wolf or Den is missing); `test_wolf_unit` covers
  the real wolf. No data file, no code path changed for it.
- Day and night is forced on for the suite (`DayNightScript.forced = 1`, back to -1 after): a
  `-s` script builds no layer otherwise, and the overlay's cover of the canvas is part of the
  brief.
- The toolbar keeps its page size from the 256 px build (the brief allows more buttons on a wide
  canvas but does not ask for it); nothing shrinks or grows a panel.

Step 5, mutation checks (each run and seen red, code restored, `git status --short` empty):
- **The HUD ignores `canvas_changed`** (`scripts/main.gd`: the `hud.place(s)` connect removed):
  `window ui tests: 177 passed, 6 failed`. Failing lines:
  `FAIL: (480, 270): the HUD's right edge is the canvas's right edge, under the stock bar (hud
  [P: (204.0, 14.0), S: (52.0, 59.0)], bar [P: (0.0, 0.0), S: (480.0, 14.0)])` and the same at
  640 x 360, 683 x 384 and 960 x 540, then again in the 640 -> 960 running run.
- **The Research panel pinned to 256** (`(canvas.x - WIDTH) / 2.0` -> `(256 - WIDTH) / 2.0` in
  `research_panel.place`): `177 passed, 6 failed`. Failing lines:
  `FAIL: (480, 270): the Research panel is centred under the stock bar ([P: (10.0, 16.0),
  S: (236.0, 188.0)])` at 480 x 270, 640 x 360, 683 x 384, 960 x 540 and again twice in the
  running run.
- **The HUD pushed past the right edge** (`hud.place`: `canvas.x + 40`), to prove the "every
  visible Control inside the canvas" walk bites: `FAIL: (256, 256): every visible Control under
  the ui and menu layers is inside the canvas :: /root/Main/@CanvasLayer@48/@VBoxContainer@96
  [P: (296.0, 14.0), S: (52.0, 59.0)], .../@HBoxContainer@341/@Button@342 [P: (296.0, 14.0),
  S: (52.0, 14.0)]` (node paths, as asked), at every canvas.
- Restored (`cp` of the backups): `test_window_ui` **183 passed, 0 failed** again,
  `git status --short` empty.

Step 6: `tests/window_shot.gd` (new, a real window: borderless, window size = canvas, pixel
size 1). `window (640, 360) canvas (640, 360) viewport (640.0, 360.0)` and
`saved screenshots/fullscreen_s2_640.png (640 x 360)` - looked at: stock bar across the top,
Research panel centred under it (x ~200..442), minimap flush with the right edge, toolbar
across the bottom, nothing cut off; `window (960, 540) canvas (960, 540) viewport (960.0,
540.0)`, `saved screenshots/fullscreen_s2_960.png (960 x 540)` - the pause menu centred, the
map centred with its dark border each side, bars in place, nothing cut off. Commit `4d4a438`
**full screen: stage 2 screenshots (640 x 360 Research, 960 x 540 pause menu)**.

Step 7, every suite in the brief, one at a time, APPDATA `ck-qa/appdata/full2`, all rc 0, 0
SCRIPT ERROR, no fixture change: `test_window_ui` **183/0**, `test_window_mode` **44/0**,
`test_window` **52/0**, `test_camera` **44/0**, `test_camera_zoom` **41/0**,
`test_phone_map_area` **32/0**, `test_phone_layout` **165/0**, `test_phone_switch` **43/0**,
`test_phone_deck` **342/0**, `test_phone_deck_states` **309/0**, `test_research` **56/0**,
`test_review` **46/0**, `test_scene` **38/0**, `test_menu` **60/0**, `test_start_screen` **151/0**,
`test_tutorial_quests` **67/0**, `test_achievements` **30/0**, `test_desires` **118/0**,
`test_people_panel` **66/0**, `test_ui_info` **50/0**, `test_day_night` **130/0**,
`test_desire_banner` **113/0**, `test_hud_fade` **24/0**, `test_auto_jobs` **328/0**,
`test_g_key` **18/0**, `test_phone_text` **121/0**, `test_big_map` **123/0**,
`test_wolf_unit` **338/0**. (The last eight are every other suite that preloads a script this
stage changed - grep of `tests/` for `hud.gd`, `research_panel.gd`, `people_panel.gd`,
`den_panel.gd`, `tutorial.gd`, `achievements.gd`, `desire_banner.gd`.) `test_achievements` and
`test_people_panel` unchanged: no fixture moved. Also run for the same reason:
`test_phone_hint` **5/0** (the hint banner), `test_shop` **65/0** (the toolbar row).

Questions for Jamie:
- None for this stage. (Ideas that would GROW on a big canvas - a bigger minimap, a wider
  Research panel showing more rows, more quest lines - were not built, as the brief says.)

Not verified: no real resize while playing by hand and no web build (headless only; the canvas
is checked through `get_visible_rect()` and the two shot windows); the full gate (the
orchestrator runs it). The toolbar's page size on a wide canvas is today's 256 px page count
(allowed, not measured as a "more buttons" feature). The corner window's pixels on Jamie's
screen: the 640 / 960 shots are the real window, the 256 x 256 home window was not re-shot
(the suite compares it with the boot's rects instead).

### Job 10 review: full screen stage 2 (Claude, 2026-12-13)

Jamie went to sleep at 13:08 and asked for 1 h 45 min more work (until ~14:53).
4 commits `a1a235b`..`1b7140b`, inside the brief's file list. Diff read: `main` gains
`canvas_changed(size)` and `canvas_size()` (256 x 256 until `apply_canvas`); HUD, Research, People
and Den panels get `place(canvas)` (the panels keep their `top`, centred on the real width: 256
gives x 24 / 22 / 10, today's); achievements' toast, the tutorial banner and the desire panel
re-place on the signal; no line of behaviour at 256 changed. `fullscreen_s2_640.png` looked at:
stock bar, Research centred, minimap flush right, toolbar along the bottom. My reruns (APPDATA
review): `test_window_ui` **183/0**, `test_window_mode` 44/0, `test_research` 56/0, `test_review`
46/0, `test_phone_deck` 342/0, `test_achievements` 30/0, `test_people_panel` 66/0, no SCRIPT ERROR
— same as Hermes. Gate on `c2a838f`: **101 suites, 8,155 passed, 0 failed**, 0 SCRIPT ERROR, rc 0.
Landed as `621047f` (that commit holds only the plan line: my doc script stopped on a CHECKPOINT
anchor that occurs twice and the shell went on; this commit adds CHECKPOINT and PROGRESS).

Stage 3 note: the web perf harness (`tools/web_perf/run.py`) needs Playwright + Chromium, which
this PC does not have; installing them is Jamie's call (Question 5). Stage 3 measures frame time
with `tests/alive_perf.gd` in a real desktop window instead.

Questions for Jamie (added): 5. Install Playwright + its Chromium (~150 MB, free) on this PC so the
web build's frame time on a big canvas can be measured here, or leave web perf to the cloud?

### Job 11 launched (2026-12-13 13:22, Claude local)

Full screen stage 3: `tests/alive_perf.gd --canvas=WxH` in a real window on this PC (GTX 1050 Ti),
256 x 256 vs 640 x 360 vs 960 x 540, trees + a 60-building town + ambience + the Den, 3 interleaved
runs each; budget 640 x 360 <= 1.6 x the 256 mean and every canvas < 16.7 ms; fixes only by
culling / fewer redraws, pixels proven identical. Nothing installed (no Playwright). Free RAM at
launch 3.4 GB. Do not relaunch while pid 2064 lives; no gate runs while it measures.




## Full screen stage 3: a big canvas stays smooth (2026-12-13, Hermes/DeepSeek, branch `fullscreen-3`)

Goal (docs/FULLSCREEN_PLAN.md stage 3): the game's frame time on a **big canvas** - 640 x 360
and 960 x 540 game px against today's 256 x 256 - for a busy scene; find what grows with the
canvas and fix what is slow, without changing how anything looks. Budget (the brief's): at
640 x 360 the mean ms per frame is at most **1.6 x the 256 x 256 mean** and under 16.7 ms; at
960 x 540 under 16.7 ms.

Done so far:

- Step 1 (baseline, APPDATA `ck-qa/appdata/full3`, after one `--headless --import`, one suite at
  a time): `test_window_mode` **44 passed, 0 failed**; `test_scene` **38/0**. rc 0, no
  `SCRIPT ERROR`.
- Step 2: `--canvas=WxH` in `tests/alive_perf.gd`: after Main is ready it makes the real window
  exactly W x H, borderless, and calls `main.apply_canvas(Vector2i(W, H))` (pixel size 1, so the
  GPU draws W x H game px), then prints `ALIVE_PERF window=(640, 360) canvas=(640, 360)
  viewport=(640.0, 360.0)` and adds `canvas=640x360` to the summary line. **Without the flag the
  probe is exactly as before** (checked: the summary line's shape and every other line are
  unchanged; 60-frame run at 256 gave `... ms_per_frame=0.847`, no canvas field). Commit
  `5c99fd2` **full screen: alive_perf --canvas (frame time on a big canvas)**.
- Step 2b, the measurement's own helpers, all guarded so the default run is untouched: `--zoom=Z`
  (the design's 0.5x run: 0.5x at 256 x 256 is the most land today's game shows) and, only when
  `--canvas` is given, the GPU's own numbers for the last frame (`RenderingServer` draw calls,
  objects, primitives) plus the window / canvas / viewport line above. Commit `976b26a` **full
  screen: alive_perf --zoom, draw counts, window proof (stage 3 measurement)**.
- Step 3: the **"before"** measurement (this branch's start, `621047f` + the two probe commits).
  Real window on Jamie's GTX 1050 Ti, vsync off, `Engine.max_fps = 0`, 1,500 frames a run after
  30 warm-up frames, 3 runs per configuration interleaved (256, 640, 960 within each round), one
  Godot at a time and nothing else of mine running. Scene (the brief's): `--trees=1 --town=60
  --ambience=1 --den=1 --frames=1500`, camera at the town (default 16,33) and once at `--cam=0,0`
  (the most trees). `--town=60` places the 41-43 buildings that fit the view; 34 trees.

| canvas | cam 16,33 runs | mean ms | spread | x 256 | cam 0,0 runs | mean ms | spread | x 256 |
|---|---|---|---|---|---|---|---|---|
| 256 x 256 | 1.955 / 1.954 / 2.091 | **2.000** | 0.137 | 1.000 | 1.986 / 1.909 / 1.977 | **1.957** | 0.077 | 1.000 |
| 640 x 360 | 1.938 / 1.957 / 2.065 | **1.987** | 0.127 | 0.993 | 1.981 / 2.038 / 1.974 | **1.998** | 0.064 | 1.021 |
| 960 x 540 | 2.059 / 1.986 / 2.118 | **2.054** | 0.132 | 1.027 | 1.981 / 2.095 / 2.013 | **2.030** | 0.114 | 1.037 |

One run at the **0.5 zoom, 256 x 256** (the most land today's game shows): **1.958 ms**.

Budget: **met** at every point. 640 x 360 is 0.993 x / 1.021 x the 256 x 256 mean (allowed
1.6 x) and 2.0 ms; 960 x 540 is 2.05 / 2.03 ms (allowed 16.7 ms). Both are about 8x inside the
60 fps limit.

What grows with the canvas, with numbers (600-frame runs, one per cell, same scene; the GPU's
own counters for the last frame):

| canvas | cam 16,33: draws / objects / primitives / ms | cam 0,0: draws / objects / primitives / ms |
|---|---|---|
| 256 x 256 | 146 / 2,923 / 5,846 / 2.033 | 142 / 3,851 / 7,702 / 1.987 |
| 640 x 360 | 146 / 3,906 / 7,812 / 2.069 | 145 / 4,018 / 8,036 / 2.075 |
| 960 x 540 | 147 / 5,062 / 10,124 / 2.157 | 147 / 5,062 / 10,124 / 2.155 |

So: the visible objects grow 1.73x from 256 to 960 (2,923 -> 5,062) and the primitives with them,
**draw calls stay flat at 146-147** - the ground and the trees are already drawn per 16 x 16
chunk, one CanvasItem each that the renderer culls (`terrain_view.gd`, `trees.gd`); the map-wide
pieces (`grid_view.gd` draws every building and shadow whatever the view, the ambience floor
chunks) cost the same at every canvas. The extra ~0.1 ms at 960 x 540 (about 5 %) is the extra
visible quads. The ~2 ms floor is the game loop (economy, 60 jobs, territory, the wolf), not the
drawing: the same scene at 256 x 256 and 0.5x is 1.96-2.00 ms.

Decision (the brief's step 4): the budget is already met and **nothing in the drawing scales
with the canvas enough to show** (flat draw calls, +5 % time for +73 % visible quads, 8x inside
60 fps). So **no drawing code is changed**, and with it the brief's condition "if you changed
drawing code" is not met: no cull check, no pixel comparison and no mutation check are made,
because the pixels are identical by construction (no drawing script touched). The probe's
`--canvas` stays for the next stages.

- Step 5 (the "after" measurement; there was no drawing change, so this is the **same tree
  re-measured** at the end of the stage, same scene, same interleaving): the numbers reproduce.

| canvas | cam 16,33 runs | mean ms | spread | x 256 | cam 0,0 runs | mean ms | spread | x 256 |
|---|---|---|---|---|---|---|---|---|
| 256 x 256 | 1.985 / 1.935 / 1.895 | **1.938** | 0.090 | 1.000 | 2.070 / 1.951 / 1.927 | **1.983** | 0.143 | 1.000 |
| 640 x 360 | 1.982 / 2.018 / 2.052 | **2.017** | 0.070 | 1.041 | 2.012 / 1.959 / 2.099 | **2.023** | 0.140 | 1.021 |
| 960 x 540 | 2.059 / 1.992 / 2.022 | **2.024** | 0.067 | 1.044 | 1.971 / 2.027 / 2.095 | **2.031** | 0.124 | 1.024 |

0.5 zoom at 256 x 256, one run: 2.043 ms. After: budget still met with the same margin (640 x 360
= 1.02-1.04 x the 256 mean, allowed 1.6 x; 960 x 540 = 2.02-2.03 ms, allowed 16.7 ms). The shift
from the "before" means (2.000 -> 1.938 / 1.987 -> 2.017 etc.) is inside the run-to-run spread.

- Pixel comparison and mutation check: **not made, by the brief's own condition** - they are
  asked for "if you changed drawing code", and none was changed. Every drawn pixel is the same
  by construction (the only files this stage touched are `tests/alive_perf.gd` and this file).
- Step 6, suites, each alone with `--headless` and APPDATA `ck-qa/appdata/full3`, all rc 0, 0
  `SCRIPT ERROR`: `test_window_mode` **44/0**, `test_window_ui` **183/0**, `test_camera` **44/0**,
  `test_camera_zoom` **41/0**, `test_scene` **38/0**, `test_trees` **117/0**,
  `test_grid_model` **33/0** (there is no `test_terrain*` or `test_grid_view*`; this is the grid
  suite), `test_review` **46/0**. There is no `test_alive*` suite: the ALIVE probes are
  `alive_perf.gd`, `ambience_shot.gd`, `trees_shot.gd`, and nothing in `tests/` preloads
  `alive_perf.gd`. The full gate is the orchestrator's, as the brief says.

Next: nothing left in this stage. Stage 4 (docs/FULLSCREEN_PLAN.md) adds the switch; the probe's
`--canvas=WxH` and `--zoom=Z` are there for the next frame-time check.

Questions for Jamie: none.

Not verified: the web build and `tools/web_perf` (out of scope for this run: Playwright cannot
run on this PC); the full gate (the orchestrator runs it). Windows display scaling: the window /
canvas / viewport print agrees at whatever scale the desktop is set to (they agreed at 640 x 360
and 960 x 540), but only that one scale was seen.


### Job 11 review: full screen stage 3 (Claude, 2026-12-13)

4 commits `5c99fd2`..`5732929`: only `tests/alive_perf.gd` (`--canvas`, `--zoom`, the GPU's draw
counters when `--canvas` is given; without flags the probe prints today's lines) and PROGRESS. The
budget was met on the first measurement (640 x 360 at 1.02-1.04 x the 256 mean, ~2 ms per frame; 960
x 540 ~2.0 ms; draw calls flat at 146-147 while visible objects go 2,923 -> 5,062), so, as the brief
says, no drawing code changed. My own runs (one each, 900 frames, same scene): 256 x 256
**1.889 ms**, 640 x 360 **2.013 ms** (1.07 x). Stage 2 had left `tests/test_window_ui.gd.uid` and
`tests/window_shot.gd.uid` uncommitted (Hermes saw them and left them alone): added in the review
branch. Gate on review9: **101 suites, 8,155 passed, 0 failed**, 0 SCRIPT ERROR, rc 0. Test-only:
no deploy.

### Job 12 launched (2026-12-13 13:39, Claude local)

Full screen stage 4, the switch: settings `mode` / `pixel` / `window_rect`; `WindowSwitch` doing every
mode change through one adapter (a recording fake in the suite, so no test takes over the screen);
Esc > Settings > Window picker (+ Reset in Corner), the Size row = pixel size outside Corner, F11;
web Normal / Full only, requested inside the click / key; phone portrait hides it. Real-window
screenshots must end in Corner; no real full screen shot. Free RAM at launch 3.4 GB. Do not
relaunch while pid 28164 lives.



## Full screen stage 4: the switch (2026-12-13, Hermes/DeepSeek, branch `fullscreen-4`)

Goal (docs/FULLSCREEN_PLAN.md stage 4): the player picks Corner / Window / Full screen (desktop)
or Normal / Full screen (web) in Esc > Settings > Window, or presses F11, picks the pixel size,
and comes back to the corner exactly as before. Saved in settings.cfg. Stages 1-3 built the rule
(`WindowMode.plan`), `main.apply_canvas` / `canvas_changed` and the UI that follows.

Done so far:

- Step 1 (baseline, APPDATA `ck-qa/appdata/full4`, after one `--headless --import`, one suite at
  a time): `test_window_mode` **44 passed, 0 failed**; `test_window_ui` **183/0**;
  `test_window` **52/0**; `test_settings` **19/0**; `test_menu` **60/0**. rc 0, no SCRIPT ERROR.

- Step 2: the three `[display]` keys in `test_settings.gd` (`_test_display_mode`, 16 new
  checks) written first and seen red: `SCRIPT ERROR: Parse Error: Static function "clean_mode()"
  not found in base "SettingsStore"` (x4), the same for `clean_pixel()`, `Cannot find member
  "PIXEL_MAX"`, `ERROR: Failed to load script "res://tests/test_settings.gd" with error "Parse
  error"`. `scripts/settings_store.gd` then gains `mode` ("corner"/"window"/"full", anything
  else = "corner"), `pixel` (0 = auto .. `PIXEL_MAX` 16, junk = 0), `window_rect` (a Rect2i or
  the empty Rect2i = "use the default"), `clean_mode` / `clean_pixel` / `clean_window_rect` /
  `has_window_rect()`, and the three keys in `load_file` / `save` (a rect written only when there
  is one). `test_settings` **35 passed, 0 failed** (was 19). Commit `full screen: settings mode,
  pixel and window_rect`.

- Step 3: `tests/test_window_switch.gd` (new) and the new parts of `test_settings` / `test_menu`
  written first and seen red. First lines: `SCRIPT ERROR: Parse Error: Preload file
  "res://scripts/window_switch.gd" does not exist.`, `Parse Error: Identifier "WindowSwitch" not
  declared in the current scope.`, `ERROR: Failed to load script "res://tests/test_window_switch.gd"
  with error "Parse error"` (rc 1); in the menu suites no check could run yet:
  `SCRIPT ERROR: Invalid assignment of property or key 'page_provider' ... on a base object of type
  'Control (pause_menu.gd)'`, and the suites printed their old counts (35/0, 60/0) because the new
  part stopped at that line.
- Step 4: `scripts/window_switch.gd` (new: `WindowSwitch`, the adapter contract, the real adapter
  `WindowSwitch.Real`, `set_mode` / `toggle_full` / `replan` / `remember_rect` / `before_quit`,
  `static var test_adapter`), the pause menu's `Window [Corner / Window / Full screen]` row (the
  picker plus the Reset part, which keeps `window_button` / `window_row` so the existing web check
  still holds), the Size row in Window / Full screen (`Auto (640 x 360)`, `x1 1920 x 1080`, ...),
  `main.set_window_mode` / `set_pixel_size` / `_boot_mode` / F11 / the phone flag, and
  `WindowSizer.default_window_rect`. Counts: `test_window_switch` **61 passed, 0 failed** (new),
  `test_settings` **48/0** (was 19), `test_menu` **76/0** (was 60), baselines with no fixture
  change: `test_window_mode` **44/0**, `test_window_ui` **183/0**, `test_window` **52/0**. rc 0, no
  SCRIPT ERROR. Commit `full screen: the switch - Corner / Window / Full screen, F11 (stage 4)`.
  One bug the suite caught before it shipped: `set_mode` skipped a boot into the saved mode because
  `setup()` had already set `mode` from the file (fixed: `mode` starts Corner and main applies the
  saved mode after the first frame).

- Step 5, mutation checks (each run and seen red, then restored; `git status --short` clean after):
  - **`toggle_full` forgets the mode before full** (`scripts/window_switch.gd`: the
    `if want == "full": _before_full = mode` removed from `set_mode`): `window switch tests: 58
    passed, 3 failed`. Failing lines: `FAIL: leaving Full screen by itself goes back to Window
    (corner)`, `FAIL: and saves Window (corner)`, `FAIL: F11 from Full: back to Window, not Corner
    (corner)`.
  - **Corner does not restore the dragged position** (`_enter_corner`: `settings.window_pos` ->
    `WindowSizer.NO_POS`): `59 passed, 2 failed`. Failing lines: `FAIL: Full -> Corner: exactly the
    calls [[...], ["position", (100, 200)], ["canvas", (256, 256)]] (got [[...], ["position", (1408,
    528)], ...])` and `FAIL: the corner survives a Window round trip ((512, 512) at (1408, 528))`.
  - Restored: `test_window_switch` **61 passed, 0 failed** again, `git status --short` empty.

- Step 6: `tests/window_shot.gd` extended (a real window, ~2 s, ends in Corner): through the
  switch, Window mode = **window [P: (320, 156), S: (1280, 720)], canvas 640 x 360, mode window,
  pixel 0** with the Settings page open on "Window" and Size "Auto (640 x 360)"; then the round
  trip Window -> Full -> Corner **inside one frame** (Full screen is requested and left again before
  a frame is drawn: no full screen frame is shown or captured on Jamie's desktop) and
  **corner before [P: (1664, 776), S: (256, 256)] == corner after [P: (1664, 776), S: (256, 256)],
  canvas 256 x 256, mode corner**. `saved screenshots/fullscreen_s4_window.png (640 x 360)` and
  `saved screenshots/fullscreen_s4_corner_after.png (256 x 256)`, both looked at: the Window shot
  has the Settings page centred with "Window [Window]" and "Size [Auto (640 x 360)]", no Reset and
  no Always on top (they are Corner rows), every bar inside the canvas, nothing cut off; the corner
  shot is today's game - stock bar, minimap top-right, Keep, toolbar and status line. The
  regenerated stage 2 shot was put back (only the stage 4 shots are new). README: one "Window
  modes" paragraph under the controls table (F11, Esc > Settings > Window, Size = pixel size).
  Commit `full screen: stage 4 screenshots and the README line`.

- Step 7, every suite in the brief one at a time (APPDATA `ck-qa/appdata/full4`, `--headless`, one
  Godot at a time), all rc 0, 0 SCRIPT ERROR, no fixture change: `test_window_switch` **61/0**,
  `test_window_mode` **44/0**, `test_window_ui` **183/0**, `test_window` **52/0**, `test_settings`
  **48/0**, `test_menu` **76/0**, `test_start_screen` **151/0**, `test_scene` **38/0**,
  `test_phone_switch` **43/0**, `test_phone_layout` **165/0**, `test_phone_deck` **342/0**,
  `test_review` **46/0**, `test_save_v2` **42/0**. Also run, because they exercise the rows and
  panels this stage touched (the menu, the settings store, the Save/Load round trip):
  `test_pin` **38/0** (Always on top row), `test_sfx` **160/0**, `test_save` **60/0**,
  `test_save_v16` **21/0**, `test_shop` **65/0**, `test_ui_info` **50/0**,
  `test_people_panel` **66/0**, `test_achievements` **30/0**, `test_desires` **118/0**,
  `test_tutorial_quests` **67/0**, `test_phone_text` **121/0**, `test_game_speed` **39/0**. The
  full gate is the orchestrator's, as the brief says. Commit `PROGRESS: full screen stage 4 after
  table and suite counts`.

Done. Baseline -> final (one at a time, same APPDATA):

| suite | baseline | final |
|---|---|---|
| test_window_switch | - (new) | 61/0 |
| test_window_mode | 44/0 | 44/0 |
| test_window_ui | 183/0 | 183/0 |
| test_window | 52/0 | 52/0 |
| test_settings | 19/0 | 48/0 |
| test_menu | 60/0 | 76/0 |

Questions for Jamie: none. One deviation to note: `test_window.gd` (not in this stage's file list)
checks that a browser hides `window_row`, so the Reset button stayed its own part of the Window row
(`window_row` inside `mode_row`) and the picker alone shows in a browser; on the desktop they read
as one row, "Window [Corner] [Reset]".

Not verified: a real full screen (no full screen frame was shown or captured on Jamie's desktop:
the round trip ran inside one frame), the web build in a browser (the browser's Esc, requestFullscreen
and the real page size are only covered through `WindowSizer.pretend_web` and the fake adapter), a
hand resize of the Window mode window (the suite replays `size_changed` on the fake; `window_shot`
moved the real window only by setting its rect), Windows display scaling other than this PC's, and
the full gate (the orchestrator runs it).

Decisions:
- The existing "Window [Reset]" row stays a row of its own *inside* the new "Window [Corner ▾]"
  row (the Reset button keeps `window_button` / `window_row`, so `test_window.gd`'s web check
  "Window row hidden" still holds: on the web only the Reset part is hidden, the mode picker
  shows Normal / Full screen). `test_window.gd` is not in this stage's file list, so its checks
  may not move.

Questions for Jamie: none yet.

Not verified: a real full screen, the web build, a hand resize (all listed again at the end).

### Job 12 review: full screen stage 4, the switch (Claude, 2026-12-13)

6 commits `534a0de`..`91f97b3`, inside the brief's file list. Diff read: `scripts/window_switch.gd`
(new: `set_mode`, `toggle_full`, re-plan on resize, "left full screen by other means -> the mode
before", Window rect kept; `WindowSwitch.Real` is a thin adapter around `get_window()`), settings
`mode` / `pixel` / `window_rect` (unknown mode = corner), the pause menu's Window picker + Reset
(Corner only), the Size row per mode, F11 in `main._unhandled_input`, a saved Window / Full mode
applied one frame after boot. Corner keeps every old path (`settings.mode == "corner"` -> the old
branch). Removed lines were only the old Window row / Size picker, rebuilt in place. Deviation
(Hermes's own): Reset stays a separate part of the Window row, because `test_window` hides it in a
browser. `fullscreen_s4_window.png` looked at: 640 x 360 Window mode, Settings on "Window [Window]",
"Size Auto (640 x 360)", nothing cut off. My reruns (APPDATA review): `test_window_switch` **61/0**,
`test_settings` 48/0, `test_menu` 76/0, `test_window` 52/0, `test_window_ui` 183/0,
`test_start_screen` 151/0, `test_phone_switch` 43/0, `test_save_v2` 42/0, no SCRIPT ERROR — same as
Hermes. Gate on `e6b7b59`: **102 suites, 8,261 passed, 0 failed**, 0 SCRIPT ERROR, rc 0.

Deployed: export rc 0, `index.pck` **1,802,976 B**, sha256 `b58d5329...e9f3e8a5`, site `bc65fd1`
(`"index.pck":1802976` in index.html); the **served** file matched after 3 polls.

Not verified (Jamie plays it): a real desktop full screen, a hand resize of the Window window, and
the web build in a browser. On the web, browsers usually keep F11 for their own full screen (the
page then grows and the game follows the page as before); Esc > Settings > Window > Full screen is
the in-game way. Godot's web full screen request from a menu click was not seen working here.

Live check (14:10, the app's built-in browser, 1024 x 768, the served `/play`): Godot 4.7.2 boots
with no error in the console, `phone_canvas ... canvas=(256, 256)` (Normal = today's web game), the
start screen shows, and Esc-menu Settings shows **Window [Normal]** with the page inside the 256
canvas. Full screen was not clicked (it would take over the screen); Jamie tries it.

## Carriers' pace pinned (2026-12-14, Hermes night shift)

Goal: the job CHECKPOINT named next after the builders — a carrier's round trip had no
absolute check. Every pace check in `tests/test_carriers.gd` was comparative (near beats
far, a road beats grass) or compared a walk against `CarriersScript.WALK_SPEED` itself,
so halving the walk, lengthening the load or rerouting the carrier passed them all.

- `tests/probe_carry_pace.gd` (new, read-only) measured the shape first, at 60 Hz ticks as
  `town.tick` does: a Farm at (26,20), one farmer, a load of 5, plenty of stock, and the
  Storehouse's route 4 / 12 / 22 tiles long. A drop every 10.00 s (29 in 5 minutes: the
  farm's fill sets the pace at 4 tiles), 22.10 s (13 drops), 39.90 s (7 drops). A round
  trip is 2 x (tiles - 1) x 16 px of ground, and where the trip outlasts the fill the gap
  is exactly that walk at 18 px/s + LOAD 1.5 s + DROP 1.0 s.
- `test_pace` / `_measure_carry` (same suite, same rig as the rest of it) pin: `WALK_SPEED`
  18; the drops in 5 minutes and the mean gap per distance, within 3% (deterministic: a
  manual clock, no frames — three clean runs printed 10.00 / 22.10 / 39.90 s); a round
  trip walks two ways of 16 px a tile (0.05 px: float32 positions); the walking half is
  that ground at 18 px/s (2 ticks + 0.01 s); and where the trip outlasts the fill, the gap
  is the walk plus the load and the drop (0.1 s, the per-arrival remainders at 60 Hz).
  `test_carriers` 135 -> 151 checks. Game unchanged, no save change.
- Teeth by mutation, both reverted before the commit: `WALK_SPEED` 18 -> 9 fails 10 checks
  (the speed pin and every drop / gap / walking-half check, while the old road checks stay
  green — that is the gap this part closes); `LOAD_SECONDS` 1.5 -> 3.0 fails the gap on 12
  and 22 tiles (the 4-tile case is fill-limited and honestly does not move). The first red
  the new part ever showed was its own message being wrong: 352.0 px reported as short of
  352 because of a 0.01 px tolerance against float32 drift; the band is 0.05 px now.

Verified: `test_carriers` alone 151 passed, 0 failed, rc 0, no `SCRIPT ERROR`, five times
(two of them under a mutation); the full gate after the commit: **102 suites, 8,277
passed, 0 failed** (`ck-qa/logs/night-1214-0312b`). Not verified: a real window (headless
by design) and the web build. The 3% band is this PC's numbers; a deliberate pacing change
updates `CARRY_PACE` there.

## Settlements stage 6a: proving the plan's Done when (2026-12-14, Hermes/DeepSeek, branch `settlements-6a`)

Prompt: `C:\Users\jamie\prompts\ck-settlements\06a-tune-prove-hermes.md`. Worktree `ck_settle6a`,
branch `settlements-6a` cut from `main` `64ec653`. Goal: stage 6's small half — prove
`docs/SETTLEMENTS_PLAN.md`'s "Done when" end to end on the three New game maps, pin the difficulty
ladder with a behaviour check, refresh the screenshots, docs. The pacing half is stage 6b (a
separate job, not touched here). No gameplay, no `data/` change, no save bump.

Commits: `8aab3d4` test: settlements prove walls, ladder, raid growth, save and capture on every
map (stage 6a) · `ac5be80` screenshots: a settlement fresh, half-grown and walled (stage 6a) ·
`7cd4fdb` docs: settlements - how a camp builds its base (stage 6a) · `789dd8f` test: tidy a label
in the stage 6a save check (a duplicated `%d` argument, no behaviour) · this PROGRESS commit (the
test suite re-run after it: **80 passed, 0 failed**).

### Step 1: baseline (each alone, `APPDATA=ck-qa/appdata/settle6a`, `--headless`, rc 0, no `SCRIPT ERROR`)

| suite | baseline | after |
|---|---|---|
| `test_settlement_build` | **35 passed, 0 failed** | **80 passed, 0 failed** |
| `test_neutral_camps` | **98 passed, 0 failed** | **98 passed, 0 failed** |
| `test_hostiles` | **30 passed, 0 failed** | **30 passed, 0 failed** |
| `test_bots` | **34 passed, 0 failed** | **34 passed, 0 failed** |
| `test_raids` | **42 passed, 0 failed** | **42 passed, 0 failed** |
| `test_save_v2` | not run at baseline | **42 passed, 0 failed** |
| `test_army` | not run at baseline | **77 passed, 0 failed** |

### Step 2: parts a-e, written first, seen red, then green

New part of `tests/test_settlement_build.gd` (the stages 1-3 checks above it untouched; only the
finish title changed to "stages 1-6a"). Two helpers drive it: `boot(map_id, level)` makes a fresh
Main on a map with the level in force and its camps back at t = 0 (nothing built, a full clock —
`main._ready` applies the settings' level, so the level is set again after boot, as a New game
does), and `advance(camps, c, want, limit)` feeds the game's own `camps.tick(1.0)` until the camp
holds `want` pieces or `limit` s have gone by.

- **(a) every map:** at Intermediate, the first camp's first wall inside 150 s and its 6 walls by
  15:00, on meadow, glacier_teeth and ashfall_caldera; every piece in bounds, on the camp's own
  ring, standing on the map, one per cell.
- **(b) the ladder as behaviour:** the same 20 simulated minutes on meadow at Beginner /
  Intermediate / Expert; Beginner < Intermediate < Expert and Expert >= 2 x Beginner; then each
  level runs to its own `max_buildings` and is checked to stop there.
- **(c) raiders grow with the base:** at each level, `raids._faction_party_size()` with the camp's
  built list emptied vs with the walls it built (other camps' lists cleared first), and then with
  30 walls: the gain equals `mini(built_bonus_max, walls / built_bonus_per)`.
- **(d) save/load:** a 4+ piece base through `camps.save_state()` / `load_state()`: same types and
  cells, the same `build_at` clock, and the next piece arrives after the saved time instead of a
  whole `build_every`.
- **(e) capture:** guards killed by a player soldier; the camp is won, every piece still at its
  cell with its type, no camp claims it, all demolishable (stage 5's rule; test_neutral_camps'
  helpers re-used).

Red, seen (one deliberately wrong expectation: 3x instead of the plan's 2x):

```
FAIL: expert builds at least 3x beginner's base in the same time (13 vs 5)
settlement build (stages 1-6a): 79 passed, 1 failed
```

`13 >= 2 x 5`, so the assertion was corrected to the plan's rule; **no number in `data/` was
changed**. Green, printed by the run:

```
A meadow: first wall 150 s, 6 walls by 900 s, 6 pieces, centre (15.0, 53.0)
A glacier_teeth: first wall 150 s, 6 walls by 900 s, 6 pieces, centre (17.0, 58.0)
A ashfall_caldera: first wall 150 s, 6 walls by 900 s, 6 pieces, centre (8.0, 36.0)
B beginner: 5 pieces in 20:00, 6 at its cap of 6 (6 walls, 240 s each)
B intermediate: 8 pieces in 20:00, 12 at its cap of 12 (6 walls, 150 s each)
B expert: 13 pieces in 20:00, 20 at its cap of 20 (6 walls, 90 s each)
settlement build (stages 1-6a): 80 passed, 0 failed
```

rc 0, no `SCRIPT ERROR`. One decision worth knowing: the boundaries are exact, not slack — at
Intermediate `build_at` starts at 150 s and one piece lands every 150 s, so the first wall is at
150 s and the sixth at 900 s; the checks ask for "by 150 s" / "by 15:00" inclusively, which is the
design (`build_every` = the first build's wait).

### Step 3: the three screenshots

`tests/settlement_shot.gd` rewritten (the old `settlement_0..5` loop replaced): ashfall_caldera,
Intermediate, camera at 2x on the first camp (centre (8, 36)), a shot at 0 pieces, at 6 (half of
its cap of 12) and at 12 (walled, at its cap). A real window (no `--headless`), 256 x 256, a few
frames per shot; rc 0.

- `screenshots/settlement_s6_fresh.png` — the gold-roofed Camp Hall on its brown land ring, three
  guards to its right, nothing built yet (the tutorial hint and quest panel are the real New-game
  state: this fixture never places the Keep).
- `screenshots/settlement_s6_half.png` — 6 wall sections round the hall: a run up its left side
  and a row along its bottom edge, the guards still outside them.
- `screenshots/settlement_s6_full.png` — 12 pieces at the cap: the same 6 walls plus its supply
  (two red-brown roofed buildings off the hall's right, the stone works along the bottom), 3 guards.

At 2x the view is 8 tiles across, so the ring's own edge is just outside every shot; the base
itself is fully in frame.

### Step 4: the docs

- `docs/SETTLEMENTS_BUILD_SPEC.md`: "What is NOT built yet" is now **"How it works"** — what a
  camp builds and in what order (6 walls in one connected run, then farm/woodcutter/quarry,
  cycling), the per-level ladder table (`build_every`, `max_buildings`, first wall, 6 walls, full
  base), how walls feed the clan's raids (`built_bonus_per` / `built_bonus_max`, and that a won or
  overrun camp's walls feed nothing), save/load (the built list and the clock), winning and losing
  the base, and the stage commits (`7d8cd18`, `0b08717`, `aabd3f7`, `1fa9050`, `a566930`).
- `docs/SETTLEMENTS_PLAN.md`: stage 6 split — **6a done 2026-12-14** (ladder numbers unchanged),
  **6b** is the pacing half (a separate job); the "Done when" section now states how 6a proved it.

### Step 5: the suites and the sims (final run, one at a time, same APPDATA)

Counts are in the table above; every run rc 0, no `SCRIPT ERROR`. Other scripts changed: none
(`tests/settlement_shot.gd` is a shot script, not a suite).

Sims, each once (lines as printed; all unchanged from `main`, since no number changed):

```
balance_sim                 balance: PASS
balance_sim -- --village    balance: PASS   (Mossy Hollow CLEARED 3:39, soldiers lost 2 of 6)
raid_sim                    raid sim: PASS
north_raid_sim              north raid sim: PASS
map_sim                     meadow        Mossy Hollow [3, 4]  5:16  3 lost  PASS
                            glacier_teeth Fang Hollow [3, 4]   5:26  4 lost  PASS
                            ashfall_caldera Magma Hollow [3,4] 5:13  1 lost  PASS
                            map balance: PASS
```

### Questions for Jamie

None open. (Noted, not asked: the screenshots carry the tutorial hint "Place your Keep on open
grass" because a fixture can place no Keep without changing what the camp does; say the word if
you want a version with a Keep down and the hint gone.)

### Not verified

- The full gate — **not run**, the orchestrator runs it. Not run: `impress_sim`, `grow_sim`,
  `raid_sim`'s `--techs` / `--no-defence` variants, `dungeon_sim`, `wolf_sim`, `burrow_sim`.
- Real play: nobody has watched a settlement grow, be beaten or hand its base over on a phone or in
  the web build; the evidence is the headless suites and the three shots (this PC's 256 x 256
  window, 1x display scale).
- No export, no deploy (no gameplay change), nothing merged or pushed; the branch is
  `settlements-6a` only.

## Pacing bot (stage 6b-1) — a bot that plays a real New game (2026-12-14, Hermes/DeepSeek, branch `pacing-bot`)

Plan: `docs/SETTLEMENTS_PLAN.md` stage 6, the pacing half; prompt
`C:\Users\jamie\prompts\ck-settlements\06b1-pacing-bot-hermes.md`. Worktree
`Projects for Deepseek/ck_pace1`, cut from `main` `64ec653`. Goal: a bot that plays a **real New game**
on `ashfall_caldera` at Intermediate like a good player (and a cautious one) up to the map's **5th
land expansion**, printing how long it took and what it cost. Jamie's target: the 5th expansion at
**60 to 90 minutes**. This stage only MEASURES: no balance number changes.

### Step 1: import and baseline (done)
- Import once after the checkout: `--headless --path . --import`, rc 0, Godot 4.7.2.stable.
- Baselines, each alone with `APPDATA=Projects for Deepseek/ck-qa/appdata/pace1` and
  `GODOT=Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe`:
  `test_builders` **199 passed, 0 failed**; `test_neutral_camps` **98 passed, 0 failed**;
  `test_raids` **42 passed, 0 failed**; `test_save_v2` **42 passed, 0 failed** — every run rc 0,
  no `SCRIPT ERROR` line. Logs in `ck-qa/logs/pace1/base_*.log`.

Commits on `pacing-bot` (three code, three PROGRESS): `2681691` PROGRESS: pacing bot stage 6b-1
baseline; `fb3d501` test: pacing bot - the opening with builders (stage 6b-1); `eb6b56f` test:
pacing bot - defence, camps and the cautious style (stage 6b-1); `63d20de` PROGRESS: pacing bot
tables (stage 6b-1); `0c0c1f3` test: pacing bot - the garrison never starves the army of men
(stage 6b-1); and the commit holding this section. Nothing was merged, pushed or deployed.

### Step 2: the smoke suite first, then the opening with builders (done)
- `tests/test_pacing_bot.gd` written first, seen red for the right reason: 0 passed, 1 failed,
  "ERROR: Attempt to open script 'res://tests/pacing_lib.gd' ... File not found", rc 1.
- Then `tests/pacing_lib.gd` (the bot, its play rules at the top) and `tests/pacing_bot.gd` (the
  runner: `-- --style=good|cautious -- --map= -- --level= -- --cap= -- --seed=`).
- Green: **10 passed, 0 failed**, 7.4 s of real time for its two 8-minute runs, rc 0, no SCRIPT
  ERROR. The suite checks the Keep, a House, a Storehouse (finished buildings, so the builders
  built them), construction on, the bot's builder crew, the villager pool, 4+ buildings, at most
  two sites, and that two runs with the same seed log the same events.
- Commit `fb3d501` `test: pacing bot - the opening with builders (stage 6b-1)`.

### Step 3: the land loop to the 5th expansion (done)
- Good style on ashfall_caldera, Intermediate: **PACING: 5th expansion at 35:59**, 37.9 s of wall
  clock (`ck-qa/logs/pace1/3good_ashfall.log`).
- What the runs taught (each of these was the bot, not the game, and was fixed in the bot):
  recalling the whole army for every raid made it walk the map all day and clear nothing; it was
  changed to a standing garrison (rule 9). Sending every idle soldier at the cave one by one fed
  the raids; only the soldiers that marched fight now (rule 8). It stopped building when the ring
  ran out (no more Houses, so the population capped); the ring now keeps growing with the land
  (rule 2). It never answered the villagers' desires (mood and output fell) and left four builders
  holding a trowel in a hungry town; both are rules 2b and 3 now.
- The garrison was the last one: it is refilled from whoever stands nearest, so a "the garrison
  fell" test could never fire, and with a third of the army held back the cautious style could sit
  at home for ever, too small to attack (that is what turned a 37:59 run into 99:00). The garrison
  now gives up the men the next cave needs and the town's own soldiers decide when the army comes
  home (`0c0c1f3`).

### Step 4: raids, camps, the cautious style; the full runs (done)
Good style, `ashfall_caldera`, Intermediate, seed 7 (`ck-qa/logs/pace1/6good_ashfall.log`):

| Land | Reached | Cleared in | Caves | Terrain | Soldiers trained | Lost | Raids | Into the town | Buildings lost | Lowest Keep HP |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 0:00 | 10:03 | 4 | 48x64 | 30 | 17 | 3 | 0 | 0 | 150 |
| 1 | 10:03 | 3:48 | 3 | 72x84 | 12 | 9 | 2 | 2 | 0 | 150 |
| 2 | 13:52 | 7:42 | 4 | 96x104 | 50 | 39 | 4 | 3 | 0 | 150 |
| 3 | 21:35 | 5:41 | 4 | 120x124 | 51 | 37 | 3 | 3 | 0 | 188 |
| 4 | 27:16 | 9:03 | 5 | 144x144 | 120 | 102 | 6 | 4 | 0 | 188 |
| 5 | 36:20 | - | 0 | 168x164 | 5 | 0 | 0 | 0 | 0 | 188 |

`camps: Wrenfield (overrun), Millbrook / Thornwick / Ferncross / Ashby Fold x2 (untouched)`.
Soldiers trained 268, lost 204; villager pool 42; 67 buildings.
**PACING: 5th expansion at 36:59 (good, ashfall_caldera, intermediate)**, real time 51.3 s.

Cautious style, same map/level/seed (`6cautious_ashfall.log`):

| Land | Reached | Cleared in | Caves | Terrain | Soldiers trained | Lost | Raids | Into the town | Buildings lost | Lowest Keep HP |
|---|---|---|---|---|---|---|---|---|---|---|
| 0 | 0:00 | 10:28 | 4 | 48x64 | 36 | 19 | 3 | 0 | 0 | 150 |
| 1 | 10:28 | 4:00 | 3 | 72x84 | 8 | 9 | 2 | 2 | 0 | 150 |
| 2 | 14:29 | 7:57 | 4 | 96x104 | 59 | 46 | 4 | 4 | 1 | 150 |
| 3 | 22:27 | 5:59 | 4 | 120x124 | 50 | 46 | 4 | 3 | 0 | 188 |
| 4 | 28:27 | 9:02 | 5 | 144x144 | 108 | 103 | 5 | 3 | 0 | 188 |
| 5 | 37:29 | - | 0 | 168x164 | 5 | 0 | 0 | 0 | 0 | 188 |

Soldiers trained 266, lost 223; villager pool 47; 77 buildings; Wrenfield overrun, the rest of the
camps untouched. **PACING: 5th expansion at 37:59 (cautious, ashfall_caldera, intermediate)**,
real time 78.4 s.

The same cautious run again, same seed (`6cautious_ashfall_b.log`) - it is **not repeatable past the
first expansion**, see Question 3: land 4 took **69:28** (41 raids, 20 parties into the town, 280
soldiers trained and 289 lost there, 410/392 for the whole run), 159 villagers, 117 buildings.
**PACING: 5th expansion at 99:00 (cautious, ashfall_caldera, intermediate)**, real time 215.9 s.

Other map, good style (`6good_meadow.log`): **PACING: 5th expansion at 36:59 (good, meadow,
intermediate)**, real time 54.5 s; 257 soldiers trained, 166 lost; the Keep was down to **82 HP** in
land 1 (a party got through) and one camp, **Hollin Cross, was won** (it was hostile and its guards
were killed, so its land and buildings are the player's), the other five camps untouched.
`glacier_teeth`: **no PACING line - the run froze inside the game's army step** (Question 1):
`3good_glacier.log` stops after "progress: 10:00 of game time, land 0, 4 s of wall clock" and was
killed at 900 s. The same map and seed with the wall-climb route forced off (`walls_present() ->
false`, a temporary local edit, not committed) ran 40 minutes of game time in 64 s and cleared 1 of
that map's 2 caves, so the cost is the climb search.

What made each land slow (good style): land 0 is the opening (Wood is the wall - two Woodcutters
make ~0.3/s and a House costs 15 - and the first raid lands at 5:00 while the first cave is under
attack); lands 2 and 4 carry the losses (39 and 102 soldiers), both from the raider parties growing
to 6-8 while the garrison is a third of the army, and land 4's caves stand 40-60 tiles from the
town, so every march costs ~40 s each way. The cautious style's cost is the same land 4, and it can
multiply: the same rules gave 9:02 for it in one run and 69:28 in the next, where the clan's
parties (up to 8 raiders every ~60 s) kept killing the garrison by the Keep while the army was away
at the far caves - the town rebuilt 280 soldiers in that land and the clock ran to 99:00.

### Step 5: the suites, and what was not verified (done)
Suites, each alone with APPDATA `appdata/pace1` and `--headless`, after the stage:
`test_pacing_bot` **10/0** (7.4 s), `test_builders` **199/0**, `test_construction` **159/0**,
`test_neutral_camps` **98/0**, `test_raids` **42/0**, `test_save_v2` **42/0** - every one rc 0, no
SCRIPT ERROR line. Before the stage (step 1): `test_builders` 199/0, `test_neutral_camps` 98/0,
`test_raids` 42/0, `test_save_v2` 42/0 - identical counts, so nothing else moved. Nothing in
`scripts/` was changed: every edit made to diagnose the glacier freeze was reverted
(`git diff HEAD -- scripts/` is empty).

The bot's play rules (as written at the top of `tests/pacing_lib.gd`; good style, the cautious
style's extra rules are 14-16): 1. Keep at the map's start tile, then House, Farm, Storehouse,
2 Woodcutters, House, Farm, Quarry, Barracks, House, Archery Range, then the BUILD_ORDER ring (a
Woodcutter only where a grown tree is in reach). 2. Build only what the shop has unlocked and the
stock pays for, in ring order; once the ring stands the town keeps growing with the land (a House
when the population nears its cap, the economy buildings up to 3 + the land step). 2b. Answer the
villagers' banner: a Pond for rest, a Market for a Trader, a House for a home. 3. The Always switch
gives the jobs; the bot sets only the builder crew (1 + one per 4 villagers, cap 3; a single one
while Food is under 20 or Wood under 10). 4. Train non-stop (2 orders per military building) while
Food is 20+ and not falling. 5. Research Drill Yard, Longbows, Better Farms, Masonry, Repair Crews,
Veterans, Field Medics, Watchtowers, Granary, Lookouts, Stone Walls, Delving, Bulk Orders, Wide
Banners. 6. Fight the leftmost uncleared cave, then the next. 6b. Leave a cave the army cannot get
into after 5 minutes, try it again 15 minutes later. 7. Attack with 8 + 2 per land step soldiers at
60% average HP. 8. Come home at 3 soldiers; men trained while the army is away hold the town.
9. A garrison of a third of the army (4-10) holds the Keep from the first raid, never larger than
the army minus rule 7's count; the army comes home only if no soldier is left by the Keep and
raiders are in the town. 10. Camps are left alone (their guards pay nothing toward the expansion);
each camp's fate is reported. 11. Take each new land as it grows. 12. STUCK after 20 minutes with
nothing built, no cave and no growth. 13. The report: a line every 5 minutes, one per event, a
table per land, the PACING line. 14. Cautious: the garrison is never below 3 and stands from the
start. 15. Cautious: 12 wall sections 2 tiles round the Keep from spare Wood once the Barracks
stands. 16. Cautious: no cave until the army is full and healed (90% of its HP).

Questions for Jamie:
1. **`glacier_teeth` freezes the game's army step.** Two bot runs reached 10:00 of game time in 4 s
   and then never came back from `army.step()` - 900 s of wall clock at full CPU with
   `main.army.time` stuck. The last prints inside the unit loop put it in a unit's `_move` route
   search while camp walls stand on the map (`walls_present()` true). Forcing `walls_present()` to
   `false` (a local edit, reverted) made the same run finish 40 minutes of game time in 64 s, so
   the hybrid wall-climb route (`_hybrid_route` / `_set_goal`'s climb branch) is where a real
   player's game would hang once camps have walls up. No game code was changed (this stage
   measures only), so there is no glacier PACING number. Logs: `ck-qa/logs/pace1/dbg_glacier*.log`
   and `3good_glacier.log`.
2. **The pace is under your target on ashfall.** A good player reaches the 5th expansion at
   **36:59** and a cautious one at **37:59** (99:00 in an unlucky second run), against 60-90
   minutes. The good style pays for it in bodies: 268 trained, 204 lost (about 5 a minute). Which
   way should stage 6b-2 turn - slower caves and raids, tighter Wood, or is 37 minutes with that
   butcher's bill acceptable?
3. **A run is only repeatable up to the first expansion.** After it, `raids.gd` picks its raid
   sides with `rng.randomize()` (`_choose_sides` / `side_spawn_tiles`), so the same seed gave the
   cautious style 37:59 in one run and 99:00 in the next (its land 4 took 9:02 against 69:28).
   Everything before the first growth is identical run to run (the smoke suite pins 8 minutes of
   it). If a repeatable measurement matters for 6b-2, that is the one place to seed.
4. Smaller ones left alone: Stone and Gold hit their storage cap (1000 and 500) in the last two
   lands, so the later caves' rewards are worth nothing; and the clan overruns one camp
   (Wrenfield on ashfall) in the first 20 minutes while the other camps are never touched, because
   faction raids pick camps before the Keep. On meadow one camp (Hollin Cross) went the other way
   and was won, so its land and buildings are the player's now.

Not verified: the looks-only systems (day_night.gd, ambience.gd, wolf_fx.gd) are off in a `-s`
script by design; the wolf was left on its default Free job (the bot never opens the Den panel);
the bot never goes down into a dungeon; no real window, no phone layout, no web build, no play by
hand. `grow_sim`, `map_sim` and the other sims were not rerun (this stage does not touch them).

## Glacier freeze: the army's two retry loops (2026-12-14, Claude, branch `perf/glacier-climb-route`)

The pacing bot (stage 6b-1, question 1 above) found that on `glacier_teeth` game minutes 10-20 took
347 s of wall clock (Hermes saw one run stuck past 900 s) once a wall stood on the map. In a real
game that is multi-second stalls: a hang. Two causes, both "the same plan is asked again and again",
both fixed without changing how a unit moves when a route is found.

### What the profile showed
Counting `_hybrid_route` calls and expanded states per caller and per game minute (a temporary
counter in a 40-minute `pacing_bot -- --map=glacier_teeth` run, reverted):
- **Cause 1, the climb search.** The bot's soldiers attack cave Berg's enemies, which no soldier can
  reach. Their ground path is partial, so `_set_goal`'s climb branch asks `_hybrid_route`, which
  finds nothing, having expanded every state the soldier can reach (~2600, ~36 ms on the 48 x 64
  land). `_engage` asks again every `REPATH` (0.4 s), each soldier: minute 16 alone spent 10.2 s in
  it (35 calls of 36 ms for one soldier, and the rest alike). `walls_present()` only decides
  whether this search runs, which is why turning it off hid the freeze.
- **Cause 2, the re-plan every tick.** With cause 1 fixed the run took 111 s, and `army.step` still
  cost up to 8-13 s a game minute late on. Soldiers on attack orders were each spending 0.2-0.35 ms
  in `_engage` EVERY tick: 25,200 failed plans a game minute (42 soldiers x 600 ticks), each an
  `_approach_tile` plus a `_set_goal` that comes back empty. A soldier standing at the closest tile
  has an empty path, and `_engage`'s wait (`if not u.path.is_empty() and u.repath > 0.0`) only held
  while it still had a path, so the `REPATH_FAILED` (2 s) it had just set was never waited out.
  This one is not about walls; it shows on any sealed target once soldiers arrive.

### Done
- **The "no route" memory** (`scripts/army.gd`, `_no_route_*`). A failed climb search is kept as a
  bitmap (2 bytes a tile, the last 4 kept) of every state it reached. While nothing the search reads
  has changed, a start inside that set and a goal outside it is the same "no" without searching.
  It is exact, not a guess: everything reachable from such a start was already in the set
  (reachability is transitive), and the only other input, a comrade's claim on a wall section, can
  only remove steps (a claimed section cannot be climbed onto), so the memory is used only while every
  section claimed then is still claimed. "Nothing changed" is a stamp: `model.buildings_revision`,
  the new `model.terrain_revision` (`grid_model.gd`, bumped by `set_terrain` / `set_terrain_many`,
  quiet changes too), the new `army.nav_revision` (bumped by `rebuild_nav`, `_nav_cell`,
  `_build_leash`), `walls_enabled`, the land's origin and size, the climb flag and the unit's ground
  grid. A found route is never kept. New perf counter: `army.route_expanded`.
- **`_engage` waits out a failed plan** while standing still too: a `plan_failed` flag on the unit
  (set when there is no approach tile or `_set_goal` leaves no path, cleared by any plan that goes
  somewhere) holds the existing `REPATH` / `REPATH_FAILED` wait when the path is empty. A new order
  sets `repath` to 0 as before, so it is obeyed at once (`test_attack_unreachable` section 2 still
  checks that); an enemy that comes into range is still hit at once (that branch runs first).
- **Tests, written first and seen failing.**
  - `test_army_route` section 4 (`test_unreachable_with_a_wall`): the real `glacier_teeth`, the shut
    door at cave Berg, one wall section in the town's half (so the climb search is on) and 13
    soldiers ordered at a Berg enemy for 6 s. Before: **498,862** climb-search states, 61 ms a step
    on average, worst 546 ms. After: **2,741** states (one search), 1.0-1.3 ms a step. Budget: 4 x
    the land's tiles. It also routes a soldier onto that wall section, so the memory does not leak
    into a reachable goal.
  - `test_attack_unreachable` section 1: a soldier standing at the closest tile to a sealed enemy
    for 2 s. Before: **120** path searches (one a tick). After: **1**. Budget: 4.
- **The glacier bot run** (`pacing_bot -- --map=glacier_teeth --cap=40`, log
  `ck-qa/logs/glacierfix/glacier40_b.log`): **40 game minutes in 35 s** of wall clock (10:00 at 4 s,
  20:00 at 12 s, 29:59 at 20 s, 39:59 at 34 s), rc 0. Before: minutes 10-20 alone took 347 s; with
  `walls_present()` forced off, 64 s. With only the memory fix: 111 s. The memory fix alone left the
  game's event log identical to the unfixed run (checked to 15:59, where the unfixed run's stall
  begins); the second fix makes blocked soldiers re-plan on the 2 s clock instead of every tick, so
  the log first differs at 21:40 (a raid beaten 4 s later) and drifts slightly after.
- **Gate:** every `tests/test_*.gd` except `test_base` (103 suites, 8,281 checks): all rc 0, 0 failed, no `SCRIPT ERROR` (`ck-qa/logs/glacierfix/gate/summary.txt`).

### Not verified / left alone
- The mage branch of `_engage` (too close to its target, `min_range`) also re-plans every tick while
  its path is empty (`if u.path.is_empty() or u.repath <= 0.0`); no mage was in this run, so it is
  left as it was.
- Only `glacier_teeth` was timed with the bot; ashfall and meadow were not rerun. No real window, no
  phone, no web build.
- Merged to `main` with Jamie's OK (2026-12-14, merge 4be776d). The gate on my branch merged with main as of 05b683c: 103 suites, 8,297 checks, all rc 0, 0 failed, no `SCRIPT ERROR` (`ck-qa/logs/glacierfix/gate2/summary.txt`). Not pushed.
## Chunked construction (2026-12-14, Claude local)

Jamie: sites should build up "in chunks", like Black & White, where each bit of resource a villager brings builds it up a little more. Jamie chose: chunks plus extras, 8 x 8 px blocks, Claude builds it by hand, a soft limited tok, and scaffold art for the big buildings now. Branch `build-chunks` (worktree `ck_chunks`), from main `64ec653`.

- **How a site looks now** (`scripts/grid_view.gd` `_draw_site`, logic in the new `scripts/site_chunks.gd`), from the ground up:
  - the foundation (`site_<id>_base.png`, else today's dirt pad with a frame);
  - a faint outline (alpha 0.3) of the finished building;
  - the scaffold in every block not yet laid;
  - the laid blocks;
  - the pile of delivered material waiting to be laid;
  - the 2 px progress bar.
- **The blocks:** the finished sprite is cut into 8 x 8 blocks, keeping only blocks with something in them. A 1x1 site has 4, a House 16, the Monument 36. The builder lays them bottom row first, each row shuffled by the site's cell, so two Houses differ but a reload looks the same. A site shows floor(N x progress) blocks, never more than was delivered. A new block drops 3 px in 0.2 s with a `builddust` puff and a `tok`. A site seen for the first time (a load) shows its blocks without the show. No save change.
- **The pile:** what was delivered but not yet laid, one carry item (log, stone, sack, coin) per 5 units, at most 6, along the site's bottom-left. It shrinks as blocks are laid.
- **Sound:** `tok` (make_sfx.py, its own `SITE_SOUNDS` list): -8 dB, at most one per 330 ms (about 3 a second). The other 31 sounds were regenerated byte for byte.
- **Art** (make_sprites.py `sites`, palette PASS):
  - light scaffolds for 1x1, 2x2 and 3x3 sites (no black outline, so the building's outline shows through);
  - Market: a plank floor on corner stones, plus a ladder;
  - Barracks: a ring of foundation stones, plus a braced frame;
  - Monument: marble steps, plus a three-storey scaffold with a ladder and a crane.
- **Checks:**
  - New `test_site_chunks`, 67 checks: cutting, order, art sizes, laid = progress and the delivered cap, drop/dust/tok, no pop on first sight, the pile, the tok limit. It was seen failing first (missing API).
  - `test_site_rise` was changed on purpose: "rows drawn = floor(h x progress)" became "blocks drawn = floor(N x progress)", with the same types, points and delivered cap.
- **Gate** on `9e885e1`: **103 suites, 8,328 passed, 0 failed**, every rc 0, SCRIPT_ERROR 0 (`ck-qa/logs/build-chunks`). Main `64ec653`: 102 / 8,261; the difference is the new suite.
- **Screenshots** (real window, `tests/site_chunks_shot.gd`, before = the same script on `64ec653`): `screenshots/chunks_house_before_after.png`, `chunks_monument_before_after.png`, `chunks_overview_before_after.png`.
- **Not verified:** the web build and a real phone (the block cutting uses `Texture2D.get_image()`, as `terrain_view.gd` already does on the live web build); hand play with real builders (the drop and tok were seen in tests, not watched live); frame time with many sites. Not merged, not pushed.

## Wolf orders: clicks on the map as well as the Den panel (2026-12-14, Claude, branch `claude/awesome-cartwright-67de49`)
Jamie: "the wolf should be controlled through a mix of the display menu and also clicks to
gather and attack and other things." Until now the Den panel's job (Free / Gather / Help build /
Hunt) was the only way to steer it. His answers to the design questions (2026-12-14):
- **Select**: tap / left-click the wolf itself, plus a **Command** button in the Den panel.
- **Gather order**: keep hauling from that tree or rock until the tree is gone or the stock is full.
- **Move order**: guard the spot a while (about 30 s), then back to the job.
- **Range**: orders go anywhere on the map, AND free will now roams "about 10 units from the
  influence ring" instead of staying by the Den (read as tiles).

What changed (`scripts/wolf.gd` "Direct orders" and "The roam area"; numbers in `data/wolf.json`):
- **Select**: a left click / finger tap on the wolf (`wolf.is_at`, the same body box as
  `army.unit_at`) selects it: the select ring under it, any army flag let go, the status line
  "Wolf: right click a target or the ground" (phone: "Wolf: hold a tree, rock, foe, site or
  ground"). A click on the ground or a building, picking a flag, Esc or the deck's Cancel
  (`main.drop_one`) lets it go. It is still never a soldier: `army.selected_units()` stays empty,
  boxes and `select_kind` skip it. Not saved.
- **Order** (`grid_view._secondary`: right click, or the long press of `touch_input.gd`, with the
  wolf selected and no soldiers; `wolf.order_at`):
  - a **rock** or a **grown tree** (or its crown, the tile above) -> `gather`: load after load from
    that very source (a short `orders.pause_seconds` 2 s breather at the store), until the tree is
    felled or the stock of that resource is full. Refused with "The store is full of Stone".
  - an **enemy unit** -> `attack` it anywhere; a **camp's guard** -> attack it and hunt that camp
    while the order runs (`quarry()`: `may_hit` and `hunts_camp` read it, so the camp turns
    hostile as on Hunt); a **camp building** -> `wreck` it.
  - a **building site** -> `build`: fetch what it lacks from the store and build until it stands
    (it waits by when the stock has nothing for it).
  - **open ground** (or one of the town's buildings: the tile beside it) -> `move`: walk there,
    then guard the spot `orders.guard_seconds` 30 s, biting foes within `aggro` tiles of it.
    Water / unwalkable -> "The wolf cannot go there".
  - An attack order below `hunt.retreat_hp` ends and the wolf heals at the Den first.
  - **Done** -> back to its Den job. A job picked in the panel (the newest command wins), the
    panel's new **Back to job** button (greyed out with no order), its death or the Den's loss
    end an order at once. The panel's last line reads "Order: Gathering Stone" etc.; the job
    button stays marked. An attacked foe gets the target ring while the wolf is selected.
- **Free will's area**: it roams (`roam_step` 10 tiles a hop) and fights on the town's land and
  up to `roam_beyond_land` **10 tiles past the influence ring** (`territory.sources()`), never on
  a cave's or a camp's land (`army.leash`, `territory.is_foreign`). Before: roam within 5 tiles of
  the Den, fight within `leash` 18 tiles of it. With no ring (no Keep) the old 5-tile square holds.
  Away from the area (after an order) with nothing to do, it walks back into it.
- **Save version 20**: the "wolf" key adds `order` (a build order keeps its site's tile, since
  site ids do not survive a load). A version 19 save loads with no order. The version pins
  moved 19 -> 20 in `test_armies`, `test_army_pull`, `test_construction`, `test_day_night`,
  `test_save_v16`, `test_save_v6`, `test_save_v7`, `test_save_v8`, `test_wolf_unit`.

Tests (written first; on the old code the new suite stopped at its first two checks, the API missing):
- New `tests/test_wolf_orders.gd`, **106 checks**, real clicks through `main` on Glacier Teeth:
  select (and what lets it go, flag in both directions, no order without selection); gather a rock
  (two loads from that rock only, no free-will Wood, ends when Stone fills, refused when full);
  attack a foe 20 tiles off that free will leaves alone, then back to Gather; a camp's guard (may
  bite it only while ordered) and a camp building (bitten); move + guard 30 s + a foe bitten + back;
  a job / its death end the order; the Den panel's Command and Back to job; save and load mid-gather
  and mid-guard (time left kept), a save without "order"; the roam area (never left in 400 s,
  further than the old 5 tiles, its edge 10 tiles past the ring, no cave or camp leash in it, walks
  back in from outside); help build a site to the end; a tree until it is felled; **iPhone 13
  portrait with real fingers**: a tap selects, a long press on ground moves, on a rock gathers,
  Cancel lets it go.
- `test_wolf_unit` `_test_roam` follows the new rule (in the area; walks back in from outside).
  Found on the way: its old bound "never more than 5 tiles from the Den" was never checked: the
  lambda wrote `worst` into a copy (a GDScript lambda captures a float by value), so the check saw
  0. The new suite keeps such values in an array.
- `test_window_ui` drives the Den panel with a stand-in wolf that has no `order`: the panel now
  reads it with `get()` (33 SCRIPT ERRORs on the first gate run, 0 after).

Verified:
- `wolf_sim` (30 min, real rules), every run PASS: Meadow default 72 raiders, 68 killed by the
  wolf (main `d05bad9`: 66), 270 Wood + 160 Stone, nothing lost; Glacier Teeth and Ashfall Caldera
  default 5/0 each; `--job=gather` Frost Warden 11.9 min after it came, `--job=build` 11.5 (both
  exactly as main). **`--job=hunt` reaches the Night Pelt at 9.0 min (main: 13.0)**, 38 kills
  (main 35): with no camp left, a Hunt wolf's free will now fights anywhere on its land + 10, not
  within 18 tiles of the Den, so it meets more raiders. A balance change for Jamie to judge.
- Screenshots (real window, `tests/wolf_order_shot.gd`, Green Meadow): `screenshots/wolf_orders_selected.png`
  (the ring, the status line), `_gather.png` (the Den panel: Order line, Back to job live),
  `_attack.png` (the target ring under the raider), `_phone_selected.png` and `_phone_panel.png`
  (iPhone 13 portrait 256 x 497: the line fits, the panel off the deck), each with a 3x copy.
- **Gate** on `5da911b` (rebased on main `d05bad9`, imported twice, each suite with its own
  APPDATA): **105 suites, 8,516 passed, 0 failed**, every rc 0, SCRIPT_ERROR 0.

Not verified: the web build and a real phone (the long press is the same `touch_input.gd` path
soldiers use, tested with real touch events headless); hand play. Not merged, not pushed.

## Polish pass, setup and Stage L: cheap 2D light (2026-12-14, Claude, branch `polish`)

Passover `C:\Users\jamie\prompts\ck-passover-2026-12-14-polish.md`. `polish` is the integration
branch (worktree `ck_polish`, from main `d504c1d`); D1 idle, D2 effects and D3 UI animation run as
Hermes jobs on `polish-idle` / `polish-vfx` / `polish-ui-anim` (briefs in
`C:\Users\jamie\prompts\ck-polish\`), cut from `da9300c`.

- **Settings > Graphics** (`e65090e`): a new page off Settings (the Settings page is full at 256 px)
  with Lights, Shadows, Effects and Reduce motion, saved in `settings.cfg [display]` and copied into
  the static `Look` (`scripts/look.gd`) that every drawing script reads; `Look.revision` tells cached
  drawings to redraw. Landed before the jobs branched, so no two of them edit the pause menu.
  `test_look` 31/0. `tools/run_suites.sh` takes `CK_DIR` so a worktree gates itself;
  `tests/perf_probe.gd -- --night` measures from the middle of the night.
- **Glows** (`scripts/lights.gd`): ONE Node2D on day_night's overlay layer (2), under the lit
  windows, ADD blend, every glow a region of one stepped-disc atlas built at start (one disc per
  radius in `data/day_night.json`, 4 rings). Strength = the phase's `glow` through `modulate`, so a
  fade costs no redraw; it redraws at the flicker pace (7 Hz of game time), when a building comes or
  goes (`buildings_revision`), when the camera moves 24 px, or a Look switch changes. Only lights
  within 48 px of the view are gathered.
- **Which lights**: the existing pools' entries plus `fire` and three new ones: Keep, Watchtower,
  Barracks, Archery Range, Gate, Wolf Den and Camp Hall are fires (they flicker through
  `glow.flicker`, held at 1 under Reduce motion); House and Manor glow steady. Neutral camps get a
  `camp_fire` from camps.gd's list (out once won). The Manor now lights its 4 gold panes.
- **Shadows**: `tex_cache.gd shadow_k` = 1 by day, 0.5 at dusk/dawn, 0 at night (three steps, so
  the cached town view, tree chunks and camps redraw once per step); a unit's contact shadow keeps
  40 % at night. Shadows off = none drawn. Day and night off = exactly as before the pass.
- **Lights off** = no glows, no warm pools, no lit windows; the night tint itself stays (that is
  Settings > Day and night).
- **Save**: unchanged (checked: the collected state is identical with the switches on and off).
- **Tests**: `test_lights` 53/0 (red first: `lights.gd` missing). `test_day_night` 131/0: its
  "one House: two window panes" now takes the panes inside the House's own rect, because that
  suite also places a Manor, which has four panes now; a new check counts all six. Also green:
  `test_ambience` 69, `test_window_ui` 183, `test_trees` 117, `test_save_v2` 42, `test_wolf_unit` 339.
- **Perf** (real window, GTX 1050 Ti): two runs each, `--night`, against the baseline on `da9300c`:
  meadow `--levels=1` 1.50 / 1.43 ms, 55 / 52 draw calls (was 1.45 ms, 52); glacier_teeth `--zoom=0`
  3.57 / 3.28 ms, 190 / 191 draw calls (was 2.98 ms, 271). Draw calls fall by 80 at night because
  building and tree shadows are not drawn then (each broke a batch). The +0.3-0.6 ms on glacier was
  measured while three Hermes jobs ran Godot on the same PC (the baseline ran as they started), so it
  is an upper bound; the final probe on the merged branch decides.
- **Shots** `C:\Users\jamie\prompts\ck-polish\shots\L\` (`tests/lights_shot.gd`): desk day / dusk /
  night / night with Lights and Shadows off, iPhone 13 portrait day / night. Looked at: glows warm
  the Keep, Houses, Manor and towers; windows lit; dusk shadows at half; the phone layout unchanged.
- **Not verified**: the web build, Firefox, a real phone, a full 10-minute cycle watched in a window.

## Polish D2: action effects (2026-12-14, Hermes)

Polish pass, branch `polish-vfx` (cut from `polish` `da9300c`), one commit per feature.

### What changed
- **One pooled particle layer**, new `scripts/vfx.gd`: ONE Node2D added by `main.gd` in one
  block (after the HUD's minimap exists), one `_draw()` over a fixed ring of **120** slots
  (`MAX_PARTS`): with the pool full the oldest slot is reused. A particle is a plain
  `draw_rect` of 1-2 px (a debris chunk 3-4 px) of one colour in this one canvas item, so the
  whole layer batches into a draw call or two. Particles are culled to the camera's world rect
  (`camera.cam` + `visible_world()`), aged on `GameSpeed.real_delta` and freed when their
  life runs out; `fade_of()` is the alpha ramp. `Look.effects == false` makes no particle and
  draws nothing (sounds untouched); the layer costs nothing then.
- **Arrow trails** (2): a 3 px fading line (three 2 px dots, alpha .55/.32/.16) behind every
  projectile in `army.projectiles`, drawn by the same `_draw`, culled, off with `Look.effects`.
- **Hit sparks + death puff** (3): `vfx.gd` listens to `army.struck` / `army.unit_died`: 4
  light sparks (1-2 px, palette gold3/white) along a melee hit, 2 dust pixels for an arrow
  hit, 6 dust (`cc9b5a`) or dark-red (`8a2e30`) pixels when a unit dies. `impacts.gd` keeps
  its sounds, its sprite effects and its timing.
- **Building destroyed** (4): `model.building_removed` with `destroyed = true` -> 8 chunks
  2-4 px in the building type's own colour, falling with gravity, under a 8-px dust cloud.
  A demolish keeps today's dust only.
- **Harvest puffs** (5): `vfx.gd` runs its own 0.8 s producer clock (read-only:
  `economy.is_working` + each type's `produces`, up to 6 producers a pass rotating): 2 chips
  in the resource's palette colour (wood `a5703c`, stone `aeaeb0`, grain/gold `e6bf3e`) at a
  working farm, quarry or woodcutter. No economy rule changed.
- **Level-up glow** (6): `army.gd` `_grant_xp` emits one line to `vfx.emit_level(u)`: a ring
  of 10 pale-gold 1-2 px pixels spreading out around the soldier for 0.45 s.
- **Raid warning** (7): `minimap.gd` `flash_raid(sides)` blinks a 3 px red band (palette
  red3, the HUD sits at half opacity) on the box edge of each `raid_side` (0 N, 1 E, 2 S,
  3 W) for 1.6 s; `vfx.gd` reads the sides off `raids.raid_started`. Off with `Look.effects`.
- **Cave cleared burst** (8): `caves.cave_cleared` -> 16 gold sparks bursting out of the cave
  centre (`60-110 px/s`, 0.45-0.75 s).
- **Screen shake**: `impacts.gd:shake` now returns early when `Look.reduce_motion` is on as
  well as when `settings.screen_shake` is off. `Look.reduce_motion` does not hide the
  particles (they are information); it stops the shake.
- Files: new `scripts/vfx.gd`; `scripts/impacts.gd` (the shake guard); `scripts/minimap.gd`
  (the raid edge); `scripts/army.gd` (one `var vfx` + the one emit line); `scripts/main.gd`
  (const, var and the one setup block); `scripts/building_hp.gd`, `scripts/caves.gd`,
  `scripts/raids.gd` untouched (their existing signals are used). No save key, no data change.

### Tests
- New `tests/test_vfx.gd` (73 checks): one Node2D, a 120-slot pool; 4 particles fade and
  return to the pool; 500 emits keep the cap at 120 with the newest kept; the camera cull;
  arrow trail on/off screen and with Effects off; melee hit 4 sparks / arrow hit 2 dust
  through `army.struck`; death 6 dust / 6 dark-red through `army.kill`; a destroyed house
  16 particles (8 chunks 2-4 px + 8 dust); a farm, quarry and woodcutter chip grain, stone
  and wood and the clock waits its turn; a rank-up ring of 10 (and none with Effects off);
  `raids.raid_started` flashes the minimap on the sides the raiders came from and runs out;
  a cleared cave bursts 16 gold sparks from the cave; `Look.effects = false` makes nothing at
  all (particles, trail, flash, harvest) while `impacts` stays; the shake follows both
  `settings.screen_shake` and `Look.reduce_motion`; a save taken with effects flying is
  byte-identical and has no effects key. Seen failing first: on the old code the suite stops
  at the first check (`main.vfx` missing -> SCRIPT ERROR, no result, non-zero).
- Every feature commit kept `test_vfx` green on its own (18, 21, 30, 38, 53, 57, 62, 73).
- `test_vfx` 73/0, `test_army` 77/0, `test_building_hp` 45/0, `test_caves` 29/0,
  `test_raids` 42/0 (there is no `test_impacts` or `test_minimap` suite).
- **Gate** on the branch tip: **107 suites, 8,620 passed, 0 failed**, SCRIPT_ERROR 0.

### Perf (night, real window, this PC)
- `perf_probe --levels=1 --night` (meadow): before 1.26 ms / 55 draw calls -> after 1.38 ms /
  52 (+0.12 ms, -3 calls).
- `perf_probe --levels=1 --map=glacier_teeth --zoom=0 --night`: before 3.07 ms / 272 ->
  after 3.16 ms / 271 (+0.09 ms, -1 call). Both probes have no fight, so the layer is idle
  (0 particles) there; the difference is noise-level.
- `tests/vfx_perf.gd` (new, real window, 20 soldiers v 20 raiders topped up every frame on
  meadow at night, 0.5x zoom, 240 frames): effects ON 2.47 ms / 104 calls / 41 live particles
  against OFF 2.23 ms / 101 calls: **+3 draw calls, +0.24 ms** in a 40-unit fight.

### Screenshots (`C:/Users/jamie/prompts/ck-polish/shots/d2/`, 1x and 3x)
- `d2_fight_day.png` / `d2_fight_night.png` (256 x 256): six Shieldmen/Archers against six
  Orcs, stepped by hand until arrows are in the air and hits are landing: sparks, a trail
  behind the arrow, dust from the fallen.
- `d2_fight_phone_day.png` / `_night.png` (256 x 497, iPhone 13 portrait): the same fight on
  the portrait canvas with the phone deck.
- `d2_events_day.png` (256 x 256): harvest chips at a farm, quarry, woodcutter, the debris and
  dust of a fallen house, and a soldier's gold rank-up ring ("Shieldman reached Soldier!").
- `d2_cave_day.png` (256 x 256) and `d2_cave_night.png` (256 x 497): a cleared cave's gold
  burst with the minimap's red raid edge on its top and bottom.

### Not verified
- The web build / Firefox, a real phone, a long play. The effects were seen in desktop and
  phone-canvas screenshots only. Not pushed, not merged.

## Polish D1: idle looks (2026-12-14, Hermes)

The town moves a little while nothing happens. Looks only: no rule, timer or saved number reads
any of it; the save version is unchanged.

- **Villagers fidget** (`scripts/walkers.gd`): a villager waiting at its door (it used to be inside
  and not drawn at all) now stands there and looks about (1 px either way, half a second at a
  time) and now and then sits (1 px lower for 3 s); a phase from its own route and slot, so no two
  move together (`idle_pose`). With Reduce motion a waiting villager is inside and not drawn,
  exactly as on polish. The drawn villagers are sorted by sprite so the extra ones batch (the
  probe showed +11 draw calls before the sort, +4 after).
- **Chimney smoke** (`scripts/idle_fx.gd`, numbers in `data/idle_fx.json`): ONE new node with ONE
  `_draw()`, added in `main.gd` right after `ambience.setup(...)`; 3 grey puffs a chimney rising
  8 px over 3 s and fading, 3 px each, plain rects (no texture: one batch), culled to the camera,
  at most 40 at once, only on Houses and the Manor and never on a site (a site is its own type).
  The House's ALIVE stage 5 loop already draws smoke (`data/ambience.json` "loops"): while the
  ambience runs the House is not smoked a second time (the Manor's loop is a pennant, so its plume
  is idle_fx's always).
- **Flags and pennants**: the army flags' cloth in `flags_view.gd` has its last column step one
  pixel up / straight / one pixel down every 0.3 s (3 frames, drawn again only when the frame
  changes); `idle_fx.gd` waves a small pennant over the Keep's own roof flag (covering the baked
  flag exactly: x 25..28, y 1..3 of keep.png) and puts a pole + pennant on the Barracks' ridge.
- **Water glints**: `idle_fx.gd` lists the grid model's water tiles (setup, terrain changes, map
  growth) and blinks a 1-2 px light pixel on the ones the camera shows, each on its own period,
  at most 20.
- **The wolf and the soldiers** (`scripts/army.gd`, unit draw code only): the wolf breathes (1 px
  up for a third of every 1.5 s) and flicks its tail (a 2 px fur nub one row above the tail for
  0.3 s every 4.2 s, from its uid); standing soldiers shift their weight 1 px one way then the
  other every 5 s, each from its uid phase (none while walking, none for still things). Contact
  shadows now go through `unit_shadow(u)` and follow `Look.shadows`: the wolf already had a pill
  since stage 7, now every unit's shadow obeys the switch.
- Reduce motion (Settings > Graphics) stops every one of them: `smoke_now` / `glints_now` /
  `pennants_now` return [], the wave returns 0, `idle_shift_at` returns zero, the cloth is drawn
  as on polish. The idle clock freezes with `grid_view.animate = false` and pauses with the tree.
- `tests/perf_probe.gd`: `--alive` turns trees and the wolf on (`forced = 1`, back to -1 at the
  end) and, since this pass, the idle looks too (`IdleFxScript.forced = 1`).

Tests (`tests/test_idle_fx.gd`, written first: 0 passed 2 failed at its first run on polish, and
each feature's checks were seen red before its code landed).
- 112 checks: the data; off in a -s script; forced on; motion over time; Reduce motion returns
  nothing; smoke (one House = 3 puffs at the chimney within 8 px, fading; House + Manor 6; a Farm
  none; no second smoke while the ambience loop smokes the House; off screen none, on screen yes;
  a site none and the finished House on the same tiles 3; the cap 40 reached exactly); water
  glints (water tiles only, more than one over time, at most 20, none on the grass band); the wolf
  (breathes, tail flicks, a 2-row contact shadow at its feet, Look.shadows off = none for wolf and
  soldier, Reduce motion stops it); soldiers (sway, per-uid phase, sideways 1 px, none while
  walking, none for a still thing); villagers (3+ poses, a sit, whole pixels, two phases differ);
  the cloth's wave frames; nothing in a save (Reduce motion changes no saved number, no idle
  field, the file reads back the same state).
- Related suites green: `test_walkers`, `test_wolf_unit`, `test_army`, `test_army_flags`,
  `test_army_flags_orders`, `test_ambience`, `test_look`, `test_builders`.

Perf (real window, night, this PC), before -> after:
- meadow `--levels=1 --night`: 1.27 ms / 55 draw calls -> 1.31 ms / 52 (idle looks are off in a
  -s probe without `--alive`: noise).
- glacier_teeth `--zoom=0 --night`: 3.60 ms / 272 -> 3.58 ms / 276 (and 3.14 / 283 before the
  villagers were batched: +4 draw calls now).
- `--levels=1 --night --alive` (trees, the wolf and the idle looks on): 1.76 ms / 53 -> 1.38,
  1.45, 1.46 ms / 52, 52, 54 (within noise; idle_fx is one CanvasItem, at most +1 draw call).

Screenshots (`tests/d1_idle_shot.gd`, real window) in `C:/Users/jamie/prompts/ck-polish/shots/d1/`:
`d1i_desktop_day.png`, `d1i_desktop_night.png` (256 x 256), `d1i_iphone_day.png`,
`d1i_iphone_night.png` (iPhone 13 portrait 256 x 497), each with a `_3x` copy: a meadow town on
the lake's south shore, smoke above the House chimneys, the pennant on the Keep's roof flag and
the pole + pennant on the Barracks, glints on the lake, villagers at their doors, a soldier and
the wolf mid tail-flick.

Gate on this branch: **107 suites, 8,660 passed, 0 failed**, every SCRIPT_ERROR 0.

Not verified: the web build, a real phone, Firefox, a long play. Not pushed, not merged.

## Polish D3: QoL animations (2026-12-14, Hermes/DeepSeek, branch `polish-ui-anim`)

The interface answers the player: seven small, looks-only animations, all off (instant) under
Settings > Graphics > Reduce motion. No save, `data/` or settings change; every click and tap works
as before (a panel is visible and mouse-stop from the first frame of its fade).

- **Button press bounce** — `scripts/ui_anim.gd` (new; the one place the UI animations live:
  `wire/press/release/offset`, `open_panel`, `fade_in`, `pop`, `step`, stepped by hand like
  economy.tick so a suite is exact). `button_down` dips a button 2 px, `button_up` puts it back
  (relative, so a Container re-laying it out cannot leave it offset). Wired once per button factory:
  `toolbar._style_button` (+ its 4 TextureButtons), `pause_menu._style_button`,
  `people_panel.small_button`, `research_panel._small_button`, `den_panel._button`,
  `hud._army_button`. The phone deck's own buttons (`phone_deck.gd`, off-limits) are not wired.
- **Panels fade in** (0.12 s, real seconds) — People, Research, the Den panel, the pause menu
  (fade only: a 4 px slide moved the panel off its rect for the fade and broke the "centred" and
  16 x 16 hover-corner checks, so it was dropped; the brief allows fade and/or slide). `hud_fade.gd`
  gained an `appear` factor: the quest panel coming back, the hint banner and the toast fade up
  from 0, multiplied with the hover fade.
- **Stock numbers pop** — `stock_bar.refresh()`: `|d| >= 3` and (`|d| >= 20` or `>= 10%` of what was
  there) -> scale 1.2 -> 1 and a green (`b0c85a`) / red (`d9714a`) flash over 0.3 s. `stock_bar.text`
  is unchanged.
- **"+5 Wood" float text at the building** — `scripts/world_fx.gd` (new), ONE Node2D per city view
  (`main._bind_world_fx`), drawing every float with `draw_string` in one `_draw()`: a producer's
  buffer drops when its carrier takes a load (economy.take_load) -> "+5 Wood" rises 12 px over 0.9 s
  at that building, `MAX_TEXT = 8` alive (oldest dropped); nothing drawn when idle.
- **Placement feedback** — the ghost's valid / invalid fill breathes at 1.6 Hz with the redraw clock
  grid_view already runs (only the hover-highlight block of `grid_view._draw` changed; outline stays
  solid; off under Reduce motion and `animate = false`). The "thunk": `world_fx.thunk(id)` from
  `main._on_building_placed` draws the new building's bottom `h - 2` rows only, rising back over
  0.15 s, whole pixels, no scaling.
- **Camera ease** — `camera_rig.gd`: `ease_to / jump_target / easing / ease_tick`, EASE_SECONDS 0.25
  smoothstep, `cam` whole-pixel `Vector2i` every frame, lands exactly on the target; `set_cam`, a
  drag or key/edge scroll cancels it; frozen while paused; `jump_to()` itself stays instant. Used by
  "go to army" (`main.jump_to_flag`) and the minimap click (`minimap.gd`; the drag stays instant).
- **Tooltips fade in** — the toolbar's hover info box (`toolbar._show_lines`), 0.1 s.
- **Tests** — new `tests/test_ui_anim.gd` (50 checks: press/release offsets, tooltip + panel + menu
  fades with a click during the fade, the pop rule and that `stock_bar.text` matches
  `economy.stock_text()`, the camera ease landing on the exact whole-pixel target and a minimap
  click easing, the float-text cap, the squash, and every case under `Look.reduce_motion = true`).
  Red first (no ui_anim.gd -> parse error, then each feature red until built). Fixture moves, same
  assertions: `cam.ease_tick(1.0)` before the camera checks after a click in `test_camera.gd` (2),
  `test_army_flags.gd` (1) and `test_big_map.gd` (3).
- **Gate** — 107 suites, **8,597 passed, 0 failed**, SCRIPT_ERROR 0 everywhere. Named suites green:
  test_menu 76, test_settings 48, test_look 31, test_hud_fade 24, test_camera 44, test_camera_zoom 41,
  all test_phone_* (18/342/309/5/165/32/43/121/16/66), test_people_panel 66, test_research 56,
  test_review 46, test_ui_info 50, test_ui_anim 50.
- **Perf** (real window, night): meadow `--levels=1` 1.38 -> 1.34 ms, 55 -> 55 draw calls;
  glacier_teeth `--zoom=0` 3.83 -> 2.86 ms, 272 -> 270 draw calls.
- **Shots** — `tests/d3_shot.gd` -> `ck-polish/shots/d3/d3_{desktop,phone}_{day,night}_{ui,panel,thunk,tooltip}.png`
  (+ `ghost_dim`, + 3x copies); each looked at: the green / dim ghost tint, "+5 Wood" at the
  Woodcutter, the popped green wood number, the People panel ~40 % faded in, the 2 px squash, the
  tooltip half faded in with its button pressed, day and night, desktop and iPhone 13 portrait.

Not verified: the web build (Firefox), a real phone, hand play, and the "+5 Wood" scan driven by a
real carrier run into a picture (covered via `spawn()` in the suite and the shots). Not pushed, not
merged. Open for Jamie: whether to wire the phone deck's buttons (phone_deck.gd) for the bounce.


## Polish D4b: QoL changes (2026-12-14, Hermes/DeepSeek, branch `polish-qol`)

Jamie's five picks (raid news priority, minimap raid frame, low-Food amber, red unaffordable costs,
training queue on the flag). No save, `data/` or new toolbar button; the phone deck stays one page
(17 buildings + Demolish).

- **Raid news wins the status line** (`main.gd` `show_message` priority, `raids.gd _say`,
  `town.gd notify`, `main._on_trained`): PRIO_CHATTER 0 / NORMAL 1 / URGENT 2. Raid news (`_say`:
  party announced, lookouts, climb out), `"%s destroyed!"` and `"A villager left: ..."` are URGENT.
  While URGENT plays, a `"N soldiers ready"` (CHATTER) is held as the latest count and shown when
  the news ends, for MESSAGE_SECONDS; a new URGENT replaces an older one. Other messages keep
  polish's behaviour (replace as before) because existing suites expect a click's answer / a test
  refresh to show over an urgent raid alert; no "Keep hit" status message exists in the tree.
- **Minimap frame red while raiders are in town** (`minimap.gd`: `raid_alert`, `raid_frame_on`,
  `raid_frame_color`): when `raids.raiders()` is not empty the box's 2 px frame is drawn in D2's
  `C_WARN` red (same red as the edge flash), on the same 250 ms blink beat, in the town view and
  while a dungeon is on the minimap; steady under `Look.reduce_motion`, gone when no raider is left.
  Not gated by Look.effects (it is an alert, not an effect).
- **Low-Food amber** (`economy.food_seconds_left`, `stock_bar.gd`, `main._process` 4 Hz alert
  check): Food turns palette gold3 amber `f6e49a` when `stock / -net < 60 s` at `net_rates()` food
  (net < 0); red at 0 unchanged; no amber while net >= 0; D3's pop flashes on top and returns to
  amber; `stock_bar.text` unchanged.
- **Costs in red** (`economy.cost_parts` / `type_cost_parts`, `toolbar.gd`, `phone_deck.gd`,
  `research_panel.gd`): each cost part the stock can't pay gets a red (`d9714a`) child Label laid
  over it in the hover box Cost line, the phone info line, and the Research row cost; text and
  layout untouched (base Labels' `.text` and sizes unchanged; existing suites pin them).
- **Training queue on the flag** (`flags_view.flag_text`, `main.open_barracks_row`): the town flag
  shows `ready/total` while pending > 0 ("0/10" right after a pull, "3/10" while training), the
  plain count when done; dungeon flags unchanged. Clicking a military building with a queue shows
  `Barracks.status_text(id)` instead of the recruit hint (when nothing more can be pulled the cap
  reason comes first and the queue follows, keeping the pinned "Queue full" words); an empty queue
  keeps today's flag hint word for word.
- **Tests** — new `tests/test_qol.gd` (76 checks, a section per item). Each section was written and
  run on the old code first: item 1 failed 5 checks (soldiers-ready replaced raid news; no latest
  count after), item 2 failed 5 (no red frame / colour / steady under Reduce motion), item 3 failed
  5 (no amber colour), item 4 failed 4 (no red marks), item 7 failed 6 (no flag text, hint instead
  of the queue, Archery click). Then all green. **Gate**: 111 suites, **8,913 passed, 0 failed**,
  every SCRIPT_ERROR 0, rc 0 (`ck-qa/logs/polish-d4/gate`). Named suites: test_qol 76,
  test_phone_deck 342, test_phone_deck_states 309, test_research 56, test_review 46,
  test_two_barracks 53, test_army_pull 60, test_ui_info 50, test_raids 42, test_raids_allsides 56,
  test_vfx 73, test_ui_anim 50, test_idle_fx 112, test_tech_tree 125, test_shop 65,
  test_window_ui 183, test_game_speed 39, test_phone_text 121, test_phone_turn 66.
- **Perf** (real window, night, before -> after): meadow `--levels=1` 1.37 -> 1.28 ms (-0.09),
  55 -> 55 draw calls; glacier_teeth `--zoom=0` 2.90 -> 2.95 ms (+0.05), 194 -> 194 draw calls.
  Budget +2 draw calls / +0.1 ms.
- **Shots** — `tests/d4_qol_shot.gd` -> `ck-polish/shots/d4/d4_{redframe,amberfood,costhover,costphone,flag310}_{desktop,phone}_{day,night}.png`
  (+ 3x copies); each looked at: the red 2 px minimap frame vs the normal gold frame, the amber
  "30" Food number, the red "10S" in the hover box and phone info line aligned over the base text,
  and "3/10" legible over the flag; day and night, desktop and iPhone 13.

Not verified: the web build (Firefox), a real phone, hand play. Not pushed, not merged.

## Polish pass, integration and preview (2026-12-14, Claude, branch `polish`)

- Merged into `polish` with `--no-ff`: `polish-vfx` (D2, `dc666e6`), `polish-idle` (D1, `0624b79`),
  `polish-ui-anim` (D3, `67ae3b6`), `polish-qol` (D4b, `658235c`: Jamie's picks 1, 2, 3, 4 and 7 from
  the D4a proposal, with his answers: food amber under 1 min left, the flag reads "3/10", "N soldiers
  ready" waits behind raid news). Only PROGRESS.md conflicted (both sides kept). D3 added
  `ease_tick(1.0)` before camera checks in test_camera / test_army_flags / test_big_map (no
  assertion changed).
- Gate on `658235c`: **111 suites, 8,913 passed, 0 failed**, SCRIPT_ERROR 0 (`ck-qa/logs/polish/gate_final`).
  The mid-way gate on `67ae3b6` had `test_sfx` 159/1 ("knockback still showing", a timing check)
  while a Hermes job ran Godot beside it; alone it was 160/0 twice, and 0 failed in the final gate.
- Perf at night (real window) vs the baseline on `da9300c`: meadow 1.26-1.28 ms / 52-55 draw calls
  (was 1.45 / 52); glacier_teeth `--zoom=0` 2.69-2.78 ms / 194 (was 2.98 / 271); meadow `--alive`
  1.27 ms / 54. Inside the pass budget (+40 draw calls, +1.0 ms); fewer draw calls at night because
  building and tree shadows are not drawn then.
- Web export: `index.pck` 1,885,360 B, sha256 `771b1fa3b1d2f19f92e98b703371cfe5b03fb789a2cba73f044dbb40f44a1358`.
  `tests/phone_portrait.js` from `ck_portrait` (files copied in and restored): **PASS, 696 passed, 0 failed**.
- Site repo: branch `preview/polish` (`d3f8696`, from the live `main` `9d4cf0f`) pushed for a Vercel
  preview. The live site and this repo's `main` are untouched until Jamie says "go live".
- Not verified: Firefox, a real phone, a long hand play.

## Night shift 2026-12-15 03:00 (Hermes): manning the wall timed as the median of three orders

Gate before any change (`1d95482`, `ck-qa/logs/night-1215-0301b`; the stale
`user://savegame.json` / `autosave.json` / `settings.cfg` parked first, per the
2026-12-15 00:50 checkpoint): **115 suites, 9,087 passed, 0 failed**,
`SCRIPT_ERROR=0` on all 115, rc 0. Gate after the one code-ish commit (`a01a647`,
`ck-qa/logs/night-1215-0311c`): **115 suites, 9,091 passed, 0 failed**,
`SCRIPT_ERROR=0` on all 115, rc 0.

- `a01a647` test(army): `tests/test_army_group_route.gd` "manning the wall takes
  N ms (under 60)" was a single wall-clock timing of one order (8 archers onto
  their wall): 26-44 ms on this PC, 50-60 ms on the cloud box, 76 ms once inside
  a gate. It is now given three times over and the **median** is checked; each
  of the three orders must give all 8 archers a section of their own (2 new
  checks per attempt, 23 -> 27 checks). Measured tonight: 35.59 / 27.52 / 23.63
  (median 27.52) alone; 38.12 / 22.23 / 24.79 (median 24.79) inside the gate -
  the 38 ms outlier is the hiccup the median ignores. The bar stays 60 ms.
  The fastest of three was tried first and **rejected**: with a 4x slower wall
  search (three extra `_hybrid_route` calls per candidate, `scripts/army.gd`
  reverted after) the orders took 105.32 / 65.24 / 58.88 ms and the fastest
  slipped under 60 at 58.88 (27 passed, 0 failed). With the median the same
  mutant fails: 98.87 / 65.38 / 70.64, median 70.64, "manning the wall takes
  70.64 ms (under 60; median of 3 orders)" (26 passed, 1 failed). No game file
  changed; no save change; nothing pushed or deployed.


## Cleanup pass (2026-12-15, Hermes/DeepSeek, branch `deepseek/cleanup-1215`)

Refactor / defragment / tidy pass on the latest tree (`main` @ `b171351`). No
gameplay, data, save or balance change.

- `18d9fea` refactor(ui): the red "unaffordable cost part" overlay (polish D4b
  item 4) was copy-pasted in three files; it is one function now:
  `ui_kit.sync_cost_marks(target, line, line_start, parts)` + `ui_kit.COST_RED`.
  `toolbar._mark_cost`, `phone_deck._sync_cost_marks` and
  `research_panel._sync_cost_marks` and their duplicate `COST_RED` consts are
  gone; `research_panel.UI_DIR` (unused) removed. Same child names
  (`CostBad_<id>`), meta (`cost_bad`), colour and positions.
- `e6e4c2e` refactor: dead code swept — `dungeon_view.gd` box-select remnants
  (`_finish_box`, `_boxing`, `_box_start`, `_box_start_screen`, `_box_slop`,
  `CLICK_SLOP`, `CLICK_SLOP_TOUCH`, `_above_map_bottom`), `main.gd` unused
  preloads (`CavesScript`, `DungeonsScript`, `RaidsScript`,
  `MapObjectsScript`) and `ICON_DIR`, `wolf.xp_to_next`, `raids.SIDE_NAMES`,
  `flags_view.TILE`, `editor_panel.WIDTH`. Stale comments fixed (main.gd
  controls line, box-select wording in main/grid_view).
- `fc4355c` docs: 13 old root notes moved to `docs/archive/` (+ a README
  index): `HERMES_BRIEF`, `ORCHESTRATE_LOCAL`, `PACING_0_MEASURE`,
  `PROGRESS_issues`, `RAID_*` (7), `TWO_BARRACKS_BRIEF`, `NIGHT_PROGRESS`.
  `tests/burrow_sim.gd` header path updated. `NIGHT_DONE` kept (the night loop
  script checks for it), `WOLF_CREATURE_PLAN.md` kept (cited by code).
- **Gate** on `fc4355c` (`ck-qa/logs/cleanup-1215-gate`): **115 suites, 9,091
  passed, 0 failed**, SCRIPT_ERROR 0 on all 115, rc 0 — the same totals as the
  baseline (`b171351`, `night-1215-0311c`). Targeted suites before the gate:
  qol 76, research 56, phone_deck 342, phone_deck_states 309, ui_info 50,
  ui_anim 50, dungeon 155, tech_tree 129, scene 38, phone_text 121,
  phone_map_area 32, people_panel 66, shop 65, menu 76, yards 74, armies 73,
  army_flags 51, map_editor_ui 637, wolf_unit 339, raids 45, big_map 123,
  review 46. Stale `user://` saves were parked again before the gate
  (`$TMPDIR/ck_userdata_parked_1215c`, `test_scene` 38/0).
- Left for Jamie: `data/wolf.json` `think_seconds` is never read (the wolf
  thinks every tick; the info text names it); `PROGRESS.md` is 1.0 MB
  (splitting older sections into `docs/archive/` is his call); small duplicates
  left alone (`goal_need` in quests.gd/shop.gd, `food_id` in
  auto_jobs.gd/jobs.gd, the two `small_button` factories).
- Not verified: anything on the web build or a real window (no visual change
  intended; suites only). Nothing pushed, merged or deployed; branch local.
