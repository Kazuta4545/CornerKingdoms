extends SceneTree
## Camera, map size, fixed UI and minimap. Run:
##   godot --headless --path . -s res://tests/test_camera.gd
## (Clicks at 1x-4x window sizes with an offset camera: tests/resize_check.gd.)

var _fails := 0
var _passes := 0


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
	else:
		_fails += 1
		print("FAIL: ", label)


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	if pressed and idx == MOUSE_BUTTON_LEFT:
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)


func click(idx: MouseButton, p: Vector2) -> void:
	motion(p)
	button(idx, p, true)
	button(idx, p, false)


func key_event(k: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.pressed = pressed
	root.push_input(e)


func key(k: Key) -> void:
	key_event(k, true)
	key_event(k, false)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func new_main() -> Node:
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	return main


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main := await new_main()
	var cam: Camera2D = main.camera
	check(main.model.width == 48 and main.model.height == 40, "map is 48 x 40 tiles (%d x %d)" %
		[main.model.width, main.model.height])
	await test_pan_limits(main, cam)
	await test_whole_pixels(main, cam)
	await test_keys_scroll(main, cam)
	await test_edge_scroll(main, cam)
	await test_middle_drag(main, cam)
	await test_clicks_with_offset(main, cam)
	await test_ui_fixed(main, cam)
	await test_minimap(main, cam)
	await test_pause_freezes_camera(main, cam)
	print("camera tests: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


func test_pan_limits(_main: Node, cam: Camera2D) -> void:
	var biggest := Vector2i(48 * 16 - 256, 40 * 16 - (256 - 48))
	check(cam.max_cam() == biggest, "camera range is 0..%s (map minus the view above the toolbar)" % biggest)
	cam.set_cam(Vector2i(-100, -7))
	check(cam.cam == Vector2i.ZERO, "camera stops at the top-left edge (%s)" % cam.cam)
	cam.set_cam(Vector2i(5000, 5000))
	check(cam.cam == biggest, "camera stops at the bottom-right edge (%s)" % cam.cam)
	key_event(KEY_RIGHT, true)
	key_event(KEY_DOWN, true)
	cam.step(1.0)
	check(cam.cam == biggest, "holding keys at the edge does not go past it")
	key_event(KEY_RIGHT, false)
	key_event(KEY_DOWN, false)
	cam.set_cam(Vector2i.ZERO)
	key_event(KEY_A, true)
	cam.step(1.0)
	key_event(KEY_A, false)
	check(cam.cam == Vector2i.ZERO, "and not past the left edge")


func test_whole_pixels(main: Node, cam: Camera2D) -> void:
	cam.set_cam(Vector2i(100, 100))
	var ok := true
	key_event(KEY_RIGHT, true)
	key_event(KEY_S, true)
	for d in [0.0137, 0.021, 0.0333, 0.0071, 0.05]:
		cam.step(d)
		if cam.position != Vector2(cam.cam) or cam.position != cam.position.round():
			ok = false
		if root.canvas_transform.origin != -Vector2(cam.cam):
			ok = false
	key_event(KEY_RIGHT, false)
	key_event(KEY_S, false)
	check(ok, "after odd frame times the camera and the canvas sit on whole pixels (%s)" % cam.position)
	motion(Vector2(255, 100))
	for d in [0.13, 0.077, 0.0191]:
		cam.step(d)
	check(cam.position == cam.position.round() and root.canvas_transform.origin == -Vector2(cam.cam),
		"edge scrolling stays on whole pixels")
	motion(Vector2(128, 100))
	button(MOUSE_BUTTON_MIDDLE, Vector2(100, 100), true)
	motion(Vector2(83.6, 91.2))
	button(MOUSE_BUTTON_MIDDLE, Vector2(83.6, 91.2), false)
	check(cam.position == cam.position.round(), "middle-drag stays on whole pixels")
	main.view.queue_redraw()


func test_keys_scroll(_main: Node, cam: Camera2D) -> void:
	var dirs := {KEY_LEFT: Vector2i(-1, 0), KEY_A: Vector2i(-1, 0), KEY_RIGHT: Vector2i(1, 0),
		KEY_D: Vector2i(1, 0), KEY_UP: Vector2i(0, -1), KEY_W: Vector2i(0, -1),
		KEY_DOWN: Vector2i(0, 1), KEY_S: Vector2i(0, 1)}
	motion(Vector2(128, 100))
	for k in dirs:
		cam.set_cam(Vector2i(256, 216))
		key_event(k, true)
		cam.step(0.5)
		var moved: Vector2i = cam.cam - Vector2i(256, 216)
		key_event(k, false)
		cam.step(0.5)
		var after: Vector2i = cam.cam - Vector2i(256, 216)
		var want: Vector2i = dirs[k] * int(cam.SPEED * 0.5)
		check(moved == want and after == moved, "%s moves the camera %s (got %s, then %s after release)" %
			[OS.get_keycode_string(k), want, moved, after])


func test_edge_scroll(_main: Node, cam: Camera2D) -> void:
	for case in [[Vector2(255, 100), Vector2i(1, 0)], [Vector2(0, 100), Vector2i(-1, 0)],
			[Vector2(128, 0), Vector2i(0, -1)], [Vector2(128, 255), Vector2i(0, 1)]]:
		cam.set_cam(Vector2i(256, 216))
		motion(case[0])
		cam.step(0.1)
		var early: Vector2i = cam.cam
		cam.step(0.15)
		cam.step(0.25)
		var moved: Vector2i = cam.cam - Vector2i(256, 216)
		check(early == Vector2i(256, 216) and moved.sign() == case[1],
			"mouse at %s waits %.1f s, then scrolls %s (got %s)" % [case[0], cam.EDGE_DELAY, case[1], moved])
	cam.set_cam(Vector2i(256, 216))
	motion(Vector2(128, 100))
	cam.step(1.0)
	check(cam.cam == Vector2i(256, 216), "mouse in the middle does not scroll")
	motion(Vector2(255, 100))
	cam.step(0.3)
	cam.notification(Node.NOTIFICATION_WM_MOUSE_EXIT)
	var at: Vector2i = cam.cam
	cam.step(1.0)
	check(cam.cam == at, "leaving the window stops edge scrolling")
	motion(Vector2(128, 100))


func test_middle_drag(_main: Node, cam: Camera2D) -> void:
	cam.set_cam(Vector2i(200, 200))
	button(MOUSE_BUTTON_MIDDLE, Vector2(100, 100), true)
	motion(Vector2(60, 80))
	check(cam.cam == Vector2i(240, 220), "middle-drag pans opposite to the mouse (%s)" % cam.cam)
	motion(Vector2(70, 100))
	check(cam.cam == Vector2i(230, 200), "and keeps following (%s)" % cam.cam)
	button(MOUSE_BUTTON_MIDDLE, Vector2(70, 100), false)
	motion(Vector2(10, 10))
	check(cam.cam == Vector2i(230, 200), "release stops the drag")
	motion(Vector2(128, 100))


func test_clicks_with_offset(main: Node, cam: Camera2D) -> void:
	var v = main.view
	var ok := true
	for c in [Vector2i(37, 53), Vector2i(100, 9), Vector2i(511, 431), Vector2i(255, 200)]:
		cam.set_cam(c)
		for p in [Vector2(0, 12), Vector2(15, 15), Vector2(16, 16), Vector2(130, 77), Vector2(190, 200)]:
			motion(p)
			var want := Vector2i(((p + Vector2(cam.cam)) / 16.0).floor())
			if v.hover_cell != want:
				ok = false
				print("  camera %s mouse %s -> %s, want %s" % [cam.cam, p, v.hover_cell, want])
	check(ok, "hover lands on the right tile at 4 camera positions")
	# The new game starts with the Keep tool: place it by clicking, camera offset.
	cam.set_cam(Vector2i(293, 211))
	var target := Vector2i(22, 18)
	var p := Vector2(target * 16) + Vector2(4, 4) - Vector2(cam.cam)
	click(MOUSE_BUTTON_LEFT, p)
	var id: int = main.model.building_at(target)
	check(id != 0 and main.model.get_building(id).type == "keep" and main.model.get_building(id).origin == target,
		"a click at window %s with the camera at %s puts the Keep on tile %s" % [p, cam.cam, target])
	motion(Vector2(128, 100))


func test_ui_fixed(main: Node, cam: Camera2D) -> void:
	var rects := func(): return [main.toolbar.get_global_rect(), main.stock_label.get_global_rect(),
		main.hud.get_global_rect(), main.hud.minimap.get_global_rect()]
	cam.set_cam(Vector2i.ZERO)
	await frames(1)
	var before: Array = rects.call()
	var same := true
	for c in [Vector2i(300, 100), Vector2i(512, 432), Vector2i(17, 333)]:
		cam.set_cam(c)
		await frames(1)
		if rects.call() != before:
			same = false
	check(same, "toolbar, stock bar and minimap stay put while the camera moves")
	var mm: Rect2 = main.hud.minimap.get_global_rect()
	var view := Rect2(0, 0, 256, 256)
	check(view.encloses(mm) and mm.end.y <= main.toolbar.get_global_rect().position.y,
		"minimap %s fits in the view and doesn't cover the toolbar" % mm)
	check(main.hud.get_global_rect().end.x <= 256.0 and main.hud.melee_button.is_visible_in_tree(),
		"army buttons sit under the minimap, inside the view")


func test_minimap(main: Node, cam: Camera2D) -> void:
	var mm: Control = main.hud.minimap
	await frames(1)
	var b: int = mm.BORDER
	var o: Vector2 = mm.get_global_rect().position
	# Shows terrain, buildings, caves.
	check(mm.tile_color(Vector2i(13, 19)) == mm.C_WATER, "minimap shows lakes")
	var cave: Dictionary = main.caves.caves[0]
	check(mm.tile_color(cave.tile) == mm.C_CAVE, "minimap shows caves")
	check(mm.tile_color(Vector2i(23, 19)) == mm.C_KEEP, "minimap shows the Keep")
	check(mm.tile_color(Vector2i(23, 23)) == mm.C_INSIDE and mm.tile_color(Vector2i(2, 2)) == mm.C_GRASS,
		"minimap shows the influence area lighter")
	# Camera rectangle.
	cam.set_cam(Vector2i(160, 96))
	check(mm.view_rect() == Rect2i(Vector2i(b, b) + Vector2i(10, 6), Vector2i(16, 13)),
		"minimap view rectangle follows the camera (%s)" % mm.view_rect())
	# Click jumps there (centred on the clicked tile, then clamped).
	click(MOUSE_BUTTON_LEFT, o + Vector2(b + 30, b + 20) + Vector2(0.5, 0.5))
	var want := Vector2i(30 * 16 + 8 - 128, 20 * 16 + 8 - 104)
	check(cam.cam == want, "minimap click on tile (30, 20) moves the camera to %s (got %s)" % [want, cam.cam])
	check(main.model.occupied_count() == 9, "a minimap click builds nothing under it")
	click(MOUSE_BUTTON_LEFT, o + Vector2(b + 0.5, b + 0.5))
	check(cam.cam == Vector2i.ZERO, "minimap click in the corner clamps to the map edge (%s)" % cam.cam)
	button(MOUSE_BUTTON_LEFT, o + Vector2(b + 10.5, b + 10.5), true)
	var e := InputEventMouseMotion.new()
	e.position = o + Vector2(b + 40.5, b + 30.5)
	e.global_position = e.position
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)
	button(MOUSE_BUTTON_LEFT, e.position, false)
	check(cam.cam == Vector2i(512, 30 * 16 + 8 - 104), "dragging on the minimap follows the mouse (%s)" % cam.cam)
	# Toggle.
	key(KEY_M)
	check(not main.hud.visible, "M hides the minimap")
	key(KEY_M)
	check(main.hud.visible and mm.is_visible_in_tree(), "M shows it again")
	motion(Vector2(128, 100))


func test_pause_freezes_camera(main: Node, cam: Camera2D) -> void:
	cam.set_cam(Vector2i(256, 216))
	main.open_menu()
	await frames(1)
	motion(Vector2(255, 100))
	key_event(KEY_LEFT, true)
	await frames(20)
	check(cam.cam == Vector2i(256, 216), "no edge or key scrolling while paused (%s)" % cam.cam)
	key_event(KEY_LEFT, false)
	main.menu.close()
	motion(Vector2(128, 100))
	await frames(5)
	check(cam.cam == Vector2i(256, 216), "a key let go during the pause doesn't stay stuck (%s)" % cam.cam)
