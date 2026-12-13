extends Node
## The map editor's window (stage 2 of docs/MAP_EDITOR_PLAN.md). Owns the one
## MapDoc, the top bar (New, Open, Save, Save as) and the status line on a
## CanvasLayer, and the canvas (scripts/map_editor/editor_view.gd) under them.
## Run it with:
##   godot --path . res://scenes/map_editor.tscn
## Only the editor scene sets the bigger window; the game's window and keys are
## untouched. Painting is stage 3 and the inspector stage 4: nothing here edits
## the map beyond New / open / save.

const EditorViewScript := preload("res://scripts/map_editor/editor_view.gd")
## Where Save and Save as write (a suite points it at a user:// folder).
const BAR_PAD := 4
const WINDOW_SIZE := Vector2i(MapDoc.W * 16 + 200, MapDoc.H * 16 + 40)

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
	_refresh_open_menu()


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
	_notice = ""
	refresh_status()


# --- the bar ----------------------------------------------------------------

## Open data/maps/<id>.json. False when the file is missing or not a map.
func open_map(id: String) -> bool:
	var d := MapDoc.open(id, MapDoc.DIR)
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

## `<path or "unsaved">  <* when dirty>  problems: <n>  tile x,y`, plus a save
## error when there was one. Called every frame; the label is set only when the
## text changes.
func refresh_status() -> void:
	var text := "unsaved"
	if doc != null and FileAccess.file_exists(doc.path()):
		text = doc.path()
	var star := "*" if doc != null and doc.dirty else ""
	var n := doc.problems().size() if doc != null else 0
	var t: Vector2i = view.hover_tile if view != null else Vector2i(-1, -1)
	var hover := "tile %d,%d" % [t.x, t.y] if t.x >= 0 and t.y >= 0 else "tile -, -"
	text = "%s  %s  problems: %d  %s" % [text, star, n, hover]
	if _notice != "":
		text += "  " + _notice
	if text != _status_text:
		_status_text = text
		status.text = text


func _process(_delta: float) -> void:
	refresh_status()
