extends SceneTree
## Screenshots of the pause menu (needs a window). Run:
##   godot --path . -s res://tests/menu_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_game.png, _menu.png, _settings.png, _dropdown.png (256x256
## game frames). Uses user://test_settings.cfg, not the real settings file.

func _initialize() -> void:
	_run.call_deferred()

func _shot(path: String) -> void:
	for _i in 4:
		await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(path)
	print("saved ", path)

func _run() -> void:
	var out := "res://screenshots/menu"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var e: Economy = main.economy
	for id in e.resources.ids:
		e.resources.stock[id] = 999.0
	for s in [["house", Vector2i(1, 2)], ["farm", Vector2i(8, 2)], ["storehouse", Vector2i(2, 6)],
			["woodcutter", Vector2i(3, 6)], ["quarry", Vector2i(6, 7)], ["market", Vector2i(10, 7)]]:
		e.try_place(main.catalog.get_type(s[0]), s[1])
	await _shot(out + "_game.png")
	main.open_menu()
	await _shot(out + "_menu.png")
	var m = main.menu
	m.usable_provider = func(): return Rect2i(0, 0, 1366, 728)  # a laptop: 1024 and 768 too big
	m.show_settings()
	await _shot(out + "_settings.png")
	m.size_picker.show_popup()
	await _shot(out + "_dropdown.png")
	m.close()
	quit()
