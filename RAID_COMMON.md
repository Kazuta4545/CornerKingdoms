# Raid burrows: rules for every stage

Corner Kingdoms (Godot 4.7.2, GDScript). This is an unattended run.

- Work only in this folder (ck_burrows), on branch `raid-burrows`. Do not merge, push, deploy or rebuild the zip.
- Do ONLY the stage you were told to do. When it is committed, report and stop. Do not start the next stage.
- Tool calls are limited, so commit as soon as each piece works.
- Run one Godot process at a time. Godot: %LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe
- In a new worktree run it once with `--headless --path . --import` first (run it again if it crashes).
- Tests and probes must set `SettingsStore.default_path` to a test file so Jamie's real saves are never touched.
- Original art only. Do not change balance numbers except the new ones this stage names; new numbers go in data/*.json.
- Read first: .codemap/MAP.md, the last section of PROGRESS.md, then only the files the stage names.
- Keep a "Raid burrows" section in PROGRESS.md: done, next, decisions, "Questions for Jamie". If something in the design cannot work, write the question there and stop; do not invent a different design.
- Report: commits, test totals (passed, failed, SCRIPT ERROR count), and anything you did not verify.

## The overall idea (context only)

Today there is one raid cave (`caves.raid_source`, the North Burrow) and one raid clock (`raids.faction_state`). Each land growth will add another burrow so raids keep getting harder. It is built in stages.

Known traps: raiders currently target whichever is nearer, a neutral camp or the Keep; raiders pay no reward; growth only happens when every cave of the land is cleared; a target with no walkable route once froze the game (see tests/test_army_route.gd).
