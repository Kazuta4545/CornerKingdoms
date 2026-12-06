extends SceneTree
## Screenshots of the start screen (needs a window, not --headless). Run:
##   godot --path . -s res://tests/start_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_desktop.png (a 256 x 256 window) and <prefix>_portrait.png
## (the 256 x 497 canvas of an iPhone 13 in the portrait phone layout), which is
## what a player first sees on a PC and on a phone.

const Layout := preload("res://scripts/phone_layout.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	for _i in 6:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s %s" % [path, img.get_size()])


func _run() -> void:
	var out := "res://screenshots/start"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	if main.start_screen == null:
		main.show_start_screen()      # a shot script is not the engine's scene
	await _shot(out + "_desktop.png")
	# Portrait: the iPhone 13 page (390 x 664 css at dpr 3 -> a 256 x 497 canvas),
	# the same window shrink the phone_canvas does on a phone.
	root.content_scale_size = Vector2i(Layout.BASE, 497)
	root.size = Vector2i(Layout.BASE * 2, 497 * 2)
	main.apply_phone_layout(Layout.plan(Vector2i(1170, 1992), 3.0, true))
	await _shot(out + "_portrait.png")
	quit()
