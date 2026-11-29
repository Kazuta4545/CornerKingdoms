extends Node
## Touch screens (phones, tablets, touch laptops). Godot already turns the
## FIRST finger into a left mouse button ("emulate mouse from touch", on by
## default), so tap = click and one-finger drag = selection box / drag-build
## work with no extra code. This node adds what a finger can't do as a mouse:
##   long press (LONG_PRESS s, finger kept still) = right click: move/attack
##                with soldiers selected, or drop the current tool
##   two fingers  = drag the map (the camera follows the middle of the
##                  fingers, whole pixels only); whatever the first finger
##                  started (box, drag-build) is cancelled when the second lands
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
var long_presses := 0              ## for tests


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


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				# Long press only counts on the map, not on the toolbar / minimap.
				_press_time = -1.0 if view._over_ui(event.position) else 0.0
				_press_pos = event.position
				_panning = false
			else:
				# Second finger: pan instead, and undo what the first one started.
				_press_time = -1.0
				_panning = true
				_pan_last = _centroid()
				_pan_rest = Vector2.ZERO
				view.cancel_drag()
		else:
			_touches.erase(event.index)
			if _touches.is_empty():
				_press_time = -1.0
				_panning = false
			elif _panning:
				_pan_last = _centroid()   # one finger left: keep panning smoothly
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _panning and _touches.size() >= 2:
			var c := _centroid()
			_pan_rest += c - _pan_last
			_pan_last = c
			var step := _pan_rest.round()
			_pan_rest -= step
			if step != Vector2.ZERO:
				camera.set_cam(camera.cam - Vector2i(step))
		elif _press_time >= 0.0 and event.position.distance_to(_press_pos) > MOVE_SLOP:
			_press_time = -1.0   # it's a drag, not a long press


func _process(delta: float) -> void:
	if _press_time < 0.0:
		return
	_press_time += delta
	if _press_time >= LONG_PRESS:
		_press_time = -1.0
		long_presses += 1
		view.cancel_drag()   # the finger's left press must not also click on release
		view.secondary_click(_press_pos)
