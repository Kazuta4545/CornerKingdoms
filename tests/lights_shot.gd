extends "res://tests/test_base.gd"
## Stage L (the polish pass) screenshots: a meadow town with every kind of light
## (Keep fire, House and Manor windows, Gate, Watchtower and Barracks torches) by
## day, at dusk and at night, at night with Lights and Shadows off, and on the
## iPhone 13 portrait layout by day and by night. Needs a REAL window:
##   godot --path . -s res://tests/lights_shot.gd [-- --out=C:/dir/]
## PNGs (and _3x copies to look at): L_<view>_<phase>.png.

const PATH := "user://test_lights_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-polish/shots/L/"

var out := OUT
var main: Node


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
	Village.forced = 1
	DayNight.forced = 1
	TreesScript.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.day_night.set_process(false)
	_town()
	await frames(40)
	for p in [["day", 180.0], ["dusk", 390.0], ["night", 480.0]]:
		await _shot("desk_" + p[0], p[1])
	Look.lights = false
	Look.shadows = false
	Look.revision += 1
	await _shot("desk_night_off", 480.0)
	Look.reset()
	var plan := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)   # iPhone 13
	root.size = Vector2i(256, plan.height)
	root.content_scale_size = Vector2i(256, plan.height)
	main.apply_phone_layout(plan)
	await frames(6)
	await _shot("phone_day", 180.0)
	await _shot("phone_night", 480.0)
	Village.forced = -1
	DayNight.forced = -1
	TreesScript.forced = -1
	quit()


func _town() -> void:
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
	print("placed %d of %d" % [placed, want.size()])


func _shot(file: String, t: float) -> void:
	main.day_night.load_time(t)
	main.day_night._update_look()
	motion(Vector2(250, 60))
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + "L_%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + "L_%s_3x.png" % file)
	print("SHOT ", out + "L_%s.png" % file)
