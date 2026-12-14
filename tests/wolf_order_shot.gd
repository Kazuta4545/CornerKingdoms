extends "res://tests/test_base.gd"
## Shots of the wolf's orders (Jamie, 2026-12-14; test_wolf_orders) on Green Meadow
## at 1x, trees on. Not a suite. Needs a window (not --headless):
##   godot --path . -s res://tests/wolf_order_shot.gd
## Writes screenshots/wolf_orders_<name>.png (and a 3x copy):
##   selected        desktop 256 x 256: the wolf picked (its ring), the status line
##   gather          desktop: gathering at the rock it was sent to, the Den panel's
##                   "Order: ..." line and the Back to job button live
##   attack          desktop: sent at a raider (the target mark under it)
##   phone_selected  iPhone 13 portrait 256 x 497: picked with a tap
##   phone_panel     iPhone 13 portrait: the Den panel with Command / Back to job

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const DT := 0.1

var main: Node
var wolf
var start := Vector2i(24, 40)
var den_at := Vector2i.ZERO


func advance(secs: float, stop: Callable = Callable()) -> bool:
	for _i in roundi(secs / DT):
		main.town.tick(DT)
		main.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


func _save(file: String) -> void:
	main.army.queue_redraw()
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png("res://screenshots/wolf_orders_%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/wolf_orders_%s_3x.png" % file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])


func set_canvas(win: Vector2i, dpr: float, touch := true) -> void:
	var p := PhoneLayout.plan(win, dpr, touch)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)


func rock_near(near: Vector2i) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d := INF
	for y in main.model.height:
		for x in main.model.width:
			var t := Vector2i(x, y)
			if main.model.terrain_at(t) != "rock" or not main.army.walkable(t + Vector2i(0, 1)):
				continue
			var d := Vector2(t).distance_to(Vector2(near))
			if d < best_d:
				best_d = d
				best = t
	return best


func _initialize() -> void:
	SettingsStore.default_path = "user://wolf_order_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 400.0
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	start = Vector2i(int(st[0]), int(st[1]))
	check(e.try_place(main.catalog.get_type("keep"), start - Vector2i(1, 1)) == "", "the Keep")
	check(e.try_place(main.catalog.get_type("storehouse"), start + Vector2i(-2, 4)) == "", "a Storehouse")
	var con = main.town.construction
	if con != null:
		for id in con.sites.keys():
			con._finish(int(id))
		main.town.set_builders_wanted(0)
	wolf = main.town.wolf
	den_at = start + Vector2i(4, 2)
	check(wolf.dig_den(den_at), "the Den")
	check(advance(60.0, func(): return str(wolf.unit().get("wtask", "")) == "sit"), "the wolf arrived")
	var den_px := Vector2(den_at * 16) + Vector2(16, 16)
	# 1. Selected: a click on it.
	main.camera.jump_to(wolf.unit().pos + Vector2(0, -20))
	main.show_message("", 0.0)
	await frames(2)
	click(MOUSE_BUTTON_LEFT, scr(wolf.unit().pos))
	await frames(2)
	check(wolf.selected, "selected by a click")
	motion(Vector2(250, 200))
	await _save("selected")
	# 2. Gather: a right click on the nearest rock, then the Den panel.
	var rock := rock_near(den_at)
	check(rock.x >= 0, "a rock (%s)" % rock)
	main.economy.resources.stock["stone"] = 100.0
	main.camera.jump_to(Vector2(rock * 16) + Vector2(8, 8))
	await frames(2)
	click(MOUSE_BUTTON_RIGHT, scr(Vector2(rock * 16) + Vector2(8, 8)))
	await frames(2)
	check(str(wolf.order.get("kind", "")) == "gather", "gathering (%s)" % str(wolf.order))
	check(advance(90.0, func(): return str(wolf.unit().get("wtask", "")) == "gather"), "at the rock")
	main.camera.jump_to(wolf.unit().pos + Vector2(0, -40))
	main.show_message("", 0.0)
	main._on_building_clicked(main.model.building_at(den_at))
	await frames(2)
	main.den_panel.refresh()
	motion(Vector2(250, 200))
	await _save("gather")
	main.den_panel.close()
	# 3. Attack: a raider out past the town, the wolf sent at it.
	wolf.select(true)
	var at: Vector2i = wolf.unit().goal + Vector2i(-6, 4)
	var tiles: Array[Vector2i] = main.army.free_tiles_near(at, 1, [])
	var r: Dictionary = main.army.spawn("orc", tiles[0])
	r.stun = 9999.0
	main.camera.jump_to(r.pos + Vector2(20, -20))
	await frames(2)
	click(MOUSE_BUTTON_RIGHT, scr(r.pos))
	await frames(2)
	check(str(wolf.order.get("kind", "")) == "attack", "attacking (%s)" % str(wolf.order))
	advance(4.0)
	main.camera.jump_to((r.pos + wolf.unit().pos) / 2.0)
	main.show_message("", 0.0)
	motion(Vector2(250, 200))
	await _save("attack")
	advance(40.0, func(): return not main.army.is_alive(r.uid))
	# 4. The phone: iPhone 13 portrait.
	await set_canvas(Vector2i(1170, 1992), 3.0)
	wolf.select(false)
	main.camera.jump_to(wolf.unit().pos + Vector2(0, -20))
	main.show_message("", 0.0)
	await frames(2)
	click(MOUSE_BUTTON_LEFT, scr(wolf.unit().pos))
	await frames(2)
	main._show_selection_status()
	check(wolf.selected, "phone: selected")
	await _save("phone_selected")
	main.camera.jump_to(den_px + Vector2(0, -30))
	main._on_building_clicked(main.model.building_at(den_at))
	await frames(2)
	main.den_panel.refresh()
	await _save("phone_panel")
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	finish("wolf order shots")
