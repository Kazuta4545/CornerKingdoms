extends RefCounted
## Shared look for the UI built in code (toolbar, pause menu, HUD, stock bar):
## 9-slice boxes cut from the pixel-art UI sprites and palette-white labels in
## the project font (Pixelify Sans, project.godot gui/theme/custom_font), plus the "is the mouse over the UI?" test both map views use.
##   const UiKit := preload("res://scripts/ui_kit.gd")

const UI_DIR := "res://assets/sprites/ui/"
## The one UI text size. Pixelify Sans is drawn on a grid of about 1/11 em, so
## 10 and 11 land every glyph on whole pixels (7 px capitals) with smoothing off;
## 8 and 9 lose strokes (e reads as o). 10 is the narrower of the two.
const FONT_SIZE := 10
const TEXT_COLOR := DuskColours.WHITE   # palette white
const COST_RED := DuskColours.RED3     ## palette red3: a cost part the stock can't pay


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


## Palette-white label in the UI text size that lets mouse clicks through.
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


## Red child Labels laid over the unaffordable cost parts of `target` (one per
## part with `ok == false`): colour only, the Label's text and layout stay as
## they were. `line` is the text the parts were cut from, `line_start` the column
## the first part begins at. Skips the rebuild while the line, the start and the
## parts' ok flags are unchanged (cheap enough to call every frame).
static func sync_cost_marks(target: Label, line: String, line_start: int, parts: Array) -> void:
	var sig := "%s|%d" % [line, line_start]
	for p in parts:
		sig += "|%s:%s" % [str(p.id), "1" if bool(p.ok) else "0"]
	if str(target.get_meta("cost_sig", "")) == sig:
		return
	target.set_meta("cost_sig", sig)
	for c in target.get_children():
		if c is Label and c.has_meta("cost_bad"):
			target.remove_child(c)
			c.queue_free()
	if line_start < 0 or parts.is_empty():
		return
	var font: Font = target.get_theme_font("font")
	var fs: int = target.get_theme_font_size("font_size")
	var off := line_start
	for p in parts:
		var part_text := str(p.text)
		if not bool(p.ok):
			var mark := label(part_text)
			mark.name = "CostBad_" + str(p.id)
			mark.set_meta("cost_bad", str(p.id))
			mark.add_theme_color_override("font_color", COST_RED)
			mark.add_theme_font_override("font", font)
			mark.add_theme_font_size_override("font_size", fs)
			target.add_child(mark)
			mark.size = mark.get_minimum_size()
			mark.position = Vector2(font.get_string_size(line.substr(0, off),
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0.0)
		off += part_text.length() + 1
