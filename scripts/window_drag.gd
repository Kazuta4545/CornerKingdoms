extends Node
## Moving the borderless window with the grip button in the toolbar status row
## (desktop only; the grip is hidden in a browser and does nothing headless).
##
## Press on the grip and drag: the window follows the mouse. When the button
## is let go the window is kept wholly inside the usable area of one screen
## (WindowSizer.clamp_position) and `moved` reports where it ended up, so
## main.gd can save it ([display] window_pos in settings.cfg).
##
## Method (`mode`): "os" (default) hands the drag to Windows
## (DisplayServer.window_start_drag) and clamps + saves once the button is let
## go. "manual" moves the window itself every frame from the real screen cursor
## (DisplayServer.mouse_get_position) while the left button is held; kept as a
## fallback. Both passed tests/window_move_check.gd with real mouse drags.
## Runs while the game is paused too (PROCESS_MODE_ALWAYS).

signal moved(pos: Vector2i)

const MODE_MANUAL := "manual"
const MODE_OS := "os"

var mode := MODE_OS
var win: Window
var active := false
## func() -> Array of Rect2i: usable screen areas (tests pass fake screens).
var screens_provider: Callable = WindowSizer.usable_rects
var _start_mouse := Vector2i.ZERO
var _start_pos := Vector2i.ZERO


func setup(p_win: Window) -> void:
	win = p_win
	name = "WindowDrag"
	process_mode = Node.PROCESS_MODE_ALWAYS


## False headless and in a browser: there is no window to move.
static func can_move() -> bool:
	return DisplayServer.get_name() != "headless" and not WindowSizer.is_web()


## The grip was pressed.
func begin() -> void:
	if not can_move() or win == null:
		return
	active = true
	_start_pos = win.position
	if mode == MODE_OS:
		DisplayServer.window_start_drag(win.get_window_id())
	else:
		_start_mouse = DisplayServer.mouse_get_position()


func _process(_delta: float) -> void:
	if not active:
		return
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		if mode == MODE_MANUAL:
			var p := _start_pos + DisplayServer.mouse_get_position() - _start_mouse
			if p != win.position:
				win.position = p
		return
	active = false
	finish(win.position)


## End of a drag at window position `pos`: keep it on screen, move the window
## there (if there is one) and report it. Returns the clamped position.
func finish(pos: Vector2i) -> Vector2i:
	var size: Vector2i = win.size if win and can_move() else Vector2i(WindowSizer.BASE, WindowSizer.BASE)
	var p := WindowSizer.clamp_position(pos, size, screens_provider.call())
	if win and can_move() and win.position != p:
		win.position = p
	moved.emit(p)
	return p
