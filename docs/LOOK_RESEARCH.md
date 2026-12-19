# Corner Kingdoms: look research

Written 2026-12-18 from the brief `C:\Users\jamie\prompts\ck-look-research.md`. **Research only:
nothing in the game was changed, regenerated, exported, deployed or tested.** This document is the
menu the next build prompts are cut from.

**Update, later on 2026-12-18:** Jamie answered section 6. His answers are in section 8 and
override two rules below: the palette will be expanded (darker, gloomy), and real 2D lights
(PointLight2D, normal maps, shadows) are allowed. The build prompts are in
`C:\Users\jamie\prompts\ck-dusk\`.

The rules every entry keeps:

- Same picture size: the 256 x 256 view, the same sprite sizes (units 11 x 12, tiles 16 x 16),
  nearest filter, pixel snap. "Better" means better pixels, frames and effects, never bigger art.
- Free tools only (Godot, Python + Pillow, Pixelorama, LibreSprite, Krita, GIMP, Lospec's free tools).
- No AI image or animation generators, not even as an option. Art stays drawn in code by
  `tools/make_sprites.py`, and every sprite entry says how it would be done there.
- Original art only: games are named for the technique, never copied or traced. Shader pages are
  used with their licence named; anything not MIT or CC0 is marked "reference only".
- Everything must run on `gl_compatibility` in Godot 4.7, on the web, on a phone. Engine features are
  marked "verified in docs" (a Godot 4.7 docs page says so) or "unverified".
- Jamie's cheap-light choice stands: no PointLight2D, normal maps or dynamic Light2D shadows. Light
  stays in the one full-screen `day_night.gdshader` pass and the stepped ADD glows of `lights.gd`.

Who did what: **Claude** researched Animation, Sprite and colour craft, and Shaders and post, opened
every link DeepSeek gave, merged, scored and planned. **DeepSeek V4.1 Flash** (one Hermes job) researched
Particles and effects, World life and environment, and UI and feel. **Gemma** (local, Agentern) wrote
one-line file summaries and the first draft of the checker script; both were reviewed and corrected.

How to read an entry: **Effort** S = a short session, M = a full session, L = several sessions.
**Impact** 1-5 = how much better the game looks on Jamie's phone. In "Seen in", "(named on page)"
means the linked page names that game; "(general knowledge)" means the researcher's own knowledge,
not checked on a page.

## 1. Current look audit

### Screenshots looked at

1. `screenshots/alive_s6_meadow.png`: meadow by day, after the ALIVE pass.
2. `screenshots/settlement_s6_full.png`: a full settlement.
3. `screenshots/trees_1_town_3x.png`: a town among trees, 3x.
4. `screenshots/alive_s6_glacier_teeth.png`: the tundra / glacier map.
5. `screenshots/biome_desert.png`: the desert biome.
6. `screenshots/wolf_orders_attack_3x.png`: wolf and soldiers in a fight, 3x.
7. `screenshots/alive_s7_wolf_fight.png`: wolf fight close up.
8. `screenshots/dungeon_lit.png`: the dungeon with its light pools.
9. `screenshots/phone_deck_497_3x.png`: the phone build bar, 3x.
10. `C:\Users\jamie\prompts\ck-polish\shots\L\L_desk_night_3x.png`: night on the desktop after the polish pass.
11. `C:\Users\jamie\prompts\ck-polish\shots\d2\d2_fight_day_3x.png`: a day fight after the polish pass.

Some files in `screenshots/` predate the December polish pass; where a spot below overlaps the
polish work it was checked against shots 10 and 11.

### The 10 weakest spots

1. **The ground reads as graph paper.** A 10 % black grid line (`COLOR_GRID_LINE` in
   `scripts/terrain_view.gd`) on every tile, and one ground tile repeated edge to edge.
   Fixed by: S3, W8, W4, W5.
2. **Grass speckle drowns the action.** Single-pixel flecks at the same size and contrast as units,
   sparks and arrows, so the eye has nowhere to rest. Fixed by: S3, W8.
3. **Lakes are hard rectangles.** One 2-frame water tile at 1.5 fps with straight edges.
   Fixed by: P1, S6, W3, P7.
4. **Night is a flat grey-blue wash, and the warm light pools turn lime green over grass.**
   Desaturate-then-multiply greys every colour the same way. Fixed by: S5, S8, P5.
5. **Snow and sand are washed out.** Their ramps sit at the top of the value range with little
   contrast, and night caps them flat. Fixed by: P5, S3, S1.
6. **One tree shape everywhere.** `tree_standing` repeated reads as wallpaper. Fixed by: S4, W9, P8.
7. **Fights are unreadable.** "3/12" HP digits and bars cover 11 x 12 units; hits have no weight.
   Fixed by: U5, U3, D1, A4.
8. **Units move stiffly.** A 2-frame walk where only the legs change, and one attack pose.
   Fixed by: A1, A2, A3, A5, A6, A7.
9. **Buildings look like stickers.** No ground contact, and a heavy full black outline.
   Fixed by: S2, S1, P8.
10. **Floating text and HUD numbers are low contrast.** "+0.8 Imp" in gold on green grass.
    Fixed by: U3, U6.

Extra: the dungeon is one grey ramp. Fixed by: P5 (a dungeon grade), S6 (torch cycling).

## 2. Already have

Nothing below is proposed again; entries in section 3 say "upgrade of" where they build on one.

- **Picture setup** (`project.godot`): 256 x 256 viewport, integer scale, nearest filter, snap 2D
  transforms and vertices, `gl_compatibility` on desktop and mobile. Pixelify Sans with antialiasing,
  subpixel positioning and hinting off (crisp-font settings are already done).
- **Palette** (`assets/palette/corner_kingdoms.gpl`): 32 colours whose ramps already hue-shift
  (greens go teal in the dark and yellow in the light; greys go blue in the dark and warm in the
  light). The outline colour (26, 20, 32) is used by nothing else, so a shader can find outline
  pixels exactly. `check_palette` must print PASS.
- **Sprite maker** (`tools/make_sprites.py`): buildings get a rim light and shade (`Canvas.light()`)
  and a lit outline (`Canvas.outline(lit=True)`, a partial selective outline on the top-left);
  units get a top light and a full dark outline (`finish_unit`); baked white hit-flash frames
  (`flash_frames()`, `_w` files); units have 2 walk frames and 1 attack pose, the boss and the wolf
  4 frames each (the boss has a wind-up). Water 2 frames, farm 2 frames, shore masks for 16 shapes,
  ground decor on 1 tile in 9.
- **Light and colour**: `day_night.gdshader` is one full-screen screen-reading pass (desaturate,
  tint, brightness cap, two-band warm pools from up to 64 lights); `lights.gd` draws stepped ADD glows
  above it; `dungeon_light.gdshader`, `lava_pulse.gdshader` (one palette step in a drifting wave),
  `tree_sway.gdshader`.
- **Hits and effects**: `impacts.gd` (sound, baked hit flash, 1 px knockback, spark / dust / puff
  sprite effects, 1 px stepped camera shake); `vfx.gd` (hit sparks, building debris, 3-dot arrow
  trails, harvest chips); unit contact shadows (`army.gd unit_shadow`), `kick_offset`, idle weight
  shift (`idle_shift`, polish pass).
- **Life**: `idle_fx.gd` chimney smoke and 46 building loops, rising construction sites; ALIVE pass:
  the 8 a.m. breeze (leaves, snow, embers), bending grass tufts, ice glints, lava pulse,
  `night_fx.gd` fireflies and frost motes, `wolf_fx.gd` form motes and drops.
- **UI**: `ui_kit.gd` 9-slice frames (`frame.png` already has a light top-left and dark
  bottom-right bevel and gold rivets), `ui_anim.gd` press bounce, panel fade, number pop and tooltip
  fade; `world_fx.gd` / `float_text.gd` floating "+5 Wood" text; HP bars and 3 x 5 digits in
  `army.gd`; the achievement toast and the desire banner.

## 3. Techniques

46 entries in six groups. IDs (A1, S3 ...) are used by the audit, the Top 10 and the stages.

### Category: Animation

#### A1. Four-frame walk with a 1 px head bob

- **Name**: Replace the 2-frame walk (only the legs change) with a 4-frame cycle: contact, passing,
  contact (other leg), passing. On the two passing frames the body and head drop 1 px, so the whole
  figure walks instead of the legs scissoring under a rigid torso.
- **Seen in**: Secret of Mana and The Legend of Zelda: A Link to the Past (named on page), SLYNYRD
  "Pixelblog - 22 - Top Down Character Sprites" https://www.slynyrd.com/blog/2019/10/21/pixelblog-22-top-down-character-sprites
  (4-frame top-down walk). Chrono Trigger (named on page), SLYNYRD "Pixelblog - 55 - Top Down
  Character Animation" https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation
  (head bob of 1 px down, 1 px down, 2 px up on a 6-frame run).
- **Free tool**: `tools/make_sprites.py` (Python + Pillow). Pixelorama (free, MIT) only to preview a
  strip with onion skin. Aseprite is the paid standard; with code-drawn art nothing is lost, because
  Pixelorama's preview and frame timeline are enough.
- **In Corner Kingdoms**: `make_units()` builds `_0` and `_1` from `UNIT_ROWS` body + `legs[0]` /
  `legs[1]`. Add `legs[2]`, `legs[3]` (or mirror 0 and 1) and a bob list `[0, 1, 0, 1]` passed as
  the `oy` of `rows_to()` for the body rows. Write the walk as 4 frames, keep the attack and wind-up
  as their own frames, and extend `flash_frames()` to them. `army.gd _draw()`: walk frame
  `int(u.walked / 4.0) % 2` becomes `% 4`. Same 11 x 12 canvas; no palette change.
- **Works on web/phone**: yes. Still one `draw_texture` per unit in one CanvasItem (verified in docs:
  CanvasItem drawing, https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html); only more
  small textures.
- **Effort**: M
- **Impact**: 4
- **Risk**: `test_army` / `test_wolf_unit` if they name frame files or frame counts; the `_w` flash
  frames double; `tools/sprite_hashes.json` changes on purpose; `check_palette` must PASS; the bob
  must not push the head out of the 12-row canvas (1 px top margin today). Walkers (`make_villagers`)
  are a separate set: do them in the same pass or leave them.
- **Researched by**: Claude

#### A2. Anticipation and held key poses

- **Name**: Every melee unit gets a 1-frame wind-up (body leans back 1 px, weapon raised) shown just
  before the blow, and the strike pose is held a beat longer than the frames around it. Timing (hold
  the key poses, keep the in-betweens short) gives weight more than extra frames do.
- **Seen in**: Cuphead (named on page), Game Developer "The 12 Principles of Animation in Video
  Games" https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games.
  Super Mario, Skullgirls and TMNT: Shredder's Revenge (named on page), cxong "12 Principles of
  Animation" https://cxong.github.io/2023/03/12-principles-of-animation. Held frames add impact:
  SLYNYRD "Pixelblog - 9 - Melee Attacks" https://www.slynyrd.com/blog/2018/9/8/pixelblog-9-melee-attacks.
- **Free tool**: `tools/make_sprites.py`; Pixelorama to preview timing.
- **In Corner Kingdoms**: only the boss has a wind-up (frame 3 while `windup`). Give each
  `UNIT_ROWS` kind a `windup` row set. In `army.gd _draw()` show it for the last 0.15 s before the
  next hit, worked out from `u.cooldown` (draw-only: the hit time and damage do not move), and keep
  the existing 0.25 s attack hold. No palette change.
- **Works on web/phone**: yes; a frame choice in `_draw()`, no engine feature beyond `draw_texture`.
- **Effort**: M
- **Impact**: 3
- **Risk**: `test_army` boss wind-up checks; the cooldown must stay untouched (balance_sim, raid_sim);
  sprite hashes and flash frames; ranged units need their own pose (bow drawn).
- **Researched by**: Claude

#### A3. Smear frame on swings

- **Name**: One smear frame between wind-up and strike: the weapon becomes a 2-3 px curved band in a
  light ramp colour, shown for one tick, then the strike pose with a 1 px overshoot. One smear frame
  is usually enough at this size.
- **Seen in**: SLYNYRD "Pixelblog - 9 - Melee Attacks"
  https://www.slynyrd.com/blog/2018/9/8/pixelblog-9-melee-attacks (smears, overshoot; the page uses
  its own sprites). Dead Cells and Hyper Light Drifter use weapon smears (general knowledge). The
  "Smear FX" tool DeepSeek's test turned up (codemanu.itch.io) is paid and is not used.
- **Free tool**: `tools/make_sprites.py`, new helper.
- **In Corner Kingdoms**: new helper `smear(cv, cx, cy, r0, r1, a0, a1, c)` drawing a quarter-ring band
  with `Canvas.px`, used to write a `smear` frame per melee kind inside the same 11 x 12 canvas (the arc
  hugs the body; nothing grows). `army.gd` shows it for one 0.05 s tick between wind-up (A2) and
  strike. Colours `white` / `grey4` / `gold3`: no palette change.
- **Works on web/phone**: yes; one more texture per kind, same draw path.
- **Effort**: M
- **Impact**: 3
- **Risk**: the 11 x 12 canvas is tight for an arc (check it reads at 1x on the phone); sprite hashes;
  depends on A2's timing. Reduce motion: skip the smear.
- **Researched by**: Claude

#### A4. Hit-stop, draw-only

- **Name**: When a blow lands, attacker and target hold their drawn pose and knockback for 2-4 frames,
  longer for bigger hits but capped, while sparks, other units and the UI keep moving. In Corner
  Kingdoms it is **draw-only**: the simulation never pauses, only the picture of those two units
  holds (melee units stand still while hitting, so nothing has to catch up).
- **Seen in**: Super Smash Bros. and Street Fighter (named on page), Source Gaming "Thoughts on
  Hitstop - Sakurai's Famitsu Column Vol. 490"
  https://sourcegaming.info/2015/11/11/thoughts-on-hitstop-sakurais-famitsu-column-vol-490-1/ (both
  fighters freeze, scaled by damage, capped). Super Smash Bros., Monster Hunter, Hollow Knight and
  Dynasty Warriors (named on page), GameDesign.gg "Hit-Stop" https://gamedesign.gg/glossary/hit-stop/.
  Game Dev Cheat Sheet "Hit stop" https://gamedev-cheatsheet.com/concepts/hit-stop/ (50-100 ms, keep
  particles and UI running). Vlambeer's talk "The art of screenshake"
  https://www.youtube.com/watch?v=AJdEqssNZ-U (title only; the video was not watched).
- **Free tool**: plain GDScript; no engine feature.
- **In Corner Kingdoms**: `impacts.gd _on_struck()` sets a transient `u.hold_draw =
  clampf(dmg * 0.004, 0.03, 0.08)` on the target and the attacker. `army.gd _draw()` keeps the last
  drawn frame and `kick_offset` while `hold_draw > 0`, counting down on real time. Never saved.
  Merged from DeepSeek's "Hitstop" entry, whose version paused the unit step; that changes the
  simulation (balance and growth sims would drift), so the draw-only form was kept.
- **Works on web/phone**: yes; 0 draw calls, no measurable time.
- **Effort**: S
- **Impact**: 3
- **Risk**: any `test_army` check of the drawn frame at a given time; off when Reduce motion is on
  (`Look.motion()`); a real local freeze instead is listed under Jamie's calls.
- **Researched by**: Claude (merged with DeepSeek)

#### A5. One-pixel squash and stretch

- **Name**: One frame where the unit is 1 px shorter and 1 px wider on landing, hitting or being hit
  (squash), and 1 px taller on a lunge (stretch). At 11 x 12, one pixel is the whole budget, and it
  is enough.
- **Seen in**: Super Mario (named on page), cxong "12 Principles of Animation"
  https://cxong.github.io/2023/03/12-principles-of-animation. Cuphead (named on page), Game Developer
  "The 12 Principles of Animation in Video Games"
  https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games.
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: new helper `squash(cv)` that drops one middle row and doubles one belly
  column on a copy of the canvas, written as a baked `squash` frame (draw-time scaling would land on
  half pixels). Used by `army.gd` for one tick when struck and by the wolf's pounce. No palette change.
- **Works on web/phone**: yes; a baked frame, same draw path.
- **Effort**: S
- **Impact**: 2
- **Risk**: sprite hashes; must stay inside 11 x 12; Reduce motion: skip.
- **Researched by**: Claude

#### A6. Secondary motion and follow-through

- **Name**: Loose parts lag the body by a frame: a plume, a cape, a carried banner, the wolf's tail.
  When the body stops, the loose part swings 1 px on and settles a frame later.
- **Seen in**: Cuphead (named on page), Game Developer "The 12 Principles of Animation in Video
  Games" https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games
  (follow-through and overlapping action). cxong "12 Principles of Animation"
  https://cxong.github.io/2023/03/12-principles-of-animation.
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: in `UNIT_ROWS`, a `trail` row group drawn 1 px behind the walk direction on
  the passing frames of A1; the wolf's 4 frames get the tail one frame late. Building flags only where
  the 46 building loops do not already move them. No palette change.
- **Works on web/phone**: yes; baked frames.
- **Effort**: M
- **Impact**: 2
- **Risk**: best done together with A1 (same frame rows); sprite hashes; `test_wolf_unit` frame names.
- **Researched by**: Claude

#### A7. Sub-pixel animation

- **Name**: Suggest movement smaller than a pixel by moving colour, not shape: a mid-tone pixel slides
  along an edge (a chest rising, a glint travelling down a blade, a roof line shimmering) while the
  outline stays put.
- **Seen in**: Tiny Warrior Games "Game Development: Pixel Art Sub-Pixel Animation"
  https://tinywarriorgames.com/2019/01/04/game-development-pixel-art-sub-pixel-animation/ (the page
  uses its own sprites; no game named).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: upgrade of the polish pass's idle shift. Two idle frames where only the
  chest mid-tone moves one row, so a standing unit breathes without its whole sprite jumping 1 px
  (`idle_shift` can then be smaller or off). Optional: a 2-frame blade glint for the attack hold.
  Colours from the unit's own ramp: no palette change.
- **Works on web/phone**: yes; baked frames.
- **Effort**: M
- **Impact**: 2
- **Risk**: idle tests that read `idle_shift_at`; sprite hashes; easy to make too subtle to see on a
  phone (check at 1x).
- **Researched by**: Claude

### Category: Sprite and colour craft

#### S1. Selective outlines (selout)

- **Name**: Outline pixels take a dark shade of the colour they touch instead of near-black, lighter
  on the lit side; only the outer edge against the ground stays dark. Inside a sprite, parts are split
  by dark ramp colours, not black lines. The result is lighter, less "sticker-like" art.
- **Seen in**: Lospec "Pixel Art Outlines" https://lospec.com/articles/pixel-art-outlines and
  "Pixel Art Outlines Part 2: Using Color" https://lospec.com/articles/pixel-art-outlines-part-2-using-color
  (selout). Stardew Valley's buildings use coloured outlines (general knowledge).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: `Canvas.outline(lit=True)` already shades the top-left outline of buildings.
  Upgrade it: every outline pixel looks up the darkest step of the ramp of the fill it borders (a
  small table: green to green0, brown to brown0, grey to grey0, red to red0, gold to brown1); the
  bottom and bottom-right outer edge keep `outline`. Units keep their full dark outer outline for
  contrast against grass (see S3) and get selout only between body parts. No palette change.
- **Works on web/phone**: yes; baked into the PNGs, no runtime cost.
- **Effort**: M
- **Impact**: 3
- **Risk**: every building sprite hash changes; sprites in `tools/hand_edited.txt` must be skipped or
  redone by hand; buildings could lose their edge on dark grounds (swamp, volcanic): check each biome.
- **Researched by**: Claude

#### S2. Grounded buildings

- **Name**: No outline on the bottom row where a building meets the ground, and a 1-2 px contact band
  under the base (the `shadow` colour, dithered at both ends), so a building sits in the ground
  instead of floating on it.
- **Seen in**: Lospec "Pixel Art Outlines" https://lospec.com/articles/pixel-art-outlines (leave the
  outline off where an object touches the ground so it does not float). Stardew Valley and Graveyard
  Keeper put a dark contact shadow at building bases (general knowledge).
- **Free tool**: `tools/make_sprites.py` plus a draw-time band in Godot.
- **In Corner Kingdoms**: new helper `ground_contact(cv)` called by `finish()` after `outline()`: the
  lowest opaque row turns its `outline` pixels into the darkest fill shade. A contact band under each
  building's footprint drawn with `Tex.SHADOW_COLOR`, the way `army.gd unit_shadow` already does for
  units, following Settings > Graphics > Shadows (`Look.shadows`). No palette change.
- **Works on web/phone**: yes; a few `draw_rect` calls in an existing canvas item.
- **Effort**: S
- **Impact**: 3
- **Risk**: building sprite hashes; `test_look` (the Shadows switch); the band must not cover a
  neighbouring tile's sprite; `test_big_map` / `test_yards` sizes stay the same.
- **Researched by**: Claude

#### S3. Quiet ground: value hierarchy and clean clusters

- **Name**: The ground should be the quietest layer and units the loudest. Lower the ground's contrast
  by one ramp step, merge single-pixel flecks into clusters of 3-6 pixels, remove orphan pixels, and
  stop drawing the grid on every tile outside build placement.
- **Seen in**: DOTA 2 and Limbo (named on page), Ice Wyrm Games "Reducing visual confusion in your
  game" https://icewyrmgames.github.io/research/reducing-visual-confusion-in-your-game (units brightest
  and highest contrast, ground low contrast). Arne Niklas Jansson, "Pixel art tutorial"
  https://www.androidarts.com/pixtut/pixelart.htm (clusters, noise, orphan pixels, banding, dither
  used sparingly).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: `_mottle(..., dither=0.12)`, `_flecks`, `grass_base`, `_ground_detail` and
  `_rich_ground`: less dither, fleck colours one ramp step nearer the base, flecks placed as small
  blobs (`_blob`) not single pixels. New check `orphans(cv)` that counts pixels with no same-colour
  neighbour and fails above a limit, run next to `check_palette`. `terrain_view.gd` draws
  `COLOR_GRID_LINE` only while placing a building (Jamie's call). No palette change.
- **Works on web/phone**: yes; baked art, and one fewer layer of grid rects.
- **Effort**: M
- **Impact**: 5
- **Risk**: every ground hash and `biome_shot`; a quieter ground shows the repeated tile more, so land
  it with W8; any suite that reads the grid line; build placement must still show the grid.
- **Researched by**: Claude

#### S4. Silhouette variety for trees and rocks

- **Name**: Three or four tree shapes per biome (round, tall, leaning, a pair) and rocks in three
  sizes, picked by a hash of the tile, so a forest is no longer one stamp repeated.
- **Seen in**: SLYNYRD "Pixelblog - 43 - Top Down Tiles Part 2"
  https://www.slynyrd.com/blog/2023/3/26/pixelblog-43-top-down-tiles-part-2 (more variants of each
  piece). Stardew Valley mixes several tree kinds (general knowledge).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: `make_trees()` writes `objects/tree_standing.png`, `tree_young.png` and
  `tree_sapling.png`. Add a canopy helper `canopy(cv, cx, cy, rx, ry, lean, ramp)` and write
  `tree_standing_1..3` on the same canvas size; `trees.gd` picks the variant from the tile hash.
  `_obstacle` / `_rich_obstacle` rocks already take a variant `v`: add size classes. Existing green,
  brown and gold ramps: no palette change.
- **Works on web/phone**: yes; a few more textures; `tree_sway.gdshader` works on any of them.
- **Effort**: M
- **Impact**: 3
- **Risk**: tree suites that name `tree_standing` (felling, stumps, saves load an older look); sprite
  hashes; sprite sizes must not change.
- **Researched by**: Claude

#### S5. Palette-mapped night (colour lookup in the day/night pass)

- **Name**: Instead of greying every colour and multiplying by blue, send each palette colour to a
  chosen palette colour for each phase of the day (dusk, night, dawn) through a small lookup texture,
  and dither the edges of the light pools with a 4 x 4 Bayer pattern so light falls off in palette
  steps. Night stays inside the 32 colours, and pools stop turning grass lime.
- **Seen in**: Graveyard Keeper (named on page), Game Developer "Graveyard Keeper: How the graphics
  effects are made" https://www.gamedeveloper.com/programming/graveyard-keeper-how-the-graphics-effects-are-made
  (10 lookup tables by time of day and zone). Defold "Grading" tutorial https://defold.com/tutorials/grading/
  (a 16 x 16 x 16 table stored as a 256 x 16 strip). Living Worlds by Mark Ferrari (named on page),
  Ian Gilman "Next: Living Worlds" https://iangilman.substack.com/p/next-living-worlds (palette
  fading through the day). Godot Shaders "Colour correction / grading" (CC0)
  https://godotshaders.com/shader/colour-correction-grading/. Dither that stays put when the camera
  moves: Alan Zucconi on Return of the Obra Dinn https://www.alanzucconi.com/?p=10365.
- **Free tool**: Godot canvas_item shader (the existing `day_night.gdshader`); Python + Pillow writes
  the lookup strips from palette-to-palette tables.
- **In Corner Kingdoms**: in `day_night.gdshader`, replace `min(mix(vec3(g), day, sat) * tint.rgb,
  vec3(lift))` with a nearest-filtered lookup (`floor(c * 15.0)` per channel, as in the Defold
  tutorial), two tables blended by a Bayer threshold on `lut_mix` so no in-between colours appear; the
  pool bands become a Bayer threshold on distance. Tables per phase in `data/day_night.json`, written
  by a new function in `tools/make_sprites.py` that asserts no two palette colours land in the same
  cell (if any do, use a 32-step table). `scripts/day_night.gd` pushes the textures. No palette change.
- **Works on web/phone**: yes. Same single screen-reading pass (verified in docs: screen texture
  supported in Compatibility, first reader makes one copy,
  https://docs.godotengine.org/en/4.7/tutorials/rendering/renderers.html and
  https://docs.godotengine.org/en/4.7/tutorials/shaders/screen-reading_shaders.html); two more texture
  reads per pixel on a 256 x 256 picture.
- **Effort**: M
- **Impact**: 5
- **Risk**: `test_day_night` (131 checks) reads `tint`, `sat` and `lift`: keep them as fallbacks or
  move the checks to the new uniforms; `day_night_shot`; `test_lights` (pool look); colour collisions
  in the table; snow must still stay dim at night (the `lift` rule becomes part of the table).
- **Researched by**: Claude

#### S6. Palette cycling for water, lava and torches

- **Name**: Animate by rotating colours inside a ramp instead of drawing new frames: a water tile
  painted in four bands whose colours rotate one step every quarter second moves continuously; lava
  and torch flames the same.
- **Seen in**: Sonic 3, SimCity 2000 and Mickey Mania (named on page), Wikipedia "Color cycling"
  https://en.wikipedia.org/wiki/Color_cycling. Mark Ferrari's scenes in "Canvas Cycle"
  https://experiments.withgoogle.com/canvas-cycle. 80.lv "Color Cycling From the 90s Returns With
  HTML5" https://80.lv/articles/color-cycling-from-the-90s-returns-with-html5 (BlendShift).
- **Free tool**: `tools/make_sprites.py` (bake the cycle as frames), or the shader route in P1.
- **In Corner Kingdoms**: `make_water()` / `make_biome_liquid()` paint with band numbers, then write
  4 frames by rotating `[blue0, blue1, blue2, white]` (replacing the 2 water frames);
  `terrain_view.gd` `WATER_FPS` 1.5 to about 4 with `% 4`. Fold `lava_pulse.gdshader`'s step wave into
  the same idea for lava, and give dungeon torches a 3-colour flame cycle. No palette change.
- **Works on web/phone**: yes; baked frames. Faster water redraws cost GDScript time (per-chunk water
  layers redraw on each step): measure with `tools/web_perf/run.py`, or take the P1 shader route.
- **Effort**: M
- **Impact**: 3
- **Risk**: suites that read `WATER_FPS` or redraw counts; sprite hashes; overlaps P1 (pick one route
  for water, keep the other for lava and torches).
- **Researched by**: Claude

#### S7. Recolour variants per biome

- **Name**: One drawing, several palettes: houses in timber on the meadow, sandstone in the desert,
  dark stone in the tundra; rocks and fences matched to each ground. A palette mapping in the sprite
  maker, so no runtime shader is needed.
- **Seen in**: Godot Shaders "Palette Swap (no recolor / recolor)" (CC0)
  https://godotshaders.com/shader/palette-swap-no-recolor-recolor/ (the shader route, not needed here).
  Super Mario Bros. reuses enemy art in other palettes underground (general knowledge).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: new helper `recolor(cv, mapping)` that writes `<name>@<biome>.png` from a
  mapping table per biome; `grid_view.gd` / `Tex` choose the biome file and fall back to the plain
  one. Mappings use existing colours only: no palette change.
- **Works on web/phone**: yes; more textures, same draw calls.
- **Effort**: M
- **Impact**: 3
- **Risk**: texture count and atlas size; sprite hashes; the building-flash frames
  (`make_building_flash`) need the same variants or a shader.
- **Researched by**: Claude

#### S8. Firelight rim at night

- **Name**: Inside a light pool at night, outline pixels on the side that faces the light step up to a
  warm colour, so buildings and units next to a fire get a 1 px warm rim. It works without real lights
  because the outline colour is unique: the shader knows exactly which pixels are outline.
- **Seen in**: xDasher devlog "4 things we did to add light and depth to our pixel art game"
  https://pixel-beef.itch.io/xdasher/devlog/192949/4-things-we-did-to-add-light-and-depth-to-our-pixel-art-game
  (xDasher, named on page: a shader finds the outermost pixels for a rim light). Godot Shaders "2D Rim
  Light" (CC0) https://godotshaders.com/shader/2d-rim-light/ uses a `light()` function with Light2D,
  which is against Jamie's cheap-light choice; only the idea is used.
- **Free tool**: Godot canvas_item shader (`day_night.gdshader`).
- **In Corner Kingdoms**: in the pool loop of `day_night.gdshader`: if this screen pixel is the outline
  colour (26, 20, 32) and the pixel one step toward the light is not, output `gold2` (or the lit shade
  of that neighbour). One more read of the same screen copy, only inside pools. No palette change.
- **Works on web/phone**: yes, same pass (verified in docs, as S5); phone cost of the extra reads
  unverified (small: pools cover little of the screen).
- **Effort**: M
- **Impact**: 3
- **Risk**: `test_day_night`, `test_lights`; a rim on a walking unit flickers as it moves 1 px
  (acceptable, or rims for buildings only); land after S5.
- **Researched by**: Claude

### Category: Shaders and post

#### P1. World-anchored palette water with shore foam

- **Name**: Water drawn by a shader on the water layers: two slow noises in world coordinates (so the
  pattern stays on the ground when the camera moves) cut into 3-4 steps of the blue ramp, white glints
  where both peak, and a 1-2 px foam line along the shore that steps in and out.
- **Seen in**: Thyrian Defenders (named on page), SLYNYRD "Pixelblog - 10 - Water in Motion"
  https://www.slynyrd.com/blog/2018/10/12/pixelblog-10-water-in-motion (sine base motion, 6-frame
  sparkle). Godot Shaders "Pixel Art Water" (CC0) https://godotshaders.com/shader/pixel-art-water/.
- **Free tool**: Godot canvas_item shader.
- **In Corner Kingdoms**: new `assets/shaders/water.gdshader` on the per-chunk water layers that
  `terrain_view.gd` already keeps; the vertex function passes the world position to the fragment;
  palette colours as uniforms; foam from the existing `shore_<mask>` tiles. It replaces the
  `water_0` / `water_1` flip and the `WATER_FPS` redraws. Ice stays static; swamp and lava get their
  own colour sets. No palette change.
- **Works on web/phone**: yes; canvas_item shaders with TIME and a vertex function work in
  Compatibility (verified in docs:
  https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/canvas_item_shader.html); no
  screen read; one shared material on the water layers.
- **Effort**: M
- **Impact**: 4
- **Risk**: `terrain_view` water suites (`water_tile_count`, `redraw_water`); `test_ambience` ice
  glints; `biome_shot`; pick one water route between P1 and S6.
- **Researched by**: Claude

#### P2. Palette-aware sprite shader for selection, targets and coloured flashes

- **Name**: One small shader on the unit layer turns the outline colour gold for the selected unit,
  white for the hovered one and red for the targeted one, and replaces the baked white flash frames
  with a flash colour chosen at run time (white for a hit, gold for a rank-up).
- **Seen in**: Godot Shaders "2D Outline / Stroke" (MIT) https://godotshaders.com/shader/2d-outline-stroke/
  and "Hit Flash Effect Shader" (MIT; its code is missing a semicolon)
  https://godotshaders.com/shader/hit-flash-effect-shader/. Outline-on-select is common in 2D strategy
  games (general knowledge).
- **Free tool**: Godot canvas_item shader.
- **In Corner Kingdoms**: `army.gd` draws every unit in one CanvasItem, so one material covers all of
  them; each unit's state goes in through the `modulate` of `draw_texture` (a code in the colour's
  alpha), which the shader reads as `COLOR` (verified in docs: in `vertex()`, `COLOR` is the vertex colour
  times the CanvasItem's modulate; that `draw_texture`'s own `modulate` argument arrives as that vertex
  colour is unverified: check it first). The `_w` frames and their textures can then go. No palette change.
- **Works on web/phone**: yes; one material, one batch; no screen read.
- **Effort**: S
- **Impact**: 2
- **Risk**: `test_army` checks of `_w` flash textures; the colour-code trick must be documented in the
  shader; `Look.effects` off keeps the plain look.
- **Researched by**: Claude

#### P3. Pixel dissolve for deaths, demolition and spawns

- **Name**: A dying unit drops one frame, then vanishes pixel by pixel in a fixed 4 x 4 Bayer order
  over 0.3 s; a demolished building dissolves top-down under its dust; new units dissolve in.
- **Seen in**: Godot Shaders "Bayer Dithering" (CC0) https://godotshaders.com/shader/bayer-dithering/.
  "Pixelated dissolve with block size" https://godotshaders.com/shader/pixelated-dissolve-with-block-size/
  is GPL v3: reference only, no code copied. No game checked on a page.
- **Free tool**: Godot canvas_item shader (through P2), or baked dissolve frames in
  `tools/make_sprites.py`.
- **In Corner Kingdoms**: the model removes a dead unit at once, so `army.gd` keeps a draw-only corpse
  list (never in `units`, never saved) for 0.35 s and draws it with P2's shader and a dissolve code.
  Without P2: four baked dissolve frames per kind. No palette change.
- **Works on web/phone**: yes; same material as P2.
- **Effort**: S
- **Impact**: 2
- **Risk**: unit counts in `test_army` must not see corpses; Reduce motion: plain removal.
- **Researched by**: Claude

#### P4. Cloud shadows inside the day/night pass

- **Name**: Two or three big soft-edged shadows crawl across the land in the wind's direction,
  darkening the ground one palette step where they pass. Merged with DeepSeek's cloud-shadow entry,
  but drawn inside the existing day/night pass instead of a new full-screen layer.
- **Seen in**: Godot Shaders "Topdown game 2D cloud shader" (CC0)
  https://godotshaders.com/shader/topdown-game-2d-cloud-shader/, "Animated Grassy Wind or Cloud Shadow
  Pixel Patches Overlay" (CC0)
  https://godotshaders.com/shader/animated-grassy-wind-or-cloud-shadow-pixel-patches-overlay/ and "Cloud
  Cast Shadow Shader 2d" (CC0) https://godotshaders.com/shader/cloud-cast-shadow-shader-2d/. Kingdom Two
  Crowns has passing cloud shadows (general knowledge).
- **Free tool**: Godot canvas_item shader (`day_night.gdshader`).
- **In Corner Kingdoms**: a `cloud_offset` uniform in world pixels, pushed by `day_night.gd` with the
  camera position so the shadows stay fixed to the ground; value noise on `floor(world_px / 4.0)` cut
  to a hard edge; daytime only; with S5 the darkening goes through a "shade" table so it stays in the
  palette. No new node, no new pass. No palette change.
- **Works on web/phone**: yes; same pass (verified in docs, as S5), a few more maths per pixel.
- **Effort**: S
- **Impact**: 3
- **Risk**: `test_day_night`; the shadows must not darken the HUD (it sits on CanvasLayers above the
  pass already); Reduce motion: slower or still.
- **Researched by**: Claude (merged with DeepSeek)

#### P5. Biome grades and a dithered night vignette

- **Name**: Each biome gets its own colour table through the S5 pipeline (desert warmer, tundra
  cooler, swamp greener, the dungeon tinted by its torches), and at night the corners fall one palette
  step darker through a Bayer edge, pulling the eye to the middle.
- **Seen in**: Graveyard Keeper (named on page), Game Developer "Graveyard Keeper: How the graphics
  effects are made" https://www.gamedeveloper.com/programming/graveyard-keeper-how-the-graphics-effects-are-made
  (tables per zone). Godot Shaders "Colour correction / grading" (CC0)
  https://godotshaders.com/shader/colour-correction-grading/. Bayer pattern: Godot Shaders "Bayer
  Dithering" (CC0) https://godotshaders.com/shader/bayer-dithering/.
- **Free tool**: Godot canvas_item shader; Python + Pillow for the tables.
- **In Corner Kingdoms**: a `"grade"` key per biome in `data/biomes.json`; `day_night.gd` picks the
  table for the current map; the dungeon uses `dungeon_light.gdshader`'s own grade. The grade can push
  snow and sand back to the middle of their ramps (weak spot 5). Vignette: distance from the centre,
  Bayer threshold, night only. No palette change.
- **Works on web/phone**: yes; same pass (verified in docs, as S5).
- **Effort**: S
- **Impact**: 3
- **Risk**: `test_day_night`, `biome_shot`; mixed-biome maps get one grade per map (no seams);
  depends on S5.
- **Researched by**: Claude

#### P6. Heat haze near fires and lava

- **Name**: Close to a fire or lava, each row of pixels shifts sideways by one whole pixel on a slow
  wave, so the air shimmers without blurring anything.
- **Seen in**: Yoshi's Island (named on page), Godot Shaders "Yoshi's Island Shimmer / Heat Haze
  Distortion" (CC0, reads the screen texture)
  https://godotshaders.com/shader/yoshis-island-shimmer-heat-haze-distortion/.
- **Free tool**: Godot canvas_item shader (`day_night.gdshader`).
- **In Corner Kingdoms**: `lights[i].w` is unused today: set it to 1 for fires and lava in
  `day_night.gd`; inside 0.6 of such a light's radius, add `floor(sin(px.y * 0.8 + TIME * 4.0) + 0.5)`
  pixels to the read position. The same screen copy is read, so no new pass. No palette change.
- **Works on web/phone**: yes (verified in docs, as S5).
- **Effort**: S
- **Impact**: 2
- **Risk**: `test_day_night` if it checks `lights` contents; never let units in a fight wobble (small
  radius); Reduce motion: off.
- **Researched by**: Claude

#### P7. Water reflections

- **Name**: Trees and buildings on the shore get a flipped copy on the water in the water's dark blue,
  each row nudged 1 px by the ripple, cut to the water tiles.
- **Seen in**: Flowa (named on page), devlog "2D Reflections - Quick & Dirty"
  https://jacobknispel.itch.io/flowa/devlog/261753/2d-reflections-quick-dirty.
- **Free tool**: Godot drawing (`draw_set_transform` with a negative y scale, verified in docs:
  CanvasItem https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html).
- **In Corner Kingdoms**: when `terrain_view.gd` redraws a water chunk layer, draw the flipped sprites
  of static objects whose base touches water (from the shore masks), with a dark blue modulate; P1's
  shader then shifts the rows. Units are left out (they would force a redraw every frame).
- **Works on web/phone**: yes; drawn into existing chunk layers, only redrawn when a building or tree
  changes.
- **Effort**: M
- **Impact**: 3
- **Risk**: chunk redraw counts in terrain suites; works best after P1.
- **Researched by**: Claude

#### P8. Sun-angle shadows in three steps

- **Name**: Buildings and trees cast a flattened shadow whose angle and length change three times a
  day (long to the west in the morning, short at noon, long to the east in the evening) and vanish at
  night. Baked silhouettes, not Light2D shadows.
- **Seen in**: Graveyard Keeper (named on page), Game Developer "Graveyard Keeper: How the graphics
  effects are made" https://www.gamedeveloper.com/programming/graveyard-keeper-how-the-graphics-effects-are-made
  (shadows turned in a vertex shader from the sun and up to three lights).
- **Free tool**: `tools/make_sprites.py`.
- **In Corner Kingdoms**: new helper `cast_shadow(cv, shear, squash)` writes `<name>_sh0..2.png`: the
  sprite's silhouette with each row shifted by a whole number of pixels (a skewed quad at draw time
  would land on half pixels). `grid_view.gd` / `trees.gd` draw the one for the current phase in
  `Tex.SHADOW_COLOR`, under `Look.shadows`. No palette change.
- **Works on web/phone**: yes; one more `draw_texture` per building and tree.
- **Effort**: M
- **Impact**: 3
- **Risk**: three more textures per building (atlas size); `test_look` (Shadows switch); baked
  shadows are not the dynamic shadows Jamie ruled out, but ask if in doubt (Jamie's calls).
- **Researched by**: Claude

### Category: Particles and effects

#### D1. Layered impact stack

- **Name**: One hit drawn as layers one frame apart: the target flashes white, a fan of 4-6 hot sparks
  flies along the blow (fast ones drawn as short 2 px streaks), a flat dust ring spreads on the ground,
  then 2-3 debris pixels fall. A falling building adds a wide dust ring that stalls at about 16 px.
  Merged from DeepSeek's impact stack, speed-stretched sparks and building-fall ring.
- **Seen in**: Godot Shaders "Pixel Art Explosion Shader (2D)" (MIT)
  https://godotshaders.com/shader/pixel-art-explosion-shader-2d/ (flash, sparks, smoke and a shock ring
  snapped to the pixel grid; the idea only, drawn with rects here). Game Dev Cheat Sheet "Hit stop"
  https://gamedev-cheatsheet.com/concepts/hit-stop/ (sparks keep moving during the freeze). Nuclear
  Throne and Hyper Light Drifter layer flashes and particles on hits (general knowledge).
- **Free tool**: Godot `_draw()` rects (verified in docs: "Custom drawing in 2D",
  https://docs.godotengine.org/en/4.7/tutorials/2d/custom_drawing_in_2d.html).
- **In Corner Kingdoms**: `vfx.gd`: a `delay` field in `_spawn()` (skip drawing while `age < delay`);
  `emit_hit()` queues sparks (0 s), dust (0.05 s) and debris (0.1 s); in `_draw()` a particle faster
  than 60 px/s gets a 1 px tail one step back along its velocity; `emit_debris()` adds a 16-pixel ring
  with drag. `impacts.gd` keeps its 2-frame white flash. White, gold3, brown3, brown4, grey3: no
  palette change.
- **Works on web/phone**: yes; same pooled `_draw()`, 0 extra draw calls, about 6 more live particles
  per hit (raise `MAX_PARTS` 120 to 160 if the harvest chips starve).
- **Effort**: M
- **Impact**: 3
- **Risk**: `test_vfx` (73 checks) counts particles, `drawn` and `emit_debris` totals: count only the
  main rect in `drawn`; Reduce motion: no debris layer; `Look.effects` off: none.
- **Researched by**: DeepSeek (checked and merged by Claude)

#### D2. Trauma-decay screen shake

- **Name**: A `trauma` value from 0 to 1 that hits add to and that drains steadily; the shake is
  `trauma * trauma * 3` whole pixels, picked every 1/30 s from the existing pattern, so small hits give
  a single 1 px nudge and a falling Keep rattles for a quarter second, then stops cleanly.
- **Seen in**: Vlambeer's games, Nuclear Throne (general knowledge), and the talks "The art of
  screenshake" https://www.youtube.com/watch?v=AJdEqssNZ-U and "Juice it or lose it"
  https://www.youtube.com/watch?v=Fy0aCDmgnxg (titles only; the videos were not watched).
- **Free tool**: GDScript; the existing Camera2D offset.
- **In Corner Kingdoms**: `impacts.gd shake(seconds)` becomes `add_trauma(amount)` (unit death 0.25,
  building fall 0.6, cave cleared 0.4); `SHAKE_STEP` and `SHAKE_PATTERN` stay; `camera_rig.gd` keeps
  whole-pixel offsets.
- **Works on web/phone**: yes; no draw cost.
- **Effort**: S
- **Impact**: 2
- **Risk**: suites that check the camera after a shake; `SHAKE_PATTERN` is read by tests (keep it);
  Reduce motion: no shake.
- **Researched by**: DeepSeek (checked by Claude)

#### D3. Afterimage trail for fast movers

- **Name**: The wolf's lunge (and other dashes) leaves two fading copies of the sprite a step behind,
  gone in about 0.1 s; arrows keep their dot trail. Reads as speed without blurring a unit at rest.
- **Seen in**: Godot Shaders "Motion smear for fast sprites" (MIT)
  https://godotshaders.com/shader/motion-smear-for-fast-sprites/ (idea only). Celeste's dash
  afterimages (general knowledge).
- **Free tool**: Godot `draw_texture_rect_region` (verified in docs: CanvasItem,
  https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html).
- **In Corner Kingdoms**: remember the wolf's last two drawn positions during its lunge and draw the
  same sprite there at alpha 0.35 and 0.18, under the wolf. Upgrade of `vfx.gd`'s `TRAIL_DOTS` idea.
  No new art, no palette change.
- **Works on web/phone**: yes; two textured rects in an existing canvas item.
- **Effort**: M
- **Impact**: 2
- **Risk**: `test_vfx trail_count()`; draw order (ghosts behind); Reduce motion and `Look.effects` off:
  none.
- **Researched by**: DeepSeek (checked by Claude)

#### D4. Footstep dust, fading footprints and worn paths

- **Name**: Walkers kick a 2-frame puff of the ground's colour every other step and leave 2 x 1 px
  prints that fade in 4 s; where many walkers cross the same grass, the tile slowly wears to a path
  and grows back when left alone. Merged from DeepSeek's footstep-dust and footprints entries.
- **Seen in**: Animal Crossing: City Folk grass wear (each grass tile has a health value from 0 to
  255; named on page), Nookipedia "Animal tracks" https://nookipedia.com/wiki/Erosion. Dust whipped up
  from the ground: SLYNYRD "Pixelblog - 33 - Wind Effects"
  https://www.slynyrd.com/blog/2021/7/16/pixelblog-33-wind-effects.
- **Free tool**: Godot `_draw()` rects (verified in docs: "Custom drawing in 2D",
  https://docs.godotengine.org/en/4.7/tutorials/2d/custom_drawing_in_2d.html).
- **In Corner Kingdoms**: `walkers.gd` calls new `vfx.emit_step(pos, col)` and `vfx.emit_print(pos,
  col)` (a 48-entry list drawn under particles); colour from the tile's biome (green1, brown4, white,
  grey3). Wear: a per-tile counter in memory only, never saved, changing only a chunk overlay, never
  `terrain_at()`. Can land in two halves: dust and prints first, wear later. No palette change.
- **Works on web/phone**: yes; same pool; chunk overlay redrawn only when a tile crosses the limit.
- **Effort**: S
- **Impact**: 3
- **Risk**: the wear half is L on its own (chunk redraws, tests); `test_vfx` counts; screenshots must
  not pick up wear (keep it off unless `Look.effects` and the real game); never saved.
- **Researched by**: DeepSeek (checked and merged by Claude)

#### D5. Smoke that leans and grows

- **Name**: Chimney puffs grow through three sizes as they rise, drift with the wind, step their
  colour grey3 to grey2 to grey1, and start at a different moment on each house so a street does not
  smoke in step.
- **Seen in**: Godot Shaders "Modular Environmental Particles (dust, leaves, rain, etc.)" (CC0)
  https://godotshaders.com/shader/modular-environmental-particles-dust-leaves-rain-etc/ (a
  `shader_type particles` shader for GPU particles; the idea only). RMCAD "The Art of Environmental
  Effects: Bringing Game Worlds to Life"
  https://www.rmcad.edu/blog/the-art-of-environmental-effects-bringing-game-worlds-to-life/ (general
  article, weak source). Stardew Valley's chimney smoke (general knowledge).
- **Free tool**: `tools/make_sprites.py make_smoke()` (two more puff frames) and `idle_fx.gd`.
- **In Corner Kingdoms**: upgrade of `idle_fx.gd _draw_smoke()`: each puff gets an age, an x drift
  from `ambience.in_breeze()`, a size stage from a table, and `_phase(id, k)` (already there) for the
  stagger. Grey1-3 only: no palette change.
- **Works on web/phone**: yes; the same chunked redraw as today.
- **Effort**: M
- **Impact**: 2
- **Risk**: `test_idle_fx`, `test_building_loops` (keep the same emitters); sprite hashes; Reduce
  motion: today's look.
- **Researched by**: DeepSeek (checked by Claude)

#### D6. Rain streaks with splashes

- **Name**: About 60 rain streaks at two depths (far 1 x 3 px slow and faint, near 1 x 4 px fast and
  brighter) plus a 3-frame splash where each lands, from a fixed pool that wraps around the camera.
- **Seen in**: Godot Shaders "Rain Drop (floor effect)" (CC0)
  https://godotshaders.com/shader/rain-drop-floor-effect/ (it reads the screen texture, which would add
  a second screen copy: the idea only). Stardew Valley's rain (general knowledge).
- **Free tool**: Godot `_draw()` rects (verified in docs: "Custom drawing in 2D",
  https://docs.godotengine.org/en/4.7/tutorials/2d/custom_drawing_in_2d.html).
- **In Corner Kingdoms**: new `scripts/weather.gd` drawn like `night_fx.gd` (fixed pool, one
  `_draw()`, no nodes), above the terrain and under the HUD, on real time; switched on by W7 on biomes
  that rain. Blue1, blue2, white: no palette change.
- **Works on web/phone**: yes; about 2 more draw calls; measure with `tools/web_perf/run.py`.
- **Effort**: M
- **Impact**: 4
- **Risk**: perf baseline and `alive_perf`; Reduce motion: no streaks, only W7's overcast tint;
  weather is a look timer, never saved.
- **Researched by**: DeepSeek (checked by Claude)

#### D7. Snow caps on snow days

- **Name**: On a snow day every edge that faces the sky gets a 1 px white cap that fades in over
  10 s and melts when the snow stops.
- **Seen in**: Godot Shaders "Snow that settles on any sprite" (MIT)
  https://godotshaders.com/shader/snow-that-settles-on-any-sprite/ (finds sky-facing edges from the
  sprite's alpha; a per-sprite material would break batching, so the idea only). Stardew Valley's
  winter roofs (general knowledge).
- **Free tool**: Godot drawing; or baked snow variants in `tools/make_sprites.py`.
- **In Corner Kingdoms**: a helper `top_runs(tex)` (cached per texture: spans of opaque pixels with
  air above) and 1 px `white` rects drawn over buildings, trees and rocks while the snow weight from W7
  is above 0. White only: no palette change.
- **Works on web/phone**: yes; rects in one batch, no new textures.
- **Effort**: M
- **Impact**: 3
- **Risk**: reading texture pixels at run time needs the image data (cache once at load);
  `test_big_map` / `test_yards` unaffected (no new PNGs); Reduce motion: caps appear without the fade.
- **Researched by**: DeepSeek (checked by Claude)

#### D8. Embers from fires, forges and lava

- **Name**: Every lit fire, torch, forge and lava tile sheds a few 1 px embers all day: they rise with
  a 1 px sway, step gold3 to gold2 to red3 to red1, and one in four blinks off for a frame. Cap about
  16 at once. Upgrade of the breeze embers, which only come at 8 a.m.
- **Seen in**: Godot Shaders "Pixel Fireflies & Light Motes (2D)" (MIT)
  https://godotshaders.com/shader/pixel-fireflies-light-motes-2d/ (idea only). CPUParticles2D
  `color_ramp` (verified in docs: https://docs.godotengine.org/en/4.7/classes/class_cpuparticles2d.html).
- **Free tool**: Godot `_draw()` rects in `vfx.gd` (or CPUParticles2D, verified in docs for
  Compatibility: https://docs.godotengine.org/en/4.7/tutorials/2d/particle_systems_2d.html).
- **In Corner Kingdoms**: new `vfx.emit_heat()` once a second over the light sources `lights.gd`
  already knows and the lava tiles `ambience.gd` already finds, spawning with negative gravity.
  Existing `fx/ember_0.png` / `ember_1.png` or 1 px rects: no palette change.
- **Works on web/phone**: yes; same pool, culled to the camera.
- **Effort**: S
- **Impact**: 3
- **Risk**: `test_vfx` counts; the pool cap; Reduce motion and `Look.effects` off: none.
- **Researched by**: DeepSeek (checked by Claude)

### Category: World life and environment

#### W1. Bird flocks crossing the sky

- **Name**: Every 25-45 s a loose line of 3-5 small birds (3 x 2 px) crosses the view, wings flapping,
  never clickable, never at night or in rain.
- **Seen in**: SLYNYRD "Pixelblog - 25 - Motion Cycles"
  https://slynyrd.com/blog/2020/1/23/pixelblog-25-motion-cycles (bird flap cycle; the page uses 8
  frames, at 3 x 2 px 2-4 frames are enough). Fab "Ambient Life - Birds, Butterflies, Fireflies &
  Smoke" https://www.fab.com/listings/746e36ad-f4c4-499f-b894-b0f39f4245d0 is a paid Unreal asset: its
  description only, nothing used. Stardew Valley's birds (general knowledge).
- **Free tool**: `tools/make_sprites.py` (new `make_birds()`), Godot `_draw()`.
- **In Corner Kingdoms**: new `scripts/birds.gd` drawn like `night_fx.gd` (one `_draw()`, fixed array),
  fed the view rect and the day glow; frames `fx/bird_0..3.png` in `outline`, `grey2`, `grey3`, `white`.
  No palette change.
- **Works on web/phone**: yes; one canvas item, 1-2 draw calls.
- **Effort**: M
- **Impact**: 3
- **Risk**: keep birds out of `ambience.gd particles_now()` (`test_ambience`); `alive_perf`; Reduce
  motion: straight path or off; never saved.
- **Researched by**: DeepSeek (source swapped by Claude)

#### W2. Butterflies over flowers by day

- **Name**: Four to eight 2 x 2 px butterflies, each tied to a flower or tuft tile, wander a few tiles
  around it in jerky turns, rest with wings closed, and fly on; colours per biome.
- **Seen in**: Fab "Ambient Life - Birds, Butterflies, Fireflies & Smoke"
  https://www.fab.com/listings/746e36ad-f4c4-499f-b894-b0f39f4245d0 (paid Unreal asset: description
  only). Animal Crossing's butterflies (general knowledge).
- **Free tool**: `tools/make_sprites.py` (new `make_butterfly()`), Godot `_draw()`.
- **In Corner Kingdoms**: new `scripts/day_fx.gd`, a daytime twin of `night_fx.gd`, anchored to the
  tiles where `terrain_view.gd` draws decor or `ambience.gd` keeps its tufts (read only). White, gold1,
  gold2, blue1: no palette change.
- **Works on web/phone**: yes; one canvas item.
- **Effort**: M
- **Impact**: 2
- **Risk**: `test_night_ambience` style counts; Reduce motion: they sit still; `Look.effects` off: none.
- **Researched by**: DeepSeek (checked by Claude)

#### W3. Pond life

- **Name**: Every few seconds one water tile shows a small splash and a dark fish back arcing over the
  surface, or a flat ripple ring, so lakes move between waves.
- **Seen in**: SLYNYRD "Pixelblog - 10 - Water in Motion"
  https://www.slynyrd.com/blog/2018/10/12/pixelblog-10-water-in-motion. Godot Shaders "Pixelated
  animated water/clouds" (CC0) https://godotshaders.com/shader/pixelated-animated-water/. Animal
  Crossing's fish shadows (general knowledge).
- **Free tool**: Godot `_draw()` rects, or 3 splash frames in `tools/make_sprites.py`.
- **In Corner Kingdoms**: new `scripts/lake_fx.gd` that reads the water tiles `terrain_view.gd` keeps
  and picks one by a time hash; never on ice. Blue1, blue2, white, grey1: no palette change.
- **Works on web/phone**: yes; one canvas item.
- **Effort**: M
- **Impact**: 2
- **Risk**: terrain water suites (keep it a separate node); ice glints in `test_ambience`; Reduce
  motion: ripple only.
- **Researched by**: DeepSeek (checked by Claude)

#### W4. Soft edges at every ground seam

- **Name**: Every seam between grounds (grass and dirt road, grass and sand, two biomes) gets a
  16-shape edge set like the shore masks, so ground changes with a ragged 1-2 px edge instead of a
  hard 16 px line.
- **Seen in**: Godot docs "Using TileSets" https://docs.godotengine.org/en/4.7/tutorials/2d/using_tilesets.html
  (terrains with transitions; the engine route, not used because the game draws its own atlas).
  SLYNYRD "Pixelblog - 43 - Top Down Tiles Part 2"
  https://www.slynyrd.com/blog/2023/3/26/pixelblog-43-top-down-tiles-part-2 (layered tiles; it does
  not cover transitions directly). Stardew Valley's path edges (general knowledge).
- **Free tool**: `tools/make_sprites.py` (new `make_edges(kind, base, edge_cols)`).
- **In Corner Kingdoms**: `terrain_view.gd` already builds `_shore[mask]` for 16 masks and
  `water_mask(c)`; generalise to `edge_mask(c, terrain)` for each seam pair and draw
  `terrain/<biome>/edge_<mask>.png` over the ground tile; `_build_atlas()` packs them. Each biome's own
  ramps: no palette change.
- **Works on web/phone**: yes; same textured chunk draw; the atlas grows by 16 tiles per seam.
- **Effort**: L
- **Impact**: 4
- **Risk**: terrain suites and `biome_shot`; atlas size; sprite hashes; `check_palette`.
- **Researched by**: DeepSeek (checked by Claude)

#### W5. Dithered blend band between two grounds

- **Name**: Where two grounds meet, a 4-8 px band of Bayer-patterned pixels steps from one ground's
  colours to the other's (25, 50, 75 %), so the seam reads as a soft fade made of pixels.
- **Seen in**: Godot Shaders "Dithering / Screen Door Transparency" (CC0)
  https://godotshaders.com/shader/dithering-screen-door-transparency/ (one-pixel dither does not
  shimmer when the camera moves) and "Bayer Dithering" (CC0)
  https://godotshaders.com/shader/bayer-dithering/. No game checked on a page.
- **Free tool**: `tools/make_sprites.py` (new `dither_band(cv, a_ramp, b_ramp, level)`).
- **In Corner Kingdoms**: baked overlay tiles `terrain/<biome>/blend_<level>.png` drawn by
  `terrain_view.gd` next to the other ground, for the harshest jumps (desert, tundra, saltflat). Baked,
  not a full-screen dither pass (that would cost a screen copy and break the palette). No palette change.
- **Works on web/phone**: yes; atlas tiles in the chunk draw.
- **Effort**: M
- **Impact**: 3
- **Risk**: terrain suites and `biome_shot`; atlas size; pairs well with W4 (do them together).
- **Researched by**: DeepSeek (checked by Claude)

#### W6. Wind you can see

- **Name**: While the breeze blows, 6-10 thin pale streaks race across the grass with the bending
  tufts; in dry biomes small dust swirls lift and fall instead.
- **Seen in**: SLYNYRD "Pixelblog - 33 - Wind Effects"
  https://www.slynyrd.com/blog/2021/7/16/pixelblog-33-wind-effects (swirls, streaks and dust clouds).
  Godot Shaders "2D Pixel perfect wind & sway effect" (CC0)
  https://godotshaders.com/shader/2d-pixel-perfect-wind-sway-effect/. Pixel Dreamer Studio devlog on
  giving each plant its own phase
  https://pixeldreamerstudio.itch.io/cozy-vfx-godot/devlog/1864997/godot-4-wind-sway-shader-for-2d-grass-and-trees-roots-that-stay-put-on-a-sprite-sheet-and-plants-that-dont-all-lean-at-once
  (the product is paid; the free devlog text only).
- **Free tool**: Godot `_draw()` rects in `ambience.gd`.
- **In Corner Kingdoms**: `ambience.gd` spawns streaks from the same wave front as `tuft_frame()` so
  streaks and bent tufts arrive together; a separate small array so `max_particles` stays as it is.
  White, green4, brown4, brown5: no palette change.
- **Works on web/phone**: yes; drawn in the existing `Air` canvas item, only during the breeze.
- **Effort**: M
- **Impact**: 3
- **Risk**: `test_ambience` (`particles_now()`, `max_particles`), `alive_perf`; Reduce motion: none.
- **Researched by**: DeepSeek (checked by Claude)

#### W7. Weather days

- **Name**: Each in-game morning picks a weather from the day number (so a reload shows the same
  weather without saving it): clear most days, sometimes overcast, fog, rain or snow. Overcast dims the
  day by one table step (S5), fog drifts in two thin tiling layers, rain turns on D6, snow turns on D7.
  Weather fades in and out over a few seconds.
- **Seen in**: Godot Shaders "2D fog overlay" (CC0) https://godotshaders.com/shader/2d-fog-overlay-2/
  and "2D Fog Overlay" (CC0) https://godotshaders.com/shader/2d-fog-overlay/. RMCAD "The Art of
  Environmental Effects: Bringing Game Worlds to Life"
  https://www.rmcad.edu/blog/the-art-of-environmental-effects-bringing-game-worlds-to-life/ (general
  article, weak source). Stardew Valley's rain and snow days (general knowledge).
- **Free tool**: GDScript state plus the existing day/night pass; fog as tiling textures
  (`draw_texture_rect` with `tile`, verified in docs: CanvasItem
  https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html).
- **In Corner Kingdoms**: `scripts/weather.gd` (`weather_of_day(day)`), called from `main.gd` next to
  `day_night.gd`; pushes an `overcast` value to the day/night material and switches the fog, rain and
  snow layers. Look only: no rule reads it, nothing is saved. Fog in white / grey3 alpha: no palette
  change.
- **Works on web/phone**: yes; the overcast step is free (same pass); fog adds about 2 draw calls.
- **Effort**: L
- **Impact**: 4
- **Risk**: `test_day_night`, `test_ambience` (particles only in the breeze today), perf baseline; how
  often it rains is Jamie's call; Reduce motion: tint only.
- **Researched by**: DeepSeek (checked by Claude)

#### W8. Clumped ground scatter

- **Name**: Replace "one tile in nine gets decor" with patches: 8 x 8-tile regions pick a density
  (none, light, thick) and a theme (bare, tufts, pebbles, flowers), then tiles inside roll against it.
  Tufts in three sizes, flowers in small knots, pebbles near rocks. Fields with clumps and clearings
  instead of even salt and pepper.
- **Seen in**: Pixor "Pixel art grass: how to draw tufts, a top-down grass patch and grass swaying"
  https://pixor.art/learn/pixel-art-grass/ (tufts of a few sizes in two or three greens; the site also
  sells a tool, not used). SLYNYRD "Pixelblog - 43 - Top Down Tiles Part 2"
  https://www.slynyrd.com/blog/2023/3/26/pixelblog-43-top-down-tiles-part-2. Stardew Valley's weed and
  flower patches (general knowledge).
- **Free tool**: `tools/make_sprites.py` (more decor: `decor_4..6`, `flower_0..1`, `pebble_0..1` per
  biome).
- **In Corner Kingdoms**: `terrain_view.gd` swaps `DECOR_EVERY := 9` for `decor_for(x, y)` with a region
  hash; flowers only on meadow, autumn and coast. Deterministic from x and y, so nothing to save.
  Existing biome ramps: no palette change.
- **Works on web/phone**: yes; same atlas and chunk draw.
- **Effort**: M
- **Impact**: 4
- **Risk**: `biome_shot`, decor counts in terrain suites; atlas size; sprite hashes; lands best with S3.
- **Researched by**: DeepSeek (checked by Claude)

#### W9. Falling leaves

- **Name**: Each tree drops a single leaf now and then (one every 8-20 s): 2 x 2 px, falling a pixel
  at a time with a sway, flipping as it falls (every other frame its top half is cut); snowflakes on
  tundra trees.
- **Seen in**: SLYNYRD "Pixelblog - 33 - Wind Effects"
  https://www.slynyrd.com/blog/2021/7/16/pixelblog-33-wind-effects (the 2 x 2 falling particle that
  flips by cutting its top half every other frame). Stardew Valley's autumn leaves (general knowledge).
- **Free tool**: `tools/make_sprites.py` (`leaf_flat_0/1.png` next to the existing `fx/leaf_0/1.png`),
  Godot `_draw()`.
- **In Corner Kingdoms**: a small array in `idle_fx.gd` or a new `leaf_fx.gd`; trees in the camera rect
  whose id hashes to the current slot shed one leaf; cap 6. Upgrade of the breeze leaves. Leaf colours
  already in the palette.
- **Works on web/phone**: yes; one canvas item.
- **Effort**: S
- **Impact**: 2
- **Risk**: tree and ambience particle counts; sprite hashes; Reduce motion and `Look.effects` off: none.
- **Researched by**: DeepSeek (checked by Claude)

### Category: UI and feel

#### U1. Overshoot pop and stepped slide-in

- **Name**: A changing number or a pressed button pops past its size and settles (1.00, 1.15, 0.96,
  1.00 over 0.22 s; the mirror for losses), and a button springs 1 px above rest on release. Toasts and
  banners drop in from above in four whole-pixel steps (rest -12, +3, -1, rest). Merged from
  DeepSeek's pop and slide-in entries.
- **Seen in**: Godot docs "Tween" https://docs.godotengine.org/en/4.7/classes/class_tween.html
  (`TRANS_BACK`, `TRANS_ELASTIC`). The talk "Juice it or lose it"
  https://www.youtube.com/watch?v=Fy0aCDmgnxg (title only). SLYNYRD "Pixelblog - 26 - UX/UI Design
  Basics" https://www.slynyrd.com/blog/2020/2/23/pixelblog-26-uxui-design-basics (fast, responsive UI).
- **Free tool**: `ui_anim.gd`'s explicit `step()` (keeps suites exact), or `Tween` (verified in docs).
- **In Corner Kingdoms**: `ui_anim.gd pop()` / `step()`: the linear `k` becomes a 4-key table;
  `release()` adds the 1 px spring tick; new `slide_in(c, from_px, seconds)` used by
  `achievements.gd _show_toast()` and `desire_banner.gd`. No palette change.
- **Works on web/phone**: yes; moves and scales Controls only.
- **Effort**: S
- **Impact**: 2
- **Risk**: `test_ui_anim` (50 checks) asserts the scale curve and the 2 px press; `test_hud_fade` and
  toast suites read positions; Reduce motion: colour flash only, toasts at rest.
- **Researched by**: DeepSeek (checked and merged by Claude)

#### U2. Pixel screen transitions

- **Name**: Changing screens (start to game, loading, town to dungeon, the Fall screen) covers the
  picture in a 4 x 4 Bayer dissolve over 0.3 s, or with an iris that closes on the door in 4 px steps,
  instead of a hard cut.
- **Seen in**: Godot Shaders "Dithering / Screen Door Transparency" (CC0)
  https://godotshaders.com/shader/dithering-screen-door-transparency/, "Bayer Dithering" (CC0)
  https://godotshaders.com/shader/bayer-dithering/ and "Simple Circle Transition" (CC0)
  https://godotshaders.com/shader/simple-circle-transition/. The Legend of Zelda: A Link to the Past's
  iris (general knowledge).
- **Free tool**: Godot canvas_item shader on a ColorRect (no screen read).
- **In Corner Kingdoms**: new `assets/shaders/screen_fade.gdshader` (`progress`, `centre`, `mode`) and
  `scripts/screen_fade.gd` on a top CanvasLayer, hidden and `mouse_filter = IGNORE` when idle; hooked to
  `start_screen.gd`, the town and dungeon switch and the Fall screen. Written fresh from the CC0 ideas.
  `outline` cover, `gold2` iris edge: no palette change.
- **Works on web/phone**: yes; one opaque quad during the change, no screen copy (verified in docs:
  canvas_item shaders in Compatibility).
- **Effort**: M
- **Impact**: 2
- **Risk**: screenshot suites (`grow_shot` and the other `*_shot.gd`) must never catch it; input during
  the 0.3 s; which events get one is Jamie's call; Reduce motion: instant cut.
- **Researched by**: DeepSeek (checked and merged by Claude)

#### U3. Readable floating numbers

- **Name**: Every number drawn over the world gets one 1 px dark outline under its fill, rises on a
  slight arc, and keeps a colour meaning (gold gain, red loss, green heal); numbers that spawn on the
  same spot stack 5 px apart instead of printing over each other. One effect only, no glow or extra
  shadow.
- **Seen in**: Godot docs "CanvasItem" https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html
  (`draw_string_outline`) and "Label" https://docs.godotengine.org/en/4.7/classes/class_label.html
  (outline size and colour). Phoenix Dungeon "How to Use Pixel Fonts on a Website Without Hurting
  Readability"
  https://www.phoenixdungeon.com/insight/how-to-use-pixel-fonts-on-a-website-without-hurting-readability
  (one effect on pixel text, not several). Vampire Survivors' damage numbers (general knowledge).
- **Free tool**: Godot `draw_string_outline` (verified in docs).
- **In Corner Kingdoms**: `world_fx.gd _draw()` and `float_text.gd _draw()` call `draw_string_outline`
  with the outline colour before `draw_string`; `world_fx.tick()` nudges a new float 5 px up when it
  lands on a live one. The army's 3 x 5 digits keep their plate (and see U5). The font is already crisp
  (antialiasing, hinting and subpixel positioning are off). No palette change.
- **Works on web/phone**: yes; one more string draw per float (8 at most).
- **Effort**: S
- **Impact**: 3
- **Risk**: float position checks in `test_vfx` / `test_impress` (keep the first float unmoved);
  screenshots.
- **Researched by**: DeepSeek (checked and merged by Claude)

#### U4. Tap ripple and corner-bracket cursor

- **Name**: A tap always answers with a tiny 1 px ring (5 x 5 then 9 x 9, 0.1 s), even when it hits
  nothing; the hovered or selected tile is marked by four 2 px corner brackets that blink, not a filled
  square; on the desktop a small palette cursor.
- **Seen in**: Godot docs "Input" https://docs.godotengine.org/en/4.7/classes/class_input.html
  (`set_custom_mouse_cursor`; its web limits are unverified). Godot Shaders "2D TileMap grid overlay
  with mouse highlight" (CC0) https://godotshaders.com/shader/2d-tilemap-grid-overlay-with-mouse-highlight/
  (idea only). Stardew Valley's tile cursor (general knowledge).
- **Free tool**: `tools/make_sprites.py` (brackets, cursor), Godot `_draw()`.
- **In Corner Kingdoms**: `touch_input.gd` emits the ring on touch down, drawn by a small node above the
  world and below the HUD; `grid_view.gd` draws brackets around the hover cell next to `fx/select.png`;
  `main.gd` sets the cursor on desktop only. White, gold2, outline: no palette change.
- **Works on web/phone**: yes; custom cursor on iOS Safari unverified (harmless: falls back).
- **Effort**: S
- **Impact**: 2
- **Risk**: touch suites (`test_phone_touch_taps`) counting events; the ring must not take input;
  screenshots.
- **Researched by**: DeepSeek (checked by Claude)

#### U5. HP bars with a ghost chip, ticks, and digits on demand

- **Name**: When HP drops the bar snaps down and a bright 1 px chip holds the old value for 0.1 s,
  then drains to it; bars get a 1 px tick every 4 px and a lighter top row. The "3/12" digits show only
  for the selected or hovered unit, so a fight is no longer buried in numbers.
- **Seen in**: Godot Shaders "Double Bar progress, for lerping or Rpg type drain!" (CC0)
  https://godotshaders.com/shader/double-bar-progress-for-lerping-or-rpg-type-drain/ (instant and
  trailing values; the drain itself needs outside code). Fighting games' delayed damage bars (general
  knowledge).
- **Free tool**: Godot `draw_rect` in `army.gd` (a shader per bar would break batching).
- **In Corner Kingdoms**: `army.gd draw_bars()`: per unit a draw-only `bar_ghost` and its age (never
  saved); ticks as 1 px `outline` rects; `_draw_text()` only for selected or hovered units (Claude's
  addition; Jamie's call). White, outline, green5, red3: no palette change.
- **Works on web/phone**: yes; 2-3 more rects per bar in the same canvas item.
- **Effort**: M
- **Impact**: 3
- **Risk**: `test_army` checks of `BAR_W`, bar geometry and the digits; Reduce motion: no drain.
- **Researched by**: DeepSeek (checked and extended by Claude)

#### U6. Count-up stock numbers

- **Name**: When a stock changes, the number rolls to the new value in about 10 steps over 0.18 s,
  with the existing flash; only the shown number rolls, the real value changes at once.
- **Seen in**: Godot docs "Tween" https://docs.godotengine.org/en/4.7/classes/class_tween.html
  (`tween_method`). The talk "Juice it or lose it" https://www.youtube.com/watch?v=Fy0aCDmgnxg (title
  only). Stardew Valley's gold counter (general knowledge).
- **Free tool**: a small counter in `stock_bar.gd` (or `Tween`, verified in docs).
- **In Corner Kingdoms**: `stock_bar.gd` keeps a shown value per resource and steps it in `_process`
  on real time; the `UiAnim.pop` still fires on the real change. Re-read `refresh()` first (DeepSeek
  read it by names only). No palette change.
- **Works on web/phone**: yes; a Label text change.
- **Effort**: S
- **Impact**: 2
- **Risk**: HUD suites that read the label right after `refresh()` (expose the final text); Reduce
  motion: final text at once.
- **Researched by**: DeepSeek (checked by Claude)

## 4. Top 10

Ranked by impact on Jamie's phone against effort and risk.

1. **S3 Quiet ground**: the single biggest fix; units, sparks and text stop fighting the grass.
2. **S5 Palette-mapped night**: night stops being a grey wash; pools stop turning grass lime.
3. **W8 Clumped ground scatter**: fields with clumps and clearings; hides the repeated tile.
4. **P1 World-anchored palette water**: lakes move and shine instead of flipping two frames.
5. **A1 Four-frame walk with a head bob**: every walking unit looks alive.
6. **S2 Grounded buildings**: buildings sit in the land instead of floating.
7. **U3 Readable floating numbers**: "+0.8 Imp" readable over any ground; cheap.
8. **A4 Hit-stop, draw-only**: hits gain weight with no simulation risk.
9. **P4 Cloud shadows**: the whole map moves gently; free inside the existing pass.
10. **U5 HP ghost bar, ticks and digits on demand**: fights become readable.

## 5. Staged build plan

Riskiest first: the stage that rewrites the one full-screen pass goes first, while everything else is
still as it is, so its effect is easy to see and easy to undo. Every stage below is written to be
pasted into a prompt as it stands.

**Rules for every stage** (paste with the stage): Godot 4.7.2, `gl_compatibility`, web and phone.
Keep 256 x 256, the sprite sizes, nearest filter and pixel snap. Art stays code-drawn in
`tools/make_sprites.py`; no AI art; `check_palette` prints PASS; no palette change unless Jamie said
yes. Write the failing check first, with data from the real JSON in `data/`. Run the gate one suite at
a time (every `tests/test_*.gd` except `test_base`); "0 failed" also needs no `SCRIPT ERROR` and exit
code 0. Perf: `tools/web_perf/run.py` and `perf_probe`, budget about +12 draw calls and +0.3 ms per
feature on the phone. Every effect obeys `Look.effects` and Reduce motion (`Look.motion()`), and nothing
new is saved. Commit as Jamie; a gameplay-visible change is done only when exported, deployed and the
served pck hash matches.

### Stage 1: the screen pass

- **Techniques**: S5 palette-mapped night, P5 biome grades and night vignette, P4 cloud shadows,
  P6 heat haze, S8 firelight rim, P1 palette water, P7 water reflections, P8 sun-angle shadows,
  S6 palette cycling (lava and torches; water goes through P1).
- **Files**: `assets/shaders/day_night.gdshader`, `scripts/day_night.gd`, `data/day_night.json`,
  `data/biomes.json`, new `assets/shaders/water.gdshader`, `scripts/terrain_view.gd`,
  `scripts/lights.gd` (light kinds), `scripts/grid_view.gd` and `scripts/trees.gd` (shadows),
  `tools/make_sprites.py` (lookup tables, shadow silhouettes, torch cycle).
- **Tests**: `test_day_night` (131), `test_lights`, `test_look`, `test_ambience`, terrain and water
  suites, `day_night_shot`, `lights_shot`, `biome_shot`, `light_check`; new checks: no two palette
  colours share a lookup cell, every table output is a palette colour, the pass still reads the screen
  once.
- **Check on screen**: the same spot at dawn, noon, dusk and night on meadow, desert and tundra; night
  colours stay in the palette (sample with a colour picker); pools fade in dithered steps; clouds slide
  over the land when the camera pans and stay on the ground; water shines and the pattern does not swim
  with the camera; heat haze only near fires.
- **Size**: L (two or three sessions).
- **Suggested worker**: Claude. It rewrites the one shader every frame goes through and must keep 131
  day/night checks honest; that needs careful reasoning more than volume.

### Stage 2: ground and building art

- **Techniques**: S3 quiet ground, W8 clumped scatter, W5 dither blend band, W4 soft seams,
  S2 grounded buildings, S1 selective outlines, S4 tree and rock variety, S7 biome recolours.
- **Files**: `tools/make_sprites.py` (`_mottle`, `_flecks`, `grass_base`, `_ground_detail`,
  `_rich_ground`, `finish`, `Canvas.outline`, `make_trees`, `_obstacle`, new `make_edges`,
  `dither_band`, `recolor`, `ground_contact`, an orphan-pixel check), `scripts/terrain_view.gd`,
  `scripts/trees.gd`, `scripts/grid_view.gd`, `tools/sprite_hashes.json`, `tools/hand_edited.txt`.
- **Tests**: `check_palette`, the new orphan check, terrain suites, `test_big_map` / `test_yards`
  (sprite sizes unchanged), tree suites, `test_look`, `biome_shot`, `grow_shot` (256 UI), `art_shot`.
- **Check on screen**: a meadow with no units reads as calm; units and sparks pop against it; no grid
  until a building is being placed; roads and coasts have ragged edges; buildings sit in the ground;
  a forest shows several tree shapes.
- **Size**: L.
- **Suggested worker**: Claude leads (outline and value rules, the checks) and hands DeepSeek the bulk
  drawing (edge sets, decor sprites, tree variants) as separate briefs: the rules need judgement, the
  sprite rows are volume.

### Stage 3: units in motion

- **Techniques**: A1 four-frame walk, A2 anticipation, A3 smear frame, A4 draw-only hit-stop,
  A5 squash and stretch, A6 follow-through, A7 sub-pixel idle, D3 afterimage trail, P2 palette sprite
  shader, P3 pixel dissolve.
- **Files**: `tools/make_sprites.py` (`UNIT_ROWS`, `make_units`, `flash_frames`, `make_villagers`,
  the wolf and boss frames, new `smear`, `squash`), `scripts/army.gd` (`_draw`, frame choice),
  `scripts/impacts.gd`, `scripts/wolf.gd`, new `assets/shaders/unit.gdshader`, `scripts/vfx.gd`.
- **Tests**: `test_army`, `test_wolf_unit`, `test_vfx` (73), `balance_sim` and `raid_sim` must not
  move (everything is draw-only), `rts_shot`, `armies8_shot`, `check_palette`.
- **Check on screen**: a soldier walks with a bob; a melee swing shows wind-up, smear and a held strike;
  hits freeze the pair for a blink while sparks fly; the wolf's lunge leaves a ghost; deaths dissolve;
  the selected unit's outline turns gold.
- **Size**: L.
- **Suggested worker**: DeepSeek for the frame rows (many similar sprites, easy to check with the
  palette and size suites); Claude for A4, P2 and P3 (draw-only timing and the shader, where a slip
  changes the simulation or breaks batching).

### Stage 4: weather and world life

- **Techniques**: W7 weather days, D6 rain, D7 snow caps, W6 visible wind, D5 smoke, W1 birds,
  W2 butterflies, W3 pond life, W9 falling leaves, D8 embers.
- **Files**: new `scripts/weather.gd`, `scripts/birds.gd`, `scripts/day_fx.gd`, `scripts/lake_fx.gd`;
  `scripts/ambience.gd`, `scripts/idle_fx.gd`, `scripts/vfx.gd`, `scripts/main.gd`,
  `scripts/day_night.gd` (overcast value), `tools/make_sprites.py` (birds, butterflies, leaves, smoke
  frames), `data/ambience.json`.
- **Tests**: `test_ambience`, `test_night_ambience`, `test_idle_fx`, `test_building_loops`,
  `test_vfx`, `test_day_night`, `alive_perf`, `ambience_shot`, `night_ambience_shot`; new checks:
  weather depends only on the day number, nothing weather-related is saved.
- **Check on screen**: step the day number through a rain day, a fog day and a snow day; birds cross
  by day, never at night; smoke leans in the breeze; leaves drop now and then; embers rise from fires.
- **Size**: L (each layer can land alone).
- **Suggested worker**: DeepSeek. Ten small, self-contained drawers built on patterns the game already
  has (`night_fx.gd`, the `vfx.gd` pool); Claude reviews perf numbers and the no-save rule.

### Stage 5: impact and UI feel

- **Techniques**: D1 layered impact stack, D2 trauma shake, D4 footstep dust and prints (worn paths
  last), U1 overshoot pop and slide-in, U2 screen transitions, U3 readable floating numbers, U4 tap
  ripple and brackets, U5 HP ghost bar and digits on demand, U6 count-up numbers.
- **Files**: `scripts/vfx.gd`, `scripts/impacts.gd`, `scripts/camera_rig.gd`, `scripts/walkers.gd`,
  `scripts/ui_anim.gd`, `scripts/achievements.gd`, `scripts/desire_banner.gd`, new
  `scripts/screen_fade.gd` and its shader, `scripts/world_fx.gd`, `scripts/float_text.gd`,
  `scripts/touch_input.gd`, `scripts/grid_view.gd`, `scripts/army.gd` (`draw_bars`, `_draw_text`),
  `scripts/stock_bar.gd`.
- **Tests**: `test_vfx`, `test_ui_anim` (50), `test_hud_fade`, `test_achievements`,
  `test_desire_banner`, `test_army`, `test_phone_touch_taps`, `test_camera`, `grow_shot`, `hud_shot`,
  `phone_deck_shot`.
- **Check on screen**: a fight on the phone at 1x: hits read as flash, sparks, dust; HP digits only on
  the selected unit; "+5 Wood" readable over snow; a toast drops in with a bounce; start to game
  dissolves.
- **Size**: M.
- **Suggested worker**: DeepSeek, with Gemma for test fixtures and expected values: the changes are
  small and well bounded by existing suites; Claude reviews the test edits (no assertion weakened).

## 6. Jamie's calls

1. **Expand the palette?** Every entry above fits the 32 colours. A few more (a warm night amber, a
   second water blue) would help S5 and P1. **Recommendation: no for now**; build Stage 1 and look
   again.
2. **Grid lines only while placing a building?** (S3) **Recommendation: yes.** The grid is the
   loudest thing on the ground today.
3. **Weather days, and how often?** (W7) Look only, worked out from the day number, never saved.
   **Recommendation: yes, about 1 day in 4 not clear**, rain and snow only on biomes that fit.
4. **Hit-stop draw-only, or a real local freeze?** (A4) **Recommendation: draw-only**: the same feel
   with no risk to balance or the sims.
5. **Keep the cheap-light choice?** (S8, P8 stay within it: no Light2D, normal maps or dynamic
   shadows.) **Recommendation: keep it.** P8's shadows are baked silhouettes that change three times a
   day; say if even that is too much.
6. **Which events get a screen transition?** (U2) **Recommendation: start to game, load, and town to
   dungeon only**; never on menus or panels.
7. **HP digits only on the selected or hovered unit?** (U5) **Recommendation: yes**, bars always,
   digits on demand.
8. **Workers per stage?** **Recommendation: as in section 5**: Claude for Stage 1 and the leads of
   Stages 2 and 3, DeepSeek for the bulk of Stages 2-5, Gemma for fixtures.
9. **A free tool for hand touch-ups?** Art is code-drawn, so none is needed to build this plan.
   **Recommendation: Pixelorama** (free, MIT) if Jamie wants to sketch or preview a frame strip;
   Aseprite (paid) is not needed.

## 7. Sources

Every link in sections 1-6, in the order first used, as printed by
`C:\Users\jamie\prompts\ck-look\check_look_doc.py`.

- https://www.slynyrd.com/blog/2019/10/21/pixelblog-22-top-down-character-sprites
- https://www.slynyrd.com/blog/2025/3/24/pixelblog-55-top-down-character-animation
- https://docs.godotengine.org/en/4.7/classes/class_canvasitem.html
- https://www.gamedeveloper.com/production/the-12-principles-of-animation-in-video-games
- https://cxong.github.io/2023/03/12-principles-of-animation
- https://www.slynyrd.com/blog/2018/9/8/pixelblog-9-melee-attacks
- https://sourcegaming.info/2015/11/11/thoughts-on-hitstop-sakurais-famitsu-column-vol-490-1/
- https://gamedesign.gg/glossary/hit-stop/
- https://gamedev-cheatsheet.com/concepts/hit-stop/
- https://www.youtube.com/watch?v=AJdEqssNZ-U
- https://tinywarriorgames.com/2019/01/04/game-development-pixel-art-sub-pixel-animation/
- https://lospec.com/articles/pixel-art-outlines
- https://lospec.com/articles/pixel-art-outlines-part-2-using-color
- https://icewyrmgames.github.io/research/reducing-visual-confusion-in-your-game
- https://www.androidarts.com/pixtut/pixelart.htm
- https://www.slynyrd.com/blog/2023/3/26/pixelblog-43-top-down-tiles-part-2
- https://www.gamedeveloper.com/programming/graveyard-keeper-how-the-graphics-effects-are-made
- https://defold.com/tutorials/grading/
- https://iangilman.substack.com/p/next-living-worlds
- https://godotshaders.com/shader/colour-correction-grading/
- https://www.alanzucconi.com/?p=10365
- https://docs.godotengine.org/en/4.7/tutorials/rendering/renderers.html
- https://docs.godotengine.org/en/4.7/tutorials/shaders/screen-reading_shaders.html
- https://en.wikipedia.org/wiki/Color_cycling
- https://experiments.withgoogle.com/canvas-cycle
- https://80.lv/articles/color-cycling-from-the-90s-returns-with-html5
- https://godotshaders.com/shader/palette-swap-no-recolor-recolor/
- https://pixel-beef.itch.io/xdasher/devlog/192949/4-things-we-did-to-add-light-and-depth-to-our-pixel-art-game
- https://godotshaders.com/shader/2d-rim-light/
- https://www.slynyrd.com/blog/2018/10/12/pixelblog-10-water-in-motion
- https://godotshaders.com/shader/pixel-art-water/
- https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/canvas_item_shader.html
- https://godotshaders.com/shader/2d-outline-stroke/
- https://godotshaders.com/shader/hit-flash-effect-shader/
- https://godotshaders.com/shader/bayer-dithering/
- https://godotshaders.com/shader/pixelated-dissolve-with-block-size/
- https://godotshaders.com/shader/topdown-game-2d-cloud-shader/
- https://godotshaders.com/shader/animated-grassy-wind-or-cloud-shadow-pixel-patches-overlay/
- https://godotshaders.com/shader/cloud-cast-shadow-shader-2d/
- https://godotshaders.com/shader/yoshis-island-shimmer-heat-haze-distortion/
- https://jacobknispel.itch.io/flowa/devlog/261753/2d-reflections-quick-dirty
- https://godotshaders.com/shader/pixel-art-explosion-shader-2d/
- https://docs.godotengine.org/en/4.7/tutorials/2d/custom_drawing_in_2d.html
- https://www.youtube.com/watch?v=Fy0aCDmgnxg
- https://godotshaders.com/shader/motion-smear-for-fast-sprites/
- https://nookipedia.com/wiki/Erosion
- https://www.slynyrd.com/blog/2021/7/16/pixelblog-33-wind-effects
- https://godotshaders.com/shader/modular-environmental-particles-dust-leaves-rain-etc/
- https://www.rmcad.edu/blog/the-art-of-environmental-effects-bringing-game-worlds-to-life/
- https://godotshaders.com/shader/rain-drop-floor-effect/
- https://godotshaders.com/shader/snow-that-settles-on-any-sprite/
- https://godotshaders.com/shader/pixel-fireflies-light-motes-2d/
- https://docs.godotengine.org/en/4.7/classes/class_cpuparticles2d.html
- https://docs.godotengine.org/en/4.7/tutorials/2d/particle_systems_2d.html
- https://slynyrd.com/blog/2020/1/23/pixelblog-25-motion-cycles
- https://www.fab.com/listings/746e36ad-f4c4-499f-b894-b0f39f4245d0
- https://godotshaders.com/shader/pixelated-animated-water/
- https://docs.godotengine.org/en/4.7/tutorials/2d/using_tilesets.html
- https://godotshaders.com/shader/dithering-screen-door-transparency/
- https://godotshaders.com/shader/2d-pixel-perfect-wind-sway-effect/
- https://pixeldreamerstudio.itch.io/cozy-vfx-godot/devlog/1864997/godot-4-wind-sway-shader-for-2d-grass-and-trees-roots-that-stay-put-on-a-sprite-sheet-and-plants-that-dont-all-lean-at-once
- https://godotshaders.com/shader/2d-fog-overlay-2/
- https://godotshaders.com/shader/2d-fog-overlay/
- https://pixor.art/learn/pixel-art-grass/
- https://docs.godotengine.org/en/4.7/classes/class_tween.html
- https://www.slynyrd.com/blog/2020/2/23/pixelblog-26-uxui-design-basics
- https://godotshaders.com/shader/simple-circle-transition/
- https://docs.godotengine.org/en/4.7/classes/class_label.html
- https://www.phoenixdungeon.com/insight/how-to-use-pixel-fonts-on-a-website-without-hurting-readability
- https://docs.godotengine.org/en/4.7/classes/class_input.html
- https://godotshaders.com/shader/2d-tilemap-grid-overlay-with-mouse-highlight/
- https://godotshaders.com/shader/double-bar-progress-for-lerping-or-rpg-type-drain/

## 8. Jamie's answers (2026-12-18)

Given after reading section 6. Where an answer differs from a recommendation, the answer wins.

1. **Palette: expand it**, darker and gloomy, not eye candy. Mood, in our own words (the named
   reference stays in the private brief): a cursed forest that never fully brightens; cold
   blue-grey and moss shadows, purple-black nights, fog, warm torch light as almost the only warm
   colour. Original art only: no copying or colour-sampling from any game.
2. **Grid lines only while placing a building: yes.**
3. **Weather days: yes.** A spell every 2 to 6 day/night cycles, lasting half a cycle. Rain, Fog,
   Thunderstorm, and Snow on the ice map only. **Small gameplay effects** (not looks only), tuned
   with the sims.
4. **Hit-stop: picture only** (A4 as written).
5. **Cheap light: overridden.** Use real lights: PointLight2D, normal maps and shadows, measured on
   the phone first. Plus torches placed at random around the map, with rich animated flames.
6. **Screen transitions**: start screen to game, the Esc menu popping up (Esc already pauses), and
   exit, each with a small sound. Plus a save icon with a short progress bar on every save.
7. **HP digits only on the selected unit: yes.** Also: everything can be selected to inspect it
   (enemies, the wolf, villagers, buildings), but only the player's own soldiers take orders.
8. **Workers**: DeepSeek writes most of the code with Opus's guidance and review; Gemma (16k
   context) does short writing and research. Many Hermes sessions are fine.
9. **Pixelorama: yes.** Tools may be downloaded from official sources after an unbiased DeepSeek
   safety review, without asking Jamie each time.
10. **Daytime brightness**: dim, overcast days and properly dark nights (units must stay readable
    on a phone).
