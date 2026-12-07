# Stage 2: raids come from the burrows

Read: scripts/raids.gd, data/hostile_settlements.json, data/growth.json, and the stage 1 section of PROGRESS.md.

- Keep ONE raid clock (current first raid, interval and party size rules unchanged).
- Each time it fires, ceil(burrows / 2) burrows attack at once: 1, 1, 2, 2, 3, 3. Take burrows in rotation so every direction gets used. Each sends a party of the current size.
- Raiders from the burrow added at growth k have HP and damage x(1 + enemy_step x k). North Burrow raiders are unchanged.
- New burrows use the same targeting as the North Burrow: the nearest neutral camp or the player's town (Jamie's choice).
- After a growth the next raid is at least 120 seconds away.
- One status line says how many raiders and from which directions.

Done when: a new test covers the attack counts, rotation, stat multiplier, targeting, grace time and save/load of the countdown; every tests/test_*.gd suite and tests/*_sim.gd passes; a screenshot of a two-direction raid, looked at; README.md describes the burrows.
