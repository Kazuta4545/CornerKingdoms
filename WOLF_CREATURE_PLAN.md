# The wolf: design and plan

Status: **first playable is stage 7 of `docs/ALIVE_PLAN.md`; jobs, forms and powers
(section 10) built, tuned with `wolf_sim --job=` and live, 2026-12-13
(`claude/laughing-cray-jww3pf`, then `main`).** This file replaces the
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

1. **Which look?** Answered 2026-12-13 by the jobs-and-forms brief: **all three**, one per
   form (A Grey Elder, C Frost Warden, B Night Pelt; section 10).
2. **How is it summoned?** Answered 2026-12-13: **the wolf digs its own Den** (3 minutes
   after the Keep, no button).
3. **How tough?** Answered 2026-12-13: **hide 0.4**.
4. **Does a camp whose last guard the wolf kills count as won?** Answered 2026-12-13:
   **yes**, today's rule (reward, Camp Hall); settlements stage 5 builds on it.
5. **Hunt with no camp left hunts raiders (step 9); watering a perk, Raise the power; Hunt
   from the start wrecks nothing (the camp falls before it builds)?** Answered 2026-12-13:
   **all fine as built**.

## 10. Jobs, forms and powers (2026-12-13, Jamie's decisions; design before code)

Jamie (2026-12-13): the wolf takes **jobs** from its Den and **grows into what it is used
for**. Grey Elder (look A) is the base; mostly hauling and helping the village turns it
into the pale **Frost Warden** (look C); mostly killing and wrecking enemy bases turns it
into the black **Night Pelt** (look B). Each form has small perks and one super power.
Every number below is a key of `data/wolf.json` (named in `code`); step 9 (`wolf_sim
--job=`) tunes them.

### 10.1 Jobs (set from the Den)

Tap the Den: its panel (10.6) offers four jobs. The job lives on the brain (`wolf.gd
job`), so it outlives a death and is saved.

| Job | What the wolf does | "Nothing to do" (falls back to free will) |
|---|---|---|
| **Free** (default, `jobs.default`) | today's free will (section 3): fight > haul > roam | never: free will is the fallback |
| **Gather** | hauls only: the haul of section 3 (the scarcer of Wood and Stone, same pace). It seeks no fight; a foe that hit it in the last 5 s is fought back while it stays within `defend_reach` (4) tiles, never chased, then it goes back to work | both stocks full, or no tree or rock within `haul.radius` |
| **Help build** | carries materials to building sites and builds there: walks to the nearest store, takes a load (`build.load`, the site's most-missing resource the stock has; the stock pays as the load leaves, like a builder), carries it to the site (`construction.deliver`), then works at the site as one more builder (`build.rate`, construction.gd `advance`) as far as the delivered materials allow, and fetches again. Sites within `build.radius` tiles of the Den, oldest first. Self-defence only, as Gather | no site in reach that it can help (every missing material out of stock and nothing left to build with); the plain game has no sites |
| **Hunt** | goes to the nearest unwon camp (not won, not overrun; nearest to the Den, within `hunt.radius`), walks onto its land (the camp turns **hostile**: camps.gd counts a hunting wolf as an intruder of THAT camp only), fights its guards and wrecks its buildings (the walls, farm, woodcutter, quarry the camp built: `camps.built`). A guard next to it or that hit it lately comes first, then the nearest camp building, then the nearest guard. Below `hunt.retreat_hp` of its HP it walks home to the Den, heals, and goes again at `hunt.return_hp`. The last guard falling to it wins the camp by today's rule (any player-side unit's kill does: reward, Camp Hall); a won camp is never touched again. With no unwon camp left it hunts the raiders on the town's land: an enemy from a raid or the wilds (never a camp guard or a cave's own) within `hunt.raid_radius` (28) tiles of the Den, nearest first, so it goes out to meet a raid (free will reaches only `aggro` 7 tiles from itself or `guard_radius` 12 from the Den). Added in step 9: with one camp per map, Hunt alone was out of work 90 s after the wolf came | no unwon camp in reach and no raider on the town's land (or the plain game: no camps) |

The fallback is checked every time the wolf picks a task (each trip end, each sit or roam,
at most a few seconds): when its job has work again it goes back to it by itself. The
panel shows the chosen job and, while falling back, "nothing to do: free will".

**Who it may hit (one rule, `wolf.may_hit(o)`):** side `enemy` units (raiders, cave enemies
that left their cave) always; the guards of the camp it is hunting, only while its job is
Hunt and that camp is the hunted one; never a player unit, never a map object, never a calm
camp's guard. Buildings: only the standing pieces of the hunted camp (`camps.built`), only
on Hunt; never a player building. The bite, the sweep, the stomp and the Dread aura all ask
this rule (army.gd `_release_swing` asks it instead of today's "enemy side only"). Outside
Hunt a camp guard that hits the wolf is NOT fought back (the guards are leashed; the wolf
walks on).

### 10.2 The stat: the wolf's spirit

One number, `spirit`, from -100 (`spirit.max`) dark to +100 light, starting at 0
(`spirit.start`). It moves with EVERYTHING the wolf does, whatever the job (orders steer
it only by changing what it does; free-will work counts the same):

| Action | Push (`spirit.push.*`) | Example |
|---|---|---|
| a unit of Wood or Stone delivered to the store | `haul_per_unit` **+0.35** | a load of 10: +3.5 |
| a unit of material delivered to a building site | `site_per_unit` **+0.10** | tuned in step 9 from 0.35 (Help build reached the Frost Warden in 4-4.5 min) |
| a second working at a building site | `build_per_second` **+0.05** | tuned in step 9 from 0.15 |
| a Farm watered (Frost Warden perk) | `water` **+1** | |
| the Raise power used (Frost Warden) | `raise` **+3** | |
| a point of HP taken off an enemy unit or a hunted camp's guard | `damage_per_hp` **-0.45** | an orc (12 HP): -5.4 (tuned in step 9 from -0.30) |
| a kill | `kill` **-3** | an orc: -8.4 in all (from -2) |
| a point of HP taken off a hunted camp's building | `wreck_per_hp` **-0.18** | a wall (35 HP): -6.3; a grown camp (6 walls and its supply, ~700 HP) about -125 (from -0.12) |

It also drifts toward 0 by `spirit.drift_per_minute` **1.0** a minute while the wolf is on
the map (not while it is dead or away), so a form reflects what it has done lately, and an
idle wolf grows grey again over half an hour.

Aimed pace (tuned in step 9, `wolf_sim --job=`): steady hauling is about 18 a minute,
+6.3 a minute, about +5.3 after the drift: **light in about 10 minutes**; Help build
9-11.5 minutes; Hunt 13-17 minutes. A Hunt wolf's dark comes in bursts: the one camp
near the Den (6 guards) falls about 90 s after it gets there, then each raid it meets;
between raids it is on free will. In a town that needs Wood and Stone, free will hauls
between raids and (the stat counts everything) a calm map keeps it light: the Night Pelt
needs prey. A town with no soldiers sends every raid at the wolf whatever its job (Meadow
on Gather, no garrison: 42 kills, a Night Pelt at 28 min), which is the stat working.

### 10.3 Forms and the line (hysteresis)

| Form | Becomes it when | Leaves it when | Look | Sprite set |
|---|---|---|---|---|
| **Grey Elder** (`forms.grey`) | start; or leaving either form | | A: lean grey timber wolf | `units/wolf_0..3` |
| **Frost Warden** (`forms.frost`) | spirit reaches **+60** (`spirit.frost_at`) | spirit falls to **+35** (`spirit.frost_leave`) | C: pale, blue stripes, tail curled | `units/wolf_frost_0..3` |
| **Night Pelt** (`forms.night`) | spirit reaches **-60** (`spirit.night_at`) | spirit rises to **-35** (`spirit.night_leave`) | B: heavy black wolf, hackles up | `units/wolf_night_0..3` |

The 25-point band means no flipping at the line: a Frost Warden at +59 stays one; it has
to sink to +35 to go grey, and a grey wolf at +59 has to climb to +60. Frost to Night
always passes through Grey (it must cross the grey band). A change: one howl, one dust
puff at its feet (impacts.gd `puff`), the sprite set swaps, a status-line note ("The wolf
has become the Frost Warden"). No flash, nothing over the UI.

"Which way it leans" (the panel): Grey Elder says **leans light** at spirit +10 or more
(`spirit.lean`), **leans dark** at -10 or less, else **balanced**; a form says **light** /
**dark**, or **fading to grey** within 10 (`spirit.lean`) of its leaving line.

### 10.4 Perks (about +25%; `forms.<form>.*`)

| Form | Perks |
|---|---|
| Grey Elder | none: the balanced base |
| Frost Warden | carries 25% more (`load_mult` 1.25: 10 -> 13 a haul trip, and a bigger build load); works 25% faster at a tree or rock (`work_speed` 1.25: 8 s -> 6.4 s); builds 25% faster at a site (`build_speed` 1.25); **waters the fields**: after a delivery, a Farm within `water.radius` **10** tiles of the Den that is dry gets a visit: it stands by it `water.work_seconds` **2 s**, and the Farm makes `water.boost` **+25%** more Food for `water.seconds` **90 s** (economy.gd's per-building boost; a few blue drops on the Farm while it lasts) |
| Night Pelt | hits 25% harder (`damage_mult` 1.25: bite 5 -> 6, sweep 6 -> 8, stomp 4 -> 5); **life steal**: `life_steal` **25%** of the HP it takes off a foe heals it (whole HP; the fraction is kept for the next bite) |

### 10.5 Super powers (one each, used by the wolf itself on a cooldown)

| Form | Power | Rule |
|---|---|---|
| Frost Warden | **Raise** (`forms.frost.raise`) | while it works at a building site (Help build) and the stock holds everything the site still misses, it finishes the site **in one go**: the stock pays what is still missing (`construction.missing`), the site gets it delivered and its whole build time, and becomes the building at once (the usual dust and "built!"). Every `cooldown` **150 s**. Counts +3 light |
| Night Pelt | **Dread** (`forms.night.dread`) | with `min_foes` **2** foes within `reach` **2.5** tiles it bristles for `seconds` **6 s**: every `every` **1 s** each foe (by `may_hit`) within `reach` takes `damage` **2** (life steal applies). Every `cooldown` **30 s**. Six small dark motes circle it slowly while it lasts (drawn under the units, off in `-s` scripts, frozen by `animate = false`) |

Grey Elder has no power. Powers and perks follow the form only, whatever the job; a power
that is ready waits for its moment.

### 10.6 The Den panel

`scripts/den_panel.gd`, a small panel like the Research panel: opens when the Den is
tapped (main.gd `_on_building_clicked`), closes with its x, Esc, a second tap on the Den or
a tap on another building. 208 px wide, centred under the stock bar, so it fits the 256 px
canvas of the desktop and of the iPhone 13 portrait layout alike, on the map and never
over the phone deck. **No toolbar button and no deck button**: the phone build bar stays
one page.

```
 Wolf Den                                   [x]
 Grey Elder                         leans light
 [dark ##########|####:#####|##########  light]   (the spirit; marks at -60 -35 +35 +60)
 [ Free ][ Gather ][ Build ][ Hunt ]               (the chosen one marked, gold)
 Hauling Stone to the store                        (what it does now)
```

### 10.7 Saving (SaveGame.VERSION 19)

The `"wolf"` block gains: `job`, `spirit`, `form`, `raise_cd`, `dread_cd`, `dread_left`,
`dread_tick`, `steal` (the life-steal fraction), `watered` (Farm id -> seconds left), `hunt`
(the hunted camp id), and the tallies `wrecked` (camp buildings it brought down) and
`form_at` (game time of each form change, for `wolf_sim`). The wolf unit's per-trip fields
(`carry`, `carry_n`, `site`) ride in the army as before. A version 18 save (no keys) loads
as **Grey Elder, spirit 0, job Free**, no power timers.

### 10.8 Code and checks

- `scripts/wolf.gd`: jobs, the fallback, `may_hit`, the spirit, forms, perks, powers.
- `scripts/den_panel.gd` (new) and `main.gd` (open it on the Den).
- `scripts/army.gd`: `sprite_of(u)` (a unit may carry its own sprite set), `damage_of` with
  the wolf's `dmg_mult`, `_release_swing` asks `may_hit`, `damage()` tells the brain what
  the wolf dealt (spirit and life steal).
- `scripts/camps.gd`: a hunting wolf is an intruder of the hunted camp only.
- `scripts/construction.gd` / `builders.gd`: the wolf counts as a builder where it works
  (`helper_rate`), and the crew does not fetch what the wolf already carries.
- `scripts/economy.gd`: a per-building production boost (`boost`), for the watered Farm.
- `scripts/main.gd`: a camp's building brought down says so ("Hollin Cross's Wall wrecked").
- `tools/make_sprites.py`: `wolf_frost_0..3` (look C) and `wolf_night_0..3` (look B) with
  their flash frames, next to look A.
- `tests/test_wolf_unit.gd`: the panel (desktop and iPhone 13 portrait), every job and the
  fallback, the spirit and hysteresis, the forms and their sprites, each perk and power,
  that nothing touches the player's side, and the version 19 round trip / version 18 load.
- `tests/wolf_sim.gd -- --job=gather|build|hunt`: the form reached and when, kills, camp
  buildings wrecked, resources carried, buildings lost.
- `tests/alive_perf.gd -- --den=1 --form=frost|night --power=1`.
