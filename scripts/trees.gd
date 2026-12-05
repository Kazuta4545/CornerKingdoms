extends Node2D
## Trees (village mode only): solid "object" terrain tiles a Woodcutter chops.
## A Woodcutter (its type has "needs_source": "tree") is active while a tree tile
## (standing OR stump) is within tree_radius tiles of its footprint (Chebyshev
## gap), so a Woodcutter placed near a tree keeps working: the source gate is
## static and its wood rate stays the flat 0.3/s. The chop is visual: each
## working Woodcutter hits the nearest standing tree in that radius once per
## hit_seconds; each hit flashes the tree white and hops it; after `hits` hits
## it falls to a stump, which regrows to standing after regrow_seconds. Trees
## are solid the whole time (standing and stump), so nobody walks or builds on
## them. Numbers in data/trees.json.

signal chopped(tile: Vector2i)
signal regrown(tile: Vector2i)

const TILE := 16
const DEFAULT_PATH := "res://data/trees.json"
const ART_DIR := "res://assets/sprites/objects/"   ## tree_standing.png, tree_stump.png (+ _w)
const Tex := preload("res://scripts/tex_cache.gd")

var model: GridModel
var catalog: BuildingCatalog
var economy: Economy = null      ## is_working() for the Woodcutters
var jobs = null                  ## jobs.gd: filled(id) -> who really works
var army = null                  ## army.gd: update_cells() so soldiers path around trees
var cfg: Dictionary = {}

## [{"tile": Vector2i, "state": "standing" | "stump", "hits": int,
##   "regrow": float, "chop": float, "flash": float, "hop": float}]
var trees: Array = []
var _by_tile: Dictionary = {}    ## Vector2i -> tree entry
var _dirty := false

## -1 = automatic (the real game: the main loop has no script), 0 = off, 1 = on.
## Tests that need trees set forced = 1; every other suite runs without them,
## so their fixed building tiles stay clear.
static var forced := -1


static func on() -> bool:
	if forced >= 0:
		return forced == 1
	return Engine.get_main_loop().get_script() == null


func _init() -> void:
	name = "Trees"
	var d = JSON.parse_string(FileAccess.get_file_as_string(DEFAULT_PATH))
	cfg = d if d is Dictionary else {}


func setup(p_model: GridModel, p_catalog: BuildingCatalog) -> void:
	model = p_model
	catalog = p_catalog
	queue_redraw()


func radius() -> int:
	return int(cfg.get("tree_radius", 3))


## The source wording economy.need_text() adds for a needs_source building.
func need_text(_type: Dictionary = {}) -> String:
	return "a tree within %d tiles" % radius()


## Add a standing tree on `tile` (must be free): marks it solid "object" terrain.
func add_tree(tile: Vector2i) -> bool:
	if _by_tile.has(tile) or not model.is_free(tile):
		return false
	model.set_terrain(tile, "object")
	if army != null:
		army.update_cells([tile])
	var t := {"tile": tile, "state": "standing", "hits": 0, "regrow": 0.0,
		"chop": 0.0, "flash": 0.0, "hop": 0.0}
	trees.append(t)
	_by_tile[tile] = t
	queue_redraw()
	return true


## Add a tree at every free tile in `tiles` (Vector2i list); returns how many.
func generate(tiles: Array) -> int:
	var n := 0
	for t in tiles:
		if add_tree(t):
			n += 1
	queue_redraw()
	return n


## Remove every tree and free its tiles (sims/tests start from a clean map).
func clear() -> void:
	for t in trees:
		model.set_terrain(t.tile, "")
		if army != null:
			army.update_cells([t.tile])
	trees.clear()
	_by_tile.clear()
	queue_redraw()


func tree_at(tile: Vector2i) -> Dictionary:
	return _by_tile.get(tile, {})


func standing() -> Array:
	return trees.filter(func(t): return t.state == "standing")


## Chebyshev gap (>= 0) between a footprint and a tile; 1 = touching.
static func gap(info: Dictionary, tile: Vector2i) -> int:
	var a := Rect2i(info.origin, info.size)
	return maxi(maxi(tile.x - (a.position.x + a.size.x - 1), a.position.x - tile.x),
		maxi(tile.y - (a.position.y + a.size.y - 1), a.position.y - tile.y))


## A Woodcutter's source: any tree (standing or stump) within tree_radius.
func has_source(info: Dictionary) -> bool:
	var r := radius()
	for t in trees:
		if gap(info, t.tile) <= r:
			return true
	return false


## Nearest standing tree within `r` of a footprint, {} if none.
func nearest_standing(info: Dictionary, r: int) -> Dictionary:
	var best := {}
	var best_d := INF
	var centre := Vector2(info.origin) + Vector2(info.size) / 2.0
	for t in trees:
		if t.state != "standing" or gap(info, t.tile) > r:
			continue
		var d := Vector2(t.tile).distance_to(centre)
		if d < best_d:
			best_d = d
			best = t
	return best


## Woodcutters with a villager at work, in building id order.
func _woodcutters() -> Array:
	var out: Array = []
	var all := model.buildings_view()
	var ids: Array = all.keys()
	ids.sort()
	for id in ids:
		var info: Dictionary = all[id]
		var type: Dictionary = catalog.get_type(info.type)
		if str(type.get("needs_source", "")) != "tree":
			continue
		if jobs != null and int(jobs.filled(id)) <= 0:
			continue
		if economy != null and not economy.is_working(id):
			continue
		out.append(info)
	return out


## Advance regrow timers and chop hits by `delta` seconds.
func tick(delta: float) -> void:
	_dirty = false
	for t in trees:
		if t.flash > 0.0:
			t.flash = maxf(t.flash - delta, 0.0)
			_dirty = true
		if t.hop > 0.0:
			t.hop = maxf(t.hop - delta, 0.0)
			_dirty = true
	for t in trees:
		if t.state == "stump":
			t.regrow -= delta
			if t.regrow <= 0.0:
				t.state = "standing"
				t.hits = 0
				t.regrow = 0.0
				_dirty = true
				regrown.emit(t.tile)
	for info in _woodcutters():
		var t := nearest_standing(info, radius())
		if t.is_empty():
			continue
		t.chop += delta
		if t.chop >= float(cfg.get("hit_seconds", 4.0)):
			t.chop = 0.0
			_hit(t)
	if _dirty:
		queue_redraw()


func _hit(t: Dictionary) -> void:
	t.hits += 1
	t.flash = float(cfg.get("flash_seconds", 0.15))
	t.hop = float(cfg.get("hop_seconds", 0.15))
	if int(t.hits) >= int(cfg.get("hits", 3)):
		t.state = "stump"
		t.regrow = float(cfg.get("regrow_seconds", 60.0))
		chopped.emit(t.tile)
	_dirty = true


# --- Save games -------------------------------------------------------------

## [{tile: [x, y], state: "standing" | "stump", regrow: float, hits: int}]
## `hits` is the chop progress: a tree chopped twice comes back chopped twice.
func save_state() -> Array:
	var out := []
	for t in trees:
		out.append({"tile": [t.tile.x, t.tile.y], "state": t.state, "regrow": t.regrow,
			"hits": int(t.hits)})
	return out


func load_state(list: Array) -> void:
	trees.clear()
	_by_tile.clear()
	var max_hits := int(cfg.get("hits", 3))
	for e in list:
		if not e is Dictionary or not e.has("tile"):
			continue
		var tile := Vector2i(int(e.tile[0]), int(e.tile[1]))
		var t := {"tile": tile, "state": "standing", "hits": 0, "regrow": 0.0,
			"chop": 0.0, "flash": 0.0, "hop": 0.0}
		t.state = str(e.get("state", "standing"))
		t.regrow = maxf(float(e.get("regrow", 0.0)), 0.0)
		# A standing tree can be 0..hits-1 chopped (hits would have felled it);
		# a stump is a full `hits`. Old saves have no key: 0, i.e. a fresh tree.
		var hits := clampi(int(e.get("hits", 0)), 0, max_hits)
		t.hits = max_hits if t.state == "stump" else mini(hits, maxi(max_hits - 1, 0))
		model.set_terrain(tile, "object")
		if army != null:
			army.update_cells([tile])
		trees.append(t)
		_by_tile[tile] = t
	queue_redraw()


## The sprite for a tree: its stump, its white hit-flash frame, or its normal frame.
func _art(t: Dictionary) -> String:
	if t.state == "stump":
		return "tree_stump.png"
	return "tree_standing_w.png" if t.flash > 0.0 else "tree_standing.png"


## Palette art from tools/make_sprites.py (make_trees), never drawn rects. The
## hop (a few pixels up, easing back) still applies; a missing texture (an
## unimported clone) falls back to a flat palette mark so trees stay visible.
func _draw() -> void:
	var hop_sec := maxf(float(cfg.get("hop_seconds", 0.15)), 0.001)
	for t in trees:
		var at := Vector2(t.tile * TILE)
		if t.hop > 0.0:
			at.y -= float(cfg.get("hop_px", 2)) * (t.hop / hop_sec)
		at = at.round()
		var tex: Texture2D = Tex.tex(ART_DIR + _art(t))
		if tex != null:
			draw_texture(tex, at)
		else:
			var c := Color("5b3822") if t.state == "stump" else Color("2c5534")
			draw_rect(Rect2(at + Vector2(3, 3), Vector2(10, 10)), c)
