extends Node
## The map editor's window (stages 2-3 of docs/MAP_EDITOR_PLAN.md). Owns the one
## MapDoc, the top bar (New, Open, Save, Save as), the tool palette on the left,
## the status line on a CanvasLayer, and the canvas
## (scripts/map_editor/editor_view.gd) under them.
## Run it with:
##   godot --path . res://scenes/map_editor.tscn
## Only the editor scene sets the bigger window; the game's window and keys are
## untouched. Stage 3 edits: W Water, R Rock, E Erase, C Cave, O Object (again
## cycles the type), S Start; a left-drag paints a rect of water or rock or
## erases, a left-click places; Ctrl+Z undo, Ctrl+Y / Ctrl+Shift+Z redo. Every
## edit goes through MapDoc, and a refusal changes nothing and says why on the
## status line. The inspector is stage 4.

const EditorViewScript := preload("res://scripts/map_editor/editor_view.gd")
## Where Save and Save as write (a suite points it at a user:// folder).
const BAR_PAD := 4
const WINDOW_SIZE := Vector2i(MapDoc.W * 16 + 200, MapDoc.H * 16 + 40)
## The palette's tools in order (1 / 2 / 3 / - / = stay the stage 2 zoom keys).
const TOOLS := ["water", "rock", "erase", "cave", "object", "start"]
const TOOL_TEXT := {
	"water": "Water (W)", "rock": "Rock (R)", "erase": "Erase (E)",
	"cave": "Cave (C)", "object": "Object (O)", "start": "Start (S)",
}

var save_dir := MapDoc.DIR
var doc: MapDoc
var view: Node2D
var bar: CanvasLayer
var bar_row: HBoxContainer
var new_button: Button
var open_menu: MenuButton
var save_button: Button
var save_as_button: Button
var status: Label
var save_as_box: PanelContainer
var save_as_input: LineEdit
## The palette (left) and the object type row under it.
var palette: VBoxContainer
var tool_buttons := {}          # tool id -> Button
var type_row: HBoxContainer
var type_buttons := {}          # object id -> Button
## The chosen tool and object type; the canvas previews and reports with them.
var tool := "water"
var object_type := "rock"

var _status_text := ""
var _notice := ""


func _ready() -> void:
	_size_window()
	doc = MapDoc.open(MapCatalog.DEFAULT_ID)
	if doc == null:
		doc = MapDoc.blank()
	_build_view()
	_build_bar()
	_bind_doc()


## The editor gets a usable window of its own (the game's 256 x 256 is for
## playing); under --headless there is no window to size.
func _size_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.borderless = false
	win.always_on_top = false
	DisplayServer.window_set_size(WINDOW_SIZE)


func _build_view() -> void:
	view = EditorViewScript.new()
	view.name = "View"
	add_child(view)
	view.paint_requested.connect(_on_paint_requested)
	view.place_requested.connect(_on_place_requested)


func _build_bar() -> void:
	bar = CanvasLayer.new()
	bar.name = "Bar"
	add_child(bar)
	# An opaque strip, so the bar's text stays readable over the map at 2x / 3x.
	var strip := PanelContainer.new()
	strip.name = "Strip"
	bar.add_child(strip)
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1a1420")
	style.set_content_margin_all(BAR_PAD)
	style.border_width_bottom = 2
	style.border_color = Color(0, 0, 0, 0.6)
	strip.add_theme_stylebox_override("panel", style)
	strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar_row = HBoxContainer.new()
	bar_row.name = "Row"
	strip.add_child(bar_row)

	new_button = _bar_button("New")
	new_button.pressed.connect(_on_new)
	open_menu = MenuButton.new()
	_fit(open_menu)
	open_menu.name = "Open"
	open_menu.text = "Open"
	bar_row.add_child(open_menu)
	open_menu.get_popup().id_pressed.connect(_on_open_id)
	save_button = _bar_button("Save")
	save_button.pressed.connect(_on_save)
	save_as_button = _bar_button("Save as")
	save_as_button.pressed.connect(_on_save_as)

	status = Label.new()
	status.name = "Status"
	bar_row.add_child(status)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true

	save_as_box = PanelContainer.new()
	save_as_box.name = "SaveAs"
	bar.add_child(save_as_box)
	var col := VBoxContainer.new()
	save_as_box.add_child(col)
	var caption := Label.new()
	caption.text = "Save as (a-z, 0-9, _):"
	col.add_child(caption)
	save_as_input = LineEdit.new()
	save_as_input.name = "Id"
	col.add_child(save_as_input)
	save_as_input.text_submitted.connect(_on_save_as_submitted)
	save_as_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	save_as_box.offset_top = 40
	save_as_box.visible = false
	_build_palette()
	_refresh_open_menu()


## The tool palette down the left of the window (stage 3), on the bar's
## CanvasLayer so a click on it never reaches the canvas: one toggle button per
## tool, the chosen one lit, and the game's object types under Object.
func _build_palette() -> void:
	palette = VBoxContainer.new()
	palette.name = "Palette"
	bar.add_child(palette)
	palette.position = Vector2(BAR_PAD, 40)
	for t in TOOLS:
		var b := Button.new()
		b.name = str(t).capitalize()
		b.text = str(TOOL_TEXT.get(t, str(t)))
		b.toggle_mode = true
		_fit(b)
		b.pressed.connect(_on_tool_button.bind(str(t)))
		palette.add_child(b)
		tool_buttons[str(t)] = b
	type_row = HBoxContainer.new()
	type_row.name = "Types"
	type_row.visible = false
	palette.add_child(type_row)
	for t in MapDoc.object_ids():
		var tb := Button.new()
		tb.name = "Type" + str(t).capitalize()
		tb.text = str(t)
		tb.toggle_mode = true
		tb.add_theme_font_size_override("font_size", 10)
		_fit(tb)
		tb.pressed.connect(_on_type_button.bind(str(t)))
		type_row.add_child(tb)
		type_buttons[str(t)] = tb
	var ids: Array = MapDoc.object_ids()
	object_type = str(ids[0]) if not ids.is_empty() else "rock"
	select_tool("water")



func _bar_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text.replace(" ", "")
	_fit(b)
	bar_row.add_child(b)
	return b


## Buttons never keep the keyboard focus, so the arrow keys and 1/2/3 always
## reach the canvas.
func _fit(c: Control) -> void:
	c.focus_mode = Control.FOCUS_NONE


# --- the tools ---------------------------------------------------------------

## Pick a tool: one palette button lit, the object types shown with Object, the
## canvas told, the status line updated. O with Object already chosen cycles the
## object type instead (so the key walks rock / crate / barrel / door).
func select_tool(t: String) -> void:
	if not tool_buttons.has(t):
		return
	if t == "object" and tool == "object":
		cycle_object_type()
	tool = t
	for k in tool_buttons:
		tool_buttons[k].set_pressed_no_signal(k == t)
	type_row.visible = t == "object"
	_size_palette()
	if view != null:
		view.tool = t
		view.object_type = object_type
		if t != "water" and t != "rock" and t != "erase":
			view.cancel_drag()
	_notice = ""
	refresh_status()


func select_object_type(t: String) -> void:
	if not type_buttons.has(t):
		return
	object_type = t
	for k in type_buttons:
		type_buttons[k].set_pressed_no_signal(k == t)
	if view != null:
		view.object_type = t
	refresh_status()


## The next object type: rock -> crate -> barrel -> door -> rock.
func cycle_object_type() -> void:
	var ids: Array = MapDoc.object_ids()
	if ids.is_empty():
		return
	select_object_type(str(ids[(ids.find(object_type) + 1) % ids.size()]))


## A VBoxContainer only takes its children's size when told to (the type row
## appears and disappears).
func _size_palette() -> void:
	if palette != null:
		palette.size = palette.get_combined_minimum_size()


func _on_tool_button(t: String) -> void:
	select_tool(t)


func _on_type_button(t: String) -> void:
	select_object_type(t)


# --- the editor's keys -------------------------------------------------------

## W / R / E / C / O / S pick a tool; Ctrl+Z undo, Ctrl+Y and Ctrl+Shift+Z redo.
## The player's game keys are untouched: this scene never runs in the game.
func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	var k: Key = e.keycode
	if e.ctrl_pressed:
		if k == KEY_Z and not e.shift_pressed:
			undo()
		elif k == KEY_Y or (k == KEY_Z and e.shift_pressed):
			redo()
		return
	match k:
		KEY_W:
			select_tool("water")
		KEY_R:
			select_tool("rock")
		KEY_E:
			select_tool("erase")
		KEY_C:
			select_tool("cave")
		KEY_O:
			select_tool("object")
		KEY_S:
			select_tool("start")


# --- the edits (MapDoc is the only writer) -----------------------------------

## Ctrl+Z: the document takes the last edit back and the canvas catches up.
func undo() -> void:
	if doc == null or not doc.undo():
		return
	_after_change()


func redo() -> void:
	if doc == null or not doc.redo():
		return
	_after_change()


## After any document change: the canvas sets only the tiles that differ (no
## camera move, no rebuilt TerrainView) and the status line's counts follow.
func _after_change() -> void:
	_notice = ""
	if view != null:
		view.refresh()
	refresh_status()


func _on_paint_requested(tool_id: String, rect: Rect2i) -> void:
	_notice = ""
	var changed := false
	match tool_id:
		"water":
			changed = doc.paint_terrain("water", rect)
		"rock":
			changed = doc.paint_terrain("obstacles", rect)
		"erase":
			changed = doc.erase_rect(rect)
	if changed:
		_after_change()
	else:
		refresh_status()


func _on_place_requested(tool_id: String, t: Vector2i) -> void:
	_notice = ""
	var done := false
	match tool_id:
		"cave":
			if doc.add_cave(t) < 0:
				_notice = _why_not_cave(t)
			else:
				done = true
		"object":
			if doc.add_object(object_type, t) < 0:
				_notice = _why_not_object(t)
			else:
				done = true
		"start":
			if not doc.set_start(t):
				_notice = _why_not_start(t)
			else:
				done = true
	if done:
		_after_change()
	refresh_status()


## Why MapDoc said no to a cave at `t`, in the player's words (the status line).
func _why_not_cave(t: Vector2i) -> String:
	if not doc.inside(t):
		return "a cave needs a tile inside the map"
	if doc.cave_at(t) >= 0:
		return "tile %d,%d already has a cave" % [t.x, t.y]
	if doc.is_water(t):
		return "tile %d,%d is water: a cave needs land" % [t.x, t.y]
	if doc.is_obstacle(t):
		return "tile %d,%d is rock: a cave needs land" % [t.x, t.y]
	if doc.object_at(t) >= 0:
		return "tile %d,%d has an object on it" % [t.x, t.y]
	return "the cave was refused"


func _why_not_object(t: Vector2i) -> String:
	if not doc.inside(t):
		return "an object needs a tile inside the map"
	if doc.is_water(t) or doc.is_obstacle(t):
		return "tile %d,%d is %s: an object needs land" % [t.x, t.y,
			"water" if doc.is_water(t) else "rock"]
	if doc.cave_at(t) >= 0:
		return "tile %d,%d has a cave on it" % [t.x, t.y]
	if doc.object_at(t) >= 0:
		return "tile %d,%d already has an object" % [t.x, t.y]
	return "the object was refused"


func _why_not_start(t: Vector2i) -> String:
	if not doc.inside(t):
		return "the start needs a tile inside the map"
	if doc.is_water(t) or doc.is_obstacle(t):
		return "tile %d,%d is %s: the Keep needs land" % [t.x, t.y,
			"water" if doc.is_water(t) else "rock"]
	if doc.cave_at(t) >= 0:
		return "tile %d,%d has a cave on it" % [t.x, t.y]
	return "the start was refused"



## One Open entry per file in data/maps/, except the maps.json index, sorted.
func _refresh_open_menu() -> void:
	var popup := open_menu.get_popup()
	popup.clear()
	for id in map_ids():
		popup.add_item(str(id))


## The map ids in data/maps/ (read from the folder, not a list).
static func map_ids() -> Array:
	var out: Array = []
	var dir := DirAccess.open(MapDoc.DIR)
	if dir == null:
		return out
	for f in dir.get_files():
		if f.ends_with(".json") and f != "maps.json":
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out


## Show `d` and redraw the canvas from it.
func _bind_doc() -> void:
	view.set_doc(doc)
	view.cancel_drag()
	_notice = ""
	refresh_status()


# --- the bar ----------------------------------------------------------------

## Open <dir><id>.json (data/maps unless a suite points it at a user:// folder).
## False when the file is missing or not a map.
func open_map(id: String, from_dir := MapDoc.DIR) -> bool:
	var d := MapDoc.open(id, from_dir)
	if d == null:
		return false
	doc = d
	_bind_doc()
	return true


func _on_new() -> void:
	doc = MapDoc.blank()
	_bind_doc()


func _on_open_id(i: int) -> void:
	var popup := open_menu.get_popup()
	if i < 0 or i >= popup.item_count:
		return
	open_map(popup.get_item_text(i))


func _on_save() -> void:
	_save_into(save_dir)


func _on_save_as() -> void:
	save_as_input.text = doc.id()
	save_as_box.visible = true
	save_as_input.grab_focus()
	save_as_input.select_all()


func _on_save_as_submitted(text: String) -> void:
	save_as_box.visible = false
	_save_into(save_dir, text.strip_edges())


func _save_into(to_dir: String, as_id := "") -> void:
	var err := doc.save(to_dir) if as_id == "" else doc.save_as(as_id, to_dir)
	_notice = "" if err == "" else err
	refresh_status()


# --- the status line --------------------------------------------------------

## `<path or "unsaved">  <* when dirty>  problems: <n>  tool: <tool>  tile x,y`,
## plus the last refusal or save error when there was one. Called every frame;
## the label is set only when the text changes.
func refresh_status() -> void:
	var text := "unsaved"
	if doc != null and FileAccess.file_exists(doc.path()):
		text = doc.path()
	var star := "*" if doc != null and doc.dirty else ""
	var n := doc.problems().size() if doc != null else 0
	var t: Vector2i = view.hover_tile if view != null else Vector2i(-1, -1)
	var hover := "tile %d,%d" % [t.x, t.y] if t.x >= 0 and t.y >= 0 else "tile -, -"
	var what := tool if tool != "object" else "object %s" % object_type
	text = "%s  %s  problems: %d  tool: %s  %s" % [text, star, n, what, hover]
	if _notice != "":
		text += "  " + _notice
	if text != _status_text:
		_status_text = text
		status.text = text


func _process(_delta: float) -> void:
	refresh_status()
