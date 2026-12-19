extends Node
## Touch screens (phones, tablets, touch laptops). Godot already turns the
## FIRST finger into a left mouse button ("emulate mouse from touch", on by
## default), so tap = click and one-finger drag = selection box / drag-build
## work with no extra code. This node adds what a finger can't do as a mouse:
##   long press (LONG_PRESS s, finger kept still) = right click: move/attack
##                with soldiers selected, or drop the current tool
##   two-finger stationary hold = queue a ground waypoint
##   two-finger drag = pan the map; the camera follows the middle of the
##                     fingers, whole pixels only. A first-finger drag is
##                     cancelled when the second finger lands.
##   two-finger pinch (the distance between the fingers changes by more than
##                     camera.pinch_step, 25%) = one camera zoom step the same
##                     way the scroll wheel does it (camera_rig.gd), toward the
##                     middle of the fingers. Panning keeps working meanwhile.
## Paused with the rest of the game (no input while the menu is open).

const LONG_PRESS := 0.5   ## seconds
const MOVE_SLOP := 6.0    ## game pixels a finger may wander and still be a long press

var view: Node2D          ## grid_view.gd
var camera: Camera2D      ## camera_rig.gd
var _touches: Dictionary = {}      ## finger index -> position (game pixels)
var _press_time := -1.0            ## < 0 = no long press pending
var _press_pos := Vector2.ZERO
var _panning := false
var _pan_last := Vector2.ZERO
var _pan_rest := Vector2.ZERO      ## sub-pixel remainder of the pan
var _pan_press_pos := Vector2.ZERO
var _two_press_time := -1.0        ## two-finger stationary hold = queued order
var _two_press_pos := Vector2.ZERO
var _two_moved := false
var _pinch_base := 0.0             ## finger distance at the last pinch step (0 = none)
var long_presses := 0              ## for tests
## Dusk C-life U4: tap_ring.gd, the ring a tap answers with (null = none).
var ring = null


func setup(p_view: Node2D, p_camera: Camera2D) -> void:
	view = p_view
	camera = p_camera


func finger_count() -> int:
	return _touches.size()


func is_panning() -> bool:
	return _panning


func _centroid() -> Vector2:
	var sum := Vector2.ZERO
	for p in _touches.values():
		sum += p
	return sum / maxf(_touches.size(), 1)


## The first two fingers' positions (the pinch uses them).
func _two_fingers() -> Array:
	var keys: Array = _touches.keys()
	keys.sort()
	var out := []
	for i in mini(2, keys.size()):
		out.append(_touches[keys[i]])
	return out


## Finger distance at the last pinch step (0 while fewer than two fingers are down).
func _pinch_distance() -> float:
	var pts := _two_fingers()
	if pts.size() < 2:
		return 0.0
	return pts[0].distance_to(pts[1])


## One zoom step when the fingers' distance moved by more than the data's pinch
## fraction since the last step; panning is untouched.
func _check_pinch() -> void:
	if not _panning or _touches.size() < 2:
		_pinch_base = 0.0
		return
	var d := _pinch_distance()
	if _pinch_base <= 0.0:
		_pinch_base = d
		return
	if absf(d - _pinch_base) > _pinch_base * camera.pinch_step:
		camera.step_zoom(1 if d > _pinch_base else -1, _centroid())
		_pinch_base = d


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				# Long press only counts on the map, not on the toolbar / minimap.
				_press_time = -1.0 if view.over_ui(event.position) else 0.0
				_press_pos = event.position
				_panning = false
				# U4: a tap on the map always answers with a tiny ring, even
				# when it hits nothing (never over a panel). The ring draws on
				# the camera-following overlay layer: hand it world pixels.
				if ring != null and _press_time >= 0.0:
					var vp = view.get_viewport()
					var wp: Vector2 = event.position
					if vp != null:
						wp = vp.get_canvas_transform().affine_inverse() * event.position
					ring.tap(wp)
			else:
				# Second finger: a stationary hold queues a waypoint; a drag pans.
				_press_time = -1.0
				_panning = true
				_pan_last = _centroid()
				_pan_press_pos = _pan_last
				_two_press_pos = _pan_last
				_two_press_time = -1.0 if view.over_ui(_pan_last) else 0.0
				_two_moved = false
				_pan_rest = Vector2.ZERO
				view.cancel_drag()
				_pinch_base = _pinch_distance()
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_press_time = -1.0
				_two_press_time = -1.0
				_panning = false
				_pinch_base = 0.0
				# A finger has no hover: once it lifts, no placement ghost stays
				# at the last tap and no "Tiles blocked" for that spot (N6).
				view.clear_hover()
			elif _panning:
				_two_press_time = -1.0
				_pan_last = _centroid()   # one finger left: keep panning smoothly
				_pinch_base = 0.0         # a pinch needs two fingers
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _panning and _touches.size() >= 2:
			var c := _centroid()
			if c.distance_to(_pan_press_pos) > MOVE_SLOP:
				_two_moved = true
				_two_press_time = -1.0
			_pan_rest += c - _pan_last
			_pan_last = c
			var step := _pan_rest.round()
			_pan_rest -= step
			if step != Vector2.ZERO:
				camera.set_cam(camera.cam - Vector2i((step / camera.zoom_factor()).round()))
			_check_pinch()
		elif _press_time >= 0.0 and event.position.distance_to(_press_pos) > MOVE_SLOP:
			_press_time = -1.0   # it's a drag, not a long press
	if _two_press_time >= 0.0 and _two_moved:
		_two_press_time = -1.0


func _process(delta: float) -> void:
	delta = GameSpeed.real_delta(delta)   # long press / double tap keep real seconds
	if _two_press_time >= 0.0 and _panning and _touches.size() >= 2:
		_two_press_time += delta
		if _two_press_time >= LONG_PRESS:
			_two_press_time = -1.0
			long_presses += 1
			view.cancel_drag()
			view.secondary_click(_two_press_pos, true)
		return
	if _press_time < 0.0:
		return
	_press_time += delta
	if _press_time >= LONG_PRESS:
		_press_time = -1.0
		long_presses += 1
		view.cancel_drag()   # the finger's left press must not also click on release
		view.secondary_click(_press_pos)
