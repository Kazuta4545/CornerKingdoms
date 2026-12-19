extends "res://tests/test_base.gd"
## Dusk C-weather-fx screenshots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_weatherfx_shot.gd [-- --out=C:/dir/]
## PNGs in shots/weatherfx/:
##   weatherfx_256_<kind>_<day|night>.png      desktop 256 x 256 (meadow; snow on glacier_teeth)
##   weatherfx_256_<kind>_<day|night>_2x.png    the same at 2x for a closer look
##   weatherfx_phone_<kind>_<day|night>.png    iPhone 13 portrait without the 2x
##   weatherfx_256_storm_off_night.png         the Lights = Off screen flash instead of the light
##   weatherfx_phone_storm_off_night.png
## The clocks are frozen and fx.t is set per kind, so every frame is repeatable.
## Uses user://test_dusk_weatherfx_shot.cfg.

const PATH := "user://test_dusk_weatherfx_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const IdleFxScript := preload("res://scripts/idle_fx.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/weatherfx/"
const T_AT := {"rain": 1.3, "fog": 2.0, "storm": 1.3, "snow": 1.7}
const DAY := 180.0
const NIGHT := 480.0

var out := OUT
var passes := 0
var fails := 0


func ok(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("PASS: ", label)
	else:
		fails += 1
		print("FAIL: ", label)


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Look.reset()
	Look.touch_override = 0
	Village.forced = 1
	DayNight.forced = 1
	TorchesScript.forced = 1
	Weather.forced = 1
	IdleFxScript.forced = 1
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	# --- meadow: rain, fog, storm (desktop, then phone) ----------------------
	MapCatalog.pending_new = "meadow"
	var main: Node = await new_main()
	await frames(2)
	_town(main)
	_freeze(main)
	var fx = main.get_node("Weather").fx
	ok(fx != null and fx.enabled, "the weather fx node is built")
	if fx == null:
		quit(1)
		return
	for kind in ["rain", "fog", "storm"]:
		for p in [["day", DAY], ["night", NIGHT]]:
			_show(main, fx, kind, float(p[1]), kind == "storm")
			await frames(5)
			await _shot("weatherfx_256_%s_%s.png" % [kind, p[0]], true)
	# Lights = Off: the screen flash instead of the light.
	Look.lights_level = "off"
	Look.lights_now = "off"
	_show(main, fx, "storm", NIGHT, true)
	await frames(5)
	await _shot("weatherfx_256_storm_off_night.png", true)
	Look.lights_level = "auto"
	Look.lights_now = "full"
	# The iPhone 13 portrait canvas.
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(6)
	main.camera.jump_to(Vector2(23 * 16 + 8, 40 * 16 + 8))
	await frames(3)
	for kind in ["rain", "fog", "storm"]:
		for p in [["day", DAY], ["night", NIGHT]]:
			_show(main, fx, kind, float(p[1]), kind == "storm")
			await frames(5)
			await _shot("weatherfx_phone_%s_%s.png" % [kind, p[0]], false)
	Look.lights_level = "off"
	Look.lights_now = "off"
	_show(main, fx, "storm", NIGHT, true)
	await frames(5)
	await _shot("weatherfx_phone_storm_off_night.png", false)
	Look.lights_level = "auto"
	Look.lights_now = "full"
	main.queue_free()
	await frames(3)

	# --- glacier_teeth: snow (flakes and roof caps), desktop then phone -------
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	Weather.pinned = ""
	MapCatalog.pending_new = "glacier_teeth"
	main = await new_main()
	await frames(2)
	_town(main)
	_freeze(main)
	fx = main.get_node("Weather").fx
	ok(fx != null and fx.enabled, "the weather fx node is built on glacier_teeth")
	if fx != null:
		for p in [["day", DAY], ["night", NIGHT]]:
			_show(main, fx, "snow", float(p[1]), false)
			await frames(5)
			await _shot("weatherfx_256_snow_%s.png" % p[0], true)
		var plan2: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
		root.size = Vector2i(256, int(plan2.height))
		root.content_scale_size = Vector2i(256, int(plan2.height))
		main.apply_phone_layout(plan2)
		await frames(6)
		main.camera.jump_to(Vector2(23 * 16 + 8, 40 * 16 + 8))
		await frames(3)
		for p in [["day", DAY], ["night", NIGHT]]:
			_show(main, fx, "snow", float(p[1]), false)
			await frames(5)
			await _shot("weatherfx_phone_snow_%s.png" % p[0], false)
	main.queue_free()
	await frames(3)
	Weather.reset()
	TorchesScript.forced = -1
	IdleFxScript.forced = -1
	Village.forced = -1
	DayNight.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	print("weather fx shots: %d checks passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)


## A town to look at: a Keep and a few Houses, a Farm, a Storehouse and a
## Woodcutter near the player's start.
func _town(m: Node) -> void:
	for r in ["wood", "stone", "food", "gold"]:
		m.economy.resources.stock[r] = 9999.0
	m.territory.bonus = 60.0
	var st: Array = m.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	m.economy.try_place(m.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "manor"]
	var placed := 0
	for ring in range(3, 10):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if m.economy.try_place(m.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	m.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	ok(placed >= 7, "%s: %d buildings placed" % [str(m.map_id), placed])


## Stop every clock so the frames repeat.
func _freeze(m: Node) -> void:
	m.set_process(false)
	m.caves.set_process(false)
	m.raids.set_process(false)
	m.army.animate = false
	if m.get("research") != null:
		m.research.set_process(false)
	if m.get("dungeons") != null:
		m.dungeons.set_process(false)
	if m.get("day_night") != null:
		m.day_night.set_process(false)
		if m.day_night.get("night_fx") != null:
			m.day_night.night_fx.set_process(false)
	if m.get("ambience") != null:
		m.ambience.set_process(false)
	if m.get("idle_fx") != null:
		m.idle_fx.set_process(false)
	if m.get("life_fx") != null:
		m.life_fx.set_process(false)
	if m.get("torches") != null:
		m.torches.set_process(false)
		m.torches._t = 0.4
		m.torches.sync(true)
	var wn = m.get_node_or_null("Weather")
	if wn != null and wn.get("fx") != null:
		wn.fx.set_process(false)


## Put the clock and the fx at fixed places for `kind` at night (`night_t` 0 =
## day, 1 = night), `flash` = catch a lightning flash mid-strength.
func _show(m: Node, fx: Node, kind: String, time_s: float, flash: bool) -> void:
	Weather.pinned = kind
	fx.t = float(T_AT.get(kind, 1.0))
	fx.flash_cd = 999.0
	fx.flash_left = 0.11 if (kind == "storm" and flash) else 0.0
	fx.snow_w = 1.0 if kind == "snow" else 0.0
	m.day_night.time = time_s
	m.day_night._update_look()
	if m.get("torches") != null:
		m.torches._t = 0.4
		m.torches._redraw()
	fx.advance(0.0)


func _shot(file: String, also_2x: bool) -> void:
	await frames(3)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	print("SHOT ", out + file)
	if also_2x:
		var big: Image = img.duplicate()
		big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		big.save_png(out + file.replace(".png", "_2x.png"))
		print("SHOT ", out + file.replace(".png", "_2x.png"))
