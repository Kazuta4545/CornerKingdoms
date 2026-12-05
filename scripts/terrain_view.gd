extends Node2D
## Ground layer under the buildings: grass (same tile in the same cell every
## run), lakes from the map (data/maps/<id>.json; animated water + the pond
## shore overlays) and the faint grid lines. Caves are drawn by caves.gd. Drawn behind its parent (grid_view.gd) and only
## redrawn when the water frame changes, so 1920 tiles cost nothing per frame.
## Biomes (data/biomes.json, raids + biomes chat): any biome but meadow uses
## terrain/<biome>/ground_1..5, liquid_0/1 + shore_<mask> for lakes, rock_1/2
## for "rock" obstacle terrain (with a 1 px dark edge where the block ends) and
## decor_1..3 on about 1 ground tile in 9. Meadow draws exactly as before.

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
var biome := ""                ## "" = meadow (the original tiles)
var _rock: Array[Texture2D] = []
var _decor: Array[Texture2D] = []
const DECOR_EVERY := 9
const COLOR_ROCK := Color("595b68")
const COLOR_ROCK_EDGE := Color("1a1420")


func setup(p_model: GridModel, p_biome := "") -> void:
	model = p_model
	biome = p_biome
	show_behind_parent = true
	model.bounds_changed.connect(func(_o, _n): queue_redraw())   # map growth
	var dir := TERRAIN_DIR if biome == "" else TERRAIN_DIR + biome + "/"
	var ground := "grass_%d.png" if biome == "" else "ground_%d.png"
	var liquid := TERRAIN_DIR + "water_%d.png" if biome == "" else dir + "liquid_%d.png"
	var shore := BUILDING_DIR + "pond_%d.png" if biome == "" else dir + "shore_%d.png"
	var i := 1
	while ResourceLoader.exists(dir + ground % i):
		_grass.append(load(dir + ground % i))
		i += 1
	for f in 2:
		var p := liquid % f
		_water.append(load(p) if ResourceLoader.exists(p) else null)
	for mask in 16:
		var p := shore % mask
		_shore.append(load(p) if ResourceLoader.exists(p) else null)
	var rock_dir := dir if biome != "" else TERRAIN_DIR + "mountain/"
	for v in [1, 2]:
		if ResourceLoader.exists(rock_dir + "rock_%d.png" % v):
			_rock.append(load(rock_dir + "rock_%d.png" % v))
	if biome != "":
		for v in [1, 2, 3]:
			if ResourceLoader.exists(dir + "decor_%d.png" % v):
				_decor.append(load(dir + "decor_%d.png" % v))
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


## Obstacle tile: biome rock texture, dark 1 px edge on sides that end the block.
func _draw_rock(c: Vector2i, at: Vector2) -> void:
	if _rock.is_empty():
		draw_rect(Rect2(at, Vector2(TILE, TILE)), COLOR_ROCK)
	else:
		draw_texture(_rock[absi(hash(c)) % _rock.size()], at)
	if model.terrain_at(c + Vector2i.DOWN) != "rock":
		draw_rect(Rect2(at + Vector2(0, TILE - 1), Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.RIGHT) != "rock":
		draw_rect(Rect2(at + Vector2(TILE - 1, 0), Vector2(1, TILE)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.UP) != "rock":
		draw_rect(Rect2(at, Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.LEFT) != "rock":
		draw_rect(Rect2(at, Vector2(1, TILE)), COLOR_ROCK_EDGE)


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
	var land := model.bounds   # starts left of / above (0, 0) once the map grew
	for y in range(land.position.y, land.end.y):
		for x in range(land.position.x, land.end.x):
			var c := Vector2i(x, y)
			var at := Vector2(x * TILE, y * TILE)
			var kind := model.terrain_at(c)
			if kind == "water" and _water[_frame]:
				draw_texture(_water[_frame], at)
				var s: Texture2D = _shore[water_mask(c)]
				if s:
					draw_texture(s, at)
			elif kind == "rock":
				_draw_rock(c, at)
			elif _grass.is_empty():
				draw_rect(Rect2(at, Vector2(TILE, TILE)), COLOR_TILE_A if (x + y) % 2 == 0 else COLOR_TILE_B)
			else:
				draw_texture(grass_for(x, y), at)
				if not _decor.is_empty() and kind == "":
					var h := absi(hash(Vector2i(x * 7 + 3, y * 13 + 5)))
					if h % DECOR_EVERY == 0:
						draw_texture(_decor[(h / DECOR_EVERY) % _decor.size()], at)
	var px := Rect2(Vector2(land.position * TILE), Vector2(land.size * TILE))
	for i in range(land.position.x + 1, land.end.x):
		draw_rect(Rect2(i * TILE, px.position.y, 1, px.size.y), COLOR_GRID_LINE)
	for i in range(land.position.y + 1, land.end.y):
		draw_rect(Rect2(px.position.x, i * TILE, px.size.x, 1), COLOR_GRID_LINE)
