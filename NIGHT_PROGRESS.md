# NIGHT_PROGRESS.md — night run 2026-12-14 (branch night-1214)

Next: none — M1-M5 done; NIGHT_DONE created. Full gate not run (targeted suites and sims listed below).

## M1 Raiders — DONE
Commits:
- (this commit) fix(raids): one nearest-not-wall player-building target rule for cave raiders and parties; raiders never touch neutral camps

What changed:
- scripts/raids.gd: new `pick_target_from_tile(from)` — nearest destructible player building centre to `from`, walls/stone walls/gates (`"wall": true`) excluded, Keep just another building, living camp pieces skipped (`_camp_owns`). `pick_target(cave)` = rule from the cave mouth. `pick_faction_target()` = rule from the faction source tile, never a camp (old guarded-camp preference removed). `send_faction_party` picks per unit from its own spawn tile; no `raid_camp`/`raid_pos` fields. Header doc updated.
- scripts/army.gd: when a raider's target falls it asks `raid_target` (callable set by raids.setup to pick_target_from_tile) from `raid_home` (mouth / spawn tile) for the next nearest; leaves when none. Removed `raid_camp` targeting (`_think_camp_raider`, `guards_raid_in_leash`, `defending_from_raid`), raiders skip camp units (`_nearest_foe`), camp guards only ever target player units (`_think_camp`), `_breach_target` skips camp-owned walls (`camp_owns_building` / `camp_owns_cell`).
- scripts/camps.gd: setup sets `town.army.camp_owns_cell = wall_at`.

Checks added (seen red first): tests/test_raid_targets.gd (new, 42 checks) — cave-mouth nearest not-wall rule, Keep included as a building, walls/stone wall/gate excluded, next nearest after fall (real simulated raid, house -> house -> Keep -> walk home), party spawn-tile rule (each unit from its spawn tile, nearer house not Keep, wall by cave ignored), camps left alone (pieces never picked/hit/HP lost over a simulated raid, guards never attack a raider calm or hostile, enemy kill still overruns). Was red: 13 failed + missing-method SCRIPT ERROR.

Suites green now: test_raid_targets 42/0; test_raids 45/0; test_hostiles 34/0; test_raids_allsides 56/0; test_neutral_camps 98/0; test_settlement_build 80/0; test_big_map 123/0; test_construction 159/0; test_enemies 145/0; test_auto_defend 11/0; test_wall_hold 22/0; test_impress 106/0 (all exit 0; logs in ../ck-qa/logs/night1214/m1_*.log).

Sims:
- raid_sim: `raid sim: PASS` (target is house #8, destroyed? house survived 10/40, raiders killed 3)
- north_raid_sim: `north raid sim: FAIL` — raids sent 4, raiders killed 14, soldiers lost 4 of 6, buildings 10 -> 7 (3 buildings lost; Keep 150 HP). New targeting spreads raiders over the nearest houses/farm instead of all massing on the Keep; reported, not loosened.
- balance_sim: `balance: PASS`

Checks changed on purpose (old -> new, why):
- tests/test_raids.gd `_test_failed_run`: old "the Farm is untouched (one target only)" / "after the House fell all 3 walked back into the cave" -> new: after House falls raiders switch to the Farm (next nearest), destroy it, then target the Keep (only building left), and all 3 walk back once the Keep is gone. Why: Jamie's next-nearest rule.
- tests/test_hostiles.gd `_test_neutral_camp`: old "the faction recognizes neutral camps as settlements it can attack" / "party sent toward the neutral camp" / "3 raiders follow their camp target" / "raiders can defeat a neutral garrison" -> new: pick_faction_target returns the player's Keep, no raider has raid_camp, party targets the Keep, a raider beside a guard damages neither guard nor camp and the guard does not attack the raider; overrun and save/load-lost persistence kept by having an enemy beat the garrison (same overrun rule). Why: Jamie's same-side rule.

Not verified: full gate not run; other suites that may depend on new targeting (pacing_bot, walls, etc.) run only if time after M5.

## M2 Watchtower — DONE
Commits:
- (this commit) feat(techs): Watchtower needs no research; drop the Watchtowers tech

What changed:
- data/buildings.json: watchtower no longer has "needs_tech" (still on the toolbar, cost 25W 15S, 60 HP, shoots raiders).
- data/techs.json: removed tech "watchtowers" (its only effect was unlocking the tower); bulk_orders needs ["granary", "veterans"]; 13 techs (6 + 4 + 3).
- scripts/research.gd doc + scripts/main.gd comment updated. Tests/scripts that learned "watchtowers": removed (test_building_loops, test_site_rise, loops_shot, pacing_lib).

Checks added (seen red first): tests/test_tech_tree.gd `_test_watchtower_free` — needs_tech empty, New game with nothing researched can check_place + place a Watchtower and its tower_cd is registered. Red first: 3 failed (needs_tech / Research Watchtowers lock / not placed).

Suites green: test_tech_tree 129/0; test_research 56/0; test_review 46/0; test_phone_deck 342/0; test_phone_deck_states 309/0; test_building_loops 71/0; test_site_rise 57/0 (exit 0, logs ../ck-qa/logs/night1214/m2_*.log). Phone deck still one page (no button added).

Checks changed on purpose (old -> new, why):
- tests/test_tech_tree.gd `_test_data`: 14 techs {1:6,2:5,3:3}, 14 cells -> 13 techs {1:6,2:4,3:3}, 13 cells (tech removed).
- `_test_unlocks`: Watchtower "Research Watchtowers"/locked -> ""/open from the start (Jamie: no research needed).
- `_test_shop_locks`: locks had watchtower "Research Watchtowers", toolbar locked it -> watchtower not locked in shop or toolbar; learn list no longer names watchtowers.
- `_test_tower`: locked until Watchtowers / learn(watchtowers) -> open with no research.
- `_test_panel`: rows per tab 6+5+3 -> 6+4+3; bulk_orders cost text "Needs Granary + Watchtowers" -> "Needs Granary + Veterans".
- `_test_save`: done list included watchtowers -> granary; needs_tech == "watchtowers" -> "" (no tech after load).
- tests/test_research.gd: rows.size() 14 (6+5+3) -> 13 (6+4+3).
- tests/test_building_loops.gd, test_site_rise.gd: learn(["stone_walls","watchtowers"]) -> learn(["stone_walls"]).
## M3 Mandatory first-run tutorial — DONE
Commits:
- (this commit) feat(start): first start skips the start screen and starts the meadow tutorial

What changed:
- scripts/settings_store.gd: new `tutorial_started` bool saved as `[tutorial] started = true`; loaded in load_file; `has_tutorial_record()` = tutorial_started or hints_done not empty. Doc updated.
- scripts/main.gd: at launch (current_scene == self, not started_session): `first_run()` (no tutorial record AND no manual/autostart save) -> `start_first_run()` which marks the tutorial record, sets difficulty 100 (DEFAULT_DIFFICULTY) and bot intermediate (DEFAULT_BOT), saves settings and calls `new_game("meadow")` (reloads into meadow with village layer: tutorial hints + opening quests exactly as picking Start game on meadow). Otherwise `show_start_screen()` as before. Same code path on web.

Checks added (seen red first): tests/test_first_start.gd (new, 28 checks): fresh settings + no save -> no start screen, not paused, map meadow, difficulty 100, BOT intermediate, village on, tutorial hint "Place your Keep on open grass", quest "keep", settings.cfg records [tutorial] started; second start -> start screen visible + paused; save + no settings record -> start screen; settings with done hints -> start screen; web (WindowSizer.pretend_web) first start -> meadow + tutorial no screen, second web start -> start screen without Exit. Red first: 4 failed (no-screen, paused, record, web no-screen).

Suites green: test_first_start 28/0; test_start_screen 151/0; test_settings 48/0; test_tutorial_quests 67/0; test_map_editor_play 100/0 (exit 0, logs ../ck-qa/logs/night1214/m3_*.log).

Screenshots (looked at): C:/Users/jamie/prompts/ck-night/shots/m3_first_start_desktop.png (256x256: Green Meadow, Quest 1/13 Place your Keep, hint "Place your Keep on open grass") and m3_first_start_portrait.png (256x497 iPhone 13 portrait: same, deck + hint in deck). Made by tests/first_start_shot.gd.

Checks changed on purpose (old -> new, why):
- tests/test_start_screen.gd `_initialize`: wrote nothing / expected the first launch to show the start screen -> seeds a settings.cfg with tutorial_started=true (via `_seed_tutorial_record`) so its launches are the second-start path; the first-start path is tested by tests/test_first_start.gd. Why: Jamie's mandatory first run.
## M4 The wolf — DONE
Commits:
- (this commit) feat(wolf): tree felled in one go, own levels/XP saved (v21), level-up burst/aura/bite impact

What changed:
- scripts/trees.gd: new `fell_at(tile)` — fells a grown tree in one go (same path as the last chop).
- scripts/wolf.gd: `tree_wood()` = woodcutter `produces.wood` x trees `hits` x `hit_seconds` from the real JSON (0.3 x 3 x 4 = 3.6 Wood; no new constant); the gather task fells the wood tree at once and carries `tree_wood()` (stone rocks still haul `haul_load`, rocks unbroken). Own levels: `xp`, `level`, `level_cfg()`, `level_for_xp()`, `max_level()`, `xp_to_next()`, `add_xp()`, `_apply_level_stats()`; every kill adds `army.xp_value(foe)`; level sets max HP, bite multiplier (x the form's damage_mult) and life steal (added to the form's); level-up notify "The wolf reached level N!" + `level_changed` signal + vfx burst; respawn/load apply its level body. Save/load: wolf key adds `xp`, `level`; SaveGame.VERSION 21 (v20 loads level 1, 0 XP, level-1 body).
- data/wolf.json: `levels` table (5 levels): L1 xp0 hp36 dmg x1.25 steal 12%; L2 xp30 hp42 x1.35 16%; L3 xp90 hp56 x1.55 25%; L4 xp200 hp84 x1.95 42%; L5 xp400 hp170 x2.8 75%. `levels_info` added.
- scripts/vfx.gd: `emit_wolf_level` (gold ring 8+2xlevel sparks) and `emit_bite` (5 fang sparks at the wound, called from wolf.on_dealt); both off with Look.effects and in the same capped pool (MAX_PARTS 120).
- scripts/wolf_fx.gd: level aura (a ring of motes round the wolf, radius 5 + 5 per level = 5..25 px, grey/frost/night colours), `aura_on()`, `aura_radius()`, `aura_angle()` (0 under Look.reduce_motion, otherwise turns slowly), off with Look.effects; existing Dread/water drops unchanged.
- tests/wolf_sim.gd: `--level=N` or `--level=all` arena (tight ring of raiders, 2/3 orc + 1/3 archer, level held fixed): prints WOLF_ARENA beats=N raiders at once.

Checks added (seen red first): tests/test_wolf_growth.gd (new, 54 checks) — tree felled in one go carrying woodcutter-rate x hits x hit_seconds from data; levels: kill feeds army.xp_value, level 2/3/top HP+bite from table, life steal heals, save/load keeps xp/level/HP, v20 save (no xp/level) loads level 1 with base body; visuals: level-up burst + bite impact fill the vfx pool with Effects on and nothing with Effects off, wolf bite emits impact, aura grows with level, stands still under reduce_motion, off with effects. Red first: missing methods / data checks (51-14 failing before implementation).

Suites green: test_wolf_growth 54/0; test_wolf_unit 339/0; test_wolf_orders 108/0; test_save_v16 21/0; test_save_v6 50/0; test_save_v7 61/0; test_save_v8 187/0 (exit 0, logs ../ck-qa/logs/night1214/m4_*.log).
Numbers (wolf_sim --level=all, ../ck-qa/logs/night1214/m4_wolf_sim_levels.log):
- WOLF_ARENA level=1 beats=8 raiders at once (max HP 36, bite 6, life steal 12%)
- WOLF_ARENA level=3 beats=21 raiders at once (max HP 56, bite 8, life steal 25%)
- WOLF_ARENA level=5 beats=30 raiders at once (max HP 170, bite 14, life steal 75%; 30 = arena wave cap, it beat every wave)
(arena: tight ring of 2/3 orc 1/3 orc_archer; level held fixed.)

Screenshots (looked at): C:/Users/jamie/prompts/ck-night/shots/m4_wolf_level_desktop.png (256x256, wolf at Den, status "The wolf reached level 3!", gold aura dots) and m4_wolf_level_portrait.png (256x497, "The wolf reached level 4!" in the deck). Made by tests/wolf_level_shot.gd.

Checks changed on purpose (old -> new, why):
- tests/test_wolf_unit.gd `_test_haul_wood`: tree still standing + stock == haul.load -> whole tree gone at once + stock == wolf.tree_wood() (3.6), message updated. Why: Jamie's one-go tree rule.
- tests/test_wolf_orders.gd `_test_gather_tree`: manually felled tree after one load + order ends -> the wolf's own trip fells the tree, wood == tree_wood(), order ends. Why: same.
- tests/test_wolf_unit.gd legacy sections: reset wolf to level 1 in fresh()/put_wolf() (levels tested in test_wolf_growth); Night Pelt/Grey bite and life-steal expectations now multiply by `level_cfg()` (level 1 adds x1.25 bite and 12% steal); `read.version == 20` pin -> 21; `dmg_mult` pin includes level 1 multiplier; stomp check `hp == whp` -> `hp >= whp` (its own life steal may heal it, foes still land no blow). Why: level 1 is now the first row of the new table.
- Save version pins 20 -> 21 in test_armies, test_army_pull, test_construction, test_day_night, test_save_v16/v6/v7/v8, test_wolf_unit, test_wolf_orders (strings note "21 its levels"). Why: SaveGame.VERSION bumped for saved wolf levels.
## M5 Night ambience per map — DONE
Commits:
- (this commit) feat(night): biome night ambience (meadow fireflies, tundra frost motes, volcanic lava glow)

What changed:
- scripts/night_fx.gd (NEW, one CanvasItem on day_night.overlay_layer over the glows, additive): biome chosen by the map's biome key from data/biomes.json (`map_data.biome`, never map id): "meadow" fireflies (up to 24 green dots, slow drift + soft green halo), "tundra" frost fairy essence (up to 24 pale blue-white "e8f4ff" motes, slow drift, twinkle, cool "b8dcf0" halo), "volcanic" none (lava is drawn by lights.gd). Positions from seeded world-cell hashes (CELL 3 tiles, ~3 in 5 cells), only cells in view, capped MAX_MOTES=24. modulate follows day_night glow (nothing by day, fades at dusk/night), off with Look.lights; under Look.reduce_motion motes stand still (no drift, no twinkle).
- scripts/lights.gd: volcanic lava pools: `lava_pool` from data/day_night.json {"biome":"volcanic","radius":9,"max":24,"alpha":0.55,"color":[1.0,0.42,0.16]}; radius 9 added to the existing atlas (`regions`), lava (water) tiles scanned once per map bounds, sources {"lava": true} on screen up to max, drawn from the atlas with the warm colour/alpha in the same _draw, modulate.a follows the darkness like the other glows, hidden with Look.lights.
- scripts/day_night.gd: preloads night_fx.gd; creates `night_fx` on overlay_layer (after glows, before the windows overlay), exposed as `day_night.night_fx`; `_update_look` calls `night_fx.refresh(v.glow, world_view())`.
- data/day_night.json: added `lava_pool` block.

Checks added (seen red first): tests/test_night_ambience.gd (NEW, 37 checks): meadow fireflies (node exists, one CanvasItem, biome->firefly, nothing by day, visible full at night, 1..24 on screen and whole-map cap 24, green colours, dusk fade, Look.lights off, reduce_motion static, motion drifts/glows); tundra frost (biome->frost, 1..24, pale cool colours, twinkles, drifts, reduce_motion static); volcanic lava (atlas has radius 9 region, no motes, lava sources on the map's water tiles at night, capped 24 incl. whole-map collect, dusk fade, Look.lights off, warm colour); biome choice (biomes.json lists meadow/tundra/volcanic; kind_for mapping; meadow has 0 lava pools). Red first: 4 failed + missing methods (night_fx not on day_night, no lava region/sources).

Suites green: test_night_ambience 37/0; test_lights 53/0; test_day_night 131/0; test_ambience 69/0; test_save 60/0 (exit 0, logs ../ck-qa/logs/night1214/m5_*.log).

Perf (real window, perf_probe.gd, logs ../ck-qa/logs/night1214/m5_perf_before.log and m5_perf_after.log), LEVEL 1:
- `--levels=1 --night`: before frame mean 1.35 ms, draw calls 55 -> after 1.44 ms (+0.09 ms), draw calls 53 (-2).
- `--levels=1 --map=glacier_teeth --zoom=0 --night`: before 3.18 ms, draw calls 194 -> after 3.48 ms (+0.30 ms), draw calls 195 (+1).
Rule: at most +12 draw calls and +0.3 ms: met (glacier +1 call, +0.30 ms at the limit).

Screenshots (looked at, all 6): C:/Users/jamie/prompts/ck-night/shots/m5_{meadow,glacier_teeth,ashfall_caldera}_{desktop,portrait}.png (desktop 256x256, portrait iPhone 13 256x497; DayNight.forced=1, load_time(480.0)):
- meadow: green firefly dots with soft halos at night; glacier_teeth: pale blue-white twinkling motes; ashfall_caldera: warm orange pools over the lava rows. Made by tests/night_ambience_shot.gd.

Checks changed on purpose: none.

Questions for Jamie: north_raid_sim now FAILs (buildings 10 -> 7) with the new nearest-building targeting — the sim's PASS requires every building to survive. No change made to the sim.

Full gate: NOT RUN (time); targeted suites and sims listed per milestone. wolf_sim default/job runs not re-run after the wolf level/tree changes (only --level=all was run: L1 8 / L3 21 / L5 30 raiders at once); north_raid_sim FAIL reported, not loosened.
All five milestones done: M1-M5 committed on night-1214; NIGHT_DONE created.
