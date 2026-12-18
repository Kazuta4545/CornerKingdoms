extends Camera2D
## Scrolling camera over the tile map. `cam` (top-left of the view, in world
## pixels) is always a whole-pixel Vector2i, so pixel art stays crisp. The map
## is `map_size` pixels from `map_origin` (negative once the land grew left /
## up; see grid_model.gd).
##
## Moves with: arrow keys / WASD, the mouse resting on the window edge
## (after EDGE_DELAY s), middle-mouse drag, and jump_to() (the minimap).
## Stops at the map edges: the bottom row stays just above the toolbar strip.
## Frozen while the game is paused (it keeps tracking held keys so a key let
## go during the pause doesn't stay "stuck").
## Touch screens: no edge scrolling while a finger is down, and lifting the
## last finger counts as the mouse leaving (touch_input.gd pans with 2 fingers).
##
## Zoom: the scroll wheel over the map (not over UI: `ui_guard`) and a two-finger
## pinch (touch_input.gd) step through `steps` from data/camera.json (0.5x / 1x /
## 2x). Screen = (world - cam) * zoom, so the visible world size is
## view_size / zoom: min_cam / max_cam, jump_to() and edge scrolling's speed
## (SPEED in screen px) all use visible_world(). Everything that reads world
## pixels through make_input_local() (clicks, the selection box, the ghost) and
## every CanvasItem on the map follows the zoom without extra code; UI lives on
## CanvasLayers and must not zoom.

const DATA_PATH := "res://data/camera.json"
const SPEED := 160.0        ## px per second for keys and edge scrolling
const EDGE := 4             ## edge-scroll zone, in game pixels from the window edge
const EDGE_DELAY := 0.2     ## seconds the mouse must rest on the edge first
const EASE_SECONDS := 0.25  ## D3: a jump-to eases over this long (Reduce motion: instant)
const KEYS_LEFT := [KEY_LEFT, KEY_A]
const KEYS_RIGHT := [KEY_RIGHT, KEY_D]
const KEYS_UP := [KEY_UP, KEY_W]
const KEYS_DOWN := [KEY_DOWN, KEY_S]

var map_size := Vector2i(768, 1024)   ## world pixels
var map_origin := Vector2i.ZERO      ## world pixel of the map's top-left corner
var view_size := Vector2i(256, 256)  ## game pixels
var bottom_margin := 48              ## canvas rows under the map: the toolbar strip (the deck in portrait)
var cam := Vector2i.ZERO
var steps: Array[float] = [0.5, 1.0, 2.0]   ## zoom factors from data/camera.json
var pinch_step := 0.25               ## finger-distance change that pinches one step
var zoom_index := 1                  ## index into `steps`
## Optional: func(screen_pos: Vector2) -> bool, true = the mouse is over UI
## (main sets it): the wheel there must not zoom.
var ui_guard: Callable = Callable()
var _exact := Vector2.ZERO           ## sub-pixel accumulator for smooth speed
var _held: Dictionary = {}           ## keycode -> true
var _mouse := Vector2(-1, -1)        ## last mouse position (game pixels)
var _mouse_inside := false
var _edge_time := 0.0
var _edge_last := Vector2i.ZERO      ## edge direction the delay is counting for
var _dragging := false
var _drag_last := Vector2.ZERO
var _touches: Dictionary = {}       ## finger index -> true while it is down
## D3: the ease a jump-to is running. `cam` still moves on whole pixels every
## frame and lands exactly on the target; any hand-driven move cancels it.
var _easing := false
var _ease_from := Vector2i.ZERO
var _ease_to := Vector2i.ZERO
var _ease_t := 0.0
var _ease_dur := EASE_SECONDS

## The zoom stepped (index changed): the new factor.
signal zoom_changed(z: float)


func _init() -> void:
	load_steps()


## Steps and the pinch threshold from data/camera.json; a missing or broken
## file keeps the built-in 0.5 / 1 / 2.
func load_steps() -> void:
	var text := FileAccess.get_file_as_string(DATA_PATH)
	var data = JSON.parse_string(text) if not text.is_empty() else null
	if data is Dictionary:
		var list = data.get("steps", [])
		var out: Array[float] = []
		for v in list:
			if (v is int or v is float) and float(v) > 0.0:
				out.append(float(v))
		if out.size() >= 2:
			out.sort()
			steps = out
		var p = data.get("pinch", pinch_step)
		if p is int or p is float:
			pinch_step = clampf(float(p), 0.05, 1.0)
		zoom_index = index_of(float(data.get("default", 1.0)))
	else:
		push_warning("camera_rig: could not read %s, using the built-in zoom steps" % DATA_PATH)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	position_smoothing_enabled = false
	enabled = true
	zoom = Vector2(zoom_factor(), zoom_factor())
	make_current()
	set_cam(cam)


## The zoom factor right now (Camera2D.zoom; 0.5 = see twice as much each way).
func zoom_factor() -> float:
	return steps[clampi(zoom_index, 0, steps.size() - 1)]


## Index of the step nearest `z` (settings hold a zoom value, not an index).
func index_of(z: float) -> int:
	var best := 0
	var dist := INF
	for i in steps.size():
		var d := absf(steps[i] - z)
		if d < dist:
			dist = d
			best = i
	return best


## Go to step `i`. With `anchor` (a window pixel) the world point under it
## stays under it; otherwise the top-left corner stays put. Both keep cam on
## whole pixels and clamp to the land.
func set_zoom_index(i: int, anchor := Vector2(-1, -1)) -> void:
	var old := zoom_factor()
	zoom_index = clampi(i, 0, steps.size() - 1)
	var z := zoom_factor()
	if is_equal_approx(z, old):
		return
	if anchor.x >= 0.0 and anchor.y >= 0.0:
		var world := Vector2(cam) + anchor / old
		zoom = Vector2(z, z)
		set_cam(Vector2i((world - anchor / z).round()))
	else:
		zoom = Vector2(z, z)
		set_cam(cam)
	zoom_changed.emit(z)


## One zoom step (+1 = closer, -1 = further; clamped at the ends).
func step_zoom(dir: int, anchor := Vector2(-1, -1)) -> void:
	set_zoom_index(zoom_index + dir, anchor)


## The map that fits on the screen above the bottom margin, in world pixels.
func visible_world() -> Vector2:
	return Vector2(view_size.x, view_size.y - bottom_margin) / zoom_factor()


func setup(p_map_size: Vector2i, p_view_size: Vector2i, p_bottom_margin: int,
		p_map_origin := Vector2i.ZERO) -> void:
	map_size = p_map_size
	view_size = p_view_size
	bottom_margin = p_bottom_margin
	map_origin = p_map_origin
	set_cam(cam)


## A new canvas shape (portrait phone layout): view and bottom margin change, the
## land stays. The camera is clamped to the new limits.
func set_view(p_view_size: Vector2i, p_bottom_margin: int) -> void:
	view_size = p_view_size
	bottom_margin = p_bottom_margin
	set_cam(cam)


## Smallest allowed top-left position (the map's top-left corner). On an axis the
## visible world is bigger than the map (a canvas larger than the 768 x 1024 px
## land) the map is centred there and this equals max_cam(): the camera cannot
## move on that axis.
func min_cam() -> Vector2i:
	var v := visible_world()
	return Vector2i(_axis_min(map_origin.x, map_size.x, v.x), _axis_min(map_origin.y, map_size.y, v.y))


## Largest allowed top-left position (map_origin on a centred axis).
func max_cam() -> Vector2i:
	var v := visible_world()
	return Vector2i(_axis_max(map_origin.x, map_size.x, v.x), _axis_max(map_origin.y, map_size.y, v.y))


## One axis's smallest camera position: the land's edge, or - half the spare -
## the middle of the map when the view is wider than the land.
func _axis_min(o: int, size: int, seen: float) -> int:
	if seen > float(size):
		return o + roundi((float(size) - seen) / 2.0)
	return o


## One axis's largest camera position (the same as _axis_min on a centred axis).
func _axis_max(o: int, size: int, seen: float) -> int:
	if seen > float(size):
		return o + roundi((float(size) - seen) / 2.0)
	return o + maxi(roundi(float(size) - seen), 0)


func clamp_cam(p: Vector2i) -> Vector2i:
	var lo := min_cam()
	var m := max_cam()
	return Vector2i(clampi(p.x, lo.x, m.x), clampi(p.y, lo.y, m.y))


## Put the view's top-left at `p` (clamped, whole pixels) right now.
func set_cam(p: Vector2i) -> void:
	_easing = false
	cam = clamp_cam(p)
	_exact = Vector2(cam)
	position = Vector2(cam)
	if is_inside_tree():
		force_update_scroll()


## Centre the map area of the view on world pixel `world` (minimap click).
func jump_to(world: Vector2) -> void:
	set_cam(Vector2i((world - visible_world() / 2.0).round()))


## Where jump_to(world) would land (clamped to the land, whole pixels).
func jump_target(world: Vector2) -> Vector2i:
	return clamp_cam(Vector2i((world - visible_world() / 2.0).round()))


## D3: the same jump, but the camera eases over EASE_SECONDS instead of
## jumping (the "go to army" button). `cam` is a whole-pixel Vector2i on every
## frame and ends exactly on jump_target(world). Under Reduce motion it jumps.
func ease_to(world: Vector2) -> void:
	var target := jump_target(world)
	if not Look.motion() or target == cam:
		set_cam(target)
		return
	_ease_from = cam
	_ease_to = target
	_ease_t = 0.0
	_ease_dur = EASE_SECONDS
	_easing = true


## True while a jump-to ease is running.
func easing() -> bool:
	return _easing


## True while a middle-mouse pan drag is in hand.
func is_dragging() -> bool:
	return _dragging


## One step of the ease (also called by tests, exactly).
func ease_tick(delta: float) -> void:
	if not _easing:
		return
	_ease_t = minf(_ease_t + delta, _ease_dur)
	var k := _ease_t / maxf(_ease_dur, 0.0001)
	var s := k * k * (3.0 - 2.0 * k)        # smoothstep: leaves and lands gently
	var next := clamp_cam(Vector2i(round(Vector2(_ease_from).lerp(Vector2(_ease_to), s))))
	if next != cam:
		cam = next
		_exact = Vector2(cam)
		position = Vector2(cam)
		if is_inside_tree():
			force_update_scroll()
	if k >= 1.0:
		_easing = false
		set_cam(_ease_to)


## Which way the edge pushes for a mouse at `p` (each axis -1, 0 or 1).
func edge_dir(p: Vector2) -> Vector2i:
	var d := Vector2i.ZERO
	if p.x < EDGE:
		d.x = -1
	elif p.x >= view_size.x - EDGE:
		d.x = 1
	if p.y < EDGE:
		d.y = -1
	elif p.y >= view_size.y - EDGE:
		d.y = 1
	return d


func key_dir() -> Vector2i:
	var d := Vector2i.ZERO
	for k in KEYS_LEFT:
		if _held.has(k): d.x -= 1
	for k in KEYS_RIGHT:
		if _held.has(k): d.x += 1
	for k in KEYS_UP:
		if _held.has(k): d.y -= 1
	for k in KEYS_DOWN:
		if _held.has(k): d.y += 1
	return d.clamp(Vector2i(-1, -1), Vector2i(1, 1))


func release_all() -> void:
	_held.clear()
	_dragging = false
	_edge_time = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_MOUSE_EXIT:
		_mouse_inside = false
		_edge_time = 0.0
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and not event.echo:
		var k: int = event.keycode
		if k in KEYS_LEFT or k in KEYS_RIGHT or k in KEYS_UP or k in KEYS_DOWN:
			if event.pressed:
				_held[k] = true
			else:
				_held.erase(k)
	elif event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = true
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_mouse_inside = false   # a lifted finger is not a resting mouse
				_edge_time = 0.0
	elif event is InputEventMouseMotion:
		# dragging pans; the mouse motion is in screen px, the camera in world px
		var pan := Vector2.ZERO
		if _dragging and not get_tree().paused:
			pan = (event.position - _drag_last) / zoom_factor()
			_drag_last = event.position
		_mouse = event.position
		_mouse_inside = _touches.is_empty()
		if pan != Vector2.ZERO:
			set_cam(cam - Vector2i(pan.round()))
	elif event is InputEventMouseButton and event.pressed and event.factor > 0.0 \
			and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		# Wheel over the map: one step per notch, towards the point under the mouse.
		# Over UI (toolbar, panels) and while paused it does nothing (the UI keeps
		# whatever it does with the wheel today: nothing).
		if not get_tree().paused and not (ui_guard.is_valid() and ui_guard.call(event.position)):
			step_zoom(1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1, event.position)
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE:
		if event.pressed and not get_tree().paused:
			_dragging = true
			_drag_last = event.position
		elif not event.pressed:
			_dragging = false


func _process(delta: float) -> void:
	if get_tree().paused:
		_edge_time = 0.0
		return
	var real := GameSpeed.real_delta(delta)   # scrolling keeps real seconds at any game speed
	if _easing:
		ease_tick(real)
	step(real)


## One frame of key + edge scrolling (also called by tests).
func step(delta: float) -> void:
	var dir := Vector2(key_dir())
	var edge := edge_dir(_mouse) if _mouse_inside and not _dragging else Vector2i.ZERO
	if edge != _edge_last:
		_edge_time = 0.0           # a new edge: wait again before scrolling
		_edge_last = edge
	if edge != Vector2i.ZERO:
		_edge_time += delta
		if _edge_time >= EDGE_DELAY:
			dir += Vector2(edge)
	else:
		_edge_time = 0.0
	if dir == Vector2.ZERO:
		_exact = Vector2(cam)
		return
	dir = dir.clamp(Vector2(-1, -1), Vector2(1, 1))
	_easing = false           # the player took the camera: a running ease stops here
	# SPEED is in screen pixels: the land covers the same distance on screen
	# whatever the zoom, so the camera moves SPEED / zoom world pixels a second.
	_exact += dir * (SPEED / zoom_factor()) * delta
	_exact = _exact.clamp(Vector2(min_cam()), Vector2(max_cam()))
	var next := Vector2i(_exact.round())
	if next != cam:
		cam = next
		position = Vector2(cam)
		force_update_scroll()
