extends PanelContainer
## Research panel (raids + biomes chat; tree: skill tree chat): opens when the
## Research building is clicked (no tool in hand). Fits 212 x 190 px between
## the stock bar and the toolbar. Two layouts:
##   list (research.tree false: test scripts, tier 1 only) - one row per tech:
##     icon | name / cost + time | Start button, progress bar, "Done" or "Locked"
##     plus an info line showing what the hovered tech does.
##   tree (research.tree true: the real game, 15 techs) - 3 columns (one per
##     tier) of 16 px icon tiles on a 6-row grid at each tech's "pos"
##     [col, row], joined by 1 px lines from each need (grey = need not done,
##     gold = done). Click or tap a tile to select it; the box under the tree
##     shows its name, cost + time, effect and what it still needs, with
##     Start / progress bar / Done on the right.
## Both have a status line (what is being studied, or why it is paused).
## Close: the x button, Esc, or clicking the Research building again. The
## game keeps running while it is open (research time pauses only with the
## pause menu).

signal start_pressed(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const ICON_DIR := "res://assets/sprites/icons/"
const UI_DIR := "res://assets/sprites/ui/"
const WIDTH := 212
const ROW_H := 18
const RIGHT_W := 50
const COL_BAR_BG := Color("1a1420")
const COL_BAR_EMPTY := Color("393a48")
const COL_BAR_FILL := Color("e6bf3e")
const COL_DIM := Color("81838c")
const COL_DONE := Color("7fa645")
const COL_TITLE := Color("e6bf3e")
const COL_TEXT := Color("f4efe2")
const COL_TILE_BG := Color("1a1420")
const COL_TILE_SEL := Color("393a48")
const TILE := 18            ## tree tile: 16 px icon + 1 px border
const TREE_ROWS := 6
const TREE_PITCH := 19      ## rows: 18 px tile + 1 px gap
const TREE_PAD := 8         ## tree: left/right margin of the outer columns
const INNER_W := WIDTH - 8  ## frame content width (4 px padding each side)

var research: Node              ## research.gd
var economy: Economy
var rows: Dictionary = {}       ## tech id -> {"start": Button, "bar": Control, "state": Label, "cost": Label}
var status: Label
var info: Label
var close_button: Button
var _hover := ""
## Tree layout only:
var tree_area: Control          ## draws the lines; the tiles are its children
var tiles: Dictionary = {}      ## tech id -> Button
var selected := ""              ## tech shown in the detail box
var detail_name: Label
var detail_cost: Label
var detail_info: Label
var detail_why: Label           ## what it still needs / why it can't start
var detail_start: Button
var detail_bar: Control
var detail_state: Label


func build(p_research: Node, p_economy: Economy, top: float) -> void:
	research = p_research
	economy = p_economy
	name = "ResearchPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 4, 3))
	custom_minimum_size = Vector2(WIDTH, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UiKit.label("Research")
	title.add_theme_color_override("font_color", COL_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	close_button = _small_button("x")
	close_button.custom_minimum_size = Vector2(11, 10)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	status = UiKit.label("")
	status.clip_text = true
	v.add_child(status)
	if research.get("tree"):
		# The tree needs the height: the status line takes the title's place.
		title.visible = false
		status.reparent(head)
		head.move_child(status, 0)
		status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status.add_theme_color_override("font_color", COL_TITLE)
		_build_tree(v)
	else:
		for t in research.techs:
			v.add_child(_row(t))
	info = UiKit.label("")
	info.add_theme_color_override("font_color", COL_DIM)
	info.clip_text = true
	info.visible = not research.get("tree")
	v.add_child(info)
	position = Vector2(roundf((256 - WIDTH) / 2.0), top)
	refresh()


func _row(t: Dictionary) -> Control:
	var id := str(t.id)
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, ROW_H)
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.mouse_entered.connect(func(): _hover = id)
	var icon := TextureRect.new()
	var p := ICON_DIR + str(t.get("icon", id)) + ".png"
	icon.texture = load(p) if ResourceLoader.exists(p) else null
	icon.custom_minimum_size = Vector2(16, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(icon)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nm := UiKit.label(str(t.name))
	var cost := UiKit.label("%s  %ds" % [economy.amounts_text(t.cost), int(t.get("seconds", 30))])
	cost.add_theme_color_override("font_color", COL_DIM)
	text.add_child(nm)
	text.add_child(cost)
	h.add_child(text)
	# Right column: exactly one of Start / progress bar / "Done" / "Locked",
	# centred in a fixed 50 x 18 box so every row lines up.
	var right := CenterContainer.new()
	right.custom_minimum_size = Vector2(RIGHT_W, ROW_H)
	# PASS lets the Start button inside this container receive mouse clicks.
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(right)
	var start := _small_button("Start")
	start.custom_minimum_size = Vector2(RIGHT_W - 6, 11)
	start.pressed.connect(func(): start_pressed.emit(id))
	start.mouse_entered.connect(func(): _hover = id)
	right.add_child(start)
	var bar := Control.new()
	bar.custom_minimum_size = Vector2(RIGHT_W - 6, 4)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(func(): _draw_bar(bar))
	right.add_child(bar)
	var state := UiKit.label("")
	state.custom_minimum_size = Vector2(RIGHT_W - 6, 0)
	state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(state)
	rows[id] = {"start": start, "bar": bar, "state": state, "cost": cost, "name": nm}
	return h


func _draw_bar(bar: Control) -> void:
	var r := Rect2(Vector2.ZERO, bar.size)
	bar.draw_rect(r.grow(1), COL_BAR_BG)
	bar.draw_rect(r, COL_BAR_EMPTY)
	var w := roundi(bar.size.x * research.progress())
	if w > 0:
		bar.draw_rect(Rect2(Vector2.ZERO, Vector2(w, bar.size.y)), COL_BAR_FILL)


func _small_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 8)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color("f4efe2"))
	b.add_theme_color_override("font_disabled_color", COL_DIM)
	for k in [["normal", "button.png"], ["hover", "button_hover.png"], ["pressed", "button_pressed.png"],
			["disabled", "button.png"]]:
		var sb := UiKit.tex_box(k[1], 3, 2, 0)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		b.add_theme_stylebox_override(k[0], sb)
	return b


func open() -> void:
	visible = true
	if tree_area and (selected == "" or research.is_done(selected)):
		selected = _default_selection()
	refresh()


func close() -> void:
	visible = false
	_hover = ""


func is_open() -> bool:
	return visible


func _process(_delta: float) -> void:
	if visible:
		refresh()


## Row (or tile) states, status line and info line from research.gd.
func refresh() -> void:
	if research == null:
		return
	_refresh_status()
	if tree_area:
		_refresh_tree()
		return
	for id in rows:
		var r: Dictionary = rows[id]
		var start: Button = r.start
		var state: Label = r.state
		var bar: Control = r.bar
		var why: String = research.can_start(id)
		var done: bool = research.is_done(id)
		var studying: bool = research.current == id
		var locked: bool = not research.missing_needs(id).is_empty()
		# Keep these assignments idempotent: hiding then showing Start on every
		# frame cancels a mouse press before its release can emit `pressed`.
		start.visible = not done and not studying and not locked
		bar.visible = not done and studying
		state.visible = done or (not studying and locked)
		state.remove_theme_color_override("font_color")
		if done:
			state.text = "Done"
			state.add_theme_color_override("font_color", COL_DONE)
		elif studying:
			bar.queue_redraw()
		elif locked:
			state.text = "Locked"
			state.add_theme_color_override("font_color", COL_DIM)
		else:
			start.disabled = why != ""
	var h: Dictionary = research.tech(_hover)
	if h.is_empty():
		info.text = "One at a time. Hover a tech."
	else:
		var why: String = research.can_start(_hover)
		var extra := ""
		if why != "" and why != "Done" and why != "Researching" and why != "Busy":
			extra = " (" + why + ")"
		info.text = str(h.get("info", "")) + extra


func _refresh_status() -> void:
	var cur: Dictionary = research.tech(research.current)
	if cur.is_empty():
		status.text = "Pick a tech to study" if research.has_building() else "Build a Research first"
	elif research.is_stalled():
		status.text = "%s paused: no Research building" % cur.name
	else:
		status.text = "Studying %s  %ds" % [cur.name, ceili(research.left)]


# --- Tree layout ------------------------------------------------------------------

func _build_tree(v: VBoxContainer) -> void:
	tree_area = Control.new()
	tree_area.name = "Tree"
	tree_area.custom_minimum_size = Vector2(INNER_W, TREE_ROWS * TREE_PITCH - 1)
	tree_area.mouse_filter = Control.MOUSE_FILTER_PASS
	tree_area.draw.connect(_draw_lines)
	v.add_child(tree_area)
	for t in research.techs:
		var id := str(t.id)
		var b := Button.new()
		b.name = "Tile_" + id
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(TILE, TILE)
		b.size = Vector2(TILE, TILE)
		b.position = tile_pos(t)
		b.expand_icon = false
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var p := ICON_DIR + str(t.get("icon", id)) + ".png"
		b.icon = load(p) if ResourceLoader.exists(p) else null
		b.tooltip_text = ""
		b.pressed.connect(select.bind(id))
		b.draw.connect(_draw_tile.bind(b, id))
		tree_area.add_child(b)
		tiles[id] = b
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	line.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(line)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.add_child(text)
	detail_name = UiKit.label("")
	detail_name.clip_text = true
	detail_cost = UiKit.label("")
	detail_cost.clip_text = true
	detail_cost.add_theme_color_override("font_color", COL_DIM)
	detail_info = UiKit.label("")
	detail_info.clip_text = true
	text.add_child(detail_name)
	text.add_child(detail_cost)
	text.add_child(detail_info)
	var right := CenterContainer.new()
	right.custom_minimum_size = Vector2(RIGHT_W, ROW_H)
	right.mouse_filter = Control.MOUSE_FILTER_PASS
	right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(right)
	detail_start = _small_button("Start")
	detail_start.custom_minimum_size = Vector2(RIGHT_W - 6, 11)
	detail_start.pressed.connect(func(): if selected != "": start_pressed.emit(selected))
	right.add_child(detail_start)
	detail_bar = Control.new()
	detail_bar.custom_minimum_size = Vector2(RIGHT_W - 6, 4)
	detail_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail_bar.draw.connect(func(): _draw_bar(detail_bar))
	right.add_child(detail_bar)
	detail_state = UiKit.label("")
	detail_state.custom_minimum_size = Vector2(RIGHT_W - 6, 0)
	detail_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	right.add_child(detail_state)
	detail_why = UiKit.label("")
	detail_why.clip_text = true
	detail_why.add_theme_color_override("font_color", COL_DIM)
	v.add_child(detail_why)
	selected = _default_selection()


## Top-left of tech `t`'s tile inside the tree area, from its "pos" [col, row].
func tile_pos(t: Dictionary) -> Vector2:
	var p: Array = t.get("pos", [0, 0])
	var col_step := float(INNER_W - 2 * TREE_PAD - TILE) / 2.0
	return Vector2(roundf(TREE_PAD + int(p[0]) * col_step), int(p[1]) * TREE_PITCH)


## Select tech `id` (a tile click or tap): the detail box shows it.
func select(id: String) -> void:
	if research.tech(id).is_empty():
		return
	selected = id
	refresh()
	for b in tiles.values():
		b.queue_redraw()


## On opening: the tech being studied, else the first that can start, else
## the first not done yet.
func _default_selection() -> String:
	if research.current != "":
		return research.current
	var first_open := ""
	for t in research.techs:
		var id := str(t.id)
		if research.can_start(id) == "":
			return id
		if first_open == "" and not research.is_done(id):
			first_open = id
	if first_open != "":
		return first_open
	return str(research.techs[0].id) if not research.techs.is_empty() else ""


## A tile's state: "done", "studying", "open" (all needs done) or "locked".
func tile_state(id: String) -> String:
	if research.is_done(id):
		return "done"
	if research.current == id:
		return "studying"
	return "open" if research.missing_needs(id).is_empty() else "locked"


func _refresh_tree() -> void:
	for id in tiles:
		var b: Button = tiles[id]
		var st := tile_state(id)
		var key := st + ("*" if id == selected else "")
		if b.get_meta("look", "") != key:
			b.set_meta("look", key)
			_style_tile(b, st, id == selected)
		if st == "studying":
			b.queue_redraw()
	tree_area.queue_redraw()
	var t: Dictionary = research.tech(selected)
	if t.is_empty():
		detail_name.text = ""
		detail_cost.text = ""
		detail_info.text = "Click a tech"
		detail_why.text = ""
		detail_start.visible = false
		detail_bar.visible = false
		detail_state.visible = false
		return
	var st := tile_state(selected)
	detail_name.text = "%s  (tier %d)" % [t.name, int(t.get("tier", 1))]
	detail_name.add_theme_color_override("font_color", COL_TITLE if st == "done" else COL_TEXT)
	detail_cost.text = "%s  %ds" % [economy.amounts_text(t.cost), int(t.get("seconds", 30))]
	detail_info.text = str(t.get("info", ""))
	var why: String = research.can_start(selected)
	var miss: Array = research.missing_needs(selected)
	if st == "locked":
		detail_why.text = "Needs " + ", ".join(miss.map(func(n): return str(research.tech(str(n)).get("name", n))))
	elif st == "done":
		detail_why.text = "Researched"
	elif st == "studying":
		detail_why.text = "Researching: %ds left" % ceili(research.left)
	elif why != "":
		detail_why.text = why
	else:
		detail_why.text = "Ready: press Start"
	# Idempotent (see the list rows): Start must stay put between press and release.
	detail_start.visible = st == "open"
	detail_start.disabled = why != ""
	detail_bar.visible = st == "studying"
	if st == "studying":
		detail_bar.queue_redraw()
	detail_state.visible = st == "done" or st == "locked"
	detail_state.text = "Done" if st == "done" else "Locked"
	detail_state.add_theme_color_override("font_color", COL_DONE if st == "done" else COL_DIM)


func _style_tile(b: Button, st: String, sel: bool) -> void:
	var border := COL_DIM
	match st:
		"done":
			border = COL_TITLE
		"open", "studying":
			border = COL_TEXT
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = COL_TILE_SEL if (sel or k == "hover" or k == "pressed") else COL_TILE_BG
		sb.border_color = border
		sb.set_border_width_all(1)
		sb.set_content_margin_all(1)
		sb.anti_aliasing = false
		b.add_theme_stylebox_override(k, sb)
	b.modulate = Color(0.55, 0.55, 0.6) if st == "locked" else Color.WHITE


## Selection marker (white corners outside the tile) and the study progress
## (2 px bar along the tile's bottom edge).
func _draw_tile(b: Button, id: String) -> void:
	if id == research.current:
		var w := roundi((TILE - 2) * research.progress())
		b.draw_rect(Rect2(1, TILE - 3, TILE - 2, 2), COL_BAR_EMPTY)
		if w > 0:
			b.draw_rect(Rect2(1, TILE - 3, w, 2), COL_BAR_FILL)


## 1 px lines from each need to the tech that needs it (under the tiles).
func _draw_lines() -> void:
	for t in research.techs:
		var id := str(t.id)
		if not tiles.has(id):
			continue
		for n in t.get("needs", []):
			var nid := str(n)
			if not tiles.has(nid):
				continue
			var a: Vector2 = tiles[nid].position
			var c: Vector2 = tiles[id].position
			var col := COL_TITLE if research.is_done(nid) else COL_DIM
			if is_equal_approx(a.x, c.x):
				# Same column (Masonry -> Repair Crews, Wide Banners -> Camp
				# Diplomacy): a bracket on the outer side of the column, from
				# the middle of one tile to the middle of the other.
				var right := a.x > INNER_W / 2.0
				var edge := a.x + TILE + 0.5 if right else a.x - 0.5
				var out := edge + (3.0 if right else -3.0)
				var y1 := a.y + TILE / 2.0 + 0.5
				var y2 := c.y + TILE / 2.0 + 0.5
				tree_area.draw_line(Vector2(edge, y1), Vector2(out, y1), col, -1.0)
				tree_area.draw_line(Vector2(out, y1), Vector2(out, y2), col, -1.0)
				tree_area.draw_line(Vector2(out, y2), Vector2(edge, y2), col, -1.0)
			else:
				var from := Vector2(a.x + TILE, a.y + TILE / 2.0) + Vector2(0.5, 0.5)
				var to := Vector2(c.x - 1, c.y + TILE / 2.0) + Vector2(0.5, 0.5)
				tree_area.draw_line(from, to, col, -1.0)
	if selected != "" and tiles.has(selected):
		var r := Rect2(tiles[selected].position, Vector2(TILE, TILE)).grow(1)
		tree_area.draw_rect(Rect2(r.position.x + 0.5, r.position.y + 0.5, r.size.x - 1, r.size.y - 1), COL_TEXT, false, -1.0)
