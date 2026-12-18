extends "res://tests/test_base.gd"
## Dusk B-palette screenshots: every played map by day (DayNight off: the raw
## Dusk palette sprites), dim day (the overcast day phase) and night, on the
## desktop 256 x 256 window and the iPhone 13 portrait (256 x 497).
## Needs a REAL window:
##   godot --path . -s res://tests/dusk_b_palette_shot.gd [-- --out=C:/dir/]
## Writes <map>_{day,dimday,night}.png and phone_<map>_{day,dimday,night}.png.

const PATH := "user://test_dusk_b_palette_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const MAPS := ["meadow", "greycrag_pass", "ashfall_caldera", "glacier_teeth"]
const TIMES := [["dimday", 180.0], ["night", 480.0]]

var out := "C:/Users/jamie/prompts/ck-dusk/shots/b-palette/"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	TreesScript.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for id in MAPS:
		var main: Node = await town(id)
		await frames(40)   # the placement floaters are gone
		main.day_night.set_process(false)
		# day: DayNight off, the raw Dusk palette sprites
		main.set_day_night(false)
		await shot("%s_day.png" % id)
		main.set_day_night(true)
		for p in TIMES:
			main.day_night.time = float(p[1])
			main.day_night._update_look()
			await shot("%s_%s.png" % [id, p[0]])
		await phone(id, main)
		main.queue_free()
		await frames(3)
	Village.forced = -1
	DayNight.forced = -1
	TreesScript.forced = -1
	quit()


func shot(file: String) -> void:
	motion(Vector2(250, 120))
	await frames(4)
	root.get_texture().get_image().save_png(out + file)
	print("SHOT ", out + file)


func town(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	for r in ["wood", "stone", "food", "gold"]:
		main.economy.resources.stock[r] = 999.0
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "watchtower"]
	var placed := 0
	for ring in range(3, 10):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	print("%s: %d buildings" % [map_id, placed])
	return main


func phone(id: String, main: Node) -> void:
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)   # iPhone 13: 256 x 497
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	var st: Array = main.map_data.start_camera_tile
	main.camera.jump_to(Vector2(int(st[0]) - 1, int(st[1]) - 1) * 16.0 + Vector2(16, 16))
	await frames(8)
	main.set_day_night(false)
	main.day_night._update_look()
	await shot("phone_%s_day.png" % id)
	main.set_day_night(true)
	for t in TIMES:
		main.day_night.time = float(t[1])
		main.day_night._update_look()
		await shot("phone_%s_%s.png" % [id, t[0]])
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
	await frames(3)
