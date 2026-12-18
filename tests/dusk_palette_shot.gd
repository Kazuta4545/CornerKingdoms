extends "res://tests/test_base.gd"
## Dusk pass step 4: day screenshots of the real game for the palette
## candidates (tools/palette_candidates.py recolours them). Needs a REAL window:
##   godot --path . -s res://tests/dusk_palette_shot.gd [-- --out=C:/dir/]
## Writes <map>_day.png for the four maps (a town with trees), fight_day.png
## (a soldier and a raider trading blows) and phone_day.png (iPhone 13 portrait).
## Day only (180 s): the sprites' own palette colours, untinted.

const PATH := "user://test_dusk_palette_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const MAPS := ["meadow", "greycrag_pass", "ashfall_caldera", "glacier_teeth"]

var out := "C:/Users/jamie/prompts/ck-dusk/shots/palette/in/"


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	TreesScript.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for id in MAPS:
		var main: Node = await town(id)
		await frames(40)
		main.day_night.time = 180.0
		main.day_night._update_look()
		await shot("%s_day.png" % id)
		if id == "meadow":
			await fight(main)
			await phone(main)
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
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	print("%s: %d buildings" % [map_id, placed])
	return main


func fight(main: Node) -> void:
	var st: Array = main.map_data.start_camera_tile
	var near := Vector2i(int(st[0]) + 2, int(st[1]) + 5)
	main.camera.jump_to(Vector2(near) * 16.0 + Vector2(8, 8))
	await frames(3)
	var tiles: Array = main.army.free_tiles_near(near, 4, [], null, 600, true)
	if tiles.size() < 4:
		print("FIGHT: no room")
		return
	var pairs := [["melee", "orc"], ["archer", "orc_archer"]]
	for i in pairs.size():
		var s: Dictionary = main.army.spawn(pairs[i][0], tiles[i * 2])
		var r: Dictionary = main.army.spawn(pairs[i][1], tiles[i * 2 + 1])
		s["order"] = "attack"
		s["target"] = r.uid
		r["order"] = "attack"
		r["target"] = s.uid
	for i in 6:
		main.army.step(0.1)
	main.day_night.time = 180.0
	main.day_night._update_look()
	main.army.queue_redraw()
	await shot("fight_day.png")


func phone(main: Node) -> void:
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)   # iPhone 13: 256 x 497, as phone_deck_shot
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	var st: Array = main.map_data.start_camera_tile
	main.camera.jump_to(Vector2(int(st[0]), int(st[1])) * 16.0)
	await frames(6)
	await shot("phone_day.png")
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
