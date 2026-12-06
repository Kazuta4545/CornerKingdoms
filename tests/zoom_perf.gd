extends "res://tests/test_base.gd"
## Frame work at 1x / 0.5x / 2x on a grown map with trees (needs a window, not
## --headless: a zoomed-out view draws up to 4x the tiles, and only the real
## renderer culls the chunks). Village mode, the Keep at (22, 18), the land
## grown `--level` times, a city of `--city` buildings, then 240 frames per zoom
## while the camera pans one tile a frame across the land.
## Work per frame = from this node's _process (priority -100000) to
## RenderingServer.frame_post_draw. Prints one line per zoom. Not a suite.
##   godot --path . -s res://tests/zoom_perf.gd -- --level=3 --city=200

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const FRAMES := 240

var level := 3
var city := 200
var main: Node
var _t := 0
var _on := false
var _work: Array = []


class First:
	extends Node
	var tree: SceneTree
	func _init(p_tree: SceneTree) -> void:
		tree = p_tree
		process_priority = -100000
	func _process(_delta: float) -> void:
		tree._t = Time.get_ticks_usec()


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level = int(a.substr(8))
		elif a.begins_with("--city="):
			city = int(a.substr(7))
	OS.low_processor_usage_mode_sleep_usec = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)   # frame time, not the frame cap
	SettingsStore.default_path = "user://zoom_perf.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	var first := First.new(self)
	root.add_child(first)
	RenderingServer.frame_post_draw.connect(_post_draw)
	main = await new_main()
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 99999.0
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	if main.get("growth") != null:
		for k in level:
			for c in main.caves.caves.map(func(x): return str(x.id)):
				clear_cave(main, c)
			main.growth.grow_next(false)
	var cat: BuildingCatalog = main.catalog
	main.territory.bonus = 999.0
	main.territory._dirty = true
	var spots: Array = []
	for y in range(4, 100):
		for x in range(4, 140):
			if spots.size() >= city:
				break
			if (x + y) % 3 != 0:
				continue
			spots.append(Vector2i(x, y))
	for c in spots:
		main.economy.try_place(cat.get_type("house"), c)
	main.territory.bonus = 0.0
	main.territory._dirty = true
	await frames(30)
	print("land %s (%d x %d tiles), %d buildings, %d trees, %d soldiers" %
		[main.model.bounds, main.model.width, main.model.height, main.model.occupied_count(),
		main.town.trees.trees.size() if main.town.trees != null else 0, main.army.units.size()])
	for z in [1.0, 0.5, 2.0]:
		main.camera.set_zoom_index(main.camera.index_of(z))
		main.camera.set_cam(main.model.origin * 16)
		_work.clear()
		_on = true
		for i in FRAMES:
			await process_frame
			main.camera.set_cam(main.camera.cam + Vector2i(8, 4))
		_on = false
		_report(z)
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	quit(0)


func _post_draw() -> void:
	if _on:
		_work.append((Time.get_ticks_usec() - _t) / 1000.0)


func _report(z: float) -> void:
	var w := _work.duplicate()
	w.sort()
	var sum := 0.0
	for v in w:
		sum += v
	var avg := sum / maxf(w.size(), 1)
	var p95: float = w[clampi(int(w.size() * 0.95), 0, w.size() - 1)] if not w.is_empty() else 0.0
	print("zoom %sx: %d frames, avg %.2f ms, p95 %.2f ms, max %.2f ms per frame (drawn world %s px)" %
		[z, w.size(), avg, p95, w.back() if not w.is_empty() else 0.0,
		Vector2(main.camera.visible_world())])
