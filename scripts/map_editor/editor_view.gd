class_name EditorView
extends Node2D
## The map editor's canvas (stage 2) and its painting input (stage 3). Reads one
## MapDoc and draws it: a GridModel of MapDoc.W x MapDoc.H filled from the doc
## exactly as the game fills its own (obstacles "rock" first, then lakes
## "water": scripts/town.gd load_map, so a tile in both is rock), a TerrainView
## drawing that grid in the map's biome (the game's own tile art), markers for
## the caves, the objects and the Keep's 3 x 3, a grid at 2x and up, the hover
## tile and the drag's preview rect.
##
## Stage 3 never edits the document here: a left-drag and a left-click only say
## what was asked for (`paint_requested` / `place_requested`) and the editor app
## does it through MapDoc, then calls refresh().
##
## The camera is this node's transform: `origin` is the world point at the
## window's top-left, `zoom` is 1x-3x, and both are clamped so the window always
## stays over the map.

const TILE := 16
const MIN_ZOOM := 1.0
const MAX_ZOOM := 3.0
## One tile per arrow key press (world px).
const PAN_STEP := 16.0

## Palette colours (tools/make_sprites.py PALETTE): no new art.
const COLOR_OUTLINE := DuskColours.OUTLINE   ## outline
const COLOR_CAVE := DuskColours.GREY1      ## grey1
const COLOR_OBJECT := DuskColours.BROWN3    ## brown3
const COLOR_KEEP := DuskColours.WHITE      ## white
const COLOR_GRID := Color(0, 0, 0, 0.25)
## Behind a cave's id, so the label reads on snow, sand or grass.
const COLOR_LABEL_BG := Color(DuskColours.OUTLINE, 0.85)
## The drag's preview: green4 for a plain paint, gold2 when the rect covers a
## cave, an object or the Keep (still painted: the problems list says so).
const COLOR_PAINT_OK := DuskColours.GREEN4  ## green4
const COLOR_PAINT_WARN := DuskColours.GOLD2 ## gold2
## The inspector's picks: the selected cave / object (gold2, which reads on the
## grass where green4 does not) and the tile of the problem that was clicked
## (white, the Keep's own outline colour).
const COLOR_SELECT := DuskColours.GOLD2    ## gold2
const COLOR_MARK := DuskColours.WHITE      ## white

const TerrainScript := preload("res://scripts/terrain_view.gd")

## A left-drag asked for a rect of water, rock or an erase.
signal paint_requested(tool_id: String, rect: Rect2i)
## A left-click asked for a cave, an object or the start on one tile.
signal place_requested(tool_id: String, tile: Vector2i)


## A layer over the terrain that draws one part of the view (markers, grid,
## the hover mark or the drag preview) and is redrawn when its part changes.
class Overlay:
	extends Node2D
	var view: Node2D
	var kind := ""
	## How many times this layer was drawn (tests: "the markers moved").
	var redraws := 0

	func _draw() -> void:
		redraws += 1
		if view == null:
			return
		match kind:
			"markers":
				view.draw_markers(self)
			"grid":
				view.draw_grid(self)
			"hover":
				view.draw_hover(self)
			"preview":
				view.draw_preview(self)


## The document being drawn (owned by the editor app; never written here).
var doc: MapDoc
## The canvas grid, rebuilt from the doc on every open / new.
var model: GridModel
var terrain: Node2D                ## terrain_view.gd, the game's own art
var markers: Node2D                ## caves, objects, the Keep footprint
var grid: Node2D                   ## the tile grid, shown at 2x and up
var hover_mark: Node2D             ## the tile under the mouse
var preview: Node2D                ## the drag's rect while the button is down

## The editing tool the app chose: "water", "rock", "erase" (drag a rect) or
## "cave", "object", "start" (place on one click). The view only previews and
## reports; the app edits.
var tool := "water"
## The object type the Object tool drops (rock / crate / barrel / door).
var object_type := "rock"
## The drag in progress: its rect (clipped to the map) and whether it would
## cover a cave, an object or the Keep (a warning colour, still allowed).
var drag_rect := Rect2i()
var drag_valid := true
var dragging := false

## World point at the window's top-left.
var origin := Vector2.ZERO
var zoom := 1.0
## The window size the app laid the canvas out for (stage 6). Zero means "the
## real viewport", which is what the headless suite's 256 x 256 window uses.
var view_size := Vector2.ZERO
## The tile under the mouse; (-1, -1) when the mouse is off the map.
var hover_tile := Vector2i(-1, -1)
## Window pixels the app's own panels take on each side (the palette on the left,
## the inspector on the right): the camera keeps the map between them. 0 in a
## window with no room for them (the headless suite's 256 x 256).
var inset_left := 0.0
var inset_right := 0.0
## What the inspector has picked: a cave's id, an object's tile, and the tile of
## a problem that was clicked. Drawn, never edited here.
var selected_cave_id := ""
var selected_object_tile := Vector2i(-1, -1)
var mark_tile := Vector2i(-1, -1)

## The middle button is held: motion drags the map.
var _dragging := false
## The left button is held: motion grows the painted rect.
var _painting := false
## The tile the left button went down on.
var _paint_from := Vector2i.ZERO
## Window point of the last mouse event (a drag moves by the difference).
var _last_mouse := Vector2.ZERO


func _ready() -> void:
	markers = _overlay("markers")
	preview = _overlay("preview")
	grid = _overlay("grid")
	hover_mark = _overlay("hover")
	grid.visible = false
	_apply()


func _overlay(kind: String) -> Node2D:
	var o := Overlay.new()
	o.name = kind.capitalize()
	o.view = self
	o.kind = kind
	add_child(o)
	return o


## Draw `d` (open, new, later an undo). Rebuilds the grid from the doc.
func set_doc(d: MapDoc) -> void:
	doc = d
	_rebuild()
	set_origin(centre_on_start())


## The map's start tile in the middle of the canvas.
func centre_on_start() -> Vector2:
	if doc == null:
		return Vector2.ZERO
	var c := Vector2(doc.start_tile()) * TILE + Vector2(TILE, TILE) / 2.0
	return c - _view_centre() / zoom


## Put tile `t` in the middle of the canvas (the inspector's problems and
## objects lists): the zoom is unchanged and the camera clamps as always.
func centre_on_tile(t: Vector2i) -> void:
	var c := Vector2(t) * TILE + Vector2(TILE, TILE) / 2.0
	set_origin(c - _view_centre() / zoom)


## What the inspector picks; the markers layer draws it.
func refresh_selection() -> void:
	if markers != null:
		markers.queue_redraw()


# --- the camera --------------------------------------------------------------

func _canvas() -> Vector2:
	return _window() - Vector2(inset_left + inset_right, 0.0)


## The window the canvas is drawn in: the app's laid-out size when it has one
## (stage 6), else the real viewport.
func _window() -> Vector2:
	if view_size != Vector2.ZERO:
		return view_size
	return get_viewport_rect().size


## The canvas' size in window pixels — what is left between the palette and the
## inspector (the suites and the minimap read it).
func canvas_size() -> Vector2:
	return _canvas()


## The middle of the canvas in window pixels (between the palette and the panel).
func _view_centre() -> Vector2:
	return Vector2(inset_left, 0.0) + _canvas() / 2.0


## The map's size on screen at the current zoom.
func map_px() -> Vector2:
	return Vector2(MapDoc.W * TILE, MapDoc.H * TILE) * zoom


## Show the map from world point `p` (clamped: the window never leaves the map;
## a map smaller than the window sits in its middle).
func set_origin(p: Vector2) -> void:
	var canvas := _canvas()
	var span := map_px()
	origin = Vector2(_clamp_axis(p.x, canvas.x, span.x, inset_left),
		_clamp_axis(p.y, canvas.y, span.y, 0.0))
	_apply()


func _clamp_axis(v: float, canvas: float, span: float, inset := 0.0) -> float:
	# `origin` is the world point at the window's top-left, so screen(world) =
	# world - origin: the map's left edge sits at -origin and its right edge at
	# span - origin. Keep both inside the canvas, which starts at `inset`.
	if span <= canvas:
		return (span - canvas) / 2.0 - inset
	return clampf(v, -inset, span - canvas - inset)


## 1x, 2x or 3x, keeping the middle of the window on the same world point.
func set_zoom(z: float) -> void:
	var want := clampf(z, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(want, zoom):
		_apply()
		return
	var middle := origin + _view_centre() / zoom
	zoom = want
	set_origin(middle - _view_centre() / zoom)


func _apply() -> void:
	position = -origin * zoom
	scale = Vector2(zoom, zoom)
	if grid != null:
		grid.visible = zoom >= 2.0
	if hover_mark != null:
		hover_mark.queue_redraw()


## The tile at window point `p`; (-1, -1) off the map.
func screen_to_tile(p: Vector2) -> Vector2i:
	var world := origin + p / zoom
	var t := Vector2i(floori(world.x / TILE), floori(world.y / TILE))
	if t.x < 0 or t.y < 0 or t.x >= MapDoc.W or t.y >= MapDoc.H:
		return Vector2i(-1, -1)
	return t


## The tile at window point `p` even when it is off the map (a drag can leave
## it; the document clips the rect).
func tile_unclamped(p: Vector2) -> Vector2i:
	var world := origin + p / zoom
	return Vector2i(floori(world.x / TILE), floori(world.y / TILE))


func set_hover(t: Vector2i) -> void:
	if t == hover_tile:
		return
	hover_tile = t
	if hover_mark != null:
		hover_mark.queue_redraw()


# --- input -------------------------------------------------------------------

## 1 / 2 / 3 = zoom, - / = step it, arrows pan a tile at a time, the middle
## button drags the map, motion moves the hover tile. The left button paints
## (stage 3): water / rock / erase drag a rect, cave / object / start place on
## the press. Nothing here writes the document: it emits and the app edits.
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var step: Vector2 = e.position - _last_mouse
		_last_mouse = e.position
		if _dragging:
			set_origin(origin - step / zoom)   # the map follows the hand
		set_hover(screen_to_tile(e.position))
		if _painting:
			_set_drag(_paint_from, tile_unclamped(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = e.pressed
		_last_mouse = e.position
		get_viewport().set_input_as_handled()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_on_left(e)
	elif e is InputEventKey and e.pressed and not e.echo:
		match e.keycode:
			KEY_1, KEY_KP_1:
				set_zoom(1.0)
			KEY_2, KEY_KP_2:
				set_zoom(2.0)
			KEY_3, KEY_KP_3:
				set_zoom(3.0)
			KEY_MINUS, KEY_KP_SUBTRACT:
				set_zoom(zoom - 1.0)
			KEY_EQUAL, KEY_KP_ADD:
				set_zoom(zoom + 1.0)
			KEY_LEFT:
				set_origin(origin + Vector2(-PAN_STEP, 0))
			KEY_RIGHT:
				set_origin(origin + Vector2(PAN_STEP, 0))
			KEY_UP:
				set_origin(origin + Vector2(0, -PAN_STEP))
			KEY_DOWN:
				set_origin(origin + Vector2(0, PAN_STEP))


## A left press on a water / rock / erase tool starts a rect (the press tile must
## be on the map); with cave / object / start it asks for a placement at once.
## The release reports the rect between the press and the release tile, which the
## document clips, so a drag that leaves the map is cut, never refused.
func _on_left(e: InputEventMouseButton) -> void:
	var t := screen_to_tile(e.position)
	if e.pressed:
		_last_mouse = e.position
		if t.x < 0:
			return
		if tool == "cave" or tool == "object" or tool == "start" or tool == "torch":
			place_requested.emit(tool, t)
			return
		_painting = true
		_paint_from = t
		_set_drag(t, t)
		return
	if not _painting:
		return
	var rect := _rect_between(_paint_from, tile_unclamped(e.position))
	cancel_drag()
	paint_requested.emit(tool, rect)


## The tiles between two corners, either way round; unbounded, MapDoc clips it.
static func _rect_between(a: Vector2i, b: Vector2i) -> Rect2i:
	var lo := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var hi := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(lo, hi - lo + Vector2i.ONE)


func _set_drag(a: Vector2i, b: Vector2i) -> void:
	dragging = true
	drag_rect = MapDoc.clip(_rect_between(a, b))
	drag_valid = not _drag_covers_something(drag_rect)
	if preview != null:
		preview.queue_redraw()


## Drop the rect in progress (a release, or the app changing tool).
func cancel_drag() -> void:
	_painting = false
	dragging = false
	drag_rect = Rect2i()
	drag_valid = true
	if preview != null:
		preview.queue_redraw()


## Would painting `r` cover a cave, an object or the Keep's 3 x 3? Allowed, but
## the preview warns and the problems list then says what it broke.
func _drag_covers_something(r: Rect2i) -> bool:
	if doc == null:
		return false
	for c in doc.caves():
		var ct: Array = c.get("tile", [])
		if ct.size() >= 2 and _rect_has(r, Vector2i(int(ct[0]), int(ct[1]))):
			return true
	for o in doc.objects():
		var ot: Array = o.get("tile", [])
		if ot.size() >= 2 and _rect_has(r, Vector2i(int(ot[0]), int(ot[1]))):
			return true
	for cell in MapDoc.footprint(doc.start_tile(), MapDoc.KEEP_SIDE):
		if _rect_has(r, cell):
			return true
	return false


static func _rect_has(r: Rect2i, t: Vector2i) -> bool:
	return t.x >= r.position.x and t.y >= r.position.y \
		and t.x < r.position.x + r.size.x and t.y < r.position.y + r.size.y


# --- the grid from the doc ---------------------------------------------------

func _rebuild() -> void:
	if terrain != null:
		remove_child(terrain)
		terrain.queue_free()
		terrain = null
	model = GridModel.new(MapDoc.W, MapDoc.H)
	var water: Array = []
	var rock: Array = []
	if doc != null:
		for y in MapDoc.H:
			for x in MapDoc.W:
				var t := Vector2i(x, y)
				# Obstacles first: the game's load_map writes the lakes and then
				# the rock, so a tile in both ends up rock.
				if doc.is_obstacle(t):
					rock.append(t)
				elif doc.is_water(t):
					water.append(t)
	if not water.is_empty():
		model.set_terrain_many(water, "water")
	if not rock.is_empty():
		model.set_terrain_many(rock, "rock")
	terrain = TerrainScript.new()
	terrain.name = "Terrain"
	add_child(terrain)
	move_child(terrain, 0)
	# The biome's sprite folder ("" = meadow's grass tiles), as the game passes it.
	terrain.setup(model, "" if doc == null else
		str(MapCatalog.biome(doc.biome()).get("ground", "")))
	terrain.animate = false     # a still canvas: the water's first frame
	if markers != null:
		markers.queue_redraw()


## After an edit, an undo or a redo: set only the tiles whose terrain differs
## from the doc (one batched call per kind, so the TerrainView redraws the chunks
## it must and stays the same node), then draw the markers again. The camera does
## not move: painting a far tile must not throw the view around.
func refresh() -> void:
	if doc == null:
		return
	if model == null:
		_rebuild()
		return
	var to_water: Array = []
	var to_rock: Array = []
	var to_land: Array = []
	for y in MapDoc.H:
		for x in MapDoc.W:
			var t := Vector2i(x, y)
			var want := ""
			if doc.is_obstacle(t):          # rock wins, as the game's load does
				want = "rock"
			elif doc.is_water(t):
				want = "water"
			if model.terrain_at(t) == want:
				continue
			if want == "rock":
				to_rock.append(t)
			elif want == "water":
				to_water.append(t)
			else:
				to_land.append(t)
	if not to_land.is_empty():
		model.set_terrain_many(to_land, "")
	if not to_water.is_empty():
		model.set_terrain_many(to_water, "water")
	if not to_rock.is_empty():
		model.set_terrain_many(to_rock, "rock")
	if markers != null:
		markers.queue_redraw()


## Redraw the ground in the document's biome without touching the camera (the
## inspector's biome option, and an undo of it). `set_doc` re-centres; this does
## not.
func refresh_art() -> void:
	if doc == null or model == null:
		_rebuild()
		return
	if terrain != null:
		remove_child(terrain)
		terrain.queue_free()
		terrain = null
	terrain = TerrainScript.new()
	terrain.name = "Terrain"
	add_child(terrain)
	move_child(terrain, 0)
	terrain.setup(model, str(MapCatalog.biome(doc.biome()).get("ground", "")))
	terrain.animate = false
	_apply()


# --- drawing ----------------------------------------------------------------

## Caves (a 2 x 2 dark box with its id), objects, the Keep's 3 x 3 and the map's
## border.
func draw_markers(ci: CanvasItem) -> void:
	if doc == null:
		return
	var font := ThemeDB.fallback_font
	for c in doc.caves():
		var tl: Array = c.get("tile", [0, 0])
		if tl.size() < 2:
			continue
		var r := Rect2(Vector2(int(tl[0]), int(tl[1])) * TILE, Vector2(TILE * 2, TILE * 2))
		ci.draw_rect(r, COLOR_CAVE)
		ci.draw_rect(r, COLOR_OUTLINE, false, 1.0)
		if str(c.get("id", "")) == selected_cave_id and selected_cave_id != "":
			ci.draw_rect(r.grow(1.0), COLOR_SELECT, false, 2.0)
		if font != null:
			var label := str(c.get("id", ""))
			var at := r.position + Vector2(1, -3)
			var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x
			ci.draw_rect(Rect2(at + Vector2(-1, -9), Vector2(w + 2, 10)), COLOR_LABEL_BG)
			ci.draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, COLOR_KEEP)
	for o in doc.objects():
		var tl: Array = o.get("tile", [0, 0])
		if tl.size() < 2:
			continue
		var at := Vector2(int(tl[0]), int(tl[1])) * TILE
		ci.draw_rect(Rect2(at + Vector2(4, 4), Vector2(8, 8)), COLOR_OBJECT)
		ci.draw_rect(Rect2(at + Vector2(4, 4), Vector2(8, 8)), COLOR_OUTLINE, false, 1.0)
		if selected_object_tile.x >= 0 and Vector2i(int(tl[0]), int(tl[1])) == selected_object_tile:
			ci.draw_rect(Rect2(at, Vector2(TILE, TILE)).grow(-1.0), COLOR_SELECT, false, 2.0)
	# Dusk C-torches: the hand-placed torches of the map ("torches").
	for p in doc.torches():
		var at := Vector2(p) * TILE
		ci.draw_rect(Rect2(at + Vector2(7, 5), Vector2(2, 9)), Color("37252c"))     # brown1 post
		ci.draw_rect(Rect2(at + Vector2(6, 3), Vector2(4, 3)), Color("e49e2d"))     # ember3 flame
		ci.draw_rect(Rect2(at + Vector2(7, 1), Vector2(2, 2)), Color("c66c00"))     # ember2 tip
	var s := doc.start_tile()
	ci.draw_rect(Rect2(Vector2(s - Vector2i.ONE) * TILE, Vector2(TILE * MapDoc.KEEP_SIDE,
		TILE * MapDoc.KEEP_SIDE)), COLOR_KEEP, false, 1.0)
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(MapDoc.W * TILE, MapDoc.H * TILE)),
		COLOR_OUTLINE, false, 1.0)
	if mark_tile.x >= 0 and mark_tile.y >= 0:
		ci.draw_rect(Rect2(Vector2(mark_tile) * TILE, Vector2(TILE, TILE)).grow(1.0),
			COLOR_MARK, false, 2.0)


## A line on every tile edge inside the map (2x and up only).
func draw_grid(ci: CanvasItem) -> void:
	for x in range(1, MapDoc.W):
		ci.draw_line(Vector2(x * TILE, 0), Vector2(x * TILE, MapDoc.H * TILE), COLOR_GRID)
	for y in range(1, MapDoc.H):
		ci.draw_line(Vector2(0, y * TILE), Vector2(MapDoc.W * TILE, y * TILE), COLOR_GRID)


func draw_hover(ci: CanvasItem) -> void:
	if hover_tile.x < 0 or hover_tile.y < 0:
		return
	var r := Rect2(Vector2(hover_tile) * TILE, Vector2(TILE, TILE))
	ci.draw_rect(r, COLOR_OUTLINE, false, 1.0)
	ci.draw_rect(r.grow(-1), COLOR_KEEP, false, 1.0)


## The rect a left-drag would paint (stage 3): a translucent fill and an edge,
## green for a plain paint and gold when it covers a cave, an object or the Keep.
func draw_preview(ci: CanvasItem) -> void:
	if not dragging or drag_rect.size.x <= 0 or drag_rect.size.y <= 0:
		return
	var r := Rect2(Vector2(drag_rect.position) * TILE, Vector2(drag_rect.size) * TILE)
	var c := COLOR_PAINT_OK if drag_valid else COLOR_PAINT_WARN
	ci.draw_rect(r, Color(c, 0.35))
	ci.draw_rect(r.grow(-0.5), c, false, 1.0)

