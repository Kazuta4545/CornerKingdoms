class_name BuildingCatalog
extends RefCounted
## Loads building types from a JSON data file. Add a building by editing the
## JSON only; no code changes needed.
##
## File: either a JSON array of entries, or an object
##   {"grid": {"width", "height", "tile_size"}, "economy": {...}, "buildings": [entries]}
## Each entry: {"id", "name", "size": [w, h], "cost": {resource: amount}, "color": "#rrggbb", ...}
## After loading, each type is a Dictionary with:
##   id: String, name: String, size: Vector2i, cost: Dictionary, color: Color
## plus any extra keys from the file (population, workers, produces, ...) left as-is
## for the economy code. An entry with "village_only": true is skipped unless
## village mode is on (Village.on()), so old suites and sims never see it.

const DEFAULT_PATH := "res://data/buildings.json"
const DEFAULT_GRID := Vector2i(16, 16)

var types: Array[Dictionary] = []
var grid_size: Vector2i = DEFAULT_GRID  ## from "grid" in the file, if present
var raw: Dictionary = {}                ## whole file (object form), e.g. raw.economy
var _by_id: Dictionary = {}
## Types that exist but get no toolbar button of their own at the start (the
## Settlement "outposts" list, and the village "camps" list): get_type() finds
## them, `types` doesn't list them.
var extra_types: Array[Dictionary] = []


static func load_from(path: String) -> BuildingCatalog:
	var catalog := BuildingCatalog.new()
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("BuildingCatalog: could not read %s" % path)
		return catalog
	var data = JSON.parse_string(text)
	if data is Dictionary:
		catalog.raw = data
		var g = data.get("grid", {})
		if g is Dictionary and g.has("width") and g.has("height"):
			catalog.grid_size = Vector2i(int(g.width), int(g.height))
		for key in ["outposts", "camps"]:   # camps: the Camp Hall (village mode)
			var extra = data.get(key, [])
			if extra is Array:
				for i in extra.size():
					var p := _parse_entry(extra[i], i)
					if not p.is_empty() and not catalog._by_id.has(p.id):
						catalog.extra_types.append(p)
						catalog._by_id[p.id] = p
		data = data.get("buildings", [])
	if not data is Array:
		push_error("BuildingCatalog: %s needs a JSON array or a \"buildings\" array" % path)
		return catalog
	var village_on: bool = preload("res://scripts/village.gd").on()
	for i in data.size():
		var parsed := _parse_entry(data[i], i)
		if parsed.is_empty():
			continue
		if parsed.get("village_only", false) and not village_on:
			continue   # the Monument exists only in village mode (old suites keep their button counts)
		if catalog._by_id.has(parsed.id):
			push_warning("BuildingCatalog: duplicate id '%s' skipped" % parsed.id)
			continue
		catalog.types.append(parsed)
		catalog._by_id[parsed.id] = parsed
	return catalog


static func _parse_entry(entry, index: int) -> Dictionary:
	if not entry is Dictionary:
		push_warning("BuildingCatalog: entry %d is not an object, skipped" % index)
		return {}
	var id = entry.get("id")
	var size = entry.get("size")
	if not id is String or id.is_empty():
		push_warning("BuildingCatalog: entry %d has no id, skipped" % index)
		return {}
	if not size is Array or size.size() != 2 or int(size[0]) < 1 or int(size[1]) < 1:
		push_warning("BuildingCatalog: '%s' needs size [w, h] of at least 1, skipped" % id)
		return {}
	var cost = entry.get("cost", {})
	if not cost is Dictionary:
		cost = {}
	var int_cost := {}
	for k in cost:
		int_cost[k] = int(cost[k])
	var parsed: Dictionary = entry.duplicate(true)
	parsed.id = id
	parsed.name = str(entry.get("name", id))
	parsed.size = Vector2i(int(size[0]), int(size[1]))
	parsed.cost = int_cost
	parsed.color = Color.from_string(str(entry.get("color", "#ff00ff")), Color.MAGENTA)
	return parsed


func get_type(id: String) -> Dictionary:
	return _by_id.get(id, {})

