# Storage and trees — open issues (audit, uncommitted)

Audit of branch `storage-and-trees` @ `7b94920`. Investigate-only run; nothing below is fixed.
Baseline this session: 50 suites. Full-suite loop run twice: **1st run 3174 checks / 1 failed suite (`test_building_hp` 44/1)**, **2nd run 3173 checks / 2 failed suites (`test_building_hp` 44/1, `test_neutral_camps` 55/1)**. Every suite passes in isolation. Sims all PASS. Windows exe runs clean.

Format: evidence → cause → fix → files → effort (S/M/L) → risk → how to check.

## FIX RUN (branch `issues`) — progress

- **Base decision:** `main` has moved since the audit (`7e8c974`, merge of `claude/adoring-goldberg-3y6tvf`) and that line no longer contains `scripts/trees.gd` / `tests/test_trees.gd`. Branch `issues` is therefore cut from `74730f3` — the commit the brief names as "main (2x2 Storehouse)".
- [x] 1 (audit 2) `trees.gd` save/load keeps `hits` — `test_trees: 49 passed, 0 failed` (chop once → save → load → 1; clamp to `hits-1`; stump full; old save at 0)
- [x] 2 (audit 3) palette tree art — `make_sprites.py` palette check PASS; `screenshots/trees_1_town_3x.png` shows them in game
- [x] 3 (audit 4) `need_text` names the tree — `test_trees` + `test_auto_jobs: 307 passed, 0 failed`; "a Storehouse within 6 tiles and a tree within 3 tiles"
- [x] 4 (audit 5) `tiles_per_tree` 30 — base map 64 trees; balance A/B 40 vs 30 identical (0:43 / 1:49 / 2:07 / 2:20), impress 5:58 both, both PASS
- [~] 5 (audit 7) exe: official non-Mono template installed (SHA-512 matched), `build/CornerKingdoms.exe` 110,555,176 B (was 136 MB), `--quit-after 120` exit 0 — **but the template itself is 109 MB, so ~50-60 MB is unreachable on 4.7.2**
- [x] 6 (audit 1) `_test_pause` deterministic + the real flake: `test_building_hp: 45/0` in 10/10 isolated runs. The loop failure was **not** the regen timer — the FAIL line was "Load buttons greyed out with no saves": another suite's `user://test_savegame.json` left the fallen page's Load buttons live. The suite now clears both save slots first; the timer assertion also ticks by hand.
- [x] 7 (audit 11) perf with trees, level 5, same commit: still frame 3.13 → 5.81 ms mean (p95 4.29 → 9.10), terrain redraw 21.34 → 31.96 ms, load 1059 → 1572 ms, 600 trees
- [ ] 8 (audit 10) real phone / Safari — still unverified, Jamie must test
- [x] 9 (audit 12) population gate: **kept, with the reason in a comment** (the brief allows this). Removing it failed `test_economy` 9 checks and `test_jobs` 1 ("old rules: a Farm needs free population") — the gate is unreachable in the real game but is asserted by the Village-off suites. `test_economy: 81/0`, `test_jobs: 95/0`

### Session facts (verified this run)
- Godot `4.7.2.stable.official.ed1daf0bf`; python 3.12.10; 73 GB free on C:.
- `%APPDATA%\Godot\export_templates\4.7.2.stable\` holds the web set plus `windows_release_x86_64.exe` = 109,513,728 bytes, the same file the Mono folder ships — i.e. still the Mono template. The real non-Mono one has to come from the 4.7.2 `.tpz` (1,281,349,702 bytes, reachable).
- `test_building_hp._test_pause` (tests/test_building_hp.gd:137-147) awaits `create_timer(0.4)` twice; Market 30/50 after a 20 hit; `regen_every` 0.05.
- `economy.need_text(type)` takes only the TYPE (no building info); `auto_jobs.gd:353-354` renders `"%s needs %s"`. The tree text therefore needs a source-text hook set by `town.gd`.
- `Trees.forced` exists; `grow_perf.gd` sets only `Village.forced = 1`, so `-s` runs have no trees.

---

## Bugs

### 1. `test_building_hp` flakes in the full-suite loop (confirmed)
- **Evidence:** failed 44/1 in BOTH full-suite loops this session (and once in the prior session's loop); passes 45/0 in 18/18 isolated runs. So it is load/order-sensitive, not random per-process.
- **Cause (likely):** `_test_pause()` (tests/test_building_hp.gd:134-147) awaits a real `create_timer(0.4)` while `regen_every = 0.05` and asserts `hp > 30`. Under CPU contention the 0.4 s window can miss a regen tick. (Could not capture the exact FAIL line — the loop only kept the summary — but this is the only real-time-timer assertion in the file; the rest use explicit `bh.tick()`.)
- **Fix:** make the pause/regen check deterministic — toggle `paused`, call `bh.tick(0.5)` explicitly (as the other checks do) instead of `await create_timer`, or assert `>= 30`.
- **Files:** tests/test_building_hp.gd (`_test_pause`). **Effort:** S. **Risk:** low.
- **Check:** `for i in 1..10; do godot --headless ... -s res://tests/test_building_hp.gd; done` all green, and a full-suite loop green.

### 2. `trees.gd load_state` drops `hits` — partial chop progress lost on save/load
- **Evidence:** `save_state()` (scripts/trees.gd:199-203) writes only `{tile, state, regrow}`; `load_state()` (206-222) rebuilds with `"hits": 0`. So a standing tree chopped 1-2 times resets to 3 fresh hits after a load.
- **Cause:** `hits` not persisted.
- **Fix:** save/restore `hits` in both functions (guard `min(hits, cfg.hits-1)` for standing entries).
- **Files:** scripts/trees.gd. **Effort:** S. **Risk:** low (additive save key; old saves default to 0).
- **Check:** extend `test_trees.test_save_roundtrip` — chop a tree once, save, load, assert `hits == 1`.

### 3. Trees are code-drawn rects with OFF-PALETTE colours, not make_sprites.py art
- **Evidence:** `trees.gd _draw()` (225-243) uses hard-coded `Color(0.40,0.28,0.18)` #664729 (trunk), `Color(0.22,0.55,0.32)` #388c52 (leaf), `Color(0.55,0.38,0.22)` #8c6138 (stump). Palette greens are #1e3b2c..#b0c85a and browns #3a2318..#e8c48a — **none match**. The task rule was "art only via tools/make_sprites.py (palette check must PASS)".
- **Cause:** trees shipped as placeholder code art; `make_sprites.py` was never extended for them, so the palette check never covered them.
- **Fix:** add `tree_standing.png` / `tree_stump.png` (+ a 1-2 frame hop, or reuse the existing hop offset) to `tools/make_sprites.py` using palette colours; load them in `trees.gd _draw`. Keep the existing hop/flash logic.
- **Files:** tools/make_sprites.py (new sprite fn + hash entries), scripts/trees.gd (`_draw`). **Effort:** M. **Risk:** low-medium (visual only; regenerate + re-run test_trees).
- **Check:** `python tools/make_sprites.py` → palette PASS; screenshot `grow_2_after_3x` shows palette-consistent trees.

### 4. Woodcutter "inactive" message omits the tree requirement
- **Evidence:** `auto_jobs.gd:353-354` renders `"%s needs %s" % [job_name, economy.need_text(type)]`; `economy.need_text()` (economy.gd:287-293) returns only the `needs_near` text ("a Storehouse within 6 tiles") and ignores the `source_check` (tree). So a Woodcutter with a Storehouse but no tree in range shows "Woodcutter needs a Storehouse within 6 tiles" — wrong/misleading.
- **Cause:** `need_text` predates the tree source check and was not extended.
- **Fix:** when `type.needs_source` is set and `source_check` fails, append " and a tree within %d tiles" (radius). Or give `Sources` a `need_text` hook.
- **Files:** scripts/economy.gd (`need_text`), scripts/auto_jobs.gd:354. **Effort:** S. **Risk:** low.
- **Check:** place a Woodcutter by a Storehouse with no tree; assert the Auto reason text names the tree (add a `test_auto_jobs` check).

---

## Design notes (with before/after)

### 5. Tree density is sparse (1 per 40 tiles)
- **Now:** `tiles_per_tree = 40`. Base 48x40 (~1920 tiles) ≈ 48 trees; a 168x140 map ≈ 588. A 256x208 screen ≈ 13-17 tree tiles. Reads as "occasional lone tree", not "forests".
- **Options:** `tiles_per_tree` 40 → **30** (base ≈ 64, big ≈ 784; +33% trees) or → **25** (base ≈ 77, big ≈ 940; +60%). Recommend **30** as a first step.
- **Files:** data/trees.json. **Effort:** S. **Risk:** low (data only; re-run `balance --village`/`impress` — wood rate is flat per Woodcutter, so timeline should not move; do check tree-vs-building placement).
- **Check:** re-run test_trees (density/gen checks tolerate higher counts), grow_shot, and eyeball a screen.

### 6. Wood cone reads golden next to food
- **Now:** wood palette `brown4..1` (#cc9b5a..#5b3822, warm tan); food `brown5..2` (#e8c48a..#7e522d). They overlap and both read "sand".
- **Fix A (recommended):** shift wood to `brown3..0` (#a5703c..#3a2318) — darker, redder, clearly "wood".
- **Fix B:** shift food to cream/white (e.g. #efe6c4 + grey5 neck) so it reads as grain sacks.
- **Files:** tools/make_sprites.py (`make_store_piles` palettes) + regenerate. **Effort:** S. **Risk:** low.
- **Check:** palette PASS + `yard_full.png` shows 4 clearly distinct cones.

---

## Environment / tooling

### 7. Windows exe exports only via the Mono template (136 MB)
- **Evidence:** `--export-release "Windows Desktop"` failed — no `4.7.2.stable/windows_*.exe`. Copied the Mono templates from `4.7.2.stable.mono/` → export succeeded, `build/CornerKingdoms.exe` = 136 MB, and it **runs clean** (`--quit-after 120` → exit 0, no errors; the `Unreferenced static string` lines seen earlier were only SIGTERM-kill noise). Only web + mono templates are installed; the plain non-mono Windows template is missing.
- **Cause:** templates installed are the Mono (C#) set + web, not the standard Windows set.
- **Fix:** install the standard (non-Mono) 4.7.2 Windows export templates (in the same 1.2 GB `.tpz`) → a ~50-60 MB exe.
- **Files:** none (environment). **Effort:** S (download). **Risk:** low.
- **Note:** the exe IS verified to run; it is just built from the wrong template and bloated.

---

## Documentation inconsistencies

### 8. PROGRESS pile-corner decision contradicts what shipped
- Line 2812 (Decision) says "Food top-left, Wood top-right, Stone bottom-left, Gold bottom-right"; line 2834 (Step 4) and the code are the **opposite** (Food bottom-left, Wood bottom-right, Stone top-left, Gold top-right). **Fix:** correct line 2812. Files: PROGRESS.md. **Effort:** S.

### 9. PROGRESS step 3 baseline figures are stale
- Step 3 claims "identical to the baseline (barracks 0:43, army 1:49, arrival 2:07, cleared 2:19)". The real base commit `3b585a3` gives **2:13 / 3:52 / 4:09 / 4:21**, identical to current — so "no regression" is true, but the printed baseline numbers are wrong. **Fix:** replace with the real figures. Files: PROGRESS.md. **Effort:** S.

---

## Unverified / dead code

### 10. Real phone / Safari — not run
Only Playwright iPhone 13 emulation (23/23, 0 console errors). A real device needs Jamie.

### 11. Frame time WITH trees — unmeasured
`grow_perf.gd` sets `Village.forced = 1` but not `Trees.forced`, and under `-s` `Trees.on()` is false, so trees are absent. Measured WITHOUT trees (level 5, 168x140): frame still mean 1.02 ms / max 3.42; full terrain redraw 15.09 ms; load 368 ms. Trees add `_draw` of every tree (no culling) + `tick()` O(woodcutters × trees) each frame — cost on a ~588-tree map is unknown. **Check:** run a `Trees.forced = 1` variant of grow_perf at level 5.

### 12. Non-village population gate is dead code
`economy.check_place`'s `jobs == null` gate is unreachable in the real game (`Village.on()` is true when the main loop has no script), so it only fires in tests with `Village.forced = 0`. Not a bug (the "no extra population" goal is met); a cleanup candidate.
