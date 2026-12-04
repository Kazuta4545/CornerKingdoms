extends "res://tests/test_base.gd"
## Screenshots for the 4x4 Storehouse chat (needs a real window, NOT headless;
## the 256 x 256 game view is saved at 3x, like the integer stretch of a 768 px window):
##   screenshots/yard_empty.png   the Storehouse with empty pads
##   screenshots/yard_half.png    every pile at half (step 3)
##   screenshots/yard_full.png    every pile full (step 5)
##   screenshots/yard_two.png     two Storehouses, the second one filling
##   godot --path . -s res://tests/yard_shot.gd   (xvfb-run in the cloud)
## Uses user://test_yard_shot.cfg, never the real files.

const PATH := "user://test_yard_shot.cfg"
const Village := preload("res://scripts/village.gd")
var main: Node


func shot(file: String) -> void:
	motion(Vector2(250, 40))
	await frames(5)
	var img: Image = root.get_texture().get_image()
	img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	img.save_png("res://screenshots/" + file)
	print("SHOT ", file, " ", img.get_size())


func stock(food: float, wood: float, stone: float, gold: float) -> void:
	main.economy.resources.stock["food"] = food
	main.economy.resources.stock["wood"] = wood
	main.economy.resources.stock["stone"] = stone
	main.economy.resources.stock["gold"] = gold
	main.economy.resources.changed.emit()   # the stock bar follows


func place(type: String, at: Vector2i) -> void:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("place %s: %s" % [type, why])


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.camera.jump_to(Vector2(23 * 16 + 8, 22 * 16))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["farm", Vector2i(26, 15)], ["storehouse", Vector2i(21, 22)],
			["woodcutter", Vector2i(20, 24)]]:
		place(step[0], step[1])
	main.toolbar.close_shop()
	main.village.tutorial.check()
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	stock(20, 50, 0, 0)
	await frames(4)
	await shot("yard_empty.png")
	stock(200, 200, 200, 200)   # 100 above the base of 100: half of the 200 this Storehouse holds
	await shot("yard_half.png")
	stock(300, 300, 300, 300)
	await shot("yard_full.png")
	place("storehouse", Vector2i(25, 22))
	stock(500, 400, 330, 250)   # first full / full / full / 3, second full / 3 / 1 / empty
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	await shot("yard_two.png")
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
