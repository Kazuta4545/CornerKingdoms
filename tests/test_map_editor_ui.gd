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
			var want := ""
			if app.doc.is_water(t):
				want = "water"
				water += 1
			elif app.doc.is_obstacle(t):
				want = "rock"
				rock += 1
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
	motion(Vector2(24, 40))
	check(view.hover_tile == Vector2i(1, 2), "1x: screen (24, 40) is tile 1,2 (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile 1,2" in app.status.text, "the status line shows the tile (%s)" % app.status.text)
	key(KEY_3)
	view.set_origin(Vector2.ZERO)
	motion(Vector2(48, 48))
	check(view.hover_tile == Vector2i(1, 1), "3x: screen (48, 48) is tile 1,1 (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile 1,1" in app.status.text, "the status line follows it at 3x (%s)" % app.status.text)
	key(KEY_1)
	view.set_origin(Vector2.ZERO)
	motion(Vector2(MapDoc.W * 16 + 8, 200))
	check(view.hover_tile == Vector2i(-1, -1), "past the map's right side is no tile (got %s)" %
		str(view.hover_tile))
	await frames(2)
	check("tile -, -" in app.status.text, "the status line says so (%s)" % app.status.text)
	motion(Vector2(24, 40))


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
