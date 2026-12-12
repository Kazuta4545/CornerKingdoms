# PASSOVER — Corner Kingdoms, mid-progress snapshot (2026-12-09, refreshed 2026-12-12)

A prompt for a fresh Claude session with **no access to Jamie's PC**: everything below is
in this repo. Read `CLAUDE.md` first for the house rules, then this, then `CHECKPOINT.md`.

## Goal

Pick up Corner Kingdoms mid-flight:
1. ~~Finish and land `construction-c2` and `daynight-d1`~~ — done, merged at `6e1aee9`, live.
2. The pacing pass — the first cave the player meets got harder on the taller map (below).
3. Then settlements stage 5 and map-editor stages 2-6.

Heavy coding may be delegated; but whoever writes it, the full gate decides.

## Where things stand (verified by hash, not memory)

- `main` is `af99a67` (2026-12-12): the catch-up branch landed (`4f3b7bc` C2 `.uid` files,
  `35934e2` four sims join the fixture shift, `bbbc36a` docs) and then the cave rule
  (`af99a67`). Gate on `af99a67`: **91 suites, 6,274 passed, 0 failed**.
- Live web build (2026-12-12): game `af99a67`, pck **1,557,024 B**, sha256 `96de0377d89c1b61…`,
  served by `corner-kingdoms-site` (`582b110`) and byte-identical to its `public/game/index.pck`.
  Exported in a cloud container with `--export-pack "Web"` (no templates needed); a re-export
  of `6e1aee9` there differs from the Windows one only in `.godot/uid_cache.bin`,
  `global_script_class_cache.cfg` and the exported `main.scn` (machine caches, same sizes).
- `construction-c2` (builders) and `daynight-d1` (the ten-minute cycle) are **MERGED into
  `main`** at `6e1aee9`, and the web build carrying both is live (pck 1,557,024 B /
  `A9056665416A80D9`).
- Full gate on that merged tree: **91 suites, 6,273 passed, 0 failed**, every rc 0, no
  `SCRIPT ERROR`. Run `--headless --path . --import` before the gate in a fresh checkout —
  a stale import cache once failed `test_map_shape` on a tree that was fine.

## Landed — the two branches that were in flight

`construction-c2` (villagers build the sites, save version 16) and `daynight-d1` (the
ten-minute day and night) are merged into `main` (`6e646fe`, `3ac55d0`, then `6e1aee9` for
D1's version check) and are in the live web build. Their own PROGRESS sections list what was
not verified (a phone, the look on an iPhone, a full cycle watched in a window). Open
question from D1: a new game starts with ~3 minutes of faint dawn warmth — plain day at t = 0?

## Red on purpose — the pacing pass (do not "fix" the tests)

Re-measured 2026-12-12 (CHECKPOINT has the table). `raid_sim`, `balance_sim` and
`grow_sim` now **pass**: two were dead fixtures (the Keep at (22,18) is "Too close to a cave"
on 48 x 64) and one an old map-size literal; `35934e2` moved them like the suites. What is
still red is one real balance result:

- `map_sim` — meadow and ashfall lose all 6 at the first cave; glacier passes.
- `balance_sim -- --village` — the army of 6 is wiped at Rootdeep Den (3:43).
- `impress_sim` — first level at 10:02 (want 5:00-8:00), because that cave is not cleared.

The cause: the cave nearest the start `[24,40]` is the one straight north, and on meadow
(Rootdeep Den) and ashfall (Smoke Vent) that is a **3-wave** cave. On the old 48 x 40 map the
nearest was the 2-wave Mossy Hollow, cleared with 0 lost. `map_sim` passes exactly where the
nearest cave has 2 waves (glacier's Fang Hollow).

Jamie's rule (2026-12-12): **caves get harder left to right** (`test_maps` checks it; Ashfall
swapped two caves in `af99a67`). So the easy cave is the leftmost, a few tiles farther than the
middle one. Open question for Jamie: should the sims send the first army to the leftmost cave
instead of the nearest? Until he says, they stay red.

This is Jamie's stated goal: **ease the player in, then overwhelm them late**. Fix it with
data (which cave sits nearest the start, cave waves in `data/maps/*.json`, then
`data/bots.json`, `data/hostile_settlements.json`, raid timings, `raid_side_distance`) and
the settlement build pace, not by loosening an expectation.

## Running the gate in a cloud container

```bash
curl -LO https://github.com/godotengine/godot/releases/download/4.7.2-stable/Godot_v4.7.2-stable_linux.x86_64.zip
unzip -o Godot_v4.7.2-stable_linux.x86_64.zip
./Godot_v4.7.2-stable_linux.x86_64 --version        # 4.7.2.stable
./Godot_v4.7.2-stable_linux.x86_64 --headless --path . --import   # first run only

mkdir -p /tmp/gate && : > /tmp/gate/summary.txt
for f in tests/test_*.gd; do
  n=$(basename "$f" .gd); [ "$n" = "test_base" ] && continue
  out=$(timeout 200 ./Godot_v4.7.2-stable_linux.x86_64 --headless --path . -s "res://$f" 2>&1)
  rc=$?
  echo "$n|$rc|$(echo "$out" | grep -E 'passed,' | tail -1)|SCRIPT_ERROR=$(echo "$out" | grep -c 'SCRIPT ERROR')" >> /tmp/gate/summary.txt
done
grep -v ' 0 failed' /tmp/gate/summary.txt
```

Keep the loop **sequential**: every suite saves to `user://test_savegame.json`, so suites run
in parallel can read each other's save (`test_save_v2` went red that way on 2026-12-12).

If the release download 404s, take the same version from godotengine.org/download →
*All downloads*. If Godot cannot be installed at all, you may edit but must write
"not run" — never claim a suite passes.

## Order of work

1. ~~Merge `construction-c2`~~, 2. ~~merge `daynight-d1`~~, 3. ~~web export + deploy~~ — all
   done (live pck 1,557,024 B, served hash verified 2026-12-12).
4. Pacing pass (see above), then settlements stage 5, then the map editor.

Deploying a gameplay change: `--export-release "Web" build/web/index.html`, copy the nine
`index.*` files into `corner-kingdoms-site/public/game/`, push, wait ~90 s, then confirm the
**served** pck size and sha256 match the local export.

## House rules that have bitten before

- Fixtures move, assertions do not. Never delete or weaken a check to get green.
- "0 failed" can still be red: also check `SCRIPT ERROR` and the exit code.
- The three played maps are the only maps; `greycrag_pass.json` is a test fixture.
- A Keep must be > 17 tiles from a cave centre (`influence 8 + leash 7 + clearance 2`);
  put fixtures in the lower band (open grass is y ≈ 36-60).
- Commit identity `Jamie <jamiegozz45@gmail.com>`; docs may go straight to `main`.
- Jamie plays the web build, so a gameplay change is only done when it is committed,
  pushed, exported and the served hash matches. Report what you ran and what you could not.
