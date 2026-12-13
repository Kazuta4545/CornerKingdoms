# The wolf: design and plan

Status: **first playable is stage 7 of `docs/ALIVE_PLAN.md`.** This file replaces the
first design (commit `ff19612`), which had growth stages, hunger, a temper axis,
praise and scold, a night clock and two paths. All of that is cut. What is left is
one wolf that decides for itself what to do. Every name, number, sprite and sound is
original to Corner Kingdoms.

## 1. The idea in four lines

1. Three minutes after the Keep stands, one great wolf comes out of the wild, digs a
   **Wolf Den** beside the town and lives there. There is only ever one.
2. Nobody gives it orders. It defends the town, hauls wood and stone when it is
   calm, and roams near its den when there is nothing to do.
3. It should feel legendary: bigger than any soldier, it arrives with a howl, and it
   has three attacks with a rhythm you can read: bite, sweep, stomp.
4. It is on the player's side and never harms the player's people or buildings.

## 2. Summoning

| Thing | Value |
|---|---|
| Building | **Wolf Den**, 2x2, free, 60 HP, impress 3, one per town (`unique`); it has **no build button** |
| How it comes | **180 s** after the Keep stands the wolf digs the Den itself (`dig_after_seconds` in `data/wolf.json`): on the free 2x2 spot nearest a point 1 tile right and 7 tiles below the Keep's corner (`dig_near`), within 10 tiles (`dig_radius`), never north of the Keep's top row, inside the town's land, and only where the normal placement rule (`Economy.check_place`) allows it. A notice says "A great wolf has dug a den by the town." |
| Arrival | the wolf runs in from the nearest map edge to the Den, then howls once |
| Death | the wolf returns from the wild after **90 s**, free; with no Den it does not return |
| Den destroyed or removed | the wolf leaves (walks off the map edge); 180 s later it digs a new Den |
| No Keep | no Den and no wolf |

**Why no button.** The brief's default was a Den the player builds. On the phone the
build bar in village mode is exactly full (6 x 3 slots: 17 buildings and Demolish), and
`test_phone_deck`, `test_phone_deck_states`, `test_research` and `test_review` pin
that one page. A 19th button would add a second page, which those checks fail. So the
Den lives in a buttonless list (`"creatures"` in `data/buildings.json`, loaded like
`camps` and `legacy`) and the wolf digs it. A button that pages the phone bar is still
possible: that is Jamie's call (section 9).

**A switch for tests.** `WolfScript.forced` works like the trees' switch: -1 is the real
rule (the dig runs only in the real game, where the main loop has no script), 0 off,
1 on. Headless suites and sims run without the dig unless they turn it on, so every
balance sim still measures the town without a wolf.

## 3. Free will

The wolf picks its own task every half second, in this order:

1. **Fight.** An enemy (side `enemy`: raiders, cave enemies that left their cave)
   within **7 tiles of the wolf** or **12 tiles of the Den**. It never starts a fight
   with a calm camp, and it gives up a chase more than **18 tiles** from the Den.
2. **Haul.** With no enemy near, it fetches **10** Wood or Stone per trip (a villager
   carries 6). Wood comes from a grown tree, stone from a rock tile, the nearest one
   within **20 tiles** of the Den (at 14 a Den south of the Keep found no rock on
   Meadow). It works at the source for **8 s**, carries the load
   to the nearest Storehouse (the Keep if there is no Storehouse), the stock gains it
   on arrival, and it sits by the store for **10-16 s** before the next trip. That
   pace is about one Woodcutter's worth (18 a minute), split between Wood and Stone
   (`wolf_sim`); the first pace (12 a trip, 4 s, no rest) was a Woodcutter and a
   Quarry together, too much for a helper. It fetches whichever of the two the stock holds less of. It never
   fells a tree and never breaks a rock: it brings back what lies around them, so it
   does not change the map. A full stock means it drops the load and rests.
3. **Roam.** With nothing to haul, it wanders to a free tile within **5 tiles** of the
   Den, sits for a few seconds, and picks another.

Fighting interrupts hauling at once. The load is kept and delivered after the fight.

## 4. Attacks

| Attack | What it does | Numbers |
|---|---|---|
| **Bite** | the normal hit on one foe | 5 damage, every 1.0 s, reach 1.6 tiles |
| **Sweep** | the Grave Warden's cleave, reused: stands still for the windup (signal `windup_started`, sound `cleave_windup`), then hits every foe in an arc in front of it (signal `cleaved`, sound `cleave`) | 6 damage, 160° arc, 2 tiles, 0.6 s windup, every 7 s, only when 2 or more foes are in the arc |
| **Stomp** | a short crouch, then a blow to every foe around it, which stuns them | 4 damage, 2 tiles round, stun 1.5 s, 0.4 s crouch, every 11 s, only when 2 or more foes are within reach; it howls |

A stunned unit does nothing (no moves, no hits) until the stun ends. The wolf is the
only thing that stuns today.

## 5. Body

| Thing | Value |
|---|---|
| HP | 20, the top of the town's whole-number range (`test_army` keeps every town unit at 6-20 HP; a Shieldman has 12) |
| Hide | every hit on it is multiplied by **0.4** (Jamie, 2026-12-13), rounded, at least 1 (`"hide"` in `data/units.json`): an orc's 4 takes 2, a 12-point blow 5. So it lasts about as long as a 50 HP unit while its numbers stay small. (The first plan said 90 HP; that broke the 6-20 rule, so the toughness moved into the hide.) In `wolf_sim`, at 0.5 it died once on every map and the Keep fell on all three; at 0.4 a party of five killed it on Glacier Teeth after one kill; at 0.25 it never died in 30 minutes. Jamie chose 0.4: a big party can bring it down. |
| Speed | 30 px/s (soldiers 24) |
| Sprite | 24 x 14 on a 26 x 16 canvas, one and a half tiles long; its own HP bar above it, 16 px wide |
| Heals | out of combat, 1 HP a second (`regen_every` 1.0) |
| Selection | it is never picked by a click, a box or a flag, and never counts as a soldier |

## 6. Code

| File | What it does |
|---|---|
| `scripts/wolf.gd` (new) | the brain: the dig, arrival, fight / haul / roam, sweep and stomp timers, respawn, leaving |
| `data/wolf.json` (new) | every number in sections 2 to 5 that is not a unit stat |
| `data/units.json` | the `wolf` unit: HP, bite, speed, sprite, bar size |
| `data/buildings.json` | the `wolf_den` building, in the buttonless `"creatures"` list (`scripts/building_catalog.gd` loads it like `camps`) |
| `scripts/army.gd` | the wolf is a unit in `units` with `"wolf": true`: it uses the walking, pathing, HP bar, death and saving code. New: a stunned unit skips its turn; a unit may carry its own sweep reach, arc and damage; the wolf is left out of `soldiers()`, selection and flags; it calls the brain instead of the soldier logic |
| `scripts/town.gd` | builds the brain, steps it in `tick`, finds it again after a load |
| `tools/make_sprites.py` | the wolf frames (`WOLF_LOOKS`, `WOLF_LOOK` picks one), the Den and its flash (no icon: no button), the Den's loop (a grass tuft on the mound, `data/ambience.json`), from the palette |
| `scripts/sfx.gd`, `tools/make_sfx.py` | the howl (`WOLF_SOUNDS`; the other 30 sounds are byte-identical) |

**Saving.** The wolf is a unit, so `army.save_state` already saves it with its HP and
its place; its task, timers and load are plain fields on the unit and ride along. The
brain's own state (the return countdown, the dig countdown, kills, deaths, what it
carried in) is a new `"wolf"` block, so `SaveGame.VERSION` is **18**. A save made while
the wolf is dead loads with the time it still had to wait; one made before the dig
loads with the dig time it still had. A save without the block (version 17 and older)
loads with no return wait and the full dig wait.

## 7. Checks

- `tests/test_wolf_unit.gd` (on Glacier Teeth): the Den has no button and is free;
  with the switch at -1 (the real rule) a test script digs no Den; switched on, it digs none before
  180 s and one by 185 s near the Keep, inside the land and not north of the Keep;
  digs again after the Den is lost; a save keeps the dig countdown; no Keep, no Den;
  the Den brings exactly one wolf; it fights a raider in
  range and kills it; sweep only with 2+ foes in the arc, on its cooldown, with both
  signals; stomp damages and stuns every foe within 2 tiles; the hide is Jamie's 0.4 and turns part of every hit; it
  never hurts a player unit or building; it hauls one load to the stock and does not
  fell trees; it roams within 5 tiles and walks home first from 12 tiles away; it is never selected or counted as a soldier; death and the 90 s return;
  losing the Den sends it away; a save and load keeps one wolf, its HP and its place.
- `tests/wolf_sim.gd`: 30 minutes of a small village town (Keep, two Houses, a
  Storehouse, a Woodcutter, a Quarry, a Farm; trees on; no soldiers) under the real
  Ironjaw Clan raids, once without a Den and once with one; prints raiders that came
  and were killed (and by whom), Wood and Stone carried in, wolf deaths, building hits
  and buildings lost. The town spends its Wood and Stone down to 100 every minute, like
  a player who keeps building, so the store has room. `-- --map=<id>`.
- `tests/wolf_shot.gd`: three 256 x 256 shots (the Den with the wolf sitting by it, the
  wolf carrying a stone, the wolf crouched for a sweep between two orcs).
- The army, flag, raid, save and touch suites stay green.

## 7b. What `wolf_sim` measured

**Live: hide 0.4, a third of the trees** (Jamie, 2026-12-13; 30 minutes, dig at 180 s).
With fewer trees the camps moved (`screenshots/alive_s9_camps_*.png`): on Glacier and
Ashfall the camp now stands on the raiders' road and kills most of them.

| Map | Without the wolf | With the wolf |
|---|---|---|
| Green Meadow | 3 raiders came, 0 killed; the Keep fell at 5:54 | Den dug at 2:59; 72 came, 66 killed, all by the wolf; wolf deaths 0; carried 270 Wood, 140 Stone; nothing lost |
| Glacier Teeth | 24 came, 15 killed (by the camp); the Keep fell at 16:32 | 54 came, 43 killed (42 by the camp, 1 by the wolf); the wolf fell at 25:08 in a fight by the Keep; 260 Wood, 240 Stone; the Keep fell at 25:18 |
| Ashfall Caldera | 19 came, 11 killed (by the camp); the Keep fell at 14:35 | 48 came, 42 killed (37 by the camp, 5 by the wolf); the wolf fell at 23:29; 270 Wood, 220 Stone; the Keep fell at 23:59 |

So at 0.4 the wolf is mortal: alone against the growing raids it lasts 23-25 minutes and
keeps the Keep standing about 9 minutes longer than nothing would; on Meadow it held all
30. Every run passes the sim's five checks.

**Earlier: hide 0.25, all the trees** (stage 7):

| Map | Without the wolf | With the wolf |
|---|---|---|
| Green Meadow | 30 raiders came, 19 killed (by camps); the Keep fell at 18:22 | Den dug at 2:59; 42 came, 38 killed, 18 by the wolf; wolf deaths 0; carried 320 Wood, 190 Stone; the Keep fell at 21:45 to a party of six that reached it |
| Glacier Teeth | 14 came, 7 killed; the Keep fell at 12:35 | 72 came, 62 killed, 52 by the wolf; deaths 0; 280 Wood, 240 Stone; nothing lost |
| Ashfall Caldera | 3 came, 0 killed; the Keep fell at 5:56 | 72 came, 66 killed, all by the wolf; deaths 0; 280 Wood, 220 Stone; nothing lost |

The town in the sim has no soldiers at all, so the wolf is its only defence. With
soldiers the wolf is a helper. It hauls about 17-19 a minute in all, about one
Woodcutter.

## 8. Order of work

1. Three original wolf looks on one sheet, sent to Jamie. The first is used until he
   picks; full animation waits for his pick.
2. The unit, the Den and the arrival; fight with the bite.
3. Sweep and stomp, stun, the howl.
4. Haul and roam.
5. Respawn, leaving, the save round trip, `wolf_sim`.

## 9. Questions for Jamie

1. **Which look?** Three designs on one sheet (`screenshots/alive_s7_wolf_looks.png`,
   sent again 2026-12-13). A is in the game until he picks. Open.
2. **How is it summoned?** Answered 2026-12-13: **the wolf digs its own Den** (3 minutes
   after the Keep, no button).
3. **How tough?** Answered 2026-12-13: **hide 0.4**.
