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
	den_at = start + Vector2i(4, 2)
	check(main.town.wolf.dig_den(den_at), "the Den")
	check(advance(60.0, func(): return str(main.town.wolf.unit().get("wtask", "")) == "sit"), "the wolf arrived")


func _initialize() -> void:
	var part := "panel"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.substr(7)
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
		main.show_message("", 0.0)
		motion(Vector2(250, 200))
		await _save("panel")
		await set_canvas(Vector2i(1170, 1992), 3.0)   # iPhone 13 portrait: 256 x 497
		main.camera.jump_to(den_px + Vector2(0, -30))
		main.show_message("", 0.0)
		if not main.den_panel.is_open():
			click(MOUSE_BUTTON_LEFT, scr(den_px))
		await frames(4)
		await _save("panel_phone")
	MapCatalog.pending_new = ""
	Village.forced = -1
	TreesScript.forced = -1
	finish("den shots")
