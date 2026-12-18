extends PanelContainer
## People panel (village mode): the villager pool of the city on screen and how
## many of them do each job. Opens with V or the HUD "People" button, closes
## with Esc, the x button, V again or the People button. Same shape as the
## research panel: 212 px wide, centred under the stock bar, well under 190 px
## tall, so it always ends above the 48 px toolbar of the 256 px window.
##   title row   People ........ [Auto] [Always OFF] x
##   status      Pop 8/10  Idle 2        (the Idle count lives here, no row of its own)
##   one row per job:  icon | Farmer 1/2 | - | +   (its rate shows on the hovered row)
##   impressiveness bar, hover info line
## Dusk B-uiclear: one line per job row (~1/4 less height), the status line holds
## the Idle count, and a click on the panel's empty background closes it (and is
## eaten: the panel stays modal-ish; the rows and buttons work as before).
## `-` / `+` send a villager back to idle / to work (Jobs.add / remove). Hold a
## button to repeat (touch). Every button reacts in a bigger square than it is
## drawn (at least 16 x 16 px, `SkinBox`), so a finger on a phone finds it. `Auto` gives every idle villager a job at once and
## `Always` keeps doing that for newcomers (auto_jobs.gd); the Auto press is
## also the G key, the button's tip says so. The Farm, Quarry ... only offer slots; this panel
## is where people are assigned. The game keeps running while it is open.

const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const ICON_DIR := "res://assets/sprites/icons/"
const UI_DIR := "res://assets/sprites/ui/"
const WIDTH := 212
const ROW_H := 16
## Touch: each button is drawn at its old size (SKIN) inside a bigger invisible
## hit area (HIT, at least 16 x 16 px = 21-24 css px on a phone).
## Skins hold their text in Pixelify Sans 10 with the 2 px side margins: "Auto" is
## 23 px, "Always OFF" 53 px (they were 22 and 48 for the old 8 px font).
const AUTO_SKIN := Vector2(28, 12)
const AUTO_HIT := Vector2(32, 16)
const LATCH_SKIN := Vector2(58, 12)   ## fixed: "Always ON" must not reflow the row
const LATCH_HIT := Vector2(62, 16)
const CLOSE_SKIN := Vector2(12, 12)
const CLOSE_HIT := Vector2(16, 16)
const PM_SKIN := Vector2(14, 12)      ## - and +
const PM_HIT := Vector2(16, 16)       ## as tall as a job row allows (one 16 px line)
## ALIVE stage 2: the builder count's - / + on the status row: as wide as the
## job rows' and as tall as the row allows (it must not grow the panel).
const BUILDERS_HIT := Vector2(16, 12)
const BUILDERS_TIP := "Builders while a site waits: idle go first"
const HOLD_DELAY := 0.45
const HOLD_EVERY := 0.12
const FLASH_SECONDS := 3.0
const AUTO_TIP := "Auto (G): Food first, then what you lack"
## (Shortened for Pixelify Sans: each must fit the 204 px info line.)
const LATCH_TIP_OFF := "Always: new villagers and slots get jobs"
const LATCH_TIP_ON := "Always ON: new villagers, slots get jobs"
const CLOSE_TIP := "Close (V or Esc)"
const DEFAULT_TIP := "Tap or hover a job. Hold + / - to repeat."
## The panel is 212 px wide; a reason that does not fit is said in short here
## (measure_fit, the same way the status line is checked).
const ARRIVAL_SHORT := {
	"Build a House for a new villager": "Build a House: no room",
	"New villagers need more Food": "New villagers need Food",
	"The town is full: grow the map": "The town is full",
	"Make the village more impressive for newcomers": "Not impressive enough",
}
const COL_TITLE := DuskColours.GOLD2
const COL_DIM := DuskColours.GREY2
const COL_BAD := DuskColours.RED3
const COL_WARN := DuskColours.GOLD2
const WANT_TINT := DuskColours.RED3   ## unmet desire icons glow red-orange

var main: Node
var rows: Dictionary = {}          ## group id ("farmer", ..., "idle") -> row dict
var status: Label
var arrival: Label                 ## "Next villager in 12 s" or why nobody comes
var info: Label
## The row under the stock bar (build's `top`): place() keeps it on every canvas.
var _top := 0.0
var close_button: Button
var auto_button: Button            ## one fill now (AutoJobs.run)
var latch_button: Button           ## the "Always" switch (AutoJobs.latch)
var builders_label: Label          ## "Builders 2": the player's builder count (ALIVE stage 2)
var builders_minus: Button
var builders_plus: Button
var impress_row: HBoxContainer     ## star + "Admired 74" + bar toward the next level
var impress_label: Label
var impress_bar: Control
var _imp_frac := 0.0
var _hover := ""
var _rate_group := ""              ## the row whose rate line shows (the row's text, not its buttons)
var _flash := ""                   ## result of the last Auto press, shown for a moment
var _flash_left := 0.0
var _flash_owner := ""             ## the control it came from: moving to another one ends it
var _wants: Dictionary = {}        ## group -> "ids" of the desire icons shown now
var _hold: Dictionary = {}         ## {"job", "dir", "t"} while a button is held


func build(p_main: Node, top: float) -> void:
	main = p_main
	name = "PeoplePanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	gui_input.connect(_on_bg_input)   # empty background: closes the panel, eaten
	add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 4, 3))
	custom_minimum_size = Vector2(WIDTH, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)   # (the 16 px title row has its own 2 px below the buttons; the panel stays 189 px, under the 190 limit)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 0)   # the hit areas touch; the drawn buttons keep 4 px gaps
	v.add_child(head)
	var title := UiKit.label("People")
	title.add_theme_color_override("font_color", COL_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(title)
	auto_button = small_button("Auto", AUTO_SKIN, AUTO_HIT)
	auto_button.pressed.connect(_on_auto)
	auto_button.mouse_entered.connect(_set_hover.bind("auto"))
	auto_button.mouse_exited.connect(_leave.bind("auto"))
	head.add_child(auto_button)
	latch_button = small_button("Always OFF", LATCH_SKIN, LATCH_HIT)
	latch_button.toggle_mode = true
	latch_button.add_theme_color_override("font_pressed_color", COL_TITLE)
	latch_button.add_theme_color_override("font_hover_pressed_color", COL_TITLE)
	latch_button.toggled.connect(_on_latch)
	latch_button.mouse_entered.connect(_set_hover.bind("latch"))
	latch_button.mouse_exited.connect(_leave.bind("latch"))
	head.add_child(latch_button)
	close_button = small_button("x", CLOSE_SKIN, CLOSE_HIT)
	close_button.pressed.connect(close)
	close_button.mouse_entered.connect(_set_hover.bind("close"))
	close_button.mouse_exited.connect(_leave.bind("close"))
	head.add_child(close_button)
	arrival = UiKit.label("")
	arrival.clip_text = true
	v.add_child(arrival)
	# The status row: "Pop 8/10  Idle 2" and, while construction is on (ALIVE
	# stage 2), the player's builder count with its own - / +. On this row, not
	# a row of its own: a 6th row would take the panel past its 190 px.
	var status_row := HBoxContainer.new()
	status_row.add_theme_constant_override("separation", 2)
	v.add_child(status_row)
	status = UiKit.label("")
	status.clip_text = true
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_row.add_child(status)
	builders_label = UiKit.label("Builders 1")
	builders_label.mouse_filter = Control.MOUSE_FILTER_PASS
	builders_label.mouse_entered.connect(_set_hover.bind("builders"))
	status_row.add_child(builders_label)
	builders_minus = small_button("-", PM_SKIN, BUILDERS_HIT)
	builders_minus.pressed.connect(_builders_step.bind(-1))
	builders_minus.mouse_entered.connect(_set_hover.bind("builders"))
	builders_minus.mouse_exited.connect(_leave.bind("builders"))
	status_row.add_child(builders_minus)
	builders_plus = small_button("+", PM_SKIN, BUILDERS_HIT)
	builders_plus.pressed.connect(_builders_step.bind(1))
	builders_plus.mouse_entered.connect(_set_hover.bind("builders"))
	builders_plus.mouse_exited.connect(_leave.bind("builders"))
	status_row.add_child(builders_plus)
	_builder_bits_visible(_construction() != null)
	var jobs: Jobs = _jobs()
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	v.add_child(list)
	var ids: Array = jobs.ids() if jobs else ["farmer", "woodcutter", "miner", "trader"]
	# The builder (stage C2) has no row: a 6th 23 px row would take the panel
	# past the 190 px it may be and under the toolbar. It is not the player's
	# to assign either (the town fills it at once); the status line counts it.
	ids = ids.filter(func(g): return str(g) != Jobs.BUILDER)
	for j in ids:
		list.add_child(_row(str(j), true))
	# (Dusk B-uiclear: no Idle row of its own; the status line says "Idle N")
	impress_row = HBoxContainer.new()
	impress_row.add_theme_constant_override("separation", 3)
	impress_row.custom_minimum_size = Vector2(0, 10)
	impress_row.mouse_filter = Control.MOUSE_FILTER_PASS
	impress_row.mouse_entered.connect(_set_hover.bind("impress"))
	var star := TextureRect.new()
	star.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	star.custom_minimum_size = Vector2(8, 8)
	star.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(UI_DIR + "icon_star.png"):
		star.texture = load(UI_DIR + "icon_star.png")
	impress_row.add_child(star)
	impress_label = UiKit.label("")
	impress_label.clip_text = true
	impress_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	impress_row.add_child(impress_label)
	impress_bar = Control.new()
	impress_bar.custom_minimum_size = Vector2(70, 8)
	impress_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	impress_bar.draw.connect(_draw_impress_bar)
	impress_row.add_child(impress_bar)
	v.add_child(impress_row)
	info = UiKit.label("")
	info.add_theme_color_override("font_color", COL_DIM)
	info.clip_text = true
	v.add_child(info)
	_top = top
	place(Vector2i(get_viewport_rect().size))
	refresh()


## Full screen stage 2: centred on the canvas's real width, its own size
## unchanged, under the stock bar. 256 x 256 gives x 22, today's place.
func place(canvas: Vector2i) -> void:
	position = Vector2(roundf((canvas.x - WIDTH) / 2.0), _top)


## A click that no button or row took (the panel's padding / fillers): close the
## popup and eat the click (it must not act on the hidden map).
func _on_bg_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		close()
		accept_event()


## A click on a job row itself: eaten, the panel stays open (rows are hover only).
func _eat_row_click(e: InputEvent, row: Control) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		row.accept_event()


func _jobs() -> Jobs:
	return main.economy.jobs if main and main.economy else null


## construction.gd of the city (null with construction off: no builder count).
func _construction():
	if main == null or not ("town" in main) or main.town == null:
		return null
	return main.town.construction


func _builder_bits_visible(on: bool) -> void:
	for c in [builders_label, builders_minus, builders_plus]:
		c.visible = on


## - / + on the builder count: the town asks the jobs at once (idle villagers
## become builders straight away while a site waits).
func _builders_step(dir: int) -> void:
	var c = _construction()
	if c == null:
		return
	main.town.set_builders_wanted(int(c.wanted) + dir)
	refresh()


func _row(group: String, with_buttons: bool) -> Control:
	var h := HBoxContainer.new()
	h.custom_minimum_size = Vector2(0, ROW_H)
	h.add_theme_constant_override("separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	h.mouse_entered.connect(_set_hover.bind(group))
	h.mouse_exited.connect(_leave.bind(group))
	h.gui_input.connect(_eat_row_click.bind(h))   # a click on a row keeps the panel open
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(16, 16)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(icon)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", -1)
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.mouse_filter = Control.MOUSE_FILTER_PASS
	# The rate line shows while the pointer is on the row's name/icon (not on
	# its - / + buttons: those never grow the row, so they never move under a finger).
	text.mouse_entered.connect(_set_rate.bind(group))
	text.mouse_exited.connect(_leave_rate.bind(group))
	var nm := UiKit.label("")
	var detail := HBoxContainer.new()   # desire icons (step 6) + what the job makes
	detail.add_theme_constant_override("separation", 1)
	detail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var want_box := HBoxContainer.new()
	want_box.add_theme_constant_override("separation", 1)
	want_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	detail.add_child(want_box)
	var makes := UiKit.label("")
	makes.add_theme_color_override("font_color", COL_DIM)
	makes.clip_text = true
	makes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail.add_child(makes)
	text.add_child(nm)
	text.add_child(detail)
	h.add_child(text)
	var r := {"row": h, "icon": icon, "name": nm, "makes": makes, "want_box": want_box,
		"detail": detail, "minus": null, "plus": null}
	if with_buttons:
		var minus := small_button("-", PM_SKIN, PM_HIT)
		minus.button_down.connect(_press.bind(group, -1))
		minus.button_up.connect(_release)
		minus.mouse_entered.connect(_set_hover.bind(group))
		var plus := small_button("+", PM_SKIN, PM_HIT)
		plus.button_down.connect(_press.bind(group, 1))
		plus.button_up.connect(_release)
		plus.mouse_entered.connect(_set_hover.bind(group))
		var box := CenterContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_PASS
		box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 0)   # hit areas touch; drawn 2 px apart as before
		hb.add_child(minus)
		hb.add_child(plus)
		box.add_child(hb)
		h.add_child(box)
		r.minus = minus
		r.plus = plus
	rows[group] = r
	return h


## A small text button. With `skin` it is drawn at that size, centred in a
## hit area of size `hit` (SkinBox); without, it is drawn over its whole rect.
func small_button(text: String, skin := Vector2.ZERO, hit := Vector2.ZERO) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", UiKit.FONT_SIZE)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, DuskColours.WHITE)
	b.add_theme_color_override("font_disabled_color", COL_DIM)
	for k in [["normal", "button.png"], ["hover", "button_hover.png"], ["pressed", "button_pressed.png"],
			["hover_pressed", "button_pressed.png"], ["disabled", "button.png"]]:
		var sb := UiKit.tex_box(k[1], 3, 2, 0)
		sb.content_margin_top = 0
		sb.content_margin_bottom = 0
		b.add_theme_stylebox_override(k[0], sb if skin == Vector2.ZERO else SkinBox.new(sb, skin))
	if hit != Vector2.ZERO:
		b.custom_minimum_size = hit
	UiAnim.wire(b)   # D3: a 2 px press-down on every button
	return b


## Draws `inner` at a fixed `skin` size, centred (whole pixels) in whatever
## rect the button has: the button reacts in its whole rect, so the hit area is
## bigger than what you see. Content margins = the inner box's (text centring).
class SkinBox extends StyleBox:
	var inner: StyleBox
	var skin: Vector2

	func _init(p_inner: StyleBox = null, p_skin := Vector2.ZERO) -> void:
		inner = p_inner
		skin = p_skin
		if inner:
			for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
				set_content_margin(side, inner.get_content_margin(side))

	func _draw(to_canvas_item: RID, rect: Rect2) -> void:
		if inner == null:
			return
		var s := Vector2(minf(skin.x, rect.size.x), minf(skin.y, rect.size.y))
		inner.draw(to_canvas_item, Rect2(rect.position + ((rect.size - s) / 2.0).floor(), s))


func _draw_impress_bar() -> void:
	var r := Rect2(Vector2(0, 2), Vector2(impress_bar.size.x, 4))
	impress_bar.draw_rect(r.grow(1), DuskColours.OUTLINE)
	impress_bar.draw_rect(r, DuskColours.GREY0)
	var w := roundi(r.size.x * clampf(_imp_frac, 0.0, 1.0))
	if w > 0:
		impress_bar.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), DuskColours.GOLD2)


# --- Buttons -----------------------------------------------------------------

## Mouse/touch down on - or +: act once now, repeat while held. A button that
## its own press greys out (the last Farmer taken off, the last slot filled)
## never gets the release (Godot ignores input on a disabled button), so it
## does not start a repeat: a left-over repeat would undo the next change to
## that job (Auto, Always, a click elsewhere) while the panel stays open.
func _press(job: String, dir: int) -> void:
	_act(job, dir)
	_hold = {"job": job, "dir": dir, "t": HOLD_DELAY}
	_stop_hold_at_limit()


## The - or + button being held ({} hold: null).
func _held_button() -> Button:
	if _hold.is_empty() or not rows.has(_hold.job):
		return null
	return rows[_hold.job].plus if int(_hold.dir) > 0 else rows[_hold.job].minus


## Ends the repeat once the held button is greyed out (or gone).
func _stop_hold_at_limit() -> void:
	var b := _held_button()
	if b == null or b.disabled:
		_hold = {}


func _release() -> void:
	_hold = {}


func _act(job: String, dir: int) -> void:
	var jobs := _jobs()
	if jobs == null:
		return
	if dir > 0:
		jobs.add(job)
	else:
		jobs.remove(job)
	refresh()


## The pointer (or a finger) is on control `h` now. The result of an Auto
## press stays only while it is on the Auto button: any other control's tip
## shows at once.
func _set_hover(h: String) -> void:
	if _flash_left > 0.0 and h != _flash_owner:
		_flash_left = 0.0
	_hover = h


## The pointer left button `h` for an empty spot: its tip goes (an Auto result
## stays its 3 s).
func _leave(h: String) -> void:
	if _hover == h:
		_hover = ""


func _set_rate(group: String) -> void:
	_rate_group = group


func _leave_rate(group: String) -> void:
	if _rate_group == group:
		_rate_group = ""


## Auto (G key or the Auto button): give every idle villager a job now
## (auto_jobs.gd), say what happened. The panel may be closed: then only the
## message line shows the result (no info line to keep it on).
func give_jobs() -> void:
	var jobs := _jobs()
	if jobs == null:
		return
	var res := jobs.auto.run(main.economy)
	var text := str(res.text)
	if visible:
		_hover = "auto"   # (a tap may arrive without a hover first)
		_flash_owner = "auto"
		_flash = text
		_flash_left = FLASH_SECONDS
	# The status line gets the short form when the whole list does not fit (N8).
	main.show_message(main.toolbar.fit_status(text, str(res.get("short", text))))
	refresh()


func _on_auto() -> void:
	give_jobs()


func _on_latch(on: bool) -> void:
	var jobs := _jobs()
	if jobs == null:
		return
	jobs.auto.set_latch(on)
	refresh()


func open() -> void:
	UiAnim.open_panel(self)   # D3: fades in over 0.12 s; a click still lands
	refresh()
	_hint_check()


func close() -> void:
	visible = false
	_hold = {}
	_hover = ""
	_rate_group = ""
	_flash_left = 0.0
	_hint_check()


## The tutorial banner sits where the panel's bottom edge is: let it move at
## once instead of waiting for its next check (every 0.25 s, tutorial.gd).
func _hint_check() -> void:
	if main and main.village and main.village.tutorial:
		main.village.tutorial.check()


func toggle() -> void:
	if visible:
		close()
	else:
		open()


func is_open() -> bool:
	return visible


func _process(delta: float) -> void:
	UiAnim.step(self, GameSpeed.real_delta(delta))   # the open fade keeps real seconds
	if not visible:
		return
	delta = GameSpeed.real_delta(delta)   # flashing / press-and-hold keep real seconds
	_flash_left = maxf(_flash_left - delta, 0.0)
	if not _hold.is_empty():
		_hold.t -= delta
		while not _hold.is_empty() and _hold.t <= 0.0:
			_hold.t += HOLD_EVERY
			_act(_hold.job, _hold.dir)
			_stop_hold_at_limit()   # reached the limit: stop (see _press)
	refresh()


# --- Content -----------------------------------------------------------------

func refresh() -> void:
	var jobs := _jobs()
	if jobs == null or main == null:
		return
	var e: Economy = main.economy
	status.text = "Pop %d/%d  Idle %d%s%s" % [e.pop_used(), e.population_capacity(), jobs.idle(),
		"  Builder %d" % jobs.count(Jobs.BUILDER) if jobs.count(Jobs.BUILDER) > 0 and _construction() == null else "",
		"  Hungry!" if e.is_hungry() else ""]
	status.add_theme_color_override("font_color", COL_BAD if e.is_hungry() else UiKit.TEXT_COLOR)
	var con = _construction()
	_builder_bits_visible(con != null)
	if con != null:
		builders_label.text = "Builders %d" % int(con.wanted)
		builders_minus.disabled = int(con.wanted) <= 0
		builders_plus.disabled = int(con.wanted) >= int(con.builders_max())
	_refresh_arrival(jobs, e)
	latch_button.set_pressed_no_signal(jobs.auto.latch)
	latch_button.text = "Always ON" if jobs.auto.latch else "Always OFF"
	for g in rows:
		var r: Dictionary = rows[g]
		var nm: Label = r.name
		var makes: Label = r.makes
		var icon: TextureRect = r.icon
		var path: String = ICON_DIR + (str(jobs.job_def(g).get("icon", "")) if g != "idle" else "job_idle") + ".png"
		if icon.texture == null and ResourceLoader.exists(path):
			icon.texture = load(path)
		_show_wants(g, r)
		var slots := jobs.slots(g)
		nm.text = "%s  %d/%d" % [jobs.job_name(g), jobs.count(g), slots]
		makes.text = _makes_text(e, g, slots)
		# The rate (or why not) shows on the hovered row only; desire icons show too.
		var shown: bool = _rate_group == g
		var detail: Control = r.detail
		detail.visible = shown or (r.want_box as Node).get_child_count() > 0
		makes.visible = shown
		var minus: Button = r.minus
		var plus: Button = r.plus
		minus.disabled = jobs.can_remove(g) != ""
		plus.disabled = jobs.can_add(g) != ""
	var im: Impress = main.town.impress
	if im:
		impress_label.text = im.text()
		var lo := float(im.level_data().get("at", 0))
		var hi := im.next_at()
		var f := clampf((im.value() - lo) / (hi - lo), 0.0, 1.0) if hi > lo else 1.0
		if not is_equal_approx(f, _imp_frac):
			_imp_frac = f
			impress_bar.queue_redraw()
	info.text = _info_text(jobs, e)
	var info_col := COL_WARN if info.text.begins_with("Food short") else COL_DIM   # a warning is not dim
	if info.get_theme_color("font_color") != info_col:
		info.add_theme_color_override("font_color", info_col)


func _desires() -> Desires:
	return main.town.desires if main and main.town else null


## The line at the top: how long until the next villager, or why nobody comes
## (Jobs.arrival_status). Updates live; a countdown changes once a second.
func _refresh_arrival(jobs: Jobs, e: Economy) -> void:
	var st := jobs.arrival_status(e)
	var secs := ceili(float(st.seconds))
	var full := ("Next villager in %d s" % secs) if bool(st.ok) else str(st.reason)
	var short := ("Next villager %d s" % secs) if bool(st.ok) else str(ARRIVAL_SHORT.get(str(st.reason), st.reason))
	var text := fit_text(arrival, full, short)
	if arrival.text != text:
		arrival.text = text
	var col: Color = COL_DIM if bool(st.ok) else COL_WARN
	if arrival.get_theme_color("font_color") != col:
		arrival.add_theme_color_override("font_color", col)


## `full` when it fits the label's width in its own font, else `short`: the
## panel's fit check (the status line measures itself the same way, N8).
static func fit_text(l: Label, full: String, short: String) -> String:
	var font := l.get_theme_font("font")
	var fs := l.get_theme_font_size("font_size")
	var w := l.size.x if l.size.x > 0.0 else float(WIDTH - 8)
	return full if font.get_string_size(full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= w else short


## Icons of what group `g` wants and lacks (red-orange), the group's name takes
## the mood colour. Rebuilt only when the set of unmet desires changes.
func _show_wants(g: String, r: Dictionary) -> void:
	var ds := _desires()
	var nm: Label = r.name
	var box: HBoxContainer = r.want_box
	var ids: Array = ds.unmet(g) if ds else []
	var key := ",".join(PackedStringArray(ids))
	if _wants.get(g, "") != key or (key == "" and box.get_child_count() > 0):
		_wants[g] = key
		for c in box.get_children():
			c.queue_free()
			box.remove_child(c)
		for id in ids:
			var t := TextureRect.new()
			t.custom_minimum_size = Vector2(8, 8)
			t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			t.mouse_filter = Control.MOUSE_FILTER_IGNORE
			t.modulate = WANT_TINT
			var icon := str(ds.def_of(id).get("icon", ""))
			for dir in [UI_DIR, ICON_DIR]:
				if ResourceLoader.exists(dir + icon + ".png"):
					t.texture = load(dir + icon + ".png")
					break
			box.add_child(t)
	var m := float(ds.mood.get(g, 100.0)) if ds else 100.0
	var col: Color = UiKit.TEXT_COLOR
	if m < 30.0:
		col = COL_BAD
	elif m < 60.0:
		col = COL_WARN
	if nm.get_theme_color("font_color") != col:
		nm.add_theme_color_override("font_color", col)


## "+0.5F/s", "no slots: build a Farm", "1 idle building".
func _makes_text(e: Economy, g: String, slots: int) -> String:
	if slots == 0:
		return "no slots: build a %s" % _building_of(g)
	var rates := e.job_rates(g)
	var parts: PackedStringArray = []
	for r in rates:
		parts.append("+%s%s/s" % [String.num(snappedf(float(rates[r]), 0.01)), e.short_names.get(r, r)])
	var s := " ".join(parts)
	var idle_slots: int = e.jobs.count(g) - e.jobs.working(g)
	if idle_slots > 0:
		s += (" " if s != "" else "") + "(%d not working)" % idle_slots
	return s


## Name of the first building type that offers job `g` ("Farm").
func _building_of(g: String) -> String:
	return main.economy.jobs.auto.building_name(main.economy, g)


func _info_text(jobs: Jobs, e: Economy) -> String:
	if _flash_left > 0.0:
		return _flash
	if _hover == "auto":
		return AUTO_TIP
	if _hover == "latch":
		return LATCH_TIP_ON if jobs.auto.latch else LATCH_TIP_OFF
	if _hover == "close":
		return CLOSE_TIP
	if _hover == "builders":
		return BUILDERS_TIP
	if _hover == "" or not (rows.has(_hover) or _hover == "impress"):
		var warn := jobs.auto.food_warning(e)
		return warn if warn != "" else DEFAULT_TIP
	if _hover == "idle":
		return "Idle villagers eat but make nothing."
	if _hover == "impress":
		var im: Impress = main.town.impress
		var d := im.level_data()
		var cap := int(d.get("villager_cap", 0))
		return "Up to %s villagers, x%s newcomers%s" % [str(cap) if cap > 0 else "any number", String.num(float(d.get("speed", 1.0)), 1),
			", +%d land" % int(d.radius) if int(d.get("radius", 0)) > 0 else ""]
	var g := _hover
	var ds := _desires()
	if ds and not ds.unmet(g).is_empty() and (rows[g].plus == null or not (rows[g].plus.is_hovered() or rows[g].minus.is_hovered())):
		var first: String = ds.unmet(g)[0]
		var who: String = "Idle villagers" if g == "idle" else jobs.job_name(g) + "s"
		return "%s want %s (mood %d)" % [who, ds.want_text(first), roundi(float(ds.mood.get(g, 100.0)))]
	var plus: Button = rows[g].plus
	var why := jobs.can_add(g)
	if plus.is_hovered() and why != "":
		return why
	var minus: Button = rows[g].minus
	if minus.is_hovered() and jobs.can_remove(g) != "":
		return jobs.can_remove(g)
	var parts: PackedStringArray = ["%s: %d of %d slots" % [jobs.job_name(g), jobs.count(g), jobs.slots(g)]]
	if e.is_hungry() and not e.job_rates(g).has("food"):
		parts.append("paused: no Food")
	return ", ".join(parts)
