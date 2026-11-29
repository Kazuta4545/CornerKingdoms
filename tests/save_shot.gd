extends SceneTree
## Screenshots of right-click cave entry, the Save/Load menu and the Difficulty
## row at 1x (needs a window, not --headless):
##   godot --path . -s res://tests/save_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_cave_hint.png (hint over a cleared cave, party selected),
## _cave_sent.png (after the right click: party walking in, still selected),
## _menu.png (pause menu after Save game), _load_confirm.png (Load asks
## again), _settings.png (Difficulty row at 150 %). Uses test save/settings
## files only.

var out := ""
var main: Node


func _initialize() -> void:
	_run.call_deferred()


func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func right_click(p: Vector2) -> void:
	motion(p)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_RIGHT
		e.position = p
		e.global_position = p
		e.pressed = pressed
		root.push_input(e)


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
	SettingsStore.default_path = "user://test_settings_shot.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	var cat: BuildingCatalog = main.catalog
	main.view.animate = false
	main.army.animate = false
	main.caves.set_process(false)
	main.dungeons.set_process(false)
	e.try_place(cat.get_type("keep"), Vector2i(22, 18))
	for id in e.resources.ids:
		e.resources.stock[id] = 120.0
	main.caves.tick(0.0)
	var cave: Dictionary = main.caves.get_cave("hollow")
	while not cave.cleared:
		for u in main.army.enemies().filter(func(u): return u.cave == "hollow"):
			main.army.kill(u)
		main.caves.tick(10.0)
	var party: Array = main.army.spawn_party("melee", 3, cave.tile + Vector2i(-3, 5))
	main.army.spawn_party("ranged", 3, cave.tile + Vector2i(-7, 5))
	main.army._select(party, false)
	main.camera.jump_to(Vector2(cave.tile * 16) + Vector2(-16, 40))
	await process_frame
	var cave_scr := Vector2(cave.tile * 16) + Vector2(16, 16) - Vector2(main.camera.cam)
	main._message_left = 0.0
	motion(cave_scr)
	for _i in 4:
		await process_frame
	main._process(0.0)
	await shot("cave_hint")
	right_click(cave_scr)
	await process_frame
	await process_frame
	for _i in 45:
		main.army.step(1.0 / 30.0)
	main.army.queue_redraw()
	await shot("cave_sent")
	main.dungeons.entering.clear()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.path_for(SaveGame.MANUAL)))
	main.open_menu()
	await process_frame
	main.menu.save_button.pressed.emit()
	await shot("menu")
	main.menu.load_button.pressed.emit()
	await shot("load_confirm")
	main.menu.show_settings()
	main.menu.difficulty_slider.value = 150
	await shot("settings")
	main.menu.difficulty_slider.value = 100
	main.menu.close()
	for f in [SettingsStore.default_path, SaveGame.path_for(SaveGame.MANUAL)]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit(0)
