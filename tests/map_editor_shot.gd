extends SceneTree
## The stage 2 and 3 screenshots: the editor window itself (a real window, so no
## --headless). Run from the repo root:
##   godot --path . -s res://tests/map_editor_shot.gd
## Writes screenshots/map_editor_s2_meadow.png (meadow, 1x, the whole map) and
## screenshots/map_editor_s2_glacier_x2.png (glacier_teeth, 2x, the grid on),
## then the stage 3 pair: screenshots/map_editor_s3_before.png and
## map_editor_s3_after.png, meadow at 1x before and after painting one new lake
## and one rock line through the same mouse / key path the suite drives.

const MEADOW_SHOT := "screenshots/map_editor_s2_meadow.png"
const GLACIER_SHOT := "screenshots/map_editor_s2_glacier_x2.png"
const S3_BEFORE := "screenshots/map_editor_s3_before.png"
const S3_AFTER := "screenshots/map_editor_s3_after.png"

var app: Node
var view: Node


func _initialize() -> void:
	_run.call_deferred()


func shot(path: String) -> void:
	for _i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(path)
	print("saved %s (%d x %d)" % [path, img.get_width(), img.get_height()])


# --- the same mouse / key path the suite drives (tests/test_base.gd) ---------

func motion(p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	root.push_input(e)


func button(idx: MouseButton, p: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.position = p
	e.global_position = p
	e.pressed = pressed
	root.push_input(e)


func key(k: Key) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = pressed
		root.push_input(e)


## The window point of tile `t` now.
func tile_point(t: Vector2i) -> Vector2:
	return (Vector2(t) * 16.0 + Vector2(8, 8) - view.origin) * view.zoom


## Press on tile `from`, drag to tile `to`, release.
func drag(from: Vector2i, to: Vector2i) -> void:
	var a := tile_point(from)
	motion(a)
	await process_frame
	button(MOUSE_BUTTON_LEFT, a, true)
	var b := tile_point(to)
	motion(b)
	await process_frame
	button(MOUSE_BUTTON_LEFT, b, false)
	await process_frame


func _run() -> void:
	app = load("res://scenes/map_editor.tscn").instantiate()
	root.add_child(app)
	for _i in 3:
		await process_frame
	view = app.view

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

	# --- stage 3: meadow at 1x, before and after one drag of each ------------
	app.open_map("meadow")
	view.set_zoom(1.0)
	view.set_origin(Vector2.ZERO)
	view.set_hover(Vector2i(16, 31))
	await process_frame
	await shot(S3_BEFORE)

	key(KEY_W)                      # the Water tool
	await process_frame
	await drag(Vector2i(14, 30), Vector2i(18, 33))
	key(KEY_R)                      # the Rock tool
	await process_frame
	await drag(Vector2i(14, 38), Vector2i(20, 38))
	view.set_hover(Vector2i(16, 38))
	for _i in 3:
		await process_frame
	print("after: %d water rects, %d rock rects, %d problems" % [app.doc.data["water"].size(),
		app.doc.data["obstacles"].size(), app.doc.problems().size()])
	await shot(S3_AFTER)
	quit(0)
