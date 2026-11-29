extends VBoxContainer
## Top-right corner, under the stock bar: the minimap and, under it, the two
## army buttons ("Melee Army" / "Ranged Army", each with a sword or bow icon
## and how many soldiers of that type are alive). M hides/shows all of it
## (the map's top-right corner sits under it; Q / E still pick the armies).

const MinimapScript := preload("res://scripts/minimap.gd")
const UI_DIR := "res://assets/sprites/ui/"
const TEXT_COLOR := Color("f4efe2")

var minimap: Control
var melee_button: Button
var ranged_button: Button
var _row: HBoxContainer
## "Dungeon" / "Town" view button under the army buttons. Hidden until a
## dungeon has soldiers inside (scripts/dungeons.gd shows it).
var view_button: Button


func build(top: float, on_army: Callable) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 1)
	minimap = MinimapScript.new()
	add_child(minimap)
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 1)
	add_child(_row)
	melee_button = _army_button("army_melee.png", on_army.bind("melee"))
	ranged_button = _army_button("army_ranged.png", on_army.bind("ranged"))
	position = Vector2(0, top)
	_place.call_deferred()


## Keep the whole HUD flush with the right edge of the 256 px view.
func _place() -> void:
	reset_size()
	var w := get_combined_minimum_size().x
	position.x = get_viewport_rect().size.x - w
	size = get_combined_minimum_size()


func setup_minimap(model, catalog, territory, army, caves, camera) -> void:
	minimap.setup(model, catalog, territory, army, caves, camera)
	var w := minimap.custom_minimum_size.x
	melee_button.custom_minimum_size.x = floorf((w - 1) / 2.0)
	ranged_button.custom_minimum_size.x = ceilf((w - 1) / 2.0)
	_place()


func toggle_minimap() -> void:
	visible = not visible


func set_counts(melee: int, ranged: int) -> void:
	melee_button.text = str(melee)
	ranged_button.text = str(ranged)


## Adds the hidden Town/Dungeon view button (third row).
func add_view_button(on_press: Callable) -> Button:
	var holder := _row
	_row = HBoxContainer.new()
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
	view_button = _army_button("view_toggle.png", on_press)
	view_button.text = "Dungeon"
	view_button.custom_minimum_size.x = minimap.custom_minimum_size.x
	_row.visible = false
	var row := _row
	_row = holder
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


## Controls that should stop clicks reaching the map.
func blockers() -> Array[Control]:
	return [minimap, melee_button, ranged_button]


func _army_button(icon: String, on_press: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	if ResourceLoader.exists(UI_DIR + icon):
		b.icon = load(UI_DIR + icon)
	b.text = "0"
	b.add_theme_font_size_override("font_size", 8)
	b.add_theme_constant_override("h_separation", 2)
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, TEXT_COLOR)
	if ResourceLoader.exists(UI_DIR + "button.png"):
		b.add_theme_stylebox_override("normal", _tex_box("button.png"))
		b.add_theme_stylebox_override("hover", _tex_box("button_hover.png"))
		b.add_theme_stylebox_override("pressed", _tex_box("button_pressed.png"))
	b.pressed.connect(on_press)
	_row.add_child(b)
	return b


func _tex_box(file: String) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UI_DIR + file)
	s.set_texture_margin_all(3)
	s.content_margin_left = 3
	s.content_margin_right = 3
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	return s
