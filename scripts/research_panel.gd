extends PanelContainer
## Research panel (raids + biomes chat): opens when the Research building is
## clicked (no tool in hand). Fits the 256 px window between the stock bar
## and the toolbar. One row per tech (data/techs.json):
##   icon | name / cost + time | Start button, progress bar, "Done" or "Locked"
## plus a status line (what is being studied, or why it is paused) and an info
## line showing what the hovered tech does. Close: the x button, Esc, or
## clicking the Research building again. The game keeps running while it is
## open (research time pauses only with the pause menu).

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

var research: Node              ## research.gd
var economy: Economy
var rows: Dictionary = {}       ## tech id -> {"start": Button, "bar": Control, "state": Label, "cost": Label}
var status: Label
var info: Label
var close_button: Button
var _hover := ""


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
	for t in research.techs:
		v.add_child(_row(t))
	info = UiKit.label("")
	info.add_theme_color_override("font_color", COL_DIM)
	info.clip_text = true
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
	refresh()


func close() -> void:
	visible = false
	_hover = ""


func is_open() -> bool:
	return visible


func _process(_delta: float) -> void:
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
	var cur: Dictionary = research.tech(research.current)
	if cur.is_empty():
		status.text = "Pick a tech to study" if research.has_building() else "Build a Research first"
	elif research.is_stalled():
		status.text = "%s paused: no Research building" % cur.name
	else:
		status.text = "Studying %s  %ds" % [cur.name, ceili(research.left)]
	var h: Dictionary = research.tech(_hover)
	if h.is_empty():
		info.text = "One at a time. Hover a tech."
	else:
		var why: String = research.can_start(_hover)
		var extra := ""
		if why != "" and why != "Done" and why != "Researching" and why != "Busy":
			extra = " (" + why + ")"
		info.text = str(h.get("info", "")) + extra
