extends "res://tests/test_base.gd"
## Game speed x1 / x2 / x3 (pause menu > Settings > Game speed). Run:
##   godot --headless --path . -s res://tests/test_game_speed.gd
## Covers: the setting (1, 2, 3 round-trip, junk = 1), the Settings row cycling
## x1 -> x2 -> x3 -> x1 and driving the game at once, x2 giving the same
## economy / carrier / army result in 10 real seconds as 20 seconds at x1,
## camera panning and status messages staying in REAL time, the HUD "xN"
## marker (only above x1), and the pause menu freezing everything at x3.
## Uses its own settings file so no other suite sees a changed speed.

const SETTINGS := "user://test_game_speed_settings.cfg"
const CatalogScript := preload("res://scripts/building_catalog.gd")
const GridModelScript := preload("res://scripts/grid_model.gd")
const EconomyScript := preload("res://scripts/economy.gd")
const WalkersScript := preload("res://scripts/walkers.gd")
const CarriersScript := preload("res://scripts/carriers.gd")
const ArmyScript := preload("res://scripts/army.gd")
const Village := preload("res://scripts/village.gd")

var cat: BuildingCatalog


func near(a: float, b: float, tol := 0.01) -> bool:
	return absf(a - b) <= tol


func _initialize() -> void:
	Engine.time_scale = 1.0
	SettingsStore.default_path = SETTINGS
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	Village.forced = 1   # village mode: carriers really carry (depot Storehouse)
	cat = CatalogScript.load_from(CatalogScript.DEFAULT_PATH)
	test_settings()
	test_clean_and_frames()
	var s := SettingsStore.new(SETTINGS)
	s.speed = 1
	s.save()
	var main: Node = await new_main()
	await test_menu_row(main)
	await test_hud_marker(main)
	await test_message_real_time(main)
	await test_camera_real_time(main)
	await test_pause(main)
	main.queue_free()
	await frames(2)
	test_economy_and_carriers()
	test_army()
	Engine.time_scale = 1.0
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS))
	finish("game speed tests")


func test_settings() -> void:
	print("settings: [game] speed 1..3, junk = 1")
	var s := SettingsStore.new(SETTINGS)
	check(not s.load_file(), "no file yet: load_file() is false")
	check(s.speed == 1, "default speed x1")
	for v in [1, 2, 3]:
		s.speed = v
		check(s.save() == OK, "saved x%d" % v)
		var r := SettingsStore.new(SETTINGS)
		check(r.load_file() and r.speed == v, "speed x%d read back" % v)
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and int(cfg.get_value("game", "speed", 0)) == 3,
		"written as [game] speed")
	cfg.set_value("game", "speed", "fast")
	cfg.save(SETTINGS)
	var j := SettingsStore.new(SETTINGS)
	check(j.load_file() and j.speed == 1, "junk value falls back to x1 (%d)" % j.speed)
	cfg.set_value("game", "speed", 2.7)
	cfg.save(SETTINGS)
	check(j.load_file() and j.speed == 3, "2.7 rounds to x3 (%d)" % j.speed)


func test_clean_and_frames() -> void:
	print("clean_speed, and Engine.time_scale scaling _process delta")
	check(SettingsStore.clean_speed(1) == 1 and SettingsStore.clean_speed(2) == 2
		and SettingsStore.clean_speed(3) == 3, "1, 2, 3 stay")
	check(SettingsStore.clean_speed("fast") == 1 and SettingsStore.clean_speed(null) == 1,
		"junk = 1")
	check(SettingsStore.clean_speed(0) == 1 and SettingsStore.clean_speed(-4) == 1
		and SettingsStore.clean_speed(9) == 3, "out of range clamps to 1..3")
	check(SettingsStore.clean_speed(2.0) == 2, "a whole float is fine")


func test_menu_row(main: Node) -> void:
	print("Settings page: the Game speed row cycles x1 -> x2 -> x3 -> x1")
	var menu: Control = main.menu
	main.open_menu()
	menu.show_settings()
	await frames(2)
	check(menu.speed_button.text == "x1", "row starts at x1 (%s)" % menu.speed_button.text)
	check(Engine.time_scale == 1.0, "game runs at x1")
	menu.press_speed()
	check(main.settings.speed == 2 and Engine.time_scale == 2.0 and menu.speed_button.text == "x2",
		"one click: x2, setter ran (scale %.0f)" % Engine.time_scale)
	var cfg := ConfigFile.new()
	check(cfg.load(SETTINGS) == OK and int(cfg.get_value("game", "speed", 0)) == 2,
		"x2 saved to settings.cfg")
	menu.press_speed()
	check(main.settings.speed == 3 and Engine.time_scale == 3.0 and menu.speed_button.text == "x3",
		"two clicks: x3")
	menu.press_speed()
	check(main.settings.speed == 1 and Engine.time_scale == 1.0 and menu.speed_button.text == "x1",
		"three clicks: back to x1")
	var pr: Rect2 = menu.panel.get_global_rect()
	check(Rect2(0, 0, 256, 256).encloses(pr), "Settings page still fits 256 px (%s)" % pr)
	menu.show_main()
	await frames(1)
	menu.close()


func test_hud_marker(main: Node) -> void:
	print("HUD: the xN marker shows only above x1 and fits the 256 px canvas")
	main.set_speed(1)
	await frames(2)
	check(not main.stock_label.speed_label.visible, "x1: no marker")
	check(main.stock_label.speed_label.text == "", "x1: empty marker text")
	main.set_speed(3)
	await frames(2)
	check(main.stock_label.speed_label.visible and main.stock_label.speed_label.text == "x3",
		"x3: marker says '%s'" % main.stock_label.speed_label.text)
	var r: Rect2 = main.stock_label.speed_label.get_global_rect()
	check(r.position.x >= 0.0 and r.end.x <= 256.0 and r.end.y <= 256.0,
		"marker inside the 256 px window (%s)" % r)
	check(main.stock_label.get_global_rect().end.x <= 256.0, "stock line still fits")
	main.set_speed(1)
	await frames(1)
	check(not main.stock_label.speed_label.visible, "back at x1: hidden again")


func test_message_real_time(main: Node) -> void:
	print("status messages keep REAL seconds at x3")
	main.set_speed(3)
	main.show_message("speed test", main.MESSAGE_SECONDS)
	var t0 := Time.get_ticks_msec()
	while main._message_left > 0.0 and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
	var real := float(Time.get_ticks_msec() - t0) / 1000.0
	check(absf(real - main.MESSAGE_SECONDS) < 0.4,
		"message lasted %.2f real s at x3 (want %.1f)" % [real, main.MESSAGE_SECONDS])
	main.set_speed(1)


func test_camera_real_time(main: Node) -> void:
	print("camera: the same screen distance per REAL second at x1 and x3")
	var cam = main.camera
	cam.set_cam(Vector2i(200, 200))
	cam._held.clear()
	cam._held[KEY_RIGHT] = true
	cam._mouse_inside = false
	Engine.time_scale = 1.0
	var x0: int = cam.cam.x
	cam._process(0.25)          # 0.25 s as the engine hands it at x1
	var per_s := float(cam.cam.x - x0) * 4.0
	Engine.time_scale = 3.0
	x0 = cam.cam.x
	cam._process(0.75)          # 0.25 REAL s as the engine hands it at x3
	var per_s3 := float(cam.cam.x - x0) * 4.0
	check(near(per_s, per_s3, 2.0), "%.0f px/s at x1, %.0f px/s at x3" % [per_s, per_s3])
	cam._held.clear()
	Engine.time_scale = 1.0


func test_pause(main: Node) -> void:
	print("pausing still freezes everything at x3")
	main.set_speed(3)
	await frames(2)
	var pt: float = main.play_time
	main.open_menu()
	await frames(5)
	check(is_equal_approx(main.play_time, pt), "menu open at x3: game time stands still")
	check(Engine.time_scale == 3.0, "still x3 while paused")
	main.menu.close()
	var pt2: float = main.play_time
	await frames(10)
	check(main.play_time > pt2, "menu closed: resumes at x3")
	main.set_speed(1)
	await frames(1)


# --- 10 real seconds at x2 == 20 seconds at x1 -----------------------------------

const FPS := 60.0


## Economy + carriers wired as town.gd does (like tests/test_carriers.gd).
class Rig:
	extends RefCounted
	var model: GridModel
	var economy: Economy
	var walkers: Node2D
	var carriers: Node2D


func rig() -> Rig:
	var r := Rig.new()
	r.model = GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	r.economy = EconomyScript.new(r.model, cat)
	r.economy.base_population = 60
	r.economy.jobs = Jobs.new(r.model, cat)
	r.economy.jobs.welcome = false
	r.economy.jobs.founded = true
	r.economy.jobs.pool = 30
	for res in r.economy.resources.ids:
		r.economy.resources.caps.erase(res)
		r.economy.resources.stock[res] = 100.0
	r.walkers = WalkersScript.new()
	r.walkers.setup(r.model, cat)
	r.walkers.jobs = r.economy.jobs
	r.economy.jobs.changed.connect(r.walkers.replan)
	r.carriers = CarriersScript.new()
	r.carriers.setup(r.walkers, r.model, cat)
	r.carriers.economy = r.economy
	r.economy.carry_cfg = {"load": 5, "buffer_loads": 2, "types": {}}
	r.economy.upkeep_per_worker = {}
	return r


## A short deterministic town: a staffed Farm carrying sacks to a Storehouse.
func town_rig() -> Rig:
	var r := rig()
	r.model.place("storehouse", Vector2i(8, 2), cat.get_type("storehouse").size)
	r.model.place("farm", Vector2i(2, 2), cat.get_type("farm").size)
	r.economy.jobs.set_count("farmer", 1)
	r.carriers.replan()   # the rig has no walkers signal to wait for
	return r


## Run `seconds` of REAL time at `speed`: the engine hands `1/FPS * speed`.
func run_frames(r: Rig, seconds: float, speed: float) -> void:
	var frame := 1.0 / FPS * speed
	for i in roundi(seconds * FPS):
		r.economy.tick(frame)
		r.carriers.tick(frame)


func test_economy_and_carriers() -> void:
	print("x2: 10 real seconds of economy + carriers == 20 s at x1")
	var a := town_rig()
	run_frames(a, 20.0, 1.0)
	var b := town_rig()
	run_frames(b, 10.0, 2.0)
	check(a.carriers.carriers.size() > 0 and b.carriers.carriers.size() > 0,
		"both towns have a carrier (%d, %d)" % [a.carriers.carriers.size(), b.carriers.carriers.size()])
	var fa: float = a.economy.resources.get_amount("food")
	var fb: float = b.economy.resources.get_amount("food")
	print("  food: x1 %.2f, x2 %.2f" % [fa, fb])
	check(near(fa, fb, 1.0), "food delivered: x1 %.2f, x2 %.2f" % [fa, fb])
	var wa := 0.0
	var wb := 0.0
	for c in a.carriers.carriers:
		wa += float(c.get("walked", 0.0))
	for c in b.carriers.carriers:
		wb += float(c.get("walked", 0.0))
	check(near(wa, wb, 4.0), "carrier distance walked: x1 %.1f px, x2 %.1f px" % [wa, wb])
	print("  carrier walked: x1 %.1f px, x2 %.1f px" % [wa, wb])
	var pa: Array = a.carriers.carriers.map(func(c): return Vector2(c.pos))
	var pb: Array = b.carriers.carriers.map(func(c): return Vector2(c.pos))
	var worst := 0.0
	for i in mini(pa.size(), pb.size()):
		worst = maxf(worst, pa[i].distance_to(pb[i]))
	check(worst <= 8.0, "carrier positions within %.1f px" % worst)


func test_army() -> void:
	print("x2: 10 real seconds of army == 20 s at x1")
	var a := army_run(20.0, 1.0)
	var b := army_run(10.0, 2.0)
	check(near(float(a.walked), float(b.walked), 1.0),
		"distance walked: x1 %.1f px, x2 %.1f px" % [a.walked, b.walked])
	print("  army walked: x1 %.1f px, x2 %.1f px" % [a.walked, b.walked])
	check(Vector2(a.pos).distance_to(Vector2(b.pos)) <= 2.0,
		"party centre: x1 %s, x2 %s" % [a.pos, b.pos])


func army_run(seconds: float, speed: float) -> Dictionary:
	var m := GridModelScript.new(cat.grid_size.x, cat.grid_size.y)
	var army = ArmyScript.new()
	army.setup(m, cat)
	army.walls_enabled = false
	army.animate = false
	var units: Array = army.spawn_party("melee", 3, Vector2i(20, 20))
	army.order_move(units, Vector2i(34, 28))
	var frame := 1.0 / FPS * speed
	for i in roundi(seconds * FPS):
		army.step(frame)
	var centre := Vector2.ZERO
	var walked := 0.0
	for u in army.soldiers():
		centre += Vector2(u.pos)
		walked += float(u.walked)
	centre /= maxf(float(army.soldiers().size()), 1.0)
	var out := {"pos": centre, "walked": walked}
	army.free()
	return out
