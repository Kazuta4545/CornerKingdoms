extends VBoxContainer
## Top-right corner, under the stock bar: the minimap and, under it, the two
## army buttons ("Melee Army" / "Ranged Army", each with a sword or bow icon
## and how many soldiers of that type are alive). M hides/shows all of it
## (the map's top-right corner sits under it; Q / E still pick the armies).

const MinimapScript := preload("res://scripts/minimap.gd")
const UI_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const TEXT_COLOR := Color("f4efe2")

var minimap: Control
var melee_button: Button
var ranged_button: Button
## "Dungeon" / "Town" view button under the army buttons. Hidden until a
## dungeon has soldiers inside (scripts/dungeons.gd shows it).
var view_button: Button
## City button (Settlements): "2/3" = city 2 of 3 on screen ("+" = one more
## can be founded), C / click = next one.
## Hidden until a Settlement is unlocked (scripts/settlements.gd).
var city_button: Button


func build(top: float, on_army: Callable) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 1)
	minimap = MinimapScript.new()
	add_child(minimap)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 1)
	add_child(row)
	melee_button = _army_button("army_melee.png", on_army.bind("melee"), row)
	ranged_button = _army_button("army_ranged.png", on_army.bind("ranged"), row)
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


## Adds the hidden city button (row under the view button).
func add_city_button(on_press: Callable) -> Button:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	city_button = _army_button("city.png", on_press, row)
	city_button.text = "Home"
	city_button.clip_text = true
	city_button.custom_minimum_size.x = minimap.custom_minimum_size.x
	row.visible = false
	city_button.set_meta("row", row)
	return city_button


func set_city_button(shown: bool, text: String) -> void:
	if city_button == null:
		return
	var row: Control = city_button.get_meta("row")
	if row.visible != shown or city_button.text != text:
		row.visible = shown
		city_button.text = text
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
	people_button.custom_minimum_size.x = minimap.custom_minimum_size.x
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
	var c := Color("ff8a6a") if bad else (Color("f6e49a") if alert else Color.WHITE)
	if people_button.modulate != c:
		people_button.modulate = c


## Controls that should stop clicks reaching the map.
func blockers() -> Array[Control]:
	var out: Array[Control] = [minimap, melee_button, ranged_button]
	if people_button:
		out.append(people_button)
	return out


func _army_button(icon: String, on_press: Callable, row: HBoxContainer) -> Button:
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
		b.add_theme_stylebox_override("normal", UiKit.tex_box("button.png", 3, 3, 1))
		b.add_theme_stylebox_override("hover", UiKit.tex_box("button_hover.png", 3, 3, 1))
		b.add_theme_stylebox_override("pressed", UiKit.tex_box("button_pressed.png", 3, 3, 1))
	b.pressed.connect(on_press)
	row.add_child(b)
	return b


