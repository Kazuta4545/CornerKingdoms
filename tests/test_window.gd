extends "res://tests/test_base.gd"
## Movable window: the saved position, the clamp maths for many screen
## layouts, the grip button, the Settings "Window [Reset]" row and the web
## build hiding both. Run:
##   godot --headless --path . -s res://tests/test_window.gd
## (tests/window_move_check.gd moves the real window; it needs a window.)
## Uses user://test_window.cfg, never the real user://settings.cfg.

const PATH := "user://test_window.cfg"
const S := Vector2i(256, 256)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_store()
	_test_clamp()
	await _test_game()
	await _test_saved_at_start()
	await _test_web()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("window tests")


func _test_store() -> void:
	var s := SettingsStore.new(PATH)
	check(s.window_pos == WindowSizer.NO_POS, "no saved position by default (corner)")
	s.load_file()
	check(s.window_pos == WindowSizer.NO_POS, "missing file: corner")
	s.save()
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	check(not cfg.has_section_key("display", "window_pos"), "corner = nothing written")
	s.window_pos = Vector2i(300, 120)
	s.save()
	cfg.load(PATH)
	check(cfg.get_value("display", "window_pos", null) == Vector2i(300, 120), "saved as [display] window_pos")
	var s2 := SettingsStore.new(PATH)
	s2.load_file()
	check(s2.window_pos == Vector2i(300, 120), "position survives save/load")
	check(s2.on_top == SettingsStore.DEFAULT_ON_TOP and s2.scale == SettingsStore.DEFAULT_SCALE,
		"other display settings untouched")
	for junk in ["junk", 12, Vector2(5.5, 3.0), Vector2i(900000, 10), Vector2i(10, -700000), [1, 2]]:
		cfg.set_value("display", "window_pos", junk)
		cfg.save(PATH)
		s2.load_file()
		check(s2.window_pos == WindowSizer.NO_POS, "junk window_pos %s -> corner" % str(junk))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _test_clamp() -> void:
	var one := [Rect2i(0, 0, 1920, 1032)]
	var c := func(p: Vector2i, size: Vector2i, screens: Array) -> Vector2i:
		return WindowSizer.clamp_position(p, size, screens)
	check(c.call(Vector2i(300, 200), S, one) == Vector2i(300, 200), "inside the screen: unchanged")
	check(c.call(Vector2i(1800, 900), S, one) == Vector2i(1664, 776), "past the bottom-right: back to the corner edge")
	check(c.call(Vector2i(-50, -20), S, one) == Vector2i(0, 0), "past the top-left: back to 0,0")
	check(c.call(Vector2i(1000, 100), Vector2i(1024, 1024), one) == Vector2i(896, 8), "4x window kept on a 1080p screen")
	check(c.call(Vector2i(100, 100), S, [Rect2i(0, 0, 200, 180)]) == Vector2i(0, 0),
		"window bigger than a tiny screen: top-left of it")
	var two := [Rect2i(0, 0, 1920, 1040), Rect2i(1920, 0, 1280, 984)]
	check(c.call(Vector2i(2000, 100), S, two) == Vector2i(2000, 100), "on the second monitor: unchanged")
	check(c.call(Vector2i(3100, 900), S, two) == Vector2i(2944, 728), "past the second monitor's corner: kept on it")
	check(c.call(Vector2i(1900, 300), S, two) == Vector2i(1920, 300),
		"straddling two monitors: moved onto the one holding its centre")
	check(c.call(Vector2i(3000, 500), S, one) == Vector2i(1664, 500),
		"second monitor unplugged: pulled onto the remaining screen")
	var left := [Rect2i(-1280, 0, 1280, 1024), Rect2i(0, 0, 1920, 1040)]
	check(c.call(Vector2i(-1500, 10), S, left) == Vector2i(-1280, 10), "monitor left of the main one (negative x)")
	var above := [Rect2i(0, -1080, 1920, 1040), Rect2i(0, 0, 2560, 1400)]
	check(c.call(Vector2i(200, -1100), S, above) == Vector2i(200, -1080), "monitor above the main one (negative y)")
	check(c.call(Vector2i(7, 9), S, []) == Vector2i(7, 9), "no screens (headless): unchanged")
	check(WindowSizer.valid_pos(Vector2i(-1500, 10)) and not WindowSizer.valid_pos(WindowSizer.NO_POS),
		"negative desktop positions are valid, NO_POS isn't")


func _test_game() -> void:
	var main: Node = await new_main()
	var tb = main.toolbar
	var grip: TextureButton = tb.grip_button
	check(grip != null and grip.visible, "grip shown on desktop")
	check(grip.texture_normal != null and grip.texture_normal.get_size() == Vector2(8, 9), "grip icon is 8x9")
	check(grip.texture_hover != null and grip.texture_hover.resource_path.ends_with("grip_hover.png"), "grip has a hover look")
	var gr := grip.get_global_rect()
	var pr: Rect2 = tb.pin_button.get_global_rect()
	check(gr.end.x <= pr.position.x and grip.get_index() == tb.pin_button.get_index() - 1,
		"grip is just left of the pin")
	check(Rect2(Vector2.ZERO, Vector2(256, 256)).encloses(gr) and gr.position.y >= 208, "grip inside the window, in the toolbar strip")
	check(tb.pin_button.get_index() == tb.menu_button.get_index() - 1, "pin still just left of the menu button")
	# Pressing the grip headless: no window to move, nothing else happens.
	var before: int = main.model.get_all_buildings().size()
	click_control(grip)
	await frames(2)
	check(not main.window_drag.active, "headless: the grip doesn't start a drag")
	check(main.model.get_all_buildings().size() == before, "grip press builds nothing (Keep tool in hand)")
	check(main.army.box_rect == Rect2(), "grip press starts no selection box")
	# A finished drag is clamped and saved.
	main.window_drag.screens_provider = func(): return [Rect2i(0, 0, 1920, 1032)]
	var got: Vector2i = main.window_drag.finish(Vector2i(1900, -40))
	check(got == Vector2i(1664, 0), "drag end off screen: clamped to %s" % str(got))
	check(main.settings.window_pos == Vector2i(1664, 0), "drag end remembered")
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	check(cfg.get_value("display", "window_pos", null) == Vector2i(1664, 0), "drag end saved to settings.cfg at once")
	# A Size change keeps a dragged window's top-left, moved back on screen.
	# (Headless the real window isn't touched, so the maths is checked through
	# WindowSizer.placement(), which apply() uses: review N5.)
	var one_scr := [Rect2i(0, 0, 1920, 1032)]
	var pl := WindowSizer.placement(2, Vector2i(1664, 0), one_scr[0], one_scr)
	check(main.set_window_scale(2) == 2 and pl.scale == 2 and pl.pos == Vector2i(1408, 0),
		"Size change keeps a dragged window's spot, kept on screen (%s)" % str(pl.pos))
	main.set_window_scale(1)
	# Settings row.
	main.open_menu()
	main.menu.show_settings()
	await frames(2)
	var menu = main.menu
	check(menu.window_row.visible and menu.window_button.text == "Reset", "Settings has Window [Reset] on desktop")
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(menu.panel.get_global_rect()), "Settings page still fits 256 px (%s)" % str(menu.panel.get_global_rect()))
	check(vp.encloses(menu.window_button.get_global_rect()), "Reset button inside the window")
	check(menu.back_button.is_visible_in_tree() and vp.encloses(menu.back_button.get_global_rect()), "Back still on screen")
	click_control(menu.window_button)
	await frames(2)
	check(main.settings.window_pos == WindowSizer.NO_POS, "Reset forgets the position")
	cfg = ConfigFile.new()
	cfg.load(PATH)
	check(not cfg.has_section_key("display", "window_pos"), "Reset saved at once (no window_pos in the file)")
	check(menu.is_open(), "Reset keeps the menu open")
	menu.close()
	await frames(1)
	check(main.toolbar._status.text == "Window back in the corner", "status line says so")
	main.queue_free()
	await frames(2)


func _test_saved_at_start() -> void:
	var s := SettingsStore.new(PATH)
	s.window_pos = Vector2i(40, 60)
	s.save()
	var main: Node = await new_main()
	check(main.settings.window_pos == Vector2i(40, 60), "saved position is loaded at start")
	main.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _test_web() -> void:
	WindowSizer.pretend_web = true
	var main: Node = await new_main()
	check(not main.toolbar.grip_button.visible, "web: grip hidden")
	check(not main.menu.window_row.visible, "web: Window [Reset] row hidden")
	check(main.toolbar.menu_button.visible, "web: menu button still shown")
	check(WindowSizer.usable_rects().is_empty(), "web: no screens to clamp to")
	main.window_drag.begin()
	check(not main.window_drag.active, "web: a grip press can't start a drag")
	main.queue_free()
	await frames(2)
	WindowSizer.pretend_web = false
