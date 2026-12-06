extends "res://tests/test_base.gd"
## Touch controls (phones / tablets): real InputEventScreenTouch / ScreenDrag
## events sent through Input, so Godot's "emulate mouse from touch" turns the
## first finger into the left mouse button exactly as on a phone. Run:
##   godot --headless --path . -s res://tests/test_touch.gd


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


func tap(p: Vector2) -> void:
	await touch(0, p, true)
	await touch(0, p, false)


func _initialize() -> void:
	SettingsStore.default_path = "user://test_settings.cfg"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	cam = main.camera
	main.army.animate = false
	main.caves.set_process(false)
	var m: GridModel = main.model
	var army = main.army

	# Tap = left click: places the Keep with the starting Keep tool.
	cam.set_cam(Vector2i(256, 216))
	await tap(scr(Vector2(22 * 16 + 4, 18 * 16 + 4)))
	check(main.territory.has_keep() and m.get_building(m.building_at(Vector2i(22, 18))).origin == Vector2i(22, 18),
		"a tap places the Keep on the tapped tile")
	for id in main.economy.resources.ids:
		main.economy.resources.stock[id] = 140.0

	# N6: a lifted finger leaves no placement ghost behind and no "Tiles blocked"
	# (touch used to leave the "mouse" hovering at the last tap).
	main.toolbar.select_index(2)   # Storehouse tool
	await tap(scr(Vector2(25 * 16 + 8, 21 * 16 + 8)))
	await create_timer(main.MESSAGE_SECONDS + 0.3).timeout   # past the tap's own message
	check(main.view.hover_cell == main.view.NO_CELL, "N6: no hover ghost after the finger lifts (%s)" % main.view.hover_cell)
	check(main.toolbar._status.text != "Tiles blocked", "N6: the status line doesn't say 'Tiles blocked' after a tap ('%s')" % main.toolbar._status.text)
	# The desktop mouse still hovers as before.
	motion(scr(Vector2(27 * 16 + 8, 23 * 16 + 8)))
	await frames(1)
	check(main.view.hover_cell == Vector2i(27, 23), "N6: a mouse move still shows the hover (%s)" % main.view.hover_cell)
	main.toolbar.deselect()
	await frames(1)

	# A tap at the window edge must not leave the camera edge-scrolling.
	var before: Vector2i = cam.cam
	await tap(Vector2(255, 100))
	await frames(30)
	check(cam.cam == before, "lifting a finger at the edge doesn't edge-scroll (%s -> %s)" % [before, cam.cam])

	# Two fingers pan the map; whole pixels; nothing selected/built under them.
	main.toolbar.select_index(2)   # Storehouse tool: a stray left drag would build
	var count := m.occupied_count()
	cam.set_cam(Vector2i(256, 216))
	var a := Vector2(100, 100)
	var b := Vector2(160, 120)
	await touch(0, a, true)
	await touch(1, b, true)
	check(main.touch.is_panning(), "a second finger starts a pan")
	for k in 10:
		a += Vector2(-3.5, -2.3)
		b += Vector2(-3.5, -2.3)
		await drag(0, a, Vector2(-3.5, -2.3))
		await drag(1, b, Vector2(-3.5, -2.3))
	check(cam.cam == Vector2i(256 + 35, 216 + 23), "dragging two fingers up-left moves the view down-right by the same amount (%s)" % cam.cam)
	check(cam.position == cam.position.round(), "the camera stays on whole pixels while panning")
	await touch(1, b, false)
	await touch(0, a, false)
	check(m.occupied_count() == count, "a two-finger pan builds nothing even with a tool picked")
	check(not main.touch.is_panning() and main.touch.finger_count() == 0, "pan ends when the fingers lift")

	# A stationary two-finger hold is the touch equivalent of Shift + right click.
	main.toolbar.deselect()
	var queued: Dictionary = army.spawn("melee", Vector2i(12, 26))
	army._select([queued], false)
	army.order_move([queued], Vector2i(16, 26))
	var waypoint_screen := scr(Vector2(22 * 16 + 8, 26 * 16 + 8))
	await touch(0, waypoint_screen, true)
	await touch(1, waypoint_screen, true)
	await create_timer(0.6).timeout
	check(queued.waypoints.size() == 1 and queued.waypoints[0].tile.distance_to(Vector2i(22, 26)) <= 1,
		"a stationary two-finger hold appends a movement waypoint")
	await touch(1, waypoint_screen, false)
	await touch(0, waypoint_screen, false)

	# Long press with a tool picked = drop the tool.
	main.toolbar.select_index(2)
	cam.set_cam(Vector2i(256, 216))
	var outside := scr(Vector2(31 * 16 + 8, 24 * 16 + 8))   # outside the ring: nothing gets built
	await touch(0, outside, true)
	await create_timer(0.6).timeout
	check(main.touch.long_presses == 2 and not main.toolbar.has_selection() and main.view.selected_type.is_empty(),
		"a long press drops the tool")
	await touch(0, outside, false)
	check(not main.toolbar.has_selection(), "and lifting the finger doesn't pick anything")
	# A long press on the toolbar is just a tap on its button, never a right click.
	var tb_btn: Vector2 = main.toolbar._buttons[0].get_global_rect().get_center()
	await touch(0, tb_btn, true)
	await create_timer(0.6).timeout
	await touch(0, tb_btn, false)
	check(main.touch.long_presses == 2, "a long press on a toolbar button is not a right click")
	main.toolbar.deselect()

	# Long press with soldiers selected = move order; the release doesn't clear them.
	var party: Array = army.spawn_party("melee", 3, Vector2i(26, 23))
	army._select(party, false)
	var target := Vector2(24 * 16 + 8, 24 * 16 + 8)
	await touch(0, scr(target), true)
	await create_timer(0.6).timeout
	check(party.all(func(u): return u.order == "move"), "a long press orders the selected soldiers to move")
	await touch(0, scr(target), false)
	check(army.selected_units().size() == 3, "lifting the finger after the long press keeps them selected")
	var near := party.all(func(u): return Vector2(u.goal).distance_to(Vector2(24, 24)) <= 2.5)
	check(near, "they head for the pressed spot")

	# A finger that moves isn't a long press: it draws a selection box instead.
	army.clear_selection()
	var p0 := scr(party[0].pos) - Vector2(20, 20)
	await touch(0, p0, true)
	var p1 := p0
	for k in 8:
		p1 += Vector2(8, 8)
		await drag(0, p1, Vector2(8, 8))
	await create_timer(0.6).timeout
	await touch(0, p1, false)
	check(main.touch.long_presses == 3, "a moving finger is not a long press")
	check(army.selected_units().size() >= 1, "a one-finger drag draws a selection box (%d selected)" % army.selected_units().size())

	# Paused: no panning.
	main.open_menu()
	await frames(1)
	var c0: Vector2i = cam.cam
	await touch(0, Vector2(20, 20), true)
	await touch(1, Vector2(40, 40), true)
	await drag(0, Vector2(60, 60), Vector2(40, 40))
	await drag(1, Vector2(80, 80), Vector2(40, 40))
	await touch(1, Vector2(80, 80), false)
	await touch(0, Vector2(60, 60), false)
	check(cam.cam == c0, "no touch panning while the menu is open")
	main.menu.close()

	finish("touch tests")
