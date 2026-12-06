extends Node2D
## Ground layer under the buildings: grass (same tile in the same cell every
## run), lakes from the map (data/maps/<id>.json; animated water + the pond
## shore overlays) and the faint grid lines. Caves are drawn by caves.gd. Drawn behind its parent (grid_view.gd).
## Growing map chat (step 6): the land is drawn in chunks of 16 x 16 tiles,
## each its own CanvasItem drawn once (off-screen chunks are skipped by the
## renderer). A chunk's water tiles sit on a layer of their own over it, and
## only those layers are drawn again when the water frame changes (water is
## opaque, so a layer looks exactly like the old one-pass drawing: tile,
## shore, grid line). A growth adds chunks and draws them all once.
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
const CHUNK := 16                ## tiles per chunk side

var _chunks := {}                ## Vector2i key -> Chunk
var _water_layers: Array = []    ## WaterLayer of every chunk with water (redrawn on a water frame)


## One chunk: asks the terrain view to draw its tiles (all but water).
class Chunk:
	extends Node2D
	var view: Node2D
	var rect := Rect2i()
	var water: WaterLayer = null   ## its water tiles, when it has any

	func _draw() -> void:
		view.draw_chunk(self)


## A chunk's water tiles, drawn over the chunk.
class WaterLayer:
	extends Node2D
	var view: Node2D
	var cells: Array[Vector2i] = []

	func _draw() -> void:
		view.draw_water(self)


func setup(p_model: GridModel, p_biome := "") -> void:
	model = p_model
	biome = p_biome
	show_behind_parent = true
	model.bounds_changed.connect(_on_grown)   # map growth
	model.terrain_changed.connect(_on_terrain_changed)
	model.terrain_changed_many.connect(_on_terrain_changed_many)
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
	_make_chunks()


func _on_grown(_old: Rect2i, _new: Rect2i) -> void:
	_make_chunks()


## A tile changed (a camp hall or a map object came or went, a dungeon door):
## its chunk is drawn again, and the chunks of its four neighbours, whose
## shore and rock edges may depend on it.
func _on_terrain_changed(cell: Vector2i) -> void:
	_on_terrain_changed_many([cell])


## Many tiles at once (a batch of trees): each chunk touched is refilled and
## drawn again once.
func _on_terrain_changed_many(cells: Array) -> void:
	var done := {}
	for cell in cells:
		for d in [Vector2i.ZERO, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var ch: Chunk = _chunks.get(chunk_key(cell + d))
			if ch == null or done.has(ch):
				continue
			done[ch] = true
			_fill_water(ch)
			ch.queue_redraw()


## Key of the chunk holding tile `c`.
static func chunk_key(c: Vector2i) -> Vector2i:
	return Vector2i(floori(float(c.x) / CHUNK), floori(float(c.y) / CHUNK))


## Chunks covering the land (keys on a 16-tile grid from (0, 0), so they line
## up with negative tiles too); every chunk is drawn again once.
func _make_chunks() -> void:
	var land := model.bounds
	var k0 := chunk_key(land.position)
	var k1 := chunk_key(land.end - Vector2i.ONE)
	for ky in range(k0.y, k1.y + 1):
		for kx in range(k0.x, k1.x + 1):
			var key := Vector2i(kx, ky)
			var ch: Chunk = _chunks.get(key)
			if ch == null:
				ch = Chunk.new()
				ch.view = self
				_chunks[key] = ch
				add_child(ch)
			ch.rect = Rect2i(key * CHUNK, Vector2i(CHUNK, CHUNK)).intersection(land)
			_fill_water(ch)
			ch.queue_redraw()


## Finds chunk `ch`'s water tiles again: its water layer is made, refilled or
## dropped to match, and drawn again.
func _fill_water(ch: Chunk) -> void:
	var cells: Array[Vector2i] = []
	if not _water.is_empty():
		for y in range(ch.rect.position.y, ch.rect.end.y):
			for x in range(ch.rect.position.x, ch.rect.end.x):
				if model.terrain_at(Vector2i(x, y)) == "water":
					cells.append(Vector2i(x, y))
	if cells.is_empty():
		if ch.water:
			_water_layers.erase(ch.water)
			ch.water.queue_free()
			ch.water = null
		return
	if ch.water == null:
		ch.water = WaterLayer.new()
		ch.water.view = self
		ch.add_child(ch.water)
		_water_layers.append(ch.water)
	ch.water.cells = cells
	ch.water.queue_redraw()


## Every chunk again (tests and measurements; a biome never changes in a game).
func redraw_all() -> void:
	for ch in _chunks.values():
		ch.queue_redraw()
		if ch.water:
			ch.water.queue_redraw()


func chunk_count() -> int:
	return _chunks.size()


## Chunks whose water layer is drawn again on every water frame (tests).
func water_chunk_count() -> int:
	return _water_layers.size()


## Water tiles drawn on every water frame (tests).
func water_tile_count() -> int:
	var n := 0
	for w in _water_layers:
		n += w.cells.size()
	return n


## Redraws what one water frame redraws (measurements).
func redraw_water() -> void:
	for w in _water_layers:
		w.queue_redraw()


func _process(delta: float) -> void:
	if not animate:
		return
	anim_time += GameSpeed.real_delta(delta)   # shimmering water keeps real seconds
	var f := floori(anim_time * WATER_FPS) % 2
	if f != _frame:
		_frame = f
		redraw_water()


func grass_for(x: int, y: int) -> Texture2D:
	var h := absi(hash(Vector2i(x, y)))
	if _grass.size() > RARE_TILE and h % RARE_EVERY == 0:
		return _grass[RARE_TILE]
	var common := mini(_grass.size(), RARE_TILE)
	return _grass[(h / RARE_EVERY) % common]


## Obstacle tile: biome rock texture, dark 1 px edge on sides that end the block.
func _draw_rock(ci: CanvasItem, c: Vector2i, at: Vector2) -> void:
	if _rock.is_empty():
		ci.draw_rect(Rect2(at, Vector2(TILE, TILE)), COLOR_ROCK)
	else:
		ci.draw_texture(_rock[absi(hash(c)) % _rock.size()], at)
	if model.terrain_at(c + Vector2i.DOWN) != "rock":
		ci.draw_rect(Rect2(at + Vector2(0, TILE - 1), Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.RIGHT) != "rock":
		ci.draw_rect(Rect2(at + Vector2(TILE - 1, 0), Vector2(1, TILE)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.UP) != "rock":
		ci.draw_rect(Rect2(at, Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.LEFT) != "rock":
		ci.draw_rect(Rect2(at, Vector2(1, TILE)), COLOR_ROCK_EDGE)


## N=1 E=2 S=4 W=8 for each side that is also water.
func water_mask(c: Vector2i) -> int:
	var mask := 0
	var bits := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
	for b in bits:
		if model.terrain_at(c + b[0]) == "water":
			mask |= b[1]
	return mask


## Draws chunk `ch`'s tiles onto it (called from its _draw).
func draw_chunk(ch: CanvasItem) -> void:
	if model == null:
		return
	var r: Rect2i = ch.rect
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var at := Vector2(x * TILE, y * TILE)
			var kind := model.terrain_at(c)
			if kind == "water" and not _water.is_empty():
				continue   # its chunk's water layer draws it
			elif kind == "rock":
				_draw_rock(ch, c, at)
			elif _grass.is_empty():
				ch.draw_rect(Rect2(at, Vector2(TILE, TILE)), COLOR_TILE_A if (x + y) % 2 == 0 else COLOR_TILE_B)
			else:
				ch.draw_texture(grass_for(x, y), at)
				if not _decor.is_empty() and kind == "":
					var h := absi(hash(Vector2i(x * 7 + 3, y * 13 + 5)))
					if h % DECOR_EVERY == 0:
						ch.draw_texture(_decor[(h / DECOR_EVERY) % _decor.size()], at)
	# Grid lines on every tile edge inside the land (not on its outer edge).
	var land := model.bounds
	for i in range(maxi(r.position.x, land.position.x + 1), r.end.x):
		ch.draw_rect(Rect2(i * TILE, r.position.y * TILE, 1, r.size.y * TILE), COLOR_GRID_LINE)
	for i in range(maxi(r.position.y, land.position.y + 1), r.end.y):
		ch.draw_rect(Rect2(r.position.x * TILE, i * TILE, r.size.x * TILE, 1), COLOR_GRID_LINE)


## Draws water layer `w`: each water tile, its shore overlay and the grid
## lines on its left and top edges (inside the land), as draw_chunk would.
func draw_water(w: CanvasItem) -> void:
	if model == null or _water.is_empty():
		return
	var land := model.bounds
	var tex: Texture2D = _water[_frame]
	for c in w.cells:
		var at := Vector2(c.x * TILE, c.y * TILE)
		w.draw_texture(tex, at)
		var s: Texture2D = _shore[water_mask(c)]
		if s:
			w.draw_texture(s, at)
		if c.x > land.position.x:
			w.draw_rect(Rect2(at, Vector2(1, TILE)), COLOR_GRID_LINE)
		if c.y > land.position.y:
			w.draw_rect(Rect2(at, Vector2(TILE, 1)), COLOR_GRID_LINE)
