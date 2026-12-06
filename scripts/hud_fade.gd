extends Node
class_name HudFade
## Fades the HUD Controls that sit over the game map: FADED (50%) while the
## mouse is not over them, full (100%) while it is, easing over FADE_SECONDS.
## Touch screens have no hover: a press holds that control at full for
## TOUCH_HOLD seconds after the finger lifts, then it fades again. Menus,
## popups, the shop and the toolbar are never registered, so they stay fully
## opaque. Nothing here consumes input, so clicks and taps keep working as before
## (a faded panel is still hit, and the map still gets the clicks it used to).

const FADED := 0.5          ## opacity of a panel that is not hovered / touched
const FADE_SECONDS := 0.15  ## ease time for the 50% <-> full change
const TOUCH_HOLD := 3.0     ## seconds a touched panel stays full after the lift

## Tests set a point here to act as the mouse; Vector2.INF uses the real mouse.
var test_mouse: Vector2 = Vector2.INF

var _items: Array = []      ## [{ "c": Control, "held": bool, "hold": float }]


## Start fading `c`: it drops to FADED now and lifts to full while hovered.
func add(c: Control) -> void:
	if c == null or not _item(c).is_empty():
		return
	c.modulate.a = FADED
	_items.append({"c": c, "held": false, "hold": 0.0})


func remove(c: Control) -> void:
	_items = _items.filter(func(it): return it.c != c)


func has(c: Control) -> bool:
	return not _item(c).is_empty()


## The opacity a control wants right now: full while hovered or just touched,
## faded otherwise. A hidden control wants FADED.
func want(c: Control) -> float:
	var it := _item(c)
	if it.is_empty() or not c.is_visible_in_tree():
		return FADED
	return 1.0 if (it.held or it.hold > 0.0 or _over(c)) else FADED


## Advance the hold timers and ease every control toward its wanted opacity.
func tick(delta: float) -> void:
	var rate := (1.0 - FADED) / maxf(FADE_SECONDS, 0.0001)
	for it in _items:
		var c: Control = it.c
		if it.hold > 0.0:
			it.hold = maxf(it.hold - delta, 0.0)
		if not c.is_visible_in_tree():
			continue
		var target := 1.0 if (it.held or it.hold > 0.0 or _over(c)) else FADED
		if absf(c.modulate.a - target) > 0.0005:
			c.modulate.a = move_toward(c.modulate.a, target, rate * delta)


## A finger goes down at `pos`: every control there is full while it stays down.
func touch_down(pos: Vector2) -> void:
	for it in _items:
		var c: Control = it.c
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			it.held = true


## The finger lifts: every held control stays full for TOUCH_HOLD seconds more.
func touch_up() -> void:
	for it in _items:
		if it.held:
			it.held = false
			it.hold = TOUCH_HOLD


func _process(delta: float) -> void:
	tick(GameSpeed.real_delta(delta))   # fades keep real seconds


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_down(event.position)
		else:
			touch_up()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
			and DisplayServer.is_touchscreen_available():
		if event.pressed:
			touch_down(event.position)
		else:
			touch_up()


func _over(c: Control) -> bool:
	var mouse := _mouse()
	return mouse != Vector2.INF and c.get_global_rect().has_point(mouse)


func _mouse() -> Vector2:
	return test_mouse if test_mouse != Vector2.INF else get_viewport().get_mouse_position()


func _item(c: Control) -> Dictionary:
	for it in _items:
		if it.c == c:
			return it
	return {}
