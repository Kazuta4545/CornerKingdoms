# Portrait phone layout: design proposal

Status: **proposal only. Nothing is built.** This breaks the "keep the 256 x 256 window" rule, so nothing gets built until Jamie approves it.
Written 2026-12-06. Builds on Jamie's choice of option (c) on 2026-12-04: "a portrait phone layout that uses the black space under the game for big buttons" (PROGRESS.md, "Questions for Jamie" item 3 and "Jamie's decisions").

Pictures (all 390 x 844, an iPhone 13-class screen; each has a crisp `_3x` copy in `docs/portrait/` at the phone's real 1170 x 2532 pixels):

| Picture | What it shows |
|---|---|
| [`docs/portrait/today.png`](portrait/today.png) | The phone today: the game square in the middle with dark bands above and below (from a desktop shot, so the grip and pin icons show; the web build hides them) |
| [`docs/portrait_mockup_a.png`](portrait_mockup_a.png) | **Mockup A** (recommended): the toolbar and the small HUD buttons move down into big buttons. The minimap, stock bar and quest box stay on the map as today |
| [`docs/portrait_mockup_b.png`](portrait_mockup_b.png) | **Mockup B**: everything moves down (stock bar, minimap at 2x, all buttons), so the map has nothing on top of it |

The map parts are real game screenshots from a small test town (`docs/portrait/src_*.png`). The area under the map is drawn with the game's own button, frame and icon sprites and the 32-colour palette. The text in the mockups is a stand-in font; the real build would use the game's own font. `python docs/portrait/make_mockups.py` rebuilds all three pictures.

---

## 1. What a phone shows today

Measured with the same iPhone 13 setup the earlier phone checks used (Playwright, 390 x 844 screen, browser page 390 x 664 css px, 3 device pixels per css px):

- The game is a 256 x 256 picture, scaled by whole device pixels: **4 device px per game px = 1.33 css px**. That gives a **341 x 341 css px square**, about 45 % of the page.
- The rest is dark: about **161 css px above and 161 css px below** the square, plus 24 px on each side.
- The 48-pixel toolbar strip takes the bottom 19 % of the square, so the map itself is only 256 x 208 game px.
- Tap targets are small (Apple and Google ask for at least 44-48 css px):
  - toolbar building buttons: 20 x 20 game px = **27 css px**;
  - the shop / pin / menu icons in the status line: 9 x 9 game px = **12 css px**;
  - the People panel's hit areas: 16 x 16 game px = **21 css px**.
- On a touch screen the status-line hint is cut short by the shop icon ("2-finger drag p..."), and some things only have keyboard keys: J (quests), Esc (drop the tool), L (leave a dungeon).

## 2. The idea in one paragraph

On a phone held upright, the game's canvas becomes **256 game px wide and as tall as the page allows** (498 game px on an iPhone 13 in Firefox) instead of 256 x 256. The top 256 x 256 is the map, exactly as today but **without the toolbar strip on top of it**, so the map gets its full 256 rows (23 % more map). Under it sits a new panel, the **deck**, 242 game px tall (323 css px) on that phone. The deck holds the toolbar's job with big buttons. It is drawn in whole game pixels at the same scale as the map, so it looks like part of the game.

## 3. What goes in the deck

### Mockup A (recommended): "the toolbar moves down"

Top to bottom (sizes for an iPhone 13 in Firefox; 1 game px = 1.33 css px):

| Part | Size (game px) | Size (css px) | What it is |
|---|---|---|---|
| Status line, 2 lines | 256 x 24 | 341 x 32 | Line 1: the status message (today's status line, never cut short now). Line 2: the tutorial hint, which today floats over the bottom of the map |
| Building grid | 6 per row, **38 x 38** each, 3 px gaps, 3 rows | **51 x 51** each | Demolish + every building at once (17 buttons fit in 3 rows, so **no paging and no Shop toggle**: on a phone the shop is simply always open). Locked ones stay grey with the lock, like today |
| Info lines | 256 x 22 | 341 x 29 | Details for the picked building (cost, size, what it gives). Today this only appears on hover, which a phone does not have |
| Free space | whatever is left | | Absorbs the difference between phones (see the table in section 5) |
| Action row, at the bottom (thumb side) | 6 x **38 x 38** | **51 x 51** each | Melee army (count), Ranged army (count), People ("2 idle"), Quests (J), Cancel (Esc: drops the tool or the selection), Menu |

Other states use the same grid space:

- **Barracks selected**: the grid shows the train buttons (Melee, Ranged) and the queue in big buttons, like the toolbar's train row today.
- **Dungeon view**: the grid shows "Town view" and "Leave dungeon" (today T and L) instead of buildings.

On the map in mockup A: the stock bar, the minimap and the quest box stay where they are today (faded, as now). The two army buttons and the People button under the minimap are hidden in portrait because they are in the action row.

### Mockup B: "a clean map"

The same deck, plus everything that floats over the map today:

| Part | Size (game px) | Size (css px) |
|---|---|---|
| Stock bar (food, wood, stone, gold, impressiveness, Pop) | 256 x 14 | 341 x 19 |
| Minimap at **2x** (bigger, easier to tap a spot) | 104 x 88 | 139 x 117 |
| 6 buttons beside it, 2 rows of 3 (Melee, Ranged, People, Quests, Cancel, Menu) | **43 x 42** each | **57 x 56** each |
| Status line + hint | 256 x 20 | 341 x 27 |
| Building grid, 7 per row, 3 rows | **34 x 34** each | **45 x 45** each |

The quest goal moves into the Quests button (it opens the quest box over the map, like J does today). Nothing is drawn over the map unless you open something.

B is nicer to look at, but it is about half a day more work and touches more code (the minimap's size and tap-to-jump, the stock bar, the quest box). It also takes the map's at-a-glance numbers away from the map.

### What stays over the game square in both mockups

- The People panel and the Research panel open over the map as today (same size, same place). They are already placed by the 256-px width, which does not change.
- The pause menu stays the same size. It fills and centres on the whole canvas today (`PRESET_FULL_RECT`), so in portrait it would sit in the middle of the phone and dim the deck too. That is fine for a menu that stops the game, and simpler than pinning it to the square.
- The achievement toast and the map's tap / long-press / two-finger controls work as today.

## 4. How the game square scales

- **Whole device pixels, as today** (`scale_mode = integer`). On a 390-px-wide iPhone that is 4 device px per game px, so the square stays **341 css px**: crisp pixels, with 24 css px dark bands left and right. On the big iPhones (Plus / Pro Max) it becomes 5 device px, and the square fills the width (427 of 430 css px).
- The alternative is to stretch the 256 px to the full width (390 css px). That gives a 14 % bigger picture, but the pixels become slightly uneven (some 4, some 5 device px wide). This is question 2.
- Each button's size is worked out from the real css size of a game pixel, so every button is **at least 48 css px** (44 is the minimum) on every phone: size = 48 css px / (css px per game px), rounded up, never under 30 game px. The grid takes as many columns as fit. If the rows don't all fit (only the iPhone SE), the grid pages with big < > buttons.

## 5. When the portrait layout turns on (detection)

The portrait layout turns on only when **all** of these are true. Otherwise the game is exactly today's game.

1. It is the **web build** (`OS.has_feature("web")`). The Windows exe never changes: its window is always a 256 x N square.
2. It is a **touch screen** (`DisplayServer.is_touchscreen_available()`), so a tall, thin desktop browser window keeps today's layout.
3. The page is **upright**: height at least 1.3 x width.
4. The page is **phone-sized**: at most 600 css px wide. Tablets keep today's layout.
5. At the chosen scale the deck gets **at least 160 game px**.

It is checked again whenever the page changes size: turning the phone, or the browser's bars hiding and showing. Turning the phone sideways goes back to today's layout at once, and turning it upright again brings the deck back. Nothing is saved, so nothing can get stuck.

Scale = the largest whole number of device px per game px with `256 x scale <= page width` and `(256 + 160) x scale <= page height`. Page size in device px comes from the window size, and the device pixel ratio comes from `DisplayServer.screen_get_scale()`.

What that gives on common phones (page = the part of the screen the browser leaves for the page; the numbers are estimates, and the layout adapts to whatever is really there):

| Phone (browser) | Page (css px) | Device px per game px | Square (css px) | Deck (game px / css px) | Button (game px / css px) | Per row |
|---|---|---|---|---|---|---|
| iPhone 12-16 (Firefox) | 390 x 664 | 4 (1.33 css) | 341 | 242 / 323 | 36 / 48 (mockups: 38 / 51) | 6 |
| iPhone Plus / Pro Max (Firefox) | 430 x 740 | 5 (1.67 css) | 427 | 188 / 313 | 30 / 50 | 7 |
| iPhone SE 2nd/3rd gen (Firefox) | 375 x 550 | 2 (1.00 css) | 256 | 294 / 294 | 48 / 48 | 4 (pages) |
| Pixel 7 (Chrome) | 412 x 840 | 4 (1.52 css) | 390 | 295 / 450 | 32 / 49 | 7 |
| Any phone sideways | e.g. 844 x 340 | today's layout | today | none | today | today |
| iPad upright | 820 x 1100 | today's layout (wider than 600) | today | none | today | today |

## 6. What stays exactly the same

- **Windows exe**: window, sizes 1x-4x, drag, pin, every key. No change at all.
- **Web build on a computer** (mouse, or any window that is not an upright phone page): today's layout.
- **Phone held sideways and tablets**: today's layout.
- **Keyboard**: every key works the same in portrait too (B, V, J, T, X, Esc, 1-9 ...).
- **Game rules, balance, sims**: untouched.
- **Tests**: every existing suite keeps its count; desktop screenshots stay pixel-identical.

## 7. Save and settings impact

- **Save games: none.** The layout is chosen fresh from the screen shape every time; nothing about it is written to the save. Old saves load the same, and a save made on the phone loads on the PC.
- **Settings: none required.** Question 3 asks whether to add an "off" switch. If yes, that is one new line in `settings.cfg` (a missing line means Auto, so old settings files keep working). The save format would still not change.

## 8. Step-by-step build plan (after Jamie approves)

Effort is agent time: **S** = under 1 hour, **M** = 1-3 hours, **L** = 3-6 hours. Every step runs all suites before it is called done, and nothing goes to main, the site or Vercel without Jamie's "push".

| # | Step | Test plan | Effort |
|---|---|---|---|
| 0 | Branch from the newest release; run the full baseline (suites + sims) and keep the outputs | Counts recorded | S |
| 1 | **Spike first (the biggest unknown):** a web build that switches the canvas to 256 x 498 at runtime (`get_window().content_scale_size`) when it finds an upright page, and back when the page turns. No deck yet, just a coloured area | Playwright iPhone 13: rotate upright, sideways, upright; screenshot each; the square stays crisp at 4 device px; 0 console errors. **If this fails, stop and report before building anything else** | M |
| 2 | `scripts/phone_layout.gd`: the pure rule (page size + pixel ratio -> on/off, scale, canvas height, deck height, button size, columns) | New `tests/test_phone_layout.gd`: every phone in the section 5 table, plus edge cases (exactly 1.3 tall, 600 / 601 px wide, a deck of 159 / 160 px, desktop sizes 256-1024 square: always off). Tests written first and seen failing | S |
| 3 | The map area: the camera, the map clicks and the selection box use a 256 x 256 map area in portrait instead of 256 x 208. The old `STRIP` becomes "the map's bottom edge". Taps in the deck never reach the map. Fix the few places that assume the viewport is the map (`main.gd` camera setup, the achievement toast and the tutorial banner placement) | Headless: camera clamps at the land edges with the new area; a click at map y 250 builds; a click in the deck does not; desktop numbers unchanged | M |
| 4 | **The deck (mockup A):** a new `scripts/phone_deck.gd` that drives the existing toolbar's functions (select, locks, hidden buttons, lock reasons, demolish) instead of copying them, so the desktop toolbar code stays as it is. Status line (2 lines), building grid, info lines, action row | Headless: every button reaches its action (each building, Demolish, Melee, Ranged, People, Quests, Cancel, Menu); every button is at least 48 css px on every table phone; nothing overlaps; locked buttons say why | L |
| 5 | Deck states: Barracks train buttons + queue; dungeon view (Town view, Leave); the hint banner and the hover info box moved into the deck; the HUD's army / People buttons hidden in portrait | Headless state tests; mutation checks (break one thing on purpose, see a test fail) | M |
| 6 | Turning the phone and the browser's bars hiding or showing: re-layout live, nothing lost (selected tool, open panel, shop page) | Headless: resize upright -> sideways -> upright with a tool picked and the People panel open | S |
| 7 | Web build + phone run: a new `tests/phone_portrait.js` (like `phone_grow.js`): iPhone 13, iPhone SE, Pro Max and Pixel 7 presets, touch only. Keep, Farm, House, Storehouse, People, Auto, Quests, Menu -> Save -> Resume, Cancel, a Barracks training a soldier; taps 1 game px inside each corner of every deck button; rotate and back | 0 console errors; saves read back from IndexedDB as in `phone_grow.js`; screenshots of each phone. Desktop: `grow_shot` and the other desktop shots pixel-identical to before | L |
| 8 | (Only if Jamie picks B) Stock bar and minimap at 2x into the deck, quest goal into the Quests button | Minimap tap-to-jump at 2x lands on the right spot (corners, Keep); B's buttons pass the 48 css px check | M-L |
| 9 | **Jamie's own iPhone with Firefox.** It needs https: plain http on the home network was refused on 2026-12-04 ("Secure Context"). Jamie picks either a Vercel preview link (that publishes a test build, so Jamie's OK first) or https on the home network with a self-made certificate | Jamie plays 5 minutes with a checklist: build, People, Quests, Menu, rotate | S (plus Jamie's time) |
| 10 | Final full run: all suites (only the new suites added), all sims line-for-line identical, PROGRESS.md, screenshots | | S |

Rough total: **mockup A about 2 days of agent sessions; B adds about half a day.**

## 9. Risks

1. **Changing the canvas size at runtime on the web.** The whole plan rests on Godot 4.7 resizing the 256 x N canvas live, with whole-pixel scaling, inside Firefox and Safari on iOS. That is why step 1 is a spike. The fallback is to pick the canvas size once at start-up; turning the phone would then need a page reload.
2. **Code that assumes the screen is the map.** A few places use the viewport size as the map size, so in portrait they would aim at the whole 256 x 498 canvas:
   - the camera set-up in `main.gd`;
   - the toast in `achievements.gd`;
   - the banner in `tutorial.gd`;
   - the toolbar's info box (`toolbar.gd`);
   - the toolbar itself, which is anchored to the bottom edge (hidden in portrait anyway).

   They are known (a search for `get_visible_rect`, `get_viewport_rect` and anchor presets found exactly these, plus the pause menu above) and listed in step 3. A UI check like `grow_shot`'s "every piece inside the map" catches any that are missed.
3. **Two layouts to look after from now on.** Every new piece of UI has to be checked upright on a phone too. The portrait phone run (step 7) becomes part of the usual phone check.
4. **Drawing cost.** The game draws a canvas twice as tall. If the map is also drawn under the deck, that is wasted work on a phone. The deck is opaque and the map's culling should use the map area; check with `tools/web_perf` before and after (and keep it in step with the tree-performance work going on in parallel).
5. **The browser's bars.** Firefox's bars on iOS can hide and show, which changes the page height. The deck re-lays itself out, and the free space in the deck takes up the difference. A drag that is going on during that resize might be cancelled (minor).
6. **Text stays small.** The game font stays 8 game px, which is 10.7 css px on an iPhone 13. It read fine in the emulation, but Jamie's real phone is the judge. A bigger font only in the deck is possible later.
7. **Home-bar area.** Inside Firefox the browser's own toolbar sits over the iPhone's home bar, so nothing is needed now. A full-screen "Add to Home Screen" version later would need a small `safe-area` padding in the web page settings.
8. **Emulation is not the real phone.** All measurements so far are Chromium emulating an iPhone. WebKit (which Firefox on iOS uses underneath) can differ. Step 9 is the real check.

## 10. Questions for Jamie

1. **Mockup A or mockup B?**
   - A: the toolbar and the small buttons move down, and the minimap and numbers stay on the map.
   - B: everything moves down, and the map is clean.
   - **Recommendation: A.** It is less work and less risk, it keeps the look you know, and B can follow later on top of A without redoing anything.
2. **Crisp pixels or full width?**
   - Crisp: whole pixels, a 341-px square on most iPhones, with thin dark edges left and right.
   - Full width: a 390-px square with slightly uneven pixels.
   - **Recommendation: crisp.** It matches the pixel-art look, the edges are only 24 px, and on the big iPhones it fills the width anyway.
   - It also helps to know **which iPhone model you have**, so its exact size goes into the tests.
3. **Add an "off" switch?** This would be a setting "Phone layout: Auto / Off" in the pause menu's Settings, for anyone who prefers the old square on a phone. It is one new line in `settings.cfg` and does not touch saves.
   - **Recommendation: yes.** It is cheap, and if something looks wrong on a phone it is a way out that needs no new build.

## Jamie's answers (2026-12-06)

1. **Mockup A.**
2. **Crisp** (whole pixels).
3. **Yes**, add the off switch ("Phone layout: Auto / Off" in Settings).

Jamie said "Yes, build A": the build starts (through Hermes on Claude) once the tree-performance work is merged.
