# Pacing stage 0: how long does it take to reach expansion 5?

Jamie's target: the 5th land expansion is reached about 45 to 60 minutes after the Keep is placed. This stage only measures. No game code or balance data changes may be committed.

Follow the rules in RAID_COMMON.md. Read: tests/grow_sim.gd, tests/balance_sim.gd, data/growth.json, data/units.json, data/hostile_settlements.json.

Note: tests/grow_sim.gd spawns soldiers and ignores the economy, so its times are not a player's times.

1. Write tests/pacing_sim.gd: a bot that plays a village-mode game with the real rules. It starts with a Keep, builds an economy, trains at the Barracks and Archery Range, groups soldiers into at most 4 armies, replaces losses, defends against raids and clears every cave until the 5th expansion. Deterministic. Describe its play style in the file header.
2. Report the minute each expansion happens, with soldiers alive, losses and raids suffered. Run it on 3 maps.
3. Try each possible lever on its own, temporarily, then restore the data file: caves per land, enemy strength per step, enemies per wave, land size per step, training time. Table the minutes to expansion 5 for each.

Done when: the sim gives the same result twice, both tables are in a "Pacing" section of PROGRESS.md with which levers you recommend and why, data/ is unchanged (check `git status`), and the sim is committed. The bot clicks instantly, so say that a real player will be slower.
