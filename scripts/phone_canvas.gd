extends Node
## Portrait layout (build plan steps 1 and 3): on the web build, on an upright
## phone-sized touch page, switch the canvas from 256 x 256 to 256 x N at
## runtime (get_window().content_scale_size) and back when the page turns. The
## rule is PhoneLayout.plan (scripts/phone_layout.gd, tested); the map area
## (camera, clicks, selection box) follows through main.apply_phone_layout().
## There is no deck yet: below the 256 x 256 map a coloured area (with 1 px
## test lines) shows how far the canvas reaches.
##
## Nothing is saved. Every other build (exe, desktop browser, tablet, sideways
## phone) keeps today's 256 x 256.

const PhoneLayout := preload("res://scripts/phone_layout.gd")
const BASE := PhoneLayout.BASE

var active := false            ## true while the canvas is 256 x N
var canvas_size := Vector2i(BASE, BASE)
var scale_px := 1              ## device px per game px of the last plan
var _band: Control
var _touch := false
var _last_win := Vector2i.ZERO   ## page size (device px) the canvas was last planned for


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
	var p := PhoneLayout.plan(win.size, dpr, _touch)
	active = p.on
	canvas_size = Vector2i(BASE, p.height)
	scale_px = p.scale
	win.content_scale_size = canvas_size
	var main := get_parent()
	if main != null and main.has_method("apply_phone_layout"):
		main.apply_phone_layout(p)   # camera, map clicks and selection box use the 256 x 256 map area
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
