extends "res://tests/test_base.gd"
## Village mode, part 4 (Villages chat): neutral camps. Seeded placement on
## all 20 maps, 3 + 3 guards patrolling the ring, no building on camp land,
## hostile when hit or entered, calm again later, joining you when beaten,
## difficulty scaling, and that nobody else attacks calm guards.
##   godot --headless --path . -s res://tests/test_neutral_camps.gd

const PATH := "user://test_neutral_camps.cfg"
const Village := preload("res://scripts/village.gd")
const TILE := 16

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	await _test_off()
	Village.forced = 1
	await _test_all_maps()
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.army.animate = false
	_test_guards()
	_test_patrol()
	_test_build_rules()
	_test_entry_and_calm()
	_test_hit()
	_test_scaling()
	_test_win()
	await _test_save_won()
	main.free()
	await _test_save_hostile_and_upgrade()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("neutral camp tests")


func camps() -> Node2D:
	return main.town.camps


func first() -> Dictionary:
	return camps().camps[0]


func run(seconds: float, dt := 0.1) -> void:
	var n := int(seconds / dt)
	for i in n:
		main.army.step(dt)
		camps().tick(dt)


func _test_off() -> void:
	var m: Node = await new_main()
	check(m.towns[0].camps == null and m.army.units.filter(func(u): return u.has("camp")).is_empty(),
		"old-suite game: no camps, no guards")
	check(m.territory.foreign.is_empty(), "old-suite game: no camp land")
	m.free()


func _test_all_maps() -> void:
	var counts := {}
	var rules_ok := true
	var same := true
	for id in MapCatalog.ids():
		MapCatalog.pending_new = id
		var m: Node = await new_main()
		var cs: Node2D = m.towns[0].camps
		counts[id] = cs.camps.size()
		var st: Array = m.map_data.get("start_camera_tile", [24, 20])
		var start := Vector2(int(st[0]), int(st[1])) + Vector2(0.5, 0.5)
		for c in cs.camps:
			if c.center.distance_to(start) < 14.0:
				rules_ok = false
				print("  %s: camp too close to the start" % id)
			for cave in m.caves.caves:
				if c.center.distance_to(cave.center) < cs.ring() + cave.leash_radius + 3.0:
					rules_ok = false
					print("  %s: camp too close to cave %s" % [id, cave.id])
			for cell in m.model.footprint(c.origin, Vector2i(2, 2)):
				if m.model.terrain_at(cell) != "camp":
					rules_ok = false
			if cs.guards(c).size() != 6:
				rules_ok = false
				print("  %s: %d guards" % [id, cs.guards(c).size()])
		var origins: Array = cs.camps.map(func(c): return c.origin)
		m.free()
		if id == "meadow" or id == "glacier_teeth":
			var m2: Node = await new_main_on(id)
			if m2.towns[0].camps.camps.map(func(c): return c.origin) != origins:
				same = false
			m2.free()
	print("  camps per map: ", counts)
	check(counts.values().all(func(n): return n >= 1 and n <= 2), "every one of the 20 maps gets 1-2 camps")
	check(rules_ok, "camps keep 14 tiles from the start and clear of caves; hall is camp terrain; 6 guards each")
	check(same, "the same map always gets the same camps (seeded)")


func new_main_on(id: String) -> Node:
	MapCatalog.pending_new = id
	return await new_main()


func _test_guards() -> void:
	var c := first()
	var g: Array = camps().guards(c)
	check(g.filter(func(u): return u.kind == "camp_melee").size() == 3 and g.filter(func(u): return u.kind == "camp_ranged").size() == 3,
		"3 melee + 3 ranged guards")
	check(g.all(func(u): return u.side == "neutral" and u.cave == "camp:" + c.id and not u.patrol.is_empty()),
		"guards are neutral, leashed to the camp and have a patrol")
	check(main.territory.foreign.size() == camps().camps.size(), "camp land is known to the territory")


func _test_patrol() -> void:
	var c := first()
	var g: Array = camps().guards(c)
	var wps := {}
	var walked_before: float = g.map(func(u): return u.walked).reduce(func(a, b): return a + b, 0.0)
	var inside := true
	for i in 300:
		main.army.step(0.1)
		camps().tick(0.1)
		for u in g:
			wps[[u.uid, u.wp]] = true
			if u.pos.distance_to(c.center * TILE) > (camps().ring() + 1.6) * TILE:
				inside = false
	var walked: float = g.map(func(u): return u.walked).reduce(func(a, b): return a + b, 0.0)
	check(walked - walked_before > 6 * 3 * TILE, "guards walk (patrol) when calm")
	check(wps.size() >= 6 * 3, "each guard moves on through several waypoints")
	check(inside, "they stay round their ring")
	check(not c.hostile, "the camp stays calm on its own")


func _test_build_rules() -> void:
	var c := first()
	main.territory.bonus = 99.0
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.add(r, 90)
	var house: Dictionary = main.catalog.get_type("house")
	var keep: Dictionary = main.catalog.get_type("keep")
	var near := Vector2i(c.center) + Vector2i(2, 2)
	check(main.territory.check(keep, Vector2i(c.center) + Vector2i(4, 4)) == "Too close to a camp", "no Keep next to a camp")
	check(main.economy.try_place(keep, Vector2i(23, 39)) == "", "Keep at the start is fine")
	var spot := Vector2i(-1, -1)
	for cell in camps().land_cells(c.center):
		if main.model.can_place(cell, Vector2i(2, 2)) and main.territory.is_foreign(cell):
			spot = cell
			break
	check(spot.x >= 0 and main.economy.check_place(house, spot) == "Camp land: win the camp first", "no building on camp land")


func soldier_at(tile: Vector2i) -> Dictionary:
	return main.army.spawn("melee", tile)


func _test_entry_and_calm() -> void:
	var c := first()
	var out := Vector2i(c.center + Vector2(camps().ring() + 4, 0))
	var s := soldier_at(out)
	run(3.0)
	check(not c.hostile and s.order == "idle", "a soldier near (outside) the ring leaves the camp alone, and vice versa")
	var enemy_like := soldier_at(out + Vector2i(0, 1))
	check(main.army._nearest_foe(enemy_like, 99 * TILE).get("side", "") != "neutral", "soldiers don't pick calm guards")
	main.army.kill(enemy_like)
	s.pos = c.center * TILE + Vector2(TILE * 2.5, 8)
	s.goal = main.army.tile_at(s.pos)
	s.path.clear()
	run(0.5)
	check(c.hostile, "a soldier walking in makes the camp hostile")
	check(camps().guards(c).any(func(u): return u.order == "attack" and u.target == s.uid),
		"guards attack the intruder")
	run(3.0)
	# A lone idle soldier cannot hold a hostile camp: it is killed, or the fight
	# ends and it walks back to its guard post (so it is out of the ring).
	check(not main.army.is_alive(s.uid) or s.pos.distance_to(c.center * TILE) > (camps().ring() - 0.5) * TILE,
		"the intruder is dead or driven out of the ring")
	if main.army.is_alive(s.uid):
		main.army.kill(s)
	run(12.0)
	check(not c.hostile, "calm again after 10 s with nobody inside")
	check(camps().guards(c).all(func(u): return u.order == "patrol"), "guards go back to patrolling")


func _test_hit() -> void:
	var c := first()
	var g: Dictionary = camps().guards(c)[0]
	var s := soldier_at(Vector2i(c.center + Vector2(camps().ring() + 6, 0)))
	main.army.damage(g, 1, s)
	check(c.hostile and g.order == "attack" and g.target == s.uid, "hitting a guard makes the camp hostile; it hits back")
	check(main.army._nearest_foe(s, 99 * TILE).get("side", "") == "neutral", "now soldiers fight the guards")
	var cave_enemy: Dictionary = main.army.enemies()[0] if not main.army.enemies().is_empty() else {}
	if not cave_enemy.is_empty():
		var picks: Dictionary = main.army._nearest_foe(cave_enemy, 999 * TILE)
		check(picks.get("side", "player") != "neutral", "cave enemies never pick camp guards")
	else:
		print("  note: no cave enemy on this map, the pick rule was not asked")
	main.army.kill(s)
	run(12.0)
	check(not c.hostile, "calm again")


func _test_scaling() -> void:
	var g: Dictionary = camps().guards(first())[0]
	var base := int(g.base_hp)
	var melee: Dictionary = camps().guards(first()).filter(func(u): return u.kind == "camp_melee")[0]
	check(main.army.damage_of(melee) == 4, "an Orc Guard hits for its data's 4 (%d)" % main.army.damage_of(melee))
	main.set_difficulty(150)
	check(g.max_hp == roundi(base * 1.5), "difficulty scales guard HP")
	check(main.army.damage_of(melee) == 6, "and their damage: 4 x 1.5 = %d" % main.army.damage_of(melee))
	main.set_difficulty(100)
	check(g.max_hp == base, "back to normal")


func _test_win() -> void:
	var c := first()
	main.territory.bonus = 0.0
	main.territory._dirty = true
	var gold: float = main.economy.resources.get_amount("gold")
	var cells_before: int = main.territory.cells().size()
	for u in camps().guards(c):
		main.army.kill(u)
	check(c.won and camps().won_count() == 1, "all 6 guards dead: the camp is won")
	var id: int = main.model.building_at(c.origin)
	check(id != GridModel.NO_BUILDING and main.model.get_building(id).type == "camp_hall", "its hall is now your Camp Hall")
	check(main.model.terrain_at(c.origin) == "", "camp terrain gone")
	check(main.territory.foreign.size() == camps().camps.size() - 1, "its land is no longer foreign")
	check(main.territory.cells().size() > cells_before, "the Camp Hall grows your land (influence 6)")
	check(main.economy.resources.get_amount("gold") > gold, "reward paid")
	check(main.toolbar._status.text.begins_with(c.name + " joins you!"), "status line: <name> joins you!")
	main.village.quests.index = 11   # the camp quest is 12th since the Settlement quests went (growing map chat)
	main.village.quests.check()
	check(main.village.quests.index > 11, "the camp quest completes")
	main.village.achievements.check()
	check(main.village.achievements.is_unlocked("open_hand"), "Open Hand achievement")
	check(not main.economy.check_remove(c.origin).is_empty(), "the Camp Hall can't be demolished")


# --- Save version 5 ----------------------------------------------------------------

func _test_save_won() -> void:
	var c := first()
	main.village.shop.unlock(main.town, "market")
	var st: Dictionary = main.collect_state()
	check(st.has("quests") and st.has("shop") and st.has("camps"), "save has quests, shop and camps (version 5)")
	check(st.shop.has("market") and st.camps[0].won, "the unlock and the won camp are in it")
	var path := "user://test_camps_save.json"
	check(SaveGame.write(path, st, 1.0) == "", "written")
	var r: Dictionary = SaveGame.read(path)
	check(r.ok and r.version == SaveGame.VERSION and SaveGame.VERSION >= 5, "reads back as the current version (5 or newer; version 6 added the villager keys)")
	var keep_main := main
	main = await new_main()
	main.apply_save(r.state)
	await frames(1)
	var c2: Dictionary = main.town.camps.get_camp(c.id)
	check(c2.won and main.town.camps.won_count() == 1, "the won camp is back as won")
	var id: int = main.model.building_at(c2.origin)
	check(id != GridModel.NO_BUILDING and main.model.get_building(id).type == "camp_hall", "its Camp Hall is back")
	check(main.army.units.filter(func(u): return u.has("camp") and u.camp == c.id).is_empty(), "no guards of the won camp")
	check(main.village.quests.index == keep_main.village.quests.index, "quest progress back")
	check(main.town.shop_unlocked.has("market") and not main.toolbar.is_locked(main.toolbar.type_ids().find("market")),
		"shop unlocks back")
	main.free()
	main = keep_main
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_save_hostile_and_upgrade() -> void:
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.army.animate = false
	var c := first()
	var g: Dictionary = camps().guards(c)[0]
	var s := soldier_at(Vector2i(c.center + Vector2(camps().ring() + 6, 0)))
	main.army.damage(g, 3, s)
	var hp: int = g.hp
	var st: Dictionary = main.collect_state()
	var r: Dictionary = {}
	var path := "user://test_camps_save2.json"
	SaveGame.write(path, st, 1.0)
	r = SaveGame.read(path)
	var nm: Node = await new_main()
	nm.apply_save(r.state)
	await frames(1)
	var c2: Dictionary = nm.town.camps.get_camp(c.id)
	check(c2.hostile and not c2.won, "a hostile camp loads hostile")
	var gs: Array = nm.town.camps.guards(c2)
	check(gs.size() == 6 and gs.any(func(u): return u.uid == g.uid and u.hp == hp), "its 6 guards come back with their HP")
	check(gs.all(func(u): return u.patrol.all(func(p): return p is Vector2i)), "patrol waypoints survive the save")
	check(nm.model.terrain_at(c2.origin) == "camp" and nm.territory.foreign.size() == nm.town.camps.camps.size(),
		"hall terrain and camp land back")
	nm.free()
	# A version 3 save (no village keys): fresh camps that avoid the buildings.
	var old: Dictionary = st.duplicate(true)
	for k in ["quests", "shop", "camps"]:
		old.erase(k)
	old.army.units = old.army.units.filter(func(u): return not u.has("camp"))
	var up: Dictionary = SaveGame._upgrade(old, 3)
	check(up.quests == {} and SaveGame.check_state(up) == "", "a version 3 state upgrades and passes the checks")
	nm = await new_main()
	nm.apply_save(up)
	await frames(1)
	var cs: Node2D = nm.town.camps
	check(cs.camps.size() >= 1 and cs.camps.all(func(x): return cs.guards(x).size() == 6), "older save: fresh camps with 6 guards each")
	var clash := false
	for x in cs.camps:
		for cell in cs.land_cells(x.center):
			if nm.model.building_at(cell) != GridModel.NO_BUILDING:
				clash = true
	check(not clash, "no building on their land")
	nm.free()
	var bad: Dictionary = st.duplicate(true)
	bad.camps = [{"id": 5}]
	check(SaveGame.check_state(bad) == "Save file is broken", "broken camp data is refused")
	bad = st.duplicate(true)
	bad.quests = {"index": "x"}
	check(SaveGame.check_state(bad) == "Save file is broken", "broken quest data is refused")
	main.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
