extends "res://tests/test_base.gd"
## Dusk C-torches (K4) screenshots. Needs a REAL window:
##   godot --path . -s res://tests/dusk_torches_shot.gd [-- --out=C:/dir/]
## PNGs in shots/torches/: DT_desktop_<day|dusk|night>.png (a torch flame by a
## map torch), DT_camp_<day|night>.png (a camp's two braziers with their
## torches), DT_phone_<day|night>.png (iPhone 13 portrait). The scene is
## frozen (paused, the clocks stopped) so every frame is repeatable; the flame
## is caught at a fixed animation time.

const PATH := "user://test_dusk_torches_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const RuinsScript := preload("res://scripts/ruins.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/torches/"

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
	RuinsScript.forced = 1
	TorchesScript.forced = 1
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	RuinsScript.set_next_seed(12345)
	MapCatalog.pending_new = "meadow"
	var main: Node = await new_main()
	await frames(2)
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
	var ts = main.torches
	ok(ts != null, "torches node built")
	if ts == null:
		quit(1)
		return
	ts.set_process(false)
	ts._t = 0.4
	ts.sync(true)
	# The buildings of the town (a warm contrast around the Keep).
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.model.place("keep", k, Vector2i(main.catalog.get_type("keep").size))
	var want := ["house", "manor", "gate", "house", "watchtower", "barracks", "house"]
	var placed := 0
	for ring in range(3, 8):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				var t: Dictionary = main.catalog.get_type(want[placed])
				if main.model.place(want[placed], k + Vector2i(dx, dy), Vector2i(t.size)) != GridModel.NO_BUILDING:
					placed += 1
	ts.sync(true)
	# A view with a torch (and its neighbour): the first torch on the map.
	var target: Vector2 = ts.torches[0].pos if not ts.torches.is_empty() else Vector2(24, 20) * 16.0
	main.camera.set_cam(Vector2i(target) - Vector2i(112, 88))
	await frames(3)
	ok(ts.flames_in_view(main.day_night.world_view()) > 0,
		"a torch draws in the view (%d flames)" % ts.flames_in_view(main.day_night.world_view()))
	for p in [["day", 180.0], ["dusk", 390.0], ["night", 480.0]]:
		ts._t = 0.4
		main.day_night.time = float(p[1])
		main.day_night._update_look()
		ts._refresh_active()
		ts._redraw()
		await frames(5)
		var img: Image = root.get_texture().get_image()
		img.save_png(out + "DT_desktop_%s.png" % p[0])
		var big := img.duplicate()
		big.resize(img.get_width() * 2, img.get_height() * 2, Image.INTERPOLATE_NEAREST)
		big.save_png(out + "DT_desktop_%s_2x.png" % p[0])
		print("SHOT ", out + "DT_desktop_%s.png" % p[0])
	# The camp: the 2 braziers.
	var camps: Array = main.town.camps.camps if main.town.camps != null else []
	if not camps.is_empty():
		main.camera.set_cam(Vector2i(camps[0].center) * 16 - Vector2i(112, 88))
		await frames(3)
		for p in [["day", 180.0], ["night", 480.0]]:
			ts._t = 0.4
			main.day_night.time = float(p[1])
			main.day_night._update_look()
			ts._refresh_active()
			ts._redraw()
			await frames(5)
			var img2: Image = root.get_texture().get_image()
			img2.save_png(out + "DT_camp_%s.png" % p[0])
			print("SHOT ", out + "DT_camp_%s.png" % p[0])
	# iPhone 13 portrait: day and night, on the same torch.
	var plan := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	main.get_tree().paused = false
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	main.apply_phone_layout(plan)
	await frames(6)
	main.camera.set_cam(Vector2i(target) - Vector2i(112, 88))
	await frames(3)
	for p in [["day", 180.0], ["night", 480.0]]:
		ts._t = 0.4
		main.day_night.time = float(p[1])
		main.day_night._update_look()
		ts._refresh_active()
		ts._redraw()
		await frames(5)
		var img3: Image = root.get_texture().get_image()
		img3.save_png(out + "DT_phone_%s.png" % p[0])
		print("SHOT ", out + "DT_phone_%s.png" % p[0])
	main.get_tree().paused = false
	main.queue_free()
	await frames(2)
	TorchesScript.forced = -1
	RuinsScript.forced = -1
	TreesScript.forced = -1
	DayNight.forced = -1
	Village.forced = -1
	Look.reset()
	print("dusk torches shot: %d passed, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)
