extends Node2D
## A small "+N" that rises (RISE px over LIFE s) and fades: what a building
## just did for the city's impressiveness (main.gd, on placement; impress.gd
## knows the number). Drawn with the fallback font in palette gold, so it needs
## no art. Frees itself when it is done; tests find them by the "float_text"
## group.

const RISE := 12.0
const LIFE := 1.0
const FONT_SIZE := preload("res://scripts/ui_kit.gd").FONT_SIZE
const COLOR := DuskColours.GOLD2   ## palette gold2 (impress.gd's points)

var text := ""
var age := 0.0


## Show `p_text` at world position `at` (the middle of the building's top edge).
func setup(p_text: String, at: Vector2) -> void:
	text = p_text
	position = at
	z_index = 4
	add_to_group("float_text")


func _process(delta: float) -> void:
	delta = GameSpeed.real_delta(delta)   # "+2 Imp" rises in real seconds
	age += delta
	if age >= LIFE:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t := clampf(age / LIFE, 0.0, 1.0)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var col := COLOR
	col.a = 1.0 - t
	draw_string(font, Vector2(-roundf(w / 2.0), -roundf(RISE * t)), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, col)
