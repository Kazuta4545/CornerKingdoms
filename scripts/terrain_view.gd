extends Node2D
## Ground layer under the buildings: grass (same tile in the same cell every
## run), lakes from data/map.json (animated water + the pond shore overlays)
## and the faint grid lines. Drawn behind its parent (grid_view.gd) and only
## redrawn when the water frame changes, so 1920 tiles cost nothing per frame.

const TILE := 16
const TERRAIN_DIR := "res://assets/sprites/terrain/"
const BUILDING_DIR := "res://assets/sprites/buildings/"
const RARE_TILE := 4
const RARE_EVERY := 30
const WATER_FPS := 1.5
const COLOR_TILE_A := Color("#3d5a3a")
const COLOR_TILE_B := Color("#36523a")
const COLOR_GRID_LINE := Color(0, 0, 0, 0.10)

var model: GridModel
var animate := true
var anim_time := 0.0
var _grass: Array[Texture2D] = []
var _water: Array[Texture2D] = []
var _shore: Array = []   ## mask -> Texture2D or null
var _frame := 0


func setup(p_model: GridModel) -> void:
	model = p_model
	show_behind_parent = true
	var i := 1
	while ResourceLoader.exists(TERRAIN_DIR + "grass_%d.png" % i):
		_grass.append(load(TERRAIN_DIR + "grass_%d.png" % i))
		i += 1
	for f in 2:
		var p := TERRAIN_DIR + "water_%d.png" % f
		_water.append(load(p) if ResourceLoader.exists(p) else null)
	for mask in 16:
		var p := BUILDING_DIR + "pond_%d.png" % mask
		_shore.append(load(p) if ResourceLoader.exists(p) else null)
	queue_redraw()


func _process(delta: float) -> void:
	if not animate:
		return
	anim_time += delta
	var f := floori(anim_time * WATER_FPS) % 2
	if f != _frame:
		_frame = f
		queue_redraw()


func grass_for(x: int, y: int) -> Texture2D:
	var h := absi(hash(Vector2i(x, y)))
	if _grass.size() > RARE_TILE and h % RARE_EVERY == 0:
		return _grass[RARE_TILE]
	var common := mini(_grass.size(), RARE_TILE)
	return _grass[(h / RARE_EVERY) % common]


## N=1 E=2 S=4 W=8 for each side that is also water.
func water_mask(c: Vector2i) -> int:
	var mask := 0
	var bits := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
	for b in bits:
		if model.terrain_at(c + b[0]) == "water":
			mask |= b[1]
	return mask


func _draw() -> void:
	if model == null:
		return
	for y in model.height:
		for x in model.width:
			var c := Vector2i(x, y)
			var at := Vector2(x * TILE, y * TILE)
			if model.terrain_at(c) == "water" and _water[_frame]:
				draw_texture(_water[_frame], at)
				var s: Texture2D = _shore[water_mask(c)]
				if s:
					draw_texture(s, at)
			elif _grass.is_empty():
				draw_rect(Rect2(at, Vector2(TILE, TILE)), COLOR_TILE_A if (x + y) % 2 == 0 else COLOR_TILE_B)
			else:
				draw_texture(grass_for(x, y), at)
	for i in range(1, model.width):
		draw_rect(Rect2(i * TILE, 0, 1, model.height * TILE), COLOR_GRID_LINE)
	for i in range(1, model.height):
		draw_rect(Rect2(0, i * TILE, model.width * TILE, 1), COLOR_GRID_LINE)
