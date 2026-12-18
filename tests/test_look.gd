extends "res://tests/test_base.gd"
## The polish pass's look switches (Settings > Graphics): Lights (Dusk B-lights
## K15: Auto / Full / Simple / Off), Shadows, Effects and Reduce motion. They
## live in settings.cfg ([look] lights / lights_cap, [display] shadows...),
## are copied into the static `Look` (scripts/look.gd) that every drawing
## script reads, and the Graphics page of the pause menu flips them. Run:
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
	check(a.lights_level == "auto" and a.lights_cap == "", "no file: Lights Auto, no cap")
	check(a.shadows and a.effects and not a.reduce_motion,
		"no file: Shadows and Effects on, Reduce motion off")
	a.lights_level = "simple"
	a.lights_cap = "simple"
	a.shadows = false
	a.effects = false
	a.reduce_motion = true
	check(a.save() == OK, "save OK")
	var b := SettingsStore.new(PATH)
	b.load_file()
	check(b.lights_level == "simple" and b.lights_cap == "simple",
		"a new store reads [look] lights and lights_cap back")
	check(not b.shadows and not b.effects and b.reduce_motion,
		"a new store reads the other three switches back")
	var raw := ConfigFile.new()
	raw.load(PATH)
	check(raw.get_value("look", "lights", "") == "simple" and raw.get_value("look", "lights_cap", "") == "simple",
		"written under [look] lights / lights_cap")
	check(not raw.has_section_key("display", "lights"), "the old [display] lights key is not written any more")
	for k in ["shadows", "effects", "reduce_motion"]:
		raw.set_value("display", k, "yes")
	raw.save(PATH)
	var c := SettingsStore.new(PATH)
	c.load_file()
	check(c.shadows and c.effects and not c.reduce_motion,
		"a value that is not true/false falls back to the default")
	# The upgrade from the old [display] lights = true / false switch: true ->
	# Auto, false -> Off (K15).
	for pair in [[true, "auto"], [false, "off"]]:
		var old := ConfigFile.new()
		old.set_value("display", "lights", pair[0])
		old.save(PATH)
		var u := SettingsStore.new(PATH)
		u.load_file()
		check(u.lights_level == pair[1], "old lights = %s reads as %s (%s)" % [str(pair[0]), pair[1], u.lights_level])
	# Junk: the default.
	var junk := ConfigFile.new()
	junk.set_value("look", "lights", "disco")
	junk.set_value("look", "lights_cap", "ultra")
	junk.save(PATH)
	var j := SettingsStore.new(PATH)
	j.load_file()
	check(j.lights_level == "auto" and j.lights_cap == "", "junk lights values fall back to Auto, no cap")
	# A bool under [look] lights is read as the old switch too (true -> auto, false -> off).
	var mix := ConfigFile.new()
	mix.set_value("look", "lights", false)
	mix.save(PATH)
	var m := SettingsStore.new(PATH)
	m.load_file()
	check(m.lights_level == "off", "a bool under [look] lights: false -> Off (%s)" % m.lights_level)


func _test_look() -> void:
	Look.reset()
	Look.touch_override = 0   # a desktop: Auto starts Full
	check(Look.lights and Look.lights_level == "auto" and Look.lights_now == "full",
		"desktop Auto starts at Full")
	check(Look.shadows and Look.effects and not Look.reduce_motion,
		"Look starts with every layer on and motion on")
	var s := SettingsStore.new(PATH)
	s.lights_level = "off"
	s.reduce_motion = true
	var rev := Look.revision
	Look.apply(s)
	check(Look.lights_now == "off" and Look.shadows and Look.effects and Look.reduce_motion,
		"Look.apply copies the settings (Lights Off)")
	check(Look.revision == rev + 1, "Look.apply bumps the revision (cached drawings redraw)")
	check(not Look.motion(), "Look.motion() is false under Reduce motion")
	Look.reset()
	check(Look.motion(), "Look.motion() is true by default")
	# Simple starts Auto on a touch device; a hand-picked level stays put.
	check(Look.start_level("auto", "", true) == "simple", "touch Auto starts at Simple")
	check(Look.start_level("auto", "simple", false) == "simple", "a saved Simple cap: desktop Auto starts Simple")
	check(Look.start_level("auto", "off", false) == "off", "a saved Off cap: Auto starts Off")
	check(Look.start_level("full", "off", false) == "full", "a hand-picked Full ignores the cap")
	check(Look.start_level("full", "", true) == "full", "a hand-picked Full stays Full on a touch device")
	# The Auto fallback: Full -> Simple -> Off, and never further.
	Look.reset()
	Look.touch_override = 0
	Look.apply(SettingsStore.new(PATH))
	check(Look.lights_now == "full" and Look.step_down() == "simple" and Look.lights_cap == "simple",
		"step_down: Full -> Simple, the cap is Simple")
	check(Look.real_lights() and Look.step_down() == "off" and Look.lights_cap == "off" and not Look.real_lights(),
		"step_down: Simple -> Off, the cap is Off")
	check(Look.step_down() == "" and Look.lights_now == "off", "step_down at Off: nothing, never back up")
	Look.lights_level = "full"
	Look.lights_cap = ""
	Look.lights_now = "full"
	Look.lights = true
	check(Look.step_down() == "" and Look.lights_now == "full", "a level picked by hand: Auto is off, no step down")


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
	var rows := {"shadows": menu.shadows_button, "effects": menu.effects_button,
		"reduce_motion": menu.reduce_motion_button}
	check(menu.lights_button.text == "Auto" and rows.shadows.text == "On" and rows.effects.text == "On"
		and rows.reduce_motion.text == "Off", "the rows read Auto, On, On, Off")
	# The Lights row cycles Auto -> Full -> Simple -> Off -> Auto, saved as it goes.
	var wanted := [["Full", "full", "full"], ["Simple", "simple", "simple"], ["Off", "off", "off"], ["Auto", "auto", "full"]]
	for w in wanted:
		var rev := Look.revision
		menu.lights_button.pressed.emit()
		check(s.lights_level == w[1] and Look.lights_level == w[1] and Look.lights_now == w[2],
			"Lights press: %s (setting %s, level %s)" % [w[0], s.lights_level, Look.lights_now])
		check(Look.revision > rev, "Lights press bumps Look.revision (%s)" % w[0])
		var disk := SettingsStore.new(PATH)
		disk.load_file()
		check(disk.lights_level == w[1], "Lights %s: saved at once" % w[0])
		check(menu.lights_button.text == w[0], "the Lights button shows %s (%s)" % [w[0], menu.lights_button.text])
	for k in rows:
		var before: bool = s.get(k)
		var rev := Look.revision
		rows[k].pressed.emit()
		check(s.get(k) == not before, "%s: one press flips the setting" % k)
		var now := {"shadows": Look.shadows, "effects": Look.effects, "reduce_motion": Look.reduce_motion}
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
