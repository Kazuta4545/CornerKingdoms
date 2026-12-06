extends "res://tests/test_base.gd"
## Screenshots of the desire banner (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/banner_shot.gd
## Writes screenshots/banner_1.png (three wants), banner_2.png (the panel open),
## banner_3.png (content) and a 3x nearest-neighbour copy of each (_3x).
## Village mode, a Keep, a few houses and a farm; the wants are set by hand.

const PATH := "user://test_banner_shot.cfg"
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	var main: Node = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(19, 20)],
			["farm", Vector2i(26, 15)], ["storehouse", Vector2i(26, 21)], ["quarry", Vector2i(18, 22)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	await frames(3)
	main.set_process(false)   # the wants below are set by hand: no game clock
	var ds: Desires = main.town.desires
	var b: Node2D = main.town.banner
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = true
	ds.met["food"] = false
	ds.met["shelter"] = false
	ds.met["market"] = false
	b.refresh()
	main.view.animate = false
	main.view.anim_time = 0.7   # sway frame 1
	main.camera.jump_to(b.hit_rect().get_center() + Vector2(-20, 0))
	main.show_message("", 0.0)
	await frames(30)
	motion(Vector2(30, 150))
	await frames(6)
	print("banner at tile %s shows %s" % [b.cell, b.shown])
	_save("banner_1")
	var p := scr(b.hit_rect().get_center())
	click(MOUSE_BUTTON_LEFT, p)
	await frames(6)
	motion(Vector2(2, 100))
	await frames(4)
	_save("banner_2")
	click(MOUSE_BUTTON_LEFT, Vector2(2, 100))
	await frames(2)
	for d in ds.defs:
		ds.met[str(d.id)] = true
	b.refresh()
	await frames(6)
	_save("banner_3")
	main.free()
	Village.forced = -1
	finish("banner shots")


func _save(shot: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % shot)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/%s_3x.png" % shot)
	print("SHOT screenshots/%s.png (%dx%d)" % [shot, img.get_width(), img.get_height()])
