extends SceneTree
## Screenshots of the builder crew (ALIVE stage 2), on the meadow map: three
## builders on a Market site and a House site, then the People panel open with
## its "Builders 3 - +" on the status row. Needs a window, not --headless (the
## builders_shot.gd pattern; xvfb-run in the cloud).
##   godot --path . -s res://tests/crew_shot.gd -- --dir=/abs/dir
## Writes <dir>/alive_s2_crew.png and alive_s2_panel.png (the 256 px canvas).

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


func place_of(type_id: String, from: Vector2i, gap: int, finished := false) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type_id)
	for y in range(Y0, Y1):
		for x in range(X0, X1):
			var at := Vector2i(x, y)
			if not main.model.can_place(at, t.size):
				continue
			if from != Vector2i(-99, -99) and maxi(absi(at.x - from.x), absi(at.y - from.y)) < gap:
				continue
			if finished:
				if main.economy.check_place(t, at) == "" and main.model.place(type_id, at, t.size) != GridModel.NO_BUILDING:
					return at
			elif main.economy.try_place(t, at) == "":
				return at
	return Vector2i(-1, -1)


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dir="):
			dir = a.substr(6)
	SettingsStore.default_path = "user://crew_shot.cfg"
	ConstructionScript.forced = 1
	Village.forced = 1
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.set_process(false)
	var e: Economy = main.economy
	e.base_storage = -1.0
	for id in e.resources.ids:
		e.resources.caps.erase(id)
		e.resources.stock[id] = 500.0
	e.base_population = 200
	main.territory.bonus = 99.0
	main.territory._dirty = true
	main.camera.set_cam(CAM * TILE)
	var keep_at := place_of("keep", Vector2i(-99, -99), 0)
	var store_at := place_of("storehouse", keep_at, 5, true)
	e.jobs.pool = 3
	main.town.set_builders_wanted(3)
	var market_at := place_of("market", store_at, 4)
	var house_at := place_of("house", store_at, 3)
	print("keep %s storehouse %s market %s house %s" % [keep_at, store_at, market_at, house_at])
	var b = main.view.builders
	var t := 0.0
	while t < 14.0:
		main.town.tick(1.0 / 60.0)
		t += 1.0 / 60.0
	var states := []
	for m in b.crew:
		states.append("%s@%d" % [m.state, m.site])
	print("crew after %.0f s: %s" % [t, str(states)])
	main.toolbar.set_status("Three builders at two sites")
	await shot("alive_s2_crew.png")
	main.village.people_panel.open() if main.village.people_panel.has_method("open") else main.village.people_panel.show()
	main.village.people_panel.refresh()
	await shot("alive_s2_panel.png")
	ConstructionScript.forced = -1
	Village.forced = -1
	quit()


func shot(name: String) -> void:
	if dir == "":
		return
	main.view.queue_redraw()
	await create_timer(0.5, true, false, true).timeout
	for _i in 4:
		await RenderingServer.frame_post_draw
		main.view.queue_redraw()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir + "/" + name)
	print("saved ", dir, "/", name)
