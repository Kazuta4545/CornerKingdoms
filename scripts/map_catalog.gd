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
## Dusk C-editor: the player's own maps (the exported editor saves here).
## New game lists the built-in maps first, then the good maps from this folder;
## a broken file is skipped with a one-line reason (user_skipped()).
const USER_DIR := "user://maps/"

## Where the maps are read from and the list that names them: the two consts
## above, unless something points them elsewhere — the map editor's Play sends
## the game to the folder it just saved into (a suite does the same with a
## user:// folder). Default behaviour is the game's own data/maps/.
static var dir := DIR
static var index := INDEX
static var user_dir := USER_DIR

## Set by the New game page just before the scene reloads: the map the next
## Main starts on (taken once).
static var pending_new := ""

static var _ids: Array = []
static var _cache: Dictionary = {}
static var _biomes: Dictionary = {}
static var _user_ids: Array = []
static var _user_skipped: Array = []
static var _user_scanned := false


## Drop the cached list and every cached map: the next read comes from the
## files as they are now (the editor saved a map and is about to play it).
static func forget() -> void:
	_ids = []
	_cache.clear()
	_user_ids = []
	_user_skipped = []
	_user_scanned = false


## The built-in map ids in New game order.
static func _builtin_ids() -> Array:
	var out: Array = []
	if FileAccess.file_exists(index):
		var d = JSON.parse_string(FileAccess.get_file_as_string(index))
		if d is Dictionary and d.get("maps") is Array:
			for i in d.maps:
				out.append(str(i))
	if out.is_empty():
		out = [DEFAULT_ID]
	return out


## Map ids in New game order: the built-in maps, then Your maps from user://maps/.
static func ids() -> Array:
	if _ids.is_empty():
		_ids = _builtin_ids()
		for uid in user_ids():
			if not _ids.has(uid):
				_ids.append(uid)
	return _ids


## The good map ids saved in user://maps/, sorted; scans the folder once.
static func user_ids() -> Array:
	_scan_user()
	return _user_ids


## The files in user://maps/ that could not be listed: [{file, id, why}], each
## why a one-line reason in the player's words.
static func user_skipped() -> Array:
	_scan_user()
	return _user_skipped.duplicate(true)


## One line naming every skipped file and why ("" when none were skipped).
static func user_skipped_line() -> String:
	var skipped := user_skipped()
	if skipped.is_empty():
		return ""
	var parts: Array = []
	for s in skipped:
		parts.append("%s: %s" % [str(s.get("file", "")), str(s.get("why", ""))])
	return "Skipped " + "; ".join(parts)


## "" when `id` is a usable map file in user://maps/, else why not.
static func user_map_why(id: String) -> String:
	var path := user_dir + id + ".json"
	if not FileAccess.file_exists(path):
		return "missing"
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return "the file is empty"
	var json := JSON.new()
	if json.parse(text) != OK:
		return "not valid JSON"
	if not json.data is Dictionary:
		return "not a JSON object"
	var doc := MapDoc.open(id, user_dir)
	if doc == null:
		return "could not be read"
	var probs := doc.problems()
	if not probs.is_empty():
		return str(probs[0])
	return ""


static func _scan_user() -> void:
	if _user_scanned:
		return
	_user_scanned = true
	_user_ids = []
	_user_skipped = []
	var d := DirAccess.open(user_dir)
	if d == null:
		return
	var files: Array = []
	for f in d.get_files():
		if f.ends_with(".json") and f != "maps.json":
			files.append(f)
	files.sort()
	for f in files:
		var uid := str(f).trim_suffix(".json")
		var why := user_map_why(uid)
		if why == "":
			_user_ids.append(uid)
		else:
			_user_skipped.append({"file": str(f), "id": uid, "why": why})


## True when `id` names a file in the user's own maps folder.
static func is_user_id(id: String) -> bool:
	return FileAccess.file_exists(user_dir + id + ".json")


## The ids listed in a maps.json (one per line as data/maps/maps.json does it).
static func _index_ids(path: String) -> Array:
	var out: Array = []
	if not FileAccess.file_exists(path):
		return out
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get("maps") is Array:
		for i in d.maps:
			out.append(str(i))
	return out


## Remember a map saved into user://maps/ in user://maps/maps.json: an index of
## the player's maps, so a save on a map whose file was later deleted can say
## which map is missing (missing_reason). Listing reads the folder itself.
static func register_user_map(id: String) -> bool:
	var cid := str(id).strip_edges()
	if cid == "":
		return false
	var path := user_dir + "maps.json"
	var listed := _index_ids(path)
	if listed.has(cid):
		return true
	if DirAccess.make_dir_recursive_absolute(user_dir) != OK and not DirAccess.dir_exists_absolute(user_dir):
		return false
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"info": "Your maps (saved by the map editor).",
		"maps": listed + [cid]}, "  ", false) + "\n")
	f.close()
	forget()
	return true


## Why a saved game's map cannot load, in the player's words. A known shipped
## id stays "Save is for an unknown map" (the game's own message); the player's
## maps say if the file is broken or missing from user://maps/.
static func missing_reason(id: String) -> String:
	if FileAccess.file_exists(user_dir + id + ".json"):
		var why := user_map_why(id)
		if why != "":
			return "Your map '%s' is broken: %s" % [id, why]
	if _index_ids(user_dir + "maps.json").has(id):
		return "Save needs your map '%s', which is missing from your maps folder" % id
	return "Save is for an unknown map"


## The whole map file (cached). Unknown id = {}.
static func load_map(id: String) -> Dictionary:
	if _cache.has(id):
		return _cache[id]
	var path := user_dir + id + ".json"
	if not FileAccess.file_exists(path) or user_map_why(id) != "":
		path = dir + id + ".json"      # a broken user file never shadows a good map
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
	img.fill(Color(str(mm.get("ground", "31503c"))))
	for key in [["water", "liquid"], ["obstacles", "rock"]]:
		var col := Color(str(mm.get(key[1], "4b4e54")))
		for r in m.get(key[0], []):
			img.fill_rect(Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3])), col)
	for c in m.get("caves", []):
		img.fill_rect(Rect2i(int(c.tile[0]), int(c.tile[1]), 2, 2), DuskColours.OUTLINE)
	for o in m.get("objects", []):
		img.set_pixel(int(o.tile[0]), int(o.tile[1]), DuskColours.BROWN3)
	var st: Array = m.get("start_camera_tile", [24, 32])
	img.fill_rect(Rect2i(int(st[0]) - 1, int(st[1]) - 1, 3, 3), DuskColours.WHITE)
	return img


## Biome look (data/biomes.json): ground tiles, liquid, obstacle, minimap colours.
static func biome(id: String) -> Dictionary:
	if _biomes.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string(BIOMES))
		_biomes = d.get("biomes", {}) if d is Dictionary else {}
	return _biomes.get(id, {})
