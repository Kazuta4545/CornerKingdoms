class_name WindowSizer
extends RefCounted
## Window size + bottom-right corner placement. The game always renders at
## 256 x 256 (stretch mode "viewport", integer scale); the window is 256 x N
## for N = 1..4, so every game pixel becomes an exact N x N block.
##
## The pure functions (corner_position, fits, fitting_scales, clamp_scale) take
## the usable rect as an argument so tests can pretend to be any screen.

const BASE := 256
const MAX_SCALE := 4
const CORNER_MARGIN := 0

## Test hook: behave like a web build (OS.has_feature("web") can't be faked).
static var pretend_web := false


## True in a web browser (there is no window to size, pin or quit).
static func is_web() -> bool:
	return pretend_web or OS.has_feature("web")


## Bottom-right of `usable` (a monitor minus its taskbar, in desktop
## coordinates, so monitors left of / above the main one work too).
static func corner_position(usable: Rect2i, size: Vector2i, margin := CORNER_MARGIN) -> Vector2i:
	return usable.position + usable.size - size - Vector2i(margin, margin)


static func size_for(scale: int) -> Vector2i:
	return Vector2i(BASE * scale, BASE * scale)


static func fits(usable: Rect2i, scale: int) -> bool:
	var s := size_for(scale)
	return s.x <= usable.size.x and s.y <= usable.size.y


## Every scale (1..MAX_SCALE) whose window fits inside `usable`. 1x is always
## included, even on a tiny screen, so there is always a size to pick.
static func fitting_scales(usable: Rect2i) -> Array[int]:
	var out: Array[int] = [1]
	for n in range(2, MAX_SCALE + 1):
		if fits(usable, n):
			out.append(n)
	return out


## The wanted scale if it fits, otherwise the largest one that does.
static func clamp_scale(usable: Rect2i, wanted: int) -> int:
	var best := 1
	for n in fitting_scales(usable):
		if n <= wanted:
			best = n
	return best


## Usable rect of the screen the window is on.
static func current_usable() -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())


## Resize `win` to 256*scale (clamped to what fits) and put it in the
## bottom-right corner. Returns the scale actually used. Does nothing headless
## or in a web browser (there the page decides the size; the game is scaled to
## the biggest whole multiple of 256 that fits the browser window).
static func apply(win: Window, scale: int) -> int:
	if DisplayServer.get_name() == "headless":
		return clampi(scale, 1, MAX_SCALE)
	if is_web():
		print("window: web build, the browser sets the size")
		return 1
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var used := clamp_scale(usable, scale)
	var size := size_for(used)
	win.size = size
	win.position = corner_position(usable, size)
	print("window: screen=%d of %d usable=%s at %s scale=%dx size=%s pos=%s" % [screen,
		DisplayServer.get_screen_count(), usable.size, usable.position, used, win.size, win.position])
	return used


## Keep the window above other windows (on) or let it go behind them (off).
## Desktop only: does nothing headless or in a browser and returns false then.
static func set_on_top(win: Window, on: bool) -> bool:
	if DisplayServer.get_name() == "headless" or is_web():
		return false
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_ALWAYS_ON_TOP, on, win.get_window_id())
	return true
