extends Node
## THROWAWAY performance spike (expanding-world chat). Not a test suite.
## Builds the real GridModel / Army / GridView(terrain + walkers) / Minimap at
## several world sizes and prints ms per operation, so the world cap can be
## chosen from numbers. Run:
##   godot --headless --path . res://tests/spike_world_perf.tscn -- --sizes=48x40,96x80,192x160,320x320,480x480
## In the browser the same scene is the main scene of a throwaway pck; results
## are printed to the console (SPIKE_ROW lines).

const CatalogScript := preload("res://scripts/building_catalog.gd")
const ArmyScript := preload("res://scripts/army.gd")
const GridViewScript := preload("res://scripts/grid_view.gd")
const MinimapScript := preload("res://scripts/minimap.gd")
const CavesScript := preload("res://scripts/caves.gd")
const CameraScript := preload("res://scripts/camera_rig.gd")

var rows: Array = []


func _ms(t0: int) -> float:
	return (Time.get_ticks_usec() - t0) / 1000.0


func _ready() -> void:
	var sizes := [Vector2i(48, 40), Vector2i(96, 80), Vector2i(192, 160), Vector2i(320, 320), Vector2i(480, 480)]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--sizes="):
			sizes = []
			for s in a.substr(8).split(","):
				var p := s.split("x")
				sizes.append(Vector2i(int(p[0]), int(p[1])))
	await _run(sizes)
	get_tree().quit(0)


func _run(sizes: Array) -> void:
	print("SPIKE engine=%s web=%s" % [Engine.get_version_info().string, OS.has_feature("web")])
	var catalog: BuildingCatalog = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	for sz in sizes:
		var r := {"size": "%dx%d" % [sz.x, sz.y], "tiles": sz.x * sz.y}
		var mem0 := OS.get_static_memory_usage()
		var t0 := Time.get_ticks_usec()
		var model := GridModel.new(sz.x, sz.y)
		var rng := RandomNumberGenerator.new()
		rng.seed = 7
		# ~10% of the land is lakes/rock in blobs, like a premade map.
		var blobs := int(sz.x * sz.y / 150)
		for i in blobs:
			var w := rng.randi_range(2, 6)
			var h := rng.randi_range(2, 5)
			var x := rng.randi_range(2, sz.x - w - 2)
			var y := rng.randi_range(2, sz.y - h - 2)
			if abs(x - sz.x / 2) < 8 and abs(y - sz.y / 2) < 8:
				continue
			for yy in range(y, y + h):
				for xx in range(x, x + w):
					model.set_terrain(Vector2i(xx, yy), "water" if i % 2 == 0 else "rock")
		r["model_ms"] = _ms(t0)
		# ~1 building per 40 tiles, up to 300 (a built-up kingdom in the middle)
		var placed := 0
		var house: Dictionary = catalog.get_type("house")
		var c := Vector2i(sz.x / 2, sz.y / 2)
		for k in 4000:
			if placed >= 300:
				break
			var o := c + Vector2i(rng.randi_range(-18, 18), rng.randi_range(-14, 14))
			if model.place("house", o, house.size) != 0:
				placed += 1
		r["buildings"] = placed

		var army = ArmyScript.new()
		t0 = Time.get_ticks_usec()
		army.setup(model, catalog)
		r["army_setup_ms"] = _ms(t0)          # first full nav build
		t0 = Time.get_ticks_usec()
		army.rebuild_nav_full()
		r["rebuild_nav_full_ms"] = _ms(t0)    # what every demolish / camp / door does
		# Placing one building today: only its own tiles go solid (cheap).
		t0 = Time.get_ticks_usec()
		model.place("house", c + Vector2i(30, 25), house.size)
		r["place_one_ms"] = _ms(t0)

		var view = GridViewScript.new()
		view.setup(model, catalog, "")
		add_child(view)
		add_child(army)
		view.army = army
		# walkers (villager path grid) rebuilds on every place/remove today
		t0 = Time.get_ticks_usec()
		view.walkers.rebuild()
		r["walkers_rebuild_ms"] = _ms(t0)

		# --- units: 50 soldiers + 50 burrowlings, 100 units
		var spots: Array[Vector2i] = army.free_tiles_near(Vector2i(c.x - 12, c.y), 50, [], null, 900, true)
		var foes: Array[Vector2i] = army.free_tiles_near(Vector2i(c.x + 12, c.y), 50, [], null, 900, true)
		var mine := []
		for t in spots:
			mine.append(army.spawn("melee", t))
		for t in foes:
			army.spawn("burrowling", t)
		army.animate = false
		# idle/fight tick: 40 steps of 0.05 s, report mean
		t0 = Time.get_ticks_usec()
		for i in 40:
			army.step(0.05)
		r["tick100_fight_ms"] = _ms(t0) / 40.0

		# --- path across the map, one unit, corner to corner-ish
		var a := Vector2i(2, 2)
		var b := Vector2i(sz.x - 3, sz.y - 3)
		while not army.walkable(a):
			a += Vector2i.ONE
		while not army.walkable(b):
			b -= Vector2i.ONE
		var u: Dictionary = army.spawn("melee", a)
		t0 = Time.get_ticks_usec()
		var path: Array = army.path_for(u, b)
		r["path_army_ms"] = _ms(t0)
		r["path_len"] = path.size()
		t0 = Time.get_ticks_usec()
		var wp: Array = view.walkers.path_between(a, b)
		r["path_walker_ms"] = _ms(t0)

		# --- 100 units all ordered across the map (orders = 100 path searches)
		t0 = Time.get_ticks_usec()
		army.order_move(mine, b)
		r["order100_ms"] = _ms(t0)
		t0 = Time.get_ticks_usec()
		for i in 20:
			army.step(0.05)
		r["tick100_march_ms"] = _ms(t0) / 20.0

		# --- redraw: terrain (whole map today) + buildings view
		await get_tree().process_frame
		t0 = Time.get_ticks_usec()
		view.terrain.queue_redraw()
		view.queue_redraw()
		await get_tree().process_frame
		r["redraw_full_ms"] = _ms(t0)

		# --- minimap refresh (all tiles) at 1 px/tile
		var terr := Territory.new(model, catalog)
		var caves = CavesScript.new()
		var cam = CameraScript.new()
		add_child(caves)
		add_child(cam)
		var mm = MinimapScript.new()
		mm.setup(model, catalog, terr, army, caves, cam)
		add_child(mm)
		t0 = Time.get_ticks_usec()
		mm._refresh_terrain()
		r["minimap_refresh_ms"] = _ms(t0)

		# --- save size/time of this state (terrain is never saved)
		var st := {"buildings": [], "army": army.save_state()}
		for id in model.get_all_buildings():
			var bi: Dictionary = model.get_building(id)
			st.buildings.append({"id": id, "type": bi.type, "origin": bi.origin})
		t0 = Time.get_ticks_usec()
		var txt := JSON.stringify(JSON.from_native(st))
		r["save_ms"] = _ms(t0)
		r["save_kb"] = txt.length() / 1024.0
		r["mem_mb"] = (OS.get_static_memory_usage() - mem0) / 1048576.0
		rows.append(r)
		print("SPIKE_ROW ", JSON.stringify(r))
		for n in [view, army, caves, cam, mm]:
			n.queue_free()
		await get_tree().process_frame
	print("SPIKE_DONE")
