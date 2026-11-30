class_name MapCatalog
extends RefCounted
## The playable maps: one JSON file per map in data/maps/<id>.json, listed in
## order by data/maps/maps.json. Map 1 (meadow) is the default: a plain start
## always plays it, so nothing that isn't a New game ever changes the map.
##
## Map file keys (all optional except id):
##   id, name, biome          biome = look of ground, lakes, obstacles (biomes.json)
##   start_camera_tile [x, y] camera centre at the start = where the Keep fits
##   water      [[x, y, w, h], ...]  lakes (drawn in the biome's liquid)
##   obstacles  [[x, y, w, h], ...]  solid "rock" terrain (cliffs, dunes, ice...)
##   caves      [{id, name, tile, waves, spawn_radius, leash_radius, reward,
##               dungeon (layout id in dungeons.json), dungeon_name}]
##   objects    [{type: rock|crate|barrel|door, tile: [x, y]}]
##   size       [w, h]  (every map is 48 x 40 now; checked, never changed)

const DIR := "res://data/maps/"
const INDEX := "res://data/maps/maps.json"
const DEFAULT_ID := "meadow"
const BIOMES := "res://data/biomes.json"

## Set by the New game page just before the scene reloads: the map the next
## Main starts on (taken once).
static var pending_new := ""

static var _ids: Array = []
static var _cache: Dictionary = {}
static var _biomes: Dictionary = {}


## Map ids in New game order.
static func ids() -> Array:
	if _ids.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(INDEX))
		if d is Dictionary and d.get("maps") is Array:
			for i in d.maps:
				_ids.append(str(i))
		if _ids.is_empty():
			_ids = [DEFAULT_ID]
	return _ids


## The whole map file (cached). Unknown id = {}.
static func load_map(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var path := DIR + id + ".json"
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		push_error("maps: could not read %s" % path)
		return {}
	_cache[id] = d
	return d


static func exists(id: String) -> bool:
	return not load_map(id).is_empty()


## The map the next Main starts on (pending New game, else Meadow).
static func take_pending() -> String:
	var id := pending_new
	pending_new = ""
	return id if id != "" and exists(id) else DEFAULT_ID


## Biome look (data/biomes.json): ground tiles, liquid, obstacle, minimap colours.
static func biome(id: String) -> Dictionary:
	if _biomes.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(BIOMES))
		_biomes = d.get("biomes", {}) if d is Dictionary else {}
	return _biomes.get(id, {})
