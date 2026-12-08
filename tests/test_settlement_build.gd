extends "res://tests/test_base.gd"
## Stage 1 of docs/SETTLEMENTS_PLAN.md: a settlement remembers what it built and
## when it builds next, across save/load. Run:
##   godot --headless --path . -s res://tests/test_settlement_build.gd

const PATH := "user://test_settlement_build.cfg"
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	main.raids.set_process(false)
	var camps = main.towns[0].camps
	check(camps != null, "the home town has camps")
	check(camps.camps.size() > 0, "there is at least one camp (%d)" % camps.camps.size())
	var c: Dictionary = camps.camps[0]
	check(c.has("built") and c.built is Array and c.built.is_empty(),
		"a fresh camp has built == [] (%s)" % str(c.get("built")))
	check(c.has("build_at") and float(c.build_at) > 0.0,
		"and a build clock (%s)" % str(c.get("build_at")))
	c.built.append({"type": "wall", "cell": c.origin + Vector2i(2, 0)})
	c.build_at = 12.5
	var saved: Array = camps.save_state()
	camps.load_state(saved)
	var back: Dictionary = camps.get_camp(str(c.id))
	check(back.built.size() == 1 and str(back.built[0].type) == "wall",
		"a built entry survives save/load (%s)" % str(back.get("built")))
	check(is_equal_approx(float(back.build_at), 12.5),
		"the build clock survives (%s)" % str(back.get("build_at")))
	var old: Array = saved.duplicate(true)
	for e in old:
		e.erase("built")
		e.erase("build_at")
	camps.load_state(old)
	var older: Dictionary = camps.get_camp(str(c.id))
	check(older.built is Array and older.built.is_empty(), "an old save loads with built == []")
	check(float(older.build_at) > 0.0, "and a fresh build clock (%s)" % str(older.get("build_at")))
	var b: float = Bots.build_every("beginner")
	var m: float = Bots.build_every("intermediate")
	var e: float = Bots.build_every("expert")
	check(b > m and m > e, "the build clock is a ladder: beginner %ss, intermediate %ss, expert %ss" % [b, m, e])
	check(Bots.max_buildings("beginner") < Bots.max_buildings("intermediate")
		and Bots.max_buildings("intermediate") < Bots.max_buildings("expert"),
		"so is the cap: %d / %d / %d" % [Bots.max_buildings("beginner"),
			Bots.max_buildings("intermediate"), Bots.max_buildings("expert")])
	main.free()
	Village.forced = -1
	finish("settlement build stage 1")
