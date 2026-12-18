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
	# The inspector sits on the right, 300 px wide: in the headless 256 x 256
	# window it covers the canvas, so the stage 2 / 3 checks that click the
	# canvas run with it hidden (the inspector part shows it again).
	var panel = app.get("panel")
	if panel != null:
		panel.visible = false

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

	print("--- o. the inspector: the map's fields ---")
	await test_inspector_map()

	print("--- p. the inspector: the caves ---")
	await test_inspector_caves()

	print("--- q. the inspector: the objects ---")
	await test_inspector_objects()

	print("--- r. the inspector: the problems list ---")
	await test_inspector_problems()

	print("--- s. the inspector: the keys and the clicks it keeps ---")
	await test_inspector_input()

	print("--- t. ship: Play and Add to New game list ---")
	await test_ship()

	print("--- u. the window layout at three sizes ---")
	await test_layout()

	print("--- v. saving over a shipped map asks once ---")
	await test_prompts()

	print("--- w. New and Open on a dirty document ---")
	await test_discard()

	print("--- x. the shortcuts ---")
	await test_shortcuts()

	print("--- y. the minimap ---")
	await test_minimap()

	print("--- z. long problems wrap ---")
	await test_wrapped()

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


## Open map `id` through the Open menu, as a click would. A dirty document makes
## Open ask "Discard unsaved changes?" (stage 6): the fixtures answer OK, as the
## person does; the prompt itself is test_discard's.
func open_map(id: String) -> void:
	var popup: PopupMenu = app.open_menu.get_popup()
	var at := -1
	for i in popup.item_count:
		if popup.get_item_text(i) == id:
			at = i
	check(at >= 0, "the Open menu has %s" % id)
	if at >= 0:
		popup.id_pressed.emit(popup.get_item_id(at))
		confirm_discard()


## Answer the discard prompt OK when it is up.
func confirm_discard() -> void:
	if app.prompt_pending() == "discard":
		app.ask.get_ok_button().pressed.emit()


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
	# Stage 6: meadow is a shipped map, so the first Save asks before it writes.
	check(app.prompt_pending() == "overwrite",
		"Save on the shipped meadow asks first (%s)" % app.prompt_pending())
	app.ask.get_ok_button().pressed.emit()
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
	check(app.selected_cave_id() == "den",
		"the Cave tool selects the cave that is already there (%s)" % app.selected_cave_id())
	check(app.doc.can_undo() == can, "the click on it opened no undo step")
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


# --- o-s: stage 4, the inspector ---------------------------------------------
#
# The panel hangs on the bar's CanvasLayer on the right. In the headless window
# (256 x 256) a 300 px panel covers the canvas, so the checks that click the
# canvas hide it for the click (`panel_shown(false)`) and show it again after;
# the panel's own fields are driven through their API (set `text` + emit
# `text_submitted`, set a SpinBox `value`, `select()` + emit `item_selected`,
# `pressed.emit()` for its buttons, whose rows sit below the 256-px window).

## Show or hide the inspector for the next clicks on the canvas.
func panel_shown(on: bool) -> void:
	var p = app.get("panel")
	if p != null:
		p.visible = on
	await frames(1)


## How many undo steps the document holds (undo all of them, then redo back).
func depth() -> int:
	var n := 0
	while app.doc.undo():
		n += 1
	while app.doc.redo():
		pass
	view.refresh()
	if app.panel != null:
		app.panel.refresh()
	app.refresh_status()
	return n


## A printable keypress as a keyboard sends it, character included, so a
## focused LineEdit takes it and the editor never sees it.
func typed_key(ch: String) -> void:
	for pressed in [true, false]:
		var e := InputEventKey.new()
		e.keycode = OS.find_keycode_from_string(ch.to_upper())
		e.unicode = ch.unicode_at(0)
		e.pressed = pressed
		root.push_input(e)


## Commit `text` into a LineEdit the way Enter does.
func commit_line(le: LineEdit, text: String) -> void:
	le.text = text
	le.text_submitted.emit(text)
	await frames(2)


## "3, 4, 5" for a cave's waves.
func waves_text_of(c: Dictionary) -> String:
	var out: Array = []
	for w in c.get("waves", []):
		out.append(str(int(w)))
	return ", ".join(out)


func _parse(text: String) -> Dictionary:
	var d = JSON.parse_string(text)
	return d if d is Dictionary else {}


## Does `after` differ from `before` in exactly the top-level `key`?
func only_changed(before: String, after: String, key: String) -> bool:
	var a := _parse(before)
	var b := _parse(after)
	if not b.has(key) or a == b:
		return false
	a[key] = b[key]
	return a == b


## Does `after` differ from `before` in exactly cave `i`'s `key`?
func cave_only_changed(before: String, after: String, i: int, key: String) -> bool:
	var a := _parse(before)
	var b := _parse(after)
	if a == b:
		return false
	var ca: Array = a.get("caves", [])
	var cb: Array = b.get("caves", [])
	if i < 0 or i >= ca.size() or i >= cb.size() or not (cb[i] is Dictionary) or not cb[i].has(key):
		return false
	ca[i][key] = cb[i][key]
	return a == b


func _biome_index(id: String) -> int:
	return MapDoc.biome_ids().find(id)


# --- o ----------------------------------------------------------------------

func test_inspector_map() -> void:
	var p = app.get("panel")
	if p == null or not (p is PanelContainer):
		check(false, "the window has an inspector panel (is it a PanelContainer?)")
		return
	await panel_shown(true)
	check(app.bar.is_ancestor_of(p), "the panel is on the bar's CanvasLayer")
	check(p.size.x >= 280.0 and p.size.x <= 320.0,
		"the panel is 280-320 px wide (%d)" % int(p.size.x))
	check(app.WINDOW_SIZE.x <= 1280, "the window stays at most 1280 px wide (%d)" % app.WINDOW_SIZE.x)
	var room: float = app.WINDOW_SIZE.x - (app.palette.size.x + 12.0) - (p.size.x + 12.0)
	check(room >= float(MapDoc.W * 16),
		"at 1x the whole 48-tile map fits between the palette and the panel (%d px)" % int(room))

	open_map("meadow")
	await frames(2)
	check(p.id_input.text == "meadow", "opening meadow fills the id (%s)" % p.id_input.text)
	check(p.name_input.text == "Green Meadow", "and the name (%s)" % p.name_input.text)
	var bi := _biome_index("meadow")
	check(bi >= 0 and p.biome_option.selected == bi,
		"and the biome (%s)" % p.biome_option.get_item_text(p.biome_option.selected))
	check(p.biome_option.item_count == MapDoc.biome_ids().size(),
		"the biome list holds the game's %d biomes (%d)" % [MapDoc.biome_ids().size(), p.biome_option.item_count])
	check(p.info_input.text == str(app.doc.data.get("info", "")),
		"and the info (%s)" % p.info_input.text)
	check(p.cave_list.item_count == 3, "it lists meadow's 3 caves (%d)" % p.cave_list.item_count)
	check(p.cave_list.get_item_text(0) == "hollow  6,4",
		"each cave row is its id and tile (%s)" % p.cave_list.get_item_text(0))
	check(p.object_list.item_count == 0, "and meadow's no objects (%d)" % p.object_list.item_count)
	check(not p.cave_box.visible, "no cave is selected until one is")
	check(p.no_problems.visible and not p.problem_list.visible,
		"with no problems the panel says 'No problems'")

	# Each map field commits, through set_field.
	var before: String = app.doc.to_json()
	await commit_line(p.name_input, "Meadow Renamed")
	check(app.doc.name() == "Meadow Renamed", "the name field commits (%s)" % app.doc.name())
	check(only_changed(before, app.doc.to_json(), "name"), "and changes exactly the name")
	check(p.name_input.text == "Meadow Renamed", "the field shows it")
	before = app.doc.to_json()
	await commit_line(p.info_input, "Edited by the suite")
	check(str(app.doc.data.get("info", "")) == "Edited by the suite", "the info field commits")
	check(only_changed(before, app.doc.to_json(), "info"), "and changes exactly the info")
	before = app.doc.to_json()
	await commit_line(p.id_input, "Meadow Renamed!")
	check(app.doc.id() == "meadow_renamed", "the id field commits and is slugged (%s)" % app.doc.id())
	check(only_changed(before, app.doc.to_json(), "id"), "and changes exactly the id")
	check(p.id_input.text == "meadow_renamed", "the field shows the slug (%s)" % p.id_input.text)

	# A same-value commit opens no undo step.
	var d0 := depth()
	await commit_line(p.name_input, "Meadow Renamed")
	await commit_line(p.id_input, "meadow_renamed")
	await commit_line(p.id_input, "Meadow Renamed")
	var d1 := depth()
	check(d1 == d0, "committing the value the map already has opens no undo step (%d -> %d)" % [d0, d1])

	# A refused id changes nothing, puts the old value back and says why.
	before = app.doc.to_json()
	d0 = depth()
	await commit_line(p.id_input, "!!!")
	check(app.doc.id() == "meadow_renamed", "a refused id changes nothing (%s)" % app.doc.id())
	check(p.id_input.text == "meadow_renamed", "the field shows the old id again (%s)" % p.id_input.text)
	d1 = depth()
	check(app.doc.to_json() == before and d1 == d0,
		"and opens no undo step (%d -> %d)" % [d0, d1])
	check("letter or number" in app.status.text, "the status line says why (%s)" % app.status.text)

	# A biome change redraws the ground in the new biome and leaves the camera.
	open_map("meadow")
	key(KEY_1)
	await frames(2)
	var origin_before: Vector2 = view.origin
	var zoom_before: float = view.zoom
	var tundra_ground := str(MapCatalog.biome("tundra").get("ground", ""))
	var meadow_ground := str(MapCatalog.biome("meadow").get("ground", ""))
	var ti := _biome_index("tundra")
	p.biome_option.select(ti)
	p.biome_option.item_selected.emit(ti)
	await frames(2)
	check(app.doc.biome() == "tundra", "the biome option changes the biome (%s)" % app.doc.biome())
	check(view.terrain != null and view.terrain.biome == tundra_ground,
		"the ground is redrawn in the tundra's art ('%s', got '%s')" %
		[tundra_ground, str(view.terrain.biome) if view.terrain != null else "no terrain"])
	check(view.origin.is_equal_approx(origin_before),
		"the camera did not move (%s -> %s)" % [str(origin_before), str(view.origin)])
	check(is_equal_approx(view.zoom, zoom_before), "and the zoom is unchanged (%s)" % view.zoom)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.biome() == "meadow", "Ctrl+Z takes the biome back (%s)" % app.doc.biome())
	check(view.terrain != null and view.terrain.biome == meadow_ground,
		"and the ground is meadow art again (%s)" %
		[str(view.terrain.biome) if view.terrain != null else "no terrain"])
	ctrl_key(KEY_Y)
	await frames(2)
	check(app.doc.biome() == "tundra", "Ctrl+Y sets it again (%s)" % app.doc.biome())
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.biome() == "meadow", "and back to meadow (%s)" % app.doc.biome())
	check(view.terrain != null and view.terrain.biome == meadow_ground, "with meadow art")


# --- p ----------------------------------------------------------------------

func test_inspector_caves() -> void:
	var p = app.get("panel")
	if p == null:
		check(false, "the window has an inspector panel (test_inspector_caves)")
		return
	open_map("meadow")
	key(KEY_1)
	await frames(2)
	for i in app.doc.caves().size():
		p.cave_list.select(i)
		p.cave_list.item_selected.emit(i)
		await frames(1)
		var c: Dictionary = app.doc.caves()[i]
		var label := "cave %d (%s)" % [i, str(c.get("id", ""))]
		check(app.cave_index() == i, "%s: the list selects it (%d)" % [label, app.cave_index()])
		check(p.cave_list.get_item_text(i) == "%s  %d,%d" %
			[str(c.get("id", "")), int(c.get("tile", [0, 0])[0]), int(c.get("tile", [0, 0])[1])],
			"%s: its row is its id and tile" % label)
		check(p.cave_box.visible, "%s: its fields show" % label)
		check(p.cave_id_input.text == str(c.get("id", "")), "%s: the id (%s)" % [label, p.cave_id_input.text])
		check(p.cave_name_input.text == str(c.get("name", "")), "%s: the name (%s)" % [label, p.cave_name_input.text])
		check(p.waves_input.text == waves_text_of(c), "%s: the waves (%s vs %s)" %
			[label, p.waves_input.text, waves_text_of(c)])
		check(int(p.spawn_spin.value) == int(c.get("spawn_radius", 0)),
			"%s: spawn_radius (%d)" % [label, int(p.spawn_spin.value)])
		check(int(p.leash_spin.value) == int(c.get("leash_radius", 0)),
			"%s: leash_radius (%d)" % [label, int(p.leash_spin.value)])
		var rw: Dictionary = c.get("reward", {})
		for r in MapDoc.REWARDS:
			check(int(p.reward_spins[str(r)].value) == int(rw.get(str(r), 0)),
				"%s: the %s reward (%d vs %d)" % [label, str(r), int(p.reward_spins[str(r)].value), int(rw.get(str(r), 0))])
		check(p.dungeon_option.item_count == MapDoc.dungeon_ids().size(),
			"%s: the dungeon list holds the game's %d layouts (%d)" %
			[label, MapDoc.dungeon_ids().size(), p.dungeon_option.item_count])
		check(p.dungeon_option.selected >= 0 and p.dungeon_option.get_item_text(p.dungeon_option.selected) == str(c.get("dungeon", "")),
			"%s: the dungeon (%s)" % [label, p.dungeon_option.get_item_text(p.dungeon_option.selected)])
		check(p.dungeon_name_input.text == str(c.get("dungeon_name", "")),
			"%s: the dungeon name (%s)" % [label, p.dungeon_name_input.text])
		check(view.selected_cave_id == str(c.get("id", "")),
			"%s: the canvas outlines it (%s)" % [label, view.selected_cave_id])

	# meadow's 'den': waves [3, 4, 5], radii 3 / 7, stone 40 gold 30 food 20.
	var i := 1
	p.cave_list.select(i)
	p.cave_list.item_selected.emit(i)
	await frames(1)
	check(str(app.doc.caves()[i].get("id", "")) == "den", "cave 1 is den")
	var before: String = app.doc.to_json()
	await commit_line(p.waves_input, "5, 6, 7")
	check(app.doc.caves()[i]["waves"] == [5, 6, 7], "the waves commit (%s)" % str(app.doc.caves()[i]["waves"]))
	check(cave_only_changed(before, app.doc.to_json(), i, "waves"), "and change exactly that cave's waves")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "Ctrl+Z with the canvas focused restores the exact document")
	check(p.waves_input.text == "3, 4, 5", "and the waves field shows the old waves (%s)" % p.waves_input.text)
	ctrl_key(KEY_Y)
	await frames(2)
	check(app.doc.caves()[i]["waves"] == [5, 6, 7], "Ctrl+Y redoes it")
	check(p.waves_input.text == "5, 6, 7", "and the field follows (%s)" % p.waves_input.text)

	# Waves that are not whole numbers of at least 1 are refused.
	var d0 := depth()
	for bad in ["0", "abc", "", "3, x", "3,, 4"]:
		await commit_line(p.waves_input, bad)
		check(app.doc.caves()[i]["waves"] == [5, 6, 7],
			"waves '%s' are refused (%s)" % [bad, str(app.doc.caves()[i]["waves"])])
		check(p.waves_input.text == "5, 6, 7", "waves '%s': the field shows the old waves (%s)" % [bad, p.waves_input.text])
		check("waves" in app.status.text, "waves '%s': the status line says why (%s)" % [bad, app.status.text])
	var d1 := depth()
	check(d1 == d0, "the refused waves opened no undo step (%d -> %d)" % [d0, d1])

	# Both radii: one key, one step, the field follows an undo.
	for key_name in ["spawn_radius", "leash_radius"]:
		before = app.doc.to_json()
		var spin: SpinBox = p.spawn_spin if key_name == "spawn_radius" else p.leash_spin
		spin.value = 5
		await frames(2)
		check(int(app.doc.caves()[i][key_name]) == 5,
			"the %s SpinBox commits (%d)" % [key_name, int(app.doc.caves()[i][key_name])])
		check(cave_only_changed(before, app.doc.to_json(), i, key_name), "and changes exactly that key")
		ctrl_key(KEY_Z)
		await frames(2)
		check(app.doc.to_json() == before, "Ctrl+Z restores the exact document (%s)" % key_name)
		check(int(spin.value) == int(app.doc.caves()[i][key_name]),
			"the SpinBox shows the old value again (%d vs %d)" % [int(spin.value), int(app.doc.caves()[i][key_name])])
		ctrl_key(KEY_Y)
		await frames(2)
		check(int(app.doc.caves()[i][key_name]) == 5, "Ctrl+Y redoes it (%s)" % key_name)

	# Each reward.
	for r in MapDoc.REWARDS:
		before = app.doc.to_json()
		var sb: SpinBox = p.reward_spins[str(r)]
		sb.value = 12
		await frames(2)
		check(int(app.doc.caves()[i]["reward"].get(str(r), -1)) == 12,
			"the %s reward SpinBox commits (%s)" % [str(r), str(app.doc.caves()[i]["reward"])])
		check(cave_only_changed(before, app.doc.to_json(), i, "reward"),
			"and changes only that cave's reward (%s)" % str(r))
		ctrl_key(KEY_Z)
		await frames(2)
		check(app.doc.to_json() == before, "Ctrl+Z restores it exactly (%s)" % str(r))
		check(int(sb.value) == int(app.doc.caves()[i]["reward"].get(str(r), 0)),
			"the SpinBox shows the old %s reward (%d)" % [str(r), int(sb.value)])
		ctrl_key(KEY_Y)
		await frames(2)
		check(int(app.doc.caves()[i]["reward"].get(str(r), -1)) == 12, "Ctrl+Y redoes the %s reward" % str(r))

	# The dungeon name, then the dungeon (a cave with a name keeps it).
	before = app.doc.to_json()
	await commit_line(p.dungeon_name_input, "Meadow Vault")
	check(str(app.doc.caves()[i].get("dungeon_name", "")) == "Meadow Vault", "the dungeon name commits")
	check(cave_only_changed(before, app.doc.to_json(), i, "dungeon_name"), "and changes exactly that key")
	before = app.doc.to_json()
	var di := MapDoc.dungeon_ids().find("pit")
	p.dungeon_option.select(di)
	p.dungeon_option.item_selected.emit(di)
	await frames(2)
	check(str(app.doc.caves()[i].get("dungeon", "")) == "pit",
		"the dungeon option commits (%s)" % str(app.doc.caves()[i].get("dungeon", "")))
	check(cave_only_changed(before, app.doc.to_json(), i, "dungeon"), "and changes exactly the dungeon")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "Ctrl+Z restores the exact document (dungeon)")
	check(p.dungeon_option.selected >= 0 and p.dungeon_option.get_item_text(p.dungeon_option.selected) == "den",
		"the dungeon option shows the old dungeon (%s)" % p.dungeon_option.get_item_text(p.dungeon_option.selected))
	ctrl_key(KEY_Y)
	await frames(2)
	check(str(app.doc.caves()[i].get("dungeon", "")) == "pit", "Ctrl+Y redoes the dungeon")

	# The cave's id and name.
	before = app.doc.to_json()
	await commit_line(p.cave_id_input, "Den Two")
	check(str(app.doc.caves()[i].get("id", "")) == "den_two",
		"the cave id commits and is slugged (%s)" % str(app.doc.caves()[i].get("id", "")))
	check(cave_only_changed(before, app.doc.to_json(), i, "id"), "and changes exactly the id")
	check(p.cave_id_input.text == "den_two", "the field shows the slug (%s)" % p.cave_id_input.text)
	check(app.selected_cave_id() == "den_two",
		"the selection follows the new id (%s)" % app.selected_cave_id())
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "Ctrl+Z restores the exact document (the cave id)")
	check(str(app.doc.caves()[i].get("id", "")) == "den", "the old id is back (%s)" % str(app.doc.caves()[i].get("id", "")))
	check(p.cave_list.get_item_text(i) == "den  22,5",
		"and the cave list follows (%s)" % p.cave_list.get_item_text(i))
	check(app.selected_cave_id() == "", "the pick went with the id it held (%s)" % app.selected_cave_id())
	app.select_cave(i)               # pick it again to see the field
	await frames(1)
	check(p.cave_id_input.text == "den", "the field shows the old id again (%s)" % p.cave_id_input.text)
	ctrl_key(KEY_Y)
	await frames(2)
	check(str(app.doc.caves()[i].get("id", "")) == "den_two", "Ctrl+Y redoes it (%s)" % str(app.doc.caves()[i].get("id", "")))
	check(app.selected_cave_id() == "", "and the pick stays cleared with the id it held (%s)" % app.selected_cave_id())
	app.select_cave(i)               # pick it again by its new id for the name
	await frames(1)
	check(app.selected_cave_id() == "den_two", "the cave can be picked again (%s)" % app.selected_cave_id())
	before = app.doc.to_json()
	await commit_line(p.cave_name_input, "Rootdeep Den II")
	check(str(app.doc.caves()[i].get("name", "")) == "Rootdeep Den II", "the cave name commits")
	check(cave_only_changed(before, app.doc.to_json(), i, "name"), "and changes exactly the name")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "Ctrl+Z restores the exact document (the cave name)")
	check(p.cave_name_input.text == "Rootdeep Den",
		"the name field shows the old name (%s)" % p.cave_name_input.text)
	ctrl_key(KEY_Y)
	await frames(2)
	check(str(app.doc.caves()[i].get("name", "")) == "Rootdeep Den II", "Ctrl+Y redoes the name")

	# A cave id another cave has is refused.
	var other := str(app.doc.caves()[0].get("id", ""))
	before = app.doc.to_json()
	d0 = depth()
	await commit_line(p.cave_id_input, other)
	check(str(app.doc.caves()[i].get("id", "")) == "den_two",
		"an id another cave has is refused (%s)" % str(app.doc.caves()[i].get("id", "")))
	check(p.cave_id_input.text == "den_two", "the field shows the old id again (%s)" % p.cave_id_input.text)
	d1 = depth()
	check(d1 == d0 and app.doc.to_json() == before, "and opened no undo step (%d -> %d)" % [d0, d1])
	check("already has the id" in app.status.text, "the status line says so (%s)" % app.status.text)

	# Delete cave: one undo step, and the selection goes with the cave.
	app.select_cave(2)
	await frames(2)
	before = app.doc.to_json()
	d0 = depth()
	p.delete_button.pressed.emit()
	await frames(2)
	check(app.doc.caves().size() == 2, "Delete cave removes it (%d)" % app.doc.caves().size())
	d1 = depth()
	check(d1 == d0 + 1, "as exactly one undo step (%d -> %d)" % [d0, d1])
	check(app.selected_cave_id() == "", "the selection clears with it (%s)" % app.selected_cave_id())
	check(not p.cave_box.visible and p.cave_id_input.text == "", "and the fields go, with no stale numbers")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "one Ctrl+Z puts the cave back, exactly")
	check(p.cave_list.item_count == 3, "and the list is whole again (%d)" % p.cave_list.item_count)

	# The Cave tool selects the cave under the click; a new cave is selected.
	await panel_shown(false)
	open_map("meadow")
	key(KEY_1)
	key(KEY_C)
	await frames(2)
	aim(Vector2i(22, 5))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(22, 5)))
	await frames(2)
	await panel_shown(true)
	check(app.selected_cave_id() == "den",
		"the Cave tool selects the cave it clicked (%s)" % app.selected_cave_id())
	check(app.doc.caves().size() == 3, "and puts nothing on top of it (%d)" % app.doc.caves().size())
	check(p.cave_box.visible and p.cave_id_input.text == "den",
		"its numbers are in the panel (%s)" % p.cave_id_input.text)
	await panel_shown(false)
	check(not app.doc.is_solid(Vector2i(10, 52)) and app.doc.cave_at(Vector2i(10, 52)) < 0,
		"the free tile is free")
	aim(Vector2i(10, 52))
	click(MOUSE_BUTTON_LEFT, tile_point(Vector2i(10, 52)))
	await frames(2)
	await panel_shown(true)
	check(app.doc.caves().size() == 4, "a click with Cave drops a cave (%d)" % app.doc.caves().size())
	var new_id := str(app.doc.caves()[3].get("id", ""))
	check(new_id != "" and app.selected_cave_id() == new_id,
		"the new cave becomes the selected one (%s vs %s)" % [app.selected_cave_id(), new_id])
	check(p.cave_box.visible and p.cave_id_input.text == new_id,
		"and its numbers show (%s)" % p.cave_id_input.text)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.caves().size() == 3, "Ctrl+Z takes the new cave back")
	check(app.selected_cave_id() == "", "and the selection clears (%s)" % app.selected_cave_id())
	check(not p.cave_box.visible and p.cave_id_input.text == "", "with no stale fields")


# --- q ----------------------------------------------------------------------

func test_inspector_objects() -> void:
	var p = app.get("panel")
	if p == null:
		check(false, "the window has an inspector panel (test_inspector_objects)")
		return
	open_map("glacier_teeth")
	key(KEY_1)
	await frames(2)
	check(p.object_list.item_count == 3, "glacier's 3 objects are listed (%d)" % p.object_list.item_count)
	check(p.object_list.get_item_text(0) == "rock 30,14",
		"each line is its type and tile (%s)" % p.object_list.get_item_text(0))
	var t0 := Vector2i(30, 14)
	p.object_list.select(0)
	p.object_list.item_selected.emit(0)
	await frames(2)
	check(app.object_tile == t0, "the line selects that object (%s)" % str(app.object_tile))
	check(view.selected_object_tile == t0, "the canvas outlines it (%s)" % str(view.selected_object_tile))
	var canvas: Vector2 = view.get_viewport_rect().size
	check(view.screen_to_tile(canvas / 2.0) == t0,
		"and the view moves to it (%s vs %s)" % [str(view.screen_to_tile(canvas / 2.0)), str(t0)])
	var before: String = app.doc.to_json()
	var d0 := depth()
	p.remove_object_button.pressed.emit()
	await frames(2)
	check(app.doc.object_at(t0) < 0, "Remove takes the object off the map")
	check(app.doc.objects().size() == 2, "one fewer (%d)" % app.doc.objects().size())
	var d1 := depth()
	check(d1 == d0 + 1, "as exactly one undo step (%d -> %d)" % [d0, d1])
	check(p.object_list.item_count == 2, "and the list follows (%d)" % p.object_list.item_count)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == before, "one Ctrl+Z puts it back, exactly")
	check(p.object_list.item_count == 3, "and the list is whole again (%d)" % p.object_list.item_count)


# --- r ----------------------------------------------------------------------

func test_inspector_problems() -> void:
	var p = app.get("panel")
	if p == null:
		check(false, "the window has an inspector panel (test_inspector_problems)")
		return
	open_map("meadow")
	key(KEY_1)
	key(KEY_W)
	await frames(2)
	check(p.no_problems.visible and p.problem_list.item_count == 0,
		"meadow has no problems and the panel says so")

	# A lake over the Keep: the list gains it, Ctrl+Z takes it away again.
	await panel_shown(false)
	var s: Vector2i = app.doc.start_tile()
	aim(s)
	await frames(1)
	await drag(s, s)
	await panel_shown(true)
	check(app.doc.problems().size() == 1, "a lake over the Keep is one problem (%s)" % str(app.doc.problems()))
	check(not p.no_problems.visible and p.problem_list.item_count == 1,
		"the problems list shows it (%d)" % p.problem_list.item_count)
	if p.problem_list.item_count == 1:
		check(p.problem_list.get_item_text(0) == str(app.doc.problems()[0]),
			"with the text problems() gives (%s)" % p.problem_list.get_item_text(0))
	var pl: Array = app.doc.problem_list()
	var tile: Vector2i = pl[0].get("tile", Vector2i(-1, -1)) if pl.size() == 1 else Vector2i(-1, -1)
	# The click: the view goes to the problem's tile and marks it.
	view.set_origin(Vector2.ZERO)
	await frames(1)
	var canvas: Vector2 = view.get_viewport_rect().size
	p.problem_list.select(0)
	p.problem_list.item_selected.emit(0)
	await frames(2)
	check(view.screen_to_tile(canvas / 2.0) == tile,
		"clicking the problem centres its tile (%s vs %s)" %
		[str(view.screen_to_tile(canvas / 2.0)), str(tile)])
	check(view.mark_tile == tile, "and marks it (%s)" % str(view.mark_tile))
	check(is_equal_approx(view.zoom, 1.0), "the zoom is unchanged (%s)" % view.zoom)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.problems().is_empty(), "Ctrl+Z clears the problem (%s)" % str(app.doc.problems()))
	check(p.no_problems.visible and p.problem_list.item_count == 0,
		"and the list is empty and says 'No problems'")

	# A problem at the map's edge: the camera clamps, the tile stays on screen.
	_write(TMP + "edge.json", '{"id":"edge","name":"Edge","biome":"meadow",'
		+ '"start_camera_tile":[10,40],"water":[[50,70,4,4]],"obstacles":[],'
		+ '"caves":[{"id":"one","name":"One","tile":[10,50],"waves":[3],"spawn_radius":3,'
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"hollow"}],"objects":[]}')
	check(app.open_map("edge", TMP), "a map with a rect off the edge opens")
	await frames(2)
	check(p.problem_list.item_count == 1, "its one problem is listed (%d)" % p.problem_list.item_count)
	p.problem_list.select(0)
	p.problem_list.item_selected.emit(0)
	await frames(2)
	var span: Vector2 = Vector2(MapDoc.W * 16, MapDoc.H * 16) * view.zoom
	canvas = view.get_viewport_rect().size
	check(is_equal_approx(view.origin.x, maxf(0.0, span.x - canvas.x))
		and is_equal_approx(view.origin.y, maxf(0.0, span.y - canvas.y)),
		"the camera clamps at the map's bottom-right corner (%s)" % str(view.origin))
	var tip := tile_point(Vector2i(47, 63))
	check(tip.x >= 0.0 and tip.y >= 0.0 and tip.x < canvas.x and tip.y < canvas.y,
		"the clipped corner tile is still on screen (%s)" % str(tip))

	# A problem about a map field focuses that field.
	_write(TMP + "nofield.json", '{"id":"!!!","name":"","biome":"meadow",'
		+ '"start_camera_tile":[10,40],"water":[],"obstacles":[],'
		+ '"caves":[{"id":"one","name":"One","tile":[10,50],"waves":[3],"spawn_radius":3,'
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"hollow"}],"objects":[]}')
	check(app.open_map("nofield", TMP), "a map with an empty id and name opens")
	await frames(2)
	check(p.problem_list.item_count == 2, "its two field problems are listed (%d)" % p.problem_list.item_count)
	p.problem_list.select(0)
	p.problem_list.item_selected.emit(0)
	await frames(1)
	check(p.id_input.has_focus(), "an id problem focuses the id field")
	p.problem_list.select(1)
	p.problem_list.item_selected.emit(1)
	await frames(1)
	check(p.name_input.has_focus(), "a name problem focuses the name field")
	p.name_input.release_focus()
	await frames(1)


# --- s ----------------------------------------------------------------------

func test_inspector_input() -> void:
	var p = app.get("panel")
	if p == null:
		check(false, "the window has an inspector panel (test_inspector_input)")
		return
	open_map("meadow")
	key(KEY_1)
	key(KEY_W)
	await frames(2)
	# An edit to undo, so "Ctrl+Z in the field did nothing to the document" bites.
	await panel_shown(false)
	aim(Vector2i(12, 10))
	await drag(Vector2i(12, 10), Vector2i(12, 10))
	await panel_shown(true)
	check(app.doc.can_undo(), "there is an edit to take back")
	var json_before: String = app.doc.to_json()

	# Typing tool letters into a field changes no tool and no document.
	p.name_input.grab_focus()
	await frames(1)
	check(p.name_input.has_focus(), "the name field takes the keyboard")
	for ch in ["r", "e", "c", "o", "s"]:
		typed_key(ch)
		await frames(1)
	check(app.tool == "water", "tool letters typed into the field change no tool (%s)" % app.tool)
	check(p.name_input.text != "Green Meadow", "the letters went into the field (%s)" % p.name_input.text)
	check(app.doc.to_json() == json_before, "and changed no document")
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == json_before, "Ctrl+Z inside the field is the field's, not the map's")
	# Escape gives the keyboard back, and the keys work again.
	key(KEY_ESCAPE)
	await frames(2)
	check(not p.name_input.has_focus(), "Escape leaves the field")
	check(app.doc.name() != "Green Meadow", "leaving the field commits what was typed (%s)" % app.doc.name())
	key(KEY_R)
	await frames(2)
	check(app.tool == "rock", "and R picks Rock again (%s)" % app.tool)
	ctrl_key(KEY_Z)
	await frames(2)
	check(app.doc.to_json() == json_before, "Ctrl+Z takes the typed name back")

	# A click and a drag on the panel never reach the canvas under it.
	key(KEY_W)
	await frames(1)
	json_before = app.doc.to_json()
	var r: Rect2 = p.get_global_rect()
	var at := Vector2(r.position.x + r.size.x * 0.5, r.position.y + 8.0)
	motion(at)
	button(MOUSE_BUTTON_LEFT, at, true)
	motion(at - Vector2(30.0, 50.0))
	button(MOUSE_BUTTON_LEFT, at - Vector2(30.0, 50.0), false)
	await frames(2)
	check(app.doc.to_json() == json_before, "a click and a drag on the panel paint nothing")
	check(not view.dragging and view.drag_rect.size == Vector2i.ZERO, "and start no drag on the canvas")
	check(app.doc.can_undo(), "the edit before it is still the last step")


# --- t: ship (stage 5) -------------------------------------------------------

## The two ship buttons on the bar, and every refusal that must not leave the
## editor: a map with problems, unsaved changes, and Add for a map that is
## already on the shipped New game list (meadow). Nothing here presses Play on
## a playable map: the scene change is tests/test_map_editor_play.gd.
func test_ship() -> void:
	var play: Button = app.play_button
	var add: Button = app.add_list_button
	check(play is Button and play.text == "Play", "the bar has a Play button (%s)" %
		str(play.text if play != null else "none"))
	check(add is Button and add.text == "Add to New game list", "the bar has an Add to New game list button (%s)" %
		str(add.text if add != null else "none"))
	check(app.bar.is_ancestor_of(play) and app.bar.is_ancestor_of(add), "both sit on the bar")
	check(app.save_as_button.get_index() < play.get_index() and play.get_index() < add.get_index(),
		"they come after Save as (Play, then Add)")
	check(play.focus_mode == Control.FOCUS_NONE and add.focus_mode == Control.FOCUS_NONE,
		"neither button takes the keyboard focus")
	# meadow is on the shipped list: Add is greyed out, and pressing it anyway
	# (a disabled button still emits) says why and writes nothing.
	open_map("meadow")
	await frames(2)
	check(MapCatalog.ids().has("meadow"), "meadow is on the shipped New game list")
	check(add.disabled, "Add is disabled for a map already on the list")
	check(not play.disabled, "Play is not disabled")
	await ship_press(add)
	check(app.status.text.contains("already on the list"), "Add says the map is already there (%s)" % app.status.text)
	# A map that is not on the list: Add is offered.
	open_map("greycrag_pass")
	await frames(2)
	check(app.doc.id() == "greycrag_pass" and not MapCatalog.ids().has("greycrag_pass"),
		"Greycrag Pass is not on the list (%s)" % str(MapCatalog.ids()))
	check(not add.disabled, "Add is enabled for a map that is not listed")
	# Unsaved changes: both refuse with the reason.
	open_map("meadow")
	await frames(2)
	check(app.doc.set_field("name", "Meadow Draft"), "the doc takes an edit")
	app.on_doc_edited()
	await frames(1)
	await ship_press(play)
	check(app.status.text.contains("save first"), "Play refuses a dirty map and says save first (%s)" % app.status.text)
	check(MapCatalog.pending_new == "", "a refused Play sets no pending map")
	await ship_press(add)
	check(app.status.text.contains("save first"), "Add refuses it too (%s)" % app.status.text)
	app.undo()
	await frames(2)
	# Problems: Play says how many first.
	check(app.doc.paint_terrain("water", Rect2i(24, 40, 1, 1)), "a lake on the Keep's tile")
	app.on_doc_edited()
	await frames(1)
	check(app.doc.problems().size() == 1, "one problem (%s)" % str(app.doc.problems()))
	await ship_press(play)
	check(app.status.text.contains("fix 1 problem first"), "Play says fix 1 problem first (%s)" % app.status.text)
	await ship_press(add)
	check(app.status.text.contains("already on the list") or app.status.text.contains("save first")
		or app.status.text.contains("fix 1 problem first"),
		"Add refused the map with problems too (%s)" % app.status.text)
	check(MapCatalog.pending_new == "", "still no pending map")
	app.undo()
	await frames(2)
	check(app.doc.problems().is_empty(), "the undo takes the problem away (%s)" % str(app.doc.problems()))


## Press a bar button the way a click does, then let the window catch up.
func ship_press(b: Button) -> void:
	b.pressed.emit()
	await frames(2)


# --- u: the window layout (stage 6) ------------------------------------------

## The whole window laid out by `layout(size)`: at the minimum 960 x 720, at the
## window the editor opens with, and at 1920 x 1080. Nothing hangs outside the
## window, the canvas sits between the palette and the 300 px inspector, and the
## camera stays clamped to the map at every size.
func test_layout() -> void:
	open_map("meadow")
	key(KEY_1)
	await frames(2)
	check(app.MIN_SIZE == Vector2i(960, 720),
		"the minimum window is 960 x 720 (%s)" % str(app.MIN_SIZE))
	for s in [Vector2i(960, 720), Vector2i(1268, 1064), Vector2i(1920, 1080)]:
		var label := "%dx%d" % [s.x, s.y]
		app.layout(s)
		await frames(2)
		check(app.layout_size == s, "%s: the layout takes that size (%s)" % [label, str(app.layout_size)])
		var pal: Rect2 = Rect2(app.palette.position, app.palette.size)
		var ins: Rect2 = Rect2(app.panel.position, app.panel.size)
		check(pal.position.x >= 0.0 and pal.position.y >= 0.0 and pal.end.x <= s.x and pal.end.y <= s.y,
			"%s: the palette is inside the window (%s)" % [label, str(pal)])
		check(ins.position.x >= 0.0 and ins.position.y >= 0.0
			and ins.position.x + ins.size.x <= s.x and ins.position.y + ins.size.y <= s.y,
			"%s: the inspector is inside the window (%s)" % [label, str(ins)])
		check(int(ins.size.x) == app.PANEL_WIDTH,
			"%s: the inspector is %d px wide (%d)" % [label, app.PANEL_WIDTH, int(ins.size.x)])
		check(ins.position.x >= pal.position.x + pal.size.x,
			"%s: the inspector is right of the palette (%d after %d)" % [label, int(ins.position.x), int(pal.end.x)])
		check(app.strip.size.x >= float(s.x) - 0.5 and app.strip.size.y > 0.0,
			"%s: the bar spans the window (%s)" % [label, str(app.strip.size)])
		var past: Array = []
		for b in app.bar_row.get_children():
			if b is Control and (b.position.x < 0.0 or b.position.x + b.size.x > float(s.x)):
				past.append(str(b.name))
		check(past.is_empty(), "%s: no bar control reaches past the window (%s)" % [label, str(past)])
		# The canvas: between the two, and told its size.
		check(is_equal_approx(app.view.inset_left, app.palette.position.x + app.palette.size.x + float(app.BAR_PAD)),
			"%s: the canvas starts after the palette (%s)" % [label, str(app.view.inset_left)])
		check(is_equal_approx(app.view.inset_right, float(app.PANEL_WIDTH) + float(app.BAR_PAD) * 2.0),
			"%s: and ends before the inspector (%s)" % [label, str(app.view.inset_right)])
		var canvas: Vector2 = app.view.canvas_size()
		check(canvas.x > 400.0 and is_equal_approx(canvas.y, float(s.y)),
			"%s: the canvas is what is left between them (%s)" % [label, str(canvas)])
		# The camera: the map never leaves the canvas (when a side of the map is
		# shorter than the canvas it sits in its middle, as the view always did).
		var span: Vector2 = Vector2(MapDoc.W * 16, MapDoc.H * 16) * float(app.view.zoom)
		var want_tl := Vector2(-app.view.inset_left if span.x > canvas.x else (span.x - canvas.x) / 2.0 - app.view.inset_left,
			0.0 if span.y > canvas.y else (span.y - canvas.y) / 2.0)
		app.view.set_origin(Vector2(-99999.0, -99999.0))
		check(is_equal_approx(app.view.origin.x, want_tl.x) and is_equal_approx(app.view.origin.y, want_tl.y),
			"%s: the camera stops at the map's top-left corner (%s, want %s)" % [label, str(app.view.origin), str(want_tl)])
		var want_br := Vector2(span.x - canvas.x - app.view.inset_left if span.x > canvas.x else want_tl.x,
			span.y - canvas.y if span.y > canvas.y else want_tl.y)
		app.view.set_origin(Vector2(99999.0, 99999.0))
		check(is_equal_approx(app.view.origin.x, want_br.x) and is_equal_approx(app.view.origin.y, want_br.y),
			"%s: and at its bottom-right corner (%s, want %s)" % [label, str(app.view.origin), str(want_br)])
		var left: float = -app.view.origin.x * float(app.view.zoom)
		if span.x > canvas.x:
			check(left <= app.view.inset_left + 0.5
				and left + span.x >= app.view.inset_left + canvas.x - 0.5,
				"%s: the canvas is always over the map (%s..%s covers %s..%s)" %
				[label, str(left), str(left + span.x), str(app.view.inset_left),
				str(app.view.inset_left + canvas.x)])
		else:
			check(left >= app.view.inset_left - 0.5
				and left + span.x <= app.view.inset_left + canvas.x + 0.5,
				"%s: the whole map sits in the middle of the canvas (%s..%s in %s..%s)" %
				[label, str(left), str(left + span.x), str(app.view.inset_left),
				str(app.view.inset_left + canvas.x)])
	# Back to the headless window: no insets, the real viewport as the canvas.
	app.layout_reset()
	await frames(2)
	check(app.layout_size == Vector2i.ZERO and is_zero_approx(app.view.inset_left)
		and is_zero_approx(app.view.inset_right) and app.view.view_size == Vector2.ZERO,
		"layout_reset gives the headless window its canvas back (%s / %s)" % [str(app.view.inset_left), str(app.view.inset_right)])


# --- v: the shipped-map prompt (stage 6) -------------------------------------

## Save on a map whose file is shipped asks once, "Overwrite the shipped map
## '<id>'?"; Cancel writes nothing and says so; after an OK the same map does not
## ask again this session. Save as to a new id never asks; to a shipped id it
## asks the same way.
func test_prompts() -> void:
	app.save_dir = TMP
	# test_save (f) already said yes for meadow this session: use another shipped
	# map here, so the prompt is fresh.
	var id := "ashfall_caldera"
	var file := TMP + id + ".json"
	if FileAccess.file_exists(file):
		DirAccess.remove_absolute(file)
	open_map(id)
	await frames(2)
	check(app.doc.id() == id and not app.doc.dirty, "the shipped %s opens clean" % id)
	check(app.doc.set_field("name", "Ashfall Six"), "an edit on the shipped map")
	app.on_doc_edited()
	await frames(1)
	click_control(app.save_button)
	await frames(2)
	check(app.prompt_pending() == "overwrite", "Save on a shipped map asks (%s)" % app.prompt_pending())
	check(app.ask is ConfirmationDialog and app.ask.visible,
		"the prompt is a ConfirmationDialog on screen (%s)" % str(app.ask))
	check("Overwrite the shipped map '%s'?" % id in app.ask.dialog_text,
		"and names the map (%s)" % app.ask.dialog_text)
	check(not FileAccess.file_exists(file), "nothing is written while it waits")
	# Cancel: nothing saved, and the status line says so.
	app.ask.get_cancel_button().pressed.emit()
	await frames(2)
	check(not FileAccess.file_exists(file), "Cancel writes nothing")
	check(app.doc.dirty, "the document is still dirty (%s)" % str(app.doc.dirty))
	check("nothing was saved" in app.status.text, "the status line says so (%s)" % app.status.text)
	check(app.prompt_pending() == "" and not app.ask.visible, "the prompt is gone")
	# A Cancel is not a yes: the next Save asks again.
	click_control(app.save_button)
	await frames(2)
	check(app.prompt_pending() == "overwrite", "a cancelled Save asks again next time")
	app.ask.get_ok_button().pressed.emit()
	await frames(2)
	check(FileAccess.file_exists(file), "OK writes the file")
	check(not app.doc.dirty, "and the document is clean")
	var back := MapDoc.open(id, TMP)
	check(back != null and back.name() == "Ashfall Six", "the file holds the edit (%s)" % str("none" if back == null else back.name()))
	# Asked once per map: the same map's next Save does not ask.
	check(app.doc.set_field("name", "Ashfall Six B"), "a second edit")
	app.on_doc_edited()
	await frames(1)
	click_control(app.save_button)
	await frames(2)
	check(app.prompt_pending() == "" and not app.ask.visible, "a later Save of that map does not ask")
	check(not app.doc.dirty and MapDoc.open(id, TMP).name() == "Ashfall Six B", "and saves it")
	# Save as to a new id never asks.
	app.save_as_button.pressed.emit()
	app.save_as_input.text = "s6_copy"
	app.save_as_input.text_submitted.emit("s6_copy")
	await frames(2)
	check(app.prompt_pending() == "" and FileAccess.file_exists(TMP + "s6_copy.json"),
		"Save as to a new id writes it without asking")
	# Save as to a shipped id asks the same way; Cancel saves nothing and keeps
	# the document on its own id.
	var shipped_as := "greycrag_pass"
	check(FileAccess.file_exists("res://data/maps/%s.json" % shipped_as), "%s is a shipped file" % shipped_as)
	if FileAccess.file_exists(TMP + shipped_as + ".json"):
		DirAccess.remove_absolute(TMP + shipped_as + ".json")
	app.save_as_button.pressed.emit()
	app.save_as_input.text = shipped_as
	app.save_as_input.text_submitted.emit(shipped_as)
	await frames(2)
	check(app.prompt_pending() == "overwrite", "Save as to a shipped id asks (%s)" % app.prompt_pending())
	check("Overwrite the shipped map '%s'?" % shipped_as in app.ask.dialog_text,
		"with that map's name (%s)" % app.ask.dialog_text)
	check(not FileAccess.file_exists(TMP + shipped_as + ".json"), "and writes nothing yet")
	check(app.doc.id() == "s6_copy", "the document keeps its id while it waits (%s)" % app.doc.id())
	app.ask.get_cancel_button().pressed.emit()
	await frames(2)
	check(not FileAccess.file_exists(TMP + shipped_as + ".json") and app.doc.id() == "s6_copy",
		"Cancel saves nothing and keeps the id")
	app.save_as_button.pressed.emit()
	app.save_as_input.text = shipped_as
	app.save_as_input.text_submitted.emit(shipped_as)
	await frames(2)
	check(app.prompt_pending() == "overwrite", "and the next one asks again")
	app.ask.get_ok_button().pressed.emit()
	await frames(2)
	check(FileAccess.file_exists(TMP + shipped_as + ".json") and app.doc.id() == shipped_as,
		"OK writes it under the shipped id (%s)" % app.doc.id())


# --- w: New and Open on a dirty document (stage 6) ---------------------------

func test_discard() -> void:
	app.save_dir = TMP
	app.open_map("meadow")
	await frames(2)
	# A dirty document: New asks, Cancel keeps it as it is.
	check(app.doc.set_field("name", "Draft One"), "an edit")
	app.on_doc_edited()
	await frames(1)
	var draft: String = app.doc.to_json()
	click_control(app.new_button)
	await frames(2)
	check(app.prompt_pending() == "discard", "New on a dirty document asks (%s)" % app.prompt_pending())
	check(app.ask.visible and "Discard unsaved changes?" in app.ask.dialog_text,
		"with the discard question (%s)" % app.ask.dialog_text)
	app.ask.get_cancel_button().pressed.emit()
	await frames(2)
	check(app.doc.to_json() == draft, "Cancel keeps the document, exactly")
	check(app.doc.dirty, "still dirty (%s)" % str(app.doc.dirty))
	check("kept" in app.status.text, "the status line says the map was kept (%s)" % app.status.text)
	# OK goes on.
	click_control(app.new_button)
	await frames(2)
	check(app.prompt_pending() == "discard", "New asks again")
	app.ask.get_ok_button().pressed.emit()
	await frames(2)
	check(app.doc.id() == "new_map" and app.doc.name() == "New Map" and not app.doc.dirty,
		"OK opens the New map (%s)" % app.doc.id())
	# Open asks the same way.
	check(app.doc.set_field("name", "Draft Two"), "an edit on the New map")
	app.on_doc_edited()
	await frames(1)
	draft = app.doc.to_json()
	var popup: PopupMenu = app.open_menu.get_popup()
	var at := -1
	for i in popup.item_count:
		if popup.get_item_text(i) == "glacier_teeth":
			at = i
	check(at >= 0, "the Open menu has glacier_teeth")
	popup.id_pressed.emit(popup.get_item_id(at))
	await frames(1)
	check(app.prompt_pending() == "discard", "Open on a dirty document asks (%s)" % app.prompt_pending())
	app.ask.get_cancel_button().pressed.emit()
	await frames(2)
	check(app.doc.to_json() == draft, "Cancel keeps that document too")
	popup.id_pressed.emit(popup.get_item_id(at))
	await frames(1)
	app.ask.get_ok_button().pressed.emit()
	await frames(2)
	check(app.doc.id() == "glacier_teeth" and not app.doc.dirty,
		"OK opens glacier_teeth (%s)" % app.doc.id())


# --- x: the shortcuts (stage 6) ----------------------------------------------

## Ctrl+S Save, Ctrl+Shift+S Save as, Ctrl+N New, Ctrl+O the Open menu, F5 Play:
## the same functions as the bar, so the prompts apply, and none of them acts
## while a text field has the keyboard.
func test_shortcuts() -> void:
	app.save_dir = TMP
	app.open_map("s6_copy", TMP)
	await frames(2)
	check(app.doc.id() == "s6_copy", "a map that is not shipped is open (%s)" % app.doc.id())
	# Ctrl+S saves.
	check(app.doc.set_field("name", "Saved by Ctrl+S"), "an edit")
	app.on_doc_edited()
	await frames(1)
	ctrl_key(KEY_S)
	await frames(2)
	check(not app.doc.dirty, "Ctrl+S saves the map")
	check(MapDoc.open("s6_copy", TMP).name() == "Saved by Ctrl+S", "and wrote it")
	# Ctrl+Shift+S is Save as.
	ctrl_key(KEY_S, true)
	await frames(2)
	check(app.save_as_box.visible, "Ctrl+Shift+S asks for the new id")
	app.save_as_box.visible = false
	# Ctrl+O opens the Open menu.
	ctrl_key(KEY_O)
	await frames(2)
	check(app.open_menu.get_popup().visible, "Ctrl+O opens the Open menu")
	app.open_menu.get_popup().hide()
	await frames(1)
	# Ctrl+N is New (the map is clean, so nothing to discard).
	ctrl_key(KEY_N)
	await frames(2)
	check(app.doc.id() == "new_map" and app.doc.name() == "New Map", "Ctrl+N is New (%s)" % app.doc.id())
	check(app.prompt_pending() == "", "and it asked nothing (the map was saved)")
	# F5 is Play: a dirty map is refused with the bar's own words.
	app.open_map("s6_copy", TMP)
	await frames(2)
	check(app.doc.set_field("name", "Dirty Again"), "an edit")
	app.on_doc_edited()
	await frames(1)
	key(KEY_F5)
	await frames(2)
	check("save first" in app.status.text, "F5 is Play, and says save first (%s)" % app.status.text)
	# A field with the keyboard: no shortcut acts (the document is left dirty on
	# purpose, so a broken guard would show up as a prompt).
	var p = app.panel
	p.name_input.grab_focus()
	await frames(2)
	check(p.name_input.has_focus(), "the name field has the keyboard")
	var json: String = app.doc.to_json()
	ctrl_key(KEY_S)
	ctrl_key(KEY_S, true)
	ctrl_key(KEY_N)
	ctrl_key(KEY_O)
	key(KEY_F5)
	await frames(2)
	check(app.prompt_pending() == "" and not app.ask.visible, "no prompt opens from a shortcut in a field")
	check(not app.save_as_box.visible, "Ctrl+Shift+S does nothing there")
	check(not app.open_menu.get_popup().visible, "Ctrl+O does nothing there")
	check(app.doc.to_json() == json, "and the document is untouched")
	p.name_input.release_focus()
	await frames(2)


# --- y: the minimap (stage 6) ------------------------------------------------

## The small whole-map picture at the bottom of the inspector: the biome's
## minimap colours, the document's caves, objects and Keep; it follows an edit,
## a click on it centres the view on that tile, and the visible canvas area is
## outlined and follows the camera.
func test_minimap() -> void:
	var p = app.panel
	check(p.minimap != null and p.minimap is Control, "the inspector has a minimap")
	if p.minimap == null:
		return
	var mini = p.minimap
	check(mini.get_index() == p.col.get_child_count() - 1,
		"the minimap is the bottom of the inspector (%d of %d)" % [mini.get_index(), p.col.get_child_count() - 1])
	app.open_map("meadow")
	await frames(3)
	var mm: Dictionary = MapCatalog.biome("meadow").get("minimap", {})
	var ground := Color(str(mm.get("ground", "")))
	var liquid := Color(str(mm.get("liquid", "")))
	# A land tile, a lake tile, the Keep and a cave, as preview_image draws them.
	var land := Vector2i(-1, -1)
	var lake := Vector2i(-1, -1)
	for y in MapDoc.H:
		for x in MapDoc.W:
			var t := Vector2i(x, y)
			if land.x < 0 and not app.doc.is_water(t) and not app.doc.is_obstacle(t) \
					and app.doc.cave_at(t) < 0 and app.doc.object_at(t) < 0 \
					and abs(t.x - app.doc.start_tile().x) > 3:
				land = t
			if lake.x < 0 and app.doc.is_water(t) and not app.doc.is_obstacle(t):
				lake = t
	check(land.x >= 0 and lake.x >= 0, "meadow has a land tile (%s) and a lake tile (%s)" % [str(land), str(lake)])
	check(mini.tile_colour(land) == ground,
		"a land tile is the biome's minimap ground (%s vs %s)" % [str(mini.tile_colour(land)), str(ground)])
	check(mini.tile_colour(lake) == liquid,
		"a lake tile is its liquid colour (%s vs %s)" % [str(mini.tile_colour(lake)), str(liquid)])
	check(mini.tile_colour(app.doc.start_tile()) == Color("dedcd6"), "the Keep is white on it")
	var ct: Array = app.doc.caves()[0].get("tile", [0, 0])
	check(mini.tile_colour(Vector2i(int(ct[0]), int(ct[1]))) == Color("1a1420"),
		"a cave is dark on it (%s)" % str(mini.tile_colour(Vector2i(int(ct[0]), int(ct[1])))))
	check(mini.size.x >= 48.0 * 2.0 and mini.size.y >= 64.0 * 2.0,
		"it is drawn bigger than 1 px per tile (%s)" % str(mini.size))
	# It follows an edit.
	var free := Vector2i(-1, -1)
	for y in MapDoc.H:
		for x in MapDoc.W:
			var t := Vector2i(x, y)
			if free.x < 0 and not app.doc.is_water(t) and not app.doc.is_obstacle(t) \
					and app.doc.cave_at(t) < 0 and app.doc.object_at(t) < 0 \
					and abs(t.x - app.doc.start_tile().x) > 3:
				free = t
	app._on_paint_requested("water", Rect2i(free.x, free.y, 1, 1))
	await frames(2)
	check(mini.tile_colour(free) == liquid, "the minimap follows a paint (%s)" % str(mini.tile_colour(free)))
	# A click centres the view on that tile.
	app.view.set_origin(Vector2.ZERO)
	await frames(1)
	var want := Vector2i(40, 12)
	mini.click_at(mini.point_for_tile(want))
	await frames(2)
	var centre: Vector2 = app.view.get_viewport_rect().size / 2.0
	check(app.view.screen_to_tile(centre) == want,
		"a click on the minimap centres that tile (%s vs %s)" %
		[str(app.view.screen_to_tile(centre)), str(want)])
	# The visible canvas area is outlined and follows the camera.
	var first: Rect2i = mini.visible_tiles()
	check(first.size.x > 0 and first.size.y > 0 and mini.tiles_outlined(),
		"the canvas area it shows is outlined (%s)" % str(first))
	app.view.set_origin(Vector2(384, 512))
	await frames(2)
	var moved: Rect2i = mini.visible_tiles()
	check(moved != first, "the outline follows the camera (%s -> %s)" % [str(first), str(moved)])


# --- z: long problem lines wrap (stage 6) ------------------------------------

func test_wrapped() -> void:
	var p = app.panel
	_write(TMP + "s6_long.json", '{"id":"s6_long","name":"Long Problems","biome":"meadow",'
		+ '"start_camera_tile":[10,40],"water":[[50,70,4,4]],"obstacles":[],'
		+ '"caves":[{"id":"one","name":"One","tile":[10,50],"waves":[3],"spawn_radius":3,'
		+ '"leash_radius":7,"reward":{"gold":10},"dungeon":"crypt"}],"objects":[]}')
	check(app.open_map("s6_long", TMP), "a map with long problems opens")
	await frames(3)
	var pl: Array = app.doc.problem_list()
	check(pl.size() == 2 and p.problem_list.item_count == 2,
		"its two problems are listed (%d)" % p.problem_list.item_count)
	check(p.problem_list.get_index() > 0 and p.problem_list.get_index() < p.minimap.get_index(),
		"the problems sit above the minimap")
	var whole := true
	var wrapped := true
	var tall := true
	for i in p.problem_list.item_count:
		var row = p.problem_list.get_child(i)
		if not (row is Button) or p.problem_list.get_item_text(i) != str(pl[i].get("text", "")):
			whole = false
		if row is Button and row.autowrap_mode == TextServer.AUTOWRAP_OFF:
			wrapped = false
		if row is Button:
			var font: Font = row.get_theme_font("font")
			var line_h: float = font.get_height(row.get_theme_font_size("font_size"))
			if row.size.y < line_h * 2.0:
				tall = false
	check(whole, "every line is the whole problem text, nothing cut")
	check(wrapped, "each line wraps")
	check(tall, "and is drawn over several lines (heights %s)" % str(
		range(p.problem_list.item_count).map(func(i: int) -> float: return p.problem_list.get_child(i).size.y)))
	# Clicking a line still jumps to its tile.
	var tile: Vector2i = pl[0].get("tile", Vector2i(-1, -1))
	app.view.set_origin(Vector2.ZERO)
	await frames(1)
	(p.problem_list.get_child(0) as Button).pressed.emit()
	await frames(2)
	check(app.view.mark_tile == tile, "a click on the line jumps to its tile (%s vs %s)" %
		[str(app.view.mark_tile), str(tile)])
