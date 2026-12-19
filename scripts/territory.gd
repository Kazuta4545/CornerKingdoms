class_name Territory
extends RefCounted
## Keep + influence rules. Economy.check_place asks this before anything else
## (when main.gd hands it one), so the rules live in one place:
##   - the building marked "keep": true in data/buildings.json comes first,
##     there is only one, and it must sit far enough from every cave
##   - every other building must be FULLY inside the influence area
## Influence = union of discs, one per building with an "influence" radius
## (tiles) in the data: a tile is inside when the distance from its centre to
## the building's centre is <= that radius. Keep 8, House 4, Manor 6 now.
## Village mode (Villages chat) fills `default_radius` from data/village.json:
## every building with HP and no "influence" key then gets a radius by its
## size (1x1: 2, 2x2: 3). Empty (every old test and sim) = the old rule.
## `foreign` = land of neutral camps (camps.gd): nothing may be built on it
## and the Keep's ring must stay clear of it. Empty = the old rule.

var model: GridModel
var catalog: BuildingCatalog
## Caves: [{"center": Vector2 (tiles), "leash": float (tiles)}]. A Keep must be
## at least keep radius + leash + keep_clearance tiles from each cave centre,
## so caves always start outside the first ring.
var caves: Array = []
var keep_clearance := 2.0
## Extra radius added to every source (tests only: lets grid-input tests use
## the whole map, like they give themselves 99999 Wood).
var bonus := 0.0
## Wide Banners tech: tiles added to every influence radius (research.gd).
var radius_bonus := 0.0
## Village mode: tiles added by the impressiveness level (impress.gd).
var impress_bonus := 0.0
## Village mode: building size (largest side, as a string "1", "2"...) ->
## influence radius for buildings with HP and no "influence" key.
var default_radius: Dictionary = {}
## Village mode: [{"center": Vector2 (tiles), "radius": float}] camp land.
var foreign: Array = []

var _cells: Dictionary = {}   ## Vector2i -> true, cached
var _dirty := true
## Dusk C-life ("The town is the refuge"): building id -> true when its centre
## is inside the influence of the OTHER buildings (it stands inside the town's
## walls, not only inside its own ring). Cached until a building changes.
var _inside_others: Dictionary = {}
var _others_cached := false


func _init(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	model.building_placed.connect(_on_change)
	model.building_removed.connect(_on_removed)
	model.bounds_changed.connect(_on_grown)   # (a method, not a lambda: no reference cycle)


func _on_grown(_old: Rect2i, _new: Rect2i) -> void:
	_dirty = true   # map growth: rings reach the new land
	_others_cached = false


func _on_change(_id: int) -> void:
	_dirty = true
	_others_cached = false


func _on_removed(_id: int, _info: Dictionary) -> void:
	_dirty = true
	_others_cached = false


func set_radius_bonus(tiles: float) -> void:
	radius_bonus = tiles
	_dirty = true
	_others_cached = false


func set_impress_bonus(tiles: float) -> void:
	if impress_bonus != tiles:
		impress_bonus = tiles
		_dirty = true
		_others_cached = false


func keep_type() -> Dictionary:
	for t in catalog.types:
		if t.get("keep", false):
			return t
	return {}


func keep_id() -> int:
	var all := model.buildings_view()
	for id in all:
		if catalog.get_type(all[id].type).get("keep", false):
			return id
	return GridModel.NO_BUILDING


func has_keep() -> bool:
	return keep_id() != GridModel.NO_BUILDING


## [[centre (tiles, Vector2), radius (tiles)], ...] for every influence source.
## A settlement's own buildings stand on camp land: they never grow the player's
## influence, or the ring swallows the camp it is drawn around.
func sources() -> Array:
	var out: Array = []
	var all := model.buildings_view()
	for id in all:
		var r := radius_of(catalog.get_type(all[id].type))
		if r <= 0.0:
			continue
		var centre: Vector2 = Vector2(all[id].origin) + Vector2(all[id].size) / 2.0
		if is_foreign(Vector2i(floori(centre.x), floori(centre.y))):
			continue
		out.append([centre, r + bonus + radius_bonus + impress_bonus])
	return out


## Influence radius (tiles) of building type `type`.
func radius_of(type: Dictionary) -> float:
	if type.has("influence") or default_radius.is_empty() or not type.has("hp"):
		return float(type.get("influence", 0))
	var side: Vector2i = type.get("size", Vector2i.ONE)
	return float(default_radius.get(str(maxi(side.x, side.y)), 0))


## True when tile `cell` is camp land.
func is_foreign(cell: Vector2i) -> bool:
	for f in foreign:
		if (Vector2(cell) + Vector2(0.5, 0.5)).distance_to(f.center) <= float(f.radius):
			return true
	return false


## Every tile inside the influence area (cached until a building changes).
func cells() -> Dictionary:
	if _dirty:
		_cells.clear()
		var land := model.bounds   # starts left of / above (0, 0) once the map grew
		for s in sources():
			var c: Vector2 = s[0]
			var r: float = s[1]
			for y in range(maxi(land.position.y, floori(c.y - r) - 1), mini(land.end.y, ceili(c.y + r) + 1)):
				for x in range(maxi(land.position.x, floori(c.x - r) - 1), mini(land.end.x, ceili(c.x + r) + 1)):
					if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
						_cells[Vector2i(x, y)] = true
		_dirty = false
	return _cells


func is_inside(cell: Vector2i) -> bool:
	return cells().has(cell)


## Dusk C-life ("The town is the refuge"): true when building `id` stands
## inside the influence of the OTHER buildings (the town's walls), not merely
## inside its own ring (a building placed out in the wild alone is outside).
## Cached until a building changes; rebuilt when `_dirty` was set (a test that
## moves `bonus` directly sets `_dirty`).
func inside_of_others(id: int) -> bool:
	if _dirty:
		cells()   # refresh and clear _dirty (the cells cache is rebuilt too)
	if not _others_cached:
		_build_inside_others()
		_others_cached = true
	return bool(_inside_others.get(id, false))


func _build_inside_others() -> void:
	_inside_others.clear()
	var all := model.buildings_view()
	var src: Array = []   # [id, centre, radius]
	for id in all:
		var b: Dictionary = all[id]
		var r := radius_of(catalog.get_type(b.type))
		if r <= 0.0:
			continue
		var centre: Vector2 = Vector2(b.origin) + Vector2(b.size) / 2.0
		if is_foreign(Vector2i(floori(centre.x), floori(centre.y))):
			continue
		src.append([id, centre, r + bonus + radius_bonus + impress_bonus])
	for id in all:
		var b: Dictionary = all[id]
		var mid: Vector2 = Vector2(b.origin) + Vector2(b.size) / 2.0
		var ok := false
		for s in src:
			if int(s[0]) == id:
				continue
			if mid.distance_to(s[1]) <= float(s[2]):
				ok = true
				break
		_inside_others[id] = ok


## "" when `type` may go at `origin` as far as Keep/influence rules go.
func check(type: Dictionary, origin: Vector2i) -> String:
	if type.get("keep", false):
		if str(type.get("id", "")) != str(keep_type().get("id", "")):
			return "Only one %s" % keep_type().get("name", "Keep")
		if has_keep():
			return "Only one %s" % type.get("name", "Keep")
		var center := Vector2(origin) + Vector2(type.size) / 2.0
		for cave in caves:
			var need: float = float(type.get("influence", 0)) + float(cave.leash) + keep_clearance
			if center.distance_to(cave.center) < need:
				return "Too close to a cave"
		for f in foreign:
			if center.distance_to(f.center) < float(type.get("influence", 0)) + float(f.radius) + 1.0:
				return "Too close to a camp"
		return ""
	if not has_keep():
		return "Place your %s first" % keep_type().get("name", "Keep")
	for cell in model.footprint(origin, type.size):
		if not is_inside(cell):
			return "Outside influence"
	if not foreign.is_empty():
		for cell in model.footprint(origin, type.size):
			if is_foreign(cell):
				return "Camp land: win the camp first"
	return ""
