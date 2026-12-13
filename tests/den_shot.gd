extends "res://tests/test_base.gd"
## Shots of the wolf's jobs and forms (WOLF_CREATURE_PLAN.md section 10) on Green
## Meadow at 1x, trees on. Not a suite. Needs a window (not --headless):
##   xvfb-run -s "-screen 0 1024x1024x24" godot --path . -s res://tests/den_shot.gd -- [--part=panel|forms|powers]
## Writes screenshots/wolf_jobs_<name>.png (and a 3x copy):
##   panel:  panel (desktop 256 x 256), panel_phone (iPhone 13 portrait 256 x 497)
##   forms:  forms (the three forms side by side by the Den)
##   powers: raise (a Frost Warden finishing a site in one go), water (a watered
##           Farm), dread (a Night Pelt's aura among raiders)

const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const ConstructionScript := preload("res://scripts/construction.gd")
const WolfFxScript := preload("res://scripts/wolf_fx.gd")
const DT := 0.1

var main: Node
var start := Vector2i(24, 40)
var den_at := Vector2i.ZERO


func advance(secs: float, stop: Callable = Callable()) -> bool:
	for _i in roundi(secs / DT):
		main.town.tick(DT)
		main.army.step(DT)
		if stop.is_valid() and stop.call():
			return true
	return false


func _save(file: String) -> void:
	main.army.queue_redraw()
	await frames(4)
	var img: Image = root.get_texture().get_image()
	img.save_png("res://screenshots/wolf_jobs_%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/wolf_jobs_%s_3x.png" % file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])


func set_canvas(win: Vector2i, dpr: float, touch := true) -> void:
	var p := PhoneLayout.plan(win, dpr, touch)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)


func town() -> void:
	SettingsStore.default_path = "user://den_shot.cfg"
	Village.forced = 1
	TreesScript.forced = 1
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.set_process(false)
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	var e: Economy = main.economy
	for r in e.resources.ids:
		e.resources.caps.erase(r)
		e.resources.stock[r] = 400.0
	var st: Array = main.map_data.get("start_camera_tile", [24, 40])
	start = Vector2i(int(st[0]), int(st[1]))
	check(e.try_place(main.catalog.get_type("keep"), start - Vector2i(1, 1)) == "", "the Keep")
	check(e.try_place(main.catalog.get_type("storehouse"), start + Vector2i(-2, 4)) == "", "a Storehouse")
	check(e.try_place(main.catalog.get_type("farm"), start + Vector2i(-6, 3)) == "", "a Farm")
	var con = main.town.construction
	if con != null:
		for id in con.sites.keys():
			con._finish(int(id))   # (the shot's town stands at once)
		main.town.set_builders_wanted(0)
	den_at = start + Vector2i(4, 2)
	check(main.town.wolf.dig_den(den_at), "the Den")
	check(advance(60.0, func(): return str(main.town.wolf.unit().get("wtask", "")) == "sit"), "the wolf arrived")


func _initialize() -> void:
	var part := "panel"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
	if part == "powers":
		ConstructionScript.forced = 1
	await town()
	var wolf = main.town.wolf
	var den_px := Vector2(den_at * 16) + Vector2(16, 16)
	if part == "panel":
		wolf.spirit = 24.0   # a Grey Elder that has hauled for a while: it leans light
		main.camera.jump_to(den_px + Vector2(0, -30))
		main.show_message("", 0.0)
		await frames(2)
		click(MOUSE_BUTTON_LEFT, scr(den_px))
		await frames(2)
		click_control(main.den_panel.job_button("gather"))
		for r in ["wood", "stone"]:
			main.economy.resources.stock[r] = 120.0   # room in the store (full, Gather would fall back to free will)
		check(advance(20.0, func(): return ["fetch", "gather"].has(str(wolf.unit().get("wtask", "")))), "on Gather it goes to fetch")
		main.camera.jump_to(den_px + Vector2(0, -30))
		main.show_message("", 0.0)
		await frames(2)
		check(main.den_panel.is_open() and main.den_panel.job_button("gather").button_pressed, "the panel is open, Gather marked")
		motion(Vector2(250, 200))
		await _save("panel")
		await set_canvas(Vector2i(1170, 1992), 3.0)   # iPhone 13 portrait: 256 x 497
		main.camera.jump_to(den_px + Vector2(0, -30))
		main.show_message("", 0.0)
		if not main.den_panel.is_open():
			click(MOUSE_BUTTON_LEFT, scr(den_px))
		await frames(4)
		await _save("panel_phone")
	if part == "forms":
		await _forms(den_px)
	if part == "powers":
		await _powers(den_px)
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	ConstructionScript.forced = -1
	WolfFxScript.forced = -1
	finish("den shots")


## The three forms side by side below the Den (the town's wolf in front, two
## stand-ins drawn with the other forms' sprites; a still, nothing steps).
func _forms(den_px: Vector2) -> void:
	var wolf = main.town.wolf
	var u: Dictionary = wolf.unit()
	var base := den_at + Vector2i(-3, 3)
	var looks := ["", "wolf_frost", "wolf_night"]
	var units: Array = [u]
	for i in [1, 2]:
		units.append(main.army.spawn("wolf", base + Vector2i(i * 2, 0)))
	for i in 3:
		var x: Dictionary = units[i]
		x.pos = main.army.center_of(base + Vector2i(i * 2, 0))
		x.goal = base + Vector2i(i * 2, 0)
		x.path.clear()
		x.face = 1
		if looks[i] != "":
			x.look = looks[i]
	main.camera.jump_to(den_px + Vector2(0, 20))
	main.show_message("", 0.0)
	await _save("forms")
	for i in [1, 2]:
		main.army.remove_unit(units[i])


## Each power at work: Raise (the House it finished in one go), the watered Farm,
## Dread among three raiders. wolf_fx.gd is turned on (off in -s scripts).
func _powers(den_px: Vector2) -> void:
	WolfFxScript.forced = 1
	var wolf = main.town.wolf
	var sp: Dictionary = wolf.cfg.spirit
	var e: Economy = main.economy
	# Raise.
	var con = main.town.construction
	if con != null:
		wolf.set_spirit(float(sp.frost_at) + 15.0)
		wolf.set_job("build")
		var at := den_at + Vector2i(-4, 4)
		check(e.try_place(main.catalog.get_type("house"), at) == "", "a House site")
		check(advance(120.0, func(): return int(wolf.raises) >= 1), "the Frost Warden raised it")
		advance(0.3)
		main.camera.jump_to(Vector2(at * 16) + Vector2(16, 0))
		await _save("raise")
		wolf.set_job("free")
	# Watering.
	wolf.set_spirit(float(sp.frost_at) + 15.0)
	var farm: int = main.model.building_at(start + Vector2i(-6, 3))
	wolf.water(farm)
	var u: Dictionary = wolf.unit()
	var stand: Vector2i = start + Vector2i(-7, 5)
	u.pos = main.army.center_of(stand)
	u.goal = stand
	u.path.clear()
	u.face = 1
	u.wtask = "sit"
	u.wt = 999.0
	wolf.fx.clock = 0.7
	wolf.fx.queue_redraw()
	main.camera.jump_to(Vector2((start + Vector2i(-6, 3)) * 16) + Vector2(16, 0))
	main.show_message("", 0.0)
	await _save("water")
	# Dread.
	wolf.set_spirit(float(sp.night_at) - 15.0)
	var spot := den_at + Vector2i(-1, 4)
	u.pos = main.army.center_of(spot)
	u.goal = spot
	u.path.clear()
	for d in [Vector2i(-1, 0), Vector2i(1, 1), Vector2i(0, -1)]:
		var o: Dictionary = main.army.spawn("orc", spot + d)
		o.stun = 9999.0
		o.face = -1 if d.x > 0 else 1
	# The town's clock only (the Dread's pulses), not the army's (the wolf would bite them:
	# a bite's hit flash lasts a few frames in play, but a still shot would freeze it).
	for _i in 12:
		main.town.tick(DT)
	main.impacts.effects.clear()   # the form change's dust puff, long gone by then in play
	check(float(wolf.dread_left) > 0.0, "Dread is on")
	check(main.army.units.all(func(o): return int(o.get("flash", 0)) == 0), "nothing in the shot flashes")
	wolf.fx.clock = 1.3
	wolf.fx.queue_redraw()
	main.camera.jump_to(Vector2(spot * 16))
	main.show_message("", 0.0)
	await _save("dread")
