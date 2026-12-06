extends "res://tests/test_base.gd"
## Screenshots of Settings > Phone layout: Auto / Off (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/phone_switch_shot.gd
## Writes screenshots/phone_settings_256.png (the Windows exe: the row is hidden),
## phone_settings_497.png (an upright phone page, 256 x 497: the row shows "Auto"),
## phone_settings_off_256.png (the row pressed: "Off", the canvas back to 256 x 256
## with the toolbar), and a 3x nearest-neighbour copy of each.
## The web build is stood in for by WindowSizer.pretend_web (headless-less run on
## Windows): the row's visibility and phone_canvas follow is_web().

const PATH := "user://test_phone_switch_shot.cfg"
const Village := preload("res://scripts/village.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	Village.forced = 1
	# --- 1. the Windows exe: the row is hidden
	main = await new_main()
	await build_town()
	root.size = Vector2i(256, 256)
	root.content_scale_size = Vector2i(256, 256)
	main.open_menu()
	main.menu.show_settings()
	await frames(6)
	print("desktop: row visible = ", main.menu.phone_row.visible)
	_save("phone_settings_256")
	main.queue_free()
	await frames(2)
	# --- 2. an upright phone page (the web build): the row shows
	WindowSizer.pretend_web = true
	main = await new_main()
	await build_town()
	root.size = Vector2i(256, 497)
	main.phone_canvas.test_dpr = 1.0
	main.phone_canvas.test_touch = 1
	main.phone_canvas.refresh()
	await frames(6)
	print("portrait: canvas %s active=%s, deck visible=%s" % [main.phone_canvas.canvas_size,
		main.phone_canvas.active, main.phone_deck.visible])
	main.open_menu()
	main.menu.show_settings()
	await frames(6)
	print("portrait: row visible = ", main.menu.phone_row.visible, ", button = ", main.menu.phone_button.text)
	_save("phone_settings_497")
	# --- 3. the row pressed: Off at once, the canvas back to the square
	main.menu.press_phone_layout()
	await frames(4)
	print("off: button = %s, canvas = %s, deck visible = %s, toolbar visible = %s" % [
		main.menu.phone_button.text, main.phone_canvas.canvas_size, main.phone_deck.visible,
		main.toolbar.visible])
	root.size = Vector2i(256, 256)   # the square canvas, whole
	await frames(4)
	_save("phone_settings_off_256")
	main.menu.close()
	await frames(4)
	_save("phone_off_256")
	main.free()
	WindowSizer.pretend_web = false
	Village.forced = -1
	quit()


func build_town() -> void:
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.army.animate = false
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	for step in [["keep", Vector2i(22, 18)], ["house", Vector2i(19, 17)], ["house", Vector2i(19, 20)],
			["farm", Vector2i(26, 14)], ["storehouse", Vector2i(26, 22)]]:
		var why: String = main.economy.try_place(main.catalog.get_type(step[0]), step[1])
		if why != "":
			print("place %s: %s" % [step[0], why])
	main.toolbar.set_locked({})
	main.camera.jump_to(Vector2(24 * 16, 20 * 16))
	main.toolbar.deselect()
	await frames(3)


func _save(file: String) -> void:
	var img: Image = root.get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/%s_3x.png" % file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])
