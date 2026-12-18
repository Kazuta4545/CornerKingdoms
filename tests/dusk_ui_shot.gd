extends "res://tests/test_base.gd"
## Dusk A-ui screenshots (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_ui_shot.gd [-- --out=C:/dir/]
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), by day and by night:
##   ui_desktop_day_nogrid.png       no tool armed: no grid lines on the ground
##   ui_desktop_day_grid.png         a building tool armed: the grid layer shows
##   ui_desktop_day_dissolve_mid.png the closing 4 x 4 ordered dissolve, half full
##   ui_desktop_day_iris_mid.png     the closing iris half closed on the Keep
##   ui_desktop_day_iris_open.png    the same iris half open into the game
##   ui_desktop_day_menu_throw.png   the Esc menu caught mid throw-up
##   ui_desktop_day_save_bar.png     the save badge, bar half full
##   ui_desktop_day_save_tick.png    the save badge with its tick
##   ui_desktop_night_grid.png       night: grid layer with a tool armed
##   ui_desktop_night_save_tick.png  night: the save badge tick
##   ui_phone_day_menu_throw.png     portrait: the Esc menu mid throw-up
##   ui_phone_day_save_bar.png       portrait: the save badge above the deck
##   ui_phone_night_grid.png         portrait night: the grid while placing
##   ui_phone_night_iris_mid.png     portrait night: the iris half closed
## Also checks, in pixels, that the ground chunks carry NO grid lines until a
## tool is armed (column / row brightness against their neighbours).

const PATH := "user://test_dusk_ui_shot.cfg"
const Village := preload("res://scripts/village.gd")
const DayNight := preload("res://scripts/day_night.gd")
const TransitionScript := preload("res://scripts/transition.gd")
const SaveIconScript := preload("res://scripts/save_icon.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/ui/"

var out := OUT
var main: Node
var menu: Control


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
	TransitionScript.forced = 1
	SaveIconScript.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Look.reset()

	main = await new_main()
	main.set_process(false)
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.day_night.set_process(false)
	for r in ["wood", "stone", "food", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 999.0
	var st: Array = main.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("keep"), k)
	var ring := [["house", Vector2i(-3, -1)], ["house", Vector2i(-3, 2)], ["farm", Vector2i(3, -3)],
		["storehouse", Vector2i(3, 3)], ["road", Vector2i(-2, 2)]]
	for step in ring:
		main.economy.try_place(main.catalog.get_type(step[0]), k + step[1])
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(24, 24))
	main.view.animate = false
	main.toolbar.deselect()
	main.day_night.time = 180.0
	main.day_night._update_look()
	await frames(6)
	motion(Vector2(250, 120))
	await frames(2)

	# --- desktop, day ---------------------------------------------------------
	print("--- desktop 256 x 256, day ---")
	var img_a: Image = await shot("ui_desktop_day_nogrid.png")
	main.toolbar.select_id("house")
	await frames(3)
	motion(Vector2(250, 120))
	await frames(2)
	var img_b: Image = await shot("ui_desktop_day_grid.png")
	_check_grid_pixels(img_a, img_b)
	main.toolbar.deselect()

	# transitions caught mid-motion (stepped by hand: their own tick is off)
	var tr: CanvasLayer = main.transition
	tr.set_process(false)
	menu = main.menu
	menu.set_process(false)
	tr.close("dissolve", Vector2.ZERO, 0.35)
	tr.tick(0.17)
	await shot("ui_desktop_day_dissolve_mid.png")
	tr.cut_short()
	tr.set_process(false)
	tr.close("iris", Vector2(128, 104), 0.35)
	tr.tick(0.2)
	await shot("ui_desktop_day_iris_mid.png")
	tr.tick(0.2)
	tr.open("iris", Vector2(128, 104), 0.35)
	tr.tick(0.2)
	await shot("ui_desktop_day_iris_open.png")
	tr.cut_short()

	# the Esc menu mid throw-up
	menu.open()
	menu._process(0.07)
	await shot("ui_desktop_day_menu_throw.png")
	menu._process(0.4)
	menu.close()
	menu._process(0.13)
	main.save_icon.set_process(false)

	# the save badge, bar half full and with its tick
	var icon: CanvasLayer = main.save_icon
	icon.show_saved()
	icon.tick(0.35)
	await shot("ui_desktop_day_save_bar.png")
	icon.tick(0.35)
	await shot("ui_desktop_day_save_tick.png")
	icon.stop()

	# --- desktop, night -------------------------------------------------------
	print("--- desktop 256 x 256, night ---")
	main.day_night.time = 480.0
	main.day_night._update_look()
	main.toolbar.select_id("house")
	await frames(4)
	motion(Vector2(250, 120))
	await frames(2)
	await shot("ui_desktop_night_grid.png")
	main.toolbar.deselect()
	icon.show_saved()
	icon.tick(0.7)
	await shot("ui_desktop_night_save_tick.png")
	icon.stop()

	# --- iPhone 13 portrait (256 x 497) ---------------------------------------
	print("--- iPhone 13 portrait 256 x 497 ---")
	main.day_night.time = 180.0
	main.day_night._update_look()
	var plan: Dictionary = PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(1170, 1992)
	root.content_scale_size = Vector2i(256, int(plan.height))
	main.apply_phone_layout(plan)
	await frames(6)
	main.camera.jump_to(Vector2(k) * 16.0 + Vector2(24, 24))
	await frames(3)
	menu.open()
	menu._process(0.07)
	await shot("ui_phone_day_menu_throw.png")
	menu._process(0.4)
	menu.close()
	menu._process(0.13)
	await frames(2)
	icon.set_process(false)
	icon.show_saved()
	icon.tick(0.35)
	await shot("ui_phone_day_save_bar.png")
	icon.stop()

	main.day_night.time = 480.0
	main.day_night._update_look()
	main.toolbar.select_id("house")
	await frames(4)
	motion(Vector2(250, 150))
	await frames(2)
	await shot("ui_phone_night_grid.png")
	main.toolbar.deselect()
	tr.set_process(false)
	tr.close("iris", Vector2(128, 128), 0.35)
	tr.tick(0.19)
	await shot("ui_phone_night_iris_mid.png")
	tr.cut_short()

	Village.forced = -1
	DayNight.forced = -1
	TransitionScript.forced = -1
	SaveIconScript.forced = -1
	Look.reset()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	main.queue_free()
	await frames(3)
	quit()


func shot(file: String) -> Image:
	await frames(3)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	print("SHOT ", out + file, " %dx%d" % [img.get_width(), img.get_height()])
	return img


## Column / row brightness over the map area: a grid line is one whole column
## (or row) in a 16 px rhythm, ~10 % darker than its two neighbours. Returns
## the line coordinates (vertical, horizontal).
func _lines_in(img: Image) -> Array:
	var y0 := 70
	var y1 := mini(img.get_height(), 200)
	var x0 := 4
	var x1 := mini(img.get_width(), 200)
	var nrow := y1 - y0
	var ncol := x1 - x0
	var cols: Array[int] = []
	var last := -9
	for x in range(x0, x1 - 1):
		var dark := 0
		for y in range(y0, y1):
			var near: float = 0.5 * (img.get_pixel(x - 1, y).get_luminance() + img.get_pixel(x + 1, y).get_luminance())
			if near > 0.01 and img.get_pixel(x, y).get_luminance() / near < 0.95:
				dark += 1
		if float(dark) / float(nrow) >= 0.5 and x != last + 1:
			cols.append(x)
			last = x
	var rows: Array[int] = []
	var lastr := -9
	for y in range(y0, y1 - 1):
		var dark2 := 0
		for x in range(x0, x1):
			var near2: float = 0.5 * (img.get_pixel(x, y - 1).get_luminance() + img.get_pixel(x, y + 1).get_luminance())
			if near2 > 0.01 and img.get_pixel(x, y).get_luminance() / near2 < 0.95:
				dark2 += 1
		if float(dark2) / float(ncol) >= 0.5 and y != lastr + 1:
			rows.append(y)
			lastr = y
	return [cols, rows]


## How many of `lines` have another line one tile (16 px) away: the grid's
## rhythm. A building edge or a panel border has none.
func _periodic(lines: Array) -> int:
	var n := 0
	for i in lines.size():
		for j in lines.size():
			if j != i and absi(int(lines[i]) - int(lines[j])) == 16:
				n += 1
				break
	return n


func _check_grid_pixels(no_tool: Image, tool: Image) -> void:
	var a := _lines_in(no_tool)
	var b := _lines_in(tool)
	var ap := _periodic(a[0]) + _periodic(a[1])
	var bp := _periodic(b[0]) + _periodic(b[1])
	print("GRID PIXELS: no tool: %d vertical / %d horizontal line-like columns/rows, %d on a 16 px rhythm; tool armed: %d / %d, %d on the rhythm" %
		[a[0].size(), a[1].size(), ap, b[0].size(), b[1].size(), bp])
	if ap == 0 and bp >= 8:
		print("GRID PIXEL CHECK: PASS (the ground chunks carry no grid lines; the grid layer shows while placing)")
	else:
		print("GRID PIXEL CHECK: FAIL")
