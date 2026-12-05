extends "res://tests/test_base.gd"
## Phone layout: the long touch hint must be fully readable on the 390 px phone.
## It used to be cut off at the right edge ("2-finger drag p..."). Fails without
## toolbar.enable_phone_status_wrap() (the status label clips to one line).
##   godot --headless --path . -s res://tests/test_phone_hint.gd

const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = "user://test_phone_hint.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	var m: Node = await new_main()
	var tb = m.toolbar
	# A touch build: the long hint + the phone wrap.
	tb.enable_phone_status_wrap()
	tb.set_status("Tap build  Hold order  2-finger hold queues  2-finger drag pans")
	await frames(3)
	var st: Label = tb._status
	check(st.clip_text == false, "the phone status no longer clips text")
	check(st.autowrap_mode != TextServer.AUTOWRAP_OFF, "the phone status wraps words")
	var lines: int = st.get_line_count()
	check(lines >= 2, "the long touch hint wraps onto more than one line (got %d)" % lines)
	check(st.get_visible_line_count() >= lines,
		"every wrapped line of the hint is shown (%d of %d)" % [st.get_visible_line_count(), lines])
	var font_h: float = st.get_theme_font_size("font_size")
	check(st.size.y >= lines * font_h - 2,
		"the status label is tall enough for all its lines (%s >= %d x %s)" % [str(st.size.y), lines, str(font_h)])
	m.free()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	finish("phone hint tests")
