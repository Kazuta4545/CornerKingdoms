extends RefCounted
## Deterministic tree placement (village mode). Seeds: map_id + ":trees" for the
## base map, map_id + ":" + k + ":trees" for the ring added by growth step k.
## Trees go on free grass, clear of caves (tile + leash + spawn ring), the raid
## source, camps, water/rock/objects/buildings, the start area (base map) and
## the clear strip (grown land). About one tree per tiles_per_tree
## (data/trees.json). The result is a list of Vector2i tiles.

const BASE := Rect2i(0, 0, 48, 40)
const MapGrowthScript := preload("res://scripts/map_growth.gd")


## All trees for the map at growth level `level`: the base plus the first `level` rings.
static func all_tiles(town, cfg: Dictionary, level: int) -> Array:
	var out: Array = []
	out += base_tiles(town, cfg)
	for k in range(1, level + 1):
		out += band_tiles(town, k, cfg)
	return out


static func base_tiles(town, cfg: Dictionary) -> Array:
	var keep := Vector2i(-1, -1)
	var st: Array = town.map_data.get("start_camera_tile", [])
	if st.size() == 2:
		keep = Vector2i(int(st[0]), int(st[1]))
	return place(town, BASE, hash("%s:trees" % town.map_id),
		count_for(BASE, cfg), cfg, Rect2i(), keep)


## The ring added by growth step `k` (1-based), minus the clear strip.
static func band_tiles(town, k: int, cfg: Dictionary) -> Array:
	var g: Dictionary = MapGrowthScript.data()
	var ps_arr: Array = g.get("per_side", [12, 10])
	var ps := Vector2i(int(ps_arr[0]), int(ps_arr[1]))
	var strip := int(g.get("clear_strip", 3))
	var inner := Rect2i(Vector2i(-ps.x * (k - 1), -ps.y * (k - 1)), Vector2i(48, 40) + ps * 2 * (k - 1)).grow(strip)
	var outer := Rect2i(Vector2i(-ps.x * k, -ps.y * k), Vector2i(48, 40) + ps * 2 * k)
	return place(town, outer, hash("%s:%d:trees" % [town.map_id, k]),
		count_for_ring(outer, inner, cfg), cfg, inner, Vector2i(-1, -1))


static func count_for(rect: Rect2i, cfg: Dictionary) -> int:
	return maxi(1, int(float(rect.size.x * rect.size.y) / maxf(float(cfg.get("tiles_per_tree", 40)), 1.0)))


static func count_for_ring(outer: Rect2i, inner: Rect2i, cfg: Dictionary) -> int:
	var area: int = outer.size.x * outer.size.y - inner.size.x * inner.size.y
	return maxi(1, int(float(area) / maxf(float(cfg.get("tiles_per_tree", 40)), 1.0)))


## Place up to `count` trees in `rect` (minus `off`), seeded, clear of obstacles,
## at least 2 tiles apart. `keep_clear` = a tile to leave a radius around.
static func place(town, rect: Rect2i, seed: int, count: int, cfg: Dictionary,
		off := Rect2i(), keep_clear := Vector2i(-1, -1)) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var cells: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var c := Vector2i(x, y)
			if off.has_point(c) or not _free(town, c):
				continue
			if keep_clear.x >= 0 and (Vector2(c) + Vector2(0.5, 0.5)).distance_to(Vector2(keep_clear) + Vector2(0.5, 0.5)) <= 5.5:
				continue
			cells.append(c)
	for i in range(cells.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	var out: Array[Vector2i] = []
	for c in cells:
		if out.size() >= count:
			break
		var ok := true
		for o in out:
			if maxi(absi(o.x - c.x), absi(o.y - c.y)) < 2:
				ok = false
				break
		if ok:
			out.append(c)
	return out


## True when a tree can stand on `c`: free grass, clear of caves / source / camps.
static func _free(town, c: Vector2i) -> bool:
	var model: GridModel = town.model
	if not model.bounds.has_point(c):
		return false
	if model.terrain_at(c) != "" or model.building_at(c) != GridModel.NO_BUILDING:
		return false
	for cave in town.caves.caves:
		var r := float(cave.leash_radius) + float(cave.spawn_radius) + 2.0
		if Vector2(c).distance_to(cave.center) <= r:
			return false
	var rs: Dictionary = town.caves.raid_source
	if not rs.is_empty():
		if Vector2(c).distance_to(rs.center) <= float(rs.get("keep_clearance", 5.0)) + 2.0:
			return false
	if town.camps != null:
		for camp in town.camps.camps:
			if not camp.get("won", false) and Vector2(c).distance_to(camp.center) <= town.camps.ring() + 2.0:
				return false
	return true
