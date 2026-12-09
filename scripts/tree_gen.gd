extends RefCounted
## Deterministic tree placement (village mode). Seeds: map_id + ":trees" for the
## base map, map_id + ":" + k + ":trees" for the ring added by growth step k.
## Trees go on free grass, clear of caves (tile + leash + spawn ring), the raid
## source, camps, water/rock/objects/buildings, the start area (base map) and
## the clear strip (grown land). About one tree per tiles_per_tree
## (data/trees.json). The result is a list of Vector2i tiles.

const BASE := Rect2i(0, 0, 48, 64)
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
	var inner := Rect2i(Vector2i(-ps.x * (k - 1), -ps.y * (k - 1)), Vector2i(48, 64) + ps * 2 * (k - 1)).grow(strip)
	var outer := Rect2i(Vector2i(-ps.x * k, -ps.y * k), Vector2i(48, 64) + ps * 2 * k)
	return place(town, outer, hash("%s:%d:trees" % [town.map_id, k]),
		count_for_ring(outer, inner, cfg), cfg, inner, Vector2i(-1, -1))


static func count_for(rect: Rect2i, cfg: Dictionary) -> int:
	return maxi(1, int(float(rect.size.x * rect.size.y) / maxf(float(cfg.get("tiles_per_tree", 40)), 1.0)))


static func count_for_ring(outer: Rect2i, inner: Rect2i, cfg: Dictionary) -> int:
	var area: int = outer.size.x * outer.size.y - inner.size.x * inner.size.y
	return maxi(1, int(float(area) / maxf(float(cfg.get("tiles_per_tree", 40)), 1.0)))


## Place up to `count` trees in `rect` (minus `off`), seeded, clear of obstacles,
## at least 2 tiles apart. `keep_clear` = a tile to leave a radius around.
## Tree performance (2026-12-06): the same tiles as before, found faster: the
## rows skip `off` instead of testing every tile of it, the cave / camp / raid
## circles are read once (with a square test before the exact distance), and
## the 2-tile spacing looks at the 8 neighbours instead of every tree so far.
static func place(town, rect: Rect2i, seed: int, count: int, cfg: Dictionary,
		off := Rect2i(), keep_clear := Vector2i(-1, -1)) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var keep := _keep_out(town)
	var model: GridModel = town.model
	var cells: Array[Vector2i] = []
	var has_off := off.size.x > 0 and off.size.y > 0
	for y in range(rect.position.y, rect.end.y):
		var spans: Array = [[rect.position.x, rect.end.x]]
		if has_off and y >= off.position.y and y < off.end.y:
			spans = [[rect.position.x, mini(off.position.x, rect.end.x)],
				[maxi(off.end.x, rect.position.x), rect.end.x]]
		for sp in spans:
			for x in range(sp[0], sp[1]):
				var c := Vector2i(x, y)
				if not _free_fast(model, keep, c):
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
	var taken := {}
	for c in cells:
		if out.size() >= count:
			break
		var ok := true
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				if taken.has(c + Vector2i(dx, dy)):
					ok = false
		if ok:
			out.append(c)
			taken[c] = true
	return out


## The circles a tree keeps out of, as [centre: Vector2, radius: float]: each
## cave's tile + leash + spawn ring, the raid source, every camp not yet won.
static func _keep_out(town) -> Array:
	var out: Array = []
	for cave in town.caves.caves:
		out.append([Vector2(cave.center), float(cave.leash_radius) + float(cave.spawn_radius) + 2.0])
	var rs: Dictionary = town.caves.raid_source
	if not rs.is_empty():
		out.append([Vector2(rs.center), float(rs.get("keep_clearance", 5.0)) + 2.0])
	if town.camps != null:
		for camp in town.camps.camps:
			if not camp.get("won", false):
				out.append([Vector2(camp.center), town.camps.ring() + 2.0])
	return out


## _free() with the circles read once (`keep` from _keep_out).
static func _free_fast(model: GridModel, keep: Array, c: Vector2i) -> bool:
	if not model.bounds.has_point(c):
		return false
	if model.terrain_at(c) != "" or model.building_at(c) != GridModel.NO_BUILDING:
		return false
	var p := Vector2(c)
	for k in keep:
		var ctr: Vector2 = k[0]
		var r: float = k[1]
		if absf(p.x - ctr.x) > r or absf(p.y - ctr.y) > r:
			continue   # outside the circle's square: surely outside the circle
		if p.distance_to(ctr) <= r:
			return false
	return true


## True when a tree can stand on `c`: free grass, clear of caves / source / camps.
static func _free(town, c: Vector2i) -> bool:
	return _free_fast(town.model, _keep_out(town), c)
