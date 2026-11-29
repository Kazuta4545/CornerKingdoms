extends "res://tests/test_base.gd"
## Town path-finding after a building is demolished: its tiles must be
## walkable for soldiers again (old bug: AStarGrid2D.update() kept the old
## solid points, so a removed building stayed a wall). Run:
##   godot --headless --path . -s res://tests/test_nav.gd
## Uses user://test_settings.cfg, never the real user://settings.cfg.

const PATH := "user://test_settings.cfg"


func new_main() -> Node:
	var main: Node = await super()
	main.army.animate = false       # the test drives army.step()
	main.caves.set_process(false)
	return main


func solid(army, cells: Array) -> int:
	return cells.filter(func(c): return army.astar.is_point_solid(c)).size()


func walk(army, seconds: float) -> void:
	for _i in int(seconds * 20):
		army.step(0.05)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	var main: Node = await new_main()
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	var m: GridModel = main.model
	var army = main.army
	check(e.try_place(cat.get_type("keep"), Vector2i(22, 18)) == "", "Keep")
	e.resources.stock["wood"] = 200.0

	# House 2x2 at (19, 21): solid while it stands.
	var house := Vector2i(19, 21)
	check(e.try_place(cat.get_type("house"), house) == "", "House placed")
	var cells: Array = m.footprint(house, Vector2i(2, 2))
	check(solid(army, cells) == 4, "House tiles are solid while it stands")
	var soldier: Dictionary = army.spawn("melee", Vector2i(16, 22))
	check(army.path_for(soldier, Vector2i(20, 22)).is_empty(), "no path onto a standing House")

	# Demolished (same call as the Demolish tool): every tile opens again.
	check(e.try_remove(house) == "", "House demolished")
	check(solid(army, cells) == 0, "all 4 House tiles walkable again after demolish")
	var path: Array = army.path_for(soldier, Vector2i(20, 22))
	check(not path.is_empty() and path[-1] == Vector2i(20, 22), "path ends on a former House tile")
	army.order_move([soldier], Vector2i(20, 22))
	walk(army, 4.0)
	check(army.tile_of(soldier) == Vector2i(20, 22), "soldier walks onto the former House tile")

	# A Storehouse between a soldier and his goal: the path goes round it while
	# it stands, and straight through its tile once it is demolished.
	var gap := Vector2i(27, 24)
	check(e.try_place(cat.get_type("storehouse"), gap) == "", "Storehouse placed")
	var west: Dictionary = army.spawn("melee", Vector2i(25, 24))
	check(army.path_for(west, Vector2i(29, 24)).find(gap) == -1, "Storehouse standing: path goes round it")
	main.view.set_demolish(true)
	main.view.hover_cell = gap
	main.view._try_remove()     # the Demolish tool's click
	main.view.set_demolish(false)
	check(m.building_at(gap) == GridModel.NO_BUILDING, "Demolish tool removed the Storehouse")
	check(not army.astar.is_point_solid(gap), "gap tile walkable")
	check(army.path_for(west, Vector2i(29, 24)).find(gap) != -1, "path now goes straight through its tile")

	# Placing still blocks (the fix must not open standing buildings).
	check(e.try_place(cat.get_type("storehouse"), gap) == "", "Storehouse rebuilt")
	check(army.astar.is_point_solid(gap), "rebuilt Storehouse is solid again")
	check(solid(army, m.footprint(Vector2i(22, 18), Vector2i(3, 3))) == 9, "Keep tiles still solid")
	finish("nav tests")
