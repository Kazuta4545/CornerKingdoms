extends "res://tests/test_base.gd"
## Screenshots for the 8 armies of 10 stage (needs a REAL window, not --headless):
##   godot --path . --rendering-driver opengl3 -s res://tests/armies8_shot.gd
## Writes screenshots/armies8_corner.png (256 x 256: eight corner flags, two rows
## of four under the minimap, one colour each, with counts) and
## screenshots/armies8_phone.png (iPhone 13 portrait: the deck's action row with
## the eight flag buttons), plus 3x nearest-neighbour copies of both.

const PATH := "user://test_armies8_shot.cfg"
const Village := preload("res://scripts/village.gd")
const PhoneLayout := preload("res://scripts/phone_layout.gd")

var main: Node


func _initialize() -> void:
	SettingsStore.default_path = PATH
	Village.forced = 1
	main = await new_main()
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.set_process(false)
	main.army.animate = false
	main.view.animate = false
	main.toolbar.deselect()
	for r in ["food", "wood", "stone", "gold"]:
		main.economy.resources.caps.erase(r)
		main.economy.resources.stock[r] = 900.0
	main.economy.base_population = 300
	var keep_t := place_near("keep", Vector2i(main.model.bounds.get_center()))
	print("keep at ", keep_t)
	for type in ["house", "house", "barracks", "storehouse"]:
		print("%s at %s" % [type, place_near(type, keep_t + Vector2i(-3, -2))])
	# 80 Shieldmen, eight armies of ten, each army slightly apart.
	var a: Armies = main.armies
	var tiles: Array = main.army.free_tiles_near(Vector2i(24, 46), 90, [], null, 1200, true)
	for i in tiles.size():
		if main.army.soldiers().size() < 80:
			main.army.spawn("melee", tiles[i])
	var spots: Array = main.army.free_tiles_near(Vector2i(20, 44), 12, [], null, 900, true)
	for t in spots:
		if a.flags.size() >= a.max_armies:
			break
		a.create("melee", t, a.MAX_ARMY)
	a.clear_selection()
	main.camera.jump_to(Vector2(22 * 16 + 8 - 64, 48 * 16 - 96))
	main.show_message("", 0.0)
	await frames(12)
	print("armies: %d, soldiers %d, corner flags %d" % [a.flags.size(), main.army.soldiers().size(),
		main.hud.flag_buttons.filter(func(e): return e.button.visible).size()])
	for e in main.hud.flag_buttons:
		if e.button.visible:
			print("  corner %s %s colour %s" % [e.id, e.button.get_global_rect(), a.colour_of(int(e.id))])
	await _save("armies8_corner")

	# The phone: the same eight armies, the deck's action row carrying them.
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	await frames(10)
	main.show_message("", 0.0)
	print("phone deck: %d flag buttons, actions %d" % [main.phone_deck.flags_shown().size(),
		main.phone_deck._action_count()])
	for i in main.phone_deck.flags_shown().size():
		print("  deck flag%d %s" % [i, main.phone_deck.action_button("flag%d" % i).get_global_rect()])
	await _save("armies8_phone")
	main.free()
	Village.forced = -1
	quit()


## The first free spot (ring by ring out from `at`) where `type` can be built.
func place_near(type: String, at: Vector2i) -> Vector2i:
	var t: Dictionary = main.catalog.get_type(type)
	for r in range(0, 24):
		for d in [Vector2i(r, 0), Vector2i(-r, 0), Vector2i(0, r), Vector2i(0, -r),
				Vector2i(r, r), Vector2i(-r, -r), Vector2i(r, -r), Vector2i(-r, r)]:
			var why: String = main.economy.try_place(t, at + d)
			if why == "":
				return at + d
			if r == 0:
				print("place %s at %s: %s" % [type, at + d, why])
	return Vector2i(-1, -1)


func _save(file: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % file)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/%s_3x.png" % file)
	print("SHOT %s %dx%d" % [file, img.get_width(), img.get_height()])
