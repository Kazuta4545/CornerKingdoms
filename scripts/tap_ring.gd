extends Node2D
## Dusk C-life (U4): a tap always answers with a tiny 1 px ring (5 x 5 then
## 9 x 9, over 0.1 s), even when it hits nothing. Lives on day_night's overlay
## layer (layer 2: over the world and the screen pass, under the UI layer 3),
## which follows the camera, so touch_input hands it world pixels. Takes no
## input. Look.effects off or Reduce motion: no ring.

const LIFE := 0.1
const R0 := 5.0
const R1 := 9.0
const COL := "dedcd6"   ## palette white

var rings: Array = []   ## [{at: Vector2, age: float}]


## The touch layer asks for a ring at viewport point `at`.
func tap(at: Vector2) -> void:
	if not Look.effects or not Look.motion():
		return
	rings.append({"at": at.round(), "age": 0.0})
	queue_redraw()


func clear() -> void:
	rings.clear()
	queue_redraw()


## The rings drawn right now (tests read this): [] with Effects off or Reduce
## motion, or when no tap is running.
func rings_now() -> Array:
	if not Look.effects or not Look.motion():
		return []
	return rings


func _process(delta: float) -> void:
	if rings.is_empty():
		return
	step(GameSpeed.real_delta(delta))


## Advance every ring by `delta` seconds (tests call this directly).
func step(delta: float) -> void:
	if rings.is_empty():
		return
	for r in rings:
		r.age = float(r.age) + delta
	rings = rings.filter(func(r): return float(r.age) < LIFE)
	queue_redraw()


func _draw() -> void:
	if not Look.effects or not Look.motion():
		return
	var base := Color(COL)
	for r in rings:
		var f: float = clampf(float(r.age) / LIFE, 0.0, 1.0)
		var s: float = roundf(lerpf(R0, R1, f))
		var col := Color(base.r, base.g, base.b, 1.0 - 0.6 * f)
		draw_rect(Rect2((r.at as Vector2) - Vector2(s / 2.0, s / 2.0), Vector2(s, s)), col, false, 1.0)
