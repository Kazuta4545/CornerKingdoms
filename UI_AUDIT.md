# UI audit: where does the UI get in the way? (Dusk B-uiaudit, read-only)

Measured by `tests/ui_audit.gd` (a measuring script, not a suite: it asserts nothing).
Run (real window for the PNGs, `--no-shots` for the numbers alone):

    godot --path . --rendering-driver opengl3 -s res://tests/ui_audit.gd
    godot --headless --path . -s res://tests/ui_audit.gd -- --no-shots

Outputs (outside the repo): `C:/Users/jamie/prompts/ck-dusk/shots/uiaudit/`
- `ui_audit.json` — every number: each STOP Control, its rect, its empty pixels, every panel, reachability, per-layout camera.
- `<layout>_<state>.png` — the clean 1:1 screenshot.
- `<layout>_<state>_outlined.png` — the same screenshot with the click-catching regions outlined:
  **red** = the Control catches clicks over pixels with no button, text or icon (empty space: padding, panel background),
  **gold** = it only catches clicks over a real button, text, icon or painted surface (minimap, impress meter).

The audit changed no game file. The town used: village mode on, Meadow, Keep at (23, 39), 2 Houses, Farm,
Storehouse, Road, Woodcutter, Quarry, Market, Barracks, Research, a Wolf Den, one army flag, 5000 of each resource,
the tutorial hint a real game shows in this town ("Every building grows your ring of land"), and a message
line ("Farm built! Build inside the ring."). The camera is fixed at the same view in every state
(desktop cam (280, 560); portrait cam (280, 536)) and the real mouse edge-scroll is switched off, so the
numbers are repeatable. `tests/test_phone_deck.gd` PHONES are the four phone layouts.

## Definitions (read these before the numbers)

- **Click-catching Control** = a visible Control whose `mouse_filter == Control.MOUSE_FILTER_STOP` whose rect
  touches the canvas. In Godot 4 a STOP Control consumes the click and the map's `_unhandled_input` never sees it;
  a PASS / IGNORE Control does not. Every STOP Control counts, including a `PanelContainer` root that stops the
  click for its whole background (`PanelContainer`, `Button`, `TextureButton`, the minimap `Control`,
  the impress meter, the phone deck, the deck shield). PASS rows/boxes inside a STOP panel cannot help while
  the panel root is STOP.
- **Map area** = the part of the canvas the map is drawn in: desktop/landscape `[0, 0, 256, 208]`
  (53,248 px; 48 px toolbar strip below), every portrait phone `[0, 0, 256, 256]` (65,536 px; the deck is
  below y 256). `main.map_bottom()` / `camera.view_size - camera.bottom_margin`.
- **Covers % of map** = map-area pixels where that panel's STOP Control is the **top-most** catch, divided by
  the map area. Overlaps are attributed to the control drawn last (higher CanvasLayer/z, later in the tree).
- **Empty-but-catching px** = pixels of the catch that are on the map area and have **no** visible BaseButton,
  Label with text, TextureRect with an icon, or painted interactive surface under them (minimap, impress
  meter, Den spirit bar, People impress bar, weather icon). The root panel background, padding, row gaps and
  unused width are "empty". When another visible panel's text happens to be under the pixel (the hint banner
  crossing the Research panel, see problem 4) it counts as text; the panel's own empty part is the rest.
- **Tiles never clickable** = of the 3,072 tiles of the 48 x 64 grid (the three played maps share the grid in
  `data/buildings.json`), a tile is unreachable if **no** integer camera position inside its real clamp
  (`camera.min_cam()..max_cam()` at zoom 1) puts the tile centre in the map area outside every STOP rect.
  See "Reachability" below. Both played maps asked for (`meadow`, `glacier_teeth`) have the same 48 x 64
  grid and the same clamp, so both give the same list; the JSON lists each map id separately.

## 1. Normal play state, per layout (Keep placed, hint and message showing)

Absolute map-area pixels; a percentage of that layout's map area. "Tiles never clickable" is 0 in every row.

| Layout | Panel (Control that catches) | Rect x,y w x h | Covers px | Covers % of map | Empty-but-catching px | Tiles never clickable |
|---|---|---|---|---|---|---|
| Desktop 256x256 (map 256x208) | quest box (`QuestPanel`, PanelContainer) | 1,15 140x40 | 5,600 | 10.52% | 1,652 | 0 |
| Desktop | minimap (`Minimap` Control) | 204,14 52x44 | 2,288 | 4.30% | 0 | 0 |
| Desktop | HUD flag button (`Button`) | 204,59 40x14 | 560 | 1.05% | 0 | 0 |
| Desktop | HUD People button (`Button`) | 204,74 52x14 | 728 | 1.37% | 0 | 0 |
| Desktop | impress meter (`ImpressMeter`) | 161,1 50x12 | 600 | 1.13% | 0 | 0 |
| Desktop | toolbar (`Toolbar` PanelContainer, below the map) | 0,208 256x48 | 0 | 0.00% | 0 (5,122 of 12,288 on canvas) | 0 |
| **Desktop total caught over the map** | | | **9,776** | **18.36%** | **1,652** | **0** |
| iPhone 13 256x497 (map 256x256) | quest box | 1,15 140x40 | 5,600 | 8.54% | 1,652 | 0 |
| iPhone 13 | minimap | 204,14 52x44 | 2,288 | 3.49% | 0 | 0 |
| iPhone 13 | impress meter | 161,1 50x12 | 600 | 0.92% | 0 | 0 |
| iPhone 13 | phone deck (below the map) | 0,256 256x241 | 0 | 0.00% | 0 (20,236 of 61,696 on canvas) | 0 |
| **iPhone 13 total caught over the map** | | | **8,488** | **12.95%** | **1,652** | **0** |
| iPhone 13 Pro Max 256x443 | same 3 map panels (identical rects/px) | — | 8,488 | 12.95% | 1,652 | 0 |
| Pro Max | phone deck | 0,256 256x187 | 0 | 0.00% | 0 (15,526 of 47,872) | 0 |
| iPhone SE 256x549 | same 3 map panels (identical rects/px) | — | 8,488 | 12.95% | 1,652 | 0 |
| iPhone SE | phone deck | 0,256 256x293 | 0 | 0.00% | 0 (33,440 of 75,008) | 0 |
| Pixel 7 256x551 | same 3 map panels (identical rects/px) | — | 8,488 | 12.95% | 1,652 | 0 |
| Pixel 7 | phone deck | 0,256 256x295 | 0 | 0.00% | 0 (40,320 of 75,520) | 0 |
| Landscape (phone sideways, plan off) | identical to Desktop (256x256, same 4 panels + toolbar) | — | 9,776 | 18.36% | 1,652 | 0 |

All four portrait layouts use the same 256 x 256 map area with the same panels at the same coordinates;
only the deck below the map differs. On phones the HUD flag row and People button are hidden (`hud.gd:145-148`);
the deck's action row replaces them. The phone decks are STOP Controls below the map: they cover 0 map px.

Also on screen but click-through (checked, not STOP): stock bar 256x14 = 3,584 px (6.73% desktop / 5.47% phone,
`stock_bar.gd:36`, IGNORE); hint banner [34,193,188,14] = 2,632 px (4.94% desktop, `tutorial.gd:39`, IGNORE, hidden
in portrait — the deck info line says the hint); inspect panel [3,145,51,42] = 2,142 px (4.02%, `inspect_panel.gd:29`,
IGNORE); weather icon 14x14 (196 px, `weather_hud.gd:29`, IGNORE); achievement toast [57,176,142,18] = 2,556 px
(`achievements.gd:166`, IGNORE); save badge 14x13 at bottom-right (182 px, `save_icon.gd:108`, IGNORE); the
toolbar's hover info box (`toolbar.gd:483`, IGNORE).

## 2. Every panel set, per layout

Total map-area pixels caught (sum of the top-most STOP attribution; "research panel 44368/9804" =
caught px / empty-but-catching px of that panel over the map). Tiles never clickable = 0 in every state
(all 54 measured states, 6 layouts; every state checked both map ids).

### Desktop 256 x 256 (map 53,248 px)

| Layout | State (panels open) | Panels catching over the map (caught / empty px) | Map blocked px | % of map | Tiles never clickable |
|---|---|---|---|---|---|
| desktop | normal | quest box 5600/1652, minimap 2288/0, HUD 1288/0, impress meter 600/0 | 9,776 | 18.36% | 0 |
| desktop | toolbar_page_last (build bar page 2) | same as normal (toolbar is below the map; 16 STOP / 5,522 empty canvas px) | 9,776 | 18.36% | 0 |
| desktop | shop_closed (build bar, shop shut) | same as normal (toolbar 6 STOP / 8,242 empty canvas px) | 9,776 | 18.36% | 0 |
| desktop | barracks_opened (roof flag armed, message line) | same as normal (status text only; no train row in town) | 9,776 | 18.36% | 0 |
| desktop | research_panel | research panel 44368/9804, impress meter 600/0, minimap 524/0, HUD 140/0 | 45,632 | 85.70% | 0 |
| desktop | den_panel | den panel 17888/3304, minimap 1112/0, quest box 1037/341, impress meter 600/0, HUD 504/0 | 21,141 | 39.70% | 0 |
| desktop | people_panel | people panel 40068/5364, minimap 1028/0, impress meter 600/0, HUD 448/0 | 42,144 | 79.15% | 0 |
| desktop | inspect_panel (A-select info panel open) | same as normal (inspect panel is IGNORE) | 9,776 | 18.36% | 0 |
| desktop | desire_panel (banner panel open) | desire panel 7168/3480, quest box 5600/1652, minimap 2288/0, HUD 1288/0, impress meter 600/0 | 16,944 | 31.82% | 0 |
| desktop | quest_collapsed | minimap 2288/0, HUD 1288/0, impress meter 600/0, quest box 592/244 | 4,768 | 8.95% | 0 |
| desktop | transients (weather icon + save badge + achievement toast) | same as normal (all three IGNORE) | 9,776 | 18.36% | 0 |
| desktop | busy_all (People + inspect + desire panel + transients) | people panel 33540/4720, desire panel 7168/3480, minimap 1028/0, impress meter 600/0, HUD 448/0 | 42,784 | 80.35% | 0 |
| landscape | normal | same as desktop normal | 9,776 | 18.36% | 0 |

### Portrait phones (map 65,536 px; identical map-panel numbers on all four phones)

| Layout | State (panels open) | Panels catching over the map (caught / empty px) | Map blocked px | % of map | Tiles never clickable |
|---|---|---|---|---|---|
| all 4 phones | normal | quest box 5600/1652, minimap 2288/0, impress meter 600/0 | 8,488 | 12.95% | 0 |
| iPhone SE only | deck_last_page (page 3 of the 4-col grid, < > shown) | same as normal | 8,488 | 12.95% | 0 |
| all 4 phones | barracks_opened | same as normal (message in the deck status line) | 8,488 | 12.95% | 0 |
| all 4 phones | research_panel | research panel 44368/10120, impress meter 600/0, minimap 524/0 | 45,492 | 69.42% | 0 |
| all 4 phones | den_panel | den panel 17888/3304, minimap 1112/0, quest box 1037/341, impress meter 600/0 | 20,637 | 31.49% | 0 |
| all 4 phones | people_panel | people panel 40068/5364, minimap 1028/0, impress meter 600/0 | 41,696 | 63.62% | 0 |
| all 4 phones | inspect_panel | same as normal (IGNORE) | 8,488 | 12.95% | 0 |
| all 4 phones | desire_panel | desire panel 7168/3480, quest box 5600/1652, minimap 2288/0, impress meter 600/0 | 15,656 | 23.89% | 0 |
| all 4 phones | quest_collapsed | minimap 2288/0, impress meter 600/0, quest box 592/244 | 3,480 | 5.31% | 0 |
| all 4 phones | transients | same as normal (IGNORE) | 8,488 | 12.95% | 0 |
| all 4 phones | busy_all | people panel 33540/4765, desire panel 7168/3480, minimap 1028/0, impress meter 600/0 | 42,336 | 64.60% | 0 |

Phone deck (below the map, 0 map px, root STOP swallows everything in the deck):

| Layout | Deck rect | Canvas px | Empty-but-catching canvas px | Share of deck | STOP Controls in the deck |
|---|---|---|---|---|---|
| iPhone 13 (241 px deck) | 0,256 256x241 | 61,696 | 20,236 | 32.8% | 24 |
| Pro Max (187 px deck) | 0,256 256x187 | 47,872 | 15,526 | 32.4% | 24 |
| iPhone SE (293 px deck) | 0,256 256x293 | 75,008 | 33,440 | 44.6% | 14 (and 14 on the last page) |
| Pixel 7 (295 px deck) | 0,256 256x295 | 75,520 | 40,320 | 53.4% | 24 |

Deck plan values (PhoneLayout.plan): iPhone 13 button 36, 6 cols, 3 rows; Pro Max 30, 7 cols, 3 rows;
iPhone SE 48, 4 cols, 2 rows (the only one that pages in real play: 3 pages of 6); Pixel 7 32, 7 cols,
5 planned rows (18 slots use 3). The deck's `_back` (drawn background) is IGNORE, the root is STOP
(`phone_deck.gd:255`), and the status/info labels + buttons are children.

### Every STOP Control over the map, by state (desktop; the full list with all fields is in ui_audit.json)

`main/CanvasLayer` is the unnamed `CanvasLayer` main builds as `ui_layer` (`main.gd:260-263`).
"red"/"gold" is the outline colour on the screenshots (any empty pixel inside the control's own rect).

Normal state:

| Panel | Control path | Class | Rect | Caught map px | Empty px | Outline |
|---|---|---|---|---|---|---|
| quest box | main/CanvasLayer/QuestPanel | PanelContainer | 1,15 140x40 | 5600 | 1652 | red |
| minimap | main/CanvasLayer/VBoxContainer/Control | Control | 204,14 52x44 | 2288 | 0 | gold |
| HUD | main/CanvasLayer/VBoxContainer/HBoxContainer/Button (People) | Button | 204,74 52x14 | 728 | 0 | gold |
| impress meter | main/CanvasLayer/PanelContainer/HBoxContainer/ImpressMeter | HBoxContainer | 161,1 50x12 | 600 | 0 | gold |
| HUD | main/CanvasLayer/VBoxContainer/GridContainer/Button (flag) | Button | 204,59 40x14 | 560 | 0 | gold |

Research panel open (the panel root catches 40,828 px of its own 44,368; its 8 buttons 3,540 px more:
4 Start 2,112 + 3 tier tabs 1,296 + x 132; the rest of the panel's rect is under the HUD/minimap column:
524 + 140 px):

| Panel | Control path | Class | Rect | Caught map px | Empty px | Outline |
|---|---|---|---|---|---|---|
| research panel | main/CanvasLayer/ResearchPanel | PanelContainer | 10,16 236x188 | 40828 | 9804 | red |
| research panel | …/VBoxContainer/VBoxContainer/HBoxContainer/CenterContainer/Button (4 × Start) | Button | 195,{50,98,122,146} 44x12 | 528 each | 0 | gold |
| research panel | …/ResearchPanel/VBoxContainer/HBoxContainer/Button (3 tier tabs) | Button | {111,151,191},19 36x12 | 432 each | 0 | gold |
| research panel | …/ResearchPanel/VBoxContainer/HBoxContainer/Button (x) | Button | 231,19 11x12 | 132 | 0 | gold |
| minimap | main/CanvasLayer/VBoxContainer/Control | Control | 204,14 52x44 | 524 | 0 | gold |
| HUD | …/HBoxContainer/Button (People) | Button | 204,74 52x14 | 140 | 0 | gold |
| impress meter | …/ImpressMeter | HBoxContainer | 161,1 50x12 | 600 | 0 | gold |

People panel open (root 35,492 px = 40,068 − 4,576 px of its 11 buttons; all buttons gold: Auto
[120,19,32x16] 512, Always [152,19,62x16] 992, x [214,19,16x16] 256, 8 −/+ buttons 16x22 at x 198/214,
y 59/83/107/131, 352 px each; minimap 1,028 + HUD row leftovers 140+308 px are the HUD showing at
x 204..255 right of the panel):

| Panel | Control path | Class | Rect | Caught map px | Empty px | Outline |
|---|---|---|---|---|---|---|
| people panel | main/CanvasLayer/PeoplePanel | PanelContainer | 22,16 212x189 | 35492 | 5364 | red |
| people panel | …/VBoxContainer/HBoxContainer/Button (Auto // Always OFF // x) | Button | 120,19 32x16 // 152,19 62x16 // 214,19 16x16 | 512 // 992 // 256 | 0 | gold |
| people panel | …/VBoxContainer/VBoxContainer/HBoxContainer/CenterContainer/HBoxContainer/Button (8 × – / +) | Button | 198/214,{59,83,107,131} 16x22 | 352 each | 0 | gold |
| minimap / HUD / meter | as above | | | 1028 / 448 / 600 | 0 | gold |

Den panel open (root 11,676 px + 6 buttons; the quest box keeps an exposed strip of 1,037 px):

| Panel | Control path | Class | Rect | Caught map px | Empty px | Outline |
|---|---|---|---|---|---|---|
| den panel | main/CanvasLayer/DenPanel | PanelContainer | 24,16 208x86 | 11676 | 3304 | red |
| den panel | …/VBoxContainer/HBoxContainer/Button (4 × Free/Gather/Build/Hunt) | Button | 31/80/129/178,53 47x16 | 752 each | 0 | gold |
| den panel | …/VBoxContainer/HBoxContainer/Button (Command // Back to job) | Button | 31,70 // 129,70 96x16 | 1536 each | 0 | gold |
| den panel | …/VBoxContainer/HBoxContainer/Button (x) | Button | 217,19 11x12 | 132 | 0 | gold |
| quest box | main/CanvasLayer/QuestPanel | PanelContainer | 1,15 140x40 (exposed strip) | 1037 | 341 | red |
| minimap / HUD / meter | as above | | | 1112 / 504 / 600 | 0 | gold |

Desire panel open (the banner panel is placed beside the banner; rect here at the audit camera [30,114,224,32];
it moves with the camera):

| Panel | Control path | Class | Rect | Caught map px | Empty px | Outline |
|---|---|---|---|---|---|---|
| desire panel | main/CanvasLayer/DesireBannerPanel | PanelContainer | 30,114 224x32 | 7168 | 3480 | red |
| quest box | main/CanvasLayer/QuestPanel | PanelContainer | 1,15 140x40 | 5600 | 1652 | red |
| minimap | main/CanvasLayer/VBoxContainer/Control | Control | 204,14 52x44 | 2288 | 0 | gold |
| HUD | …/HBoxContainer/Button // …/GridContainer/Button | Button | 204,74 52x14 // 204,59 40x14 | 728 // 560 | 0 | gold |
| impress meter | …/ImpressMeter | HBoxContainer | 161,1 50x12 | 600 | 0 | gold |

Busy (People + inspect + desire panel + weather/save/toast): the desire strip [30,114,224,32] overlaps the
People panel [22,16,212,189] in [30..234] x [114..146] = 6,528 px, exactly the difference between People's
40,068 px alone and its 33,540 px here; the desire panel keeps 7,168/3,480; People's own empty catch falls
from 5,364 to 4,720 px because 644 of its empty px are now under the strip. The four −/+ buttons of the
Miner and Trader rows lose the strip's 15 rows each (352 -> 112 px each); see the state table for totals.

The Quest collapsed state: `QuestPanel` [1,15,37x16] catches 592 px with 244 empty (41.2%).

## 3. Reachability (all 3,072 tiles of meadow and glacier_teeth)

Method (computed, not clicked): at zoom 1 (the default in `data/camera.json`; wheel/pinch not used) screen =
world - camera, the camera is a whole-pixel `Vector2i` clamped to `min_cam()..max_cam()`:
- desktop and landscape: view 256 x 256, bottom margin 48 -> visible world 256 x 208, min (0,0), max (512,816);
- every portrait phone: view 256 x `plan.height`, bottom margin = `plan.deck` -> visible world 256 x 256,
  min (0,0), max (512,768).
For a tile at world (x*16+8, y*16+8) the possible screen points form a rectangle
`[wx-max_cam.x, wx-min_cam.x] x [wy-max_cam.y, wy-min_cam.y]` clipped to the map area; the tile is
unreachable iff that whole rectangle is covered by STOP rects (prefix-summed per state).

Result: **0 tiles are unreachable in every measured layout and state** (desktop, landscape, iPhone 13, Pro Max,
iPhone SE, Pixel 7; normal, every popup, busy_all, collapsed quest, transients, toolbar pages, both map ids).
`ui_audit.gd` prints a self-check of the arithmetic: a fully blocked map area gives 3,072 (all tiles), an
empty one gives 0 — both as expected.

Why nothing is pinned: scrolling moves any tile across the whole map area except for the edge tiles, whose
possible screen band is thin: left column screen x 0..8, right column x 248..255, top row y 0..8, bottom row
y 200..207 on desktop (248..255 in portrait). Those bands stay clear in every state: the stock bar is IGNORE
(so screen rows 0..12 never catch), the right/bottom corners carry only the IGNORE save badge, and the widest
panel (Research 236 px, x 10..245) still leaves screen columns 0..9 and 246..255 free; People leaves 22 px on
each side. That is a property of the camera clamp plus the free margins, not of the panels being small: at a
given camera a tile that sits under a panel today (e.g. 10.52% of the map under the quest box, 75.25% under
the People panel) is hidden until it is scrolled out.

## 4. Busiest panels in normal play (visual map pixels, not only click-catching) and what could shrink

Desktop normal (map 53,248 px), top-down; nested panels noted:

| Rank | Panel | Rect | Map px | % of map | Catches clicks? |
|---|---|---|---|---|---|
| 1 | quest box | 1,15 140x40 | 5,600 | 10.52% | yes, whole panel STOP |
| 2 | HUD (minimap + flag + People button column, 14..88) | 204,14 52x74 | 3,848 | 7.23% | yes (minimap 2,288 + buttons 1,288) |
| 3 | stock bar (full-width top line) | 0,0 256x14 | 3,584 | 6.73% | no (IGNORE) except impress meter 600 px |
| 4 | hint banner | 34,193 188x14 | 2,632 | 4.94% | no (IGNORE); hidden in portrait |
| 5 | minimap (nested in HUD) | 204,14 52x44 | 2,288 | 4.30% | yes |
| 6 | impress meter (nested in stock bar) | 161,1 50x12 | 600 | 1.13% | yes (a real button) |

Portrait phones normal (map 65,536 px): quest box 5,600 px (8.54%), stock bar 3,584 px (5.47%),
HUD/minimap 2,288 px (3.49%), impress meter 600 px (0.92%). The deck is outside the map.

The top 3 in normal play (desktop and phone agree on the same three) and what could shrink without losing meaning:

1. **Quest box** (`QuestPanel`): 5,600 px (10.52% desktop / 8.54% phone), 1,652 of them empty catching (29.5%).
   Its parts: icon 8x12 at (4,17), header "Quest 8/13" 53x12 at (14,17), title 134x12 at (4,29), reward 134x12
   at (4,41) — three 12-px rows in a 40-px panel. What can shrink:
   - Make the root pass/ignore on its background and keep the header/title region catching: 1,652 px of dead
     catch goes (3.10% of the desktop map). Today the background has a job (a click anywhere collapses it,
     `quest_panel.gd:64-67`), so B-uiclear should decide between "click the header collapses" and a small
     collapse arrow — either way the 140x40 background stops catching.
   - Drop the reward from its own row to the header row when it is short ("+20W"), or hide the row when empty:
     12 px of height (1680 px of map) saved.
   - `title`/`reward` `custom_minimum_size.x = WIDTH - 6` (134) forces the 140 px width even for a 20-px
     reward; measuring the widest row and sizing to it saves the dead right side (the title "Train a party 1/3"
     is ~100 px). Collapsed already shrinks to 37x16 (592 px).
2. **HUD column** (`Hud` VBox, 204,14 52x74): 3,848 px (7.23%), 0 empty — every pixel is the minimap
   (2,288 px) or a real button (flag 40x14 = 560, People 52x14 = 728). What can shrink:
   - Minimap border 2 px -> 1 px (`minimap.gd:16`, BOX 48x40 line 17) saves ~176 px; drawing the map in a
     44x36 box instead of 48x40 (48x64 fits at the same 1.6 tiles/px) saves ~384 px and is still a full map.
   - The two 14-px button rows with 1 px separation: 12-px rows (the 10-px font fits) or putting the flag
     count on the minimap frame and moving People into the toolbar/stock bar would remove the 2.42% row
     column entirely. On phones these two rows are already hidden (`hud.gd:145-148`), leaving only 2,288 px.
   - The HUD already fades to 50% when not hovered (see problem 9): letting a faded HUD pass clicks is the
     single biggest "out of the way" win for this column, because 7.23% of the map stays clickable beneath
     a dimmed control.
3. **Stock bar** (`StockBar` PanelContainer, 0,0 256x14 = 3,584 px, 6.73% desktop / 5.47% phone): it is
   already out of the way for clicks (root + row + labels + icons IGNORE, `stock_bar.gd:36,48,59,68`); the
   only click-catching thing in it is the ImpressMeter 50x12 (600 px). Visually it is 14 px tall with 1-px
   top/bottom frame padding around a 12-px line of 8-px icons and 22-px-min-width numbers
   (`stock_bar.gd:62`, `custom_minimum_size.x = 22`). What can shrink: 14 -> 12 px height (margins 1 -> 0,
   saves 512 px of map), number min-width 22 -> 18 (numbers are 4 digits ~18 px; 5 items saves ~20 px width),
   "Pop 3/10" 40 px -> "3/10" (drops the word Pop, 18 px). The impress meter being STOP inside an otherwise
   click-through bar is intended (it opens People, `impress_meter.gd:48-55`) — just keep it the only target.

Popups worth slimming for the same pass (their rects from section 2): People 212x189 = 40,068 px (75.25% /
61.14%) with 5,364 empty catching; Research 236x188 = 44,368 px (83.32% / 67.70%) with 9,804 empty;
Den 208x86 = 17,888 px (33.59% / 27.29%) with 3,304 empty; Desire 224x32 = 7,168 px (13.46% / 10.94%)
with 3,480 empty (48.5%: a fixed 224 px wide box holding a 86-px "Nothing is missing." line).
The People panel's 5 job rows are 24 px each (two 12-px lines per row: name + rate) of its 189 px;
merging the separate Idle row (24 px, ~5,088 px of panel) into the status line "Pop 3/10  Idle 2" and
showing the rate only on the hovered row would take ~1/4 of the panel. The Research panel's 6 tech rows
sit at a 24-px pitch (icon 16 + two 12-px labels) = 150 px of its 188; one line per tech + the tier hover
info line would cut ~70 px of height. Den's 4 job buttons are 47x16 for words that fit 40 px; the spirit
bar is 7 px, the status line a 12-px row. Desire panel: size to the content (for "Villagers are content /
Nothing is missing." the text is 86 px wide plus the 8 px icon → ~110 px instead of 224).

## 5. The top 10 problems (Control path + the line that sets its mouse_filter or size)

1. **People panel root catches the whole 212 x 189 panel** — `main/CanvasLayer/PeoplePanel` (PanelContainer).
   `mouse_filter = Control.MOUSE_FILTER_STOP` at `scripts/people_panel.gd:92`;
   `custom_minimum_size = Vector2(WIDTH, 0)` line 94 with `const WIDTH := 212` line 22;
   placed at (22, 16) by `position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)` line 198
   (top = stock height + 2, `scripts/village.gd:77`; panel added `village.gd:76`).
   Catches 40,068 map px (75.25% desktop / 61.14% phone); 5,364 of them empty (13.4% of its catch,
   10.1% of the desktop map). Its rows are PASS (`people_panel.gd:138,167,231,271`) but that cannot help:
   the STOP root catches first. The HUD behind it loses 1.93% (minimap 1,028 px + HUD 448 px still catch
   at x 204..255). K21's "empty parts let clicks through" needs the root to pass and only the title row's
   buttons + job rows + text to STOP (or the fade-near-cursor rule).
2. **Research panel root catches the whole 236 x 188 panel** — `main/CanvasLayer/ResearchPanel`.
   `mouse_filter = Control.MOUSE_FILTER_STOP` at `scripts/research_panel.gd:49`;
   `custom_minimum_size = Vector2(WIDTH, 0)` line 51 with `const WIDTH := 236` line 21;
   `position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)` line 96 (top passed from `main.gd:341`).
   Catches 44,368 px (83.32% desktop / 67.70% phone); 9,804 empty (22.1% of the panel; phone 10,120).
   Its 8 buttons are STOP inside (4 Start 44x12 at `research_panel.gd:153`, 3 tier tabs `:64`, x `:69`).
   Padding and the 4-px gaps between rows (ROW_H 18 line 22, list separation 1 `:76`) all catch.
3. **Desire panel is drawn on top of the People (and Research/Den) panel and is twice as wide as its text** —
   `main/CanvasLayer/DesireBannerPanel` (PanelContainer). `panel.mouse_filter = Control.MOUSE_FILTER_STOP` at
   `scripts/desire_banner.gd:263`; `panel.custom_minimum_size = Vector2(int(cfg.panel.width), 0)` line 265
   (cfg `panel.width` = 224, `data/desire_banner.json`); added to the UI layer at `desire_banner.gd:275`
   (`main.stock_label.get_parent().add_child(panel)`) from `village.wire_town` (`scripts/village.gd:114`),
   which runs after `PeoplePanel` (`village.gd:76`), `ResearchPanel` (`main.gd:340`) and `DenPanel`
   (`main.gd:346`), so it draws above them (the Den panel calls `move_to_front()` when it opens,
   `den_panel.gd:133`, so it goes above the desire panel; People and Research do not). `_place_panel()`
   `desire_banner.gd:374-391`.
   Rect [30,114,224,32] at the audit camera: 7,168 px (13.46% desktop / 10.94% phone), 3,480 empty (48.5%).
   Reachable: open the banner panel, then press V (nothing closes it) -> the strip lies over the People
   panel's Miner/Trader rows: each of the Miner and Trader −/+ buttons falls from 352 to 112 caught px
   (4 buttons × 240 px covered: the strip crosses the Miner pair at y 114..129 and the Trader pair at
   y 131..146), People's topmost catch falls to 33,540 px (desktop_busy.png, iphone13_busy.png). Either
   close/hide the banner panel when a centre panel opens, or lower it below them (re-parent / z), and
   size it to its content.
4. **The tutorial hint banner is drawn across the Research panel's last line** (visual, clicks pass) —
   `HintBanner` (`scripts/tutorial.gd:37-46`, added to the stock bar's parent = `ui` layer in
   `tutorial.gd:46` during `village.setup`, after `ResearchPanel` was added at `main.gd:340`). Its position
   is set at `tutorial.gd:128` (`banner.position = Vector2(roundf((view.x - sz.x) / 2.0), main.map_bottom() - sz.y - 1)`),
   banner [34,193,188,14] over the Research panel [10,16,236,188] and its info label [14,189,228,12].
   `tutorial._covered()` (`tutorial.gd:147-149`) only checks `people_panel.is_open()`; it does not know the
   Research panel. Screenshot `desktop_research.png`: "Every building grows your ring of land" prints over
   "One at a time. Hover a tech." Either add `research_panel.is_open()` in `_covered()` or put the banner
   below the panel in the UI layer. (Click-through today because `banner.mouse_filter = STOP` is not set —
   `tutorial.gd:39` sets IGNORE.)
5. **Quest box: 140 x 40 fixed, whole panel STOP; 29.5% of what it catches is empty** —
   `main/CanvasLayer/QuestPanel`. `mouse_filter = Control.MOUSE_FILTER_STOP` at `scripts/quest_panel.gd:25`;
   `const WIDTH := 140` line 9; `title.custom_minimum_size.x = WIDTH - 6` line 52 and
   `reward.custom_minimum_size.x = WIDTH - 6` line 56 force the width; `position = Vector2(1, top)` line 59
   (top = stock height + 1, `village.gd:67`; blocker `village.gd:68`). Catches 5,600 px (10.52% desktop /
   8.54% phone); 1,652 empty = the background and padding around three 12-px text rows. Collapsed
   (`toggle()` line 70) it shrinks to 37x16 (592 px, still 244 empty). A click anywhere toggles collapse
   (`_on_input` lines 64-67), which is why the dead background exists; K21 wants empty parts to pass (make
   the header/title STOP or a small arrow the toggle). Shrink: reward row (12 px) into the header line when
   short, width from the measured text instead of the 134-px min.
6. **Den panel root 208 x 86 STOP, and it opens over the quest box leaving half of it catching** —
   `main/CanvasLayer/DenPanel`. `mouse_filter = Control.MOUSE_FILTER_STOP` at `scripts/den_panel.gd:57`;
   `custom_minimum_size = Vector2(WIDTH, 0)` line 59 (`const WIDTH := 208` line 22);
   `position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)` line 121; `move_to_front()` line 133.
   Catches 17,888 px (33.59% desktop / 27.29% phone), 3,304 empty (18.5%). Its 6 buttons are STOP
   (BUTTON 47x16 line 23, ORDER_BUTTON 96x16 line 24). The `QuestPanel` behind it still catches an exposed
   strip of 1,037 px (341 empty): close or hide the quest box while the Den panel is open, as is done for
   People/Research (`village.gd:259`), or move the Den panel off the top-left stack.
7. **Toolbar strip: the PanelContainer root catches all 48 px of the strip, 41.7% of it empty** —
   `main/CanvasLayer/Toolbar` (`extends PanelContainer`, `scripts/toolbar.gd`). No `mouse_filter` is set
   anywhere in `toolbar.gd`, so it keeps `Control`'s default STOP; the strip is sized by
   `set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)` line 88 and
   `custom_minimum_size.y = maxi(strip_height, 0)` line 90 (STRIP 48, `main.gd:75`, `:271`).
   Rect [0,208,256,48]: 0 map px (the map ends at 208), but 5,122 of its 12,288 canvas px are empty and catch
   the click: page 1 has 17 STOP Controls / 5,122 empty; build bar page 2 has 16 / 5,522; with the shop shut
   (`toolbar.close_shop()` hides the building buttons) only 6 STOP remain and 8,242 px (67.1%) of the strip
   is empty dead click area. Those clicks do nothing (the map is not there anyway). The buttons themselves
   are 20x20 gold; the root background is the red area. Making the root PASS and letting only the status
   line strip/labels and buttons catch (or IGNORE the root) removes a large silent dead zone; no tile is
   affected because the strip is below the map.
8. **Phone deck root STOP swallows 20k–40k empty pixels below the map** —
   `main/CanvasLayer/PhoneDeck` (`extends Control`, `scripts/phone_deck.gd`).
   `mouse_filter = Control.MOUSE_FILTER_STOP` line 255; `position = Vector2(0, BASE)` line 408 and
   `size = Vector2(BASE, int(p.deck))` line 409 (BASE = 256, deck height from `PhoneLayout.plan`).
   Rect 0,256 256x{241,187,293,295}: 0 map px, but empty catching: iPhone 13 20,236/61,696 (32.8%),
   Pro Max 15,526/47,872 (32.4%), SE 33,440/75,008 (44.6%), Pixel 7 40,320/75,520 (53.4%). The empties are
   the 3-px grid gaps (`GAP = PhoneLayout.GAP`, lines 22-23), the 24-px status/info boxes holding one
   12-px line (labels at [6,257,244,24] and [8,y,240,24]), and the unused rows: Pixel 7 plans 5 grid rows
   (`plan.grid_rows` 5) but 18 slots use 3 rows of 7 (two unused rows ≈ 15,000 px). Nothing is behind the deck so no tile is blocked;
   a click there just dies. Slimming the dead deck (root IGNORE with the buttons/labels STOP; or do not
   budget unused grid rows on Pixel 7) is safe; `deck_shield` (`main.gd:267`, STOP, same rect) also catches
   the deck area underneath — set it IGNORE too if the deck itself stops catching.
9. **HudFade fades the HUD to 50% but never stops it catching** — `HudFade` (`scripts/hud_fade.gd`),
   `const FADED := 0.5` line 11, `c.modulate.a = FADED` line 29, `add(c)` called for stock bar, HUD, quest
   panel, hint banner and achievement toast in `main.gd:331-332`, `:355-356`, `:419`. No `mouse_filter` is
   changed in `hud_fade.gd`; a faded QuestPanel still catches 5,600 px and the faded Hud column 3,848 px,
   the faded ImpressMeter 600 px. Today's fade is purely cosmetic. K21's "fade to 35% and stop catching
   clicks while the cursor or a selected unit is within 12 px" is the rule to build here; the measured
   numbers show the size of the prize: 18.36% of the desktop map (12.95% phone) is caught in normal play
   even while the panels are half-transparent.
10. **HUD column geometry in normal play: 3,848 px = 7.23% of the desktop map** —
    `main/CanvasLayer/VBoxContainer/Control` = the minimap, `mouse_filter = Control.MOUSE_FILTER_STOP` at
    `scripts/minimap.gd:89`, `const BORDER := 2` line 16, `const BOX := Vector2i(48, 40)` line 17,
    `custom_minimum_size = Vector2(BOX.x + BORDER * 2, BOX.y + BORDER * 2)` line 87 ->
    rect [204,14,52,44] = 2,288 px (4.30% desktop / 3.49% phone, 100% painted map = gold);
    the flag button `Button` 40x14 at [204,59] (`b.custom_minimum_size.x = 40`, `scripts/hud.gd:114`) =
    560 px; the People button `Button` 52x14 at [204,74] (`people_button.custom_minimum_size.x =
    minimap.custom_minimum_size.x`, `hud.gd:190`) = 728 px. Total 3,848 px (7.23%) desktop; phones show only
    the 2,288 px minimap (rows hidden `hud.gd:145-148`). All are real controls (nothing empty), but they are
    constant hit targets over the map: slimming candidates are the 2-px minimap border and 48x40 box, and
    12-px instead of 14-px button rows (see section 4). The ImpressMeter [161,1,50,12] 600 px
    (`scripts/impress_meter.gd:27` STOP, a real click target in an otherwise IGNORE stock bar) is the only
    other catch in the top 14 px of the map.

Also measured and fine (so not in the ten): the stock bar is IGNORE (its 3,584 px pass clicks through);
the hint banner, inspect panel, weather icon, achievement toast and save badge are all IGNORE
(`tutorial.gd:39`, `inspect_panel.gd:29`, `weather_hud.gd:29`, `achievements.gd:166`, `save_icon.gd:108`);
the phone deck is below the map; landscape layout equals desktop numbers exactly (PhoneLayout.plan is off).

## 6. Screenshots (C:/Users/jamie/prompts/ck-dusk/shots/uiaudit/)

Each exists clean (`<name>.png`) and outlined (`<name>_outlined.png`; red = catches over empty space,
gold = over a button/text/icon/painted surface only):

| File | What it shows |
|---|---|
| desktop_normal | Village in normal play: quest box (red), minimap + flag + People button (gold), impress meter (gold), hint banner + stock bar (no outline, click-through), toolbar (buttons gold; its own strip red below the map). 256x256. |
| desktop_toolbar_page_last | Build bar page 2; same map catches as normal. |
| desktop_shop_closed | Shop shut: 6 STOP controls in the strip, 8,242 empty px. |
| desktop_barracks | Barracks opened (roof flag armed, message line says "drag its roof flag…"); no train row exists in town. |
| desktop_research | Research panel open: root red (83.32% of map, 9,804 empty), Start/tab/x buttons gold; the hint banner text is drawn across its bottom info line. |
| desktop_den | Den panel open: root red (33.59%), 6 buttons gold; the quest box is half exposed at the left. |
| desktop_people | People panel open: root red (75.25%, 5,364 empty), Auto/Always/x and 8 −/+ buttons gold; minimap and HUD peek out on the right. |
| desktop_inspect | A-select info panel at bottom-left; no extra outline (IGNORE), catches unchanged. |
| desktop_desire | Desire panel open: red 224x32 (13.46%, 48.5% empty); quest box also red. |
| desktop_quest_collapsed | Quest box collapsed to 37x16 (592 px, 244 empty). |
| desktop_transients | Weather icon (under the quest box), save badge (bottom-right) and achievement toast over the hint: all click-through, no outline. |
| desktop_busy | People panel + inspect + desire panel + transients: the desire strip sits over the People panel's Miner/Trader rows and their −/+ buttons (red on red). |
| landscape_normal | Phone sideways: 256x256 desktop layout identical to desktop_normal. |
| iphone13_normal | iPhone 13 256x497: map 256x256 (quest red, minimap + meter gold), deck below with status, 6x3 grid, info line, action row. |
| iphone13_research / _den / _people / _busy | The same popups on the iPhone 13 map area; busy shows the desire strip over People rows and the deck untouched. |
| promax_normal | Pro Max 256x443: 7x3 grid, 30-px buttons, 187-px deck. |
| iphonese_normal / iphonese_last_page | SE 256x549: 4x2 paged grid, page 1 and page 3 (< > arrows); 48-px buttons. |
| pixel7_normal | Pixel 7 256x551: 7x3 used rows of 5 planned, big empty band above the action row (53.4% deck empty catching). |

Also in the folder: `ui_audit.json` (all 54 states, 6 layouts, every STOP Control, every panel, reachability,
visual coverage and parts of the panels measured).

## 7. What could NOT be measured (plainly)

- **Clicks, not synthetic input.** Click-catching is derived from `mouse_filter == STOP` geometry and the
  real `_unhandled_input` / GUI picking order (PASS and IGNORE do not swallow). The script does not push a
  click at all 3,072 tile centres or at every panel pixel; the `ui_blockers` hover list is not the click
  path (clicks reach the map through `_unhandled_input` only when no STOP Control takes them).
- **Touch / real phones / web build.** Screenshots and rects are from the native Windows window (GL
  Compatibility) at 256x256 and 256 x N game px, 1:1. No real iPhone/Pixel, no browser, no touch input,
  no two-finger gestures, no long-press, no phone keyboard/URL bar. Phone layouts use the same
  `PhoneLayout.plan` calls as `tests/test_phone_deck.gd` PHONES.
- **Zoom other than 1.0x.** Reachability is computed at `data/camera.json` default zoom 1.0 with the
  camera's real clamp (scroll). Zoom 0.5x and 2x (wheel/pinch) were not measured; at 2x the view is
  128x104 world px and the answer would differ. The camera was fixed, so "panel at another camera" (the
  desire panel follows its banner beside the Keep; numbers are for the audit camera) is not in the table.
- **Dungeon view.** A cleared cave's dungeon level (its own map view, the toolbar train row "Town/Leave"
  that `dungeons.gd:416` shows, the deck's train mode, the minimap world switch) was not opened. In the
  town the old Barracks train row no longer exists: clicking a Barracks calls `main.open_barracks_row`
  which runs `toolbar.hide_train()` (`main.gd:1114`) and arms the roof flag; the "barracks row" was
  therefore measured as `barracks_opened` (status message + armed flag, no new rect).
- **Excluded on purpose:** the Esc pause menu (layer 10, pauses; the brief excludes it), the start screen,
  the transition iris/dissolve (layer 20), the map editor, the pause menu's pages (reports, achievements,
  settings). They are closed/hidden during the run; their Controls were not measured. The start screen
  only exists in the real launch path, not in a `-s` script.
- **Title: "viewport 256 x 256"** is the game canvas; the real window may be scaled by the player's
  Settings > Window scale (integer scaling). Rects are in game pixels and scale with the window, not retested
  at 2x/3x/4x window scales or Full screen canvases (`apply_canvas`).
- **Hover-only UI:** the toolbar info box (IGNORE) and People row hover text are not shown in the shots;
  the hover pause/fade of `HudFade` was fixed at "not hovered" (`test_mouse = (-1,-1)`), so the 100%
  hovered state is not in the numbers (rects do not change on hover).
- **Timing:** panel open fades were allowed to finish (0.3 s wait before the screenshots); the 2-px button
  press dip, the achievement toast's 3 s life, the save badge's bar/tick/fade frames and the tutorial's
  lifecycle are not measured as separate rects. The hint shown is the one a real game shows in this
  town at that point ("Every building grows your ring of land").
- **Empty vs content judgement.** "Empty" = no visible BaseButton / Label with text / TextureRect icon /
  known painted interactive surface under the pixel from the top-most drawn control. A progress bar drawn
  by a Control with a draw signal (Den spirit bar, People impress bar), the minimap surface, the impress
  meter, the weather icon are counted as content. Text of another open panel under a pixel counts as text
  (that is why the Research panel's empty count is 9,804 on desktop but 10,120 on a phone: the desktop hint
  banner's text overlaps its bottom rows). The map's own tiles / buildings are not UI content.
- **Sound, animation feel, and the meaning of a click** (e.g. whether a click on a quest box background
  that collapses it "should" do so) are design calls left to B-uiclear.
