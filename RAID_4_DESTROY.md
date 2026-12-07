# Stage 4: the new burrows can be destroyed, but they return

Read: the earlier "Raid burrows" sections of PROGRESS.md, scripts/raids.gd, scripts/caves.gd, scripts/armies.gd.

- An army ordered at one of the NEW burrows attacks it. When it is destroyed it pays a reward and stops raiding.
- After a quiet period (600 seconds, in data/*.json) it returns, with a status line warning.
- The North Burrow is unchanged: it cannot be destroyed.
- The reward, burrow health and quiet period are data numbers. State the values you chose under "Questions for Jamie".
- Saves keep a burrow's health and the time left until it returns.

Done when: a new test covers attacking, the reward, no raids while destroyed, returning, and save/load; every tests/test_*.gd suite passes; screenshots of a burrow before and after, looked at; README.md updated.
