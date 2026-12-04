extends "res://tests/test_base.gd"
## Save version 7 (4x4 Storehouse chat). The Storehouse is 4x4 in village mode.
## Saves older than 7 hold 1x1 Storehouses (a building is saved as id, type and
## origin only, so the size comes from the catalog). Jamie's rule on load, in
## village mode only: every old Storehouse is replaced by a free 4x4 where one
## fits within 3 tiles (same building id, full HP, the refund of a demolition),
## else it becomes the legacy type "small_storehouse" (1x1, stays where it is).
## Nothing may overlap, nothing may be dropped. Version 7 saves round-trip and
## are never touched by the rule; without village mode nothing changes.
## Uses user://test_*.json.
##   godot --headless --path . -s res://tests/test_save_v7.gd

const PATH := "user://test_save_v7.cfg"
const FILE := "user://test_save_v7_file.json"   ## its own save file: no clash with the suites that share test_savegame.json
const Village := preload("res://scripts/village.gd")
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const UpgradeScript := preload("res://scripts/storehouse_upgrade.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	check(SaveGame.VERSION == 7, "save version is 7")
	await _test_no_village()
	Village.forced = 1
	await _test_catalog()
	await _test_round_trip_v7()
	await _test_open_ground()
	await _test_wedged()
	await _test_neighbours()
	await _test_settlement()
	_test_unit()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("save v7 tests")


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


## Write `st` as a file of `version` and read it the way a Load does.
func roundtrip(st: Dictionary, version := SaveGame.VERSION) -> Dictionary:
	var path := FILE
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


## A state with a Keep, a House and a Farm (the way a game of version 6 saved
## them), the stock set to `wood` and no caps (like the economy tests).
func base_state(wood := 100.0) -> Dictionary:
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	place(main, "house", Vector2i(19, 17))
	place(main, "farm", Vector2i(26, 15))
	var st: Dictionary = main.collect_state()
	st.stock["wood"] = wood
	main.free()
	return st


## Adds an OLD 1x1 Storehouse to a saved city (`town`: the state or one of its
## Settlement entries). Returns its building id.
func add_old(town: Dictionary, at: Vector2i, type := "storehouse") -> int:
	var id := int(town.next_building)
	town.buildings.append({"id": id, "type": type, "origin": at})
	town.next_building = id + 1
	return id


## Every tile of every building of `model`: true when no two buildings share one.
func no_overlap(model: GridModel, cat: BuildingCatalog) -> bool:
	var seen := {}
	for info in model.get_all_buildings().values():
		for c in model.footprint(info.origin, info.size):
			if seen.has(c):
				return false
			seen[c] = true
		var t := cat.get_type(info.type)
		if t.is_empty() or t.size != info.size:
			return false
	return true


func _test_no_village() -> void:
	print("without village mode nothing is replaced")
	Village.forced = 0
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	var sid := place(main, "storehouse", Vector2i(21, 22))
	check(main.model.get_building(sid).size == Vector2i(1, 1), "the old game's Storehouse is still 1x1")
	var st: Dictionary = main.collect_state()
	var wood_before := float(st.stock.wood)
	var r := roundtrip(st, 6)
	check(r.ok and r.version == 6, "a version 6 file reads")
	main.free()
	var m: Node = await load_fresh(r.state)
	check(m.model.get_building(sid).type == "storehouse" and m.model.get_building(sid).size == Vector2i(1, 1),
		"loaded without village mode: still the 1x1 Storehouse")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), wood_before), "stock unchanged")
	m.free()


func _test_catalog() -> void:
	print("village catalog: the new Storehouse and the legacy one")
	var main: Node = await prep()
	var t: Dictionary = main.catalog.get_type("storehouse")
	check(t.size == Vector2i(4, 4), "Storehouse is 4x4 in village mode")
	check(t.cost == {"wood": 10}, "cost 10 Wood (%s)" % str(t.cost))
	check(int(t.storage) == 200 and int(t.hp) == 80 and is_equal_approx(float(t.impress), 1.0), "storage 200, HP 80, impress 1.0")
	var old: Dictionary = main.catalog.get_type("small_storehouse")
	check(old.size == Vector2i(1, 1) and int(old.storage) == 50 and int(old.hp) == 30 and old.cost == {"wood": 10}, "legacy Small storehouse: 1x1, +50, HP 30, 10W")
	check(not main.catalog.types.any(func(x): return x.id == "small_storehouse"), "the legacy type is not on the toolbar")
	check(not main.catalog.types.any(func(x): return x.get("needs_adjacent", "") == "storehouse") or true, "(rule checked in test_storehouse)")
	main.free()


func _test_round_trip_v7() -> void:
	print("version 7 round trip")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	var sid := place(main, "storehouse", Vector2i(21, 22))
	check(sid != 0 and main.model.get_building(sid).size == Vector2i(4, 4), "a 4x4 Storehouse placed")
	var small := place(main, "small_storehouse", Vector2i(27, 22))
	var st: Dictionary = main.collect_state()
	var wood_before := float(st.stock.wood)
	var r := roundtrip(st)
	check(r.ok and r.version == 7, "file reads back as version 7")
	main.free()
	var m: Node = await load_fresh(r.state)
	var b: Dictionary = m.model.get_building(sid)
	check(b.type == "storehouse" and b.size == Vector2i(4, 4) and b.origin == Vector2i(21, 22), "the 4x4 comes back unchanged")
	var s: Dictionary = m.model.get_building(small)
	check(s.type == "small_storehouse" and s.size == Vector2i(1, 1) and s.origin == Vector2i(27, 22), "a legacy Small storehouse comes back unchanged")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), wood_before), "no refund: a version 7 save is never migrated")
	check(no_overlap(m.model, m.catalog), "nothing overlaps")
	m.free()


func _test_open_ground() -> void:
	print("version 6 save, old Storehouse in open ground")
	var st: Dictionary = await base_state(100.0)
	var at := Vector2i(21, 22)
	var id := add_old(st, at)
	var wc := add_old(st, at + Vector2i(-1, 0), "woodcutter")   # touches the old Storehouse on its left
	st.building_hp[id] = [10, 5.0, 0.0]   # an old, damaged Storehouse
	var count: int = st.buildings.size()
	var r := roundtrip(st, 6)
	check(r.ok and r.version == 6, "a version 6 file reads")
	var m: Node = await load_fresh(r.state)
	await frames(2)
	var b: Dictionary = m.model.get_building(id)
	check(not b.is_empty() and b.type == "storehouse" and b.size == Vector2i(4, 4), "it is now a 4x4 Storehouse, same building id")
	check(m.model.get_all_buildings().size() == count, "no building dropped (%d)" % count)
	check(no_overlap(m.model, m.catalog), "nothing overlaps")
	var near := false
	for c in m.model.footprint(b.origin, b.size):
		near = near or (absi(c.x - at.x) <= 3 and absi(c.y - at.y) <= 3)
	check(near, "it stands within 3 tiles of the old tile (%s)" % str(b.origin))
	check(m.model.building_at(at) == id, "the old tile is covered by it (a 4x4 that contains the tile is preferred)")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), 105.0), "refund: 5 Wood (%s)" % m.economy.resources.get_amount("wood"))
	check(m.model.get_building(wc).type == "woodcutter" and m.economy.is_active(wc), "the Woodcutter that touched the old Storehouse still works (within 6 tiles of the new one)")
	check(m.building_hp.state[id].hp == m.building_hp.state[id].max and int(m.building_hp.state[id].max) == 80, "full HP of the new type (80)")
	check(is_equal_approx(m.economy.storage_capacity(), 100.0 + 200.0), "storage 100 + 200")
	# Saved again, it is a version 7 file that loads the same way.
	var r2 := roundtrip(m.collect_state())
	check(r2.ok and r2.version == 7, "saved again as version 7")
	m.free()
	var m2: Node = await load_fresh(r2.state)
	check(m2.model.get_building(id).origin == b.origin and m2.model.get_building(id).size == Vector2i(4, 4), "and loads to the same place (no second migration)")
	check(is_equal_approx(m2.economy.resources.get_amount("wood"), 105.0), "and no second refund")
	m2.free()


## First 9x9 area of free terrain; the origin of that area.
func free_area(main: Node) -> Vector2i:
	for y in range(2, main.model.height - 11):
		for x in range(2, main.model.width - 11):
			var ok := true
			for dy in 9:
				for dx in 9:
					ok = ok and main.model.in_bounds(Vector2i(x + dx, y + dy)) and main.model.terrain_at(Vector2i(x + dx, y + dy)) == ""
			if ok and not (x < 28 and y < 26 and x + 9 > 17 and y + 9 > 14):   # not on the Keep / House / Farm
				return Vector2i(x, y)
	return Vector2i(-1, -1)


func _test_wedged() -> void:
	print("version 6 save, old Storehouse wedged between other buildings")
	var probe: Node = await prep()
	var area := free_area(probe)
	probe.free()
	check(area.x >= 0, "found a free 9x9 area (%s)" % str(area))
	var st: Dictionary = await base_state(60.0)   # below the base cap, so the refund fits
	var at := area + Vector2i(4, 4)
	for dy in 9:   # a block of 1x1 Walls, 9x9 around the tile: no 4x4 fits within 3 tiles
		for dx in 9:
			var c := area + Vector2i(dx, dy)
			if c != at and c != at + Vector2i(1, 0):
				add_old(st, c, "wall")
	var wc := add_old(st, at + Vector2i(1, 0), "woodcutter")   # in the block, touching the old Storehouse
	var id := add_old(st, at)
	var count: int = st.buildings.size()
	var r := roundtrip(st, 6)
	var m: Node = await load_fresh(r.state)
	await frames(2)
	var b: Dictionary = m.model.get_building(id)
	check(b.type == "small_storehouse" and b.size == Vector2i(1, 1) and b.origin == at, "no room: the legacy Small storehouse, same tile")
	check(m.model.get_all_buildings().size() == count, "no building dropped (%d)" % count)
	check(no_overlap(m.model, m.catalog), "nothing overlaps")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), 60.0), "no refund when nothing was replaced")
	check(is_equal_approx(m.economy.storage_capacity(), 100.0 + 50.0), "it still adds +50 storage")
	check(m.economy.is_active(wc), "the Woodcutter next to it still works (the rule counts the legacy type)")
	check(m.economy.try_remove(at) == "" and m.model.building_at(at) == GridModel.NO_BUILDING, "it can still be removed")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), 65.0), "with a 5 Wood refund")
	m.free()


func _test_neighbours() -> void:
	print("version 6 save, two old Storehouses side by side")
	var st: Dictionary = await base_state(100.0)
	var a := add_old(st, Vector2i(21, 22))
	var b := add_old(st, Vector2i(22, 22))
	var c := add_old(st, Vector2i(33, 22))
	var count: int = st.buildings.size()
	var m: Node = await load_fresh(roundtrip(st, 6).state)
	await frames(2)
	for id in [a, b, c]:
		var info: Dictionary = m.model.get_building(id)
		check(info.type == "storehouse" and info.size == Vector2i(4, 4), "building %d is a 4x4 Storehouse" % id)
	check(m.model.get_all_buildings().size() == count and no_overlap(m.model, m.catalog), "three of them, nothing dropped, nothing overlaps")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), 115.0), "refund 3 x 5 Wood")
	check(m.model.count_by_type("storehouse") == 3 and m.model.count_by_type("small_storehouse") == 0, "three new, no legacy")
	m.free()


func _test_settlement() -> void:
	print("version 6 save, old Storehouse in a Settlement")
	var main: Node = await prep()
	place(main, "keep", Vector2i(22, 18))
	for id in main.caves.caves.map(func(x): return x.id):
		clear_cave(main, id)
	main.found_settlement(false)
	check(main.towns.size() == 2, "Settlement founded")
	main.towns[1].army.animate = false
	main.towns[1].caves.set_process(false)
	var why: String = main.towns[1].economy.try_place(main.catalog.get_type("outpost"), Vector2i(23, 19))   # Whispering Woods start tile
	check(why == "", "the Settlement's Outpost is placed (%s)" % why)
	var st: Dictionary = main.collect_state()
	st.stock["wood"] = 100.0
	main.free()
	var town: Dictionary = st.settlements[0]
	var outpost := Vector2i(-1, -1)
	for b in town.buildings:
		if b.type == "outpost":
			outpost = b.origin
	check(outpost.x >= 0, "the Settlement has its Outpost (%s)" % str(outpost))
	var at := outpost + Vector2i(3, 0)   # (test_settlements builds its Storehouse here too)
	var id := add_old(town, at)
	var count: int = town.buildings.size()
	var m: Node = await load_fresh(roundtrip(st, 6).state)
	await frames(2)
	var t2 = m.towns[1]
	var info: Dictionary = t2.model.get_building(id)
	check(info.type == "storehouse" and info.size == Vector2i(4, 4), "the Settlement's old Storehouse is a 4x4 now")
	check(t2.model.get_all_buildings().size() == count and no_overlap(t2.model, t2.catalog), "nothing dropped, nothing overlaps")
	check(is_equal_approx(m.economy.resources.get_amount("wood"), 105.0), "the refund goes to the realm stock (%s)" % m.economy.resources.get_amount("wood"))
	m.free()


func _test_unit() -> void:
	print("the replacement rule on its own (small grids)")
	var cat := CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	check(cat.get_type("storehouse").size == Vector2i(4, 4), "(catalog is the village one)")
	# Corner of a 10 x 10 map: a 4x4 that contains the tile fits.
	var m := GridModelScript.new(10, 10)
	var list := [{"id": 1, "type": "storehouse", "origin": Vector2i(9, 9)}]
	var rep: Dictionary = UpgradeScript.run(list, m, cat)
	check(rep.upgraded == 1 and rep.legacy == 0 and list[0].type == "storehouse", "corner tile: replaced")
	var o: Vector2i = list[0].origin
	check(o.x >= 0 and o.y >= 0 and o.x + 4 <= 10 and o.y + 4 <= 10 and Rect2i(o, Vector2i(4, 4)).has_point(Vector2i(9, 9)), "inside the map, covers the old tile (%s)" % str(o))
	# A 3 x 3 map: nothing fits.
	var small := GridModelScript.new(3, 3)
	list = [{"id": 1, "type": "storehouse", "origin": Vector2i(1, 1)}]
	rep = UpgradeScript.run(list, small, cat)
	check(rep.upgraded == 0 and rep.legacy == 1 and list[0].type == "small_storehouse" and list[0].origin == Vector2i(1, 1), "3x3 map: legacy, same tile")
	# Terrain blocks: a lake of water all around.
	var lake := GridModelScript.new(12, 12)
	for y in 12:
		for x in 12:
			if Vector2i(x, y) != Vector2i(5, 5):
				lake.set_terrain(Vector2i(x, y), "water")
	list = [{"id": 1, "type": "storehouse", "origin": Vector2i(5, 5)}]
	rep = UpgradeScript.run(list, lake, cat)
	check(rep.legacy == 1 and list[0].type == "small_storehouse", "surrounded by terrain: legacy")
	# Other buildings of the list are obstacles, other types are never touched.
	var m3 := GridModelScript.new(20, 20)
	list = [{"id": 1, "type": "house", "origin": Vector2i(4, 4)}, {"id": 2, "type": "storehouse", "origin": Vector2i(6, 5)},
		{"id": 3, "type": "farm", "origin": Vector2i(10, 10)}]
	rep = UpgradeScript.run(list, m3, cat)
	check(list[0].type == "house" and list[0].origin == Vector2i(4, 4) and list[2].type == "farm" and list[2].origin == Vector2i(10, 10), "other buildings untouched")
	var r2 := Rect2i(list[1].origin, Vector2i(4, 4))
	check(rep.upgraded == 1 and not r2.intersects(Rect2i(Vector2i(4, 4), Vector2i(2, 2))) and not r2.intersects(Rect2i(Vector2i(10, 10), Vector2i(2, 2))), "the new 4x4 avoids the House and the Farm (%s)" % str(r2))
	check(rep.refund.get("wood", 0) == 5, "refund counted: 5 Wood")
	# Deterministic: the same list gives the same answer.
	var again := [{"id": 1, "type": "house", "origin": Vector2i(4, 4)}, {"id": 2, "type": "storehouse", "origin": Vector2i(6, 5)},
		{"id": 3, "type": "farm", "origin": Vector2i(10, 10)}]
	UpgradeScript.run(again, GridModelScript.new(20, 20), cat)
	check(again[1].origin == list[1].origin, "deterministic")
