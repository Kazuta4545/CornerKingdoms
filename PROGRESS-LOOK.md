# PROGRESS-LOOK: look research run (2026-12-18)

Brief: `C:\Users\jamie\prompts\ck-look-research.md`. Output: `docs/LOOK_RESEARCH.md` (copy in
`C:\Users\jamie\prompts\ck-look\`). Branch `claude/happy-mayer-6e9a0d` (worktree), from `main`
`f8251a8`. Research only: no game code, sprite, export or deploy change.

## State

| Step | What | State |
|---|---|---|
| 1 | Hermes web test | done |
| 2 | Renderer limits table | done |
| 3 | DeepSeek brief + launch | done (one run, ~9 min, no resume) |
| 4 | Inventory (Gemma) + screenshot audit | done |
| 5 | Claude research: Animation, Sprite and colour craft, Shaders and post | done |
| 6 | Check DeepSeek's entries and links | done |
| 7 | Merge, Top 10, staged plan, Jamie's calls | done (46 entries) |
| 8 | Gemma checker, clean run | done (rewritten by Claude; clean) |
| 9 | Commit, copy | done |

## DeepSeek job

- Folder `C:\Users\jamie\prompts\ck-look\`, brief `deepseek-brief.md`, terminal tab "hermes web test"
  (c1), `hermes.exe` PID 17932, launched 2026-12-18 by `game-dev --in "C:\Users\jamie\prompts\ck-look" -z "Read the file ...deepseek-brief.md and carry out the task. Report in JOB_REPORT.md."`.
- Watched by a background wait on the PID (no polling loop in the conversation).
- Result: `hermes.exe` exited 08:19:02 after about 9 minutes, **one run, no resume needed**. It wrote
  `deepseek-candidates.md` (86,564 bytes, 33 entries: 12 Particles, 11 World life, 10 UI; UTF-8, no BOM)
  and `JOB_REPORT.md` (16 searches, about 50 pages read by `curl.exe` GET with an inline tag stripper).
  It says its "Seen in" game names are general knowledge and YouTube talk content is unverified. It
  wrote nothing in the repo (one read-only `git status`).

## Step 1: can DeepSeek search the web?

- Ran the read-only test. It answered with its tool name `web_search` (backend DuckDuckGo / ddgs) and
  three links: `https://codemanu.itch.io/smear-fx`, `https://www.slynyrd.com/blog/2018/9/8/pixelblog-9-melee-attacks`,
  `https://www.reddit.com/r/PixelArt/comments/uyelij/smear_frames_for_a_pixelart_animation/`.
- Its page reader `web_extract` failed: "the configured backend (ddgs) is search-only and no extract
  backend is set". So DeepSeek can **search** but cannot open pages with its own reader.
- Decision: DeepSeek keeps its three categories (it can search). Its brief lets it read a public page
  with one read-only `curl.exe -sL` GET that writes no file (no POST, cookies, logins or forms), and
  otherwise mark a link `(search result, not opened)`. I open every link it gives in Step 6, so the
  "link someone actually opened" rule is met by my check either way. No Hermes config was changed.
- The three test links: checked in Step 5 (see below).

## Step 2: renderer limits (Godot 4.7 docs, all pages opened at docs.godotengine.org/en/4.7/)

| Feature | gl_compatibility in Godot 4.7 | Source page | Status |
|---|---|---|---|
| canvas_item shaders (fragment, vertex, TIME, UV, TEXTURE_PIXEL_SIZE, SCREEN_UV) | Yes; no built-in is marked unavailable in Compatibility (only `SCREEN_TEXTURE`, removed in Godot 4 for `hint_screen_texture`) | shader_reference/canvas_item_shader.html | verified in docs |
| Screen reading (`hint_screen_texture`) | Yes ("Screen texture: Supported"). The first reader in 2D makes one full-screen copy; later readers reuse it unless a BackBufferCopy makes another. `day_night.gdshader` already reads the screen once. | rendering/renderers.html, shaders/screen-reading_shaders.html | verified in docs |
| BackBufferCopy | Yes, whole screen or a rect; each copy costs | screen-reading_shaders.html | verified in docs |
| CanvasGroup | Yes; draws its children as one item through a built-in shader that reads the backbuffer; a Material on it replaces that shader; children with clip_children misbehave | classes/class_canvasgroup.html | verified in docs (no Compatibility caveat); phone cost unverified |
| CanvasModulate | Yes; tints a whole canvas, one per canvas | classes/class_canvasmodulate.html | verified in docs |
| CPUParticles2D | Yes, "near-feature parity" with GPU particles, better on low-end / GPU-bound | 2d/particle_systems_2d.html (page banner: not yet updated for 4.7) | verified in docs |
| GPUParticles2D | Yes, but **particle trails** and **particle SDF collision** are "Not supported" in Compatibility | renderers.html | verified in docs; iPhone Safari unverified |
| 2D HDR (`use_hdr_2d`) | **No** (Compatibility is RGBA8, low dynamic range) | renderers.html | verified in docs |
| Glow (WorldEnvironment) | "Supported", but "a different implementation with some properties being unavailable" (no glow_levels, normalized, strength, blend mode, mix, glow_map; always Screen blend); 2D needs `glow_hdr_threshold` below 1.0 | renderers.html, classes/class_environment.html | verified in docs; glow with a Canvas background on web / phone unverified; a full-screen pass |
| MSAA 2D | No (irrelevant for pixel art) | renderers.html | verified in docs |
| PointLight2D / DirectionalLight2D, normal + specular maps | Docs state no Compatibility limit | 2d/2d_lights_and_shadows.html | verified in docs; **against Jamie's cheap-light choice** |
| Custom `light()` in a canvas shader | Documented, no Compatibility note | canvas_item_shader.html | unverified |
| Compute shaders, RenderingDevice | No | renderers.html | verified in docs |
| Debanding, FXAA/SMAA/TAA, DOF blur, volumetric fog | No (not needed) | renderers.html | verified in docs |
| Web export | WebGL 2 only, Compatibility only ("Forward+/Mobile are not supported on the web platform"); single-threaded by default since 4.3; on mobile "CPU and GPU performance is at a premium" | export/exporting_for_web.html | verified in docs |
| Shader compile stutter on the web | Not covered by the web export page | — | unverified |

## Step 3: DeepSeek brief

- Written `C:\Users\jamie\prompts\ck-look\deepseek-brief.md`: goal, its three categories and topics,
  the Context (look today, renderer, the polish "Already have" list plus the ALIVE pass's breeze,
  grass tufts, building loops, rising sites, night motes and wolf effects so it does not re-propose
  them), the renderer table, every Rule, the 9-field entry format with "Researched by: DeepSeek",
  "every entry needs a link you opened; write the page title next to it", 25-35 candidates, repo
  read-only, write only `deepseek-candidates.md` and `JOB_REPORT.md`, UTF-8 without a BOM, save as it goes.
- Launched in the visible terminal tab with the exact Step 3 command.

## Decisions

- DeepSeek keeps its three categories (Step 1 shows it can search); curl GET allowed for page reading.
- DeepSeek reads the worktree `...\.claude\worktrees\happy-mayer-6e9a0d` (same commit as `main` `f8251a8`).

## Step 4: inventory and audit

- Gemma (`gemma-smart`) wrote one-line summaries of 11 scripts. All 11 at once returned HTTP 400 (input
  too large), so it ran in 3 batches.
- **What I had to correct in Gemma's output**: `impacts.gd` is not "spawning and animating effect
  particles": it plays sounds, the per-unit hit flash (baked `_w` frames), 1 px knockback, sprite effects
  (spark, dust, puff) and a 1 px Camera2D offset shake. `lava_pulse` corrected to "steps one palette step
  in a drifting wave". The other lines were accurate.
- Audit: 11 screenshots (9 in `screenshots/`, 2 polish shots); the 10 weakest spots and the
  techniques that fix each are section 1 of the doc.

## Step 5: Claude research

- 23 entries (7 Animation, 8 Sprite and colour craft, 8 Shaders and post), every link opened.
- Blocked (403) and not cited: Reddit, Medium (pixel-grimoire, thomaspalef, retronator), opengameart
  chapter 7, the moddb Innkeep page, gamedev.net LUT. codemanu "Smear FX" is a paid tool: not used.
- Licences: godotshaders pages used are MIT or CC0; "Pixelated dissolve with block size" is GPL v3 and
  marked reference only; "2D Rim Light" uses `light()` (against cheap light), idea only.

## Step 6: DeepSeek check (kept / dropped / fixed)

- Opened about 42 DeepSeek URLs: all load and show the claim, except: circle-wipe (HTTP 508, link
  removed), double-bar (partly: the drain needs outside code), SLYNYRD 43 (partly: no transitions),
  RMCAD (weak, general article), the Input page's web cursor limits (unverified).
- **Used 30 of 33**: they became the 23 entries D1-D8, W1-W9 and U1-U6 (some merged from two or
  three candidates), and 2 were merged into Claude's A4 and P4. 3 dropped.
- **Merged**: DeepSeek's hitstop into A4 (made draw-only: its version paused the sim step, which would
  move balance and growth sims); cloud shadows into P4 (inside the day/night pass, no new quad);
  speed-stretched sparks and building-fall ring into D1; footstep dust and footprints into D4; the two
  screen transitions into U2; overshoot pop and stepped slide-in into U1; the font entry's world-text
  outline into U3.
- **Dropped**: daylight pollen (low impact, overlaps the existing motes); the 9-slice bevel (frame.png
  already has it); the crisp-font settings (already in the game).
- **Fixed**: circle-wipe link removed; paid pages (fab.com Ambient Life, Pixel Dreamer Cozy VFX, pixor's
  tool) marked description only; rain-drop-floor marked "reads the screen texture, idea only";
  modular-environmental-particles marked as a GPU particles shader; game names tagged "(named on page)"
  or "(general knowledge)"; doubtful claims removed (Kingdom Two Crowns HP pips, Minecraft flocks,
  AoE IV, Islanders, Bad North, Slay the Spire, Factorio, Celeste dither wipes, Stardew fish jumps);
  W1's source swapped to SLYNYRD 25; Effort and Impact rescored on one scale.

## Step 7: merge

- 46 entries: Animation 7, Sprite and colour craft 8, Shaders and post 8 (Claude); Particles and effects
  8, World life and environment 9, UI and feel 6 (DeepSeek, checked by Claude). A4 and P4 are merges.
- Top 10: S3, S5, W8, P1, A1, S2, U3, A4, P4, U5. Five stages, riskiest (the screen pass) first.
- Engine claims rechecked on 2026-12-18 (web-fetch of the 4.7 canvas_item shader and CanvasItem
  pages): `COLOR` in `vertex()` is the vertex colour times the CanvasItem's modulate; `draw_texture`
  (modulate), `draw_texture_rect` (tile), `draw_texture_rect_region`, `draw_set_transform`,
  `draw_set_transform_matrix`, `draw_string_outline` all exist. The canvas_item page marks nothing as
  unavailable in Compatibility.

## Step 8: checker

- Gemma drafted `check_look_doc.py` (270 s). **What I had to correct**: it never closed an entry (each
  `#### ` line `continue`d before the end-of-entry block); `any(re.search(...))` would crash; field lines
  were matched but not stored; the Aseprite check looked at one line only and was case-sensitive;
  Sources skipped URLs already seen in entries, so entry links never printed; the Sources section was
  never left; categories printed in set order; Impact was checked by its first character. Rewritten
  with the same intent and saved as `C:\Users\jamie\prompts\ck-look\check_look_doc.py`.
- Tested on a broken copy (missing field, Effort XL, Impact 7, unknown category): all flagged, exit 1.
- `python -I check_look_doc.py docs/LOOK_RESEARCH.md`: 46 entries, 72 sources, "Problems: none" on the
  first run; Sources pasted into section 7; rerun clean.

## Step 9: commit and copy

- Committed `docs/LOOK_RESEARCH.md` and `PROGRESS-LOOK.md` on `claude/happy-mayer-6e9a0d`; not pushed,
  not merged. Copy at `C:\Users\jamie\prompts\ck-look\LOOK_RESEARCH.md`.
- Nothing in the game was changed, regenerated, exported, deployed or tested.
