# CHECKPOINT: Raids + biomes chat (2026-11-30)

## Goal
Corner Kingdoms gets building HP + regen, revenge raids from failed dungeon runs, 20 biome maps with map objects, a movable window, a Research building with 6 techs, a map picker and save v2. Full brief: Jamie's prompt; decisions + progress in PROGRESS.md "Raids + biomes chat".

## Done (worktree branch claude/corner-kingdoms-features-f6e38e, all committed, nothing pushed)
- Step 1-2: baseline + review list (PROGRESS.md).
- Step 3 maps: scripts/map_catalog.gd, data/maps/*.json, data/biomes.json, scripts/main.gd, caves.gd, dungeons.gd, dungeon.gd
- Step 4 window move: scripts/window_drag.gd, window_sizer.gd, settings_store.gd, toolbar.gd, pause_menu.gd; tests/test_window.gd, window_move_check.gd, window_drag_driver.ps1
- Step 5 building HP: scripts/building_hp.gd, grid_model.gd (remove_at extra), grid_view.gd, impacts.gd, sfx.gd, tools/make_sfx.py; tests/test_building_hp.gd
- Step 6 raids: scripts/raids.gd, army.gd (raider code), data/raids.json; tests/test_raids.gd, raid_sim.gd
- Step 7-9 art/objects/maps: tools/make_sprites.py, tools/make_maps.py, scripts/map_objects.gd, terrain_view.gd, minimap.gd, data/objects.json; tests/test_maps.gd, map_sim.gd
- Step 10 research: scripts/research.gd, research_panel.gd, data/techs.json, economy.gd, barracks.gd; tests/test_research.gd
- Step 11 picker + save v2: save_game.gd, pause_menu.gd, map_catalog.gd; tests/test_save_v2.gd

## Next
1. Step 12: full suite run (scratchpad run_suites.sh; add new suites test_window, test_building_hp, test_raids, test_maps, test_research, test_save_v2 + map_sim + raid_sim), palette check, Mono exe export + zip (PLAY.txt new lines: grip, raids, Research, New game), exe smoke (`--quit-after 600`, log lines incl. `map: Green Meadow`), exe window drag (driver needs a -GameExe mode: back up and restore Jamie's real settings.cfg byte-for-byte), web export (create build/web first) + local server + in-app browser console check.
2. Screenshots in screenshots/: 6+ biomes, Research panel, map picker, raid, building HP bar; regenerate screenshots/maps_overview.png (scratchpad script made it).
3. Step 13: PROGRESS final write-up (test table baseline vs now, per-map sim table, Unresolved list, hand-test checklist, NEXT SESSION plan: 6+ more techs with tiers, tech tree screen in 256 px, walls + gates) and the report; ask Jamie once about push/deploy with commit list.

## Decisions & why
In PROGRESS.md "Decisions". Key: Meadow = map 1 exact; all maps 48x40; window drag default = window_start_drag ("os"), manual is the fallback; Research is buildable from the start, toolbar gaps 0 only when 11 buttons show; research pauses (progress kept) without a building; raid target = nearest building with HP to the cave mouth, Keep last.

## Gotchas
- A new class_name script needs `godot --headless --path . --import` before suites; a parse error makes a suite hang (runner timeout 420 s).
- Python on Windows writes CRLF: use scratchpad/ed.py (newline='') or write_bytes.
- Don't taskkill all Godot (denied); stop only my own PIDs.
- Never edit files while suites run.
- Baseline counts: see PROGRESS step 1. Current: all old suites the same except test_save 58/59 (version check, by design).

## Open questions for the user
A. Fix any review items 1-16? (default: no)  B. Delete the unused data/map.json + the caves list in data/caves.json?  C. OK to change tests/test_save.gd:178-179 to expect version 2?  D. Push/deploy at the end?

## Resume prompt
Read CHECKPOINT.md and PROGRESS.md "Raids + biomes chat" (and .codemap/MAP.md), check `git log --oneline -15` in the worktree, then continue from Next (step 12: exports, smoke tests, screenshots).
