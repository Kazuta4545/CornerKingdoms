extends "res://tests/test_base.gd"
## Villagers really walk: every outside villager stands on a walkable tile,
## never stalls, crosses the road when the road is the cheaper way, and a
## building dropped on its route re-plans it instead of trapping it.
##   godot --headless --path . -s res://tests/test_village_walking.gd

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")

var main: Node
var town: RefCounted
var m: GridModel
var w: Node2D


func _initialize() -> void:
	SettingsStore.default_path = "user://test_village_walking.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_village_walking.cfg"))
	Village.forced = 1
	TreesScript.forced = 1
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.dungeons.set_process(false)
	main.research.set_process(false)
	town = main.towns[0]
	m = town.model
	w = town.view.walkers
	_test_straight_walk()
	_test_road_preference()
	_test_walk_forever()
	_test_carriers_walk()
	_test_building_on_the_route()
	main.free()
	Village.forced = -1
	TreesScript.forced = -1
	finish("village walking")


## First free block of `size` within 14 tiles of `near`.
func spot(near: Vector2i, size: Vector2i) -> Vector2i:
	for r in range(0, 14):
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if maxi(absi(dx), absi(dy)) != r:
					continue
				var at := near + Vector2i(dx, dy)
				if m.can_place(at, size):
					return at
	return Vector2i(-1, -1)


func place(type_id: String, near: Vector2i) -> int:
	var t: Dictionary = main.catalog.get_type(type_id)
	var at := spot(near, t.size)
	if at == Vector2i(-1, -1):
		return GridModel.NO_BUILDING
	return m.place(type_id, at, t.size)


## Every road tile the path uses must be a road (not another building) and every
## path tile must be walkable.
func path_ok(v: Dictionary) -> bool:
	for c in v.path:
		if not w.is_walkable(c):
			return false
	return true


func _test_straight_walk() -> void:
	print("a villager walks from its House to its Farm and back")
	var home := place("house", Vector2i(12, 12))
	var farm := place("farm", Vector2i(20, 12))
	check(home != GridModel.NO_BUILDING and farm != GridModel.NO_BUILDING, "a House and a Farm stand")
	town.economy.jobs.pool = 6
	town.economy.jobs.set_count("farmer", 1)
	w.replan()
	var v := {}
	for x in w.walkers:
		if int(x.work) == farm:
			v = x
	check(not v.is_empty(), "the Farm got its villager (%d walkers)" % w.walkers.size())
	if v.is_empty():
		return
	check(path_ok(v), "every tile of the route is walkable")
	var start: Vector2 = v.pos
	var seen := 0
	var bad := 0
	for i in 30 * 40:   # 40 s at 30 fps: at least one round trip
		var before: Vector2 = v.pos
		w.step(v, 1.0 / 30.0)
		if w.is_outside(v):
			var c := Vector2i((v.pos / 16.0).floor())
			if not m.in_bounds(c) or not w.is_walkable(c):
				bad += 1
			if v.pos.distance_to(before) > 0.01:
				seen += 1
	check(bad == 0, "it never stands on a solid tile along the way (%d bad frames)" % bad)
	check(v.pos.distance_to(start) > 16.0 or seen > 0, "the villager really moved (%.0f px walked)" % v.walked)
	check(seen > 20, "it was drawn walking for many frames (%d)" % seen)


func _test_road_preference() -> void:
	print("a villager takes the road even when the grass line is straighter")
	# A House and a Market two rows apart from a road run: the road route is two
	# tiles longer but at walk_cost 0.3 it is the cheaper way.
	var house := place("house", Vector2i(10, 50))
	var market := place("market", Vector2i(22, 50))
	check(house != GridModel.NO_BUILDING and market != GridModel.NO_BUILDING, "a House and a Market stand")
	var y := int(m.get_building(house).origin.y) + 3
	var roads := 0
	for x in range(8, 26):
		var t: Dictionary = main.catalog.get_type("road")
		if m.can_place(Vector2i(x, y), t.size):
			m.place("road", Vector2i(x, y), t.size)
			roads += 1
	check(roads > 10, "a road run of %d tiles" % roads)
	w.rebuild()
	town.economy.jobs.set_count("trader", 1)
	w.replan()
	var v := {}
	for x in w.walkers:
		if int(x.work) == market:
			v = x
	check(not v.is_empty(), "the Market got its villager")
	if v.is_empty():
		return
	check(path_ok(v), "the road route is walkable")
	var on_road := 0
	for c in v.path:
		var id := m.building_at(c)
		if id != GridModel.NO_BUILDING:
			var t: Dictionary = main.catalog.get_type(str(m.get_building(id).type))
			if t.has("walk_cost"):
				on_road += 1
	check(on_road >= 4, "the villager's route uses the road (%d road tiles of %d)" % [on_road, v.path.size()])
	check(w.speed_at(Vector2i(12, y)) > 1.0, "and walks faster there")


func _test_walk_forever() -> void:
	print("every villager of a busy village stays on the map and keeps moving")
	# Beds first: a villager needs a free House bed (walkers._plan), and a job
	# needs a real slot (a Farm has one per building).
	for i in 3:
		place("house", Vector2i(16, 16))
	for i in 3:
		place("farm", Vector2i(19, 19))
	town.economy.jobs.pool = 14
	town.economy.jobs.set_count("farmer", 3)
	w.replan()
	check(w.walkers.size() >= 3, "a busy village has villagers (%d)" % w.walkers.size())
	var solid := 0
	var off := 0
	var stalls: Dictionary = {}
	var worst := 0.0
	var dt := 1.0 / 30.0
	for tick in 30 * 120:
		for v in w.walkers.duplicate():
			w.step(v, dt)
			var key := int(v.home) * 10000 + int(v.work)
			if not w.is_outside(v):
				stalls[key] = [0.0, v.pos]
				continue
			var c := Vector2i((v.pos / 16.0).floor())
			if not m.in_bounds(c):
				off += 1
			elif not w.is_walkable(c):
				solid += 1
			if stalls.has(key) and v.pos.distance_to(stalls[key][1]) < 0.05:
				var t := float(stalls[key][0]) + dt
				stalls[key] = [t, v.pos]
				worst = maxf(worst, t)
			else:
				stalls[key] = [0.0, v.pos]
	check(solid == 0, "no villager ever stands on a solid tile (%d samples)" % solid)
	check(off == 0, "no villager ever leaves the map (%d samples)" % off)
	check(worst < 1.0, "no villager stalls while outside (worst %.2f s)" % worst)


func _test_carriers_walk() -> void:
	print("a carrying villager walks its load to the Storehouse on walkable tiles")
	var cutter := place("woodcutter", Vector2i(12, 9))
	var depot := place("storehouse", Vector2i(26, 15))
	check(cutter != GridModel.NO_BUILDING and depot != GridModel.NO_BUILDING, "a Woodcutter and a Storehouse stand")
	if cutter == GridModel.NO_BUILDING or depot == GridModel.NO_BUILDING:
		return
	town.economy.source_check = Callable()   # the tree hook is not what this check is about
	town.economy.jobs.set_count("woodcutter", 1)
	var car = town.view.carriers
	car.replan()
	check(car.carriers.size() >= 1, "the Woodcutter got a carrier (%d)" % car.carriers.size())
	if car.carriers.is_empty():
		return
	var wood0 := float(town.economy.resources.stock.get("wood", 0.0))
	var solid := 0
	var off := 0
	var outside := 0
	var stalls: Dictionary = {}
	var worst := 0.0
	var dt := 0.1
	for tick in 1200:   # 120 s: several loads
		town.economy.tick(dt)
		car.tick(dt)
		for c in car.carriers:
			if not car.is_outside(c):
				stalls[int(c.src)] = [0.0, c.pos]
				continue
			outside += 1
			var cell := Vector2i((c.pos / 16.0).floor())
			if not m.in_bounds(cell):
				off += 1
			elif not w.is_walkable(cell):
				solid += 1
			var key := int(c.src)
			if stalls.has(key) and c.pos.distance_to(stalls[key][1]) < 0.05:
				var t := float(stalls[key][0]) + dt
				stalls[key] = [t, c.pos]
				worst = maxf(worst, t)
			else:
				stalls[key] = [0.0, c.pos]
	check(outside > 100, "the carrier was out walking (%d samples)" % outside)
	check(solid == 0, "it never stands on a solid tile (%d samples)" % solid)
	check(off == 0, "nor leaves the map (%d samples)" % off)
	check(worst < 1.0, "and never stalls on the way (worst %.2f s)" % worst)
	check(float(town.economy.resources.stock.get("wood", 0.0)) > wood0,
		"a load reached the Storehouse (wood %.1f -> %.1f)" % [wood0, float(town.economy.resources.stock.get("wood", 0.0))])


func _test_building_on_the_route() -> void:
	print("a building dropped on a villager's route re-plans it, it is not trapped")
	# Pick a walker that is outside and drop a Pond on the tile it is walking into.
	# (Wait until one is mid-walk: a villager spends 2-3 s indoors between trips.)
	var v := {}
	var pond: Dictionary = main.catalog.get_type("pond")
	for tick in 600:
		for x in w.walkers:
			if w.is_outside(x) and x.idx + 2 < x.path.size() and m.can_place(x.path[x.idx + 2], pond.size):
				v = x
				break
		if not v.is_empty():
			break
		for x in w.walkers:
			w.step(x, 1.0 / 30.0)
	check(not v.is_empty(), "a villager is on its way")
	if v.is_empty():
		return
	var ahead: Vector2i = v.path[v.idx + 2]
	var placed := false
	if m.can_place(ahead, pond.size) and v.path.has(ahead):
		placed = m.place("pond", ahead, pond.size) != GridModel.NO_BUILDING
	check(placed, "a Pond now stands on %s" % str(ahead))
	var solid := 0
	for tick in 30 * 20:
		for x in w.walkers.duplicate():
			w.step(x, 1.0 / 30.0)
			if not w.is_outside(x):
				continue
			var c := Vector2i((x.pos / 16.0).floor())
			if not w.is_walkable(c):
				solid += 1
	check(solid == 0, "after the re-plan nobody stands on the Pond (%d samples)" % solid)
	var trapped := 0
	for x in w.walkers:
		if not path_ok(x):
			trapped += 1
	check(trapped == 0, "every remaining route is walkable (%d bad)" % trapped)
