((READ THE WHOLE PROMPT AND MAKE THE KEY DECISIONS BEFORE STARTING, SO YOU DON'T HAVE TO BACKTRACK))

How you are running (read first):
- You are already in the right folder: "C:/Users/jamie/Documents/Projects for Deepseek/ck_flags", a git worktree on branch `flag-armies`. Work only here. Do not create another worktree, switch branch, or touch the CornerKingdoms folder or other ck_* folders.
- Nobody can answer questions during the run. When something needs Jamie, write it under "Questions for Jamie" in PROGRESS.md, do not do it, and carry on with what does not depend on it.
- The run can be cut off at any time. After every step: tests for that step pass, then `git add` and `git commit`, then update PROGRESS.md. If PROGRESS.md already has a "Flag armies" section, you are resuming: continue from the first unfinished step.
- This PC has little free memory: run one Godot process at a time and one test suite at a time. The full run of all suites takes several minutes, so run it in the background or in batches, never behind a short timeout.
- Never report something as passing unless you ran it and saw the result.

Goal: In Corner Kingdoms, soldiers are commanded only as armies, in the style of Black & White 2. Each army has a flag in the world and the same flag in a corner of the screen. Clicking either flag selects the army. No soldier can ever be selected or ordered on their own. Before that, fix the two movement performance problems below.

Context:
- Project: C:\Users\jamie\Documents\Projects for Deepseek\CornerKingdoms (Godot 4.7.2, GDScript). 256x256 pixel window with a 48 px toolbar; also a portrait phone layout and a web build with touch.
- Start from the LOCAL `main` branch (31daab8 or later). It is more than 100 commits ahead of GitHub, so origin/main is far out of date.
- Read PROGRESS.md (last section) and .codemap/MAP.md first.
- Godot: %LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64_console.exe
  Run a suite: <godot> --headless --path . -s res://tests/test_army.gd
  After adding PNG files: <godot> --headless --path . --import (the project is already imported; a first import once crashed on exit and a second run was clean)
  Baseline on main: 73 suites, 4992 passed, 0 failed. Every tests/test_*.gd except test_base.gd is a suite; each prints "N passed, M failed". Also count any "SCRIPT ERROR" line as a failure.
  Scripts run with -s have village mode and trees OFF unless they set `Village.forced = 1` (preload res://scripts/village.gd) and, for trees, `Trees.forced = 1` (res://scripts/trees.gd). The real game has both on.
- Two ready-made probes (untracked, not suites): tests/probe_move_cost.gd times move orders on small and grown maps; tests/probe_unreachable.gd reproduces the freeze. Run both BEFORE changing anything and write the numbers in PROGRESS.md.
- Selection and orders today:
  - scripts/army.gd: click_select, box_select, select_kind, selected_units, clear_selection, order_at, order_move, order_attack
  - scripts/grid_view.gd and scripts/dungeon_view.gd: left-drag box select, click select, right-click order
  - scripts/main.gd: Q / E select all melee / all archers; status line text for a selection
  - scripts/hud.gd: minimap plus melee and archer count buttons in the top-right corner
  - scripts/dungeons.gd: selected soldiers walk into a cleared cave; L leaves
  - scripts/touch_input.gd and scripts/phone_deck.gd: touch orders and the portrait layout
- Save format is version 12 (scripts/save_game.gd).
- Performance problem 1 (measured headless on main): one move order stalls the game. Across the map: 6 soldiers 161 ms, 20 soldiers 526 ms on the 48x40 map, 1468 ms on the fully grown 168x140 map. Cause: scripts/army.gd `_hybrid_route`, a GDScript breadth-first search made for wall climbing, about 25 ms per soldier for 32 tiles; Godot's AStarGrid2D takes 0.02 ms for the same trip.
- Performance problem 2 (a bug): an attack order on an unreachable enemy freezes soldiers and the game. Map glacier_teeth, a door at tile (40,10) closes off cave `berg`; 13 soldiers ordered at an enemy there: none move, army.step goes from 0.6 ms to 383 ms. Likely cause: `_engage` re-plans whenever `u.path.is_empty()`, ignoring REPATH.
- Style reference is the game Black & White 2; do not browse for it, use the design below. In BW2 a platoon is made by pulling a flag off an armoury, and its size is changed by dragging the circle around it.

Design (decided; ask only if something here cannot work):
- Make an army: pull a flag out of a Barracks and drop it on the ground. One flag is either Shieldmen or Archers, not mixed.
- Size: drag the ring around the flag outwards or inwards. A number above the pointer shows how many soldiers the army will hold, limited to the free soldiers of that type. Dragging to 0 disbands it.
- At most 4 armies per town.
- Each flag has its own colour and shows the number of living soldiers above it.
- The same flags appear in the top-right corner under the minimap, replacing the melee / archer buttons, each with its count. A click selects the army; a second click moves the camera to it. Keys 1-9 are already used for building, so keep Q / E to cycle through Shieldman and Archer armies.
- Selecting works only through a flag (world or corner). Remove soldier click-select and drag-box select. Clicking a soldier does nothing special.
- Orders (right-click, or long press on touch) go to the whole selected army: move, attack, man a wall (archers climb, others stand by it), enter a cleared cave, break a door.
- Newly trained soldiers are free: they wait near the Barracks and defend the town by themselves, as idle soldiers do now, until a flag takes them.
- Soldiers stay individuals underneath: health, XP, ranks and deaths work as now. A dead soldier lowers the count; an empty army removes its flag.
- Dungeons: the whole army goes down together and comes back together; its flag and corner icon work in the dungeon view too.
- Armies are saved (save version 13). Older saves load with all soldiers free.

Done when:
- A move order for 20 soldiers on the fully grown map takes under 20 ms, and a new test fails if it gets slow again.
- The glacier_teeth case no longer freezes or lags: army.step stays under 20 ms, and the soldiers either walk as close as they can or the game says why they cannot go.
- No input (mouse, keyboard, touch, either view) can select or order a single soldier.
- A player can make an army from a Barracks, resize it with the number showing, select it from either flag, and send it to move, attack, man a wall and enter a dungeon.
- All test suites pass, including new ones for the army flags and for loading a version 12 save.
- Screenshots of the desktop and portrait layouts show the world flag, the corner flags and the size number (screenshots need a real window, not --headless; see tests/zoom_shot.gd). If you cannot view images, save them and say so; do not claim they look right.

Rules:
- Original pixel art only, generated through tools/make_sprites.py. Copy no Black & White assets.
- Tests and probes must set SettingsStore.default_path to a test file so Jamie's real saves are never touched.
- Commit on `flag-armies` only. Do not merge into main, push to GitHub, deploy the website or rebuild the release zip.
- Free tools only.
- Do not change balance numbers (data/*.json) except what the army system itself needs.

Decide vs ask:
- Decide alone: code structure, flag art and colours, ring and number appearance, test design.
- Ask Jamie first: anything that changes the design above, merging into main, pushing, deploying, deleting files or branches.

Steps:
1. Speed: use AStarGrid2D for ordinary ground routes and keep `_hybrid_route` only when walls matter. Watch for soldiers no longer using a wall as a shortcut. Check: wall suites pass and the 20-soldier timing is under 20 ms.
2. Freeze: a failed route waits before retrying, and reachability is checked before chasing. Check: reproduce on glacier_teeth before and after.
3. Army model with no UI: create, resize, disband, deaths, free soldiers, save / load. Check: new headless suite.
4. World flag: pull from the Barracks, drag-ring size with the number, select and order. Remove individual selection. Check: input-driven tests.
5. Corner flags in the town and dungeon views. Check: screenshot.
6. Walls, dungeons, doors and raids with armies. Check: suites for each.
7. Touch and portrait layout. Check: screenshot and touch tests.
8. Update or replace the tests that relied on individual selection, run all suites, update README.md controls.

Progress file: add a "Flag armies" section at the end of PROGRESS.md and update it after every step with what is done, what is next, the decisions made and any Questions for Jamie.

Report: the branch name, test totals, before and after timings, screenshots, anything not verified (for example the web build or a real phone), and what Jamie should try by hand.
