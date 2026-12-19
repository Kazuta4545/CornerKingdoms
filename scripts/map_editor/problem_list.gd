extends VBoxContainer
## The inspector's problems list (stage 6): one button per problem, each drawn
## wrapped over as many lines as it needs, so the whole sentence is readable
## (an ItemList cut long lines with an ellipsis). Clicking a line still jumps to
## its tile: `item_selected` is the same signal the panel has always answered.
##
## It keeps the small ItemList-shaped API the panel and the suites use —
## `clear()`, `add_item(text)`, `item_count`, `get_item_text(i)`, `select(i)` and
## `item_selected` — so nothing else had to change.

## A line was clicked (or `select()` was called by the panel's own click test).
signal item_selected(index: int)

const SELECT_COLOR := DuskColours.GOLD2    ## gold2, the canvas' own pick colour

var _rows: Array[Button] = []
var _selected := -1


## How many problems are listed (the ItemList property the panel and the suites
## have always read).
var item_count: int:
	get:
		return _rows.size()


func _ready() -> void:
	name = "ProblemList"
	add_theme_constant_override("separation", 2)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Empty the list (every refresh rebuilds it from the document).
func clear() -> void:
	for row in _rows:
		remove_child(row)
		row.queue_free()
	_rows.clear()
	_selected = -1


## One problem, wrapped. A button, so a click is its own signal and long text
## reflows inside the inspector's width.
func add_item(text: String) -> void:
	var row := Button.new()
	row.name = "Problem%d" % (_rows.size() + 1)
	row.text = text
	row.focus_mode = Control.FOCUS_NONE
	row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.clip_text = false
	row.custom_minimum_size = Vector2(0, 0)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var at := _rows.size()
	row.pressed.connect(func() -> void:
		select(at)
		item_selected.emit(at))
	add_child(row)
	_rows.append(row)


func get_item_text(i: int) -> String:
	if i < 0 or i >= _rows.size():
		return ""
	return _rows[i].text


## Mark row `i` as the one picked (gold, the canvas' own pick colour).
func select(i: int) -> void:
	_selected = i
	for n in _rows.size():
		if n == i:
			_rows[n].add_theme_color_override("font_color", SELECT_COLOR)
		else:
			_rows[n].remove_theme_color_override("font_color")


## The row at `i` (the suites read its height to see it wrapped).
func row(i: int) -> Button:
	return _rows[i] if i >= 0 and i < _rows.size() else null
