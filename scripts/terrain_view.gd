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
## terrain/<biome>/ground_1..5, liquid_0/1 + shore_<mask> for lakes, rock_1..3
## for "rock" obstacle terrain (with a 1 px dark edge where the block ends) and
## decor_1..6 on clumped scatter tiles. Meadow uses terrain/grass_1..5,
## terrain/water_0/1 and buildings/pond_<mask>; its extra ground art (decor,
## seam bands, hollow fog) sits in terrain/, its rock art in terrain/mountain/.
## Dusk C-ground (GroundLook.on(), scripts/ground_look.gd): quiet ground with
## clumped decor scatter (W8) and hollow fog, dithered seam bands where rock or
## water touches the ground (W4 / W5), a 1 px stepped foam line on the shore
## (P1, moves with Reduce motion off), still reflections of shore trees (P7)
## and the 1 px darker ground ring under each building footprint (S2).

const TILE := 16
const Tex := preload("res://scripts/tex_cache.gd")
const TERRAIN_DIR := "res://assets/sprites/terrain/"
const BUILDING_DIR := "res://assets/sprites/buildings/"
const RARE_TILE := 4
const RARE_EVERY := 30
const WATER_FPS := 1.5
const COLOR_TILE_A := DuskColours.GREEN2
const COLOR_TILE_B := DuskColours.GREEN1
const COLOR_GRID_LINE := Color(0, 0, 0, 0.10)
const SCATTER_REGION := 8        ## tiles per scatter region (W8)
const FOAM_FRAMES := 4           ## steps of the shore foam line (P1)
const FOAM_FPS := 1.5            ## foam steps a second (moves with Reduce motion off)
const COLOR_FOAM := DuskColours.FOG2      ## the 1 px foam line
const COLOR_FOAM_STEP := DuskColours.COLD3  ## foam stepping one pixel out
const COLOR_REFLECTION := Color(DuskColours.BLUE1, 0.55)   ## dim flipped shore trees (P7)
const COLOR_RING := Color(DuskColours.SHADOW, 0.35)        ## the darker ground ring (S2)
const OBJECT_DIR := "res://assets/sprites/objects/"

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
## Dusk C-ground overlay tiles: mask -> dither band where a rock touches the
## ground (dither_<mask>.png) / where water touches the ground (seam_<mask>.png);
## hollow_1/2 = static fog in hollows; bones_1/2 = the volcanic ash lands.
var _edge_rock: Array = []
var _edge_water: Array = []
var _hollow: Array[Texture2D] = []
var _bones: Array[Texture2D] = []
const DECOR_EVERY := 9
const COLOR_ROCK := DuskColours.GREY1
const COLOR_ROCK_EDGE := DuskColours.OUTLINE
const CHUNK := 16                ## tiles per chunk side
var _foam_frame := 0             ## the shore foam step now (0 when Reduce motion / off)
var _look_rev := -1              ## Look.revision the layers were last drawn for
var contact_ring: Node2D = null  ## the S2 ground ring node (a sibling, like grid_lines)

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


## S2 grounded buildings: the 1 px darker ground ring around each building
## footprint, on a canvas of its own right above the grid lines and under the
## buildings (a sibling of this view in its parent, like GridLayer).
class ContactRing:
	extends Node2D
	var view: Node2D

	func _draw() -> void:
		view.draw_contact_ring(self)


## A chunk's water tiles, drawn over the chunk.
class WaterLayer:
	extends Node2D
	var view: Node2D
	var cells: Array[Vector2i] = []
	## P7: [water cell, tree sprite name] of the still reflections drawn on it.
	var refl: Array = []
	var refl_rev := -1   ## Look.revision the reflection list was built for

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
	for v in [1, 2, 3]:
		if ResourceLoader.exists(rock_dir + "rock_%d.png" % v):
			_rock.append(load(rock_dir + "rock_%d.png" % v))
	var dv := 1
	while dv <= 8 and ResourceLoader.exists(dir + "decor_%d.png" % dv):
		_decor.append(load(dir + "decor_%d.png" % dv))
		dv += 1
	# Dusk C-ground: the dither bands (rock on this ground is ridge_rock; water
	# seams), hollow fog and (volcanic) the buried bones.
	for mask in 16:
		var pr := rock_dir + "dither_%d.png" % mask
		_edge_rock.append(load(pr) if ResourceLoader.exists(pr) else null)
		var pw := dir + "seam_%d.png" % mask
		_edge_water.append(load(pw) if ResourceLoader.exists(pw) else null)
	var hk := 1
	while hk <= 4 and ResourceLoader.exists(dir + "hollow_%d.png" % hk):
		_hollow.append(load(dir + "hollow_%d.png" % hk))
		hk += 1
	var bk := 1
	while bk <= 4 and ResourceLoader.exists(dir + "bones_%d.png" % bk):
		_bones.append(load(dir + "bones_%d.png" % bk))
		bk += 1
	model.building_placed.connect(func(_id): _on_buildings_changed())
	model.building_removed.connect(func(_id, _info): _on_buildings_changed())
	_build_atlas()
	_make_chunks()
	_make_grid_layer()
	_make_contact_ring()


func _exit_tree() -> void:
	# the grid layer and the contact ring live in the parent (editor_view
	# rebuilds this view): they go with the view that drew them
	if grid_lines != null and is_instance_valid(grid_lines):
		grid_lines.queue_free()
	grid_lines = null
	if contact_ring != null and is_instance_valid(contact_ring):
		contact_ring.queue_free()
	contact_ring = null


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


## S2 grounded buildings: the contact ring node, a sibling right after the grid
## lines (above the ground, behind the parent's own paint: the buildings).
func _make_contact_ring() -> void:
	if contact_ring != null and is_instance_valid(contact_ring):
		return
	var p := get_parent()
	if p == null:
		return
	contact_ring = ContactRing.new()
	contact_ring.name = "ContactRing"
	contact_ring.view = self
	contact_ring.show_behind_parent = true
	p.add_child(contact_ring)
	var at := get_index() + 2
	if p.has_node("GridLines"):
		at = maxi(at, p.get_node("GridLines").get_index() + 1)
	p.move_child(contact_ring, mini(at, p.get_child_count() - 1))
	contact_ring.visible = _ring_wanted()


## The ring shows when the ground look is on and Settings > Graphics > Shadows
## is on (it is a shadow, a light one).
func _ring_wanted() -> bool:
	return GroundLook.on() and Look.shadows


func _update_ring() -> void:
	if contact_ring == null or not is_instance_valid(contact_ring):
		return
	var want := _ring_wanted()
	if contact_ring.visible != want:
		contact_ring.visible = want
		if want:
			contact_ring.queue_redraw()


## The ring strips drawn now (tests and draw_contact_ring): the left, right and
## bottom 1 px of ground just outside each building footprint (the top edge
## faces the light and stays open, so the ring is never doubled with the
## contact shadow C-gothic baked into the building sprites).
func ring_rects() -> Array:
	var out: Array = []
	if model == null or not _ring_wanted():
		return out
	var all := model.buildings_view()
	for id in all:
		var info: Dictionary = all[id]
		var origin: Vector2i = info.origin
		var size: Vector2i = info.size
		var x0 := origin.x * TILE
		var y0 := origin.y * TILE
		var w := size.x * TILE
		var h := size.y * TILE
		out.append(Rect2(x0 - 1, y0, 1, h + 1))
		out.append(Rect2(x0 + w, y0, 1, h + 1))
		out.append(Rect2(x0, y0 + h, w, 1))
	return out


## Called from the ContactRing node's _draw.
func draw_contact_ring(ci: CanvasItem) -> void:
	for r in ring_rects():
		_rect(ci, r, COLOR_RING)


func _on_buildings_changed() -> void:
	if contact_ring != null and is_instance_valid(contact_ring) and contact_ring.visible:
		contact_ring.queue_redraw()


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
	for list in [_grass, _water, _rock, _decor, _shore, _edge_rock, _edge_water, _hollow, _bones]:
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
	for list in [_edge_rock, _edge_water]:
		for i in list.size():
			list[i] = swap.call(list[i])
	for list in [_hollow, _bones]:
		for i in list.size():
			list[i] = swap.call(list[i])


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
	ch.water.refl_rev = -1          # P7: the reflections are built again on the next draw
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
	_update_ring()
	var rev := Look.revision
	if rev != _look_rev:
		_look_rev = rev
		_foam_frame = _foam_frame_for(anim_time)
		redraw_water()   # Effects / Reduce motion changed: foam and reflections again
		if contact_ring != null and is_instance_valid(contact_ring) and contact_ring.visible:
			contact_ring.queue_redraw()
	if not animate:
		return
	anim_time += GameSpeed.real_delta(delta)   # shimmering water keeps real seconds
	var f := floori(anim_time * WATER_FPS) % 2
	var ff := _foam_frame_for(anim_time)
	if f != _frame or ff != _foam_frame:
		_frame = f
		_foam_frame = ff
		redraw_water()


## Dusk C-ground: the ground extras are on (scripts/ground_look.gd; off in
## suites and sims unless they set GroundLook.forced = 1).
func _extras() -> bool:
	return GroundLook.on()


## The shore foam step now (P1): 0 (still) when Reduce motion is on, Effects is
## off or the ground look is off; otherwise the animating step.
func _foam_frame_for(t: float) -> int:
	if not _extras() or not Look.effects or not Look.motion():
		return 0
	return floori(t * FOAM_FPS) % FOAM_FRAMES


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
				if _extras() and kind == "":
					_draw_ground_extras(ch, c, at)
	# (no grid lines here: the GridLayer draws them while a tool is armed)


## Dusk C-ground extras on one ground tile (drawn into the same chunk, from the
## same atlas: no extra draw call): the rock and water seam dither bands
## (W4 / W5), the clumped decor scatter (W8), hollow fog and the volcanic bones.
func _draw_ground_extras(ci: CanvasItem, c: Vector2i, at: Vector2) -> void:
	var rm := rock_mask(c)
	if rm != 0 and rm < _edge_rock.size() and _edge_rock[rm] != null:
		ci.draw_texture(_edge_rock[rm], at)
	var wm := water_mask(c)
	if wm != 0 and wm < _edge_water.size() and _edge_water[wm] != null:
		ci.draw_texture(_edge_water[wm], at)
	var d := decor_at(c)
	if d >= 0 and d < _decor.size():
		ci.draw_texture(_decor[d], at)
	var hl := hollow_at(c)
	if hl >= 0 and hl < _hollow.size():
		ci.draw_texture(_hollow[hl], at)
	var bn := bones_at(c)
	if bn >= 0 and bn < _bones.size():
		ci.draw_texture(_bones[bn], at)


## Draws water layer `w`: each water tile, the still reflections of the trees
## on its shore (P7), its shore overlay and the 1 px stepped foam line (P1).
func draw_water(w: CanvasItem) -> void:
	if model == null or _water.is_empty():
		return
	var tex: Texture2D = _water[_frame]
	for c in w.cells:
		w.draw_texture(tex, Vector2(c.x * TILE, c.y * TILE))
	var fx := _extras() and Look.effects
	# P7: a dim flipped copy of the grown tree standing on the shore tile,
	# drawn down into the water tile next to it (only shore tiles; the list is
	# cached on the layer and rebuilt when the terrain or Look changes)
	if fx:
		if w.refl_rev != Look.revision:
			w.refl = _reflections_of(w.cells)
			w.refl_rev = Look.revision
		for r in w.refl:
			_draw_reflection(w, r[0], str(r[1]))
	for c in w.cells:
		var s: Texture2D = _shore[water_mask(c)]
		if s:
			w.draw_texture(s, Vector2(c.x * TILE, c.y * TILE))
	# P1: the 1 px foam line on the water side of every shore edge, stepping in
	# and out; with Reduce motion on it holds still
	if fx:
		for c in w.cells:
			draw_foam(w, c, _foam_frame)


## P7: tree sprite `art` flipped into water tile `cell`, one pixel a step with
## the foam (still with Reduce motion on), dimmed to the water's dark blue.
func _draw_reflection(w: CanvasItem, cell: Vector2i, art: String) -> void:
	if art == "":
		return
	var rt: Texture2D = Tex.tex(OBJECT_DIR + art)
	if rt == null:
		return
	var shift := 0
	if Look.motion():
		shift = (_foam_frame + cell.x + cell.y) % 2
	w.draw_set_transform(Vector2(cell.x * TILE + shift, cell.y * TILE + TILE), 0.0, Vector2(1, -1))
	w.draw_texture(rt, Vector2.ZERO, COLOR_REFLECTION)
	w.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## P7: the reflections of the water `cells`: [water cell, tree sprite name] for
## every water tile that touches a tile with a grown tree on it (at most one
## per tile, only shore tiles).
func _reflections_of(cells: Array[Vector2i]) -> Array:
	var out: Array = []
	if not _extras() or not Look.effects:
		return out
	var trees = _trees_node()
	if trees == null or not trees.has_method("art_for_tile"):
		return out
	var wet := {}
	for c in cells:
		wet[c] = true
	for c in cells:
		for d in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			if wet.has(c + d):
				continue
			var art: String = trees.art_for_tile(c + d)
			if art != "":
				out.append([c, art])
				break
	return out


func _trees_node():
	var p := get_parent()
	if p == null:
		return null
	return p.get_node_or_null("Trees")


## Water cells where a reflection is drawn now (tests).
func reflection_cells() -> Array:
	var out: Array = []
	if not _extras() or not Look.effects:
		return out
	for w in _water_layers:
		if w.refl_rev != Look.revision:
			w.refl = _reflections_of(w.cells)
			w.refl_rev = Look.revision
		for r in w.refl:
			out.append(r[0])
	return out


## P1: the 1 px foam pixels of water tile `c` on foam step `frame` (0..3), as
## [Vector2i pixel offset in the tile, Color]. Every side of the water tile that
## faces land gets a dashed line of foam one pixel in from the edge, stepping
## one pixel out in patches; the dashes move with `frame`. Empty when the
## ground look or Effects is off (draw_foam draws exactly these).
func foam_pixels(c: Vector2i, frame: int) -> Array:
	var out: Array = []
	if not _extras() or not Look.effects or model == null:
		return out
	var m := _shore_mask(c)
	if m == 0:
		return out
	for bit in [[1, Vector2i(0, 1), Vector2i(1, 0)], [2, Vector2i(-1, 0), Vector2i(0, 1)],
			[4, Vector2i(0, -1), Vector2i(1, 0)], [8, Vector2i(1, 0), Vector2i(0, 1)]]:
		if not (m & int(bit[0])):
			continue
		var inside: Vector2i = bit[1]   # one pixel toward the middle of the tile
		var along: Vector2i = bit[2]    # one pixel along the edge
		for i in 13:                    # 1 px in from each corner
			var k := (i + frame * 3) % 12
			if k >= 10:
				continue                # a gap between two dashes
			var base := Vector2i(7, 7) + along * (i - 6)
			# the edge pixel of the tile, then stepped one pixel out into the water
			var off := _edge_pixel(base, -inside)
			off += inside * (1 if k >= 6 else 0)
			off.x = clampi(off.x, 0, TILE - 1)
			off.y = clampi(off.y, 0, TILE - 1)
			out.append([off, COLOR_FOAM if k < 6 else COLOR_FOAM_STEP])
	return out


## The pixel of the tile edge from `from` walking outwards in direction `dir`
## (1 px past the tile is clamped to the edge pixel).
func _edge_pixel(from: Vector2i, dir: Vector2i) -> Vector2i:
	if dir.x != 0:
		return Vector2i(0 if dir.x < 0 else TILE - 1, clampi(from.y, 0, TILE - 1))
	return Vector2i(clampi(from.x, 0, TILE - 1), 0 if dir.y < 0 else TILE - 1)


func draw_foam(ci: CanvasItem, c: Vector2i, frame: int) -> void:
	var at := Vector2(c.x * TILE, c.y * TILE)
	for p in foam_pixels(c, frame):
		_rect(ci, Rect2(at + Vector2(p[0]), Vector2.ONE), p[1])


## N=1 E=2 S=4 W=8 for each side of `c` that is land (not water): the sides of
## a water tile that have a shore.
func _shore_mask(c: Vector2i) -> int:
	var mask := 0
	var bits := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
	for b in bits:
		if model.terrain_at(c + b[0]) != "water":
			mask |= b[1]
	return mask


## N=1 E=2 S=4 W=8 for each side of ground tile `c` that is rock.
func rock_mask(c: Vector2i) -> int:
	if model == null:
		return 0
	var mask := 0
	var bits := [[Vector2i.UP, 1], [Vector2i.RIGHT, 2], [Vector2i.DOWN, 4], [Vector2i.LEFT, 8]]
	for b in bits:
		if model.terrain_at(c + b[0]) == "rock":
			mask |= b[1]
	return mask


## W8: the hash of the 8 x 8 scatter region `c` is in, with `salt` to pick a
## different draw from the same region (density, theme, hollow, bones).
static func _region_hash(c: Vector2i, salt: int) -> int:
	var r := Vector2i(floori(float(c.x) / float(SCATTER_REGION)), floori(float(c.y) / float(SCATTER_REGION)))
	return absi(hash(Vector3i(r.x, r.y, salt)))


## W8 clumped scatter: the decor sprite index for ground tile `c` (into
## _decor, -1 = none). Each 8 x 8 tile region picks a density (calm 3 in 8,
## sparse 3 in 8, thick 2 in 8) and a theme (0 tufts decor_1/2, 1 stones
## decor_3/4, 2 gloom decor_5/6), so tufts, stones, moss and mushrooms come in
## patches with calm clearings between them: fewer marks than the old one in
## nine, and far from even noise. Deterministic from the tile, nothing saved.
func decor_at(c: Vector2i) -> int:
	if not _extras() or _decor.size() < 6 or model == null:
		return -1
	if model.terrain_at(c) != "":
		return -1
	var rh := _region_hash(c, 1)
	var dens := rh % 8
	var pct := 0
	if dens < 3:
		pct = 0          # calm
	elif dens < 6:
		pct = 6          # sparse
	else:
		pct = 28         # thick
	var h := absi(hash(Vector3i(c.x, c.y, 11)))
	if h % 100 >= pct:
		return -1
	var theme := (rh / 8) % 3
	return theme * 2 + (h / 100) % 2


## Gloom fog lying in hollows: the fog sprite index (into _hollow, -1 = none).
## Only a few regions hold a hollow; the fog is static, drawn with the ground.
func hollow_at(c: Vector2i) -> int:
	if not _extras() or _hollow.is_empty() or model == null:
		return -1
	if model.terrain_at(c) != "":
		return -1
	var rh := _region_hash(c, 2)
	if rh % 8 != 0:
		return -1
	var h := absi(hash(Vector3i(c.x, c.y, 23)))
	if h % 100 >= 22:
		return -1
	return (h / 100) % _hollow.size()


## Bones half buried in the ash lands (volcanic only: _bones is empty on every
## other biome): the sprite index (into _bones, -1 = none), in a few clumps.
func bones_at(c: Vector2i) -> int:
	if not _extras() or _bones.is_empty() or model == null:
		return -1
	if model.terrain_at(c) != "":
		return -1
	var rh := _region_hash(c, 3)
	if rh % 12 != 0:
		return -1
	var h := absi(hash(Vector3i(c.x, c.y, 31)))
	if h % 100 >= 18:
		return -1
	return (h / 100) % _bones.size()
