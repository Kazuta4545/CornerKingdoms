# PROGRESS-DUSK: the Dusk pass (gloomy palette, real lights, torches, weather, UI feel)

Prompt: `C:\Users\jamie\prompts\ck-dusk\00-passover.md` (+ `01-job-rules.md`, `02-download-review.md`).
Orchestrator: Claude Code (Opus) session started 2026-12-18 from Jamie's session `local_831919aa`.
If this session restarts: read this file first, continue from the first unfinished step, and never
relaunch a job whose worktree already has commits without reading its JOB_REPORT.md.

## State

| Step | What | Owner | Branch / folder | Status |
|---|---|---|---|---|
| 1 | Set up `dusk`, merge research docs, gate, perf baseline | Opus | `dusk` / `ck_dusk` | DONE (`b1a64ba`, gate 115/9,112/0) |
| 2 | Light probe (+ checkpoint 2, phone) | Opus | `dusk-probe` / `ck_dusk_probe` (throwaway) | DONE: native, headless Chrome (2 maps), headless Firefox. Phone skipped (Jamie: "Skip, play safe"); light design K15 below. Site `preview/dusk` `7995e2a` (probe build) is local only and no longer needed |
| 3 | Split the sprite maker | Hermes A-split, Opus review | `dusk-split` / `ck_dusk_split` | MERGED `8152965` (I re-ran: old and new maker byte-identical, pixels identical to HEAD) |
| 4 | Palette (+ checkpoint 1) | Opus | `ck_dusk` `tools/palette_candidates.py`, `assets/palette/corner_kingdoms_dusk.gpl` | DONE: D "Cold Hollow" picked (K16), committed `e1ebb17`; not applied to sprites yet (Wave B) |
| 5 | Pixelorama download + steps | Opus | `C:\Users\jamie\Tools\pixelorama\` | DONE 2026-12-18 20:05 on Jamie's own yes: size and sha256 match the published ones; extracted to `C:\Users\jamie\Tools\pixelorama\Pixelorama.exe` (zip kept in `_download\`) |
| 6 | A-ui (+A-grid), A-select, A-weather | Hermes | `dusk-ui`, `dusk-select`, `dusk-weather` | all three finished |
| 7 | Wave A review + merges | Opus | `dusk` | ALL MERGED: ui `8875327`, weather `121e2a4`, select `f2eb677`/`f29ebd4`. Re-run on dusk: test_transitions 192, test_save 62, test_menu 76, test_start_screen 151, test_sfx 160, test_look 31, test_weather 238, test_save_v16 21, test_day_night 133, test_army 77, all 0 failed. Full gate on `f2eb677` (`ck-qa/logs/dusk-waveA/gate`): **118 suites, 9,663 passed, 0 failed**, SCRIPT_ERROR=0, rc 0 (13:13) |
| 8a | B-fixes (Demolish, K18) | Hermes | `dusk-fixes` | MERGED `143f4df`. Trees demolish (no refund). The only walls the maps start with are neutral camps' built pieces: refused with "Win the camp first" while the camp lives, removed with the normal wall refund once won (that refund is pinned by test_neutral_camps, settlements stage 5; my brief's "no refund" was wrong). |
| 8b | B-uiaudit (K21) | Hermes | `dusk-uiaudit` | MERGED `170a1e5`. 54 states, desktop + 4 phones: 0 tiles ever unreachable at zoom 1; top catchers quest box 10.5%, HUD column 7.2%, People / Research popups 75% / 83% with their backgrounds catching. My notes are in `jobs/B-uiclear.md`; B-uiclear is ready to launch. |
| 7b | Wave B/C briefs | Opus | `prompts/ck-dusk/jobs/` | written: B-fixes, B-uiaudit, B-uiclear (needs audit notes), B-palette, B-lights, C-ruins, C-life, C-editor, C-torches, C-gothic, C-rest (ground, units, weather-fx) |
| 8-10 | Wave B: palette, UI clear, code colours, lights, checkpoint 3 | Opus + Hermes | `dusk` | ALL MERGED (evening 2026-12-18): palette `ec2344e`, uiclear `e61f911`, lights `26b59dd`, codecolours `fe5efec`. Checkpoint 3 preview pushed: site `preview/dusk` `38e9e8e` (pck sha256 `bbb366ff…a531`; behind Vercel login, served hash not verified) |
| 11-16 | Wave C | Hermes + Opus | `dusk` | MERGED: C-editor `61963b0`, C-ruins `73d3e2a`, C-gothic `9df1c5e` (+ sprite rebuild `e1b6c30`), C-torches `1713ced`, C-life `646daec`. RUNNING (launched 2026-12-19 ~09:50 from `faa6c15`): C-units, C-weather-fx, C-ground (see Resumed 2026-12-19) |
| 17-20 | Gate, export, preview, go live | Opus | - | - |

## Running Hermes jobs

| Job | Worktree | Branch | APPDATA | Terminal tab | Launched | Last seen |
|---|---|---|---|---|---|---|
| A-weather | `ck_dusk_weather` | `dusk-weather` | `ck_dusk_weather_appdata` | "dusk A-weather" (c1) | 12:19 | ended 13:01, merged `121e2a4` |
| A-select | `ck_dusk_select` | `dusk-select` | `ck_dusk_select_appdata` | "dusk A-select" (c2) | 12:21 | ended 13:05, merged `f2eb677` + `f29ebd4` (its gate2: 116/9,228/0) |
| B-fixes | `ck_dusk_fixes` | `dusk-fixes` (from `f2eb677`) | `ck_dusk_fixes_appdata` | "dusk B-fixes" (c6) | 13:07 | ended 13:30, merged `143f4df` (its gate: 119/9,867/0) |
| B-uiaudit | `ck_dusk_uiaudit` | `dusk-uiaudit` (from `f29ebd4`) | `ck_dusk_uiaudit_appdata` | c5 | 13:08 | ended 13:30, merged `170a1e5` (`UI_AUDIT.md`, `tests/ui_audit.gd`; no game change) |
| A-ui | `ck_dusk_ui` | `dusk-ui` | `ck_dusk_ui_appdata` | "dusk A-ui" (c3) | 12:22 | ended 12:58, merged `8875327` |
| A-split | `ck_dusk_split` | `dusk-split` | `ck_dusk_split_appdata` | "dusk A-split" (c4) | 12:25 | ended, merged `8152965` |

Resume an unfinished job (only after reading its JOB_REPORT.md and `git log`), in its own terminal tab:
`& 'C:\Users\jamie\.local\bin\game-dev.bat' --in '<worktree>' --continue -z 'Carry on with <job file> from where you stopped.'`

## Key decisions (made before starting, 2026-12-18)

- **K1 Downloads need Jamie's yes each time.** Decision 14's standing permission only counts if Jamie
  states it in the message he pastes to start this session. This session was started by another
  session, whose message says "ask before pushes, downloads or anything irreversible". So: the
  unbiased DeepSeek review still runs first (02-download-review.md), then I ask Jamie, naming file,
  source and size. Pixelorama is the only planned download.
- **K2 Firefox without a download.** Firefox is already installed on the PC. The web perf run in
  Firefox uses that installed browser with a throwaway profile folder (`-profile <tmp> -no-remote
  -headless`), never Jamie's own profile, and the page reports its frame times to a local
  Python server by HTTP POST. No Playwright Firefox download needed.
- **K3 Weather is repeatable without randomness in the save.** Repo convention: every "random"
  placement is seeded from the map id (camps, trees, land_gen, wolf all `hash("<map_id>:...")`).
  Weather follows it: spell k's gap (2-6 cycles) and kind = `hash("<map_id>:weather:<k>")`, driven by a
  game-time clock. `play_time` is real seconds (ignores game speed) and `day_time` is only saved
  while the look is on, so a game-time clock may have to be saved: A-weather first looks for an
  existing saved game-speed clock; if there is none it adds `game_time`, save version 22, upgrade
  path (a v21 save gets `game_time = play_time`), and a test that a v21 save loads and gets weather.
- **K4 Torches (Wave C):** same convention, `hash("<map_id>:torches")`, plus torches placed by hand in
  the map editor stored in the map JSON. No save field.
- **K5 Sprite maker split** goes to one DeepSeek job (A-split); the hard check is mechanical
  (every PNG byte-identical, `sprite_hashes.json` unchanged, `check_palette` PASS), and I review it.
  `make_sfx.py` (742 lines) stays one file.
- **K6 No new sprite PNGs in Wave A** (the split is in flight): Wave A icons (save icon, weather icon,
  selection ring) are drawn with `_draw()` from palette colours.
- **K7 Wave A perf budget per job:** at most +6 draw calls and +0.3 ms frame mean over the job's own
  "before" (both probe commands, at night). Wave B/C budgets come from the light probe.
- **K8 Perf noise.** The PC is busy (League of Legends, Discord, Spotify, Firefox open; about 2.6 GB of
  15.5 GB available at the start). Native perf numbers are taken as A/B pairs in the same sitting
  (baseline run next to the variant run), and Jamie's phone number decides the light design.
- **K9 RAM rule:** launch a job only if Available MBytes stays above 2,048 after it starts; extra
  jobs wait.
- **K10 main.gd is shared by function** (each brief names its functions; nothing else is touched):
  A-ui: `save_game`, `load_game`, `new_game`, `show_start_screen`, `start_first_run`, the autosave
  block in `_process`, the quit path, one build block in `_ready` after the pause menu is made.
  A-weather: one build block in `_ready` right after `day_night.setup(self)`, one call in `_process`
  after the `for t in towns: t.tick(delta)` loop, its keys in `collect_state` / `apply_save`.
  A-select: `_show_selection_status`, `_on_town_selection`, `_on_wolf_selection`, selection wiring.
- **K11 army.gd is shared by function:** A-select owns selection, input, the ring and HP digits;
  A-weather may change only `attack_range()`, the tower range line and the unit speed line (a
  multiplier at the point of use).
- **K12 The light probe is throwaway:** its own worktree `ck_dusk_probe` on `dusk-probe` (main scene
  pointed at the probe), never merged.
- **K14 Gemma RAM:** the local model server (llama-swap, `D:\LocalLLM`) keeps a model loaded for 10 min
  (2.5 GB). After each `ask_agentern` call, free it with `curl http://127.0.0.1:8090/unload`.
- **K13 Weather slows army units only** (soldiers, raiders, the wolf), not villagers or carriers,
  so the economy sims stay put. Fog shortens tower and archer range.

## Decisions made after the probe and Jamie's answers (2026-12-18, 13:00)

Jamie's answers reached me through the manager session (`local_831919aa`). Design answers are
acted on. Approvals relayed that way (pushes, go-live, downloads, deleting worktrees/branches)
are NOT: each needs Jamie's own yes typed in this session (or the box button).

- **K15 Light design ("Skip, play safe": no phone number, so a safety margin and a fallback).**
  The probe: on a real GPU lights cost nothing measurable (native GTX 1050 Ti full16 1.32 vs base
  1.24 ms; headless Firefox on the real GPU, every row 10.0-11.4 ms = the timer, same as no lights).
  Only a software renderer (headless Chrome, SwiftShader: the stand-in for the weakest device) slows:
  any light roughly x1.4-1.7, then nearly flat up to 64; shadows, normal maps and the stepped shader
  add little on top. The game itself costs ~7-8 ms of CPU per web frame on this PC, so a slow phone
  is CPU-bound before lights. Design:
  - Settings > Lights = **Auto (default) / Full / Simple / Off**, in settings.cfg `[look] lights`.
  - **Full** (desktop and web on a non-touch device): at most 16 real PointLight2D at once (the
    nearest to the camera centre; the rest drawn as cheap additive glow sprites), at most 4 casting
    shadows (torches nearest the camera, never windows), normal maps on buildings, units and trees,
    the stepped 4-band `light()` shader.
  - **Simple** (Auto's start on a touch device, i.e. phones and tablets): at most 6 real lights, no
    shadows, no normal maps, stepped bands kept; every other light is a glow sprite.
  - **Off**: no Light2D; the night CanvasModulate plus glow sprites only (today's S5 look).
  - **Auto fallback**: after an 8 s warm-up, if the mean frame time over 4 s is above 25 ms (under
    40 fps) the level steps down one (Full -> Simple -> Off), once per 10 s at most, never back up in
    that session; one message line ("Lights: Simple, to keep the game smooth"); the reached cap is
    kept in settings.cfg `[look] lights_cap` so the next launch starts there. A level picked by hand
    turns Auto off. Reduce motion stops the flicker, not the lights.
  - Night look (mood: light is a small circle in a big darkness): outside light pools the night goes
    much darker than today, but units keep a 1 px rim light / outline so they never go full black.
  - Wave B/C budgets are in `01-job-rules.md` "Performance" (Full +1.0 ms / +12 calls, Simple
    +0.4 / +6, Off +0.2 / +3; non-light Wave C jobs +4 calls / +0.3 ms; SwiftShader Simple <= 1.6x base).
- **K16 Palette: D "Cold Hollow", 64 colours** (`assets/palette/corner_kingdoms_dusk.gpl`, built by
  `tools/palette_candidates.py`; sheets in `prompts/ck-dusk/shots/palette/`, `D_vs_current.png` is the
  quick look). The 32 kept names go darker and muddier (gamma 1.22, chroma x0.5) with blue-grey
  shadows and forest-green greens; reds and golds keep x0.95 chroma (they carry meaning). New ramps:
  ember 5 (torch, the only warm light), cold 4, forest 4, fog 3, night 3, ice 3 (cyan glow), curse 3
  (sickly green-blue for enemy light, hue 176-182, kept apart from forest 145-160), ash 4 (bone
  grey-beige), carpet 3 (deep red for the ruins). Readability: day min 0.137 (today 0.119), night min
  0.062, 0 pairs under the bar. Mood references (`prompts/ck-dusk/mood-references.md`) are mood only:
  no colours were sampled, and no game is named in anything shipped.
- **K17 Ruins (Wave C, job C-ruins).** Our own gothic designs (broken grey stone walls, pointed arch,
  a deep red carpet inside, ash/bone rubble), code-drawn or new sprites in the split sprite maker.
  - 2 ruins per map. Placed per new game from a seed saved in the game (`ruin_seed` and each ruin's
    guards left), so a load gives the same ruins: save version 23 with an upgrade (a v22 save gets a
    seed from its map id, so it still has ruins).
  - Placement: a 3 x 3 footprint on open passable ground, never in the build area (the lower band,
    y >= 36 on the 48 x 64 maps) or within 17 tiles of the player start, and at least 6 tiles from
    every cave, camp, other ruin and the map edge; the same "too close" helpers the camps use.
  - 3 enemies each: skeletons (they fit ruins). They guard and never leave: aggro inside 4 tiles,
    leash 7 like camp guards, walk back and heal when pulled away. No reward, no Camp Hall, no
    Impress. `Ruins.forced` -1 / 0 / 1. Sims run with ruins off unless they turn them on.
- **K18 Demolish on trees and map walls (bug, Wave B job B-fixes).** Failing test first, from the real
  map JSON: Demolish removes a map tree (no refund) and a wall that came with the map (no refund or
  half the build cost, whichever the current wall code does for player walls: the test pins it).
- **K19 Villager torches and the smoker (Wave C, job C-life).** At night walking villagers carry a
  hand torch: a 2-3 frame code-drawn flame and a cheap additive glow, fading in at dusk; no real
  PointLight2D (Full may give the 2 nearest the camera one); off with Lights = Off. 1 in 20 villagers
  smokes: picked by `hash(villager id) % 20 == 0`, a 1 px ember and a thin puff every few seconds,
  puffs stop with Reduce motion. No new save field. Checks: the 1-in-20 rule over a population of
  1,000 ids (45-55 smokers), no new key in a saved game.
- **K20 Map editor in the Windows release (Wave C, job C-editor).** Windows export templates are
  already installed (no download). The exported game opens the editor from a "Map editor" button on
  the desktop start screen (never on the web) and from `--editor` on the command line; the zip has a
  second launcher `Map Editor.bat` that runs the game with `--editor`. The editor saves to
  `user://maps/`; New game lists those maps under the built-in ones and they play. Tests first. The
  final GitHub Release v0.10.0 on Kazuta4545/CornerKingdoms (game, editor launcher, README) is a
  public step: it needs Jamie's own yes.
- **K21 UI never in the way (Wave B job B-uiclear + a DeepSeek audit).** A test scrolls the camera so
  every map tile is clear of every HUD panel and clicks it, on desktop and the 4 phone layouts of the
  4-phone run; empty parts of panels let clicks through (MOUSE_FILTER_IGNORE / PASS on fillers);
  panels fade to 35% and stop catching clicks while the cursor or a selected unit is within 12 px of
  them; the busiest panels (stock bar, quest box, people panel) get slimmer. The phone build-bar page
  rule still holds. A read-only DeepSeek audit job lists every screen's blocked clicks first; I review
  its report before B-uiclear starts.
- **K22 Wave timing today (Jamie's PC powers off ~14:18).** No DeepSeek launch after 13:35 unless it
  can finish and be reviewed by 14:00. From 13:50 no new work; WIP commits on every branch I own; by
  14:05 this file and the hand-over note in the shared notes folder are current.

## Stage 0 numbers (baseline)

- Gate on `dusk` `b1a64ba` (`ck-qa/logs/dusk-setup/gate`): **115 suites, 9,112 passed, 0 failed**,
  SCRIPT_ERROR=0 on all, rc 0. Matches the baseline.
- Light probe (`ck_dusk_probe` `6a37a26`, `perf/light_probe.gd`; real game at night, a 120-building town,
  rows: base = today; pN = N PointLight2D + CanvasModulate; sN = N lights all with shadows (occluders on
  every building and tree); nN = normal maps (CanvasTexture, bevel from alpha); bN = stepped 4-band
  `light()`; fullN = N lights, N/4 shadows, normal maps, stepped). Frame gap mean in ms.
  - Native, GTX 1050 Ti, meadow zoom 1: base 1.24, p16 1.20, s4 1.48, n16 1.37, b16 1.30, full16 1.32;
    draw calls 49 -> 53. Lights cost nothing measurable on a desktop GPU.
  - Headless Chrome (SwiftShader software WebGL, busy PC), meadow zoom 1: base 46 / 42 (start / end),
    p8 80, p16 103, p32 96, p64 97, s4 64, s8 79, s16 96, n16 93, n32 93, b16 90, b32 91, full16 87,
    full32 95; ~505 draw calls. Any light roughly doubles a software-rendered frame, then it is nearly
    flat from 16 to 64 lights; shadows, normal maps and the stepped shader add little on top.
  - Headless Chrome, glacier_teeth zoom 0: base 50 / 38, p8 71, p16 82, p32 91, p64 102, s4 55, s8 67,
    s16 90, n16 78, n32 84, b16 68, b32 73, full16 68, full32 76.
  - Headless Firefox (installed Firefox, throwaway profile, real GPU through ANGLE), meadow zoom 1:
    every row 10.0-11.4 ms (base 10.5 / 10.0, p64 10.2, s4 11.4, full32 10.1): bound by the timer,
    lights cost nothing measurable. CPU work per frame 6.5-9.6 ms.
  - Jamie's phone: skipped (Jamie: "Skip, play safe"); K15 decides.

## Downloads

| Tool | Version | URL | Size | sha256 | My verdict | DeepSeek verdict | Jamie | Done |
|---|---|---|---|---|---|---|---|---|
| Pixelorama | v1.2.4 (2026-11-03) | https://github.com/Orama-Interactive/Pixelorama/releases/download/v1.2.4/Pixelorama-Windows-64bit.zip | 41,983,957 B | published: 8ce63c264338b88fd36527f8edb3b7f6bba614d92451efc406ef7ce45b41da85 | SAFE: official GitHub org releases, MIT licence, free, no account; Windows portable zip | SAFE, same source (`prompts/ck-dusk/downloads/Pixelorama-verdict.md`); notes: unsigned exe, SmartScreen may warn | yes (typed, 19:50) | yes, 20:05 |

## Jamie's checkpoint answers

All relayed by the manager session `local_831919aa`:
- Checkpoint 1 (palette): "pick it yourself": cold blue-grey, contrasting reds, forest greens (and the
  mood references). Picked D (K16).
- Checkpoint 2 (phone fps): "Skip, play safe". Light design K15.
- Checkpoint 3 (mid-pass preview): post the link, don't wait. Posting needs a push to the site's
  `preview/dusk` branch, which needs Jamie's own yes here.
- Extra scope: ruins (K17), Demolish on trees and map walls (K18), villager torches and the smoker
  (K19), map editor in the Windows release and v0.10.0 (K20), UI never in the way + slimmer UI (K21).

## Small follow-ups from the Wave A reports (not done; decide in a later wave)

- A-ui: opening the Esc menu plays both `menu_open` (old connection in main.gd) and the new
  `menu_throw`. Suggest dropping the `menu_open` connection (one line) in B-uiclear.
- A-ui: Exit shows the save badge and chime "for the save on quit", but quitting only saves
  settings.cfg, not the game. Either autosave the game on quit (a save behaviour change: Jamie's word)
  or drop the badge on quit. Until then the badge on quit is misleading.
- A-ui: there is no "Exit to start screen" button; Exit quits. Nothing added.
- A-select: with the Den or Research panel open, a ground click clears the ring but leaves the panel
  open (today's behaviour kept).
- A-weather: `--weather=natural` equals `off` in every sim (the first spell comes after 20-60 min of
  game time, longer than the sims). The natural schedule is covered by `test_weather` only.
- B-fixes follow-up DONE by me (13:33): with Demolish armed the hover box over a tree was the red "invalid" square; now `grid_view.demolish_hover()` marks it removable (remove outline). 12 new checks in test_demolish_world failed on the old code, 216/0 after; test_economy, test_construction, test_phone_touch_taps, test_desire_banner, test_influence, test_nav, test_phone_deck, test_phone_text, test_scene, test_sfx, test_transitions all 0 failed.
- Question for Jamie (not blocking): should Demolish also remove a LIVING camp's walls? Today (and after B-fixes) it refuses with "Win the camp first"; once the camp is won they demolish with the normal refund.
- Gate noise: `test_army_route` / `test_army_group_route` have wall-clock checks ("no single step over
  20 ms") that fail when several Godot runs share the busy PC; green when run alone.

## Waiting on Jamie's own yes (typed in this session)

- Download Pixelorama v1.2.4 (41,983,957 B, sha256 8ce63c26..., github.com/Orama-Interactive).
- Every push (the site's `preview/dusk` for checkpoint 3, the game repo).
- Going live, and the public GitHub Release v0.10.0.
- Deleting job worktrees, appdata folders and branches after their merges.

## End of session 2026-12-18 (13:41)

- `dusk` HEAD `d2a2f25`, clean. Final gate (`ck-qa/logs/dusk-end1218/gate`): **119 suites, 9,879 passed,
  0 failed**, SCRIPT_ERROR=0, rc 0.
- No Hermes job is running or unfinished: A-split, A-ui, A-select, A-weather, B-fixes and B-uiaudit all
  ended and are merged. Their reports are copied to `ck-qa/logs/dusk-<job>/JOB_REPORT.md`; the probe's
  web results and scripts to `ck-qa/logs/dusk-probe/`.
- Kept on disk (deleting waits for Jamie's yes): worktrees `ck_dusk_ui`, `ck_dusk_select`,
  `ck_dusk_weather`, `ck_dusk_split`, `ck_dusk_fixes`, `ck_dusk_uiaudit`, `ck_dusk_probe` (throwaway, never
  merge), their `_appdata` folders, and the site worktree `site_preview` on local branch `preview/dusk`
  `7995e2a` (the probe build, not needed any more; never pushed).
- Hand-over note: `C:\Users\jamie\AppData\Local\Claude-Data\claude_pzs8sxrjxfjjc\side-session-notes\local_831919aa-bb9b-4c59-ab11-363ecd69a5b1\dusk-handover.md`.

## Next

1. Launch B-uiclear (`jobs/B-uiclear.md`, notes added) from `dusk` (`143f4df` or later), and in parallel
   start B-palette (Opus leads, `jobs/B-palette.md`). C-editor (`jobs/C-editor.md`) does not depend on the
   palette or lights and can run at the same time. Mind the RAM rule (K9): Jamie's apps leave ~1-4 GB.
2. B-lights after B-palette merges; then checkpoint 3 (export, ask Jamie for the push to `preview/dusk`).
3. Wave C from the briefs: C-torches, C-ruins, C-life, C-gothic, C-rest (ground, units, weather-fx).
4. Final gate, export, preview, go-live and the v0.10.0 release: each push and the release need Jamie's
   own yes in the orchestrator session.

## Resumed 2026-12-18 19:50 (after the power-off), orchestrator = manager session `local_831919aa`

Jamie typed his approvals in the manager session, so it now orchestrates (the earlier orchestrator session stays idle). His words: "Yes from me, Jamie: download Pixelorama 1.2.4 and anything else that passes both safety reviews; push whenever needed; no "go live" wait; publish GitHub Release v0.10.0 at go-live; delete merged job folders and branches. Keep "Win the camp first" for living camp walls."

- Cleanup done: worktrees, branches and appdata of fixes, select, split, ui, uiaudit, weather removed (reports were already copied to `ck-qa/logs/dusk-<job>/`). `ck_dusk_probe` / `dusk-probe` kept (throwaway, never merged, not covered by "merged").
- Pixelorama 1.2.4 downloaded and verified (see Downloads).
- Hermes after the reboot: every `-z` run failed with "A gateway is already running (PID 2148)": stale lock files from before the power-off. Fixed with Jamie's OK to restart the gateway: renamed (not deleted) `gateway.pid`, `gateway.lock`, `profiles/game-dev/gateway.lock`, `profiles/league-of-legends-coach-bot/gateway.lock` and `~/.local/state/hermes/gateway-locks/discord-bot-token-*.lock` to `*.stale-2148`, then `hermes gateway restart`: running, Discord connected, a test `-z` replied OK.
- Living camp walls: keep "Win the camp first" (Jamie).
- Briefs got ownership notes before launch: B-palette skips step 6 (code colours, later job B-codecolours after B-uiclear and C-editor merge); B-uiclear and C-editor change no colour values and split `main.gd` by function.

| Job | Worktree | Branch | APPDATA | Terminal tab | Launched |
|---|---|---|---|---|---|
| B-palette | `ck_dusk_palette` | `dusk-palette` (from `78664aa`) | `ck_dusk_palette_appdata` | "dusk B-palette" (c1) | 20:16 |
| B-uiclear | `ck_dusk_uiclear` | `dusk-uiclear` (from `78664aa`) | `ck_dusk_uiclear_appdata` | c2 | 20:18 |
| C-editor | `ck_dusk_editor` | `dusk-editor` (from `78664aa`) | `ck_dusk_editor_appdata` | "dusk C-editor" (c3) | 20:20 |
| B-lights | `ck_dusk_lights` | `dusk-lights` (from `ec2344e`) | `ck_dusk_lights_appdata` | "dusk B-palette" tab (c1), reused | 20:47 |

- 20:45 B-palette MERGED `ec2344e` (job commits `35ca4a4`..`016e5df`): 64-colour Dusk palette on every sprite (775/787 PNGs; the 3 storehouse PNGs not written by the maker remapped by `tools/remap_to_dusk.py`), `tools/check_palette.py` + `test_palette` (15), `tools/check_readability.py` + `test_readability` (7: day min 0.137, night min 0.062), `data/day_night.json` palette pass (dim day L x0.88 chroma x0.78, night = Mapper.night, 12 biome grades), 8 LUT PNGs from `tools/make_day_night_luts.py`, S5 + P5 in `day_night.gdshader` (one screen read). Job gate 121 / 9,901 / 0. I re-ran check_palette PASS, test_palette 15/0, test_readability 7/0, test_day_night 134/0, test_look 31/0 and looked at meadow dim day / night and glacier dim day. Perf (night, real window): meadow 1.40 -> 1.33 ms, 56 -> 53 calls; glacier 2.97 -> 2.89 ms, 194 calls. Only edit to an existing check: test_finish_walls palette size 32 -> 64 (the new truth). Job worktree, branch and appdata removed after the merge (report in `ck-qa/logs/dusk-palette/`).
- Open from B-palette: biome grades live in `data/day_night.json` (not `biomes.json`), LUTs are PNGs: both fine, kept.
- 20:47 B-lights launched from `ec2344e`.
| C-ruins | `ck_dusk_ruins` | `dusk-ruins` (from `61963b0`) | `ck_dusk_ruins_appdata` | "dusk C-editor" tab (c3), reused | 20:55 |

- 20:52 C-editor MERGED `61963b0` (job commits `2308290`..`0303ef1`; PROGRESS.md conflict = both appended sections, kept both). "Map editor" button on the desktop start screen and `-- --editor`; `MapDoc.user_saves` = `OS.has_feature("template")` (export saves to `user://maps/`, the repo editor to `data/maps/`); New game lists built-in then your maps, broken files skipped with a reason; a save on a missing user map says why. `tools/make_release.py` builds `build/release/CornerKingdoms-v0.10.0-windows.zip` (exe, separate pck: `embed_pck=false`, `Map Editor.bat`, README credit Kazuta). Job gate 120 / 9,979 / 0. On merged `dusk` I re-ran: test_user_maps 88, test_start_screen 163, test_map_editor_ui 637, test_palette 15, test_day_night 134, test_save 62, all 0 failed, 0 SCRIPT ERROR. The zip is rebuilt from the final `dusk` at go-live. Worktree, branch, appdata removed.
- 20:55 C-ruins launched (skeletons from `data/dungeons.json` via raids.gd's "skeleton@N", not units.json).
| B-codecolours | `ck_dusk_codecolours` | `dusk-codecolours` (from `e61f911`) | `ck_dusk_codecolours_appdata` | tab c2, reused | 21:15 |
| C-gothic | `ck_dusk_gothic` | `dusk-gothic` (from `e61f911`) | `ck_dusk_gothic_appdata` | "dusk C-gothic" tab (c4) | 21:18 |

- 21:12 B-uiclear MERGED `e61f911` (job commits `120379d`..`cdc3a53`; PROGRESS.md conflict = both appended sections, kept both). `tests/test_ui_clear.gd` (253 checks, ~451k real clicks on 3 maps, desktop zooms + 4 phone layouts, 7 popup states; 126 FAIL on the old code first). Quest box root IGNORE (header row folds), HUD column catches only at full fade, HudFade steps aside to 35% for selection/hover/drags; slimmer: quest 140x40 -> 95x28, People 212x189 -> 212x137 (Idle on the status line), Research 236x188 -> 133/99/82, Den buttons 47 -> 40, desire panel 224 -> 113 and z -1, minimap 44x36+1. Existing suites changed only to the new sizes (I read every changed check: same count, none weakened). Job gate 120 / 10,133 / 0. On merged `dusk` I re-ran 12 suites (ui_clear 253, hud_fade 25, people_panel 66, start_screen 163, user_maps 88, menu 76, phone_deck 342, phone_deck_states 309, research 56, review 46, sfx 160, inspect 98): all 0 failed, 0 SCRIPT ERROR. Worktree, branch, appdata removed.
- 21:15 B-codecolours launched (new brief `jobs/B-codecolours.md`: B-palette step 6; lights/ruins files on an "owned elsewhere" list to map after they merge).
- 21:18 C-gothic launched with rule 5 (window glow, chimney smoke) SKIPPED: it needs B-lights' glow sprites; fold it into C-life or C-torches. Grit and contact shadows stay in the sprite maker. RAM 4,309 MB available with 4 jobs.
- 21:30 C-ruins MERGED `73d3e2a` (job commits `9c4bab4`..`2ac4bed`, plus my `4baf5fd`: night glow 0.42 -> 0.1, the teal glow hid the red carpet at night; shots `prompts/ck-dusk/shots/ruins/*_glow010.png`). `scripts/ruins.gd` (2 ruins per map from `ruin_seed`, 3 "skeleton@1" guards: aggro 4, leash 7, no raid / reward / Camp Hall / Impress), `tools/sprites/ruins.py` (`ruin_a`, `ruin_b`, `ruin_glow`), Inspect "Ruin / N guards left", save v23 (`ruin_seed`, `ruin_guards`, real v22 fixture). 12 suites' version pins 22 -> 23 (read: only the number and its note). Job gate 123 / 10,089 / 0; balance_sim (both), map_sim, raid_sim, impress_sim unchanged. Conflicts: PROGRESS.md (kept both) and `main.gd` (B-uiclear's hint-banner hooks + the ruins setup: kept both). test_ruins 88/0 after my tune. Perf was probed with ruins off (as every -s script): the ruins' own cost is NOT measured; check it in the final perf pass. Full gate on `73d3e2a` running (`ck-qa/logs/dusk-gate-73d3e2a`). Branch and appdata removed; the empty folder `ck_dusk_ruins` is held open by Windows ("Device or resource busy"): `rmdir` it after the restart.
- B-codecolours note: `scripts/ruins.gd` colours (`GLOW_COLOR` curse1 `008f7d` and any others) are on its "owned elsewhere" list; map them when codecolours merges.

- 21:31 FULL GATE on merged `dusk` `73d3e2a` (palette + editor + uiclear + ruins): 124 suites, 10,343 passed, 0 failed, SCRIPT_ERROR=0 on all, rc 0 (`ck-qa/logs/dusk-gate-73d3e2a/summary.txt`).
- 21:45 B-lights MERGED `26b59dd` (job commits `b50ef53`..`2770b69`). Settings > Graphics > Lights Auto / Full / Simple / Off (`[look] lights`, `lights_cap`; old true/false -> Auto/Off); `scripts/night_lights.gd` pool of 16 / 6 / 0 PointLight2D, 4 shadow casters at Full, occluders from footprints, CanvasModulate darkness, stepped 4-band `light()`, 1 px cold unit rim, normal maps at Full only (`tools/sprites/normals.py`, 240 `*_n.png` in `assets/sprites_n/`, `make_sprites.py normals`); Auto fallback (8 s warm-up, 4 s mean > 25 ms, once per 10 s, never back up, cap saved). Windows glow-only. Job gate 121 / 10,044 / 0; test_lights 166, test_look 61 (rewritten for levels: -6 / +27 checks, read). Perf night: meadow 1.44 -> Full 1.54 / Simple 1.40 / Off 1.42 ms; glacier 2.98 -> Full 3.00 / Simple 2.74 / Off 3.01. Web (SwiftShader, meadow zoom 1): Off 41.18 ms, Simple 49.73 (1.21x, budget 1.6x), Full 48.73. Its new checks were not seen red on the old commit (new APIs). Conflicts: PROGRESS.md (both), `tools/make_sprites.py` (ruins step + normals step: kept both, parses). The ruins' glow reads `Look.lights`, still a bool: fine. Branch and appdata removed; empty folder `ck_dusk_lights` held by Windows like `ck_dusk_ruins`: `rmdir` both after the restart. Gate on `26b59dd` running (`ck-qa/logs/dusk-gate-26b59dd`).

| C-torches | `ck_dusk_torches` | `dusk-torches` (from `26b59dd`) | `ck_dusk_torches_appdata` | tab c1, reused | 21:46 |
| C-life | `ck_dusk_life` | `dusk-life` (from `26b59dd`) | `ck_dusk_life_appdata` | tab c3, reused | 21:48 |

- 21:46 C-torches launched; 21:48 C-life launched, with C-gothic's rule 5 (town window glow, chimney smoke) added to it. Running now: B-codecolours (c2), C-gothic (c4), C-torches (c1), C-life (c3).
- 21:50 C-gothic MERGED `9df1c5e` (job commits `8c85886`..`584542a`; PROGRESS.md conflict only). Death stain + body for a moment (`scripts/impacts.gd`, enemies only, fades by 3 s), gothic camp hall + pointed-arch cave mouths with iron gates and grave markers, grit (dither + hairline cracks) on ground / dungeon floors / stone, dark undersides + baked contact shadows on buildings and units, UI frames as worn stone / blackened iron at the same sizes. Rule 5 skipped (moved to C-life). `tests/test_dusk_gothic.gd` 68 (red first on the old code). Job gate 124 / 10,323 / 0; readability day min 0.125, night 0.062. Perf night: meadow 1.49 -> 1.51 ms, 54 -> 51 calls; glacier 2.90 -> 2.99 ms, 192 -> 193. I looked at the camp, cave and People panel shots. Then `e1b6c30`: re-ran `python tools/make_sprites.py` on the merged tree (palette PASS): `ruin_a`/`ruin_b` pick up the gothic stone grit, 138 normal maps follow the new silhouettes, hashes updated (`atlas.json` only changed line endings: reverted). Worktree, branch, appdata removed.
- 21:50 The gate on `26b59dd` was STOPPED part-way (I merged gothic into the same folder while it ran, so its numbers are void). New full gate on `e1b6c30` running (`ck-qa/logs/dusk-gate-e1b6c30`). Rule for next time: never merge into `ck_dusk` while a gate runs there.
- 21:55 B-codecolours MERGED `fe5efec` (job commits `a455a43`..`e9dbc31`; then `cbd84a3` = today's `dusk` merged INTO the job branch in its own folder, PROGRESS.md kept both; then my `9d81674`). `scripts/dusk_colours.gd` (`DuskColours`, all 64 colours by name), 51 scripts use it, 259 literals mapped (JOB_REPORT section 8), `data/biomes.json` minimap colours mapped, `tools/check_code_colours.py` + `test_code_colours` (red first: 300 literals, 237 off-palette). Existing tests changed only in colour values (read: test_inspect, test_map_editor_ui, test_phone_deck_states, test_qol, test_trees, test_auto_jobs). Job gate 124 / 10,264 / 0. My `9d81674`: the merged lights' colours -> fire glow and Off pools ember3 / ember4, lava ember2, light fallback ember3; neutral white modulates allowed with reasons; `OWNED_ELSEWHERE` now empty; test_ruins' enemy ring follows Dusk red3 (b85934); test_code_colours asks for "owned elsewhere: 0". Re-ran on it: code_colours 9, lights 166, look 61, day_night 134, ruins 88, dusk_gothic 68, palette 15, readability 7, camera 44, night_ambience 37, inspect 98: all 0 failed.
- The `e1b6c30` gate was stopped at 45 / 125 suites (all green) in favour of one gate on `9d81674`, whose tree is identical to `fe5efec` (`git diff dusk-codecolours HEAD` empty). That gate runs IN `ck_dusk_codecolours` (`ck-qa/logs/dusk-gate-9d81674`): do not remove that worktree until it ends.
- Open from B-codecolours: `data/buildings.json` icon colours and `data/idle_fx.json` colours are still old data values (outside its scripts-only remit). Small follow-up for the final pass.

- 22:00 CHECKPOINT 3 PREVIEW PUSHED: web export of `fe5efec` (`--export-release "Web"`, rc 0; pck 2,239,936 B, sha256 `bbb366ff15b43d756fb554699d5b93bdef54b848a98add5dac763a9a52c0a531`; only the pck and its size in `index.html` changed, engine files identical). Site `preview/dusk` reset to site `origin/main` `48c509d` (the local probe commit `7995e2a` dropped, it was never pushed), commit `38e9e8e`, pushed. Vercel: success. Preview URL https://corner-kingdoms-site-git-1da87c-jamiegozz45-gmailcoms-projects.vercel.app/play is behind Vercel's login (302 to vercel.com/sso-api), so the SERVED pck hash is NOT verified; Jamie opens it signed in to Vercel. Not run on it: phone_portrait.js, headless Chrome boot. Live site and game `main` untouched.

## End of session 2026-12-18 (22:10), before the 22:36 power-off

**`dusk` = `ee341bb` + this note**, clean, nothing of it pushed (only the site's `preview/dusk`). Last full gate: on `9d81674` (tree identical to `fe5efec`, the current code): **126 suites, 10,563 passed, 0 failed, SCRIPT_ERROR=0, rc 0** (`ck-qa/logs/dusk-gate-9d81674/summary.txt`). Commits after it are docs only.

Running Hermes jobs at power-off (both cut from `26b59dd`; leave them, their commits survive; DO NOT merge or remove them until they report done):

| Job | Worktree | Branch | APPDATA | Tab | Brief | How far at 22:04 |
|---|---|---|---|---|---|---|
| C-torches | `ck_dusk_torches` | `dusk-torches` | `ck_dusk_torches_appdata` | c1 | `jobs/C-torches.md` | 0 commits, 15 files changed (WIP, uncommitted) |
| C-life | `ck_dusk_life` | `dusk-life` | `ck_dusk_life_appdata` | c3 | `jobs/C-life.md` (+ gothic rule 5) | 3 commits (`df230c3` torches/smoker/crows/pond/leaves/moths/tap ring, `a91b37d` D1 impact stack + D2 shake, `63871f9` D4 footstep dust) |

Resume each after the restart (first check `git -C <worktree> status` and `git log`; a job killed mid-step may have left uncommitted WIP, which `--continue` picks up):

```powershell
& 'C:\Users\jamie\.local\bin\game-dev.bat' --in 'C:\Users\jamie\Documents\Projects for Deepseek\ck_dusk_torches' --continue -z 'Carry on with C:\Users\jamie\prompts\ck-dusk\jobs\C-torches.md from where you stopped (the PC powered off). Your worktree is ck_dusk_torches, branch dusk-torches, APPDATA ck_dusk_torches_appdata.'
```
```powershell
& 'C:\Users\jamie\.local\bin\game-dev.bat' --in 'C:\Users\jamie\Documents\Projects for Deepseek\ck_dusk_life' --continue -z 'Carry on with C:\Users\jamie\prompts\ck-dusk\jobs\C-life.md from where you stopped (the PC powered off). Your worktree is ck_dusk_life, branch dusk-life, APPDATA ck_dusk_life_appdata.'
```
If `-z` fails with "gateway already running (PID N)" after the reboot: rename the 5 stale lock files to `*.stale-<N>` and `hermes gateway restart` (memory note `hermes-stale-gateway-locks`; first done 2026-12-18 19:55, see "Resumed" above).

Cleanup after the restart: `rmdir` the empty folders `ck_dusk_ruins`, `ck_dusk_lights`, `ck_dusk_codecolours` (Windows held them open; their branches and appdata are already deleted, the worktrees pruned). `ck_dusk_probe` / `dusk-probe` is the throwaway probe: never merged, kept.

Merge rule learned tonight: never merge into `ck_dusk` while a gate runs in that folder (it voided one gate). Either wait, or merge `dusk` into the job branch in the job's own folder, gate there, then land it with `--no-ff` (the tree is then identical, so that gate counts).

Next, in order:
1. Resume C-torches and C-life; review and merge each (`--no-ff`, its key suites re-run; `tools/sprite_hashes.json` and the normal maps: re-run `python tools/make_sprites.py` on the merged tree, never hand-merge). C-life has gothic rule 5 (town window glow, chimney smoke).
2. C-ground, C-units, C-weather-fx (`jobs/C-rest.md`), cut from `dusk` after torches and life merge; at most ~4 jobs at once, RAM above 2,048 MB.
3. Small follow-ups: `data/buildings.json` icon colours and `data/idle_fx.json` colours to the Dusk palette (B-codecolours left them: data files, not scripts); measure the ruins' perf with `Ruins.forced = 1` (C-ruins probed with ruins off).
4. Final gate; all sims with weather on (no worse than baseline); perf at night, Lights = Full, every map; web export; `tests/phone_portrait.js` (4 phones); preview on `preview/dusk`.
5. Go live (Jamie's yes is given: no go-live wait): merge `dusk` into `main`, push, copy the nine `index.*` into `corner-kingdoms-site/public/game/`, push its `main`, check the SERVED `https://corner-kingdoms-site.vercel.app/game/index.pck` size and sha256 match the export. Update CHECKPOINT.md and CLAUDE.md "What is open".
6. GitHub Release v0.10.0 (public, Kazuta4545/CornerKingdoms): `python tools/make_release.py` on the final `dusk`/`main` (Windows zip: exe, pck, `Map Editor.bat`, README credit Kazuta) + its `.sha256`.

### Update 22:21: C-torches finished and MERGED `1713ced`
Job commits `652b5cb` (torches.gd + data/torches.json, 8-frame ember-cycled flame, embers, smoke, haze, 2 braziers per camp, torches as B-lights sources r12 / braziers r16, `crackle` SFX at night near the view, map editor Torch tool + optional `"torches"` JSON key), `db9145e` docs. Job gate 125 / 10,578 / 0; test_torches 91 (red first). Perf night, torches on: meadow 1.39 -> 1.49 ms, 55 -> 57 calls; glacier 3.20 -> 3.03 ms, 194 -> 198. Then in its own folder: `04bab6c` = `dusk` merged in (PROGRESS.md kept both), my `d037da2` (palette-lookup fallbacks from white to DuskColours, the 1 px white atlas cell allowed: check_code_colours PASS). `python tools/make_sprites.py` on the merged tree changed nothing. Re-ran there: torches 91, code_colours 9, lights 166, map_editor_ui 637, sfx 160, ruins 88, save 62, look 61, all 0 failed, 0 SCRIPT ERROR. `dusk` tree == `dusk-torches` tree. NO full gate on `1713ced` yet: run it first after the restart. Worktree `ck_dusk_torches` kept until then (remove it, its branch and appdata after that gate). Open points in its report: Meadow's camp in the build band gets braziers only; no base-map roads (road torches = only the building-over-torch rule); editor torches may sit in the build band.

**So at power-off only C-life is running** (`ck_dusk_life`, tab c3; its `--continue` command is above). C-torches needs no resume.


### Update 22:30: C-life FINISHED (not merged); no Hermes job is running
7 commits, last `e946660`; its gate 125 / 10,593 / 0; report in `ck-qa/logs/dusk-life/JOB_REPORT.md`. A trial merge of `dusk` into `dusk-life` (in `ck_dusk_life`) hit real conflicts in PROGRESS.md and 6 scripts (`day_night.gd`, `float_text.gd`, `grid_view.gd`, `impacts.gd`, `vfx.gd`, `world_fx.gd`: DuskColours values vs C-life's new code). Aborted at 22:29 for the power-off; the branch is clean. After the restart: resolve by hand (C-life's code, DuskColours names), run check_code_colours + make_sprites + its suites + the gate there, then land it with --no-ff. Its --continue command is no longer needed.

## Resumed 2026-12-19 09:20 (after the 22:36 power-off), orchestrator = Claude Code session in worktree `resume-from-checkpoint-3ae906`

Jamie typed in this session: "Yes from me, Jamie: download anything that passes both safety reviews; push whenever needed (game repo, site preview/dusk and site main); no "go live" wait; publish GitHub Release v0.10.0 at go-live; delete merged job folders and branches; restart the Hermes gateway if its lock files are stale."

- State on restart matched the 22:30 note. Hermes gateway healthy (PID 23500); a test `-z` replied OK, no stale locks this time.
- FULL GATE on `dusk` `3f1f940` (torches in): **127 suites, 10,655 passed, 0 failed**, SCRIPT_ERROR=0, rc 0 (`ck-qa/logs/dusk-gate-3f1f940`). Then `ck_dusk_torches`, `dusk-torches`, `ck_dusk_torches_appdata` removed (report kept in `ck-qa/logs/dusk-torches/`); empty folders `ck_dusk_ruins`, `ck_dusk_lights`, `ck_dusk_codecolours` removed.
- C-life: `dusk` merged into `dusk-life` by hand in its folder (`ef41f7c`): C-life's code kept, colours as DuskColours names (refuge window glow EMBER3/EMBER4, U3 outline, U4 brackets WHITE/GOLD2, D1 constants), `impacts.step` keeps C-gothic's stains and C-life's trauma drain, PROGRESS.md both sections; `life_fx.col_of` fallback "ffffff" -> palette white. check_code_colours PASS; `make_sprites.py` changed nothing (atlas.json line endings reverted). Key suites 0 failed: dusk_life 95, vfx 84, code_colours 9, dusk_gothic 68, day_night 134, lights 166, torches 91, look 61, idle_fx 112, demolish_world 216. Gate on `ef41f7c`: **128 suites, 10,762 passed, 0 failed**, rc 0 (`ck-qa/logs/dusk-life/gate-ef41f7c`). LANDED `646daec` (`--no-ff`, tree identical). Worktree, branch, appdata removed (report in `ck-qa/logs/dusk-life/`).
- Follow-up DONE `f018f02`: `data/buildings.json` "color" (22) and `data/idle_fx.json` colours (6) are Dusk colours; `check_code_colours.py` checks both files now (28 failed first). Graded mapper, keeping meaning: market gold2, pennant red3, glints white/fog2, archery green3, research cold2. test_code_colours 9, idle_fx 112, phone_deck 342, phone_deck_states 309, map_editor_ui 637, economy 81: 0 failed.
- `faa6c15`: `tests/perf_probe.gd --ruins` (ruins on, camera on the first ruin) for the ruins perf.
- 09:42 free RAM fell to ~400 MB for a few minutes (Windows maintenance in taskhostw, 3.8 GB); back to 4,150 MB by 09:48.

| Job | Worktree | Branch (from `faa6c15`) | APPDATA | Tab | Brief | Launched |
|---|---|---|---|---|---|---|
| C-units | `ck_dusk_units` | `dusk-units` | `ck_dusk_units_appdata` | c1 "dusk C-units" | `jobs/C-units.md` | ~09:50 |
| C-weather-fx | `ck_dusk_weatherfx` | `dusk-weatherfx` | `ck_dusk_weatherfx_appdata` | c2 "dusk C-weatherfx" | `jobs/C-weather-fx.md` | ~09:51 |
| C-ground | `ck_dusk_ground` | `dusk-ground` | `ck_dusk_ground_appdata` | c3 "dusk C-ground" | `jobs/C-ground.md` | ~09:53 |

Resume one after a power-off (check `git -C <worktree> status` / `git log` and its JOB_REPORT.md first):
```powershell
& 'C:\Users\jamie\.local\bin\game-dev.bat' --in 'C:\Users\jamie\Documents\Projects for Deepseek\ck_dusk_units' --continue -z 'Carry on with C:\Users\jamie\prompts\ck-dusk\jobs\C-units.md from where you stopped. Your worktree is ck_dusk_units, branch dusk-units, APPDATA ck_dusk_units_appdata.'
```
```powershell
& 'C:\Users\jamie\.local\bin\game-dev.bat' --in 'C:\Users\jamie\Documents\Projects for Deepseek\ck_dusk_weatherfx' --continue -z 'Carry on with C:\Users\jamie\prompts\ck-dusk\jobs\C-weather-fx.md from where you stopped. Your worktree is ck_dusk_weatherfx, branch dusk-weatherfx, APPDATA ck_dusk_weatherfx_appdata.'
```
```powershell
& 'C:\Users\jamie\.local\bin\game-dev.bat' --in 'C:\Users\jamie\Documents\Projects for Deepseek\ck_dusk_ground' --continue -z 'Carry on with C:\Users\jamie\prompts\ck-dusk\jobs\C-ground.md from where you stopped. Your worktree is ck_dusk_ground, branch dusk-ground, APPDATA ck_dusk_ground_appdata.'
```

- Ruins perf DONE (`perf_probe --ruins`, `dusk` `faa6c15`, real window, night, Lights = Full, logs `ck-qa/logs/dusk-followups/perf_*.log`): zoom 1 camera on a ruin 1.86 ms / 58 calls vs city view 1.66 ms / 57; zoom 0 1.77 ms vs 1.74 ms; the Ruins node itself saves 2 draw calls when hidden; 6 more units (the skeletons). Within the non-light Wave C budget (+4 calls, +0.3 ms). Jobs were starting up on the PC at the same time.

- Docstring check (Jamie, 2026-12-19: weaker models' comments are claims nothing tests). Every `##` line the Dusk pass added to `scripts/` (1,191) checked: `ck-qa/tools/doc_check.py <repo> 0f3df27 dusk` finds every backticked / snake_case / `Name.member` / `func()` name and every path in them in the code (0 missing; it does flag an injected fake); numbers next to constants match; the long headers of torches, life_fx, ruins, night_lights, weather, transition, save_icon, inspect, hud_fade, tap_ring, weather_hud read against their code and data. Three wrong claims corrected in `2c34c6d` (crackle in tools/make_sfx.py, the smoker's double hash, crows also skip storms). Review step from now on: run `doc_check.py <repo> <job base> <job head>` on each job before landing it, and read its new headers against the code.
- Helper scripts kept in `ck-qa/tools/`: `suites.sh` (named suites), `sim_matrix.sh` + `sim_compare.py` (every sim x every weather, compared with `ck-qa/logs/dusk-weather/matrix`), `doc_check.py`.

Landing (2026-12-19, ~10:30 on):
- C-weather-fx landed `f9d34de` (job gate 129 suites, 10,939 passed, 0 failed; after merging dusk the 8 touched suites 0 failed; storm perf +0.19 ms / +1 call). Its three questions answered: the `sfx.gd` loop API and the one-slot `night_lights.gd` change are fine; Look.effects off does not mute the loops (sounds stay behind the Sound settings). Found in review: the loops kept playing under the pause menu (Sfx is PROCESS_MODE_ALWAYS); fixed `51efdaf` (loop players PAUSABLE, seen failing first).
- C-ground: merged dusk in its folder (`6d7cdaa`, PROGRESS.md conflict only, both sections kept), `decor_for` (a name that exists nowhere) corrected to terrain_view.gd `decor_at`, make_sprites.py no change, gate running (`ck-qa/logs/dusk-ground/gate-6d7cdaa`). Questions answered: shore buildings not reflected, ring top open, GroundLook name and meadow dither place all fine as built.
- C-units: job gate running; sims before/after identical (only Godot's exit leak counts differ); hit-stop writes only its own `holds` table; the rewritten unit drawing keeps the select/target marker, the left-facing mirror and the wolf tail flick.
- C-ground landed `e0c00df` (gate on the merged tree `6d7cdaa`: 130 suites, 11,121 passed, 0 failed, rc 0; after landing dusk_ground 182, dusk_weatherfx 180, sfx 160, trees 117 all 0 failed).
- C-units landed `800df31` (merge of `917df4c`). Merged dusk in its folder: PROGRESS.md (both kept) and `tools/sprite_hashes.json` (regenerated by make_sprites.py; equals a clean three-way merge, 1,312 entries, none changed on both sides; no sprite changed). Gate on `917df4c`: 131 suites, 11,350 passed, 0 failed, rc 0. dusk's tree after the landing is byte-identical to `917df4c`'s (`6a675eb`), so this is the final gate on dusk.
- Sims with weather on the final tree (`917df4c` = dusk): all 8 sims x 6 weathers (`ck-qa/logs/dusk-final/matrix-917df4c`) match the 12-18 baseline line for line once run times are ignored; known reds unchanged (north_raid_sim FAIL, wolf_sim --job=gather "never Frost Warden").
- Job worktrees, branches and appdata all removed (weatherfx, ground, units; the stuck empty ck_dusk_ground folder too). Only the throwaway `ck_dusk_probe` / `dusk-probe` is left (used as the "before" for the final perf, detached at faa6c15).
- Night perf, Lights = Full, every map, zoom 1 and 0, real window, two alternating passes vs `faa6c15` (`ck-qa/logs/dusk-final/perf`, script `ck-qa/tools/perf_all.sh`): meadow 1.70 / 1.87 ms, greycrag 3.54 / 3.82, ashfall 1.68 / 1.86, glacier 3.37-3.44 / 3.37; the C wave added +0.21..+0.44 ms and +0..+8 calls. No default lowered.
- Web export of `a2edd79` first try: `index.pck` 2,946,340 B, sha256 `57adf421611452f2cb008bd529591dd5413c7bbd92c8f3aa2d867cc17bead52b`.
- `tests/phone_portrait.js` (not run since 12-14): first 654 passed / 14 failed. Causes: the first start skips the start screen by design since `2105229` (12-14), and the deck-frame check wanted the old gold (230,191,62); iPhone SE's Load game steps failed once under load and passed alone. Test updated `d915ce0` (first start checked as the meadow tutorial, later starts still tap Start game 4/4; gold2 read from the palette). Rerun on the same build: **694 passed, 0 failed**, 0 console errors. Port 8766 only, server stopped.
- Preview: site `preview/dusk` `c79be7e` pushed.
- Go live: local `main` had 2 night-shift commits (`ddd4a65` test-only, `a586b40` docs) not in dusk: merged main into dusk (`a335646`, PROGRESS.md kept both), test_scene 40, test_live_production 18, test_map_editor_play 103, window_switch 61, settings 48 all 0 failed; no game file differs from the gated / exported trees. `main` <- `dusk` merge `320fcda`; `docs/LOOK_RESEARCH.md` section 8 reworded so the mood reference is not named in the public repo (`82e9ca9`); pushed `0f3df27..82e9ca9`. Site `main` `79f7fc2` pushed; SERVED pck 2,946,340 B, sha256 `57adf421...` = export (served index.html identical) at 11:38.
- Release v0.10.0: `python tools/make_release.py` on `82e9ca9` (import first), zip 40,069,161 B sha256 `e482c23228929cbb5b694316ac458def160ef43424c12ac8b78b6da7d9f260fb`; exe and `-- --editor` boot headless clean (scratch APPDATA). https://github.com/Kazuta4545/CornerKingdoms/releases/tag/v0.10.0 (Latest), asset downloaded back: hash matches.
- CHECKPOINT.md and CLAUDE.md "What is open" updated. The Dusk pass is done.

Open points for Jamie (left as they are, from C-torches): Meadow's camp sits in the build band, so it gets braziers but no random torches; torches placed by hand in the map editor may stand in the build band.
