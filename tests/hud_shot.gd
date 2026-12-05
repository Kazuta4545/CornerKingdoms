extends "res://tests/test_base.gd"
## HUD fade screenshots (mockup branch hud-fade, needs a real window, NOT headless):
##   before.png       the HUD fully opaque (fade off, as on storage-and-trees)
##   after_rest.png   the HUD faded (50%), mouse off every panel
##   after_hover.png  the quest panel hovered (full), the rest faded
##   godot --path . --rendering-driver opengl3 -s res://tests/hud_shot.gd -- --out="C:/.../dir/"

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
	var err := img.save_png(out_dir() + file)
	print("SHOT ", file, " ", img.get_size(), " err=", err)


func _initialize() -> void:
	Village.forced = 1
	main = await new_main()
	main.set_process(false)
	main.village.set_process(false)   # freeze the quest panel refresh etc.
	main.camera.jump_to(Vector2(23 * 16 + 8, 22 * 16))
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.stock[r] = 900.0
	main.economy.resources.changed.emit()
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 18)],
			["storehouse", Vector2i(21, 22)], ["woodcutter", Vector2i(20, 24)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.toolbar.close_shop()
	main.village.tutorial.check()
	main.village.achievements._queue.clear()
	main.village.achievements.toast.visible = false
	main.village.quest_panel.visible = true
	main.village.quest_panel.refresh()             # correct quest text...
	main.village.quest_panel.set_process(false)    # ...frozen, so the shots match
	await frames(10)

	var fade = main.hud_fade
	fade.set_process(false)   # tick by hand, so the shots are exact

	# 1. before: no fade at all (as on storage-and-trees)
	for it in fade._items:
		it.c.modulate.a = 1.0
	await snap("before.png")

	# 2. after, at rest: mouse off every panel
	fade.test_mouse = Vector2(150, 100)
	for i in 20:
		fade.tick(0.05)
	await snap("after_rest.png")

	# 3. after, one panel hovered: the quest panel
	fade.test_mouse = main.village.quest_panel.get_global_rect().get_center()
	for i in 20:
		fade.tick(0.05)
	await snap("after_hover.png")

	Village.forced = -1
	quit(0)
