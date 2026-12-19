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
## Dusk C-life (U6): when a stock changes, the shown number rolls to the new
## value in ROLL_STEPS steps over ROLL_SECONDS (real time); only the shown
## number rolls, the real value and `text` change at once. Reduce motion: the
## final number at once.
const ROLL_SECONDS := 0.18
const ROLL_STEPS := 10

var text: String = ""
var speed_label: Label          ## "x2" / "x3" at the far right; hidden at x1
var _amounts: Dictionary = {}  ## resource id -> Label
var _pop: Label
var _row: HBoxContainer
var _last: Dictionary = {}      ## resource id -> the amount the bar showed before (the pop rule)
var low_food := false           ## the Food number is showing the amber warning
## U6: the number each label shows now, and the rolls in flight (id -> {from, to, t}).
var _shown: Dictionary = {}
var _roll: Dictionary = {}
## U6: the economy whose amounts the bar shows (the rolls step against it).
var economy_shown: Economy = null


func build(economy: Economy) -> void:
	economy_shown = economy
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
		var amount: float = economy.resources.get_amount(id)
		var target := floori(amount)
		if not _shown.has(id):
			_shown[id] = float(target)
			_set_shown(economy, id, target)
		elif float(_shown[id]) != float(target):
			# U6: roll the shown number (from wherever it is now) to the new value.
			if Look.motion():
				_roll[id] = {"from": float(_shown[id]), "to": float(target), "t": 0.0}
			else:
				_roll.erase(id)
				_shown[id] = float(target)
				_set_shown(economy, id, target)
		else:
			_roll.erase(id)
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


## U6: put `value` (a whole number) on resource `id`'s label, with the letter
## prefix when the bar has no icon for it.
func _set_shown(economy: Economy, id: String, value: int) -> void:
	var label: Label = _amounts.get(id, null)
	if label == null:
		return
	var shown := str(value)
	if not ResourceLoader.exists(ICON_DIR + "icon_%s.png" % id):
		shown = economy.short_names[id] + shown  # no icon: keep the letter
	if label.text != shown:
		label.text = shown


## U6: what resource `id`'s label shows right now (during a roll: the in-between
## number). Tests read this.
func shown_value(id: String) -> float:
	return float(_shown.get(id, 0.0))


## U6 / the HUD suites: the final text the label will show once any roll lands.
func final_text(economy: Economy, id: String) -> String:
	var value := str(floori(economy.resources.get_amount(id)))
	if not ResourceLoader.exists(ICON_DIR + "icon_%s.png" % id):
		value = economy.short_names[id] + value
	return value


## U6: one roll step for `id` at real time `real` (tests call this directly).
func step_roll(economy: Economy, real: float) -> void:
	for id in _roll.keys():
		var r: Dictionary = _roll[id]
		r.t = float(r.t) + real
		var k: float = clampf(float(r.t) / ROLL_SECONDS, 0.0, 1.0)
		if k >= 1.0:
			_shown[id] = float(r.to)
			_set_shown(economy, id, int(r.to))
			_roll.erase(id)
			continue
		# About ROLL_STEPS steps: the shown number only moves on a step.
		var f: float = floorf(k * float(ROLL_STEPS)) / float(ROLL_STEPS)
		var v: float = lerpf(float(r.from), float(r.to), f)
		_shown[id] = v
		_set_shown(economy, id, floori(v))


## True when Food should show the amber warning now: less than a minute left
## at the economy's own net rate (never while the net rate is >= 0).
func food_low(economy: Economy) -> bool:
	return economy.food_seconds_left() < LOW_FOOD_SECONDS


## The Label of resource `id` (null if the bar does not show it): tests read it.
func amount_label(id: String) -> Label:
	return _amounts.get(id, null)


## D3: the scale and colour flash of a number that just jumped keep real seconds;
## U6: so do the stock number rolls (this node's economy is the one it shows).
func _process(delta: float) -> void:
	var real := GameSpeed.real_delta(delta)
	for id in _amounts:
		if UiAnim.animating(_amounts[id]):
			UiAnim.step(_amounts[id], real)
	if not _roll.is_empty() and economy_shown != null:
		step_roll(economy_shown, real)


