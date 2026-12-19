extends "res://tests/test_base.gd"
## Save version 17 (ALIVE stage 2: the builder count the player sets, and the
## loads in every builder's hands). tests/fixtures/v16/builder_load.json is a real
## version 16 file written by the game before this stage (5966b0f): a House
## site 5+ tiles from a Storehouse and the one builder walking to it with 10
## Wood. It must load with ONE builder (the data's count), that builder holding
## its 10 Wood, the stock not charged again, and the House going up. A version
## 17 file keeps the count, and a broken count is refused.
## Uses user://test_save_v16*.
##   godot --headless --path . -s res://tests/test_save_v16.gd

const PATH := "user://test_save_v16.cfg"
const FILE := "user://test_save_v16_file.json"
const FIX := "res://tests/fixtures/v16/builder_load.json"   ## own folder: suites that walk tests/fixtures/ expect no sites
const Village := preload("res://scripts/village.gd")
const ConstructionScript := preload("res://scripts/construction.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	check(SaveGame.VERSION == 23, "save version is 23 (16 the builder's load, 17 the builder count + crew, 18 the wolf, 19 its jobs and forms, 20 its orders, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	Village.forced = 1
	ConstructionScript.forced = 1
	await _test_v16_file()
	await _test_v17_round_trip()
	_test_broken()
	ConstructionScript.forced = -1
	Village.forced = -1
	_cleanup()
	finish("save v16 tests")


func _cleanup() -> void:
	for p in [PATH, FILE]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _quiet(m: Node) -> void:
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)


func load_state(state: Dictionary) -> Node:
	var m: Node = await new_main()
	_quiet(m)
	m.apply_save(state)
	return m


func _test_v16_file() -> void:
	print("a real version 16 save (one builder carrying 10 Wood)")
	var r := SaveGame.read(FIX)
	check(r.ok, "the file reads: %s" % r.get("error", ""))
	check(int(r.get("version", 0)) == 16, "it is a version 16 file (%d)" % int(r.get("version", 0)))
	var st: Dictionary = r.state
	check(not st.has("builders_wanted") and not st.has("builder_crew"), "it has no builder count and no crew")
	check(SaveGame.check_state(st) == "", "check_state takes it")
	var wood_saved := float(st.stock.get("wood", 0.0))
	var m := await load_state(st)
	var c = m.town.construction
	check(c != null and c.wanted == 1, "it loads with the data's count, 1 (%d)" % (c.wanted if c else -1))
	check(c.count() == 1, "its House site is back (%d)" % c.count())
	check(m.economy.jobs.count("builder") == 1, "one builder (%d)" % m.economy.jobs.count("builder"))
	var b = m.view.builders
	check(b.crew.size() == 1 and b.carrying() and absf(float(b.load) - 10.0) < 0.001,
		"the builder holds its 10 Wood (crew %d, load %.1f)" % [b.crew.size(), float(b.load)])
	check(absf(m.economy.resources.get_amount("wood") - wood_saved) < 0.001, "the stock was not charged again")
	var t := 0.0
	while t < 120.0 and c.count() > 0:
		m.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	check(c.count() == 0, "the House goes up (%.1f s)" % t)
	check(absf(wood_saved - m.economy.resources.get_amount("wood") - 5.0) < 0.001,
		"it took the 5 Wood still missing, no more (%.1f)" % (wood_saved - m.economy.resources.get_amount("wood")))
	var again: Dictionary = m.collect_state()
	check(int(again.get("builders_wanted", -1)) == 1, "a save now writes the count (%s)" % str(again.get("builders_wanted")))
	m.queue_free()
	await frames(2)


func _test_v17_round_trip() -> void:
	print("a version 17 file keeps the count")
	var r := SaveGame.read(FIX)
	var m := await load_state(r.state)
	m.town.set_builders_wanted(4)
	var why := SaveGame.write(FILE, m.collect_state(), 1.0)
	check(why == "", "written: %s" % why)
	var back := SaveGame.read(FILE)
	check(back.ok and int(back.version) == 23, "reads back as version 23 (the current one: 18 the wolf, 19 its jobs and forms, 20 its orders, 21 its levels, 22 the weather's game_time, 23 the ruins)")
	check(int(back.state.get("builders_wanted", -1)) == 4, "with the count 4 (%s)" % str(back.state.get("builders_wanted")))
	var m2 := await load_state(back.state)
	check(m2.town.construction.wanted == 4, "a load sets the count to 4 (%d)" % m2.town.construction.wanted)
	m.queue_free()
	m2.queue_free()
	await frames(2)


func _test_broken() -> void:
	print("a broken count or crew is refused")
	var r := SaveGame.read(FIX)
	var st: Dictionary = r.state.duplicate(true)
	st["builders_wanted"] = "three"
	check(SaveGame.check_state(st) == "Save file is broken", "a count that is not a number")
	st = r.state.duplicate(true)
	st["builder_crew"] = [{"site": [1], "res": "wood", "load": 3}]
	check(SaveGame.check_state(st) == "Save file is broken", "a crew load with a broken site")
	st = r.state.duplicate(true)
	st["builder_crew"] = "x"
	check(SaveGame.check_state(st) == "Save file is broken", "a crew that is not a list")
	st = r.state.duplicate(true)
	st["builder_crew"] = [{}, {"site": [16, 46], "res": "wood", "load": 10}]
	check(SaveGame.check_state(st) == "", "a crew with an empty hand and a load is fine")
