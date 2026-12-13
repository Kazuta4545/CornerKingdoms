class_name EditorView
extends Node2D
## The map editor's canvas (stage 2). Reads one MapDoc and draws it: a
## GridModel of MapDoc.W x MapDoc.H filled from the doc exactly as the game
## fills its own (lakes "water", obstacles "rock", scripts/town.gd load_map), a
## TerrainView drawing that grid in the map's biome (the game's own tile art),
## markers for the caves, the objects and the Keep's 3 x 3, a grid at 2x and up,
## and the hover tile. Input here never edits anything: MapDoc is the one
## writer (painting is stage 3).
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
const COLOR_OUTLINE := Color("1a1420")   ## outline
const COLOR_CAVE := Color("595b68")      ## grey1
const COLOR_OBJECT := Color("a5703c")    ## brown3
const COLOR_KEEP := Color("f4efe2")      ## white
const COLOR_GRID := Color(0, 0, 0, 0.25)
## Behind a cave's id, so the label reads on snow, sand or grass.
const COLOR_LABEL_BG := Color(0.102, 0.078, 0.125, 0.85)

const TerrainScript := preload("res://scripts/terrain_view.gd")


## A layer over the terrain that draws one part of the view (markers, grid or
## the hover mark) and is redrawn when its part changes.
class Overlay:
	extends Node2D
	var view: Node2D
	var kind := ""

	func _draw() -> void:
		if view == null:
			return
		match kind:
			"markers":
				view.draw_markers(self)
			"grid":
				view.draw_grid(self)
			"hover":
				view.draw_hover(self)


## The document being drawn (owned by the editor app; never written here).
var doc: MapDoc
## The canvas grid, rebuilt from the doc on every open / new.
var model: GridModel
var terrain: Node2D                ## terrain_view.gd, the game's own art
var markers: Node2D                ## caves, objects, the Keep footprint
var grid: Node2D                   ## the tile grid, shown at 2x and up
var hover_mark: Node2D             ## the tile under the mouse

## World point at the window's top-left.
var origin := Vector2.ZERO
var zoom := 1.0
## The tile under the mouse; (-1, -1) when the mouse is off the map.
var hover_tile := Vector2i(-1, -1)

## The middle button is held: motion drags the map.
var _dragging := false
## Window point of the last mouse event (a drag moves by the difference).
var _last_mouse := Vector2.ZERO


func _ready() -> void:
	markers = _overlay("markers")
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


## The map's start tile in the middle of the window.
func centre_on_start() -> Vector2:
	if doc == null:
		return Vector2.ZERO
	return Vector2(doc.start_tile()) * TILE + Vector2(TILE, TILE) / 2.0 - _canvas() / (2.0 * zoom)


# --- the camera --------------------------------------------------------------

func _canvas() -> Vector2:
	return get_viewport_rect().size


## The map's size on screen at the current zoom.
func map_px() -> Vector2:
	return Vector2(MapDoc.W * TILE, MapDoc.H * TILE) * zoom


## Show the map from world point `p` (clamped: the window never leaves the map;
## a map smaller than the window sits in its middle).
func set_origin(p: Vector2) -> void:
	var canvas := _canvas()
	var span := map_px()
	origin = Vector2(_clamp_axis(p.x, canvas.x, span.x), _clamp_axis(p.y, canvas.y, span.y))
	_apply()


func _clamp_axis(v: float, canvas: float, span: float) -> float:
	if span <= canvas:
		return (span - canvas) / 2.0
	return clampf(v, 0.0, span - canvas)


## 1x, 2x or 3x, keeping the middle of the window on the same world point.
func set_zoom(z: float) -> void:
	var want := clampf(z, MIN_ZOOM, MAX_ZOOM)
	if is_equal_approx(want, zoom):
		_apply()
		return
	var middle := origin + _canvas() / (2.0 * zoom)
	zoom = want
	set_origin(middle - _canvas() / (2.0 * zoom))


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


func set_hover(t: Vector2i) -> void:
	if t == hover_tile:
		return
	hover_tile = t
	if hover_mark != null:
		hover_mark.queue_redraw()


# --- input -------------------------------------------------------------------

## Keys and the mouse only move the camera and the hover mark (painting is
## stage 3): 1 / 2 / 3 = zoom, - / = step it, arrows pan a tile at a time, the
## middle button drags the map, motion moves the hover tile.
func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var step: Vector2 = e.position - _last_mouse
		_last_mouse = e.position
		if _dragging:
			set_origin(origin - step / zoom)   # the map follows the hand
		set_hover(screen_to_tile(e.position))
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_MIDDLE:
		_dragging = e.pressed
		_last_mouse = e.position
		get_viewport().set_input_as_handled()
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
				if doc.is_water(t):
					water.append(t)
				elif doc.is_obstacle(t):
					rock.append(t)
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
	var s := doc.start_tile()
	ci.draw_rect(Rect2(Vector2(s - Vector2i.ONE) * TILE, Vector2(TILE * MapDoc.KEEP_SIDE,
		TILE * MapDoc.KEEP_SIDE)), COLOR_KEEP, false, 1.0)
	ci.draw_rect(Rect2(Vector2.ZERO, Vector2(MapDoc.W * TILE, MapDoc.H * TILE)),
		COLOR_OUTLINE, false, 1.0)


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
