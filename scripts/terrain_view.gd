extends Node2D
## Ground layer under the buildings: grass (same tile in the same cell every
## run), lakes from the map (data/maps/<id>.json; animated water + the pond
## shore overlays). Caves are drawn by caves.gd. Drawn behind its parent (grid_view.gd).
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
const COLOR_TILE_A := DuskColours.GREEN2
const COLOR_TILE_B := DuskColours.GREEN1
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
const COLOR_ROCK := DuskColours.GREY1
const COLOR_ROCK_EDGE := DuskColours.OUTLINE
const CHUNK := 16                ## tiles per chunk side

var _chunks := {}                ## Vector2i key -> Chunk
var _water_layers: Array = []    ## WaterLayer of every chunk with water (redrawn on a water frame)
## Every ground, rock, decor, water and shore tile in ONE texture (setup builds
## it), each with a 1 px extruded border, plus a white block for the plain
## rectangles (grid lines, rock edges). The tiles above are AtlasTextures into
## it, so a chunk is drawn in a draw call or two instead of one per texture
## change (five grass tiles picked by hash: ~200 calls a chunk, 1200+ a frame,
## which a phone or Firefox's WebGL pays for every frame).
var _atlas: ImageTexture = null
var _white := Rect2()            ## region of the white block (inset)
var grid_lines: Node2D = null    ## the grid lines layer (GridLayer), in the parent, above the ground


## The faint grid lines (Dusk A-ui, S3 first step): NOT baked into the ground
## chunks any more. One separate CanvasItem (GridLayer) sits right above the
## ground and behind the buildings (a sibling of this view in its parent), and
## is visible only while a building tool is armed in the game: the parent's
## has_tool() (grid_view.gd). The map editor's view has no has_tool(), so its
## grid layer stays visible as the baked lines always were, beside the editor's
## own draw_grid overlay. Turning the grid on or off never rebuilds a chunk.
class Chunk:
	extends Node2D
	var view: Node2D
	var rect := Rect2i()
	var water: WaterLayer = null   ## its water tiles, when it has any

	func _draw() -> void:
		view.draw_chunk(self)


class GridLayer:
	extends Node2D
	var view: Node2D

	func _draw() -> void:
		view.draw_grid_lines(self)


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
	_build_atlas()
	_make_chunks()
	_make_grid_layer()


func _exit_tree() -> void:
	# the grid layer lives in the parent (editor_view rebuilds this view): it
	# goes with the view that drew it
	if grid_lines != null and is_instance_valid(grid_lines):
		grid_lines.queue_free()
	grid_lines = null


## The grid lines node: a sibling right after this view in the parent, drawn
## behind the parent's own paint (the buildings) and above the ground chunks.
func _make_grid_layer() -> void:
	if grid_lines != null and is_instance_valid(grid_lines):
		return
	var p := get_parent()
	if p == null:
		return
	grid_lines = GridLayer.new()
	grid_lines.name = "GridLines"
	grid_lines.view = self
	grid_lines.show_behind_parent = true
	p.add_child(grid_lines)
	p.move_child(grid_lines, mini(get_index() + 1, p.get_child_count() - 1))
	grid_lines.visible = _grid_wanted()


## Shown while a building tool is armed in the game (the parent's has_tool());
## always in the map editor (no has_tool: as today).
func _grid_wanted() -> bool:
	var p := get_parent()
	if p != null and p.has_method("has_tool"):
		return bool(p.has_tool())
	return true


func _update_grid() -> void:
	if grid_lines == null or not is_instance_valid(grid_lines):
		return
	var want := _grid_wanted()
	if grid_lines.visible != want:
		grid_lines.visible = want
		if want:
			grid_lines.queue_redraw()


## Every line of the grid (called from GridLayer's _draw): one 1 px line on
## every tile edge inside the land, not on its outer edge - the rects the
## chunks used to bake.
func draw_grid_lines(ci: CanvasItem) -> void:
	if model == null:
		return
	var land := model.bounds
	for i in range(land.position.x + 1, land.end.x):
		_rect(ci, Rect2(i * TILE, land.position.y * TILE, 1, land.size.y * TILE), COLOR_GRID_LINE)
	for i in range(land.position.y + 1, land.end.y):
		_rect(ci, Rect2(land.position.x * TILE, i * TILE, land.size.x * TILE, 1), COLOR_GRID_LINE)


## Packs every tile texture into `_atlas` and swaps each for an AtlasTexture
## into it (the same pixels, so the land looks exactly as before).
func _build_atlas() -> void:
	var tiles: Array[Texture2D] = []
	for list in [_grass, _water, _rock, _decor, _shore]:
		for t in list:
			if t != null and not tiles.has(t):
				tiles.append(t)
	var cell := Vector2i(4, 4)   # at least room for the white block
	for t in tiles:
		cell = cell.max(Vector2i(t.get_size()))
	cell += Vector2i(2, 2)       # 1 px border each side
	var cols := 8
	var rows := ceili(float(tiles.size() + 1) / cols)
	var img := Image.create_empty(cols * cell.x, rows * cell.y, false, Image.FORMAT_RGBA8)
	var regions := {}
	for i in tiles.size():
		var src := tiles[i].get_image()
		if src == null:
			return   # no pixels to read (should not happen): keep the plain textures
		if src.is_compressed():
			src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		var at := Vector2i(i % cols, i / cols) * cell + Vector2i.ONE
		var sz := src.get_size()
		img.blit_rect(src, Rect2i(Vector2i.ZERO, sz), at)
		# extrude the edges by 1 px so a zoomed-out sample never reaches the neighbour
		img.blit_rect(src, Rect2i(0, 0, sz.x, 1), at + Vector2i(0, -1))
		img.blit_rect(src, Rect2i(0, sz.y - 1, sz.x, 1), at + Vector2i(0, sz.y))
		img.blit_rect(src, Rect2i(0, 0, 1, sz.y), at + Vector2i(-1, 0))
		img.blit_rect(src, Rect2i(sz.x - 1, 0, 1, sz.y), at + Vector2i(sz.x, 0))
		img.set_pixelv(at + Vector2i(-1, -1), src.get_pixel(0, 0))
		img.set_pixelv(at + Vector2i(sz.x, -1), src.get_pixel(sz.x - 1, 0))
		img.set_pixelv(at + Vector2i(-1, sz.y), src.get_pixel(0, sz.y - 1))
		img.set_pixelv(at + sz, src.get_pixel(sz.x - 1, sz.y - 1))
		regions[tiles[i]] = Rect2(at, sz)
	var w := tiles.size()
	var wat := Vector2i(w % cols, w / cols) * cell
	img.fill_rect(Rect2i(wat, cell), Color.WHITE)
	_white = Rect2(Vector2(wat) + Vector2(cell) / 2.0 - Vector2.ONE, Vector2(2, 2))
	_atlas = ImageTexture.create_from_image(img)
	var swap := func(t: Texture2D) -> Texture2D:
		if t == null:
			return null
		var a := AtlasTexture.new()
		a.atlas = _atlas
		a.region = regions[t]
		return a
	for list in [_grass, _water, _rock, _decor]:
		for i in list.size():
			list[i] = swap.call(list[i])
	for i in _shore.size():
		_shore[i] = swap.call(_shore[i])


## A plain rectangle from the atlas's white block (same draw call as the tiles).
func _rect(ci: CanvasItem, r: Rect2, color: Color) -> void:
	if _atlas == null:
		ci.draw_rect(r, color)
	else:
		ci.draw_texture_rect_region(_atlas, r, _white, color)


func _on_grown(_old: Rect2i, _new: Rect2i) -> void:
	_make_chunks()
	if grid_lines != null and is_instance_valid(grid_lines):
		grid_lines.queue_redraw()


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
				ch.material = chunk_material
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
		ch.water.material = chunk_material
		ch.add_child(ch.water)
		_water_layers.append(ch.water)
	ch.water.cells = cells
	ch.water.queue_redraw()


## ALIVE stage 4: the volcanic pulse shader of scripts/ambience.gd on every
## ground chunk and water (lava) layer (null = none: exactly as before). Chunks
## and layers made later (map growth) get it too.
var chunk_material: Material = null


func set_chunk_material(m: Material) -> void:
	chunk_material = m
	for ch in _chunks.values():
		ch.material = m
		if ch.water:
			ch.water.material = m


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
	_update_grid()   # the grid layer follows has_tool(), even while animate is off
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
		_rect(ci, Rect2(at, Vector2(TILE, TILE)), COLOR_ROCK)
	else:
		ci.draw_texture(_rock[absi(hash(c)) % _rock.size()], at)
	if model.terrain_at(c + Vector2i.DOWN) != "rock":
		_rect(ci, Rect2(at + Vector2(0, TILE - 1), Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.RIGHT) != "rock":
		_rect(ci, Rect2(at + Vector2(TILE - 1, 0), Vector2(1, TILE)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.UP) != "rock":
		_rect(ci, Rect2(at, Vector2(TILE, 1)), COLOR_ROCK_EDGE)
	if model.terrain_at(c + Vector2i.LEFT) != "rock":
		_rect(ci, Rect2(at, Vector2(1, TILE)), COLOR_ROCK_EDGE)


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
				_rect(ch, Rect2(at, Vector2(TILE, TILE)), COLOR_TILE_A if (x + y) % 2 == 0 else COLOR_TILE_B)
			else:
				ch.draw_texture(grass_for(x, y), at)
				if not _decor.is_empty() and kind == "":
					var h := absi(hash(Vector2i(x * 7 + 3, y * 13 + 5)))
					if h % DECOR_EVERY == 0:
						ch.draw_texture(_decor[(h / DECOR_EVERY) % _decor.size()], at)
	# (no grid lines here: the GridLayer draws them while a tool is armed)


## Draws water layer `w`: each water tile and its shore overlay (the grid
## lines are the GridLayer's now).
func draw_water(w: CanvasItem) -> void:
	if model == null or _water.is_empty():
		return
	var tex: Texture2D = _water[_frame]
	for c in w.cells:
		var at := Vector2(c.x * TILE, c.y * TILE)
		w.draw_texture(tex, at)
		var s: Texture2D = _shore[water_mask(c)]
		if s:
			w.draw_texture(s, at)
