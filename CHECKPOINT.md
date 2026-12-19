# CHECKPOINT — Corner Kingdoms, 2026-12-19 (Claude local on Jamie's PC; older sections below go back to the cloud, 2026-12-09 to 12-13)

Read this first; it is the state of the world, not a log. The long history is PROGRESS.md.

## First-time-player playtest, Claude and DeepSeek (2026-12-19 afternoon; PROGRESS "Playtest 2026-12-19")

- Two testers played the real web build blind on Green Meadow at x3 (Claude: desktop page and
  screenshots, `docs/playtests/2026-12-19-claude.md`; DeepSeek on Hermes: phone page and the deck's
  text, `docs/playtests/2026-12-19-deepseek.md`).
- **Both found the same blocker (open for Jamie):** the tutorial (Keep, House, Farm) never asks for
  a Storehouse, Farms only deliver to a Storehouse, so a new town starves and empties in about 10
  game minutes; at Pop 0 a town can never recover and nothing says so. With a Storehouse first the
  town thrives (all stock capped by ~37 game minutes, then little to aim for).
- Fixed (tests first): "1 soldier ready" (was "1 soldiers ready"), the desktop People button shows
  the whole word (read "Peopl"). Gate on the merge: 131 suites, 11,390 passed, 0 failed.

## Demolish on a living camp's walls (2026-12-19 12:45, Claude; PROGRESS "Demolish takes down a living camp's walls")

- Jamie: "Yes, allow it" (replaces his earlier "Keep 'Win the camp first'"). Demolish now
  removes a living neutral camp's pieces with **no refund** (not the player's, and the camp
  builds them again: a refund would pay for every rebuild); the camp forgets the piece at
  once (`camps.gd forget_piece`). A won camp's pieces keep the normal refund; the living
  camp's hall and building on camp land are still refused. `cec8d3e`.
- Gate **131 suites, 11,388 passed, 0 failed**, rc 0; all 8 sims x 6 weathers match the
  12-18 baseline; phone run 696 / 0.
- **Live:** game `main` `cec8d3e` pushed; site `main` `d0f6db6`; served pck **2,946,260 B,
  sha256 `cbaee0f007fcd0fbbfebb1746ffc4b1590c5e7d9180427daf4923a4836069640`** = export.
- **Release v0.10.1** (Jamie's yes): https://github.com/Kazuta4545/CornerKingdoms/releases/tag/v0.10.1
  (Latest), built by `tools/make_release.py` (VERSION v0.10.1, `bb43e15`): zip 40,069,111 B,
  sha256 `a470beca4333eea4fa73703890e688f80a8f45f5a9118d837e86a3d6f8aab348` (downloaded back,
  matches); exe and `-- --editor` boot headless clean.

## The Dusk pass is live (2026-12-19, Claude; `PROGRESS-DUSK.md`, `docs/LOOK_RESEARCH.md`)

- **Live:** game `main` `82e9ca9` (merge `320fcda` of `dusk`), pushed. Site `main` `79f7fc2`
  serves it: the **served** `https://corner-kingdoms-site.vercel.app/game/index.pck` is
  **2,946,340 bytes, sha256 `57adf421611452f2cb008bd529591dd5413c7bbd92c8f3aa2d867cc17bead52b`**,
  equal to the local web export (served `index.html` byte-identical too). Site
  `preview/dusk` `c79be7e` holds the same build.
- **Release:** https://github.com/Kazuta4545/CornerKingdoms/releases/tag/v0.10.0 (Latest,
  public). `CornerKingdoms-v0.10.0-windows.zip` 40,069,161 B, sha256
  `e482c23228929cbb5b694316ac458def160ef43424c12ac8b78b6da7d9f260fb` (downloaded back and
  checked): `CornerKingdoms.exe`, `CornerKingdoms.pck`, `Map Editor.bat`, `README.txt`
  (credits Kazuta). Built by `python tools/make_release.py` on `82e9ca9`; the exe and
  `-- --editor` boot headless with no errors.
- **What shipped:** palette D "Cold Hollow" on every sprite and code colour
  (`scripts/dusk_colours.gd`, `tools/check_code_colours.py`); dusk/night with real 2D
  lights (Settings > Graphics > Lights Auto / Full / Simple / Off, auto fallback); torches
  and camp braziers; weather rules (rain, fog, storm, snow on the ice map; small army
  effects) and their look and sounds (`weather_fx.gd`); 2 gothic ruins per map with
  skeleton guards (save version **23**); quiet clumped ground, dither seams, shore foam,
  reflections, tree/rock variety; unit walk / wind-up / smear / hit-stop / dissolve /
  afterimages; town life (hand torches, smoker, crows, pond life, leaves, moths); pixel
  transitions, save badge, inspect ring, HUD that steps aside; the map editor in the
  Windows game.
- **Final checks:** gate on the final tree (`917df4c`; game files identical on `main`):
  **131 suites, 11,350 passed, 0 failed**, rc 0. Sims: all 8 x 6 weathers
  (`--weather=off|natural|rain|fog|storm|snow`) match the 12-18 baseline line for line.
  Night perf at Lights = Full: 1.7-3.8 ms on every map (C wave +0.21..+0.44 ms,
  +0..+8 calls). `tests/phone_portrait.js` on the live build: 4 phones, **694 passed,
  0 failed**, 0 console errors (the test now expects the first start to open the meadow
  tutorial and reads the deck frame's gold2 from the palette).
- **Red on purpose (unchanged):** `north_raid_sim` FAIL; `wolf_sim --job=gather` FAIL
  ("never Frost Warden"). Both Jamie's balance calls.
- **Open for Jamie:** Meadow's camp is in the build band, so it gets braziers but no random
  torches; torches placed in the map editor may stand in the build band. (Demolish on a
  living camp's walls: decided, see the section above.) Plus the older calls below
  (pacing/balance, settlements stage 6, camp supply, the wolf look, per-map camp pinning).
- **Not verified:** a real phone, Firefox, a long hand play, the Vercel preview URL (behind
  Vercel's login).

## Night shift (2026-12-19 08:33, Hermes; PROGRESS "the last three suites that boot main.tscn never read or write the player's settings")

- Gate before any change (`b28da6f`, `ck-qa/logs/night-1219-0821`, Jamie's real
  `settings.cfg` in place): **115 suites, 9,112 passed, 0 failed**, `SCRIPT_ERROR=0` on
  all 115, rc 0.
- Changed (`ddd4a65`, test-only): the three suites that boot `scenes/main.tscn` without
  `test_base.new_main()` now use their own settings files (removed first):
  `test_scene` (`user://test_scene.cfg`), `test_live_production`
  (`user://test_live_production.cfg`) and `test_map_editor_play`
  (`user://test_map_editor_play.cfg`; the editor's Play boots the real game twice). Each
  checks its Main loaded a test settings path and that `SaveGame.path_for` gives the
  test save files, so no suite reads the player's speed / zoom / mode, writes their
  settings, or saves into their `savegame.json` / `autosave.json`. Test-first on the
  old code: 38/2, 16/2, 100/3; after: 40/0, 18/0, 103/0. No existing check changed.
- Gate after (`ddd4a65`, `ck-qa/logs/night-1219-0833`, Jamie's real `settings.cfg` still
  in place): **115 suites, 9,119 passed, 0 failed**, `SCRIPT_ERROR=0` on all 115, rc 0;
  the real file's sha256 (`305cd0b0...`) and mtime (Dec 18 12:16) unchanged, no
  `savegame.json` / `autosave.json` in the user folder. Not pushed, not deployed.
- Every suite now stays off the player's `user://settings.cfg` (`test_base.new_main`
  redirects unset suites; the 12-17 pair and these three set their own paths). Next for
  a night shift: only Jamie's calls remain - pacing/balance pass, settlements stage 6,
  camp supply, the wolf look, per-map camp pinning, and the two red sims
  `north_raid_sim` and `wolf_sim --job=gather`.

## Night shift (2026-12-18 08:41, Hermes; PROGRESS "the Ironjaw march check measures reach to the building, not its origin corner")

- Gate before any change (`f8251a8`, `ck-qa/logs/night-1218-0804`, Jamie's real
  `settings.cfg` speed=3 in place): **115 suites, 9,108 passed, 1 failed**,
  `SCRIPT_ERROR=0` on all 115, rc 1. The one failure: `test_big_map` 122/1,
  `FAIL: it marches on its target (47 px away, came within 41 px)`.
- Cause: the Ironjaw party's side band is 6 tiles outside the built bounds and the
  sides/spawn tiles are random, so an orc can climb out 2-3 tiles from a House at the
  edge and hit it at once; the check measured distance to the building's origin
  corner (a 2x2 House's nearest tile centre is 11 px from it), so 41 -> 11 px closed
  only 30 of the 32 px demanded. Reproduced with a probe (1 in 80 runs; captured:
  orc, house 2x2 at (-44,-36), 40.8 -> 11.3 px).
- Changed (`e4349e7`, test-only, `tests/test_big_map.gd`): the march check now uses
  `Army.building_distance` to the footprint and passes when within the raider's
  building reach (24 px for an orc), closed 32 px, or the target fell; new
  deterministic fixture (a fresh 2x2 House with an orc set down 33.9 px from its
  corner: walks in, hits it, HP 40 -> 36). 123 -> 126 checks. One existing check
  changed on purpose; none deleted or weakened. Frozen-march mutation turns all 3 red.
- Gate after (`e4349e7`, `ck-qa/logs/night-1218-0841`): **115 suites, 9,112 passed,
  0 failed**, `SCRIPT_ERROR=0` on all 115, rc 0; `test_big_map` 126/0; Jamie's
  `settings.cfg` sha256/mtime unchanged. Not pushed, not deployed.
- Sims rerun (numbers only, nothing retuned): `north_raid_sim` **FAIL** (buildings
  10 -> 7, 4 raids, 14 raiders killed, 4 of 6 soldiers lost); `wolf_sim` default 5/0
  (with the wolf 72 raiders, 66 killed by it, 1 House lost at 21:37; without it the
  town is wiped by 6:42); `--job=build` 2/0, `--job=hunt` 2/0 (Night Pelt 11.0 min),
  `--job=free` 1/0, **`--job=gather` 1/1 FAIL "it became a Frost Warden (never)"**
  (end=grey, spirit -23.7); `map_sim` PASS x3, `balance_sim` PASS, `--village` PASS,
  `raid_sim` PASS, `impress_sim` PASS (6:36), `grow_sim` PASS.
- Next for a night shift: give `test_scene` and `test_live_production` a test
  settings path too (the last two suites reading the real `user://settings.cfg`);
  after that only Jamie's calls remain (pacing/balance pass, settlements stage 6,
  camp supply, the wolf look, per-map camp pinning, and the two red sims above).

## Night shift (2026-12-17 09:35, Hermes; PROGRESS "suites never read or write the player's real user://settings.cfg")

- Gate before any change (`cea4897`, `night-1217-0936`, Jamie's real `settings.cfg` parked):
  **115 suites, 9,105 passed, 0 failed**, `SCRIPT_ERROR=0` on all 115, rc 0. That gate's own
  run left a fresh `user://settings.cfg` (speed=1, hints keep/farm) in the user data folder:
  the no-path suites wrote the player's file (`test_carriers` was the writer seen).
- Changed (`1c8f2c7`, test-only): `test_base.new_main()` moves a suite that has not set
  `SettingsStore.default_path` to a clean `user://test_settings.cfg` (deleted once per
  suite); `test_ui_anim` (`user://test_ui_anim.cfg`) and `test_hud_fade`
  (`user://test_hud_fade.cfg`) use their own files. New checks (test-first: 42/10, 24/1,
  165/1 on the old code): the main/suite settings path is not `user://settings.cfg` and,
  in `test_ui_anim`, game speed is x1 whatever the player's file says. No existing check
  changed; counts 9,105 -> 9,109 (ui_anim 50->52, hud_fade 24->25, carriers 165->166).
- Gate after (`1c8f2c7`, `ck-qa/logs/night-1217-0948b`) run with Jamie's real speed=3
  `settings.cfg` LEFT IN PLACE on purpose: **115 suites, 9,109 passed, 0 failed**,
  `SCRIPT_ERROR=0` on all 115, rc 0; the file's sha256/mtime unchanged. Not pushed, not
  deployed. Still reading (not writing) the real file: `test_scene` and
  `test_live_production` instantiate `main.tscn` directly; neither changed it.
- Next for a night shift: rerun the sims after the 2026-12-15 raider targeting change and
  report the numbers without retuning (`north_raid_sim` FAILs buildings 10 -> 7, `wolf_sim`
  not rerun); then only Jamie's calls (pacing/balance, settlements stage 6, camp supply,
  wolf look, per-map camp pinning) remain.

## Night shift (2026-12-16 08:33, Hermes; PROGRESS "a carrier whose producer is demolished mid-walk finishes the delivery")

- Gate before any change (`0f3df27`, `night-1216-0833`): **115 suites, 9,083 passed, 8 failed**,
  all 8 in `test_ui_anim` (50/0 when clean, 42/8 with the file): the real `user://settings.cfg` held `speed=3`
  (a play session's file), so `Engine.time_scale = 3` slowed the suite's manual
  `_process(0.05)` checks by a third. Clean, `test_ui_anim` is 50/0. No code fix needed.
- Changed (`a5995fb`): a producer demolished while its carrier walks with a load: the
  carrier keeps the load, delivers it to the depot and then goes; an idle/empty/blocked
  carrier goes with the building. `scripts/carriers.gd` (`orphan` flag, `_keep_orphan`,
  `_turn_around` done, `tick` purge, save/load orphan with `item`/`res`; save stays 21).
  `tests/test_carriers.gd` new `test_producer_removed_mid_walk()` (14 checks, 151 -> 165);
  test-first: 5 failed on the old code. No existing check changed.
- Gate after (`a5995fb`, `night-1216-0848b`): **115 suites, 9,105 passed, 0 failed**,
  `SCRIPT_ERROR=0` on all 115, rc 0. Not pushed, not deployed.
- Watch out: `user://settings.cfg` with `speed=3` breaks `test_ui_anim` (park it before a
  gate and check no `CornerKingdoms.exe` is running); an `autosave.json` from 08:38:36 was
  removed with the stale test files, `settings.cfg` restored.
- Next for a night shift: item 2 below (rerun the sims after the raider targeting change),
  or isolating the suites that write the real `user://settings.cfg` (`test_ui_anim`,
  `test_hud_fade`) behind a test path.

## Night shift (2026-12-15 03:00-03:20, Hermes; PROGRESS "manning the wall timed as the median of three orders")

- Gate before and after tonight's one change: **115 suites, 9,087 passed, 0 failed**
  (`night-1215-0301b`) then **115 suites, 9,091 passed, 0 failed** (`night-1215-0311c`),
  `SCRIPT_ERROR=0` on all 115, rc 0 (tree `1d95482` -> `a01a647`). The stale `user://`
  `savegame.json` / `autosave.json` / `settings.cfg` were parked (moved to
  `$TMPDIR/ck_userdata_parked_1215/`), not restored; `test_scene` is 38/0 with them gone.
- Changed (test-only, `a01a647`): `test_army_group_route` "manning the wall takes N ms
  (under 60)" is now the **median of three orders**, each order checked to give all 8
  archers their own section (23 -> 27 checks). The fastest of three was tried and rejected:
  a 4x slower search passed it at 58.9 ms; the median of that mutant is 70.6 ms and fails.
  No game file changed; nothing pushed or deployed.
- Next for a night shift: item 1 below (the carrier's load when its producer is demolished).

## 2026-12-15 00:50 — `night-1214` merged, pushed and deployed (Hermes, on Jamie's "Ship push merge deploy")

- `main` = `f2b83df` (fast-forward of `night-1214`, formerly behind `e208639`), pushed.
- Live web build: game `f2b83df`, pck **1,895,424 B**, sha `49236F39B6EC7456`, served bytes
  matched after Vercel reported success. Carries: raiders pick the nearest player building
  (walls excluded, Keep only when nearest/last) and leave neutral camps and enemy
  settlements alone; Watchtower needs no research; first-ever start skips the start screen
  into the meadow tutorial; wolf levels (save v21) + tree felled in one go; biome night
  ambience.
- Gate on the merged tree: **115 suites, 9,081 passed, 6 failed**. All six were
  `test_scene` and **none a code bug**: stale `savegame.json` / `autosave.json` /
  `settings.cfg` in the shared `user://` folder (`%APPDATA%\Godot\app_userdata\Corner
  Kingdoms`) flipped the new first-start behaviour. Park those three files and `test_scene`
  is **38/0**. **Rule: park them before a gate on this machine.**
- Still unverified: `north_raid_sim` FAILs under the new targeting (buildings 10 -> 7;
  open question for Jamie), `wolf_sim` default/job runs not rerun, and the after-gate
  simulation batch wrote an empty `summary.txt`.
- Claude (game-dev profile) hit its weekly limit at 00:41; resets **2026-12-17 15:00 UK**.

## Night shift (2026-12-14 03:00-03:35, Hermes; PROGRESS "Carriers' pace pinned")

- Gate before and after tonight's one change, same tree: **102 suites, 8,261 passed, 0 failed**
  (`night-1214-0300`) then **102 suites, 8,277 passed, 0 failed** (`night-1214-0312b`), no
  `SCRIPT ERROR`, rc 0. `test_carriers` 135 -> 151 is the only line that moved.
- Changed (test-only, `2e892d5`): a carrier's round trip had no absolute check, so it is
  pinned now — drops in 5 minutes and the gap between them at a 4 / 12 / 22-tile route
  (29 / 13 / 7, 10.0 / 22.1 / 39.9 s, within 3%), a round trip's walk, the walking half at
  18 px/s, and the gap = walk + load + drop where the trip outlasts the farm's fill. Probe:
  `tests/probe_carry_pace.gd`. Teeth by mutation (`WALK_SPEED` 9, `LOAD_SECONDS` 3.0).
  No game file changed; no save change; nothing pushed, nothing deployed.
- Next for a night shift: the wall-clock check below (item 1). Everything else on the list
  waits on Jamie.

## Where things stand (2026-12-13 14:10, end of Jamie's 13:08-14:53 away window)

- `main` = origin = `b31b065`, gate **102 suites, 8,261 passed, 0 failed** (on `e6b7b59`; later
  commits are docs). Live = game `e6b7b59`, pck 1,802,976 B, served hash matched.
- Done today and live: pacing (sims to the leftmost cave, Noticed at 48), map editor stages 3-6,
  **full screen stages 1-4** (Esc > Settings > Window, F11). Nothing is running; no Hermes job open.
- Waiting on Jamie: play full screen on the desktop and the web (never seen in a real full
  screen); settlements stage 6 (a balance pass); the open map-editor calls; Question 5 (install
  Playwright, ~150 MB, for web frame time). Older open items: PROGRESS "Questions for Jamie".
- Left alone (Jamie's call to delete): worktrees `ck_full2-4`, `ck_review8-10` and earlier ones
  from today, all merged; the backup branch `night-pre-rebase-1213`.

## Orchestration run (2026-12-13, Claude local; PROGRESS "Orchestration (2026-12-13, Claude local)")

Claude on Jamie's PC routed work to Hermes (DeepSeek `deepseek-flash`) and a local model,
reviewed it, gated it and landed it. Landed on `main` in one push (gate below):
- **The night shift's local commits**, rebased onto origin/main with Jamie's OK: the sfx
  busy-voice flake fix and the builder's pace pin (`test_builders` Part 13), plus a fix so
  the pace rig reads its one crew member (the builder is a crew since ALIVE stage 2).
- **Settlements stage 5** (Hermes, `settlements-5`): a won camp's walls and supply become
  ordinary player buildings (demolish with the normal refund; a loss reads "X destroyed!");
  an overrun camp's pieces are removed; a wolf-won camp counts as won and the wolf stops
  hunting it. `scripts/camps.gd` only; `test_neutral_camps` 58 -> 98 checks. No save bump.
- **Map editor stage 2** (Hermes, `map-editor-2`): `godot --path . res://scenes/map_editor.tscn`
  opens a window drawing a map with the game's tiles, New / Open / Save / Save as, zoom
  1x-3x, pan, grid, hover tile. New suite `test_map_editor_ui` (104 checks). Not in the game.
- Workers and launch commands, the local model's calibration (summaries only) and the job
  table: PROGRESS.
- **Gate** on `aa75a5a`: **98 suites, 7,111 passed, 0 failed**, no `SCRIPT ERROR`, rc 0
  (`ck-qa/logs/orch-1213-review`).
- **Live web build** (2026-12-13): game `aa75a5a`, pck **1,743,620 B**, sha256
  `9bdcbcd811623a4e695629049198fba236a115920aefb05254168a7cdbc88701`, site `429385e`; the
  **served** file matched size and sha256. Not played in a browser.
- **Pacing** (Jamie: "Yes, leftmost cave"): the sims' first army goes to the leftmost cave
  (`cdb667f`). `map_sim` (all 3 maps), `balance_sim` and `balance_sim --village` pass;
  `impress_sim` reaches its first level at 4:54, 6 s before its 5:00-8:00 window. Gate on
  `cdb667f`: 98 suites, 7,111 passed, 0 failed (`ck-qa/logs/orch-1213-pacing`).
- **Map editor stage 3** (Hermes, `map-editor-3`, 5 commits `7910801`..`481c80d`): painting.
  `test_map_editor_ui` 104 -> 267 checks, `test_map_doc` 123 -> 159. Not in the game.
- Gate on `4f094e2` (stage 3 merged): **98 suites, 7,310 passed, 0 failed**
  (`ck-qa/logs/orch-1213-review2`). Pushed.
- **A slower opening** (Jamie: "Slow the opening"): `data/impress.json` Noticed `at` 45 -> 48.
  `impress_sim` first level 6:36 (was 4:54; window 5:00-8:00); `map_sim` (3 maps),
  `balance_sim` and `--village` pass: **every pacing sim is green on the 48 x 64 maps.**
- Captured camp pieces keep the normal half refund (Jamie, 2026-12-13). No question for
  Jamie is open from this run.
- **Live build** (2026-12-13): game `d67dd4d`, `index.pck` 1,753,716 B, sha256
  `2128a4d177b9349c4a0d3011b6ca1c2c3883b315ae8fcf2a0cfe7a04987acb1c`, site `7251468`; the
  **served** file matched.
- **Map editor stage 4** (Hermes, `map-editor-4`, `b0ba58b`..`39d050e`, merge `f227d16`): the
  inspector on the right (map fields, cave numbers, objects, problems that jump to their
  tile). `test_map_editor_ui` 267 -> 496, `test_map_doc` 159 -> 199. Gate: **98 suites,
  7,579 passed, 0 failed** (`ck-qa/logs/orch-1213-review4`). Not in the game, no deploy.
- **Map editor stage 5** (Hermes, `map-editor-5`, `3b5d38e`..`20df691`, merge `9ab8206`): Play
  (the real game on the saved map), Add to New game list (`maps.json` byte for byte),
  `tools/edit_maps.bat` / `.sh`, a README section; MapCatalog reads `dir` / `index` vars
  (default = the old consts) and has `forget()`. New suite `test_map_editor_play`. Gate:
  **99 suites, 7,679 passed, 0 failed** (`ck-qa/logs/orch-1213-review5`). No gameplay change,
  no deploy (the live pck predates the MapCatalog refactor, which changes no behaviour).
- **Map editor stage 6, the last** (Hermes, `map-editor-6`, `0f68b80`..`b2d46f0`, + my `b109a21`,
  merge `87fab4d`): resizable window (min 960 x 720), ask once before saving over a shipped map,
  discard prompt, wrapped problems, a cave's dungeon name follows its dungeon unless typed,
  Ctrl+S / Ctrl+Shift+S / Ctrl+N / Ctrl+O / F5, minimap, fresh screenshots, the plan's "Done
  when" end to end. `greycrag_pass.json` re-saved through MapDoc (same values and key order) so
  every map file round-trips byte for byte. Gate: **99 suites, 7,928 passed, 0 failed**
  (`ck-qa/logs/orch-1213-review6`). No gameplay change, no deploy. **The map editor is done.**
- Next: **full screen** (`docs/FULLSCREEN_PLAN.md`, Jamie 2026-12-13: more of the map, web and
  desktop, Corner / Window / Full screen, ~360 px tall, Settings + F11), stage 1 first;
  settlements stage 6.
- **Full screen stage 1** (Hermes, `fullscreen-1`, `a9cc2b6`..`d89e17d`, merge `4814452`):
  `WindowMode` (the canvas and pixel size per mode and screen), `main.apply_canvas(size)` (the
  map area follows), the camera centres a world smaller than the view. Not reachable by a
  player yet. One visible change in today's game: a dungeon (384 x 320 px) at the 0.5 zoom is
  now centred instead of pinned top-left. Gate: **100 suites, 7,972 passed, 0 failed**
  (`ck-qa/logs/orch-1213-review7`). Next: full screen stage 2 (the UI follows the canvas).
- **Live build** (2026-12-13): game `f4570b0`, `index.pck` **1,790,276 B**, sha256
  `1b3f922da39a7fe8502996c5962ec09e2e72f42dc301d119ff20cff169b0a780`, site `fd3e051`; the
  **served** file matched size and sha256. Not played in a browser.
- **Full screen stage 2** (Hermes, `fullscreen-2`, `a1a235b`..`1b7140b`, merge `c2a838f`): every bar,
  panel, popup and overlay follows the canvas (`main.canvas_changed` / `canvas_size()`; the HUD,
  Research / People / Den panels, achievement toast, tutorial banner and desire panel re-place
  themselves; the rest were already anchored). At 256 x 256 every position is today's. Gate:
  **101 suites, 8,155 passed, 0 failed** (`ck-qa/logs/orch-1213-review8`). No deploy (nothing a
  player sees changed). Next: stage 3 (frame time on a big canvas).
- **Full screen stage 3** (Hermes, `fullscreen-3`, `5c99fd2`..`5732929`, merge `0635898`): measured,
  nothing to fix. `alive_perf.gd --canvas=WxH --zoom=Z` (real window, GTX 1050 Ti, trees + 60-building
  town + ambience + Den, 3 interleaved runs): 256 x 256 ~2.0 ms, 640 x 360 1.02-1.04 x that, 960 x 540
  ~2.0 ms (budget 1.6 x and 16.7 ms); draw calls flat at 146-147 (ground and trees are per-chunk and
  culled). My own runs: 1.889 vs 2.013 ms. Web not measured (no Playwright here: Question 5). Gate:
  **101 suites, 8,155 passed, 0 failed** (`ck-qa/logs/orch-1213-review9`). Next: stage 4, the switch.
- **Full screen stage 4, the switch** (Hermes, `fullscreen-4`, `534a0de`..`91f97b3`, merge `e6b7b59`):
  Esc > Settings > **Window** = Corner / Window / Full screen (desktop), Normal / Full screen (web);
  Reset only in Corner; **Size** = today's window scale in Corner, the pixel size (Auto 640 x 360,
  x1, x2 ...) elsewhere (hidden on the web, as before); **F11** toggles Full screen and back to the
  mode it came from; `settings.cfg [display] mode / pixel / window_rect` (missing = Corner, so old
  files are today's game). `WindowSwitch` does every change through one adapter (a recording fake in
  `test_window_switch`, 61 checks). Gate: **102 suites, 8,261 passed, 0 failed**
  (`ck-qa/logs/orch-1213-review10`). **The full screen plan is complete.**
- **Live build** (2026-12-13 14:07): game `e6b7b59`, `index.pck` **1,802,976 B**, sha256
  `b58d53298e27b6d9b3ff4a10e4c1674d7e8cd11a7aa9d0690e4368c5e9f3e8a5`, site `bc65fd1`; the **served**
  file matched size and sha256. Not played in a browser; a real full screen, the browser's full
  screen and a hand resize were never seen (Jamie plays it).

## Wolf jobs and forms (2026-12-13, Claude, cloud; branch `claude/laughing-cray-jww3pf`)

Jamie's brief: the great wolf takes jobs from its Den and grows into what it is used for.
Design: `WOLF_CREATURE_PLAN.md` section 10; history and numbers: PROGRESS "Wolf jobs and
forms" (one entry per step). Pushed to the branch and to `main`, and live.

- **Jobs.** Tap the Den (desktop and phone): Free (default, today's will), Gather (hauls
  only), Help build (carries materials from the store to sites within 30 tiles of the Den
  and builds there), Hunt (the nearest unwon camp: hostile, guards fought, buildings
  wrecked; with no camp left, raiders within 28 tiles of the Den). Nothing to do: free
  will, and back to the job when work appears. The panel shows the four jobs (the chosen
  one gold), the form, which way it leans and what it is doing. No toolbar button: the
  phone bar is still one page.
- **Who it may hit** (`wolf.gd may_hit`): enemies always; a camp's guards and buildings
  only on Hunt, only that camp, only while it is not won; never the player's side.
  camps.gd counts the wolf as an intruder only for the camp it hunts.
- **Spirit** -100 (dark) .. +100 (light), drift 1/min toward 0. Light: hauling, carrying to
  sites, building, watering, Raise. Dark: damage to foes, kills, wrecking. Frost Warden at
  +60 (leaves at +35), Night Pelt at -60 (leaves at -35). The change: a howl and a dust
  puff, nothing flashes. Looks: Grey Elder = A, Frost Warden = C (`wolf_frost_*`), Night
  Pelt = B (`wolf_night_*`), from `tools/make_sprites.py`.
- **Forms.** Frost Warden: loads, work and building +25%; waters a Farm near the Den after
  a haul (+25% for 90 s); **Raise** finishes the site it builds in one go, paying what is
  missing (every 150 s). Night Pelt: bite +25%, life steal 25%; **Dread**: with 2+ foes
  within 2.5 tiles, 2 damage to each every 1 s for 6 s (every 30 s). Numbers in
  `data/wolf.json`.
- **Save version 19** (job, spirit, form, timers, watered Farms). A version 18 save loads
  a Grey Elder, spirit 0, job Free.
- **Pace** (`tests/wolf_sim.gd -- --map= --job=`; minutes after the wolf comes at 3:08):
  Gather 9.7-11.9, Help build 8.8-11.5, Hunt 13.0-16.6, on all three maps; no hit on the
  player's buildings in any run.
- **Frame time** (`alive_perf --den=1 --trees=1`, xvfb, software GL): before 5.075 ms
  (6 runs); grey 5.132 (+0.06); Frost Warden watering 5.220 (+0.15, 3 runs); Night Pelt
  Dread 5.075 (+0.00, 3 runs).
- **Gate** on `28fbe69`: **97 suites, 6,938 passed, 0 failed**, every rc 0, no `SCRIPT ERROR`
  (`test_wolf_unit` 338/0; `test_army_group_route` 23/0 this time).
- **Live web build** (2026-12-13): game `28fbe69` (`main`), pck **1,729,728 B**, sha256
  `d3e84d1b00887f959cf226c8d5ac79174451e2654801f5e3973c4e29e9c6019e`, site `2151934`; the
  **served** file matched size and sha256. Headless Chromium: /play loads, a game starts and
  runs 30 s, 0 console errors (the wolf itself was not reached in the browser: it comes 3 min
  after a Keep).
- **Jamie's answers (2026-12-13): all as built.** A camp whose last guard the wolf kills
  counts as won (reward and Camp Hall, today's rule; settlements stage 5 builds on it); Hunt
  hunts raiders once its camp is gone; watering is the Frost Warden's perk and Raise its
  power; a Hunt from the start wrecking nothing (the camp falls before it builds) is fine.

## ALIVE pass (2026-12-12, Claude, cloud; branch `claude/corner-kingdoms-alive-0vt3jp`)

Jamie's brief: make the game feel alive like a calm idle game, and add the wolf. The plan,
the stage table and the decisions are in `docs/ALIVE_PLAN.md`; each stage has a PROGRESS
section ("ALIVE stage N"). Stages 0-7 are done, pushed to `main` and the branch, and live.

- The last game commit on `main` is `2dff979` (Jamie's answers; the docs commits after it
  change no game file). Stage 7 ended at `df06e74` (gate 97 / 6,733 / 1: the wall-clock check
  in `test_army_group_route`, the same timing as on stage 6).
- Web build after the ALIVE pass (2026-12-13, Jamie's answers; replaced by the wolf jobs build above): game `2dff979`, pck **1,684,416 B**, sha256
  `58121b5dd741bfe03154e326360c8b5f3111bf4d732659467028972fdce443d4`, site `049262e`; the
  **served** file matched size and sha256. Gate on `2dff979`: **97 suites, 6,737 passed,
  0 failed**, no `SCRIPT ERROR`.
- What the stages added:
  - Builders the player sets (stage 2); sites that rise from the ground with a dust puff (3);
    a morning breeze, swaying trees and living floors per biome (4); one small loop per
    building type (5); rock ridges and outcrops on the three maps, and walls that run into
    the rock (6).
  - **The great wolf** (7, `WOLF_CREATURE_PLAN.md`): 180 s after the Keep it digs a Wolf Den
    beside the town (no build button: the phone bar is one full page), then fights raiders,
    hauls Wood and Stone and roams near the Den. HP 20 with a hide of 0.25. Save version 18.
  - Every ambience effect is behind the one "Ambience" toggle, off in `-s` scripts, frozen by
    `animate = false`, culled off screen; numbers in `data/ambience.json`. Each visual stage
    (3-7) was measured with `tests/alive_perf.gd` (under xvfb on a software renderer; on-vs-off is the
    number that counts) and stayed within about +0.2 ms.
- **Switches for tests.** `TreesScript.forced`, `Village.forced` and `WolfScript.forced`:
  -1 the real rule (on only in the real game, where the main loop has no script), 0 off,
  1 on. A suite or sim that wants trees, village mode or the wolf turns it on and back to -1.
- **Jamie's answers (2026-12-13), applied:** a third of the trees (`tiles_per_tree` 90 in
  `data/trees.json`, was 30), the wolf digs its own Den (as built), hide **0.4** (was 0.25).
  With fewer trees the camps moved again in the real game: Meadow's Hollin Cross now stands
  at (14, 51), in the build area about 15 tiles south-west of the start (the same spot the
  suites, which run without trees, always had); Glacier's Wrenfield at (16, 23) and
  Ashfall's Wrenfield at (18, 18) sit mid-map on the raiders' road
  (`screenshots/alive_s9_camps_<map>.png`: before stage 6, stage 6, now).
- **Still waiting on Jamie:** which wolf look (A is in; the sheet was sent again), and
  whether the camps keep their seeded spots or each map pins its camp.

## Cloud catch-up (2026-12-12, Claude, branch `claude/catchup-nb53s3`)

Re-verified from a cloud container (Godot 4.7.2 Linux, fresh `--import`):
- `main` = `808db60` = `origin/main`. Full gate on it: **91 suites, 6,273 passed, 0 failed**,
  every rc 0, no `SCRIPT ERROR` (the count below). Run suites **one at a time**: they all
  save to `user://test_savegame.json`, so `test_save_v2` goes red (33/4 + a SCRIPT ERROR)
  when another suite writes that file mid-run; alone it is 42/0, 3 runs out of 3.
- The served `/game/index.pck` is 1,557,024 B, sha256 `a9056665416a80d9...`, the same file
  as the site repo's `public/game/index.pck` (game `6e1aee9`).
- On the branch, not on `main` yet: `4f3b7bc` (the four C2 `.uid` files the import makes)
  and `35934e2` (four sims join the fixture shift, below). If a local checkout already has
  untracked copies of those four `.uid` files, delete them before pulling.
- **The sims were mostly not red for pacing.** See "The sims after the taller map" below:
  only the first-cave fight is a real balance result.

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

**Gate state (2026-12-13 08:07, night shift, on `b3130f3`): 91 suites, 6,299 passed,
0 failed, every rc 0, no `SCRIPT ERROR`** (`ck-qa/logs/night-1213-0807b`). Before tonight's
change (main `8183001`, `night-1213-0759`): the same 91 suites, 6,274 passed, 0 failed --
`test_builders` is the only line that differs (118 -> 143 checks, Part 13, the builder's pace).
Before it (2026-12-09, after C2 and D1 were merged): the same 0 failed on `6e1aee9`.
Before a gate in a fresh checkout — or after new art lands — run `--headless --path . --import` first: a stale import
cache (`zombie_0.png` .ctex missing) once failed `test_map_shape`'s "loads with no SCRIPT
ERROR" check on a tree that was fine. Merged 2026-12-11: `construction-c2` (builders carry and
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
| web game commit | site `48c509d`, game `469f184` |
| web pck | **1,892,624 B** sha256 `a5b59cb061e6a3c18ebe2974a3ce22867c32093f83112f65e0b45e7c134a31ad` (served hash verified) |
| Vercel | success; `/play` boots (real browser, starts into the meadow tutorial) |
| Windows exe | **111,161,120 B** sha256 `5deed59d0a73d4f1ab12ca9b5ea9cb9c2e4a3948d5da3f79cfec67c992f4affe`, headless smoke rc 0 |
| Windows zip | **39,224,169 B** sha256 `39d26bf90290839fc250c7203514433fa30e32513e10601816a562fa19f0a6fb` (GitHub raw served hash verified) |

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

Full gate (all `tests/test_*.gd` except `test_base`; **91 suites** since the `construction-c2`
and `daynight-d1` merges) is the only truth. Baseline before the tall-map fixture repair:
**87 suites, 44 red** (`4682 passed, 668 failed`) — all fixture coordinates, none a game bug.
After it: **87 suites, 5608 passed, 0 failed, no `SCRIPT ERROR`, every rc 0**
(`ck-qa/logs/final-1209b/`).
`ck-qa/logs/` keeps every run's `summary.txt` (one line per suite: `name|rc|N passed, M failed|SCRIPT_ERROR=n`).

### The sims after the taller map (re-measured 2026-12-12, after `35934e2`)

The 12-09 list called five sims red "for pacing". Re-run on `main` + `35934e2`:

| sim | 12-09 | now | why |
|---|---|---|---|
| `raid_sim` | FAIL | **PASS** | E2's quicker skeletons already fixed it (PROGRESS, "Sims" of E2). Its `keep_c` was still the 48x40 one, so the defence fired ~20 tiles north of the Keep; with it moved the House drops to 10/40 (30 HP), was 32/40 |
| `balance_sim` | FAIL | **PASS** | fixture: the Keep at (22,18) is "Too close to a cave", nothing was built. Moved +20 rows: Rootdeep Den cleared 5:29, 4 of 6 lost (survivors 1/13, 3/13) |
| `balance_sim --village` | - | FAIL | **balance**: army of 6 ready 2:45, wiped at Rootdeep Den 3:43 |
| `impress_sim` | FAIL | FAIL | was the same dead fixture; now **balance**: first level at 10:02 (want 5:00-8:00) because the cave is not cleared, so its impress bonus never comes (bonus 3.3, was 18.5 on 48x40) |
| `grow_sim` | FAIL | **PASS** | every land row already passed; only the final `168x140` literal was old. 168x164 now, as in `test_map_grow` |
| `map_sim` | FAIL | FAIL | **balance**: meadow and ashfall lose all 6; glacier passes |
| `north_raid_sim`, `dungeon_sim` | PASS | PASS | |

**The one real pacing finding: the first cave got harder, not farther.** On 48x40 the cave
nearest the start was Mossy Hollow (2 waves, [3,4]); `balance_sim --village` and
`impress_sim` cleared it with 0 lost (checked on `2fdcf67`, the last 48x40 commit:
cleared 3:15, `impress_sim` PASS at 5:39). On 48x64 the cave straight north of `[24,40]` is
the nearest, and on two maps that is a 3-wave cave:

- meadow: Rootdeep Den [3,4,5] 35.1 tiles, Ember Pit [4,5,5] 38.6, Mossy Hollow [3,4] 40.2
- glacier_teeth: Fang Hollow [3,4] 38.5, Berg Den [4,4,5] 38.5 (passes: the 2-wave cave ties)
- ashfall_caldera (before `af99a67`): Smoke Vent [3,4,5] 37.3, Slag Pit [4,4,5] 37.4,
  Cinder Mouth [4,5,5] 40.7, Magma Hollow [3,4] 41.6

`map_sim` passes exactly where the nearest cave has 2 waves.

**Jamie's rule (2026-12-12): caves get harder left to right** — the leftmost the easiest,
the rightmost the hardest (`test_maps` checks it: enemies over all waves, strictly rising by
tile x). Meadow (7, 12, 14) and Glacier (7, 13) already did; Ashfall was 14, 12, 13, 7, so
`af99a67` swapped Cinder Mouth and Magma Hollow (each keeps its waves, reward and dungeon):
now Magma Hollow [5,4] 7, Smoke Vent 12, Slag Pit 13, Cinder Mouth [43,3] 14. Live in the
web build (game `af99a67`). The sims still walk to the **nearest** cave, the 3-wave middle
one on meadow and ashfall, so they stay red; whether they should go to the leftmost
(easiest) cave instead is the open question for Jamie. Do not loosen them without his word. Also noted, older than the taller map: `impress_sim`'s 5th and 6th
"later" buildings (House, Manor) never fit ("Outside influence", one cell 0.5 tiles out),
on `2fdcf67` too. `tests/grow_shot.gd` still checks the old 168 x 140 (not run here).

## Next, in order (updated 2026-12-19 by the night shift)

A night shift can take these without asking Jamie: none left for now - run the gate,
fix only a real red check, report. Every suite now stays off the player's
`user://settings.cfg` (`test_base.new_main` redirects unset suites; `test_ui_anim`,
`test_hud_fade`, `test_scene`, `test_live_production` and `test_map_editor_play` set
their own paths). The 12-18 sim numbers stand (no game code changed since).

These need Jamie's word or his eyes:

0. **The pacing pass**: the caves get harder left to right. The sims send the first army to
   the leftmost (easiest) cave (`cdb667f`) and `map_sim`, `balance_sim` (both ways) and
   `impress_sim` pass at Noticed 48. Next is tuning with them as the measure: ease in early,
   overwhelm late. `tools/make_maps.py` is the old 48 x 40 writer for 20 maps: running it
   would overwrite the 48 x 64 maps (the JSON in `data/maps/` is the source now).
1. **Settlements stage 6** (tuning + an ashfall pacing hook; `docs/SETTLEMENTS_PLAN.md` has
   the table and the rules). Stage 5 is done and live.
2. The camp's farm/woodcutter/quarry are still **scenery** (a camp has no villagers or
   economy). Decide whether supply should feed the clan (more party, faster builds) or stay
   decorative.
3. **The two open ALIVE questions**: the wolf's look is `WOLF_LOOK` in `tools/make_sprites.py`
   (then a re-run and `sprite_hashes.json`); pinning a camp per map would be a small feature
   (a `camp_at` in `data/maps/<map>.json` that `camps.place_all` tries first), and the suites'
   camp spots would move with it.
4. A real full screen, a hand resize and the web build in a browser (Jamie plays it; never
   seen here). Question 5 (install Playwright, ~150 MB) is still his call for web frame time.

Done and off the list (history in PROGRESS): the suites' settings isolation (2026-12-17
`1c8f2c7` for `new_main` suites + the 12-17 pair, 2026-12-19 `ddd4a65` for `test_scene`,
`test_live_production` and `test_map_editor_play`), the 12-18 sim rerun (numbers only),
the builder's pace (2026-12-13, `b3130f3`), the
carrier's pace (2026-12-14, `2e892d5`), the wall-clock check in `test_army_group_route`
(2026-12-15, `a01a647`, median of three orders), the carrier's load when its producer is
demolished mid-walk (2026-12-16, `a5995fb`, finishes the delivery then goes), the `test_sfx`
busy-voice flake (2026-12-12, `200eb07`, counted in the same frame as the fill), the full
screen plan (stages 1-4, `e6b7b59`) and the map editor (stages 1-6, `87fab4d`).

## Standing rules (unchanged)

- Write the failing check first; the runtime data comes from the real JSON (`data/maps/*.json`,
  `biomes.json`, `dungeons.json`, `objects.json`), never a test-only shortcut.
- Never claim a deploy is live without matching the served file's size **and** sha256 to the export.
- A suite printing "0 failed" can still be red: check for `SCRIPT ERROR` too.
- `build/CornerKingdoms.exe` is gitignored; the zip in `build/` is tracked and is what the download
  link serves (`.../raw/main/build/CornerKingdoms_win64.zip`).
