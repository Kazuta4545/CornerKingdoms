class_name MapDoc
extends RefCounted
## One map as data: the file in data/maps/<id>.json, in exactly the shape the
## game reads (see MapCatalog). Every edit goes through a method here, so undo,
## the dirty flag and validation have one home; the editor scene (stage 2) only
## draws this and forwards clicks. No window, no nodes: a suite can drive it
## headless.
##
## Map file keys: id, name, biome, info, start_camera_tile [x, y],
## water [[x, y, w, h], ...], obstacles [[x, y, w, h], ...],
## caves [{id, name, tile, waves, spawn_radius, leash_radius, reward,
##         dungeon, dungeon_name}], objects [{type, tile}],
## torches [[x, y], ...] (Dusk C-torches: optional, hand-placed torches).
## Every map is 48 x 64 tiles (the growing map adds land at run time).

const W := 48
const H := 64
const DIR := "res://data/maps/"
## Dusk C-editor: where an exported build saves maps (and where New game reads
## the player's own maps from). res:// is read-only in an export, so the editor
## writes here instead of data/maps/.
const USER_DIR := "user://maps/"
const BIOMES := "res://data/biomes.json"
const DUNGEONS := "res://data/dungeons.json"
const OBJECTS := "res://data/objects.json"
const REWARDS := ["food", "wood", "stone", "gold"]
const KEEP_SIDE := 3
const HISTORY := 60

## Dusk C-editor: the ONE switch that decides where the editor saves. True in
## an exported build (a template: no editor binary around, res:// is packed and
## read-only) -> user://maps/<id>.json; false when the editor is run from the
## repo (tools/edit_maps.*, the Godot editor binary) -> data/maps/<id>.json as
## before. A suite flips it to test both sides.
static var user_saves: bool = OS.has_feature("template")

## The folder the editor saves into under the current switch.
static func default_dir() -> String:
	return USER_DIR if user_saves else DIR

## The whole map file as a Dictionary (the document itself).
var data: Dictionary = {}
## Folder the document saves into (res://data/maps/ unless a suite redirects it).
var dir: String = DIR
## True once an edit has happened and not been saved.
var dirty := false

var _undo: Array = []
var _redo: Array = []


# --- opening and saving -----------------------------------------------------

## A new, empty 48 x 64 map: no water, no rock, no caves, start in the middle.
static func blank(id := "new_map", map_name := "New Map", biome_id := "meadow") -> MapDoc:
	var d := MapDoc.new()
	d.data = {
		"id": str(id), "name": str(map_name), "biome": str(biome_id), "info": "",
		"start_camera_tile": [W / 2, H / 2],
		"water": [], "obstacles": [], "caves": [], "objects": [],
	}
	d.dirty = false
	return d


## Load data/maps/<id>.json. Null when the file is missing or is not a map.
static func open(id: String, from_dir := DIR) -> MapDoc:
	var path := from_dir + id + ".json"
	if not FileAccess.file_exists(path):
		return null
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not parsed is Dictionary:
		push_error("map editor: %s is not a JSON object" % path)
		return null
	var d := MapDoc.new()
	d.dir = from_dir
	d.data = d._normalise(parsed)
	d.dirty = false
	return d


## The file text, in the game's key order (2-space indent).
func to_json() -> String:
	return JSON.stringify(_out(), "  ", false) + "\n"


## Write <dir><id>.json. "" on success, else why not.
func save(to_dir := "") -> String:
	var use_dir := dir if to_dir == "" else to_dir
	var id := str(data.get("id", "")).strip_edges()
	if id == "":
		return "the map needs an id before it can be saved"
	if DirAccess.make_dir_recursive_absolute(use_dir) != OK and not DirAccess.dir_exists_absolute(use_dir):
		return "cannot make the folder %s" % use_dir
	var path := use_dir + id + ".json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "cannot write %s" % path
	f.store_string(to_json())
	f.close()
	dir = use_dir
	dirty = false
	return ""


## Editing/saving under another id (the editor's Save as).
func save_as(new_id: String, to_dir := "") -> String:
	if not set_field("id", new_id):
		return "'%s' is not a usable id (a-z, 0-9, _)" % new_id
	return save(to_dir)


func path() -> String:
	return dir + str(data.get("id", "")) + ".json"


# --- the New game list -------------------------------------------------------

## The New game page's map ids (data/maps/maps.json, or the list a suite points
## at), in play order. A list that is missing lists nothing.
static func list_ids(index_path: String) -> Array:
	var out: Array = []
	var d = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	if d is Dictionary and d.get("maps") is Array:
		for i in d.maps:
			out.append(str(i))
	return out


## Put map `id` at the end of the New game list at `index_path` (the editor's
## "Add to New game list"): the rest of the file stays exactly as it was. False,
## and the file untouched, when the id is empty, is already listed, or has no
## map file in the list's folder.
static func add_to_list(id: String, index_path: String) -> bool:
	var cid := str(id).strip_edges()
	if cid == "":
		return false
	var ids := list_ids(index_path)
	if ids.has(cid):
		return false
	if not FileAccess.file_exists(index_path.get_base_dir() + "/" + cid + ".json"):
		return false
	return _write_list(_list_info(index_path), ids + [cid], index_path)


## The list file's own note above the maps.
static func _list_info(index_path: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(index_path))
	return str(d.get("info", "")) if d is Dictionary else ""


## Write the list in the shipped file's shape: info first, then the maps, two
## spaces of indent, a final newline (data/maps/maps.json, byte for byte).
static func _write_list(info: String, ids: Array, index_path: String) -> bool:
	DirAccess.make_dir_recursive_absolute(index_path.get_base_dir())
	var f := FileAccess.open(index_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"info": info, "maps": ids}, "  ", false) + "\n")
	f.close()
	return true


# --- what a map is made of --------------------------------------------------

func id() -> String:
	return str(data.get("id", ""))


func name() -> String:
	return str(data.get("name", ""))


func biome() -> String:
	return str(data.get("biome", "meadow"))


func start_tile() -> Vector2i:
	var st: Array = data.get("start_camera_tile", [])
	if st.size() < 2:
		return Vector2i(W / 2, H / 2)
	return Vector2i(int(st[0]), int(st[1]))


func caves() -> Array:
	return data.get("caves", [])


func objects() -> Array:
	return data.get("objects", [])


## The hand-placed torches ("torches": [[x, y], ...], optional key; old maps
## without it have none).
func torches() -> Array:
	var out: Array = []
	for p in data.get("torches", []):
		if p is Array and p.size() >= 2:
			out.append(Vector2i(int(p[0]), int(p[1])))
	return out


## Index of the torch on tile `t` in "torches", or -1.
func torch_at(t: Vector2i) -> int:
	var list: Array = data.get("torches", [])
	for i in list.size():
		var p = list[i]
		if p is Array and p.size() >= 2 and int(p[0]) == t.x and int(p[1]) == t.y:
			return i
	return -1


func cave_at(t: Vector2i) -> int:
	var list: Array = data.get("caves", [])
	for i in list.size():
		var tl: Array = list[i].get("tile", [])
		if tl.size() >= 2 and int(tl[0]) == t.x and int(tl[1]) == t.y:
			return i
	return -1


func object_at(t: Vector2i) -> int:
	var list: Array = data.get("objects", [])
	for i in list.size():
		var tl: Array = list[i].get("tile", [])
		if tl.size() >= 2 and int(tl[0]) == t.x and int(tl[1]) == t.y:
			return i
	return -1


## Is tile `t` covered by a rect of `key` ("water" or "obstacles")?
func covers(key: String, t: Vector2i) -> bool:
	for item in data.get(key, []):
		if t.x >= int(item[0]) and t.y >= int(item[1]) \
				and t.x < int(item[0]) + int(item[2]) and t.y < int(item[1]) + int(item[3]):
			return true
	return false


func is_water(t: Vector2i) -> bool:
	return covers("water", t)


func is_obstacle(t: Vector2i) -> bool:
	return covers("obstacles", t)


## Water, rock or an object: nobody builds or walks there.
func is_solid(t: Vector2i) -> bool:
	return is_water(t) or is_obstacle(t) or object_at(t) >= 0


# --- edits ------------------------------------------------------------------

## Name, info, biome or id (the id is slugged). False if the value is not allowed.
func set_field(key: String, value) -> bool:
	if key == "id":
		var s := slug(str(value))
		if s == "":
			return false
		_snap()
		data["id"] = s
		return true
	if key == "biome":
		if not biome_ids().has(str(value)):
			return false
		_snap()
		data["biome"] = str(value)
		return true
	if key == "name" or key == "info":
		_snap()
		data[key] = str(value)
		return true
	return false


## Where the Keep stands (the camera's start, 3 x 3 tiles must fit there).
func set_start(t: Vector2i) -> bool:
	if not inside(t) or is_solid(t) or cave_at(t) >= 0:
		return false
	_snap()
	data["start_camera_tile"] = [t.x, t.y]
	return true


## Add a water (key "water") or rock (key "obstacles") rect; `on` false erases
## that rect from what is there. Returns true when something changed.
func paint_rect(key: String, rect: Rect2i, on := true) -> bool:
	if key != "water" and key != "obstacles":
		return false
	var r := clip(Rect2i(rect.position, Vector2i(maxi(1, rect.size.x), maxi(1, rect.size.y))))
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	_snap()
	if on:
		data[key].append([r.position.x, r.position.y, r.size.x, r.size.y])
	else:
		data[key] = _subtract(data[key], r)
	return true


## Paint a rect of ONE terrain kind (stage 3): the rect joins that kind and is
## cut out of the other, so a tile is never both water and rock. ONE undo step.
## The rect is clipped to the map, exactly like paint_rect.
func paint_terrain(kind: String, rect: Rect2i) -> bool:
	if kind != "water" and kind != "obstacles":
		return false
	var r := clip(Rect2i(rect.position, Vector2i(maxi(1, rect.size.x), maxi(1, rect.size.y))))
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	var other := "obstacles" if kind == "water" else "water"
	_snap()
	data[kind].append([r.position.x, r.position.y, r.size.x, r.size.y])
	data[other] = _subtract(data[other], r)
	return true


## Take water, rock, every cave and every object out of `rect` (stage 3's Erase),
## as ONE undo step. False (and no undo step) when the rect holds none of them.
func erase_rect(rect: Rect2i) -> bool:
	var r := clip(Rect2i(rect.position, Vector2i(maxi(1, rect.size.x), maxi(1, rect.size.y))))
	if r.size.x <= 0 or r.size.y <= 0:
		return false
	var water: Array = _subtract(data.get("water", []), r)
	var rock: Array = _subtract(data.get("obstacles", []), r)
	var caves_left: Array = []
	var objects_left: Array = []
	for c in data.get("caves", []):
		if not _in_rect(r, _tile_of(c)):
			caves_left.append(c)
	for o in data.get("objects", []):
		if not _in_rect(r, _tile_of(o)):
			objects_left.append(o)
	var torches_left: Array = []
	var torches_gone := false
	for p in data.get("torches", []):
		if p is Array and p.size() >= 2 and _in_rect(r, Vector2i(int(p[0]), int(p[1]))):
			torches_gone = true
		else:
			torches_left.append(p)
	if water == data.get("water", []) and rock == data.get("obstacles", []) \
			and caves_left.size() == data.get("caves", []).size() \
			and objects_left.size() == data.get("objects", []).size() and not torches_gone:
		return false
	_snap()
	data["water"] = water
	data["obstacles"] = rock
	data["caves"] = caves_left
	data["objects"] = objects_left
	if torches_gone and data.has("torches"):
		data["torches"] = torches_left
	return true


## Place a cave on a free land tile; -1 if the tile is taken or solid.
func add_cave(t: Vector2i, cave_id := "") -> int:
	if not inside(t) or is_solid(t) or cave_at(t) >= 0:
		return -1
	var cid := cave_id if cave_id != "" else _free_cave_id()
	if cid == "" or _cave_id_taken(cid):
		return -1
	_snap()
	data["caves"].append({
		"id": cid, "name": cid.capitalize(), "tile": [t.x, t.y],
		"waves": [3, 4], "spawn_radius": 3, "leash_radius": 7,
		"reward": {"stone": 30, "gold": 20},
		"dungeon": "hollow", "dungeon_name": dungeon_name("hollow"),
	})
	return data["caves"].size() - 1


func remove_cave(i: int) -> bool:
	if i < 0 or i >= data.get("caves", []).size():
		return false
	_snap()
	data["caves"].remove_at(i)
	return true


## Change one field of cave `i`. Numbers are coerced; a bad value changes nothing.
func set_cave(i: int, key: String, value) -> bool:
	var list: Array = data.get("caves", [])
	if i < 0 or i >= list.size():
		return false
	var c: Dictionary = list[i]
	if key == "tile":
		var t: Vector2i = value
		if not inside(t) or is_solid(t):
			return false
		var other := cave_at(t)
		if other >= 0 and other != i:
			return false
		_snap()
		c["tile"] = [t.x, t.y]
		return true
	if key == "waves":
		var w: Array = []
		for v in value:
			w.append(maxi(1, int(v)))
		if w.is_empty():
			return false
		_snap()
		c["waves"] = w
		return true
	if key == "reward":
		var r: Dictionary = {}
		for k in value:
			if not REWARDS.has(str(k)):
				return false
			r[str(k)] = maxi(0, int(value[k]))
		_snap()
		c["reward"] = r
		return true
	if key == "spawn_radius" or key == "leash_radius":
		_snap()
		c[key] = maxi(1, int(value))
		return true
	if key == "dungeon":
		if not dungeon_ids().has(str(value)):
			return false
		_snap()
		var was_name := str(c.get("dungeon_name", ""))
		var was_default: String = dungeon_name(str(c.get("dungeon", "")))
		c["dungeon"] = str(value)
		# The name follows the dungeon unless the player typed one: an empty
		# name, or the old dungeon's own default name, becomes the new default.
		if was_name == "" or was_name == was_default:
			c["dungeon_name"] = dungeon_name(str(value))
		return true
	if key == "id":
		var cid := slug(str(value))
		if cid == "" or _cave_id_taken(cid):
			return false
		_snap()
		c["id"] = cid
		return true
	if key == "name" or key == "dungeon_name":
		_snap()
		c[key] = str(value)
		return true
	return false


## Place a map object (rock / crate / barrel / door) on a free land tile.
func add_object(type: String, t: Vector2i) -> int:
	if not object_ids().has(type):
		return -1
	if not inside(t) or is_solid(t) or cave_at(t) >= 0:
		return -1
	_snap()
	data["objects"].append({"type": type, "tile": [t.x, t.y]})
	return data["objects"].size() - 1


func remove_object_at(t: Vector2i) -> bool:
	var i := object_at(t)
	if i < 0:
		return false
	_snap()
	data["objects"].remove_at(i)
	return true


## Place a hand torch on free land tile `t` (Dusk C-torches). False when the
## tile is outside the map, solid, a cave or already has a torch.
func add_torch(t: Vector2i) -> bool:
	if not inside(t) or is_solid(t) or cave_at(t) >= 0:
		return false
	if torch_at(t) >= 0:
		return false
	_snap()
	if not data.has("torches"):
		data["torches"] = []
	data["torches"].append([t.x, t.y])
	return true


## Remove the hand torch on tile `t`. False when there is none.
func remove_torch(t: Vector2i) -> bool:
	var i := torch_at(t)
	if i < 0:
		return false
	_snap()
	data["torches"].remove_at(i)
	return true


## The Torch tool: place one on a free tile, remove one already there.
## Returns true when a torch now stands on `t`.
func toggle_torch(t: Vector2i) -> bool:
	if torch_at(t) >= 0:
		remove_torch(t)
		return false
	return add_torch(t)


func undo() -> bool:
	if _undo.is_empty():
		return false
	_redo.append(to_json())
	data = _normalise(JSON.parse_string(_undo.pop_back()))
	dirty = true
	return true


func redo() -> bool:
	if _redo.is_empty():
		return false
	_undo.append(to_json())
	data = _normalise(JSON.parse_string(_redo.pop_back()))
	dirty = true
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


# --- validation -------------------------------------------------------------

## Everything wrong with this map, in the player's words. Empty = the game can load it.
func problems() -> Array:
	var out: Array = []
	for p in problem_list():
		out.append(str(p["text"]))
	return out


## The same list as `problems()`, one Dictionary per problem:
## `{"text": String, "tile": Vector2i, "field": String}`. `tile` is where the
## problem stands (the first bad Keep cell, the cave's or object's tile, a rect's
## corner clipped into the map) and (-1, -1) when it has no place; `field` is the
## map field it is about ("id", "name", "biome") or "" when it is about the map's
## ground. The order and every text are `problems()`'s.
func problem_list() -> Array:
	var out: Array = []
	if slug(id()) == "":
		out.append(_problem("the map needs an id (a-z, 0-9, _)", Vector2i(-1, -1), "id"))
	if name().strip_edges() == "":
		out.append(_problem("the map needs a name", Vector2i(-1, -1), "name"))
	if not biome_ids().has(biome()):
		out.append(_problem("unknown biome '%s' (pick one of %s)" % [biome(), ", ".join(biome_ids())],
			Vector2i(-1, -1), "biome"))
	for key in ["water", "obstacles"]:
		for item in data.get(key, []):
			if not _rect_inside(item):
				out.append(_problem("%s rect %s is outside the %d x %d map" % [key, str(item), W, H],
					_clip_tile(Vector2i(int(item[0]), int(item[1]))), ""))
	var s := start_tile()
	if not inside(s):
		out.append(_problem("the start tile %s is outside the map" % str(s), _clip_tile(s), ""))
	else:
		for cell in footprint(s, KEEP_SIDE):
			if is_water(cell) or is_obstacle(cell):
				out.append(_problem("the Keep needs %d x %d clear tiles at the start: %s is %s" %
					[KEEP_SIDE, KEEP_SIDE, str(cell), "water" if is_water(cell) else "rock"],
					cell, ""))
				break
	if caves().is_empty():
		out.append(_problem("the map needs at least one cave (clearing them grows the land)",
			Vector2i(-1, -1), ""))
	var seen := {}
	for i in caves().size():
		var c: Dictionary = caves()[i]
		var cid := str(c.get("id", ""))
		var t := _tile_of(c)
		var at := _clip_tile(t)
		if cid == "":
			out.append(_problem("cave %d has no id" % (i + 1), at, ""))
		elif seen.has(cid):
			out.append(_problem("two caves share the id '%s'" % cid, at, ""))
		seen[cid] = true
		if not inside(t):
			out.append(_problem("cave '%s' is outside the map" % cid, at, ""))
		elif is_solid(t):
			out.append(_problem("cave '%s' stands on %s" % [cid, "water" if is_water(t) else ("rock" if is_obstacle(t) else "an object")], at, ""))
		var j := cave_at(t)
		if j >= 0 and j != i:
			out.append(_problem("cave '%s' and cave '%d' share the tile %s" % [cid, j + 1, str(t)], at, ""))
		var waves: Array = c.get("waves", [])
		if waves.is_empty():
			out.append(_problem("cave '%s' has no waves" % cid, at, ""))
		for w in waves:
			if int(w) < 1:
				out.append(_problem("cave '%s' has a wave of %d enemies" % [cid, int(w)], at, ""))
				break
		var rw: Dictionary = c.get("reward", {})
		for k in rw:
			if not REWARDS.has(str(k)):
				out.append(_problem("cave '%s' rewards '%s', which is not a resource" % [cid, str(k)], at, ""))
			if int(rw[k]) < 0:
				out.append(_problem("cave '%s' has a negative %s reward" % [cid, str(k)], at, ""))
		if not dungeon_ids().has(str(c.get("dungeon", ""))):
			out.append(_problem("cave '%s' points at dungeon '%s' (one of %s)" %
				[cid, str(c.get("dungeon", "")), ", ".join(dungeon_ids())], at, ""))
	for i in objects().size():
		var o: Dictionary = objects()[i]
		var t := _tile_of(o)
		var at := _clip_tile(t)
		if not object_ids().has(str(o.get("type", ""))):
			out.append(_problem("object %d is a '%s' (one of %s)" % [i + 1, str(o.get("type", "")), ", ".join(object_ids())], at, ""))
		if not inside(t):
			out.append(_problem("object %d is outside the map" % (i + 1), at, ""))
		elif is_water(t) or is_obstacle(t) or cave_at(t) >= 0:
			out.append(_problem("object %d stands on something else at %s" % [i + 1, str(t)], at, ""))
	return out


static func _problem(text: String, tile: Vector2i, field: String) -> Dictionary:
	return {"text": text, "tile": tile, "field": field}


## `t` brought inside the 48 x 64 map (a problem's mark must be drawable).
static func _clip_tile(t: Vector2i) -> Vector2i:
	return Vector2i(clampi(t.x, 0, W - 1), clampi(t.y, 0, H - 1))


func is_valid() -> bool:
	return problems().is_empty()


# --- the game's own catalogs ------------------------------------------------

static func biome_ids() -> Array:
	return _keys_of(BIOMES, "biomes")


static func object_ids() -> Array:
	return _keys_of(OBJECTS, "objects")


static func dungeon_ids() -> Array:
	var out: Array = []
	var d = JSON.parse_string(FileAccess.get_file_as_string(DUNGEONS))
	if d is Dictionary and d.get("dungeons") is Array:
		for x in d.dungeons:
			if x is Dictionary and str(x.get("cave", "")) != "":
				out.append(str(x.get("cave")))
	return out


static func dungeon_name(cave_id: String) -> String:
	var d = JSON.parse_string(FileAccess.get_file_as_string(DUNGEONS))
	if d is Dictionary and d.get("dungeons") is Array:
		for x in d.dungeons:
			if x is Dictionary and str(x.get("cave", "")) == cave_id:
				return str(x.get("name", cave_id))
	return cave_id


# --- geometry helpers -------------------------------------------------------

func inside(t: Vector2i) -> bool:
	return t.x >= 0 and t.y >= 0 and t.x < W and t.y < H


## The tiles a `side` x `side` building centred on `t` covers.
static func footprint(t: Vector2i, side := KEEP_SIDE) -> Array:
	var out: Array = []
	var half := side / 2
	for dy in side:
		for dx in side:
			out.append(t + Vector2i(dx - half, dy - half))
	return out


static func _arr(t: Vector2i) -> Array:
	return [t.x, t.y]


static func clip(r: Rect2i) -> Rect2i:
	var x0 := maxi(0, r.position.x)
	var y0 := maxi(0, r.position.y)
	var x1 := mini(W, r.position.x + r.size.x)
	var y1 := mini(H, r.position.y + r.size.y)
	return Rect2i(x0, y0, maxi(0, x1 - x0), maxi(0, y1 - y0))


## Is `t` one of `r`'s tiles?
static func _in_rect(r: Rect2i, t: Vector2i) -> bool:
	return t.x >= r.position.x and t.y >= r.position.y \
		and t.x < r.position.x + r.size.x and t.y < r.position.y + r.size.y


## "Green Meadow" -> "green_meadow"; keeps a-z, 0-9 and _ only.
static func slug(s: String) -> String:
	var out := ""
	var last_us := false
	for ch in s.to_lower():
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"):
			out += ch
			last_us = false
		elif not last_us and out != "":
			out += "_"
			last_us = true
	out = out.trim_suffix("_")
	return out


# --- internals --------------------------------------------------------------

func _snap() -> void:
	_undo.append(to_json())
	if _undo.size() > HISTORY:
		_undo.pop_front()
	_redo.clear()
	dirty = true


## The document as the file's key order. Dusk C-torches: the optional
## "torches" key is written only when the document has one (a map opened
## without it stays key-free; old maps keep loading).
func _out() -> Dictionary:
	var o := {
		"id": str(data.get("id", "")),
		"name": str(data.get("name", "")),
		"biome": str(data.get("biome", "meadow")),
	}
	var info := str(data.get("info", ""))     # left out when empty, like the shipped files
	if info != "":
		o["info"] = info
	o["start_camera_tile"] = _arr(start_tile())
	o["water"] = _rect_list(data.get("water", []))
	o["obstacles"] = _rect_list(data.get("obstacles", []))
	o["caves"] = caves().duplicate(true)
	o["objects"] = objects().duplicate(true)
	if data.has("torches"):
		o["torches"] = _torch_list(data.get("torches", []))
	return o


func _normalise(src: Dictionary) -> Dictionary:
	var o := {}
	o["id"] = slug(str(src.get("id", "new_map")))
	o["name"] = str(src.get("name", o["id"].capitalize()))
	o["biome"] = str(src.get("biome", "meadow"))
	o["info"] = str(src.get("info", ""))
	var st = src.get("start_camera_tile", [W / 2, H / 2])
	o["start_camera_tile"] = _arr(_pair(st, Vector2i(W / 2, H / 2)))
	o["water"] = _rect_list(src.get("water", []))
	o["obstacles"] = _rect_list(src.get("obstacles", []))
	o["caves"] = _cave_list(src.get("caves", []))
	o["objects"] = _object_list(src.get("objects", []))
	if src.has("torches"):
		o["torches"] = _torch_list(src.get("torches", []))
	return o


func _torch_list(src) -> Array:
	var out: Array = []
	if not src is Array:
		return out
	for p in src:
		if p is Array and p.size() >= 2:
			out.append([int(p[0]), int(p[1])])
	return out


func _rect_list(src) -> Array:
	var out: Array = []
	if not src is Array:
		return out
	for r in src:
		if r is Array and r.size() >= 4:
			out.append([int(r[0]), int(r[1]), maxi(1, int(r[2])), maxi(1, int(r[3]))])
	return out


func _cave_list(src) -> Array:
	var out: Array = []
	if not src is Array:
		return out
	for c in src:
		if not c is Dictionary:
			continue
		var o := {}
		for k in c.keys():          # keep the file's own order and any extra keys
			o[k] = c[k]
		o["id"] = str(o.get("id", "cave%d" % (out.size() + 1)))
		o["name"] = str(o.get("name", str(o["id"]).capitalize()))
		o["tile"] = _arr(_pair(o.get("tile", [0, 0]), Vector2i.ZERO))
		var w: Array = []
		for v in (o.get("waves", [3]) if o.get("waves") is Array else [3]):
			w.append(maxi(1, int(v)))
		o["waves"] = w
		o["spawn_radius"] = maxi(1, int(o.get("spawn_radius", 3)))
		o["leash_radius"] = maxi(1, int(o.get("leash_radius", 7)))
		var rw: Dictionary = {}
		if o.get("reward") is Dictionary:
			for k in o.reward:
				rw[str(k)] = int(o.reward[k])
		o["reward"] = rw
		o["dungeon"] = str(o.get("dungeon", "hollow"))
		out.append(o)
	return out


func _object_list(src) -> Array:
	var out: Array = []
	if not src is Array:
		return out
	for o in src:
		if o is Dictionary:
			out.append({"type": str(o.get("type", "rock")),
				"tile": _arr(_pair(o.get("tile", [0, 0]), Vector2i.ZERO))})
	return out


func _pair(v, fallback: Vector2i) -> Vector2i:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return fallback


func _tile_of(d: Dictionary) -> Vector2i:
	return _pair(d.get("tile", []), Vector2i(-1, -1))


func _rect_inside(r: Array) -> bool:
	return r.size() >= 4 and int(r[0]) >= 0 and int(r[1]) >= 0 \
		and int(r[0]) + int(r[2]) <= W and int(r[1]) + int(r[3]) <= H


## `list` with `r` cut out of every rect (a rect minus a rect is at most 4).
static func _subtract(list: Array, r: Rect2i) -> Array:
	var out: Array = []
	var r_end := r.position + r.size
	for item in list:
		var a := Rect2i(int(item[0]), int(item[1]), int(item[2]), int(item[3]))
		var a_end := a.position + a.size
		if a.position.x >= r_end.x or a_end.x <= r.position.x \
				or a.position.y >= r_end.y or a_end.y <= r.position.y:
			out.append([a.position.x, a.position.y, a.size.x, a.size.y])
			continue
		if a.position.y < r.position.y:
			out.append([a.position.x, a.position.y, a.size.x, r.position.y - a.position.y])
		if a_end.y > r_end.y:
			out.append([a.position.x, r_end.y, a.size.x, a_end.y - r_end.y])
		var oy := maxi(a.position.y, r.position.y)
		var oh := mini(a_end.y, r_end.y) - oy
		if oh > 0:
			if a.position.x < r.position.x:
				out.append([a.position.x, oy, r.position.x - a.position.x, oh])
			if a_end.x > r_end.x:
				out.append([r_end.x, oy, a_end.x - r_end.x, oh])
	return out


func _free_cave_id() -> String:
	var n := 1
	while _cave_id_taken("cave%d" % n):
		n += 1
	return "cave%d" % n


func _cave_id_taken(cid: String) -> bool:
	for c in caves():
		if str(c.get("id", "")) == cid:
			return true
	return false


static func _keys_of(path: String, root: String) -> Array:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary and d.get(root) is Dictionary:
		return d[root].keys()
	return []
