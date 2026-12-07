extends "res://tests/test_base.gd"
## Northern faction raids, construction threats, neutral camp defense and
## persisted faction progression. Run:
##   godot --headless --path . -s res://tests/test_hostiles.gd

const CampsScript := preload("res://scripts/camps.gd")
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

	check(main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18)) == "", "Keep placed")
	var cave: Dictionary = main.caves.caves[0]
	var nearby: Dictionary = main.army.spawn("burrowling", Vector2i(30, 22), {"cave": cave.id, "home": Vector2i(30, 22)})
	var distant: Dictionary = main.army.spawn("burrowling", Vector2i(40, 30), {"cave": cave.id, "home": Vector2i(40, 30)})
	check(main.economy.try_place(main.catalog.get_type("storehouse"), Vector2i(29, 20)) == "",
		"a new building completes near one cave unit")
	var store_id: int = main.model.building_at(Vector2i(29, 20))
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
	main.queue_free()
	await frames(2)
	finish("hostile settlement tests")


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
	check(target.get("kind", "") == "camp" and target.get("id", "") == c.id,
		"the faction recognizes neutral camps as settlements it can attack")
	check(main.raids.send_faction_party(), "a later party is sent toward the neutral camp")
	var camp_raiders: Array = main.raids.raiders().filter(func(u): return str(u.get("raid_camp", "")) == c.id)
	check(camp_raiders.size() == 3, "the progressed party follows its camp target")
	for u in camp_raiders:
		main.army.remove_unit(u)
	var guard: Dictionary = guards[0]
	guard.hp = 1
	guard.cooldown = 50.0
	var near: Array[Vector2i] = main.army.free_tiles_near(main.army.tile_of(guard), 4, [guard.uid], null, 600, true)
	var raid_tile := near[0]
	var attacker: Dictionary = main.army.spawn("burrowling", raid_tile, {"raid": -1, "raid_camp": c.id,
		"raid_pos": Vector2i(c.center), "raid_home": raid_tile, "raid_state": "march", "raid_stuck": 0.0,
		"order": "raid"})
	for i in 100:
		main.army.step(0.1)
		if c.get("lost", false):
			break
	check(c.lost and not c.won and main.model.terrain_at(origin) == "",
		"raiders can defeat a neutral garrison without awarding its capture reward to the player")
	var saved_camps: Array = camps.save_state()
	camps.clear_all()
	camps.load_state(saved_camps)
	check(camps.get_camp(c.id).get("lost", false) and main.model.terrain_at(origin) == "",
		"an overrun neutral camp remains lost after load")
	if main.army.is_alive(attacker.uid):
		main.army.remove_unit(attacker)
