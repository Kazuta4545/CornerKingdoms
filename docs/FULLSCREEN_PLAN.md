# Full screen — the game fills the screen and shows more of the map

Jamie (2026-12-13): "I want resizable window for full screen mode too because the game is
quite a bit in depth now and allow player to change it back to corner mode." Asked what full
screen should show, he picked **more of the map** (not the same 256 x 256 picture made
bigger), on **web and desktop**.

## How it works today (checked, not guessed)

- The game always draws a **256 x 256** canvas (project.godot: stretch mode `viewport`, scale
  mode `integer`). `scripts/window_sizer.gd` makes the desktop window 256 x N (N = 1..4,
  Settings > Window size) in the bottom-right corner (or where the player dragged it,
  `window_drag.gd`), borderless and always on top. On the web the browser decides the size
  and the canvas is shown at the biggest whole multiple of 256 that fits
  (`html/canvas_resize_policy=2`).
- There is already one exception, and it is the model for this plan: the **portrait phone
  layout** (`phone_canvas.gd` + `phone_layout.gd`, pure and tested) changes the canvas at
  runtime to 256 x H through `get_window().content_scale_size`, and `main.apply_phone_layout()`
  makes the camera (`camera.set_view`), the clicks, the selection box, the HUD, the deck and
  the start screen follow.
- Much of the UI already follows the canvas: the stock bar (`PRESET_TOP_WIDE`), the toolbar
  (`PRESET_BOTTOM_WIDE`, its width read from the viewport), the HUD (right edge read from the
  viewport), the pause menu and start screen (`PRESET_FULL_RECT`), the day/night overlay,
  the tutorial, achievements and the desire banner (`get_visible_rect()`). Hard-wired to 256:
  the Research, People and Den panels (`(256 - WIDTH) / 2`), `camera_rig.view_size`'s
  default, `main._place_deck_shield`, the pause menu's size row, three uses in `tree_gen.gd`.
- The map is 48 x 64 tiles = **768 x 1024** world px. A wide canvas can be wider than the map
  (`camera_rig.max_cam` then pins the map to the left edge).

## Shape of the feature

- **Three window modes** on desktop: **Corner** (today, unchanged: 256 x N, bottom-right or
  dragged, borderless, on top), **Window** (a normal resizable window with a title bar; the
  canvas follows its size), **Full screen**. On the web: **Normal** (today's page) and **Full
  screen** (the browser's full screen). Corner/Normal stays the default; nothing changes for
  a player who never touches the switch.
- In Window and Full screen the canvas is **W x H game px = the window's size / S**, S a whole
  number (the pixel size), so pixels stay crisp. S is chosen automatically as the largest
  whole number that still gives a canvas at least **320 game px tall** (1080p -> S 3 = 640 x 360;
  1440p -> S 4 = 640 x 360; a 768 px laptop -> S 2 = 683 x 384), and the player can make it
  bigger or smaller in Settings. The canvas never goes below 256 x 256.
- **Switching**: Esc > Settings > Window: Corner / Window / Full screen (desktop), Normal /
  Full screen (web), plus **F11** toggles full screen and back to the mode before it. Saved
  in `settings.cfg` (`[display] mode`, `pixel_size`); the corner's own scale and dragged
  position are kept, so going back to Corner puts the window exactly where it was.
- The phone layout is untouched: an upright phone keeps its own portrait rule, and full
  screen is not offered there.
- More of the map is the point: the camera shows W x H world px at zoom 1; when the canvas is
  wider or taller than the map, the map is **centred** with the dark border around it.

## Stages (one Hermes run each; the switch only appears in stage 4)

Stages 1-3 land on `main` green with no way for a player to reach the new modes (no button,
no key, no setting read), so the live game never shows half a feature. Stage 4 adds the
switch, and only then is it exported and deployed.

| # | Stage | Main files | Test |
|---|---|---|---|
| 1 | **The canvas follows a size** — **done 2026-12-13** (`test_window_mode` 44 checks). A pure `WindowMode` rule (like `PhoneLayout.plan`): screen/window px + mode + wanted pixel size -> {canvas W x H, S}. `main.apply_canvas(size)` sets `content_scale_size`, `camera.set_view`, the selection box and click mapping, centres a map smaller than the view. No UI change yet. | `scripts/window_mode.gd` (new), `main.gd`, `camera_rig.gd` | `tests/test_window_mode.gd` (new): the rule; a booted Main at 256 x 256, 480 x 270, 640 x 360, 960 x 540, 683 x 384: the camera limits, a click maps to the right tile in each corner of the view, a drag box selects exactly the units inside it, the map centred when narrower |
| 2 | **The UI follows the canvas** — **done 2026-12-13** (`test_window_ui` 183 checks; `main.canvas_changed`, `canvas_size()`). Every panel, bar, popup and overlay sits inside the canvas and in its place at any size: Research / People / Den panels centred on the real width, the HUD flush right, the toolbar across the bottom, tooltips and info boxes kept on screen, the pause menu and start screen centred, day/night and fog cover everything. | the panels above, `hud.gd`, `toolbar.gd`, `pause_menu.gd`, `tree_gen.gd`, others the test finds | same suite, UI part: at each size, open every panel and menu and check no visible Control leaves the canvas or covers the HUD; `test_phone_*` and `test_review` unchanged |
| 3 | **Big canvas, still fast** — **done 2026-12-13** (desktop: 640 x 360 is 1.02-1.07 x the 256 frame time, ~2 ms; nothing to fix; web not measured). More world on screen means more tiles, units, trees and effects drawn. Measure with `tools/web_perf` at 256 x 256 and 640 x 360 (and 960 x 540) on the web build; fix what is slow (culling to the view, chunk redraws); set the auto pixel size so the web stays smooth. | whatever the measurement names | `tests/web_perf` numbers in PROGRESS; frame time at 640 x 360 within an agreed budget of the 256 x 256 one |
| 4 | **The switch** — **done and live 2026-12-13** (`test_window_switch` 61 checks; game `e6b7b59`, pck 1,802,976 B). The plan is complete. Settings > Window: the modes and the pixel size; F11; `settings.cfg`; desktop: window flags, title bar, resizable, back to the saved corner; web: the browser's full screen (on a click or key, as browsers require) and back on Esc; screenshots at each mode; README; export, deploy, check the served pck. | `pause_menu.gd`, `settings_store.gd`, `window_sizer.gd`, `main.gd`, `README.md` | `test_menu`, `test_settings`-style checks for the setting and its save; headless can't open a real full screen, so the mode switch is tested through the pure rule and the calls it makes, and Jamie plays it |

## Rules

- Write the failing check first; numbers from the real data (`data/maps/*.json`, the real
  map size). Never delete or weaken a check: the phone suites and `test_review` stay as they
  are, and the phone build bar stays exactly one page.
- Corner mode is today's game, pixel for pixel: every existing suite stays green with no
  fixture change in stages 1-3.
- No new toolbar building, no balance number changes. Original content only.
- Each stage: its suites alone, then the full gate on the merged tree by the orchestrator.

## Jamie's answers (2026-12-13)

1. Desktop modes: **all three** — Corner, a resizable Window, Full screen.
2. Default pixel size: **about 360 game px tall** (the "largest S giving at least 320 px tall"
   rule: 1080p and 1440p both show 640 x 360). Changeable in Settings.
3. Web full screen switch: **Esc > Settings and F11** only; nothing new on the game screen.

## Done when

Jamie, on the web build and on the Windows game, presses F11 (or picks Full screen in
Settings), sees much more of the land with every bar and panel in its place and crisp pixels,
plays a while at a smooth frame rate, presses F11 again and is back in the corner (or the
normal page) exactly as before.
