extends "res://tests/test_base.gd"
## Revenge raids: a failed dungeon run sends exactly 3 raiders out of that
## cave after the delay; target rule; they hit and destroy their building,
## fight soldiers, go home; pause, difficulty, determinism, save state;
## successful runs never raid.
##   godot --headless --path . -s res://tests/test_raids.gd

const PATH := "user://test_raids.cfg"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	await _test_failed_run()
	await _test_left_run_and_success()
	await _test_target_rule()
	await _test_pause()
	await _test_difficulty()
	await _test_save_state()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("raid tests")


## Fresh game: Keep, a few buildings, Mossy Hollow cleared; no frame processing
## (the test drives every tick itself).
func prep() -> Node:
	var main: Node = await new_main()
	main.territory.bonus = 60.0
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
	main.raids.hostile.clear()  # this suite covers only the pre-existing dungeon revenge system
	return main


func place(main: Node, type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


## One soldier goes down into cave `id`'s dungeon (run starts). Returns [world, unit].
func enter(main: Node, id: String) -> Array:
	var cave: Dictionary = main.caves.get_cave(id)
	var u: Dictionary = main.army.spawn("melee", main.dungeons.mouth_of(cave) + Vector2i(0, 1), {"party": 77})
	main.dungeons._go_down(u, cave)
	return [main.dungeons.worlds[id], u]


func sim(main: Node, seconds: float, dt := 0.1) -> void:
	var n := int(round(seconds / dt))
	for i in n:
		main.raids.tick(dt)
		main.army.step(dt)
		main.building_hp.tick(dt)


func _test_failed_run() -> void:
	var main: Node = await prep()
	var house := place(main, "house", Vector2i(18, 20))   # nearest to Mossy Hollow's mouth
	var farm := place(main, "farm", Vector2i(16, 30))
	var pair := enter(main, "hollow")
	var w: Node2D = pair[0]
	check(w.run_active, "run started")
	w.army.kill(w.army.get_unit(pair[1].uid))
	check(not w.run_active, "wiped: run over")
	check(main.raids.pending.size() == 1, "failed run: one raid counting down")
	var p: Dictionary = main.raids.pending[0]
	check(p.kinds.size() == 3 and p.kinds.all(func(k): return k in ["skeleton", "skeleton_mage"]),
		"3 raiders from the dungeon's non-boss units %s" % str(p.kinds))
	check(main.raids.raiders().is_empty(), "nobody out yet")
	main.sfx.requests.clear()
	main.raids.tick(7.9)
	check(main.raids.raiders().is_empty(), "still inside after 7.9 s")
	main.raids.tick(0.2)
	var rs: Array = main.raids.raiders()
	check(rs.size() == 3, "8 s later: exactly 3 raiders climb out (%d)" % rs.size())
	var mouth: Vector2i = main.dungeons.mouth_of(main.caves.get_cave("hollow"))
	check(rs.all(func(u): return u.side == "enemy" and u.cave == "" and main.army.tile_of(u).distance_to(mouth) <= 3.0),
		"raiders are enemies next to the cave mouth, no leash")
	check(rs.all(func(u): return int(u.raid) == house), "all go for the House (nearest building)")
	check(rs.all(func(u): return str(u.kind).ends_with("@1")), "level 1 stats (dungeon level)")
	check(main.toolbar._status.text == "3 skeletons climb out of Hollow Crypt!", "status: %s" % main.toolbar._status.text)
	check(main.sfx.requests.has("raid_horn"), "raid horn")
	check(main.hud.minimap.raids == main.raids, "minimap knows the raiders (blinking mark)")
	# Kinds come from a seeded generator: the same run number gives the same raiders.
	var again: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s:raid:%d" % ["hollow", w.runs])
	for i in 3:
		again.append(["skeleton", "skeleton_mage"][rng.randi_range(0, 1)])
	check(again == p.kinds, "raider kinds are repeatable (seeded)")
	# March and smash the House.
	var left := [0]
	main.army.raider_left.connect(func(_u): left[0] += 1)
	var t := 0.0
	var on_cave := false
	while main.model.get_building(house).size() > 0 and t < 240.0:
		sim(main, 0.5)
		t += 0.5
		for u in main.raids.raiders():
			if main.model.terrain_at(main.army.tile_of(u)) == "cave":
				on_cave = true
	check(main.model.get_building(house).is_empty(), "the House is destroyed (%.0f s)" % t)
	check(main.territory.has_keep(), "the Keep stands")
	# Jamie, 2026-12-14: when a target falls the raiders go for the next nearest.
	sim(main, 0.3)
	check(main.raids.raiders().all(func(u): return int(u.raid) == farm), "when the House falls they go for the nearest left: the Farm")
	while main.model.get_building(farm).size() > 0 and t < 480.0:
		sim(main, 0.5)
		t += 0.5
		for u in main.raids.raiders():
			if main.model.terrain_at(main.army.tile_of(u)) == "cave":
				on_cave = true
	check(main.model.get_building(farm).is_empty(), "the Farm is destroyed next (%.0f s)" % t)
	var keep: int = main.territory.keep_id()
	check(main.raids.raiders().all(func(u): return int(u.raid) == keep), "only the Keep left: they go for the Keep")
	check(main.territory.has_keep(), "the Keep stands until they reach it")
	check(not on_cave, "raiders never stand on cave tiles")
	main.building_hp.damage(keep, 99999)
	var t3 := 0.0
	while not main.raids.raiders().is_empty() and t3 < 120.0:
		sim(main, 0.5)
		t3 += 0.5
	check(main.raids.raiders().is_empty() and left[0] == 3, "with nothing left to hit all 3 walked back into the cave (%d left)" % left[0])
	check(w.soldier_count() == 0 and main.dungeons.all_soldiers().is_empty(), "no raider ever entered a dungeon")
	main.queue_free()
	await frames(2)


func _test_left_run_and_success() -> void:
	var main: Node = await prep()
	place(main, "house", Vector2i(18, 20))
	var pair := enter(main, "hollow")
	var w: Node2D = pair[0]
	w.leave(w.army.get_unit(pair[1].uid))
	check(main.raids.pending.size() == 1, "everyone left before the boss died: raid too")
	main.raids.pending.clear()
	# A successful run: boss dies, then the party leaves.
	pair = enter(main, "hollow")
	w = pair[0]
	w.army.kill(w.army.get_unit(w.boss_uid))
	check(w.boss_dead, "boss dead")
	w.leave(w.army.get_unit(pair[1].uid))
	check(not w.run_active, "run over")
	check(main.raids.pending.is_empty(), "successful run: no raid")
	main.raids.tick(20.0)
	check(main.raids.raiders().is_empty() and main.raids.started == 0, "and nobody climbs out")
	main.queue_free()
	await frames(2)


func _test_target_rule() -> void:
	var main: Node = await prep()
	var cave: Dictionary = main.caves.get_cave("hollow")
	var keep: int = main.territory.keep_id()
	check(main.raids.pick_target(cave) == keep, "only the Keep left: it is the target")
	var road := place(main, "road", Vector2i(30, 8))
	check(main.raids.pick_target(cave) == keep, "Roads are never targets")
	var far := place(main, "farm", Vector2i(16, 30))
	var near := place(main, "storehouse", Vector2i(30, 12))
	check(main.raids.pick_target(cave) == near, "nearest building to the cave mouth, Keep last")
	check(road != 0 and far != 0, "(setup)")
	main.queue_free()
	await frames(2)


func _test_pause() -> void:
	var main: Node = await prep()
	place(main, "house", Vector2i(18, 20))
	main.raids.set_process(true)
	main.army.animate = true
	var pair := enter(main, "hollow")
	pair[0].army.kill(pair[0].army.get_unit(pair[1].uid))
	paused = true
	await create_timer(0.5, true).timeout
	check(is_equal_approx(main.raids.pending[0].left, 8.0), "paused: countdown frozen (%.2f)" % main.raids.pending[0].left)
	paused = false
	await create_timer(0.3, true).timeout
	check(main.raids.pending[0].left < 8.0, "unpaused: countdown runs")
	main.raids.tick(8.0)
	var u: Dictionary = main.raids.raiders()[0]
	var at: Vector2 = u.pos
	paused = true
	await create_timer(0.5, true).timeout
	check(u.pos == at, "paused: raiders don't move")
	paused = false
	await create_timer(0.5, true).timeout
	check(u.pos != at, "unpaused: they march on")
	main.queue_free()
	await frames(2)


func _test_difficulty() -> void:
	var main: Node = await prep()
	place(main, "house", Vector2i(18, 20))
	main.set_difficulty(150)
	var pair := enter(main, "hollow")
	pair[0].army.kill(pair[0].army.get_unit(pair[1].uid))
	main.raids.tick(9.0)
	var ok := true
	for u in main.raids.raiders():
		var base := int(main.army.defs[u.kind].hp)
		if u.max_hp != roundi(base * 1.5) or u.base_hp != base:
			ok = false
	check(ok, "difficulty 150%: raider HP x1.5 (skeleton 15, bone caller 12)")
	var sk: Array = main.raids.raiders().filter(func(u): return str(u.kind).begins_with("skeleton@"))
	if not sk.is_empty():
		check(main.army.damage_of(sk[0]) == 3, "difficulty 150%: skeleton hits for 3")
	else:
		print("  note: no plain skeleton this time, the damage check was not asked")
	# Soldiers fight back and raiders turn on them.
	var r: Dictionary = main.raids.raiders()[0]
	var s: Dictionary = main.army.spawn("melee", main.army.tile_of(r) + Vector2i(1, 0), {"party": 9})
	main.army.order_attack([s], r)
	var t := 0.0
	var turned := false
	while main.army.is_alive(r.uid) and main.army.is_alive(s.uid) and t < 30.0:
		sim(main, 0.1)
		t += 0.1
		if main.army.is_alive(r.uid) and r.order == "attack" and r.target == s.uid:
			turned = true
	check(turned, "a raider hit by a soldier fights him")
	main.set_difficulty(100)
	main.queue_free()
	await frames(2)


func _test_save_state() -> void:
	var main: Node = await prep()
	var house := place(main, "house", Vector2i(18, 20))
	var pair := enter(main, "hollow")
	pair[0].army.kill(pair[0].army.get_unit(pair[1].uid))
	main.raids.tick(9.0)
	sim(main, 5.0)
	var pair2 := enter(main, "hollow")
	pair2[0].army.kill(pair2[0].army.get_unit(pair2[1].uid))
	main.raids.tick(3.0)
	var rs: Dictionary = main.raids.save_state()
	var army_s: Dictionary = main.army.save_state()
	var n: int = main.raids.raiders().size()
	check(n == 3 and rs.pending.size() == 1 and is_equal_approx(rs.pending[0].left, 5.0), "mid-raid: 3 out + one countdown at 5 s")
	main.queue_free()
	await frames(2)
	var m2: Node = await prep()
	place(m2, "house", Vector2i(18, 20))
	m2.raids.load_state(JSON.to_native(JSON.from_native(rs)))
	m2.army.load_state(JSON.to_native(JSON.from_native(army_s)))
	var back: Array = m2.raids.raiders()
	check(back.size() == 3, "raiders come back after a load")
	check(back.all(func(u): return m2.army.defs.has(u.kind) and m2.army.defs[u.kind].has("raider")),
		"their stats are registered again (not default stats)")
	check(m2.raids.pending.size() == 1 and is_equal_approx(m2.raids.pending[0].left, 5.0), "countdown comes back")
	m2.raids.tick(5.1)
	check(m2.raids.raiders().size() == 6, "the second raid climbs out on time after the load")
	check(house != 0, "(setup)")
	m2.queue_free()
	await frames(2)
