extends SceneTree
## Screenshots of the mandatory first-run tutorial start (Jamie, 2026-12-14):
## a fresh settings file and no save launch straight into meadow with the
## tutorial hint and opening quest, no start screen. Needs a window:
##   godot --path . -s res://tests/first_start_shot.gd -- --out=C:/path/prefix
## Writes <prefix>_desktop.png (256 x 256) and <prefix>_portrait.png
## (iPhone 13 portrait: 256 x 497 canvas).

const Layout := preload("res://scripts/phone_layout.gd")
const Village := preload("res://scripts/village.gd")


func _initialize() -> void:
	_run.call_deferred()


func _shot(path: String) -> void:
	for _i in 8:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s %s" % [path, img.get_size()])


func _run() -> void:
	var out := "res://screenshots/first_start"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	SettingsStore.default_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SettingsStore.default_path))
	for slot in [SaveGame.MANUAL, SaveGame.AUTO]:
		for p in [SaveGame.path_for(slot), SaveGame.path_for(slot) + ".bak"]:
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Village.forced = 1   # the real game's layer (a -s script runs with it off)
	change_scene_to_file("res://scenes/main.tscn")
	for _i in 12:
		await process_frame
	await _shot(out + "_desktop.png")
	var main: Node = current_scene
	root.content_scale_size = Vector2i(Layout.BASE, 497)
	root.size = Vector2i(Layout.BASE * 2, 497 * 2)
	main.apply_phone_layout(Layout.plan(Vector2i(1170, 1992), 3.0, true))
	await _shot(out + "_portrait.png")
	quit()
