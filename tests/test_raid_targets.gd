extends "res://tests/test_base.gd"
## Raid targeting (Jamie, 2026-12-14): cave raiders and hostile-settlement
## parties follow ONE rule: the nearest destructible PLAYER building to where
## they enter (cave mouth / spawn tile), walls, stone walls and gates excluded,
## the Keep just another building; when it falls, the next nearest. Raiders
## never attack neutral camps or enemy settlements (their buildings or their
## units), and those never attack raiders.
##   godot --headless --path . -s res://tests/test_raid_targets.gd

const PATH := "user://test_raid_targets.cfg"
const CampsScript := preload("res://scripts/camps.gd")
const TILE := 16


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_cave_mouth_rule()
	await _test_next_nearest_after_fall()
	await _test_party_spawn_rule()
	await _test_camps_left_alone()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("raid target tests")


## Fresh game: Keep, plenty of resources, Mossy Hollow cleared; no frame
## processing (the test drives every tick itself).
func prep() -> Node:
	var main: Node = await new_main()
	main.territory.bonus = 120.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 5000)
	main.economy.base_population = 200
	place(main, "keep", Vector2i(22, 36))
	clear_cave(main, "hollow")
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	return main


func place(main: Node, type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## Place a 1x1 piece straight on the model (a wall, gate or camp piece).
func place_raw(main: Node, type: String, at: Vector2i) -> int:
	return main.model.place(type, at, Vector2i.ONE)


## Free tile near `centre` (spiral out) that is not `skip`.
func free_tile_near(main: Node, centre: Vector2i, skip: Array = [], size := Vector2i(1, 1)) -> Vector2i:
	for r in range(1, 16):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var c := centre + Vector2i(dx, dy)
				if c in skip:
					continue
				if main.model.can_place(c, size) and main.model.terrain_at(c) == "":
					return c
	return Vector2i(-1, -1)


func sim(main: Node, seconds: float, dt := 0.1) -> void:
	var n := int(round(seconds / dt))
	for i in n:
		main.raids.tick(dt)
		main.army.step(dt)
		main.building_hp.tick(dt)


## Independent test-side copy of the rule: nearest destructible non-wall,
## non-camp player building centre to `from` (tile), lowest id on a tie.
func expected_target(main: Node, from: Vector2i) -> int:
	var origin := Vector2(from) + Vector2(0.5, 0.5)
	var all: Dictionary = main.model.get_all_buildings()
	var ids := all.keys()
	ids.sort()
	var best := GridModel.NO_BUILDING
	var best_d := INF
	for id in ids:
		if not main.building_hp.has_hp(id):
			continue
		var info: Dictionary = all[id]
		if main.catalog.get_type(str(info.type)).get("wall", false):
			continue
		var is_camp := false
		if main.town.camps != null:
			for cell in main.model.footprint(info.origin, info.size):
				if not main.town.camps.camp_of_cell(cell).is_empty():
					is_camp = true
					break
		if is_camp:
			continue
		var d := (Vector2(info.origin) + Vector2(info.size) / 2.0).distance_to(origin)
		if d < best_d:
			best_d = d
			best = int(id)
	return best


func _test_cave_mouth_rule() -> void:
	var main: Node = await prep()
	var cave: Dictionary = main.caves.get_cave("hollow")
	var mouth: Vector2i = main.dungeons.mouth_of(cave)
	var keep: int = main.territory.keep_id()
	# Walls, a stone wall and a gate right next to the cave mouth are never targets.
	var used: Array = []
	var walls: Array = []
	for type in ["wall", "stone_wall", "gate"]:
		var cell := free_tile_near(main, mouth, used)
		used.append(cell)
		walls.append(place_raw(main, type, cell))
	check(walls.all(func(id): return id != GridModel.NO_BUILDING and main.building_hp.has_hp(id)),
		"a wall, a stone wall and a gate stand by the cave mouth")
	check(main.raids.pick_target(cave) == keep, "only the Keep and walls: the Keep is the target")
	# A house nearer the mouth than the Keep wins over the Keep.
	var near_cell := free_tile_near(main, mouth, used, Vector2i(2, 2))
	check(main.economy.try_place(main.catalog.get_type("house"), near_cell) == "", "house by the mouth")
	used.append(near_cell)
	var house: int = main.model.building_at(near_cell)
	check(main.raids.pick_target(cave) == house, "the nearest building to the mouth, Keep included")
	check(main.raids.pick_target(cave) == expected_target(main, mouth), "matches the nearest-not-wall rule")
	# A second house further away does not steal the pick; when the nearest falls the next is picked.
	var far_cell := free_tile_near(main, mouth + Vector2i(6, 10), used, Vector2i(2, 2))
	check(main.economy.try_place(main.catalog.get_type("house"), far_cell) == "", "second house")
	used.append(far_cell)
	var house2: int = main.model.building_at(far_cell)
	check(house2 != house and main.raids.pick_target(cave) == house, "still the nearest house")
	check(main.building_hp.damage(house, 999) and main.model.get_building(house).is_empty(),
		"the nearest house falls")
	check(main.raids.pick_target(cave) == expected_target(main, mouth), "after the fall: the next nearest")
	check(main.raids.pick_target(cave) == house2, "the second house is the new nearest")
	check(not walls.has(main.raids.pick_target(cave)), "never a wall, stone wall or gate")
	# Walls in the way of the pick are still ignored.
	var w2 := free_tile_near(main, house2_cell(main, house2), used)
	if w2.x >= 0:
		place_raw(main, "stone_wall", w2)
	check(not walls.has(main.raids.pick_target(cave)), "still not a wall with walls crowding the house")
	# A house further from the mouth than the Keep never beats the Keep.
	main.queue_free()
	await frames(2)
	var m2: Node = await prep()
	var keep2: int = m2.territory.keep_id()
	var keep_c := Vector2(m2.model.get_building(keep2).origin) + Vector2(m2.model.get_building(keep2).size) / 2.0
	var mouth2: Vector2i = m2.dungeons.mouth_of(m2.caves.get_cave("hollow"))
	var far_cell2 := Vector2i(-1, -1)
	var all: Dictionary = m2.model.get_all_buildings()
	for y in range(40, 60):
		for x in range(4, 44):
			var c := Vector2i(x, y)
			if not m2.model.can_place(c, Vector2i(2, 2)) or m2.model.terrain_at(c) != "":
				continue
			if (Vector2(c) + Vector2.ONE).distance_to(Vector2(mouth2) + Vector2(0.5, 0.5)) > keep_c.distance_to(Vector2(mouth2) + Vector2(0.5, 0.5)) + 4.0 \
					and m2.economy.check_place(m2.catalog.get_type("house"), c) == "":
				far_cell2 = c
				break
		if far_cell2.x >= 0:
			break
	if far_cell2.x >= 0:
		check(m2.economy.try_place(m2.catalog.get_type("house"), far_cell2) == "", "house far behind the Keep")
		check(m2.raids.pick_target(m2.caves.get_cave("hollow")) == keep2,
			"the Keep is hit like any building when it is the nearest")
	else:
		print("  note: no free far spot on this map; Keep-nearest check (still-keep only) %s" % str(all.size()))
		check(m2.raids.pick_target(m2.caves.get_cave("hollow")) == keep2, "the Keep alone is the target")
	m2.queue_free()
	await frames(2)


func house2_cell(main: Node, id: int) -> Vector2i:
	var info: Dictionary = main.model.get_building(id)
	return Vector2i(info.origin) if not info.is_empty() else Vector2i.ZERO


func _test_next_nearest_after_fall() -> void:
	var main: Node = await prep()
	var cave: Dictionary = main.caves.get_cave("hollow")
	var mouth: Vector2i = main.dungeons.mouth_of(cave)
	var used: Array = []
	var near_cell := free_tile_near(main, mouth, used, Vector2i(2, 2))
	used.append(near_cell)
	var far_cell := free_tile_near(main, mouth + Vector2i(0, 12), used, Vector2i(2, 2))
	used.append(far_cell)
	check(main.economy.try_place(main.catalog.get_type("house"), near_cell) == "", "first house")
	var h1: int = main.model.building_at(near_cell)
	check(main.economy.try_place(main.catalog.get_type("house"), far_cell) == "", "second house")
	var h2: int = main.model.building_at(far_cell)
	check(main.raids.pick_target(cave) == h1 and main.raids.pick_target(cave) != h2, "h1 is nearest")
	# A failed run sends 3 cave raiders.
	var u: Dictionary = main.army.spawn("melee", mouth + Vector2i(0, 1), {"party": 78})
	main.dungeons._go_down(u, cave)
	var w: Node2D = main.dungeons.worlds["hollow"]
	w.army.kill(w.army.get_unit(u.uid))
	main.raids.tick(main.raids.delay + 0.1)
	var rs: Array = main.raids.raiders()
	check(rs.size() == 3 and rs.all(func(r): return int(r.raid) == h1), "raiders climb out for the nearest house")
	var saw_switch := false
	var t := 0.0
	while not main.model.get_building(h1).is_empty() and t < 180.0:
		sim(main, 0.2)
		t += 0.2
	check(main.model.get_building(h1).is_empty(), "h1 falls (%.1f s)" % t)
	sim(main, 0.5)
	rs = main.raids.raiders()
	check(not rs.is_empty() and rs.all(func(r): return int(r.raid) == h2), "when it falls they go for the next nearest (h2)")
	var t2 := 0.0
	while not main.model.get_building(h2).is_empty() and t2 < 180.0:
		sim(main, 0.2)
		t2 += 0.2
	check(main.model.get_building(h2).is_empty(), "h2 falls too (%.1f s)" % t2)
	sim(main, 0.5)
	var keep: int = main.territory.keep_id()
	rs = main.raids.raiders()
	check(not rs.is_empty() and rs.all(func(r): return int(r.raid) == keep), "only the Keep left: they go for the Keep")
	main.building_hp.damage(keep, 9999)
	check(main.model.get_building(keep).is_empty(), "the Keep falls")
	var t3 := 0.0
	while not main.raids.raiders().is_empty() and t3 < 120.0:
		sim(main, 0.5)
		t3 += 0.5
	check(main.raids.raiders().is_empty(), "with nothing left to hit they walk back into the cave")
	main.queue_free()
	await frames(2)


func _test_party_spawn_rule() -> void:
	var main: Node = await prep()
	var source: Dictionary = main.caves.raid_source
	var keep: int = main.territory.keep_id()
	var keep_c := Vector2(main.model.get_building(keep).origin) + Vector2(main.model.get_building(keep).size) / 2.0
	# A house nearer to the northern cave than the Keep is: the party must pick it.
	var near_cell := Vector2i(-1, -1)
	for y in range(8, 34):
		for x in range(4, 44):
			var c := Vector2i(x, y)
			if not main.model.can_place(c, Vector2i(2, 2)) or main.model.terrain_at(c) != "":
				continue
			if (Vector2(c) + Vector2.ONE).distance_to(Vector2(source.tile)) < keep_c.distance_to(Vector2(source.tile)) - 6.0 \
					and main.economy.check_place(main.catalog.get_type("house"), c) == "":
				near_cell = c
				break
		if near_cell.x >= 0:
			break
	check(near_cell.x >= 0 and main.economy.try_place(main.catalog.get_type("house"), near_cell) == "", "house nearer the clan cave than the Keep")
	var house: int = main.model.building_at(near_cell)
	# Walls near the northern cave mouth are not targets for the party either.
	place_raw(main, "wall", free_tile_near(main, source.tile))
	check(main.raids.send_faction_party(), "the clan sends its party")
	var party: Array = main.raids.raiders().filter(func(u): return str(u.raid_cave) == str(source.id))
	check(not party.is_empty(), "party is on the map")
	var rule_ok := true
	for r in party:
		var spawn_tile: Vector2i = Vector2i(r.raid_home)
		var want: int = expected_target(main, spawn_tile)
		if int(r.raid) != want:
			rule_ok = false
			var got: Dictionary = main.model.get_building(int(r.raid))
			var exp: Dictionary = main.model.get_building(want)
			print("  party raider at %s: raid %d (%s at %s), expected %d (%s at %s)" % [spawn_tile,
				int(r.raid), got.get("type", "?"), got.get("origin", "?"),
				want, exp.get("type", "?"), exp.get("origin", "?")])
		if r.has("raid_camp"):
			rule_ok = false
	check(rule_ok, "each party raider goes for the nearest non-wall building from its spawn tile")
	check(house != keep and party.all(func(r): return int(r.raid) == house),
		"the nearer house is the party's pick, not the Keep (%d party)" % party.size())
	main.queue_free()
	await frames(2)


func _test_camps_left_alone() -> void:
	var main: Node = await prep()
	place(main, "house", Vector2i(18, 20))
	var village_data = JSON.parse_string(FileAccess.get_file_as_string("res://data/village.json"))
	var camp_cfg: Dictionary = Dictionary(village_data.camps).duplicate(true)
	camp_cfg.melee = 2
	camp_cfg.ranged = 0
	var camps: Node2D = CampsScript.new()
	main.add_child(camps)
	main.town.camps = camps
	camps.setup(main.town, camp_cfg, true, false)
	var origin := Vector2i(8, 10)
	var c := {"id": "neutral_raid_test", "name": "Ferncross", "origin": origin,
		"center": Vector2(origin) + Vector2.ONE, "hostile": false, "won": false,
		"lost": false, "calm": 0.0, "paid": {}}
	camps._add_camp(c, true)
	camps._sync()
	# Let the camp build its first pieces (walls, then supply) on its own land.
	var built := 0
	for i in 12:
		if camps._build_next(c):
			built += 1
	check(built >= 2, "the camp built pieces (%d)" % built)
	var pieces: Array = c.built.duplicate(true)
	var cave: Dictionary = main.caves.get_cave("hollow")
	var mouth: Vector2i = main.dungeons.mouth_of(cave)
	# Even from right beside the camp, a raider picks a player building, never a camp piece.
	var pick: int = main.raids.pick_target_from_tile(Vector2i(c.center))
	check(pick != GridModel.NO_BUILDING and pick != main.model.building_at(Vector2i(pieces[0].cell)),
		"the pick from the camp is a player building, not a camp wall")
	var piece_nearer := false
	for p in pieces:
		var pid: int = main.model.building_at(Vector2i(p.cell))
		var info: Dictionary = main.model.get_building(pid)
		var home: Dictionary = main.model.get_building(pick)
		if _dist(info, Vector2i(c.center)) < _dist(home, Vector2i(c.center)):
			piece_nearer = true
	if piece_nearer:
		check(main.catalog.get_type(str(main.model.get_building(pick).type)).get("wall", false) == false,
			"a camp piece nearer than the player building is still skipped")
	# Simulate a real raid from Mossy Hollow: the camp stays untouched and whole.
	var u: Dictionary = main.army.spawn("melee", mouth + Vector2i(0, 1), {"party": 79})
	main.dungeons._go_down(u, cave)
	var w: Node2D = main.dungeons.worlds["hollow"]
	w.army.kill(w.army.get_unit(u.uid))
	main.raids.tick(main.raids.delay + 0.1)
	var rs: Array = main.raids.raiders()
	check(rs.size() == 3 and rs.all(func(r): return int(r.raid) != -1 and not r.has("raid_camp")),
		"raiders climb out heading for a player building")
	var guards: Array = camps.guards(c)
	var hp0: Array = guards.map(func(g): return g.hp)
	var piece_ids: Array = pieces.map(func(p): return main.model.building_at(Vector2i(p.cell)))
	sim(main, 45.0)
	check(not c.won and not c.get("lost", false), "the camp is still neutral after the raid")
	var standing := 0
	var hp_ok := true
	for i in pieces.size():
		var pid: int = piece_ids[i]
		if main.model.get_building(pid).is_empty():
			continue
		standing += 1
		var max_hp: int = main.building_hp.max_of_building(pid)
		if main.building_hp.hp_of(pid) < max_hp:
			hp_ok = false
	check(standing == pieces.size() and hp_ok,
		"no camp piece was hit by the raid (%d of %d standing, untouched %s)" % [standing, pieces.size(), hp_ok])
	check(guards.all(func(g): return main.army.is_alive(g.uid)), "no camp guard died")
	var guard_hp_ok := true
	for i in guards.size():
		if guards[i].hp < int(hp0[i]):
			guard_hp_ok = false
	check(guard_hp_ok, "no camp guard was hurt by raiders")
	# A raider standing right next to a guard: calm or hostile camp, nobody attacks it.
	var raider: Dictionary = rs[0] if main.army.is_alive(rs[0].uid) else main.raids.raiders()[0]
	var g0: Dictionary = guards[0]
	raider.pos = g0.pos + Vector2(TILE, 0)
	raider.path.clear()
	raider.order = "raid"
	c.hostile = false
	var rhp: int = raider.hp
	var g_hp: int = g0.hp
	for i in 20:
		main.army.step(0.1)
	check(not guards_attack(guards, raider.uid), "a calm camp guard does not pick the raider")
	check(raider.hp == rhp and g0.hp == g_hp, "raider and guard unharmed beside a calm camp")
	c.hostile = true
	for i in 20:
		main.army.step(0.1)
	check(not guards_attack(guards, raider.uid), "a hostile camp guard still does not pick a raider")
	check(raider.hp == rhp, "raider unharmed beside a hostile camp")
	c.hostile = false
	# The camp still overruns when its last guard falls to an enemy (rule kept).
	var who: Dictionary = main.army.spawn("orc", Vector2i(c.center) + Vector2i(camps.ring() + 6, 0))
	for g in camps.guards(c).duplicate():
		main.army.damage(g, 999, who)
	var guard_n := 0
	while not camps.guards(c).is_empty() and guard_n < 20:
		for g in camps.guards(c).duplicate():
			main.army.damage(g, 999, who)
		guard_n += 1
	check(c.get("lost", false) and not c.won, "an enemy beating the last guard still overruns the camp")
	main.queue_free()
	await frames(2)


func guards_attack(guards: Array, uid: int) -> bool:
	for g in guards:
		if g.order == "attack" and int(g.target) == uid:
			return true
	return false


func _dist(info: Dictionary, tile: Vector2i) -> float:
	return (Vector2(info.origin) + Vector2(info.size) / 2.0).distance_to(Vector2(tile) + Vector2(0.5, 0.5))
