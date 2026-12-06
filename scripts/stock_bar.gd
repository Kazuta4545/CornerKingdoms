extends PanelContainer
## Stockpile line across the top: one 8 px icon + amount per resource, then
## population, then the game speed marker ("x2" / "x3"; empty at x1).
## `text` mirrors Economy.stock_text() so tests and other code can
## read the whole line as a string.

const ICON_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const FONT_COLOR := Color("f4efe2")   # palette "white"
const FULL_COLOR := Color("e6bf3e")   # palette "gold2": resource at its cap
const HUNGRY_COLOR := Color("d9714a") # palette "red3": out of Food
const SPEED_COLOR := Color("e6bf3e")  # palette "gold2": game speed above x1

var text: String = ""
var speed_label: Label          ## "x2" / "x3" at the far right; hidden at x1
var _amounts: Dictionary = {}  ## resource id -> Label
var _pop: Label
var _row: HBoxContainer


func build(economy: Economy) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	var bg := StyleBoxTexture.new()
	bg.texture = load(ICON_DIR + "bar.png")
	bg.set_texture_margin_all(2)
	bg.content_margin_left = 3
	bg.content_margin_right = 3
	bg.content_margin_top = 1
	bg.content_margin_bottom = 1
	add_theme_stylebox_override("panel", bg)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 2)
	add_child(row)
	_row = row

	for id in economy.resources.ids:
		var icon_path := ICON_DIR + "icon_%s.png" % id
		if ResourceLoader.exists(icon_path):
			var icon := TextureRect.new()
			icon.texture = load(icon_path)
			icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.add_child(icon)
		var amount := UiKit.label()
		amount.custom_minimum_size.x = 22
		row.add_child(amount)
		_amounts[id] = amount

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(spacer)
	_pop = UiKit.label()
	row.add_child(_pop)
	speed_label = UiKit.label()
	speed_label.add_theme_color_override("font_color", SPEED_COLOR)
	speed_label.visible = false
	row.add_child(speed_label)


## The game speed marker: "x2" / "x3" on the right of the line, nothing at x1.
func set_speed(n: int) -> void:
	speed_label.text = "x%d" % n if n > 1 else ""
	speed_label.visible = n > 1


## Village mode: the impressiveness meter goes just left of Pop.
func add_meter(meter: Control) -> void:
	_row.add_child(meter)
	_row.move_child(meter, _pop.get_index())


func refresh(economy: Economy) -> void:
	text = economy.stock_text()
	for id in _amounts:
		var label: Label = _amounts[id]
		var shown := str(floori(economy.resources.get_amount(id)))
		if not ResourceLoader.exists(ICON_DIR + "icon_%s.png" % id):
			shown = economy.short_names[id] + shown  # no icon: keep the letter
		label.text = shown
		var color := FONT_COLOR
		if economy.resources.is_full(id):
			color = FULL_COLOR       # at the storage cap: build a Storehouse
		if economy.upkeep_per_worker.has(id) and economy.is_hungry():
			color = HUNGRY_COLOR     # out of Food: only Farms work
		label.add_theme_color_override("font_color", color)
	_pop.text = "Pop %d/%d" % [economy.pop_used(), economy.population_capacity()]


