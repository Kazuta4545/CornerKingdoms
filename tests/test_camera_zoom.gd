extends "res://tests/test_base.gd"
## Camera zoom: the scroll wheel over the map steps the camera through
## data/camera.json (0.5x / 1x / 2x), a two-finger pinch does the same on a
## touch screen. Everything that turns screen into world pixels must follow:
## map clicks and placing, the selection box, camera key / edge scrolling
## (speed in screen px), the land-edge clamp, the minimap's view rectangle and
## the portrait phone layout's 256 x 256 map area. UI must NOT zoom.
##   godot --headless --path . -s res://tests/test_camera_zoom.gd

const PhoneLayout := preload("res://scripts/phone_layout.gd")
var main: Node


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	main = await new_main()
	cam = main.camera
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	await test_data()
	await test_wheel_steps()
	await test_settings_remember()
	await test_anchor_point()
	await test_click_places_after_zoom()
	await test_edges_at_each_zoom()
	await test_scroll_in_screen_px()
	await test_minimap_rect()
	await test_wheel_over_ui()
	await test_ui_not_scaled()
	await test_pinch()
	await test_portrait_half()
	await test_dungeon()
	finish("camera zoom tests")


func wheel(up: bool, p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.position = p
	e.global_position = p
	e.pressed = true
	e.factor = 1.0
	root.push_input(e)


## World pixel under window pixel `p` (the camera's own conversion).
func world_at(p: Vector2) -> Vector2:
	return Vector2(cam.cam) + p / cam.zoom_factor()


## Window pixel of world pixel `w` at the current zoom.
func screen_of(w: Vector2) -> Vector2:
	return (w - Vector2(cam.cam)) * cam.zoom_factor()


func index_of(z: float) -> int:
	return cam.index_of(z)


func touch(i: int, p: Vector2, pressed: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = pressed
	Input.parse_input_event(e)
	await frames(1)


func drag(i: int, p: Vector2, rel: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = rel
	Input.parse_input_event(e)
	await frames(1)


func test_data() -> void:
	var text := FileAccess.get_file_as_string("res://data/camera.json")
	var data = JSON.parse_string(text)
	check(data is Dictionary and data.get("steps", []) == [0.5, 1.0, 2.0],
		"data/camera.json holds the fixed steps 0.5 / 1 / 2 (%s)" % [data])
	check(cam.steps.size() == 3 and is_equal_approx(float(cam.steps[0]), 0.5)
		and is_equal_approx(float(cam.steps[2]), 2.0), "the camera reads its steps from that file (%s)" % [cam.steps])
	check(is_equal_approx(cam.zoom_factor(), 1.0) and cam.zoom_index == index_of(1.0),
		"a fresh game starts at 1x, the old view (%s)" % cam.zoom_factor())


func test_wheel_steps() -> void:
	cam.set_cam(Vector2i(300, 250))
	await frames(1)
	var want := [[false, 0.5], [false, 0.5], [true, 1.0], [true, 2.0], [true, 2.0]]
	var ok := true
	for s in want:
		wheel(s[0], Vector2(128, 128))
		await frames(1)
		if not is_equal_approx(cam.zoom_factor(), s[1]):
			ok = false
			print("  wheel %s -> zoom %s, want %s" % ["up" if s[0] else "down", cam.zoom_factor(), s[1]])
	check(ok, "wheel down/up steps 1 -> 0.5 -> 0.5 (clamped) -> 1 -> 2 -> 2 (clamped)")
	cam.set_zoom_index(index_of(1.0))
	check(is_equal_approx(cam.zoom_factor(), 1.0) and cam.zoom.is_equal_approx(Vector2.ONE),
		"back to 1x: the Camera2D's own zoom is 1 (%s)" % cam.zoom)


func test_settings_remember() -> void:
	cam.set_zoom_index(index_of(0.5))
	var cfg := ConfigFile.new()
	var ok: bool = cfg.load(SettingsStore.default_path) == OK
	check(ok and is_equal_approx(float(cfg.get_value("game", "zoom", 0.0)), 0.5),
		"a zoom step is written to settings.cfg ([game] zoom = %s)" % cfg.get_value("game", "zoom", null))
	var again := SettingsStore.new(SettingsStore.default_path)
	check(again.load_file() and is_equal_approx(again.zoom, 0.5),
		"and a fresh SettingsStore reads it back (%s)" % again.zoom)
	cam.set_zoom_index(index_of(1.0))


func test_anchor_point() -> void:
	for z in [2.0, 0.5, 1.0]:
		cam.set_zoom_index(index_of(1.0))
		cam.set_cam(Vector2i(200, 200))
		await frames(1)
		var p := Vector2(180, 140)
		var before := world_at(p)
		cam.set_zoom_index(index_of(z), p)
		await frames(1)
		var after := world_at(p)
		check(is_equal_approx(cam.zoom_factor(), z) and after.distance_to(before) <= 1.0,
			"zooming to %sx keeps the world point under the mouse (%s -> %s)" % [z, before, after])


func test_click_places_after_zoom() -> void:
	main.economy.resources.stock["wood"] = 400.0
	main.economy.resources.stock["stone"] = 400.0
	main.economy.resources.stock["gold"] = 400.0
	main.economy.resources.stock["food"] = 400.0
	main.territory.bonus = 99.0
	main.territory._dirty = true
	# 0.5x: the Keep tool in hand, a click at half the pixels puts it on the start tile (24, 40).
	cam.set_zoom_index(index_of(0.5))
	cam.set_cam(Vector2i(188, 444))
	await frames(1)
	main.toolbar.type_selected.emit(main.catalog.get_type("keep"))
	await frames(1)
	var tile_a := Vector2i(24, 40)
	var p := screen_of(Vector2(tile_a * 16) + Vector2(4, 4))
	motion(p)
	await frames(1)
	check(main.view.hover_cell == tile_a, "0.5x: hover at window %s is tile %s (%s)" % [p, tile_a, main.view.hover_cell])
	click(MOUSE_BUTTON_LEFT, p)
	await frames(1)
	var id: int = main.model.building_at(tile_a)
	check(id != 0 and main.model.get_building(id).type == "keep",
		"0.5x: a click at window %s builds the Keep on tile %s" % [p, tile_a])
	# 2x: a House click lands on the tile under the cursor too.
	cam.set_zoom_index(index_of(2.0))
	cam.set_cam(Vector2i(260, 600))
	await frames(1)
	main.toolbar.type_selected.emit(main.catalog.get_type("house"))
	await frames(1)
	var tile_b := Vector2i(18, 40)
	p = screen_of(Vector2(tile_b * 16) + Vector2(8, 8))
	check(p.x >= 0 and p.x < 256 and p.y >= 0 and p.y < 208, "2x: the test point %s is on the map" % p)
	motion(p)
	await frames(1)
	check(main.view.hover_cell == tile_b, "2x: hover at window %s is tile %s (%s)" % [p, tile_b, main.view.hover_cell])
	click(MOUSE_BUTTON_LEFT, p)
	await frames(1)
	id = main.model.building_at(tile_b)
	check(id != 0 and main.model.get_building(id).type == "house",
		"2x: a click at window %s builds the House on tile %s" % [p, tile_b])
	# Selection box: a screen drag covers twice the world pixels at 0.5x.
	for r in main.army.soldiers():
		main.army.remove_unit(r)
	main.army.clear_selection()
	main.toolbar.type_selected.emit({})
	cam.set_zoom_index(index_of(0.5))
	cam.set_cam(Vector2i.ZERO)
	await frames(1)
	var u: Dictionary = main.army.spawn("melee", Vector2i(20, 20))
	var u2: Dictionary = main.army.spawn("melee", Vector2i(24, 22))
	await frames(1)
	button(MOUSE_BUTTON_LEFT, Vector2(140, 140), true)
	motion(Vector2(250, 250))
	check(main.army.box_rect == Rect2(),
		"0.5x: a drag draws no selection box any more (%s)" % main.army.box_rect)
	button(MOUSE_BUTTON_LEFT, Vector2(250, 250), false)
	check(not u.selected and not u2.selected, "0.5x: a drag selects no soldier")
	main.army.kill(u)
	main.army.kill(u2)
	motion(Vector2(128, 100))


func test_edges_at_each_zoom() -> void:
	var ok := true
	for z in [0.5, 1.0, 2.0]:
		cam.set_zoom_index(index_of(z))
		var zf: float = float(z)
		var vis: Vector2 = Vector2(256, 208) / zf
		var want := Vector2i(roundi(48 * 16 - vis.x), roundi(64 * 16 - vis.y))
		if cam.max_cam() != want:
			ok = false
			print("  %sx: max_cam %s, want %s" % [z, cam.max_cam(), want])
		cam.set_cam(Vector2i(5000, 5000))
		if cam.cam != want:
			ok = false
			print("  %sx: clamped to %s, want %s" % [z, cam.cam, want])
		cam.set_cam(Vector2i(-5000, -5000))
		if cam.cam != Vector2i.ZERO:
			ok = false
			print("  %sx: top-left clamp %s" % [z, cam.cam])
		# Zooming out while at the far corner must pull the view back inside the land.
		cam.set_cam(Vector2i(5000, 5000))
		cam.set_zoom_index(index_of(0.5))
		var vis2 := Vector2(256, 208) / 0.5
		if cam.cam != Vector2i(roundi(48 * 16 - vis2.x), roundi(64 * 16 - vis2.y)):
			ok = false
			print("  zooming out at the corner left the camera at %s" % cam.cam)
	check(ok, "the land-edge clamp uses the zoomed visible size at 0.5x / 1x / 2x")
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i.ZERO)


func test_scroll_in_screen_px() -> void:
	# Keys: 160 screen px per second whatever the zoom, so the land moves the same.
	var ok := true
	for z in [0.5, 1.0, 2.0]:
		cam.set_zoom_index(index_of(z))
		cam.set_cam(Vector2i(40, 120))
		motion(Vector2(128, 100))
		key_event(KEY_RIGHT, true)
		cam.step(0.5)
		key_event(KEY_RIGHT, false)
		var moved: int = cam.cam.x - 40
		var want := roundi(cam.SPEED * 0.5 / z)
		if absi(moved - want) > 1:
			ok = false
			print("  %sx: a key moved %d world px in 0.5 s, want %d" % [z, moved, want])
	check(ok, "key scrolling moves 160 screen px per second at every zoom")
	# Edge scrolling: the same, in screen px.
	cam.set_zoom_index(index_of(0.5))
	cam.set_cam(Vector2i(60, 100))
	motion(Vector2(255, 100))
	cam.step(0.2)
	var start: Vector2i = cam.cam
	cam.step(0.2)
	cam.step(0.1)
	check(cam.cam.x - start.x == roundi(cam.SPEED * 0.3 / 0.5),
		"0.5x: edge scrolling moves the land %s screen px in 0.3 s (%s)" % [cam.SPEED * 0.3, cam.cam - start])
	# Middle-drag: 10 screen px of mouse = 20 world px at 0.5x.
	cam.set_cam(Vector2i(100, 100))
	var at: Vector2i = cam.cam
	button(MOUSE_BUTTON_MIDDLE, Vector2(100, 100), true)
	motion(Vector2(90, 100))
	button(MOUSE_BUTTON_MIDDLE, Vector2(90, 100), false)
	check(cam.cam == at + Vector2i(20, 0), "0.5x: a 10 px middle-drag pans 20 world px (%s -> %s)" % [at, cam.cam])
	cam.set_zoom_index(index_of(1.0))
	motion(Vector2(128, 100))


func test_minimap_rect() -> void:
	var mm: Control = main.hud.minimap
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i(160, 96))
	# 44 x 36 box (Dusk B-uiclear): 1.7778 tiles per pixel, 16 x 13 tiles at 1x.
	check(mm.view_rect().size == Vector2i(9, 7), "minimap view rectangle at 1x is 9 x 7 px (%s)" % mm.view_rect())
	cam.set_zoom_index(index_of(0.5), Vector2(128, 128))
	check(mm.view_rect().size == Vector2i(18, 15), "at 0.5x it shows 18 x 15 px (%s)" % mm.view_rect())
	cam.set_zoom_index(index_of(2.0), Vector2(128, 128))
	check(mm.view_rect().size == Vector2i(5, 4), "at 2x it shows 5 x 4 tiles (%s)" % mm.view_rect())
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i.ZERO)


func test_wheel_over_ui() -> void:
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i(200, 200))
	await frames(1)
	var tb: Rect2 = main.toolbar.get_global_rect()
	wheel(false, tb.get_center())
	await frames(1)
	check(is_equal_approx(cam.zoom_factor(), 1.0), "wheel over the toolbar does not zoom (%s)" % cam.zoom_factor())
	var hm: Rect2 = main.hud.minimap.get_global_rect()
	wheel(true, hm.get_center())
	await frames(1)
	check(is_equal_approx(cam.zoom_factor(), 1.0), "wheel over the minimap does not zoom (%s)" % cam.zoom_factor())
	main.open_menu()
	await frames(1)
	wheel(false, Vector2(128, 100))
	await frames(1)
	check(is_equal_approx(cam.zoom_factor(), 1.0), "wheel with the pause menu open does not zoom (%s)" % cam.zoom_factor())
	main.menu.close()
	await frames(1)
	wheel(false, Vector2(128, 100))
	await frames(1)
	check(is_equal_approx(cam.zoom_factor(), 0.5), "and the wheel on the map zooms again once it closes (%s)" % cam.zoom_factor())
	cam.set_zoom_index(index_of(1.0))
	motion(Vector2(128, 100))


func test_ui_not_scaled() -> void:
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i(0, 0))
	await frames(1)
	var rects := func(): return [main.toolbar.get_global_rect(), main.stock_label.get_global_rect(),
		main.hud.get_global_rect(), main.hud.minimap.get_global_rect()]
	var before: Array = rects.call()
	var ok: bool = main.toolbar.get_global_transform().get_scale().is_equal_approx(Vector2.ONE)
	for z in [0.5, 2.0, 1.0]:
		cam.set_zoom_index(index_of(z))
		await frames(1)
		if rects.call() != before:
			ok = false
			print("  %sx: UI rects moved %s -> %s" % [z, before, rects.call()])
		if not main.toolbar.get_global_transform().get_scale().is_equal_approx(Vector2.ONE):
			ok = false
	check(ok, "toolbar, stock bar and minimap keep their size and place at every zoom")


func test_pinch() -> void:
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i(200, 200))
	await frames(1)
	var a := Vector2(100, 100)
	var b := Vector2(160, 100)   # 60 px apart
	await touch(0, a, true)
	await touch(1, b, true)
	check(main.touch.is_panning(), "a second finger still starts the two-finger pan")
	# Spread the fingers 50%: one step in.
	a = Vector2(85, 100)
	b = Vector2(175, 100)        # 90 px apart
	await drag(0, a, Vector2(-15, 0))
	await drag(1, b, Vector2(15, 0))
	check(is_equal_approx(cam.zoom_factor(), 2.0), "a pinch out of more than 25%% steps the zoom to 2x (%s)" % cam.zoom_factor())
	# Move both fingers 20 px with the distance kept: a pan, no zoom step.
	var at: Vector2i = cam.cam
	a += Vector2(-20, -20)
	b += Vector2(-20, -20)
	await drag(0, a, Vector2(-20, -20))
	await drag(1, b, Vector2(-20, -20))
	check(is_equal_approx(cam.zoom_factor(), 2.0) and cam.cam.x - at.x == 10,
		"moving both fingers pans (20 screen px = 10 world px at 2x) and does not zoom (%s, %s)" % [cam.cam - at, cam.zoom_factor()])
	# Together again by more than a quarter: one step out.
	a = Vector2(125, 100)        # b is at 165: 40 px, from 90
	await drag(0, a, Vector2(40, 0))
	check(is_equal_approx(cam.zoom_factor(), 1.0), "a pinch in of more than 25%% steps the zoom back to 1x (%s)" % cam.zoom_factor())
	await touch(1, b, false)
	await touch(0, a, false)
	check(not main.touch.is_panning(), "the pinch ends when the fingers lift")


func test_portrait_half() -> void:
	var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(2)
	cam.set_zoom_index(index_of(0.5))
	cam.set_cam(Vector2i(5000, 5000))
	var want := Vector2i(48 * 16 - 512, 64 * 16 - 512)
	check(main.map_bottom() == 256, "portrait: the map still ends at screen row 256 (%d)" % main.map_bottom())
	check(cam.cam == want, "portrait at 0.5x: the 256 x 256 map area shows 512 x 512 world px (%s)" % cam.cam)
	cam.set_cam(Vector2i.ZERO)
	main.toolbar.type_selected.emit(main.catalog.get_type("farm"))
	await frames(1)
	var p2 := Vector2(100, 250)   # map y 250: half a screen px per world px at 0.5x
	motion(p2)
	await frames(1)
	check(main.view.hover_cell == Vector2i(12, 31), "portrait at 0.5x: window %s hovers tile (12, 31) (%s)" % [p2, main.view.hover_cell])
	var off: Dictionary = PhoneLayout.plan(Vector2i(2532, 1020), 3.0, true)
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(off)
	cam.set_zoom_index(index_of(1.0))
	await frames(2)
	check(main.map_bottom() == 208 and cam.max_cam() == Vector2i(48 * 16 - 256, 64 * 16 - 208),
		"back on the desktop: the old camera numbers return (%s)" % cam.max_cam())


func test_dungeon() -> void:
	var c: Dictionary = main.caves.get_cave("hollow")
	clear_cave(main, "hollow")
	var u: Dictionary = main.army.spawn("melee", Vector2i(20, 24))
	var w: Node2D = main.dungeons.world("hollow")
	main.army.remove_unit(u)
	w.enter(u)
	main.dungeons.show_view("hollow")
	await frames(2)
	check(main.dungeons.viewing == "hollow" and is_equal_approx(cam.zoom_factor(), 1.0),
		"switching to a dungeon keeps the camera zoom (%s)" % cam.zoom_factor())
	cam.set_zoom_index(index_of(0.5))
	check(is_equal_approx(cam.zoom_factor(), 0.5), "0.5x still applies in the dungeon")
	# A click on a dungeon floor tile at 0.5x selects the soldier standing there.
	var soldier: Dictionary = w.army.soldiers()[0]
	w.army.remove_unit(soldier)
	w.army.adopt(soldier, Vector2i(4, 6))
	cam.set_cam(Vector2i.ZERO)
	await frames(1)
	var at := screen_of(Vector2(4 * 16 + 8, 6 * 16 + 8))
	click(MOUSE_BUTTON_LEFT, at)
	await frames(1)
	check(not soldier.selected, "0.5x: a click on a dungeon floor tile selects nobody (flags only)")
	main.dungeons.show_view("")
	await frames(1)
	cam.set_zoom_index(index_of(1.0))
	cam.set_cam(Vector2i.ZERO)
	if not w.army.soldiers().is_empty():
		w.army.kill(w.army.soldiers()[0])
