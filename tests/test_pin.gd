extends "res://tests/test_base.gd"
## Always-on-top pin: the setting, the toolbar pin button, the Settings row,
## and that nothing happens to a window headless or in a browser. Run:
##   godot --headless --path . -s res://tests/test_pin.gd
## Uses user://test_pin.cfg, never the real user://settings.cfg.
## (tests/pin_check.gd checks the real window flag; it needs a window.)

const PATH := "user://test_pin.cfg"

func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	_test_store()
	await _test_game()
	await _test_starts_off()
	await _test_web()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("pin tests")


func _test_store() -> void:
	var s := SettingsStore.new(PATH)
	check(s.on_top == true, "on_top defaults to on (as before)")
	s.load_file()
	check(s.on_top == true, "missing file keeps on_top on")
	s.on_top = false
	check(s.save() == OK, "settings save")
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	check(cfg.get_value("display", "on_top", null) == false, "saved as [display] on_top = false")
	var s2 := SettingsStore.new(PATH)
	s2.load_file()
	check(s2.on_top == false, "on_top false survives save/load")
	cfg.set_value("display", "on_top", "junk")
	cfg.save(PATH)
	s2.load_file()
	check(s2.on_top == true, "junk on_top value falls back to on")
	check(s2.scale == SettingsStore.DEFAULT_SCALE and s2.screen_shake == SettingsStore.DEFAULT_SHAKE,
		"other display settings untouched")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	check(WindowSizer.set_on_top(root, false) == false, "headless: set_on_top does nothing")


func _test_game() -> void:
	var main: Node = await new_main()
	var tb = main.toolbar
	var menu = main.menu
	var pin: TextureButton = tb.pin_button
	check(pin != null and pin.visible, "pin button shown on desktop")
	check(pin.get_meta("pinned") == true, "pin starts gold (on)")
	check(main.settings.on_top == true, "setting starts on")
	# Layout: pin sits just left of the menu button, both inside the window.
	var pr := pin.get_global_rect()
	var mr: Rect2 = tb.menu_button.get_global_rect()
	check(pr.end.x <= mr.position.x and pin.get_index() == tb.menu_button.get_index() - 1,
		"pin is just left of the menu button")
	check(Rect2(Vector2.ZERO, Vector2(256, 256)).encloses(pr), "pin inside the 256 px window")
	check(mr.end.x <= 256 and tb.menu_button.get_index() == tb.menu_button.get_parent().get_child_count() - 1,
		"menu button still at the right end")
	check(pin.texture_normal.get_size() == Vector2(7, 8), "pin icon is 7x8")
	var status: Label = tb._status
	var font := status.get_theme_font("font")
	var widest := 0.0
	for hint in ["1-9 build  X demolish  Q/E army  M map", "Place your Keep (free). Arrows/WASD scroll.",
			"Tap: build  Hold: order  2 fingers: scroll"]:
		widest = maxf(widest, font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x)
	check(widest <= status.size.x, "default status hints still fit next to the pin (%d <= %d px)" % [widest, status.size.x])

	# Clicking the pin: setting, file, button, Settings row, status line.
	var buildings_before: int = main.model.get_all_buildings().size()
	click_control(pin)
	await frames(2)
	check(main.settings.on_top == false, "click: on_top off")
	check(pin.get_meta("pinned") == false, "click: pin turns grey")
	check(pin.texture_normal.resource_path.ends_with("pin_off.png"), "click: grey texture")
	check(menu.on_top_button.text == "Off", "Settings row follows the pin")
	var cfg := ConfigFile.new()
	cfg.load(PATH)
	check(cfg.get_value("display", "on_top", null) == false, "click saves at once")
	check(main.model.get_all_buildings().size() == buildings_before, "click on the pin builds nothing")
	check(main.toolbar._status.text == "Always on top: off", "status line says off")
	check(not menu.is_open(), "pin click doesn't open the menu")

	# Settings row turns it back on and updates the pin.
	main.open_menu()
	menu.show_settings()
	await frames(2)
	check(menu.on_top_row.visible, "Settings row shown on desktop")
	click_control(menu.on_top_button)
	await frames(2)
	check(main.settings.on_top == true and menu.on_top_button.text == "On", "Settings row turns it on")
	check(pin.get_meta("pinned") == true, "pin follows the Settings row")
	var vp := Rect2(Vector2.ZERO, Vector2(256, 256))
	check(vp.encloses(menu.panel.get_global_rect()), "Settings page still fits 256 px")
	check(vp.encloses(menu.on_top_button.get_global_rect()), "on top button inside the window")
	cfg.load(PATH)
	check(cfg.get_value("display", "on_top", null) == true, "Settings row saves at once")
	menu.close()
	await frames(1)
	main.queue_free()
	await frames(2)


func _test_starts_off() -> void:
	var s := SettingsStore.new(PATH)
	s.on_top = false
	s.save()
	var main: Node = await new_main()
	check(main.settings.on_top == false, "saved off is loaded at start")
	check(main.toolbar.pin_button.get_meta("pinned") == false, "pin starts grey when saved off")
	check(main.menu.on_top_button.text == "Off", "Settings row starts Off when saved off")
	main.queue_free()
	await frames(2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _test_web() -> void:
	WindowSizer.pretend_web = true
	check(WindowSizer.set_on_top(root, true) == false, "web: set_on_top does nothing")
	var main: Node = await new_main()
	check(not main.toolbar.pin_button.visible, "web: pin button hidden")
	check(not main.menu.on_top_row.visible, "web: Settings row hidden")
	check(not main.menu.exit_button.visible, "web: Exit still hidden")
	check(main.toolbar.menu_button.visible, "web: menu button still shown")
	main.queue_free()
	await frames(2)
	WindowSizer.pretend_web = false
