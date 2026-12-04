extends "res://tests/test_base.gd"
## Screenshot for the 4x4 Storehouse chat (needs a real window, NOT headless;
## the 256 x 256 game view is saved at 3x):
##   screenshots/yard_carriers.png   villagers on the way to the Storehouse with a sack, a log, a stone and a coin
##   godot --path . -s res://tests/carriers_shot.gd   (xvfb-run in the cloud)
## Uses user://test_carriers_shot.cfg, never the real files.

const PATH := "user://test_carriers_shot.cfg"
const Village := preload("res://scripts/village.gd")
var main: Node


func place(type: String, at: Vector2i) -> void:
	var why: String = main.economy.try_place(main.catalog.get_type(type), at)
	if why != "":
		print("place %s at %s: %s" % [type, at, why])


func carrying() -> int:
	var n := 0
	for c in main.view.carriers.carriers:
		if main.view.carriers.has_item(c):
			n += 1
	return n


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.camera.jump_to(Vector2(23 * 16 + 8, 23 * 16))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(26, 18)], ["storehouse", Vector2i(21, 22)], ["house", Vector2i(25, 21)], ["house", Vector2i(18, 24)],
			["farm", Vector2i(28, 22)], ["woodcutter", Vector2i(17, 23)], ["quarry", Vector2i(26, 24)], ["market", Vector2i(19, 27)]]:
		place(step[0], step[1])
	main.toolbar.close_shop()
	main.village.tutorial.check()
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	main.village.quest_panel.visible = false   # it covers the Keep; the quest list has no part in this shot
	main.economy.jobs.pool = 12
	main.economy.jobs.set_count("farmer", 1)
	main.economy.jobs.set_count("woodcutter", 1)
	main.economy.jobs.set_count("miner", 2)
	main.economy.jobs.set_count("trader", 2)
	main.economy.resources.stock["wood"] = 250.0
	main.economy.resources.stock["stone"] = 160.0
	main.economy.resources.stock["food"] = 180.0
	main.economy.resources.stock["gold"] = 140.0
	main.economy.resources.changed.emit()
	var v = main.view
	print("carriers: ", v.carriers.carriers.size(), " visible ", v.carriers.is_visible_in_tree(), " animate ", v.carriers.animate)
	for c in v.carriers.carriers:
		print("  ", c.item, " wait ", c.wait, " working ", main.economy.is_working(c.src), " path ", c.path.size())
	# fast-forward until several of them are out with their item (the view is frozen below)
	v.animate = true
	var t := 0.0
	while t < 120.0 and carrying() < mini(3, v.carriers.carriers.size()):
		v.carriers._process(0.25)
		t += 0.25
	print("after %.0f s: %d carrying" % [t, carrying()])
	v.animate = false
	v.carriers.queue_redraw()
	motion(Vector2(250, 40))
	await frames(5)
	var img: Image = root.get_texture().get_image()
	img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	img.save_png("res://screenshots/yard_carriers.png")
	print("SHOT yard_carriers.png ", img.get_size())
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
