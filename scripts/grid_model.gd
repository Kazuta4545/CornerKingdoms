class_name GridModel
extends RefCounted
## Pure grid data: which tiles are occupied and by which building.
## No drawing, no input. The view and (later) the economy only talk to this.

signal building_placed(building_id: int)
signal building_removed(building_id: int, info: Dictionary)
## A tile's terrain changed after it was set (e.g. a map object broke).
signal terrain_changed(cell: Vector2i)

const NO_BUILDING := 0

var width: int
var height: int

var _cells: Dictionary = {}      # Vector2i -> building id
var _buildings: Dictionary = {}  # building id -> {"type": String, "origin": Vector2i, "size": Vector2i}
var _next_id: int = 1
## Map features: Vector2i -> "water", "cave", "rock" or "object". Nothing can be built on
## them and nobody walks through them (see walkers.gd / army.gd).
var _terrain: Dictionary = {}


func _init(w: int = 16, h: int = 16) -> void:
	width = w
	height = h


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


func is_free(cell: Vector2i) -> bool:
	return in_bounds(cell) and not _cells.has(cell) and not _terrain.has(cell)


## Marks a map feature ("water", "cave", "rock", "object"); "" clears it.
## Emits terrain_changed when the tile really changes.
func set_terrain(cell: Vector2i, kind: String) -> void:
	if kind == terrain_at(cell) or (kind != "" and not in_bounds(cell)):
		return
	if kind == "":
		_terrain.erase(cell)
	else:
		_terrain[cell] = kind
	terrain_changed.emit(cell)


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


func clear() -> void:
	for id in _buildings.keys():
		var info: Dictionary = _buildings[id]
		_buildings.erase(id)
		building_removed.emit(id, info)
	_cells.clear()
