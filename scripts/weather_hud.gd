extends Control
## Dusk A-weather: the small placeholder weather icon (the real weather look
## comes in a later job). A 14 x 14 pixel-art glyph drawn with _draw() from
## palette colours, on the UI layer in the top-left quadrant: under the stock
## bar on the left edge, or under the village quest panel when that is there
## (weather.gd's _hud_y()); never over the stock bar, the minimap or the phone
## deck. Hidden while the weather is clear. A cloud with drops (rain), fog
## bands, a cloud with a gold bolt (storm) or a snowflake (snow).

const SIZE := 14
const PAD := 1.0
const C_PLATE := DuskColours.OUTLINE     ## outline
const C_CLOUD := DuskColours.GREY4     ## grey4
const C_CLOUD_SHADE := DuskColours.GREY3  ## grey3
const C_CLOUD_DARK := DuskColours.GREY1   ## grey2
const C_RAIN := DuskColours.BLUE2      ## water blue
const C_BOLT := DuskColours.GOLD2      ## gold2
const C_FLAKE := DuskColours.WHITE     ## white
const C_FOG := DuskColours.GREY4       ## grey4
const C_FOG_SHADE := DuskColours.GREY3 ## grey3

var weather: Node = null
var kind := ""


## `left` and `top` in canvas pixels (the icon is 14 x 14 from there).
func setup(p_weather: Node, top: float) -> void:
	weather = p_weather
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	position = Vector2(PAD, top)
	visible = false


## The kind to draw ("" = hidden).
func set_kind(k: String) -> void:
	if k == kind:
		return
	kind = k
	visible = k != ""
	queue_redraw()


func _draw() -> void:
	if kind == "":
		return
	draw_rect(Rect2(0, 0, SIZE, SIZE), Color(C_PLATE.r, C_PLATE.g, C_PLATE.b, 0.72))
	match kind:
		"rain":
			_cloud(C_CLOUD, C_CLOUD_SHADE)
			for d in [Vector2(3, 6), Vector2(7, 7), Vector2(11, 6), Vector2(5, 10), Vector2(9, 10)]:
				_px(d.x, d.y, C_RAIN, 2)
		"storm":
			_cloud(C_CLOUD_SHADE, C_CLOUD_DARK)
			for b in [Vector2(8, 5), Vector2(7, 6), Vector2(8, 6), Vector2(6, 7), Vector2(7, 7),
					Vector2(7, 8), Vector2(8, 8), Vector2(6, 9), Vector2(5, 10)]:
				_px(b.x, b.y, C_BOLT)
		"fog":
			for band in [[3, 1, 12, C_FOG], [4, 3, 8, C_FOG_SHADE], [6, 2, 10, C_FOG],
					[7, 4, 9, C_FOG_SHADE], [9, 1, 9, C_FOG], [10, 4, 8, C_FOG_SHADE]]:
				draw_rect(Rect2(float(band[1]), float(band[0]), float(band[2]), 1.0), band[3])
		"snow":
			draw_rect(Rect2(7, 3, 1, 8), C_FLAKE)
			draw_rect(Rect2(3, 7, 8, 1), C_FLAKE)
			for t in [[7, 2], [7, 11], [2, 7], [11, 7]]:
				_px(t[0], t[1], C_FLAKE)
			for t in [[5, 5], [9, 5], [5, 9], [9, 9]]:
				_px(t[0], t[1], C_FLAKE)
			_px(7, 7, C_RAIN)


## A 12 px cloud across rows 1..4: bright body, shaded underside.
func _cloud(body: Color, shade: Color) -> void:
	draw_rect(Rect2(4, 1, 6, 1), body)
	draw_rect(Rect2(2, 2, 10, 1), body)
	draw_rect(Rect2(1, 3, 12, 1), body)
	draw_rect(Rect2(1, 4, 12, 1), shade)


func _px(x, y, c: Color, h: int = 1) -> void:
	draw_rect(Rect2(float(x), float(y), 1.0, float(h)), c)
