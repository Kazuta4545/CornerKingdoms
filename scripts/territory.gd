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
## Settlements: the id of their keep type ("outpost"); "" = the home Keep.
var keep_override := ""

var _cells: Dictionary = {}   ## Vector2i -> true, cached
var _dirty := true


func _init(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	model.building_placed.connect(_on_change)
	model.building_removed.connect(_on_removed)


func _on_change(_id: int) -> void:
	_dirty = true


func _on_removed(_id: int, _info: Dictionary) -> void:
	_dirty = true


func keep_type() -> Dictionary:
	if keep_override != "":
		return catalog.get_type(keep_override)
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
func sources() -> Array:
	var out: Array = []
	var all := model.buildings_view()
	for id in all:
		var r := float(catalog.get_type(all[id].type).get("influence", 0))
		if r > 0.0:
			out.append([Vector2(all[id].origin) + Vector2(all[id].size) / 2.0, r + bonus])
	return out


## Every tile inside the influence area (cached until a building changes).
func cells() -> Dictionary:
	if _dirty:
		_cells.clear()
		for s in sources():
			var c: Vector2 = s[0]
			var r: float = s[1]
			for y in range(maxi(0, floori(c.y - r) - 1), mini(model.height, ceili(c.y + r) + 1)):
				for x in range(maxi(0, floori(c.x - r) - 1), mini(model.width, ceili(c.x + r) + 1)):
					if Vector2(x + 0.5, y + 0.5).distance_to(c) <= r:
						_cells[Vector2i(x, y)] = true
		_dirty = false
	return _cells


func is_inside(cell: Vector2i) -> bool:
	return cells().has(cell)


## "" when `type` may go at `origin` as far as Keep/influence rules go.
func check(type: Dictionary, origin: Vector2i) -> String:
	if type.get("keep", false):
		if str(type.get("id", "")) != str(keep_type().get("id", "")):
			return "Outposts go in Settlements" if type.get("outpost", false) else "Keep only at home"
		if has_keep():
			return "Only one %s" % type.get("name", "Keep")
		var center := Vector2(origin) + Vector2(type.size) / 2.0
		for cave in caves:
			var need: float = float(type.get("influence", 0)) + float(cave.leash) + keep_clearance
			if center.distance_to(cave.center) < need:
				return "Too close to a cave"
		return ""
	if not has_keep():
		return "Place your %s first" % keep_type().get("name", "Keep")
	for cell in model.footprint(origin, type.size):
		if not is_inside(cell):
			return "Outside influence"
	return ""
