extends Node2D
## Darkness over a dungeon with stepped (banded) light pools. One rectangle
## the size of the dungeon, drawn with assets/shaders/dungeon_light.gdshader.
## Every frame the owner calls set_lights() with the light list:
##   [Vector4(x, y, radius, strength)] in world pixels; x and y are rounded to
##   whole pixels and the radius to whole pixels here, so the rings never move
##   by a fraction of a pixel (no shimmer).
## level_at() is the same maths on the CPU (HP bars of units in the dark are
## hidden; tests check the bands).

const SHADER := preload("res://assets/shaders/dungeon_light.gdshader")
const MAX_LIGHTS := 64
## Darkness (alpha of the palette "outline" colour) for light level 0..3.
const LEVEL_ALPHA := [0.86, 0.62, 0.34, 0.0]

var area := Vector2i(384, 320)   ## world pixels covered
var lights: Array[Vector4] = []
var _mat: ShaderMaterial


func _init() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("level_alpha", Vector4(LEVEL_ALPHA[0], LEVEL_ALPHA[1], LEVEL_ALPHA[2], LEVEL_ALPHA[3]))
	material = _mat
	set_lights([])


func setup(p_area: Vector2i) -> void:
	area = p_area
	queue_redraw()


## Snap and send the lights to the shader (at most MAX_LIGHTS are used).
func set_lights(list: Array) -> void:
	lights.clear()
	var packed := PackedVector4Array()
	packed.resize(MAX_LIGHTS)
	for l in list:
		if lights.size() >= MAX_LIGHTS:
			break
		var v := Vector4(roundf(l.x), roundf(l.y), roundf(l.z), clampf(l.w, 0.0, 3.0))
		packed[lights.size()] = v
		lights.append(v)
	_mat.set_shader_parameter("lights", packed)
	_mat.set_shader_parameter("light_count", lights.size())


## Light level (0 = darkest .. 3 = full light) of world pixel `p` (whole
## pixel; the same rule as the shader).
func level_at(p: Vector2) -> int:
	var px := p.floor() + Vector2(0.5, 0.5)
	var best := 0
	for l in lights:
		var d := px.distance_to(Vector2(l.x, l.y))
		var lv := 0
		if d < l.z * 0.5:
			lv = 3
		elif d < l.z * 0.75:
			lv = 2
		elif d < l.z:
			lv = 1
		best = maxi(best, mini(lv, int(l.w)))
	return best


func alpha_at(p: Vector2) -> float:
	return LEVEL_ALPHA[level_at(p)]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, Vector2(area)), Color.WHITE)
