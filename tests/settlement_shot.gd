extends "res://tests/test_base.gd"
## Screenshots for the settlements chat (needs a real window, NOT headless).
## 1x, 256 x 256:
##   screenshots/settlement_unlock.png  home, every cave cleared: city button + message
##   screenshots/settlement_outpost.png Whispering Woods: Outpost + a few buildings
##   screenshots/settlement_home.png    back home: the city button says Home 1/2
##   godot --path . -s res://tests/settlement_shot.gd
## Uses user://test_settlement_shot.cfg, never the real settings.

const PATH := "user://test_settlement_shot.cfg"


func shot(file: String) -> void:
	motion(Vector2(250, 120))
	await frames(4)
	root.get_texture().get_image().save_png("res://screenshots/" + file)
	print("SHOT ", file)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	var main: Node = await new_main()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.add(r, 2000)
	main.economy.base_population = 100
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	for p in [["house", Vector2i(18, 18)], ["farm", Vector2i(26, 18)], ["storehouse", Vector2i(21, 22)],
			["woodcutter", Vector2i(22, 22)]]:
		main.economy.try_place(main.catalog.get_type(p[0]), p[1])
	for c in main.caves.caves:
		clear_cave(main, c.id)
	main.camera.jump_to(Vector2(23 * 16 + 8, 19 * 16 + 8))
	await frames(6)
	await shot("settlement_unlock.png")
	main.settlements.cycle()
	main.settlements.cycle()
	var t = main.town
	t.economy.base_population = 100
	var st: Array = t.map_data.start_camera_tile
	var k := Vector2i(int(st[0]) - 1, int(st[1]) - 1)
	main.economy.try_place(main.catalog.get_type("outpost"), k)
	for p in [["house", Vector2i(-4, -1)], ["farm", Vector2i(3, -1)], ["storehouse", Vector2i(-1, 3)],
			["woodcutter", Vector2i(0, 3)], ["barracks", Vector2i(3, 2)]]:
		main.economy.try_place(main.catalog.get_type(p[0]), k + p[1])
	main.camera.jump_to(Vector2(st[0] * 16 + 8, st[1] * 16 + 8) + Vector2(16, 8))
	main.show_message("Outpost built! Build inside the ring.", 30.0)
	await frames(10)
	await shot("settlement_outpost.png")
	main.settlements.cycle()
	await frames(6)
	await shot("settlement_home.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
