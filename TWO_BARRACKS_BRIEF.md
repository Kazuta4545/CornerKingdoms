# Corner Kingdoms: two barracks, Black & White 2 style

This is an unattended run. Work only in this folder (ck_flags), on branch `flag-armies`. Do not merge, push, deploy or rebuild the zip. Run one Godot process at a time. Tests and probes must set `SettingsStore.default_path` to a test file so Jamie's real saves are never touched. Put questions under "Questions for Jamie" in PROGRESS.md and carry on with the default given here.

Read first: HERMES_BRIEF.md (the flag army design, still in force except where this file differs), the "Flag armies" section of PROGRESS.md, and .codemap/MAP.md.

Where things stand: steps 1 to 6 are committed. Step 7 and the dungeon flag draw order fix are on disk, uncommitted. Order of work:

1. Check and commit what is on disk (run the other test_phone_* suites first).
2. Do the two-barracks change below.
3. Then do step 8 of HERMES_BRIEF.md once, at the end: update the old suites that still assume individual selection (test_dungeon, test_camera, test_camera_zoom, test_touch, test_window), take the portrait screenshot, run every suite, update README.md controls.

Tool calls are limited, so commit as soon as each piece works.

## Goal

Jamie wants two separate military buildings, one for melee and one for ranged. The building a flag is pulled from decides the army's type. This replaces the rule "a flag takes the kind last trained there".

## Black & White 2 reference

The BW2 wiki (blackandwhite.fandom.com) refuses automated reading. Do NOT fetch it or try to get around that. These notes were collected from web search summaries of the wiki, a German game review and player answers, so treat them as a guide to the feel, not as exact rules:

- BW2 has an Armoury (swordsmen) and a separate Ranged Armoury (archers).
- A platoon is made by dragging the flag off the top of the building and placing it inside the town's influence.
- Dragging away from the placed flag grows a circle, with a number showing how many men the platoon will have.
- The flag cannot be taken when there are not enough men.
- The military buildings show how many troops you can raise at the moment.
- There is no box selection; each platoon is selected on its own.

Use original art only. Copy no Black & White assets, names or text.

## Design

- `barracks` stays as it is (same id, name, cost, HP) and now trains only Shieldmen.
- New building `archery_range`, name "Archery Range", trains only Archers. Same size, cost, HP and impress value as the Barracks. Give it its own sprite and toolbar icon through tools/make_sprites.py so the two are easy to tell apart at 256x256.
- The Archery Range becomes available at the same moment as the Barracks. Check the village shop unlocks, quests, tutorial, hints, auto jobs and the build toolbar, so nothing that expects to train Archers still sends the player to the Barracks.
- Each of the two buildings shows a small flag on its roof while it has free soldiers of its type. Dragging from the building pulls that flag. With no free soldiers there is no flag, and trying says why. A plain click still opens the training panel.
- The training panel shows how many free soldiers of that type are available for a flag.
- Old saves: an existing Barracks becomes the melee one. Archer orders already queued in it still finish. Do not convert or add buildings. The player builds an Archery Range to train more Archers.
- Everything else about armies stays as in HERMES_BRIEF.md (one type per flag, max 4 armies, drag to size, 0 disbands).

Do not change other balance numbers.

## Done when

- A Barracks can only train Shieldmen and an Archery Range only Archers, by mouse and by touch.
- A flag pulled from each building gives an army of that type.
- A new test covers the two buildings, the roof flag, unlocking, and loading an old save with an Archer queued in a Barracks.
- Every tests/test_*.gd suite passes with no SCRIPT ERROR, and the balance sims still pass. Report any sim table that changed.
- Screenshots (desktop and portrait) show both buildings with their roof flags, and you have looked at them.
- README controls are updated.

Commit after each step. Keep the "Flag armies" section of PROGRESS.md up to date.
