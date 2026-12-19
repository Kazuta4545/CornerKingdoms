extends "res://tests/test_base.gd"
## Dusk C-units screenshots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_units_shot.gd [-- --out=C:/dir/]
## PNGs in out (default prompts/ck-dusk/shots/units/):
##   units_day_fight.png     wind-up (shieldman), smear (orc), drawn bow (archer),
##                           four walk frames, the wolf's afterimages
##   units_day_dissolve.png  a dying soldier and an enemy body mid pixel-dissolve
##   units_night_fight.png   the same fight at night (Lights = Full)
##   units_phone_day.png / units_phone_night.png   the iPhone 13 portrait canvas
## Uses user://test_dusk_units_shot.cfg.

const PATH := "user://test_dusk_units_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/units/"
const DAY := 180.0
const NIGHT := 480.0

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
	Look.touch_override = 0
	Look.lights_level = "full"
	Look.lights_now = "full"
	Village.forced = 1
	DayNight.forced = 1
	ImpactsScript.forced = 1
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_run.call_deferred()


func _run() -> void:
	main = await town()
	main.day_night.set_process(false)
	main.army.animate = false
	main.view.animate = false
	if main.view.get("walkers") != null:
		main.view.walkers.animate = false
	main.camera.jump_to(Vector2(25, 45) * 16.0 + Vector2(8, 8))
	await frames(2)
	stage_fight()
	await set_look(DAY)
	await frames(4)
	await save_shot("units_day_fight.png")
	stage_dissolve()
	await frames(2)
	await save_shot("units_day_dissolve.png")
	await set_look(NIGHT)
	await frames(4)
	await save_shot("units_night_fight.png")
	await set_canvas(Vector2i(1170, 1992), 3.0)
	await set_look(NIGHT)
	await frames(4)
	await save_shot("units_phone_night.png")
	await set_look(DAY)
	await frames(4)
	await save_shot("units_phone_day.png")
	main.queue_free()
	await frames(2)
	Village.forced = -1
	DayNight.forced = -1
	ImpactsScript.forced = -1
	Look.reset()
	quit()


func set_look(t: float) -> void:
	main.day_night.time = t
	main.day_night.load_time(t)
	main.day_night._update_look()
	await frames(2)


func save_shot(file: String) -> void:
	await frames(2)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	print("SHOT ", out + file, " size=", root.size, " content=", root.content_scale_size, " img=", img.get_size())


func set_canvas(win: Vector2i, dpr: float) -> void:
	var p := PhoneLayout.plan(win, dpr, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)


## A town to look at: a Keep and a few Houses (their lights at night).
func town() -> Node:
	MapCatalog.pending_new = "meadow"
	var m: Node = await new_main()
	for r in ["wood", "stone", "food", "gold"]:
		m.economy.resources.stock[r] = 9999.0
	m.economy.base_storage = -1.0
	m.economy.update_caps()
	m.economy.base_population = 60
	m.territory.bonus = 60.0
	m.territory._dirty = true
	var st: Array = m.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	m.economy.try_place(m.catalog.get_type("keep"), k)
	var want := ["house", "house", "farm", "house", "storehouse", "house", "woodcutter", "house"]
	var placed := 0
	for ring in range(3, 9):
		for dy in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if placed >= want.size() or maxi(absi(dx), absi(dy)) != ring:
					continue
				if m.economy.try_place(m.catalog.get_type(want[placed]), k + Vector2i(dx, dy)) == "":
					placed += 1
	if m.economy.jobs != null:
		m.economy.jobs.pool = 24
		m.economy.jobs.fill_all()
		m.view.walkers.replan()
	print("town: %d buildings, %d walkers" % [placed, m.view.walkers.walkers.size()])
	m.caves.set_process(false)
	m.raids.set_process(false)
	return m


## The staged scene: a shieldman in its wind-up facing an orc in its smear,
## an archer drawing its bow at a raider, four walk frames, four villagers and
## the wolf's afterimages.
func stage_fight() -> void:
	var army = main.army
	# Clear the cave guards so only the staged units show.
	for u in army.units.duplicate():
		army.remove_unit(u)
	army.clears_dusk_draw_state()
	var orc: Dictionary = army.spawn("orc", Vector2i(23, 46))
	var sol: Dictionary = army.spawn("melee", Vector2i(24, 46))
	sol["order"] = "attack"
	sol["target"] = orc.uid
	sol["cooldown"] = 0.10      # A2: the last 0.15 s before the blow
	orc["order"] = "attack"
	orc["target"] = sol.uid
	orc["face"] = -1
	orc["cooldown"] = 0.03      # A3: the smear tick before the blow
	var dummy: Dictionary = army.spawn("orc", Vector2i(29, 46))
	dummy["face"] = -1
	dummy["order"] = "idle"
	var arch: Dictionary = army.spawn("ranged", Vector2i(26, 46))
	arch["order"] = "attack"
	arch["target"] = dummy.uid
	arch["cooldown"] = 0.10     # A2: drawn bow before the shot
	# A1: the four walk frames side by side (walked 0, 4, 8, 12 px).
	for i in 4:
		var w: Dictionary = army.spawn("melee", Vector2i(19 + i, 43))
		w.path = [Vector2i(19 + i, 44)] as Array[Vector2i]
		w.goal = Vector2i(19 + i, 44)
		w.walked = 4.0 * float(i)
		w["cooldown"] = 0.0
	# Villagers: the four walk frames.
	var ws: Array = main.view.walkers.walkers
	for i in mini(4, ws.size()):
		var w: Dictionary = ws[i]
		w.wait = 0.0
		w["walked"] = 3.0 * float(i)
		w["variant"] = i % 3
		w["pos"] = Vector2((18 + i) * 16 + 8, 45 * 16 + 13)
	main.view.walkers.animate = false
	main.view.walkers.queue_redraw()
	# D3: two fading afterimages behind the wolf.
	var wolf: Dictionary = army.spawn("wolf", Vector2i(21, 48), {"face": 1})
	var now: float = float(army.now_s())
	army.track_afterimage(wolf, Vector2(21 * 16 - 14, 48 * 16 + 8), "wolf", 1, 1, now - 0.06)
	army.track_afterimage(wolf, Vector2(21 * 16 - 7, 48 * 16 + 8), "wolf", 1, 1, now - 0.03)
	army.track_afterimage(wolf, Vector2(21 * 16 - 1, 48 * 16 + 8), "wolf", 1, 1, now)
	for g in army.afterimages:
		g["t0"] = army.now_s() + 5.0   # keep them on screen for the shot
	army.queue_redraw()


## P3: a dying soldier and a fallen enemy, both caught mid pixel-dissolve.
func stage_dissolve() -> void:
	var army = main.army
	var fx = main.impacts
	var mate: Dictionary = army.spawn("melee", Vector2i(26, 48))
	mate["face"] = -1
	army.kill(mate)
	if not army.corpses.is_empty():
		army.corpses[-1]["t0"] = army.now_s() - army.DISSOLVE_TIME * 0.45
	fx.stains.clear()
	var foe: Dictionary = army.spawn("burrowling", Vector2i(28, 48))
	army.kill(foe)
	if not fx.stains.is_empty():
		fx.stains[-1]["age"] = ImpactsScript.BODY_TIME - ImpactsScript.DISSOLVE_TIME * 0.5
	army.queue_redraw()
	fx.queue_redraw()
