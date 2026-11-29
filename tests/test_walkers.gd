extends SceneTree
## Villagers and roads, headless, with the real data file. Run:
##   godot --headless --path . -s res://tests/test_walkers.gd
## Checks: villagers prefer roads (even a longer way round), walk faster on
## them, walk around solid buildings (Pond), and one villager per worker.

const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const WalkersScript := preload("res://scripts/walkers.gd")

var _fails := 0
var _passes := 0
var cat: BuildingCatalog


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("  FAIL ", label)


var _made: Array[Node] = []


func fresh() -> Array:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var w = WalkersScript.new()
	w.setup(m, cat)
	_made.append(w)
	return [m, w]


func place(m: GridModel, id: String, at: Vector2i) -> void:
	m.place(id, at, cat.get_type(id).size)


## Seconds a villager needs to walk `path` (simulated at 60 fps).
func walk_time(w, path: Array[Vector2i]) -> float:
	var v := {"path": path.duplicate(), "back": false, "idx": 0, "pos": w._foot(path[0]),
		"wait": 0.0, "walked": 0.0, "variant": 0}
	var t := 0.0
	while v.wait <= 0.0 and t < 60.0:
		w.step(v, 1.0 / 60.0)
		t += 1.0 / 60.0
	return t


func _initialize() -> void:
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	var road := cat.get_type("road")
	check(road.has("walk_cost") and road.has("walk_speed"), "Road has walk_cost and walk_speed in the data")

	print("Step 1: straight across grass when there is no road")
	var mw := fresh()
	var m: GridModel = mw[0]
	var w = mw[1]
	var a := Vector2i(0, 5)
	var b := Vector2i(10, 5)
	var p: Array[Vector2i] = w.path_between(a, b)
	check(p.size() == 11, "grass path is the direct 11 tiles (%d)" % p.size())

	print("Step 2: villagers prefer a road, even a longer one")
	place(m, "road", Vector2i(0, 6))
	place(m, "road", Vector2i(10, 6))
	for x in range(0, 11):
		place(m, "road", Vector2i(x, 7))
	w.rebuild()
	p = w.path_between(a, b)
	print("  path: ", p)
	check(p.has(Vector2i(5, 7)), "path follows the road (via 5,7)")
	check(not p.has(Vector2i(5, 5)), "path no longer cuts across the grass")
	check(p.size() > 11, "road route is longer in tiles (%d) but cheaper" % p.size())

	print("Step 3: faster on roads")
	check(is_equal_approx(w.speed_at(Vector2i(5, 7)), float(road.walk_speed)), "speed on road = %s" % road.walk_speed)
	check(is_equal_approx(w.speed_at(Vector2i(5, 3)), 1.0), "speed on grass = 1")
	var on_road: Array[Vector2i] = []
	var on_grass: Array[Vector2i] = []
	for x in range(0, 11):
		on_road.append(Vector2i(x, 7))
		on_grass.append(Vector2i(x, 2))
	var tr := walk_time(w, on_road)
	var tg := walk_time(w, on_grass)
	print("  10 tiles: road %.2f s, grass %.2f s" % [tr, tg])
	check(absf(tg / tr - float(road.walk_speed)) < 0.15, "same distance takes %sx less time on road" % road.walk_speed)

	print("Step 4: solid buildings are walked around")
	mw = fresh()
	m = mw[0]
	w = mw[1]
	for y in range(3, 8):
		place(m, "pond", Vector2i(5, y))
	w.rebuild()
	p = w.path_between(a, b)
	var hits_pond := false
	for c in p:
		if m.building_at(c) != GridModel.NO_BUILDING:
			hits_pond = true
	check(p.size() > 0 and not hits_pond, "path goes around the pond (%d tiles)" % p.size())

	print("Step 5: one villager per worker, re-planned on changes")
	mw = fresh()
	m = mw[0]
	w = mw[1]
	place(m, "house", Vector2i(0, 0))
	check(w.walkers.size() == 0, "a house alone: no villagers")
	place(m, "farm", Vector2i(6, 0))
	check(w.walkers.size() == int(cat.get_type("farm").workers), "farm: %d villager(s)" % int(cat.get_type("farm").workers))
	place(m, "house", Vector2i(0, 4))
	place(m, "quarry", Vector2i(6, 4))
	var want := int(cat.get_type("farm").workers) + int(cat.get_type("quarry").workers)
	check(w.walkers.size() == want, "farm + quarry: %d villagers (%d)" % [want, w.walkers.size()])
	m.remove_at(Vector2i(6, 0))
	check(w.walkers.size() == int(cat.get_type("quarry").workers), "removing the farm removes its villager")
	var v: Dictionary = w.walkers[0]
	var start: Vector2 = v.pos
	v.wait = 0.0
	for i in 120:
		w.step(v, 1.0 / 60.0)
	check(v.pos != start, "a villager moves along its path")

	for n in _made:
		n.free()
	print("walker tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
