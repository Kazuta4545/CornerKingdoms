# NIGHT_PROGRESS.md — night run 2026-12-14 (branch night-1214)

Next: M2 — Watchtower unlocked from the start: remove the unlock from data/techs.json tech "watchtowers" (keep/remove per whether it still does something; fix needs that name it), red-first check that a New game can place a Watchtower with no research, green test_research / test_review / test_phone_deck / test_phone_deck_states / test_tech_tree.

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

## M2 Watchtower — not done
## M3 Mandatory first-run tutorial — not done
## M4 Wolf — not done
## M5 Night ambience — not done

Questions for Jamie: north_raid_sim now FAILs (buildings 10 -> 7) with the new nearest-building targeting — the sim's PASS requires every building to survive. No change made to the sim.
