extends SceneTree
## Window size check at 1x, 2x, 3x and 4x. Needs a window (not --headless):
##   godot --path . -s res://tests/resize_check.gd -- --out=C:/path/prefix
## A size that doesn't fit the usable screen area is skipped (and the menu's
## dropdown must grey it out). For each scale N it:
##   - resizes through main.set_window_scale (the same code the Size dropdown
##     uses) and checks the window is 256*N and in the bottom-right corner
##   - sends mouse events in WINDOW pixels through Input (like the real mouse)
##     and checks they land on the right tile, right up to each tile's edge
##   - moves the window to the top-left of the usable area (away from the
##     Windows watermark in the bottom-right), grabs those pixels from the
##     screen and checks:
##   - every NxN block is a single colour (no blur from filtering)
##   - each block matches the game's own 256x256 frame (nothing shifted)
## Writes <prefix>_<N>x.png when --out is given.

const BASE := 256
const TOLERANCE := 3.0 / 255.0  ## colour rounding allowed when matching the frame

var _fails := 0
var _passes := 0


func check(cond: bool, label: String) -> void:
	if cond:
		_passes += 1
		print("  ok   ", label)
	else:
		_fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"   # never the real file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 999.0  # set directly: add() stops at the storage cap
	e.try_place(main.catalog.get_type("keep"), Vector2i(13, 9))
	main.territory.bonus = 99.0       # influence rules: test_influence.gd
	main.territory._dirty = true
	for s in [["house", Vector2i(1, 2)], ["farm", Vector2i(8, 2)], ["storehouse", Vector2i(2, 6)],
			["woodcutter", Vector2i(3, 6)], ["quarry", Vector2i(6, 7)], ["market", Vector2i(10, 7)]]:
		e.try_place(main.catalog.get_type(s[0]), s[1])
	main.set_process(false)          # freeze the economy so the frame stays the same
	if "animate" in main.view:
		main.view.animate = false    # freeze smoke / crops / walkers

	var usable := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
	print("usable area %s at %s: sizes that fit %s" % [usable.size, usable.position,
		WindowSizer.fitting_scales(usable)])
	main.open_menu()
	main.menu.show_settings()
	for i in 4:
		check(main.menu.size_picker.is_item_disabled(i) != WindowSizer.fits(usable, i + 1) or i == 0,
			"dropdown: %d %s" % [BASE * (i + 1), "enabled" if WindowSizer.fits(usable, i + 1) else "disabled"])
	main.menu.close()
	for n in [1, 2, 3, 4]:
		var size := Vector2i(BASE * n, BASE * n)
		if not WindowSizer.fits(usable, n):
			print("skip %dx: %s doesn't fit the usable area %s" % [n, size, usable.size])
			check(main.set_window_scale(n) < n, "%dx asked on a too-small screen falls back to %dx" %
				[n, main.window_scale])
			continue
		check(main.set_window_scale(n) == n, "%dx: set_window_scale used %dx" % [n, main.window_scale])
		for _i in 6:
			await RenderingServer.frame_post_draw
		var corner := WindowSizer.corner_position(usable, size)
		check(root.size == size and root.position == corner,
			"%dx: window %s at %s, bottom-right corner is %s" % [n, root.size, root.position, corner])
		await _check_clicks(main, n)
		var pos := usable.position + Vector2i(8, 8)
		root.size = size
		root.position = pos
		for _i in 12:
			await RenderingServer.frame_post_draw
		check(root.position == pos and root.size == size,
			"%dx: window stayed at %s size %s (now %s %s)" % [n, pos, size, root.position, root.size])
		var frame := root.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		check(frame.get_size() == Vector2i(BASE, BASE), "%dx: game still renders 256x256 (%s)" % [n, frame.get_size()])
		var grab := DisplayServer.screen_get_image_rect(Rect2i(root.position, root.size))
		if grab == null:
			check(false, "%dx: screen grab" % n)
			continue
		grab.convert(Image.FORMAT_RGBA8)
		if out != "":
			grab.save_png("%s_%dx.png" % [out, n])
		var blurred := 0
		var mismatched := 0
		for by in BASE:
			for bx in BASE:
				var c := grab.get_pixel(bx * n, by * n)
				for dy in n:
					for dx in n:
						if grab.get_pixel(bx * n + dx, by * n + dy) != c:
							blurred += 1
							break
				var f := frame.get_pixel(bx, by)
				if absf(c.r - f.r) > TOLERANCE or absf(c.g - f.g) > TOLERANCE or absf(c.b - f.b) > TOLERANCE:
					mismatched += 1
		check(blurred == 0, "%dx: every %dx%d block is one colour (%d blurred blocks)" % [n, n, n, blurred])
		check(mismatched == 0, "%dx: screen matches the 256x256 frame (%d blocks differ)" % [n, mismatched])
	main.set_window_scale(1)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	print("resize check: %d passed, %d failed" % [_passes, _fails])
	quit(1 if _fails > 0 else 0)


## Mouse events in window pixels, sent through Input like the OS mouse. At N x
## the last window pixel of a tile must still hit it, the next one the
## neighbour; a click places a 1x1 Storehouse on exactly that tile. Done with
## the camera at the top-left and at an offset that is not a whole tile.
func _check_clicks(main: Node, n: int) -> void:
	for cam in [Vector2i.ZERO, Vector2i(37, 53)]:
		await _check_clicks_at(main, n, cam)
	main.camera.set_cam(Vector2i(37, 53))   # the crispness grab below runs at this offset


func _check_clicks_at(main: Node, n: int, cam: Vector2i) -> void:
	var v = main.view
	var m: GridModel = main.model
	main.camera.set_cam(cam)
	var hits := 0
	var misses := []
	var tiles := [Vector2i(0, 0), Vector2i(7, 6), Vector2i(12, 11), Vector2i(3, 11)] if cam == Vector2i.ZERO 		else [Vector2i(3, 4), Vector2i(7, 6), Vector2i(13, 14), Vector2i(4, 13)]
	for c in tiles:
		for corner in [Vector2(0, 0), Vector2(15, 15)]:
			var screen: Vector2 = Vector2(c) * 16 + corner - Vector2(cam)
			var p: Vector2 = screen * n + (Vector2(n - 1, n - 1) if corner.x > 0 else Vector2.ZERO)
			_mouse_move(p)
			await process_frame
			if v.hover_cell == c:
				hits += 1
			else:
				misses.append("%s->%s" % [p, v.hover_cell])
	_mouse_move((Vector2(5, 5) * 16 - Vector2(cam)) * n)   # first pixel of tile (5,5)
	await process_frame
	if v.hover_cell != Vector2i(5, 5):
		misses.append("edge->%s" % v.hover_cell)
	check(misses.is_empty(), "%dx camera %s: mouse lands on the right tile at %d tile corners %s" % [n, cam, hits, misses])
	if not misses.is_empty():
		var real := DisplayServer.mouse_get_position()
		if Rect2i(root.position, root.size).has_point(real):
			print("  NOTE: the real mouse cursor is over the window (%s), so Windows sends its own " % real
				+ "mouse events that fight the test's. Move the mouse off the window and run again.")
	main.toolbar.select_index(2)   # storehouse (1x1)
	var target := Vector2i(5 + n, 6)
	var p := (Vector2(target) * 16 + Vector2(8, 8) - Vector2(cam)) * n
	_mouse_move(p)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = pressed
		Input.parse_input_event(e)
		await process_frame
	var id := m.building_at(target)
	check(id != GridModel.NO_BUILDING and m.get_building(id).type == "storehouse"
		and m.get_building(id).origin == target, "%dx camera %s: click at window %s placed on tile %s" % [n, cam, p, target])
	if id != GridModel.NO_BUILDING:
		main.economy.try_remove(target)
	main.toolbar.deselect()
	_mouse_move(Vector2(-50, -50))
	await process_frame


func _mouse_move(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	Input.parse_input_event(e)
