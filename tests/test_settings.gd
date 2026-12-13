extends "res://tests/test_base.gd"
## Settings file + audio buses (headless). Run:
##   godot --headless --path . -s res://tests/test_settings.gd
## Restart check (two separate runs of the game process):
##   godot --headless --path . -s res://tests/test_settings.gd -- --phase=write
##   godot --headless --path . -s res://tests/test_settings.gd -- --phase=read
## Uses user://test_settings.cfg, never the real user://settings.cfg.

const PATH := "user://test_settings.cfg"


func _initialize() -> void:
	var phase := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--phase="):
			phase = a.substr(8)
	if phase == "write":
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
		var s := SettingsStore.new(PATH)
		s.sfx = 35
		s.bgm = 0
		s.scale = 3
		check(s.save() == OK, "saved")
		print("wrote sfx=35 bgm=0 scale=3 to ", ProjectSettings.globalize_path(PATH))
	elif phase == "read":
		var s := SettingsStore.new(PATH)
		check(s.load_file(), "file exists after restart")
		check(s.sfx == 35 and s.bgm == 0 and s.scale == 3,
			"values survived the restart (sfx=%d bgm=%d scale=%d)" % [s.sfx, s.bgm, s.scale])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	else:
		_test_store()
		_test_display_mode()
		_test_buses()
	finish("settings tests")


func _test_store() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var a := SettingsStore.new(PATH)
	check(not a.load_file(), "no file yet: load_file() is false")
	check(a.sfx == SettingsStore.DEFAULT_VOLUME and a.bgm == SettingsStore.DEFAULT_VOLUME
		and a.scale == SettingsStore.DEFAULT_SCALE, "no file: defaults")
	a.sfx = 15
	a.bgm = 100
	a.scale = 2
	check(a.save() == OK, "save OK")
	var b := SettingsStore.new(PATH)
	check(b.load_file(), "load OK")
	check(b.sfx == 15 and b.bgm == 100 and b.scale == 2, "a new store reads the saved values")

	# Broken / out-of-range values fall back or clamp
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "sfx", 250)
	cfg.set_value("audio", "bgm", "loud")
	cfg.set_value("display", "scale", 9)
	cfg.save(PATH)
	var c := SettingsStore.new(PATH)
	c.load_file()
	check(c.sfx == 100, "sfx 250 clamps to 100 (%d)" % c.sfx)
	check(c.bgm == SettingsStore.DEFAULT_VOLUME, "bgm 'loud' falls back to default (%d)" % c.bgm)
	check(c.scale == WindowSizer.MAX_SCALE, "scale 9 clamps to 4 (%d)" % c.scale)

	# default_path is what the game uses; tests can redirect it
	var old := SettingsStore.default_path
	check(old == "user://settings.cfg", "game file is user://settings.cfg")
	SettingsStore.default_path = PATH
	check(SettingsStore.new().path == PATH, "default_path redirect works")
	SettingsStore.default_path = old
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


func _test_display_mode() -> void:
	# The window mode, the pixel size and the Window mode's rect (stage 4): three
	# new [display] keys. An old file without them is today's game: Corner, auto.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var a := SettingsStore.new(PATH)
	check(a.load_file() == false, "mode: no file yet")
	check(a.mode == "corner", "mode: an old file (none) is Corner (%s)" % a.mode)
	check(a.pixel == 0, "pixel: none is 0 = auto (%d)" % a.pixel)
	check(not a.has_window_rect(), "window_rect: none is no rect")
	a.mode = "full"
	a.pixel = 3
	a.window_rect = Rect2i(100, 50, 1280, 720)
	check(a.save() == OK, "mode: save OK")
	var cfg := ConfigFile.new()
	check(cfg.load(PATH) == OK, "mode: the file loads")
	check(cfg.get_value("display", "mode", "") == "full", "mode: written under [display] mode")
	check(cfg.get_value("display", "pixel", -1) == 3, "pixel: written under [display] pixel")
	check(cfg.get_value("display", "window_rect", null) == Rect2i(100, 50, 1280, 720),
		"window_rect: written under [display] window_rect")
	var b := SettingsStore.new(PATH)
	check(b.load_file(), "mode: file exists")
	check(b.mode == "full" and b.pixel == 3 and b.window_rect == Rect2i(100, 50, 1280, 720),
		"mode: the round trip keeps full / 3 / the rect (%s %d %s)" % [b.mode, b.pixel, b.window_rect])

	# Junk falls back: an unknown mode is Corner, a broken pixel size is auto.
	cfg = ConfigFile.new()
	cfg.set_value("display", "mode", "banana")
	cfg.set_value("display", "pixel", "big")
	cfg.set_value("display", "window_rect", "nowhere")
	cfg.save(PATH)
	var c := SettingsStore.new(PATH)
	c.load_file()
	check(c.mode == "corner", "mode: 'banana' falls back to Corner (%s)" % c.mode)
	check(c.pixel == 0, "pixel: 'big' falls back to auto (%d)" % c.pixel)
	check(not c.has_window_rect(), "window_rect: 'nowhere' falls back to no rect")
	check(SettingsStore.clean_mode("window") == "window" and SettingsStore.clean_mode("WINDOW") == "corner"
		and SettingsStore.clean_mode("full") == "full" and SettingsStore.clean_mode(null) == "corner",
		"clean_mode: only the three modes, exactly")
	check(SettingsStore.clean_pixel(-2) == 0 and SettingsStore.clean_pixel(2) == 2
		and SettingsStore.clean_pixel(99) == SettingsStore.PIXEL_MAX,
		"clean_pixel: 0..PIXEL_MAX, junk 0")


func _test_buses() -> void:
	var sfx := AudioServer.get_bus_index("SFX")
	var bgm := AudioServer.get_bus_index("BGM")
	check(sfx > 0 and bgm > 0, "SFX and BGM buses exist (from default_bus_layout.tres): %d %d" % [sfx, bgm])
	check(AudioServer.get_bus_send(sfx) == &"Master" and AudioServer.get_bus_send(bgm) == &"Master",
		"both buses send to Master")
	SettingsStore.set_bus_percent("SFX", 100)
	check(not AudioServer.is_bus_mute(sfx) and is_equal_approx(AudioServer.get_bus_volume_db(sfx), 0.0),
		"100% = 0 dB, not muted")
	SettingsStore.set_bus_percent("SFX", 50)
	check(absf(AudioServer.get_bus_volume_db(sfx) - linear_to_db(0.5)) < 0.01,
		"50%% = %.2f dB" % AudioServer.get_bus_volume_db(sfx))
	SettingsStore.set_bus_percent("SFX", 0)
	check(AudioServer.is_bus_mute(sfx), "0% mutes SFX")
	SettingsStore.set_bus_percent("SFX", 5)
	check(not AudioServer.is_bus_mute(sfx), "back above 0 unmutes")
	SettingsStore.set_bus_percent("BGM", 0)
	check(AudioServer.is_bus_mute(bgm) and not AudioServer.is_bus_mute(sfx), "BGM mute doesn't touch SFX")
	var s := SettingsStore.new(PATH)
	s.sfx = 40
	s.bgm = 70
	s.apply_audio()
	check(absf(AudioServer.get_bus_volume_db(sfx) - linear_to_db(0.4)) < 0.01
		and absf(AudioServer.get_bus_volume_db(bgm) - linear_to_db(0.7)) < 0.01
		and not AudioServer.is_bus_mute(bgm), "apply_audio sets both buses")
	check(SettingsStore.ensure_bus("Extra") == AudioServer.get_bus_index("Extra"), "missing bus is created")
