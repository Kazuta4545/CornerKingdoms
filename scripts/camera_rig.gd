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

const SPEED := 160.0        ## px per second for keys and edge scrolling
const EDGE := 4             ## edge-scroll zone, in game pixels from the window edge
const EDGE_DELAY := 0.2     ## seconds the mouse must rest on the edge first
const KEYS_LEFT := [KEY_LEFT, KEY_A]
const KEYS_RIGHT := [KEY_RIGHT, KEY_D]
const KEYS_UP := [KEY_UP, KEY_W]
const KEYS_DOWN := [KEY_DOWN, KEY_S]

var map_size := Vector2i(768, 640)   ## world pixels
var map_origin := Vector2i.ZERO      ## world pixel of the map's top-left corner
var view_size := Vector2i(256, 256)  ## game pixels
var bottom_margin := 48              ## canvas rows under the map: the toolbar strip (the deck in portrait)
var cam := Vector2i.ZERO
var _exact := Vector2.ZERO           ## sub-pixel accumulator for smooth speed
var _held: Dictionary = {}           ## keycode -> true
var _mouse := Vector2(-1, -1)        ## last mouse position (game pixels)
var _mouse_inside := false
var _edge_time := 0.0
var _edge_last := Vector2i.ZERO      ## edge direction the delay is counting for
var _dragging := false
var _drag_last := Vector2.ZERO
var _touches: Dictionary = {}       ## finger index -> true while it is down


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	position_smoothing_enabled = false
	enabled = true
	make_current()
	set_cam(cam)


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


## Smallest allowed top-left position (the map's top-left corner).
func min_cam() -> Vector2i:
	return map_origin


## Largest allowed top-left position.
func max_cam() -> Vector2i:
	return map_origin + Vector2i(maxi(map_size.x - view_size.x, 0),
		maxi(map_size.y - (view_size.y - bottom_margin), 0))


func clamp_cam(p: Vector2i) -> Vector2i:
	var lo := min_cam()
	var m := max_cam()
	return Vector2i(clampi(p.x, lo.x, m.x), clampi(p.y, lo.y, m.y))


## Put the view's top-left at `p` (clamped, whole pixels) right now.
func set_cam(p: Vector2i) -> void:
	cam = clamp_cam(p)
	_exact = Vector2(cam)
	position = Vector2(cam)
	if is_inside_tree():
		force_update_scroll()


## Centre the map area of the view on world pixel `world` (minimap click).
func jump_to(world: Vector2) -> void:
	var visible := Vector2(view_size.x, view_size.y - bottom_margin)
	set_cam(Vector2i((world - visible / 2.0).round()))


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
		_mouse = event.position
		_mouse_inside = _touches.is_empty()
		if _dragging and not get_tree().paused:
			var delta: Vector2 = event.position - _drag_last
			_drag_last = event.position
			set_cam(cam - Vector2i(delta.round()))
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
	step(GameSpeed.real_delta(delta))   # scrolling keeps real seconds at any game speed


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
	_exact += dir * SPEED * delta
	_exact = _exact.clamp(Vector2(min_cam()), Vector2(max_cam()))
	var next := Vector2i(_exact.round())
	if next != cam:
		cam = next
		position = Vector2(cam)
		force_update_scroll()
