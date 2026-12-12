# The wolf: design and plan

Status: **first playable is stage 7 of `docs/ALIVE_PLAN.md`.** This file replaces the
first design (commit `ff19612`), which had growth stages, hunger, a temper axis,
praise and scold, a night clock and two paths. All of that is cut. What is left is
one wolf that decides for itself what to do. Every name, number, sprite and sound is
original to Corner Kingdoms.

## 1. The idea in four lines

1. Build a **Wolf Den** and one great wolf comes out of the wild to live there. There
   is only ever one.
2. Nobody gives it orders. It defends the town, hauls wood and stone when it is
   calm, and roams near its den when there is nothing to do.
3. It should feel legendary: bigger than any soldier, it arrives with a howl, and it
   has three attacks with a rhythm you can read: bite, sweep, stomp.
4. It is on the player's side and never harms the player's people or buildings.

## 2. Summoning

| Thing | Value |
|---|---|
| Building | **Wolf Den**, 2x2, 60 Wood + 40 Stone, 60 HP, impress 3, one per town (`unique`) |
| Unlock | none: it can be built once the Keep stands, like a House |
| Arrival | when the Den is finished the wolf runs in from the nearest map edge to the Den, then howls once |
| Death | the wolf returns from the wild after **90 s**, free; with no Den it does not return |
| Den destroyed or removed | the wolf leaves (walks off the map edge); a new Den calls it back |

How the wolf is summoned is Jamie's call (the brief: "default summon: the Wolf Den").
The Den is the default until he answers.

## 3. Free will

The wolf picks its own task every half second, in this order:

1. **Fight.** An enemy (side `enemy`: raiders, cave enemies that left their cave)
   within **7 tiles of the wolf** or **12 tiles of the Den**. It never starts a fight
   with a calm camp, and it gives up a chase more than **18 tiles** from the Den.
2. **Haul.** With no enemy near, it fetches **12** Wood or Stone per trip (a villager
   carries 6). Wood comes from a grown tree, stone from a rock tile, the nearest one
   within **14 tiles** of the Den. It works at the source for **4 s**, carries the load
   to the nearest Storehouse (the Keep if there is no Storehouse), and the stock gains
   it on arrival. It fetches whichever of the two the stock holds less of. It never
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
| HP | 90 (a Shieldman has 12, the Grave Warden 80) |
| Speed | 30 px/s (soldiers 24) |
| Sprite | 24 x 16, one and a half tiles long; its own HP bar above it, 16 px wide |
| Heals | like a soldier: out of combat it regains HP |
| Selection | it is never picked by a click, a box or a flag, and never counts as a soldier |

## 6. Code

| File | What it does |
|---|---|
| `scripts/wolf.gd` (new) | the brain: arrival, fight / haul / roam, sweep and stomp timers, respawn, leaving |
| `data/wolf.json` (new) | every number in sections 2 to 5 that is not a unit stat |
| `data/units.json` | the `wolf` unit: HP, bite, speed, sprite, bar size |
| `data/buildings.json` | the `wolf_den` building |
| `scripts/army.gd` | the wolf is a unit in `units` with `"wolf": true`: it uses the walking, pathing, HP bar, death and saving code. New: a stunned unit skips its turn; a unit may carry its own sweep reach, arc and damage; the wolf is left out of `soldiers()`, selection and flags; it calls the brain instead of the soldier logic |
| `scripts/town.gd` | builds the brain, steps it in `tick`, finds it again after a load |
| `tools/make_sprites.py` | the wolf frames and the Den, from the palette |
| `scripts/sfx.gd`, `tools/make_sfx.py` (or wherever sounds are made) | the howl |

**Saving.** The wolf is a unit, so `army.save_state` already saves it with its HP and
its place; its task, timers and load are plain fields on the unit and ride along. A
save made while the wolf is dead loads with the full 90 s wait. Old saves have no Den
and so no wolf. No new save block, so `SaveGame.VERSION` stays.

## 7. Checks

- `tests/test_wolf_unit.gd`: the Den brings exactly one wolf; it fights a raider in
  range and kills it; sweep only with 2+ foes in the arc, on its cooldown, with both
  signals; stomp damages and stuns every foe within 2 tiles; it never hurts a player
  unit or building; it hauls 12 to the stock and does not fell trees; it roams within
  5 tiles; it is never selected or counted as a soldier; death and the 90 s return;
  losing the Den sends it away; a save and load keeps one wolf, its HP and its place.
- `tests/wolf_sim.gd`: 30 minutes of a standard opening with a Den and raids; prints
  raiders killed, Wood and Stone delivered and wolf deaths, next to the same run
  without a Den.
- The army, flag, raid, save and touch suites stay green.

## 8. Order of work

1. Three original wolf looks on one sheet, sent to Jamie. The first is used until he
   picks; full animation waits for his pick.
2. The unit, the Den and the arrival; fight with the bite.
3. Sweep and stomp, stun, the howl.
4. Haul and roam.
5. Respawn, leaving, the save round trip, `wolf_sim`.

## 9. Open questions for Jamie

1. **Which look?** Three designs on one sheet.
2. **How is it summoned?** The Wolf Den is the default. Other ideas: a tech, or the
   first raid beaten.
