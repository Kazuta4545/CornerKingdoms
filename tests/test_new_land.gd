extends "res://tests/test_base.gd"
## Map growth, the new land (growing map chat; scripts/land_gen.gd and
## data/growth.json). Each step brings its own caves (3, 4, 4, 5, 5), a camp
## where one fits, lakes, rocks and map objects, in the home map's biome,
## harder each step (x1.2 ... x2.0, waves +1 every 2 steps, rewards +25%).
## Checked: the new caves exist, can be cleared and pay; their leash holds no
## building, stays apart from every other cave and keeps the Keep rule; nothing
## lands within 3 tiles of the old land, so no building is walled in; every
## new cave can be reached on foot; clearing them grows the land again; the
## same game gives the same land; all 20 maps grow 5 times by these rules.
##   godot --headless --path . -s res://tests/test_new_land.gd

const PATH := "user://test_new_land.cfg"
const Village := preload("res://scripts/village.gd")
const FIX := "res://tests/fixtures/"


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	await _test_caves_and_difficulty()
	await _test_rules_next_to_a_town()
	await _test_objects_and_camps()
	await _test_same_land()
	await _test_all_maps()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("new land tests")


func prep(map_id := "") -> Node:
	if map_id != "":
		MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.research.set_process(false)
	main.dungeons.set_process(false)
	main.economy.base_storage = -1.0   # no storage cap: rewards are paid in full
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 5000.0
	return main


func keep_at_start(main: Node) -> void:
	var st: Array = main.map_data.get("start_camera_tile", [24, 20])
	var at := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	var why: String = main.economy.try_place(main.catalog.get_type("keep"), at)
	if why != "":
		print("  keep at %s: %s" % [at, why])


## Distance (tiles) from point `p` to the nearest tile centre of rectangle `r`.
static func dist_to_rect(p: Vector2, r: Rect2i) -> float:
	var dx := maxf(maxf(r.position.x + 0.5 - p.x, 0.0), p.x - (r.end.x - 0.5))
	var dy := maxf(maxf(r.position.y + 0.5 - p.y, 0.0), p.y - (r.end.y - 0.5))
	return Vector2(dx, dy).length()


## Tiles reachable on foot from `start` over the land: lakes, rocks, caves and
## camp halls block; map objects can be broken; buildings are ignored.
static func reach(model: GridModel, start: Vector2i) -> Dictionary:
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var c: Vector2i = queue.pop_back()
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var n: Vector2i = c + d
			if seen.has(n) or not model.in_bounds(n):
				continue
			var k := model.terrain_at(n)
			if k != "" and k != "object":
				continue
			seen[n] = true
			queue.append(n)
	return seen


## Every rule for the caves, terrain and objects of step `k` (old = the land
## before it). Returns "" or the first broken rule.
func land_ok(main: Node, k: int, old: Rect2i, caves_before: int) -> String:
	var m: GridModel = main.model
	var land: Rect2i = m.bounds
	var strip := old.grow(3)
	var want: int = [3, 4, 4, 5, 5][k - 1]
	var news: Array = main.caves.caves.slice(caves_before)
	if news.size() != want:
		return "step %d: %d caves, wanted %d" % [k, news.size(), want]
	var keep_id: int = main.territory.keep_id()
	var kc := Vector2.ZERO
	if keep_id != GridModel.NO_BUILDING:
		var ki: Dictionary = m.get_building(keep_id)
		kc = Vector2(ki.origin) + Vector2(ki.size) / 2.0
	var start: Vector2i = Vector2i(kc) if keep_id != GridModel.NO_BUILDING else Vector2i(24, 20)
	var seen := reach(m, start)
	for c in news:
		var rect := Rect2i(c.tile, Vector2i(2, 2))
		if not land.encloses(rect) or rect.intersects(strip):
			return "cave %s at %s: not on the new land past the strip" % [c.id, c.tile]
		var edge := mini(mini(rect.position.x - land.position.x, land.end.x - rect.end.x), mini(rect.position.y - land.position.y, land.end.y - rect.end.y))
		if edge > 6:
			return "cave %s: %d tiles from the outer edge" % [c.id, edge]
		for info in m.get_all_buildings().values():
			if dist_to_rect(c.center, Rect2i(info.origin, info.size)) <= float(c.leash_radius):
				return "cave %s: a building inside its leash" % c.id
		for o in main.caves.caves:
			if o != c and c.center.distance_to(o.center) < float(c.leash_radius) + float(o.leash_radius) - 0.01:
				return "cave %s: leash overlaps %s" % [c.id, o.id]
		if keep_id != GridModel.NO_BUILDING and c.center.distance_to(kc) < 8.0 + float(c.leash_radius) + 2.0:
			return "cave %s: breaks the Keep rule" % c.id
		var ok := false
		for y in range(rect.position.y - 1, rect.end.y + 1):
			for x in range(rect.position.x - 1, rect.end.x + 1):
				if seen.has(Vector2i(x, y)):
					ok = true
		if not ok:
			return "cave %s at %s: not reachable on foot" % [c.id, c.tile]
	# Lakes, rocks and objects of this step: on the new land, off the strip.
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var t := Vector2i(x, y)
			if old.has_point(t):
				continue
			var kind := m.terrain_at(t)
			if kind != "" and strip.has_point(t):
				return "%s at %s within 3 tiles of the old land" % [kind, t]
	return ""


func _test_caves_and_difficulty() -> void:
	print("the new caves: numbers, clearing, rewards, difficulty")
	var main: Node = await prep()
	keep_at_start(main)
	main.growth.grow_next(false)
	var news: Array = main.caves.caves.slice(3)
	check(news.size() == 3, "step 1 brings 3 caves")
	check(news.all(func(c): return is_equal_approx(float(c.mult), 1.2)), "their enemies are x1.2")
	var c0: Dictionary = news[0]
	check(Array(c0.waves) == [3, 4] and Array(news[1].waves) == [3, 4, 5] and Array(news[2].waves) == [4, 5, 5],
		"step 1 waves: the map patterns (+0)")
	check(c0.reward == {"stone": 38, "gold": 25}, "rewards +25%% (%s)" % str(c0.reward))
	main.caves.spawn_wave(c0)
	var e: Dictionary = main.army.get_unit(int(c0.alive[0]))
	var base := int(main.army.defs[e.kind].hp)
	check(int(e.get("mult", 0) * 100) == 120 and e.max_hp == roundi(base * 1.2), "an enemy of the new land: HP x1.2 (%d of %d)" % [e.max_hp, base])
	check(main.army.damage_of(e) == roundi(int(main.army.defs[e.kind].damage) * 1.2), "and damage x1.2")
	main.set_difficulty(150)
	check(e.max_hp == roundi(base * 1.2 * 1.5), "the difficulty slider multiplies on top (x1.8)")
	main.set_difficulty(100)
	check(e.max_hp == roundi(base * 1.2), "and back")
	var stone: float = main.economy.resources.get_amount("stone")
	clear_cave(main, str(c0.id))
	check(c0.cleared and is_equal_approx(main.economy.resources.get_amount("stone"), stone + 38.0), "a new cave can be cleared and pays its reward")
	var w: Node2D = main.dungeons.world(str(c0.id))
	check(w != null and is_equal_approx(w.army.enemy_scale, 1.2), "its dungeon is x1.2 too")
	for k in range(2, 6):
		main.growth.grow_next(false)
	var last: Array = main.caves.caves.slice(19)
	check(last.size() == 5 and last.all(func(c): return is_equal_approx(float(c.mult), 2.0)), "step 5: 5 caves, x2.0")
	check(Array(last[0].waves) == [5, 6] and Array(last[2].waves) == [6, 7, 7], "step 5 waves +2 (%s, %s)" % [str(last[0].waves), str(last[2].waves)])
	main.free()


func _test_rules_next_to_a_town() -> void:
	print("next to a town built out to the old edges (real version 7 save)")
	var r := SaveGame.read(FIX + "v7_village_all_caves.json")
	SaveGame.pending = {"state": r.state, "label": "test", "scale": 1}
	var main: Node = await new_main()
	main.army.animate = false
	main.caves.set_process(false)
	await frames(2)
	check(main.growth.level == 1, "the save grew once on loading")
	var err := land_ok(main, 1, Rect2i(0, 0, 48, 40), 3)
	check(err == "", "step 1 keeps every rule (%s)" % err)
	# No building of the old land is walled in: each one keeps a walkable tile next to it.
	var walled := 0
	for info in main.model.get_all_buildings().values():
		var free := false
		for y in range(info.origin.y - 1, info.origin.y + info.size.y + 1):
			for x in range(info.origin.x - 1, info.origin.x + info.size.x + 1):
				var t := Vector2i(x, y)
				if main.model.in_bounds(t) and main.army.walkable(t):
					free = true
		if not free and not main.catalog.get_type(info.type).has("wall"):
			walled += 1
	check(walled == 0, "no building is walled in (%d)" % walled)
	for k in range(2, 6):
		var old: Rect2i = main.model.bounds
		var n: int = main.caves.caves.size()
		main.growth.grow_next(false)
		err = land_ok(main, k, old, n)
		check(err == "", "step %d keeps every rule (%s)" % [k, err])
	main.free()


func _test_objects_and_camps() -> void:
	print("map objects, lakes, rocks and camps of the new land")
	var main: Node = await prep()
	keep_at_start(main)
	var objects0: int = main.map_objects.objects.size()
	var camps0: int = main.town.camps.camps.size()
	main.growth.grow_next(false)
	var step: Dictionary = main.growth.steps[0]
	var objs: Array = main.map_objects.objects.slice(objects0)
	check(objs.size() >= 2 and objs.size() <= 4 and objs.size() == step.objects.size(), "2-4 map objects (%d)" % objs.size())
	check(objs.all(func(o): return not Rect2i(0, 0, 48, 40).grow(3).has_point(o.tile) and main.model.terrain_at(o.tile) == "object"),
		"on the new land, off the strip")
	check(objs.all(func(o): return main.army.get_unit(o.uid).get("object", -1) == o.index), "each one has its still unit")
	var o0: Dictionary = objs[0]
	main.army.kill(main.army.get_unit(o0.uid))
	check(o0.broken and main.model.terrain_at(o0.tile) == "", "an object of the new land breaks like any other")
	check(step.water.size() >= 1 and step.rock.size() >= 1, "lakes and rocks (%d, %d)" % [step.water.size(), step.rock.size()])
	check(main.view.terrain.biome == str(main.biome.get("ground", "")), "drawn in the home map's biome")
	var news: Array = main.town.camps.camps.slice(camps0)
	check(news.size() == 1, "one camp on the new land")
	if news.size() == 1:
		var c: Dictionary = news[0]
		check(not Rect2i(0, 0, 48, 40).intersects(Rect2i(c.origin, Vector2i(2, 2))), "its hall stands on the new land")
		check(is_equal_approx(float(c.get("mult", 1.0)), 1.2), "its guards are x1.2")
		var guards: Array = main.town.camps.guards(c)
		check(guards.size() == 6 and guards.all(func(g): return is_equal_approx(float(g.get("mult", 1.0)), 1.2)), "6 guards with the multiplier")
		var g0: Dictionary = guards[0]
		check(g0.max_hp == roundi(int(g0.base_hp) * 1.2), "a guard's HP is x1.2")
		var ids: Array = main.town.camps.camps.map(func(x): return str(x.id))
		var unique := {}
		for id in ids:
			unique[id] = true
		check(unique.size() == ids.size(), "camp ids are unique (%s)" % str(ids))
	main.free()


func _test_same_land() -> void:
	print("the same game gives the same land; another map another land")
	var steps: Array = []
	for i in 2:
		var main: Node = await prep()
		keep_at_start(main)
		main.growth.grow_next(false)
		main.growth.grow_next(false)
		steps.append(main.growth.steps.duplicate(true))
		main.free()
	check(steps[0] == steps[1], "two identical games: identical land")
	var other: Node = await prep("whispering_woods")
	keep_at_start(other)
	other.growth.grow_next(false)
	check(other.growth.steps[0] != steps[0][0], "Whispering Woods gets other land")
	check(other.growth.steps[0].caves.all(func(c): return str(c.id).begins_with("g1_")), "its cave ids follow the same pattern")
	other.free()


func _test_all_maps() -> void:
	print("all 20 maps grow 5 times by the rules")
	var bad: Array = []
	var counts := {}
	for id in MapCatalog.ids():
		var main: Node = await prep(str(id))
		keep_at_start(main)
		for k in range(1, 6):
			var old: Rect2i = main.model.bounds
			var n: int = main.caves.caves.size()
			main.growth.grow_next(false)
			var err := land_ok(main, k, old, n)
			if err != "":
				bad.append("%s %s" % [id, err])
		counts[id] = main.caves.caves.size()
		main.free()
	check(bad.is_empty(), "every map, every step keeps the rules (%s)" % str(bad.slice(0, 4)))
	check(counts.size() == 20, "20 maps grown")
