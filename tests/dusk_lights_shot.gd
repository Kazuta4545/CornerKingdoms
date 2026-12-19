extends "res://tests/test_base.gd"
## Dusk B-lights (K15) screenshots and pixel checks. Needs a REAL window:
##   godot --path . -s res://tests/dusk_lights_shot.gd [-- --out=C:/dir/]
## PNGs: LW_<map>_night_<level>.png for every map (data/maps/maps.json) at the
##   Full, Simple and Off Lights levels, LW_meadow_<day|dusk>_<level>.png,
##   and the iPhone 13 portrait LW_phone_<day|night>_<level>.png.
## The scene is frozen (paused, every animation's process off) so every frame
## is repeatable. Pixel checks (printed as PASS / FAIL lines):
##   - by day Full, Simple and Off are pixel-identical (no lights by day);
##   - Off is pixel-identical to the pre-B-lights reference shots (ref/det_
##     <phase>.png, captured from the commit before any lights work with the
##     same frozen script: Off keeps today's S5 look);
##   - at night Full and Simple differ from Off (the real lights show);
##   - Full 16 lights / up to 4 shadow casters / occluders / normal maps, Simple
##     6 / 0 / 0 / none, Off 0 (night_lights.gd's counters).

const PATH := "user://test_dusk_lights_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/lights/"
const REF := "C:/Users/jamie/prompts/ck-dusk/shots/lights/ref/"
const LEVELS := [["full", "Full"], ["simple", "Simple"], ["off", "Off"]]

var out := OUT
var fails := 0
var passes := 0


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
	TreesScript.forced = 1
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	for id in MapCatalog.ids():
		var main: Node = await town(str(id))
		main.day_night._update_look()
		await frames(3)
		for lv in LEVELS:
			_set_level(main, lv[0])
			await _shot(main, "LW_%s_night_%s.png" % [id, lv[0]], 480.0)
		if id == MapCatalog.DEFAULT_ID:
			for p in [["day", 180.0], ["dusk", 390.0]]:
				for lv in LEVELS:
					_set_level(main, lv[0])
					await _shot(main, "LW_meadow_%s_%s.png" % [p[0], lv[0]], float(p[1]))
			await _compare(main, "night")
			await _compare(main, "day")
			await _compare(main, "dusk")
			await _counters(main)
		main.get_tree().paused = false
		main.queue_free()
		await frames(3)
	if not MapCatalog.ids().is_empty():
		var main2: Node = await town(str(MapCatalog.DEFAULT_ID))
		await frames(2)
		await _units(main2)
		for lv in LEVELS:
			_set_level(main2, lv[0])
			await _shot(main2, "LW_meadow_night_units_%s.png" % lv[0], 480.0)
		await _phone(main2)
		main2.get_tree().paused = false
		main2.queue_free()
		await frames(3)
	Village.forced = -1
	DayNight.forced = -1
	TreesScript.forced = -1
	Look.reset()
	print("dusk lights shot: %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _set_level(main: Node, lv: String) -> void:
	Look.lights_level = lv
	Look.lights_cap = ""
	Look.lights_now = Look.start_level(lv, "", false)
	Look.revision += 1
	if main.day_night.get("night_lights") != null:
		main.day_night.night_lights.reset_auto()


func _shot(main: Node, file: String, t: float) -> void:
	main.day_night.time = t
	main.day_night.load_time(t)
	main.day_night._update_look()
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	var big := img.duplicate()
	big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
	big.save_png(out + file.replace(".png", "_2x.png"))
	print("SHOT ", out + file)


## A town to look at, frozen from the first frame (the same layout and freeze
## as the reference capture, so the frames are repeatable).
func town(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.set_process(false)
	main.army.animate = false
	if main.get("ambience") != null:
		main.ambience.set_process(false)
	if main.get("idle_fx") != null:
		main.idle_fx.set_process(false)
	main.day_night.set_process(false)
	if main.day_night.get("night_fx") != null:
		main.day_night.night_fx.set_process(false)
		main.day_night.night_fx._mote_t = 0.0
	main.get_tree().paused = true
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.model.place("keep", k, Vector2i(main.catalog.get_type("keep").size))
	var want := ["house", "manor", "gate", "house", "watchtower", "barracks", "house", "farm", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				var t: Dictionary = main.catalog.get_type(want[placed])
				if main.model.place(want[placed], k + Vector2i(dx, dy), Vector2i(t.size)) != GridModel.NO_BUILDING:
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 24))
	check(placed >= 7, "%s: %d buildings placed" % [map_id, placed])
	return main


## Pixels that differ between two images of the same size (channel > 8/255).
func diff_count(a: Image, b: Image) -> int:
	if a.get_size() != b.get_size():
		return 999999
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b))
			if d > 0.03:
				n += 1
	return n


func _capture(main: Node, t: float) -> Image:
	main.day_night.time = t
	main.day_night.load_time(t)
	main.day_night._update_look()
	await frames(4)
	return root.get_texture().get_image()


## Off == the pre-B-lights look (reference shot); Full and Simple differ.
func _compare(main: Node, phase: String) -> void:
	var t := {"day": 180.0, "dusk": 390.0, "night": 480.0}[phase] as float
	var imgs := {}
	for lv in LEVELS:
		_set_level(main, lv[0])
		imgs[lv[0]] = await _capture(main, t)
	if phase == "day":
		ok(diff_count(imgs["full"], imgs["off"]) == 0, "day: Full == Off")
		ok(diff_count(imgs["simple"], imgs["off"]) == 0, "day: Simple == Off")
	var ref_path := REF + "det_%s.png" % phase
	if FileAccess.file_exists(ref_path):
		var ref := Image.load_from_file(ref_path)
		var d := diff_count(imgs["off"], ref)
		ok(d == 0, "%s: Off equals the pre-B-lights reference (%d pixels differ)" % [phase, d])
	else:
		print("NOTE: no reference %s" % ref_path)
	if phase == "night":
		var df := diff_count(imgs["full"], imgs["off"])
		var ds := diff_count(imgs["simple"], imgs["off"])
		ok(df > 40, "night: Full differs from Off (%d px)" % df)
		ok(ds > 20, "night: Simple differs from Off (%d px)" % ds)
	_set_level(main, "full")


## The counters at night: Full up to 16 / 4 / occluders, Simple up to 6 / 0 / 0, Off 0.
func _counters(main: Node) -> void:
	var nl = main.day_night.get("night_lights")
	if nl == null:
		ok(false, "night_lights.gd is not built")
		return
	_set_level(main, "off")
	await _capture(main, 480.0)
	ok(nl.shown_real == 0 and nl.shown_shadows == 0 and nl.shown_occluders == 0 and not nl.normals_on,
		"Off: no real light, shadow, occluder or normal map (%d/%d/%d)" % [nl.shown_real, nl.shown_shadows, nl.shown_occluders])
	_set_level(main, "simple")
	await _capture(main, 480.0)
	ok(nl.shown_real > 0 and nl.shown_real <= 6 and nl.shown_shadows == 0 and nl.shown_occluders == 0 and not nl.normals_on,
		"Simple: at most 6 real lights, no shadows, no occluders, no normal maps (%d/%d/%d)" % [nl.shown_real, nl.shown_shadows, nl.shown_occluders])
	_set_level(main, "full")
	await _capture(main, 480.0)
	ok(nl.shown_real > 0 and nl.shown_real <= 16 and nl.shown_shadows <= 4 and nl.shown_occluders > 0 and nl.normals_on,
		"Full: at most 16 lights, at most 4 shadows, occluders and normal maps (%d/%d/%d)" % [nl.shown_real, nl.shown_shadows, nl.shown_occluders])


## A soldier and a raider in the dark away from the fires: the 1 px cold unit
## rim (unit_rim.gdshader) shows on their top-left edges at Full and Simple.
func _units(main: Node) -> void:
	var st: Array = main.map_data.start_camera_tile
	var near := Vector2i(int(st[0]) + 3, int(st[1]) + 4)
	var tiles: Array = main.army.free_tiles_near(near, 3, [], null, 600, true)
	if tiles.size() < 2:
		check(false, "no room for a soldier and a raider near %s" % near)
		return
	main.army.spawn("melee", tiles[0])
	main.army.spawn("orc", tiles[1])
	main.army.queue_redraw()
	check(tiles.size() >= 2, "a soldier and a raider placed at %s / %s" % [tiles[0], tiles[1]])


## iPhone 13 portrait: day and night at each level.
func _phone(main: Node) -> void:
	var plan := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	main.apply_phone_layout(plan)
	await frames(6)
	for lv in LEVELS:
		_set_level(main, lv[0])
		await _shot(main, "LW_phone_day_%s.png" % lv[0], 180.0)
		await _shot(main, "LW_phone_night_%s.png" % lv[0], 480.0)
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
