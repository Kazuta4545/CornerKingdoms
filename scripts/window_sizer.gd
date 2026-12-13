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
## "No saved position": the window goes to the bottom-right corner.
const NO_POS := Vector2i(-100000, -100000)
## Saved positions further out than this are junk (never a real desktop).
const POS_LIMIT := 60000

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


## True for a saved window position that can be used (a Vector2i, not junk).
static func valid_pos(v) -> bool:
	return v is Vector2i and v != NO_POS and absi(v.x) < POS_LIMIT and absi(v.y) < POS_LIMIT


## Window top-left `pos` moved so a window of `size` sits wholly inside one
## usable screen area: the one holding the window's centre, else the one
## nearest to it (a monitor that was unplugged). A window bigger than the
## area keeps its top-left in the area. No screens = `pos` unchanged.
static func clamp_position(pos: Vector2i, size: Vector2i, usables: Array) -> Vector2i:
	if usables.is_empty():
		return pos
	return clamp_in(pos, size, screen_for(pos, size, usables))


## The usable area holding the centre of a window of `size` at `pos`, else
## the nearest one. `usables` must not be empty.
static func screen_for(pos: Vector2i, size: Vector2i, usables: Array) -> Rect2i:
	var centre := Vector2(pos) + Vector2(size) / 2.0
	var best: Rect2i = usables[0]
	var best_d := INF
	for r in usables:
		var rect: Rect2i = r
		var nearest := centre.clamp(Vector2(rect.position), Vector2(rect.end))
		var d := nearest.distance_to(centre)
		if d < best_d:
			best_d = d
			best = rect
	return best


## `pos` moved so a window of `size` sits inside `rect` (a window bigger than
## it keeps its top-left in it).
static func clamp_in(pos: Vector2i, size: Vector2i, rect: Rect2i) -> Vector2i:
	var max_x := maxi(rect.end.x - size.x, rect.position.x)
	var max_y := maxi(rect.end.y - size.y, rect.position.y)
	return Vector2i(clampi(pos.x, rect.position.x, max_x), clampi(pos.y, rect.position.y, max_y))


## Scale and top-left for a window that wants scale `wanted`. Without a valid
## `saved` position: the biggest scale that fits `current` (the screen the
## window is on), in its bottom-right corner. With one (the player dragged the
## window there): the scale is fitted to the screen that position lands on,
## which may be a smaller second monitor, and the window kept wholly on it
## (review N4). Pure, so tests can pretend to be any set of screens.
static func placement(wanted: int, saved, current: Rect2i, usables: Array) -> Dictionary:
	if valid_pos(saved):
		if usables.is_empty():
			return {"scale": clamp_scale(current, wanted), "pos": saved}
		var target := screen_for(saved, size_for(clamp_scale(current, wanted)), usables)
		var used := clamp_scale(target, wanted)
		return {"scale": used, "pos": clamp_in(saved, size_for(used), target)}
	var s := clamp_scale(current, wanted)
	return {"scale": s, "pos": corner_position(current, size_for(s))}


## Window mode's default rect (full screen stage 4): 1280 x 720 centred on
## `usable` and kept inside it. A screen smaller than that gets the screen.
static func default_window_rect(usable: Rect2i) -> Rect2i:
	var size := Vector2i(1280, 720)
	if usable.size.x > 0 and usable.size.y > 0:
		size = Vector2i(mini(size.x, usable.size.x), mini(size.y, usable.size.y))
		return Rect2i(clamp_in(usable.position + (usable.size - size) / 2, size, usable), size)
	return Rect2i(usable.position, size)


## Usable area of every screen (empty headless or in a browser).
static func usable_rects() -> Array:
	var out := []
	if DisplayServer.get_name() == "headless" or is_web():
		return out
	for i in DisplayServer.get_screen_count():
		out.append(DisplayServer.screen_get_usable_rect(i))
	return out


## Usable rect of the screen the window is on.
static func current_usable() -> Rect2i:
	return DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())


## Resize `win` to 256*scale (clamped to what fits) and put it in the
## bottom-right corner, or at `saved` (a position the player dragged it to,
## kept fully on screen) when that is valid. Returns the scale actually used. Does nothing headless
## or in a web browser (there the page decides the size; the game is scaled to
## the biggest whole multiple of 256 that fits the browser window).
static func apply(win: Window, scale: int, saved := NO_POS) -> int:
	if DisplayServer.get_name() == "headless":
		return clampi(scale, 1, MAX_SCALE)
	if is_web():
		print("window: web build, the browser sets the size")
		return 1
	var screen := DisplayServer.window_get_current_screen()
	var usable := DisplayServer.screen_get_usable_rect(screen)
	var p := placement(scale, saved, usable, usable_rects())
	var used: int = p.scale
	win.size = size_for(used)
	win.position = p.pos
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
