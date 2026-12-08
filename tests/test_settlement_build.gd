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

	# --- stage 2: the camp walls itself in ---
	var model = main.towns[0].model
	var c2: Dictionary = camps.camps[0]
	c2.built.clear()
	c2.build_at = 1.0
	var every: float = Bots.build_every()
	camps.tick(every + 1.0)
	check(c2.built.size() == 1, "one build tick puts up one building (%d)" % c2.built.size())
	var first: Dictionary = c2.built[0] if c2.built.size() > 0 else {}
	check(str(first.get("type", "")) == "wall", "the first thing a camp builds is a wall (%s)" % str(first.get("type")))
	check(model.building_at(first.get("cell", Vector2i.ZERO)) > 0,
		"and the wall is on the map at %s" % str(first.get("cell")))
	check(camps.land_cells(c2.center).has(first.get("cell", Vector2i.ZERO)), "on the camp's own land")
	check(float(c2.build_at) > 0.0, "the build clock resets (%s s)" % str(c2.build_at))
	# --- D2: a camp's wall is not the player's to demolish ---
	var wall_cell := Vector2i(first.get("cell", Vector2i.ZERO))
	var wood_before: float = float(main.economy.resources.stock.get("wood", 0.0))
	check(main.economy.remove_guard.is_valid(), "the economy asks the camps before a demolition")
	var reason: String = main.economy.try_remove(wall_cell)
	check(reason != "", "demolishing a camp wall is refused ('%s')" % reason)
	check(model.building_at(wall_cell) != GridModel.NO_BUILDING,
		"the camp's wall is still at %s" % str(wall_cell))
	check(is_equal_approx(float(main.economy.resources.stock.get("wood", 0.0)), wood_before),
		"and the stock did not change (%.1f -> %.1f)" % [wood_before, float(main.economy.resources.stock.get("wood", 0.0))])
	check(c2.built.size() == 1, "the camp still counts the piece it built (%d)" % c2.built.size())
	# walls stop at the plan's count, then come farm, woodcutter, quarry
	var plan_walls := int(camps.plan().get("walls", 6))
	for k in plan_walls - 1:
		camps.tick(every + 1.0)
	var walls := 0
	for bb in c2.built:
		if str(bb.type) == "wall":
			walls += 1
	check(walls == plan_walls, "it walls its base first (%d of %d)" % [walls, plan_walls])
	# connected run: every wall after the first shares an edge with the one before
	var prev: Dictionary = {}
	var loose := 0
	for w in c2.built:
		if str(w.type) != "wall":
			continue
		if not prev.is_empty():
			var gap: Vector2i = Vector2i(w.cell) - Vector2i(prev.cell)
			if absi(gap.x) + absi(gap.y) != 1:
				loose += 1
		prev = w
	check(loose == 0, "the walls form one connected run (%d loose pieces)" % loose)
	# --- stage 3: supply after the walls ---
	var order: Array = camps.plan().get("order", [])
	for k in order.size():
		camps.tick(every + 1.0)
		var got := str(c2.built[-1].type)
		check(got == str(order[k]), "build %d after the walls is a %s (%s)" % [k + 1, order[k], got])
		check(model.building_at(Vector2i(c2.built[-1].cell)) > 0, "and it is on the map")
		check(camps.land_cells(c2.center).has(Vector2i(c2.built[-1].cell)), "on the camp's own land")
	for k in int(Bots.max_buildings()) + 6:
		camps.tick(every + 1.0)
	check(c2.built.size() <= int(Bots.max_buildings()),
		"it stops at the level's cap (%d built, cap %d)" % [c2.built.size(), Bots.max_buildings()])
	check(c2.built.size() > walls, "and it built its supply before the cap (%d pieces)" % c2.built.size())
	camps.load_state(camps.save_state())
	var after: Dictionary = camps.get_camp(str(c2.id))
	check(after.built.size() == c2.built.size(), "the walls it built survive save/load (%d)" % after.built.size())
	after.won = true
	var kept: int = after.built.size()
	after.build_at = 1.0
	camps.tick(every + 1.0)
	check(after.built.size() == kept, "a won camp builds nothing more (%d)" % after.built.size())
	main.free()
	Village.forced = -1
	finish("settlement build (stages 1-2)")
