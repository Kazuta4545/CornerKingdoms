class_name StorehouseUpgrade
extends RefCounted
## Save version 7: the Storehouse is a 4x4 yard in village mode, but a save of
## version 6 or older holds 1x1 Storehouses (a building is saved as id, type
## and origin; the size comes from the catalog, so a 1x1 would load as a 4x4 on
## top of its neighbours and be dropped).
## Jamie's rule, applied to the saved building list BEFORE it is placed:
##   - each old Storehouse (building-id order) gets a free 4x4 whose nearest
##     tile is at most SEARCH tiles from the old tile (a 4x4 that contains the
##     old tile first, then the nearest, then by centre distance, then y, x);
##     it keeps its building id, its saved HP entry is dropped (full HP of the
##     new type), and the player gets the refund a demolition would give;
##   - when nothing fits it becomes the legacy type "small_storehouse" (1x1,
##     stays on its tile, still removable).
## Free = on the map, no terrain, no other saved building, no other old
## Storehouse tile (those stay reserved until that Storehouse is decided).
## Does nothing with the plain catalog (village mode off: 1x1 stays 1x1).

const OLD := "storehouse"
const LEGACY := "small_storehouse"
const SEARCH := 3


## Changes `buildings` (the saved list of one city) in place and returns
## {"upgraded": n, "legacy": n, "refund": {resource: amount}}. `hp` is that
## city's saved "building_hp" (id -> state); upgraded ids are removed from it.
static func run(buildings: Array, model: GridModel, catalog: BuildingCatalog, hp: Dictionary = {}) -> Dictionary:
	var out := {"upgraded": 0, "legacy": 0, "refund": {}}
	var big: Vector2i = catalog.get_type(OLD).get("size", Vector2i.ONE)
	if big == Vector2i.ONE or catalog.get_type(LEGACY).is_empty():
		return out   # not the village catalog
	var taken := {}
	var olds: Array = []
	for b in buildings:
		if str(b.type) == OLD:
			olds.append(b)
			taken[b.origin] = true
			continue
		var t := catalog.get_type(str(b.type))
		if t.is_empty():
			continue
		for c in model.footprint(b.origin, t.size):
			taken[c] = true
	olds.sort_custom(func(a, b): return int(a.id) < int(b.id))
	var refund := _refund_of(catalog)
	for b in olds:
		var at: Vector2i = b.origin
		taken.erase(at)   # its own tile is free for its own search
		var best := _find(at, big, model, taken)
		if best.x == -1000000:
			b.type = LEGACY
			taken[at] = true
			out.legacy += 1
			continue
		b.origin = best
		for c in model.footprint(best, big):
			taken[c] = true
		hp.erase(b.id)
		hp.erase(str(b.id))
		out.upgraded += 1
		for r in refund:
			out.refund[r] = int(out.refund.get(r, 0)) + int(refund[r])
	return out


## What demolishing an old 1x1 Storehouse gives back (cost x refund_fraction, rounded down).
static func _refund_of(catalog: BuildingCatalog) -> Dictionary:
	var frac := 0.0
	if catalog.raw is Dictionary:
		frac = clampf(float(catalog.raw.get("economy", {}).get("refund_fraction", 0.0)), 0.0, 1.0)
	var out := {}
	var cost: Dictionary = catalog.get_type(LEGACY).get("cost", {})
	for r in cost:
		var n := floori(float(cost[r]) * frac)
		if n > 0:
			out[r] = n
	return out


## Origin of the best free `size` rectangle near `at`, or (-1000000, 0) when none fits.
static func _find(at: Vector2i, size: Vector2i, model: GridModel, taken: Dictionary) -> Vector2i:
	var best := Vector2i(-1000000, 0)
	var best_key: Array = []
	for oy in range(at.y - size.y + 1 - SEARCH, at.y + SEARCH + 1):
		for ox in range(at.x - size.x + 1 - SEARCH, at.x + SEARCH + 1):
			var o := Vector2i(ox, oy)
			var gap := maxi(maxi(ox - at.x, at.x - (ox + size.x - 1)), maxi(maxi(oy - at.y, at.y - (oy + size.y - 1)), 0))
			if gap > SEARCH or not _is_free(o, size, model, taken):
				continue
			var centre := Vector2(o) + Vector2(size) / 2.0
			var key := [gap, snappedf(centre.distance_squared_to(Vector2(at) + Vector2(0.5, 0.5)), 0.001), oy, ox]
			if best_key.is_empty() or _less(key, best_key):
				best_key = key
				best = o
	return best


static func _is_free(o: Vector2i, size: Vector2i, model: GridModel, taken: Dictionary) -> bool:
	for c in model.footprint(o, size):
		if not model.in_bounds(c) or model.terrain_at(c) != "" or taken.has(c):
			return false
	return true


static func _less(a: Array, b: Array) -> bool:
	for i in a.size():
		if a[i] != b[i]:
			return a[i] < b[i]
	return false
