extends "res://tests/test_base.gd"
## Screenshots for Dusk C-ruins (needs a REAL window, not --headless):
##   godot --path . -s res://tests/dusk_ruins_shot.gd [-- --out=C:/dir/]
## Desktop 256 x 256 and iPhone 13 portrait (256 x 497), by day and by night:
## a meadow ruin with deep red carpet, broken grey walls, the pointed arch and
## its 3 skeleton guards on the carpet; at night the faint curse glow; one shot
## with the click inspector open on the ruin ("Ruin / 3 guards left").

const PATH := "user://test_dusk_ruins_shot.cfg"
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")
const DayNight := preload("res://scripts/day_night.gd")
const Ruins := preload("res://scripts/ruins.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")
const OUT := "C:/Users/jamie/prompts/ck-dusk/shots/ruins/"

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
	Village.forced = 1
	TreesScript.forced = 1
	DayNight.forced = 1
	Ruins.forced = 1
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Ruins.set_next_seed(12345)
	MapCatalog.pending_new = "meadow"
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	await frames(10)
	var r: Dictionary = main.ruins.ruins[1]
	var c: Vector2 = Vector2(r.center) * 16.0
	main.camera.jump_to(c)
	main.show_message("", 0.0)
	# desktop day
	await at_time(180.0)
	motion(Vector2(250, 120))
	await frames(6)
	await shot("dusk_ruins_desktop_day.png")
	# desktop day, inspected: a Keep is down so the hand is empty and a click inspects
	for res in ["wood", "stone", "food", "gold"]:
		main.economy.resources.stock[res] = 999.0
	var st: Array = main.map_data.start_camera_tile
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(int(st[0]) - 1, int(st[1]) - 1))
	main.toolbar.deselect()
	main.show_message("", 0.0)
	main.camera.jump_to(c)
	await frames(4)
	var corner := Vector2(Vector2i(r.origin) * 16.0) + Vector2(4, 4)
	click(MOUSE_BUTTON_LEFT, scr(corner))
	await frames(6)
	await shot("dusk_ruins_desktop_day_inspect.png")
	main.view.inspect.clear()
	main.toolbar.deselect()
	main.show_message("", 0.0)
	await frames(4)
	# desktop night
	await at_time(480.0)
	motion(Vector2(250, 120))
	await frames(8)
	await shot("dusk_ruins_desktop_night.png")
	# iPhone 13 portrait (256 x 497)
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(6)
	main.camera.jump_to(c)
	await at_time(180.0)
	motion(Vector2(30, 150))
	await frames(8)
	await shot("dusk_ruins_phone_day.png")
	await at_time(480.0)
	motion(Vector2(30, 150))
	await frames(8)
	await shot("dusk_ruins_phone_night.png")
	main.free()
	Village.forced = -1
	TreesScript.forced = -1
	DayNight.forced = -1
	Ruins.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit()


func at_time(t: float) -> void:
	main.day_night.time = t
	main.day_night._update_look()
	await frames(3)


func shot(file: String) -> void:
	await frames(3)
	var img: Image = root.get_texture().get_image()
	img.save_png(out + file)
	print("SHOT ", out + file, " ", img.get_width(), "x", img.get_height())
