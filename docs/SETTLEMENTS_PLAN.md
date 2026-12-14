# Settlements that build their own base — staged plan

Jamie (2026-12-07): settlements should build their own base, and the difficulty levels
(Beginner / Intermediate / Expert) should make them more aggressive and hostile.

One session (or agent) = one stage. Each stage has its own prompt in
`C:\Users\jamie\prompts\ck-settlements\` and its own test, so nothing depends on a big
context window and a failure is contained to one stage.

| # | Stage | Files (main) | Test | Ship? |
|---|---|---|---|---|
| 1 | State + data: a camp remembers what it built and when it builds next | `scripts/camps.gd`, `scripts/bots.gd`, `data/bots.json` | `tests/test_settlement_build.gd` | no visible change |
| 2 | Walls: the camp puts up wall sections on its ring, one every `build_every` | `scripts/camps.gd` | same file, wall section | visible |
| 3 | Supply: farm + woodcutter + quarry inside the ring, so the base looks lived in | `scripts/camps.gd`, `data/settlements_build.json` | same file, supply section | visible |
| 4 | Growth feeds war: each built barracks/wall raises its raid party cap | `scripts/raids.gd`, `scripts/camps.gd` | `tests/test_bots.gd`, `tests/test_raids.gd` | balance change |
| 5 | Taking the base: a won camp hands its buildings to the player instead of deleting them | `scripts/camps.gd`, `scripts/town.gd` | `tests/test_neutral_camps.gd` | visible — **done 2026-12-13** (`camps.gd` only; a won camp's pieces become the player's, an overrun camp's are removed) |
| 6 | Tuning + docs: per-level numbers, PROGRESS entry, screenshots, pacing hook (ashfall only) | `data/bots.json`, `PROGRESS.md` | sims | balance — split in two, see below |
| 6a | Proof + docs: the plan's "Done when" end to end on the three New game maps (walls, ladder, raid growth, save/load, capture), screenshots, `SETTLEMENTS_BUILD_SPEC.md` | `tests/test_settlement_build.gd`, `tests/settlement_shot.gd`, docs, `PROGRESS.md` | `tests/test_settlement_build.gd` | **done 2026-12-14** (ladder numbers unchanged) |
| 6b | Pacing hook, ashfall_caldera only | the pacing bot's own files | sims | a separate job |

## Rules every stage follows

- Test first: write the check, see it fail for the right reason, then make it pass.
- No new file per stage unless the table names one. No refactor of code the stage does not touch.
- A camp is `{id, name, origin, center, hostile, won, calm, paid, built, build_at}`; `built` is
  `[{type, cell}]` and must survive `save_state()` / `load_state()`.
- Buildings go through `town.model.place()` and the army's nav rebuild, never through economy
  (the camp pays nothing and must not fail on cost).
- Difficulty numbers live in `data/bots.json` per level, read through `Bots.tune()`; a level that
  names nothing keeps today's behaviour.
- Run the suites in the table plus `test_neutral_camps`, `test_hostiles`, `test_save_v2` and
  `test_army` before committing. Report exact counts.
- Commit message says what the camp does now; PROGRESS.md gets one short section, not an essay.

## Done when

A settlement on any map walls itself over the first few minutes, its raiders get bigger as the
base grows, Expert does it twice as fast as Beginner, the base survives save/load, and beating the
camp leaves you owning what it built.

**Proved end to end by stage 6a (2026-12-14)** in `tests/test_settlement_build.gd`, on meadow,
glacier_teeth and ashfall_caldera: at Intermediate the first wall stands at 150 s and all 6 by
15:00 on each map; in the same 20 minutes Beginner builds 5 pieces, Intermediate 8, Expert 13
(2.6 x Beginner) and each stops at its cap (6 / 12 / 20); the clan's party grows by the walls
(`built_bonus_per` / `built_bonus_max`, per level); a base of 4+ pieces comes back from
`camps.save_state()` / `load_state()` with its clock carrying on; killing its guards with player
soldiers leaves every piece standing as the player's. Screenshots:
`screenshots/settlement_s6_fresh.png`, `_half.png`, `_full.png`.
