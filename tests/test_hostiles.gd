extends "res://tests/test_base.gd"
## Northern faction raids, construction threats, neutral camp defense and
## persisted faction progression. Run:
##   godot --headless --path . -s res://tests/test_hostiles.gd

const CampsScript := preload("res://scripts/camps.gd")
const BotsScript := preload("res://scripts/bots.gd")
const PATH := "user://test_hostiles.cfg"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 1000)

	var source: Dictionary = main.caves.raid_source
	check(not source.is_empty() and source.tile.y < 10 and main.model.terrain_at(source.tile) == "cave",
		"a separate northern cave is placed and blocked on the map")
	check(main.caves.caves.size() == main.map_data.caves.size(),
		"the raid source does not count as a cave to clear for settlement unlocks")

	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 36)) == "", "Keep placed")
	var cave: Dictionary = main.caves.caves[0]
	var nearby: Dictionary = main.army.spawn("burrowling", Vector2i(30, 40), {"cave": cave.id, "home": Vector2i(30, 40)})
	var distant: Dictionary = main.army.spawn("burrowling", Vector2i(40, 30), {"cave": cave.id, "home": Vector2i(40, 30)})
	check(main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(29, 38)) == "",
		"a new building completes near one cave unit")
	var store_id: int = main.model.building_at(Vector2i(29, 38))
	check(int(nearby.get("raid", 0)) == store_id and nearby.get("raid_from_cave", false),
		"a cave enemy inside eight tiles targets the newly completed building")
	check(not distant.has("raid") and main.toolbar._status.text.contains("Nearby hostiles"),
		"a distant cave stays idle and the player receives a threat warning")

	check(main.raids.send_faction_party(), "the northern hostile settlement sends a party")
	var keep_id: int = main.territory.keep_id()
	var party: Array = main.raids.raiders().filter(func(u): return not u.has("raid_from_cave"))
	check(party.size() == 2 and party.all(func(u): return int(u.raid) == keep_id and u.raid_cave == source.id),
		"the initial faction party emerges from the northern cave and targets the player settlement")
	var approach: Vector2i = main.army.building_approach_tile(party[0], main.model.get_building(keep_id))
	check(approach != main.army.NONE and not main.army.path_for(party[0], approach).is_empty(),
		"the faction party gets a valid navigation route to its target")

	main.raids.faction_state.next_in = 1000.0
	main.raids.tick(240.0)
	check(main.raids.faction_state.stage == 1 and main.raids._faction_party_size() == 3
		and main.raids._faction_interval() == 138.0,
		"raid parties and frequency grow one step after four minutes")
	var saved_raids: Dictionary = main.raids.save_state()
	main.raids.load_state(saved_raids)
	check(main.raids.faction_state.stage == 1 and main.raids.faction_state.sent == 1
		and is_equal_approx(main.raids.faction_state.next_in, 760.0),
		"faction state, raid progress and the next countdown survive save/load")
	var old_raids: Dictionary = saved_raids.duplicate(true)
	old_raids.erase("faction")
	main.raids.load_state(old_raids)
	check(main.raids.faction_state.stage == 0 and main.raids.faction_state.next_in == 300.0,
		"an older save starts the faction from its safe opening countdown")

	main.raids.faction_state.stage = 1
	await _test_neutral_camp(main)
	_test_built_walls(main)
	main.queue_free()
	await frames(2)
	finish("hostile settlement tests")


## Stage 4 (docs/SETTLEMENTS_PLAN.md): the walls a settlement raises make its
## clan send bigger parties — up to a data-driven cap — and a won camp's walls
## are the player's now, not the clan's.
func _test_built_walls(main: Node) -> void:
	var camps: Node2D = main.town.camps
	var c: Dictionary = camps.camps[0] if not camps.camps.is_empty() else {}
	check(not c.is_empty(), "a camp exists to count walls on")
	# _test_neutral_camp overran this camp on purpose (c.lost); stage 4 is about
	# a living settlement's walls, so stand it back up for these checks.
	c.lost = false
	check(not c.won and not c.lost, "the camp is a living one (not won, not overrun)")
	c.built.clear()
	check(camps.wall_count() == 0 and main.raids._built_bonus() == 0,
		"a camp with nothing built adds no raiders (%d walls, bonus %d)" % [camps.wall_count(), main.raids._built_bonus()])
	var before: int = main.raids._faction_party_size()
	for i in 3:
		c.built.append({"type": "wall", "cell": c.origin + Vector2i(2 + i, 0)})
	check(camps.wall_count() == 3, "three wall sections stand on the camp (%d)" % camps.wall_count())
	check(main.raids._faction_party_size() == before + 1,
		"three built walls put one more raider in the party (%d -> %d)" % [before, main.raids._faction_party_size()])
	c.built.append({"type": "farm", "cell": c.origin + Vector2i(0, 2)})
	check(camps.wall_count() == 3, "a farm is not a wall (%d)" % camps.wall_count())
	for i in 33:
		c.built.append({"type": "wall", "cell": c.origin + Vector2i(i % 6, 6 + i / 6)})
	check(camps.wall_count() == 36, "thirty-six wall sections (%d)" % camps.wall_count())
	var tune: Dictionary = main.raids._tune()
	var bonus_max := int(tune.get("built_bonus_max", 0))
	check(main.raids._built_bonus() == bonus_max and main.raids._faction_party_size() == before + bonus_max,
		"the wall bonus stops at its data cap (+%d, party %d -> %d)" % [bonus_max, before, main.raids._faction_party_size()])
	c.won = true
	check(camps.wall_count() == 0 and main.raids._built_bonus() == 0,
		"a won camp's walls are the player's, not the clan's (%d)" % camps.wall_count())
	c.won = false
	# An overrun camp (camps._overrun: the clan beat its garrison, hall and
	# guards gone) is no living settlement either, and nothing prunes its built
	# list any more, so its walls must stop feeding the clan too.
	c.lost = true
	check(camps.wall_count() == 0 and main.raids._built_bonus() == 0,
		"an overrun camp's walls feed no raiders (%d)" % camps.wall_count())
	c.lost = false
	c.built.clear()
	check(main.raids._faction_party_size() == before, "clearing the walls puts the party back (%d)" % main.raids._faction_party_size())
	var beg: Dictionary = BotsScript.tune(main.raids.hostile, "beginner")
	var exp: Dictionary = BotsScript.tune(main.raids.hostile, "expert")
	check(int(beg.get("built_bonus_per", 0)) == 6 and int(beg.get("built_bonus_max", 0)) == 1
		and int(exp.get("built_bonus_per", 0)) == 2 and int(exp.get("built_bonus_max", 0)) == 3,
		"the wall bonus is level data: beginner +%s per %s, expert +%s per %s" % [
			beg.get("built_bonus_max"), beg.get("built_bonus_per"),
			exp.get("built_bonus_max"), exp.get("built_bonus_per")])


func _test_neutral_camp(main: Node) -> void:
	var village_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/village.json"))
	var camp_cfg: Dictionary = Dictionary(village_data.camps).duplicate(true)
	camp_cfg.melee = 1
	camp_cfg.ranged = 0
	var camps: Node2D = CampsScript.new()
	main.add_child(camps)
	main.town.camps = camps
	camps.setup(main.town, camp_cfg, true, false)
	var origin := Vector2i(8, 10)
	var c := {"id": "neutral_test", "name": "Ferncross", "origin": origin,
		"center": Vector2(origin) + Vector2.ONE, "hostile": false, "won": false,
		"lost": false, "calm": 0.0, "paid": {}}
	camps._add_camp(c, true)
	camps._sync()
	var guards: Array = camps.guards(c)
	check(guards.size() == 1, "the existing neutral camp system supplies its own guard")
	main.raids.faction_state.source_tile = origin
	var target: Dictionary = main.raids.pick_faction_target()
	check(target.get("kind", "") == "building" and int(target.get("id", 0)) == main.territory.keep_id(),
		"the faction ignores the neutral camp and goes for the player's building (Jamie, 2026-12-14)")
	check(main.raids.send_faction_party(), "a later party is sent toward a player building")
	var camp_raiders: Array = main.raids.raiders().filter(func(u): return u.has("raid_camp"))
	check(camp_raiders.is_empty(), "no raider targets a neutral camp")
	var party: Array = main.raids.raiders().filter(func(u): return not u.get("raid_from_cave", false) \
		and str(u.raid_cave) == str(main.caves.raid_source.id) and int(u.raid) == main.territory.keep_id())
	check(not party.is_empty() and party.all(func(u): return int(u.raid) == main.territory.keep_id()),
		"the party follows the nearest player building (%d raiders)" % party.size())
	for u in party.duplicate():
		main.army.remove_unit(u)
	# A raider beside a neutral guard is left alone both ways: it does not hit
	# the head-count camp, and the guard does not attack it.
	var guard: Dictionary = guards[0]
	guard.hp = guard.max_hp
	guard.cooldown = 50.0
	var near: Array[Vector2i] = main.army.free_tiles_near(main.army.tile_of(guard), 4, [guard.uid], null, 600, true)
	var raid_tile := near[0]
	var attacker: Dictionary = main.army.spawn("burrowling", raid_tile, {"raid": main.territory.keep_id(),
		"raid_home": raid_tile, "raid_state": "march", "raid_stuck": 0.0, "order": "raid"})
	var attacker_hp: int = attacker.hp
	for i in 30:
		main.army.step(0.1)
	check(main.army.is_alive(guard.uid) and guard.hp == guard.max_hp,
		"a raider does not attack a neutral camp's guard (camp not overrun by raiders)")
	check(not c.get("lost", false) and not c.won, "the neutral camp is untouched by the raid")
	check(attacker.hp == attacker_hp and not (guard.order == "attack" and int(guard.target) == attacker.uid),
		"the neutral guard does not attack the raider")
	if main.army.is_alive(attacker.uid):
		main.army.remove_unit(attacker)
	# The overrun rule still holds for an enemy that really beats the garrison.
	var orc: Dictionary = main.army.spawn("orc", Vector2i(c.center) + Vector2i(8, 0))
	for g in camps.guards(c).duplicate():
		main.army.damage(g, 99999, orc)
	check(c.lost and not c.won and main.model.terrain_at(origin) == "",
		"an enemy beating the last guard still overruns a neutral camp without rewarding the player")
	var saved_camps: Array = camps.save_state()
	camps.clear_all()
	camps.load_state(saved_camps)
	check(camps.get_camp(c.id).get("lost", false) and main.model.terrain_at(origin) == "",
		"an overrun neutral camp remains lost after load")
	if main.army.is_alive(orc.uid):
		main.army.remove_unit(orc)
