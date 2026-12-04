extends "res://tests/test_base.gd"
## Screenshots for the villager jobs chat (needs a real window, NOT headless):
##   screenshots/people_panel.png      People panel open (jobs, idle, impressiveness, desires)
##   screenshots/people_hud.png        town with the People button and the impressiveness meter
##   godot --path . -s res://tests/people_shot.gd   (xvfb-run in the cloud)
## Uses user://test_people_shot.cfg, never the real files.

const PATH := "user://test_people_shot.cfg"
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
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 500.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["storehouse", Vector2i(21, 22)],
			["woodcutter", Vector2i(22, 22)], ["farm", Vector2i(26, 15)], ["quarry", Vector2i(18, 21)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	var j: Jobs = main.economy.jobs
	j.pool = 6
	j.set_count("farmer", 1)
	j.set_count("woodcutter", 1)
	j.set_count("miner", 1)
	main.toolbar.close_shop()
	main.village.tutorial.check()
	await frames(6)
	await shot("people_hud.png", Vector2(128, 120))
	main.village.toggle_people()
	await frames(4)
	await shot("people_panel.png", Vector2(250, 250))
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
