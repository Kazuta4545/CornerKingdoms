# Removing army flags — staged plan

Jamie (2026-12-08): "remove completely". Flags (armies.gd, Black & White 2 style) go; soldiers
are selected and ordered directly, and the Barracks goes back to a plain queue that just trains
soldiers at its door. Nothing else is redesigned.

Why it is staged: `flag` appears in 20 scripts (~350 references), save version 14 carries a
`pending` count per flag, and 15 test files drive flags. Removing it in one pass would leave the
game unplayable between edits.

Each stage = one prompt in `C:\Users\jamie\prompts\ck-remove-flags\`, one test, one commit.

| # | Stage | Files | Test | Game state after |
|---|---|---|---|---|
| 1 | Control without flags: tap a soldier selects it, tap a second one adds it, tap empty ground clears, right-click orders (wall/dungeon/attack paths unchanged) | `scripts/grid_view.gd`, `scripts/touch_input.gd` | `tests/test_soldier_select.gd` | flags still exist but are no longer the only way to command |
| 2 | Hide the flag UI: no flag buttons in the phone deck, no roof/pull flag, no corner flags, no flag count in the HUD | `phone_deck.gd`, `hud.gd`, `toolbar.gd`, `pause_menu.gd`, `dungeon_view.gd` | `tests/test_no_flag_ui.gd` | flags are invisible but still in the data |
| 3 | Barracks back to a plain queue: no pull gesture, no `army_id` on a queue order, no `pending`, `enqueue_pull`/`accept_cap`/`cap_reason` deleted | `barracks.gd`, `grid_view.gd`, `main.gd` | `tests/test_barracks_queue.gd` | training never mentions flags |
| 4 | Delete the data layer: `armies.gd` down to nothing (or the file gone), army nodes lose `army`/flag comments, save drops `flags` (version 15, old saves load with soldiers loose) | `armies.gd`, `army.gd`, `town.gd`, `save_game.gd` | `tests/test_save_flags_gone.gd` | no flag data anywhere |
| 5 | Delete flag art and views: `flags_view.gd`, flag draw paths in `grid_view.gd`/`dungeon_view.gd`, flag sprites in `tools/make_sprites.py` | those | shots (`tests/flags_shot.gd` deleted or rewritten) | nothing draws a flag |
| 6 | Sweep: README/PROGRESS/sims/tutorial text that mention flags, full suite, shots, web build on Jamie's yes | docs, tests | 83 suites | shipped |

## Rules

- Test first each stage; report exact counts.
- Old saves must load: a save with flags loads its soldiers loose and its training keeps running
  (never crash, never lose buildings).
- Wall manning, dungeons, raids, doors, repair and the economy are untouched in behaviour.
- No stage may leave `SCRIPT ERROR` in any suite; if a stage cannot finish, stop and say where.
- Commit per stage: `flags: <what changed>`. PROGRESS.md gets one short section per stage.

## Done when

No flag exists in the game or the data, soldiers are selected by tapping them (drag a box for
several), the Barracks queue trains at its door, every suite is green, an old flag-era save loads,
and the web build plays.
