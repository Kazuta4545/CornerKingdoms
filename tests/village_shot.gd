extends "res://tests/test_base.gd"
## Screenshots for the villages chat (needs a real window, NOT headless).
## 1x, 256 x 256:
##   screenshots/village_start.png    new game: Keep hint + quest panel, shop open on the Keep
##   screenshots/village_closed.png   Keep placed: shop closed ("Shop [B]"), hint "Press B..."
##   screenshots/village_shop.png     shop open (gold frame) with locked buttons, lock info box
##   screenshots/village_camp.png     a neutral camp: hall, ring, 6 guards on patrol
##   screenshots/village_hostile.png  soldiers walked in: the ring turns orange, guards fight
##   screenshots/village_toast.png    achievement toast
##   screenshots/village_achievements.png  Esc > Achievements page
##   godot --path . -s res://tests/village_shot.gd   (xvfb-run in the cloud)
## Uses user://test_village_shot.cfg and test_achievements.json, never the real files.

const PATH := "user://test_village_shot.cfg"
const Village := preload("res://scripts/village.gd")


func shot(file: String, mouse := Vector2(250, 120)) -> void:
	motion(mouse)
	await frames(4)
	root.get_texture().get_image().save_png("res://screenshots/" + file)
	print("SHOT ", file)


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	var main: Node = await new_main()
	main.camera.jump_to(Vector2(23 * 16 + 8, 19 * 16 + 8))
	await frames(6)
	main.village.tutorial.check()
	await shot("village_start.png", Vector2(128, 120))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.add(r, 80)
	main.economy.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	await frames(4)
	main.village.achievements._process(0.0)
	main.village.tutorial.check()
	main.village.quests.check()
	await frames(2)
	main.village.achievements._toast_left = 0.0
	main.village.achievements.toast.visible = false
	main.show_message("Quest done: Place your Keep! +10W", 30.0)
	await shot("village_closed.png", Vector2(128, 120))
	main.toolbar.open_shop()
	main.village.tutorial.check()
	await frames(2)
	var qi: int = main.toolbar.type_ids().find("quarry")
	var b: Button = main.toolbar._buttons[qi]
	await shot("village_shop.png", b.get_global_rect().get_center())
	main.toolbar.close_shop()
	var c: Dictionary = main.town.camps.camps[0]
	main.camera.jump_to(c.center * 16)
	for i in 60:
		main.army.step(0.1)
	await frames(4)
	await shot("village_camp.png", Vector2(250, 120))
	var near := Vector2i(c.center) + Vector2i(2, 0)
	for k in 3:
		main.army.spawn("melee", near + Vector2i(0, k - 1))
	for i in 25:
		main.army.step(0.1)
		main.town.camps.tick(0.1)
	await frames(4)
	await shot("village_hostile.png", Vector2(250, 120))
	main.village.achievements._show_toast(main.village.achievements.list[0])
	await shot("village_toast.png", Vector2(250, 120))
	main.open_menu()
	await frames(2)
	main.menu._show_extra(main.village.achievements.page, main.village.achievements._refresh_page)
	await frames(4)
	await shot("village_achievements.png", Vector2(250, 250))
	main.menu.close()
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	quit(0)
