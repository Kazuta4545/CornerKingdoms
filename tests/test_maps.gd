extends "res://tests/test_base.gd"
## The 20 maps: every one loads, is 48x64, has a known biome whose art
## exists, a Keep that fits at the start, 2-5 caves that each have a dungeon
## and can be reached on foot (map objects count as breakable), the nearest
## cave reachable without breaking anything, and objects on free tiles. Then
## map objects: solid until broken, right click breaks them, reward paid
## once, paths re-open, HP bar only when hurt, enemies ignore them.
##   godot --headless --path . -s res://tests/test_maps.gd

const PATH := "user://test_maps.cfg"
const ART := ["ground_1", "ground_2", "ground_3", "ground_4", "ground_5", "liquid_0", "liquid_1",
	"rock_1", "rock_2", "decor_1", "decor_2", "decor_3"]


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_catalog()
	_test_catalog_dir()
	await _test_every_map()
	await _test_objects()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("map tests")


func _test_catalog() -> void:
	var ids: Array = MapCatalog.ids()
	check(ids.size() == 3, "3 maps listed (%d)" % ids.size())
	check(ids[0] == "meadow" and MapCatalog.DEFAULT_ID == "meadow", "map 1 is Meadow, the default")
	check(ids.has("glacier_teeth") and ids.has("ashfall_caldera"), "one ice map and one volcano map: %s" % str(ids))
	var biomes := {}
	for id in ids:
		biomes[MapCatalog.load_map(id).get("biome", "")] = true
	for b in ["meadow", "tundra", "volcanic"]:
		check(biomes.has(b), "a %s map exists" % b)
	check(biomes.size() == 3, "%d different biomes" % biomes.size())
	# Jamie (2026-12-12): on every played map the caves get harder left to right,
	# the leftmost the easiest, the rightmost the hardest (enemies over all waves).
	var unsorted := []
	for id in ids:
		var caves: Array = MapCatalog.load_map(id).get("caves", []).duplicate()
		caves.sort_custom(func(a, b): return int(a.tile[0]) < int(b.tile[0]))
		var sizes: Array = caves.map(func(c): return Array(c.waves).reduce(func(s, w): return s + int(w), 0))
		for i in range(1, sizes.size()):
			if sizes[i] <= sizes[i - 1]:
				unsorted.append("%s %s" % [id, str(sizes)])
				break
	check(unsorted.is_empty(), "caves get harder left to right on every map %s" % str(unsorted))
	var missing := []
	for b in biomes:
		if b == "meadow":
			continue
		for f in ART:
			if not ResourceLoader.exists("res://assets/sprites/terrain/%s/%s.png" % [b, f]):
				missing.append("%s/%s" % [b, f])
		for m in 16:
			if not ResourceLoader.exists("res://assets/sprites/terrain/%s/shore_%d.png" % [b, m]):
				missing.append("%s/shore_%d" % [b, m])
	check(missing.is_empty(), "every biome has its ground, liquid, shore, rock and decor art %s" % str(missing.slice(0, 5)))
	var obj_missing := []
	for t in ["rock", "crate", "barrel", "door"]:
		for f in ["0", "1", "w"]:
			if not ResourceLoader.exists("res://assets/sprites/objects/%s_%s.png" % [t, f]):
				obj_missing.append("%s_%s" % [t, f])
	check(obj_missing.is_empty(), "object art: whole, cracked and flash %s" % str(obj_missing))
	var with_objects := ids.filter(func(i): return not MapCatalog.load_map(i).get("objects", []).is_empty())
	check(with_objects.size() >= 1 and with_objects.size() < ids.size(), "objects on several maps, not all (%d)" % with_objects.size())
	var kinds := {}
	for i in ids:
		for o in MapCatalog.load_map(i).get("objects", []):
			kinds[o.type] = true
	# The crate lives only on grevcrag_pass, which is kept on disk for the door and
	# object tests but is no longer in the New game list (Jamie, 2026-12-07).
	for o in MapCatalog.load_map("greycrag_pass").get("objects", []):
		kinds[o.type] = true
	check(kinds.has("rock") and kinds.has("crate") and kinds.has("barrel") and kinds.has("door"), "all 4 object types used %s" % str(kinds.keys()))


## MapCatalog's folder and list: the game reads res://data/maps by default; the
## map editor's Play points `dir` / `index` at a user:// folder and forgets the
## cache, so the next read comes from the file the editor just wrote.
func _test_catalog_dir() -> void:
	const TMP := "user://test_maps_dir/"
	var shipped: Array = MapCatalog.ids()
	check(MapCatalog.dir == MapCatalog.DIR and MapCatalog.index == MapCatalog.INDEX,
		"the catalog reads the game's own folder and list by default")
	check(shipped.size() == 3 and shipped[0] == "meadow", "the default list is the shipped three")
	DirAccess.make_dir_recursive_absolute(TMP)
	for f in DirAccess.get_files_at(TMP):
		DirAccess.remove_absolute(TMP + f)
	# A copy of one real map under a new id, and a list naming it.
	var text := FileAccess.get_file_as_string("res://data/maps/greycrag_pass.json")
	var map = JSON.parse_string(text)
	DirAccess.make_dir_recursive_absolute(TMP)
	_write(TMP + "islet.json", text)
	_write(TMP + "maps.json", '{\n  "info": "a suite list",\n  "maps": [\n    "islet"\n  ]\n}\n')
	MapCatalog.dir = TMP
	MapCatalog.index = TMP + "maps.json"
	MapCatalog.forget()
	check(MapCatalog.ids() == ["islet"], "the redirected list is read after forget() (%s)" % str(MapCatalog.ids()))
	var got: Dictionary = MapCatalog.load_map("islet")
	check(str(got.get("name", "")) == str(map.get("name", "?")),
		"the redirected folder's map is read after forget() (%s)" % str(got.get("name", "")))
	check(got.get("caves", []).size() == map.get("caves", []).size(), "and it is the real map's data")
	check(MapCatalog.load_map("meadow").is_empty(), "a map the redirected folder does not hold is not found")
	MapCatalog.pending_new = "nowhere"
	check(MapCatalog.take_pending() == MapCatalog.DEFAULT_ID, "an unknown New game id still falls back to meadow")
	# Back to the game's own folder: the shipped list and map again.
	MapCatalog.dir = MapCatalog.DIR
	MapCatalog.index = MapCatalog.INDEX
	MapCatalog.forget()
	check(MapCatalog.ids() == shipped, "back to defaults: the shipped three again (%s)" % str(MapCatalog.ids()))
	check(str(MapCatalog.load_map("meadow").get("id", "")) == "meadow", "back to defaults: meadow loads")


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


## 8-way flood fill like the army (no corner cutting); "object" counts as
## walkable when `objects_ok`.
func reach(model: GridModel, start: Vector2i, objects_ok: bool) -> Dictionary:
	var ok := func(c: Vector2i) -> bool:
		if not model.in_bounds(c):
			return false
		var k := model.terrain_at(c)
		return k == "" or (objects_ok and k == "object")
	var seen := {start: true}
	var q: Array[Vector2i] = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
				Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or not ok.call(n):
				continue
			if d.x != 0 and d.y != 0 and (not ok.call(c + Vector2i(d.x, 0)) or not ok.call(c + Vector2i(0, d.y))):
				continue
			seen[n] = true
			q.append(n)
	return seen


func _test_every_map() -> void:
	var problems := []
	for id in MapCatalog.ids():
		MapCatalog.pending_new = id
		var main: Node = await new_main()
		var m: Dictionary = main.map_data
		var why := []
		if main.map_id != id:
			why.append("loaded %s" % main.map_id)
		if main.model.width != 48 or main.model.height != 64:
			why.append("size")
		if main.biome.is_empty():
			why.append("unknown biome")
		var st: Array = m.get("start_camera_tile", [24, 32])
		var keep_at := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
		var kp: String = main.economy.check_place(main.catalog.get_type("keep"), keep_at)
		if kp != "":
			why.append("Keep at start: " + kp)
		var n: int = main.caves.caves.size()
		if n < 2 or n > 5:
			why.append("%d caves" % n)
		var raid_source: Dictionary = main.caves.raid_source
		if raid_source.is_empty():
			why.append("no northern raid cave")
		elif raid_source.tile.y >= 16:
			why.append("northern raid cave is too far south")
		else:
			for dy in 2:
				for dx in 2:
					if main.model.terrain_at(raid_source.tile + Vector2i(dx, dy)) != "cave":
						why.append("northern raid cave terrain")
		var from := Vector2i(int(st[0]), int(st[1]) + 2)
		var all := reach(main.model, from, true)
		var free := reach(main.model, from, false)
		if not raid_source.is_empty():
			var exits: Array[Vector2i] = []
			for dy in range(-1, 3):
				for dx in range(-1, 3):
					var at: Vector2i = raid_source.tile + Vector2i(dx, dy)
					if main.model.in_bounds(at) and all.has(at):
						exits.append(at)
			if exits.is_empty():
				why.append("northern raid cave has no reachable exit")
		var kc := Vector2(st[0], st[1]) + Vector2(0.5, 0.5)
		var nearest: Dictionary = {}
		for c in main.caves.caves:
			if main.dungeons.def_for(c.id).is_empty():
				why.append("no dungeon under " + c.id)
			var ring := []
			for dy in range(-1, 3):
				for dx in range(-1, 3):
					ring.append(c.tile + Vector2i(dx, dy))
			c["_ring"] = ring
			if not ring.any(func(r): return all.has(r)):
				why.append("cave %s unreachable" % c.id)
			if nearest.is_empty() or c.center.distance_to(kc) < nearest.center.distance_to(kc):
				nearest = c
		if not nearest.is_empty() and not nearest._ring.any(func(r): return free.has(r)):
			why.append("nearest cave needs an object broken")
		if main.map_objects.objects.size() != m.get("objects", []).size():
			why.append("objects skipped")
		for o in main.map_objects.objects:
			if main.model.terrain_at(o.tile) != "object" or not main.army.is_alive(o.uid):
				why.append("object %s not set up" % o.type)
		if main.view.terrain.biome != str(main.biome.get("ground", "")):
			why.append("terrain view biome")
		if not why.is_empty():
			problems.append("%s: %s" % [id, "; ".join(why)])
		main.queue_free()
		await frames(2)
	for p in problems:
		print("  ", p)
	check(problems.is_empty(), "all %d maps load and pass the map rules (%d with problems)" % [MapCatalog.ids().size(), problems.size()])


func _test_objects() -> void:
	MapCatalog.pending_new = "greycrag_pass"
	var main: Node = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	var mo = main.map_objects
	var door: Dictionary = mo.object_at(Vector2i(31, 19))
	var crate: Dictionary = mo.object_at(Vector2i(24, 10))
	check(door.type == "door" and crate.type == "crate", "Greycrag Pass has its door and crate")
	check(not main.army.walkable(door.tile) and main.army.astar.is_point_solid(door.tile), "door tile solid for soldiers")
	var east := Vector2i(36, 19)
	var west := Vector2i(26, 19)
	var p0: Array = main.army.astar.get_id_path(west, east)
	check(p0.is_empty(), "the wall + door block the pass (no path east)")
	check(main.economy.check_place(main.catalog.get_type("road"), door.tile) != "", "can't build on an object")
	var du: Dictionary = main.army.get_unit(door.uid)
	check(du.side == "neutral" and du.get("static", false) and du.hp == 40, "door: neutral, still, 40 HP")
	check(not main.army._bar_shown(du), "no HP bar while whole")
	main.set_difficulty(200)
	check(main.army.get_unit(door.uid).max_hp == 40, "difficulty doesn't scale objects")
	main.set_difficulty(100)
	# Soldiers never auto-attack objects; a right click does.
	var s: Array = main.army.spawn_party("melee", 3, Vector2i(28, 19))
	for i in 40:
		main.army.step(0.1)
	check(main.army.get_unit(door.uid).hp == 40, "idle soldiers next to the door leave it alone")
	main.army._select(s, false)
	var order: String = main.army.order_at(Vector2(door.tile * 16) + Vector2(8, 4))
	check(order == "attack", "right click on the door = attack it")
	var t := 0.0
	var hurt_bar := false
	while main.army.is_alive(door.uid) and t < 60.0:
		main.army.step(0.1)
		t += 0.1
		var u: Dictionary = main.army.get_unit(door.uid)
		if not u.is_empty() and u.hp < u.max_hp and main.army._bar_shown(u):
			hurt_bar = true
	check(hurt_bar, "HP bar shows once it's hurt")
	check(not main.army.is_alive(door.uid) and door.broken, "the door breaks (%.1f s)" % t)
	check(main.model.terrain_at(door.tile) == "" and not main.army.astar.is_point_solid(door.tile), "its tile opens")
	check(not main.army.astar.get_id_path(west, east).is_empty(), "path through the pass re-opens")
	check(main.toolbar._status.text == "Old Door broken!", "status: %s" % main.toolbar._status.text)
	# Crate pays its reward once.
	var wood_before: float = main.economy.resources.get_amount("wood")
	var crate_unit: Dictionary = main.army.get_unit(crate.uid).duplicate()
	main.army.damage(main.army.get_unit(crate.uid), 999, {})
	check(crate.broken and is_equal_approx(main.economy.resources.get_amount("wood"), wood_before + 8.0), "crate: +8 Wood")
	check(main.toolbar._status.text == "Crate broken! +8W", "status: %s" % main.toolbar._status.text)
	main.army.unit_died.emit(crate_unit)   # a second death report pays nothing
	check(is_equal_approx(main.economy.resources.get_amount("wood"), wood_before + 8.0), "reward paid only once")
	# Enemies ignore objects (no auto target, no fight back).
	var rock: Dictionary = mo.object_at(Vector2i(31, 35))
	var e: Dictionary = main.army.spawn("burrowling", rock.tile + Vector2i(-1, 0))
	for i in 30:
		main.army.step(0.1)
	check(main.army.get_unit(rock.uid).hp == 20 and e.order == "idle", "an enemy next to a rock ignores it")
	# Save state: broken list.
	check(mo.save_state() == [0, 2], "save: broken objects by index %s" % str(mo.save_state()))
	main.queue_free()
	await frames(2)
	MapCatalog.pending_new = "greycrag_pass"
	var m2: Node = await new_main()
	m2.map_objects.load_state([0])
	check(m2.map_objects.objects[0].broken and m2.model.terrain_at(Vector2i(31, 19)) == ""
		and not m2.army.astar.is_point_solid(Vector2i(31, 19)), "load: a broken door stays open")
	m2.queue_free()
	await frames(2)
