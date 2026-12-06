extends SceneTree
## Real-window shots of the camera zoom (desktop 256 x 256, 48 px toolbar):
##   godot --path . -s res://tests/zoom_shot.gd -- --out=screenshots/zoom
## Writes <prefix>_05x.png, _1x.png, _2x.png from the same town and camera spot.

var out := "screenshots/zoom"


func _initialize() -> void:
	_run.call_deferred()


func shot(name: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("%s_%s.png" % [out, name])
	print("saved %s_%s.png" % [out, name])


func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 300.0
	main.territory.bonus = 99.0
	main.territory._dirty = true
	e.try_place(main.catalog.get_type("keep"), Vector2i(22, 18))
	for s in [["house", Vector2i(19, 17)], ["house", Vector2i(19, 21)], ["farm", Vector2i(26, 18)],
			["storehouse", Vector2i(21, 22)], ["woodcutter", Vector2i(22, 22)], ["barracks", Vector2i(26, 21)]]:
		e.try_place(main.catalog.get_type(s[0]), s[1])
	main.toolbar.type_selected.emit(main.catalog.get_type("house"))
	var center := Vector2(24 * 16 + 8, 20 * 16 + 8)
	for step in [[0.5, "05x"], [1.0, "1x"], [2.0, "2x"]]:
		main.camera.set_zoom_index(main.camera.index_of(step[0]))
		main.camera.jump_to(center)
		var hover := Vector2(center) - Vector2(main.camera.cam)
		hover = hover * main.camera.zoom_factor()
		var ev := InputEventMouseMotion.new()
		ev.position = hover
		ev.global_position = hover
		root.push_input(ev)
		await process_frame
		await process_frame
		await shot(step[1])
		# The camera's own check: the world point under the mouse.
		var under: Vector2 = Vector2(main.camera.cam) + hover / main.camera.zoom_factor()
		print("%s: zoom %s, cam %s, mouse %s -> world %s (want %s)" %
			[step[1], main.camera.zoom_factor(), main.camera.cam, hover, under, center])
	main.camera.set_zoom_index(main.camera.index_of(1.0))
	quit(0)
