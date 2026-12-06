extends "res://tests/test_base.gd"
## Screenshot of the palette trees next to the Storehouse (needs a REAL window,
## not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/trees_shot.gd
## Writes screenshots/trees_1_town.png and its 3x nearest-neighbour copy.
## Village mode with trees forced on (under -s Trees.on() is false), a Keep,
## a Storehouse and two Woodcutters, a ring of standing trees, a young tree and a sapling.

const PATH := "user://test_trees_shot.cfg"
const Village := preload("res://scripts/village.gd")
const TreesScript := preload("res://scripts/trees.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	TreesScript.forced = 1
	var main: Node = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.economy.base_storage = -1.0
	main.economy.update_caps()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["storehouse", Vector2i(26, 21)],
			["woodcutter", Vector2i(25, 21)], ["woodcutter", Vector2i(27, 23)],
			["house", Vector2i(19, 20)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	var tr = main.town.trees
	print("trees on the map: %d" % tr.trees.size())
	tr.generate([Vector2i(28, 20), Vector2i(29, 21), Vector2i(24, 24), Vector2i(28, 24),
		Vector2i(23, 20), Vector2i(24, 21)])
	var sapling: Dictionary = tr.tree_at(Vector2i(23, 20))
	sapling.state = "sapling"
	sapling.grow = 0.0
	var young: Dictionary = tr.tree_at(Vector2i(24, 21))
	young.state = "young"
	young.grow = float(tr.cfg.grow_seconds) * 0.6
	tr.refresh()   # entries changed by hand: their growth timers run and their chunks are drawn again
	print("trees now: %d (one a sapling, one young)" % tr.trees.size())
	main.camera.jump_to(Vector2(25 * 16 + 8, 21 * 16))
	main.show_message("", 0.0)
	await frames(30)
	motion(Vector2(128, 120))   # pointer off the UI
	await frames(6)
	var img := root.get_texture().get_image()
	img.save_png("res://screenshots/trees_1_town.png")
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/trees_1_town_3x.png")
	print("SHOT screenshots/trees_1_town.png (%dx%d)" % [img.get_width(), img.get_height()])
	main.free()
	Village.forced = -1
	TreesScript.forced = -1
	finish("tree shots")
