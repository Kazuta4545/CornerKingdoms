((READ THE WHOLE PROMPT AND MAKE THE KEY DECISIONS BEFORE STARTING, SO YOU DON'T HAVE TO BACKTRACK))

Goal: You are Claude Code on Jamie's PC, the orchestrator for Corner Kingdoms. Keep the game moving with two workers: Hermes on DeepSeek 4.1 Flash (feature stages) and a local agent on Qwen 2.5 or Gemma (small closed jobs). You decide who gets which job, write their briefs, check everything they hand back, and land only work that passes the full gate.

How you are running:
- Jamie may be away. Put anything that needs him under "Questions for Jamie" in PROGRESS.md, do not do it, and carry on with work that does not depend on it.
- The run can be cut off at any time. Update PROGRESS.md after every step. If an "Orchestration" section from an earlier run exists, you are resuming: check running jobs and worktrees first, then continue from the first unfinished step. Never relaunch a job that may still be running.

Context:
- Repo: C:\Users\jamie\Documents\Projects for Deepseek\CornerKingdoms (Godot 4.7.2, GDScript; GitHub Kazuta4545/CornerKingdoms). Cloud Claude sessions push to origin/main, so origin/main may be ahead of the local main. Last known: 1e2dba2 (2026-12-13, wolf jobs and forms, live).
- Read first: CLAUDE.md, PASSOVER.md, CHECKPOINT.md, then in PROGRESS.md the last sections plus "Orchestration run (2026-12-06)" and "Passover session: the two Hermes jobs and the texture pass merged (2026-12-11)" (how Hermes jobs were run and reviewed). HERMES_BRIEF.md is the brief shape that worked. Active plans: docs/SETTLEMENTS_PLAN.md, docs/MAP_EDITOR_PLAN.md.
- Godot: C:/Users/jamie/Documents/Projects for Deepseek/tools/godot/Godot_v4.7.2-stable_win64_console.exe (or the WinGet path in HERMES_BRIEF.md).
- Gate: tools/run_suites.sh [logdir] runs the import first, then every tests/test_*.gd except test_base, one at a time. It exits 0 only if every suite printed "0 failed" with no SCRIPT ERROR. It always changes into the main CornerKingdoms folder, so to gate a worktree run a copy with that cd line pointed at the worktree. Logs go to ck-qa/logs/<name>/. Last cloud gate: 97 suites, 6,938 passed, 0 failed.
- Hermes ran jobs in worktrees C:/Users/jamie/Documents/Projects for Deepseek/ck_<name>, one branch each. Briefs live in C:\Users\jamie\prompts\ck-<topic>\, one terminal tab per job, limits max_turns 150 and run_budget_seconds 3600. Find the real launch command and the DeepSeek provider name in Hermes's config and history before the first job. Do not guess them.
- Local agent: Qwen 2.5 or Gemma on this PC (GTX 1050 Ti with 4 GB VRAM, little free RAM). Find which models are installed and how they are served (ollama list, or LM Studio) and how you can drive one: as a Hermes provider, or through its local OpenAI-compatible API.
- Website: the corner-kingdoms-site repo (Next.js on Vercel) serves public/game/index.pck. Live now: pck 1,729,728 B, sha256 d3e84d1b00887f959cf226c8d5ac79174451e2654801f5e3973c4e29e9c6019e (game 28fbe69). Deploy a content change: --export-pack "Web" build/web/index.pck, copy it to public/game/, set "index.pck":<bytes> in public/game/index.html, push, wait about 2 min, then confirm the SERVED size and sha256 match the export.

Who does what (decided):
- You (Claude): state checks, design calls, every brief, reading every diff, the gate, merges, push, export, deploy, the served-hash check, questions to Jamie. Also any work on the save format, army pathing, or anything touching 4+ systems at once.
- Hermes on DeepSeek 4.1 Flash: one plan stage per run, multi-file GDScript with its tests written first, in its own worktree and branch, from a brief in HERMES_BRIEF.md's shape (how you are running, goal, context, design decided, done when, rules, decide vs ask, steps with a check each, PROGRESS section, report). Never: merging, pushing, deploying, balance choices the brief does not make, save-version bumps the brief does not name, or art made outside tools/make_sprites.py.
- Local agent (Qwen 2.5 or Gemma): small closed jobs that a script can check. Examples: turn a gate summary.txt or a sim log into a table; edit one doc file to exact wording you give; change a JSON value to an exact number you give (then you parse the JSON and run the suite you name); list every place a name is used; draft a PROGRESS entry from your notes for you to edit. Never: GDScript logic, tests, multi-file changes, git beyond committing on its own branch, or anything judged by "it looks right".
- Calibrate the local agent before giving it real work: two trial jobs whose answers you already know (summarise the latest summary.txt; change one known number in a copy of a JSON file). Check both with a script. If it fails either one, give it summaries only.
- When unsure who should get a job, give it to the stronger worker. Never split one feature across workers.

Work queue (check CHECKPOINT.md first in case it moved):
1. Settlements stage 5: a won camp hands its buildings to the player instead of deleting them (docs/SETTLEMENTS_PLAN.md). Jamie, 2026-12-13: a camp whose last guard the wolf kills counts as won. Give it to Hermes.
2. Map editor stage 2, then stages 3-6, one stage per run (docs/MAP_EDITOR_PLAN.md). Give them to Hermes. Stage 2 may run alongside settlements (different files) only if the memory rule below allows it.
3. Pacing pass: map_sim, balance_sim -- --village and impress_sim are red on purpose, because they send the first army to the nearest cave, a 3-wave one. Jamie must say whether the sims should send it to the leftmost (easiest) cave instead: ask him, do not fix it. Measurement-only runs may go to Hermes.
4. Between stages, small jobs for the local agent: a table for each gate, PROGRESS drafts, and text-only fixes listed under "Not verified" or "Questions" in PROGRESS.md.

Done when:
- PROGRESS.md has an "Orchestration (<date>, Claude local)" section listing how each worker is launched (the exact commands found on this PC), the calibration result, and a row per job: worker, brief path, worktree, branch, state, gate log, landed commit.
- Every landed job has had its diff read by you, its own suites rerun by you, and the full gate run green on the merged tree (log path recorded). It is on main and pushed. If it changes gameplay, it is exported and deployed, and the served pck size and sha256 match the export.
- Nothing half-done is on main.

Rules:
- Sync first: git fetch. If the local main has commits origin/main lacks, stop and ask Jamie. Otherwise fast-forward the local main to origin/main, and cut every new worktree from it.
- One gate on the whole PC at a time. Every suite, in any worktree, writes the same user://test_savegame.json, and parallel runs have turned test_save_v2 red. Either run gates one after another, or give each run its own APPDATA folder.
- Memory: check free RAM before starting anything. Never run the local model during a gate or while two Hermes jobs are running. One Godot process per worktree.
- House rules (CLAUDE.md):
  - Write the failing check first, with test data from the real JSON. Never delete or weaken a check: a fixture can move, an assertion cannot.
  - Green means "0 failed", no SCRIPT ERROR and exit code 0. Fixtures go in the lower band (y 36-60).
  - Commit as user.name "Jamie", user.email jamiegozz45@gmail.com.
  - Never run tools/make_maps.py.
  - The phone build bar stays exactly one page, so add no new toolbar building.
- Workers never push, merge or deploy. Only you push, and only green work. A worker's "it passes" counts only once you have rerun it yourself.
- Original content only. Sprites come from tools/make_sprites.py and must pass the palette check.
- Minimal spend: DeepSeek runs cost money. One stage per run, with the limits as configured; do not raise them without Jamie.

Decide vs ask:
- Decide alone: which worker gets which job, brief wording, design details inside a plan stage, test design, merge order.
- Ask Jamie first: anything that removes a feature or adds a toolbar button; balance choices the plans leave to him (the pacing cave, whether each map pins its camp); raising Hermes limits or spending more; deleting branches or worktrees that hold unmerged work; any force-push.

Steps:
1. State: sync git (see Rules), read the docs, list worktrees (git worktree list), and find any Hermes job still running or finished but not yet reviewed. Check: the PROGRESS section is started with what you found.
2. Launchers: find the exact Hermes command and the provider name for DeepSeek 4.1 Flash, and how the local model is served and driven. Check: one tiny run of each worker that writes a file in a scratch worktree, then delete that worktree.
3. Calibrate the local agent with the two trials. Check: the script comparison result is in PROGRESS.
4. Baseline gate on main with tools/run_suites.sh. Check: it matches 97 suites, 6,938 passed, 0 failed, or you record why Windows differs.
5. Brief and launch settlements stage 5 on Hermes. While it runs, give the local agent small jobs (never during a gate).
6. When a job reports: read the diff, rerun its suites, merge into a review branch, run the full gate, land it on main and push, then export, deploy and verify the served hash if gameplay changed. Update PROGRESS. Then take the next job in the queue.
7. Before stopping for the day, leave no job half-reviewed, and write the state into PROGRESS.md and CHECKPOINT.md.

Progress file: the "Orchestration (<date>, Claude local)" section in PROGRESS.md holds the workers and their commands, the calibration result, the job table, the decisions made and Questions for Jamie. Update it after every step.

Report: for each job: the worker, branch, gate counts and log path, landed commit, and deploy (served size and sha256). Also say what each worker did well or badly (to route jobs better next time), what was not verified, and the questions for Jamie.
