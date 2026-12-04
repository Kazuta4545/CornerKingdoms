extends "res://tests/test_base.gd"
## Save version 6 (villager jobs chat): the villager pool, job assignments,
## impressiveness and desire moods of every city are saved and come back;
## older saves (no "jobs") load with the old fixed workers as villagers, every
## slot filled, no bonus and content moods; broken values are refused; a game
## without village mode writes none of the new keys. Uses user://test_*.json.
##   godot --headless --path . -s res://tests/test_save_v6.gd

const PATH := "user://test_save_v6.cfg"
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	check(SaveGame.VERSION == 7, "save version is 7 (was 6 before the 4x4 Storehouse; the v6 keys are checked here as before)")
	await _test_no_village()
	Village.forced = 1
	await _test_round_trip()
	await _test_old_saves()
	await _test_refused()
	await _test_clamped()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("save v6 tests")


func near(a: float, b: float, tol := 0.001) -> bool:
	return absf(a - b) <= tol


func prep() -> Node:
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 3000.0
	return main


func place(main: Node, type: String, at: Vector2i) -> int:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("  place %s at %s: %s" % [type, at, why])
	return main.model.building_at(at)


func place_any(main: Node, type: String, spots: Array) -> int:
	for at in spots:
		if main.economy.try_place(main.catalog.get_type(type), at) == "":
			return main.model.building_at(at)
	check(false, "no spot for %s" % type)
	return 0


## Write `st` as a file of `version` and read it the way a Load does.
func roundtrip(st: Dictionary, version := SaveGame.VERSION) -> Dictionary:
	var path := SaveGame.path_for(SaveGame.MANUAL)
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": version, "saved_at": "2026-12-04 12:00:00",
		"play_time": 5.0, "state": JSON.from_native(st)}))
	f.close()
	return SaveGame.read(path)


func load_fresh(state: Dictionary) -> Node:
	SaveGame.pending = {"state": state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = await new_main()
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)
	return m


func _test_no_village() -> void:
	print("without village mode")
	Village.forced = 0
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	place(main, "house", Vector2i(18, 18))
	var st: Dictionary = main.collect_state()
	check(not st.has("jobs") and not st.has("impress") and not st.has("desires"), "no village keys in the save")
	var r := roundtrip(st)
	check(r.ok and r.version == SaveGame.VERSION, "reads back (current version)")
	main.free()
	var m: Node = await load_fresh(r.state)
	check(m.economy.jobs == null and m.model.count_by_type("house") == 1, "loads fine, still no job pool")
	m.free()


func _test_round_trip() -> void:
	print("round trip (home + a Settlement)")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	place(main, "house", Vector2i(19, 17))
	place(main, "farm", Vector2i(26, 15))
	place(main, "quarry", Vector2i(18, 21))
	place_any(main, "market", [Vector2i(25, 20), Vector2i(26, 21), Vector2i(24, 22), Vector2i(19, 21), Vector2i(26, 18)])
	# A Settlement with its own pool.
	var ids: Array = main.caves.caves.map(func(c): return c.id)
	for id in ids:
		clear_cave(main, id)
	main.found_settlement(false)
	check(main.towns.size() == 2, "Settlement founded")
	var t2 = main.towns[1]
	t2.army.animate = false
	t2.caves.set_process(false)
	var j: Jobs = main.economy.jobs
	j.pool = 7
	j.set_count("farmer", 1)
	j.set_count("miner", 2)
	j.set_count("trader", 1)
	j.arrive = 0.4
	j.overcrowd = 3.5
	j.starve = 0.0
	var tw = main.towns[0]
	tw.impress.bonus = 12.5
	tw.impress.grace = 20.0
	tw.desires.mood["farmer"] = 33.5
	tw.desires.mood["idle"] = 71.0
	tw.desires.raid_left = 44.0
	t2.economy.jobs.pool = 5
	t2.economy.jobs.founded = true
	t2.impress.bonus = 7.0
	t2.desires.mood["miner"] = 12.0
	var st: Dictionary = main.collect_state()
	check(st.has("jobs") and st.has("impress") and st.has("desires"), "home town saves jobs, impress and desires")
	check(st.settlements.size() == 1 and st.settlements[0].has("jobs") and st.settlements[0].has("impress") and st.settlements[0].has("desires"),
		"the Settlement entry has its own")
	check(int(st.jobs.pool) == 7 and int(st.jobs.assigned.miner) == 2, "state: 7 villagers, 2 miners")
	var r := roundtrip(st)
	check(r.ok and r.version == SaveGame.VERSION, "file reads back as the current version")
	main.free()
	var m: Node = await load_fresh(r.state)
	await frames(2)
	var h = m.towns[0]
	var hj: Jobs = h.economy.jobs
	check(hj.pool == 7 and hj.count("farmer") == 1 and hj.count("miner") == 2 and hj.count("trader") == 1 and hj.count("woodcutter") == 0,
		"home: 7 villagers, 1 farmer / 2 miners / 1 trader, back")
	check(hj.idle() == 3, "home: idle count back (3)")
	check(near(hj.arrive, 0.4, 0.05), "home: arrival progress back")
	check(near(float(r.state.jobs.overcrowd), 3.5) and near(float(r.state.jobs.arrive), 0.4), "file: overcrowd and arrive as saved")
	check(near(h.impress.bonus, 12.5, 0.5) and near(h.impress.grace, 20.0, 1.0), "home: impressiveness bonus and grace back (%s, %s)" % [h.impress.bonus, h.impress.grace])
	check(near(h.desires.mood.farmer, 33.5, 1.0) and near(h.desires.mood.idle, 71.0, 1.0) and near(h.desires.mood.miner, 100.0, 1.0), "home: moods back")
	check(near(h.desires.raid_left, 44.0, 1.0), "home: the raid window is back")
	check(m.towns.size() == 2, "two cities after the load")
	var s2 = m.towns[1]
	check(s2.economy.jobs.pool == 5 and near(s2.impress.bonus, 7.0, 0.5) and near(s2.desires.mood.miner, 12.0, 1.0), "Settlement: pool 5, bonus 7, miner mood 12 back")
	check(near(hj.mood.get("farmer", 100.0), 33.5, 1.0), "jobs sees the loaded moods")
	# Output follows the saved moods without waiting.
	h.desires.tick(h, 0.1)
	check(hj.mult.farmer < 1.0, "a sad farmer group already works slower after the load (x%s)" % snappedf(hj.mult.farmer, 0.01))
	# Saving again gives the same numbers.
	var st2: Dictionary = m.collect_state()
	check(int(st2.jobs.pool) == 7 and int(st2.jobs.assigned.miner) == 2 and near(st2.impress.bonus, 12.5, 0.5), "a second save keeps the numbers")
	m.free()


func _test_old_saves() -> void:
	print("old saves load like the old game")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	place(main, "house", Vector2i(19, 17))
	place(main, "farm", Vector2i(26, 15))
	place(main, "woodcutter", Vector2i(22, 22))
	place(main, "quarry", Vector2i(18, 21))
	var slots: int = main.economy.jobs.total_slots()
	main.economy.jobs.pool = slots
	main.economy.jobs.fill_all()   # = the old economy: every worker slot staffed
	var old_rates: Dictionary = main.economy.production_rates()
	var st: Dictionary = main.collect_state()
	for k in ["jobs", "impress", "desires"]:
		st.erase(k)
	for version in [5, 4]:
		var r := roundtrip(st.duplicate(true), version)
		check(r.ok and r.version == version, "a version %d file still reads" % version)
		var m: Node = await load_fresh(r.state)
		await frames(2)
		var jb: Jobs = m.economy.jobs
		check(jb.pool == slots and jb.employed() == slots and jb.idle() == 0, "v%d: %d villagers = the old fixed workers, every slot filled, nobody idle" % [version, slots])
		check(m.economy.pop_used() == slots and m.economy.eaters() == slots, "v%d: Pop used / eaters as before" % version)
		var rates: Dictionary = m.economy.production_rates()
		var same := true
		for k in old_rates:
			same = same and near(float(rates.get(k, 0.0)), float(old_rates[k]), 0.0001)
		check(rates.size() > 0 and same, "v%d: production rates are exactly those the full-staffed town had" % version)
		check(near(m.towns[0].impress.bonus, 0.0, 0.1), "v%d: no impressiveness bonus, the standing comes from the buildings (%s)" % [version, m.towns[0].impress.text()])
		check(m.towns[0].desires.group_ids.all(func(g): return near(m.towns[0].desires.mood[g], 100.0, 1.0)), "v%d: every mood 100" % version)
		check(m.towns[0].impress.level == m.towns[0].impress.level_for(m.towns[0].impress.value()), "v%d: level matches the value" % version)
		m.free()
	# No workplaces yet but a Keep: the start villagers are not lost.
	var main2: Node = await prep()
	place(main2, "keep", Vector2i(22, 18))
	var st2: Dictionary = main2.collect_state()
	for k in ["jobs", "impress", "desires"]:
		st2.erase(k)
	main2.free()
	var m2: Node = await load_fresh(roundtrip(st2, 5).state)
	check(m2.economy.jobs.pool == m2.economy.jobs.start_villagers, "an old save with only a Keep gets the %d start villagers" % m2.economy.jobs.start_villagers)
	m2.free()
	main.free()


func _test_refused() -> void:
	print("broken values are refused")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	var st: Dictionary = main.collect_state()
	main.free()
	var cases := {
		"pool is text": ["jobs", "pool", "many"],
		"assigned is a list": ["jobs", "assigned", [1, 2]],
		"assigned value is text": ["jobs", "assigned", {"farmer": "x"}],
		"founded is a number": ["jobs", "founded", 3],
		"impress bonus is text": ["impress", "bonus", "lots"],
		"impress level is a list": ["impress", "level", []],
		"mood is a list": ["desires", "mood", []],
		"mood value is text": ["desires", "mood", {"farmer": "sad"}],
		"raid_left is text": ["desires", "raid_left", "soon"],
	}
	for label in cases:
		var c: Array = cases[label]
		var bad: Dictionary = st.duplicate(true)
		if not bad.has(c[0]):
			bad[c[0]] = {}
		bad[c[0]][c[1]] = c[2]
		var r := roundtrip(bad)
		check(not r.ok and r.error == "Save file is broken", "refused: %s" % label)
	var not_dict: Dictionary = st.duplicate(true)
	not_dict["jobs"] = 5
	check(not roundtrip(not_dict).ok, "refused: jobs is a number")
	var bad_settlement: Dictionary = st.duplicate(true)
	check(roundtrip(bad_settlement).ok, "control: the untouched state reads fine")


func _test_clamped() -> void:
	print("odd but legal values are made safe")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	place(main, "farm", Vector2i(26, 15))
	var st: Dictionary = main.collect_state()
	main.free()
	st.jobs = {"pool": 3, "assigned": {"farmer": 9, "miner": 4, "ghost": 2}, "arrive": 7.0, "overcrowd": -2.0, "starve": 0.0, "founded": true}
	st.impress = {"bonus": 9999.0, "grace": -5.0, "level": 99}
	st.desires = {"mood": {"farmer": 250.0, "idle": -10.0}, "raid_left": -3.0}
	var r := roundtrip(st)
	check(r.ok, "reads")
	var m: Node = await load_fresh(r.state)
	var j: Jobs = m.economy.jobs
	check(j.count("farmer") == 1 and j.count("miner") == 0, "more farmers than slots: cut to the slot count (%d), no slots for miners (%d)" % [j.count("farmer"), j.count("miner")])
	check(j.employed() <= j.pool, "never more workers than villagers")
	check(j.arrive <= 1.0 and j.overcrowd >= 0.0, "progress values stay in range")
	check(m.towns[0].impress.bonus <= 150.0 and m.towns[0].impress.grace >= 0.0, "impressiveness bonus capped (%s)" % m.towns[0].impress.bonus)
	check(m.towns[0].impress.level == m.towns[0].impress.level_for(m.towns[0].impress.value()), "level comes from the value, not the saved number")
	check(near(m.towns[0].desires.mood.farmer, 100.0, 1.0) and near(m.towns[0].desires.mood.idle, 0.0, 1.0) and m.towns[0].desires.raid_left >= 0.0, "moods clamped to 0..100")
	m.free()
