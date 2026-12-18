extends PanelContainer
## Stockpile line across the top: one 8 px icon + amount per resource, then
## population, then the game speed marker ("x2" / "x3"; empty at x1).
## `text` mirrors Economy.stock_text() so tests and other code can
## read the whole line as a string.

const ICON_DIR := "res://assets/sprites/ui/"
const UiKit := preload("res://scripts/ui_kit.gd")
const UiAnim := preload("res://scripts/ui_anim.gd")
const FONT_COLOR := DuskColours.WHITE   # palette "white"
const FULL_COLOR := DuskColours.GOLD2   # palette "gold2": resource at its cap
const HUNGRY_COLOR := DuskColours.RED3 # palette "red3": out of Food
## QoL: amber while under a minute of Food is left at the current net rate
## (palette gold3, the alert colour the HUD People button uses). Red at 0 stays.
const LOW_FOOD_COLOR := DuskColours.GOLD3
const LOW_FOOD_SECONDS := 60.0
const SPEED_COLOR := DuskColours.GOLD2  # palette "gold2": game speed above x1
## D3: a stock number pops (scales 1.2 -> 1, flashes green / red) when it jumps
## by a lot in ONE refresh: POP_MIN or more, or POP_FRACTION of what was there,
## and never for a 1-2 unit wobble. A delivery of a load (+5 wood) on a small
## pile pops; the slow +1 of a working Farm does not.
const POP_MIN := 20.0
const POP_FRACTION := 0.10
const POP_FLOOR := 3.0

var text: String = ""
var speed_label: Label          ## "x2" / "x3" at the far right; hidden at x1
var _amounts: Dictionary = {}  ## resource id -> Label
var _pop: Label
var _row: HBoxContainer
var _last: Dictionary = {}      ## resource id -> the amount the bar showed before (the pop rule)
var low_food := false           ## the Food number is showing the amber warning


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
		amount.custom_minimum_size.x = 18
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
		var amount: float = economy.resources.get_amount(id)
		label.text = shown
		var color := FONT_COLOR
		if economy.resources.is_full(id):
			color = FULL_COLOR       # at the storage cap: build a Storehouse
		if economy.upkeep_per_worker.has(id) and economy.is_hungry():
			color = HUNGRY_COLOR     # out of Food: only Farms work
		elif id == "food" and economy.food_seconds_left() < LOW_FOOD_SECONDS:
			color = LOW_FOOD_COLOR   # under a minute of Food left at the net rate
		if id == "food":
			low_food = color == LOW_FOOD_COLOR
		label.add_theme_color_override("font_color", color)
		# D3: the number pops when it jumped by a lot since the last refresh.
		if _last.has(id):
			var d: float = amount - float(_last[id])
			if absf(d) >= POP_FLOOR and (absf(d) >= POP_MIN or absf(d) >= float(_last[id]) * POP_FRACTION):
				UiAnim.pop(label, d > 0.0)
		_last[id] = amount
	_pop.text = "Pop %d/%d" % [economy.pop_used(), economy.population_capacity()]


## True when Food should show the amber warning now: less than a minute left
## at the economy's own net rate (never while the net rate is >= 0).
func food_low(economy: Economy) -> bool:
	return economy.food_seconds_left() < LOW_FOOD_SECONDS


## The Label of resource `id` (null if the bar does not show it): tests read it.
func amount_label(id: String) -> Label:
	return _amounts.get(id, null)


## D3: the scale and colour flash of a number that just jumped keep real seconds.
func _process(delta: float) -> void:
	var real := GameSpeed.real_delta(delta)
	for id in _amounts:
		if UiAnim.animating(_amounts[id]):
			UiAnim.step(_amounts[id], real)


