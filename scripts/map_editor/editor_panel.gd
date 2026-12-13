extends PanelContainer
## The map editor's inspector (stage 4 of docs/MAP_EDITOR_PLAN.md): a panel down
## the right of the window that shows and edits the map's own fields (id, name,
## biome, info), the selected cave's numbers, the objects and the live problems
## list, which jumps the view to a problem's tile.
##
## It never writes the document itself: every edit goes through MapDoc, then
## `app.on_doc_edited()` refreshes the canvas, the status line and this panel. A
## refused value changes nothing, says why on the status line and is put back
## from the document by `refresh()`.
##
## The fields take the keyboard (typing W in a name never picks a tool, and
## Ctrl+Z in a field is the field's own undo); Escape leaves a field. The panel
## swallows its own clicks and scroll, so nothing reaches the canvas under it.

const WIDTH := 300
const HEAD_COLOR := "f4efe2"      ## palette white
const TEXT_COLOR := "b8b2bd"      ## palette grey1, for the small captions

const ProblemListScript := preload("res://scripts/map_editor/problem_list.gd")
const MinimapScript := preload("res://scripts/map_editor/minimap.gd")

## The editor app (editor_app.gd); it owns the one MapDoc and the canvas.
var app: Node
var scroll: ScrollContainer
var col: VBoxContainer
## Set while `refresh()` writes the fields, so a SpinBox's value_changed or a
## field losing focus during it never commits.
var _refreshing := false
## The cave whose numbers the fields show ("" = none).
var _shown_cave_id := ""

# --- map ---------------------------------------------------------------------
var id_input: LineEdit
var name_input: LineEdit
var biome_option: OptionButton
var info_input: LineEdit

# --- the selected cave -------------------------------------------------------
var cave_list: ItemList
var cave_box: VBoxContainer
var cave_id_input: LineEdit
var cave_name_input: LineEdit
var waves_input: LineEdit
var spawn_spin: SpinBox
var leash_spin: SpinBox
var reward_spins := {}            ## resource id -> SpinBox
var dungeon_option: OptionButton
var dungeon_name_input: LineEdit
var delete_button: Button

# --- objects -----------------------------------------------------------------
var object_list: ItemList
var remove_object_button: Button

# --- problems ----------------------------------------------------------------
var problem_list: Control
var no_problems: Label
# --- the minimap (stage 6) ---------------------------------------------------
var minimap: Control


## Build the panel for `a` (called by the app once the panel is in the tree).
func setup(a: Node) -> void:
	app = a
	name = "Inspector"
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1a1420")
	style.set_content_margin_all(6)
	style.border_width_left = 2
	style.border_color = Color(0, 0, 0, 0.6)
	add_theme_stylebox_override("panel", style)
	set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -(float(app.PANEL_WIDTH) + float(app.BAR_PAD))
	offset_right = -float(app.BAR_PAD)
	offset_top = 40.0
	offset_bottom = -float(app.BAR_PAD)
	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.focus_mode = Control.FOCUS_NONE
	add_child(scroll)
	col = VBoxContainer.new()
	col.name = "Column"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(col)
	_build_map()
	_build_caves()
	_build_objects()
	_build_problems()


# --- building the sections ---------------------------------------------------

func _heading(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color(HEAD_COLOR))
	col.add_child(l)


func _caption(parent: Control, text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 9)
	l.add_theme_color_override("font_color", Color(TEXT_COLOR))
	parent.add_child(l)


func _line_into(parent: Control, caption: String) -> LineEdit:
	_caption(parent, caption)
	var le := LineEdit.new()
	le.name = caption.split(" ")[0].capitalize()
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	le.gui_input.connect(_on_field_gui.bind(le))
	parent.add_child(le)
	return le


func _spin_into(parent: Control, caption: String, low: int, high: int) -> SpinBox:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var l := Label.new()
	l.text = caption
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", Color(TEXT_COLOR))
	l.custom_minimum_size = Vector2(96, 0)
	row.add_child(l)
	var sb := SpinBox.new()
	sb.name = caption.capitalize()
	sb.min_value = low
	sb.max_value = high
	sb.step = 1
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sb)
	return sb


func _button_into(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.name = text.replace(" ", "")
	b.focus_mode = Control.FOCUS_NONE
	parent.add_child(b)
	return b


func _option_into(parent: Control, ids: Array) -> OptionButton:
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for id in ids:
		ob.add_item(str(id))
	parent.add_child(ob)
	return ob


func _build_map() -> void:
	_heading("Map")
	id_input = _line_into(col, "id (a-z, 0-9, _)")
	name_input = _line_into(col, "name")
	_caption(col, "biome")
	biome_option = _option_into(col, MapDoc.biome_ids())
	info_input = _line_into(col, "info")
	id_input.text_submitted.connect(func(t: String) -> void: _commit_map("id", t))
	name_input.text_submitted.connect(func(t: String) -> void: _commit_map("name", t))
	info_input.text_submitted.connect(func(t: String) -> void: _commit_map("info", t))
	id_input.focus_exited.connect(func() -> void: _commit_map("id", id_input.text))
	name_input.focus_exited.connect(func() -> void: _commit_map("name", name_input.text))
	info_input.focus_exited.connect(func() -> void: _commit_map("info", info_input.text))
	biome_option.item_selected.connect(_on_biome)


func _build_caves() -> void:
	_heading("Cave")
	cave_list = ItemList.new()
	cave_list.name = "Caves"
	cave_list.custom_minimum_size = Vector2(0, 78)
	cave_list.item_selected.connect(_on_cave_selected)
	col.add_child(cave_list)
	cave_box = VBoxContainer.new()
	cave_box.name = "CaveFields"
	cave_box.visible = false
	col.add_child(cave_box)
	cave_id_input = _line_into(cave_box, "cave id")
	cave_name_input = _line_into(cave_box, "cave name")
	waves_input = _line_into(cave_box, "waves (3, 4, 5)")
	spawn_spin = _spin_into(cave_box, "spawn_radius", 1, 99)
	leash_spin = _spin_into(cave_box, "leash_radius", 1, 99)
	for r in MapDoc.REWARDS:
		reward_spins[str(r)] = _spin_into(cave_box, str(r), 0, 99999)
	_caption(cave_box, "dungeon")
	dungeon_option = _option_into(cave_box, MapDoc.dungeon_ids())
	dungeon_name_input = _line_into(cave_box, "dungeon_name")
	delete_button = _button_into(cave_box, "Delete cave")
	cave_id_input.text_submitted.connect(func(t: String) -> void: _commit_cave_text("id", t))
	cave_name_input.text_submitted.connect(func(t: String) -> void: _commit_cave_text("name", t))
	dungeon_name_input.text_submitted.connect(func(t: String) -> void: _commit_cave_text("dungeon_name", t))
	cave_id_input.focus_exited.connect(func() -> void: _commit_cave_text("id", cave_id_input.text))
	cave_name_input.focus_exited.connect(func() -> void: _commit_cave_text("name", cave_name_input.text))
	dungeon_name_input.focus_exited.connect(func() -> void: _commit_cave_text("dungeon_name", dungeon_name_input.text))
	waves_input.text_submitted.connect(func(_t: String) -> void: _commit_waves())
	waves_input.focus_exited.connect(_commit_waves)
	spawn_spin.value_changed.connect(func(v: float) -> void: _commit_cave_number("spawn_radius", v))
	leash_spin.value_changed.connect(func(v: float) -> void: _commit_cave_number("leash_radius", v))
	for r in MapDoc.REWARDS:
		reward_spins[str(r)].value_changed.connect(func(v: float) -> void: _commit_reward(str(r), v))
	dungeon_option.item_selected.connect(_on_dungeon)
	delete_button.pressed.connect(_on_delete)


func _build_objects() -> void:
	_heading("Objects")
	object_list = ItemList.new()
	object_list.name = "ObjectList"
	object_list.custom_minimum_size = Vector2(0, 66)
	object_list.item_selected.connect(_on_object_selected)
	col.add_child(object_list)
	remove_object_button = _button_into(col, "Remove")
	remove_object_button.pressed.connect(_on_remove_object)


func _build_problems() -> void:
	_heading("Problems")
	no_problems = Label.new()
	no_problems.text = "No problems"
	no_problems.add_theme_font_size_override("font_size", 10)
	no_problems.add_theme_color_override("font_color", Color(TEXT_COLOR))
	col.add_child(no_problems)
	problem_list = ProblemListScript.new()
	problem_list.custom_minimum_size = Vector2(0, 96)
	problem_list.item_selected.connect(_on_problem_selected)
	col.add_child(problem_list)
	_build_minimap()


## The small picture of the whole map at the bottom of the inspector (stage 6).
func _build_minimap() -> void:
	_heading("Overview")
	minimap = MinimapScript.new()
	minimap.name = "Minimap"
	col.add_child(minimap)
	minimap.app = app


## Escape gives the keyboard back to the editor (so W / R / ... and Ctrl+Z work
## again); Enter is the LineEdit's own commit.
func _on_field_gui(e: InputEvent, le: LineEdit) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		le.release_focus()
		le.accept_event()


# --- showing the document ----------------------------------------------------

## Show the document's values. Called after every change (a paint, a place, a
## commit, undo, redo, open, new), after a refusal and after a selection change.
func refresh() -> void:
	if app == null or app.doc == null:
		return
	_refreshing = true
	var d: MapDoc = app.doc
	id_input.text = d.id()
	name_input.text = d.name()
	biome_option.select(d.biome_ids().find(d.biome()))
	info_input.text = str(d.data.get("info", ""))
	_refresh_caves(d)
	_refresh_objects(d)
	_refresh_problems(d)
	if minimap != null:
		minimap.refresh()
	_refreshing = false


func _refresh_caves(d: MapDoc) -> void:
	cave_list.clear()
	for i in d.caves().size():
		var c: Dictionary = d.caves()[i]
		var tl: Array = c.get("tile", [0, 0])
		cave_list.add_item("%s  %d,%d" % [str(c.get("id", "")),
			int(tl[0]) if tl.size() > 1 else 0, int(tl[1]) if tl.size() > 1 else 0])
	var i: int = app.cave_index()
	if i < 0:
		_shown_cave_id = ""
		cave_box.visible = false
		cave_id_input.text = ""
		cave_name_input.text = ""
		waves_input.text = ""
		spawn_spin.set_value_no_signal(1)
		leash_spin.set_value_no_signal(1)
		for r in MapDoc.REWARDS:
			reward_spins[str(r)].set_value_no_signal(0)
		dungeon_option.select(-1)
		dungeon_name_input.text = ""
		return
	cave_box.visible = true
	cave_list.select(i)
	var c: Dictionary = d.caves()[i]
	_shown_cave_id = str(c.get("id", ""))
	cave_id_input.text = str(c.get("id", ""))
	cave_name_input.text = str(c.get("name", ""))
	waves_input.text = waves_text(c.get("waves", []))
	spawn_spin.set_value_no_signal(int(c.get("spawn_radius", 1)))
	leash_spin.set_value_no_signal(int(c.get("leash_radius", 1)))
	var rw: Dictionary = c.get("reward", {})
	for r in MapDoc.REWARDS:
		reward_spins[str(r)].set_value_no_signal(int(rw.get(str(r), 0)))
	dungeon_option.select(MapDoc.dungeon_ids().find(str(c.get("dungeon", ""))))
	dungeon_name_input.text = str(c.get("dungeon_name", ""))


func _refresh_objects(d: MapDoc) -> void:
	object_list.clear()
	for i in d.objects().size():
		var o: Dictionary = d.objects()[i]
		var tl: Array = o.get("tile", [0, 0])
		object_list.add_item("%s %d,%d" % [str(o.get("type", "")),
			int(tl[0]) if tl.size() > 1 else 0, int(tl[1]) if tl.size() > 1 else 0])
		if tl.size() > 1 and Vector2i(int(tl[0]), int(tl[1])) == app.object_tile:
			object_list.select(i)


func _refresh_problems(d: MapDoc) -> void:
	var pl: Array = d.problem_list()
	problem_list.clear()
	for p in pl:
		problem_list.add_item(str(p.get("text", "")))
	no_problems.visible = pl.is_empty()
	problem_list.visible = not pl.is_empty()


## "3, 4, 5" for a cave's waves.
static func waves_text(list) -> String:
	var out: Array = []
	for w in list:
		out.append(str(int(w)))
	return ", ".join(out)


## [3, 4, 5] from "3, 4, 5"; [] when any part is not a whole number of at least 1.
static func parse_waves(text: String) -> Array:
	var out: Array = []
	for part in text.split(","):
		var s := part.strip_edges()
		if not s.is_valid_int() or int(s) < 1:
			return []
		out.append(int(s))
	return out


# --- edits: MapDoc is the only writer ---------------------------------------

func _commit_map(key: String, text: String) -> void:
	if _refreshing or app == null or app.doc == null:
		return
	var d: MapDoc = app.doc
	var old := str(d.data.get(key, ""))
	var effective := MapDoc.slug(text) if key == "id" else text
	if effective == old:
		refresh()                     # the value it already has: no undo step
		return
	if d.set_field(key, text):
		app.on_doc_edited()
		return
	if key == "id":
		app.notice("the map's id needs at least one letter or number (a-z, 0-9, _)")
	else:
		app.notice("the editor refused that %s" % key)
	refresh()


func _on_biome(i: int) -> void:
	if _refreshing or app == null or app.doc == null:
		return
	var ids: Array = MapDoc.biome_ids()
	if i < 0 or i >= ids.size():
		return
	var want := str(ids[i])
	if app.doc.biome() == want:
		refresh()
		return
	if app.doc.set_field("biome", want):
		app.on_doc_edited()           # the app redraws the ground, camera still
	else:
		app.notice("the editor refused the biome '%s'" % want)
		refresh()


## The cave the fields show is still the one the app selected (a stale field
## losing focus after a selection change must not edit another cave).
func _cave_now() -> int:
	if _refreshing or app == null or app.doc == null or _shown_cave_id == "":
		return -1
	if app.selected_cave_id() != _shown_cave_id:
		return -1
	return app.cave_index()


func _commit_cave_text(key: String, text: String) -> void:
	var i := _cave_now()
	if i < 0:
		return
	var d: MapDoc = app.doc
	var old := str(d.caves()[i].get(key, ""))
	if key == "id":
		var slug := MapDoc.slug(text)
		if slug == old:
			refresh()
			return
		if not d.set_cave(i, "id", text):
			if slug == "":
				app.notice("a cave's id needs at least one letter or number (a-z, 0-9, _)")
			else:
				app.notice("another cave already has the id '%s'" % slug)
			refresh()
			return
		app.select_cave(i)            # the selection follows the new id
		app.on_doc_edited()
		return
	if text == old:
		refresh()
		return
	if d.set_cave(i, key, text):
		app.on_doc_edited()
	else:
		app.notice("the editor refused that %s" % key)
		refresh()


func _commit_waves() -> void:
	var i := _cave_now()
	if i < 0:
		return
	var d: MapDoc = app.doc
	var want := parse_waves(waves_input.text)
	if want.is_empty():
		app.notice("waves are whole numbers of at least 1, like 3, 4, 5")
		refresh()
		return
	if want == d.caves()[i].get("waves", []):
		refresh()
		return
	if d.set_cave(i, "waves", want):
		app.on_doc_edited()
	else:
		app.notice("the editor refused those waves")
		refresh()


func _commit_cave_number(key: String, v: float) -> void:
	var i := _cave_now()
	if i < 0:
		return
	var d: MapDoc = app.doc
	if int(d.caves()[i].get(key, 0)) == int(v):
		return
	if d.set_cave(i, key, int(v)):
		app.on_doc_edited()
	else:
		app.notice("the editor refused that %s" % key)
		refresh()


func _commit_reward(resource: String, v: float) -> void:
	var i := _cave_now()
	if i < 0:
		return
	var d: MapDoc = app.doc
	var rw: Dictionary = d.caves()[i].get("reward", {}).duplicate()
	if int(rw.get(resource, 0)) == int(v):
		return
	rw[resource] = int(v)
	if d.set_cave(i, "reward", rw):
		app.on_doc_edited()
	else:
		app.notice("the editor refused that reward")
		refresh()


func _on_dungeon(i: int) -> void:
	var at := _cave_now()
	if at < 0:
		return
	var ids: Array = MapDoc.dungeon_ids()
	if i < 0 or i >= ids.size():
		return
	var d: MapDoc = app.doc
	if str(d.caves()[at].get("dungeon", "")) == str(ids[i]):
		refresh()
		return
	if d.set_cave(at, "dungeon", str(ids[i])):
		app.on_doc_edited()
	else:
		app.notice("the editor refused that dungeon")
		refresh()


func _on_delete() -> void:
	var i: int = app.cave_index() if app != null and app.doc != null else -1
	if i < 0:
		return
	if app.doc.remove_cave(i):
		app.on_doc_edited()


# --- the lists ---------------------------------------------------------------

func _on_cave_selected(i: int) -> void:
	if _refreshing or app == null:
		return
	app.select_cave(i)


func _on_object_selected(i: int) -> void:
	if _refreshing or app == null:
		return
	app.select_object_at(i)


func _on_remove_object() -> void:
	if app == null or app.doc == null:
		return
	var t: Vector2i = app.object_tile
	if t.x < 0 or t.y < 0:
		return
	if app.doc.remove_object_at(t):
		app.on_doc_edited()


## A problem: the view goes to its tile (marked), or the map field it names gets
## the keyboard; a problem with neither does nothing.
func _on_problem_selected(i: int) -> void:
	if _refreshing or app == null or app.doc == null:
		return
	var pl: Array = app.doc.problem_list()
	if i < 0 or i >= pl.size():
		return
	var p: Dictionary = pl[i]
	var field := str(p.get("field", ""))
	if field == "id":
		id_input.grab_focus()
		id_input.select_all()
		return
	if field == "name":
		name_input.grab_focus()
		name_input.select_all()
		return
	if field == "biome":
		biome_option.grab_focus()
		return
	var tile: Vector2i = p.get("tile", Vector2i(-1, -1))
	if tile.x >= 0 and tile.y >= 0:
		app.jump_to_tile(tile)
