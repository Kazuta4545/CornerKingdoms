extends Node
## The map editor's window (stages 2-5 of docs/MAP_EDITOR_PLAN.md). Owns the one
## MapDoc, the top bar (New, Open, Save, Save as, Play, Add to New game list),
## the tool palette on the left,
## the inspector panel on the right (scripts/map_editor/editor_panel.gd), the
## status line on a CanvasLayer, and the canvas
## (scripts/map_editor/editor_view.gd) under them.
## Run it with:
##   godot --path . res://scenes/map_editor.tscn
## Only the editor scene sets the bigger window; the game's window and keys are
## untouched. Stage 3 edits: W Water, R Rock, E Erase, C Cave, O Object (again
## cycles the type), S Start; a left-drag paints a rect of water or rock or
## erases, a left-click places; Ctrl+Z undo, Ctrl+Y / Ctrl+Shift+Z redo. Every
## edit goes through MapDoc, and a refusal changes nothing and says why on the
## status line. Stage 4: the inspector on the right shows and edits the map's
## fields, the selected cave's numbers, the objects and the problems; its edits
## takes the same MapDoc path, so Ctrl+Z / Ctrl+Y take them back and the panel
## follows. Stage 5: Play starts the real game (scenes/main.tscn) on the saved
## map and Add to New game list puts it on data/maps/maps.json; both refuse a
## map with problems, unsaved changes, or one never saved in the game's folder.

const EditorViewScript := preload("res://scripts/map_editor/editor_view.gd")
const EditorPanelScript := preload("res://scripts/map_editor/editor_panel.gd")
## main.new_game's session flag: Play starts the game the same way it does (the
## reloaded Main must not show the launch page).
const StartScreenScript := preload("res://scripts/start_screen.gd")
## Where Save and Save as write (a suite points it at a user:// folder).
const BAR_PAD := 4
## The bar strip's height: the palette and the inspector start under it.
const BAR_HEIGHT := 40.0
## The inspector's width; the window grows by it, so the whole 48 x 64 map still
## fits at 1x beside the palette and the panel (1268 x 1064, under 1280).
const PANEL_WIDTH := 300
const WINDOW_SIZE := Vector2i(MapDoc.W * 16 + 200 + PANEL_WIDTH, MapDoc.H * 16 + 40)
## Stage 6: the window can be dragged smaller and bigger, never under this.
const MIN_SIZE := Vector2i(960, 720)
## The palette's tools in order (1 / 2 / 3 / - / = stay the stage 2 zoom keys).
const TOOLS := ["water", "rock", "erase", "cave", "object", "start", "torch"]
const TOOL_TEXT := {
	"water": "Water (W)", "rock": "Rock (R)", "erase": "Erase (E)",
	"cave": "Cave (C)", "object": "Object (O)", "start": "Start (S)",
	"torch": "Torch (T)",
}

var save_dir := MapDoc.DIR
var doc: MapDoc
var view: Node2D
var bar: CanvasLayer
var strip: PanelContainer
var bar_row: HBoxContainer
var new_button: Button
var open_menu: MenuButton
var save_button: Button
var save_as_button: Button
## Stage 5: the two buttons that ship the map — Play (the real game on it) and
## Add to New game list (data/maps/maps.json).
var play_button: Button
var add_list_button: Button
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
## The inspector (stage 4): its panel, and what it has picked — a cave by id
## (survives an undo that moves the caves) and an object by tile.
var panel: PanelContainer
var cave_id := ""
var object_tile := Vector2i(-1, -1)
## The biome the canvas' ground is drawn in, so a change (and its undo) redraws
## the art without moving the camera.
var _shown_biome := ""

var _status_text := ""
var _notice := ""
## Stage 6: the window layout the app last made (`layout()`), the prompt that is
## up ("overwrite" / "discard" / ""), what waits behind it, and the shipped maps
## this session has already been told it may overwrite.
var layout_size := Vector2i.ZERO
var ask: ConfirmationDialog
var _pending := ""
var _pending_save := {}
var _pending_open := ""
var _asked := {}


func _ready() -> void:
	_size_window()
	# Dusk C-editor: an exported build saves into user://maps/ (res:// is packed
	# and read-only); run from the repo the editor keeps saving data/maps/.
	save_dir = MapDoc.default_dir()
	print("map editor: ready, saving to %s" % save_dir)
	var src := save_dir if FileAccess.file_exists(save_dir + MapCatalog.DEFAULT_ID + ".json") else MapDoc.DIR
	doc = MapDoc.open(MapCatalog.DEFAULT_ID, src)
	if doc == null:
		doc = MapDoc.blank()
	doc.dir = save_dir
	_build_view()
	_build_bar()
	_bind_doc()
	if DisplayServer.get_name() != "headless":
		layout(get_window().size)


## The editor gets a usable window of its own (the game's 256 x 256 is for
## playing) that can be dragged bigger or smaller, never under MIN_SIZE; every
## resize lays the canvas, the bar, the palette and the inspector out again.
## Under --headless there is no window to size (the layout suites call `layout()`
## with a size of their own).
func _size_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var win := get_window()
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	win.borderless = false
	win.always_on_top = false
	win.unresizable = false
	win.maximize_disabled = false
	win.min_size = MIN_SIZE
	DisplayServer.window_set_size(WINDOW_SIZE)
	layout(WINDOW_SIZE)
	if not win.size_changed.is_connected(_on_window_resized):
		win.size_changed.connect(_on_window_resized)


func _on_window_resized() -> void:
	if DisplayServer.get_name() == "headless":
		return
	layout(get_window().size)


## Lay the whole window out for `size` (stage 6): the bar spans the top, the
## palette hangs under its left end, the inspector is PANEL_WIDTH wide on the
## right, and the canvas takes what is left, with the camera clamped to the map.
## One function, so a suite can lay the editor out at 960 x 720, 1268 x 1064 or
## 1920 x 1080 in the headless window (which has no real size of its own).
func layout(size: Vector2i) -> void:
	layout_size = size
	var w := float(size.x)
	var h := float(size.y)
	var pad := float(BAR_PAD)
	if strip != null:
		_place(strip, Vector2.ZERO, Vector2(w, BAR_HEIGHT))
	if palette != null:
		palette.size = palette.get_combined_minimum_size()
		palette.position = Vector2(pad, BAR_HEIGHT)
	if panel != null:
		_place(panel, Vector2(w - float(PANEL_WIDTH) - pad, BAR_HEIGHT),
			Vector2(float(PANEL_WIDTH), maxf(0.0, h - BAR_HEIGHT - pad)))
	if save_as_box != null:
		_place(save_as_box, Vector2((w - save_as_box.get_combined_minimum_size().x) / 2.0,
			BAR_HEIGHT + pad), save_as_box.get_combined_minimum_size())
	if view != null:
		view.view_size = Vector2(w, h)
		view.inset_left = (palette.position.x + palette.size.x + pad) if palette != null else 0.0
		view.inset_right = float(PANEL_WIDTH) + pad * 2.0
		view.set_origin(view.origin)


## Put a control at `at` with `size`, free of its anchors (so a laid-out size
## holds in the 256 px headless window too).
func _place(c: Control, at: Vector2, size: Vector2) -> void:
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 0.0
	c.anchor_bottom = 0.0
	c.offset_left = at.x
	c.offset_top = at.y
	c.offset_right = at.x + size.x
	c.offset_bottom = at.y + size.y


## Back to the window the headless suite drives: anchors as they were built, no
## insets, the real viewport as the canvas.
func layout_reset() -> void:
	layout_size = Vector2i.ZERO
	if view != null:
		view.view_size = Vector2.ZERO
		view.inset_left = 0.0
		view.inset_right = 0.0
		view.set_origin(view.origin)
	if panel != null:
		panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		panel.offset_left = -(float(PANEL_WIDTH) + float(BAR_PAD))
		panel.offset_right = -float(BAR_PAD)
		panel.offset_top = BAR_HEIGHT
		panel.offset_bottom = -float(BAR_PAD)
	if strip != null:
		strip.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	if palette != null:
		palette.size = palette.get_combined_minimum_size()
		palette.position = Vector2(float(BAR_PAD), BAR_HEIGHT)
	if save_as_box != null:
		save_as_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		save_as_box.offset_top = BAR_HEIGHT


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
	strip = PanelContainer.new()
	strip.name = "Strip"
	bar.add_child(strip)
	var style := StyleBoxFlat.new()
	style.bg_color = DuskColours.OUTLINE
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
	play_button = _bar_button("Play")
	play_button.pressed.connect(_on_play)
	add_list_button = _bar_button("Add to New game list")
	add_list_button.pressed.connect(_on_add_to_list)
	# Dusk C-editor: in an export the player's maps are listed from
	# user://maps/ already, so there is no separate list to add them to.
	add_list_button.visible = not MapDoc.user_saves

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
	save_as_box.offset_top = BAR_HEIGHT
	save_as_box.visible = false
	_build_ask()
	_build_palette()
	_build_panel()
	_refresh_open_menu()
	_refresh_ship_buttons()


## The one ConfirmationDialog the editor asks with (stage 6): over a shipped
## map's file before it is overwritten, and before New / Open throw unsaved
## changes away. `prompt_pending()` says which question is up.
func _build_ask() -> void:
	ask = ConfirmationDialog.new()
	ask.name = "Ask"
	ask.title = "Map editor"
	ask.dialog_autowrap = true
	ask.confirmed.connect(_on_ask_yes)
	ask.canceled.connect(_on_ask_no)
	add_child(ask)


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
		b.add_theme_font_size_override("font_size", 10)   # 7 tools + the type row fit a 256 px window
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
	_sync_insets()


## The panel down the right: the inspector, on the bar's CanvasLayer so a click
## on it never reaches the canvas (stage 4).
func _build_panel() -> void:
	panel = EditorPanelScript.new()
	panel.name = "Inspector"
	bar.add_child(panel)
	panel.setup(self)
	panel.refresh()
	_sync_insets()


## The camera keeps the map between the palette and the panel in the real
## window (the headless suite's 256 px window has no room for either: 0 there).
## When `layout()` has laid the window out, its insets stand.
func _sync_insets() -> void:
	if view == null or DisplayServer.get_name() == "headless" or layout_size != Vector2i.ZERO:
		return
	if palette == null or panel == null:
		return
	view.inset_left = palette.position.x + palette.size.x + BAR_PAD
	view.inset_right = PANEL_WIDTH + BAR_PAD * 2
	view.set_origin(view.origin)


func _on_tool_button(t: String) -> void:
	select_tool(t)


func _on_type_button(t: String) -> void:
	select_object_type(t)


# --- the editor's keys -------------------------------------------------------

## W / R / E / C / O / S pick a tool; Ctrl+Z undo, Ctrl+Y and Ctrl+Shift+Z redo.
## Stage 6 adds the bar's own shortcuts: Ctrl+S Save, Ctrl+Shift+S Save as,
## Ctrl+N New, Ctrl+O the Open menu, F5 Play. They call the same functions the
## buttons do, so the prompts apply, and none of them acts while a text field in
## the inspector has the keyboard (its own Ctrl+Z / typing stay its own). The
## player's game keys are untouched: this scene never runs in the game.
func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey) or not e.pressed or e.echo:
		return
	if _text_focused():
		return
	var k: Key = e.keycode
	if e.ctrl_pressed:
		if k == KEY_Z and not e.shift_pressed:
			undo()
		elif k == KEY_Y or (k == KEY_Z and e.shift_pressed):
			redo()
		elif k == KEY_S:
			if e.shift_pressed:
				_on_save_as()
			else:
				_on_save()
		elif k == KEY_N:
			_on_new()
		elif k == KEY_O:
			open_menu.show_popup()
		return
	if k == KEY_F5:
		_on_play()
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
		KEY_T:
			select_tool("torch")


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
## camera move, no rebuilt TerrainView), the inspector shows the document again
## and the status line's counts follow.
func _after_change() -> void:
	_notice = ""
	_sync_biome()
	_sync_selection()
	if view != null:
		view.refresh()
	refresh_panel()
	refresh_status()
	_refresh_ship_buttons()


## The inspector edited the document (MapDoc took it): everything catches up.
func on_doc_edited() -> void:
	_after_change()


## The panel said why it refused: the note rides on the status line.
func notice(text: String) -> void:
	_notice = text
	refresh_status()


func refresh_panel() -> void:
	if panel != null:
		panel.refresh()


## The ground follows the biome (a change, its undo, or another map): redraw the
## canvas' art in the document's biome, keeping the camera and the zoom.
func _sync_biome() -> void:
	if view == null or doc == null:
		return
	if _shown_biome != doc.biome():
		_shown_biome = doc.biome()
		view.refresh_art()


## The picks: a cave that is no longer there is dropped (an undo can take it
## away), an object too; the canvas outlines what is picked.
func _sync_selection() -> void:
	if doc == null:
		return
	if cave_index() < 0:
		cave_id = ""
	if object_tile.x >= 0 and (object_tile.y < 0 or doc.object_at(object_tile) < 0):
		object_tile = Vector2i(-1, -1)
	if view != null:
		view.selected_cave_id = cave_id
		view.selected_object_tile = object_tile
		view.refresh_selection()


## The picked cave's index now; -1 when nothing is picked or it is gone.
func cave_index() -> int:
	if doc == null or cave_id == "":
		return -1
	for i in doc.caves().size():
		if str(doc.caves()[i].get("id", "")) == cave_id:
			return i
	return -1


func selected_cave_id() -> String:
	return cave_id if cave_index() >= 0 else ""


## Pick cave `i` (the inspector's list, a click with the Cave tool, or a new
## cave); -1 or a missing cave clears the pick.
func select_cave(i: int) -> void:
	if doc == null:
		return
	if i >= 0 and i < doc.caves().size() and str(doc.caves()[i].get("id", "")) != "":
		cave_id = str(doc.caves()[i].get("id", ""))
	else:
		cave_id = ""
	_sync_selection()
	refresh_panel()
	refresh_status()


## Pick object `i`: the view goes to it, the canvas outlines it.
func select_object_at(i: int) -> void:
	if doc == null or i < 0 or i >= doc.objects().size():
		return
	var tl: Array = doc.objects()[i].get("tile", [])
	if tl.size() < 2:
		return
	object_tile = Vector2i(int(tl[0]), int(tl[1]))
	_sync_selection()
	if view != null:
		view.centre_on_tile(object_tile)
	refresh_panel()
	refresh_status()


## The inspector's problem click: the view moves to the tile, marked, zoom kept.
func jump_to_tile(t: Vector2i) -> void:
	if view == null:
		return
	view.centre_on_tile(t)
	view.mark_tile = t
	view.refresh_selection()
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
			var there := doc.cave_at(t)
			if there >= 0:
				select_cave(there)          # stage 4: a click selects it
				return
			var made := doc.add_cave(t)
			if made < 0:
				_notice = _why_not_cave(t)
			else:
				select_cave(made)           # the new cave is the selected one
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
		"torch":
			var had := doc.torch_at(t) >= 0
			if had:
				doc.remove_torch(t)
				done = true
			elif doc.toggle_torch(t):
				done = true
			else:
				_notice = _why_not_torch(t)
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


## Why a torch cannot stand at `t` (Dusk C-torches).
func _why_not_torch(t: Vector2i) -> String:
	if not doc.inside(t):
		return "a torch needs a tile inside the map"
	if doc.is_water(t) or doc.is_obstacle(t):
		return "tile %d,%d is %s: a torch needs land" % [t.x, t.y,
			"water" if doc.is_water(t) else "rock"]
	if doc.cave_at(t) >= 0:
		return "tile %d,%d has a cave on it" % [t.x, t.y]
	if doc.object_at(t) >= 0:
		return "tile %d,%d has an object on it" % [t.x, t.y]
	return "the torch was refused"



## One Open entry per map file (data/maps/ and the user's own user://maps/),
## except the maps.json index, sorted.
func _refresh_open_menu() -> void:
	var popup := open_menu.get_popup()
	popup.clear()
	for id in open_ids():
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


## Every map the editor can open: the built-in files and the good user maps.
static func open_ids() -> Array:
	var out := map_ids()
	for uid in MapCatalog.user_ids():
		if not out.has(uid):
			out.append(uid)
	return out


## Show `d` and redraw the canvas from it (open, new): the picks clear, the
## panel shows the new document.
func _bind_doc() -> void:
	cave_id = ""
	object_tile = Vector2i(-1, -1)
	_shown_biome = doc.biome() if doc != null else ""
	if view != null:
		view.mark_tile = Vector2i(-1, -1)
		view.set_doc(doc)
		view.cancel_drag()
	_sync_selection()
	_notice = ""
	refresh_panel()
	refresh_status()
	_refresh_ship_buttons()


# --- the bar ----------------------------------------------------------------

## Open <dir><id>.json. No `from_dir`: the user's own copy when the editor saves
## to user://maps/ (or the map only exists there), else the built-in data/maps/.
## False when the file is missing or not a map. The document saves into
## `save_dir` afterwards.
func open_map(id: String, from_dir := "") -> bool:
	var src := from_dir
	if src == "":
		# The user's own copy when the editor saves to user://maps/ (or the map
		# only exists there); a built-in map opens from data/maps/ in the repo.
		var order: Array = [MapDoc.DIR, save_dir, MapCatalog.user_dir]
		if MapDoc.user_saves:
			order = [save_dir, MapCatalog.user_dir, MapDoc.DIR]
		for d in order:
			if FileAccess.file_exists(str(d) + id + ".json"):
				src = str(d)
				break
		if src == "":
			src = MapDoc.DIR
	var d := MapDoc.open(id, src)
	if d == null:
		return false
	d.dir = src
	doc = d
	_bind_doc()
	return true


func _on_new() -> void:
	if doc != null and doc.dirty:
		_ask_discard("__new__")
		return
	_new_now()


func _new_now() -> void:
	doc = MapDoc.blank()
	doc.dir = save_dir
	_bind_doc()


func _on_open_id(i: int) -> void:
	var popup := open_menu.get_popup()
	if i < 0 or i >= popup.item_count:
		return
	var id := popup.get_item_text(i)
	if doc != null and doc.dirty:
		_ask_discard(id)
		return
	open_map(id)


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


## Save (as) into `to_dir` — but first, when the file it would write is one of
## the game's own maps, ask once this session: "Overwrite the shipped map
## '<id>'?". A Save as to a new id never asks.
func _save_into(to_dir: String, as_id := "") -> void:
	var target := MapDoc.slug(as_id) if as_id != "" else (doc.id() if doc != null else "")
	if target == "":
		notice("'%s' is not a usable id (a-z, 0-9, _)" % as_id)
		return
	if is_shipped(target) and not _asked.has(target):
		_pending = "overwrite"
		_pending_save = {"dir": to_dir, "as": as_id, "id": target}
		ask.dialog_text = "Overwrite the shipped map '%s'?" % target
		ask.popup_centered()
		return
	_write_now(to_dir, as_id)


## The write itself (Save, Save as, or the OK on the shipped-map prompt).
func _write_now(to_dir: String, as_id: String) -> void:
	var err := doc.save(to_dir) if as_id == "" else doc.save_as(as_id, to_dir)
	if err == "" and (MapDoc.user_saves or to_dir == MapDoc.USER_DIR):
		MapCatalog.register_user_map(doc.id())   # so a later missing-map load says which map
	_notice = "" if err == "" else err
	refresh_status()
	_refresh_ship_buttons()


# --- the prompts (stage 6) ---------------------------------------------------

## Which question is up: "overwrite", "discard" or "" for none.
func prompt_pending() -> String:
	return _pending


## Is `id` one of the game's own maps — a file in its map folder, or an id on
## its New game list? Both are read from the game's own data/maps/, never from
## wherever a suite or Play points MapCatalog (a map the editor saved into a
## user:// folder is not a shipped map, and a map just added to a user:// list
## must not start asking).
func is_shipped(id: String) -> bool:
	if str(id) == "":
		return false
	if MapDoc.user_saves:
		return false      # an export saves only into the user's own folder
	return map_ids().has(str(id)) or MapDoc.list_ids(MapDoc.DIR + "maps.json").has(str(id))


## Ask before New / Open throws unsaved changes away.
func _ask_discard(what: String) -> void:
	_pending = "discard"
	_pending_open = what
	ask.dialog_text = "Discard unsaved changes?"
	ask.popup_centered()


func _on_ask_yes() -> void:
	var kind := _pending
	_pending = ""
	if kind == "overwrite":
		var s := _pending_save
		_pending_save = {}
		_asked[str(s.get("id", ""))] = true
		_write_now(str(s.get("dir", save_dir)), str(s.get("as", "")))
	elif kind == "discard":
		var what := _pending_open
		_pending_open = ""
		if what == "__new__":
			_new_now()
		elif what != "":
			open_map(what)


func _on_ask_no() -> void:
	var kind := _pending
	_pending = ""
	_pending_save = {}
	_pending_open = ""
	if kind == "overwrite":
		notice("nothing was saved")
	elif kind == "discard":
		notice("the map was kept")


## Does a text field in the inspector have the keyboard? Then the editor's keys
## are the field's (typing, its own Ctrl+Z), not the editor's.
func _text_focused() -> bool:
	if not is_inside_tree():
		return false
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit or f is SpinBox


# --- ship it to the game (stage 5) ------------------------------------------

## Why Play / Add to New game list cannot act on this map, in the player's
## words ("" when they can). Both act on the map as SAVED: problems first, then
## unsaved changes, then a map never written into the game's own map folder.
func ship_refusal() -> String:
	if doc == null:
		return "there is no map to ship"
	var n := doc.problems().size()
	if n > 0:
		return "fix %d problem%s first" % [n, "" if n == 1 else "s"]
	if doc.dirty:
		return "save first"
	if not FileAccess.file_exists(save_dir + doc.id() + ".json"):
		return "save it in the map folder first"
	return ""


## Add is greyed out while the map is already on the New game list.
func _refresh_ship_buttons() -> void:
	if add_list_button == null:
		return
	add_list_button.disabled = doc != null and MapDoc.list_ids(MapCatalog.index).has(doc.id())


## Add the saved map to the New game page's list (data/maps/maps.json, or the
## list MapCatalog.index points at). The rest of the file is left as it was.
func _on_add_to_list() -> void:
	var why := ship_refusal()
	if why != "":
		notice(why)
		return
	if MapDoc.add_to_list(doc.id(), MapCatalog.index):
		MapCatalog.forget()          # the list is cached too
		notice("added to the New game list")
	elif MapDoc.list_ids(MapCatalog.index).has(doc.id()):
		notice("already on the list")
	else:
		notice("could not write the New game list")
	_refresh_ship_buttons()


## Play the saved map: start the real game on it, exactly as main.new_game
## starts a New game (the pending map, the session flag), with the game's own
## window back and the scene changed to main.tscn.
func _on_play() -> void:
	var why := ship_refusal()
	if why != "":
		notice(why)
		return
	_notice = ""
	MapCatalog.forget()
	MapCatalog.pending_new = doc.id()
	StartScreenScript.started_session = true
	restore_project_window()
	get_tree().change_scene_to_file("res://scenes/main.tscn")


## The window the game's project asks for (project.godot display/window/*):
## the editor took a bigger one of its own, and Play gives these values back.
func project_window() -> Dictionary:
	var mode := Window.CONTENT_SCALE_MODE_DISABLED
	match str(ProjectSettings.get_setting("display/window/stretch/mode", "disabled")):
		"canvas_items":
			mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
		"viewport":
			mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	return {
		"content_scale_mode": mode,
		"size": Vector2i(int(ProjectSettings.get_setting("display/window/size/viewport_width", 256)),
			int(ProjectSettings.get_setting("display/window/size/viewport_height", 256))),
		"borderless": bool(ProjectSettings.get_setting("display/window/size/borderless", true)),
		"always_on_top": bool(ProjectSettings.get_setting("display/window/size/always_on_top", true)),
	}


## Put the game's window back before main.tscn loads. Under --headless there is
## no window: the values `project_window()` reads are what a suite can check.
func restore_project_window() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var w := project_window()
	var win := get_window()
	win.content_scale_mode = int(w["content_scale_mode"])
	win.borderless = bool(w["borderless"])
	win.always_on_top = bool(w["always_on_top"])
	DisplayServer.window_set_size(w["size"])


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
