extends SceneTree
## Headless check of GridModel and BuildingCatalog. Run:
##   godot --headless --path . -s res://tests/test_grid_model.gd

const GridModelScript := preload("res://scripts/grid_model.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")

var _fails := 0
var _passes := 0


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func _init() -> void:
	var m = GridModelScript.new(16, 16)

	# Bounds
	check(m.in_bounds(Vector2i(0, 0)), "0,0 in bounds")
	check(m.in_bounds(Vector2i(15, 15)), "15,15 in bounds")
	check(not m.in_bounds(Vector2i(16, 0)), "16,0 out of bounds")
	check(not m.in_bounds(Vector2i(-1, 3)), "-1,3 out of bounds")

	# Place 2x2 in corner
	var a: int = m.place("farm", Vector2i(0, 0), Vector2i(2, 2))
	check(a != 0, "farm placed at 0,0")
	check(m.occupied_count() == 4, "4 tiles occupied")
	check(m.building_at(Vector2i(1, 1)) == a, "1,1 belongs to farm")

	# Overlap
	check(m.place("house", Vector2i(1, 1), Vector2i(2, 2)) == 0, "overlap rejected")
	check(m.place("store", Vector2i(1, 0), Vector2i(1, 1)) == 0, "1x1 inside farm rejected")
	check(m.place("house", Vector2i(2, 0), Vector2i(2, 2)) != 0, "adjacent house allowed")

	# Edges
	check(m.place("farm", Vector2i(14, 14), Vector2i(2, 2)) != 0, "2x2 at bottom-right edge allowed")
	check(m.place("farm", Vector2i(15, 0), Vector2i(2, 2)) == 0, "2x2 hanging off right edge rejected")
	check(m.place("farm", Vector2i(0, 15), Vector2i(2, 2)) == 0, "2x2 hanging off bottom edge rejected")
	check(m.place("farm", Vector2i(-1, 5), Vector2i(2, 2)) == 0, "negative origin rejected")
	check(m.place("store", Vector2i(15, 0), Vector2i(1, 1)) != 0, "1x1 at 15,0 allowed")
	check(m.place("bad", Vector2i(5, 5), Vector2i(0, 1)) == 0, "zero size rejected")

	# Removal via any covered tile
	check(m.remove_at(Vector2i(1, 0)), "remove farm via non-origin tile")
	check(m.building_at(Vector2i(0, 0)) == 0, "farm tiles freed")
	check(not m.remove_at(Vector2i(8, 8)), "remove on empty tile is false")
	check(not m.remove_at(Vector2i(99, 99)), "remove off grid is false")
	check(m.place("farm", Vector2i(0, 0), Vector2i(2, 2)) != 0, "can rebuild after removal")
	check(m.count_by_type("farm") == 2, "count_by_type farm == 2")

	# Signals
	var placed := []
	var removed := []
	m.building_placed.connect(func(id): placed.append(id))
	m.building_removed.connect(func(id, info): removed.append(info.type))
	var s: int = m.place("store", Vector2i(8, 8), Vector2i(1, 1))
	m.remove_at(Vector2i(8, 8))
	check(placed == [s], "building_placed signal")
	check(removed == ["store"], "building_removed signal")

	# Fill whole grid with 1x1 then one more fails
	var full = GridModelScript.new(16, 16)
	for y in 16:
		for x in 16:
			full.place("store", Vector2i(x, y), Vector2i(1, 1))
	check(full.occupied_count() == 256, "grid fills to 256")
	check(not full.can_place(Vector2i(3, 3), Vector2i(1, 1)), "full grid rejects")

	# Catalog: real data file
	var cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	check(cat.types.size() >= 3, "catalog has >= 3 types (got %d)" % cat.types.size())
	var farm: Dictionary = cat.get_type("farm")
	check(farm.get("size") == Vector2i(2, 2), "farm is 2x2")
	check(farm.get("color") is Color, "farm color parsed")
	if cat.raw.has("grid"):
		check(cat.grid_size == Vector2i(int(cat.raw.grid.width), int(cat.raw.grid.height)), "grid size read from data")
	check(cat.get_type("farm").has("cost"), "farm has cost")

	# Catalog: a 4th building added only in JSON
	var tmp := "user://test_buildings.json"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	f.store_string(JSON.stringify([
		{"id": "farm", "name": "Farm", "size": [2, 2], "cost": {"wood": 20}, "color": "#7fb34d"},
		{"id": "house", "name": "House", "size": [2, 2], "cost": {"wood": 30}, "color": "#c9824a"},
		{"id": "store", "name": "Storehouse", "size": [1, 1], "cost": {"wood": 15}, "color": "#8c8c99"},
		{"id": "mill", "name": "Mill", "size": [3, 2], "cost": {"wood": 40}, "color": "#d9c25a"},
		{"id": "broken", "name": "No size"},
	]))
	f.close()
	var cat4 = CatalogScript.load_from(tmp)
	check(cat4.types.size() == 4, "4 valid types loaded, broken one skipped")
	check(cat4.get_type("mill").get("size") == Vector2i(3, 2), "mill 3x2 from data only")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))

	print("grid model tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)
