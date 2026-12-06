extends Node
## SPIKE (portrait layout, build-plan step 1): on the web build, on an upright
## phone-sized touch page, switch the canvas from 256 x 256 to 256 x N at
## runtime (get_window().content_scale_size) and back when the page turns.
## There is no deck yet: below the 256 x 256 map square a coloured area (with
## 1 px test lines) shows how far the canvas reaches. Step 2 replaces plan()
## with the tested scripts/phone_layout.gd.
##
## Nothing is saved. Every other build (exe, desktop browser, tablet, sideways
## phone) keeps today's 256 x 256.

const BASE := 256
const MIN_DECK := 160          ## smallest deck, game px
const MAX_CSS_WIDTH := 600.0   ## wider pages (tablets) keep today's layout
const MIN_TALLNESS := 1.3      ## page height / width

var active := false            ## true while the canvas is 256 x N
var canvas_size := Vector2i(BASE, BASE)
var scale_px := 1              ## device px per game px of the last plan
var _band: Control
var _touch := false
var _last_win := Vector2i.ZERO   ## page size (device px) the canvas was last planned for


## `win_px` = the page in device px, `dpr` = device px per css px.
## Returns {on, scale (device px per game px), height (canvas height, game px)}.
static func plan(win_px: Vector2i, dpr: float, touch: bool) -> Dictionary:
	var off := {"on": false, "scale": 1, "height": BASE}
	if not touch or dpr <= 0.0 or win_px.x <= 0 or win_px.y <= 0:
		return off
	var css_w := win_px.x / dpr
	var css_h := win_px.y / dpr
	if css_w > MAX_CSS_WIDTH or css_h < MIN_TALLNESS * css_w:
		return off
	var s := mini(win_px.x / BASE, win_px.y / (BASE + MIN_DECK))
	if s < 1:
		return off
	# One device px is left spare on purpose: with a canvas height that fills the page
	# exactly (498 x 4 = 1992) Godot's integer scaling dropped to 3 device px per game
	# px (step 1 spike, measured), while 497 x 4 = 1988 keeps 4.
	return {"on": true, "scale": s, "height": (win_px.y - 1) / s}


func _ready() -> void:
	_touch = DisplayServer.is_touchscreen_available()
	_band = Control.new()
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band.draw.connect(_draw_band)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	layer.add_child(_band)
	_band.visible = false
	get_window().size_changed.connect(_apply)
	_apply()


## The web page's size changes (phone turned, browser bars hiding) do not
## reach Window.size_changed while content_scale_size is fixed (seen in the
## step 1 spike: no signal on rotation), so the window size is checked every
## frame as well.
func _process(_delta: float) -> void:
	if get_window().size != _last_win:
		_apply()


func _apply() -> void:
	var win := get_window()
	_last_win = win.size
	var dpr := DisplayServer.screen_get_scale()
	var p := plan(win.size, dpr, _touch)
	active = p.on
	canvas_size = Vector2i(BASE, p.height)
	scale_px = p.scale
	win.content_scale_size = canvas_size
	_band.position = Vector2(0, BASE)
	_band.size = Vector2(BASE, canvas_size.y - BASE)
	_band.visible = active
	_band.queue_redraw()
	print("phone_canvas: win=%s dpr=%.2f touch=%s -> on=%s scale=%d canvas=%s viewport=%s" % [
		win.size, dpr, _touch, active, scale_px, canvas_size,
		get_viewport().get_visible_rect().size])


func _draw_band() -> void:
	var w := int(_band.size.x)
	var h := int(_band.size.y)
	_band.draw_rect(Rect2(0, 0, w, h), Color8(43, 36, 51))          # palette: shadow
	var gold := Color8(230, 191, 62)                                   # gold2
	_band.draw_rect(Rect2(0, 0, w, 1), gold)                           # 1 game px frame
	_band.draw_rect(Rect2(0, h - 1, w, 1), gold)
	_band.draw_rect(Rect2(0, 0, 1, h), gold)
	_band.draw_rect(Rect2(w - 1, 0, 1, h), gold)
	# 1 px stripes (white / blue0): every run must be exactly one scale step wide
	for x in range(8, w - 8):
		var c := Color8(244, 239, 226) if (x % 2) == 0 else Color8(38, 58, 102)
		_band.draw_rect(Rect2(x, 14, 1, 6), c)
	# 1 px horizontal stripes on the left edge, for the vertical direction
	for y in range(30, h - 30):
		var c2 := Color8(244, 239, 226) if (y % 2) == 0 else Color8(38, 58, 102)
		_band.draw_rect(Rect2(8, y, 12, 1), c2)
