extends PanelContainer
## Dusk A-select: the small info panel of the inspected thing (scripts/inspect.gd):
## its name (from the data JSON's name), "HP n/m" and one line of what it is doing.
## Reuses the UI kit's panel style and the game font; sits in the bottom-left
## corner of the map area, so it never covers the stock bar, the minimap or the
## phone deck (desktop 256 x 256 and the portrait phone layout). Updates while
## open; hidden when nothing is inspected, the thing died / was demolished, the
## inspection was cleared, the Esc menu opened or a dungeon is on screen.

const UiKit := preload("res://scripts/ui_kit.gd")
const COL_TITLE := DuskColours.GOLD2   ## palette gold2
const COL_DIM := DuskColours.GREY2     ## palette grey2
const MARGIN := 3.0
## The strip just above the map's bottom edge, where the tutorial hint banner
## sits on a desktop: the panel stays above it so its last line is never drawn
## across.
const BOTTOM_RESERVE := 18.0

var ins = null                       ## scripts/inspect.gd
var title_label: Label
var hp_label: Label
var line_label: Label


func build(p_ins) -> void:
	ins = p_ins
	name = "InspectPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiKit.tex_box("frame.png", 4, 4, 3))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	add_child(v)
	title_label = UiKit.label("")
	title_label.add_theme_color_override("font_color", COL_TITLE)
	v.add_child(title_label)
	hp_label = UiKit.label("")
	v.add_child(hp_label)
	line_label = UiKit.label("")
	line_label.add_theme_color_override("font_color", COL_DIM)
	v.add_child(line_label)
	place(Vector2i(256, 256))


## Full screen stage 2 hook (main.canvas_changed): the placement is computed
## from main's live canvas / map bottom in _place().
func place(_canvas: Vector2i) -> void:
	if visible:
		_place()


func _process(_delta: float) -> void:
	refresh()


## Refresh the labels from the inspector and re-place the panel (cheap; changes
## nothing while the text is the same).
func refresh() -> void:
	if ins == null:
		visible = false
		return
	var d: Dictionary = ins.info()
	var m = ins.main
	var blocked: bool = m != null and ((m.menu != null and m.menu.is_open()) \
		or (m.dungeons != null and m.dungeons.viewing != ""))
	if d.is_empty() or blocked:
		if visible:
			visible = false
		return
	var t := str(d.get("title", ""))
	var h := str(d.get("hp", ""))
	var l := str(d.get("line", ""))
	if title_label.text != t:
		title_label.text = t
	if hp_label.text != h:
		hp_label.text = h
	if line_label.text != l:
		line_label.text = l
	if hp_label.visible != (h != ""):
		hp_label.visible = h != ""
	if line_label.visible != (l != ""):
		line_label.visible = l != ""
	if not visible:
		visible = true
	_place()


## Bottom-left corner of the map area: above the desktop toolbar strip and its
## hint banner, above the phone deck (main.map_bottom() is the map's bottom row
## in both layouts).
func _place() -> void:
	if ins == null or ins.main == null:
		return
	var m = ins.main
	var canvas_w := 256
	if m.has_method("canvas_size"):
		canvas_w = maxi(canvas_w, int(m.canvas_size().x))
	var bottom := 208
	if m.camera != null:
		bottom = int(m.map_bottom())
	size = get_combined_minimum_size()
	var x: float = clampf(MARGIN, 0.0, maxf(0.0, float(canvas_w) - size.x - MARGIN))
	var y: float = maxf(0.0, float(bottom) - size.y - MARGIN - BOTTOM_RESERVE)
	position = Vector2(roundf(x), roundf(y))
