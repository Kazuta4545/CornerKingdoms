# PASSOVER — Corner Kingdoms, mid-progress snapshot (2026-12-09)

A prompt for a fresh Claude session with **no access to Jamie's PC**: everything below is
in this repo. Read `CLAUDE.md` first for the house rules, then this, then `CHECKPOINT.md`.

## Goal

Pick up Corner Kingdoms mid-flight:
1. Finish and land the two branches that are in progress (`construction-c2`, `daynight-d1`).
2. Then the pacing pass — the five sims that are red because the map got taller.
3. Then settlements stage 5 and map-editor stages 2-6.

Heavy coding may be delegated; but whoever writes it, the full gate decides.

## Where things stand (verified by hash, not memory)

- `main` was `aa29e7e` when this was written; `origin/main` matched it exactly and the
  working tree was clean. The passover integration branch is **already merged**.
- Live web build: game `1fa9050`, pck **1,458,880 B**, sha256 `06a4387a9bf1e5cf…`, served
  by `corner-kingdoms-site` and byte-identical to the local export.
- `construction-c2` (builders) and `daynight-d1` (the ten-minute cycle) are **MERGED into
  `main`** at `6e1aee9`, and the web build carrying both is live (pck 1,557,024 B /
  `A9056665416A80D9`).
- Full gate on that merged tree: **91 suites, 6,273 passed, 0 failed**, every rc 0, no
  `SCRIPT ERROR`. Run `--headless --path . --import` before the gate in a fresh checkout —
  a stale import cache once failed `test_map_shape` on a tree that was fine.

## In flight — two branches, both cut from `fa41c2e` (an ancestor of `main`)

### 1. `construction-c2` — villagers build the sites (tip `a4fe761`)
Eight commits: a builder job with an always-one-builder rule, the builder carries the
materials and builds the site (paid as delivered), builder shots and build times, the
people-panel builder row, dust only while building, the Builder-on-the-way check,
**save version 16** (four suites pin it), and `tools/gate_c2.sh` (a convenience wrapper;
the suite loop below is the real thing).
Reported gate: **90 suites, 6,142 passed, 0 failed** on that branch.
Not verified: a web build of it, and hand play.

### 2. `daynight-d1` — the ten-minute day and night (tip `3d8328f`)
Four commits: the 10-minute cycle and its look, shots of the four phases on all three
maps plus a frame-time measurement, the day-vs-off identity check, and a clamp of the
lights to the shader array (one HP-bar filter instead of per-building).
New suite `tests/test_day_night.gd` (436 lines); a shot script `tests/day_night_shot.gd`.
Not verified: frame time on a phone, and whether Jamie likes the look.

Both branches are **ahead of `main` and not behind it in anything that matters** (the two
commits `main` has that they lack are docs). Merging them is a normal merge; run the full
gate after each, and after the second one run `test_day_night` and `test_save_v8` twice
(a save-version bump plus a lighting change is exactly where a flake hides).

## Red on purpose — the pacing pass (do not "fix" the tests)

On the taller map (48 x 64, caves along the top at y ≈ 3-6, start `[24,40]`) the northern
cave sits ~33 tiles from town, so raids arrive late and the defenders always win:

- `raid_sim` — the revenge party reaches town, 6 soldiers intercept, the house takes 0 damage.
- `map_sim` — the bot climbs to the top caves and dies there on meadow and ashfall.
- `balance_sim`, `impress_sim` (first level "at never"), `grow_sim` — pacing measured on
  the old 48 x 40 map.

This is Jamie's stated goal: **ease the player in, then overwhelm them late**. Fix it with
data (`data/bots.json`, `data/hostile_settlements.json`, raid timings and
`raid_side_distance`) and with the settlement build pace, not by loosening an expectation.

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

If the release download 404s, take the same version from godotengine.org/download →
*All downloads*. If Godot cannot be installed at all, you may edit but must write
"not run" — never claim a suite passes.

## Order of work

1. Merge `construction-c2` into `main`, full gate, push (with Jamie's OK).
2. Merge `daynight-d1`, full gate, push; ask Jamie whether he likes the night look
   before it goes to the web build.
3. Web export + deploy: `--export-release "Web" build/web/index.html`, copy the nine
   `index.*` files into `corner-kingdoms-site/public/game/`, push, wait ~90 s, then
   confirm the **served** pck size and sha256 match the local export.
4. Pacing pass (see above), then settlements stage 5, then the map editor.

## House rules that have bitten before

- Fixtures move, assertions do not. Never delete or weaken a check to get green.
- "0 failed" can still be red: also check `SCRIPT ERROR` and the exit code.
- The three played maps are the only maps; `greycrag_pass.json` is a test fixture.
- A Keep must be > 17 tiles from a cave centre (`influence 8 + leash 7 + clearance 2`);
  put fixtures in the lower band (open grass is y ≈ 36-60).
- Commit identity `Jamie <jamiegozz45@gmail.com>`; docs may go straight to `main`.
- Jamie plays the web build, so a gameplay change is only done when it is committed,
  pushed, exported and the served hash matches. Report what you ran and what you could not.
