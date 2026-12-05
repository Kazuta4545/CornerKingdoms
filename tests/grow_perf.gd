extends "res://tests/test_base.gd"
## Map growth, step 6 (growing map chat): frame time and the costs that grow
## with the map, measured natively (headless; drawing goes to the dummy
## renderer, so the GDScript side of every _draw is counted, the GPU is not).
## Village mode, the Keep at (22, 18), the map grown `--level` times with
## every cave cleared before each growth, as in a real game (works on commits
## without map growth too: then level 0), a city of `--city` buildings
## placed in a fixed pattern (the land bonus lets them stand anywhere).
## From level 5 the map's trees are generated too (they are off under `-s`
## unless forced); `--no-trees` gives the A/B run without them.
## Headless Godot sleeps ~6.9 ms a frame (it cannot draw); that sleep is
## switched off here, so a frame's time is its work. Prints one table. Not a
## suite: numbers, no pass / fail.
##   godot --headless --path . -s res://tests/grow_perf.gd -- --level=5 --city=300

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const FRAMES := 600

var level := 0
var city := 150
var no_trees := false


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level = int(a.substr(8))
		elif a.begins_with("--city="):
			city = int(a.substr(7))
		elif a == "--no-trees":
			no_trees = true
	OS.low_processor_usage_mode_sleep_usec = 0   # no headless sleep: frame time = work
	SettingsStore.default_path = "user://grow_perf.cfg"
	Village.forced = 1
	# Trees are part of the village world but OFF under `-s` (Trees.on() is false
	# when the main loop is a script), so a perf run used to measure a tree-free
	# map. Force them on from the 5th size, where the map is big enough for the
	# ~700 trees to matter.
	if level >= 5 and not no_trees:
		TreesScript.forced = 1
	var main: Node = await new_main()
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 99999.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	var grown := 0
	var grow_ms: Array = []
	if main.get("growth") != null:
		for k in level:
			# as in a real game: every cave of the land is cleared before it grows
			for c in main.caves.caves.map(func(x): return str(x.id)):
				clear_cave(main, c)
			var t0 := Time.get_ticks_usec()
			main.growth.grow_next(false)
			grow_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
			grown += 1
	var placed := build_city(main, city)
	await frames(30)
	var tree_n: int = main.town.trees.trees.size() if main.town.trees != null else 0
	var land: Rect2i = main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)
	var units: int = main.army.units.size()
	# 1. Frames while the game runs (camera still, then panning over the land).
	var idle := await frame_times(main, false)
	var pan := await frame_times(main, true)
	# 2. Building placed / removed: the call itself and the frame after it.
	var place_ms: Array = []
	var remove_ms: Array = []
	var spots := free_spots(main, 20)
	for c in spots:
		var t0 := Time.get_ticks_usec()
		main.economy.try_place(main.catalog.get_type("house"), c)
		await process_frame
		place_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	for c in spots:
		if main.model.building_at(c) == GridModel.NO_BUILDING:
			continue
		var t0 := Time.get_ticks_usec()
		main.economy.try_remove(c)
		await process_frame
		remove_ms.append((Time.get_ticks_usec() - t0) / 1000.0)
	# 3. Single costs.
	var t := Time.get_ticks_usec()
	main.army.rebuild_nav_full()
	var nav_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	main.view.walkers.rebuild()
	var walk_ms := (Time.get_ticks_usec() - t) / 1000.0
	t = Time.get_ticks_usec()
	main.hud.minimap.mark_dirty()
	main.hud.minimap._process(0.0)
	var mini_ms := (Time.get_ticks_usec() - t) / 1000.0
	var terr_ms := await redraw_ms(main, false)
	var water_ms := await redraw_ms(main, true)
	# 4. Loading this game (step 6, camps): Save, then what the pause menu's
	#    Load does (read and check the file, the old scene gone, a new Main
	#    that applies the state at the end of its _ready), and its first frame.
	var load_ms := -1.0
	if main.save_game("manual") == "":
		var t1 := Time.get_ticks_usec()
		var r: Dictionary = SaveGame.read(SaveGame.path_for("manual"))
		if r.ok:
			main.free()
			SaveGame.pending = {"state": r.state, "label": "grow_perf"}
			main = load("res://scenes/main.tscn").instantiate()
			root.add_child(main)
			await process_frame
			load_ms = (Time.get_ticks_usec() - t1) / 1000.0
	print("")
	print("grow_perf: level %d (%d grown), land %dx%d, %d buildings placed, %d units, %d trees" % [level, grown, land.size.x, land.size.y, placed, units, tree_n])
	print("| what | ms |")
	print("|---|---|")
	print("| frame, camera still: mean / p95 / max | %.2f / %.2f / %.2f |" % idle)
	print("| frame, camera panning: mean / p95 / max | %.2f / %.2f / %.2f |" % pan)
	print("| place a House + its frame: mean / max | %.2f / %.2f |" % [mean(place_ms), maxf_of(place_ms)])
	print("| remove a House + its frame: mean / max | %.2f / %.2f |" % [mean(remove_ms), maxf_of(remove_ms)])
	print("| army nav full rebuild | %.2f |" % nav_ms)
	print("| walkers grid rebuild | %.2f |" % walk_ms)
	print("| minimap full refresh | %.2f |" % mini_ms)
	print("| frame with the whole terrain drawn again (growth, load; before step 6 every water frame) | %.2f |" % terr_ms)
	print("| frame with a water frame change (step 6: water chunks only) | %.2f |" % water_ms)
	if not grow_ms.is_empty():
		print("| growth steps 1..%d | %s |" % [grow_ms.size(), " / ".join(grow_ms.map(func(x): return "%.0f" % x))])
	print("| load this game from its save (read + new scene + apply + first frame) | %.0f |" % load_ms)
	Village.forced = -1
	TreesScript.forced = -1
	quit(0)


## A fixed pattern of Houses, Farms, Woodcutters and Roads spreading out from
## the Keep, ring by ring, on free land (influence ignored).
func build_city(main: Node, n: int) -> int:
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var land: Rect2i = main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)
	var types := ["house", "farm", "house", "woodcutter", "road", "house"]
	var placed := 0
	var center := Vector2i(23, 19)
	for r in range(3, 200, 3):
		for y in range(center.y - r, center.y + r + 1, 3):
			for x in range(center.x - r, center.x + r + 1, 3):
				if placed >= n:
					break
				if maxi(absi(x - center.x), absi(y - center.y)) != r:
					continue   # only this ring
				var c := Vector2i(x, y)
				if not land.has_point(c):
					continue
				var tp: String = types[placed % types.size()]
				if main.economy.try_place(main.catalog.get_type(tp), c) == "":
					placed += 1
	main.territory.bonus = 0.0
	main.territory._dirty = true
	return placed


## Free 2x2 spots inside the real influence (no land bonus), nearest the Keep first.
func free_spots(main: Node, n: int) -> Array:
	var out: Array = []
	var house: Dictionary = main.catalog.get_type("house")
	for r in range(2, 80, 2):
		for y in range(19 - r, 19 + r + 1, 2):
			for x in range(23 - r, 23 + r + 1, 2):
				if out.size() >= n or maxi(absi(x - 23), absi(y - 19)) != r:
					continue
				var c := Vector2i(x, y)
				if main.economy.check_place(house, c) != "":
					continue
				var clash := false
				for o in out:
					if Rect2i(o, Vector2i(2, 2)).intersects(Rect2i(c, Vector2i(2, 2)).grow(1)):
						clash = true
				if not clash:
					out.append(c)
	return out


func frame_times(main: Node, panning: bool) -> Array:
	var ts: Array = []
	var land: Rect2i = main.model.bounds if main.model.get("bounds") != null else Rect2i(0, 0, main.model.width, main.model.height)
	var a := Vector2(land.position * 16)
	var b := Vector2(land.end * 16) - Vector2(256, 208)
	for i in FRAMES:
		if panning:
			var f := float(i) / FRAMES
			main.camera.set_cam(Vector2i(a.lerp(b, f)))
		var t0 := Time.get_ticks_usec()
		await process_frame
		ts.append((Time.get_ticks_usec() - t0) / 1000.0)
	ts.sort()
	return [mean(ts), ts[int(ts.size() * 0.95)], ts[-1]]


## The slowest of 5 frames in which the terrain is drawn again: all of it, or
## (`water_only`) what a water frame change draws. Before chunked drawing
## both were the whole terrain.
func redraw_ms(main: Node, water_only: bool) -> float:
	var terr = main.view.terrain
	var best := 0.0
	for i in 5:
		if water_only and terr.has_method("redraw_water"):
			terr.redraw_water()
		elif terr.has_method("redraw_all"):
			terr.redraw_all()
		else:
			terr.queue_redraw()
		var t0 := Time.get_ticks_usec()
		await process_frame
		best = maxf(best, (Time.get_ticks_usec() - t0) / 1000.0)
	return best


static func mean(a: Array) -> float:
	if a.is_empty():
		return 0.0
	var s := 0.0
	for x in a:
		s += x
	return s / a.size()


static func maxf_of(a: Array) -> float:
	var m := 0.0
	for x in a:
		m = maxf(m, x)
	return m
