extends SceneTree
## Screenshots of the builder (construction stage C2), on the meadow map: the
## builder carrying Wood to a House site, the builder working at it, and a site
## that says "Waiting for Wood". Needs a window, not --headless (the
## construction_shot.gd pattern; the run pops the window up for a second each).
##   godot --path . -s res://tests/builders_shot.gd -- --dir=C:/path/to/shots
## Writes <dir>/c2_carrying.png, c2_working.png and c2_waiting.png (the 256 px
## canvas).
##
## The view is the meadow's start area (the real game opens at tile 24, 40; the
## top-left of the map is a cave's no-build ring). Everything is placed in the
## 14 x 11 tiles the camera shows above the toolbar strip.

const ConstructionScript := preload("res://scripts/construction.gd")
const Village := preload("res://scripts/village.gd")

const CAM := Vector2i(16, 32)          ## top-left tile of the 16 x 16 window
const TILE := 16
const X0 := 18
const X1 := 29
const Y0 := 36
const Y1 := 43                          ## the toolbar covers the rows below

var main: Node
var dir := ""


func _initialize() -> void:
	_run.call_deferred()


# --- Placing, inside what the camera shows -----------------------------------

## The first spot where a site of `type_id` can really go (everything
## check_place says), at least `gap` tiles from `from`. It places it.
func place_of(type_id: String, from: Vector2i, gap: int) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type_id)
	for y in range(Y0, Y1):
		for x in range(X0, X1):
			var at := Vector2i(x, y)
			if not main.model.can_place(at, t.size):
				continue
			if from != Vector2i(-99, -99) and maxi(absi(at.x - from.x), absi(at.y - from.y)) < gap:
				continue
			if main.economy.try_place(t, at) == "":
				return at
	return Vector2i(-1, -1)


## The same for a building that must stand FINISHED at once (the Storehouse: a
## depot has to be up before the first trip).
func build_of(type_id: String, from: Vector2i, gap: int) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type_id)
	for y in range(Y0, Y1):
		for x in range(X0, X1):
			var at := Vector2i(x, y)
			if not main.model.can_place(at, t.size):
				continue
			if from != Vector2i(-99, -99) and maxi(absi(at.x - from.x), absi(at.y - from.y)) < gap:
				continue
			if main.economy.check_place(t, at) == "" and main.model.place(type_id, at, t.size) != GridModel.NO_BUILDING:
				return at
	return Vector2i(-1, -1)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://builders_shot.cfg"
	ConstructionScript.forced = 1
	Village.forced = 1   # the builder is a villager (and carriers give its routes)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)   # every clock is moved by hand below
	var e: Economy = main.economy
	e.base_storage = -1.0
	for id in e.resources.ids:
		e.resources.caps.erase(id)
		e.resources.stock[id] = 500.0
	e.base_population = 200
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(CAM * TILE)   # set_cam takes world px
	var keep_at := place_of("keep", Vector2i(-99, -99), 0)
	print("keep at ", keep_at)
	var store_at := build_of("storehouse", keep_at, 5)
	print("storehouse at ", store_at)
	e.jobs.pool = 2
	var site_at := place_of("house", store_at, 4)
	print("house site at ", site_at)
	var site: int = main.model.building_at(site_at)
	var b = main.view.builders
	# 1. On its way with a load.
	var t := 0.0
	while t < 60.0 and not b.carrying():
		main.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	print("carrying at %.1f s: %s" % [t, str(b.pos.round())])
	main.toolbar.set_status("Builder carrying Wood to a House site")
	await shot("c2_carrying.png")
	# 2. Working at the site (a few seconds of building behind it).
	t = 0.0
	while t < 120.0 and not (b.working_at(site) and float(main.town.construction.record_of(site).done) > 1.5):
		main.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	print("working: ", e.building_status(site))
	main._on_building_clicked(site)
	await shot("c2_working.png")
	# 3. A second site with no Wood left in the store: it says "Waiting for Wood".
	var wait_at := place_of("house", store_at, 2)
	var wait_id: int = main.model.building_at(wait_at)
	print("second house site at ", wait_at, " -> ", wait_id)
	e.resources.stock["wood"] = 0.0
	t = 0.0
	while t < 30.0 and main.town.construction.state_text(wait_id) != "Waiting for Wood":
		main.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	main._on_building_clicked(wait_id)
	print("its line: ", e.building_status(wait_id))
	await shot("c2_waiting.png")
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()


func shot(name: String) -> void:
	if dir == "":
		return
	main.view.queue_redraw()
	await create_timer(0.5, true, false, true).timeout   # let the window settle
	for _i in 4:
		await RenderingServer.frame_post_draw
		main.view.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + name)
	print("saved ", dir, "/", name)
