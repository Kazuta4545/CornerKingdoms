extends PanelContainer
## Bottom toolbar. Builds one icon button per building type from the catalog, so
## a new entry in data/buildings.json shows up here with no code change.
##
## Layout (fits the 48 px strip at the bottom of the window):
##   status line (selected building / messages) + grip (drag = move the window)
##   + pin (always on top) + menu button
##   one row: the Demolish tool, then 20x20 icon buttons per building; if
##   they don't all fit, < > arrows page through them (10 fit without arrows;
##   11 fit when the 2 px gaps between buttons drop to 0, which only happens
##   while more than 10 buttons show: the Research building made it 11).
##   Buttons can be hidden (main hides the Keep once it is built, and every
##   other building until it is). While a Barracks is selected the row shows
##   its train buttons and queue instead (show_train / hide_train).
## Shop mode (village mode only, set_shop_mode): the building row is the
## city's shop. It is closed (a single "Shop [B]" button instead of the row)
## until B, that button or the small shop toggle in the status line opens it;
## picking a building (keys 1-9, select_id) opens it too. Locked buildings
## (set_locked: per-city unlocks, shop.gd) stay greyed and say why on hover.
## Without shop mode nothing of this exists and the toolbar works as before.
## Hovering a button shows an info box (all details, one per line) just above
## the toolbar, kept inside the window. Native tooltips are not used because
## their popup can be cut off by the 256 x 256 window.

signal type_selected(type: Dictionary)  ## empty Dictionary = deselected
signal demolish_toggled(on: bool)
signal shop_toggled(open: bool)

const UI_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const ICON_DIR := "res://assets/sprites/icons/"
const BUTTON_SIZE := Vector2i(20, 20)
const ARROW_WIDTH := 10
const GAP := 2
const FONT_SIZE := UiKit.FONT_SIZE
const TEXT_COLOR := Color("f4efe2")
const COST_RED := Color("d9714a")   ## palette red3: a cost part the stock can't pay

var _buttons: Array[Button] = []
var _types: Array[Dictionary] = []
var _group := ButtonGroup.new()
var _status: Label
var _status_row: HBoxContainer
var menu_button: TextureButton     ## pause menu, right end of the status line
var pin_button: TextureButton      ## always on top on/off, left of the menu button
var grip_button: TextureButton     ## press + drag moves the window, left of the pin
var _prev: Button
var _next: Button
var _info: PanelContainer
var _info_lines: VBoxContainer
var _details: Callable  ## func(type) -> PackedStringArray, from main (economy)
var _cost_parts: Callable  ## func(type) -> [{id, text, ok}], from main (economy)
var per_page := 1
var compact := false               ## true = no gaps, so 11 buttons fit one row
var page := 0
var hovered_index := -1
var demolish_button: Button
var _hidden: Dictionary = {}     ## type id -> true
var _row: HBoxContainer
var _train_row: HBoxContainer
var _train_buttons: Array[Button] = []
var _train_entries: Array = []      ## what show_train was given (the portrait deck draws the same)
var train_serial := 0               ## counts show_train calls: the deck rebuilds its buttons when it changes
var _queue_label: Label
var _inner := 0
var _hover_button: Control
var _vbox: VBoxContainer
var shop_mode := false            ## village mode: the row is a shop that opens/closes
var shop_open := true             ## always true without shop mode
var shop_button: Button           ## "Shop [B]" shown while the shop is closed
var shop_toggle: TextureButton    ## small shop icon in the status line
var _closed_row: HBoxContainer
var _locked: Dictionary = {}      ## type id -> why it is locked ("Build 2 Farms here")
var _bg: StyleBox                 ## the toolbar frame
var _shop_bg: StyleBox            ## gold frame while the shop is open (shop mode)
## Portrait phone layout: the toolbar is hidden and the deck (phone_deck.gd) shows the
## status text. > 0 = the width of the deck's status line: status_fits measures with it.
var status_width_override := 0.0


## `strip_height` = free pixels below the grid; the toolbar fills that strip.
## `details` (optional) returns the info-box lines for a type; `cost_parts`
## (optional) returns its cost parts as [{id, text, ok}] for the red marks.
func build(catalog: BuildingCatalog, strip_height: int = 0, details: Callable = Callable(),
		cost_parts: Callable = Callable()) -> void:
	_details = details
	_cost_parts = cost_parts
	set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	custom_minimum_size.y = maxi(strip_height, 0)
	var bg: StyleBox
	if ResourceLoader.exists(UI_DIR + "frame.png"):
		bg = UiKit.tex_box("frame.png", 4, 4, 2)
	else:
		bg = StyleBoxFlat.new()
		bg.bg_color = Color(0.08, 0.08, 0.1, 0.85)
		bg.set_content_margin_all(2)
	add_theme_stylebox_override("panel", bg)
	_bg = bg

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	add_child(vbox)
	_vbox = vbox

	_status_row = HBoxContainer.new()
	_status_row.add_theme_constant_override("separation", 2)
	vbox.add_child(_status_row)
	_status = UiKit.label()
	_status.clip_text = true
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_row.add_child(_status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", GAP)
	vbox.add_child(row)
	_row = row
	_train_row = HBoxContainer.new()
	_train_row.add_theme_constant_override("separation", GAP)
	_train_row.visible = false
	vbox.add_child(_train_row)

	_group.allow_unpress = true
	_group.pressed.connect(_on_group_pressed)
	demolish_button = Button.new()
	demolish_button.toggle_mode = true
	demolish_button.button_group = _group
	demolish_button.focus_mode = Control.FOCUS_NONE
	demolish_button.custom_minimum_size = BUTTON_SIZE
	demolish_button.icon = _icon_for({"id": "demolish", "color": Color("b54838")})
	demolish_button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_button(demolish_button, Color("b54838"))
	demolish_button.mouse_entered.connect(_show_lines.bind(demolish_button,
		PackedStringArray(["[X] Demolish", "Click or drag on buildings", "to remove them", "Refund: half the cost"])))
	demolish_button.mouse_exited.connect(_hide_info)
	row.add_child(demolish_button)
	_prev = _arrow("<", -1)
	row.add_child(_prev)
	for i in catalog.types.size():
		var t: Dictionary = catalog.types[i]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = _group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = BUTTON_SIZE
		b.icon = _icon_for(t)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.tooltip_text = ""   # info box instead (see top of file)
		_style_button(b, t.color)
		b.mouse_entered.connect(_on_hover.bind(i))
		b.mouse_exited.connect(_on_unhover.bind(i))
		row.add_child(b)
		_buttons.append(b)
		_types.append(t)
	_next = _arrow(">", 1)
	row.add_child(_next)

	# Pages: how many buttons fit across the inner width?
	var inner := int(get_viewport_rect().size.x) - int(bg.get_margin(SIDE_LEFT) + bg.get_margin(SIDE_RIGHT))
	_inner = inner - (BUTTON_SIZE.x + GAP)   # minus the Demolish button
	_compute_per_page()
	_build_info_box()
	visibility_changed.connect(func(): if not visible: _hide_info())
	show_page(0)


func _compute_per_page() -> void:
	compact = false
	per_page = maxi(1, (_inner + GAP) / (BUTTON_SIZE.x + GAP))
	var n := shown_indices().size()
	if n > per_page and (n + 1) * BUTTON_SIZE.x <= _inner + BUTTON_SIZE.x + GAP:
		compact = true   # Demolish + every button, side by side with no gaps
		per_page = n
	elif n > per_page:
		per_page = maxi(1, (_inner - 2 * (ARROW_WIDTH + GAP) + GAP) / (BUTTON_SIZE.x + GAP))
	if _row:
		_row.add_theme_constant_override("separation", 0 if compact else GAP)


## Type ids of every building button, in order.
func type_ids() -> Array:
	return _types.map(func(t): return str(t.id))


## Indices (into the catalog's types) of the buttons that are not hidden.
func shown_indices() -> Array[int]:
	var out: Array[int] = []
	for i in _types.size():
		if not _hidden.has(_types[i].id):
			out.append(i)
	return out


## Hide the buttons of these type ids (and show every other one).
func set_hidden(ids: Array) -> void:
	_hidden.clear()
	for id in ids:
		_hidden[str(id)] = true
	var b := _group.get_pressed_button()
	if b and b != demolish_button and _hidden.has(_types[_buttons.find(b)].id):
		b.button_pressed = false
		_emit_current()
	_compute_per_page()
	show_page(page)


func is_hidden(i: int) -> bool:
	return i < 0 or i >= _types.size() or _hidden.has(_types[i].id)


func page_of(i: int) -> int:
	return maxi(shown_indices().find(i), 0) / per_page


func page_count() -> int:
	return maxi(1, ceili(float(shown_indices().size()) / per_page))


func show_page(p: int) -> void:
	page = clampi(p, 0, maxi(page_count() - 1, 0))
	var shown := shown_indices()
	for i in _buttons.size():
		var k := shown.find(i)
		_buttons[i].visible = k >= 0 and k / per_page == page
	var paged := page_count() > 1
	_prev.visible = paged
	_next.visible = paged
	_prev.disabled = page == 0
	_next.disabled = page >= page_count() - 1
	_hide_info()


## Select by index (keys 1-9). Pressing the selected one again deselects.
## Returns false if that button doesn't exist or is hidden.
func select_index(i: int) -> bool:
	if is_hidden(i) or is_locked(i):
		return false
	hide_train()
	open_shop()
	if page_of(i) != page:
		show_page(page_of(i))
	var b := _buttons[i]
	b.button_pressed = not b.button_pressed
	_emit_current()
	return true


## Select the button of type `id` (does not toggle it off).
func select_id(id: String) -> bool:
	for i in _types.size():
		if _types[i].id == id and not is_hidden(i):
			if not _buttons[i].button_pressed:
				return select_index(i)
			return true
	return false


func toggle_demolish() -> void:
	hide_train()
	demolish_button.button_pressed = not demolish_button.button_pressed
	_emit_current()


func is_demolish() -> bool:
	return demolish_button.button_pressed


## Index (into the catalog's types) of the picked building button, -1 if none (or Demolish).
func selected_index() -> int:
	var b := _group.get_pressed_button()
	return _buttons.find(b) if b != null and b != demolish_button else -1


## The icon of type `i` (the deck draws the same one).
func icon_of(i: int) -> Texture2D:
	return _icon_for(_types[i])


func deselect() -> void:
	var b := _group.get_pressed_button()
	if b:
		b.button_pressed = false
	_emit_current()


## Small "three bars" button at the right end of the status line that opens
## the pause menu. It sits in the strip below the grid, so it never covers a tile.
func add_menu_button(on_press: Callable) -> TextureButton:
	menu_button = TextureButton.new()
	menu_button.texture_normal = load(UI_DIR + "menu_icon.png")
	menu_button.texture_hover = load(UI_DIR + "menu_icon_hover.png")
	menu_button.texture_pressed = load(UI_DIR + "menu_icon_pressed.png")
	menu_button.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	menu_button.custom_minimum_size = Vector2(12, 9)
	menu_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	menu_button.focus_mode = Control.FOCUS_NONE
	menu_button.pressed.connect(on_press)
	UiAnim.wire(menu_button)   # D3: a 2 px press-down
	_status_row.add_child(menu_button)
	return menu_button


## Grip (six dots) left of the pin: pressing it starts moving the window
## (`on_down`, window_drag.gd). Not shown in a web browser.
func add_grip_button(on_down: Callable) -> TextureButton:
	grip_button = TextureButton.new()
	grip_button.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	grip_button.custom_minimum_size = Vector2(8, 9)
	grip_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	grip_button.focus_mode = Control.FOCUS_NONE
	grip_button.action_mode = BaseButton.ACTION_MODE_BUTTON_PRESS
	if ResourceLoader.exists(UI_DIR + "grip.png"):
		grip_button.texture_normal = load(UI_DIR + "grip.png")
		grip_button.texture_hover = load(UI_DIR + "grip_hover.png")
		grip_button.texture_pressed = grip_button.texture_hover
	grip_button.button_down.connect(on_down)
	grip_button.mouse_entered.connect(_show_lines.bind(grip_button,
		PackedStringArray(["Move window", "Hold and drag this grip", "Esc > Settings: Reset"])))
	grip_button.mouse_exited.connect(_hide_info)
	grip_button.visible = not WindowSizer.is_web()
	UiAnim.wire(grip_button)   # D3: a 2 px press-down
	_status_row.add_child(grip_button)
	return grip_button


## Push-pin button just left of the menu button: keeps the window on top of
## other windows (gold) or not (grey). Not shown in a web browser.
func add_pin_button(on_press: Callable) -> TextureButton:
	pin_button = TextureButton.new()
	pin_button.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	pin_button.custom_minimum_size = Vector2(9, 9)
	pin_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pin_button.focus_mode = Control.FOCUS_NONE
	pin_button.pressed.connect(on_press)
	pin_button.visible = not WindowSizer.is_web()
	UiAnim.wire(pin_button)   # D3: a 2 px press-down
	_status_row.add_child(pin_button)
	show_pin(true)
	return pin_button


## Gold pin = always on top, grey pin = not.
func show_pin(on: bool) -> void:
	var state := "pin_on" if on else "pin_off"
	pin_button.texture_normal = load(UI_DIR + state + ".png")
	pin_button.texture_hover = load(UI_DIR + state + "_hover.png")
	pin_button.texture_pressed = pin_button.texture_hover
	pin_button.set_meta("pinned", on)


func set_status(text: String) -> void:
	_status.text = text


## What the status line says now (the deck mirrors it in portrait).
func status_text() -> String:
	return _status.text


## True when `text` fits the status line, measured with its font: one line on
## desktop, two on the phone layout (it wraps there, see enable_phone_status_wrap).
func status_fits(text: String) -> bool:
	var font := _status.get_theme_font("font")
	var fs := _status.get_theme_font_size("font_size")
	if _status.autowrap_mode == TextServer.AUTOWRAP_OFF and status_width_override <= 0.0:
		return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x <= _status.size.x
	var w := status_width_override if status_width_override > 0.0 else _status.size.x
	var h := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y
	return h <= font.get_height(fs) * 2 + 0.5


## `full` if it fits the status line, else `short` (N8: the long Auto lines).
func fit_status(full: String, short: String) -> String:
	return full if status_fits(full) else short


## Phone layout: the long touch hint wraps onto a second line instead of being
## cut off at the right edge. The strip is 48 px and has room for it; desktop
## stays one clipped line, exactly as before.
func enable_phone_status_wrap() -> void:
	_status.clip_text = false
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func has_selection() -> bool:
	return _group.get_pressed_button() != null


## The hover info box (for tests): null when hidden.
func info_box() -> PanelContainer:
	return _info if _info.visible else null


func info_lines() -> Array[Label]:
	var out: Array[Label] = []
	for c in _info_lines.get_children():
		out.append(c)
	return out


func _on_group_pressed(_b: BaseButton) -> void:
	_emit_current()


func _emit_current() -> void:
	var b := _group.get_pressed_button()
	if b == demolish_button:
		type_selected.emit({})
		demolish_toggled.emit(true)
		return
	demolish_toggled.emit(false)
	type_selected.emit(_types[_buttons.find(b)] if b else {})


# --- Barracks train row -------------------------------------------------------

## Replace the building row with train buttons. `entries`: [{icon: Texture2D,
## lines: PackedStringArray, on_press: Callable}].
func show_train(entries: Array) -> void:
	deselect()
	_train_entries = entries
	train_serial += 1
	for c in _train_row.get_children():
		_train_row.remove_child(c)
		c.queue_free()
	_train_buttons.clear()
	for e in entries:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = BUTTON_SIZE
		b.icon = e.icon
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_style_button(b, Color(0.5, 0.3, 0.2))
		b.pressed.connect(e.on_press)
		b.mouse_entered.connect(_show_lines.bind(b, e.lines))
		b.mouse_exited.connect(_hide_info)
		_train_row.add_child(b)
		_train_buttons.append(b)
	_queue_label = UiKit.label()
	_queue_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_train_row.add_child(_queue_label)
	_row.visible = false
	_train_row.visible = true
	_refresh_rows()


func hide_train() -> void:
	if _train_row and _train_row.visible:
		_train_row.visible = false
		_row.visible = true
		_refresh_rows()
		_hide_info()


func train_open() -> bool:
	return _train_row != null and _train_row.visible


func train_buttons() -> Array[Button]:
	return _train_buttons


func set_queue_text(t: String) -> void:
	if _queue_label:
		_queue_label.text = t


## The train row's entries ({icon, lines, on_press, label (optional: one short word)}),
## and what its queue box says now. The portrait deck shows both.
func train_entries() -> Array:
	return _train_entries


func queue_text() -> String:
	return _queue_label.text if _queue_label else ""


# --- Hover info box ---------------------------------------------------------

func _build_info_box() -> void:
	_info = PanelContainer.new()
	_info.top_level = true          # positioned in window coordinates
	_info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info.z_index = 10
	if ResourceLoader.exists(UI_DIR + "bar.png"):
		_info.add_theme_stylebox_override("panel", UiKit.tex_box("bar.png", 2, 3, 2))
	_info_lines = VBoxContainer.new()
	_info_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_info_lines.add_theme_constant_override("separation", 0)
	_info.add_child(_info_lines)
	_info.visible = false
	add_child(_info)


func _on_hover(i: int) -> void:
	var t := _types[i]
	var lines: PackedStringArray
	if _details.is_valid():
		lines = _details.call(t)
	else:
		lines = ["%s  %dx%d" % [t.name, t.size.x, t.size.y]]
	if i < 9:
		lines[0] = "[%d] %s" % [i + 1, lines[0]]
	if _locked.has(str(t.id)):
		lines.append("Locked: " + str(_locked[str(t.id)]))
	_show_lines(_buttons[i], lines)
	_color_cost(t)
	hovered_index = i


## Colour the unaffordable cost parts of the hover box just shown red (the line's
## own text and layout stay exactly as they were).
func _color_cost(t: Dictionary) -> void:
	if not _cost_parts.is_valid():
		return
	for c in _info_lines.get_children():
		if c is Label and str(c.text).begins_with("Cost: "):
			_mark_cost(c, str(c.text), "Cost: ".length(), _cost_parts.call(t))
			return


## Red child Labels laid over the unaffordable parts of `label` (one per short
## resource). Colour only: the base Label's text and size are untouched.
func _mark_cost(label: Label, line_text: String, line_start: int, parts: Array) -> void:
	var font: Font = label.get_theme_font("font")
	var fs: int = label.get_theme_font_size("font_size")
	var off := line_start
	for p in parts:
		var part_text := str(p.text)
		if not bool(p.ok):
			var mark := UiKit.label(part_text)
			mark.name = "CostBad_" + str(p.id)
			mark.set_meta("cost_bad", str(p.id))
			mark.add_theme_color_override("font_color", COST_RED)
			mark.add_theme_font_override("font", font)
			mark.add_theme_font_size_override("font_size", fs)
			label.add_child(mark)
			mark.size = mark.get_minimum_size()
			mark.position = Vector2(font.get_string_size(line_text.substr(0, off),
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0.0)
		off += part_text.length() + 1   # the single space between parts


func _show_lines(b: Control, lines: PackedStringArray) -> void:
	hovered_index = -2
	_hover_button = b
	for c in _info_lines.get_children():
		_info_lines.remove_child(c)
		c.queue_free()
	for line in lines:
		_info_lines.add_child(UiKit.label(line))
	_info.visible = true
	UiAnim.fade_in(_info)   # D3: the tooltip fades in over 0.1 s
	_info.reset_size()
	_place_info.call_deferred(b)
	_place_info(b)


## D3: the tooltip's fade keeps real seconds (nothing else here runs per frame).
func _process(delta: float) -> void:
	if _info != null and UiAnim.animating(_info):
		UiAnim.step(_info, GameSpeed.real_delta(delta))


## Above the toolbar, centred on the button, clamped inside the window.
func _place_info(button: Control) -> void:
	if not _info.visible or _hover_button != button:
		return
	_info.reset_size()
	var size := _info.get_combined_minimum_size()
	var win := get_viewport_rect().size
	var b := button.get_global_rect()
	var x := clampf(b.get_center().x - size.x / 2.0, 0.0, maxf(win.x - size.x, 0.0))
	var y := maxf(get_global_rect().position.y - size.y - 1.0, 0.0)
	_info.position = Vector2(roundf(x), roundf(y))
	_info.size = size


func _on_unhover(i: int) -> void:
	if hovered_index == i or _hover_button == _buttons[i]:
		_hide_info()


func hide_info() -> void:
	_hide_info()


func _hide_info() -> void:
	hovered_index = -1
	_hover_button = null
	if _info:
		_info.visible = false


# --- Shop mode (village mode) ------------------------------------------------

## Turns shop mode on (closed) or off (the row always shows, as before).
func set_shop_mode(on: bool) -> void:
	shop_mode = on
	if on and _closed_row == null:
		_closed_row = HBoxContainer.new()
		_closed_row.add_theme_constant_override("separation", GAP)
		_vbox.add_child(_closed_row)
		_vbox.move_child(_closed_row, _row.get_index() + 1)
		shop_button = Button.new()
		shop_button.focus_mode = Control.FOCUS_NONE
		shop_button.custom_minimum_size = Vector2(64, BUTTON_SIZE.y)
		shop_button.icon = _icon_for({"id": "shop", "color": Color("e0b020")})
		shop_button.text = "Shop [B]"
		shop_button.add_theme_font_size_override("font_size", FONT_SIZE)
		_style_button(shop_button, Color("e0b020"))
		shop_button.pressed.connect(open_shop)
		shop_button.mouse_entered.connect(_show_lines.bind(shop_button,
			PackedStringArray(["[B] Shop", "Buildings to place", "Locked ones show their goal"])))
		shop_button.mouse_exited.connect(_hide_info)
		_closed_row.add_child(shop_button)
	shop_open = not on
	_refresh_rows()


## Small shop icon at the left of the status line's buttons: opens/closes.
func add_shop_toggle(on_press: Callable) -> TextureButton:
	shop_toggle = TextureButton.new()
	shop_toggle.stretch_mode = TextureButton.STRETCH_KEEP_CENTERED
	shop_toggle.custom_minimum_size = Vector2(9, 9)
	shop_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	shop_toggle.focus_mode = Control.FOCUS_NONE
	var path := UI_DIR + "shop.png"
	if ResourceLoader.exists(path):
		shop_toggle.texture_normal = load(path)
		var hov := UI_DIR + "shop_hover.png"
		shop_toggle.texture_hover = load(hov) if ResourceLoader.exists(hov) else shop_toggle.texture_normal
	else:
		var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color("e0b020"))
		shop_toggle.texture_normal = ImageTexture.create_from_image(img)
	shop_toggle.pressed.connect(on_press)
	shop_toggle.mouse_entered.connect(_show_lines.bind(shop_toggle,
		PackedStringArray(["[B] Shop", "Open or close the build menu"])))
	shop_toggle.mouse_exited.connect(_hide_info)
	UiAnim.wire(shop_toggle)   # D3: a 2 px press-down
	_status_row.add_child(shop_toggle)
	_status_row.move_child(shop_toggle, 1)   # right after the status text
	return shop_toggle


func open_shop() -> void:
	if not shop_mode or shop_open:
		return
	shop_open = true
	_refresh_rows()
	shop_toggled.emit(true)


## Closing drops the building tool or Demolish too.
func close_shop() -> void:
	if not shop_mode or not shop_open:
		return
	if has_selection():
		deselect()
	shop_open = false
	_refresh_rows()
	_hide_info()
	shop_toggled.emit(false)


func toggle_shop() -> void:
	if shop_open:
		close_shop()
	else:
		open_shop()


## Building row, train row and closed-shop row: which one shows.
func _refresh_rows() -> void:
	if _row == null:
		return
	var training := _train_row != null and _train_row.visible
	if shop_mode:
		_row.visible = shop_open and not training
		if _shop_bg == null and ResourceLoader.exists(UI_DIR + "shop_frame.png"):
			_shop_bg = UiKit.tex_box("shop_frame.png", 4, 4, 2)
		if _shop_bg:
			add_theme_stylebox_override("panel", _shop_bg if shop_open else _bg)
	if _closed_row:
		_closed_row.visible = shop_mode and not shop_open and not training


## {type id: reason}: those buttons are greyed and can't be picked.
func set_locked(locks: Dictionary) -> void:
	_locked = locks.duplicate()
	for i in _buttons.size():
		var lk := _locked.has(str(_types[i].id))
		_buttons[i].disabled = lk
		_buttons[i].modulate = Color(0.5, 0.5, 0.55) if lk else Color.WHITE
		_set_lock_mark(_buttons[i], lk)
	var b := _group.get_pressed_button()
	if b and b != demolish_button and _locked.has(str(_types[_buttons.find(b)].id)):
		b.button_pressed = false
		_emit_current()


func is_locked(i: int) -> bool:
	return i >= 0 and i < _types.size() and _locked.has(str(_types[i].id))


func lock_reason(id: String) -> String:
	return str(_locked.get(id, ""))


func _set_lock_mark(b: Button, on: bool) -> void:
	var mark: TextureRect = b.get_node_or_null("Lock")
	if on and mark == null and ResourceLoader.exists(UI_DIR + "lock.png"):
		mark = TextureRect.new()
		mark.name = "Lock"
		mark.texture = load(UI_DIR + "lock.png")
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.position = Vector2(BUTTON_SIZE.x - 7, BUTTON_SIZE.y - 8)
		b.add_child(mark)
	if mark:
		mark.visible = on


# --- Looks ------------------------------------------------------------------

func _arrow(text: String, step: int) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(ARROW_WIDTH, BUTTON_SIZE.y)
	b.add_theme_font_size_override("font_size", FONT_SIZE)
	_style_button(b, Color(0.4, 0.4, 0.45))
	b.pressed.connect(func(): show_page(page + step))
	return b


func _style_button(b: Button, color: Color) -> void:
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, TEXT_COLOR)
	if ResourceLoader.exists(UI_DIR + "button.png"):
		var pressed := UiKit.tex_box("button_pressed.png", 3, 2, 2)
		b.add_theme_stylebox_override("normal", UiKit.tex_box("button.png", 3, 2, 2))
		b.add_theme_stylebox_override("hover", UiKit.tex_box("button_hover.png", 3, 2, 2))
		b.add_theme_stylebox_override("pressed", pressed)
		b.add_theme_stylebox_override("hover_pressed", pressed)
		b.add_theme_stylebox_override("disabled", UiKit.tex_box("button.png", 3, 2, 2))
	else:
		b.add_theme_stylebox_override("normal", _box(color.darkened(0.45), Color(0, 0, 0, 0)))
		b.add_theme_stylebox_override("hover", _box(color.darkened(0.25), Color(0, 0, 0, 0)))
		b.add_theme_stylebox_override("pressed", _box(color.darkened(0.1), Color.WHITE))
		b.add_theme_stylebox_override("hover_pressed", _box(color.darkened(0.1), Color.WHITE))
	UiAnim.wire(b)   # D3: a 2 px press-down on every button


## icons/<id>.png if it exists, else a 16x16 box in the data colour.
func _icon_for(t: Dictionary) -> Texture2D:
	var path := ICON_DIR + str(t.get("icon", t.id)) + ".png"
	if ResourceLoader.exists(path):
		return load(path)
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(t.color.darkened(0.55))
	img.fill_rect(Rect2i(1, 1, 14, 14), t.color)
	img.fill_rect(Rect2i(1, 1, 14, 1), t.color.lightened(0.25))
	return ImageTexture.create_from_image(img)




## 9-slice box from a pixel-art texture: `edge` px corners stay unscaled.


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = border
	s.set_border_width_all(1)
	s.set_content_margin_all(2)
	return s
