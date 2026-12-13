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
##   size       [w, h]  (every map is 48 x 64 now: taller than wide; checked, never changed)

const DIR := "res://data/maps/"
const INDEX := "res://data/maps/maps.json"
const DEFAULT_ID := "meadow"
const BIOMES := "res://data/biomes.json"

## Where the maps are read from and the list that names them: the two consts
## above, unless something points them elsewhere — the map editor's Play sends
## the game to the folder it just saved into (a suite does the same with a
## user:// folder). Default behaviour is the game's own data/maps/.
static var dir := DIR
static var index := INDEX

## Set by the New game page just before the scene reloads: the map the next
## Main starts on (taken once).
static var pending_new := ""

static var _ids: Array = []
static var _cache: Dictionary = {}
static var _biomes: Dictionary = {}


## Drop the cached list and every cached map: the next read comes from the
## files as they are now (the editor saved a map and is about to play it).
static func forget() -> void:
	_ids = []
	_cache.clear()


## Map ids in New game order.
static func ids() -> Array:
	if _ids.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(index))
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
	var path := dir + id + ".json"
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


## Small picture of map `id` for the New game page: 1 px per tile in the
## biome's minimap colours; caves dark, objects brown, the start (Keep) white.
static func preview_image(id: String) -> Image:
	var m := load_map(id)
	var b := biome(str(m.get("biome", DEFAULT_ID)))
	var mm: Dictionary = b.get("minimap", {})
	var img := Image.create(48, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(str(mm.get("ground", "3e6f38"))))
	for key in [["water", "liquid"], ["obstacles", "rock"]]:
		var col := Color(str(mm.get(key[1], "595b68")))
		for r in m.get(key[0], []):
			img.fill_rect(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), col)
	for c in m.get("caves", []):
		img.fill_rect(Rect2i(int(c.tile[0]), int(c.tile[1]), 2, 2), Color("1a1420"))
	for o in m.get("objects", []):
		img.set_pixel(int(o.tile[0]), int(o.tile[1]), Color("a5703c"))
	var st: Array = m.get("start_camera_tile", [24, 32])
	img.fill_rect(Rect2i(int(st[0]) - 1, int(st[1]) - 1, 3, 3), Color("f4efe2"))
	return img


## Biome look (data/biomes.json): ground tiles, liquid, obstacle, minimap colours.
static func biome(id: String) -> Dictionary:
	if _biomes.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(BIOMES))
		_biomes = d.get("biomes", {}) if d is Dictionary else {}
	return _biomes.get(id, {})
