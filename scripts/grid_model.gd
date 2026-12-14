class_name GridModel
extends RefCounted
## Pure grid data: which tiles are occupied and by which building.
## No drawing, no input. The view and (later) the economy only talk to this.
## The land is the rectangle `bounds` (origin + width x height). It starts at
## (0, 0); map growth (map_growth.gd) makes it bigger on any side, and tiles
## never move: land added on the left or top has negative tile numbers.

signal building_placed(building_id: int)
signal building_removed(building_id: int, info: Dictionary)
## A tile's terrain changed after it was set (e.g. a map object broke).
signal terrain_changed(cell: Vector2i)
## Many tiles changed at once (set_terrain_many: a batch of trees on a load or a
## growth). Listeners of terrain_changed listen to this too and update once.
signal terrain_changed_many(cells: Array)
## The land grew (map growth): every grid rebuilds once (see grow_to()).
signal bounds_changed(old: Rect2i, new: Rect2i)

const NO_BUILDING := 0
## A tile no map ever reaches: "no tile" for hover, search results etc.
## ((-1, -1) is a real tile once the land grew left and up.)
const NO_TILE := Vector2i(-1000000, -1000000)

var width: int
var height: int
## Top-left tile of the land: (0, 0) until the map grows left / up.
var origin := Vector2i.ZERO
## The land: Rect2i(origin, width x height).
var bounds: Rect2i:
	get:
		return Rect2i(origin, Vector2i(width, height))

var _cells: Dictionary = {}      # Vector2i -> building id
var _buildings: Dictionary = {}  # building id -> {"type": String, "origin": Vector2i, "size": Vector2i}
## Goes up by one each time a building is placed or removed, before the signal
## (caches such as economy.is_active compare it, whatever order listeners run in).
var buildings_revision := 0
var _next_id: int = 1
## Map features: Vector2i -> "water", "cave", "rock" or "object". Nothing can be built on
## them and nobody walks through them (see walkers.gd / army.gd).
var _terrain: Dictionary = {}
## Goes up by one each time a tile's map feature changes (quiet ones too), like
## buildings_revision: caches of "where can a unit walk" compare it.
var terrain_revision := 0


func _init(w: int = 16, h: int = 16) -> void:
	width = w
	height = h


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= origin.x and cell.y >= origin.y and cell.x < origin.x + width and cell.y < origin.y + height


## Map growth, part 1: the land becomes `r` (it must hold the old land).
## Nothing is announced yet, so the caller can add the new land's terrain
## quietly (set_terrain(..., true)); then finish_growth(old) tells every grid
## once. Returns the old land.
func grow_to(r: Rect2i) -> Rect2i:
	var old := bounds
	if not r.encloses(old):
		push_error("grid: grow_to(%s) does not hold the land %s" % [r, old])
		return old
	origin = r.position
	width = r.size.x
	height = r.size.y
	return old


## Map growth, part 2: emits bounds_changed (army, walkers, territory, terrain,
## minimap and camera rebuild once).
func finish_growth(old: Rect2i) -> void:
	if old != bounds:
		bounds_changed.emit(old, bounds)


func is_free(cell: Vector2i) -> bool:
	return in_bounds(cell) and not _cells.has(cell) and not _terrain.has(cell)


## Marks a map feature ("water", "cave", "rock", "object"); "" clears it.
## Emits terrain_changed when the tile really changes (`quiet`: not, while a
## growth step is put down; finish_growth() then tells everyone at once).
func set_terrain(cell: Vector2i, kind: String, quiet := false) -> void:
	if kind == terrain_at(cell) or (kind != "" and not in_bounds(cell)):
		return
	if kind == "":
		_terrain.erase(cell)
	else:
		_terrain[cell] = kind
	terrain_revision += 1
	if not quiet:
		terrain_changed.emit(cell)


## set_terrain() for every tile in `cells`, then ONE terrain_changed_many with
## the tiles that really changed (tree performance: 600 trees used to fire 600
## signals, each refilling terrain chunks and re-planning every walker).
func set_terrain_many(cells: Array, kind: String) -> void:
	var changed: Array = []
	for cell in cells:
		if kind == terrain_at(cell) or (kind != "" and not in_bounds(cell)):
			continue
		if kind == "":
			_terrain.erase(cell)
		else:
			_terrain[cell] = kind
		terrain_revision += 1
		changed.append(cell)
	if not changed.is_empty():
		terrain_changed_many.emit(changed)


func terrain_at(cell: Vector2i) -> String:
	return _terrain.get(cell, "")


## All tiles a building of `size` would cover with its top-left at `origin`.
func footprint(origin: Vector2i, size: Vector2i) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in size.y:
		for x in size.x:
			cells.append(origin + Vector2i(x, y))
	return cells


func can_place(origin: Vector2i, size: Vector2i) -> bool:
	if size.x < 1 or size.y < 1:
		return false
	for cell in footprint(origin, size):
		if not is_free(cell):
			return false
	return true


## Places a building. Returns its new id, or NO_BUILDING if the tiles are not free.
func place(type_id: String, origin: Vector2i, size: Vector2i) -> int:
	if not can_place(origin, size):
		return NO_BUILDING
	var id := _next_id
	_next_id += 1
	_buildings[id] = {"type": type_id, "origin": origin, "size": size}
	for cell in footprint(origin, size):
		_cells[cell] = id
	buildings_revision += 1
	building_placed.emit(id)
	return id


## Id the next placed building gets.
func next_id() -> int:
	return _next_id


## Loading a save: place a building with the id it had (so Barracks queues
## still match). The next new id stays above every id used.
func place_with_id(id: int, type_id: String, origin: Vector2i, size: Vector2i) -> int:
	var keep := _next_id
	_next_id = id
	var got := place(type_id, origin, size)
	_next_id = maxi(keep, id + 1)
	return got


func set_next_id(n: int) -> void:
	_next_id = maxi(_next_id, n)


## Removes whichever building covers `cell`. Returns true if one was removed.
## `extra` is merged into the info sent with building_removed (a building
## destroyed by raiders sends {"destroyed": true}).
func remove_at(cell: Vector2i, extra := {}) -> bool:
	var id := building_at(cell)
	if id == NO_BUILDING:
		return false
	var info: Dictionary = _buildings[id]
	for c in footprint(info.origin, info.size):
		_cells.erase(c)
	_buildings.erase(id)
	buildings_revision += 1
	var sent: Dictionary = info.duplicate()
	if not extra.is_empty():
		sent.merge(extra, true)
	building_removed.emit(id, sent)
	return true


func building_at(cell: Vector2i) -> int:
	return _cells.get(cell, NO_BUILDING)


func get_building(id: int) -> Dictionary:
	return _buildings.get(id, {}).duplicate()


## Copy of all buildings: id -> {"type", "origin", "size"}.
func get_all_buildings() -> Dictionary:
	return _buildings.duplicate(true)


## The live building table (same layout as get_all_buildings), WITHOUT a copy,
## for code that only reads it every frame (economy, territory, drawing).
## Never change it, and never add or remove buildings while looping over it.
func buildings_view() -> Dictionary:
	return _buildings


func count_by_type(type_id: String) -> int:
	var n := 0
	for info in _buildings.values():
		if info.type == type_id:
			n += 1
	return n


func occupied_count() -> int:
	return _cells.size()
