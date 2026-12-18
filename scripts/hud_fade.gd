extends Node
class_name HudFade
## Fades the HUD Controls that sit over the game map: FADED (50%) while the
## mouse is not over them, full (100%) while it is, easing over FADE_SECONDS.
## Touch screens have no hover: a press holds that control at full for
## TOUCH_HOLD seconds after the finger lifts, then it fades again. Menus,
## popups, the shop and the toolbar are never registered, so they stay fully
## opaque.
##
## Dusk B-uiclear (K21):
## - a registered panel may step aside (ASIDE, 35%): while a selected / inspected
##   unit, the armed building tool's hover cell, or an active drag (flag drag,
##   tool drag, pan) is under it or within NEAR px of it, the panel fades to 35%
##   and its click catchers (`catch_fn.call(false)`) let clicks through to the
##   map. The cursor alone never hides a panel: over the panel it shows full and
##   catches its clicks. It is back to its normal state in FADE_SECONDS (0.15 s).
## - reduce motion (Look.motion() false): the states are the same but the
##   opacity snaps instead of easing.
## - a catcher registered with `catch_only_when_full` (the HUD column) lets
##   clicks through whenever the panel is not full (faded at rest).

const FADED := 0.5          ## opacity of a panel that is not hovered / touched
const ASIDE := 0.35         ## opacity while it steps aside for the map
const NEAR := 12.0          ## px around its rect (and the unit/tool/drag) that steps a panel aside
const FADE_SECONDS := 0.15  ## ease time for the 50% <-> full (and aside) change
const TOUCH_HOLD := 3.0     ## seconds a touched panel stays full after the lift
## D3: a control that comes back (the quest panel after Research closed, the
## hint banner, the toast) fades up from nothing over this long. Reduce motion
## shows it at once.
const APPEAR_SECONDS := 0.12

## Tests set a point here to act as the mouse; Vector2.INF uses the real mouse.
var test_mouse: Vector2 = Vector2.INF
## Optional: func() -> Array of Rect2 (screen px) of what the map wants to show:
## the selected / inspected unit, the armed tool's hover cell and the pointer of
## an active drag. main sets it (_hud_avoid_rects).
var avoid_provider: Callable = Callable()

var _items: Array = []      ## [{ "c": Control, "held": bool, "hold": float, "cur": float, "appear": float, "was": bool, "catch_fn": Callable, "catch_only_when_full": bool, "last_catch": bool }]
var _real_mouse: Vector2 = Vector2.INF   ## last mouse event position (the real pointer)


## Start fading `c`: it drops to FADED now and lifts to full while hovered.
## `catch_fn` (optional) is called with true/false when the panel's click
## catchers should catch or let clicks through; `catch_only_when_full` makes
## them catch only while the panel is full (the HUD column while faded).
func add(c: Control, catch_fn: Callable = Callable(), catch_only_when_full := false) -> void:
	if c == null or not _item(c).is_empty():
		return
	c.modulate.a = FADED
	_items.append({"c": c, "held": false, "hold": 0.0, "cur": FADED, "appear": 1.0,
		"was": c.is_visible_in_tree(), "catch_fn": catch_fn,
		"catch_only_when_full": catch_only_when_full, "last_catch": true})
	_apply_filters()


func remove(c: Control) -> void:
	var it := _item(c)
	if it.is_empty():
		return
	if it.catch_fn.is_valid():
		it.catch_fn.call(true)
	_items = _items.filter(func(x): return x.c != c)


func has(c: Control) -> bool:
	return not _item(c).is_empty()


## 0 = rest (FADED), 1 = full (hovered / held), 2 = stepped aside (ASIDE).
func state(c: Control) -> int:
	var it := _item(c)
	if it.is_empty() or not c.is_visible_in_tree():
		return 0
	if it.held or it.hold > 0.0 or _over(c):
		return 1
	if _avoids(c.get_global_rect()):
		return 2
	return 0


## The opacity a control wants right now: full while hovered or just touched,
## ASIDE while stepping aside for a selected unit / tool cell / drag, FADED
## otherwise. A hidden control wants FADED.
func want(c: Control) -> float:
	match state(c):
		1:
			return 1.0
		2:
			return ASIDE
	return FADED


## Advance the hold timers and ease every control toward its wanted opacity.
## A control that has just become visible fades up from nothing (D3, `appear`),
## then the hover fade carries on from there; the two multiply. Reduce motion:
## no ease, the same states at once.
func tick(delta: float) -> void:
	var rate := (1.0 - FADED) / maxf(FADE_SECONDS, 0.0001)
	var appear_rate := 1.0 / maxf(APPEAR_SECONDS, 0.0001)
	for it in _items:
		var c: Control = it.c
		if it.hold > 0.0:
			it.hold = maxf(it.hold - delta, 0.0)
		if not c.is_visible_in_tree():
			it.was = false
			continue
		if not it.was:
			it.was = true
			it.cur = 0.0
			it.appear = 0.0 if Look.motion() else 1.0
		var target := want(c)
		if Look.motion():
			if absf(float(it.cur) - target) > 0.0005:
				it.cur = move_toward(float(it.cur), target, rate * delta)
			it.appear = move_toward(float(it.appear), 1.0, appear_rate * delta)
		else:
			it.cur = target
			it.appear = 1.0
		c.modulate.a = float(it.cur) * float(it.appear)
	_apply_filters()


## Tell every panel's catchers whether they catch now (only when it changed).
func _apply_filters() -> void:
	for it in _items:
		if not it.catch_fn.is_valid():
			continue
		var st := state(it.c)
		var catch_now: bool = (st == 1) if bool(it.catch_only_when_full) else (st != 2)
		if bool(it.last_catch) != catch_now:
			it.last_catch = catch_now
			it.catch_fn.call(catch_now)


## A finger goes down at `pos`: every control there is full while it stays down.
func touch_down(pos: Vector2) -> void:
	for it in _items:
		var c: Control = it.c
		if c.is_visible_in_tree() and c.get_global_rect().has_point(pos):
			it.held = true
	_apply_filters()


## The finger lifts: every held control stays full for TOUCH_HOLD seconds more.
func touch_up() -> void:
	for it in _items:
		if it.held:
			it.held = false
			it.hold = TOUCH_HOLD
	_apply_filters()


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
		_real_mouse = event.position
		if event.pressed:
			touch_down(event.position)
		else:
			touch_up()
	elif event is InputEventMouseMotion:
		_real_mouse = event.position
		_apply_filters()   # catches the click the moment the cursor is over a panel
	elif event is InputEventMouseButton:
		_real_mouse = event.position
		_apply_filters()


func _over(c: Control) -> bool:
	var mouse := _mouse()
	return mouse != Vector2.INF and c.get_global_rect().has_point(mouse)


func _mouse() -> Vector2:
	if test_mouse != Vector2.INF:
		return test_mouse
	if _real_mouse != Vector2.INF:
		return _real_mouse
	return get_viewport().get_mouse_position()


## The mouse the panels answer to (tests' test_mouse or the real pointer).
func mouse_pos() -> Vector2:
	return _mouse()


## The last real pointer event position (not the test override): where an
## active drag is.
func event_mouse() -> Vector2:
	return _real_mouse


func _avoids(panel_rect: Rect2) -> bool:
	if not avoid_provider.is_valid():
		return false
	var grown := panel_rect.grow(NEAR)
	var list = avoid_provider.call()
	for a in list:
		if a is Rect2 and grown.intersects(a):
			return true
	return false


func _item(c: Control) -> Dictionary:
	for it in _items:
		if it.c == c:
			return it
	return {}
