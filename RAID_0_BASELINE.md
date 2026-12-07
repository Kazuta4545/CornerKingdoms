# Stage 0: measure raids as they are today

No game code or data changes. Only a new simulation.

Read: scripts/raids.gd, scripts/map_growth.gd, data/hostile_settlements.json, data/growth.json, tests/grow_sim.gd, tests/north_raid_sim.gd.

Write tests/burrow_sim.gd that, for each land size 0 to 5 (village mode), sets up the same stated defence and sends raids, then prints one table row per size: land size, raiders per raid, how many of 3 raids the defence survives, soldiers lost, buildings lost, and the time in microseconds per rules tick while the raiders are alive. Make the run deterministic. Add a stress row: 18 raiders at once on the 168x140 map.

Done when: the sim gives the same table twice in a row, the table is in PROGRESS.md with the defence described, and it is committed.
