# NIGHT_PROGRESS.md — night run 2026-12-14 (branch night-1214)

Next: M4 — the wolf: read scripts/wolf.gd, data/wolf.json, tests/wolf_sim.gd, scripts/vfx.gd / wolf_fx.gd; (1) whole tree in one go carrying the woodcutters' per-tree amount; (2) own levels/XP from kills saved (SaveGame.VERSION 20 -> 21 + old v20 load test), data/wolf.json curve, wolf_sim --level=; (3) level-up burst, level aura, bite impact in pooled vfx/wolf_fx (off with Look.effects, idle still under Look.reduce_motion).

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
## M4 Wolf — not done
## M5 Night ambience — not done

Questions for Jamie: north_raid_sim now FAILs (buildings 10 -> 7) with the new nearest-building targeting — the sim's PASS requires every building to survive. No change made to the sim.
