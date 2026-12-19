extends "res://tests/test_base.gd"
## Dusk C-ground shots (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/dusk_ground_shot.gd
## Writes C:/Users/jamie/prompts/ck-dusk/shots/ground/<layout>_<phase>_<subject>.png
## Desktop 256 x 256 and iPhone 13 portrait, day and night:
##   pond   the lake shore: 1 px foam line, the reflected shore tree, the water
##          seam dither band, clumped decor and hollow fog (meadow)
##   seams  a rock block and its dithered seam band, decor (meadow)
##   town   the Keep and Houses with the 1 px darker ground ring (meadow)
## and desktop extra (day): pines on Glacier Teeth, bones on the ash lands.

const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/ground/"
const PATH := "user://dusk_ground_shot.cfg"
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const TreesScript := preload("res://scripts/trees.gd")
const TorchesScript := preload("res://scripts/torches.gd")
const TIMES := [["day", 180.0], ["night", 480.0]]

var main: Node
var shore_cell := Vector2i(24, 35)
var keep_at := Vector2i(22, 38)


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(OUT)
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	DayNight.forced = 1
	WeatherScript.forced = 0
	TreesScript.forced = 1
	TorchesScript.forced = 1
	GroundLook.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.day_night.set_process(false)
	main.hud_fade.test_mouse = Vector2(-1, -1)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	main.territory.bonus = 60.0
	main.territory._dirty = true
	# a Keep and a few Houses for the ring shot
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	keep_at = Vector2i(-1, -1)
	for y in range(34, 50):
		for x in range(16, 32):
			if main.economy.try_place(main.catalog.get_type("keep"), Vector2i(x, y)) == "":
				keep_at = Vector2i(x, y)
				break
		if keep_at.x >= 0:
			break
	if keep_at.x < 0:
		keep_at = k
		main.economy.try_place(main.catalog.get_type("keep"), keep_at)
	var want := ["house", "house", "farm", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), keep_at + Vector2i(dx, dy)) == "":
					placed += 1
	# a grown tree on the lake shore (so the reflection shows) and a boat-less pond
	var trees = main.town.trees
	for y in range(30, 40):
		for x in range(18, 30):
			var c := Vector2i(x, y)
			if main.model.terrain_at(c) != "water":
				continue
			for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
				var n: Vector2i = c + d
				if shore_cell == Vector2i(24, 35) and main.model.is_free(n) and not trees._by_tile.has(n) \
						and main.model.terrain_at(n) == "":
					trees.add_tree(n)
					shore_cell = c
					break
			if shore_cell != Vector2i(24, 35):
				break
		if shore_cell != Vector2i(24, 35):
			break
	print("  shore cell ", shore_cell, " reflections ", main.view.terrain.reflection_cells())
	await frames(30)
	main.show_message("", 0.0)
	for lay in ["desktop", "iphone13"]:
		if lay == "desktop":
			root.size = Vector2i(256, 256)
			root.content_scale_size = Vector2i(256, 256)
			main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
			await frames(4)
		else:
			var p: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
			root.size = Vector2i(256, p.height)
			root.content_scale_size = Vector2i(256, p.height)
			main.apply_phone_layout(p)
			await frames(4)
		await _shoot_layout(lay)
	main.free()
	await _other_maps()
	Village.forced = -1
	DayNight.forced = -1
	WeatherScript.reset()
	TreesScript.forced = -1
	TorchesScript.forced = -1
	GroundLook.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)


func _set_phase(t: float) -> void:
	main.day_night.time = t
	main.day_night._update_look()
	await frames(3)


func _shoot_layout(lay: String) -> void:
	# the pond shore: foam, reflection, water seam band, decor, hollow fog
	main.camera.jump_to(Vector2(shore_cell) * 16.0 + Vector2(8, 8))
	await frames(30)
	for phase in TIMES:
		await _set_phase(float(phase[1]))
		await _save("%s_%s_pond" % [lay, phase[0]])
	# the rock block and its seam band
	var obs: Array = main.map_data.get("obstacles", [])
	if not obs.is_empty():
		var r: Array = obs[0]
		var oc := Vector2i(int(r[0]) + int(r[2]), int(r[1]) + int(r[3]))
		main.camera.jump_to(Vector2(oc) * 16.0)
		await frames(30)
		for phase in TIMES:
			await _set_phase(float(phase[1]))
			await _save("%s_%s_seams" % [lay, phase[0]])
	# the town: the ground ring under the Keep and the Houses
	main.camera.jump_to(Vector2(keep_at) * 16.0 + Vector2(20, 20))
	await frames(30)
	for phase in TIMES:
		await _set_phase(float(phase[1]))
		await _save("%s_%s_town" % [lay, phase[0]])


func _other_maps() -> void:
	# Glacier Teeth: snow-heavy pines; Ashfall Caldera: bones half buried in the ash
	for id in ["glacier_teeth", "ashfall_caldera"]:
		MapCatalog.pending_new = id
		main = await new_main()
		main.caves.set_process(false)
		main.raids.set_process(false)
		root.size = Vector2i(256, 256)
		root.content_scale_size = Vector2i(256, 256)
		main.apply_phone_layout(PhoneLayout.plan(Vector2i(256, 256), 1.0, false))
		await frames(30)
		main.show_message("", 0.0)
		main.day_night.time = 180.0
		main.day_night._update_look()
		var trees = main.town.trees
		var target := Vector2i(24, 44)
		if id == "ashfall_caldera":
			for y in range(10, 60):
				for x in range(4, 44):
					if main.view.terrain.bones_at(Vector2i(x, y)) >= 0:
						target = Vector2i(x, y)
						break
				if target != Vector2i(24, 44):
					break
		elif trees != null and not trees.trees.is_empty():
			target = trees.trees[0].tile
		main.camera.jump_to(Vector2(target) * 16.0 + Vector2(8, 8))
		await frames(30)
		await _save("desktop_day_%s" % ("pines" if id == "glacier_teeth" else "bones"))
		main.day_night.time = 480.0
		main.day_night._update_look()
		await frames(4)
		await _save("desktop_night_%s" % ("pines" if id == "glacier_teeth" else "bones"))
		main.queue_free()
		await frames(3)


func _save(shot_name: String) -> void:
	motion(Vector2(250, 120))
	await frames(2)
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("  no image (headless?) for ", shot_name)
		return
	img.save_png(OUT + shot_name + ".png")
	print("  SHOT %s (%dx%d)" % [shot_name, img.get_width(), img.get_height()])
