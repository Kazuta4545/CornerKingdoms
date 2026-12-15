extends "res://tests/test_base.gd"
## Group pathing (PATHING_HANDOVER.md): the wall route search is fast and the
## routes it gives are the same routes as before.
##   godot --headless --path . -s res://tests/test_army_group_route.gd
##
## 1. ORDER SPEED. 20 soldiers ordered past 11 wall sections took 273 ms on the
##    small map and 275 ms on the fully grown one (one GDScript breadth-first
##    search per soldier, exploring the whole map). The hybrid search is now
##    A* with a Chebyshev heuristic, a per-search claims map and per-tile memos:
##    about 19 ms for the same order. The check below fails if it creeps back.
## 2. The soldiers still get 20 DIFFERENT tiles on the far side of the wall and
##    really walk there (no shared goal, no stacking).
## 3. Manning a wall is fast too: 8 archers onto 8 sections, each on its own
##    section, and they climb.
## 4. The route is still the SHORTEST one: on a bare grid with one wall row the
##    length is the number of steps worked out by hand below (a broken or
##    optimistic heuristic shows up here as a longer route).
## 5. A soldier resting on a section still lets a route cross that section, but
##    no second soldier may STOP on it.

const Village := preload("res://scripts/village.gd")
const ArmyScript := preload("res://scripts/army.gd")
const ORDER_MS := 60.0   ## pre-fix: 273 ms; the point of the change

var main: Node


func new_main() -> Node:
	var m: Node = await super()
	m.army.animate = false
	return m


func _initialize() -> void:
	SettingsStore.default_path = "user://test_army_group_route.cfg"
	Village.forced = 1
	await test_twenty_past_a_wall()
	await test_archers_onto_a_wall()
	Village.forced = 0
	await test_shortest_route()
	await test_walk_over_a_comrade()
	finish("group pathing")


## A meadow town with one row of 11 wall sections at y = 23, x = 18..28, and the
## given tiles free for soldiers at (23,27) and below. Returns the wall count.
func walled_town() -> int:
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	for i in 5:
		main.growth.grow_next(false)
		await frames(2)
	if main.town.trees != null:
		main.town.trees.clear()
	var e = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 100000.0
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 38))
	var walls := 0
	for x in range(18, 29):
		if e.try_place(main.catalog.get_type("wall"), Vector2i(x, 43)) == "":
			walls += 1
	return walls


## --- 1 + 2. 20 soldiers past the wall ----------------------------------------
func test_twenty_past_a_wall() -> void:
	var walls := await walled_town()
	var a = main.army
	check(walls == 11, "11 wall sections stand at y 43 (%d)" % walls)
	var tiles: Array = a.free_tiles_near(Vector2i(23, 47), 20, [], null, 900, true)
	var mine: Array = []
	for i in tiles.size():
		mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
	check(mine.size() == 20, "20 soldiers ready (%d)" % mine.size())
	var t := Time.get_ticks_usec()
	a.order_move(mine, Vector2i(23, 35))
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	print("G one order, 20 soldiers past 11 wall sections: %.2f ms" % ms)
	check(ms < ORDER_MS, "the order takes %.2f ms (under %d; it was 273 ms before)" % [ms, int(ORDER_MS)])
	var goals := {}
	var past := 0
	for u in mine:
		if not u.path.is_empty():
			goals[u.goal] = true
		if u.goal.y < 43:
			past += 1
	check(goals.size() == mine.size(), "every soldier got its own tile (%d of %d)" % [goals.size(), mine.size()])
	check(past == mine.size(), "all 20 were sent to the far side of the wall (%d)" % past)
	var arrived := 0
	for _i in 1500:
		a.step(0.05)
		arrived = mine.filter(func(u): return a.tile_of(u) == u.goal).size()
		if arrived == mine.size():
			break
	check(arrived == mine.size(), "all 20 walked to the far side (%d of %d arrived)" % [arrived, mine.size()])
	for u in mine:
		a.remove_unit(u)
	main.queue_free()
	await frames(2)


## --- 3. archers onto the wall -------------------------------------------------
func test_archers_onto_a_wall() -> void:
	var walls := await walled_town()
	var a = main.army
	check(walls == 11, "11 wall sections stand at y 43 (%d)" % walls)
	var tiles: Array = a.free_tiles_near(Vector2i(23, 47), 8, [], null, 900, true)
	var mine: Array = []
	for i in tiles.size():
		var u: Dictionary = a.spawn("ranged", tiles[i])
		u.selected = true
		mine.append(u)
	check(mine.size() == 8, "8 archers selected (%d)" % mine.size())
	# A wall-clock check on a shared PC: one order can catch a GC / OS hiccup
	# (26-44 ms on a quiet box, 50-60 ms on the cloud one), and the first order
	# of a run pays a warm-up the next ones do not. The order is given three
	# times over and the MEDIAN counts: one outlier is ignored, while the
	# fastest of three was seen to let a 4x slower search through at 58.9 ms
	# (105 / 65 / 59). The bar stays 60 ms. Each order must give all 8 archers a
	# section of their own, so a repeat cannot look fast by doing less work.
	var times: Array[float] = []
	for attempt in 3:
		var t := Time.get_ticks_usec()
		a.order_at(a.center_of(Vector2i(23, 43)))
		var took := (Time.get_ticks_usec() - t) / 1000.0
		times.append(took)
		var climbing := 0
		var sections := {}
		for u in mine:
			if u.goal_elevated:
				climbing += 1
				sections[u.goal] = true
		print("G archers ordered onto the wall, order %d: %.2f ms" % [attempt + 1, took])
		check(climbing == mine.size(), "order %d: all 8 were given a section (%d)" % [attempt + 1, climbing])
		check(sections.size() == mine.size(), "order %d: each archer got its own section (%d of %d)" % [attempt + 1, sections.size(), mine.size()])
	times.sort()
	var ms: float = times[1]
	print("G archers ordered onto the wall: %.2f / %.2f / %.2f ms, median %.2f ms" % [times[0], times[1], times[2], ms])
	check(ms < ORDER_MS, "manning the wall takes %.2f ms (under %d; median of 3 orders)" % [ms, int(ORDER_MS)])
	var up := 0
	for _i in 900:
		a.step(0.05)
		up = mine.filter(func(u): return u.get("elevated", false)).size()
		if up == mine.size():
			break
	check(up == mine.size(), "all 8 stand on the wall (%d)" % up)
	for u in mine:
		a.remove_unit(u)
	main.queue_free()
	await frames(2)


## --- 4. the route is the shortest one ----------------------------------------
func test_shortest_route() -> void:
	# A bare 12x12 grid: a wall row at y 5, x 2..8. Ground steps cost 1 (8-way,
	# diagonals included) and every climb or descend is one more step, so the
	# shortest routes are simple arithmetic:
	#   (5,7) -> (5,5): 1 ground step up, then 1 climb            = 2
	#   (2,7) -> (5,5): 2 steps to (4,6), 1 climb, 1 along the top = 4
	#   (2,9) -> (5,5): 3 steps to (5,6), 1 climb                 = 4
	var model := GridModel.new(12, 12)
	var catalog := BuildingCatalog.load_from("res://data/buildings.json")
	for x in range(2, 9):
		model.place("wall", Vector2i(x, 5), Vector2i(1, 1))
	var a = ArmyScript.new()
	a.setup(model, catalog)
	a.animate = false
	a.walls_enabled = true
	check(a.walls_present(), "the army sees the wall row")
	for case in [[Vector2i(5, 7), 2], [Vector2i(2, 7), 4], [Vector2i(2, 9), 4]]:
		var u: Dictionary = a.spawn("melee", case[0])
		var r: Dictionary = a._hybrid_route(u, Vector2i(5, 5), true)
		check(r.found, "a route from %s to the wall top exists" % str(case[0]))
		check(r.path.size() == int(case[1]), "from %s the route is %d steps (got %d)" % [str(case[0]), int(case[1]), r.path.size()])
		a.remove_unit(u)
	a.queue_free()


## --- 5. crossing a comrade's section, but never stopping on it ---------------
func test_walk_over_a_comrade() -> void:
	var model := GridModel.new(12, 12)
	var catalog := BuildingCatalog.load_from("res://data/buildings.json")
	for x in range(2, 9):
		model.place("wall", Vector2i(x, 5), Vector2i(1, 1))
	var a = ArmyScript.new()
	a.setup(model, catalog)
	a.animate = false
	a.walls_enabled = true
	var resting: Dictionary = a.spawn("melee", Vector2i(4, 5))
	resting.elevated = true
	resting.goal = Vector2i(4, 5)
	var claims: Dictionary = a.claims_except(0)
	check(claims.has(Vector2i(4, 5)), "the resting soldier claims its section")
	var walker: Dictionary = a.spawn("melee", Vector2i(2, 7))
	var over: Dictionary = a._hybrid_route(walker, Vector2i(8, 5), true, claims)
	check(over.found and not over.path.is_empty(), "a route may cross the section a comrade stands on (%d steps)" % over.path.size())
	check(not over.path.has(Vector2i(4, 5)) or over.path[-1] != Vector2i(4, 5), "and it does not stop there")
	var onto: Dictionary = a._hybrid_route(walker, Vector2i(4, 5), true, claims)
	check(not onto.found, "no second soldier may stand on the claimed section")
	a.queue_free()
