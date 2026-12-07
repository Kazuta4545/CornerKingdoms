extends SceneTree
## Screenshots of the two military buildings with their roof flags (needs a REAL
## window, not --headless):
##   godot --path . -s res://tests/two_barracks_shot.gd
## Writes screenshots/two_barracks_desktop.png (256 x 256) and
## screenshots/two_barracks_portrait.png (the deck layout).

const PhoneLayout := preload("res://scripts/phone_layout.gd")
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func shot(name: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://screenshots/%s.png" % name)
	var big := img.duplicate()
	big.resize(img.get_width() * 3, img.get_height() * 3, Image.INTERPOLATE_NEAREST)
	big.save_png("res://screenshots/%s_3x.png" % name)
	print("saved screenshots/%s.png (%dx%d)" % [name, img.get_width(), img.get_height()])


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func frames(n: int) -> void:
	for _i in n:
		await process_frame


func _run() -> void:
	SettingsStore.default_path = "user://test_two_barracks_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(2)
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	main.raids.set_process(false)
	main.set_process(false)
	main.toolbar.deselect()
	main.camera.set_cam(Vector2i(256, 216))
	for id in e.resources.ids:
		e.resources.stock[id] = 300.0
	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	var spots := [["house", Vector2i(19, 17)], ["barracks", Vector2i(26, 18)],
		["archery_range", Vector2i(26, 22)]]
	for s in spots:
		var why: String = e.try_place(cat.get_type(s[0]), s[1])
		if why != "":
			print("could not place %s: %s" % [s[0], why])
	# Free soldiers of both kinds, so both buildings show their roof flag.
	var tiles: Array = main.army.free_tiles_near(Vector2i(27, 22), 12, [], null, 900, true)
	for i in tiles.size():
		if i < 3:
			main.army.spawn("melee", tiles[i])
		elif i < 6:
			main.army.spawn("ranged", tiles[i])
	await frames(4)
	motion(Vector2(128, 130))
	await frames(2)
	await shot("two_barracks_desktop")

	# Portrait: the same town above the deck.
	var p := PhoneLayout.plan(Vector2i(1170, 1992), 3.0, true)
	root.size = Vector2i(256, p.height)
	root.content_scale_size = Vector2i(256, p.height)
	main.apply_phone_layout(p)
	main.camera.jump_to(Vector2(25 * 16, 20 * 16))
	await frames(6)
	motion(Vector2(128, 120))
	await frames(2)
	await shot("two_barracks_portrait")
	quit(0)
