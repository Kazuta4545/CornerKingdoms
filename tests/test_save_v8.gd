extends "res://tests/test_base.gd"
## Save version 8 (growing map chat). The home map grows (map_growth.gd) and
## the land of every step is saved under "growth" (bounds, lakes, rocks, map
## objects, caves), so a load never depends on the land generator and a
## building on new land always fits. Older saves load as the first map
## (level 0); one whose home caves are all cleared grows once right after
## loading (village mode: the trigger). Settlements are gone (Jamie, 4c): an
## old save's Settlements are read but not loaded, the home city comes back
## whole. tests/fixtures/ holds real version 7 files written by the old game
## (origin/main 7e8c974). Nothing may overlap and no home building may be lost.
## Uses user://test_save_v8*.
##   godot --headless --path . -s res://tests/test_save_v8.gd

const PATH := "user://test_save_v8.cfg"
const FILE := "user://test_save_v8_file.json"   ## its own save file: no clash with the suites that share test_savegame.json
const FIX := "res://tests/fixtures/"
const Village := preload("res://scripts/village.gd")
const EDGE_BUILDINGS := [Vector2i(0, 0), Vector2i(46, 38), Vector2i(0, 37), Vector2i(30, 39), Vector2i(35, 39),
	Vector2i(47, 10), Vector2i(47, 13)]


func _initialize() -> void:
	SettingsStore.default_path = PATH
	_cleanup()
	check(SaveGame.VERSION == 17, "save version is 17")
	Village.forced = 0
	await _test_plain()
	Village.forced = 1
	await _test_plain_village()
	await _test_basic()
	await _test_all_caves()
	await _test_settlements()
	await _test_older()
	await _test_round_trips()
	await _test_army_split()
	await _test_broken()
	Village.forced = -1
	_cleanup()
	finish("save v8 tests")


func _cleanup() -> void:
	for p in [PATH, FILE, "user://test_achievements.json"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _quiet(m: Node) -> void:
	m.set_process(false)
	m.army.animate = false
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.research.set_process(false)
	m.dungeons.set_process(false)


func prep() -> Node:
	var main: Node = await new_main()
	_quiet(main)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 3000.0
	return main


func load_fresh(state: Dictionary) -> Node:
	SaveGame.pending = {"state": state, "label": "Loaded save (test)", "scale": 1}
	var m: Node = await new_main()
	_quiet(m)
	await frames(2)   # a growth after loading happens at the end of a frame
	return m


## Write `st` as a file of `version` and read it the way a Load does.
func roundtrip(st: Dictionary, version := SaveGame.VERSION) -> Dictionary:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	f.store_string(JSON.stringify({"game": "Corner Kingdoms", "version": version, "saved_at": "2026-12-04 12:00:00",
		"play_time": 5.0, "state": JSON.from_native(st)}))
	f.close()
	return SaveGame.read(FILE)


func fixture(name: String) -> Dictionary:
	return SaveGame.read(FIX + name + ".json")


## [id, type, origin] of every saved building, sorted by id.
static func saved_list(buildings: Array) -> Array:
	var out: Array = []
	for b in buildings:
		out.append([int(b.id), str(b.type), Vector2i(b.origin)])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## The same for a live model.
static func model_list(model: GridModel) -> Array:
	var out: Array = []
	var all := model.get_all_buildings()
	for id in all:
		out.append([int(id), str(all[id].type), Vector2i(all[id].origin)])
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out


## No two buildings share a tile, every size is the catalog's, and no building
## stands on terrain (lake, rock, cave, object, camp hall).
func no_overlap(model: GridModel, cat: BuildingCatalog) -> bool:
	var seen := {}
	for info in model.get_all_buildings().values():
		var t := cat.get_type(info.type)
		if t.is_empty() or t.size != info.size:
			return false
		for c in model.footprint(info.origin, info.size):
			if seen.has(c) or model.terrain_at(c) != "" or not model.in_bounds(c):
				return false
			seen[c] = true
	return true


## Every tile's terrain inside `r`, as one string (compares two worlds).
static func terrain_sig(model: GridModel, r: Rect2i) -> String:
	var parts := PackedStringArray()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var k := model.terrain_at(Vector2i(x, y))
			if k != "":
				parts.append("%d,%d:%s" % [x, y, k])
	return ";".join(parts)


static func cave_sig(caves_node: Node) -> Array:
	var out: Array = []
	for c in caves_node.caves:
		out.append([str(c.id), Vector2i(c.tile), bool(c.cleared), Array(c.waves), float(c.get("mult", 1.0))])
	return out


static func object_sig(objs: Node) -> Array:
	return objs.objects.map(func(o): return [o.index, str(o.type), Vector2i(o.tile), bool(o.broken)])


func _test_plain() -> void:
	print("without village mode: an old file loads as it was, and nothing grows")
	var r := fixture("v7_plain")
	check(r.ok and r.version == 7, "the plain version 7 fixture reads (%s)" % r.get("error", ""))
	if not r.ok:
		return
	var m: Node = await load_fresh(r.state)
	check(model_list(m.model) == saved_list(r.state.buildings), "every building is back")
	check(m.growth != null and m.growth.level == 0 and m.model.bounds == Rect2i(0, 0, 48, 64), "the first map, 48 x 64")
	var st: Dictionary = m.collect_state()
	check(not st.has("growth"), "a game without village mode writes no growth key")
	var r2 := roundtrip(st)
	check(r2.ok and r2.version == SaveGame.VERSION, "saved again as the current version")
	m.free()
	# Even with every cave cleared, nothing grows outside village mode.
	var ra := fixture("v7_village_all_caves")
	var m2: Node = await load_fresh(ra.state)
	check(m2.growth.level == 0 and m2.model.bounds == Rect2i(0, 0, 48, 64), "all caves cleared but no village mode: no growth")
	check(model_list(m2.model) == saved_list(ra.state.buildings), "and every building is back")
	m2.free()


## The shipped game always runs with village mode on (village.gd `on()`), and there
## the Storehouse is 2x2. A version 7 file was written while it was 1x1, so the
## Woodcutter beside it no longer fits: it must move or the Storehouse must fall
## back to the legacy 1x1, never vanish.
func _test_plain_village() -> void:
	print("a version 7 save from the 1x1 Storehouse days loads whole in village mode")
	var r := fixture("v7_plain")
	check(r.ok and r.version == 7, "the plain version 7 fixture reads (%s)" % r.get("error", ""))
	if not r.ok:
		return
	var m: Node = await load_fresh(r.state)
	var all: Dictionary = m.model.get_all_buildings()
	check(all.size() == 5, "5 of 5 buildings are on the map (%d)" % all.size())
	var woodcutter := false
	for info in all.values():
		if str(info.type) == "woodcutter":
			woodcutter = true
	check(woodcutter, "the Woodcutter is on the map")
	check(no_overlap(m.model, m.catalog), "nothing overlaps and no building stands on terrain")
	m.free()


func _test_basic() -> void:
	print("a version 7 village save (one cave of three cleared)")
	var r := fixture("v7_village_basic")
	check(r.ok and r.version == 7, "the fixture reads (%s)" % r.get("error", ""))
	if not r.ok:
		return
	var m: Node = await load_fresh(r.state)
	check(m.growth.level == 0 and m.model.bounds == Rect2i(0, 0, 48, 64), "level 0, the 48 x 64 map")
	check(model_list(m.model) == saved_list(r.state.buildings), "every building is back with its id, type and tile (%d)" % r.state.buildings.size())
	check(no_overlap(m.model, m.catalog), "nothing overlaps")
	check(m.towns.size() == 1, "one city")
	check(cave_sig(m.caves).map(func(c): return c[2]) == [true, false, false], "Mossy Hollow cleared, the other two not")
	m.free()


func _test_all_caves() -> void:
	print("a version 7 save whose home caves are all cleared grows once after loading")
	var r := fixture("v7_village_all_caves")
	check(r.ok and r.version == 7, "the fixture reads (%s)" % r.get("error", ""))
	if not r.ok:
		return
	var m: Node = await load_fresh(r.state)
	var g: Node = m.growth
	check(g.level == 1, "level 1 after loading (%d)" % g.level)
	check(m.model.bounds == Rect2i(-12, -10, 72, 84), "the land is 72 x 84 from (-12, -10) (%s)" % m.model.bounds)
	check(model_list(m.model) == saved_list(r.state.buildings), "every building is back with its id, type and tile")
	check(no_overlap(m.model, m.catalog), "nothing overlaps and no building stands on terrain")
	for t in EDGE_BUILDINGS:
		check(m.model.building_at(t) != GridModel.NO_BUILDING, "the building at the old edge %s is still there" % t)
	var old := Rect2i(0, 0, 48, 64)
	var caves: Array = cave_sig(m.caves)
	check(caves.size() == 6 and caves.slice(0, 3).all(func(c): return c[2]), "the 3 old caves are still cleared, 3 new ones came (%d)" % caves.size())
	var news := caves.slice(3)
	check(news.all(func(c): return not c[2] and str(c[0]).begins_with("g1_")), "the new caves are not cleared (ids g1_*)")
	check(news.all(func(c): return not old.intersects(Rect2i(c[1], Vector2i(2, 2))) and m.model.bounds.encloses(Rect2i(c[1], Vector2i(2, 2)))),
		"every new cave is on the new land")
	var strip_ok := true
	for y in range(-3, 67):
		for x in range(-3, 51):
			var c := Vector2i(x, y)
			if old.has_point(c):
				continue
			if m.model.terrain_at(c) != "":
				strip_ok = false
	check(strip_ok, "no lake, rock, object or cave within 3 tiles of the old edge")
	check(m.toolbar._status.text.contains("The land grows"), "the message says the land grows ('%s')" % m.toolbar._status.text)
	# Saved again: version 8 with one step; loading that does not grow again.
	var st: Dictionary = m.collect_state()
	check(st.has("growth") and int(st.growth.level) == 1 and st.growth.steps.size() == 1, "the new save holds the step")
	var r2 := roundtrip(st)
	check(r2.ok and r2.version == SaveGame.VERSION, "it reads back as the current version (%s)" % r2.get("error", ""))
	var m2: Node = await load_fresh(r2.state)
	check(m2.growth.level == 1 and m2.model.bounds == m.model.bounds, "loaded again: still level 1 (the new caves are not cleared)")
	check(model_list(m2.model) == model_list(m.model) and no_overlap(m2.model, m2.catalog), "same buildings, nothing overlaps")
	check(terrain_sig(m2.model, m2.model.bounds) == terrain_sig(m.model, m.model.bounds), "the same terrain on every tile")
	check(cave_sig(m2.caves) == cave_sig(m.caves), "the same caves")
	m2.free()
	m.free()


func _test_settlements() -> void:
	print("a version 7 save with 2 Settlements: the home city comes back, the Settlements do not")
	var r := fixture("v7_village_settlements")
	check(r.ok and r.version == 7, "the fixture reads (%s)" % r.get("error", ""))
	if not r.ok:
		return
	check(r.state.get("settlements", []).size() == 2, "the fixture really has 2 Settlements")
	var m: Node = await load_fresh(r.state)
	check(m.towns.size() == 1, "one city")
	check(model_list(m.model) == saved_list(r.state.buildings), "every home building is back (%d)" % r.state.buildings.size())
	check(no_overlap(m.model, m.catalog), "nothing overlaps")
	check(m.model.count_by_type("outpost") == 0, "no Outpost anywhere")
	var stock: Dictionary = m.economy.resources.stock
	check(absf(stock.food - 61.0) < 1.0 and absf(stock.wood - 74.0) < 1.0 and absf(stock.stone - 52.0) < 1.0
		and absf(stock.gold - 33.0) < 1.0, "the shared stock is kept (%s)" % str(stock))
	check(m.growth.level == 1, "its home caves were all cleared, so it grows once")
	check(m.toolbar._status.text.contains("Settlements"), "the message tells the Settlements are gone ('%s')" % m.toolbar._status.text)
	var st: Dictionary = m.collect_state()
	check(not st.has("settlements") and not st.has("view_town") and not st.has("unlocked"), "a new save has no Settlement keys")
	m.free()


func _test_older() -> void:
	print("the same games written as versions 1 to 6 still load")
	var rb := fixture("v7_village_basic")
	var ra := fixture("v7_village_all_caves")
	for version in [6, 5, 4, 3, 2, 1]:
		var r := roundtrip(rb.state.duplicate(true), version)
		check(r.ok and r.version == version, "v%d: reads (%s)" % [version, r.get("error", "")])
		if not r.ok:
			continue
		var m: Node = await load_fresh(r.state)
		var want: Array = saved_list(rb.state.buildings).filter(func(b): return b[1] != "storehouse")
		var got: Array = model_list(m.model).filter(func(b): return b[1] != "storehouse")
		check(got == want and m.model.get_all_buildings().size() == rb.state.buildings.size(),
			"v%d: every building is back (the old 1x1 Storehouse rule may move a Storehouse)" % version)
		check(no_overlap(m.model, m.catalog) and m.growth.level == 0, "v%d: nothing overlaps, level 0" % version)
		m.free()
		var r2 := roundtrip(ra.state.duplicate(true), version)
		var m2: Node = await load_fresh(r2.state)
		check(m2.growth.level == 1 and no_overlap(m2.model, m2.catalog) and m2.model.get_all_buildings().size() == ra.state.buildings.size(),
			"v%d with every cave cleared: grows once, nothing overlaps, nothing lost" % version)
		m2.free()


## A Road on a free tile near the corner of the newest land (the land bonus
## lets it stand outside the ring, as in the grid-input tests).
func road_on_new_land(m: Node, k: int) -> Vector2i:
	var b: Rect2i = m.model.bounds
	m.territory.bonus = 400.0
	m.territory._dirty = true
	var at := Vector2i(-99999, -99999)
	for d in range(0, 30):
		for c in [b.position + Vector2i(4 + d, 4), b.position + Vector2i(4, 4 + d), b.end - Vector2i(5 + d, 5)]:
			if at.x == -99999 and m.model.is_free(c) and m.economy.try_place(m.catalog.get_type("road"), c) == "":
				at = c
	m.territory.bonus = 0.0
	m.territory._dirty = true
	check(at.x != -99999, "level %d: a Road stands on the new land at %s" % [k, at])
	return at


func _test_round_trips() -> void:
	print("version 8 round trips at every size")
	var m: Node = await prep()
	m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 24))
	m.economy.try_place(m.catalog.get_type("house"), Vector2i(18, 24))
	var sizes := [Vector2i(48, 64), Vector2i(72, 84), Vector2i(96, 104), Vector2i(120, 124), Vector2i(144, 144), Vector2i(168, 164)]
	var roads: Array = []
	for k in 6:
		if k > 0:
			check(m.growth.grow_next(false), "grow to level %d" % k)
			roads.append(road_on_new_land(m, k))
		check(m.growth.level == k and m.model.bounds.size == sizes[k] and m.model.bounds.position == -Vector2i(12, 10) * k,
			"level %d: %s" % [k, m.model.bounds])
		var st: Dictionary = m.collect_state()
		check(st.has("growth") == (k > 0), "level %d: a growth key only once grown" % k)
		var r := roundtrip(st)
		check(r.ok and r.version == SaveGame.VERSION, "level %d: reads back (%s)" % [k, r.get("error", "")])
		if not r.ok:
			continue
		var m2: Node = await load_fresh(r.state)
		check(m2.growth.level == k and m2.model.bounds == m.model.bounds, "level %d: same level and land" % k)
		check(model_list(m2.model) == model_list(m.model), "level %d: same buildings (%d)" % [k, m.model.get_all_buildings().size()])
		check(roads.all(func(t): return m2.model.building_at(t) != GridModel.NO_BUILDING), "level %d: the Roads on new land are back" % k)
		check(no_overlap(m2.model, m2.catalog), "level %d: nothing overlaps" % k)
		check(terrain_sig(m2.model, m2.model.bounds) == terrain_sig(m.model, m.model.bounds), "level %d: same terrain on every tile" % k)
		check(cave_sig(m2.caves) == cave_sig(m.caves), "level %d: same caves (%d)" % [k, m.caves.caves.size()])
		check(object_sig(m2.map_objects) == object_sig(m.map_objects), "level %d: same map objects (%d)" % [k, m.map_objects.objects.size()])
		var camps_a: Array = m.town.camps.camps.map(func(c): return [str(c.id), c.origin])
		var camps_b: Array = m2.town.camps.camps.map(func(c): return [str(c.id), c.origin])
		check(camps_a == camps_b, "level %d: same camps (%d)" % [k, camps_a.size()])
		if k == 2:
			# The same file without village mode: the land still comes back, so no building is dropped.
			Village.forced = 0
			var m3: Node = await load_fresh(r.state)
			check(m3.growth.level == 2 and m3.model.bounds == m.model.bounds and model_list(m3.model) == model_list(m.model),
				"level 2 file without village mode: same land, every building back")
			m3.free()
			Village.forced = 1
		m2.free()
	check(not m.growth.grow_next(false) and m.growth.level == 5, "a 6th growth does nothing")
	m.free()


## An old save's armies of 20 (a version 14 file, or a hand-edited one) load as
## armies of 10, and no soldier is lost: one army of 20 -> two of 10; 4 x 20 ->
## 8 x 10; 5 x 20 -> 8 x 10 plus 20 free. The state is made by hand on top of a
## real one, because a save written today can never carry a 20-man flag.
func _test_army_split() -> void:
	print("an old save's armies of 20 load as armies of 10")
	for c in [[1, 20, 2, 0], [4, 20, 8, 0], [5, 20, 8, 20]]:
		var armies_n: int = c[0]
		var size: int = c[1]
		var want_flags: int = c[2]
		var want_free: int = c[3]
		var m: Node = await prep()
		var b: Rect2i = m.model.bounds
		var start := Vector2i((b.position.x + b.end.x) / 2, (b.position.y + b.end.y) / 2)
		var tiles: Array = m.army.free_tiles_near(start, armies_n * size, [], null, 3000, true)
		for t in tiles:
			m.army.spawn("melee", t)
		var total: int = m.army.soldiers().filter(func(u): return u.side == "player").size()
		check(total == armies_n * size, "%d x %d: %d soldiers are saved (%d)" % [armies_n, size, armies_n * size, total])
		var st: Dictionary = m.collect_state()
		var spots: Array = m.army.free_tiles_near(start, armies_n, [], null, 900, true)
		var fl := []
		for k in armies_n:
			fl.append({"id": 100 + k, "kind": "melee", "tile": spots[k],
				"colour": str(m.armies.COLOURS[k]), "pending": 0})
		var i := 0
		for u in st.army.units:
			if str(u.get("side", "")) == "player" and str(u.get("kind", "")) == "melee":
				u["army"] = 100 + i / size   # an army of `size` men each
				i += 1
		st.flags = {"flags": fl, "next": 100 + armies_n}
		m.free()
		var r := roundtrip(st)
		check(r.ok, "%d x %d: the file reads (%s)" % [armies_n, size, r.get("error", "")])
		if not r.ok:
			continue
		var m2: Node = await load_fresh(r.state)
		var a: Armies = m2.armies
		var in_armies := 0
		var over := 0
		var kinds_ok := true
		for f in a.flags:
			var n: int = a.count_of(int(f.id))
			in_armies += n
			if n > a.MAX_ARMY:
				over += 1
			if str(f.kind) != "melee":
				kinds_ok = false
		check(a.flags.size() == want_flags,
			"%d x %d: %d armies come back (%d)" % [armies_n, size, want_flags, a.flags.size()])
		check(over == 0, "%d x %d: no army holds more than %d (%d over)" % [armies_n, size, a.MAX_ARMY, over])
		check(kinds_ok, "%d x %d: every split army is the same kind" % [armies_n, size])
		var colours := {}
		for f in a.flags:
			colours[str(f.colour)] = true
		check(colours.size() == a.flags.size(), "%d x %d: no two armies share a colour (%d of %d)" %
			[armies_n, size, colours.size(), a.flags.size()])
		var after: int = in_armies + a.free_count("melee")
		check(after == total, "%d x %d: no soldier is lost (%d in armies + %d free = %d, was %d)" %
			[armies_n, size, in_armies, a.free_count("melee"), after, total])
		check(a.free_count("melee") == want_free, "%d x %d: %d soldiers load free (%d)" %
			[armies_n, size, want_free, a.free_count("melee")])
		check(m2.army.soldiers().filter(func(u): return u.side == "player").size() == total,
			"%d x %d: the map still has every soldier (%d)" %
			[armies_n, size, m2.army.soldiers().filter(func(u): return u.side == "player").size()])
		m2.free()


func _test_broken() -> void:
	print("a broken growth key is refused")
	var m: Node = await prep()
	m.economy.try_place(m.catalog.get_type("keep"), Vector2i(22, 24))
	m.growth.grow_next(false)
	var good: Dictionary = m.collect_state()
	m.free()
	check(roundtrip(good).ok, "the good file reads")
	var cases := {
		"level 6": func(s): s.growth.level = 6,
		"level 2 with one step": func(s): s.growth.level = 2,
		"bounds that do not hold the map": func(s): s.growth.steps[0].bounds = [0, 0, 10, 10],
		"a lake with 3 numbers": func(s): s.growth.steps[0].water = [[1, 2, 3]],
		"a cave without a tile": func(s): s.growth.steps[0].caves = [{"id": "g1_0"}],
		"growth is text": func(s): s.growth = "abc",
	}
	for label in cases:
		var st: Dictionary = good.duplicate(true)
		cases[label].call(st)
		var r := roundtrip(st)
		check(not r.ok and r.error == "Save file is broken", "%s: refused (%s)" % [label, r.get("error", "read ok")])
