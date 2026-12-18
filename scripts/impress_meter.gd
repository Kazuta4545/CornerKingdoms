extends HBoxContainer
## Impressiveness meter in the stock bar (village mode): a star, a 24 px bar
## that fills toward the next level, and the number. Hover shows the level
## text in the status line (village.gd), a click / tap opens the People panel.

signal pressed
signal hovered

const UiKit := preload("res://scripts/ui_kit.gd")
const UI_DIR := "res://assets/sprites/ui/"
const BAR_W := 24
const COL_BG := DuskColours.OUTLINE
const COL_EMPTY := DuskColours.GREY0
const COL_FILL := DuskColours.GOLD2
const COL_TOP := DuskColours.GOLD3

var icon: TextureRect
var bar: Control
var number: Label
var frac := 0.0
var level := 0
var top := false


func build() -> void:
	name = "ImpressMeter"
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_theme_constant_override("separation", 2)
	icon = TextureRect.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	if ResourceLoader.exists(UI_DIR + "icon_star.png"):
		icon.texture = load(UI_DIR + "icon_star.png")
	add_child(icon)
	bar = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(BAR_W, 8)
	bar.draw.connect(_draw_bar)
	add_child(bar)
	number = UiKit.label("0")
	number.custom_minimum_size.x = 14
	add_child(number)
	mouse_entered.connect(hovered.emit)


func set_state(value: float, p_frac: float, p_level: int, p_top: bool) -> void:
	var text := str(floori(value))
	if number.text != text:
		number.text = text
	if not is_equal_approx(frac, p_frac) or level != p_level or top != p_top:
		frac = p_frac
		level = p_level
		top = p_top
		bar.queue_redraw()


func _draw_bar() -> void:
	var r := Rect2(Vector2(0, 2), Vector2(BAR_W, 4))
	bar.draw_rect(r.grow(1), COL_BG)
	bar.draw_rect(r, COL_EMPTY)
	var w := roundi(BAR_W * clampf(frac, 0.0, 1.0))
	if w > 0:
		bar.draw_rect(Rect2(r.position, Vector2(w, r.size.y)), COL_TOP if top else COL_FILL)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		pressed.emit()
