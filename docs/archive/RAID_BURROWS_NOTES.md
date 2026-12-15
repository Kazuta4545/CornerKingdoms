# More raiding caves on expansion: is it a good idea?

## Verdict

Yes, but not in its plainest form.

**Why it helps.** North raids stop getting harder 16 minutes after you place your Keep. From then on it is always 6 raiders every 102 seconds, however big your town and army get. Nothing about raids changes when the land grows.

**Why the plain version is not enough.** If the new caves can't be destroyed, expanding only adds chores. Killing raiders pays nothing, and the land only grows when you clear every cave, so a player can stop all new raids by leaving one cave alone.

**What would make it good.** Let the new caves be destroyed by sending an army to them, with a reward. Then they are a goal and a reason to expand, and your armies have somewhere to go.

This is judged from the game's rules and code. Nobody has playtested it yet.

## Issues to watch out for

| # | Issue | What to do about it |
|---|---|---|
| 1 | Players leave one cave uncleared to avoid new raids | Give a reward for destroying a raid cave |
| 2 | Big jump late on: from 6 raiders to 18, with up to double health and damage | Measure each land size before choosing numbers |
| 3 | New caves are likely nearer to neutral camps than to your Keep. Raids go for whichever is nearer, so they may wipe out camps and never reach you | New caves should target your town |
| 4 | Attacks from three sides: free soldiers only react within 10 tiles of where they stand, and you have at most 4 armies | Warning names the directions; check it is manageable on a phone |
| 5 | Walls would be needed on every side, which costs far more | Watch this in the playtest |
| 6 | Raiders walking from the far edge of a full map take about a minute, which can feel slow | Check pacing by playing |
| 7 | Lag with many raiders on a large map; the web version in Firefox is still unmeasured | Time it before and after |
| 8 | A cave placed behind lakes or rocks with no way to the town (this caused a freeze before) | Require a walkable route when placing |
| 9 | An older save that already expanded suddenly gets several caves | Give a grace period and a message |

## How Hermes will build it

One run per stage. I check each stage before the next one starts.

| Stage | Work | Check before moving on |
|---|---|---|
| 0 | Measure raids today at every land size. No game changes | Numbers exist to compare against |
| 1 | Place the new caves and save them. They do not raid yet | Tests and a screenshot |
| 2 | Raids come from them, with warnings and targeting | Tests and a screenshot |
| 3 | Measure again and compare. Report, don't tune | You pick the final numbers |
| 4 | New caves can be destroyed for a reward, and return later | Tests and a playtest |

## Your decisions (2026-12-07)

| Question | You picked |
|---|---|
| Can the new raid caves be destroyed? | **Option 3: yes, but they return** after a quiet period (my default: 10 minutes) |
| How hard late game? | Up to 3 parties at once |
| What do new caves attack? | The nearest camp or your town |

Issue 3 above (new caves may spend raids on neutral camps) stays open because of the third choice. Stage 3 will measure how often it happens.

## New features and your answers

| Feature | What you picked |
|---|---|
| Army experience bar and level | The flag keeps its own XP, even when soldiers die; the level gives its soldiers a bonus |
| Late-game scaling | Army level bonuses get much stronger late on; enemies stay as planned |
| Destroying blockers | Everything, water included, by right-clicking with an army |
| Pacing | The 5th expansion reached in about 45 minutes to 1 hour |

## Build order

1. Raid stage 0, measuring only.
2. **Pacing** (your pick): measure first, then change numbers you choose.
3. Raid caves, stages 1 to 4.
4. Army levels.
5. Destroying trees, rocks and water.

Pacing will need checking again after steps 4 and 5, because stronger armies and open ground both change how fast you expand.

## Later: cave rework

You want to change how caves work. Nothing is designed yet. The caves in question: the ones you clear to grow the land, their dungeons, and the raid caves. Collect your ideas here before any work starts.
