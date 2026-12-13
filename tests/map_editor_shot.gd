extends SceneTree
## The stage 2 and 3 screenshots: the editor window itself (a real window, so no
## --headless). Run from the repo root:
##   godot --path . -s res://tests/map_editor_shot.gd
## Writes screenshots/map_editor_s2_meadow.png (meadow, 1x, the whole map) and
## screenshots/map_editor_s2_glacier_x2.png (glacier_teeth, 2x, the grid on),
## then the stage 3 pair: screenshots/map_editor_s3_before.png and
## map_editor_s3_after.png, meadow at 1x before and after painting one new lake
## and one rock line through the same mouse / key path the suite drives, and the
## stage 4 pair: screenshots/map_editor_s4_cave.png (a cave picked, its numbers
## in the inspector) and map_editor_s4_problem.png (a lake over the Keep, that
## problem clicked, the view on its tile).

const MEADOW_SHOT := "screenshots/map_editor_s2_meadow.png"
const GLACIER_SHOT := "screenshots/map_editor_s2_glacier_x2.png"
const S3_BEFORE := "screenshots/map_editor_s3_before.png"
const S3_AFTER := "screenshots/map_editor_s3_after.png"
const S4_CAVE := "screenshots/map_editor_s4_cave.png"
const S4_PROBLEM := "screenshots/map_editor_s4_problem.png"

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

	# --- stage 4: the inspector ---------------------------------------------
	# Meadow at 1x with its 'den' cave picked: its numbers fill the panel.
	app.open_map("meadow")
	view.set_zoom(1.0)
	view.set_origin(Vector2.ZERO)
	app.select_cave(1)
	view.set_hover(Vector2i(23, 6))
	print("layout: window %s viewport %s origin %s zoom %s insets %s/%s palette %s panel %s" % [
		str(app.WINDOW_SIZE), str(view.get_viewport_rect().size), str(view.origin), str(view.zoom),
		str(view.inset_left), str(view.inset_right), str(app.palette.size), str(app.panel.size)])
	for _i in 3:
		await process_frame
	print("cave: %s, waves %s, problems %d" % [str(app.doc.caves()[1].get("id")),
		app.panel.waves_text(app.doc.caves()[1].get("waves", [])),
		app.doc.problems().size()])
	await shot(S4_CAVE)

	# A lake painted over the Keep through the real drag path, then its problem
	# clicked in the list: the view jumps to the tile and marks it.
	app.open_map("meadow")
	view.set_zoom(1.0)
	view.set_origin(Vector2.ZERO)
	key(KEY_W)
	await process_frame
	await drag(Vector2i(24, 40), Vector2i(24, 40))
	# 2x, so the click's camera move is visible (at 1x the whole map fits and the
	# camera can only hold still).
	view.set_zoom(2.0)
	var pl: Array = app.doc.problem_list()
	if not pl.is_empty():
		app.panel.problem_list.select(0)
		app.panel.problem_list.item_selected.emit(0)
	view.set_hover(Vector2i(25, 41))
	for _i in 3:
		await process_frame
	print("problem: %s at %s (zoom %s, origin %s)" %
		[str(app.doc.problems()), str(view.mark_tile), str(view.zoom), str(view.origin)])
	await shot(S4_PROBLEM)
	quit(0)
