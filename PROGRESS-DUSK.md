# PROGRESS-DUSK: the Dusk pass (gloomy palette, real lights, torches, weather, UI feel)

Prompt: `C:\Users\jamie\prompts\ck-dusk\00-passover.md` (+ `01-job-rules.md`, `02-download-review.md`).
Orchestrator: Claude Code (Opus) session started 2026-12-18 from Jamie's session `local_831919aa`.
If this session restarts: read this file first, continue from the first unfinished step, and never
relaunch a job whose worktree already has commits without reading its JOB_REPORT.md.

## State

| Step | What | Owner | Branch / folder | Status |
|---|---|---|---|---|
| 1 | Set up `dusk`, merge research docs, gate, perf baseline | Opus | `dusk` / `ck_dusk` | in progress (branch made `b1a64ba`, imported x2, gate running) |
| 2 | Light probe (+ checkpoint 2, phone) | Opus | `dusk-probe` / `ck_dusk_probe` (throwaway) | native + Chrome done; Firefox next; site `preview/dusk` `7995e2a` committed locally, waiting for Jamie's yes to push |
| 3 | Split the sprite maker | Hermes A-split, Opus review | `dusk-split` / `ck_dusk_split` | MERGED `8152965` (I re-ran: old and new maker byte-identical, pixels identical to HEAD) |
| 4 | Palette candidates (+ checkpoint 1) | Opus | `ck_dusk` `tools/palette_candidates.py`, `tests/dusk_palette_shot.gd` | candidates A/B/C built, all pass readability; sent to Jamie, waiting for his pick |
| 5 | Pixelorama download + steps | Opus | `C:\Users\jamie\Tools\pixelorama\` | waits for Jamie's yes (see K1) |
| 6 | A-ui (+A-grid), A-select, A-weather | Hermes | `dusk-ui`, `dusk-select`, `dusk-weather` | briefs written |
| 7 | Wave A review + merges | Opus | `dusk` | - |
| 8-10 | Wave B: palette, lights, checkpoint 3 | Opus + Hermes | - | - |
| 11-16 | Wave C | Hermes + Opus | - | - |
| 17-20 | Gate, export, preview, go live | Opus | - | - |

## Running Hermes jobs

| Job | Worktree | Branch | APPDATA | Terminal tab | Launched | Last seen |
|---|---|---|---|---|---|---|
| A-weather | `ck_dusk_weather` | `dusk-weather` | `ck_dusk_weather_appdata` | "dusk A-weather" (c1) | 12:19 | 12:19 |
| A-select | `ck_dusk_select` | `dusk-select` | `ck_dusk_select_appdata` | "dusk A-select" (c2) | 12:21 | 12:21 |
| A-ui | `ck_dusk_ui` | `dusk-ui` | `ck_dusk_ui_appdata` | "dusk A-ui" (c3) | 12:22 | 12:22 |
| A-split | `ck_dusk_split` | `dusk-split` | `ck_dusk_split_appdata` | "dusk A-split" (c4) | 12:25 | 12:25 |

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
  - Firefox and Jamie's phone: pending.

## Downloads

| Tool | Version | URL | Size | sha256 | My verdict | DeepSeek verdict | Jamie | Done |
|---|---|---|---|---|---|---|---|---|
| Pixelorama | v1.2.4 (2026-11-03) | https://github.com/Orama-Interactive/Pixelorama/releases/download/v1.2.4/Pixelorama-Windows-64bit.zip | 41,983,957 B | published: 8ce63c264338b88fd36527f8edb3b7f6bba614d92451efc406ef7ce45b41da85 | SAFE: official GitHub org releases, MIT licence, free, no account; Windows portable zip | SAFE, same source (`prompts/ck-dusk/downloads/Pixelorama-verdict.md`); notes: unsigned exe, SmartScreen may warn | asked 2026-12-18 | no |

## Jamie's checkpoint answers

- Checkpoint 1 (palette): -
- Checkpoint 2 (phone fps): -
- Checkpoint 3 (mid-pass preview): -

## Next

- Baseline gate result, perf baseline, launch Wave A jobs, light probe.
