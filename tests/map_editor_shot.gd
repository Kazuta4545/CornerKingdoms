extends SceneTree
## The stage 2 screenshots: the editor window itself (a real window, so no
## --headless). Run from the repo root:
##   godot --path . -s res://tests/map_editor_shot.gd
## Writes screenshots/map_editor_s2_meadow.png (meadow, 1x, the whole map) and
## screenshots/map_editor_s2_glacier_x2.png (glacier_teeth, 2x, the grid on).

const MEADOW_SHOT := "screenshots/map_editor_s2_meadow.png"
const GLACIER_SHOT := "screenshots/map_editor_s2_glacier_x2.png"


func _initialize() -> void:
	_run.call_deferred()


func shot(path: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s (%d x %d)" % [path, img.get_width(), img.get_height()])


func _run() -> void:
	var app: Node = load("res://scenes/map_editor.tscn").instantiate()
	root.add_child(app)
	for _i in 3:
		await process_frame
	var view: Node = app.view

	# Meadow at 1x: the 48 x 64 map fits the window, so the whole map is in shot.
	app.open_map("meadow")
	view.set_zoom(1.0)
	view.set_origin(Vector2.ZERO)
	view.set_hover(Vector2i(24, 40))
	await process_frame
	await shot(MEADOW_SHOT)

	# Glacier Teeth at 2x with the grid, centred on its first cave.
	app.open_map("glacier_teeth")
	view.set_zoom(2.0)
	var caves: Array = app.doc.caves()
	if not caves.is_empty():
		var t: Array = caves[0].get("tile", [0, 0])
		var canvas: Vector2 = view.get_viewport_rect().size
		view.set_origin(Vector2(int(t[0]), int(t[1])) * 16 + Vector2(16, 16) - canvas / 4.0)
		view.set_hover(Vector2i(int(t[0]) + 1, int(t[1]) + 1))
	await process_frame
	await shot(GLACIER_SHOT)
	quit(0)
