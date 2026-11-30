extends "res://tests/test_base.gd"
## Settlements (settlements chat): clearing every cave of the newest city
## unlocks the next map; C asks, C again founds it; an Outpost instead of the
## Keep; one shared stockpile and storage cap; every city keeps running;
## enemies x1.2 / x1.4; techs reach every city; an Outpost falling is not the
## end; save version 3; the HUD city button.
##   godot --headless --path . -s res://tests/test_settlements.gd

const PATH := "user://test_settlements.cfg"
const ArmyScript := preload("res://scripts/army.gd")
const OUTPOST_AT := Vector2i(23, 19)   ## Whispering Woods start tile (24, 20) - (1, 1)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_data()
	var main: Node = await _test_unlock_and_found()
	_test_outpost_and_stock(main)
	_test_switch_and_background(main)
	_test_scaling_and_research(main)
	await _test_save(main)
	_test_outpost_fall(main)
	_test_chain(main)
	main.free()
	await _test_last_map()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("settlement tests")


func place(main: Node, type: String, at: Vector2i) -> String:
	return main.economy.try_place(main.catalog.get_type(type), at)


## Fresh game on Meadow with the Keep placed and the frame-driven systems off
## (the test drives what it needs).
func prep() -> Node:
	var main: Node = await new_main()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.add(r, 90)
	check(place(main, "keep", Vector2i(22, 18)) == "", "Keep placed at home")
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	return main


func status(main: Node) -> String:
	return main.toolbar._status.text


func _test_data() -> void:
	var main: Node = await new_main()
	var o: Dictionary = main.catalog.get_type("outpost")
	check(o.get("size") == Vector2i(2, 2) and o.get("keep") and o.get("outpost") and int(o.get("influence")) == 6
		and int(o.get("hp")) == 100 and int(o.get("storage")) == 50 and o.cost.is_empty(), "Outpost: 2x2 free keep, influence 6, HP 100, +50 storage")
	check(not main.catalog.types.any(func(t): return t.id == "outpost"), "Outpost is not one of the start buttons (catalog.types)")
	check(not main.toolbar.type_ids().has("outpost"), "a fresh game has no Outpost button")
	var s: Node = main.settlements
	check(s.map_for(1) == "whispering_woods" and s.map_for(2) == "frostmere", "Settlement 1 = Whispering Woods, 2 = Frostmere")
	check(s.map_for(19) == "dustbowl_canyons" and s.map_for(20) == "", "the chain stops after the last map")
	check(is_equal_approx(s.enemy_mult(0), 1.0) and is_equal_approx(s.enemy_mult(1), 1.2) and is_equal_approx(s.enemy_mult(2), 1.4),
		"enemies x1.0 / x1.2 / x1.4")
	check(not main.hud.city_button.get_meta("row").visible, "city button hidden at the start")
	check(main.towns.size() == 1 and main.town == main.towns[0] and main.army == main.towns[0].army, "one city, main's aliases point at it")
	check(main.towns[0].view.ui_blockers.has(main.hud.city_button), "the city button blocks map clicks")
	main.free()


func _test_unlock_and_found() -> Node:
	var main: Node = await prep()
	var ids: Array = main.caves.caves.map(func(c): return c.id)
	check(ids.size() == 3, "Meadow has 3 caves")
	for i in 2:
		clear_cave(main, ids[i])
	check(main.settlements.unlocked == 0, "2 of 3 caves cleared: nothing unlocked")
	key(KEY_C)
	await frames(1)
	check(main.towns.size() == 1 and status(main).begins_with("No settlement yet: clear every cave (2/3)"), "C before the unlock says what is missing")
	clear_cave(main, ids[2])
	check(main.settlements.unlocked == 1, "the last cave unlocks Settlement 1")
	check(status(main) == "All caves cleared! Settle Whispering Woods: press C", "unlock message: %s" % status(main))
	var row: Control = main.hud.city_button.get_meta("row")
	check(row.visible and main.hud.city_button.text == "1/1+", "city button shows: %s" % main.hud.city_button.text)
	key(KEY_C)
	await frames(1)
	check(main.towns.size() == 1 and status(main) == "Found a settlement on Whispering Woods? Press C again", "first C asks")
	check(main.hud.city_button.text == "Settle?", "button asks too")
	key(KEY_C)
	await frames(1)
	check(main.towns.size() == 2 and main.town == main.towns[1], "second C founds it and shows it")
	main.set_process(false)
	var t = main.towns[1]
	t.caves.set_process(false)
	t.army.animate = false
	check(main.map_id == "meadow" and t.map_id == "whispering_woods" and main.model == t.model, "home map stays, new city on Whispering Woods")
	check(main.view.terrain.biome == "forest" and t.caves.caves.size() == 3, "forest ground, its own 3 caves")
	check(main.towns[0].view.visible == false and t.view.visible and t.view.is_processing_unhandled_input()
		and not main.towns[0].view.is_processing_unhandled_input(), "only the city on screen draws and takes clicks")
	check(main.toolbar.type_ids().has("outpost"), "the Outpost button is added")
	var shown: Array = main.toolbar.shown_indices().map(func(i): return main.toolbar.type_ids()[i])
	check(shown == ["outpost"], "before the Outpost only its button shows: %s" % str(shown))
	check(main.toolbar.has_selection(), "the Outpost tool is picked")
	check(main.hud.city_button.text == "2/2", "city button: %s" % main.hud.city_button.text)
	return main


func _test_outpost_and_stock(main: Node) -> void:
	var home = main.towns[0]
	var t = main.towns[1]
	check(main.economy.check_place(main.catalog.get_type("keep"), OUTPOST_AT) == "Keep only at home", "no Keep in a Settlement")
	check(home.economy.check_place(main.catalog.get_type("outpost"), Vector2i(30, 18)) == "Outposts go in Settlements", "no Outpost at home")
	check(main.economy.check_place(main.catalog.get_type("house"), OUTPOST_AT) == "Place your Outpost first", "nothing before the Outpost")
	check(t.economy.resources == home.economy.resources, "one stockpile object for both cities")
	var cap0: float = t.economy.resources.caps.get("food", INF)
	var before: Dictionary = t.economy.resources.stock.duplicate()
	check(place(main, "outpost", OUTPOST_AT) == "", "Outpost placed")
	check(t.economy.resources.stock == before, "the Outpost is free")
	check(status(main).begins_with("Outpost built!"), "message: %s" % status(main))
	check(is_equal_approx(t.economy.resources.caps.food, cap0 + 50.0), "Outpost adds 50 to the realm cap (%s -> %s)" % [cap0, t.economy.resources.caps.food])
	check(main.toolbar.shown_indices().size() == main.catalog.types.size() - 1, "after the Outpost: every button but the keeps")
	var wood: float = home.economy.resources.stock.wood
	check(place(main, "storehouse", OUTPOST_AT + Vector2i(3, 0)) == "", "Storehouse built in the Settlement")
	check(is_equal_approx(home.economy.resources.stock.wood, wood - 10.0), "its Wood came out of the shared stock (home sees it)")
	check(is_equal_approx(home.economy.resources.caps.food, cap0 + 100.0), "and its storage counts for the whole realm")
	var home_pop: int = home.economy.population_capacity()
	check(home.economy.try_place(main.catalog.get_type("house"), Vector2i(18, 18)) == "", "a House at home")
	check(t.economy.population_capacity() == 2 and home.economy.population_capacity() == home_pop + 4, "population stays per city")


func _test_switch_and_background(main: Node) -> void:
	var home = main.towns[0]
	var t = main.towns[1]
	for r in ["food", "wood", "stone", "gold"]:
		home.economy.resources.caps.erase(r)
		home.economy.resources.add(r, 500)
	home.economy.base_population = 50
	t.economy.base_population = 50
	check(place(main, "barracks", OUTPOST_AT + Vector2i(0, 3)) == "", "Barracks in the Settlement")
	var bid: int = t.model.building_at(OUTPOST_AT + Vector2i(0, 3))
	check(t.barracks.enqueue(bid, "melee") == "", "a party queued there")
	var cam_here: Vector2i = main.camera.cam
	key(KEY_C)
	check(main.town == home and main.model == home.model and main.army == home.army, "C goes back home (aliases follow)")
	check(status(main) == "Green Meadow (home)", "switch message: %s" % status(main))
	check(home.view.visible and not t.view.visible, "home drawn, Settlement hidden")
	check(main.view.terrain.biome == "", "Meadow ground again")
	var left: float = t.barracks.queue_of(bid)[0].left
	main._process(2.0)
	check(is_equal_approx(t.barracks.queue_of(bid)[0].left, left - 2.0), "the Settlement's Barracks keeps training off screen")
	t.notify("Test news", 2.0)
	check(status(main) == "Whispering: Test news", "news from a city off screen is prefixed: %s" % status(main))
	check(t.impacts.silent and not home.impacts.silent, "a city off screen makes no sound")
	key(KEY_C)
	check(main.town == t and main.camera.cam == cam_here, "back in the Settlement, camera where it was")
	check(status(main) == "Whispering Woods: Settlement 1, enemies x1.2", "switch message: %s" % status(main))


func _test_scaling_and_research(main: Node) -> void:
	var home = main.towns[0]
	var t = main.towns[1]
	check(is_equal_approx(t.army.enemy_scale, 1.2) and is_equal_approx(home.army.enemy_scale, 1.0), "Settlement enemies x1.2, home x1.0")
	t.caves.tick(10.0)
	var foes: Array = t.army.enemies().filter(func(u): return u.has("cave"))
	check(not foes.is_empty() and foes.all(func(u): return u.max_hp == ArmyScript.scaled(int(u.base_hp), 1.2) and u.max_hp > int(u.base_hp)),
		"cave enemies there have x1.2 HP")
	main.set_difficulty(150)
	check(is_equal_approx(home.army.enemy_scale, 1.5) and is_equal_approx(t.army.enemy_scale, 1.8), "difficulty 150%: x1.5 home, x1.8 Settlement")
	main.set_difficulty(100)
	check(is_equal_approx(t.army.enemy_scale, 1.2), "back to x1.2")
	check(place(main, "research", OUTPOST_AT + Vector2i(3, 2)) == "", "Research built in the Settlement only")
	check(home.model.count_by_type("research") == 0 and main.research.has_building(), "research runs with it (home has none)")
	main.research.complete("masonry")
	main.research.complete("drill_yard")
	main.research.complete("longbows")
	check(is_equal_approx(home.building_hp.hp_mult, 1.25) and is_equal_approx(t.building_hp.hp_mult, 1.25), "Masonry reaches both cities")
	check(is_equal_approx(home.barracks.speed, 1.25) and is_equal_approx(t.barracks.speed, 1.25), "Drill Yard reaches both cities")
	check(t.army.range_bonus.has("ranged") and home.army.range_bonus.has("ranged"), "Longbows reaches both armies")


func _test_save(main: Node) -> void:
	var st: Dictionary = main.collect_state()
	check(st.map == "meadow" and st.settlements.size() == 1 and st.view_town == 1 and st.unlocked == 1, "save: home at the top, 1 Settlement, view 1")
	check(st.settlements[0].map == "whispering_woods" and not st.settlements[0].has("stock"), "the Settlement entry has its map, no stock of its own")
	var path := "user://test_settlements_save.json"
	check(SaveGame.write(path, st, 1.0) == "", "written")
	var r: Dictionary = SaveGame.read(path)
	check(r.ok and r.version == SaveGame.VERSION, "reads back as the current version")
	var nm: Node = await new_main()
	nm.apply_save(r.state)
	await frames(1)
	check(nm.towns.size() == 2 and nm.town == nm.towns[1] and nm.town.map_id == "whispering_woods", "load: 2 cities, the Settlement on screen")
	check(nm.towns[1].model.get_all_buildings().size() == main.towns[1].model.get_all_buildings().size(), "Settlement buildings back")
	check(nm.towns[0].model.get_all_buildings().size() == main.towns[0].model.get_all_buildings().size(), "home buildings back")
	check(nm.towns[1].economy.resources == nm.towns[0].economy.resources, "still one stockpile")
	check(is_equal_approx(nm.towns[1].army.enemy_scale, 1.2) and nm.settlements.unlocked == 1, "x1.2 and unlock state back")
	check(nm.toolbar.type_ids().has("outpost") and nm.towns[1].territory.has_keep(), "Outpost button and the placed Outpost back")
	nm.free()
	# Version 2 file: upgrades to one city.
	var old: Dictionary = st.duplicate(true)
	for k in ["settlements", "view_town", "unlocked"]:
		old.erase(k)
	var up: Dictionary = SaveGame._upgrade(old, 2)
	check(up.settlements == [] and up.view_town == 0 and SaveGame.check_state(up) == "", "a version 2 state upgrades to one city")
	var bad: Dictionary = st.duplicate(true)
	bad.settlements[0].army = {"units": 5}
	check(SaveGame.check_state(bad) != "", "a broken Settlement entry is refused")
	bad = st.duplicate(true)
	bad.settlements[0].map = "atlantis"
	check(SaveGame.check_state(bad) == "Save is for an unknown map", "a Settlement on an unknown map is refused")
	bad = st.duplicate(true)
	bad.view_town = 5
	check(SaveGame.check_state(bad) != "", "view_town out of range is refused")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_outpost_fall(main: Node) -> void:
	var t = main.towns[1]
	var oid: int = t.territory.keep_id()
	t.building_hp.damage(oid, 9999)
	check(not t.territory.has_keep() and main.towns.size() == 2, "the Outpost is gone, the Settlement stays")
	check(not main.menu.fallen and not main.get_tree().paused, "no 'Your Keep fell' page for an Outpost")
	check(status(main) == "Outpost fell! Place a new one", "message: %s" % status(main))
	var shown: Array = main.toolbar.shown_indices().map(func(i): return main.toolbar.type_ids()[i])
	check(shown == ["outpost"], "only the Outpost button until a new one stands")
	check(place(main, "outpost", OUTPOST_AT) == "", "a new free Outpost goes down")


func _test_chain(main: Node) -> void:
	var home = main.towns[0]
	var t = main.towns[1]
	check(not main.settlements.check_unlock(home), "home caves again: no second unlock")
	for c in t.caves.caves:
		var guard := 0
		while not c.cleared and guard < 20:
			for u in t.army.enemies().filter(func(x): return x.get("cave", "") == c.id):
				t.army.kill(u)
			t.caves.tick(10.0)
			guard += 1
	check(main.settlements.unlocked == 2 and main.settlements.map_name(2) == "Frostmere", "clearing the Settlement unlocks Frostmere")
	var t2 = main.found_settlement(false)
	check(t2 != null and main.towns.size() == 3 and main.town == t and is_equal_approx(t2.army.enemy_scale, 1.4),
		"Settlement 2 founded off screen, x1.4")
	main.show_town(2)
	check(main.town == t2 and main.hud.city_button.text == "3/3", "and shown: %s" % main.hud.city_button.text)
	var hud_bottom: float = main.hud.get_global_rect().end.y
	check(hud_bottom <= 256 - 48, "HUD with the city row fits above the toolbar (%d)" % hud_bottom)


## A game started on the last map never gets a Settlement.
func _test_last_map() -> void:
	MapCatalog.pending_new = "dustbowl_canyons"
	var main: Node = await new_main()
	check(main.map_id == "dustbowl_canyons" and main.settlements.map_for(1) == "", "last map: nothing to settle")
	main.free()
