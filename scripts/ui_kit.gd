extends RefCounted
## Shared look for the UI built in code (toolbar, pause menu, HUD, stock bar):
## 9-slice boxes cut from the pixel-art UI sprites and 8 px palette-white
## labels, plus the "is the mouse over the UI?" test both map views use.
##   const UiKit := preload("res://scripts/ui_kit.gd")

const UI_DIR := "res://assets/sprites/ui/"
const FONT_SIZE := 8
const TEXT_COLOR := Color("f4efe2")   # palette white


## 9-slice box from ui/<file>: `edge` px borders, `pad_x`/`pad_y` padding inside.
static func tex_box(file: String, edge: int, pad_x: int, pad_y: int) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = load(UI_DIR + file)
	s.set_texture_margin_all(edge)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s


## 8 px palette-white label that lets mouse clicks through.
static func label(text: String = "", min_w: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size.x = min_w
	l.add_theme_font_size_override("font_size", FONT_SIZE)
	l.add_theme_color_override("font_color", TEXT_COLOR)
	l.add_theme_constant_override("line_spacing", 0)
	return l


## True if window pixel `pos` is over a visible control in `blockers`.
static func over_any(blockers: Array[Control], pos: Vector2) -> bool:
	for c in blockers:
		if c and c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			return true
	return false
