extends PanelContainer
## The Wolf Den's panel (WOLF_CREATURE_PLAN.md section 10.6): opens when the Den
## is tapped (main.gd _on_building_clicked) and sets the wolf's job. A small panel
## like the Research panel, centred under the stock bar, so it fits the 256 px
## canvas of the desktop and of the portrait phone layout alike, on the map and
## never over the phone deck. It adds no toolbar or deck button (the phone build
## bar stays one page).
##   Wolf Den                                  [x]
##   <form name>                     <which way it leans>
##   [ the spirit: dark ... light, marks where the forms begin and end ]
##   [ Free ][ Gather ][ Build ][ Hunt ]          (the chosen job marked)
##   [ Command ][ Back to job ]   (wolf orders, Jamie 2026-12-14: Command selects the
##                                wolf for a right click / long press on the map;
##                                Back to job ends its order, greyed out with none)
##   <what the wolf is doing now ("Order: ..." while it has one)>
## Close: its x, Esc, a second tap on the Den or a tap on another building.

signal job_picked(job: String)

const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const WIDTH := 208
const BUTTON := Vector2(40, 16)           ## a finger-size job button on the iPhone 13 too (was 47; 40 fits the words)
const ORDER_BUTTON := Vector2(96, 16)     ## Command / Back to job
const BAR_H := 5
const COL_TITLE := DuskColours.GOLD2        ## palette gold2
const COL_TEXT := DuskColours.WHITE         ## white
const COL_DIM := DuskColours.GREY2          ## grey2
const COL_BAR_BG := DuskColours.OUTLINE       ## outline
const COL_MID := DuskColours.GREY0          ## grey0
const COL_DARK := DuskColours.PURPLE         ## purple: the Night Pelt's side
const COL_LIGHT := DuskColours.BLUE1        ## blue1: the Frost Warden's side
const COL_MARK := DuskColours.GREY3         ## grey3: where a form begins / ends
const COL_NOW := DuskColours.WHITE          ## the spirit now
const FORM_COLORS := {"grey": DuskColours.GREY3, "frost": DuskColours.BLUE2, "night": DuskColours.RED3}
const LABELS := {"free": "Free", "gather": "Gather", "build": "Build", "hunt": "Hunt"}

var wolf: RefCounted = null               ## wolf.gd of the town whose Den was tapped
var den := 0                              ## that Den's building id
var close_button: Button
var form_label: Label
var lean_label: Label
var status: Label
var bar: Control
var buttons: Dictionary = {}              ## job -> Button
var command_button: Button                ## selects the wolf (then the map orders it)
var back_button: Button                   ## ends its order: back to its job
var sfx: Node = null
## Called on open / close (main wires the tutorial: the hint banner hides at once).
var on_visibility: Callable = Callable()
## The row under the stock bar (build's `top`): place() keeps it on every canvas.
var _top := 0.0


func build(top: float, p_sfx: Node = null) -> void:
	sfx = p_sfx
	name = "DenPanel"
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
	var title := UiKit.label("Wolf Den")
	title.add_theme_color_override("font_color", COL_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	close_button = _button("x")
	close_button.custom_minimum_size = Vector2(11, 10)
	close_button.pressed.connect(close)
	head.add_child(close_button)
	var row := HBoxContainer.new()
	v.add_child(row)
	form_label = UiKit.label("")
	form_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(form_label)
	lean_label = UiKit.label("")
	lean_label.add_theme_color_override("font_color", COL_DIM)
	lean_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(lean_label)
	bar = Control.new()
	bar.custom_minimum_size = Vector2(0, BAR_H + 2)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar)
	v.add_child(bar)
	var jobs_row := HBoxContainer.new()
	jobs_row.add_theme_constant_override("separation", 2)
	jobs_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(jobs_row)
	for j in LABELS:
		var b := _button(str(LABELS[j]))
		b.toggle_mode = true
		b.custom_minimum_size = BUTTON
		b.pressed.connect(pick.bind(str(j)))
		jobs_row.add_child(b)
		buttons[str(j)] = b
	var order_row := HBoxContainer.new()
	order_row.add_theme_constant_override("separation", 2)
	order_row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(order_row)
	command_button = _button("Command")
	command_button.custom_minimum_size = ORDER_BUTTON
	command_button.pressed.connect(command)
	order_row.add_child(command_button)
	back_button = _button("Back to job")
	back_button.custom_minimum_size = ORDER_BUTTON
	back_button.pressed.connect(back_to_job)
	order_row.add_child(back_button)
	status = UiKit.label("")
	status.add_theme_color_override("font_color", COL_DIM)
	status.clip_text = true
	v.add_child(status)
	_top = top
	place(Vector2i(get_viewport_rect().size))


## Full screen stage 2: centred on the canvas's real width, its own size
## unchanged, under the stock bar. 256 x 256 gives x 24, today's place.
func place(canvas: Vector2i) -> void:
	position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)


## A click that no button took (the panel's padding / text lines): close the
## popup and eat the click (it must not act on the hidden map).
func _on_bg_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		close()
		accept_event()


## The button of job `j` (null for no such job).
func job_button(j: String) -> Button:
	return buttons.get(j, null)


func open(p_wolf: RefCounted, p_den: int) -> void:
	wolf = p_wolf
	den = p_den
	UiAnim.open_panel(self)   # D3: fades in over 0.12 s; a click still lands
	move_to_front()   # above the quest overlay in the top-left corner
	refresh()
	if on_visibility.is_valid():
		on_visibility.call()


func close() -> void:
	visible = false
	if on_visibility.is_valid():
		on_visibility.call()


func is_open() -> bool:
	return visible


## A job button was tapped: the wolf takes that job (a second tap keeps it).
func pick(j: String) -> void:
	if wolf != null and wolf.set_job(j):
		if sfx != null:
			sfx.play("click")
		job_picked.emit(j)
	refresh()


## Command: the wolf is selected (main says how to order it) and the panel closes.
func command() -> void:
	if wolf == null or wolf.unit().is_empty():
		return
	if sfx != null:
		sfx.play("click")
	wolf.select(true)
	close()


## Back to job: its order ends, it goes back to its job.
func back_to_job() -> void:
	var o = wolf.get("order") if wolf != null else null
	if o is Dictionary and not o.is_empty():
		wolf.clear_order()
		if sfx != null:
			sfx.play("click")
	refresh()


func form_text() -> String:
	return form_label.text


func lean_text() -> String:
	return lean_label.text


func _process(delta: float) -> void:
	UiAnim.step(self, GameSpeed.real_delta(delta))   # the open fade keeps real seconds
	if visible:
		if wolf == null or wolf.den_id() == 0 or wolf.den_id() != den:
			close()   # the Den is gone
			return
		refresh()


func refresh() -> void:
	if wolf == null:
		return
	form_label.text = wolf.form_name()
	form_label.add_theme_color_override("font_color", FORM_COLORS.get(str(wolf.form), COL_TEXT))
	lean_label.text = wolf.lean_text()
	status.text = wolf.status_text()
	var o = wolf.get("order")   # (a stand-in wolf in a test may have none)
	var no_order: bool = not (o is Dictionary) or o.is_empty()
	if back_button.disabled != no_order:
		back_button.disabled = no_order
	for j in buttons:
		var b: Button = buttons[j]
		var on := str(wolf.job) == str(j)
		# Idempotent: setting the same state every frame must not cancel a press.
		if b.button_pressed != on:
			b.set_pressed_no_signal(on)
		b.add_theme_color_override("font_color", COL_TITLE if on else COL_TEXT)
		b.add_theme_color_override("font_pressed_color", COL_TITLE if on else COL_TEXT)
		b.add_theme_color_override("font_hover_pressed_color", COL_TITLE if on else COL_TEXT)
	bar.queue_redraw()


## The spirit: dark on the left, light on the right, a mark where each form begins
## and ends, and a 1 px line where it is now.
func _draw_bar() -> void:
	var w := bar.size.x
	var r := Rect2(Vector2(1, 1), Vector2(w - 2, BAR_H))
	bar.draw_rect(r.grow(1), COL_BAR_BG)
	bar.draw_rect(r, COL_MID)
	if wolf == null:
		return
	var sp: Dictionary = wolf.cfg.get("spirit", {})
	var top := maxf(float(sp.get("max", 100.0)), 1.0)
	var x_of := func(v: float) -> float: return roundf(r.position.x + (clampf(v, -top, top) + top) / (2.0 * top) * (r.size.x - 1))
	var night_at: float = x_of.call(float(sp.get("night_at", -60.0)))
	var frost_at: float = x_of.call(float(sp.get("frost_at", 60.0)))
	bar.draw_rect(Rect2(r.position, Vector2(night_at - r.position.x, BAR_H)), COL_DARK)
	bar.draw_rect(Rect2(Vector2(frost_at, r.position.y), Vector2(r.end.x - frost_at, BAR_H)), COL_LIGHT)
	for k in ["night_leave", "frost_leave"]:
		var x: float = x_of.call(float(sp.get(k, 0.0)))
		bar.draw_rect(Rect2(Vector2(x, r.position.y + 1), Vector2(1, BAR_H - 2)), COL_MARK)
	var now: float = x_of.call(float(wolf.spirit))
	bar.draw_rect(Rect2(Vector2(now, 0), Vector2(1, BAR_H + 2)), COL_NOW)


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", UiKit.FONT_SIZE)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, COL_TEXT)
	for k in [["normal", "button.png"], ["hover", "button_hover.png"], ["pressed", "button_pressed.png"],
			["disabled", "button.png"], ["hover_pressed", "button_pressed.png"]]:
		var sb := UiKit.tex_box(k[1], 3, 2, 0)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		b.add_theme_stylebox_override(k[0], sb)
	UiAnim.wire(b)   # D3: a 2 px press-down on every button
	return b
