extends "res://tests/test_base.gd"
## Map editor stage 2: the window. The scene, the canvas (a GridModel built from
## the doc, drawn with the game's own terrain art), the top bar, the status line,
## zoom / pan / grid, the hover tile and Save / Save as into a redirectable
## folder. Run:
##   godot --headless --path . -s res://tests/test_map_editor_ui.gd
## The stage's screenshot script is tests/map_editor_shot.gd.

const SCENE := "res://scenes/map_editor.tscn"
const MAPS_DIR := "res://data/maps/"
const TMP := "user://test_map_editor_ui/"

var app: Node
var view: Node


func _initialize() -> void:
	_clean()
	var shipped := _snapshot_maps()
	var packed = load(SCENE)
	check(packed != null, "the editor scene exists (%s)" % SCENE)
	if packed == null:
		finish("map editor ui tests")
		return
	app = packed.instantiate()
	root.add_child(app)
	await frames(2)
	view = app.view

	print("--- a. the window ---")
	test_window()

	print("--- b. a map opens and the canvas is built from it ---")
	for id in map_ids():
		test_map_opened(str(id))

	print("--- c. the Open menu lists the map files ---")
	test_open_menu()

	print("--- d. zoom, pan and the grid ---")
	await test_camera()

	print("--- e. the hover tile ---")
	await test_hover()

	print("--- f. Save and Save as ---")
	await test_save()

	print("--- g. New ---")
	await test_new()

	print("--- h. the palette and its tools ---")
	await test_tools()

	print("--- i. painting water and rock, the drag preview ---")
	await test_paint()

	print("--- j. Erase ---")
	await test_erase()

	print("--- k. caves, objects and the start ---")
	await test_place()

	print("--- l. refusals, Ctrl+Z and Ctrl+Y ---")
	await test_refusals()

	print("--- m. the canvas after an edit: rock wins, nothing is rebuilt ---")
	await test_overlap()

	print("--- n. the problem count follows an edit ---")
	await test_problems()

	check(_snapshot_maps() == shipped, "data/maps/ is exactly as it was when the suite started")
	finish("map editor ui tests")


# --- helpers ----------------------------------------------------------------

## The map files in data/maps/ (the map ids), read from the folder, sorted.
func map_ids() -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(MAPS_DIR):
		if f.ends_with(".json") and f != "maps.json":
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## File name -> md5 of every file in data/maps/, to prove the suite wrote nothing.
func _snapshot_maps() -> Dictionary:
	var out := {}
	for f in DirAccess.get_files_at(MAPS_DIR):
		out[f] = FileAccess.get_md5(MAPS_DIR + f)
	return out


func _clean() -> void:
	var d := DirAccess.open(TMP)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)


## Open map `id` through the Open menu, as a click would.
func open_map(id: String) -> void:
	var popup: PopupMenu = app.open_menu.get_popup()
	var at := -1
	for i in popup.item_count:
		if popup.get_item_text(i) == id:
			at = i
	check(at >= 0, "the Open menu has %s" % id)
	if at >= 0:
		popup.id_pressed.emit(popup.get_item_id(at))


# --- a ----------------------------------------------------------------------

func test_window() -> void:
	check(app.view != null, "the scene has a view")
	check(view.get_script() != null and str(view.get_script().resource_path).ends_with("editor_view.gd"),
		"the view is editor_view.gd")
	check(view.is_inside_tree(), "the view is in the tree")
	check(app.status is Label, "the scene has a status Label")
	check(app.status.is_visible_in_tree(), "the status line is visible")
	var bar: CanvasLayer = app.bar
	check(bar is CanvasLayer and bar.is_inside_tree(), "the top bar is on its own CanvasLayer")
	var names := ["New", "Open", "Save", "Save as"]
	var buttons := [app.new_button, app.open_menu, app.save_button, app.save_as_button]
	for i in buttons.size():
		var b = buttons[i]
		check(b is Button and b.text == names[i], "button %d is '%s' (has '%s')" %
			[i, names[i], str(b.text) if b != null else "no button"])
		check(b != null and bar.is_ancestor_of(b), "'%s' is on the bar" % names[i])
	check(app.new_button.get_index() < app.open_menu.get_index()
		and app.open_menu.get_index() < app.save_button.get_index()
		and app.save_button.get_index() < app.save_as_button.get_index(),
		"the buttons run New, Open, Save, Save as")
	check(app.doc != null, "the window opens a document")


# --- b ----------------------------------------------------------------------

func test_map_opened(id: String) -> void:
	open_map(id)
	check(app.doc.id() == id, "%s: the doc that opened is %s" % [id, app.doc.id()])
	check(not app.doc.dirty, "%s: opening is not an edit" % id)
	var m: GridModel = view.model
	check(m != null and m.width == MapDoc.W and m.height == MapDoc.H,
		"%s: the canvas grid is MapDoc.W x MapDoc.H" % id)
	# TerrainView takes the biome's sprite folder ("" = the meadow grass tiles),
	# exactly as the game passes it (scripts/town.gd).
	var ground := str(MapCatalog.biome(app.doc.biome()).get("ground", ""))
	check(view.terrain != null and view.terrain.biome == ground,
		"%s: the canvas is drawn in the doc's biome ground ('%s', got '%s')" %
		[id, ground, str(view.terrain.biome) if view.terrain != null else "no terrain"])
	if m == null:
		return
	var bad := 0
	var water := 0
	var rock := 0
	for y in MapDoc.H:
		for x in MapDoc.W:
			var t := Vector2i(x, y)
			# The game's load_map writes the lakes and then the obstacles as
			# rock, so a tile in both is rock (glacier_teeth has one: 12,32).
			var want := ""
			if app.doc.is_obstacle(t):
				want = "rock"
				rock += 1
			elif app.doc.is_water(t):
				want = "water"
				water += 1
			if m.terrain_at(t) != want:
				bad += 1
	check(bad == 0, "%s: all %d tiles match the doc (%d wrong)" % [id, MapDoc.W * MapDoc.H, bad])
	# Not vacuous: a map with water / rock rects in its file really has those tiles.
	check(app.doc.data["water"] is Array and app.doc.data["water"].is_empty() or water > 0,
		"%s: its lakes are water on the canvas (%d tiles)" % [id, water])
	check(app.doc.data["obstacles"] is Array and app.doc.data["obstacles"].is_empty() or rock > 0,
		"%s: its obstacles are rock on the canvas (%d tiles)" % [id, rock])


# --- c ----------------------------------------------------------------------

func test_open_menu() -> void:
	var popup: PopupMenu = app.open_menu.get_popup()
	var listed: Array = []
	for i in popup.item_count:
		listed.append(popup.get_item_text(i))
	var want := map_ids()
	check(want.size() >= 4, "the folder really holds four map files (%s)" % str(want))
	check(listed == want, "the Open menu lists exactly the folder's maps (%s vs %s)" %
		[str(listed), str(want)])


# --- d ----------------------------------------------------------------------

func test_camera() -> void:
	open_map("meadow")
	var canvas: Vector2 = view.get_viewport_rect().size
	var span := Vector2(MapDoc.W * 16, MapDoc.H * 16)
	key(KEY_1)
	check(is_equal_approx(view.zoom, 1.0), "1 = 1x (%s)" % str(view.zoom))
	check(not view.grid.visible, "the grid is hidden at 1x")
	key(KEY_2)
	check(is_equal_approx(view.zoom, 2.0), "2 = 2x (%s)" % str(view.zoom))
	check(view.grid.visible, "the grid shows at 2x")
	key(KEY_3)
	check(is_equal_approx(view.zoom, 3.0), "3 = 3x (%s)" % str(view.zoom))
	check(view.grid.visible, "the grid shows at 3x")
	key(KEY_MINUS)
	check(is_equal_approx(view.zoom, 2.0), "- steps the zoom down to 2x (%s)" % str(view.zoom))
	key(KEY_EQUAL)
	check(is_equal_approx(view.zoom, 3.0), "= steps the zoom up to 3x (%s)" % str(view.zoom))
	key(KEY_MINUS)
	key(KEY_MINUS)
	key(KEY_MINUS)
	check(is_equal_approx(view.zoom, 1.0), "the zoom stops at 1x (%s)" % str(view.zoom))
	check(not view.grid.visible, "the grid is hidden again at 1x")

	# Panning: arrows move the view over the map; it stops at the map's edges.
	for _i in 400:
		key(KEY_RIGHT)
	await frames(1)
	var east := Vector2(maxf(0.0, span.x - canvas.x), view.origin.y)
	check(is_equal_approx(view.origin.x, east.x),
		"the view stops at the map's right edge (origin.x %s, want %s)" % [view.origin.x, east.x])
	check(view.origin.x >= 0.0 and view.origin.x + canvas.x <= span.x + 0.001,
		"the window is still over the map (%s)" % str(view.origin))
	for _i in 400:
		key(KEY_LEFT)
	await frames(1)
	check(is_equal_approx(view.origin.x, 0.0), "and at its left edge (origin.x %s)" % view.origin.x)
	for _i in 600:
		key(KEY_DOWN)
	await frames(1)
	check(is_equal_approx(view.origin.y, maxf(0.0, span.y - canvas.y)),
		"down stops at the map's bottom edge (origin.y %s)" % view.origin.y)
	for _i in 600:
		key(KEY_UP)
	await frames(1)
	check(is_equal_approx(view.origin.y, 0.0), "up stops at its top edge (origin.y %s)" % view.origin.y)

	# The middle button drags the map.
	view.set_origin(Vector2(64, 64))
	var before: Vector2 = view.origin
	var mid := Vector2(canvas.x / 2.0, canvas.y / 2.0)
	button(MOUSE_BUTTON_MIDDLE, mid, true)
	motion(mid + Vector2(32, 16))
	button(MOUSE_BUTTON_MIDDLE, mid + Vector2(32, 16), false)
	await frames(1)
	check(not view.origin.is_equal_approx(before), "a middle-button drag pans (%s -> %s)" %
		[str(before), str(view.origin)])
	var after_drag: Vector2 = view.origin
	motion(mid + Vector2(160, 160))
	await frames(1)
	check(view.origin.is_equal_approx(after_drag),
		"moving without the button does not pan (%s -> %s)" % [str(after_drag), str(view.origin)])


# --- e ----------------------------------------------------------------------

func test_hover() -> void:
	open_map("meadow")
	key(KEY_1)
	view.set_origin(Vector2.ZERO)
	motion(Vector2(200, 40))
	check(view.hover_tile == Vector2i(12, 2), "1x: screen (200, 40) is tile 12,2 (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile 12,2" in app.status.text, "the status line shows the tile (%s)" % app.status.text)
	key(KEY_3)
	view.set_origin(Vector2.ZERO)
	motion(Vector2(200, 100))
	check(view.hover_tile == Vector2i(4, 2), "3x: screen (200, 100) is tile 4,2 (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile 4,2" in app.status.text, "the status line follows it at 3x (%s)" % app.status.text)
	key(KEY_1)
	view.set_origin(Vector2.ZERO)
	motion(Vector2(MapDoc.W * 16 + 8, 200))
	check(view.hover_tile == Vector2i(-1, -1), "past the map's right side is no tile (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile -, -" in app.status.text, "the status line says so (%s)" % app.status.text)
	motion(Vector2(200, 40))


# --- f ----------------------------------------------------------------------

func test_save() -> void:
	open_map("meadow")
	var before := _snapshot_maps()
	app.save_dir = TMP
	await frames(1)
	check("*" not in app.status.text, "a just-opened map is not marked dirty (%s)" % app.status.text)
	check(app.doc.set_field("name", "Meadow Edited"), "the doc takes an edit")
	check(app.doc.dirty, "the edit marks the document dirty")
	await frames(2)
	check("*" in app.status.text, "the status line shows * (%s)" % app.status.text)

	click_control(app.save_button)
	await frames(2)
	check(not app.doc.dirty, "Save clears the dirty flag")
	check("*" not in app.status.text, "the status line has no * after Save (%s)" % app.status.text)
	var path: String = TMP + "meadow.json"
	check(FileAccess.file_exists(path), "Save wrote %s" % path)
	var again := MapDoc.open("meadow", TMP)
	check(again != null and again.to_json() == app.doc.to_json(),
		"the file it wrote reads back as the same map")
	check(again != null and again.name() == "Meadow Edited", "the edited name is in the file")
	check(app.doc.path() == path, "the doc's path is the file Save wrote (%s)" % app.doc.path())
	check(path in app.status.text, "the status line shows that path (%s)" % app.status.text)

	click_control(app.save_as_button)
	await frames(2)
	check(app.save_as_box.visible, "Save as asks for an id")
	app.save_as_input.text = "meadow_copy"
	app.save_as_input.text_submitted.emit("meadow_copy")
	await frames(2)
	check(not app.save_as_box.visible, "the Save as box closes")
	check(FileAccess.file_exists(TMP + "meadow_copy.json"), "Save as wrote a second file")
	check(app.doc.id() == "meadow_copy", "the doc is now meadow_copy (%s)" % app.doc.id())
	var copy := MapDoc.open("meadow_copy", TMP)
	check(copy != null and copy.name() == "Meadow Edited", "the copy holds the same map")
	check(_snapshot_maps() == before, "data/maps/ is unchanged by Save and Save as")


# --- g ----------------------------------------------------------------------

func test_new() -> void:
	click_control(app.new_button)
	await frames(2)
	check(app.doc.id() == "new_map" and app.doc.name() == "New Map",
		"New is a blank map (%s, %s)" % [app.doc.id(), app.doc.name()])
	check(app.doc.biome() == "meadow", "a blank map is on the meadow biome")
	check(app.doc.caves().is_empty() and app.doc.data["water"].is_empty()
		and app.doc.data["obstacles"].is_empty(), "a blank map has nothing on it")
	check(view.doc == app.doc, "the view draws the new document")
	var bad := 0
	for y in MapDoc.H:
		for x in MapDoc.W:
			if view.model.terrain_at(Vector2i(x, y)) != "":
				bad += 1
	check(bad == 0, "the canvas is all ground (%d tiles are not)" % bad)
	check(view.terrain != null and view.terrain.biome ==
		str(MapCatalog.biome("meadow").get("ground", "")), "the canvas is meadow ground")
	check(view.terrain != null and view.terrain.chunk_count() > 0,
		"the canvas drew its ground (%d chunks)" % [view.terrain.chunk_count() if view.terrain else 0])
	check(app.doc.problems().size() == 1, "a blank map has one problem (%s)" % str(app.doc.problems()))
	check("problems: 1" in app.status.text, "the status line counts it (%s)" % app.status.text)


# --- h-n: stage 3, the helpers the edit checks drive the real nodes with -----

## Pan the canvas so tile `t` sits at window point `at` (176, 120): inside the
## 256 x 256 headless window and clear of the bar and the palette.
func aim(t: Vector2i, at := Vector2(176, 120)) -> void:
	view.set_origin(Vector2(t) * 16.0 + Vector2(8, 8) - at / view.zoom)


## The window point of tile `t` now.
func tile_point(t: Vector2i) -> Vector2:
	return (Vector2(t) * 16.0 + Vector2(8, 8) - view.origin) * view.zoom


## The real input path: press on tile `from`, drag to tile `to`, release.
func drag(from: Vector2i, to: Vector2i) -> void:
	var a := tile_point(from)
	motion(a)
	await frames(1)
	button(MOUSE_BUTTON_LEFT, a, true)
	var b := tile_point(to)
	motion(b)
	await frames(1)
	button(MOUSE_BUTTON_LEFT, b, false)
	await frames(2)


## Ctrl+<key> (and Shift when `shift`), pressed and released.
func ctrl_key(k: Key, shift := false) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.ctrl_pressed = true
		e.shift_pressed = shift
		e.pressed = pressed
		root.push_input(e)


## Tiles where the canvas grid and the document disagree (the game's rule: a
## tile that is in both a lake and the obstacles is rock).
func grid_bad() -> int:
	var bad := 0
	for y in MapDoc.H:
		for x in MapDoc.W:
			var t := Vector2i(x, y)
			var want := ""
			if app.doc.is_obstacle(t):
				want = "rock"
			elif app.doc.is_water(t):
				want = "water"
			if view.model.terrain_at(t) != want:
				bad += 1
	return bad


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(TMP)
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()


# --- h ----------------------------------------------------------------------

func test_tools() -> void:
	open_map("meadow")
	await frames(2)
	var ids := ["water", "rock", "erase", "cave", "object", "start"]
	for id in ids:
		var b = app.tool_buttons.get(id)
		check(b is Button, "the palette has a %s button" % id)
		if not b is Button:
			continue
		click_control(b)
		await frames(1)
		check(app.tool == id, "the %s button picks it (got %s)" % [id, app.tool])
		check(b.button_pressed, "the chosen tool is lit (%s)" % id)
		check(view.tool == id, "the canvas is told the tool (got %s)" % str(view.tool))
		check(not app.doc.dirty, "picking a tool edits nothing (%s)" % id)
	var lit := 0
	for k in app.tool_buttons:
		if app.tool_buttons[k].button_pressed:
			lit += 1
	check(lit == 1, "exactly one palette button is lit (%d)" % lit)
	var keys := {"water": KEY_W, "rock": KEY_R, "erase": KEY_E, "cave": KEY_C,
		"object": KEY_O, "start": KEY_S}
	for id in keys:
		key(keys[id])
		await frames(2)
		check(app.tool == id, "%s picks %s (got %s)" % [str(keys[id]), id, app.tool])
		check(app.tool_buttons[id].button_pressed, "its button is lit (%s)" % id)
		if id == "object":
			check("tool: object" in app.status.text,
				"the status line names the tool and type (%s)" % app.status.text)
		else:
			check("tool: %s" % id in app.status.text, "the status line shows the tool (%s)" % app.status.text)
	# Object types: the game's four, one lit, O cycles them, a button picks one.
	key(KEY_O)
	await frames(2)
	check(app.type_row.visible, "the object types show with Object")
	var types: Array = MapDoc.object_ids()
	var shown: Array = []
	for t in app.type_buttons:
		shown.append(t)
	check(shown == types, "the palette offers the game's four types (%s vs %s)" % [str(shown), str(types)])
	var first: String = app.object_type
	key(KEY_O)
	await frames(2)
	check(app.object_type != first, "pressing O again cycles the type (%s -> %s)" % [first, app.object_type])
	for t in types:
		click_control(app.type_buttons[t])
		await frames(1)
		check(app.object_type == t and view.object_type == t,
			"the %s button picks the %s (got %s)" % [t, t, app.object_type])
		check(app.type_buttons[t].button_pressed, "the %s type is lit" % t)
	key(KEY_W)
	await frames(2)
	check(not app.type_row.visible, "the object types hide with another tool")
	check("tool: water" in app.status.text, "the status line is back to the tool (%s)" % app.status.text)


# --- i ----------------------------------------------------------------------

func test_paint() -> void:
	open_map("meadow")
	key(KEY_1)
	key(KEY_W)
	await frames(2)
	check(is_equal_approx(view.zoom, 1.0), "1x to start with (%s)" % view.zoom)
	var terrain: Node = view.terrain
	# The preview, before the button comes up.
	aim(Vector2i(12, 10))
	await frames(1)
	var origin_before: Vector2 = view.origin
	motion(tile_point(Vector2i(12, 10)))
	button(MOUSE_BUTTON_LEFT, tile_point(Vector2i(12, 10)), true)
	motion(tile_point(Vector2i(14, 11)))
	await frames(1)
	check(view.dragging, "a left press starts a drag")
	check(view.drag_rect == Rect2i(12, 10, 3, 2), "the preview is the drag's rect (%s)" % str(view.drag_rect))
	check(view.drag_valid, "a clear rect previews as a plain paint")
	button(MOUSE_BUTTON_LEFT, tile_point(Vector2i(14, 11)), false)
	await frames(2)
	check(not view.dragging, "the release ends the drag")
	check(view.drag_rect.size == Vector2i.ZERO, "and clears the preview (%s)" % str(view.drag_rect))
	# Every tile of the rect is water, and its border is not.
	var dry := 0
	for y in range(10, 12):
		for x in range(12, 15):
			if not app.doc.is_water(Vector2i(x, y)):
				dry += 1
	check(dry == 0, "all 6 tiles of the drag are water (%d are not)" % dry)
	var wet := 0
	for t in [Vector2i(11, 10), Vector2i(15, 10), Vector2i(16, 11), Vector2i(12, 9),
			Vector2i(14, 9), Vector2i(12, 12), Vector2i(14, 12)]:
		if app.doc.is_water(t):
			wet += 1
	check(wet == 0, "the tiles touching the rect are land (%d are water)" % wet)
	var rects: Array = app.doc.data["water"]
	check(rects[rects.size() - 1] == [12, 10, 3, 2],
		"the document gained exactly that one rect (%s)" % str(rects[rects.size() - 1]))
	# The canvas caught up in place: same TerrainView node, same camera.
	check(view.terrain == terrain, "the TerrainView was not rebuilt")
	check(view.origin.is_equal_approx(origin_before), "the camera did not move (%s -> %s)" %
		[str(origin_before), str(view.origin)])
	check(is_equal_approx(view.zoom, 1.0), "and the zoom is still 1x")
	check(grid_bad() == 0, "the canvas grid equals the doc on every tile (%d wrong)" % grid_bad())

	# A rect over the cave at (22,5) previews as a warning, and is still allowed.
	aim(Vector2i(21, 5))
	await frames(1)
	var json_before: String = app.doc.to_json()
	motion(tile_point(Vector2i(21, 5)))
	button(MOUSE_BUTTON_LEFT, tile_point(Vector2i(21, 5)), true)
	motion(tile_point(Vector2i(24, 5)))
	await frames(1)
	check(view.drag_rect == Rect2i(21, 5, 4, 1), "the preview follows the drag (%s)" % str(view.drag_rect))
	check(not view.drag_valid, "a rect over a cave previews as a warning")
	button(MOUSE_BUTTON_LEFT, tile_point(Vector2i(24, 5)), false)
	await frames(2)
	check(app.doc.is_water(Vector2i(22, 5)), "a warned rect is painted anyway")
	check(app.doc.cave_at(Vector2i(22, 5)) >= 0, "the cave is still there, in the water")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == json_before, "Ctrl+Z takes the whole warned rect back")
	check(grid_bad() == 0, "and the canvas follows (%d wrong)" % grid_bad())

	# Rock: a line, then rock over the lake.
	key(KEY_R)
	await frames(1)
	aim(Vector2i(12, 14))
	await frames(1)
	var rocky: String = app.doc.to_json()
	await drag(Vector2i(12, 14), Vector2i(15, 14))
	check(app.doc.is_obstacle(Vector2i(12, 14)) and app.doc.is_obstacle(Vector2i(15, 14)),
		"a rock drag paints the whole line")
	var rocks: Array = app.doc.data["obstacles"]
	check(rocks[rocks.size() - 1] == [12, 14, 4, 1], "as one rect (%s)" % str(rocks[rocks.size() - 1]))
	check(app.doc.to_json() != rocky, "the document changed")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == rocky, "Ctrl+Z restores the exact document")
	ctrl_key(KEY_Y)
	await frames(2)
	check(app.doc.is_obstacle(Vector2i(13, 14)), "Ctrl+Y paints it again")
	check(grid_bad() == 0, "the canvas follows redo too (%d wrong)" % grid_bad())
	# Rock over the lake: the water there goes.
	aim(Vector2i(13, 10))
	await drag(Vector2i(13, 10), Vector2i(13, 10))
	check(app.doc.is_obstacle(Vector2i(13, 10)) and not app.doc.is_water(Vector2i(13, 10)),
		"rock over the lake clears the water there")
	check(app.doc.is_water(Vector2i(12, 10)) and app.doc.is_water(Vector2i(14, 11)),
		"the rest of the lake stays water")
	check(grid_bad() == 0, "the canvas shows rock there (%d wrong)" % grid_bad())

	# The same at 2x: the drag is measured in tiles, not in pixels.
	key(KEY_2)
	key(KEY_W)
	await frames(2)
	check(is_equal_approx(view.zoom, 2.0), "2x (%s)" % view.zoom)
	aim(Vector2i(20, 20))
	await frames(1)
	await drag(Vector2i(20, 20), Vector2i(21, 21))
	check(app.doc.is_water(Vector2i(20, 20)) and app.doc.is_water(Vector2i(21, 21)),
		"at 2x the drag paints its 2 x 2 tiles")
	var lakes: Array = app.doc.data["water"]
	check(lakes[lakes.size() - 1] == [20, 20, 2, 2], "as one 2 x 2 rect (%s)" % str(lakes[lakes.size() - 1]))
	check(grid_bad() == 0, "and the canvas matches (%d wrong)" % grid_bad())


# --- j ----------------------------------------------------------------------

func test_erase() -> void:
	open_map("meadow")
	key(KEY_1)
	await frames(1)
	# Something of each kind to erase: a lake, a rock line, an object, a cave.
	key(KEY_W)
	aim(Vector2i(12, 10))
	await drag(Vector2i(12, 10), Vector2i(14, 11))
	key(KEY_R)
	aim(Vector2i(12, 14))
	await drag(Vector2i(12, 14), Vector2i(16, 14))
	key(KEY_O)
	await frames(1)
	aim(Vector2i(20, 10))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(20, 10)))
	await frames(2)
	check(app.doc.object_at(Vector2i(20, 10)) >= 0, "an object is on the map to erase")
	key(KEY_E)
	await frames(1)
	# Water, with Ctrl+Z / Ctrl+Y around it.
	var before: String = app.doc.to_json()
	aim(Vector2i(12, 10))
	await drag(Vector2i(12, 10), Vector2i(13, 10))
	check(not app.doc.is_water(Vector2i(12, 10)) and not app.doc.is_water(Vector2i(13, 10)),
		"Erase takes the water in the rect")
	check(app.doc.is_water(Vector2i(14, 11)), "the lake outside the rect stays")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "Ctrl+Z brings the water back exactly")
	ctrl_key(KEY_Y)
	await frames(2)
	check(not app.doc.is_water(Vector2i(12, 10)), "Ctrl+Y erases it again")
	# Rock.
	aim(Vector2i(12, 14))
	await drag(Vector2i(12, 14), Vector2i(14, 14))
	check(not app.doc.is_obstacle(Vector2i(12, 14)) and not app.doc.is_obstacle(Vector2i(14, 14)),
		"Erase takes the rock line")
	check(app.doc.is_obstacle(Vector2i(15, 14)), "the rock outside the rect stays")
	# An object.
	aim(Vector2i(20, 10))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(20, 10)))
	await frames(2)
	check(app.doc.object_at(Vector2i(20, 10)) == -1, "a click erases the object's tile")
	# A cave (meadow's 'pit' at 38,4).
	var caves_before: int = app.doc.caves().size()
	aim(Vector2i(38, 4))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(38, 4)))
	await frames(2)
	check(app.doc.cave_at(Vector2i(38, 4)) == -1, "a click on a cave erases it")
	check(app.doc.caves().size() == caves_before - 1, "one cave fewer (%d -> %d)" %
		[caves_before, app.doc.caves().size()])
	check(grid_bad() == 0, "the canvas matches the doc after the erases (%d wrong)" % grid_bad())
	# A drag that leaves the map is clipped, never refused.
	key(KEY_W)
	await frames(1)
	aim(Vector2i(45, 30), Vector2(200, 150))
	await frames(1)
	await drag(Vector2i(45, 30), Vector2i(60, 31))
	var wide: Array = app.doc.data["water"]
	check(wide[wide.size() - 1] == [45, 30, 3, 2],
		"a drag off the right edge is clipped to the map (%s)" % str(wide[wide.size() - 1]))
	check(app.doc.is_water(Vector2i(47, 31)), "the edge tiles are painted")
	check(grid_bad() == 0, "and the canvas matches (%d wrong)" % grid_bad())


# --- k ----------------------------------------------------------------------

func test_place() -> void:
	open_map("meadow")
	key(KEY_1)
	await frames(1)
	# Cave.
	key(KEY_C)
	await frames(2)
	var markers_before: int = view.markers.redraws
	aim(Vector2i(12, 25))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(12, 25)))
	await frames(2)
	check(app.doc.cave_at(Vector2i(12, 25)) >= 0, "a click with Cave drops a cave there")
	check(app.doc.caves().size() == 4, "meadow has a fourth cave (%d)" % app.doc.caves().size())
	check(view.markers.redraws > markers_before, "the marker layer was drawn again")
	check(grid_bad() == 0, "the canvas matches (%d wrong)" % grid_bad())
	# Object: each of the game's four types onto its own tile.
	key(KEY_O)
	await frames(2)
	var types: Array = MapDoc.object_ids()
	var at := [Vector2i(12, 22), Vector2i(13, 22), Vector2i(14, 22), Vector2i(15, 22)]
	for i in types.size():
		click_control(app.type_buttons[types[i]])
		await frames(1)
		aim(at[i])
		click(MOUSE_BUTTON_LEFT, tile_point(at[i]))
		await frames(2)
		var j: int = app.doc.object_at(at[i])
		check(j >= 0, "a click with Object drops one on its tile (%s)" % str(at[i]))
		check(j >= 0 and str(app.doc.objects()[j]["type"]) == str(types[i]),
			"it is a %s" % str(types[i]))
	check(app.doc.objects().size() == 4, "four objects on the map (%d)" % app.doc.objects().size())
	check(grid_bad() == 0, "the canvas matches (%d wrong)" % grid_bad())
	# Start: the Keep moves and the canvas draws it there.
	key(KEY_S)
	await frames(2)
	aim(Vector2i(20, 40))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(20, 40)))
	await frames(2)
	check(app.doc.start_tile() == Vector2i(20, 40),
		"a click with Start moves the Keep (%s)" % str(app.doc.start_tile()))
	check(view.doc.start_tile() == Vector2i(20, 40), "the canvas draws the Keep there")
	check(app.doc.problems().is_empty(), "and the map is still fine (%s)" % str(app.doc.problems()))


# --- l ----------------------------------------------------------------------

func test_refusals() -> void:
	open_map("meadow")
	key(KEY_1)
	await frames(1)
	# A one-tile lake to refuse things on.
	key(KEY_W)
	aim(Vector2i(12, 10))
	await drag(Vector2i(12, 10), Vector2i(12, 10))
	var water_json: String = app.doc.to_json()
	var can: bool = app.doc.can_undo()
	# A cave cannot stand in water.
	key(KEY_C)
	await frames(2)
	aim(Vector2i(12, 10))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(12, 10)))
	await frames(2)
	check(app.doc.cave_at(Vector2i(12, 10)) == -1, "a cave cannot go in the water")
	check(app.doc.to_json() == water_json, "the refused click changed nothing")
	check(app.doc.can_undo() == can, "and opened no undo step")
	check("a cave needs land" in app.status.text, "the status line says why (%s)" % app.status.text)
	# Neither can an object.
	key(KEY_O)
	await frames(2)
	aim(Vector2i(12, 10))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(12, 10)))
	await frames(2)
	check(app.doc.object_at(Vector2i(12, 10)) == -1, "an object cannot go in the water")
	check(app.doc.to_json() == water_json, "that changed nothing either")
	check(app.doc.can_undo() == can, "and opened no undo step")
	check("an object needs land" in app.status.text, "the status line says why (%s)" % app.status.text)
	# Nor the Keep.
	key(KEY_S)
	await frames(2)
	aim(Vector2i(12, 10))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(12, 10)))
	await frames(2)
	check(app.doc.start_tile() == Vector2i(24, 40), "the Keep stays where it was (%s)" % str(app.doc.start_tile()))
	check(app.doc.to_json() == water_json, "the refused Keep changed nothing")
	check(app.doc.can_undo() == can, "and opened no undo step")
	check("the Keep needs land" in app.status.text, "the status line says why (%s)" % app.status.text)
	# A tile that already has a cave takes no second one.
	key(KEY_C)
	await frames(2)
	aim(Vector2i(22, 5))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(22, 5)))
	await frames(2)
	check(app.doc.cave_at(Vector2i(22, 5)) >= 0, "meadow's 'den' is still on 22,5")
	check(app.doc.caves().size() == 3, "and there is no second cave there (%d)" % app.doc.caves().size())
	check("already has a cave" in app.status.text, "the status line says so (%s)" % app.status.text)
	check(app.doc.can_undo() == can, "the refused cave opened no undo step")
	# And a refused placement keeps Ctrl+Z on the last real edit.
	ctrl_key(KEY_Z)
	await frames(2)
	check(not app.doc.is_water(Vector2i(12, 10)), "Ctrl+Z still takes back the lake")
	ctrl_key(KEY_Z, true)
	await frames(2)
	check(app.doc.is_water(Vector2i(12, 10)), "Ctrl+Shift+Z is redo too")


# --- m ----------------------------------------------------------------------

func test_overlap() -> void:
	# A file with one tile in both a lake and the obstacles: the game's load_map
	# writes the water first and then the rock, so that tile is rock.
	var text := '{"id":"overlap","name":"Overlap","biome":"meadow",' \
		+ '"start_camera_tile":[20,30],"water":[[3,3,2,2]],"obstacles":[[3,3,2,2]],' \
		+ '"caves":[{"id":"one","name":"One","tile":[10,30],"waves":[3],"spawn_radius":3,' \
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"hollow"}],"objects":[]}'
	_write(TMP + "overlap.json", text)
	check(app.open_map("overlap", TMP), "the app opens a map from another folder")
	await frames(2)
	check(app.doc.id() == "overlap", "it is the overlap map (%s)" % app.doc.id())
	check(app.doc.is_water(Vector2i(3, 3)) and app.doc.is_obstacle(Vector2i(3, 3)),
		"tile 3,3 is in both in the document")
	check(view.model.terrain_at(Vector2i(3, 3)) == "rock",
		"the canvas shows rock there, as the game does (%s)" % view.model.terrain_at(Vector2i(3, 3)))
	check(grid_bad() == 0, "every tile matches the doc, rock winning (%d wrong)" % grid_bad())
	# refresh() keeps that rule: an edit elsewhere leaves the overlap tile rock.
	key(KEY_W)
	key(KEY_1)
	await frames(2)
	aim(Vector2i(12, 12))
	await drag(Vector2i(12, 12), Vector2i(13, 12))
	check(app.doc.is_water(Vector2i(12, 12)), "the edit landed")
	check(view.model.terrain_at(Vector2i(3, 3)) == "rock",
		"refresh keeps rock on the overlap (%s)" % view.model.terrain_at(Vector2i(3, 3)))
	check(grid_bad() == 0, "and the whole grid still matches (%d wrong)" % grid_bad())


# --- n ----------------------------------------------------------------------

func test_problems() -> void:
	open_map("meadow")
	key(KEY_1)
	await frames(2)
	check(app.doc.problems().is_empty(), "meadow has no problems (%s)" % str(app.doc.problems()))
	check("problems: 0" in app.status.text, "the status line says 0 (%s)" % app.status.text)
	var s: Vector2i = app.doc.start_tile()
	key(KEY_W)
	await frames(1)
	aim(s)
	await frames(1)
	await drag(s, s)
	check(app.doc.problems().size() == 1, "a lake on the Keep is one problem (%s)" % str(app.doc.problems()))
	check("problems: 1" in app.status.text, "the status line counts it (%s)" % app.status.text)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.problems().is_empty(), "undo clears the problem (%s)" % str(app.doc.problems()))
	check("problems: 0" in app.status.text, "and the status line follows (%s)" % app.status.text)
