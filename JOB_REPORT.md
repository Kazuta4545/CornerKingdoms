# JOB_REPORT: Dusk B-lights (K15)

## 1. Commits

- `b50ef53` feat(lights): Lights setting Auto/Full/Simple/Off with [look] lights and lights_cap
- `caeeea9` feat(lights): real 2D lights at Full/Simple, normal maps, stepped light(), unit rim, Auto fallback
- `f6e4d2f` feat(lights): tune the night light pass (night_lit table, world modulate, fog2 rim) and the web lights check
- (this report's docs commit: PROGRESS.md section)

## 2. What changed

- **Settings (`scripts/settings_store.gd`, `scripts/look.gd`, `scripts/pause_menu.gd`)**:
  Settings > Graphics > Lights cycles Auto -> Full -> Simple -> Off (`Look.LEVELS`, button text
  Auto/Full/Simple/Off, `press_lights`; a hand-picked level turns Auto off). settings.cfg
  `[look] lights = "auto"/"full"/"simple"/"off"` and `[look] lights_cap = "simple"/"off"` (what Auto
  stepped down to). Upgrade: old `[display] lights = true` reads as Auto, `false` as Off; junk ->
  Auto. `Look.apply` resolves `lights_now` (Auto = Full on a desktop / the web on a non-touch device,
  Simple on a touch device, or the saved cap; `Look.touch_override` lets tests pick the device);
  `Look.step_down()` Full -> Simple -> Off, never back up. `Look.lights` stays the master switch for
  the S5 light look (pools, glows, windows, motes: on in every level, Off included) so the Stage L
  glow/window/mote code and its suites are untouched by the new levels.
- **Light sources (`scripts/lights.gd`)**: `collect` now tags every source with a kind, its light
  colour (from Dusk palette ramp names in data `lights_pass.colors`: ember fire/window/lava, ice,
  curse) and whether it may be a real light (windows are glow-only). New sources: the wolf's forms
  (Frost Warden = ice glow, Night Pelt = curse glow, at the wolf unit, `wolf_radius` 24, in the
  existing glow atlas). Every light-giving building kind is a row in data `lights` (no file change
  needed for a future forge / brazier / torch kind: {"radius","down","fire","kind"}).
  Static helpers `real_cap`, `shadow_cap`, `choose_real` (nearest to the camera centre win; the
  nearest fires among the pick cast shadows, never windows). In Full/Simple the chosen sources are
  drawn by the real lights and their glow sprite is skipped; the rest stay glow sprites.
- **Real lights (`scripts/night_lights.gd`, new)**: a pool of 16 PointLight2D (64 x 64 smooth radial
  disc texture, `height` 24, `texture_scale` = pool radius x `real_radius` / 32), a pool of up to 96
  LightOccluder2D (building footprints, grown tree tiles, rock objects near the view, nearest the
  centre first, capped by data `occluders.max`), a CanvasModulate (a child of main, straight on the
  world canvas: nested under a Node2D it is not picked up) darkening the world with the phase's
  data `modulate` colour (white by day), the stepped `light()` ShaderMaterial
  (`assets/shaders/stepped_light.gdshader`, the probe's 4-band formula) on every world
  CanvasItem with no material of its own, the unit rim material (`assets/shaders/unit_rim.gdshader`:
  fragment adds a 1 px cold rim on the top-left silhouette edge, plus the same stepped `light()`)
  on the army, walkers and carriers, and `Tex.normal_maps` (Full only). Full: 16 real, 4 shadows;
  Simple: 6 real, 0 shadows, no occluders, no normal maps; Off: nothing (no light, white
  modulate, no material, plain textures). At day (glow 0) the lights hide and the rim is 0.
  Flicker: glow sprites keep the Stage L `flicker` levels; real fire lights step through
  `lights_pass.flicker` [1.0, 0.86, 0.72] at `flicker_hz`; both stop under Reduce motion.
- **Day / night hand-off (`scripts/day_night.gd`)**: owns `night_lights`; passes the level and the
  glow plan; while real lights are on the screen shader's own pools go off (`pool` 0,
  `light_count` 0), the night phase uses the new `night_lit` palette table (built by
  `tools/make_day_night_luts.py`: lum 0.92, chroma 0.86, cold tint - a palette mapping that does not
  take the dark night lean out again so the light pools and the rim stay readable; the darkness is
  the CanvasModulate), and the world is redrawn when the normal maps switch. Off uses the unchanged
  night table, pools and glows: pixel-identical to the pre-B-lights build (checked in the shot
  script). `_auto_tick` feeds the Auto fallback with real seconds; a step saves the cap and shows
  `Lights: <Simple|Off>, to keep the game smooth` through `main.show_message` (5 s).
- **Auto fallback (`night_lights.auto_tick`)**: data `lights_pass.auto`: 8 s warm-up, then the mean
  frame time of each 4 s window; above 25 ms step down one (`Look.step_down`), at most once per 10 s
  (a fresh warm-up after a step), never back up; only while the setting is Auto.
- **Normal maps (`scripts/tex_cache.gd`, `tools/sprites/normals.py`, `tools/make_sprites.py`)**: `Tex.tex`
  returns a CanvasTexture (diffuse + normal) for `res://assets/sprites/...` files that have
  `assets/sprites_n/<rel>_n.png` while `Tex.normal_maps` is on. `normals.py` writes those for every
  png under buildings/, objects/ and units/ (240 files, committed with their .import): a bevel from
  the silhouette alpha plus a gable roof-slope hint over the top half of building sprites. They live
  under `assets/sprites_n/` (not `assets/sprites/`, so the palette check stays palette-only; not in
  `sprite_hashes.json`). Run with `python tools/make_sprites.py normals` (also last in "all").
- **Tests / tools**: `tests/test_lights.gd` extended (see 3); `tests/test_look.gd` rewritten for the
  four-way Lights row and the upgrade; `tests/dusk_lights_shot.gd` (new); `tests/perf_probe.gd` gained
  an optional `--lights=full|simple|off`; `tools/web_perf/lights_web.gd` / `.tscn` /
  `lights_chrome.js` (new, web check harness under the .gdignore'd tools/web_perf).

## 3. Tests

New checks in `tests/test_lights.gd` (all run headless, 166 checks, 0 failed): lights_pass data
(16/6 real, 4/0 shadows, Dusk ramp colour names, auto numbers, night modulate, wolf radius in the
atlas, night_lit table exists); every light-giving building kind in data `lights` is a real
building type, placed, and gives a source at its centre with its radius/fire/colour (windows
glow-only); caps with 100 sources: Full 16, Simple 6, Off 0, nearest win, shadows exactly on the
nearest 4 fires at Full and never windows, none at Simple; levels on the real town (Off no real
light/shadow/occluder/normal map and shader pools on; Simple 1..6 real, no shadows/occluders/normals
and material+rim on; Full 16/4/occluders/normals; day at Full no lights no darkening); normal maps
(CanvasTexture at Full, every building/tree/rock/unit sprite has a *_n.png of the sprite's size with
a roof slope, plain textures at Simple/Off); unit rim material on the army at night, rim > 0.5 at
night, 0 by day, stays at Simple, removed at Off; Auto fallback on a fake clock driven through
`day_night._auto_tick` (12 s fast frames no step; slow frames step Full->Simple at the 4 s window;
the message line and the saved cap; no second step within 10 s; then Simple->Off once; never back
up; a hand-picked Full never steps; a saved cap is the next launch's start); Reduce motion stops the
real fire lights' flicker.
`tests/test_look.gd` (61 checks): store defaults, [look] lights/lights_cap round trip, old [display]
lights true->Auto / false->Off, junk values, no [display] lights key written, desktop Auto=Full,
touch Auto=Simple, cap start, step_down order and no step by hand, the Lights row cycles
Auto/Full/Simple/Off with save and Look.revision, the other three rows unchanged.
Existing checks changed (design change, not deleted): test_lights' old "Lights off = no glow / no
pools / no windows" section now pins the Off level's S5 look (pools and windows on) plus
`Look.lights = false` -> no glow as before; it also checks Full replaces the shader pools.
`tests/dusk_lights_shot.gd` (real window): PASS day Full == Off and Simple == Off (pixel-identical),
PASS Off == the pre-B-lights reference at day, dusk and night (0 pixels differ; reference captured
from commit ec2344e with the same frozen script), PASS night Full and Simple differ from Off,
PASS the Full/Simple/Off counters.
Suites run: test_lights 166/0, test_look 61/0, test_day_night 134/0, test_night_ambience 37/0,
test_settings 48/0, test_menu 76/0. Full gate summary: (see 6).

## 4. Perf (perf_probe, real window, --levels=1 --night)

Baseline = starting commit ec2344e (before any lights code), same commands.
- meadow zoom 1: before 1.44 ms / 56 calls -> Full 1.54 (+0.10) / 53 (-3); Simple 1.40 (-0.04) / 53;
  Off 1.42 (-0.02) / 53.
- glacier_teeth zoom 0: before 2.98 ms / 194 calls -> Full 3.00 (+0.02) / 195 (+1); Simple 2.74
  (-0.24) / 195; Off 3.01 (+0.03) / 195.
Budgets: Full +1.0 ms / +12 calls, Simple +0.4 / +6, Off +0.2 / +3: all met.
Web check (headless Chrome, SwiftShader, meadow zoom 1, Off and Simple in one run): (see 6).

## 5. Screenshots (C:/Users/jamie/prompts/ck-dusk/shots/lights/)

- LW_<map>_night_full|simple|off.png (+ _2x) for meadow, glacier_teeth, ashfall_caldera
- LW_meadow_day_<level>.png, LW_meadow_dusk_<level>.png
- LW_meadow_night_units_full|simple|off.png + crop_units_*.png (soldier + raider in the dark)
- LW_phone_day|night_<level>.png (iPhone 13 portrait)
- ref/det_day|dusk|night.png (the pre-B-lights reference frames)

## 6. Not verified

- web export / headless Chrome row: (filled at the end)
- real phone, Firefox, a long play.

## 7. Questions

- None blocking. Note: there is no forge or brazier building type in data/buildings.json yet; the
  lights table already accepts any kind with {"radius","down","fire","kind"}, so C-torches and later
  buildings only add data rows (test_lights fails if a row names a kind that is not a building type).
- Note: the lights pass keeps `Look.lights` as the master switch for the S5 light look (pools,
  glows, windows, motes) because Stage L's suites and Off = today's pools rely on it; the four-way
  level lives in `Look.lights_now` / `Look.real_lights()`.
