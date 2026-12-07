# The wolf: design and implementation plan

Status: **design only**. Nothing in this file is implemented; no wolf code, data or
sprites exist in the game yet. Hati and Fenrir are Norse mythology (public domain);
every name, number and behaviour below is original to Corner Kingdoms. No Black &
White asset, name, line of text or sound is used, and the wolf is never called "the
Creature" or handled by "the Hand".

## 1. The fantasy in five lines

1. One wolf comes to the town and stays: a single named animal, not a unit you build.
2. Hati chased the moon and Fenrir was bound: the same wolf carries both, and the
   town's treatment pulls it toward one or the other.
3. Feed it, loose it at night and let it howl with your armies, and it becomes Hati:
   quick in the dark, a voice that lifts soldiers, a hunter of raiders.
4. Chain it, let it break what stands in its way and let the villagers fear it, and
   it becomes Fenrir: heavier, stronger, wall-breaking, and never quite tame.
5. It is never a soldier: it eats your food, wanders your streets, disobeys when it
   is angry, and is worth more than a squad because it is yours.

## 2. What Black & White 2's creature does

From the research notes already collected for this project (the Black and White
wiki and a let's-play transcript; the fandom wiki blocks automated reading, so this
is a paraphrase of summaries, not a rules dump):

- It **learns from praise and punishment**. The player rewards or scolds what it
  just did, and it does more or less of that.
- It **takes roles** around the town: it can be encouraged to help with work, to
  fight, or to entertain, rather than having one fixed job.
- It **grows through ages**, from a small creature to a huge one, over a long game.
- It **eats and wanders** on its own, and its hunger and mood matter.
- It **can be leashed** to a place or a person, which limits where it goes.
- It **fights**: it can attack enemies, and its size and training change how well.

What we keep is the relationship: one animal, trained by attention, that grows and
has a temperament. What we drop is the 3D scope: no free-form gesture teaching, no
villager-level simulation of its thoughts, no separate creature UI screen.

The army gesture in part A came from the same source: a flag pulled from a military
building, with the drag setting the size. The wolf is the other half of that
fantasy: a personal creature beside the impersonal armies.

## 3. Our wolf in a 256 x 256 game

**Summoning.** A **Wolf Den** (2x2, 30 Wood + 15 Stone) is unlocked by the
**Beast Lore** tech (Tier 1, 20 Food + 10 Gold) after two Houses. Building it calls
one wolf. There is at most one wolf; the Den is its home and respawn point.

**Minute to minute.** The wolf lives on the map, not in a panel. It:

- wanders within the town's influence when idle, avoiding buildings and water;
- follows the selected flag at a loose distance when told to accompany an army;
- hunts raiders and cave enemies that come within its aggro radius, and returns home
  when the fight is over;
- eats from the food stock when hungry (no villager carries the food; it is a stock
  cost, shown as a small bowl icon on the wolf's bar);
- can be petted (**Praise**) or scolded (**Scold**) after an action, which is the
  only training input;
- can be leashed to the Den (or, on the Fenrir path, to a Chain Post).

**Selection.** Clicking the wolf selects it; it is the one exception to "soldiers are
only commanded as armies", because it is a pet, not a soldier. A paw button in the
corner does the same, so touch players never have to hit a moving 16 px target.
Right click gives it one of four orders: **Follow flag**, **Hunt**, **Come home**,
**Stay**. A small line above it says what it is doing.

**What it costs.** Food, continuously (see the table). It takes no House room and no
population slot; it is not a worker and cannot be sent to a job. It cannot be sold;
if the Den is demolished the wolf stays but loses its home and respawn point (it can
be re-homed by rebuilding a Den).

**What it can break.** It kills raiders, cave enemies and neutral-camp guards. On the
Fenrir path it can attack **wall and Gate sections** and break them; it never attacks
your own buildings, villagers or soldiers. It can frighten villagers (mood only, see
below). It cannot demolish buildings, cannot carry resources, cannot enter a dungeon
until a later stage, and cannot be ordered like a soldier.

**What breaks it.** If hunger reaches 100% it refuses orders and walks to the Den;
with no food for 90 seconds it lies down and stops (it does not die of hunger). If it
is killed in a fight it respawns at the Den after 2 minutes for 50 Food, one growth
stage lower. Losing the Den means no respawn until one is rebuilt.

## 4. Numbers

All times are real seconds at 1x game speed. "Feed" is food eaten, not a button.

| Stage | HP | Bite (per 1.0 s) | Speed (px/s) | Hunger (food/s idle / fighting) | Grows after | Feed to grow | Unlocks |
|---|---|---|---|---|---|---|---|
| **Pup** | 40 | 3 | 26 | 0.05 / 0.10 | 0:00 (summon) | — | follows, hunts weak prey |
| **Hunter** | 60 | 5 | 30 | 0.06 / 0.12 | 3:00 alive **and** 40 fed | 40 | Follow / Hunt / Stay orders, Praise / Scold |
| **Great Wolf** | 90 | 8 | 34 | 0.08 / 0.16 | 10:00 and 120 fed | 120 | Fear aura (Fenrir) or night-sight (Hati) |
| **Mythic** | 140 | 12 | 38 | 0.10 / 0.20 | 22:00 and 300 fed | 300 | The chosen pole's capstone |

Supporting numbers:

| Thing | Value |
|---|---|
| Wolf Den | 2x2, 30 Wood + 15 Stone, 90 HP, 3 impress |
| Beast Lore tech | Tier 1, 20 Food + 10 Gold, needs 2 Houses |
| Chain Post (Fenrir only) | 1x1, 10 Wood + 5 Stone, 40 HP |
| Summon | one wolf, free with the Den |
| Respawn after death | 2:00, 50 Food, one stage lower |
| Auto-eat threshold | hunger 80% (eats 10 Food at a time) |
| Refuses orders | hunger 100% |
| Aggro radius | 6 tiles (Hunter), 8 (Great), 10 (Mythic) |
| Howl (Hati, Mythic) | +2 damage and +10% speed to armies within 8 tiles, 20 s, 90 s cooldown |
| Night speed (Hati, Great+) | +30% |
| Night raider hunt (Hati, Mythic) | auto-hunts raiders within 12 tiles at night |
| Wall bite (Fenrir, Great+) | 12 damage/s to one wall section, 1.5 s per bite |
| Fear aura (Fenrir, Great+) | villagers within 4 tiles: mood -8 while it is near |
| Chain radius (Fenrir) | 8 tiles from the Chain Post; beyond it the wolf stops and whines |
| Disobey chance (Fenrir, unchained) | 20% of Follow/Hunt orders are ignored for 5 s |

**Growth rule.** Both the time and the feed must be met; feeding alone does not
advance a stage, and time alone does not either. Growth is announced with one short
line ("The wolf is growing: Hunter") and a flash on the wolf, never a modal.

**Hunger rule.** Hunger is a 0-100 bar beside the wolf's HP. It rises at the stage's
rate; at 80% the wolf eats 10 Food from the stock if there is any (one bowl, one
line). At 100% with no food it walks to the Den and refuses orders. It never dies of
hunger. A hungry wolf still fights, but at 80% damage.

## 5. The two poles

One hidden axis, `temper`, from **-100 (Fenrir)** to **+100 (Hati)**. It starts at 0.
The player never sees a number; the wolf's posture, eye colour and the small line
above it show the drift ("watches the moon", "strains at the chain"). At Mythic the
pole is locked and the capstone is chosen by which side of 0 it is on.

| Action | Temper move |
|---|---|
| Feed it at night (or during a raid) | +2 Hati |
| Praise a night hunt | +3 Hati |
| Let it howl with an army (the Howl order) | +2 Hati |
| Keep it unchained for a full day | +1 Hati |
| Chain it to the Den or a Chain Post | -3 Fenrir |
| Praise a wall it broke | +3 Fenrir |
| Let its fear aura frighten 3+ villagers | +2 Fenrir |
| Scold it after a night hunt | -2 toward Fenrir |
| Scold it after breaking a wall | +2 toward Hati |
| Let it go hungry to 100% | -2 Fenrir (it resents the town) |

**Praise / Scold.** Two small buttons beside the wolf's bar. Praise moves temper 2
toward the pole of the last thing the wolf did; Scold moves it 2 away. This is the
whole training system: no menus, no lesson list. A wolf praised for hunting at night
drifts Hati; a wolf scolded for breaking a wall drifts back from Fenrir.

### The Hati path (moon-chasing)

- **Hunter:** night-sight (the night tint lifts around the wolf; it sees 2 tiles
  further and its aggro radius grows by 2 at night).
- **Great Wolf:** night speed +30%; raiders at night are marked with a small moon
  glyph when the wolf can reach them.
- **Mythic:** **Howl** — a 20 s buff to every army within 8 tiles (+2 damage, +10%
  speed), 90 s cooldown; and it auto-hunts raiders within 12 tiles at night.
- **Cost:** it is fragile in daylight (no bonus) and its hunger is highest at night;
  a Hati wolf that is chained for a whole day loses 1 temper a minute.

### The Fenrir path (bound)

- **Hunter:** it can be leashed to the Den; while leashed it does not wander.
- **Great Wolf:** it can break wall and Gate sections; villagers within 4 tiles lose
  mood while it is near (desires.gd reads a "wolf near" flag; mood only, no direct
  output penalty).
- **Mythic:** **Bound Fury** — while within 8 tiles of its Chain Post it has +25% HP
  and bite, and its wall damage doubles. Unchained, it ignores 20% of Follow/Hunt
  orders for 5 s.
- **Cost:** it must be near the Chain Post to get the capstone; the fear aura makes
  the town unhappier the more it is used; and a Fenrir wolf cannot be sent into a
  dungeon at all (it will not leave the chain building's map).

### Night

The game has no day/night cycle today. This plan needs a light one: a 180 s clock
(105 s day, 75 s night) that only changes a colour tint, the wolf's bonuses and a
small moon/sun glyph next to the clock. Villagers, raids, production and saves are
unchanged by night. If Jamie does not want a clock at all, the fallback is "night =
while a raid is active", which keeps the Hati fantasy but makes it rarer. This is
open question 1.

## 6. Integration map

| File | What it would do |
|---|---|
| `scripts/wolf.gd` (new) | The pet: state machine (wander / follow / hunt / home / stay), hunger, growth, temper, Praise/Scold, the two capstones. RefCounted like `armies.gd`. |
| `scripts/wolf_view.gd` (new) | Its sprite, HP and hunger bars, mood glyph, selection foot, the small "what it is doing" line. Drawn above soldiers, below flags. |
| `scripts/army.gd` | The wolf as one unit with `kind: "wolf"` so it uses the existing walking, pathing, attack and death code. New hooks: `can_attack_wall(kind)`, the fear aura query, and keeping the wolf out of army flags and box/flag selection. |
| `scripts/jobs.gd` | Read-only: the wolf's fear aura asks which job groups have members within 4 tiles; no new jobs. |
| `scripts/desires.gd` | A "the wolf frightens us" want on the safety group while a Fenrir wolf is near; mood only. |
| `scripts/raids.gd` | Raiders may target the wolf when it is closer than a soldier; the wolf counts as a defender for a raid's "fight" check. No new raid types. |
| `scripts/caves.gd` / `scripts/dungeons.gd` | Stage 7 only: a Hati wolf may enter a cleared cave with an army; it is one extra unit, not a flag. Fenrir cannot. |
| `scripts/research.gd` | One Tier 1 tech, Beast Lore, gating the Wolf Den; no other tech changes. |
| `scripts/save_game.gd` | New `"wolf"` block (stage, hunger, temper, name, alive, respawn timer, home/chain building id). **Version 14 -> 15**; a v14 save loads with no wolf (the Den can be built later). |
| `scripts/town.gd` | Builds the wolf after the Den, wires its signals, saves/loads the block, gives it the town army node. |
| `scripts/main.gd` | Wolf selection, the paw button, Praise/Scold, the Howl order, status lines. |
| `scripts/grid_view.gd` | Click-select the wolf; right-click orders while it is selected; never let it start a flag drag. |
| `scripts/hud.gd` / `scripts/phone_deck.gd` / `scripts/phone_layout.gd` / `scripts/touch_input.gd` | One paw button and a compact wolf line; the deck must still fit 256 px wide in portrait. |
| `data/units.json` | `"wolf"` unit: HP, damage, speed, aggro, sprite, no cost (the wolf is not trained). |
| `data/buildings.json` | `wolf_den` (2x2) and `chain_post` (1x1), with unlock rules. |
| `data/techs.json` | `beast_lore`, Tier 1. |
| `data/wolf.json` (new) | Stages, thresholds, hunger rates, temper shifts, capstone numbers: all the table above in one data file, so tuning needs no code. |
| `data/desires.json` | The "wolf frightens us" want. |
| `tools/make_sprites.py` | Pup / Hunter / Great Wolf / Mythic sprites (16x16 and 24x24), Den, Chain Post, paw icon, Howl ring, moon glyph. Palette only. |

Save bump: **15**. A v14 save has no `"wolf"` key and loads with `wolf = null`;
the Den is a normal building and can be built afterwards. The three version pins in
`test_save_v6/v7/v8` and the pin in `test_armies` move to 15.

## 7. Implementation stages (riskiest first)

1. **Wolf as a unit that walks, fights and eats.** Put a `"wolf"` unit in
   `data/units.json`, spawn it by hand, let it use `army.gd`'s pathing and combat, and
   charge its food. *Check:* a spawned wolf walks to a raider, kills it, and the food
   stock drops by the hunger rate over 60 simulated seconds.
2. **Selection and orders without breaking flag-only armies.** Click-select, paw
   button, four orders, and no interference with flags or box selection. *Check:*
   `test_army`, `test_army_flags` and `test_touch` stay green; clicking the wolf
   selects only it.
3. **Growth, hunger and the Den.** Data-driven stages, auto-eat, refusal at 100%,
   respawn. *Check:* a 30-minute headless sim prints Pup -> Hunter -> Great Wolf with
   the exact times and feed totals.
4. **Temper, Praise and Scold.** The hidden axis and the two buttons. *Check:* three
   praised night hunts move it 9 toward Hati; three scolds after wall breaks move it
   back; Mythic locks at the right sign.
5. **Night clock and the Hati path.** The 180 s clock, night tint, night speed,
   night sight, Howl. *Check:* at night the wolf moves 30% faster and Howl adds +2
   damage to an army for 20 s.
6. **Chain Post and the Fenrir path.** Leash, wall breaking, fear aura, Bound Fury.
   *Check:* a wall section loses HP to the wolf; a villager within 4 tiles loses
   mood; beyond the chain radius the wolf stops.
7. **Caves/dungeons and saves.** Hati wolf as one extra unit in a cleared cave; the
   `"wolf"` save block. *Check:* save -> load keeps stage, hunger, temper and home;
   a v14 save loads with no wolf.
8. **Art, HUD and phone polish.** Sprites, paw button, wolf line, portrait layout,
   balance sims. *Check:* a portrait screenshot shows the wolf, its bars and the paw
   button inside 256 px, and every suite is green.

## 8. Tests and sims to add

New suites:

- `tests/test_wolf_unit.gd`: spawn, walk, bite, kill, death and respawn; no flag or
  soldier selection picks it up.
- `tests/test_wolf_growth.gd`: time and feed thresholds, stage stats, auto-eat,
  refusal at 100% hunger, no death by hunger.
- `tests/test_wolf_temper.gd`: every row of the temper table, Praise/Scold, the
  Mythic lock and the "watches the moon / strains at the chain" lines.
- `tests/test_wolf_hati.gd`: night clock, night speed, night sight, Howl's buff and
  cooldown, raider hunt radius.
- `tests/test_wolf_fenrir.gd`: leash radius, wall/gate damage, fear aura mood, Bound
  Fury, the 20% disobey.
- `tests/test_wolf_save.gd`: v15 round trip, a v14 save with no wolf, a save with a
  dead wolf and its respawn timer.

Sims:

- `wolf_sim`: 30 minutes of a standard opening with the wolf on, printing stage
  times, food spent, raiders killed and villager mood; a second run with the wolf
  off for comparison.
- `balance_sim`: add the wolf's food cost and raid kills to the existing table so
  "army of 6 ready" does not silently drift.

Existing suites that would need porting: `test_army` and `test_army_flags` (selection
must ignore one more unit), `test_touch` and `test_phone_*` (one more corner
button), `test_save_v6/v7/v8` and `test_armies` (version 15), `test_raids` (a wolf
can be a raid target/defender), `test_desires` and `test_jobs` (the fear want),
`test_research` and `test_shop` (Beast Lore and the Den unlock), `test_caves` and
`test_dungeon` (stage 7 only).

## 9. Open questions for Jamie

1. **Day/night clock?** My answer: yes, but cosmetic only: 180 s, a tint change and
   the wolf's night bonuses; villagers, raids and production ignore it. The fallback
   is "night = a raid is active", which is less work but much rarer.
2. **One wolf or a pack?** My answer: one. A pack stops being a pet and becomes
   another army, and four wolves at 16 px are unreadable on a 256 px screen.
3. **Can the wolf die?** My answer: yes, but it respawns at the Den after 2 minutes
   for 50 Food and one stage lower, so a lost fight costs a little growth, never the
   pet.
4. **Does it take population?** My answer: no. It eats Food instead; a House slot
   would make the wolf compete with villagers and armies in a way the fantasy does
   not need.
5. **Wolf in dungeons?** My answer: not in the first release. A Hati wolf following
   an army into a cleared cave is stage 7; Fenrir never goes down.
6. **Does Fenrir's fear cut work output?** My answer: no, mood only (the existing
   desire system). Cutting output as well would make the Fenrir path a punishment
   rather than a choice.
