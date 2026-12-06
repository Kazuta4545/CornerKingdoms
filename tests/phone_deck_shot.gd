extends "res://tests/test_base.gd"
## Screenshots of the portrait phone deck (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/phone_deck_shot.gd
## Writes screenshots/phone_deck_497.png (iPhone 13: Farm in hand), phone_deck_551.png
## (Pixel 7: a locked building tapped, so the info lines say why), phone_deck_497_banner.png
## (the desire panel open near the bottom of the map) and a 3x nearest-neighbour copy of each.
## Village mode, a Keep and a few buildings.

const PATH := "user://test_phone_deck_shot.cfg"
const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	main = await new_main()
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
	main.view.animate = false
	main.view.anim_time = 0.7
	main.camera.jump_to(Vector2(22 * 16 + 8, 20 * 16))

	await set_canvas(Vector2i(1170, 1992), 3.0)           # iPhone 13: 256 x 497
	main.toolbar.select_id("farm")
	main.show_message("", 0.0)
	await frames(20)
	motion(Vector2(30, 150))
	await frames(4)
	_save("phone_deck_497")

	await set_canvas(Vector2i(1081, 2205), 2.625)         # Pixel 7: 256 x 551
	main.toolbar.deselect()
	var locked_id := ""
	for id in main.toolbar.type_ids():
		var i: int = main.toolbar.type_ids().find(id)
		if main.toolbar.is_locked(i) and not main.toolbar.is_hidden(i):
			locked_id = id
			break
	print("locked building tapped: ", locked_id)
	if locked_id != "":
		click(MOUSE_BUTTON_LEFT, main.phone_deck.building_button(locked_id).get_global_rect().get_center())
	await frames(20)
	motion(Vector2(30, 150))
	await frames(4)
	_save("phone_deck_551")

	await set_canvas(Vector2i(1170, 1992), 3.0)
	main.toolbar.deselect()
	main.set_process(false)
	var ds: Desires = main.town.desires
	for d in ds.defs:
		ds.active[str(d.id)] = true
		ds.met[str(d.id)] = false
	var b: Node2D = main.town.banner
	b.refresh()
	main.camera.jump_to(b.hit_rect().get_center() + Vector2(0, -105))   # banner low in the map
	main.show_message("", 0.0)
	await frames(20)
	click(MOUSE_BUTTON_LEFT, scr(b.hit_rect().get_center()))
	await frames(6)
	motion(Vector2(2, 100))
	await frames(4)
	print("desire panel ", b.panel.get_global_rect())
	_save("phone_deck_497_banner")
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
