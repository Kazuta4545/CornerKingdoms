extends "res://tests/test_base.gd"
## Dusk C-life screenshots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_life_shot.gd [-- --out=C:/dir/]
## PNGs in out (default prompts/ck-dusk/shots/life/):
##   life_256_day.png        crows crossing, falling leaves, smoker embers, footstep prints
##   life_256_dusk.png       hand torches fading in at dusk
##   life_256_night.png      hand torches + flames + glows, moths, smoker puffs, refuge windows/smoke
##   life_256_night_off.png  Lights = Off: no torches (the same night)
##   life_phone_day.png / life_phone_night.png   the iPhone 13 portrait canvas
## Uses user://test_dusk_life_shot.cfg.

const PATH := "user://test_dusk_life_shot.cfg"
const LifeFxScript := preload("res://scripts/life_fx.gd")
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TreesScript := preload("res://scripts/trees.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/life/"
const DAY := 180.0
const DUSK := 390.0
const NIGHT := 480.0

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
	Look.reset()
	Look.touch_override = 0
	Look.lights_level = "full"
	Look.lights_now = "full"
	LifeFxScript.forced = 1
	Village.forced = 1
	DayNight.forced = 1
	TreesScript.forced = 1
	WeatherScript.pinned = ""
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	var main: Node = await town("meadow")
	# Freeze the day/night node and the life clock so every shot is repeatable
	# (the trees, villagers and the smoker's frames are placed by hand).
	main.day_night.set_process(false)
	main.life_fx.set_process(false)
	# At least one smoker in the shot: if the town has none among its flat
	# 1-in-20, pick a sprite variant (0..2) whose id is a smoker for ONE walker.
	var have_smoker := false
	for w in main.view.walkers.walkers:
		if LifeFxScript.is_smoker(LifeFxScript.walker_id(w)):
			have_smoker = true
	if not have_smoker:
		for w in main.view.walkers.walkers:
			var done := false
			for v in 3:
				if LifeFxScript.is_smoker(LifeFxScript.walker_id({"home": w.home, "work": w.work, "variant": v})):
					w["variant"] = v
					done = true
					break
			if done:
				break
		if not have_smoker and not main.view.walkers.walkers.is_empty():
			var w0: Dictionary = main.view.walkers.walkers[0]
			for k in 60:
				if LifeFxScript.is_smoker(LifeFxScript.walker_id({"home": w0.home, "work": int(w0.work) + k * 131, "variant": w0.variant})):
					w0["work"] = int(w0.work) + k * 131
					break
	var n_smokers := 0
	for w in main.view.walkers.walkers:
		if LifeFxScript.is_smoker(LifeFxScript.walker_id(w)):
			n_smokers += 1
	print("villagers: %d, smokers: %d" % [main.view.walkers.walkers.size(), n_smokers])
	_pose(main)
	await frames(4)
	await shot(main, "life_256_day.png", DAY, _day_time(main))
	await shot(main, "life_256_dusk.png", DUSK, _dusk_time(main))
	await shot(main, "life_256_night.png", NIGHT, _night_time(main))
	Look.lights_level = "off"
	Look.lights_now = "off"
	await shot(main, "life_256_night_off.png", NIGHT, _night_time(main))
	Look.lights_level = "full"
	Look.lights_now = "full"
	# The iPhone 13 portrait canvas.
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, int(plan.height))
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(6)
	main.camera.jump_to(Vector2(23 * 16 + 8, 38 * 16 + 8))
	await frames(4)
	await shot(main, "life_phone_day.png", DAY, _day_time(main))
	await shot(main, "life_phone_night.png", NIGHT, _night_time(main))
	main.queue_free()
	await frames(3)
	LifeFxScript.forced = -1
	Village.forced = -1
	DayNight.forced = -1
	TreesScript.forced = -1
	Look.reset()
	quit()


## The time within `t`'s spell when the sky has crows crossing the village.
func _day_time(main: Node) -> float:
	main.life_fx.set_time(0.0)
	for k in 400:
		var t := 100.0 + float(k) * 0.25
		main.life_fx.set_time(t)
		if not main.life_fx.crows_now().is_empty() and not main.life_fx.leaves_now().is_empty():
			return t
	return 110.0


func _dusk_time(main: Node) -> float:
	main.life_fx.set_time(0.0)
	for k in 200:
		var t := 40.0 + float(k) * 0.2
		main.life_fx.set_time(t)
		if not main.life_fx.leaves_now().is_empty():
			return t
	return 50.0


## Night: a time with a smoker mid-puff and moths and a smoker's bright ember.
func _night_time(main: Node) -> float:
	for k in 400:
		var t := 80.0 + float(k) * 0.1
		main.life_fx.set_time(t)
		var puff := false
		var ember := false
		for s in main.life_fx.smokers_now():
			if float(s.puff_f) >= 0.15 and float(s.puff_f) <= 0.6:
				puff = true
			if float(s.ember) >= 1.0:
				ember = true
		if puff and ember and not main.life_fx.moths_now().is_empty():
			return t
	return 100.0


func _pose(main: Node) -> void:
	# Walking villagers spread in the view; some of them smokers.
	var view: Rect2 = main.day_night.world_view()
	var c: Vector2 = view.get_center()
	var i := 0
	for w in main.view.walkers.walkers:
		w.wait = 0.0
		w.pos = c + Vector2(-70.0 + 15.0 * i, -26.0 + 9.0 * (i % 5))
		i += 1


func shot(main: Node, file: String, day_t: float, life_t: float) -> void:
	main.day_night.time = day_t
	main.day_night.load_time(day_t)
	main.life_fx.set_time(life_t)
	main.day_night._update_look()
	await frames(5)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png(out + file.replace(".png", "_3x.png"))
	print("SHOT ", out + file)


## A town to look at: a Keep and Houses, a Farm, a Woodcutter and a Storehouse
## (villagers walking, carriers hauling, smokers in the street).
func town(map_id: String) -> Node:
	MapCatalog.pending_new = map_id
	var main: Node = await new_main()
	for r in ["wood", "stone", "food", "gold"]:
		main.economy.resources.stock[r] = 9999.0
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	main.economy.base_population = 60
	main.territory.bonus = 60.0
	main.territory._dirty = true
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter",
		"house", "house", "farm", "house", "quarry", "house", "farm", "house", "woodcutter",
		"house", "quarry", "farm", "house", "woodcutter", "house"]
	var placed := 0
	for ring in range(3, 12):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if main.economy.try_place(main.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	if main.economy.jobs != null:
		main.economy.jobs.pool = 24
		main.economy.jobs.fill_all()
		main.view.walkers.replan()
	print("town: %d buildings, %d walkers" % [placed, main.view.walkers.walkers.size()])
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(16, 24))
	await frames(4)
	return main
