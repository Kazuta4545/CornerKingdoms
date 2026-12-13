class_name WindowSwitch
extends Node
## Full screen stage 4 (docs/FULLSCREEN_PLAN.md): the one place a window mode
## changes. Corner (today's 256 x N window in the bottom-right corner, or where
## the player dragged it), Window (a normal resizable window whose size is the
## game's canvas x the pixel size) and Full screen (the current screen), on the
## desktop; Normal / Full screen in a browser. Esc > Settings > Window and F11
## call it; it saves the mode in settings.cfg and asks main.apply_canvas() for
## the canvas WindowMode.plan() gives.
##
## Every call to the real window (DisplayServer / Window flags, mode, size,
## position, the content scale) goes through ONE adapter it is given, so
## tests/test_window_switch.gd passes a recording fake and checks the exact
## calls with no real window. The adapter is a plain RefCounted:
##   set_borderless(on) / set_resizable(on) / set_always_on_top(on)
##   set_fullscreen(on, screen) / set_size(size) / set_position(pos)
##   set_content_scale(canvas)
##   size() / position() / is_fullscreen() / screen() / screen_size()
##   current_usable() / usable_rects()
##   on_resize: Callable  (the window's size_changed)
## `class Real` below is the thin class around DisplayServer and the Window.
##
## Corner keeps its own [display] scale and window_pos untouched, so going back
## to it puts the window exactly where it was. Window keeps its own
## [display] window_rect (saved when the mode is left, and on quit). The pixel
## size ([display] pixel, 0 = auto) is shared by Window and Full screen.
## The portrait phone layout owns the canvas on a phone: the switch does nothing
## while `phone_on` is true (F11 included).

signal mode_changed(mode: String)

const CORNER_CANVAS := Vector2i(256, 256)
## The modes each build offers (the browser has no title bar and no corner window).
const DESKTOP_MODES := ["corner", "window", "full"]
const WEB_MODES := ["corner", "full"]

## Tests: a recording fake in place of the real window, set before Main boots.
static var test_adapter = null

var settings: SettingsStore
var adapter: RefCounted
## func(canvas: Vector2i): main.apply_canvas - the camera, the clicks and the UI follow.
var apply_canvas: Callable
var mode := "corner"        ## the mode in force (settings.mode once set_mode ran)
var phone_on := false       ## the portrait phone layout is on: the switch does nothing
var corner_scale := 1       ## the corner scale last applied (main.window_scale follows it)
var _before_full := ""      ## the mode Full screen was entered from


## main calls this once, before anything is applied: the settings file, the
## window (the real one, or a test's fake) and main.apply_canvas.
func setup(p_settings: SettingsStore, p_adapter, p_apply_canvas: Callable) -> void:
	settings = p_settings
	adapter = p_adapter
	apply_canvas = p_apply_canvas
	if adapter != null:
		adapter.on_resize = _on_window_resized
	# `mode` stays Corner: main applies settings.mode after the first frame
	# (set_mode already does nothing when the mode in force is the one asked for).
	mode = "corner"


## The modes this build offers: Corner / Window / Full screen, or Normal / Full
## screen in a browser.
func modes() -> Array:
	return WEB_MODES if is_web() else DESKTOP_MODES


func is_web() -> bool:
	return WindowSizer.is_web()


## The page the pixel sizes are planned on: the screen in Full screen, the
## window's own size otherwise (256 x 256 while it is the corner).
func page_size() -> Vector2i:
	if adapter == null:
		return CORNER_CANVAS
	var p: Vector2i = adapter.screen_size() if mode == "full" else adapter.size()
	if p.x <= 0 or p.y <= 0:
		p = adapter.size()
	if p.x <= 0 or p.y <= 0:
		p = CORNER_CANVAS
	return p


## Put `m` in force: the window's flags, mode, size and position, then the
## canvas WindowMode.plan gives at the pixel size the player picked. Saves
## `mode`. Unchanged, or on a phone, it does nothing.
func set_mode(m: String) -> void:
	if adapter == null or phone_on:
		return
	var want := SettingsStore.clean_mode(m)
	if is_web() and want == "window":
		want = "corner"   # the browser has no title bar: Normal is the corner
	if want == mode:
		return
	if mode == "window":
		_save_rect()      # leaving Window: remember where the player left it
	if want == "full":
		_before_full = mode
	mode = want
	match want:
		"window":
			_enter_window()
		"full":
			_enter_full()
		_:
			_enter_corner()
	settings.mode = mode
	settings.save()
	mode_changed.emit(mode)


## F11 (and the test's key press): Full screen from Corner or Window, and back
## to the mode before it (Corner when there is none).
func toggle_full() -> void:
	if adapter == null or phone_on:
		return
	if mode == "full":
		set_mode(_before_full if _before_full != "" else "corner")
	else:
		set_mode("full")


## The window was resized or moved (or left full screen some other way: the
## browser's Esc, a title bar): re-plan the canvas, or go back to the mode Full
## screen was entered from.
func _on_window_resized() -> void:
	if adapter == null:
		return
	if mode == "full" and not adapter.is_fullscreen():
		set_mode(_before_full if _before_full != "" else "corner")
		return
	replan()


## Re-plan the canvas of the mode in force (the pixel size was picked, or the
## window changed size). The window itself is not touched.
func replan() -> void:
	if adapter == null:
		return
	match mode:
		"window":
			var size: Vector2i = adapter.size()
			if size.x <= 0 or size.y <= 0:
				return
			_canvas(WindowMode.plan("window", size, settings.pixel).canvas)
		"full":
			_canvas(WindowMode.plan("full", page_size(), settings.pixel).canvas)


## The player moved the window by the toolbar grip while in Window mode.
func remember_rect() -> void:
	if mode == "window" and adapter != null:
		settings.window_rect = Rect2i(adapter.position(), adapter.size())


## Quitting: Window mode keeps where the player left it.
func before_quit() -> void:
	if mode == "window":
		_save_rect()


func _enter_corner() -> void:
	adapter.set_fullscreen(false, adapter.screen())
	adapter.set_borderless(true)
	adapter.set_resizable(false)
	adapter.set_always_on_top(settings.on_top)
	var p := WindowSizer.placement(settings.scale, settings.window_pos,
		adapter.current_usable(), adapter.usable_rects())
	corner_scale = p.scale
	adapter.set_size(WindowSizer.size_for(corner_scale))
	adapter.set_position(p.pos)
	_canvas(CORNER_CANVAS)


func _enter_window() -> void:
	adapter.set_fullscreen(false, adapter.screen())
	adapter.set_borderless(false)
	adapter.set_resizable(true)
	adapter.set_always_on_top(false)
	var rect := _window_rect()
	adapter.set_size(rect.size)
	adapter.set_position(rect.position)
	_canvas(WindowMode.plan("window", rect.size, settings.pixel).canvas)


func _enter_full() -> void:
	adapter.set_fullscreen(true, adapter.screen())
	_canvas(WindowMode.plan("full", page_size(), settings.pixel).canvas)


## The saved Window rect, kept inside the screen the window is on, or the
## default 1280 x 720 centred on it when there is none.
func _window_rect() -> Rect2i:
	var usable: Rect2i = adapter.current_usable()
	if settings.has_window_rect():
		var r: Rect2i = settings.window_rect
		r.position = WindowSizer.clamp_in(r.position, r.size, usable)
		return r
	return WindowSizer.default_window_rect(usable)


func _save_rect() -> void:
	if adapter == null:
		return
	settings.window_rect = Rect2i(adapter.position(), adapter.size())
	settings.save()


func _canvas(c: Vector2i) -> void:
	adapter.set_content_scale(c)
	if apply_canvas.is_valid():
		apply_canvas.call(c)


# --- The real window ----------------------------------------------------------

## The thin adapter main hands the switch: DisplayServer and the Window, one
## call per thing the switch may change. Nothing here decides anything.
class Real:
	extends RefCounted
	var win: Window
	var on_resize: Callable = Callable()

	func _init(p_win: Window) -> void:
		win = p_win
		win.size_changed.connect(_resized)

	func _resized() -> void:
		if on_resize.is_valid():
			on_resize.call()

	func set_borderless(on: bool) -> void:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, on, win.get_window_id())

	func set_resizable(on: bool) -> void:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_RESIZE_DISABLED, not on, win.get_window_id())

	func set_always_on_top(on: bool) -> void:
		WindowSizer.set_on_top(win, on)

	func set_fullscreen(on: bool, screen: int) -> void:
		# A browser only allows this from the key press / the click that asked
		# for it, so it is requested here, in the same call.
		if on:
			win.current_screen = screen
		win.mode = Window.MODE_FULLSCREEN if on else Window.MODE_WINDOWED

	func set_size(size: Vector2i) -> void:
		win.size = size

	func set_position(pos: Vector2i) -> void:
		win.position = pos

	func set_content_scale(canvas: Vector2i) -> void:
		win.content_scale_size = canvas

	func size() -> Vector2i:
		return win.size

	func position() -> Vector2i:
		return win.position

	func is_fullscreen() -> bool:
		return win.mode == Window.MODE_FULLSCREEN

	func screen() -> int:
		return win.current_screen

	func screen_size() -> Vector2i:
		return DisplayServer.screen_get_size(screen())

	func current_usable() -> Rect2i:
		return DisplayServer.screen_get_usable_rect(screen())

	func usable_rects() -> Array:
		return WindowSizer.usable_rects()
