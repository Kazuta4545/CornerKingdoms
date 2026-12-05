extends "res://tests/test_base.gd"
## Mockup branch only (storehouse-sizes): renders the Storehouse (whatever size
## data/buildings.json's village entry says) beside a Keep and a House, at the
## game's usual 3x zoom. Needs a real window (NOT headless).
##   godot --path . --rendering-driver opengl3 -s res://tests/sizes_shot.gd -- --out="C:/.../size_NxN.png"
## Uses user://test_sizes_shot.cfg, never the real files.

const Village := preload("res://scripts/village.gd")
const PATH := "user://test_sizes_shot.cfg"
var main: Node


func out_path() -> String:
	var p := "res://screenshots/size_shot.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			p = a.substr(6)
	return p


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_achievements.json"))
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.village.set_process(false)   # its _process re-shows the quest panel every frame
	main.camera.jump_to(Vector2(23 * 16 + 8, 22 * 16))
	# plenty of wood so the Keep, House and Storehouse all place; the heaps are
	# baked into the mockup sprite and yard is false, so no yard piles draw
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.economy.resources.changed.emit()
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 18)], ["storehouse", Vector2i(21, 22)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.toolbar.close_shop()
	main.village.tutorial.check()
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	if main.village.get("quest_panel") != null:
		main.village.quest_panel.visible = false   # keep the mockup clean
	motion(Vector2(250, 40))
	await frames(6)
	var img: Image = root.get_texture().get_image()
	img.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	var err := img.save_png(out_path())
	var size: Vector2i = main.catalog.get_type("storehouse").get("size", Vector2i(1, 1))
	print("SHOT ", out_path(), " ", img.get_size(), " storehouse size ", size, " err=", err)
	Village.forced = -1
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	quit(0)
