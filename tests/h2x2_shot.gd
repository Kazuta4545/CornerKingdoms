extends "res://tests/test_base.gd"
## 2x2 Storehouse screenshots (needs a real window, NOT headless; 3x like the
## game's window). empty / half / full / two, each beside the Keep and a House.
##   godot --path . --rendering-driver opengl3 -s res://tests/h2x2_shot.gd -- --out="C:/.../"

const Village := preload("res://scripts/village.gd")
var main: Node


func out_dir() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			return a.substr(6)
	return "res://screenshots/"


func snap(file: String) -> void:
	motion(Vector2(250, 40))
	await frames(5)
	var img: Image = root.get_texture().get_image()
	img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	img.save_png(out_dir() + file)
	print("SHOT ", file, " ", img.get_size())


func stock(f: float, w: float, s: float, g: float) -> void:
	main.economy.resources.stock["food"] = f
	main.economy.resources.stock["wood"] = w
	main.economy.resources.stock["stone"] = s
	main.economy.resources.stock["gold"] = g
	main.economy.resources.changed.emit()


func place(type: String, at: Vector2i) -> void:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("place %s: %s" % [type, why])


func _initialize() -> void:
	SettingsStore.default_path = "user://test_2x2_shot.cfg"
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.camera.jump_to(Vector2(23 * 16 + 8, 22 * 16))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	place("keep", Vector2i(22, 18))
	place("house", Vector2i(19, 18))
	place("storehouse", Vector2i(21, 22))
	place("woodcutter", Vector2i(20, 24))
	main.toolbar.close_shop()
	main.village.tutorial.check()
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	if main.village.get("quest_panel") != null:
		main.village.quest_panel.visible = false
	await frames(120)   # let build dust (scripts/impacts.gd) finish before any shot
	stock(0, 0, 0, 0)
	await snap("empty.png")
	stock(200, 200, 200, 200)   # 100 above the base of 100: half of the 200 it holds
	await snap("half.png")
	stock(300, 300, 300, 300)
	await snap("full.png")
	place("storehouse", Vector2i(25, 22))
	stock(500, 400, 330, 250)
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	await snap("two.png")
	Village.forced = -1
	quit(0)
