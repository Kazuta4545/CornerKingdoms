extends "res://tests/test_base.gd"
## Route speed and the unreachable freeze (HERMES_BRIEF steps 1-2).
##   godot --headless --path . -s res://tests/test_army_route.gd
##
## 1. Ordinary ground routes go through the ground AStarGrid2D: one move order
##    for 20 soldiers on the fully grown 168x140 map used to take 1.7 s (a
##    GDScript breadth-first search, `_hybrid_route`); the check below fails if
##    it ever creeps back over 20 ms.
## 2. A wall is still a shortcut: with a wall between soldier and goal and no
##    ground way round, the route climbs it (path modes contain an elevated
##    step) and reaches the goal.
## 3. An attack order on an enemy behind a closed door (glacier_teeth cave
##    `berg`, door at (40,10)) no longer re-plans every tick: army.step stays
##    under 20 ms, the soldiers still walk as close as they can, and the army
##    says why ("No way through ...").

const Village := preload("res://scripts/village.gd")
const ArmyScript := preload("res://scripts/army.gd")
const LIMIT_MS := 20.0

var main: Node


func new_main() -> Node:
	var m: Node = await super()
	m.army.animate = false
	return m


## One `army.step` timed; returns milliseconds.
func step_ms(a, delta := 0.05) -> float:
	var t := Time.get_ticks_usec()
	a.step(delta)
	return (Time.get_ticks_usec() - t) / 1000.0


func _initialize() -> void:
	SettingsStore.default_path = "user://test_army_route.cfg"
	Village.forced = 1
	await test_move_order_speed()
	await test_wall_shortcut()
	Village.forced = 0
	await test_unreachable_target()
	await test_unreachable_with_a_wall()
	finish("army route tests")


## --- 1. one move order, 20 soldiers, fully grown map -------------------------
func test_move_order_speed() -> void:
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	var a = main.army
	for i in 5:
		main.growth.grow_next(false)
		await frames(2)
	var b: Rect2i = main.model.bounds
	check(b.size.x > 150 and b.size.y > 130, "the land grew to %dx%d (a fully grown map)" % [b.size.x, b.size.y])
	var tiles: Array = a.free_tiles_near(Vector2i(8, 30), 20, [], null, 900, true)
	check(tiles.size() == 20, "room for 20 soldiers (%d tiles found)" % tiles.size())
	var mine: Array = []
	for i in tiles.size():
		mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
	var t := Time.get_ticks_usec()
	a.order_move(mine, Vector2i(40, 8))
	var ms := (Time.get_ticks_usec() - t) / 1000.0
	print("R one move order, 20 soldiers on %dx%d: %.2f ms" % [b.size.x, b.size.y, ms])
	check(ms < LIMIT_MS, "one move order for 20 soldiers takes %.2f ms (under %d ms)" % [ms, int(LIMIT_MS)])
	var walking: int = mine.filter(func(u): return not u.path.is_empty()).size()
	check(walking >= 18, "%d of 20 soldiers got a route (a fast route is still a route)" % walking)
	# The same order twice more, then a step: a re-plan must not be a stall.
	var worst := 0.0
	for _i in 10:
		worst = maxf(worst, step_ms(a))
	print("R 20 soldiers walking: worst step %.2f ms" % worst)
	check(worst < LIMIT_MS, "each step while 20 soldiers walk stays under %d ms (worst %.2f)" % [int(LIMIT_MS), worst])
	for u in mine:
		a.remove_unit(u)
	main.queue_free()
	await frames(2)


## --- 2. a wall is still a shortcut -------------------------------------------
func test_wall_shortcut() -> void:
	# A bare 16x12 town world, so the geometry is exact: one column of rock
	# (x = 8) with a gap only at the top row. The ground way from x 4 to x 12 is
	# the whole detour up and over; the wall section at (8,6) is the short way.
	var model := GridModel.new(16, 12)
	var catalog := BuildingCatalog.load_from("res://data/buildings.json")
	for y in range(1, 12):
		if y != 6:
			model.set_terrain(Vector2i(8, y), "rock")
	var wid: int = model.place("wall", Vector2i(8, 6), Vector2i(1, 1))
	var a = ArmyScript.new()
	a.setup(model, catalog)
	a.animate = false
	a.walls_enabled = true
	check(wid != GridModel.NO_BUILDING and a.wall_at(Vector2i(8, 6)), "the wall section stands at (8,6)")
	check(a.walls_present(), "the army sees the wall")
	var from := Vector2i(4, 6)
	var goal := Vector2i(12, 6)
	var u: Dictionary = a.spawn("melee", from)
	var ground: Array = a.path_for(u, goal)
	check(not ground.is_empty() and ground[-1] == goal, "the long way round the rock exists on the ground (%d tiles)" % ground.size())
	check(ground.size() > 10, "and it is the long way (%d tiles for 8 across)" % ground.size())
	var ok: bool = a._set_goal(u, goal, false)
	check(ok, "_set_goal reaches the far side")
	var elevated: int = u.path_modes.filter(func(m): return m).size()
	check(elevated > 0, "the route climbs the wall instead (%d elevated steps of %d)" % [elevated, u.path_modes.size()])
	check(u.path.size() < ground.size(), "over the wall is shorter: %d tiles against %d" % [u.path.size(), ground.size()])
	check(a.can_reach(u, goal), "can_reach says the goal is reachable")
	var saw_elevated := false
	for _i in 200:
		a.step(0.05)
		if u.get("elevated", false):
			saw_elevated = true
		if a.tile_of(u) == goal:
			break
	check(saw_elevated, "the soldier stands on the wall during the route")
	check(a.tile_of(u) == goal, "the soldier arrives on the far side (at %s, goal %s)" % [a.tile_of(u), goal])
	# And with no ground way at all, the climb is the only way through.
	var model2 := GridModel.new(16, 12)
	for y in 12:
		if y != 6:
			model2.set_terrain(Vector2i(8, y), "rock")
	var wid2: int = model2.place("wall", Vector2i(8, 6), Vector2i(1, 1))
	var a2 = ArmyScript.new()
	a2.setup(model2, catalog)
	a2.animate = false
	a2.walls_enabled = true
	check(wid2 != GridModel.NO_BUILDING, "a sealed column with one wall section in it")
	var u2: Dictionary = a2.spawn("melee", from)
	var blocked_ground: Array = a2.path_for(u2, goal)
	check(blocked_ground.is_empty() or blocked_ground[-1] != goal, "no ground route at all (%d tiles)" % blocked_ground.size())
	var ok2: bool = a2._set_goal(u2, goal, false)
	check(ok2 and u2.path.size() > 0, "the climb route still finds the way (path %d)" % u2.path.size())
	check(u2.path_modes.filter(func(m): return m).size() > 0, "and it is the wall that lets it through")
	a.queue_free()
	a2.queue_free()


## --- 3. an enemy behind a closed door ----------------------------------------
func test_unreachable_target() -> void:
	MapCatalog.pending_new = "glacier_teeth"
	main = await new_main()
	main.caves.set_process(false)
	var a = main.army
	var said: Array = []
	a.order_blocked.connect(func(text): said.append(text))
	var tiles: Array = a.free_tiles_near(Vector2i(6, 33), 13, [], null, 600, true)
	var mine: Array = []
	for i in tiles.size():
		mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
	check(mine.size() == 13, "13 soldiers ready (%d)" % mine.size())
	var cave: Dictionary = main.caves.get_cave("berg")
	if a.enemies().filter(func(o): return o.cave == "berg").is_empty():
		main.caves.spawn_wave(cave)
	var foes: Array = a.enemies().filter(func(o): return o.cave == "berg")
	check(not foes.is_empty(), "cave berg has its enemies up")
	if foes.is_empty():
		main.queue_free()
		return
	var door: Array = a.units.filter(func(x): return str(x.kind).begins_with("obj_door"))
	check(not door.is_empty(), "the door at (40,10) is standing")
	var foe: Dictionary = foes[0]
	var idle := step_ms(a)
	said.clear()
	a.order_attack(mine, foe)
	check(not said.is_empty(), "the game said why the order cannot be carried out: %s" % str(said))
	var worst := 0.0
	var total := 0.0
	var n := 20
	for _i in n:
		var ms := step_ms(a)
		total += ms
		worst = maxf(worst, ms)
	await frames(1)
	print("R glacier_teeth berg: idle %.2f ms/step, after the order avg %.2f ms, worst %.2f ms" % [idle, total / n, worst])
	check(total / n < LIMIT_MS, "army.step after the order averages %.2f ms (under %d)" % [total / n, int(LIMIT_MS)])
	check(worst < LIMIT_MS, "no single step over %d ms (worst %.2f)" % [int(LIMIT_MS), worst])
	var moving: int = mine.filter(func(u): return not u.path.is_empty()).size()
	check(moving > 0, "%d of 13 soldiers walk as close as they can" % moving)
	# A soldier that failed to plan must wait before trying again (not every tick).
	for u in mine:
		u.order = "idle"
		u.path.clear()
		u.path_modes.clear()
	main.queue_free()
	await frames(2)


## --- 4. the same door, once any wall stands on the land ----------------------
## Evidence (pacing bot, 2026-12-14, glacier_teeth): once a wall stood anywhere
## (walls_present() true), every soldier chasing a sealed cave enemy ran the
## wall-climb search too, every REPATH (0.4 s). The ground path was partial, so
## _set_goal asked the climb search; it found nothing and had searched the WHOLE
## land (~2600 states, ~36 ms) to say so. A dozen soldiers at 2.5 times a second:
## game minutes 10-20 took 347 s of wall clock. The climb search may now say "no"
## without searching again while nothing it depends on changed.
func test_unreachable_with_a_wall() -> void:
	MapCatalog.pending_new = "glacier_teeth"
	main = await new_main()
	main.caves.set_process(false)
	var a = main.army
	# A wall section on open ground in the town's half, far from the cave: it
	# helps nobody here, it only turns the climb search on.
	var spot := Vector2i(-1, -1)
	for c in a.free_tiles_near(Vector2i(14, 50), 40, [], null, 900, true):
		if main.model.can_place(c, Vector2i(1, 1)):
			spot = c
			break
	var wid: int = main.model.place("wall", spot, Vector2i(1, 1)) if spot != Vector2i(-1, -1) else GridModel.NO_BUILDING
	check(wid != GridModel.NO_BUILDING and a.wall_at(spot), "a wall section stands at %s" % str(spot))
	check(a.walls_present(), "the army sees the wall (the climb search is on)")
	var tiles: Array = a.free_tiles_near(Vector2i(6, 33), 13, [], null, 600, true)
	var mine: Array = []
	for i in tiles.size():
		mine.append(a.spawn("melee" if i % 2 == 0 else "ranged", tiles[i]))
	check(mine.size() == 13, "13 soldiers ready (%d)" % mine.size())
	var cave: Dictionary = main.caves.get_cave("berg")
	if a.enemies().filter(func(o): return o.cave == "berg").is_empty():
		main.caves.spawn_wave(cave)
	var foes: Array = a.enemies().filter(func(o): return o.cave == "berg")
	check(not foes.is_empty(), "cave berg has its enemies up")
	if foes.is_empty():
		main.queue_free()
		return
	var foe: Dictionary = foes[0]
	a.order_attack(mine, foe)
	# 6 s of game time: every soldier re-plans about 15 times (REPATH 0.4 s).
	var cells: int = main.model.width * main.model.height
	var exp0: int = a.route_expanded
	var total := 0.0
	var worst := 0.0
	var n := 120
	for _i in n:
		var ms := step_ms(a)
		total += ms
		worst = maxf(worst, ms)
	var expanded: int = a.route_expanded - exp0
	print("R glacier_teeth berg with a wall: %d climb-search states in 6 s (land %d tiles), avg %.2f ms/step, worst %.2f ms" % [
		expanded, cells, total / n, worst])
	# One full search of the land is up to 2 states a tile; allow two of them
	# (the first "no", and one more after something changed) for all 13 soldiers.
	check(expanded <= cells * 4, "the climb search stops re-proving the same \"no\": %d states in 6 s (at most %d)" % [expanded, cells * 4])
	check(total / n < LIMIT_MS, "army.step averages %.2f ms (under %d)" % [total / n, int(LIMIT_MS)])
	var moving: int = mine.filter(func(u): return not u.path.is_empty()).size()
	check(moving > 0, "the soldiers still walk as close as they can (%d with a path)" % moving)
	# The wall still works on the same land: a soldier ordered onto the section
	# is routed up it (the cached "no" answers do not leak into a reachable goal).
	var climber: Dictionary = mine[0]
	climber.order = "idle"
	climber.target = 0
	climber.path.clear()
	climber.path_modes.clear()
	var walk_spot: Array = a.free_tiles_near(spot, 1, [climber.uid], null, 200, true)
	if not walk_spot.is_empty():
		climber.pos = a.center_of(walk_spot[0])
	check(a._set_goal(climber, spot, true), "a soldier beside it is still routed onto the wall section")
	check(climber.path_modes.size() > 0 and bool(climber.path_modes[-1]), "and the route ends on top of the wall")
	main.queue_free()
	await frames(2)
