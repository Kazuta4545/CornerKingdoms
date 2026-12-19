extends VBoxContainer
## Top-right corner, under the stock bar: the minimap and, under it, the ARMY
## FLAGS (armies.gd, Black & White 2 style): one button per flag, in the army's
## colour, showing how many soldiers it holds. A click selects that army; a
## second click on the same flag moves the camera to it. The two old
## soldier-type buttons are gone (Q / E step through the armies instead).
## M hides/shows all of it.

const MinimapScript := preload("res://scripts/minimap.gd")
const UI_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const TEXT_COLOR := DuskColours.WHITE

var minimap: Control
## One button per army flag: [{button, id}], made as armies appear.
var flag_buttons: Array = []
var on_flag: Callable            ## func(flag id): select it, or jump to it
var armies: Armies
## The map on screen decides which flags show: null = the town (every flag),
## else a dungeon world's army (only the flags with soldiers down there).
var flag_source: Node2D = null
## "Dungeon" / "Town" view button under the army buttons. Hidden until a
## dungeon has soldiers inside (scripts/dungeons.gd shows it).
var view_button: Button
## Portrait phone layout: the army and People buttons are in the deck's action row, so
## their rows are hidden here (the minimap and the Dungeon / Town button stay).
var phone := false
## Dusk B-uiclear: the minimap and the buttons catch clicks only while the
## HudFade column is full (hovered / touched); faded, the column lets clicks
## through to the map.
var catching := true


func build(top: float, p_on_flag: Callable) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 1)
	on_flag = p_on_flag
	minimap = MinimapScript.new()
	add_child(minimap)
	flag_row = GridContainer.new()
	flag_row.columns = FLAG_COLUMNS
	flag_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag_row.add_theme_constant_override("h_separation", 1)
	flag_row.add_theme_constant_override("v_separation", 1)
	add_child(flag_row)
	position = Vector2(0, top)
	_place.call_deferred()


## The row the flag buttons sit in (hidden while there is no army): a grid of
## FLAG_COLUMNS, so eight armies make two rows of four under the minimap and
## every flag keeps the same 40 x 14 px button it always had.
var flag_row: GridContainer
## Flags per row. Four 40 px buttons fill the minimap's corner nicely; eight
## would run 327 px across a 256 px screen, so they wrap.
const FLAG_COLUMNS := 4


## Keep the whole HUD flush with the right edge of the view.
func _place() -> void:
	reset_size()
	position.x = get_viewport_rect().size.x - get_combined_minimum_size().x
	size = get_combined_minimum_size()


## Full screen stage 2: the right edge is the canvas's right edge, whatever size
## main.apply_canvas() sets (main.canvas_changed). The stock bar above is anchored,
## so only the width matters here.
func place(canvas: Vector2i) -> void:
	reset_size()
	size = get_combined_minimum_size()
	position.x = canvas.x - size.x


func setup_minimap(model, catalog, territory, army, caves, camera, p_armies = null) -> void:
	minimap.setup(model, catalog, territory, army, caves, camera)
	armies = p_armies
	if armies != null:
		armies.changed.connect(refresh_flags)
	refresh_flags()
	_place()


## The map on screen changed: the town (null) or a dungeon world's army.
func set_flag_source(node: Node2D) -> void:
	flag_source = node
	refresh_flags()


## The flags the corner shows right now, in the order they were made.
func shown_flags() -> Array:
	if armies == null:
		return []
	if flag_source == null:
		return armies.flags
	var out := []
	for f in armies.flags:
		if not armies.units_in(flag_source, int(f.id)).is_empty():
			out.append(f)
	return out


func flag_count(f: Dictionary) -> int:
	if flag_source == null:
		return int(armies.count_of(int(f.id)))
	return armies.units_in(flag_source, int(f.id)).size()


## One button per flag: its colour on the flag icon and its living count. A
## flag with no button yet gets one; a disbanded flag's button hides.
func refresh_flags() -> void:
	if armies == null or flag_row == null:
		return
	var shown := shown_flags()
	while flag_buttons.size() < shown.size():
		var b := _army_button("flag_icon.png", _pressed_flag.bind(flag_buttons.size()), flag_row)
		b.custom_minimum_size.x = 40
		flag_buttons.append({"button": b, "id": 0})
	for i in flag_buttons.size():
		var entry: Dictionary = flag_buttons[i]
		var b: Button = entry.button
		if i >= shown.size():
			b.visible = false
			entry.id = 0
			continue
		var f: Dictionary = shown[i]
		entry.id = int(f.id)
		b.visible = true
		b.text = str(flag_count(f))
		var c := Color(str(f.colour))
		for k in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(k, c)
		b.tooltip_text = "%s (%d)" % [armies.label(str(f.kind)), flag_count(f)]
		b.modulate = Color(1, 1, 1) if armies.selected_id == int(f.id) else DuskColours.GREY4
	flag_row.visible = shown.size() > 0
	_place()


## The button's own index; the id is read at press time (flags come and go).
func _pressed_flag(index: int) -> void:
	if index < flag_buttons.size() and on_flag.is_valid():
		on_flag.call(int(flag_buttons[index].id))


## The portrait layout turned on or off (main.apply_phone_layout).
func set_phone(on: bool) -> void:
	phone = on
	flag_row.visible = not on and shown_flags().size() > 0
	if people_button != null:
		people_button.get_parent().visible = not on
	_place()


func toggle_minimap() -> void:
	visible = not visible


## Adds the hidden Town/Dungeon view button (third row).
func add_view_button(on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	view_button = _army_button("view_toggle.png", on_press, row)
	view_button.text = "Dungeon"
	view_button.custom_minimum_size.x = minimap.custom_minimum_size.x
	row.visible = false
	view_button.set_meta("row", row)
	return view_button


func set_view_button(shown: bool, text: String) -> void:
	if view_button == null:
		return
	var row: Control = view_button.get_meta("row")
	if row.visible != shown or view_button.text != text:
		row.visible = shown
		view_button.text = text
		_place()


## People button (village mode): opens the People panel; shows how many
## villagers are idle. Row under the minimap and the army buttons.
var people_button: Button


func add_people_button(on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	people_button = _army_button("people.png", on_press, row)
	people_button.text = "People"
	people_button.clip_text = true
	people_button.add_theme_constant_override("h_separation", 1)   # "People" needs the 1 px (it read "Peopl")
	people_button.custom_minimum_size.x = minimap.custom_minimum_size.x
	row.visible = not phone
	_place()
	return people_button


## `bad`: villagers are unhappy, a "!" in front and a red tint.
func set_people_button(text: String, alert: bool, bad := false) -> void:
	if people_button == null:
		return
	if bad:
		text = "! " + text
	if people_button.text != text:
		people_button.text = text
	var c := DuskColours.RED3 if bad else (DuskColours.GOLD3 if alert else Color.WHITE)
	if people_button.modulate != c:
		people_button.modulate = c


## Controls that should stop clicks reaching the map.
func blockers() -> Array[Control]:
	var out: Array[Control] = [minimap]
	for entry in flag_buttons:
		out.append(entry.button)
	if people_button:
		out.append(people_button)
	return out


## Catch clicks (HUD column full) or let them through to the map (faded /
## stepped aside). HudFade calls it through main.
func set_catching(on: bool) -> void:
	catching = on
	var f: int = Control.MOUSE_FILTER_STOP if on else Control.MOUSE_FILTER_IGNORE
	if minimap != null:
		minimap.mouse_filter = f
	for entry in flag_buttons:
		var b: Button = entry.button
		if b != null:
			b.mouse_filter = f
	if people_button != null:
		people_button.mouse_filter = f
	if view_button != null:
		view_button.mouse_filter = f


func _army_button(icon: String, on_press: Callable, row: Container) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(UI_DIR + icon):
		b.icon = load(UI_DIR + icon)
	b.text = "0"
	b.add_theme_font_size_override("font_size", UiKit.FONT_SIZE)
	b.add_theme_constant_override("h_separation", 2)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, TEXT_COLOR)
	if ResourceLoader.exists(UI_DIR + "button.png"):
		b.add_theme_stylebox_override("normal", UiKit.tex_box("button.png", 3, 3, 1))
		b.add_theme_stylebox_override("hover", UiKit.tex_box("button_hover.png", 3, 3, 1))
		b.add_theme_stylebox_override("pressed", UiKit.tex_box("button_pressed.png", 3, 3, 1))
	b.pressed.connect(on_press)
	UiAnim.wire(b)   # D3: a 2 px press-down on every button
	b.mouse_filter = Control.MOUSE_FILTER_STOP if catching else Control.MOUSE_FILTER_IGNORE
	row.add_child(b)
	return b


