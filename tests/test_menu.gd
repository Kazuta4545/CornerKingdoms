extends "res://tests/test_base.gd"
## Pause menu + settings, driven through the real main scene with simulated
## mouse/keyboard events (headless). Run:
##   godot --headless --path . -s res://tests/test_menu.gd
## Uses user://test_settings.cfg, never the real user://settings.cfg.

const PATH := "user://test_settings.cfg"


func tile(x: int, y: int) -> Vector2:
	return Vector2(x * 16 + 8, y * 16 + 8)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var main := await new_main()
	var menu = main.menu
	var tb = main.toolbar
	var v = main.view
	var m: GridModel = main.model
	var e: Economy = main.economy
	var exited := [false]
	menu.on_exit = func(): exited[0] = true
	for r in e.resources.ids:
		e.resources.stock[r] = 50.0
	e.base_population = 99
	# A new game starts with the Keep tool; build it so 1-9 work, and look at
	# the top-left of the build area. tile(x, y) is a screen position: the camera
	# sits 20 rows down, so screen tile(x, y) lands on world tile (x, y + 20).
	check(e.try_place(main.catalog.get_type("keep"), Vector2i(4, 24)) == "", "Keep placed")
	main.camera.set_cam(Vector2i(0, 320))
	await frames(1)

	# --- Open / close -------------------------------------------------------
	check(not menu.is_open() and not paused, "menu starts closed, game running")
	key(KEY_1)
	check(tb.has_selection(), "key 1 selects")
	key(KEY_ESCAPE)
	check(not tb.has_selection() and not menu.is_open(), "Esc with a selection only deselects")
	key(KEY_ESCAPE)
	check(menu.is_open() and paused, "Esc with nothing selected opens the menu and pauses")
	check(menu.main_page.visible and not menu.settings_page.visible, "opens on the menu page")
	key(KEY_ESCAPE)
	check(not menu.is_open() and not paused, "Esc again closes it and unpauses")
	check(tb.menu_button != null and tb.menu_button.is_visible_in_tree(), "menu button is shown")
	check(tb.menu_button.get_global_rect().position.y >= 256 - main.STRIP,
		"menu button sits below the map view (never covers a tile)")
	click_control(tb.menu_button)
	check(menu.is_open() and paused, "menu button opens the menu")
	await frames(1)
	click_control(menu.resume_button)
	check(not menu.is_open() and not paused, "Resume closes it")

	# --- Fits the 256x256 view -------------------------------------------------
	var view_rect := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	main.open_menu()
	await frames(1)
	for page in ["main", "settings"]:
		if page == "settings":
			menu.show_settings()
			await frames(1)
		var pr: Rect2 = menu.panel.get_global_rect()
		check(view_rect.encloses(pr), "%s page panel %s inside the 256x256 view" % [page, pr])
		var cut := []
		for c in _all_controls(menu.panel):
			if not c.is_visible_in_tree():
				continue
			if not pr.encloses(c.get_global_rect()):
				cut.append(c.name)
			if c is Label or c is Button:
				var f: Font = c.get_theme_font("font")
				var need := f.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
					c.get_theme_font_size("font_size")).x
				if need > c.size.x + 0.5:
					cut.append("%s '%s'" % [c.name, c.text])
		check(cut.is_empty(), "%s page: every control inside the panel, no text cut off %s" % [page, cut])
		var c0: Vector2 = pr.get_center()
		check(absf(c0.x - 128) <= 1 and absf(c0.y - 128) <= 1, "%s page is centred (%s)" % [page, c0])
	key(KEY_ESCAPE)
	check(menu.is_open() and menu.main_page.visible, "Esc on Settings goes back to the menu page")
	click_control(menu.settings_button)
	check(menu.on_settings_page(), "Settings button opens the settings page")
	await frames(1)
	click_control(menu.back_button)
	check(menu.is_open() and menu.main_page.visible, "Back returns to the menu page")
	menu.close()

	# --- Pause stops the economy and the villagers -----------------------------
	e.try_place(main.catalog.get_type("house"), Vector2i(1, 21))
	e.try_place(main.catalog.get_type("farm"), Vector2i(8, 21))
	await frames(5)
	var walkers = v.walkers
	check(walkers.walkers.size() > 0, "a villager exists")
	var food_before := e.resources.get_amount("food")
	await frames(10)
	check(e.resources.get_amount("food") != food_before, "economy runs while playing")
	main.open_menu()
	await frames(1)
	var food := e.resources.get_amount("food")
	var wpos: Array = walkers.walkers.map(func(w): return [w.pos, w.wait])
	var anim: float = v.anim_time
	await frames(30)
	check(e.resources.get_amount("food") == food, "economy stopped while paused (%.4f -> %.4f)" %
		[food, e.resources.get_amount("food")])
	check(walkers.walkers.map(func(w): return [w.pos, w.wait]) == wpos, "villagers stopped while paused")
	check(v.anim_time == anim, "animations stopped while paused")
	menu.close()
	await frames(10)
	check(e.resources.get_amount("food") != food, "economy runs again after closing")

	# --- No clicks through the menu --------------------------------------------
	tb.select_index(2)   # storehouse (1x1)
	var sel: Dictionary = v.selected_type
	main.open_menu()
	await frames(1)
	var count := m.occupied_count()
	var placed_any := false
	var panel_rect: Rect2 = menu.panel.get_global_rect()
	var tried := 0
	for y in (256 - main.STRIP) / 16:   # every tile on screen
		for x in 256 / 16:
			if panel_rect.has_point(tile(x, y)):
				continue   # that's the menu's own buttons (Resume would close it)
			tried += 1
			click(MOUSE_BUTTON_LEFT, tile(x, y))
			if m.occupied_count() != count:
				placed_any = true
	check(menu.is_open() and not placed_any,
		"left clicks on all %d tiles around the menu panel place nothing" % tried)
	button(MOUSE_BUTTON_LEFT, tile(0, 10), true)
	for x in 16:
		motion(tile(x, 10))
	button(MOUSE_BUTTON_LEFT, tile(15, 10), false)
	check(m.occupied_count() == count, "left drag behind the menu places nothing")
	click(MOUSE_BUTTON_RIGHT, tile(1, 1))
	click(MOUSE_BUTTON_RIGHT, tile(9, 2))
	check(m.occupied_count() == count, "right clicks behind the menu remove nothing")
	click_control(tb._buttons[0])
	check(v.selected_type == sel, "toolbar buttons can't be clicked behind the menu")
	key(KEY_1)
	key(KEY_TAB)
	check(v.selected_type == sel and tb.visible, "1-9 and Tab do nothing while paused")
	check(v.hover_cell == v.NO_CELL, "no hover highlight behind the menu")
	click_control(menu.resume_button)
	click(MOUSE_BUTTON_LEFT, tile(0, 10))
	check(m.occupied_count() == count + 1, "after Resume, clicks place again")
	tb.deselect()

	# --- Settings: sliders, buses, saving ----------------------------------------
	main.open_menu()
	menu.show_settings()
	await frames(1)
	var sfx_bus := AudioServer.get_bus_index("SFX")
	var bgm_bus := AudioServer.get_bus_index("BGM")
	check(menu.sfx_slider.step == 5 and menu.sfx_slider.min_value == 0 and menu.sfx_slider.max_value == 100,
		"sliders are 0-100 in steps of 5")
	menu.sfx_slider.value = 0
	check(AudioServer.is_bus_mute(sfx_bus) and menu.sfx_value.text == "0%", "SFX 0% mutes the SFX bus")
	menu.sfx_slider.value = 50
	check(not AudioServer.is_bus_mute(sfx_bus)
		and absf(AudioServer.get_bus_volume_db(sfx_bus) - linear_to_db(0.5)) < 0.01, "SFX 50% = -6 dB")
	menu.bgm_slider.value = 25
	check(absf(AudioServer.get_bus_volume_db(bgm_bus) - linear_to_db(0.25)) < 0.01
		and menu.bgm_value.text == "25%", "BGM 25% sets the BGM bus")
	# Drag the BGM slider with the mouse to the far left
	var sr: Rect2 = menu.bgm_slider.get_global_rect()
	button(MOUSE_BUTTON_LEFT, sr.get_center(), true)
	motion(Vector2(sr.position.x - 20, sr.get_center().y))
	button(MOUSE_BUTTON_LEFT, Vector2(sr.position.x - 20, sr.get_center().y), false)
	check(menu.bgm_slider.value == 0 and AudioServer.is_bus_mute(bgm_bus),
		"dragging the BGM slider fully left mutes BGM (value %s)" % menu.bgm_slider.value)
	var saved := SettingsStore.new(PATH)
	saved.load_file()
	check(saved.sfx == 50 and saved.bgm == 0, "slider changes are saved at once (sfx=%d bgm=%d)" %
		[saved.sfx, saved.bgm])

	# --- Size dropdown -------------------------------------------------------
	var p: OptionButton = menu.size_picker
	check(p.item_count == 4, "4 sizes")
	var screens := {
		"1920x1032 (Jamie, 1080p)": [Rect2i(0, 0, 1920, 1032), [true, true, true, true]],
		"1920x1000 (taller taskbar)": [Rect2i(0, 0, 1920, 1000), [true, true, true, false]],
		"1536x824 (1080p at 125%)": [Rect2i(0, 0, 1536, 824), [true, true, true, false]],
		"1366x728 (laptop)": [Rect2i(0, 0, 1366, 728), [true, true, false, false]],
		"1280x480 (tiny)": [Rect2i(0, 0, 1280, 480), [true, false, false, false]],
		"200x200 (smaller than 1x)": [Rect2i(0, 0, 200, 200), [true, false, false, false]],
	}
	for name in screens:
		var usable: Rect2i = screens[name][0]
		menu.usable_provider = func(): return usable
		menu.refresh_sizes()
		var enabled := []
		for i in 4:
			enabled.append(not p.is_item_disabled(i))
		check(enabled == screens[name][1], "%s: enabled sizes %s" % [name, enabled])
	check(p.get_item_text(1) == "512 too big" and p.get_item_text(0) == "256 x 256",
		"too-big sizes are labelled (%s / %s)" % [p.get_item_text(0), p.get_item_text(1)])
	var asked := []
	menu.on_scale_changed = func(n):
		asked.append(n)
		return n
	menu.choose_scale(4)   # disabled on the tiny screen
	check(asked.is_empty() and menu.settings.scale != 4, "a disabled size can't be picked")
	menu.choose_scale(1)
	check(asked == [1] and p.selected == 0, "picking 256 resizes to 1x")
	menu.usable_provider = func(): return Rect2i(0, 0, 1920, 1032)
	menu.refresh_sizes()
	menu.choose_scale(3)
	check(asked == [1, 3] and menu.settings.scale == 3 and p.selected == 2, "picking 768 resizes to 3x")
	menu.on_scale_changed = func(_n): return 2   # window code clamped it
	menu.choose_scale(4)
	check(menu.settings.scale == 2 and p.selected == 1, "the dropdown shows the size really used")
	menu.on_scale_changed = main.set_window_scale
	menu.choose_scale(3)
	check(main.window_scale == 3, "main.set_window_scale is wired to the dropdown")
	saved = SettingsStore.new(PATH)
	saved.load_file()
	check(saved.scale == 3, "size is saved (%d)" % saved.scale)
	check(WindowSizer.corner_position(Rect2i(0, 0, 1920, 1032), Vector2i(1024, 1024)) == Vector2i(896, 8),
		"4x corner on 1920x1032 = (896, 8)")
	check(WindowSizer.corner_position(Rect2i(-1366, 100, 1366, 728), Vector2i(512, 512)) == Vector2i(-512, 316),
		"corner on a monitor left of the main one")
	check(WindowSizer.clamp_scale(Rect2i(0, 0, 1366, 728), 4) == 2, "saved 4x on a laptop starts at 2x")

	# --- Window modes (stage 4) ---------------------------------------------
	await _test_window_modes(main, menu)

	# --- Exit ---------------------------------------------------------------
	menu.show_main()
	await frames(1)
	click_control(menu.exit_button)
	check(exited[0], "Exit button calls the quit action")
	menu.close()

	# --- Next start uses the saved settings --------------------------------------
	main.queue_free()
	await frames(1)
	var s := SettingsStore.new(PATH)
	s.sfx = 20
	s.bgm = 0
	s.scale = 2
	s.save()
	var main2 := await new_main()
	check(main2.settings.sfx == 20 and main2.settings.bgm == 0 and main2.window_scale == 2,
		"next start loads sfx=%d bgm=%d scale=%d" % [main2.settings.sfx, main2.settings.bgm, main2.window_scale])
	check(absf(AudioServer.get_bus_volume_db(sfx_bus) - linear_to_db(0.2)) < 0.01
		and AudioServer.is_bus_mute(bgm_bus), "next start applies the saved bus volumes")
	main2.open_menu()
	main2.menu.show_settings()
	check(main2.menu.sfx_slider.value == 20 and main2.menu.bgm_slider.value == 0,
		"sliders show the saved values")
	main2.menu.close()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("menu tests")


## The Window mode row and the Size row in each mode, on the real menu inside a
## running game (stage 4): Corner is today's page, Window / Full screen swap the
## Size row for the pixel sizes, and the round trip ends back in the corner.
func _test_window_modes(main: Node, menu: Control) -> void:
	menu.page_provider = func():
		return Vector2i(1920, 1080) if main.window_switch.mode == "full" else Vector2i(1280, 720)
	menu.show_settings()
	await frames(1)
	check(menu.mode_row.is_visible_in_tree(), "Settings shows the Window mode row")
	check(menu.mode_picker.get_item_text(menu.mode_picker.selected) == "Corner",
		"Corner: the Window row says Corner (%s)" % menu.mode_picker.get_item_text(menu.mode_picker.selected))
	check(menu.on_top_row.is_visible_in_tree() and menu.window_row.is_visible_in_tree()
		and menu.window_button.text == "Reset", "Corner: Always on top and Reset show")
	# The page still fits the 256 x 256 corner canvas with the new row.
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(menu.panel.get_global_rect()),
		"Corner: the Settings page still fits 256 px with the mode row (%s)" % menu.panel.get_global_rect())
	var cut := []
	for c in _all_controls(menu.panel):
		if c.is_visible_in_tree() and not menu.panel.get_global_rect().encloses(c.get_global_rect()):
			cut.append(c.name)
	check(cut.is_empty(), "Corner: every control is inside the page %s" % [cut])

	menu._on_mode_picked(1)   # Window
	await frames(2)
	check(main.window_switch.mode == "window", "picking Window switches the window (%s)" % main.window_switch.mode)
	check(not menu.window_row.is_visible_in_tree() and not menu.on_top_row.is_visible_in_tree(),
		"Window: Reset and Always on top are hidden")
	check(menu.size_picker.item_count == 3 and menu.size_picker.get_item_text(0) == "Auto (640 x 360)"
		and menu.size_picker.get_item_text(2) == "x2 640 x 360",
		"Window at 1280 x 720: Auto, x1 1280 x 720, x2 640 x 360 (%d items: %s)" % [menu.size_picker.item_count,
			menu.size_picker.get_item_text(0)])
	menu._on_size_picked(2)   # x2
	await frames(1)
	check(main.settings.pixel == 2, "Window: picking x2 saves the pixel size (%d)" % main.settings.pixel)
	menu._on_size_picked(0)   # Auto
	await frames(1)
	check(main.settings.pixel == 0, "Window: Auto saves pixel=0 (%d)" % main.settings.pixel)

	menu._on_mode_picked(2)   # Full screen
	await frames(2)
	check(main.window_switch.mode == "full", "picking Full screen switches (%s)" % main.window_switch.mode)
	check(menu.size_picker.get_item_text(1) == "x1 1920 x 1080" and menu.size_picker.get_item_text(3) == "x3 640 x 360",
		"Full screen at 1920 x 1080: x1 1920 x 1080 .. x3 640 x 360 (%s / %s)" % [
			menu.size_picker.get_item_text(1), menu.size_picker.get_item_text(3)])

	menu._on_mode_picked(0)   # Corner
	await frames(2)
	check(main.window_switch.mode == "corner" and main.canvas_size() == Vector2i(256, 256),
		"back in the corner: the 256 x 256 canvas (%s / %s)" % [main.window_switch.mode, main.canvas_size()])
	check(menu.size_picker.item_count == 4 and menu.size_picker.get_item_text(0) == "256 x 256",
		"Corner: Size is today's 4 scales again (%d, %s)" % [menu.size_picker.item_count,
			menu.size_picker.get_item_text(0)])
	check(menu.window_row.is_visible_in_tree() and menu.on_top_row.is_visible_in_tree(),
		"Corner again: Reset and Always on top show")
	var savedmode := SettingsStore.new(PATH)
	savedmode.load_file()
	check(savedmode.mode == "corner", "the round trip is saved (%s)" % savedmode.mode)
	menu.show_main()
	await frames(1)


func _all_controls(n: Node) -> Array:
	var out := []
	for c in n.get_children():
		if c is Control:
			out.append(c)
		out.append_array(_all_controls(c))
	return out
