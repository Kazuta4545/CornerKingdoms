extends "res://tests/test_base.gd"
## Windowed check of the window grip (needs a real window and REAL mouse input,
## NOT headless). Run it while tests/window_drag_driver.ps1 presses on the
## grip and drags with the real Windows mouse (that script starts this one):
##   godot --path . -s res://tests/window_move_check.gd [-- --mode=os]   (driver: -Mode os|manual)
## It prints "MOVECHECK grip=<screen x>,<screen y>" when it is ready for a drag,
## then waits for two real drags:
##   1. a normal drag up-left by about (-300, -200): the window must follow it
##   2. a drag far past the bottom-right of the screen: the window must end up
##      clamped fully inside the usable screen area
## and finally clicks Settings > Window [Reset] (simulated click): back in the
## bottom-right corner. The real window position is read back every time.
## Uses user://test_window_check.cfg, never the real user://settings.cfg.

const PATH := "user://test_window_check.cfg"

var main: Node


func check(cond: bool, label: String) -> void:
	print("  ok   " if cond else "FAIL: ", label)
	super(cond, label)


func grip_screen() -> Vector2i:
	var g: Rect2 = main.toolbar.grip_button.get_global_rect()
	var k: int = main.window_scale
	return DisplayServer.window_get_position() + Vector2i((g.get_center() * k).round())


func wait_drag(seconds: float) -> bool:
	var moved := [false]
	var cb := func(_p): moved[0] = true
	main.window_drag.moved.connect(cb)
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not moved[0] and Time.get_ticks_msec() < end:
		await process_frame
	main.window_drag.moved.disconnect(cb)
	await frames(5)
	return moved[0]


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	main = await new_main()
	await frames(20)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mode="):
			main.window_drag.mode = a.substr(7)
	print("MOVECHECK mode=", main.window_drag.mode)
	check(DisplayServer.get_name() != "headless", "running with a real window")
	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	var size := DisplayServer.window_get_size()
	var start := DisplayServer.window_get_position()
	check(start == WindowSizer.corner_position(usable, size), "starts in the bottom-right corner %s" % str(start))
	var g := grip_screen()
	print("MOVECHECK grip=%d,%d start=%d,%d usable=%s" % [g.x, g.y, start.x, start.y, str(usable)])

	# 1: normal drag
	var ok := await wait_drag(25.0)
	var p1 := DisplayServer.window_get_position()
	print("MOVECHECK after1=%d,%d" % [p1.x, p1.y])
	check(ok, "drag 1 finished")
	check(absi(p1.x - (start.x - 300)) <= 6 and absi(p1.y - (start.y - 200)) <= 6,
		"drag 1: window followed the mouse to %s (expected about %s)" % [str(p1), str(start - Vector2i(300, 200))])
	check(main.settings.window_pos == p1, "drag 1 saved %s" % str(main.settings.window_pos))
	g = grip_screen()
	print("MOVECHECK grip2=%d,%d" % [g.x, g.y])

	# 2: drag far off the bottom-right
	ok = await wait_drag(25.0)
	var p2 := DisplayServer.window_get_position()
	print("MOVECHECK after2=%d,%d" % [p2.x, p2.y])
	check(ok, "drag 2 finished")
	check(Rect2i(usable).encloses(Rect2i(p2, size)), "drag 2: window kept fully on screen at %s" % str(p2))
	check(main.settings.window_pos == p2, "drag 2 saved")

	# 3: Reset
	main.open_menu()
	main.menu.show_settings()
	await frames(5)
	click_control(main.menu.window_button)
	await frames(5)
	var p3 := DisplayServer.window_get_position()
	print("MOVECHECK after_reset=%d,%d" % [p3.x, p3.y])
	check(p3 == WindowSizer.corner_position(usable, size), "Reset: back in the corner")
	check(main.settings.window_pos == WindowSizer.NO_POS, "Reset forgot the position")
	main.menu.close()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("window move check")
