extends "res://tests/test_base.gd"
## Day and night, stage D1: the four phases on the three maps with the HUD on
## (the HUD, the toolbar and the panels must stay untinted), one night shot of a
## soldier and a raider fighting (their HP bars are drawn over the darkness), and
## the frame time at night vs the look off. Needs a REAL window (not --headless):
##   godot --path . -s res://tests/day_night_shot.gd [-- --out=C:/dir/]
## PNGs: d1_<map>_<phase>.png and d1_fight_night.png.
## Uses user://test_day_night_shot.cfg, never the real settings.

const PATH := "user://test_day_night_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const OUT := "C:/Users/jamie/prompts/ck-daynight/shots/"
const MAPS := ["meadow", "glacier_teeth", "ashfall_caldera"]
## The middle of each phase's span: where its values are reached (day 0-360,
## dusk 360-420, night 420-540, dawn 540-600).
const TIMES := [["day", 180.0], ["dusk", 390.0], ["night", 480.0], ["dawn", 570.0]]

var out := OUT


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	if not out.ends_with("/"):
		out += "/"
	DirAccess.make_dir_recursive_absolute(out)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	for id in MAPS:
		var main: Node = await town(id)
		await frames(40)   # the placement floaters are gone
		for p in TIMES:
			main.day_night.time = float(p[1])
			main.day_night._update_look()
			await shot("d1_%s_%s.png" % [id, p[0]])
		if id == "meadow":
			await fight(main)
			await identity(main)
			await timing(main)
		main.queue_free()
		await frames(3)
	Village.forced = -1
	DayNight.forced = -1
	quit()


func shot(file: String) -> void:
	motion(Vector2(250, 120))
	await frames(4)
	root.get_texture().get_image().save_png(out + file)
	print("SHOT ", out + file)


## A town to look at: a Keep and a few Houses (their lights and windows), plus a
## Farm, a Storehouse and a Woodcutter so the map is not empty.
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
				var at := k + Vector2i(dx, dy)
				if main.economy.try_place(main.catalog.get_type(want[placed]), at) == "":
					placed += 1
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 16))
	check(placed >= 7, "%s: %d buildings placed" % [map_id, placed])
	return main


## A soldier and a raider trading blows at night: both HP bars must be readable.
func fight(main: Node) -> void:
	main.day_night.time = 480.0
	var st: Array = main.map_data.start_camera_tile
	var near := Vector2i(int(st[0]) + 2, int(st[1]) + 5)
	main.camera.jump_to(Vector2(near) * 16.0 + Vector2(8, 8))
	await frames(3)
	var tiles: Array = main.army.free_tiles_near(near, 2, [], null, 600, true)
	if tiles.size() < 2:
		print("FIGHT: no room for two")
		return
	var soldier: Dictionary = main.army.spawn("melee", tiles[0])
	var raider: Dictionary = main.army.spawn("orc", tiles[1])
	soldier["order"] = "attack"
	soldier["target"] = raider.uid
	raider["order"] = "attack"
	raider["target"] = soldier.uid
	for i in 8:   # a short exchange: neither dies, both take a hit
		main.army.step(0.1)
	# Both bars clearly hurt for the shot.
	soldier.hp = maxi(1, soldier.max_hp - 3)
	raider.hp = maxi(1, raider.max_hp - 4)
	main.day_night.time = 480.0
	main.day_night._update_look()
	main.army.queue_redraw()
	await shot("d1_fight_night.png")
	print("FIGHT soldier %d/%d, raider %d/%d, %d units on screen" % [soldier.hp, soldier.max_hp,
		raider.hp, raider.max_hp, main.army.units.size()])


## The middle of the day must be pixel-identical to the look off (the shader is
## a no-op there: min(day, 1) with a white tint). Paused, so no unit animates
## between the two captures.
func identity(main: Node) -> void:
	main.day_night.time = 180.0
	main.day_night._update_look()
	main.get_tree().paused = true
	await frames(3)
	var a: Image = root.get_texture().get_image()
	main.set_day_night(false)
	await frames(3)
	var b: Image = root.get_texture().get_image()
	var differ := 0
	var worst := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			var d := maxf(maxf(absf(ca.r - cb.r), absf(ca.g - cb.g)), absf(ca.b - cb.b))
			if d > 0.008:
				differ += 1
				worst = maxi(worst, roundi(d * 255.0))
	print("DAY vs OFF: %d of %d pixels differ by more than 2/255 (worst %d/255)" %
		[differ, a.get_width() * a.get_height(), worst])
	main.set_day_night(true)
	main.get_tree().paused = false
	await frames(3)


## Average frame time over 600 frames: night on, then the look off, on meadow.
func timing(main: Node) -> void:
	main.day_night.time = 480.0
	main.set_day_night(true)
	await frames(20)
	var t0 := Time.get_ticks_usec()
	await frames(600)
	var on_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / 600.0
	main.set_day_night(false)
	await frames(20)
	var t1 := Time.get_ticks_usec()
	await frames(600)
	var off_ms := float(Time.get_ticks_usec() - t1) / 1000.0 / 600.0
	main.set_day_night(true)
	await frames(5)
	print("FRAME TIME meadow, 600 frames each, vsync off: night %.3f ms/frame, look off %.3f ms/frame (%.3f ms more)" %
		[on_ms, off_ms, on_ms - off_ms])
