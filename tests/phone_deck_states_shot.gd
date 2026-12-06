extends "res://tests/test_base.gd"
## Screenshots of the portrait phone deck states (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/phone_deck_states_shot.gd
## Writes screenshots/phone_barracks_497.png (iPhone 13: a Barracks picked, two orders in
## the queue), phone_barracks_551.png (Pixel 7), phone_dungeon_497.png (a dungeon on screen:
## Town and Leave), phone_hint_497.png (the tutorial hint in the info lines, no banner on the
## map) and a 3x nearest-neighbour copy of each. Village mode, a Keep and a few buildings.

const PATH := "user://test_phone_states_shot.cfg"
const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.army.animate = false
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(19, 20)],
			["farm", Vector2i(26, 14)], ["barracks", Vector2i(26, 18)], ["storehouse", Vector2i(26, 22)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.toolbar.set_locked({})
	await frames(3)
	main.view.animate = false
	main.view.anim_time = 0.7
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	main.toolbar.deselect()

	await set_canvas(Vector2i(1170, 1992), 3.0)           # iPhone 13: 256 x 497
	main.settings.hints_done.clear()
	main.village.tutorial.reset()
	main.village.tutorial.set_process(false)
	main.show_message("", 0.0)
	await frames(10)
	motion(Vector2(30, 120))
	await frames(4)
	print("hint: ", main.village.tutorial.text(), " | banner visible: ", main.village.tutorial.banner.visible)
	_save("phone_hint_497")

	click(MOUSE_BUTTON_LEFT, tile(27, 19))                 # the Barracks
	await frames(4)
	var tb: Array[Button] = main.phone_deck.train_buttons()
	click(MOUSE_BUTTON_LEFT, tb[0].get_global_rect().get_center())
	await frames(3)
	click(MOUSE_BUTTON_LEFT, tb[1].get_global_rect().get_center())
	await frames(12)
	motion(Vector2(30, 120))
	await frames(4)
	_save("phone_barracks_497")

	await set_canvas(Vector2i(1081, 2205), 2.625)         # Pixel 7: 256 x 551
	main.toolbar.deselect()
	main.close_barracks()
	click(MOUSE_BUTTON_LEFT, tile(27, 19))
	await frames(12)
	motion(Vector2(30, 120))
	await frames(4)
	_save("phone_barracks_551")

	# a dungeon on screen
	await set_canvas(Vector2i(1170, 1992), 3.0)
	main.close_barracks()
	main.dungeons.set_process(false)
	var w: Node2D = main.dungeons.world("hollow")
	w.start_run()
	var s1: Dictionary = w.army.spawn("melee", w.stair + Vector2i(1, 1))
	w.army.spawn("ranged", w.stair + Vector2i(1, 2))
	w.army.spawn("melee", w.stair + Vector2i(2, 1))
	w.army._select([s1], false)
	main.dungeons.show_view("hollow")
	main.show_message("", 0.0)
	await frames(12)
	motion(Vector2(30, 120))
	await frames(4)
	_save("phone_dungeon_497")
	main.free()
	Village.forced = -1
	quit()


func set_canvas(win: Vector2i, dpr: float) -> void:
	var p := PhoneLayout.plan(win, dpr, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(4)


func _save(file: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/%s_3x.png" % file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])
