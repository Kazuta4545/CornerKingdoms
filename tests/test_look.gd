extends "res://tests/test_base.gd"
## The polish pass's look switches (Settings > Graphics): Lights, Shadows,
## Effects and Reduce motion. They live in settings.cfg [display], are copied
## into the static `Look` (scripts/look.gd) that every drawing script reads,
## and the Graphics page of the pause menu flips them. Run:
##   godot --headless --path . -s res://tests/test_look.gd
## Uses user://test_look.cfg, never the real user://settings.cfg.

const PATH := "user://test_look.cfg"
const PauseMenuScript := preload("res://scripts/pause_menu.gd")


func _initialize() -> void:
	_test_store()
	_test_look()
	await _test_page()
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	finish("look tests")


func _test_store() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var a := SettingsStore.new(PATH)
	check(a.lights and a.shadows and a.effects and not a.reduce_motion,
		"no file: Lights, Shadows and Effects on, Reduce motion off")
	a.lights = false
	a.shadows = false
	a.effects = false
	a.reduce_motion = true
	check(a.save() == OK, "save OK")
	var b := SettingsStore.new(PATH)
	b.load_file()
	check(not b.lights and not b.shadows and not b.effects and b.reduce_motion,
		"a new store reads the four switches back")
	var cfg := ConfigFile.new()
	for k in ["lights", "shadows", "effects", "reduce_motion"]:
		cfg.set_value("display", k, "yes")
	cfg.save(PATH)
	var c := SettingsStore.new(PATH)
	c.load_file()
	check(c.lights and c.shadows and c.effects and not c.reduce_motion,
		"a value that is not true/false falls back to the default")


func _test_look() -> void:
	Look.reset()
	check(Look.lights and Look.shadows and Look.effects and not Look.reduce_motion,
		"Look starts with every layer on and motion on")
	var s := SettingsStore.new(PATH)
	s.lights = false
	s.reduce_motion = true
	var rev := Look.revision
	Look.apply(s)
	check(not Look.lights and Look.shadows and Look.effects and Look.reduce_motion,
		"Look.apply copies the settings")
	check(Look.revision == rev + 1, "Look.apply bumps the revision (cached drawings redraw)")
	check(not Look.motion(), "Look.motion() is false under Reduce motion")
	Look.reset()
	check(Look.motion(), "Look.motion() is true by default")


func _test_page() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var s := SettingsStore.new(PATH)
	Look.reset()
	var menu: Control = PauseMenuScript.new()
	root.add_child(menu)
	menu.build(s)
	menu.visible = true
	await process_frame
	menu.show_settings()
	check(menu.get("graphics_button") != null and menu.graphics_button.is_visible_in_tree(),
		"the Settings page has a Graphics button")
	if menu.get("graphics_button") == null:
		menu.queue_free()
		return
	menu.graphics_button.pressed.emit()
	check(menu.graphics_page.is_visible_in_tree() and not menu.settings_page.visible,
		"Graphics opens its own page")
	var rows := {"lights": menu.lights_button, "shadows": menu.shadows_button,
		"effects": menu.effects_button, "reduce_motion": menu.reduce_motion_button}
	check(rows.lights.text == "On" and rows.shadows.text == "On" and rows.effects.text == "On"
		and rows.reduce_motion.text == "Off", "the four rows read On, On, On, Off")
	for k in rows:
		var before: bool = s.get(k)
		var rev := Look.revision
		rows[k].pressed.emit()
		check(s.get(k) == not before, "%s: one press flips the setting" % k)
		var now := {"lights": Look.lights, "shadows": Look.shadows, "effects": Look.effects,
			"reduce_motion": Look.reduce_motion}
		check(now[k] == s.get(k) and Look.revision > rev, "%s: Look follows at once" % k)
		var disk := SettingsStore.new(PATH)
		disk.load_file()
		check(disk.get(k) == s.get(k), "%s: saved at once" % k)
		check(rows[k].text == ("On" if s.get(k) else "Off"), "%s: the button shows it" % k)
	# Esc on the Graphics page goes back to Settings, not out of the menu.
	key(KEY_ESCAPE)
	await process_frame
	check(menu.settings_page.visible and not menu.graphics_page.visible and menu.visible,
		"Esc on Graphics returns to Settings")
	menu.graphics_button.pressed.emit()
	menu.graphics_back.pressed.emit()
	check(menu.settings_page.visible and not menu.graphics_page.visible, "Back returns to Settings")
	# The settings page still fits the 256 px window with the new row.
	menu.show_settings()
	await process_frame
	var h: float = menu.panel.get_combined_minimum_size().y
	check(h <= 256.0, "the Settings panel is %d px tall (at most 256)" % h)
	menu.queue_free()
