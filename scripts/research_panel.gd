extends PanelContainer
## Research panel (raids + biomes chat): opens when the Research building is
## clicked (no tool in hand). Fits the 256 px window between the stock bar
## and the toolbar. Three tabs, Tier 1 / 2 / 3 (tech tree chat; a tier 2 or 3
## tech needs two techs of the tiers before it). One row per tech
## (data/techs.json), one line each (Dusk B-uiclear):
##   icon | name  cost + time | Start button, progress bar, "Done" or "Locked"
## (a locked tech's prerequisites show on its hover line), plus ONE line that
## says what is being studied (or why it is paused) and shows what the hovered
## tech does. Close: the x button, Esc, or clicking the Research building again.
## A click on the panel's empty background closes it and is eaten. The game
## keeps running while it is open (research time pauses only with the pause menu).

signal start_pressed(id: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const ICON_DIR := "res://assets/sprites/icons/"
## 236 (was 212): the widest locked row, "Needs Better Farms + Lookouts", is 156 px in
## Pixelify Sans 10 and the text column is WIDTH - 80.
const WIDTH := 236
const ROW_H := 16
const RIGHT_W := 50
const COL_BAR_BG := DuskColours.OUTLINE
const COL_BAR_EMPTY := DuskColours.GREY0
const COL_BAR_FILL := DuskColours.GOLD2
const COL_DIM := DuskColours.GREY2
const COL_DONE := DuskColours.GREEN4
const COL_TITLE := DuskColours.GOLD2

var research: Node              ## research.gd
var economy: Economy
var rows: Dictionary = {}       ## tech id -> {"start": Button, "bar": Control, "state": Label, "cost": Label, "row": Control, "tier": int}
var tab := 1                    ## tier shown
var tab_buttons: Dictionary = {}   ## tier -> Button
var status: Label
var info: Label
var close_button: Button
var _hover := ""
## Called on open / close (main wires the tutorial: the hint banner hides at once).
var on_visibility: Callable = Callable()
## The row under the stock bar (build's `top`): place() keeps it on every canvas.
var _top := 0.0


func build(p_research: Node, p_economy: Economy, top: float) -> void:
	research = p_research
	economy = p_economy
	name = "ResearchPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_bg_input)   # empty background: closes the panel, eaten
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
	# Tier tabs share the title row (the panel is already ~190 px tall).
	for tier in tiers():
		var tb := _small_button("")
		tb.custom_minimum_size = Vector2(36, 10)
		tb.pressed.connect(show_tier.bind(tier))
		head.add_child(tb)
		tab_buttons[tier] = tb
	close_button = _small_button("x")
	close_button.custom_minimum_size = Vector2(11, 10)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	# One line for the status (what is studied / why paused) AND the hover text of
	# the tech under the pointer (Dusk B-uiclear: they share the row, one shows).
	var line_box := Control.new()
	line_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line_box.custom_minimum_size = Vector2(0, 12)
	v.add_child(line_box)
	status = UiKit.label("")
	status.clip_text = true
	status.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line_box.add_child(status)
	info = UiKit.label("")
	info.add_theme_color_override("font_color", COL_DIM)
	info.clip_text = true
	info.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	line_box.add_child(info)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	v.add_child(list)
	for t in research.techs:
		list.add_child(_row(t))
	_top = top
	place(Vector2i(get_viewport_rect().size))
	refresh()


## Full screen stage 2: centred on the canvas's real width, its own size
## unchanged, under the stock bar. 256 x 256 gives x 10, today's place.
func place(canvas: Vector2i) -> void:
	position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)


## A click that no button or row took (the panel's padding / gaps): close the
## popup and eat the click (it must not act on the hidden map).
func _on_bg_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		close()
		accept_event()


## A click on a tech row itself: eaten, the panel stays open.
func _eat_row_click(e: InputEvent, row: Control) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		row.accept_event()


## Tiers that have techs, ascending ([1, 2, 3]).
func tiers() -> Array:
	var out: Array = []
	for t in research.techs:
		var tier := int(t.get("tier", 1))
		if not out.has(tier):
			out.append(tier)
	out.sort()
	return out


func _techs_of(tier: int) -> Array:
	return research.techs.filter(func(t): return int(t.get("tier", 1)) == tier)


func show_tier(tier: int) -> void:
	tab = tier
	_hover = ""
	refresh()


func _row(t: Dictionary) -> Control:
	var id := str(t.id)
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, ROW_H)
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.mouse_entered.connect(func(): _hover = id)
	h.mouse_exited.connect(func(): if _hover == id: _hover = "")
	h.gui_input.connect(_eat_row_click.bind(h))   # a click on a row keeps the panel open
	var icon := TextureRect.new()
	var p := ICON_DIR + str(t.get("icon", id)) + ".png"
	icon.texture = load(p) if ResourceLoader.exists(p) else null
	icon.custom_minimum_size = Vector2(16, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	h.add_child(icon)
	# One line per tech (Dusk B-uiclear): name then its cost + time, side by side.
	var nm := UiKit.label(str(t.name))
	var cost := UiKit.label("%s  %ds" % [economy.amounts_text(t.cost), int(t.get("seconds", 30))])
	cost.add_theme_color_override("font_color", COL_DIM)
	h.add_child(nm)
	h.add_child(cost)
	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.custom_minimum_size = Vector2(0, 0)
	h.add_child(spacer)
	# Right column: exactly one of Start / progress bar / "Done" / "Locked",
	# centred in a fixed 50 x 16 box so every row lines up.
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
	rows[id] = {"start": start, "bar": bar, "state": state, "cost": cost, "name": nm, "row": h,
		"tier": int(t.get("tier", 1))}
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
	b.add_theme_font_size_override("font_size", UiKit.FONT_SIZE)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, DuskColours.WHITE)
	b.add_theme_color_override("font_disabled_color", COL_DIM)
	for k in [["normal", "button.png"], ["hover", "button_hover.png"], ["pressed", "button_pressed.png"],
			["disabled", "button.png"]]:
		var sb := UiKit.tex_box(k[1], 3, 2, 0)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		b.add_theme_stylebox_override(k[0], sb)
	UiAnim.wire(b)   # D3: a 2 px press-down on every button
	return b


## "Needs Masonry + Repair Crews" (every needed tech not finished yet).
func _needs_text(id: String) -> String:
	var names: PackedStringArray = []
	for n in research.tech(id).get("needs", []):
		names.append(str(research.tech(str(n)).get("name", n)))
	return "Needs " + " + ".join(names)


func open() -> void:
	UiAnim.open_panel(self)   # D3: fades in over 0.12 s; a click still lands
	if research.current != "":
		tab = int(research.tech(research.current).get("tier", 1))
	refresh()
	if on_visibility.is_valid():
		on_visibility.call()


func close() -> void:
	visible = false
	_hover = ""
	if on_visibility.is_valid():
		on_visibility.call()


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	UiAnim.step(self, GameSpeed.real_delta(delta))   # the open fade keeps real seconds
	if visible:
		refresh()


## Row states, status line and info line from research.gd.
func refresh() -> void:
	if research == null:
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
		r.row.visible = r.tier == tab
		var cost: Label = r.cost
		cost.text = "%s  %ds" % [economy.amounts_text(research.tech(id).cost), int(research.tech(id).get("seconds", 30))]
		UiKit.sync_cost_marks(cost, str(cost.text), -1 if locked else 0,
			[] if locked else economy.cost_parts(research.tech(id).get("cost", {})))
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
	for tier in tab_buttons:
		var tb: Button = tab_buttons[tier]
		var n_done := _techs_of(tier).filter(func(t): return research.is_done(str(t.id))).size()
		tb.text = "%d: %d/%d" % [tier, n_done, _techs_of(tier).size()]
		tb.add_theme_color_override("font_color", COL_TITLE if tier == tab else DuskColours.WHITE)
	var cur: Dictionary = research.tech(research.current)
	if cur.is_empty():
		status.text = "Pick a tech to study" if research.has_building() else "Build a Research first"
	elif research.is_stalled():
		status.text = "%s paused: no Research building" % cur.name
	else:
		status.text = "Studying %s  %ds" % [cur.name, ceili(research.left)]
	# The hovered tech's line replaces the status line (one shared row).
	var hovering: bool = _hover != "" and rows.has(_hover)
	status.visible = not hovering
	info.visible = hovering
	if not hovering:
		info.text = "One at a time. Hover a tech."
	else:
		var h: Dictionary = research.tech(_hover)
		var line := str(h.get("info", ""))
		if not research.missing_needs(_hover).is_empty():
			line = _needs_text(_hover) + "  " + line   # what it needs first (the row is one line)
		else:
			var why: String = research.can_start(_hover)
			if why != "" and why != "Done" and why != "Researching" and why != "Busy":
				line += " (" + why + ")"
		info.text = line
